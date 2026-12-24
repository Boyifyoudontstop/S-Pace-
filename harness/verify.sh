#!/usr/bin/env bash
# Parse-check, headless smoke test, then windowed screenshot capture.
#   harness/verify.sh [--label name] [--no-shots]
# Exit: 0 pass, 1 fail, 2 could not run. GODOT env var overrides the console exe.
set -u
export SPACE_NO_STEAM=1   # never init Steam from test runs
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
LABEL="$(date +%Y%m%d-%H%M%S)"; SHOTS=1
while [ $# -gt 0 ]; do case "$1" in
	--label) LABEL="$2"; shift 2;; --no-shots) SHOTS=0; shift;; *) echo "unknown arg $1"; exit 2;; esac; done
[ -x "$GODOT" ] || { echo "Godot not found: $GODOT"; exit 2; }
RUN="$ROOT/harness/runs/$LABEL"; rm -rf "$RUN"; mkdir -p "$RUN/shots"
OUT="$RUN/shots"; command -v cygpath >/dev/null && OUT="$(cygpath -m "$RUN/shots")"
ERRORS='SCRIPT ERROR|Parse Error|SHADER ERROR|Failed to load script|Failed loading resource|ERROR:'
echo "== import/parse"
timeout 180 "$GODOT" --headless --import --path "$ROOT" > "$RUN/import.log" 2>&1
grep -E "$ERRORS" "$RUN/import.log" && { echo "RESULT: FAIL (parse)"; exit 1; }
echo "== smoke (headless)"
timeout 300 "$GODOT" --headless --path "$ROOT" -s res://tests/smoke.gd > "$RUN/smoke.log" 2>&1
CODE=$?; grep -E '^(PASS|FAIL) |HARNESS_RESULT' "$RUN/smoke.log"
STATUS=0
grep -E "$ERRORS" "$RUN/smoke.log" && STATUS=1
grep -q '^HARNESS_RESULT PASS' "$RUN/smoke.log" || STATUS=1
[ "$CODE" -ne 0 ] && STATUS=1
echo "== begin/flight switch (headless)"
timeout 300 "$GODOT" --headless --path "$ROOT" -s res://tests/game_begin_smoke.gd > "$RUN/begin.log" 2>&1
grep -E "^(PASS|FAIL) |HARNESS_RESULT" "$RUN/begin.log"
grep -E "$ERRORS" "$RUN/begin.log" && STATUS=1
grep -q "^HARNESS_RESULT PASS" "$RUN/begin.log" || STATUS=1
echo "== habitat smoke (headless)"
timeout 300 "$GODOT" --headless --path "$ROOT" -s res://tests/hab_smoke.gd > "$RUN/hab_smoke.log" 2>&1
HCODE=$?; grep -E '^(PASS|FAIL) |HARNESS_RESULT' "$RUN/hab_smoke.log"
grep -E "$ERRORS" "$RUN/hab_smoke.log" && STATUS=1
grep -q '^HARNESS_RESULT PASS' "$RUN/hab_smoke.log" || STATUS=1
[ "$HCODE" -ne 0 ] && STATUS=1
for t in sim_test net_test eva_test eva_integration_test survival_test; do
	echo "== $t (headless)"
	bash "$ROOT/harness/$t.sh" | tail -1 | tee "$RUN/$t.result"
	grep -q 'RESULT: PASS' "$RUN/$t.result" || STATUS=1
done
if [ "$SHOTS" = 1 ]; then
	echo "== screenshots (windowed)"
	timeout 300 "$GODOT" --path "$ROOT" --resolution 1280x720 res://tests/capture.tscn -- --out="$OUT" > "$RUN/capture.log" 2>&1
	timeout 300 "$GODOT" --path "$ROOT" --resolution 1280x720 res://tests/hab_capture.tscn -- --out="$OUT" > "$RUN/hab_capture.log" 2>&1
	timeout 300 "$GODOT" --path "$ROOT" --resolution 1280x720 res://tests/eva_capture.tscn -- --out="$OUT" > "$RUN/eva_capture.log" 2>&1
	grep -E "$ERRORS" "$RUN/eva_capture.log" && STATUS=1
	grep -E "$ERRORS" "$RUN/hab_capture.log" && STATUS=1
	grep -E "$ERRORS" "$RUN/capture.log" && STATUS=1
	echo "shots: $(ls "$RUN/shots" 2>/dev/null | wc -l) in $RUN/shots"
fi
[ "$STATUS" -eq 0 ] && echo "RESULT: PASS ($RUN)" || echo "RESULT: FAIL ($RUN)"
exit "$STATUS"
