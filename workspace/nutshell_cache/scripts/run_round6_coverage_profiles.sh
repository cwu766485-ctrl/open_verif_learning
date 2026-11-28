#!/usr/bin/env bash
set -euo pipefail

project_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$project_root"
source scripts/env.sh

round6_run_dir=${1:-reports/coherence/r6_final}
round6_binary=reports/coherence/obj_dir/VCoherentCacheSubsystem_tb
mkdir -p "$round6_run_dir"

run_profile() {
  local profile_name=$1
  shift
  printf 'RUN %s\n' "$profile_name"
  "$round6_binary" "$@" \
    "+verilator+coverage+file+$round6_run_dir/$profile_name.dat" \
    > "$round6_run_dir/$profile_name.log" 2>&1
  printf 'PASS %s\n' "$profile_name"
}

# Legal-only coverage is the frozen Round 5 set plus directed legal tests.
run_profile smoke
run_profile multisnoop +l2_multisnoop_only
run_profile seed_00000001 +seed=00000001
run_profile seed_00001234 +seed=00001234
run_profile seed_5EEDC0DE +seed=5EEDC0DE
run_profile seed_DEADBEEF +seed=DEADBEEF
run_profile seed_2468ACE0 +seed=2468ACE0
run_profile legal_branch_closure +r6_legal_branch_closure
run_profile legal_mshr_store_overlap +r6_write_mshr_overlap
run_profile legal_simultaneous_shared_puts +r6_simultaneous_shared_puts
run_profile legal_dirty_putm_wait +r6_dirty_putm_wait
run_profile legal_directory_write_collision +r6_directory_write_collision
run_profile legal_same_line_miss_overlap +r6_same_line_miss_overlap

# Keep protocol and reset fault datasets separate from normal legal traffic.
run_profile fault_error_matrix +r6_error_matrix
run_profile fault_invalid_snoop +invalid_snoop_fault_only
run_profile fault_reset_directory +r6_reset_directory
run_profile fault_reset_miss +r6_reset_miss
run_profile fault_reset_snoop +r6_reset_snoop
run_profile fault_engine_protocol +r6_engine_protocol_faults
run_profile fault_directory_protocol +r6_directory_protocol_faults
run_profile fault_engine_guard +r6_engine_guard_faults
run_profile fault_array_boundary +r6_array_boundary_faults
run_profile fault_snoop_boundary +r6_snoop_boundary_faults
run_profile fault_invalid_same_line_opcode +r6_invalid_same_line_opcode
