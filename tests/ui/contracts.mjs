import fs from 'node:fs';
import Ajv from 'ajv/dist/2020.js';
import { expect } from '@playwright/test';

// The server's own request rules, saved as JSON Schema by tool/sync-ui-mock.mjs: required and unknown fields, types,
// lengths and choices. What a schema cannot say (a date that exists, a link's host) stays with the server's tests.
const schemas = JSON.parse(fs.readFileSync(new URL('./mock/schemas.json', import.meta.url), 'utf8'));
const ajv = new Ajv({ strict: false, validateFormats: false, allErrors: true });
const validators = Object.fromEntries(Object.entries(schemas).map(([name, schema]) => [name, ajv.compile(schema)]));

/** Fails when the server would refuse what the running Flutter build sent. */
export function expectAccepted(name, payload) {
  const valid = validators[name](payload);
  expect(valid, `${name}: ${JSON.stringify(validators[name].errors)}`).toBe(true);
}

// The admin edits the official page, an organization's profile (admin.routes.js validates it as one).
export const expectValidProfile = (role, payload) => expectAccepted(role === 'student' ? 'userProfile' : 'orgProfile', payload);
