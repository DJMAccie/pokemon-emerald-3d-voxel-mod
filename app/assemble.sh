#!/bin/bash
# Put the game folder of the app "Emerald 3D" together: app/assemble.sh <new folder>
# = the pinned engine without its closed launcher (LICENSE.MD term 2) + our own files in app/src + the mod, built in.
# Run it with: "$(tools/engine/runtime.sh)" --fused <folder>
set -eu
E="$(cd "$(dirname "$0")/.." && pwd)"; TAG=v0.4.20   # the engine: the one place that says so
[ "${1:-}" != --tag ] || { echo "$TAG"; exit 0; }                       # for the other scripts: app/assemble.sh --tag
OUT=${1:?usage: $0 <new folder>}
[ ! -e "$OUT" ] || { echo "$OUT exists already"; exit 2; }
CLOSED=(src/import/LauncherView.lua src/import/LauncherSettings.lua src/import/OnlinePanel.lua src/import/CartLabelArt.lua
  src/import/CartShape.lua src/import/RomImporter.lua src/mods/LauncherMods.lua assets/launcher assets/labels)
PACK=(main.lua conf.lua src data assets LICENSE.MD ':(glob)tools/rom_manifest*.json')   # what the engine packs itself (scripts/pack_love.sh)
mkdir -p "$OUT"; git -C "$E/gen1recomp" archive "$TAG" "${PACK[@]}" | tar -x -C "$OUT"
for f in "${CLOSED[@]}"; do rm -r "${OUT:?}/$f"; done       # stops when the engine moved one of them
rm -r "${OUT:?}/assets/logo"                                # logos of BOIS CLUB GAMES: not licensed to others (LICENSE.MD term 3); Emerald does not use them
mkdir "$OUT/mods"
rsync -a "$E/app/src/" "$OUT/src/"
patch() { grep -qF -- "$2" "$OUT/$1" || { echo "$1: the engine changed, not found: $2"; exit 1; }
  A="$2" B="$3" perl -0pi -e 's/\Q$ENV{A}\E/$ENV{B}/g' "$OUT/$1"; }
patch conf.lua 'or "pokemon-love2d"' 'or "emerald-3d"'                                        # our own save folder
patch src/core/Version.lua 'base = base or "gen1recomp"' 'do return "Emerald 3D" end'         # our own window title
# the screen already makes a phone wait: the extra sleep of 1 ms only takes time away from a heavy frame
patch main.lua '  local SLEEP_FLOOR = 0.001' '  local SLEEP_FLOOR = 0.001
  local osName = love.system and love.system.getOS()
  local onPhone = osName == "Android" or osName == "iOS"'
patch main.lua '        love.timer.sleep(0.001)' '        if not (onPhone and visible and PresentSync.displaySyncConfirmed()) then love.timer.sleep(0.001) end'
# our maps take about 380 MB: at 256 MB the engine stops the game once for a full clean-up (over a second on a phone). The small steps per frame go on
patch src/core/Game3.lua 'Game3.GC_CEILING_KB = 256 * 1024' 'Game3.GC_CEILING_KB = (love and love.system and (love.system.getOS() == "Android" or love.system.getOS() == "iOS") and 512 or 256) * 1024'
rsync -a --exclude /tests --exclude /tools --exclude /docs --exclude __pycache__ --exclude .DS_Store --include '*NOTICE*.md' --exclude '*.md' \
  "$E/mod/" "$OUT/mods/emerald_3d_voxel_mod/"
cp "$E/LICENSE" "$OUT/mods/emerald_3d_voxel_mod/"; cp "$E/app/LICENSE.md" "$OUT/LICENSES-Emerald-3D.md"
echo "$OUT: engine $TAG, $(du -sh "$OUT" | cut -f1)"
n=$(git -C "$E" ls-files --others mod | grep -vcE '__pycache__|\.DS_Store') || true
[ "$n" = 0 ] || echo "DO NOT PUBLISH: $n files of mod/ are not in git (art of others, see .gitignore)"
