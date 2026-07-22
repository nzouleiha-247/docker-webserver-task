# ---- Stage 1: install dependencies -----------------------------------------
FROM node:20-alpine AS deps
WORKDIR /app
COPY app/package.json ./
RUN npm install --omit=dev

# ---- Stage 2: runtime -------------------------------------------------------
FROM node:20-alpine AS runtime
WORKDIR /app

# Run as a non-root user (best practice: never run app processes as root)
RUN addgroup -S beacon && adduser -S beacon -G beacon

COPY --from=deps /app/node_modules ./node_modules
COPY app/ ./

RUN chown -R beacon:beacon /app
USER beacon

ENV NODE_ENV=production \
    PORT=3000

EXPOSE 3000

# Docker uses this to mark the container healthy/unhealthy in `docker ps`.
# wget is available in alpine's busybox, so no extra package is needed.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:3000/health || exit 1

CMD ["node", "server.js"]
