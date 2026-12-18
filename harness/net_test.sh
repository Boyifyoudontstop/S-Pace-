#!/usr/bin/env bash
# Two-instance headless ENet test: host + client on localhost. The client flies past a
# floating-origin shift; the host must see the client's ship at the right ABSOLUTE position.
#   harness/net_test.sh   -> exit 0 pass, 1 fail. GODOT env var overrides the console exe.
set -u
export SPACE_NO_STEAM=1   # never init Steam from test runs
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
[ -x "$GODOT" ] || { echo "Godot not found: $GODOT"; exit 2; }
RUN="$ROOT/harness/runs/net_test"; rm -rf "$RUN"; mkdir -p "$RUN"
PORT=$((7700 + RANDOM % 200))
timeout 120 "$GODOT" --headless --path "$ROOT" -s res://tests/net_test.gd -- --role=host --port=$PORT > "$RUN/host.log" 2>&1 &
HP=$!
sleep 6
timeout 120 "$GODOT" --headless --path "$ROOT" -s res://tests/net_test.gd -- --role=client --port=$PORT > "$RUN/client.log" 2>&1 &
CP=$!
wait $HP; HC=$?
wait $CP
grep -E '^(PASS|FAIL) |NET_RESULT|^client|SCRIPT ERROR' "$RUN/host.log" "$RUN/client.log"
if [ "$HC" -eq 0 ] && grep -q 'NET_RESULT PASS' "$RUN/host.log"; then echo "RESULT: PASS"; exit 0; fi
echo "RESULT: FAIL (logs in $RUN)"; exit 1
