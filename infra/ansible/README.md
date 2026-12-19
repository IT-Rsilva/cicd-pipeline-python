# Ansible: provisionamento da VM de CD

O Vagrant executa este playbook dentro da VM (`ansible_local`); o Windows não precisa de Ansible.

| Papel | O que faz |
|---|---|
| `base` | Atualizações, pacotes básicos, fuso horário, relógio (`chrony`), SSH só com chave e firewall `ufw` |
| `docker` | Docker Engine pelo repositório oficial e rotação de logs |
| `runner` | Self-hosted runner do GitHub Actions (versão e checksum fixados) como serviço `systemd`, usuário `gh-runner` sem `sudo`, rótulo `cd-vm` |

## Rodar

Em `infra/vagrant`:

```powershell
vagrant up          # na primeira subida já provisiona
vagrant provision   # reaplica (idempotente: não muda nada se já estiver no estado certo)
```

## Registrar o runner

O registro usa um token temporário (1 hora), passado só por variável de ambiente e nunca gravado.
Com o [GitHub CLI](https://cli.github.com/) logado:

```powershell
cd infra/vagrant
$env:RUNNER_TOKEN = gh api -X POST repos/IT-Rsilva/cicd-pipeline-python/actions/runners/registration-token --jq .token
vagrant provision --provision-with ansible_local
Remove-Item Env:RUNNER_TOKEN
```

Sem o CLI, gere o token em **Settings → Actions → Runners → New self-hosted runner** (o valor
depois de `--token`). Sem token, o papel instala o runner e avisa que o registro ficou pendente.

## Observações

- **Firewall:** entrada negada por padrão; SSH liberado; portas 8000 (production) e 8001
  (staging) só para a rede privada `192.168.56.0/24`. O Docker ignora o `ufw` nas portas
  publicadas, por isso o deploy publica as portas só no IP privado.
- **Relógio:** o runner é recusado pelo GitHub com o relógio adiantado. O `chrony` corrige saltos
  de relógio a qualquer momento (por exemplo, depois de o Windows hibernar), e o runner se religa
  sozinho se cair.
