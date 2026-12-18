# Ansible: provisionamento da VM de CD

O Vagrant executa este playbook **dentro da VM** (provisionador `ansible_local`), então o
Windows não precisa de Ansible nem de WSL. O pacote `ansible` vem do repositório oficial do
Ubuntu 24.04.

## Papéis

| Papel | O que faz |
|---|---|
| `base` | Atualizações do sistema, pacotes básicos, fuso horário e firewall `ufw` |
| `docker` | Docker Engine pelo repositório oficial (chave GPG verificada) e rotação de logs |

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
