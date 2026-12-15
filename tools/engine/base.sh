#!/bin/bash
# Make the base QA profile of another engine: tools/engine/base.sh <engine folder> "<Emerald ROM>"
# A clone of the main QA profile with the ROM imported again by that engine (30 s): a newer engine rejects the import
# of an older one and then waits for a ROM without a word. tools/qa_tryp.sh clones its copies p5..p8 from this base.
set -eu
E="$(cd "$(dirname "$0")/../.." && pwd)"; ENG="$E/$1"; ROM=$2
[ -f "$ENG/main.lua" ] && [ -f "$ROM" ] || { echo "usage: $0 <engine folder> <rom>"; exit 2; }
ID="pokemon-love2d-rseqa-$1"; AS="$HOME/Library/Application Support"
[ -d "$AS/$ID" ] || cp -Rc "$AS/pokemon-love2d-rseqa" "$AS/$ID"
rm -rf "$AS/$ID/updates"
POKEPORT_IDENTITY=$ID POKEPORT_GAME=emerald POKEPORT_FORCE_IMPORT=1 POKEPORT_IMPORT_ROM="$ROM" POKEPORT_IMPORT_ONLY=1 \
  SDL_MAC_BACKGROUND_APP=1 POKEPORT_BACKGROUND=1 perl -e 'alarm 500; exec @ARGV' "$("$E/tools/engine/runtime.sh")" --fused "$ENG" | tail -2
ls "$AS/$ID/emerald/rom-cache.complete"
