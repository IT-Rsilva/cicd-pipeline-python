# cicd-pipeline-python

[![CI](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/ci.yml)
[![CD](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/cd.yml/badge.svg)](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/cd.yml)
[![CodeQL](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/codeql.yml/badge.svg?branch=main)](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/codeql.yml)
[![License: MIT](https://img.shields.io/github/license/IT-Rsilva/cicd-pipeline-python)](LICENSE)
![Python 3.12](https://img.shields.io/badge/python-3.12-blue)

Pipeline de **CI/CD** de portfólio no **GitHub Actions** para uma API mínima em Python (FastAPI).
A API é simples de propósito: o foco é o caminho completo em volta dela, do pull request até a
produção.

- **CI:** lint, testes, lint de infraestrutura, análise estática (CodeQL), build da imagem Docker,
  scan de vulnerabilidades, teste de fumaça, publicação no GHCR e **procedência e SBOM assinados**.
- **CD:** deploy automático numa **VM Ubuntu local** (Vagrant, VirtualBox e Ansible) por um
  **self-hosted runner**: `staging` sozinho, `production` com **aprovação manual**, health check e
  **rollback automático**.

## Arquitetura

```mermaid
flowchart TD
    dev["Desenvolvedor"] -->|"pull request"| checks

    subgraph CI["CI: GitHub Actions, runners do GitHub"]
        checks["Lint ruff, testes, lint de infra e CodeQL"] --> build["Build da imagem Docker"]
        build --> scan["Scan Trivy: reprova HIGH e CRITICAL"]
        scan --> smoke["Teste de fumaça: /health e /version"]
        smoke -->|"merge na main"| publish["Publica no GHCR e assina procedência e SBOM"]
    end

    publish --> ghcr[("ghcr.io")]
    publish -->|"CI verde dispara o CD"| runner

    subgraph VM["VM Ubuntu local: Vagrant + Ansible"]
        runner["Self-hosted runner"] --> stg["staging :8001"]
        stg -->|"aprovação manual"| prd["production :8000"]
    end

    ghcr -.->|"docker pull"| runner
```

Regras centrais:

- **Nada é publicado sem passar no scan e no teste de fumaça.** Em pull request o pipeline
  constrói, escaneia e testa a imagem, mas nunca publica.
- **O que foi verificado é o que vai para o registry e para a VM:** a imagem não é reconstruída
  entre o scan e a publicação, e o deploy usa exatamente a tag do commit que o CI testou.
- **Produção nunca recebe nada sem aprovação.** O environment `production` exige um revisor.

## Stack

| Parte | Ferramenta |
|---|---|
| API | Python 3.12, FastAPI, uvicorn |
| Lint e testes | ruff, pytest, pytest-cov |
| CI/CD | GitHub Actions (runners do GitHub no CI, self-hosted runner no CD) |
| Imagem | Docker multi-stage (`python:3.12-slim`), não-root, sem `pip` na imagem final |
| Segurança | Trivy, CodeQL, atestações do GitHub (SLSA provenance e SBOM CycloneDX) |
| Lint de infraestrutura | actionlint, shellcheck, ansible-lint |
| Registry | GHCR (`ghcr.io`) |
| VM de CD | Ubuntu 24.04, VirtualBox 7.2, Vagrant 2.4 |
| Provisionamento | Ansible (`ansible_local`, roda dentro da VM) |
| Dependências | Dependabot (pip, GitHub Actions, Docker) |

## Endpoints

| Método | Rota | Resposta |
|---|---|---|
| GET | `/` | Mensagem simples |
| GET | `/health` | `{"status": "ok"}` |
| GET | `/version` | Versão lida de `APP_VERSION` (padrão `dev`). Na imagem publicada, é o hash do commit. |

## Como rodar localmente

Requer Python 3.12. Comandos para o PowerShell (Windows):

```powershell
# 1. Criar e ativar o ambiente virtual
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1

# 2. Instalar as dependências
pip install -r requirements-dev.txt

# 3. Validar (os mesmos passos que o CI executa)
ruff check .
pytest

# 4. Subir a API em http://127.0.0.1:8000
uvicorn app.main:app --reload
```

No Linux ou macOS, troque a criação e a ativação do venv por `python3.12 -m venv .venv` e
`source .venv/bin/activate`. O restante é igual.

Com Docker, dá para usar a imagem publicada:

```bash
docker run --rm -p 8000:8000 ghcr.io/it-rsilva/cicd-pipeline-python:latest
```

A documentação interativa da API fica em `http://127.0.0.1:8000/docs`.

### Verificar a procedência da imagem

Cada imagem publicada tem uma atestação assinada pelo GitHub Actions dizendo qual workflow e
qual commit a produziram, e outra com o SBOM (lista de componentes):

```bash
gh attestation verify oci://ghcr.io/it-rsilva/cicd-pipeline-python:latest --repo IT-Rsilva/cicd-pipeline-python
```

## Como funciona o pipeline

### CI ([`ci.yml`](.github/workflows/ci.yml))

Roda em todo **pull request**, em todo **push na `main`** e em tags de versão (`v*`).

| Job | O que faz |
|---|---|
| `lint` | `ruff check .` |
| `test` | `pytest` com relatório de cobertura |
| `infra-lint` | `actionlint` (workflows), `shellcheck` (script de deploy) e `ansible-lint` (playbooks) |
| `build` | Constrói a imagem, envia o scan do Trivy para a aba Security, reprova `HIGH`/`CRITICAL`, roda o teste de fumaça e, em push na `main` ou tag, publica no GHCR (até 3 tentativas) e assina procedência e SBOM |
| `release` | Só em tags `v*`: cria a Release com as notas e os comandos para baixar e verificar a imagem |

O [`codeql.yml`](.github/workflows/codeql.yml) roda a análise estática do GitHub para o código
Python e para os próprios workflows (injeção de script, permissões excessivas), em PRs, na `main`
e semanalmente.

### CD ([`cd.yml`](.github/workflows/cd.yml))

1. Disparado quando o CI termina **com sucesso** num **push na `main`** (`workflow_run`). PRs e
   falhas não fazem deploy. Também pode ser disparado à mão, com qualquer tag já publicada, o que
   serve de **rollback manual**.
2. O self-hosted runner da VM executa o [`deploy.sh`](infra/deploy/deploy.sh) em `staging`:
   baixa a imagem, troca o container, confere `/health` e a versão no ar.
3. Se algo falhar, o script mostra o log do container novo e **restaura a versão anterior**.
4. `production` espera a **aprovação manual** e repete o processo.
5. Cada passo escreve um resumo na execução: imagem, versão anterior, URL e resultado.

O container roda endurecido: sistema de arquivos somente leitura, sem capacidades extras do
Linux, `no-new-privileges`, 256 MB de RAM, 0,5 CPU e porta publicada só no IP privado da VM.

### Tags da imagem

| Tag | Quando |
|---|---|
| `sha-<commit>` | Todo build publicado, rastreável até o commit |
| `latest` | Último build da `main` |
| `2.0.0`, `2.0` | Tag de versão `v2.0.0` |

## A VM de CD

A infraestrutura fica em [`infra/`](infra/):

- [`infra/vagrant`](infra/vagrant/README.md): a VM (Ubuntu 24.04, 1 vCPU, 2 GB, IP privado
  `192.168.56.10`).
- [`infra/ansible`](infra/ansible/README.md): papéis `base` (atualizações, firewall, relógio),
  `docker` e `runner`.
- [`infra/deploy`](infra/deploy/deploy.sh): o script de deploy com health check e rollback.

```powershell
cd infra/vagrant
vagrant up    # a primeira vez baixa a box e provisiona tudo
```

O registro do runner usa um token temporário que **nunca** vai para o repositório. Veja
[infra/ansible/README.md](infra/ansible/README.md).

## Segurança

- **Sem secrets no repositório:** o CI usa o `GITHUB_TOKEN`; a imagem é pública, então a VM não
  guarda nenhuma credencial do registry.
- **Permissões mínimas:** os workflows começam com `contents: read`; só os jobs que precisam
  ganham escrita (GHCR, aba Security, atestações).
- **Versões fixadas:** dependências Python exatas, actions por versão maior, Trivy e runner
  fixados por hash.
- **Entradas validadas:** tags informadas no disparo manual passam por regex e por variáveis de
  ambiente, nunca interpoladas direto no shell.
- **Self-hosted runner num repositório público:** usado só pelo CD, que roda a partir da `main`;
  workflows de PRs de fork exigem aprovação.
- **VM:** firewall negando toda entrada por padrão, SSH só com chave, runner com usuário próprio
  sem `sudo`.

## Governança do repositório

- **Branch protection na `main`:** push direto bloqueado. Toda mudança entra por pull request, com
  os checks `lint`, `test`, `infra-lint` e `build` verdes e a branch atualizada.
- **Environments:** `staging` (automático) e `production` (aprovação manual, só a partir da
  `main`).
- **Dependabot:** atualizações semanais para pip, GitHub Actions e Docker, ignorando saltos de
  versão do Python.
- **Commits:** padrão [Conventional Commits](https://www.conventionalcommits.org/).

## Lições aprendidas

Vários problemas só apareceram rodando de verdade: a VM travando com 2 vCPUs, o relógio
adiantado derrubando o runner, o notebook hibernando no meio de um deploy, a aba Security
revelando alertas que o scan escondia. Estão todos em
[docs/LICOES-APRENDIDAS.md](docs/LICOES-APRENDIDAS.md), com sintoma, causa e solução.

## Reutilizar em outros projetos

Quer levar este pipeline para o seu projeto? O [Playbook de reaproveitamento](docs/PLAYBOOK.md)
explica por que adotar, três formas de reaproveitar, o que adaptar por linguagem, as
configurações do GitHub que não vêm na cópia e um checklist de adoção.

## Estrutura do projeto

```
cicd-pipeline-python/
├── .github/
│   ├── workflows/
│   │   ├── ci.yml           # CI: lint, testes, build, scan, publicação e atestações
│   │   ├── cd.yml           # CD: staging e production na VM
│   │   └── codeql.yml       # análise estática
│   ├── actionlint.yaml      # rótulo do runner da VM para o actionlint
│   └── dependabot.yml
├── app/                     # API FastAPI
├── tests/
├── infra/
│   ├── vagrant/             # VM Ubuntu (Vagrantfile)
│   ├── ansible/             # papéis base, docker e runner
│   └── deploy/deploy.sh     # deploy com health check e rollback
├── docs/
│   ├── LICOES-APRENDIDAS.md
│   └── PLAYBOOK.md
├── Dockerfile               # multi-stage, não-root, HEALTHCHECK, sem pip
├── pyproject.toml           # configuração do ruff e do pytest
├── requirements.txt         # dependências de produção
├── requirements-dev.txt     # desenvolvimento e testes
└── requirements-infra.txt   # ferramentas de lint da infraestrutura
```

## Roadmap

- [x] API mínima com testes
- [x] CI: lint, testes, build, scan com Trivy e publicação no GHCR
- [x] Branch protection, environments e Dependabot
- [x] VM Ubuntu local provisionada com Vagrant e Ansible
- [x] Self-hosted runner na VM
- [x] CD: staging automático, production com aprovação, health check e rollback
- [x] Aba Security (CodeQL e Trivy), procedência e SBOM assinados, Releases versionadas
- [ ] Observabilidade: métricas (`/metrics`) e um painel
- [ ] Hooks de pre-commit para os mesmos checks do CI
- [ ] Infraestrutura na nuvem com Terraform, sem depender de uma máquina local ligada

## Licença

Distribuído sob a licença MIT. Veja o arquivo [LICENSE](LICENSE).
