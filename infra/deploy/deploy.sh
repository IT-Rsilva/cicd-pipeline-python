#!/usr/bin/env bash
# Uso: deploy.sh <staging|production> <sha-xxxxxxx|latest> [commit-esperado]
# Em caso de falha, restaura o container anterior e sai com erro.
set -euo pipefail

IMAGE_REPO="ghcr.io/it-rsilva/cicd-pipeline-python"
# Só no IP privado: o Docker ignora o ufw nas portas publicadas.
BIND_IP="${BIND_IP:-192.168.56.10}"
HEALTH_TRIES=30   # tentativas a cada 2 s (até 1 min)

log() { echo "[deploy] $*"; }
fail() { echo "[deploy] ERRO: $*" >&2; exit 1; }

summary() {
  [[ -n "${GITHUB_STEP_SUMMARY:-}" ]] || return 0
  {
    echo "## Deploy em \`$ENVIRONMENT\`"
    echo
    echo "| Item | Valor |"
    echo "|---|---|"
    echo "| Resultado | $1 |"
    echo "| Imagem | \`$IMAGE\` |"
    echo "| Versão anterior | \`${PREVIOUS_IMAGE:-nenhuma}\` |"
    echo "| URL | $URL |"
    [[ -z "${2:-}" ]] || echo "| Detalhe | $2 |"
  } >> "$GITHUB_STEP_SUMMARY"
}

ENVIRONMENT="${1:-}"
IMAGE_TAG="${2:-}"
EXPECTED_VERSION="${3:-}"

case "$ENVIRONMENT" in
  staging)    PORT=8001 ;;
  production) PORT=8000 ;;
  *) fail "ambiente inválido: '$ENVIRONMENT' (use staging ou production)" ;;
esac

[[ "$IMAGE_TAG" =~ ^(sha-[0-9a-f]{7}|latest)$ ]] || fail "tag inválida: '$IMAGE_TAG'"
[[ -z "$EXPECTED_VERSION" || "$EXPECTED_VERSION" =~ ^[0-9a-f]{40}$ ]] || fail "versão esperada inválida"

NAME="cicd-api-$ENVIRONMENT"
IMAGE="$IMAGE_REPO:$IMAGE_TAG"
URL="http://$BIND_IP:$PORT"

run_container() {
  docker run -d \
    --name "$NAME" \
    --restart unless-stopped \
    --publish "$BIND_IP:$PORT:8000" \
    --read-only --tmpfs /tmp \
    --cap-drop ALL \
    --security-opt no-new-privileges \
    --memory 256m --cpus 0.5 \
    --label "cicd.environment=$ENVIRONMENT" \
    "$1" >/dev/null
}

healthy() {
  local i
  for ((i = 1; i <= HEALTH_TRIES; i++)); do
    if curl -fsS --max-time 2 "$URL/health" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  return 1
}

log "ambiente=$ENVIRONMENT imagem=$IMAGE url=$URL"
docker pull --quiet "$IMAGE" >/dev/null

PREVIOUS_IMAGE=""
if docker container inspect "$NAME" >/dev/null 2>&1; then
  PREVIOUS_IMAGE="$(docker container inspect --format '{{.Config.Image}}' "$NAME")"
  log "versão atual: $PREVIOUS_IMAGE"
  docker rm -f "$NAME" >/dev/null
fi

run_container "$IMAGE"

problem=""
if ! healthy; then
  problem="a API não respondeu em $URL/health"
elif [[ -n "$EXPECTED_VERSION" ]]; then
  actual="$(curl -fsS --max-time 2 "$URL/version" | sed -n 's/.*"version" *: *"\([^"]*\)".*/\1/p')"
  [[ "$actual" == "$EXPECTED_VERSION" ]] || problem="versão no ar '$actual' difere da esperada '$EXPECTED_VERSION'"
fi

if [[ -z "$problem" ]]; then
  log "OK: $IMAGE no ar em $URL"
  summary "✅ no ar"
  docker image prune -f >/dev/null
  exit 0
fi

log "FALHA: $problem"
log "últimas linhas do log do container novo:"
docker logs --tail 30 "$NAME" 2>&1 | sed 's/^/    /' || true
docker rm -f "$NAME" >/dev/null

if [[ -n "$PREVIOUS_IMAGE" ]]; then
  log "rollback: restaurando $PREVIOUS_IMAGE"
  run_container "$PREVIOUS_IMAGE"
  if healthy; then
    log "rollback concluído: $PREVIOUS_IMAGE de volta no ar"
    summary "❌ falhou, ↩️ rollback concluído" "$problem"
  else
    log "ATENÇÃO: o rollback também não respondeu ao health check"
    summary "❌ falhou, ⚠️ rollback sem resposta" "$problem"
  fi
else
  log "não havia versão anterior para restaurar"
  summary "❌ falhou, sem versão anterior" "$problem"
fi
exit 1
