#!/usr/bin/env bash
# run_all.sh - compile and run every sim/tb_*.v with Icarus Verilog, then summarise.
# Usage (from repo root):   bash sim/run_all.sh            # all testbenches
#                           bash sim/run_all.sh tb_game_fsm  # one testbench
# Needs: iverilog + vvp   (Mac: brew install icarus-verilog).
# Without iverilog it falls back to tools/vsim.py (a small Python simulator, slower, subset of Verilog).
# Each testbench must print "PASS <name>" or "FAIL <reason>" and call $finish.
set -u
cd "$(dirname "$0")/.."
mkdir -p sim/results sim/build
python3 tools/check_ports.py || exit 1

tbs=("$@")
if [ ${#tbs[@]} -eq 0 ]; then
  for f in sim/tb_*.v; do tbs+=("$(basename "$f" .v)"); done
fi

pass=0; fail=0; failed=()
for tb in "${tbs[@]}"; do
  log="sim/results/${tb}.log"
  if ! command -v iverilog > /dev/null; then
    python3 tools/vsim.py "$tb" "sim/${tb}.v" rtl/*.v -I rtl --cwd mem > "$log" 2>&1
  elif ! iverilog -g2012 -Wall -I rtl -I sim -o "sim/build/${tb}.vvp" -s "$tb" "sim/${tb}.v" rtl/*.v > "$log" 2>&1; then
    echo "FAIL ${tb}: compile error (see $log)"; fail=$((fail+1)); failed+=("$tb"); continue
  else
    # run from mem/ so $readmemh finds the .mem files by bare name
    (cd mem && vvp -n "../sim/build/${tb}.vvp") >> "$log" 2>&1
  fi
  if grep -q "^PASS" "$log" && ! grep -q "^FAIL" "$log"; then
    echo "PASS ${tb}"; pass=$((pass+1))
  else
    echo "FAIL ${tb} (see $log)"; grep "^FAIL" "$log" | head -5; fail=$((fail+1)); failed+=("$tb")
  fi
done
echo "----"
echo "${pass} passed, ${fail} failed ${failed[*]:-}"
[ "$fail" -eq 0 ]
