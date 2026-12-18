# cicd-pipeline-python

[![CI](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/github/license/IT-Rsilva/cicd-pipeline-python)](LICENSE)
![Python 3.12](https://img.shields.io/badge/python-3.12-blue)

Pipeline de CI/CD de portfólio no **GitHub Actions** para uma API mínima em Python (FastAPI).
A API é simples de propósito: o foco do projeto é o pipeline em volta dela, com lint, testes,
build de imagem Docker, scan de segurança e publicação no registry.

## Arquitetura do pipeline

```mermaid
flowchart LR
    dev["Desenvolvedor"] -->|"abre PR / push na main"| gh["GitHub Actions"]
    gh --> lint["Lint - ruff"]
    gh --> test["Testes - pytest e cobertura"]
    lint --> build
    test --> build

    subgraph build["Job build"]
        b1["Build da imagem Docker"] --> b2["Scan Trivy - HIGH e CRITICAL"]
        b2 -->|"aprovada"| b3{"push na main?"}
        b3 -->|"sim"| b4["Login e push no GHCR"]
        b3 -->|"nao, e um PR"| b5["Termina sem publicar"]
    end

    b4 --> ghcr[("ghcr.io")]
    ghcr -.->|"roadmap"| cd["CD na VM Ubuntu"]
```

A regra central: **a imagem só é publicada depois de passar no scan**, e somente em push na `main`.
Em pull request o pipeline constrói e escaneia, mas nunca publica.

## Stack

| Parte | Ferramenta |
|---|---|
| Linguagem | Python 3.12 |
| API | FastAPI + uvicorn |
| Lint | ruff |
| Testes | pytest + pytest-cov |
| CI/CD | GitHub Actions (runners `ubuntu-latest`) |
| Imagem | Docker multi-stage (`python:3.12-slim`) |
| Scan de segurança | Trivy |
| Registry | GHCR (`ghcr.io`) |
| Dependências | Dependabot |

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

Com Docker, dá para usar a imagem já publicada, sem instalar nada:

```bash
docker run --rm -p 8000:8000 ghcr.io/it-rsilva/cicd-pipeline-python:latest
```

A documentação interativa da API fica em `http://127.0.0.1:8000/docs`.

## Como funciona o pipeline

O workflow [`ci.yml`](.github/workflows/ci.yml) roda em todo **pull request** e em todo **push na `main`**.

| Job | O que faz |
|---|---|
| `lint` | Roda o `ruff check .` |
| `test` | Roda o `pytest` com relatório de cobertura |
| `build` | Só começa se `lint` e `test` passarem (`needs`). Constrói a imagem, escaneia com o Trivy e, se aprovada e em push na `main`, publica no GHCR. |

Decisões de projeto que valem destacar:

- **Scan antes de publicar.** O Trivy falha o job se achar vulnerabilidade `HIGH` ou `CRITICAL`.
  Uma imagem reprovada nunca chega ao registry. Falhas ainda sem correção publicada pelo fornecedor
  são ignoradas (`ignore-unfixed`), pois não há o que fazer além de esperar.
- **Publica o que foi escaneado.** A imagem enviada ao GHCR é exatamente a que o Trivy analisou,
  sem uma segunda construção no meio.
- **Imagem base sempre atualizada.** O estágio final roda `apt-get upgrade` sem usar cache, para
  incorporar os patches de segurança do Debian que a imagem base ainda não tem.
- **Imagem enxuta e segura.** Build multi-stage, execução com usuário sem privilégios (não-root)
  e `HEALTHCHECK` no endpoint `/health`.
- **Permissões mínimas.** O workflow tem só `contents: read`. Apenas o job `build` recebe
  `packages: write`, e usa o `GITHUB_TOKEN` (sem secrets no repositório).
- **Versões fixadas.** Dependências Python em versões exatas. Actions em tag de versão maior
  (por exemplo `@v7`), e a action do Trivy fixada pelo hash do commit.

### Tags da imagem

| Tag | Quando |
|---|---|
| `latest` | Último build da `main` |
| `sha-<commit>` | Todo build publicado, rastreável até o commit |

## Reutilizar em outros projetos

Quer levar este pipeline para o seu projeto? O [Playbook de reaproveitamento](docs/PLAYBOOK.md)
explica por que adotar, três formas de reaproveitar, o que adaptar por linguagem, as
configurações do GitHub que não vêm na cópia e um checklist de adoção.

## Governança do repositório

- **Branch protection na `main`:** push direto bloqueado. Toda mudança entra por pull request,
  com os três checks do CI (`lint`, `test`, `build`) verdes e a branch atualizada.
- **Dependabot:** atualizações semanais para `pip`, `github-actions` e `docker`. Cada PR passa pelo
  mesmo CI antes de ser aceito.
- **Environments:** `staging` e `production` já criados (o `production` restrito à branch `main`),
  prontos para o CD, mas ainda sem uso.
- **Commits:** padrão [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`, `ci:`, `docs:`, `chore:`).

## Estrutura do projeto

```
cicd-pipeline-python/
├── .github/
│   ├── workflows/
│   │   └── ci.yml          # pipeline de CI
│   └── dependabot.yml      # atualização automática de dependências
├── app/
│   ├── __init__.py
│   └── main.py             # API FastAPI
├── tests/
│   ├── __init__.py
│   └── test_main.py
├── Dockerfile              # multi-stage, não-root, com HEALTHCHECK
├── .dockerignore
├── pyproject.toml          # configuração do ruff e do pytest
├── requirements.txt        # dependências de produção
└── requirements-dev.txt    # dependências de desenvolvimento e testes
```

## Roadmap

- [x] API mínima com testes
- [x] CI: lint, testes e build da imagem
- [x] Scan de segurança com Trivy
- [x] Publicação no GHCR
- [x] Branch protection, environments e Dependabot
- [ ] Provisionamento de uma VM Ubuntu local (Vagrant, VirtualBox e Ansible)
- [ ] Self-hosted runner na VM
- [ ] Workflow de **CD**: deploy da imagem do GHCR na VM, com aprovação manual no `production`
- [ ] Infraestrutura como código e nuvem (Terraform)

## Licença

Distribuído sob a licença MIT. Veja o arquivo [LICENSE](LICENSE).
