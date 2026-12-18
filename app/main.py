import os

from fastapi import FastAPI

app = FastAPI(title="cicd-pipeline-python")


@app.get("/")
def root() -> dict[str, str]:
    return {"message": "Olá! API do pipeline CI/CD no ar."}


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/version")
def version() -> dict[str, str]:
    return {"version": os.getenv("APP_VERSION", "dev")}
