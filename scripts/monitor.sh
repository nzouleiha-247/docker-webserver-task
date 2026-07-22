#!/usr/bin/env bash
#
# monitor.sh — polls the Beacon containers' health status and restarts
# any container that turns "unhealthy". Meant to run on the host
# (or a lightweight sidecar) alongside `docker compose up -d`.
#
# Usage: ./scripts/monitor.sh [interval_seconds]

set -euo pipefail

INTERVAL="${1:-15}"
CONTAINERS=("beacon-app" "beacon-proxy")

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

log "Starting health monitor (checking every ${INTERVAL}s)"

while true; do
  for name in "${CONTAINERS[@]}"; do
    if ! docker inspect "$name" >/dev/null 2>&1; then
      log "WARN  ${name} not found — is it running? (docker compose up -d)"
      continue
    fi

    status="$(docker inspect --format='{{.State.Health.Status}}' "$name" 2>/dev/null || echo "no-healthcheck")"
    running="$(docker inspect --format='{{.State.Running}}' "$name")"

    if [[ "$running" != "true" ]]; then
      log "ERROR ${name} is not running. Attempting restart..."
      docker start "$name" || log "ERROR failed to restart ${name}"
      continue
    fi

    case "$status" in
      healthy)
        log "OK    ${name} healthy"
        ;;
      unhealthy)
        log "ERROR ${name} unhealthy. Recent logs:"
        docker logs --tail 15 "$name" | sed 's/^/          /'
        log "ERROR Restarting ${name}..."
        docker restart "$name"
        ;;
      starting)
        log "INFO  ${name} still starting (within start-period)"
        ;;
      *)
        log "INFO  ${name} has no HEALTHCHECK configured, skipping"
        ;;
    esac
  done
  sleep "$INTERVAL"
done
