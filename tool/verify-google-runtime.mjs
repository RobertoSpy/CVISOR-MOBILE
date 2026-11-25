// Reuse only Google credentials from the private production env in the local backend.
// Database, queues, storage, JWT and all other services keep the local .env configuration.
import fs from 'node:fs';
import path from 'node:path';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
const root = fileURLToPath(new URL('../../', import.meta.url));
const require = createRequire(path.join(root,'backend/package.json'));
const dotenv = require('dotenv');
const production = dotenv.parse(fs.readFileSync(path.join(root,'.env.production')));
for (const key of ['GOOGLE_CLIENT_ID','GOOGLE_CLIENT_SECRET']) {
  if (!production[key]?.trim()) throw new Error(`Missing ${key} in .env.production`);
}
const override = path.join(root,'mobile/.dart_tool/google-local.compose.json');
fs.mkdirSync(path.dirname(override),{recursive:true});
fs.writeFileSync(override,JSON.stringify({services:{backend:{environment:{
  GOOGLE_CLIENT_ID:'${CVISOR_LOCAL_GOOGLE_CLIENT_ID}',
  GOOGLE_CLIENT_SECRET:'${CVISOR_LOCAL_GOOGLE_CLIENT_SECRET}',
}}}},null,2)+'\n');
const env = {...process.env,
  CVISOR_LOCAL_GOOGLE_CLIENT_ID:production.GOOGLE_CLIENT_ID,
  CVISOR_LOCAL_GOOGLE_CLIENT_SECRET:production.GOOGLE_CLIENT_SECRET,
};
const compose = ['compose','-f','docker-compose.yml','-f',override];
const infrastructure = spawnSync('docker',[...compose,'up','-d','postgres','rabbitmq','redis_cache','redis_security'],{cwd:root,env,stdio:'inherit'});
if (infrastructure.status !== 0) process.exit(infrastructure.status ?? 1);
// The development compose mounts an anonymous node_modules volume. Recreate that dependency
// volume after rebuilding; otherwise a successful image build can still run old packages.
const started = spawnSync('docker',[...compose,'up','-d','--build','--no-deps','--force-recreate','--renew-anon-volumes','backend'],{
  cwd:root,env,stdio:'inherit',
});
if (started.status !== 0) process.exit(started.status ?? 1);
const base = 'http://127.0.0.1:5000';
let providers;
for (let i=0;i<60;i++) {
  try {
    const response = await fetch(`${base}/api/auth/providers`,{signal:AbortSignal.timeout(3000)});
    if (response.ok) { providers=await response.json(); break; }
  } catch { /* Wait for local migrations and HTTP startup. */ }
  await new Promise(resolve=>setTimeout(resolve,1000));
}
if (!providers?.google || !providers.googleNative || providers.googleServerClientId !== production.GOOGLE_CLIENT_ID) {
  throw new Error('The local backend did not expose the configured Google providers.');
}
const start = await fetch(`${base}/api/auth/oauth/google?redirect=${encodeURIComponent('/mobile/#/app')}`,{redirect:'manual'});
const authorization = new URL(start.headers.get('location') || base);
if (start.status !== 303 || authorization.host !== 'accounts.google.com' || authorization.searchParams.get('client_id') !== production.GOOGLE_CLIENT_ID) {
  throw new Error('Google authorization start did not use the configured client.');
}
const rejection = await fetch(`${base}/api/auth/google/native`,{
  method:'POST',headers:{'content-type':'application/json'},
  body:JSON.stringify({idToken:'invalid-google-id-token-for-local-runtime-check'}),
});
const rejected = await rejection.json();
if (rejection.status !== 401 || JSON.stringify(rejected).includes(production.GOOGLE_CLIENT_SECRET)) {
  throw new Error('Invalid native Google identity was not safely rejected.');
}
const result={checkedAt:new Date().toISOString(),backend:base,google:true,googleNative:true,
  authorizationStatus:start.status,authorizationHost:authorization.host,
  callback:authorization.searchParams.get('redirect_uri'),
  invalidNativeTokenStatus:rejection.status,
  completedAccountLogin:false,iosGoogleClientConfigured:!!production.GOOGLE_IOS_CLIENT_ID,
  scope:'Real local backend and configured Google OAuth authorization start; no Google account token supplied',
};
fs.writeFileSync(path.join(root,'mobile/verification/google-runtime.json'),JSON.stringify(result,null,2)+'\n');
console.log(JSON.stringify(result));
