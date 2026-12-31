#!/bin/bash
# The VM's NVIDIA driver against nvdriver, in one boot, order stock rs stock rs. Writes runs/<date>-ab/<n>-<driver>/.
# Per arm: check.sh, llama-bench (512-token prompt, 128 generated), greedy serving with and without the drafter.
set -euo pipefail
. "$(dirname "$0")/common.sh"
[ "$PORT" = 8099 ] || die "bs.py talks to port 8099"
R=${1:-$ROOT/runs/$(date +%F)-ab}; [ ! -e "$R" ] || die "$R exists"; mkdir -p "$R"
S=$ROOT/scripts; P=; M=; trap 'kill $P $M 2>/dev/null || true' EXIT
cool() { local t; for _ in $(seq 24); do t=$(nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits); [ "$t" -gt "${COOL_C:-50}" ] || return 0; sleep 5; done; echo "started at $t C" >> "$O/warm.txt"; }
serve() {
  local name=$1; shift; cool
  "$S/serve.sh" "$@" > "$O/server-$name.log" 2>&1 & P=$!
  for _ in $(seq 120); do curl -sf "127.0.0.1:$PORT/health" >/dev/null && break; kill -0 $P || die "server exited: $O/server-$name.log"; sleep 1; done
  python3 "$S/bs.py" "$name" >> "$O/serve.jsonl"
  kill $P; wait $P 2>/dev/null || true; P=
}
n=0
for d in stock rs stock rs; do
  n=$((n+1)); O=$R/$n-$d; mkdir "$O"
  "$S/switch.sh" "$d" > "$O/switch.txt" 2>&1 || { cat "$O/switch.txt"; exit 1; }
  ( "$S/check.sh" ) > "$O/check.txt" 2>&1 || { cat "$O/check.txt"; exit 1; }
  (
    [ "$d" = stock ] || rs_env
    nvidia-smi --query-gpu=timestamp,pstate,clocks.sm,clocks.mem,power.draw,temperature.gpu --format=csv -l 1 > "$O/clocks.csv" 2>&1 & M=$!
    trap 'kill $P $M 2>/dev/null || true' EXIT
    cool
    "$LLAMA_DIR/build/bin/llama-bench" -m "$MODELS/$MODEL_FILE" -ngl 99 -fa on -ot "$OVERRIDE_TENSORS" -p 512 -n 128 -r 5 -o json > "$O/bench.json" 2> "$O/bench.log"
    serve plain
    serve draft --draft
  )
  sudo dmesg | grep -iE 'xid|oops|BUG:|mmu fault' > "$O/dmesg-errors.txt" || true
  echo "arm $n $d done $(date +%T)"
done
"$S/switch.sh" stock
python3 "$S/summarize.py" "$R" | tee "$R/summary.txt"
