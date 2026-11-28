#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
source scripts/env.sh
run_dir=$(realpath -m "${1:-reports/coherence/r6_branch_probes}")
mkdir -p "$run_dir"
(
  cd rtl
  verilator --binary --timing --assert \
    --coverage-line --coverage-branch --coverage-toggle --coverage-fsm \
    -DR6_BRANCH_PROBES_ONLY -j "${COHERENCE_JOBS:-4}" -CFLAGS -O0 \
    -Wall -Wno-fatal -Wno-BLKSEQ --unroll-count 10000 \
    --top-module CoherentCacheSubsystem_tb --Mdir "$run_dir/obj_dir" \
    -f ../dv/blocks/coherent_cache_subsystem/filelist.f
) > "$run_dir/build.log" 2>&1

run_probe() {
  local name=$1 mode=$2
  rm -f "$run_dir/$name.dat"
  "$run_dir/obj_dir/VCoherentCacheSubsystem_tb" "+$mode" \
    "+verilator+coverage+file+$run_dir/$name.dat" > "$run_dir/$name.log" 2>&1
  test -s "$run_dir/$name.dat"
  if rg -q '%(Error|Fatal)' "$run_dir/$name.log" || ! rg -q '^PASS:' "$run_dir/$name.log"; then
    tail -n 20 "$run_dir/$name.log" >&2
    return 1
  fi
  printf 'PASS %s\n' "$name"
}

run_probe legal_simultaneous_shared_puts r6_simultaneous_shared_puts
run_probe legal_dirty_putm_wait r6_dirty_putm_wait
run_probe legal_directory_write_collision r6_directory_write_collision
run_probe fault_invalid_same_line_opcode r6_invalid_same_line_opcode
