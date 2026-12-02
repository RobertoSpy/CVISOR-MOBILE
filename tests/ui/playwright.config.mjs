import { defineConfig } from '@playwright/test';
import path from 'node:path';
import { cvisorRoot, mobileRoot } from './repositories.mjs';

const fixtureServer = path.join(cvisorRoot, 'frontend', 'tests', 'e2e', 'fixture-server.mjs');
const fixtureUrl = process.env.CVISOR_FIXTURE_URL || 'http://127.0.0.1:4311';
const mobileOrigin = process.env.CVISOR_UI_ORIGIN || 'http://127.0.0.1:4320';
const mobilePort = new URL(mobileOrigin).port || '4320';

// The Flutter web build (built with --dart-define=VERIFY=true, which publishes window.cvisorTexts) is
// served by tool/serve.mjs, which forwards /api to the simulated API of the web app's UI tests. No
// database, no secrets, nothing leaves the machine. Each worker has its own lane of simulated data.
export default defineConfig({
  testDir: '.',
  testMatch: /.*\.spec\.mjs$/,
  workers: 4,
  fullyParallel: false,
  timeout: 90_000,
  expect: { timeout: 20_000 },
  reporter: [['list'], ['json', { outputFile: 'test-results/results.json' }], ...(process.env.CI ? [['html', { open: 'never' }]] : [])],
  use: { baseURL: mobileOrigin, trace: 'retain-on-failure', screenshot: 'only-on-failure', viewport: { width: 390, height: 844 }, serviceWorkers: 'block' },
  webServer: process.env.CVISOR_EXTERNAL_SERVERS ? undefined : [
    { command: 'node "' + fixtureServer + '"', url: fixtureUrl + '/health', reuseExistingServer: false },
    { command: 'node "' + path.join(mobileRoot, 'tool', 'serve.mjs') + '" ' + mobilePort, url: mobileOrigin + '/', reuseExistingServer: false,
      env: { API: fixtureUrl, SITE: fixtureUrl, ORIGIN: mobileOrigin } },
  ],
});
