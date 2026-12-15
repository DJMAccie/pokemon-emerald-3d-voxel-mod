#!/bin/bash
# Second half of the game review (the first is tools/review_sweep.sh): map crossings, battle models 1-386, battles, Fly,
# the start menu, the wild Pokemon, cave entrances. Four games at once, about 15 min.
#   QA_ENGINE=gen1recomp-0.4.13 tools/review_play.sh <outdir> [cross models battle fly menu wild caves]
# Each job is <outdir>/<job>/run.log with its shots; the summary at the end prints what is wrong, per job.
set -u
mkdir -p "$1"; OUT=$(cd "$1" && pwd); E="$(cd "$(dirname "$0")/.." && pwd)"; shift; D="$E/tools/drivers"; WANT=" ${*:-cross models battle fly menu wild caves} "
export EM_TOUR=1 QA_LIMIT=400 EM_DEXNAMES="$E/mod/data/battle_species_dex_386.lua"
has(){ case "$WANT" in *" $1 "*) return 0;; esac; return 1; }
job(){ n=$1 d=$2 c=$3 l=$4; shift 4; while [ "$(jobs -rp | wc -l)" -ge "${SWEEP_PAR:-4}" ]; do sleep 1; done
 env "$@" EM_DRIVER="$D/$d" "$E/tools/qa_tryp.sh" "${SWEEP_FILES:-Gen3Scene.lua}" "$OUT/$n" "$c" "$l" 0 "${WAIT:-60}" > "$OUT/$n.txt" 2>&1 & sleep 3; }
has cross && for i in 1 2 3 4; do job "cross$i" em_review_cross_driver.lua - 7 EM_PART=$i/4 EM_LEVEL=7 EM_TOUR=; done
has models && for r in "1 130" "131 251" "252 386"; do set -- $r; job "models$1" em_modelcov_driver.lua - 4 EM_FROM=$1 EM_TO=$2; done
has battle && for s in "4 25" "252 261" "384 383" "258 130" "94 350" "249 382"; do set -- $s; job "battle$1-$2" em_battle_driver.lua - 4 EM_PLAYER_SPECIES=$1 EM_FOE_SPECIES=$2; done
has fly && for f in short land sea mountain iso isofrom home long; do job "fly-$f" em_fly_driver.lua - 7 EM_FLIGHT=$f; done
has menu && job menu em_review_menu_driver.lua - 7 EM_LEVEL=7
has wild && job wild em_wildcensus_driver.lua - 4 "EM_MAPS=EM_ROUTE101 EM_ROUTE110 EM_ROUTE119 EM_ROUTE113 EM_ROUTE124 EM_PETALBURG_WOODS EM_SAFARI_ZONE_SOUTH"
# the player stands 3 cells north of (above) each door; Verdanturf, Lilycove and the Sky Pillar door have no room there
has caves && WAIT=40 job caves em_views_driver.lua "{'EM_EVER_GRANDE_CITY',18,38},{'EM_EVER_GRANDE_CITY',18,24},{'EM_LILYCOVE_CITY',70,8},{'EM_ROUTE103',45,3},{'EM_ROUTE105',9,17},{'EM_ROUTE106',48,13},{'EM_ROUTE111',29,84},{'EM_ROUTE111',19,55},{'EM_ROUTE112',11,33},{'EM_ROUTE112',22,7},{'EM_ROUTE114',8,60},{'EM_ROUTE115',27,34},{'EM_ROUTE116',47,5},{'EM_ROUTE116',65,7},{'EM_ROUTE120',7,52},{'EM_ROUTE125',22,16},{'EM_ROUTE131',36,3},{'EM_SKY_PILLAR_OUTSIDE',17,10},{'EM_SKY_PILLAR_OUTSIDE',14,8},{'EM_SOOTOPOLIS_CITY',31,13},{'EM_VERDANTURF_TOWN',8,4}" 4 EM_INDEXED=1
wait
for f in "$OUT"/*/run.log; do n=$(basename "$(dirname "$f")"); [ -f "$OUT/$n.txt" ] || continue
 # em_battle_driver prints no 'done': its last line is t=900
 done=ok; grep -qE '\[[^]]*\] done|\[BT\] t=900' "$f" || done='NOT FINISHED'; echo "== $n: $done; $(cat "$OUT/$n.txt" | tail -1)"
 grep -E 'crossed=false|flat=[1-9]|\[CRS (error|stop)|SUMMARY|MISSING	|NAMEMISMATCH|\[MENU|\[error\]|fallback:|FAIL' "$f" | cut -c1-260
done
