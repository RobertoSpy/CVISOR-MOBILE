// Serves the Flutter web build (build/web) on one origin with the API behind it, as the Next.js site does:
// /api and /uploads go to the backend, other missing files (the site's public images) to the site.
//   node tool/serve.mjs [port]   — defaults: PORT 8090, API http://localhost:5000, SITE http://localhost:3000
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(process.env.CVISOR_FLUTTER_WEB_ROOT || path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'build', 'web'));
const port = Number(process.argv[2] || process.env.PORT || 8090);
const API = process.env.API || 'http://localhost:5000';
const SITE = process.env.SITE || 'http://localhost:3000';
// The backend accepts the site's origin only; the proxy speaks for this page as the site does.
const ORIGIN = process.env.ORIGIN || 'http://localhost:3000';
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.ttf': 'font/ttf', '.otf': 'font/otf', '.ico': 'image/x-icon', '.css': 'text/css', '.webp': 'image/webp' };

function forward(target, req, res) {
  const url = new URL(req.url, target);
  const headers = { ...req.headers, host: url.host };
  if (headers.origin) headers.origin = ORIGIN;
  if (headers.referer) headers.referer = ORIGIN + '/';
  const p = http.request(url, { method: req.method, headers }, (r) => { res.writeHead(r.statusCode || 502, r.headers); r.pipe(res); });
  p.on('error', (e) => { res.writeHead(502, { 'content-type': 'text/plain' }); res.end('proxy error: ' + e.message); });
  req.pipe(p);
}

http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x');
  if (u.pathname.startsWith('/api/') || u.pathname.startsWith('/uploads/')) return forward(API, req, res);
  let file = path.join(root, decodeURIComponent(u.pathname));
  if (!file.startsWith(root)) { res.writeHead(403); return res.end(); }
  if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, 'index.html');
  if (fs.existsSync(file)) {
    res.writeHead(200, { 'content-type': types[path.extname(file)] || 'application/octet-stream', 'cache-control': 'no-cache' });
    return fs.createReadStream(file).pipe(res);
  }
  if (path.extname(u.pathname)) return forward(SITE, req, res);
  res.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-cache' });
  fs.createReadStream(path.join(root, 'index.html')).pipe(res);
}).listen(port, () => console.log(`CVISOR web on http://localhost:${port}`));
