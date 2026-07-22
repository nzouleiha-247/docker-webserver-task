/**
 * Beacon — a tiny, honest web server built to demonstrate
 * Docker containerization, lifecycle management, and health monitoring.
 */
const express = require("express");
const os = require("os");
const path = require("path");

const app = express();
const PORT = process.env.PORT || 3000;
const START_TIME = Date.now();

app.use(express.static(path.join(__dirname, "public")));
app.use(express.json());

// In-memory request counter to make the dashboard feel alive
let requestCount = 0;
app.use((req, res, next) => {
  requestCount += 1;
  next();
});

// Docker HEALTHCHECK hits this. Keep it fast and dependency-free.
app.get("/health", (req, res) => {
  res.status(200).json({
    status: "healthy",
    uptimeSeconds: Math.floor((Date.now() - START_TIME) / 1000),
  });
});

// Backing data for the live dashboard on the homepage
app.get("/api/status", (req, res) => {
  const mem = process.memoryUsage();
  res.json({
    hostname: os.hostname(), // this is the container ID when dockerized
    platform: os.platform(),
    uptimeSeconds: Math.floor((Date.now() - START_TIME) / 1000),
    requestCount,
    memory: {
      rssMB: +(mem.rss / 1024 / 1024).toFixed(1),
      heapUsedMB: +(mem.heapUsed / 1024 / 1024).toFixed(1),
    },
    loadAvg: os.loadavg(),
    pid: process.pid,
    nodeVersion: process.version,
    timestamp: new Date().toISOString(),
  });
});

app.listen(PORT, "0.0.0.0", () => {
  console.log(`[beacon] listening on port ${PORT} (pid ${process.pid})`);
});

// Graceful shutdown so `docker stop` doesn't have to wait out the full
// grace period or SIGKILL the process.
process.on("SIGTERM", () => {
  console.log("[beacon] SIGTERM received, shutting down gracefully");
  process.exit(0);
});
