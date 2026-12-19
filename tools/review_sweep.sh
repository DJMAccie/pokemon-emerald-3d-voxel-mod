#!/bin/bash
# Review of the whole game: every Emerald map at level 4 and 7, one line and one shot per view, then a fault list.
#   tools/review_sweep.sh <outdir>            all 519 maps, four games at once (about 10 min)
#   QA_ENGINE=gen1recomp-0.4.13 tools/review_sweep.sh <outdir>      on another engine, see tools/qa_tryp.sh
#   EM_ONLY=EM_A,EM_B tools/review_sweep.sh <outdir>                only these maps, one game: fair frame times
#   SWEEP_YAW=90 EM_HOUR=13 tools/review_sweep.sh <outdir>           another camera direction (degrees), in daylight
#   SWEEP_FILES="Gen3Scene.lua wilds/lib/x.lua" ...   changed mod files that are not installed yet (names as in qa_tryp.sh)
# A map passes only with its line, 3D active, a shot on disk and no error. A map without a line is run again by itself
# once; still no line = 'not run'. Results: <outdir>/maps.tsv, <outdir>/faults.txt, shots in <outdir>/p*/, r*/ and only/
set -u
mkdir -p "$1"; OUT=$(cd "$1" && pwd); E="$(cd "$(dirname "$0")/.." && pwd)"; PARTS=${SWEEP_PARTS:-12}; PAR=${SWEEP_PAR:-4}
export EM_TOUR=1 EM_DRIVER="$E/tools/drivers/em_review_driver.lua" EM_BUDGET=${EM_BUDGET:-340} QA_LIMIT=400
run(){ EM_PART=$2 EM_ONLY=${3:-} "$E/tools/qa_tryp.sh" "${SWEEP_FILES:-Gen3Scene.lua}" "$OUT/$1" "-" "${SWEEP_LEVELS:-4,7}" "${SWEEP_YAW:-0}" 0 > "$OUT/$1.txt" 2>&1; }
if [ -n "${EM_ONLY:-}" ]; then M=$EM_ONLY; unset EM_ONLY; echo "$M" | tr , '\n' > "$OUT/all_maps.txt"; run only 1/1 "$M"
else
 EM_LIST=1 run list 1/1; grep '^\[REV map\]' "$OUT/list/run.log" | awk '{print $NF}' > "$OUT/all_maps.txt"; wc -l < "$OUT/all_maps.txt"
 for i in $(seq 1 "$PARTS"); do
  while [ "$(jobs -rp | wc -l)" -ge "$PAR" ]; do sleep 1; done
  run "p$i" "$i/$PARTS" & sleep 3
 done; wait
 for n in 1 2 3 4 5 6; do # what is left after a crash or the time limit; the map a crash stopped on comes first
  L=$(python3 "$E/tools/review_report.py" "$OUT" --missing 120); [ -n "$L" ] || break; run "r$n" 1/1 "$L"
 done
fi
python3 "$E/tools/review_report.py" "$OUT"
