# Frozen Round 5 baseline

This package preserves the latest Round 5 legal Main Top data, separate fault-injection data, compatible comprehensive union, per-profile logs, the exact compiled Verilator file manifest, and a point-by-point inventory. Legal and fault results remain separate; comprehensive data is a point-wise Verilator merge of profiles from the same `CoherentCacheSubsystem_tb` build and instrumentation.

## Reproduction

From `workspace/nutshell_cache`:

```bash
source scripts/env.sh
make COHERENCE_JOBS=2 coherence_build
make COHERENCE_JOBS=2 coherence_regression
reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +invalid_snoop_fault_only \
  +verilator+coverage+file+reports/coherence/fault_invalid_snoop.dat
```

The archived baseline was built with Verilator 5.053 devel rev `v5.052-521-g6388139f7`, using the flags recorded in `manifest.json` and `build/verilator_files.dat`. Round 5 had no `-G` parameter overrides. Profile seed and plusarg details, source and filelist hashes, all profile hashes, and merged raw hashes are recorded in the manifest.

## Round 5 results

| Metric | Legal | Fault-only | Comprehensive |
| --- | ---: | ---: | ---: |
| Line | 904/1025 | 685/1025 | 909/1025 |
| Branch | 610/688 | 433/688 | 611/688 |
| Toggle | 30434/33746 | 4845/33746 | 30450/33746 |
| FSM State | 70/80 | 30/80 | 71/80 |
| FSM Arc | 21/70 | 5/70 | 23/70 |

Round 5 legal gaps were 121 Line, 78 Branch, 3312 Toggle, 10 FSM State, and 49 FSM Arc. The exact Main Top point IDs, source lines, hierarchy and branch outcomes are in `point_id_inventory.csv`; currently unhit points are in `remaining_gap_matrix.csv`. The seven test-profile point deltas are in `per_test_zero_to_hit_delta.csv`.

Round 4 to Round 5 elaboration differences are preserved in `round4_round5_point_id_delta.csv` and its summary. The line point set changed by +68/-67 (net +1); the Branch point set changed by +36/-32 (net +4). The Product RTL changes that caused re-extraction are in `rtl/top/CoherentCacheSubsystem.sv`: transfer lookup selection and Directory request lookup availability. These are real elaborated points, not denominator edits.

`SHA256SUMS` covers every file in this baseline package except itself.
