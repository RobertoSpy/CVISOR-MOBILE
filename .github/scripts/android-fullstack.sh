#!/usr/bin/env bash
set -euo pipefail

device="$1"
host=${2:-10.0.2.2}
web_root="${CVISOR_ROOT:-cvisor-web}"
NODE_ENV=test node "$web_root/frontend/tests/fullstack/stack.mjs" &
fixture_pid=$!
trap 'kill "$fixture_pid" 2>/dev/null || true' EXIT
for ((attempt=0; attempt<90; attempt++)); do
  kill -0 "$fixture_pid"
  if curl --silent --fail http://127.0.0.1:4312/health >/dev/null; then break; fi
  sleep 1
done
curl --silent --fail http://127.0.0.1:4312/health >/dev/null

for suite in registry_hours_android_test cv_links_android_test; do
  flutter test "integration_test/$suite.dart" -d "$device" --no-pub \
    --dart-define=APP_ENV=test --dart-define=FEATURE_VOLUNTEER_CONTRACTS=true \
    --dart-define=API_BASE="http://$host:4311" --dart-define=SITE_BASE="http://$host:4310" \
    --dart-define=REGISTRY_FIXTURE_BASE="http://$host:4312"
done
