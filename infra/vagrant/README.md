# VM de CD

VM local onde o CD faz o deploy da imagem do GHCR.

| Item | Valor |
|---|---|
| Sistema | Ubuntu 24.04 LTS (box `bento/ubuntu-24.04`, versão fixada) |
| Recursos | 1 vCPU, 2 GB de RAM |
| Rede | IP privado `192.168.56.10` e saída pela NAT |
| Provedor | VirtualBox 7.2 com Vagrant 2.4 |

## Pré-requisitos

No Windows:

```powershell
winget install -e --id Oracle.VirtualBox
winget install -e --id Hashicorp.Vagrant
```

## Comandos

Em `infra/vagrant`:

```powershell
vagrant up          # cria, liga e provisiona a VM
vagrant provision   # reaplica o Ansible
vagrant ssh         # entra na VM
vagrant halt        # desliga
vagrant destroy -f  # apaga a VM
```

## Observações

- **Primeira subida:** pode levar de 15 a 50 minutos, por causa das atualizações acumuladas da
  box. Depois, um boot leva cerca de 3 minutos, e a carga fica alta nos primeiros minutos enquanto
  os containers e o runner iniciam.
- **Windows com VBS (Segurança baseada em virtualização):** o Ubuntu trava no boot com 2 vCPUs;
  por isso a VM usa 1. Sem VBS, dá para aumentar `vb.cpus`.
- **Hibernação do Windows:** a VM pausa junto. Ao voltar, o relógio se corrige sozinho em alguns
  minutos e o runner se reconecta. Um deploy em andamento falha e pode ser reexecutado. Se a VM
  ficar lenta depois de várias hibernações, reinicie o Windows.
- **Acesso:** SSH só com a chave gerada pelo Vagrant. A senha padrão da box (`vagrant`) vale
  apenas no console do VirtualBox, para emergências.
