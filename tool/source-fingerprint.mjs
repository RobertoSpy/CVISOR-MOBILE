import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

export const mobileRoot = fileURLToPath(new URL('../', import.meta.url));
export function sourceFingerprint({includeGeneratedLogs = false, fileContentOverrides = new Map()} = {}) {
  const files = [];
  function walk(relative) {
    const file = path.join(mobileRoot, relative);
    if (!fs.existsSync(file)) return;
    // Flutter rewrites this ignored file when switching integration tests and normal builds.
    // Plugin dependencies are already fingerprinted through pubspec.yaml and pubspec.lock.
    if (path.basename(file) === 'GeneratedPluginRegistrant.java') return;
    if (fs.statSync(file).isDirectory()) for (const child of fs.readdirSync(file).sort()) {
      if (!['node_modules', 'test-results', 'playwright-report'].includes(child) && (includeGeneratedLogs || child !== 'debug.log')) walk(path.join(relative, child));
    }
    else files.push(relative);
  }
  for (const source of ['lib', 'assets', 'web', 'config', 'deploy', 'test', 'integration_test', 'tests/ui', '.fvmrc', 'pubspec.yaml', 'pubspec.lock', 'android/app/src', 'android/app/build.gradle.kts', 'ios/Runner/Info.plist', 'ios/Runner/Runner.entitlements', 'ios/Runner/AppDelegate.swift', 'ios/Runner/SceneDelegate.swift', 'ios/Runner.xcodeproj/project.pbxproj', 'ios/Flutter/Debug.xcconfig', 'ios/Flutter/Release.xcconfig', '../.github/workflows/mobile-ios.yml', '../docker-compose.mobile.yml', '../docker-compose.prod.yml', '../frontend/src/shared/lib/mobile-association.ts', '../frontend/src/app/.well-known']) walk(source);
  for (const source of ['../backend/src/modules/auth','../backend/src/docs/operations/auth.js','../backend/tests/unit/google-native.test.js','../backend/tests/unit/google-native-controller.test.js','../backend/package.json','../backend/package-lock.json']) walk(source);
  const hash = crypto.createHash('sha256');
  for (const file of files.sort()) {
    const name = file.replaceAll('\\', '/');
    hash.update(name); hash.update('\0');
    hash.update(fileContentOverrides.get(name) ?? fs.readFileSync(path.join(mobileRoot, file)));
  }
  return hash.digest('hex');
}
