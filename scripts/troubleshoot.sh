#!/usr/bin/env bash
#
# troubleshoot.sh — runs a quick battery of diagnostics against the
# Beacon containers. Useful as a first response when something looks wrong.
#
# Usage: ./scripts/troubleshoot.sh

set -uo pipefail

divider() { printf '\n=== %s ===\n' "$1"; }

divider "Container status"
docker ps -a --filter "name=beacon" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

divider "Health check details (beacon-app)"
docker inspect --format='
Status:        {{.State.Health.Status}}
Failing count:  {{.State.Health.FailingStreak}}
Last check:    {{json (index .State.Health.Log 0)}}' beacon-app 2>/dev/null \
  || echo "beacon-app not found or has no health data"

divider "Resource usage (live snapshot)"
docker stats --no-stream beacon-app beacon-proxy 2>/dev/null \
  || echo "One or more containers not running"

divider "Recent app logs (last 30 lines)"
docker logs --tail 30 beacon-app 2>&1 || echo "No logs available for beacon-app"

divider "Recent proxy logs (last 15 lines)"
docker logs --tail 15 beacon-proxy 2>&1 || echo "No logs available for beacon-proxy"

divider "Network connectivity check (proxy -> app)"
docker exec beacon-proxy wget -qO- --timeout=3 http://app:3000/health 2>&1 \
  || echo "Proxy cannot reach app on the beacon-net network"

divider "Port bindings on host"
docker port beacon-proxy 2>/dev/null || echo "beacon-proxy not running"

divider "Disk usage by Docker"
docker system df

echo
echo "Done. If beacon-app shows 'unhealthy', check the app logs above first,"
echo "then confirm the container isn't out of memory (see resource usage)."
