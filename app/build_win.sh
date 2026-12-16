#!/bin/bash
# Make the Windows package on this Mac: app/build_win.sh -> dist/Emerald-3D-<version>-windows.zip
# = "Emerald 3D.exe" (love.exe of LÖVE 11.5 win64 with game.love glued to its end, as LÖVE's "fused" game),
#   the DLLs of LÖVE and the licences, in one folder "Emerald 3D".
# LÖVE: app/love-11.5/win64 (see .gitignore). LOVE_WIN=<folder with love.exe> takes another.
# Not signed: Windows SmartScreen warns at the first start (Petya's choice, no certificate).
# Open: the exe still has the icon of LÖVE (no rcedit on a Mac); no gen1tls.dll (the update check uses curl.exe).
set -eu
E="$(cd "$(dirname "$0")/.." && pwd)"; cd "$E"
VERSION=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' mod/manifest.json)
LOVE_WIN=${LOVE_WIN:-$E/app/love-11.5/win64}
[ -f "$LOVE_WIN/love.exe" ] || { echo "no love.exe in $LOVE_WIN: unzip love-11.5-win64.zip (github.com/love2d/love, tag 11.5) there"; exit 1; }
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
ZIP="dist/Emerald-3D-$VERSION-windows.zip"; D="$WORK/Emerald 3D"

app/assemble.sh "$WORK/game"
(cd "$WORK/game" && zip -qr9 -X "$WORK/game.love" .)
mkdir "$D"
cp "$LOVE_WIN"/*.dll "$LOVE_WIN/license.txt" "$D/"
cat "$LOVE_WIN/love.exe" "$WORK/game.love" > "$D/Emerald 3D.exe"
cp "$WORK/game/LICENSE.MD" "$WORK/game/LICENSES-Emerald-3D.md" "$D/"

# the game inside the exe must still read as a zip, with main.lua and the mod at the top
python3 -I - "$D/Emerald 3D.exe" <<'EOF'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
bad = z.testzip(); names = set(z.namelist())
assert bad is None, "broken in the exe: %s" % bad
for need in ("main.lua", "conf.lua", "mods/emerald_3d_voxel_mod/manifest.json"):
    assert need in names, "not in the exe: " + need
EOF

mkdir -p dist; find dist -maxdepth 1 -name 'Emerald-3D-*-windows.zip' -delete
(cd "$WORK" && zip -qr9 -X "$E/$ZIP" "Emerald 3D")
echo "$ZIP: $(du -h "$ZIP" | cut -f1), LÖVE from $LOVE_WIN, NOT signed, never started on Windows"
