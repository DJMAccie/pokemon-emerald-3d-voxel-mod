#!/bin/bash
# Print the path of a bare LÖVE binary that runs an engine SOURCE folder: love --fused <engine dir>.
# /Applications/gen1recomp.app cannot do that: it holds game.love, ignores the folder it is given and always runs its
# own engine (or the payload in <profile>/updates). This clones the app without game.love into gen1recomp-runtime.app.
set -eu
E="$(cd "$(dirname "$0")/../.." && pwd)"; RT="$E/gen1recomp-runtime.app"
if [ ! -x "$RT/Contents/MacOS/love" ]; then
  cp -Rc /Applications/gen1recomp.app "$RT"; rm "$RT/Contents/Resources/game.love"
  xattr -cr "$RT"; codesign --force --deep -s - "$RT" 2>/dev/null
fi
echo "$RT/Contents/MacOS/love"
