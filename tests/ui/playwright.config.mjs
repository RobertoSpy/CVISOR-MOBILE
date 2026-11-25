import { defineConfig } from '@playwright/test';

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
  use: { baseURL: 'http://127.0.0.1:4320', trace: 'retain-on-failure', screenshot: 'only-on-failure', viewport: { width: 390, height: 844 }, serviceWorkers: 'block' },
  webServer: process.env.CVISOR_EXTERNAL_SERVERS ? undefined : [
    { command: 'node ../../../frontend/tests/e2e/fixture-server.mjs', url: 'http://127.0.0.1:4311/health', reuseExistingServer: false },
    { command: 'node ../../tool/serve.mjs 4320', url: 'http://127.0.0.1:4320/', reuseExistingServer: false,
      env: { API: 'http://127.0.0.1:4311', SITE: 'http://127.0.0.1:4311', ORIGIN: 'http://127.0.0.1:4320' } },
  ],
});
