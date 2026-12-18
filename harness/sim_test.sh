#!/usr/bin/env bash
# Headless habitat-simulation tests. Exit: 0 pass, 1 fail, 2 could not run.
set -u
export SPACE_NO_STEAM=1   # never init Steam from test runs
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
[ -x "$GODOT" ] || { echo "Godot not found: $GODOT"; exit 2; }
LOG="$ROOT/harness/runs/sim_test.log"; mkdir -p "$ROOT/harness/runs"
timeout 180 "$GODOT" --headless --import --path "$ROOT" > "$LOG" 2>&1
timeout 300 "$GODOT" --headless --path "$ROOT" -s res://tests/sim_test.gd >> "$LOG" 2>&1
CODE=$?
grep -E '^(PASS|FAIL) |HARNESS_RESULT' "$LOG"
ERR=$(grep -E 'SCRIPT ERROR|Parse Error|ERROR:' "$LOG" | head -20)
[ -n "$ERR" ] && { echo "$ERR"; exit 1; }
grep -q '^HARNESS_RESULT PASS' "$LOG" && [ "$CODE" -eq 0 ] && { echo "RESULT: PASS"; exit 0; }
echo "RESULT: FAIL"; exit 1
