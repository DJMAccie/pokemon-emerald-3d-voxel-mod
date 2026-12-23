#!/bin/bash
# Fast live QA session: keep ONE Emerald QA game open and send commands.
# Usage:
#   tools/qa_live.sh start  <abs outdir> ["lib files under test"]
#   tools/qa_live.sh shot   <abs outdir> MAP x y [level] [yaw] [hour] [name]
#   tools/qa_live.sh range  <abs outdir> x0,y0,x1,y1
#   tools/qa_live.sh reload <abs outdir> ["lib files under test"]
#   tools/qa_live.sh stop   <abs outdir>
# Notes:
#   - Uses tools/qa_tryp.sh with EM_DRIVER=em_live_driver.lua, EM_TOUR=1,
#     QA_LIMIT=400, and QA_ENGINE=the engine of the apps by default.
#   - Pass QA_ENGINE= (empty) to select the default installed app engine.
#   - Optional env: EM_IDLE (idle exit s, default 120), EM_HOUR, EM_NODARK,
#     EM_TOUR, QA_LIMIT (max 400), QA_SRC, QA_ZOOM, QA_ONLY.
#   - In shot, yaw is in radians; pass "-" for any optional arg to keep last value.
#   - shot auto-starts a live game if none is running for <outdir>.
#   - reload restarts the game with the new files (in-process reload is unsafe).
set -u
# One game for all: while the Emerald server is on (tools/em_server.py) nothing else starts a game.
if [ -z "${EM_SERVER:-}" ] && [ -z "${QA_OWN_GAME:-}" ] && ls "$(cd "$(dirname "$0")/.." && pwd)"/scratch/server/w*/worker >/dev/null 2>&1; then
  echo "refused: the Emerald server is on. Use scratch/snapA/live.sh or tools/em_server.py job (no launch)." >&2; exit 3
fi

E="$(cd "$(dirname "$0")/.." && pwd)"
DRIVER="$E/tools/drivers/em_live_driver.lua"

alive(){ [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }

abs_dir(){
  case "$1" in
    /*) echo "$1" ;;
    *) echo "$PWD/$1" ;;
  esac
}

is_running(){
  local out=$1 pid
  [ -f "$out/live.pid" ] || return 1
  pid=$(cat "$out/live.pid" 2>/dev/null)
  alive "$pid"
}

next_seq(){
  local out=$1 n=0
  [ -f "$out/cmd.seq" ] && n=$(cat "$out/cmd.seq" 2>/dev/null || echo 0)
  n=$((n + 1))
  echo "$n" > "$out/cmd.seq"
  printf '%04d' "$n"
}

lua_str(){
  printf "'%s'" "$(printf '%s' "$1" | sed "s/\\\\/\\\\\\\\/g; s/'/\\\\'/g")"
}

send_cmd(){
  local out=$1 body=$2 timeout=${3:-180} seq cpath dpath pid start_ts
  seq=$(next_seq "$out")
  cpath="$out/cmd/$seq.lua"
  dpath="$out/done/$seq.txt"
  rm -f "$dpath"
  printf 'return %s\n' "$body" > "$cpath.tmp"
  mv "$cpath.tmp" "$cpath"
  pid=$(cat "$out/live.pid" 2>/dev/null)
  start_ts=$(date +%s)
  while [ ! -f "$dpath" ]; do
    if ! alive "$pid"; then
      echo "error live game exited before command $seq completed ($(cat "$out/exit_reason" 2>/dev/null || echo crashed))" >&2
      tail -n 20 "$out/run.log" 2>/dev/null >&2
      return 1
    fi
    if [ $(( $(date +%s) - start_ts )) -ge "$timeout" ]; then
      echo "error timed out waiting for command $seq (${timeout}s)" >&2
      return 1
    fi
    sleep 0.05
  done
  cat "$dpath"
}

cmd_start(){
  local out files pid start_ts first_ts
  out=$(abs_dir "${1:?missing outdir}")
  files=${2:-}
  if is_running "$out"; then
    echo "already running (pid $(cat "$out/live.pid")) for $out"
    return 0
  fi
  mkdir -p "$out/cmd" "$out/done"
  rm -f "$out/cmd"/*.lua "$out/cmd"/*.tmp "$out/done"/*.txt "$out/done"/*.tmp "$out/ready" "$out/exit_reason" "$out/live.pid"
  echo 0 > "$out/cmd.seq"
  printf '%s' "$files" > "$out/live.files"

  if [ "${QA_ENGINE+x}" = "x" ]; then
    export QA_ENGINE
  else
    QA_ENGINE=$("$E/app/assemble.sh" --tag); export QA_ENGINE="gen1recomp-${QA_ENGINE#v}"
  fi
  export EM_DRIVER="$DRIVER"
  export EM_TOUR="${EM_TOUR:-1}"
  export QA_LIMIT="${QA_LIMIT:-400}"
  export EM_IDLE="${EM_IDLE:-120}"
  [ -n "${EM_HOUR+x}" ] && export EM_HOUR
  [ -n "${EM_NODARK+x}" ] && export EM_NODARK
  [ -n "${QA_SRC+x}" ] && export QA_SRC
  [ -n "${QA_ZOOM+x}" ] && export QA_ZOOM
  [ -n "${QA_ONLY+x}" ] && export QA_ONLY

  (caffeinate -d -u -t 600 >/dev/null 2>&1 &)
  "$E/tools/qa_tryp.sh" "$files" "$out" "-" 7 0 60 > "$out/wrapper.log" 2>&1 &
  pid=$!
  echo "$pid" > "$out/live.pid"

  start_ts=$(date +%s); first_ts=$start_ts
  while [ ! -f "$out/ready" ]; do
    if ! alive "$pid"; then
      echo "error live game failed to start:" >&2
      cat "$out/wrapper.log" 2>/dev/null >&2
      tail -n 30 "$out/run.log" 2>/dev/null >&2
      rm -f "$out/live.pid"
      return 1
    fi
    # the wait for a free game copy (no run.log yet) does not count as boot time
    [ "$out/run.log" -nt "$out/live.files" ] || [ $(( $(date +%s) - first_ts )) -ge 1800 ] || start_ts=$(date +%s)
    if [ $(( $(date +%s) - start_ts )) -ge 180 ]; then
      echo "error timed out waiting for live game boot (180s)" >&2
      kill "$pid" 2>/dev/null || true
      return 1
    fi
    sleep 0.2
  done
  echo "started pid=$pid $(cat "$out/ready") engine=${QA_ENGINE:-<default>} out=$out"
}

cmd_shot(){
  local out map x y level yaw hour name seq_n fields res first secs fb spath
  out=$(abs_dir "${1:?missing outdir}")
  map=${2:?missing MAP}
  x=${3:?missing x}
  y=${4:?missing y}
  level=${5:-}
  yaw=${6:-}
  hour=${7:-}
  name=${8:-}

  if ! is_running "$out"; then
    local saved_files=""
    [ -f "$out/live.files" ] && saved_files=$(cat "$out/live.files")
    cmd_start "$out" "$saved_files" || return 1
  fi

  if [ -z "$name" ] || [ "$name" = "-" ]; then
    seq_n=$(cat "$out/cmd.seq" 2>/dev/null || echo 0)
    seq_n=$((seq_n + 1))
    local safe_l=${level:-keep} safe_y=${yaw:-keep}
    safe_l=$(printf '%s' "$safe_l" | tr -c 'A-Za-z0-9._-' '_')
    safe_y=$(printf '%s' "$safe_y" | tr -c 'A-Za-z0-9._-' '_')
    name=$(printf '%s_%s_%s_%04d.png' "$map" "$safe_l" "$safe_y" "$seq_n")
  fi

  fields="map=$(lua_str "$map"),x=$x,y=$y"
  [ -n "$level" ] && [ "$level" != "-" ] && fields="$fields,level=$level"
  [ -n "$yaw" ] && [ "$yaw" != "-" ] && fields="$fields,yaw=$yaw"
  [ -n "$hour" ] && [ "$hour" != "-" ] && fields="$fields,hour=$hour"
  fields="$fields,shot=$(lua_str "$name")"

  res=$(send_cmd "$out" "{$fields}" 180) || return 1
  first=$(printf '%s\n' "$res" | sed -n '1p')
  secs=$(printf '%s\n' "$res" | awk -F= '/^seconds=/{print $2; exit}')
  fb=$(printf '%s\n' "$res" | awk -F= '/^fallback=/{print $2; exit}')
  spath=$(printf '%s\n' "$res" | sed -n 's/^shot=//p' | head -n 1)
  if [ "$first" != "ok" ]; then
    echo "$first (${secs:-?}s fallback=${fb:-?})" >&2
    return 1
  fi
  if [ -z "$spath" ] || [ ! -f "$spath" ]; then
    echo "error screenshot missing: ${spath:-<empty>} (${secs:-?}s fallback=${fb:-0})" >&2
    return 1
  fi
  echo "$spath ${secs}s fallback=${fb:-0}"
}

cmd_range(){
  local out box res first secs fb
  out=$(abs_dir "${1:?missing outdir}")
  if [ $# -ge 5 ]; then
    box="$2,$3,$4,$5"
  else
    box=${2:?missing x0,y0,x1,y1}
  fi
  if ! is_running "$out"; then
    echo "error no live game running for $out" >&2
    return 1
  fi
  res=$(send_cmd "$out" "{range=$(lua_str "$box")}" 60) || return 1
  first=$(printf '%s\n' "$res" | sed -n '1p')
  secs=$(printf '%s\n' "$res" | awk -F= '/^seconds=/{print $2; exit}')
  fb=$(printf '%s\n' "$res" | awk -F= '/^fallback=/{print $2; exit}')
  if [ "$first" != "ok" ]; then
    echo "$first (${secs:-?}s fallback=${fb:-?})" >&2
    return 1
  fi
  printf '%s\n' "$res" | sed -n '/^\[/p'
  echo "# range ${secs}s fallback=${fb:-0}"
}

cmd_stop(){
  local out pid i reason
  out=$(abs_dir "${1:?missing outdir}")
  if ! is_running "$out"; then
    rm -f "$out/live.pid" "$out/ready"
    reason=$(cat "$out/exit_reason" 2>/dev/null || echo "")
    echo "not running${reason:+ (last exit: $reason)}"
    return 0
  fi
  pid=$(cat "$out/live.pid")
  send_cmd "$out" "{quit=true}" 20 >/dev/null 2>&1 || true
  for i in $(seq 1 40); do
    alive "$pid" || break
    sleep 0.5
  done
  if alive "$pid"; then
    kill "$pid" 2>/dev/null || true
    for i in $(seq 1 20); do
      alive "$pid" || break
      sleep 0.5
    done
  fi
  rm -f "$out/live.pid" "$out/ready"
  reason=$(cat "$out/exit_reason" 2>/dev/null || echo "term")
  echo "stopped (exit: $reason)"
}

cmd_reload(){
  local out files keep
  out=$(abs_dir "${1:?missing outdir}")
  if [ $# -ge 2 ]; then
    files=$2
  elif [ -f "$out/live.files" ]; then
    files=$(cat "$out/live.files")
  else
    files=""
  fi
  echo "reload: restarting live game (in-process reload is unsafe due to private V.require cache and non-idempotent install hooks)"
  keep="$out/.reload_keep"
  rm -rf "$keep"
  mkdir -p "$keep"
  for p in "$out"/*.png; do
    [ -f "$p" ] && mv "$p" "$keep/"
  done
  cmd_stop "$out"
  local rc=0
  cmd_start "$out" "$files" || rc=$?
  for p in "$keep"/*.png; do
    [ -f "$p" ] && mv "$p" "$out/"
  done
  rmdir "$keep" 2>/dev/null || true
  return $rc
}

case "${1:-}" in
  start)  shift; cmd_start "$@" ;;
  shot)   shift; cmd_shot "$@" ;;
  range)  shift; cmd_range "$@" ;;
  reload) shift; cmd_reload "$@" ;;
  stop)   shift; cmd_stop "$@" ;;
  *)
    sed -n '2,18p' "$0" >&2
    exit 2
    ;;
esac
