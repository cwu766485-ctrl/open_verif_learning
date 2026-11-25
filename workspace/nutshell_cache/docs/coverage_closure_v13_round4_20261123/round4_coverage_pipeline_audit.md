# Round 4 Coverage Pipeline Audit

## Decision

**Pipeline arithmetic canary: PASS. Coverage closure: OPEN.** The canary proves that the retained baseline, canary, and expected merged native Verilator files have identical point identities and that every merged count is the sum of its two inputs. It does not establish full build provenance for the canary/merged artifacts, and it produced no new Main Top Product RTL zero-to-hit point.

## Frozen Main Top dataset

| Item | Value |
|---|---|
| Source HEAD | `af121654b21ba54ab3d99f601b44d9d2c06e7131` |
| Branch | `codex/v1.3-coverage-closure-round4` |
| Top | `CoherentCacheSubsystem_tb` |
| Filelist | `rtl/Coherence.files.f` |
| Filelist SHA-256 | `86d2f6b8dd938f9e4c844c08ea7468f02a9b7ed8c27ad49d3d7f727dbfdca0fd` |
| Product RTL fingerprint | `74e2655e765befe206cff85cb437f4ceb202fa872d9ee6163e1a864c65cc672f` |
| Dataset fingerprint | `fbaa7467c7906983aa74a28ed608f2842e306971ad71559b84b078290023e3ca` |
| Compile/instrumentation | `--binary --timing --assert --coverage-line --coverage-branch --coverage-toggle --coverage-fsm`, `-CFLAGS -O0 -Wall -Wno-fatal -Wno-BLKSEQ` |
| Raw `.dat` SHA-256 | `0fe6c7faebdd3967768de2457b910b7c189c8de226abbea38a2fb86a7c44227a` |

Main Top results are Line 896/1024, Branch 587/684, Toggle 26131/33746, extracted FSM State 47/80, and extracted FSM Arc 18/70. The Top used smoke including `risk_closure_patterns` and `phase4_replacement_race`, `l2_multisnoop_only`, and seeds `00000001`, `00001234`, `5EEDC0DE`, `DEADBEEF`, `2468ACE0`.

## Canary path and point-level comparison

The pipeline compares the native point identity sets in:

- Round 3 frozen baseline: raw payload SHA-256 `0fe6c7faebdd3967768de2457b910b7c189c8de226abbea38a2fb86a7c44227a`.
- Controlled canary: raw payload SHA-256 `8fc7d68f71ce745e8b8e8027e806f5720ad6079d3ead5225fd8a4883a4ef24a2`.
- Expected baseline-plus-canary merge: raw payload SHA-256 `b83c0bb5e30a014d14baa77c68ffa4c6c5d017205d1da87675a0b132b2f172de`.

Observed result: 42,189 identities in each file, identity mismatch 0, non-additive count mismatch 0, Product RTL zero-to-hit 0, and total zero-to-hit 0. The point-level rows are in [`round4_point_id_delta.csv`](round4_point_id_delta.csv). This demonstrates the parser/merge arithmetic for this controlled set; it is not a claim that canary stimulus closed a product RTL gap.

The artifact manifest has empty dataset fingerprints for the canary and merged files. The available evidence therefore does not fully attest that those artifacts were built from the same exact source/filelist/options fingerprint, even though the Top label and native identities match. Treat this limitation as OPEN for using those files as closure evidence. The canary is used only for pipeline integrity validation.

Round 3 versus current Round 4 Main Top raw payloads are identical across 42,189 points (`UNCHANGED` for all). Their gzip files differ because gzip metadata differs. This is a comparison between frozen captures, not a merge; each dataset retains its own fingerprint and denominator.

## Scope separation

The current Raw Run Manifest contains Main subsystem, AXI subsystem, bus blocks, Directory Controller, Directory MSHR Bank, MESI L1 Controller, Shared L2 array, and Shared Line Engine datasets. Each is an independent elaborated Top/build scope. Only Main Top values above describe the Main Top. Standalone block hits are not transferred to Main Top and no cross-Top numerator/denominator aggregation is performed.

## Execution status and limitations

- `make coherence_coverage_audit`: first attempt stopped with exit 143; a subsequent attempt completed with exit 0. Exit 143 is recorded as interrupted, not PASS.
- Full `coherence_verify`, full-system regression, stress, mutation, formal, and release gate: **NOT RUN as a complete Round 4 final set**.
- Captured raw runs were produced with Verilator `5.053-devel (v5.052-521-g6388139f7)`; the currently available local executable is Verilator `5.020`. The package verifier checks retained artifact integrity and point arithmetic; it does not claim a same-version simulation rerun.
- No Waiver was approved. Formal was deferred and is NOT RUN.

## Reproduction

From the project root, run:

```bash
bash docs/coverage_closure_v13_round4_20261123/reproduce_round4_coverage.sh
```

The script verifies package checksums, raw artifact hashes, the Main Top canary point arithmetic, point-level delta counts, triage row disposition, and the Round 3/Round 4 comparison. It validates retained evidence; it does not rerun simulations or merge coverage datasets.

