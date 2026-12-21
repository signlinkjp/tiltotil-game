#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
"$GODOT" --headless --path . --editor --import --quit 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:' "$LOG"; then exit 1; fi
for script in tests/test_all.gd tests/test_balance.gd tests/test_glide.gd tests/test_flight.gd; do
  "$GODOT" --headless --path . --script "$script" 2>&1 | tee "$LOG"
  if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
  grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"
done

"$GODOT" --headless --fixed-fps 60 --path . --script tests/test_maze.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --path . --script tests/test_integration.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --path . --script tests/test_device_qa.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --path . --script tests/test_live_coach.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --path . --script tests/test_v3_max.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --fixed-fps 60 --path . --script tests/test_v4.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --fixed-fps 60 --path . --script tests/test_v5.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --path . --script tests/test_v6.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --fixed-fps 60 --path . --script tests/test_v7.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --fixed-fps 60 --path . --script tests/test_v8.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --fixed-fps 60 --path . --script tests/test_v9.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --fixed-fps 60 --path . --script tests/test_v10.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"

"$GODOT" --headless --path . --script tests/test_ios_storekit.gd 2>&1 | tee "$LOG"
if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL |WARNING:' "$LOG"; then exit 1; fi
grep -qE '^RESULT [0-9]+ passed / 0 failed$' "$LOG"
