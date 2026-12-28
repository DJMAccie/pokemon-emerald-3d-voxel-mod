#!/bin/bash
# usage: [VIA=link|net] [WAN='{"delay":150}'] [PACE=60] [RELAY=relay_min.lua] run.sh <scenario> <name>   each client has its own bad road
POC=$(cd "$(dirname "$0")" && pwd); ENGINE=${ENGINE:-WORK/ti/engine}; S=$1; W=$POC/work/$2
export VIA=${VIA:-net} SEQ=recipient; WAN=${WAN:-{\}}; [ "$VIA" = link ] && WS=true || WS=false
rm -rf "$W"; mkdir -p "$W"; cd "$ENGINE"; export ENGINE
timeout 420 luajit "$POC/${RELAY:-relay_min.lua}" 0 "$W/port" > "$W/relay.log" 2>&1 & R=$!
for i in $(seq 100); do [ -s "$W/port" ] && break; sleep 0.05; done
PORT=$(cat "$W/port"); P=()
for w in host guest; do [ $w = host ] && SEED=${SEED1:-11} || SEED=${SEED2:-22}
  node "$POC/../tool/wan.js" "$(node -e 'console.log(JSON.stringify(Object.assign({to:+process.argv[2],ws:process.argv[3]==="true",seed:+process.argv[4]},JSON.parse(process.argv[1]))))' "$WAN" "$PORT" $WS $SEED)" "$W/port.$w" > "$W/wan.$w" 2>&1 < /dev/null & P+=($!); done
for i in $(seq 100); do [ -s "$W/port.host" ] && [ -s "$W/port.guest" ] && break; sleep 0.05; done
timeout 400 luajit "$POC/peer.lua" "$S" host  "$(cat $W/port.host)" "$W/host.out"  > "$W/host.log" 2>&1 & A=$!
timeout 400 luajit "$POC/peer.lua" "$S" guest "$(cat $W/port.guest)" "$W/guest.out" > "$W/guest.log" 2>&1 & B=$!
wait $A; RA=$?; wait $B; RB=$?
kill $R "${P[@]}" 2>/dev/null; wait $R "${P[@]}" 2>/dev/null
echo "== $2: host rc=$RA guest rc=$RB"
paste -d'|' "$W/host.out" "$W/guest.out" 2>/dev/null | cut -c1-230; cat "$W"/wan.*
exit $((RA|RB))
