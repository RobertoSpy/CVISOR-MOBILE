import { createServer } from 'node:http';

const port = 4371;
const routes = new Map([
  ['/health', { ok: true }],
  ['/api/auth/providers', { google: true, googleNative: false }],
]);

createServer((request, response) => {
  const body = request.method === 'GET' ? routes.get(request.url) : undefined;
  response.writeHead(body ? 200 : 404, { 'content-type': 'application/json' });
  response.end(JSON.stringify(body ?? { code: 'ROUTE_NOT_FOUND' }));
}).listen(port, '127.0.0.1', () => console.log('Local native test API listening on port', port));
