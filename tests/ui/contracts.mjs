import { backendRequire } from './repositories.mjs';
import { expect } from '@playwright/test';
const { userProfileSchema } = backendRequire('./src/modules/users/users.validation.js');
const { orgProfileSchema } = backendRequire('./src/modules/organizations/organizations.validation.js');
const { adminProfileSchema } = backendRequire('./src/modules/admin/admin.validator.js');

// Check the payload the running Flutter build emitted against the real server validator.
export function expectValidProfile(role, payload) {
  const schema = { student: userProfileSchema, organization: orgProfileSchema, admin: adminProfileSchema }[role];
  const result = schema.safeParse(payload);
  expect(result.success, JSON.stringify(result.error?.issues ?? [])).toBe(true);
}
