# NutShell Cache v1.3 — Final Frozen Regression Summary

- **Release Status**: **RELEASE CANDIDATE (RC)**
- **Generated (UTC)**: `2026-12-01T14:13:12.584394+00:00`
- **Git Branch / Commit**: `final-dv-signoff` / `74fed30637aa60077539859aa480db7d0628eee5`
- **Frozen Source Fingerprint**: `308c75db2d945e5d67ea64746298fa317a2def28b659d6a828ad0b64487739a8`

## 1. Environment Check (`make doctor`)
- Python 3.12.3 (`.tooling/venv/bin/python3`)
- pytest 9.1.1, toffee OK
- picker 0.9.0-HEAD-c100874-2026-08-06
- SymbiYosys SBY v0.70
- Verilator 5.053 devel rev v5.052-521-g6388139f7 (mod)

## 2. Frozen Release Regression (`make COHERENCE_JOBS=2 coherence_release_regression`)
All 8 required gates executed sequentially on the identical frozen Source Fingerprint (`308c75db2d945e5d67ea64746298fa317a2def28b659d6a828ad0b64487739a8`):

| Gate Command | Result | Exit | Source Fingerprint Match | Log & SHA-256 Prefix |
| --- | :---: | ---: | :---: | --- |
| `make COHERENCE_JOBS=2 coherence_verify` | **PASS** | `0` | `308c75db2d94` == `308c75db2d94` | `reports/closure/release_runs/coherence_verify.log` (`fa3122b10047`) |
| `make COHERENCE_JOBS=2 coherence_full_system_verify` | **PASS** | `0` | `308c75db2d94` == `308c75db2d94` | `reports/closure/release_runs/coherence_full_system_verify.log` (`54fa03370c30`) |
| `make COHERENCE_JOBS=2 coherence_hit_under_miss` | **PASS** | `0` | `308c75db2d94` == `308c75db2d94` | `reports/closure/release_runs/coherence_hit_under_miss.log` (`f476614a1316`) |
| `make COHERENCE_JOBS=2 coherence_full_system_cross_closure` | **PASS** | `0` | `308c75db2d94` == `308c75db2d94` | `reports/closure/release_runs/coherence_full_system_cross_closure.log` (`dd0874091786`) |
| `make COHERENCE_JOBS=2 coherence_full_system_stress` | **PASS** | `0` | `308c75db2d94` == `308c75db2d94` | `reports/closure/release_runs/coherence_full_system_stress.log` (`8b5530778bb4`) |
| `make COHERENCE_JOBS=2 coherence_coverage_audit` | **PASS** | `0` | `308c75db2d94` == `308c75db2d94` | `reports/closure/release_runs/coherence_coverage_audit.log` (`d230b8385279`) |
| `make COHERENCE_JOBS=2 coherence_full_system_evidence_gate` | **PASS** | `0` | `308c75db2d94` == `308c75db2d94` | `reports/closure/release_runs/coherence_full_system_evidence_gate.log` (`f755b3729fc2`) |
| `make COHERENCE_JOBS=2 coherence_full_system_replay_closure` | **PASS** | `0` | `308c75db2d94` == `308c75db2d94` | `reports/closure/release_runs/coherence_full_system_replay_closure.log` (`ba6d35c5fd7c`) |

## 3. Release Gate (`make COHERENCE_JOBS=2 coherence_release_gate`)
- Gate unit tests (`tests/unit/test_rtl_release_gate.py`, `tests/unit/test_coverage_manifest_and_gate.py`): **18 / 18 PASS**
- Fail-closed gate decision: **`OPEN`**
  - Total points across 8 independent datasets: `80268`
  - Raw hit points (100% machine-attested): `52176` (unattested: `0`)
  - Raw zero-count points without human-approved review disposition: `28092`
  - Per WP4/WP7 policy, waivers are **not** self-approved; repository remains in **Release Candidate** status until independent human review.

## 4. Component & System Verification Matrix
- **Formal (SBY)**: 9 / 9 PASS (arbiter, snoop arbiter, directory, MSHR bank, MSHR cover, directory progress, L1 controller, AXI4 adapter BMC, subsystem SWMR BMC)
- **Litmus**: 20 / 20 PASS (MP, SB, LB, 2+2W, S, R, CoRR, CoWW, CoRW, CoWR × blocking & pipelined)
- **RTL Mutation Testing**: 4 / 4 mutations caught (100%)
- **Full-System Evidence Gate**: PASS (`SHA=74fed30637aa60077539859aa480db7d0628eee5`, `runs=69`, `bins=53/53`, `crosses=35/35`)
- **Full-System Stress Campaign**: 280 / 280 seeds PASS
- **Controlled Failure Replay Closure**: PASS (`reports/full_system/replay_closure/controlled_checker_failure.json`)
- **Benchmark v4**: 24 / 24 workload rows validated (`benchmarks/results/coherence_benchmark_v4.json`)
