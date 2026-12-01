# Round 4 Coverage Closure Summary

## Result

**Status: OPEN.** Round 4 confirms the coverage capture/merge pipeline arithmetic, but it did not create a new Main Top zero-to-hit Product RTL point. Required full regression, stress, mutation, formal, and release-gate closure were not run in this round.

## Main Top raw baseline

- Source snapshot: `af121654b21ba54ab3d99f601b44d9d2c06e7131`; branch `codex/v1.3-coverage-closure-round4`.
- Top: `CoherentCacheSubsystem_tb`; dataset fingerprint `fbaa7467c7906983aa74a28ed608f2842e306971ad71559b84b078290023e3ca`; filelist SHA-256 `86d2f6b8dd938f9e4c844c08ea7468f02a9b7ed8c27ad49d3d7f727dbfdca0fd`.
- Line 896/1024; branch 587/684; toggle 26131/33746; FSM state 47/80; FSM arc 18/70.
- Main Raw `.dat` SHA-256: `0fe6c7faebdd3967768de2457b910b7c189c8de226abbea38a2fb86a7c44227a`.

## Canary/merge evidence

- Round 3 baseline, canary, and merged Raw `.dat` each contain 42,189 identical native point identities.
- Pointwise merged counts equal baseline + canary for every point; identity mismatch=0, non-additive points=0.
- Product RTL zero-to-hit points: 0. Total zero-to-hit is 0.
- Count changes are not coverage closure. Canary observed peak L1 miss context occupancy 2; context 2/3 cycles were zero.
- Round 3 → Round 4 Main raw point comparison: 42,189 identities; decompressed Raw `.dat` contents identical: True; compressed `.gz` artifacts byte-identical: False; transitions `{"UNCHANGED": 42189}`. The run fingerprints differ, so this is comparison evidence only and their counts were not merged.

- Detailed pipeline and provenance limits: [`round4_coverage_pipeline_audit.md`](round4_coverage_pipeline_audit.md).
- FSM extraction scope and unresolved mapping review: [`round4_fsm_extraction_audit.md`](round4_fsm_extraction_audit.md).
- Offline evidence reproduction: [`reproduce_round4_coverage.sh`](reproduce_round4_coverage.sh); verify package files with `sha256sum -c SHA256SUMS` from this directory.

## OPEN review

- Current Dataset-scoped matrix rows: 998; categories: `{"REACHABLE_UNHIT": 79, "REQUIRES_INVESTIGATION": 919}`. Every row remains OPEN; no waiver was approved.
- Round 3 matrix rows 999; Round 4 rows 998; shared 998; Round3-only 1; Round4-only 0. Missing historical row is not a closure claim.
- Six directed risk scenarios are mapped in `round4_directed_test_matrix.csv`; where evidence exists only in standalone Block/AXI tops, it is explicitly not transferred to Main Top.
- Formal: NOT RUN in this round (deferred); waiver approvals: 0.

## Regression status

- `make COHERENCE_JOBS=2 coherence_coverage_audit`: first attempt stopped with exit 143; rerun completed with exit 0. Details and raw run inventory are in `round4_coverage_pipeline_audit.md`.
- Independent Block/AXI coverage datasets are reported separately; their numerators/denominators are not added to Main Top.
- `coherence_verify`, full-system verify, stress, mutation, formal and release gate: NOT RUN as a complete Round 4 final regression set.

This package is evidence for an audit round only. It is not Code Coverage Closure or Release Sign-off.
