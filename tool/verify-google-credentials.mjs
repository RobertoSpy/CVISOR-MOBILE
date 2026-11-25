// Check client authentication at Google's token endpoint without a user's authorization code.
// An intentionally invalid code must fail as invalid_grant; a wrong secret is the negative control.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
const root = fileURLToPath(new URL('../../', import.meta.url));
const require = createRequire(path.join(root,'backend/package.json'));
const env = require('dotenv').parse(fs.readFileSync(path.join(root,'.env.production')));
if (!env.GOOGLE_CLIENT_ID || !env.GOOGLE_CLIENT_SECRET) throw new Error('Missing Google client configuration');
async function probe(secret) {
  const response = await fetch('https://oauth2.googleapis.com/token',{
    method:'POST',signal:AbortSignal.timeout(20000),
    headers:{'content-type':'application/x-www-form-urlencoded'},
    body:new URLSearchParams({
      client_id:env.GOOGLE_CLIENT_ID,client_secret:secret,
      code:'cvisor-intentionally-invalid-authorization-code',grant_type:'authorization_code',
      redirect_uri:env.GOOGLE_REDIRECT_URI || 'https://cvisor.ro/api/auth/oauth/google/callback',
    }),
  });
  const body=await response.json();
  return {status:response.status,error:body.error};
}
const actual=await probe(env.GOOGLE_CLIENT_SECRET);
const negativeControl=await probe(`invalid-${crypto.randomBytes(24).toString('hex')}`);
const result={checkedAt:new Date().toISOString(),endpoint:'https://oauth2.googleapis.com/token',actual,negativeControl,
  credentialsAccepted:actual.error==='invalid_grant' && negativeControl.error==='invalid_client',
  completedAccountLogin:false,
  scope:'Client authentication only; intentionally invalid authorization code, no user identity or session',
};
fs.writeFileSync(path.join(root,'mobile/verification/google-credentials.json'),JSON.stringify(result,null,2)+'\n');
console.log(JSON.stringify(result));
if (!result.credentialsAccepted) process.exitCode=1;
