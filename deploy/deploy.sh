#!/usr/bin/env bash
# =============================================================================
# Script de despliegue de BC4 en el servidor. Lo llama el workflow de CD por SSH:
#
#   bash /home/deployer/bc4/deploy.sh <etiqueta>     (etiqueta = sha corto del commit)
#
# Tambien sirve a mano, por ejemplo para volver a una version anterior:
#
#   bash ~/bc4/deploy.sh 1a2b3c4
#
# Pasos: descarga la imagen, recrea solo lo que cambio (app y Dozzle) y espera a que la app
# responda UP. Si no levanta, muestra los logs y termina con error, asi el job
# de GitHub Actions queda en rojo.
# =============================================================================
set -euo pipefail

# Se ejecuta por SSH desde cualquier carpeta: trabajar siempre junto al script.
cd "$(dirname "$(readlink -f "$0")")"

# Docker rootless: 'deployer' tiene su propio daemon, aislado del Docker del sistema
# (el servidor es compartido). La sesion SSH de Actions no lee ~/.bashrc, asi que el
# socket se fija aqui. Si no existe (Docker normal), se usa el daemon por defecto.
SOCKET_ROOTLESS="/run/user/$(id -u)/docker.sock"
if [[ -z "${DOCKER_HOST:-}" && -S "$SOCKET_ROOTLESS" ]]; then
  export DOCKER_HOST="unix://$SOCKET_ROOTLESS"
fi
# Socket que Dozzle monta para leer los logs: el del mismo daemon que corre BC4.
export DOCKER_SOCK="${DOCKER_HOST#unix://}"
DOCKER_SOCK="${DOCKER_SOCK:-/var/run/docker.sock}"

export IMAGE_TAG="${1:-${IMAGE_TAG:-latest}}"
export DEPLOYED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
COMPOSE=(docker compose -f docker-compose.prod.yml)

if [[ ! -f .env ]]; then
  echo "ERROR: falta $(pwd)/.env (copiar desde .env.example)" >&2
  exit 1
fi

echo "==> Desplegando ms-production-packaging:${IMAGE_TAG}"
"${COMPOSE[@]}" pull app
"${COMPOSE[@]}" up -d --remove-orphans

echo "==> Esperando a que la app este sana"
estado="starting"
for _ in $(seq 1 36); do   # 36 x 5 s = 3 min como maximo
  contenedor="$("${COMPOSE[@]}" ps -q app)"
  estado="$(docker inspect -f '{{.State.Health.Status}}' "$contenedor" 2>/dev/null || echo starting)"
  [[ "$estado" == "healthy" || "$estado" == "unhealthy" ]] && break
  sleep 5
done

if [[ "$estado" != "healthy" ]]; then
  echo "ERROR: la app quedo en estado '${estado}'. Ultimos logs:" >&2
  "${COMPOSE[@]}" logs --tail 80 app >&2
  exit 1
fi

echo "${IMAGE_TAG} ${DEPLOYED_AT}" > .ultimo-despliegue

# El monitoreo no bloquea el release, pero si Dozzle no esta corriendo se avisa.
dozzle="$("${COMPOSE[@]}" ps -q dozzle)"
if [[ -z "$dozzle" || "$(docker inspect -f '{{.State.Running}}' "$dozzle")" != "true" ]]; then
  echo "AVISO: Dozzle (monitoreo de logs) no esta corriendo" >&2
fi

# Limpieza SOLO de las imagenes de BC4 (el servidor es compartido: nada de prune global).
# Quedan las 3 mas recientes para un rollback; la que esta en uso no se puede borrar.
IMAGE_NAME="${IMAGE_NAME:-luisstrongest/ms-production-packaging}"
docker images "$IMAGE_NAME" --format '{{.ID}}' | awk '!visto[$0]++' | tail -n +4 \
  | xargs -r docker rmi > /dev/null 2>&1 || true

echo "==> OK: version ${IMAGE_TAG} corriendo"
"${COMPOSE[@]}" ps
