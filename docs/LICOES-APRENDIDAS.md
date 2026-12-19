# Lições aprendidas

Problemas reais encontrados ao construir este pipeline, com o sintoma, a causa e o que foi feito.
Vários só apareceram rodando de verdade: nenhum estava no plano inicial.

O ambiente de CD é uma VM Ubuntu no VirtualBox, num notebook Windows 11 com a **Segurança
baseada em virtualização (VBS)** ligada. Boa parte das lições da infraestrutura vem dessa
combinação.

## Imagem e pipeline

### O Trivy reprovou a primeira imagem
- **Sintoma:** 11 vulnerabilidades `HIGH` (libc, OpenSSL, zstd, shadow) e o job reprovado.
- **Causa:** a imagem base `python:3.12-slim` estava atrasada em relação aos patches de segurança
  já publicados pelo Debian.
- **Solução:** `apt-get upgrade` no estágio final do `Dockerfile`, sem cache de build nesse
  estágio (`no-cache-filters: runtime`), para sempre pegar os patches mais novos.
- **Lição:** o scan só tem valor se reprovar de verdade. Foi ele que impediu a publicação.

### A aba Security revelou 12 alertas que o scan escondia
- **Sintoma:** ao enviar o relatório do Trivy para *Security → Code scanning*, surgiram 12
  alertas de severidade baixa e média.
- **Causa:** o `pip` 25.0.1 estava na imagem final duas vezes (imagem base e virtualenv). A
  checagem que reprova só olha `HIGH`/`CRITICAL`; o relatório mostra todas as severidades.
- **Solução:** remover o `pip` da imagem final. A aplicação não instala nada em produção.
  Alertas: 12 → 0, e a superfície de ataque diminuiu.
- **Lição:** visibilidade (relatório) e bloqueio (gate) são coisas diferentes, e as duas valem.

### Uma publicação falhou por erro de rede do registry
- **Sintoma:** `failed to do request: Head .../blobs/sha256:...: EOF` no meio do `docker push`.
- **Causa:** queda de conexão passageira no GHCR.
- **Solução:** até 3 tentativas por tag, com 15 s de intervalo.

### O Dependabot propôs Python 3.15 na imagem base
- **Sintoma:** PR automático trocando `python:3.12-slim` por `python:3.15-slim`.
- **Causa:** para o Dependabot, é só uma versão mais nova da imagem.
- **Solução:** regra `ignore` para saltos de versão do Python. Mudar a versão da linguagem é
  decisão manual, junto com o CI que testa nela.

### O push inicial foi recusado por privacidade de e-mail
- **Sintoma:** `push declined due to email privacy restrictions`.
- **Causa:** commits assinados com um e-mail pessoal, numa conta que protege o e-mail.
- **Solução:** usar o endereço `noreply` do GitHub nos commits e reescrever o histórico antes
  de publicar.

## VM de CD (VirtualBox + Vagrant + Ansible)

### A VM travava no boot com 2 vCPUs
- **Sintoma:** o Ubuntu parava em `Loading essential drivers`, sem nunca terminar o boot.
- **Causa:** com a VBS ativa, o VirtualBox não tem acesso direto ao VT-x e roda em modo de
  compatibilidade com o hipervisor do Windows. Nesse modo, o convidado travava com mais de uma CPU.
- **Solução:** 1 vCPU e `--paravirt-provider hyperv`. Três testes: travou com 2 vCPUs (duas
  vezes), subiu com 1.
- **Lição:** mudar uma variável por vez. No primeiro acerto mudei duas, e só o teste seguinte
  mostrou qual delas importava.

### A primeira subida da VM é lenta
- **Sintoma:** de 17 a 48 minutos para subir e provisionar pela primeira vez.
- **Causa:** a box mais recente tinha 14 meses de atualizações acumuladas (cerca de 280 pacotes),
  instaladas com 1 vCPU em modo de compatibilidade. O gargalo é CPU, não memória.
- **Solução:** nenhuma necessária. É um custo de uma vez só; reaplicar o Ansible leva cerca de
  40 segundos e não muda nada (`changed=0`).

### Um módulo do Ansible exigia uma biblioteca ausente
- **Sintoma:** `Failed to import the required Python library (python3-debian)`.
- **Causa:** o módulo `deb822_repository` depende de `python3-debian`, que o Ubuntu não instala.
- **Solução:** instalar a biblioteca antes, no próprio papel. E o script de teste deixou de apagar
  a VM em caso de falha, para corrigir e reaplicar em minutos em vez de refazer tudo do zero.

### O Docker ignora o firewall
- **Sintoma:** potencial, evitado no desenho.
- **Causa:** o Docker cria as próprias regras de iptables e passa por cima do `ufw` nas portas
  publicadas pelos containers.
- **Solução:** os containers publicam a porta amarrada ao IP privado da VM
  (`-p 192.168.56.10:8000:8000`), nunca em todas as interfaces.

### O registro do runner devolvia 404
- **Sintoma:** `Http response code: NotFound from 'POST .../actions/runner-registration'`.
- **Causa:** token de registro não aceito (copiado com sobras ou expirado: ele vale 1 hora). O
  GitHub responde 404, e não "não autorizado", de propósito.
- **Solução:** o GitHub CLI gera o token pela API e o entrega direto ao Ansible por variável de
  ambiente. O token nunca é impresso nem gravado.

### O runner era recusado por causa do relógio
- **Sintoma:** runner `offline` logo após ligar, com a mensagem *"The runner registration has
  been deleted from the server"*, que é enganosa.
- **Causa real:** `The token is not valid until 20:20:38. Current server time is 20:02:31`. O
  relógio da VM estava 18 minutos **adiantado**. A box vem com o NTP desligado e confia no serviço
  do VirtualBox (`vboxadd-service`), que declara `Conflicts=systemd-timesyncd`, desliga o NTP no
  boot e depois falha no kernel atualizado. Resultado: nenhuma sincronização.
- **Solução:** desligar o serviço do VirtualBox e usar NTP.
- **Lição:** credenciais com prazo de validade dependem do relógio. Relógio atrasado o runner
  tolera; adiantado, não.

### A espera pelo relógio travou o boot inteiro
- **Sintoma:** depois de o notebook hibernar, a VM subiu sem rede, sem SSH e sem runner.
- **Causa:** o relógio interno disparou, a rede falhou por *timeout* e o
  `systemd-time-wait-sync` (adicionado para o runner esperar o relógio) prendeu o boot esperando
  uma sincronização que nunca vinha. O `systemd-timesyncd` também ficou preso num laço de
  "Network configuration changed".
- **Solução:** trocar o NTP pelo `chrony` (padrão recomendado para VMs), remover a espera global
  e fazer o runner se religar sozinho a cada minuto (`Restart=always`).
- **Lição:** uma dependência no boot transforma um problema pequeno (relógio errado) num grande
  (máquina inacessível). Tentar de novo é mais robusto que esperar.

### A correção do relógio estava sendo anulada
- **Sintoma:** depois de uma pausa simulando a hibernação, o `chrony` via a diferença de 180 s
  mas corrigia devagar, sem saltar.
- **Causa:** o `makestep 1 -1` estava num arquivo em `conf.d`, lido no início do
  `chrony.conf`. O padrão do Ubuntu, `makestep 1 3` (saltar só nas 3 primeiras medições), vinha
  depois e prevalecia.
- **Solução:** alterar a própria linha no `chrony.conf`. Teste: pausa de 3 minutos, relógio
  corrigido sozinho em cerca de 6 minutos, runner online o tempo todo.

### O notebook hibernou no meio de um deploy
- **Sintoma:** job de CD falhou sem concluir o passo de deploy.
- **Causa:** o Windows suspendeu; o VirtualBox pausou e depois desligou a VM.
- **Lição:** um ambiente local depende da máquina acordada. É a principal diferença para um
  servidor de verdade, e um bom motivo para a nuvem estar no roadmap.

### Depois de hibernar, a VM ficou lenta até reiniciar o Windows
- **Sintoma:** depois de duas hibernações do notebook no mesmo dia, a VM passou a ter carga
  altíssima (CPU 90% no kernel), o `HEALTHCHECK` dos containers estourava o tempo limite, um deploy
  levou mais de 6 minutos e o relógio interno da VM corria mais rápido que o real. Reiniciar a VM
  não resolveu.
- **Causa provável:** o estado do hipervisor do Windows, usado pelo VirtualBox no modo de
  compatibilidade com a VBS, ficou degradado depois das hibernações.
- **Solução:** reiniciar o Windows. Depois disso, a carga caiu de 10 para menos de 1 em cerca de
  4 minutos após o boot, e as APIs voltaram a responder em cerca de 100 ms.
- **Lição:** separar o pico normal do boot (containers e runner iniciando juntos em 1 vCPU) de uma
  degradação real exige medir ao longo do tempo, e não num instante só. Foi uma medição isolada
  que me fez suspeitar da VM em vez do Windows.

## Governança

### A aprovação de produção não estava ativa
- **Sintoma:** o environment `production` existia, mas sem revisores obrigatórios.
- **Causa:** a configuração feita pela interface não tinha sido salva.
- **Solução:** configurado pela API, e conferido pela API autenticada.
- **Lição:** confirmar configurações de segurança lendo o estado real, não só a tela.

### O `ansible-lint` encontrou um `become_user` sem `become`
- **Sintoma:** regra `partial-become` no job novo de lint de infraestrutura.
- **Solução:** declarar `become: true` junto. O comportamento não mudava, mas a intenção ficou
  explícita.
- **Lição:** o primeiro lint de uma base existente quase sempre encontra algo.
