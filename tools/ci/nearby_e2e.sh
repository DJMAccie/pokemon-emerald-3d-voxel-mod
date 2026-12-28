#!/bin/bash
# tools/ci/nearby_e2e.sh [one] : two players, each in an own process, find each other with src/nearby of the assembled app and then really fight and trade, in and between the three generations.
# The host is also killed: in the middle of a fight, and in the middle of a trade; then nobody may lose a Pokemon and nobody may have it twice. "one" = only the tests with this text in their name.
# Needs luajit, luasocket, git, perl, rsync and the engine in gen1recomp/. No ROM. Everything stays on this computer. E3D_LOVE = LÖVE: also starts the real app two and three times (needs xvfb). E3D_KEEP = folder to keep.
set -u
R="$(cd "$(dirname "$0")/../.." && pwd)"; W=${E3D_KEEP:-$(mktemp -d)}; mkdir -p "$W"; ONLY=${1:-}
X=; trap 'kill $(cat "$W"/apps*/*.pid 2> /dev/null) $X 2> /dev/null; [ -n "${E3D_KEEP:-}" ] || rm -rf "$W"' EXIT; trap 'exit 1' INT TERM      # the players without a screen stop by themselves
APP=${E3D_APP:-$W/app}; [ -d "$APP" ] || bash "$R/app/assemble.sh" "$APP" > "$W/assemble.log" || { cat "$W/assemble.log"; exit 1; }
port=$((20000 + RANDOM % 1000 * 16)); jobs=0
get() { sed -n "s/^$2=//p" "$1/out" 2>/dev/null | tail -1; }
wait_for() { for _ in $(seq "$3"); do grep -qs "^$2" "$1/out" && return; sleep .1; done; return 1; }

# test <name> <what must happen> <what they do> <game> <game> [VAR=value ...]
one() {
  local name=$1 want=$2 play=$3 a=$4 b=$5 d="$W/$1" p=$port bad="" kill="" a1 b1 hold; shift 5
  mkdir -p "$d/a" "$d/b"; cd "$R/gen1recomp"
  for v in "$@"; do export "$v"; done; kill=${E3D_KILL:-}
  local peer=(timeout -k 5 200 luajit "$R/tools/ci/nearby/peer.lua" "$APP" "$p")
  "${peer[@]}" "$d/a" first "$play" "$a" "$b" > "$d/a/log" 2>&1 & a1=$!
  wait_for "$d/a" meets 200
  "${peer[@]}" "$d/b" second "$play" "$b" "$a" > "$d/b/log" 2>&1 & b1=$!
  wait $a1 2> /dev/null; local ra=$?
  if [ -n "$kill" ] && [ "$play" != battle ] && [ "$play" != desk_battle ]; then
    # on this one computer the other must not take the same port, so that the book of the dead host stays his. Then he starts his game again
    luajit -e "package.path='/usr/share/lua/5.1/?.lua;'..package.path package.cpath='/usr/lib/x86_64-linux-gnu/lua/5.1/?.so;'..package.cpath; local s = require('socket'); local t = s.tcp4(); t:setoption('reuseaddr', true); assert(t:bind('*', $p)); t:listen(); s.sleep(150)" & hold=$!
    sleep "${E3D_AWAY:-4}"; mkdir "$d/a/before"; mv "$d/a/out" "$d/a/before/"
    E3D_KILL= "${peer[@]}" "$d/a" first settle "$a" "$b" > "$d/a/log2" 2>&1; ra=$?
    kill $hold; wait $hold 2> /dev/null
  fi
  wait $b1; local rb=$?
  # a player who was killed in a fight has no end
  [ $rb = 0 ] || bad="second $rb"; [ $ra = 0 ] || [ "$want" = ends ] || bad="$bad first $ra"
  [ "$want" = ends ] || diff <(grep ^same. "$d/a/out") <(grep ^same. "$d/b/out") > /dev/null || bad="$bad not the same"
  [ "$(get "$d/b" dropped)" = 0 ] || bad="$bad dropped"
  local owners; owners=$(get "$d/a" party | sed -E 's/[^ ]*://g')/$(get "$d/b" party | sed -E 's/[^ ]*://g')
  case $want in
    fight) case "$(get "$d/a" result | cut -d' ' -f1)$(get "$d/b" result | cut -d' ' -f1)" in winlose | losewin | drawdraw) ;; *) bad="$bad no winner" ;; esac ;;
    ends) [ -n "$(get "$d/b" result)" ] || bad="$bad no end" ;;                      # it stops and he can go on
    traded) case "$owners" in "BLUE RED"*/RED*) ;; *) bad="$bad owners $owners" ;; esac; [ "$(get "$d/a" pending)$(get "$d/b" pending)" = 00 ] || bad="$bad pending" ;;
    kept) case "$owners" in "RED RED"*/BLUE*) ;; *) bad="$bad owners $owners" ;; esac; [ "$(get "$d/a" pending)$(get "$d/b" pending)" = 00 ] || bad="$bad pending" ;;
  esac
  local more; more="$(get "$d/a" result)$(get "$d/a" state) | $(get "$d/b" result)$(get "$d/b" state), line cut $(get "$d/b" reconnects)x$([ "$want" != ends ] || echo ", $(get "$d/b" over) s after the last turn")"
  if [ -z "$bad" ]; then echo "ok   $name: $more"; else echo "FAIL $name:$bad: $more"; grep -A8 '^error' "$d/a/out" "$d/b/out" | cut -c1-300; touch "$W/failed"; fi
}
try() { [[ "$1" == *"$ONLY"* ]] || return 0; port=$((port + 16)); jobs=$((jobs + 1)); one "$@" & if [ $((jobs % 6)) = 0 ]; then wait; fi; }

for g in "red red" "blue yellow" "gold gold" "silver crystal" "emerald emerald" "ruby firered" "red gold" "red emerald" "yellow firered" "crystal emerald" "leafgreen gold"; do set -- $g; try "battle-$1-$2" fight battle "$1" "$2"; done
for g in "emerald emerald" "emerald firered" "ruby emerald" "sapphire ruby" "firered leafgreen"; do set -- $g; try "desk-battle-$1-$2" fight desk_battle "$1" "$2"; done
for g in "red red" "blue yellow" "gold silver" "red gold" "crystal yellow" "red emerald" "emerald red" "gold emerald" "ruby silver" "leafgreen yellow"; do set -- $g; try "trade-$1-$2" traded trade "$1" "$2"; done
for g in "emerald emerald" "emerald firered" "leafgreen emerald" "ruby emerald" "sapphire ruby" "firered leafgreen"; do set -- $g; try "desk-trade-$1-$2" traded desk_trade "$1" "$2"; done
for g in "emerald emerald" "ruby firered" "emerald sapphire" "leafgreen emerald"; do set -- $g; try "board-trade-$1-$2" traded board_trade "$1" "$2"; done
for g in "emerald ruby" "firered emerald"; do set -- $g; try "desk-two-battles-$1-$2" fight desk_battles "$1" "$2"; done      # after each other at one table, one of the two is slow
try "desk-trade-not-champion" kept desk_trade emerald firered E3D_FLAGS=no
for n in 1 4 9 16 30 50; do
  for g in "red red" "gold gold" "gold emerald"; do set -- $g; try "battle-cut-$n-$1-$2" fight battle "$1" "$2" E3D_CUT=$n; done
  try "desk-battle-cut-$n" fight desk_battle emerald firered E3D_CUT=$n
done
for n in 2 4 6 7 8 9 10; do try "trade-cut-$n-red-gold" traded trade red gold E3D_CUT=$n; done
for n in 1 4 7 9 10 11 12 13 14 15; do try "desk-trade-cut-$n" traded desk_trade emerald emerald E3D_CUT=$n; done
for n in 2 4 6 7 8 9 10; do try "board-trade-cut-$n" traded board_trade ruby firered E3D_CUT=$n; done
for g in "red red" "gold gold" "red emerald" "emerald emerald"; do set -- $g; try "battle-host-killed-$1-$2" ends battle "$1" "$2" E3D_KILL=battle; done
try "desk-battle-host-killed" ends desk_battle emerald firered E3D_KILL=battle
for k in confirm:kept book:traded one:traded; do
  try "trade-host-killed-${k%:*}-red-gold" "${k#*:}" trade red gold E3D_KILL=${k%:*}; try "trade-host-killed-${k%:*}-emerald-red" "${k#*:}" trade emerald red E3D_KILL=${k%:*}
  try "desk-trade-host-killed-${k%:*}" "${k#*:}" desk_trade emerald emerald E3D_KILL=${k%:*} E3D_DESK=1; try "board-trade-host-killed-${k%:*}" "${k#*:}" board_trade emerald ruby E3D_KILL=${k%:*} E3D_DESK=1
done
wait

# The real app, two and three times on this computer, with its own threads, ports and network list. They meet, the host is killed (or closes his window), the others meet again and he comes back.
apps() {
  local round=$1 names=(ANNA BERT CARL) n=$((2 + $1 % 2)) out="$W/apps$1" who other host="" began took=""; mkdir -p "$out"; names=("${names[@]:0:n}")
  start() { rm -f "$out/$1.txt"; E3D_OUT="$out" E3D_WHO=$1 HOME="$out/$1" XDG_DATA_HOME="$out/$1/data" "$E3D_LOVE" --fused "$W/app-test" >> "$out/$1.log" 2>&1 & echo $! > "$out/$1.pid"; disown; }
  together() {                                                  # everybody shows the names of all the others, and there is one host
    local hosts=0 want
    for who in "$@"; do
      want=$(for other in "$@"; do [ "$other" = "$who" ] || echo "$other"; done | paste -sd,)
      grep -q "^online online .* here:$want\.$" "$out/$who.txt" 2> /dev/null || return 1
      ! grep -q ' host ' "$out/$who.txt" || { hosts=$((hosts + 1)); host=$who; }
    done
    [ $hosts = 1 ]
  }
  meet() { began=$(date +%s%N); for _ in $(seq 300); do together "$@" && { took="$took $((($(date +%s%N) - began) / 1000000)) ms,"; return; }; sleep .1; done; echo "FAIL apps, round $round: not together: $*"; grep -H . "$out"/*.txt "$out"/*.error; touch "$W/failed"; return 1; }
  for who in "${names[@]}"; do mkdir -p "$out/$who/data"; start "$who"; sleep "0.$((RANDOM % 9))"; done
  if meet "${names[@]}"; then
    if [ "$round" -le 2 ]; then for who in "${names[@]}"; do touch "$out/$who.shot"; done; sleep 1; for who in "${names[@]}"; do mv "$out/$who.png" "$out/$who-together.png"; done; fi
    local gone=$host left=(); for who in "${names[@]}"; do [ "$who" = "$gone" ] || left+=("$who"); done
    if [ $((round % 4)) -lt 2 ]; then kill -9 "$(cat "$out/$gone.pid")"; else touch "$out/$gone.quit"; fi
    if meet "${left[@]}"; then start "$gone"; meet "${names[@]}" && echo "ok   apps, round $round: ${#names[@]} apps, together after$took slowest frames $(cut -d' ' -f4 "$out"/*.txt | grep 0 | paste -sd' ')"; fi
  fi
  kill $(cat "$out"/*.pid) 2> /dev/null; rm "$out"/*.pid; sleep 1
  ! ls "$out"/*.error > /dev/null 2>&1 || { cat "$out"/*.error; touch "$W/failed"; }
}
if [ -n "${E3D_LOVE:-}" ] && [[ apps == *"$ONLY"* ]]; then
  cp -r "$APP" "$W/app-test"; cat "$R/tools/ci/nearby/app_hook.lua" >> "$W/app-test/main.lua"
  Xvfb :97 -screen 0 1280x800x24 > /dev/null 2>&1 & X=$!
  export DISPLAY=:97; sleep 1
  for round in $(seq "${E3D_ROUNDS:-10}"); do jobs=$((jobs + 1)); apps "$round"; done
fi
[ ! -e "$W/failed" ] || { echo "nearby e2e: something failed"; exit 1; }
echo "nearby e2e: $jobs tests passed"
