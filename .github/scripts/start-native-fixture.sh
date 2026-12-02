#!/usr/bin/env bash
set -euo pipefail
node tool/native-test-api.mjs > "$RUNNER_TEMP/native-test-api.log" 2>&1 &
fixture_pid=$!
echo "FIXTURE_PID=$fixture_pid" >> "$GITHUB_ENV"
for attempt in {1..60}; do
  kill -0 "$fixture_pid" || { cat "$RUNNER_TEMP/native-test-api.log"; exit 1; }
  if curl -fsS --max-time 2 http://127.0.0.1:4371/health 2>/dev/null; then exit 0; fi
  sleep 1
done
cat "$RUNNER_TEMP/native-test-api.log"
exit 1
