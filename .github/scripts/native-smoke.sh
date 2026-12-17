#!/usr/bin/env bash
set -euo pipefail

device="$1"
host="$2"
origin="http://$host:4371"

node tool/native-test-api.mjs &
fixture_pid=$!
trap 'kill "$fixture_pid" 2>/dev/null || true' EXIT
for ((attempt = 0; attempt < 30; attempt++)); do
  kill -0 "$fixture_pid"
  if curl --fail --silent http://127.0.0.1:4371/health >/dev/null; then
    break
  fi
  sleep 1
done
curl --fail --silent --show-error http://127.0.0.1:4371/health >/dev/null

flutter test integration_test/native_smoke_test.dart -d "$device" --no-pub \
  --dart-define=APP_ENV=test \
  --dart-define=API_BASE="$origin" \
  --dart-define=SITE_BASE="$origin" \
  --dart-define=FEATURE_VOLUNTEER_CONTRACTS=true
