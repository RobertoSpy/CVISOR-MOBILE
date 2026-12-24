#!/usr/bin/env bash
# Runs the native smoke test on a booted Android emulator. The local test API must already be up (start-native-fixture.sh).
# A device test has no time limit of its own: without one, a stuck app keeps the job busy for an hour and leaves no trace.
set -euo pipefail

device="$1"
origin="$2"
evidence="$3"
mkdir -p "$evidence"
log="$evidence/flutter-test.txt"

run_test() {
  timeout --kill-after=30s 6m flutter test integration_test/native_smoke_test.dart -d "$device" --no-pub \
    --dart-define=APP_ENV=test \
    --dart-define=API_BASE="$origin" \
    --dart-define=SITE_BASE="$origin" 2>&1 | tee "$log"
}

# The runner sometimes drops its link to the emulator (adbd: "connection terminated"): the test then fails before it
# starts, or waits forever. Only that is tried again; a test that ran and failed has failed.
link_dropped() {
  (($1 == 124 || $1 == 137)) || grep -qE "Service connection disposed|Lost connection to device|device offline|no devices/emulators found" "$log"
}

status=0
run_test || status=$?
if ((status != 0)) && link_dropped "$status"; then
  echo "::warning::The link to the emulator dropped (exit code $status). One more try."
  timeout 60s adb -s "$device" wait-for-device
  status=0
  run_test || status=$?
fi

if ((status != 0)); then
  timeout 30s adb -s "$device" logcat -d >"$evidence/logcat.txt" || true
  timeout 30s adb -s "$device" exec-out screencap -p >"$evidence/screen.png" || true
  echo "Last lines from the app (exit code $status):"
  grep -E " flutter |AndroidRuntime|ANR in|DEBUG  *:| adbd " "$evidence/logcat.txt" | tail -60 || true
fi
exit "$status"
