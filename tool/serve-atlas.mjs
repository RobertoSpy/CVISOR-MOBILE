// Local atlas plus the current Flutter build, sharing the same API origin.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const repo = fileURLToPath(new URL('../../', import.meta.url));
const atlas = path.join(repo, '.atlas-publish');
const flutter = path.join(repo, 'mobile/build/web');
const port = Number(process.argv[2] || 8091);
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.pdf': 'application/pdf', '.css': 'text/css', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.svg': 'image/svg+xml', '.ttf': 'font/ttf', '.woff': 'font/woff', '.woff2': 'font/woff2' };
http.createServer((req, res) => {
  const url = new URL(req.url, 'http://localhost');
  if (url.pathname.startsWith('/api/') || url.pathname.startsWith('/uploads/')) {
    const target = new URL(req.url, process.env.API || 'http://localhost:5000');
    const headers = { ...req.headers, host: target.host };
    if (headers.origin) headers.origin = process.env.ORIGIN || 'http://localhost:3000';
    if (headers.referer) headers.referer = (process.env.ORIGIN || 'http://localhost:3000') + '/';
    const proxy = http.request(target, { method: req.method, headers }, r => { res.writeHead(r.statusCode || 502, r.headers); r.pipe(res); });
    proxy.on('error', () => { res.writeHead(502); res.end('API unavailable'); });
    req.pipe(proxy); return;
  }
  try {
    const isFlutter = url.pathname.startsWith('/flutter/');
    const root = isFlutter ? flutter : atlas;
    const relative = decodeURIComponent(isFlutter ? url.pathname.slice('/flutter/'.length) : url.pathname.slice(1));
    let file = path.resolve(root, relative || 'index.html');
    if (!file.startsWith(root + path.sep) && file !== root) { res.writeHead(403); res.end(); return; }
    if (!fs.existsSync(file) && isFlutter && !path.extname(relative)) file = path.join(flutter, 'index.html');
    if (!fs.existsSync(file) || !fs.statSync(file).isFile()) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'content-type': types[path.extname(file)] || 'application/octet-stream', 'cache-control': 'no-cache' });
    if (isFlutter && path.basename(file) === 'index.html') res.end(fs.readFileSync(file, 'utf8').replace(/<base href="[^"]*">/, '<base href="/flutter/">'));
    else fs.createReadStream(file).pipe(res);
  } catch { res.writeHead(400); res.end(); }
}).listen(port, '127.0.0.1', () => console.log(`CVISOR atlas http://127.0.0.1:${port}/status.html`));
