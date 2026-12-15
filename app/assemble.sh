#!/bin/bash
# Put the game folder of the app "Emerald 3D" together: app/assemble.sh <new folder>
# = the pinned engine without its closed launcher (LICENSE.MD term 2) + our own files in app/src + the mod, built in.
# Run it with: "$(tools/engine/runtime.sh)" --fused <folder>
set -eu
E="$(cd "$(dirname "$0")/.." && pwd)"; TAG=v0.4.13; OUT=${1:?usage: $0 <new folder>}
[ ! -e "$OUT" ] || { echo "$OUT exists already"; exit 2; }
CLOSED=(src/import/LauncherView.lua src/import/LauncherSettings.lua src/import/OnlinePanel.lua src/import/CartLabelArt.lua
  src/import/CartShape.lua src/import/RomImporter.lua src/mods/LauncherMods.lua assets/launcher assets/labels)
mkdir -p "$OUT"; git -C "$E/gen1recomp" archive "$TAG" | tar -x -C "$OUT"
for f in "${CLOSED[@]}"; do rm -r "${OUT:?}/$f"; done       # stops when the engine moved one of them
rm -r "$OUT"/mods/*
rsync -a "$E/app/src/" "$OUT/src/"
rsync -a --exclude /tests --exclude /tools --exclude /docs --exclude __pycache__ --exclude .DS_Store --include '*NOTICE*.md' --exclude '*.md' \
  --exclude 'Make*' "$E/mod/" "$OUT/mods/emerald_3d_voxel_mod/"
echo "$OUT: engine $TAG, $(du -sh "$OUT" | cut -f1)"
