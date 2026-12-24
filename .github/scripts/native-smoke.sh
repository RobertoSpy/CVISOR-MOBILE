#!/usr/bin/env bash
# Runs the native smoke test on a booted Android emulator. The local test API must already be up (start-native-fixture.sh).
# A device test has no time limit of its own: without one, a stuck app keeps the job busy for an hour and leaves no trace.
set -euo pipefail

device="$1"
origin="$2"
evidence="$3"

status=0
timeout --kill-after=30s 10m flutter test integration_test/native_smoke_test.dart -d "$device" --no-pub \
  --dart-define=APP_ENV=test \
  --dart-define=API_BASE="$origin" \
  --dart-define=SITE_BASE="$origin" || status=$?

if ((status != 0)); then
  mkdir -p "$evidence"
  timeout 30s adb -s "$device" logcat -d >"$evidence/logcat.txt" || true
  timeout 30s adb -s "$device" exec-out screencap -p >"$evidence/screen.png" || true
  echo "Last lines from the app (exit code $status):"
  grep -E " flutter |AndroidRuntime|ANR in|DEBUG  *:" "$evidence/logcat.txt" | tail -60 || true
fi
exit "$status"
