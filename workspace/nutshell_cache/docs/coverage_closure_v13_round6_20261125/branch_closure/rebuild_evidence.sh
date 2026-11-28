#!/usr/bin/env bash
set -euo pipefail
source scripts/env.sh
run_dir=reports/coherence/r6_branch_probes
case_dir=$run_dir/merge_inputs
archive=docs/coverage_closure_v13_round6_20261125/round6_final
mkdir -p "$case_dir"
python3 - "$case_dir" "$archive" "$run_dir" <<'PY'
import gzip, hashlib, json, pathlib, shutil, sys
dest, archive, run = map(pathlib.Path, sys.argv[1:])
summary = json.loads((archive/'coverage/coverage_summary.json').read_text())
for kind in ('legal','fault'):
    for profile in summary[kind + '_profiles']:
        name = profile['name']
        data = gzip.decompress((archive/f'raw_coverage/{kind}_profiles/{name}.dat.gz').read_bytes())
        assert hashlib.sha256(data).hexdigest() == profile['raw_sha256'], name
        (dest/f'{name}.dat').write_bytes(data)
for name in ('legal_simultaneous_shared_puts','legal_dirty_putm_wait','legal_directory_write_collision','fault_invalid_same_line_opcode'):
    shutil.copyfile(run/f'{name}.dat',dest/f'{name}.dat')
PY
python3 scripts/build_round6_coverage_evidence.py \
  --run-dir "$case_dir" --out-dir "$run_dir/evidence" \
  --legal-profiles smoke,multisnoop,seed_00000001,seed_00001234,seed_5EEDC0DE,seed_DEADBEEF,seed_2468ACE0,legal_branch_closure,legal_mshr_store_overlap,legal_same_line_miss_overlap,legal_simultaneous_shared_puts,legal_dirty_putm_wait,legal_directory_write_collision \
  --fault-profiles fault_error_matrix,fault_invalid_snoop,fault_reset_directory,fault_reset_miss,fault_reset_snoop,fault_engine_protocol,fault_directory_protocol,fault_engine_guard,fault_array_boundary,fault_snoop_boundary,fault_invalid_same_line_opcode \
  --label 'Round 6 closure: verified checkpoint plus four compatible branch probes'
