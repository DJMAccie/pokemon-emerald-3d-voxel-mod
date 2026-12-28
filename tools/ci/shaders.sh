#!/bin/bash
# tools/ci/shaders.sh <LÖVE 11.5> <game folder>: every shader of the mod in OpenGL (computer) and in OpenGL ES (Android). Needs xvfb and Mesa.
for es in 0 1; do GAME=$2 LOVE_GRAPHICS_USE_OPENGLES=$es timeout 100 xvfb-run -a "$1" "$(dirname "$0")/shaders" || bad=1; done; exit ${bad:-0}
