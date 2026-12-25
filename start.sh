#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
SOURCE_DIR="$PROJECT_DIR/app"
BUILD_DIR="$PROJECT_DIR/dist"

/usr/bin/time -p test -f "$SOURCE_DIR/index.html"
/usr/bin/time -p npm install --prefix "$SOURCE_DIR" --ignore-scripts --no-audit --no-fund --package-lock=false
/usr/bin/time -p mkdir -p "$BUILD_DIR"
if [[ ! -f "$BUILD_DIR/index.html" || "$SOURCE_DIR/index.html" -nt "$BUILD_DIR/index.html" ]]; then
  /usr/bin/time -p cp "$SOURCE_DIR/index.html" "$BUILD_DIR/index.html"
fi
/usr/bin/time -p mkdir -p /home/runner/work/_temp/omgithub-web
/usr/bin/time -p node - "$PROJECT_DIR" "$BUILD_DIR" <<'NODE'
const fs = require('node:fs');
const path = require('node:path');
const project = path.resolve(process.argv[2]);
const directory = path.resolve(process.argv[3]);
fs.writeFileSync('/home/runner/work/_temp/omgithub-web/deployment-output.json', JSON.stringify({ project, directory }));
NODE

/usr/bin/time -p node - "$BUILD_DIR" "$PORT" <<'NODE'
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(process.argv[2]);
const port = Number(process.argv[3]);
const mime = { '.html': 'text/html; charset=utf-8', '.js': 'application/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml' };
const server = http.createServer((req, res) => {
  let pathname;
  try { pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname); }
  catch { res.writeHead(400).end('Bad request'); return; }
  let file = path.resolve(root, `.${pathname}`);
  if (file !== root && !file.startsWith(root + path.sep)) { res.writeHead(403).end('Forbidden'); return; }
  try {
    if (fs.statSync(file).isDirectory()) file = path.join(file, 'index.html');
    const body = fs.readFileSync(file);
    res.writeHead(200, { 'Content-Type': mime[path.extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-cache' });
    res.end(body);
  } catch { res.writeHead(404).end('Not found'); }
});
server.listen(port, '0.0.0.0', () => console.log(`Serving ${root} on 0.0.0.0:${port}`));
NODE
