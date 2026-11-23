# NutShell Cache v1.3 Coverage Closure Round 3 — 2026-11-23

## Result

`make COHERENCE_JOBS=2 coherence_coverage_audit` completed with exit code **0** on the clean verification worktree based on repository HEAD `12926eeed4484c82033c6b0a0d9da0431220b867`, with the three test-source overlays frozen in `test_sources/` and `tested_source_sha256.txt`. This is a successful coverage-audit run, **not** a release sign-off: the generated zero-count matrix contains 998 dataset-scoped records, all OPEN, with zero approved waivers.

The run includes the main subsystem smoke/multisnoop and five fixed 80-operation seeds, then seven independent block/AXI elaborated tops. All listed runs passed. The product RTL source manifest reconciled 21/21 files. LCOV reconciled Product RTL 896/1024 lines, Testbench 863/875, Generated/Other 0/0; total 1759/1899, 140 missed, reconciliation PASS.

## Main subsystem raw coverage

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| Line | 896 / 1024 | 128 |
| Branch | 587 / 684 | 97 |
| Toggle | 26131 / 33746 | 7615 |
| FSM State | 47 / 80 | 33 |
| FSM Arc | 18 / 70 | 52 |

These are one Main Subsystem dataset. Block and AXI datasets are reported separately in `raw_runs.md` and the manifest; no cross-top arithmetic is performed.

## Round-to-round point reconciliation

The frozen prior matrix has 999 rows; the fresh matrix has 998. Point-ID intersection: 998; old-only: 1; current-only: 0. The old-only record is `Bus blocks|line:rtl/bus/apb/CachePerformanceCsr.sv:77`. In the fresh Bus Blocks dataset that line is hit: `apb_pslverr = 1'b1;` (unsupported APB CSR address error), with Bus line coverage 68/68 versus the prior 67/68. The identity disappeared from the zero-count matrix because it is no longer zero-count, not because the coverage denominator was reduced. See `point_id_delta_vs_frozen.csv` and the separate old evidence retained under `reports/coverage_closure_v13_12926ee_20261123/final_evidence/`.

The Main Subsystem raw file hash is unchanged from the frozen run (`0fe6c7faebdd3967768de2457b910b7c189c8de226abbea38a2fb86a7c44227a`), so this rerun produced **no new Main Top Raw Hit delta**. The APB Block hit is not transferred to the Main Top. The source fingerprint for this run is `6fa704c49c66f73a8ae3a9e6fbe85eeb8812b002f95ade32e6a71b71d2359c58`; product RTL fingerprint is `74e2655e765befe206cff85cb437f4ceb202fa872d9ee6163e1a864c65cc672f`.

## New checked test evidence

- Same-core two-MSHR test was compiled and run under the main instrumented top. The test reported PASS for miss association, Directory handshakes, stalled in-order responses, and data snapshots. Its test source is archived. The main raw `.dat` hash nevertheless matches the frozen raw dataset, so this proves the directed test ran and passed but does not establish a new Main Raw Coverage hit delta.
- APB unsupported-address read uses a real APB setup/access handshake and checks `PREADY`, `PSLVERR`, and zero default data. Bus Block line 77 changed from zero to nonzero in the fresh dataset.
- The audit ran 5 fixed seeds (`1`, `0x1234`, `0x5EEDC0DE`, `0xDEADBEEF`, `0x2468ACE0`), 80 operations each; all passed. Seven standalone Block/AXI top runs passed. Exact logs and raw datasets are bundled.

## Tool and sign-off limits

Verilator reported FSM coverage extraction limitations for state variables with multiple assignments in reset branches. Such state/arc points remain unclosed; no functional coverage is used to fill RTL coverage. Waiver count is 0. The 998 rows in the current point matrix remain OPEN and dataset-scoped.

This round did **not** run `coherence_verify`, full-system verification outside the audit flow, full-system stress, mutation, Formal, or the release gate. Formal is intentionally deferred for this round; consequently no reachability proof or waiver is claimed. The round does not establish complete v1.3 sign-off.

## Reproduction

From `workspace/nutshell_cache` at the tested source snapshot:

```bash
source scripts/env.sh
make COHERENCE_JOBS=2 coherence_coverage_audit
```

Audit log SHA-256 is recorded in `SHA256SUMS`; the dataset manifest records each Top, filelist/compiler options, testcase contract, raw `.dat` hash, LCOV hash, tool version, and dataset fingerprint.
