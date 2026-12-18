# VM Ubuntu para o CD

Máquina virtual local onde o deploy da imagem do GHCR acontece (fase 2 do projeto).

| Item | Valor |
|---|---|
| Sistema | Ubuntu 24.04 LTS (box `bento/ubuntu-24.04`, versão fixada) |
| Recursos | 1 vCPU, 2 GB de RAM |
| Rede | IP privado `192.168.56.10` (host-only) e saída pela NAT |
| Provedor | VirtualBox 7.2 com Vagrant 2.4 |

## Pré-requisitos

- [VirtualBox](https://www.virtualbox.org/) e [Vagrant](https://developer.hashicorp.com/vagrant) instalados.
- No Windows: `winget install -e --id Oracle.VirtualBox` e `winget install -e --id Hashicorp.Vagrant`.

## Comandos

Rode dentro de `infra/vagrant`:

```powershell
vagrant up          # cria, liga e provisiona a VM (a primeira vez baixa a box, cerca de 600 MB)
vagrant provision   # reaplica o Ansible (veja infra/ansible/README.md)
vagrant ssh         # entra na VM
vagrant halt        # desliga
vagrant destroy -f  # apaga a VM (a box continua em cache)
```

## Observação para Windows com VBS/Hyper-V ativo

Se o Windows tem a Segurança baseada em virtualização (VBS) ligada, o VirtualBox cai num modo
de compatibilidade mais lento. Nos testes deste projeto, o Ubuntu travava no boot sempre que a
VM tinha 2 vCPUs, e subia normalmente com 1. Por isso o `Vagrantfile` usa 1 vCPU. Numa máquina
sem VBS, dá para aumentar `vb.cpus` com segurança.
