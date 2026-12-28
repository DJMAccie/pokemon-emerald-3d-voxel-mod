#!/bin/bash
# tools/ci/start.sh <LÖVE 11.5> <game folder>: the app starts on Linux without a ROM and draws the launcher (start_hook.lua), as a computer and as OpenGL ES.
set -eu; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cp -r "$2" "$T/app"; cat "$(dirname "$0")/start_hook.lua" >> "$T/app/main.lua"
for es in 0 1; do LOVE_GRAPHICS_USE_OPENGLES=$es XDG_DATA_HOME=$T/$es E3D_OUT=$T timeout 90 xvfb-run -a -s "-screen 0 1280x800x24" "$1" --fused "$T/app"; done
