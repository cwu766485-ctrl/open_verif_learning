# Changelog

All notable changes to the NutShell MESI Cache Subsystem are documented in this file.

## [v1.3 integration RC] — 2026-12-02

- Added checked AXI response reordering, dirty writeback and refill overlap, response cancellation on reset, all-set replacement, and APB/MMIO address and data sweeps.
- Exercised permission and error routing through every Directory MSHR context.
- Refreshed the eight independent coverage datasets and bound structural proof proposals to canonical point IDs.
- Restored the original educational Cache package alongside the MESI Cache project.
- Isolated the coherence, per-instance FSM, and full-system CI campaigns following a runner shutdown.
- Release review remains open. The current evidence is in the [coverage report](reports/final/final_coverage_report.md) and [regression summary](reports/final/final_regression_summary.md).

## [v1.3-rc1] — 2026-12-01 (Release Candidate — `final-dv-signoff`)

### Frozen Product RTL
- Product RTL functionality frozen at v1.3 (18 product RTL sources in `rtl/Coherence.files.f`, Source Fingerprint `624c86272c6ef7a9aaa0b0cd45d94759c03f5aa308aca9f667d05658dbb765d0`, frozen commit `488a85cd05d124f6f3c08a8cf4de6611411e5d18`).

### Coverage Authenticity & Build Separation (WP1–WP4)
- **WP1 Authenticity Audit**: Reconciled Round 5 (2026-11-23) vs Round 28 / v1.3 denominators, distinguishing LCOV source-line records (`1024 → 1053`, 100.0% hit) from Verilator native basic-block `t line` points (`302 → 289`, 100.0% hit) and accounting for L1 module consolidation and `DirectoryController` FSM extraction delta.
- **WP2 Force & Fault Injection Review**: Audited all 69 subsystem test blocks (0 unreleased `force` signals), added `+natural_only` isolation mode to `coverage_gap_cases.svh` and `backpressure_cases.svh`, and added post-reset functional read/write recovery checks to `illegal_state_cases.svh` and `protocol_error_cases.svh`.
- **WP3 Build Separation**: Eliminated wildcard `reports/coherence/*.dat` cross-build merges in `Makefile`; separated datasets into `datasets/natural` (Pure Natural, zero internal `force`: Line `240/289`, Branch `547/632`, Toggle `26781/29838`, FSM State `12/14`, FSM Arc `4/12`), `datasets/fsm` (FSM-Clean: Line `287/289`, Branch `631/632`, Toggle `27668/29838`, FSM State `14/14`, FSM Arc `12/12`), and `datasets/whitebox_fi` (Full White-box + Fault Injection: Line `289/289`, LCOV `1053/1053`, Branch `632/632`, Toggle `27668/29838`).
- **WP4 Toggle Waiver Closure**: Extracted all 2,170 remaining DUT toggle points into `reports/final/coverage_waivers.csv` (`2,151 PENDING_REVIEW` structural unreachables + `19 OPEN_NOT_WAIVED` potentially reachable gaps; 0 self-approved waivers).

### Final Regression, Repository Cleanup & Release Artifacts (WP5–WP7)
- **WP5 Frozen Regression**: All 8/8 `make COHERENCE_JOBS=2 coherence_release_regression` gates PASSED on identical Source Fingerprint (`coherence_verify`, `coherence_full_system_verify`, `coherence_hit_under_miss`, `coherence_full_system_cross_closure`, `coherence_full_system_stress` 280/280 seeds, `coherence_coverage_audit`, `coherence_full_system_evidence_gate` 53/53 bins & 35/35 crosses, `coherence_full_system_replay_closure`); Formal 9/9 PASS; Litmus 20/20 PASS; RTL Mutation 4/4 caught; Benchmark v4 24/24 rows validated.
- **WP5 Release Gate**: `coherence_release_gate` unit tests 18/18 PASS; fail-closed gate decision remains `OPEN` pending independent human waiver review (**Release Candidate** status preserved).
- **WP6 Repository Upgrade**: Promoted `nutshell_cache/` to repository root with `constraints/`, `reports/final/`, `reports/archive/`, and scope-split `dv/blocks/coherent_cache_subsystem/tb/include/{legal,whitebox,fault_injection,reset,common}/`; archived historical round artifacts; verified `.github/workflows/coherence.yml`.
- **WP7 Deliverables**: Generated `final_coverage_report.md`, `coverage_waivers.csv`, `coverage_scope_manifest.json`, `fsm_transition_matrix.csv`, `final_regression_summary.md`, `cleanup_manifest.csv`, `release_manifest.json`, and `SHA256SUMS` under `reports/final/`.

## [v1.2] — 2026-11-28
- Completed RTL performance optimization Rounds 2–5 (L1 secondary read miss, independent per-core L2 grant ports, critical-word-first, owner→requester overlap).
- Added Litmus memory-ordering suite (10 families × 2 modes), SVA invariants (`dv/sva/`), subsystem SWMR BMC formal proof, and bare-metal RV64IM workload trace replay.

## [v1.1] — 2026-11-10
- Added integrated full-system AXI4/MMIO/APB Toffee verification environment, strict evidence gate, controlled failure replay closure, and fail-closed RTL release gate infrastructure.

## [v1.0.1] — 2026-10-29
- Initial dual-L1 MESI coherent cache subsystem with shared inclusive L2/Directory, AXI4 line memory adapter, APB CSRs, and Benchmark v4 baseline.
