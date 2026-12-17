// Check literal Flutter calls against the OpenAPI document served by the paired backend checkout.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const mobile = fileURLToPath(new URL('../', import.meta.url));
const backend = path.resolve(process.env.CVISOR_ROOT || path.join(mobile, '..', 'CVisor'), 'backend');
async function readContract() {
  if (process.env.CVISOR_OPENAPI) return JSON.parse(fs.readFileSync(process.env.CVISOR_OPENAPI, 'utf8'));
  const require = createRequire(path.join(backend, 'package.json'));
  require('./tests/e2e/environment.cjs');
  Object.assign(process.env, { DEV_IMPERSONATION: 'true', CACHE_REDIS_URL: '', SECURITY_REDIS_URL: '', REDIS_URL: '', REDIS_HOST: '', RABBITMQ_URL: '' });
  const { body } = await require('supertest')(require('./app')).get('/api/openapi.json').expect(200);
  return body;
}
const spec = await readContract();
// These fields decide native sign-in, role navigation and the initial contract text.
// Extra fields are compatible. Removing a guarantee or changing its type breaks the consumer.
const requiredResponses = {
  '/api/auth/providers': { google: 'boolean', googleNative: 'boolean' },
  '/api/auth/me': { id: 'integer', role: 'string', email: 'string' },
  '/api/volunteer-contracts/status': { launched: 'boolean', registry_available: 'boolean' },
  '/api/volunteer-contracts/org/defaults': { rights_obligations: 'string', protection: 'string' },
};
for (const [route, fields] of Object.entries(requiredResponses)) {
  const schema = spec.paths[route]?.get?.responses?.['200']?.content?.['application/json']?.schema;
  for (const [key, type] of Object.entries(fields)) {
    if (schema?.required?.includes(key) && schema.properties?.[key]?.type === type) continue;
    console.error(`GET ${route} requires response field ${key} of type ${type}`);
    process.exitCode = 1;
  }
}
const ops = [];
for (const [p, item] of Object.entries(spec.paths)) for (const m of Object.keys(item)) if (/^(get|post|put|patch|delete)$/.test(m)) ops.push({ m, seg: p.replace(/\/+$/, '').split('/'), p });

const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.join(d, e.name)) : e.name.endsWith('.dart') ? [path.join(d, e.name)] : []);
const METHOD = { get: 'get', bytes: 'get', publicBytes: 'get', post: 'post', postBytes: 'post', put: 'put', patch: 'patch', delete: 'delete' };
// A plain Dart map with literal keys has a definite shape. Computed keys, spreads and nested maps
// need a runtime test. Only consider maps whose entries can all be read without guessing.
function literalBody(argumentTail) {
  const map = /^\s*,\s*\{([^{}]*?)\}\s*,?\s*\)/s.exec(argumentTail);
  if (!map) return null;
  const entries = map[1].trim().replace(/,\s*$/, '').split(',');
  if (!entries[0]) return [];
  const keys = entries.map(entry => /^\s*['"](\w+)['"]\s*:\s*[^,]+$/s.exec(entry)?.[1]);
  return keys.every(Boolean) ? keys : null;
}
const calls = [], dynamic = [];
for (const f of walk(path.join(mobile, 'lib'))) {
  const s = fs.readFileSync(f, 'utf8');
  const consts = {};
  for (const m of s.matchAll(/(?:const|final)\s+(?:String\s+)?(_?\w+)\s*=\s*'(\/api[^'$]*)'/g)) consts[m[1]] = m[2];
  // <client>.<method><T>( <first argument>
  // Class-local helpers: String _path(String p) => regPath(access.orgId, 'dues/$p');  the nearest one above a call wins.
  const helpers = [...s.matchAll(/String\s+(_\w+)\(([^)]*)\)\s*=>\s*regPath\([^,]+,\s*(?:'([^'\n]*)'|(p))\);/g)].map(h => ({ at: h.index, name: h[1], two: h[2].includes('Map'), tpl: h[3] ?? '$p' }));
  const LIT = /^(['"])((?:\$\{(?:[^{}]|\{[^{}]*\})*\}|(?!\1)[^\n])*)\1/;
  for (const m of s.matchAll(/(?:\b\w*[Aa]pi|\bApi\.I|\bclient)\s*\.\s*(get|post|put|patch|delete|bytes|postBytes|publicBytes)\b(?:<[^()]*?>)?\(\s*/g)) {
    let rest = s.slice(m.index + m[0].length);
    const line = s.slice(0, m.index).split('\n').length;
    const where = `${path.relative(mobile, f)}:${line}`;
    const reg = rest.match(/^regPath\([^,]+, /);
    if (reg) {
      const literal = rest.slice(reg[0].length).match(LIT);
      if (literal) {
        const raw = '/api/registry/*/' + literal[2];
        const tail = rest.slice(reg[0].length + literal[0].length).replace(/^\s*\)/, '');
        const body = ['post', 'put', 'patch'].includes(m[1]) ? literalBody(tail) : null;
        if (raw.endsWith('/$action')) {
          const local = s.slice(m.index).split(/^}/m)[0];
          const actions = new Set([...local.matchAll(/(?<![.\w])post\('([a-z-]+)'/g)].map(found => found[1]));
          if (actions.size) {
            for (const action of actions) calls.push({ m: METHOD[m[1]], raw: raw.replace('$action', action), where, body });
          } else dynamic.push({ m: METHOD[m[1]], expr: raw, where });
        } else calls.push({ m: METHOD[m[1]], raw, where, body });
        continue;
      }
    }
    const helper = rest.match(/^(_\w+)\(/);
    if (helper) {
      const h = helpers.filter(x => x.name === helper[1] && x.at < m.index).pop();
      if (h) {
        let after = rest.slice(helper[0].length);
        if (h.two) after = after.replace(/^[^,()]+(,\s*|\))/, (all, sep) => (sep === ')' ? ')' : ''));
        const l = after.match(LIT);
        if (l || (h.two && after.startsWith(')'))) { calls.push({ m: METHOD[m[1]], raw: '/api/registry/*/' + h.tpl.replace(/\$p\b/, l ? l[2] : ''), where }); continue; }
      }
    }
    const lit = rest.match(LIT);
    if (!lit) { const name = rest.match(/^(_?\w+)\s*[,)]/); if (name && consts[name[1]]) calls.push({ m: METHOD[m[1]], raw: consts[name[1]], where }); else dynamic.push({ m: METHOD[m[1]], expr: rest.split('\n')[0].slice(0, 60), where }); continue; }
    let v = lit[2].replace(/^\$\{?(_?\w+)\}?/, (all, n) => consts[n] ?? all);
    if (!v.startsWith('/api')) { dynamic.push({ m: METHOD[m[1]], expr: lit[0].slice(0, 60), where }); continue; }
    const body = ['post', 'put', 'patch'].includes(m[1]) ? literalBody(rest.slice(lit[0].length)) : null;
    const choice = /\$\{\w+\s*\?\s*'([\w-]+)'\s*:\s*'([\w-]+)'\}/.exec(v);
    const variants = choice ? [v.replace(choice[0], choice[1]), v.replace(choice[0], choice[2])] : [v];
    for (const raw of variants) calls.push({ m: METHOD[m[1]], raw, where, body });
  }
}
const pattern = v => v.replace(/\$\{(?:[^{}]|\{[^{}]*\})*\}/g, '*').replace(/\$[A-Za-z_]\w*/g, '*').split('?')[0];
const match = (c) => {
  const v = pattern(c.raw).replace(/\/+$/, '');
  const tries = [v, v.replace(/([^/])\*+$/, '$1')]; // a trailing "*" glued to a segment is an optional query string
  let best, highest = -1;
  for (const candidate of tries) {
    const segments = candidate.split('/');
    for (const op of ops) {
      if (op.m !== c.m || op.seg.length !== segments.length) continue;
      let score = 0;
      for (const [i, actual] of segments.entries()) {
        const declared = op.seg[i];
        if (actual === declared) score += 4;
        else if (/^\{\w+\}$/.test(declared)) score += actual === '*' ? 2 : 1;
        else { score = -1; break; }
      }
      if (score > highest) { highest = score; best = op; }
    }
  }
  return best;
};
const bad = [];
let ok = 0, checkedBodies = 0, incompatibleBodies = 0;
for (const call of calls) {
  const operation = match(call);
  if (!operation) { bad.push(call); continue; }
  ok++;
  if (!call.body) continue;
  const schema = spec.paths[operation.p][operation.m].requestBody?.content?.['application/json']?.schema;
  if (!schema?.properties || schema.oneOf || schema.anyOf || schema.allOf) continue;
  checkedBodies++;
  const missing = (schema.required || []).filter(key => !call.body.includes(key));
  const unknown = schema.additionalProperties === false ? call.body.filter(key => !Object.hasOwn(schema.properties, key)) : [];
  if (missing.length || unknown.length) {
    incompatibleBodies++;
    console.error(`${call.where} ${operation.m.toUpperCase()} ${operation.p} missing=[${missing}] unknown=[${unknown}]`);
  }
}
console.log(`operations in backend: ${ops.length} | calls in app: ${calls.length} literal + ${dynamic.length} built at run time | literal matched (method + path): ${ok} | not matched: ${bad.length} | flat request bodies: ${checkedBodies}, incompatible: ${incompatibleBodies}`);
for (const c of bad) console.log('  NO ', c.m.toUpperCase(), c.raw, ' <', c.where);
if (bad.length || incompatibleBodies || !calls.length || !ops.length) process.exitCode = 1;
