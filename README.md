# Beacon — Web Server in Docker

A small, opinionated project built for **Task 4: Web Server using Docker**. It's a real
Node.js web app (not a placeholder page) fronted by an Nginx reverse proxy, both running
as Docker containers, wired together with `docker-compose`, health-checked, and paired
with scripts for monitoring and troubleshooting.

It covers every bullet on the task card:

| Task requirement | Where it's implemented |
|---|---|
| Docker containerization basics | `Dockerfile` (multi-stage build, non-root user) |
| Deploy & manage a web server in containers | `docker-compose.yml` (app + reverse proxy) |
| Container lifecycle & commands | `README.md` → [Lifecycle commands](#lifecycle-commands) |
| Monitor container health & troubleshoot | `scripts/monitor.sh`, `scripts/troubleshoot.sh` |
| Container-based deployment best practices | `Dockerfile` + `docker-compose.yml` choices, explained below |

---

## Architecture

```
┌────────────────────┐        ┌─────────────────────┐
│  beacon-proxy        │        │  beacon-app            │
│  nginx:1.27-alpine    │  --->  │  node:20-alpine         │
│  listens on :8080     │        │  Express app on :3000   │
│  (host) -> :80 (ctr)  │        │  (internal only)        │
└────────────────────┘        └─────────────────────┘
        both containers share the "beacon-net" bridge network
```

The Node app is never exposed directly to the host — only Nginx is. This mirrors how
real deployments isolate the app tier and put a proxy in front of it for TLS
termination, buffering, and centralized logging.

---

## Project layout

```
docker-webserver-project/
├── Dockerfile                # multi-stage build for the Node app
├── docker-compose.yml        # orchestrates app + reverse proxy
├── .dockerignore
├── app/
│   ├── server.js             # Express server (/, /health, /api/status)
│   ├── package.json
│   └── public/
│       ├── index.html        # live dashboard UI
│       └── styles.css
├── nginx/
│   └── nginx.conf            # reverse proxy config
└── scripts/
    ├── monitor.sh             # polls container health, auto-restarts
    └── troubleshoot.sh        # one-shot diagnostics report
```

---

## Getting started

**Requirements:** Docker Engine + Docker Compose plugin.

```bash
# 1. Build and start everything, detached
docker compose up -d --build

# 2. Confirm both containers report healthy (may take ~10s to pass start_period)
docker ps --filter name=beacon

# 3. Open the dashboard
open http://localhost:8080      # macOS
# or just visit http://localhost:8080 in a browser
```

You'll see a live console-style dashboard: uptime, request count, memory usage, and a
pulsing "heartbeat" line that represents the `/health` check Docker itself runs every
30 seconds in the background.

To stop everything:

```bash
docker compose down
```

---

## Lifecycle commands

These are the day-to-day commands this task is really about — build, run, inspect,
debug, and retire a container cleanly.

| Action | Command | What it does |
|---|---|---|
| Build image | `docker build -t beacon:latest .` | Builds just the app image from the Dockerfile |
| Start stack | `docker compose up -d --build` | Builds (if needed) and starts both containers, detached |
| List containers | `docker ps -a --filter name=beacon` | Shows status, including HEALTHCHECK state |
| View logs | `docker logs -f --tail 100 beacon-app` | Streams recent + live logs |
| Shell into container | `docker exec -it beacon-app sh` | Interactive shell for live inspection |
| Live resource usage | `docker stats beacon-app beacon-proxy` | CPU/memory/network in real time |
| Restart one service | `docker compose restart app` | Restarts just the Node app, not the proxy |
| Stop stack | `docker compose down` | Sends SIGTERM, waits, then removes containers + network |
| Stop + wipe volumes | `docker compose down -v` | Same, plus removes any named volumes |
| Rebuild after code change | `docker compose up -d --build app` | Rebuilds only the app image and recreates that container |

**Why `docker compose down` matters more than it looks:** the app listens for `SIGTERM`
(`server.js` has a handler for it) and exits immediately instead of forcing Docker to
wait out its 10-second grace period and send `SIGKILL`. That's the difference between a
clean shutdown and a truncated one.

---

## Health monitoring

Two layers of health monitoring are built in:

1. **Docker-native `HEALTHCHECK`** — defined in the `Dockerfile` and mirrored in
   `docker-compose.yml`. Docker runs `wget --spider http://127.0.0.1:3000/health` every
   30 seconds. Failures show up directly in `docker ps` as `(unhealthy)`.

2. **`scripts/monitor.sh`** — a host-side loop that polls `docker inspect` for each
   container's health status and auto-restarts anything that goes unhealthy or stops
   running, logging every check with a timestamp.

```bash
chmod +x scripts/monitor.sh
./scripts/monitor.sh 15     # check every 15 seconds
```

Sample output:
```
[2026-07-22 10:14:02] OK    beacon-app healthy
[2026-07-22 10:14:02] OK    beacon-proxy healthy
[2026-07-22 10:14:17] ERROR beacon-app unhealthy. Recent logs:
          Error: connect ECONNREFUSED ...
[2026-07-22 10:14:17] ERROR Restarting beacon-app...
```

---

## Troubleshooting

`scripts/troubleshoot.sh` runs a battery of common first-response diagnostics in one
shot: container status, health-check history, live resource stats, recent logs from
both containers, a network connectivity check from the proxy to the app, and Docker's
own disk usage summary.

```bash
chmod +x scripts/troubleshoot.sh
./scripts/troubleshoot.sh
```

**Common issues and where to look:**

- **Proxy returns 502** → app container is down or still starting. Check
  `docker logs beacon-app` and confirm `/health` responds inside the container.
- **Container flagged "unhealthy" but process looks fine** → the HEALTHCHECK has a
  `start_period` of 10s; a container can be transiently "starting" right after boot —
  that's expected, not a bug.
- **"port is already allocated"** on `docker compose up` → something else is bound to
  `8080` on the host; change the left-hand side of the port mapping in
  `docker-compose.yml` (e.g. `8081:80`).
- **Changes to `app/` not showing up** → rebuild the image; Docker won't pick up file
  changes without `--build` since the code is copied in at build time, not mounted live.

---

## Best practices demonstrated

- **Multi-stage build** — dependencies are installed in a throwaway `deps` stage; the
  final image only contains `node_modules` and app code, keeping it smaller and
  reducing attack surface.
- **Non-root user** — the container runs as `beacon`, not `root`. If the app were
  compromised, it wouldn't have root privileges inside the container.
- **Small base image** — `node:20-alpine` instead of the full Debian-based image.
- **`.dockerignore`** — keeps `node_modules`, docs, and scripts out of the build
  context so builds stay fast and images stay clean.
- **Explicit HEALTHCHECK** — lets Docker (and orchestrators like Swarm/Kubernetes)
  make restart decisions automatically instead of only reacting to a crashed process.
- **Reverse proxy separation** — the app tier isn't directly internet-facing; only
  Nginx is, which is where TLS and rate limiting would be added in a production setup.
- **Graceful shutdown** — the app handles `SIGTERM` so `docker stop` / `compose down`
  don't have to force-kill it.
- **`restart: unless-stopped`** — containers come back automatically after a host
  reboot or crash, but don't fight you if you deliberately stop them.

---

## What "done" looks like for this task

- [x] Custom web app served from inside a container (not a stock Nginx welcome page)
- [x] Reverse proxy container in front of it, on its own Docker network
- [x] `docker-compose.yml` that brings the whole stack up with one command
- [x] Docker-native health checks on both containers
- [x] A monitoring script that watches health and self-heals
- [x] A troubleshooting script for fast first-response diagnostics
- [x] Documented lifecycle commands (build → run → inspect → stop)
