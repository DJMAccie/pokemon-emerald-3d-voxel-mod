#!/bin/bash
# Power-mode QA launcher: copy of tools/qa_tryp.sh for long-lived, invisible,
# hot-reload QA sessions (used by tools/qa_power.sh).
#
# Differences vs tools/qa_tryp.sh:
#   1. Dedicated profile identity pokemon-love2d-rseqa-p9 (no collision with
#      qa_tryp.sh's p1..p4 / p5..p8), and its own lock /tmp/emerald-qa.power.lock
#      (never writes /tmp/emerald-qa.slot.* or /tmp/emerald-qa.prun.*, so
#      qa_run.sh's slot-based reaper leaves it alone).
#   2. No QA_LIMIT=400 cap when QA_POWER=1: runs until stopped (clean quit or
#      TERM/INT). Still enforces the machine-wide < 4 MacOS/love cap at start.
#   3. Writes the resolved profile path to $OUT/live.profile so qa_power.sh
#      reload can copy changed files into the live copy without restarting.
#   4. Cleans up the 118 MB battle cache ($QI/mod_storage/emerald) and locks on
#      EXIT and also on startup (recovering from a prior SIGKILL/crash).
#   5. Uses a headless LSUIElement=true APFS clone of gen1recomp-runtime.app
#      when QA_POWER_HEADLESS_APP!=0, preventing any Dock icon or focus change
#      even during the first frames before the Lua driver runs.
#   6. Preserves existing $OUT/*.png when restarting (QA_POWER_KEEP_PNG=1).
set -u
# One game for all: while the Emerald server is on (tools/em_server.py) nothing else starts a game.
if [ -z "${EM_SERVER:-}" ] && [ -z "${QA_OWN_GAME:-}" ] && ls "$(cd "$(dirname "$0")/.." && pwd)"/scratch/server/w*/worker >/dev/null 2>&1; then
  echo "refused: the Emerald server is on. Use scratch/snapA/live.sh or tools/em_server.py job (no launch)." >&2; exit 3
fi
FILES=$1; OUT=$2; CASES=$3; LEVEL=${4:-4}; YAW=${5:-0}; WAIT=${6:-60}
LOCK=/tmp/emerald-qa.lock
PLOCK=/tmp/emerald-qa.power${QA_POWER_SLOT:+.$QA_POWER_SLOT}.lock  # one lock per QA_POWER_SLOT: more slots = more games
AS="$HOME/Library/Application Support"
MAIN="$AS/pokemon-love2d-rseqa"
E="$(cd "$(dirname "$0")/.." && pwd)"; M=${QA_SRC:-$E/mod}

ENG=${QA_ENGINE:-gen1recomp}; case "$ENG" in /*) ;; *) ENG="$E/$ENG";; esac
[ -f "$ENG/main.lua" ] || { echo "no engine in $ENG"; exit 2; }
BASE=0; CLONE=$MAIN; APP_RT="/Applications/gen1recomp.app/Contents/MacOS/love"; GAME=("$APP_RT" .)
if [ -n "${QA_ENGINE:-}" ]; then
  BASE=4
  RAW_LOVE="$("$E/tools/engine/runtime.sh")"
  CLONE="$MAIN-$(basename "$ENG")"
  [ -d "$CLONE" ] || { echo "no base profile for this engine: run tools/engine/base.sh $(basename "$ENG") <Emerald ROM>"; exit 2; }
  if [ "${QA_POWER_HEADLESS_APP:-1}" != "0" ]; then
    RAW_APP="$(dirname "$(dirname "$(dirname "$RAW_LOVE")")")"
    HL_APP="/tmp/emerald-power-runtime.app"
    if [ ! -x "$HL_APP/Contents/MacOS/love" ] || [ "$RAW_APP/Contents/Info.plist" -nt "$HL_APP/Contents/Info.plist" ]; then
      rm -rf "$HL_APP.tmp"
      cp -Rc "$RAW_APP" "$HL_APP.tmp" 2>/dev/null || cp -R "$RAW_APP" "$HL_APP.tmp"
      if [ -x /usr/libexec/PlistBuddy ]; then
        /usr/libexec/PlistBuddy -c "Set :LSUIElement true" "$HL_APP.tmp/Contents/Info.plist" 2>/dev/null \
          || /usr/libexec/PlistBuddy -c "Add :LSUIElement bool true" "$HL_APP.tmp/Contents/Info.plist" 2>/dev/null || true
      fi
      xattr -cr "$HL_APP.tmp" 2>/dev/null || true
      codesign --force --deep -s - "$HL_APP.tmp" >/dev/null 2>&1 || true
      rm -rf "$HL_APP"
      mv "$HL_APP.tmp" "$HL_APP"
    fi
    GAME=("$HL_APP/Contents/MacOS/love" --fused "$ENG")
  else
    GAME=("$RAW_LOVE" --fused "$ENG")
  fi
fi

# Power mode runs continuously by default (LIMIT=0 means no age watchdog).
if [ "${QA_POWER:-1}" = "1" ]; then
  LIMIT=${QA_LIMIT:-0}
else
  LIMIT=${QA_LIMIT:-360}; [ "$LIMIT" -gt 400 ] && LIMIT=400
fi
GAMES=4

rel(){ case "$1" in */*) echo "$1";; *) echo "lib/$1";; esac; }
for f in $FILES; do [ -f "$M/$(rel "$f")" ] || { echo "no such source file: $(rel "$f")"; exit 2; }; done
mkdir -p "$OUT"
[ "${QA_POWER_KEEP_PNG:-0}" = "1" ] || rm -f "$OUT"/*.png
[ "$CASES" = "-" ] || echo "return {$CASES}" > "$OUT/cases.lua"
echo "return {$LEVEL}" > "$OUT/levels.lua"

stale(){ [ -n "$(find "$1" -maxdepth 0 -mmin +10 2>/dev/null)" ] && rm -rf "$1"; }
alive(){ [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }
love_count(){ pgrep -f 'MacOS/love' 2>/dev/null | wc -l | tr -d ' '; }

ID="pokemon-love2d-rseqa-p${QA_POWER_SLOT:-9}"
QI="$AS/$ID"
HOLD=0; SETUP=; G=

cleanup(){
  if [ -n "$G" ]; then
    kill "$G" 2>/dev/null || true
    for _ in $(seq 1 20); do alive "$G" || break; sleep 0.1; done
    alive "$G" && kill -9 "$G" 2>/dev/null || true
  fi
  [ -n "$SETUP" ] && rmdir /tmp/emerald-qa.setup 2>/dev/null || true
  # Delete the 118 MB per-save battle cache so long-lived power games never leak storage.
  if [ "$HOLD" = "1" ] && [ -n "${QI:-}" ] && [ "${QA_ONLY:-}" != stadium ]; then
    rm -rf "$QI/mod_storage/emerald"
  fi
  [ "$HOLD" = "1" ] && rm -rf "$PLOCK"
}
trap cleanup EXIT
trap 'exit 143' TERM INT

# 1. Take exclusive power lock (reclaim stale lock whose owner pid is dead).
while [ "$HOLD" = "0" ]; do
  if [ -d "$PLOCK" ] && ! alive "$(cat "$PLOCK/pid" 2>/dev/null)"; then
    sleep 0.5
    alive "$(cat "$PLOCK/pid" 2>/dev/null)" || rm -rf "$PLOCK"
  fi
  if mkdir "$PLOCK" 2>/dev/null; then
    echo $$ > "$PLOCK/pid"
    HOLD=1
    break
  fi
  sleep 0.5
done

# Kill any orphaned love process still bound to our dedicated power identity.
for p in $(pgrep -x love 2>/dev/null); do
  ps eww -p "$p" 2>/dev/null | grep -q "POKEPORT_IDENTITY=$ID\( \|$\)" && {
    kill "$p" 2>/dev/null || true
    sleep 0.5
    alive "$p" && kill -9 "$p" 2>/dev/null || true
  }
done
# Also scrub any leaked battle cache from a prior SIGKILL.
[ "${QA_ONLY:-}" != stadium ] && rm -rf "$QI/mod_storage/emerald"

# a copy last booted by another engine starts again as a fresh clone
[ "$BASE" = 0 ] || [ "$(cat "$QI/.tryp_engine" 2>/dev/null)" = "$(basename "$ENG")" ] || rm -rf "$QI"

# 2. Sync main QA's current mods (excluding anything swapped in by qa_try.sh).
holder(){
  [ -d "$LOCK" ] || { echo ""; return; }
  local p; p=$(awk '{print $1; exit}' "$LOCK/owner" 2>/dev/null)
  [ -n "$p" ] || { echo "?"; return; }
  alive "$p" || { sleep 2; [ "$(awk '{print $1; exit}' "$LOCK/owner" 2>/dev/null)" = "$p" ] && echo "" || echo "?"; return; }
  echo "$p $(ps -o args= -p "$p" | awk '{on=0; for(i=1;i<=NF;i++){ if(on){ if($i ~ /^[\/~.]/) break; printf "%s ", $i } else if($i ~ /qa_try\.sh$/) on=1 }}')"
}
has(){ case " $2 " in *" $1 "*) return 0;; esac; return 1; }
[ ! -f "$QI/.tryp_only" ] || rm -rf "$QI"
NEW=; [ -d "$QI" ] || NEW=1
DIRTY=$(cat "$QI/.tryp_swapped" 2>/dev/null)
while :; do
  H=$(holder); [ "$H" = "?" ] && { sleep 1; continue; }
  HP=${H%% *}; HF=${H#* }; [ -z "$H" ] && HF=
  wait_for=
  for f in $DIRTY; do has "$f" "$FILES" || { has "$f" "$HF" && wait_for=$f; }; done
  [ -n "$wait_for" ] && { sleep 3; continue; }
  if [ -n "$NEW" ]; then
    rm -rf "$QI" "$QI.tmp"; cp -Rc "$CLONE" "$QI.tmp" 2>/dev/null || cp -R "$CLONE" "$QI.tmp"; mv "$QI.tmp" "$QI"
    DIRTY="$DIRTY $HF"
  else
    EX=(); for f in $HF; do EX+=(--exclude "/emerald_3d_voxel_mod/lib/$f"); done
    rsync -a --delete ${EX[@]+"${EX[@]}"} "$MAIN/mods/" "$QI/mods/"
  fi
  H2=$(holder)
  if [ "$H2" = "$H" ]; then
    if [ -n "$NEW" ]; then NEW=; { [ -n "$HF" ] || [ "$CLONE" != "$MAIN" ]; } && continue; fi
    break
  fi
  [ "$H2" != "?" ] && [ -n "$H2" ] && DIRTY="$DIRTY ${H2#* }"
  NEW=
done

# 3. Copy the files under test into the private QA profile.
echo "$FILES" > "$QI/.tryp_swapped"; basename "$ENG" > "$QI/.tryp_engine"
for f in $FILES; do
  mkdir -p "$(dirname "$QI/mods/emerald_3d_voxel_mod/$(rel "$f")")"
  cp "$M/$(rel "$f")" "$QI/mods/emerald_3d_voxel_mod/$(rel "$f")"
done
if [ -n "${QA_ONLY:-}" ]; then
  touch "$QI/.tryp_only"; rm -rf "$QI/mods/emerald_3d_voxel_mod/colosseum" "$QI/mods/emerald_3d_voxel_mod/sprites"
  [ "$QA_ONLY" = stadium ] || rm -rf "$QI/mods/emerald_3d_voxel_mod/baseroms" "$QI/mod_storage"
fi
printf '%s\n' "$QI" > "$OUT/live.profile"

# 4. Enforce machine-wide < 4 MacOS/love cap (also respecting qa_run setup lock).
while :; do
  n=$(love_count)
  if [ "${n:-0}" -ge "$GAMES" ]; then sleep 2; continue; fi
  until mkdir /tmp/emerald-qa.setup 2>/dev/null; do stale /tmp/emerald-qa.setup; sleep 0.5; done; SETUP=1
  n=$(love_count)
  if [ "${n:-0}" -lt "$GAMES" ]; then break; fi
  rmdir /tmp/emerald-qa.setup; SETUP=; sleep 2
done

cp "$MAIN/options.lua" "$QI/options.lua"
QI="$QI" QZ="${QA_ZOOM:-0}" python3 - <<'PY'
import os, re
p = os.environ["QI"] + "/options.lua"
s = open(p, "rb").read()
s = re.sub(rb"\n  zoom = -?\d+,", b"\n  zoom = " + os.environ["QZ"].encode() + b",", s, count=1)
s = re.sub(rb"fireredCamera = \d+,", b"fireredCamera = 4,", s, count=1)
s = re.sub(rb'videoMode = "\w+",', b'videoMode = "windowed",', s, count=1)
open(p, "wb").write(s)
PY
U="$AS/pokemon-love2d/updates"
PAY=$(ls -t "$U"/gen1recomp-*.love 2>/dev/null | head -1)
[ "$BASE" = 0 ] || { rm -rf "$QI/updates"; PAY=; }
[ -n "$PAY" ] && { mkdir -p "$QI/updates"; cmp -s "$PAY" "$QI/updates/$(basename "$PAY")" || cp "$PAY" "$QI/updates/"; }

cd "$ENG" || exit 1
echo "[qa_power_tryp] identity $ID engine $([ "$BASE" = 0 ] && basename "${PAY:-app}" || basename "$ENG") files $FILES" > "$OUT/run.log"
EM_YAW=$YAW EM_LEVELS="$OUT/levels.lua" \
  POKEPORT_DRIVER=${EM_DRIVER:-$E/tools/drivers/em_power_driver.lua} \
  SDL_MAC_BACKGROUND_APP=${QA_SDL_BG:-1} \
  POKEPORT_BACKGROUND=${QA_BACKGROUND:-1} \
  POKEPORT_IDENTITY=$ID \
  POKEPORT_GAME=emerald \
  SHOT_DIR="$OUT" \
  QA_POWER="${QA_POWER:-1}" \
  QA_LIMIT="$LIMIT" \
  QA_MOD_SRC="$M" \
  QA_PROFILE_DIR="$QI" \
  EM_CASES="$OUT/cases.lua" \
  EM_WAIT=$WAIT \
  "${GAME[@]}" >> "$OUT/run.log" 2>&1 &
G=$!
echo "$G" > "$OUT/game.pid"
for _ in $(seq 1 60); do
  grep -q "loaded mod emerald_3d_voxel_mod\|EM QA\]" "$OUT/run.log" 2>/dev/null && break
  alive "$G" || break
  sleep 0.2
done
rmdir /tmp/emerald-qa.setup 2>/dev/null || true; SETUP=

# Wait until the game exits (continuous when LIMIT=0) or watchdog fires.
if [ "$LIMIT" -le 0 ]; then
  wait "$G" 2>/dev/null || true
else
  for _ in $(seq 1 "$LIMIT"); do alive "$G" || break; sleep 1; done
  if alive "$G"; then
    kill "$G" 2>/dev/null || true; sleep 2; alive "$G" && kill -9 "$G" 2>/dev/null || true
    echo "WATCHDOG: stopped after ${LIMIT}s" >> "$OUT/run.log"
  fi
  wait "$G" 2>/dev/null || true
fi
G=
echo "shots $(ls "$OUT"/*.png 2>/dev/null | wc -l | tr -d ' ')  fallback $(grep -c fallback "$OUT/run.log")  ($ID)"
