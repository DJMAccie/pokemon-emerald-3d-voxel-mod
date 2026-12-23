#!/bin/bash
# Power-mode QA session: continuous, invisible, fast, with safe hot reload.
# Usage:
#   tools/qa_power.sh start  <abs outdir> ["lib/data files under test"]
#   tools/qa_power.sh shot   <abs outdir> MAP x y [level] [yaw] [hour] [name]
#   tools/qa_power.sh range  <abs outdir> x0,y0,x1,y1
#   tools/qa_power.sh reload <abs outdir> ["lib/data files under test"]
#   tools/qa_power.sh batch  <abs outdir> <batchfile>
#   tools/qa_power.sh status <abs outdir>
#   tools/qa_power.sh lua    <abs outdir> <file.lua> [lua value]   (runs the file in the game with global QAARG; it returns a command table)
#   tools/qa_power.sh stop   <abs outdir>
#
# Notes:
#   - Uses tools/qa_power_tryp.sh with EM_DRIVER=em_power_driver.lua, EM_TOUR=1,
#     QA_POWER=1 (no age limit, no idle exit), QA_ENGINE=the engine of the apps by default.
#   - A file name with a slash is relative to mod/ (e.g. data/gen3_heightmaps.lua);
#     a bare name is in mod/lib/ (e.g. Gen3Mass.lua).
#   - reload patches safe modules in-place inside the running game and rebuilds
#     the scene; unsafe modules automatically fall back to a full restart.
#   - batch runs one command per line from <batchfile>:
#       shot MAP x y [level] [yaw] [hour] [name]
#       range x0,y0,x1,y1
#   - Optional env: QA_ENGINE, QA_SRC, EM_HOUR, EM_NODARK, EM_TOUR, QA_ZOOM,
#     QA_ONLY, EM_IDLE (0=no idle exit), QA_LIMIT (0=no age limit),
#     EM_POWER_CAPTURE (canvas|screen), EM_POWER_HIDE (hide|offscreen|none),
#     EM_POWER_HEADLESS_APP (1|0), EM_POWER_FAST_BUILD (1|0).
set -u

E="$(cd "$(dirname "$0")/.." && pwd)"
DRIVER="$E/tools/drivers/em_power_driver.lua"
TRYP="$E/tools/qa_power_tryp.sh"

alive(){ [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }
abs_dir(){ case "$1" in /*) echo "$1" ;; *) echo "$PWD/$1" ;; esac; }
now_ms(){ perl -MTime::HiRes=time -e 'printf "%.0f\n", time*1000' 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))'; }
rel(){ case "$1" in */*) echo "$1" ;; *) echo "lib/$1" ;; esac; }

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
      echo "error power game exited before command $seq completed ($(cat "$out/exit_reason" 2>/dev/null || echo crashed))" >&2
      tail -n 20 "$out/run.log" 2>/dev/null >&2
      return 1
    fi
    if [ $(( $(date +%s) - start_ts )) -ge "$timeout" ]; then
      echo "error timed out waiting for command $seq (${timeout}s)" >&2
      return 1
    fi
    sleep 0.002
  done
  cat "$dpath"
}

ensure_running(){
  local out=$1 saved_files=""
  if is_running "$out"; then
    return 0
  fi
  [ -f "$out/live.files" ] && saved_files=$(cat "$out/live.files")
  if [ -f "$out/exit_reason" ]; then
    echo "notice: power game was stopped (exit: $(cat "$out/exit_reason" 2>/dev/null)); restarting..." >&2
  elif [ -f "$out/live.pid" ]; then
    echo "notice: power game died unexpectedly; restarting..." >&2
  fi
  cmd_start "$out" "$saved_files" || return 1
}

cmd_start(){
  local out files pid start_ts t0 t1
  out=$(abs_dir "${1:?missing outdir}")
  files=${2:-}
  if is_running "$out"; then
    echo "already running (pid $(cat "$out/live.pid")) for $out"
    return 0
  fi
  t0=$(now_ms)
  mkdir -p "$out/cmd" "$out/done"
  rm -f "$out/cmd"/*.lua "$out/cmd"/*.tmp "$out/done"/*.txt "$out/done"/*.tmp "$out/ready" "$out/exit_reason" "$out/live.pid"
  echo 0 > "$out/cmd.seq"
  printf '%s' "$files" > "$out/live.files"
  [ -f "$out/power.restarts" ] || echo 0 > "$out/power.restarts"

  if [ "${QA_ENGINE+x}" = "x" ]; then
    export QA_ENGINE
  else
    QA_ENGINE=$("$E/app/assemble.sh" --tag); export QA_ENGINE="gen1recomp-${QA_ENGINE#v}"
  fi
  export EM_DRIVER="$DRIVER"
  export EM_TOUR="${EM_TOUR:-1}"
  export QA_POWER=1
  export QA_LIMIT="${QA_LIMIT:-0}"
  export EM_IDLE="${EM_IDLE:-0}"
  export QA_FILES="$files"
  export QA_POWER_KEEP_PNG="${QA_POWER_KEEP_PNG:-1}"
  [ -n "${EM_HOUR+x}" ] && export EM_HOUR
  [ -n "${EM_NODARK+x}" ] && export EM_NODARK
  [ -n "${QA_SRC+x}" ] && export QA_SRC
  [ -n "${QA_ZOOM+x}" ] && export QA_ZOOM
  [ -n "${QA_ONLY+x}" ] && export QA_ONLY
  [ -n "${EM_POWER_CAPTURE+x}" ] && export EM_POWER_CAPTURE
  [ -n "${EM_POWER_HIDE+x}" ] && export EM_POWER_HIDE
  [ -n "${EM_POWER_HEADLESS_APP+x}" ] && export EM_POWER_HEADLESS_APP
  [ -n "${EM_POWER_FAST_BUILD+x}" ] && export EM_POWER_FAST_BUILD

  "$TRYP" "$files" "$out" "-" 7 0 60 > "$out/wrapper.log" 2>&1 &
  pid=$!
  echo "$pid" > "$out/live.pid"

  start_ts=$(date +%s)
  while [ ! -f "$out/ready" ]; do
    if ! alive "$pid"; then
      echo "error power game failed to start:" >&2
      cat "$out/wrapper.log" 2>/dev/null >&2
      tail -n 30 "$out/run.log" 2>/dev/null >&2
      rm -f "$out/live.pid"
      return 1
    fi
    if [ $(( $(date +%s) - start_ts )) -ge 180 ]; then
      echo "error timed out waiting for power game boot (180s)" >&2
      kill "$pid" 2>/dev/null || true
      return 1
    fi
    sleep 0.05
  done
  t1=$(now_ms)
  echo "started pid=$pid wall=$((t1-t0))ms $(cat "$out/ready") engine=${QA_ENGINE:-<default>} out=$out"
}

cmd_shot(){
  local out map x y level yaw hour name seq_n fields res first secs fb spath tm
  out=$(abs_dir "${1:?missing outdir}")
  map=${2:?missing MAP}
  x=${3:?missing x}
  y=${4:?missing y}
  level=${5:-}
  yaw=${6:-}
  hour=${7:-}
  name=${8:-}

  ensure_running "$out" || return 1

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
  tm=$(printf '%s\n' "$res" | sed -n 's/^timing=//p' | head -n 1)
  if [ "$first" != "ok" ]; then
    echo "$first (${secs:-?}s fallback=${fb:-?})" >&2
    return 1
  fi
  if [ -z "$spath" ] || [ ! -f "$spath" ]; then
    echo "error screenshot missing: ${spath:-<empty>} (${secs:-?}s fallback=${fb:-0})" >&2
    return 1
  fi
  echo "$spath ${secs}s fallback=${fb:-0}${tm:+ $tm}"
}

cmd_range(){
  local out box res first secs fb
  out=$(abs_dir "${1:?missing outdir}")
  if [ $# -ge 5 ]; then
    box="$2,$3,$4,$5"
  else
    box=${2:?missing x0,y0,x1,y1}
  fi
  ensure_running "$out" || return 1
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

cmd_status(){
  local out res first rc=0
  out=$(abs_dir "${1:?missing outdir}")
  if ! is_running "$out"; then
    local reason restarts=0
    reason=$(cat "$out/exit_reason" 2>/dev/null || echo "none")
    [ -f "$out/power.restarts" ] && restarts=$(cat "$out/power.restarts")
    echo "status=stopped exit=$reason restarts=$restarts"
    return 1
  fi
  res=$(send_cmd "$out" "{status=true}" 15) || return 1
  first=$(printf '%s\n' "$res" | sed -n '1p')
  if [ "$first" != "ok" ]; then
    echo "$first" >&2
    return 1
  fi
  local restarts=0
  [ -f "$out/power.restarts" ] && restarts=$(cat "$out/power.restarts")
  printf '%s\n' "$res" | tail -n +2
  echo "wrapper_pid=$(cat "$out/live.pid")"
  echo "restarts=$restarts"
  return $rc
}

cmd_batch(){
  local out bfile body res first secs fb
  out=$(abs_dir "${1:?missing outdir}")
  bfile=${2:?missing batchfile}
  [ -f "$bfile" ] || { echo "error batch file not found: $bfile" >&2; return 2; }
  ensure_running "$out" || return 1

  body=$(python3 - "$bfile" "$out" <<'PY'
import sys, re
bfile, outdir = sys.argv[1], sys.argv[2]
def lstr(s):
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"
items = []
seq = 0
with open(bfile) as f:
    for raw in f:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        cmd = parts[0]
        if cmd == "shot":
            if len(parts) < 4:
                sys.stderr.write(f"bad batch line: {line}\n"); sys.exit(2)
            seq += 1
            m, x, y = parts[1], parts[2], parts[3]
            level = parts[4] if len(parts) > 4 else "-"
            yaw = parts[5] if len(parts) > 5 else "-"
            hour = parts[6] if len(parts) > 6 else "-"
            name = parts[7] if len(parts) > 7 else "-"
            if name == "-":
                sl = re.sub(r"[^A-Za-z0-9._-]", "_", level)
                sy = re.sub(r"[^A-Za-z0-9._-]", "_", yaw)
                name = f"{m}_{sl}_{sy}_b{seq:04d}.png"
            fields = [f"map={lstr(m)}", f"x={x}", f"y={y}"]
            if level != "-": fields.append(f"level={level}")
            if yaw != "-": fields.append(f"yaw={yaw}")
            if hour != "-": fields.append(f"hour={hour}")
            fields.append(f"shot={lstr(name)}")
            items.append("{" + ",".join(fields) + "}")
        elif cmd == "range":
            box = ",".join(parts[1:]) if len(parts) > 2 else parts[1]
            items.append("{range=" + lstr(box) + "}")
        else:
            sys.stderr.write(f"unknown batch command: {line}\n"); sys.exit(2)
print("{batch={" + ",".join(items) + "}}")
PY
) || return $?

  res=$(send_cmd "$out" "$body" 300) || return 1
  first=$(printf '%s\n' "$res" | sed -n '1p')
  secs=$(printf '%s\n' "$res" | awk -F= '/^seconds=/{print $2; exit}')
  fb=$(printf '%s\n' "$res" | awk -F= '/^fallback=/{print $2; exit}')
  if [ "$first" != "ok" ]; then
    echo "$first (${secs:-?}s fallback=${fb:-?})" >&2
    return 1
  fi
  printf '%s\n' "$res" | sed -n '/^BATCH /p; /^\[OBJ\]/p; /^\[RMP\]/p'
  echo "# batch total ${secs}s fallback=${fb:-0}"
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
    sleep 0.1
  done
  if alive "$pid"; then
    kill "$pid" 2>/dev/null || true
    for i in $(seq 1 20); do
      alive "$pid" || break
      sleep 0.1
    done
  fi
  rm -f "$out/live.pid" "$out/ready"
  reason=$(cat "$out/exit_reason" 2>/dev/null || echo "term")
  echo "stopped (exit: $reason)"
}

do_restart(){
  local out=$1 files=$2 reason=$3 t0 t1 rcnt=0
  t0=$(now_ms)
  [ -f "$out/power.restarts" ] && rcnt=$(cat "$out/power.restarts")
  rcnt=$((rcnt + 1))
  echo "$rcnt" > "$out/power.restarts"
  echo "reload: path=restart reason=$reason"
  cmd_stop "$out"
  QA_POWER_KEEP_PNG=1 cmd_start "$out" "$files" || return $?
  t1=$(now_ms)
  echo "reload: done path=restart wall=$((t1-t0))ms"
}

cmd_reload(){
  local out files M profile changed=() f rpath t0 t1
  out=$(abs_dir "${1:?missing outdir}")
  if [ $# -ge 2 ]; then
    files=$2
  elif [ -f "$out/live.files" ]; then
    files=$(cat "$out/live.files")
  else
    files=""
  fi
  M="${QA_SRC:-$E/mod}"

  if ! is_running "$out"; then
    do_restart "$out" "$files" "game not running"
    return $?
  fi

  profile=$(cat "$out/live.profile" 2>/dev/null || echo "")
  if [ -z "$profile" ] || [ ! -d "$profile/mods/emerald_3d_voxel_mod" ]; then
    do_restart "$out" "$files" "missing live profile dir"
    return $?
  fi

  t0=$(now_ms)
  # Copy only changed files from QA_SRC (or mod/) into the live QA profile.
  # If caller explicitly passed a file list, also check every listed file.
  local list="$files"
  if [ -z "$list" ]; then
    # Scan mod/lib and mod/data against the live copy? Only copy files that differ!
    list=$(cd "$M" && find lib data -name '*.lua' 2>/dev/null | sort | sed 's|^lib/||')
  fi

  for f in $list; do
    rpath=$(rel "$f")
    if [ ! -f "$M/$rpath" ]; then
      echo "error source file missing: $M/$rpath" >&2
      return 2
    fi
    if [ ! -f "$profile/mods/emerald_3d_voxel_mod/$rpath" ] || ! cmp -s "$M/$rpath" "$profile/mods/emerald_3d_voxel_mod/$rpath"; then
      mkdir -p "$(dirname "$profile/mods/emerald_3d_voxel_mod/$rpath")"
      cp "$M/$rpath" "$profile/mods/emerald_3d_voxel_mod/$rpath"
      changed+=("$f")
    fi
  done

  if [ "${#changed[@]}" -eq 0 ]; then
    echo "reload: path=noop (no changed files)"
    return 0
  fi

  printf '%s' "$files" > "$out/live.files"

  # Build Lua list of changed files and attempt in-process hot reload.
  local lua_files=""
  for f in "${changed[@]}"; do
    [ -n "$lua_files" ] && lua_files="$lua_files,"
    lua_files="$lua_files$(lua_str "$f")"
  done

  local res first action reason secs fb reloaded rebuild_ms
  res=$(send_cmd "$out" "{reload={files={$lua_files},profile=$(lua_str "$profile")}}" 120) || {
    do_restart "$out" "$files" "hot reload failed or game exited"
    return $?
  }
  first=$(printf '%s\n' "$res" | sed -n '1p')
  action=$(printf '%s\n' "$res" | awk -F= '/^reload_action=/{print $2; exit}')
  reason=$(printf '%s\n' "$res" | sed -n 's/^reason=//p' | head -n 1)
  secs=$(printf '%s\n' "$res" | awk -F= '/^seconds=/{print $2; exit}')
  fb=$(printf '%s\n' "$res" | awk -F= '/^fallback=/{print $2; exit}')
  reloaded=$(printf '%s\n' "$res" | sed -n 's/^reloaded=//p' | head -n 1)
  rebuild_ms=$(printf '%s\n' "$res" | awk -F= '/^rebuild_ms=/{print $2; exit}')

  if [ "$first" != "ok" ]; then
    echo "reload: path=error ($first)" >&2
    return 1
  fi
  if [ "$action" = "restart" ]; then
    do_restart "$out" "$files" "${reason:-unsafe module}"
    return $?
  fi
  t1=$(now_ms)
  echo "reload: path=hot reloaded=${reloaded:-?} rebuild=${rebuild_ms:-?}ms cmd=${secs:-?}s wall=$((t1-t0))ms fallback=${fb:-0}"
}

case "${1:-}" in
  start)  shift; cmd_start "$@" ;;
  shot)   shift; cmd_shot "$@" ;;
  range)  shift; cmd_range "$@" ;;
  reload) shift; cmd_reload "$@" ;;
  batch)  shift; cmd_batch "$@" ;;
  status) shift; cmd_status "$@" ;;
  lua)    shift; out=$(abs_dir "${1:?missing outdir}"); ensure_running "$out" || exit 1; send_cmd "$out" "(function() QAARG=${3:-nil}; return dofile($(lua_str "$(abs_dir "${2:?missing lua file}")")) end)()" ;;
  stop)   shift; cmd_stop "$@" ;;
  *)
    sed -n '2,18p' "$0" >&2
    exit 2
    ;;
esac
