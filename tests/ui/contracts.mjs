import { createRequire } from 'node:module';
import { expect } from '@playwright/test';
const require = createRequire(new URL('../../../backend/package.json', import.meta.url));
const { userProfileSchema } = require('./src/modules/users/users.validation.js');
const { orgProfileSchema } = require('./src/modules/organizations/organizations.validation.js');
const { adminProfileSchema } = require('./src/modules/admin/admin.validator.js');

// Check the payload the running Flutter build emitted against the real server validator.
export function expectValidProfile(role, payload) {
  const schema = { student: userProfileSchema, organization: orgProfileSchema, admin: adminProfileSchema }[role];
  const result = schema.safeParse(payload);
  expect(result.success, JSON.stringify(result.error?.issues ?? [])).toBe(true);
}
