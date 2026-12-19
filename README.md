# cicd-pipeline-python

[![CI](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/ci.yml)
[![CD](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/cd.yml/badge.svg)](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/cd.yml)
[![CodeQL](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/codeql.yml/badge.svg?branch=main)](https://github.com/IT-Rsilva/cicd-pipeline-python/actions/workflows/codeql.yml)
[![License: MIT](https://img.shields.io/github/license/IT-Rsilva/cicd-pipeline-python)](LICENSE)
![Python 3.12](https://img.shields.io/badge/python-3.12-blue)

Pipeline de CI/CD no GitHub Actions para uma API mínima em Python (FastAPI), do pull request até
a produção.

- **CI:** lint, testes, lint de infraestrutura, CodeQL, build da imagem Docker, scan com Trivy,
  teste de fumaça, publicação no GHCR e procedência e SBOM assinados.
- **CD:** deploy numa VM Ubuntu local (Vagrant, VirtualBox e Ansible) por um self-hosted runner:
  `staging` automático, `production` com aprovação manual, health check e rollback automático.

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

- Pull requests constroem, escaneiam e testam a imagem, mas nunca publicam.
- A imagem publicada é a mesma que foi escaneada e testada, e o deploy usa a tag do commit testado.
- `production` só recebe deploy com aprovação.

## Stack

| Parte | Ferramenta |
|---|---|
| API | Python 3.12, FastAPI, uvicorn |
| Lint e testes | ruff, pytest, pytest-cov |
| CI/CD | GitHub Actions (runners do GitHub no CI, self-hosted runner no CD) |
| Imagem | Docker multi-stage (`python:3.12-slim`), não-root, sem `pip` |
| Segurança | Trivy, CodeQL, atestações do GitHub (SLSA provenance e SBOM CycloneDX) |
| Lint de infraestrutura | actionlint, shellcheck, ansible-lint |
| Registry | GHCR |
| VM de CD | Ubuntu 24.04, VirtualBox 7.2, Vagrant 2.4, Ansible |
| Dependências | Dependabot |

## Endpoints

| Método | Rota | Resposta |
|---|---|---|
| GET | `/` | Mensagem simples |
| GET | `/health` | `{"status": "ok"}` |
| GET | `/version` | Valor de `APP_VERSION` (padrão `dev`); na imagem publicada, o hash do commit |

## Rodar localmente

Requer Python 3.12.

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
ruff check .
pytest
uvicorn app.main:app --reload    # http://127.0.0.1:8000/docs
```

No Linux ou macOS: `python3.12 -m venv .venv` e `source .venv/bin/activate`.

Ou com a imagem publicada:

```bash
docker run --rm -p 8000:8000 ghcr.io/it-rsilva/cicd-pipeline-python:latest
```

Para verificar a procedência da imagem:

```bash
gh attestation verify oci://ghcr.io/it-rsilva/cicd-pipeline-python:latest --repo IT-Rsilva/cicd-pipeline-python
```

## Pipeline

### CI ([`ci.yml`](.github/workflows/ci.yml))

Roda em pull requests, em push na `main` e em tags `v*`.

| Job | O que faz |
|---|---|
| `lint` | `ruff check .` |
| `test` | `pytest` com cobertura |
| `build` | Build, scan do Trivy (reprova `HIGH`/`CRITICAL`, relatório na aba Security) e teste de fumaça; em push na `main` ou tag, publica no GHCR e assina procedência e SBOM |
| `release` | Em tags `v*`, cria a Release |

O CI não depende do CD nem da infraestrutura e pode ser reaproveitado sozinho (veja o
[Playbook](docs/PLAYBOOK.md)). Os demais workflows:

- [`codeql.yml`](.github/workflows/codeql.yml): análise estática do código Python e dos workflows.
- [`infra-lint.yml`](.github/workflows/infra-lint.yml): `actionlint`, `shellcheck` e `ansible-lint`
  na infraestrutura deste repositório.

### CD ([`cd.yml`](.github/workflows/cd.yml))

1. Disparado quando o CI passa num push na `main`, ou manualmente com uma tag já publicada
   (que também serve de rollback).
2. O runner da VM executa o [`deploy.sh`](infra/deploy/deploy.sh) em `staging`: troca o container
   e confere `/health` e a versão no ar. Se falhar, restaura a versão anterior.
3. `production` espera a aprovação manual e repete o processo.

Os containers rodam com sistema de arquivos somente leitura, sem capacidades extras, com limite
de memória e CPU, e com a porta publicada só no IP privado da VM.

### Tags da imagem

| Tag | Quando |
|---|---|
| `sha-<commit>` | Todo build publicado |
| `latest` | Último build da `main` |
| `X.Y.Z`, `X.Y` | Tag `vX.Y.Z` |

## VM de CD

- [`infra/vagrant`](infra/vagrant/README.md): a VM (Ubuntu 24.04, 1 vCPU, 2 GB, IP `192.168.56.10`).
- [`infra/ansible`](infra/ansible/README.md): papéis `base`, `docker` e `runner`.
- [`infra/deploy/deploy.sh`](infra/deploy/deploy.sh): deploy com health check e rollback.

```powershell
cd infra/vagrant
vagrant up
```

## Segurança

- Sem secrets no repositório: o CI usa o `GITHUB_TOKEN` e a VM não guarda credenciais do registry.
- Permissões mínimas nos workflows; escrita só nos jobs que precisam.
- Versões fixadas: dependências Python, actions por versão maior, Trivy e runner por hash.
- Entradas do disparo manual validadas, nunca interpoladas direto no shell.
- O self-hosted runner é usado só pelo CD, a partir da `main`; workflows de PRs de fork exigem aprovação.
- Na VM: firewall negando entrada por padrão, SSH só com chave, runner sem `sudo`.

## Governança

- `main` protegida: só por pull request, com `lint`, `test`, `infra-lint` e `build` verdes.
- Environments `staging` (automático) e `production` (aprovação manual, só da `main`).
- Dependabot semanal para pip, GitHub Actions e Docker.
- Commits no padrão [Conventional Commits](https://www.conventionalcommits.org/).

## Reutilizar em outros projetos

O [Playbook de reaproveitamento](docs/PLAYBOOK.md) explica como levar **só o CI** para outro
projeto: quais arquivos copiar, o que adaptar por linguagem, as configurações do GitHub que não
vêm na cópia e um checklist de adoção.

## Estrutura

```
cicd-pipeline-python/
├── .github/
│   ├── workflows/          # ci.yml, cd.yml, codeql.yml, infra-lint.yml
│   ├── actionlint.yaml
│   └── dependabot.yml
├── app/                    # API FastAPI
├── tests/
├── infra/
│   ├── vagrant/            # VM
│   ├── ansible/            # provisionamento
│   └── deploy/deploy.sh
├── docs/PLAYBOOK.md
├── Dockerfile
├── pyproject.toml
├── requirements.txt
├── requirements-dev.txt
└── requirements-infra.txt
```

## Roadmap

- [x] API, CI, scan e publicação no GHCR
- [x] Branch protection, environments e Dependabot
- [x] VM com Vagrant e Ansible, self-hosted runner e CD com aprovação e rollback
- [x] CodeQL, Trivy na aba Security, procedência e SBOM assinados, Releases
- [ ] Observabilidade (`/metrics` e painel)
- [ ] Hooks de pre-commit
- [ ] Infraestrutura na nuvem com Terraform

## Licença

MIT. Veja [LICENSE](LICENSE).
