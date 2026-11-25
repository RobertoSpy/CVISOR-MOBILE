import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import ts from 'typescript';
const source = fs.readFileSync(new URL('../src/shared/lib/mobile-association.ts', import.meta.url), 'utf8');
const exports = {};
vm.runInNewContext(ts.transpileModule(source, {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText, { exports, process:{env:{}} });
test('unconfigured store identities associate no application', () => {
  assert.equal(exports.androidAssociation({}).length, 0);
  assert.equal(exports.appleAssociation({}).applinks.details.length, 0);
});
test('Android publishes only valid public signing fingerprints and the real package ID', () => {
  const fingerprint = Array(32).fill('AB').join(':');
  const association = exports.androidAssociation({MOBILE_ANDROID_SHA256_CERT_FINGERPRINTS:`${fingerprint},${fingerprint}`});
  assert.equal(association[0].target.package_name, 'ro.cvisor.cvisor');
  assert.equal(association[0].target.sha256_cert_fingerprints.length, 1);
  assert.throws(() => exports.androidAssociation({MOBILE_ANDROID_SHA256_CERT_FINGERPRINTS:'REPLACE_ME'}));
});
test('Apple paths include shared content and role routes and exclude API/auth callbacks', () => {
  const association = exports.appleAssociation({MOBILE_APPLE_TEAM_ID:'AB12345678'});
  assert.equal(association.applinks.details[0].appID, 'AB12345678.ro.cvisor.cvisor');
  const paths = association.applinks.details[0].paths;
  for (const value of ['/cv/*','/app/*','/organization/*','/partener','/en/oportunitati/*','/document/*','/ro/document/*','/en/document/*']) assert.ok(paths.includes(value));
  assert.ok(!paths.includes('/*'));
  assert.throws(() => exports.appleAssociation({MOBILE_APPLE_TEAM_ID:'invalid'}));
});
