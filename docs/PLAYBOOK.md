# Playbook: como reaproveitar este pipeline no seu projeto

Este guia explica **por que** e **como** levar o pipeline de CI deste repositório para outro projeto.
Ele foi escrito para quem quer adotar a ideia sem precisar descobrir tudo do zero.

O **CI é independente** do resto do repositório: ele não depende do CD, da VM nem do Ansible. Dá
para levar só o CI (seção 4.1) e, se quiser, o CD depois.

> Resumo em uma frase: a cada mudança no código, o pipeline confere o estilo, roda os testes,
> empacota a aplicação numa imagem Docker, verifica falhas de segurança e só então publica a
> imagem. Se qualquer etapa falhar, nada é publicado.

---

## 1. Por que adotar

Muitos projetos pequenos entregam de forma manual, e isso gera problemas recorrentes:

| Problema comum | Como o pipeline resolve |
|---|---|
| Alguém esquece de rodar os testes | Os testes rodam sozinhos em todo pull request |
| Cada pessoa empacota de um jeito | A imagem Docker é construída sempre do mesmo modo |
| Falha de segurança conhecida vai para produção | O Trivy reprova a imagem com falha `HIGH` ou `CRITICAL` |
| Atualizar biblioteca dá medo | O Dependabot abre PRs semanais e cada um passa pelo mesmo CI |
| Ninguém sabe qual versão está rodando | Toda imagem publicada leva a tag `sha-<commit>` |

Ganhos práticos: menos bugs chegando ao usuário, segurança desde o início, entrega padronizada,
rastreabilidade (da imagem até o commit) e mais confiança para mexer no código.

## 2. Para quem serve

- Quem está começando um projeto e quer nascer com uma boa base.
- Equipes pequenas ou desenvolvedores solo, sem uma pessoa dedicada a DevOps.
- Estudantes que querem ver o fluxo profissional funcionando e comentado.
- Quem quer entender o conceito de CI/CD na prática.

## 3. O que este pipeline pressupõe

Antes de adotar, confira se o seu projeto se encaixa:

- O código fica no **GitHub** (o pipeline usa GitHub Actions e GHCR).
- A aplicação pode ser executada **dentro de um container Docker**.
- Existe uma forma de rodar **lint** e **testes** por linha de comando.
- O repositório é **público**, ou o seu plano do GitHub inclui *code scanning* e atestações em
  repositórios privados. O envio do relatório do Trivy para a aba Security e a assinatura da
  procedência da imagem dependem disso; confira a documentação do GitHub para o seu plano. Sem
  esses recursos, remova esses passos do job `build`.

Se a aplicação não vira imagem Docker (um app de desktop, por exemplo), as etapas de build, scan
e publicação não se aplicam diretamente. Lint e testes ainda aproveitam.

## 4. Três formas de reaproveitar

| Forma | Quando usar | Esforço |
|---|---|---|
| **Copiar e adaptar** | Projeto único, quer começar rápido | Baixo (30 min a 1 h) |
| **Repositório template** | Vai criar vários projetos parecidos | Baixo, e depois é um clique |
| **Workflow reutilizável** | Vários projetos e quer corrigir em um lugar só | Mais alto, mais profissional |

### 4.1 Copiar e adaptar

**Só o CI** precisa destes arquivos:

| Arquivo | Para que serve |
|---|---|
| `.github/workflows/ci.yml` | O pipeline: lint, testes, build, scan, teste de fumaça, publicação e Release |
| `Dockerfile` e `.dockerignore` | A imagem (multi-stage, não-root, com `HEALTHCHECK`) |
| `.github/dependabot.yml` | Atualizações semanais de dependências |
| `.github/workflows/codeql.yml` | Análise estática do GitHub (opcional) |

**Não copie**, porque pertencem ao CD e à VM deste repositório: `.github/workflows/cd.yml`,
`.github/workflows/infra-lint.yml`, a pasta `infra/`, `.github/actionlint.yaml` e
`requirements-infra.txt`. A linha `infra` do `.dockerignore` pode ser apagada.

Passos:

1. Copie os arquivos da tabela para o seu repositório.
2. Ajuste o que é específico de linguagem (seção 5) e as variáveis no topo do `ci.yml`.
3. Abra um pull request e veja o pipeline rodar.
4. Faça as configurações do GitHub da seção 6, que **não vêm junto** com a cópia dos arquivos.

Se não for marcar versões (`v1.0.0`), apague também o job `release` do `ci.yml`.

### 4.2 Repositório template

Em *Settings > General*, marque **Template repository**. Depois, qualquer pessoa cria um projeto
novo a partir dele com o botão *Use this template*. As configurações da seção 6 continuam
sendo feitas em cada repositório novo.

### 4.3 Workflow reutilizável

O GitHub Actions permite que os passos comuns (build, scan e publicação) fiquem em um repositório
central e sejam chamados por outros com `uses:` e `workflow_call`. Uma correção feita no
repositório central vale para todos os projetos. Compensa quando há muitos projetos.

## 5. O que adaptar por linguagem

O desenho do pipeline é o mesmo; mudam as ferramentas.

| Parte | Neste projeto (Python) | O que trocar em outra linguagem |
|---|---|---|
| Lint | `ruff check .` | O linter da sua linguagem |
| Testes | `pytest` | O executor de testes da sua linguagem |
| Instalação de dependências | `pip install -r requirements-dev.txt` | O gerenciador de pacotes da sua linguagem |
| Cache do setup | `actions/setup-python` com `cache: pip` | A action de setup equivalente |
| Dockerfile | `python:3.12-slim`, venv, `uvicorn` | Imagem base, instalação e comando de início |
| `HEALTHCHECK` | Consulta `GET /health` | Um endpoint de saúde da sua aplicação |
| Teste de fumaça | Variáveis `APP_PORT`, `HEALTH_PATH` e `VERSION_PATH` no topo do `ci.yml` | A porta e os caminhos da sua aplicação |
| Versão na imagem | `build-arg APP_VERSION` (o commit), exposta em `/version` como `{"version": "<commit>"}` | Se a sua aplicação não expõe a versão, remova a conferência de versão do passo de fumaça |

Mantenha o que não depende de linguagem: dois estágios no Dockerfile, usuário não-root,
`permissions` mínimas, scan antes de publicar e publicação só em push na `main`.

## 6. Configurações do GitHub que não vêm na cópia

Estas configurações vivem no GitHub, não em arquivos. É preciso refazê-las em cada repositório:

- [ ] **Branch protection na `main`**: bloquear push direto e exigir os checks `lint`, `test` e
      `build` verdes antes do merge. O check `Lint de infraestrutura` só existe se você usar o
      `infra-lint.yml` deste repositório.
- [ ] **Escrita no GHCR**: o job `build` já declara `packages: write`, mas em repositórios de
      organização pode ser preciso liberar isso em *Settings > Actions > General > Workflow permissions*.
- [ ] **Visibilidade do pacote**: a primeira imagem publicada nasce privada. Para qualquer pessoa
      baixar sem login, mude a visibilidade em *Packages*.
- [ ] **Dependabot**: o arquivo `dependabot.yml` basta, mas confira se o recurso está ativo no
      repositório.
- [ ] **Environments** (`staging` e `production`), quando o CD for adotado.
- [ ] **Badge e links do README**: trocar os que apontam para este repositório.

Não há segredos para configurar: a publicação usa o `GITHUB_TOKEN` do próprio repositório.

## 7. Checklist de adoção

1. [ ] Conferi os pré-requisitos da seção 3.
2. [ ] Copiei só os arquivos do CI da seção 4.1 (ou usei o template).
3. [ ] Troquei lint, testes e instalação de dependências pelos da minha linguagem.
4. [ ] Adaptei o Dockerfile, o `HEALTHCHECK` e as variáveis do teste de fumaça.
5. [ ] Abri um PR de teste e o pipeline rodou até o fim.
6. [ ] Fiz as configurações do GitHub da seção 6.
7. [ ] Confirmei que o PR **não** publica imagem e que o push na `main` publica.
8. [ ] Atualizei o README do meu projeto.

## 8. Problemas comuns

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| Job `build` falha ao publicar com erro de permissão | Escrita no GHCR bloqueada | Revisar *Workflow permissions* (seção 6) |
| O Trivy reprova a imagem | Falha `HIGH` ou `CRITICAL` com correção disponível | Atualizar a dependência ou a imagem base e rodar de novo |
| O scan reprovou sem eu ter mexido em nada | Surgiu uma falha nova na imagem base | Reconstruir a imagem; o `apt-get upgrade` do Dockerfile pega patches novos |
| A imagem não aparece em *Packages* | Push em PR ou job reprovado | Só a `main` publica, e só depois do scan aprovado |
| O job `build` falha ao enviar o relatório para a aba Security ou ao atestar a imagem | Repositório privado sem esses recursos no plano | Use um repositório público ou remova esses passos |
| O teste de fumaça falha | Porta ou caminhos diferentes, ou a aplicação não expõe a versão | Ajustar `APP_PORT`, `HEALTH_PATH` e `VERSION_PATH` no `ci.yml` |
| O `HEALTHCHECK` marca `unhealthy` | A aplicação não tem `/health` ou usa outra porta | Ajustar o endpoint e a porta no Dockerfile |
| O Dependabot não abre PRs | Recurso desativado ou `directory` incorreto | Conferir o `dependabot.yml` e as configurações do repositório |

## 9. Limites a ter em mente

- **O pipeline não substitui bons testes.** Ele roda o que você escreveu. Neste repositório a
  API é mínima de propósito e os testes são básicos; num projeto real eles precisam acompanhar a
  complexidade da aplicação.
- **O scan só encontra falhas já conhecidas** e ignora as que ainda não têm correção publicada
  (`ignore-unfixed`).
- **O CD depende de onde você vai publicar.** Este repositório faz o deploy numa VM local com um
  self-hosted runner (veja `infra/` e o `cd.yml`). Para outro destino, como um servidor ou a nuvem,
  o CI continua igual e só o CD muda.

## 10. Licença e atribuição

O projeto usa a licença **MIT**: você pode copiar, modificar e usar, inclusive comercialmente,
desde que mantenha o aviso de copyright e a licença junto com o que copiar. Veja o arquivo
[LICENSE](../LICENSE).

## 11. Contribuindo de volta

Melhorias são bem-vindas. Abra um pull request: o mesmo pipeline que você está adotando valida a
sua contribuição (`lint`, `test`, `build` e o lint de infraestrutura precisam estar verdes).
