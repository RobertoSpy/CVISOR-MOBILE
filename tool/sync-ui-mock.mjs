// The UI tests run on a mock of the API, so they need neither the private CVisor repository nor a secret.
// The mock server is the one of the website's UI tests, and the request rules are the server's own validators
// written as JSON Schema. After a change there, with CVisor next to this repository:
//   node tool/sync-ui-mock.mjs          write tests/ui/mock again
//   node tool/sync-ui-mock.mjs --check  fail when it is out of date
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const mobile = fileURLToPath(new URL('../', import.meta.url));
const cvisor = path.resolve(process.env.CVISOR_ROOT || path.join(mobile, '..', 'CVisor'));
const mock = path.join(mobile, 'tests', 'ui', 'mock');
const check = process.argv.includes('--check');
const load = createRequire(path.join(cvisor, 'backend', 'package.json'));
process.env.NODE_ENV = 'test';

const files = {};
for (const name of ['fixture-server.mjs', 'registry-fixture.mjs']) {
  const source = fs.readFileSync(path.join(cvisor, 'frontend', 'tests', 'e2e', name), 'utf8').replace(/\r\n/g, '\n');
  files[`frontend/tests/e2e/${name}`] = `// Copied from CVisor by tool/sync-ui-mock.mjs: change it there, not here.\n${source}`;
}

const { z } = load('zod');
const users = load('./src/modules/users/users.validation.js');
const organizations = load('./src/modules/organizations/organizations.validation.js');
const contracts = load('./src/modules/volunteer-contracts/volunteerContracts.validator.js');
const documents = load('./src/modules/registry-documents/registryDocuments.validator.js');
const schemas = {
  userProfile: users.userProfileSchema,
  orgProfile: organizations.orgProfileSchema,
  createContract: contracts.createContractSchema,
  updateContract: contracts.updateContractSchema,
  paperContract: contracts.paperContractSchema,
  bulkContract: contracts.bulkContractSchema,
  terminateContract: contracts.terminateSchema,
  certificate: documents.certificateSchema,
};
const rules = Object.fromEntries(Object.entries(schemas).map(([name, schema]) => [name, z.toJSONSchema(schema, { io: 'input', unrepresentable: 'any' })]));
files['schemas.json'] = `${JSON.stringify(rules, null, 1)}\n`;

let stale = 0;
for (const [name, text] of Object.entries(files)) {
  const target = path.join(mock, name);
  const saved = fs.existsSync(target) ? fs.readFileSync(target, 'utf8').replace(/\r\n/g, '\n') : null;
  if (saved === text) continue;
  stale += 1;
  if (check) { console.error(`tests/ui/mock/${name} is out of date: run node tool/sync-ui-mock.mjs`); continue; }
  fs.mkdirSync(path.dirname(target), { recursive: true });
  fs.writeFileSync(target, text);
  console.log(`wrote tests/ui/mock/${name}`);
}
console.log(stale ? '' : 'The UI mock matches CVisor.');
process.exit(check && stale ? 1 : 0);
