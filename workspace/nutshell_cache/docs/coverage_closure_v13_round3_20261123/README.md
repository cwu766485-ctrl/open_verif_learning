# Round 3 Coverage Audit Evidence Package

This directory holds the immutable outputs for `coherence_coverage_audit` run on 2026-11-23. It is additive; prior audit artifacts remain untouched.

- `current_point_matrix.csv`: current 998-row point-scoped zero-count matrix.
- `rtl_coverage_dataset_manifest.json`: eight independent Top/build/test datasets and hashes.
- `raw_runs.md`, `matrix_summary.md`: coverage scope and closure status.
- `raw_datasets.tar.gz`: raw Verilator `.dat` and per-dataset LCOV `.info` files, separated by dataset directory.
- `coherence_coverage_audit.log`: full command log.
- `regression.*`, `python_coverage_closure.*`: generated regression and functional-coverage evidence.
- `block_logs/`: per-Top run/summary logs.
- `test_sources/`, `tested_source_sha256.txt`: exact changed TB sources used in this audit.
- `point_id_delta_vs_frozen.csv`: old/current matrix identity reconciliation.

All unresolved raw points remain OPEN. This package is evidence from a successful audit command, not a release sign-off.
