#!/usr/bin/env bash
set -euo pipefail
godot="$1"
out="$PWD/reports/runtime"
export LIBGL_ALWAYS_SOFTWARE=1
"$godot" --path "$PWD" --rendering-method gl_compatibility --audio-driver Dummy -- --capture "$out/viewport.png" >"$out/window.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
for i in $(seq 1 90); do
  if grep -q CAPTURE_READY "$out/window.log"; then break; fi
  kill -0 "$pid" || { cat "$out/window.log"; exit 1; }
  sleep 1
done
grep CAPTURE_READY "$out/window.log"
wid=$(xdotool search --onlyvisible --name 'G0 CLI Spike' | head -1)
xdotool windowfocus --sync "$wid"
xdotool keydown w
sleep 1.5
xdotool keyup w
wait "$pid"
cat "$out/window.log"
test -s "$out/viewport.png"
grep -q 'moved=true' "$out/window.log"
