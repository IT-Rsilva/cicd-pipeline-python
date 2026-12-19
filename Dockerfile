# syntax=docker/dockerfile:1

# ---------- Estágio 1: builder ----------
# Instala as dependências num virtualenv. Ferramentas de build, o pip e o seu
# cache ficam neste estágio e não chegam à imagem final.
FROM python:3.12-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

WORKDIR /build
# Copiar só o requirements primeiro aproveita o cache de camadas:
# se o código mudar mas as dependências não, esta etapa não roda de novo.
COPY requirements.txt .
# Depois de instalar as dependências, o pip sai do virtualenv: ele só é
# necessário no build e não deve ir para a imagem final (tem CVEs próprias).
RUN pip install -r requirements.txt \
    && pip uninstall -y pip


# ---------- Estágio 2: runtime ----------
# Imagem final: só o Python, o virtualenv pronto e o código da aplicação.
FROM python:3.12-slim AS runtime

# Versão exibida em GET /version. O CI passa o hash do commit.
ARG APP_VERSION=dev

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    APP_VERSION=${APP_VERSION}

# A imagem base pode estar atrasada em relação aos patches de segurança do
# Debian. Atualizar aqui garante as correções já publicadas (libc, openssl...).
# O pip da imagem base também sai: a aplicação não instala nada em produção.
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/* \
    && /usr/local/bin/python -m pip uninstall -y pip

# Usuário sem privilégios: se a aplicação for comprometida, o invasor
# não tem acesso de root dentro do container.
RUN groupadd --system --gid 10001 app \
    && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app

WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY app ./app

USER app
EXPOSE 8000

# Usa o próprio Python para consultar /health (a imagem slim não tem curl).
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2)"]

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
