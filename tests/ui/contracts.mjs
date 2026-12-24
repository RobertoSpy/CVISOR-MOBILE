import { backendRequire } from './repositories.mjs';
import { expect } from '@playwright/test';
const { userProfileSchema } = backendRequire('./src/modules/users/users.validation.js');
const { orgProfileSchema } = backendRequire('./src/modules/organizations/organizations.validation.js');

// The admin edits the official page, an organization's profile (admin.routes.js validates it as one).
// Check the payload the running Flutter build emitted against the real server validator.
export function expectValidProfile(role, payload) {
  const schema = { student: userProfileSchema, organization: orgProfileSchema, admin: orgProfileSchema }[role];
  const result = schema.safeParse(payload);
  expect(result.success, JSON.stringify(result.error?.issues ?? [])).toBe(true);
}
