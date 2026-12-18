# Ansible: provisionamento da VM de CD

O Vagrant executa este playbook **dentro da VM** (provisionador `ansible_local`), então o
Windows não precisa de Ansible nem de WSL. O pacote `ansible` vem do repositório oficial do
Ubuntu 24.04.

## Papéis

| Papel | O que faz |
|---|---|
| `base` | Atualizações do sistema, pacotes básicos, fuso horário e firewall `ufw` |
| `docker` | Docker Engine pelo repositório oficial (chave GPG verificada) e rotação de logs |
| `runner` | Self-hosted runner do GitHub Actions (versão e checksum fixados) como serviço `systemd`, usuário próprio `gh-runner`, rótulo `cd-vm` |

### Registrar o runner

O registro precisa de um token temporário (vale 1 hora), gerado em **Settings → Actions →
Runners → New self-hosted runner**: é o valor depois de `--token` no comando exibido.
O token **nunca** vai para o repositório: ele é passado só pelo terminal.

```powershell
cd infra/vagrant
$env:RUNNER_TOKEN = "<cole o token aqui>"
vagrant provision --provision-with ansible_local
Remove-Item Env:RUNNER_TOKEN
```

Sem o token, o papel instala o runner e apenas avisa que o registro ficou pendente.

### Firewall (`ufw`)

- Toda conexão de entrada é negada por padrão.
- SSH (22) liberado.
- Portas da API, 8000 (production) e 8001 (staging), liberadas **só** para a rede privada
  `192.168.56.0/24`, onde ficam apenas o Windows e a VM.

> **Atenção:** o Docker escreve as próprias regras de iptables e **passa por cima do `ufw`**
> nas portas publicadas pelos containers. Por isso, no deploy, os containers publicam a porta
> amarrada ao IP privado (`-p 192.168.56.10:8000:8000`), e não em todas as interfaces.

## Como rodar

Em `infra/vagrant`:

```powershell
vagrant up          # na primeira subida, já provisiona
vagrant provision   # reaplica o playbook numa VM que já existe
```

Rodar o `vagrant provision` de novo não deve mudar nada (`changed=0`): os papéis são
**idempotentes**, ou seja, descrevem o estado desejado em vez de uma sequência de comandos.
