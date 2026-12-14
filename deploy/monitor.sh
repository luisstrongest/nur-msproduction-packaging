#!/usr/bin/env bash
# =============================================================================
# Monitoreo post-release de BC4. Lo llama el workflow Release por SSH justo despues
# de deploy.sh, y tambien sirve a mano en el servidor:
#
#   bash ~/bc4/monitor.sh [segundos]      (por defecto 60)
#
# Observa la app durante N segundos y reporta:
#   - estado y health de cada contenedor del proyecto (app, db, dozzle)
#   - reinicios de la app durante la ventana (un crash loop se ve aqui)
#   - consumo de CPU y memoria (docker stats)
#   - /actuator/health desde el propio servidor
#   - lineas ERROR del log desde el arranque, y los ultimos logs
#
# Termina con error si la app no esta healthy, se reinicio o logueo ERROR: asi el job
# de GitHub Actions queda en rojo. Para seguir los logs en vivo: Dozzle (ver
# docs/monitoreo.md).
# =============================================================================
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

# Mismo daemon rootless que usa deploy.sh.
SOCKET_ROOTLESS="/run/user/$(id -u)/docker.sock"
if [[ -z "${DOCKER_HOST:-}" && -S "$SOCKET_ROOTLESS" ]]; then
  export DOCKER_HOST="unix://$SOCKET_ROOTLESS"
fi
# Las variables que interpola el compose (los valores reales no importan para leer estado).
export IMAGE_TAG="$(cut -d' ' -f1 .ultimo-despliegue 2>/dev/null || echo latest)"
export DOCKER_SOCK="${DOCKER_HOST#unix://}"
COMPOSE=(docker compose -f docker-compose.prod.yml)

VENTANA="${1:-60}"
APP_PORT="$(grep -E '^APP_PORT=' .env 2>/dev/null | cut -d= -f2 || true)"
APP_PORT="${APP_PORT:-8082}"
problemas=0

app="$("${COMPOSE[@]}" ps -q app)"
if [[ -z "$app" ]]; then
  echo "ERROR: el contenedor 'app' no esta corriendo"
  exit 1
fi
reinicios_antes="$(docker inspect -f '{{.RestartCount}}' "$app")"
inicio="$(docker inspect -f '{{.State.StartedAt}}' "$app")"

echo "== Monitoreo de BC4 - version ${IMAGE_TAG} - $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo "== Observando ${VENTANA} s..."
sleep "$VENTANA"

echo
echo "== Contenedores"
"${COMPOSE[@]}" ps --format 'table {{.Service}}\t{{.Image}}\t{{.Status}}'

echo
echo "== Consumo (docker stats)"
docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}' \
  $("${COMPOSE[@]}" ps -q) || echo "(docker stats no disponible en este daemon)"

echo
echo "== Health de la app"
salud="$(docker inspect -f '{{.State.Health.Status}}' "$app")"
reinicios="$(docker inspect -f '{{.RestartCount}}' "$app")"
echo "docker health: ${salud} | reinicios en la ventana: $((reinicios - reinicios_antes))"
if respuesta="$(curl -fsS --max-time 5 "http://localhost:${APP_PORT}/actuator/health")"; then
  echo "/actuator/health: ${respuesta}"
else
  echo "/actuator/health: sin respuesta"
  problemas=1
fi
[[ "$salud" == "healthy" ]] || problemas=1
[[ "$reinicios" == "$reinicios_antes" ]] || problemas=1

echo
echo "== Errores en el log desde el arranque (${inicio})"
errores="$("${COMPOSE[@]}" logs --no-color --since "$inicio" app 2>&1 | grep -cE '\bERROR\b' || true)"
echo "lineas ERROR: ${errores}"
if [[ "$errores" -gt 0 ]]; then
  "${COMPOSE[@]}" logs --no-color --since "$inicio" app 2>&1 | grep -E '\bERROR\b' | tail -n 10
  problemas=1
fi

echo
echo "== Ultimas 25 lineas del log de la app"
"${COMPOSE[@]}" logs --no-color --tail 25 app 2>&1

echo
if [[ "$problemas" -ne 0 ]]; then
  echo "RESULTADO: PROBLEMAS DETECTADOS"
  exit 1
fi
echo "RESULTADO: OK"
