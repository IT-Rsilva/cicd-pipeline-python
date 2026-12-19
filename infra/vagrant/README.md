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

## Primeira subida

A primeira vez é lenta: nos testes, de 17 a 48 minutos. A box mais recente traz meses de
atualizações acumuladas (cerca de 280 pacotes), e o Ansible aplica todas. Depois disso, reaplicar
o provisionamento leva cerca de 40 segundos e um boot normal, cerca de 3 minutos.

Recursos depois de provisionada: cerca de 420 MB de RAM em uso (de 2 GB) e 7 GB de disco (de 31 GB).

## Observação para Windows com VBS/Hyper-V ativo

Se o Windows tem a Segurança baseada em virtualização (VBS) ligada, o VirtualBox cai num modo
de compatibilidade mais lento. Nos testes deste projeto, o Ubuntu travava no boot sempre que a
VM tinha 2 vCPUs, e subia normalmente com 1. Por isso o `Vagrantfile` usa 1 vCPU. Numa máquina
sem VBS, dá para aumentar `vb.cpus` com segurança.

## Quando o notebook hiberna

A VM é pausada junto com o Windows. Ao voltar:

- o relógio da VM fica atrasado pelo tempo da pausa e o `chrony` o corrige sozinho em alguns
  minutos (nos testes, cerca de 6);
- o runner continua online e se religa sozinho se cair.

Um deploy que estiver rodando na hora da hibernação falha: basta rodar de novo o CD (*Re-run
failed jobs*) depois que a VM voltar.

Se a VM ficar muito lenta depois de hibernações (carga alta com a CPU quase toda no kernel, APIs
sem responder), o problema pode estar no próprio Windows: nos testes, reiniciar só a VM não
resolveu, e **reiniciar o Windows** resolveu. Veja
[docs/LICOES-APRENDIDAS.md](../../docs/LICOES-APRENDIDAS.md).

Nos primeiros 3 a 4 minutos depois de ligar, a carga é alta mesmo em condições normais: os
containers e o runner iniciam juntos numa VM de 1 vCPU. Depois disso a VM fica ociosa e as APIs
respondem em cerca de 100 ms.

## Acesso

O Vagrant entra por SSH com uma chave gerada na primeira subida. O login por senha no SSH é
desligado pelo Ansible; a senha padrão da box (`vagrant`) continua valendo só no console do
VirtualBox, para emergências (por exemplo, quando a rede da VM não sobe).
