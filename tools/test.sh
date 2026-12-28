#!/bin/bash
# Every test that needs no ROM: tools/test.sh [all]. all = also tools/ci/nearby_e2e.sh, two players in two processes (5 minutes).
# E3D_LOVE = LÖVE 11.5: also the shaders in OpenGL and in OpenGL ES (Android), and the start of the app (needs xvfb). Engine: gen1recomp/, at the tag of app/assemble.sh.
set -u
cd "$(dirname "$0")/.."; export W=$(mktemp -d) L=${E3D_LOVE:-}; trap 'rm -rf "$W"' EXIT
mkdir "$W/engine"; git -C gen1recomp archive "$(app/assemble.sh --tag)" | tar -x -C "$W/engine" && app/assemble.sh "$W/app" > "$W/assemble.log" || { cat "$W/assemble.log"; exit 1; }
{ echo 'mod/tools/run_tests.sh "$W/engine"'; echo 'mod/models/tools/run_tests.sh "$W/engine"'
  for t in app/tests/*_test.lua; do echo "luajit $t"; done
  [ -z "$L" ] || { echo 'tools/ci/shaders.sh "$L" "$W/app"'; echo 'tools/ci/start.sh "$L" "$W/app"'; }
  [ "${1:-}" != all ] || echo 'tools/ci/nearby_e2e.sh'; } > "$W/list"
tr '\n' '\0' < "$W/list" | xargs -0 -n 1 -P 4 bash -c 'n=$(echo "$1" | tr -c "a-z0-9\n" _); s=$SECONDS
  if eval "$1" > "$W/$n" 2>&1; then echo "ok   $1 ($((SECONDS - s)) s)"; else echo "FAIL $1"; grep -vE "^(PASS|ok) " "$W/$n" | tail -20 | sed "s/^/       /"; touch "$W/failed"; fi' _
[ ! -e "$W/failed" ]
