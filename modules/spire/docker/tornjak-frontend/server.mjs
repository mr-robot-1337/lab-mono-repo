import http from "node:http";
import fs from "node:fs";
import path from "node:path";

const BUILD_DIR = path.resolve("/usr/src/app/build");
const ENV_JS_PATH = path.join(BUILD_DIR, "tmp", "env.js");
const INDEX_HTML_PATH = path.join(BUILD_DIR, "index.html");
const PORT = Number.parseInt(process.env.PORT_FE || "3000", 10);

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".ico": "image/x-icon",
  ".txt": "text/plain; charset=utf-8",
  ".woff": "font/woff",
  ".woff2": "font/woff2",
  ".map": "application/json; charset=utf-8",
};

function writeRuntimeEnv() {
  const reactEnv = {};
  for (const [key, value] of Object.entries(process.env)) {
    if (key.startsWith("REACT_APP_") && value !== undefined) {
      reactEnv[key] = value;
    }
  }
  const payload = `window.env = ${JSON.stringify(reactEnv, null, 2)}\n`;
  fs.mkdirSync(path.dirname(ENV_JS_PATH), { recursive: true });
  fs.writeFileSync(ENV_JS_PATH, payload, "utf8");
}

function resolveStaticPath(rawUrl) {
  let pathname;
  try {
    pathname = decodeURIComponent(new URL(rawUrl, "http://localhost").pathname);
  } catch {
    return null;
  }
  const normalized = path.posix.normalize(pathname).replace(/^\/+/, "");
  const candidate = path.resolve(BUILD_DIR, normalized);
  if (candidate !== BUILD_DIR && !candidate.startsWith(BUILD_DIR + path.sep)) {
    return null;
  }
  return candidate;
}

function serveFile(res, filePath, isHead) {
  const ext = path.extname(filePath).toLowerCase();
  const contentType = MIME_TYPES[ext] || "application/octet-stream";
  const isImmutable = filePath.startsWith(path.join(BUILD_DIR, "static") + path.sep);
  const cacheControl = isImmutable
    ? "public, max-age=31536000, immutable"
    : "no-store";

  let stat;
  try {
    stat = fs.statSync(filePath);
  } catch {
    res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Not Found\n");
    return;
  }

  res.writeHead(200, {
    "Content-Type": contentType,
    "Content-Length": stat.size,
    "Cache-Control": cacheControl,
    "X-Content-Type-Options": "nosniff",
  });
  if (isHead) {
    res.end();
    return;
  }
  fs.createReadStream(filePath).pipe(res);
}

writeRuntimeEnv();

const server = http.createServer((req, res) => {
  if (req.method !== "GET" && req.method !== "HEAD") {
    res.writeHead(405, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Method Not Allowed\n");
    return;
  }

  const isHead = req.method === "HEAD";
  const target = resolveStaticPath(req.url || "/");
  if (!target) {
    res.writeHead(400, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("Bad Request\n");
    return;
  }

  try {
    if (fs.existsSync(target) && fs.statSync(target).isFile()) {
      serveFile(res, target, isHead);
      return;
    }
  } catch {
    // Fall through to SPA index.html
  }

  serveFile(res, INDEX_HTML_PATH, isHead);
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`tornjak-frontend listening on http://0.0.0.0:${PORT}`);
});

for (const signal of ["SIGTERM", "SIGINT"]) {
  process.on(signal, () => {
    server.close(() => process.exit(0));
  });
}
