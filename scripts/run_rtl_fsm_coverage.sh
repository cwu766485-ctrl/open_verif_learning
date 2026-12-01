#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
source scripts/env.sh

jobs="${1:-2}"
if (( $# )); then shift; fi
export PYTHONPATH=.
out="reports/coherence/rtl_fsm"
mkdir -p "$out"
exec 9>"$out/.lock"
flock 9
# Invalidate summaries at the start so a failed build cannot leave a stale pass.
rm -f "$out"/{summary.md,summary.json,transition_matrix.csv,source_fingerprint.txt}
fingerprint=$(python3 -c 'from dv.coverage.rtl_coverage_dataset_manifest import source_fingerprint; print(source_fingerprint()[0])')
flags=(--binary --timing --assert -DCOHERENCE_RTL_FSM_MONITOR +incdir+../dv/coverage/sv
       -j "$jobs" -CFLAGS -O0 -Wno-fatal -Wno-BLKSEQ --unroll-count 10000)

build() {
  local block="$1" top="$2" profile="$3"
  shift 3
  if ! (cd rtl && verilator "${flags[@]}" "$@" --top-module "$top" \
      --Mdir "../$out/${profile}_obj" -f "../dv/blocks/$block/filelist.f") \
      >"$out/${profile}_build.log" 2>&1; then
    tail -100 "$out/${profile}_build.log"
    return 1
  fi
}

run() {
  local profile="$1" top="$2" label="$3"
  shift 3
  if ! "$out/${profile}_obj/V$top" +rtl_fsm_coverage "$@" >"$out/$label.log" 2>&1; then
    tail -100 "$out/$label.log"
    return 1
  fi
}

main=coherent_cache_subsystem
main_top=CoherentCacheSubsystem_tb
engine=shared_line_engine
engine_top=SharedLineEngine_tb

echo "Building independent RTL FSM coverage monitors"
build "$main" "$main_top" "$main" --coverage-fsm -DCOHERENCE_COVERAGE_FSM_SAMPLE -Wno-ENUMVALUE
build "$engine" "$engine_top" "$engine"
build "$main" "$main_top" directed -DCOHERENCE_RTL_FSM_DIRECTED -Wno-ENUMVALUE

run_suite() {
  local label="$1" stimulus="$2"
  shift 2
  case "$stimulus" in
    diagnostic_directed) run directed "$main_top" "$label" "$@" ;;
    natural_directed) run directed "$main_top" "$label" +natural_only "$@" ;;
    engine_block) run "$engine" "$engine_top" "$label" "$@" ;;
    block_invalid) run "$engine" "$engine_top" "$label" +rtl_fsm_block_invalid "$@" ;;
    *)
      local native_label="$label"
      if [[ "$label" == diagnostic ]]; then native_label=fsm_clean; fi
      case "$stimulus" in
        diagnostic) ;;
        natural_smoke) set -- "$@" +natural_only ;;
        natural_multisnoop) set -- "$@" +natural_only +l2_multisnoop_only ;;
        natural_*) set -- "$@" +natural_only "+seed=${stimulus#natural_}" ;;
        *) echo "Unknown FSM stimulus: $stimulus" >&2; return 1 ;;
      esac
      run "$main" "$main_top" "$label" "$@" "+verilator+coverage+file+$out/native_$native_label.dat"
      ;;
  esac
}

pids=()
wait_for_campaign_runs() {
  local result=0 pid
  for pid in "${pids[@]}"; do
    wait "$pid" || result=1
  done
  pids=()
  return "$result"
}

launch() {
  "$@" &
  pids+=("$!")
  if (( ${#pids[@]} >= jobs || ${#pids[@]} >= 4 )); then
    wait_for_campaign_runs
  fi
}

echo "Running complete FSM stimulus suites"
for stimulus in natural_smoke natural_{00000001,00001234,5EEDC0DE,DEADBEEF,2468ACE0} \
                natural_multisnoop diagnostic engine_block block_invalid natural_directed diagnostic_directed; do
  launch run_suite "$stimulus" "$stimulus"
done
wait_for_campaign_runs

# Replay the existing checks to each origin state before injecting a malformed
# response. The integrated grant states (10 and 11) are tested at block scope.
echo "Checking Shared Line Engine error transitions"
for state in {0..9} {12..14}; do
  launch run_suite "diagnostic_engine_fault_$state" natural_smoke "+rtl_fsm_engine_fault=$state"
done
wait_for_campaign_runs
for state in {0..14}; do
  run "$engine" "$engine_top" "block_engine_fault_$state" "+rtl_fsm_engine_fault=$state"
done

# The report independently regenerates this plan from the complete logs.
echo "Replaying the remaining synchronous reset transitions"
reset_plan=$(python3 -m dv.coverage.rtl_fsm_coverage --reset-plan)
while read -r label stimulus instance state; do
  [[ -n "$label" ]] || continue
  launch run_suite "$label" "$stimulus" "+rtl_fsm_reset_instance=$instance" "+rtl_fsm_reset_state=$state"
done <<<"$reset_plan"
wait_for_campaign_runs
printf '%s\n' "$fingerprint" >"$out/source_fingerprint.txt"
python3 -m dv.coverage.rtl_fsm_coverage "$@"
