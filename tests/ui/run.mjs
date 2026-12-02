// Own the two Node servers directly: Playwright's Windows shell teardown can hang after tests pass.
import { spawn } from 'node:child_process';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { cvisorRoot, mobileRoot } from './repositories.mjs';
import net from 'node:net';

const cwd = fileURLToPath(new URL('.', import.meta.url));
const fixtureUrl = process.env.CVISOR_FIXTURE_URL || 'http://127.0.0.1:4311';
const mobileOrigin = process.env.CVISOR_UI_ORIGIN || 'http://127.0.0.1:4320';
const fixturePort = Number(new URL(fixtureUrl).port || 4311);
const mobilePort = Number(new URL(mobileOrigin).port || 4320);
const children = [];
async function free(port) {
  await new Promise((resolve, reject) => {
    const socket = net.createServer();
    socket.once('error', reject);
    socket.listen({ port, host: '::', ipv6Only: false }, () => socket.close(resolve));
  });
}
function start(script, args = [], env = {}, workingDirectory = cwd) {
  const child = spawn(process.execPath, [script, ...args], { cwd: workingDirectory, stdio: 'inherit', env: { ...process.env, ...env } });
  children.push(child);
  return child;
}
async function ready(url, child) {
  for (let i = 0; i < 100; i++) {
    if (child.exitCode != null) throw new Error(`Test server exited with ${child.exitCode}`);
    try { if ((await fetch(url)).ok) return; } catch {}
    await new Promise(r => setTimeout(r, 100));
  }
  throw new Error(`Test server did not start: ${url}`);
}
function cleanup() { for (const child of children) if (child.exitCode == null) child.kill(); }
process.on('SIGINT', () => { cleanup(); process.exitCode = 130; });
process.on('SIGTERM', () => { cleanup(); process.exitCode = 143; });
try {
  await Promise.all([free(fixturePort), free(mobilePort)]);
  const fixture = start(path.join(cvisorRoot, 'frontend', 'tests', 'e2e', 'fixture-server.mjs'), [], {}, cvisorRoot);
  const app = start(path.join(mobileRoot, 'tool', 'serve.mjs'), [String(mobilePort)], { API: fixtureUrl, SITE: fixtureUrl, ORIGIN: mobileOrigin }, mobileRoot);
  await Promise.all([ready(fixtureUrl + '/health', fixture), ready(mobileOrigin + '/', app)]);
  const cli = createRequire(import.meta.url).resolve('@playwright/test/cli');
  const tests = spawn(process.execPath, [cli, 'test', ...process.argv.slice(2)], { cwd, stdio: 'inherit', env: { ...process.env, CVISOR_EXTERNAL_SERVERS: '1' } });
  children.push(tests);
  process.exitCode = await new Promise((resolve, reject) => { tests.on('error', reject); tests.on('exit', code => resolve(code ?? 1)); });
} catch (error) { console.error(error.message); process.exitCode = 1; }
finally { cleanup(); }
