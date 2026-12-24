// Public environment files only. Store signing credentials outside the repository.
import fs from 'node:fs';
import { isIPv4 } from 'node:net';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';
import { parseArgs } from 'node:util';
const root = fileURLToPath(new URL('../', import.meta.url));
const [target, environment, ...options] = process.argv.slice(2);
const { values } = parseArgs({
  args: options,
  options: { check: { type: 'boolean' }, universal: { type: 'boolean' }, 'device-host': { type: 'string' } },
});
const deviceHost = values['device-host'];
if (!['web','apk','appbundle','ipa'].includes(target) || !['development','staging','production'].includes(environment)) {
  console.error('Usage: node tool/build.mjs web|apk|appbundle|ipa development|staging|production [--device-host LAN-IPv4] [--check]');
  process.exit(1);
}
if (deviceHost !== undefined && (environment !== 'development' || target === 'web' || !isIPv4(deviceHost) || deviceHost.startsWith('127.') || deviceHost === '0.0.0.0')) {
  throw new Error('--device-host requires a development mobile build and the IPv4 address of your development computer on the LAN.');
}
const relative = `config/${environment}${target === 'web' && environment !== 'staging' ? '-web' : ''}.json`;
const file = path.join(root, relative);
if (!fs.existsSync(file)) { console.error(`Create ${relative} from config/staging.example.json and set the real HTTPS addresses.`); process.exit(1); }
const config = JSON.parse(fs.readFileSync(file, 'utf8'));
const allowed = ['APP_ENV','API_BASE','SITE_BASE','MEDIA_BASE','VERIFY','FEATURE_VOLUNTEER_CONTRACTS','GOOGLE_IOS_CLIENT_ID','DEV_TOOLS'];
if (Object.keys(config).some(k => !allowed.includes(k)) || config.APP_ENV !== environment || config.VERIFY !== false) throw new Error('Invalid environment file or VERIFY enabled. Never put server secrets in this file.');
// The admin's account switcher is for development builds only (core/dev_tools.dart); the app itself also refuses to start with it in production.
if (environment === 'production' && config.DEV_TOOLS === true) throw new Error('DEV_TOOLS must be false in production.');
for (const key of ['API_BASE','SITE_BASE','MEDIA_BASE']) {
  const value = config[key];
  if (typeof value !== 'string') throw new Error(`Missing ${key}`);
  if (!value && (environment === 'development' || target === 'web' && key !== 'MEDIA_BASE')) continue;
  const url = new URL(value);
  if (!['http:','https:'].includes(url.protocol) || url.username || url.password || url.search || url.hash || key !== 'MEDIA_BASE' && url.pathname !== '/') throw new Error(`Invalid ${key}`);
  if (environment !== 'development' && (url.protocol !== 'https:' || ['localhost','127.0.0.1','10.0.2.2'].includes(url.hostname) || url.hostname.endsWith('.example.com'))) throw new Error(`${key}: replace development/placeholder address for ${environment}`);
}
const isRelease = !(environment === 'development' && target !== 'web');
const args = ['build', target, isRelease ? '--release' : '--debug', `--dart-define-from-file=${relative}`];
if (isRelease && target !== 'web') {
  // Short names in the compiled code; build/debug-info holds what turns a crash report back into real ones.
  args.push('--obfuscate', `--split-debug-info=build/debug-info/${target}`);
}
if (target === 'apk' && !values.universal) {
  args.push('--split-per-abi');
}
if (deviceHost) {
  args.push(`--dart-define=API_BASE=http://${deviceHost}:5001`, `--dart-define=SITE_BASE=http://${deviceHost}:3000`);
}
if (process.env.CVISOR_BUILD_NUMBER) {
  if (!/^[1-9]\d*$/.test(process.env.CVISOR_BUILD_NUMBER)) throw new Error('CVISOR_BUILD_NUMBER must be a positive integer.');
  args.push(`--build-number=${process.env.CVISOR_BUILD_NUMBER}`);
}
if (target === 'web') args.push('--base-href=/mobile/', '--no-web-resources-cdn', '--no-wasm-dry-run', '--output=build/web-production');
if (values.check) { console.log(JSON.stringify({environment,target,configuration:relative,command:['flutter',...args]},null,2)); process.exit(0); }
if (isRelease && target === 'apk') process.env.CVISOR_COMPACT_APK = '1';
const result = spawnSync(process.platform === 'win32' ? 'flutter.bat' : 'flutter', args, {cwd:root,stdio:'inherit',shell:process.platform === 'win32'});
if (result.error) { console.error(result.error.message); process.exit(1); }
process.exit(result.status ?? 1);
