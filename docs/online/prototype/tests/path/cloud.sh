#!/bin/bash
# usage: WAN='{...}' cloud.sh <scenario> <name>: real client -> our line -> bad road (TCP) -> real workerd on $CLOUD
POC=$(cd "$(dirname "$0")" && pwd); ENGINE=WORK/ti/engine; S=$1; W=$POC/work/$2
export VIA=link SEQ=${SEQ:-recipient} ENGINE; WAN=${WAN:-{\}}; rm -rf "$W"; mkdir -p "$W"; cd "$ENGINE"; P=()
for w in host guest; do [ $w = host ] && SEED=${SEED1:-11} || SEED=${SEED2:-22}
  node "$POC/../tool/wan.js" "$(node -e 'console.log(JSON.stringify(Object.assign({to:+process.argv[2],ws:false,seed:+process.argv[3]},JSON.parse(process.argv[1]))))' "$WAN" "$CLOUD" $SEED)" "$W/port.$w" > "$W/wan.$w" 2>&1 < /dev/null & P+=($!); done
for i in $(seq 100); do [ -s "$W/port.host" ] && [ -s "$W/port.guest" ] && break; sleep 0.05; done
timeout 200 luajit "$POC/peer.lua" "$S" host  "$(cat $W/port.host)" "$W/host.out"  > "$W/host.log" 2>&1 & A=$!
timeout 200 luajit "$POC/peer.lua" "$S" guest "$(cat $W/port.guest)" "$W/guest.out" > "$W/guest.log" 2>&1 & B=$!
wait $A; RA=$?; wait $B; RB=$?; kill "${P[@]}" 2>/dev/null; wait "${P[@]}" 2>/dev/null
echo "$S $2 rc=$RA/$RB | $(paste -d'|' "$W/host.out" "$W/guest.out" 2>/dev/null | grep -E '^(result|result.outcome|error|state|onDisk|inGame|hostHp|seat0Hp|duplicates|dropped|reconnects|hidden|seconds|away)=' | cut -c1-80 | tr '\n' ' ') $(cat $W/wan.* | tr '\n' ' ')"
exit $((RA|RB))
