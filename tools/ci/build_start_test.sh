#!/bin/bash
# Make the two things the Windows start test needs: tools/ci/build_start_test.sh <new folder>
#   <folder>/package.zip   the Windows package, as app/build_win.sh makes it for a release
#   <folder>/start-test/   the same game with tools/ci/start_hook.lua, glued to love.exe like the real exe
# Needs the engine in gen1recomp/ and LÖVE 11.5 win64 in app/love-11.5/win64 (see app/build_win.sh). No ROM anywhere.
set -eu
E="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$E"
OUT=${1:?usage: $0 <new folder>}; [ ! -e "$OUT" ] || { echo "$OUT exists already"; exit 2; }
LOVE_WIN=${LOVE_WIN:-$E/app/love-11.5/win64}
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT/start-test"
app/build_win.sh
cp dist/Emerald-3D-*-windows.zip "$OUT/package.zip"
app/assemble.sh "$WORK/game" > /dev/null
cat tools/ci/start_hook.lua >> "$WORK/game/main.lua"
(cd "$WORK/game" && zip -qr9 -X "$WORK/game.love" .)
cp "$LOVE_WIN"/*.dll "$OUT/start-test/"
cat "$LOVE_WIN/love.exe" "$WORK/game.love" > "$OUT/start-test/start-test.exe"
echo "$OUT: $(du -sh "$OUT" | cut -f1)"
