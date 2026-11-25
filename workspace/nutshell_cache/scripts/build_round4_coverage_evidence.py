#!/usr/bin/env python3
"""Build auditable Round 4 point deltas and conservative OPEN triage."""

from __future__ import annotations

import csv
import gzip
import hashlib
import json
from collections import Counter
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ROUND4 = ROOT / "reports/coherence/round4"
EVIDENCE = ROUND4 / "final_evidence"
DOCS = ROOT / "docs/coverage_closure_v13_round4_20261123"
SOURCE = DOCS / "source"
RAW = DOCS / "raw"


def open_text(path: Path):
    return gzip.open(path, "rt", encoding="utf-8", errors="strict") if path.suffix == ".gz" else path.open("r", encoding="utf-8", errors="strict")


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def parse_dat(path: Path) -> dict[str, int]:
    """Parse native Verilator C records into canonical identities and counts."""
    points: dict[str, int] = {}
    with open_text(path) as f:
        header = f.readline().rstrip("\n")
        if header != "# SystemC::Coverage-3":
            raise ValueError(f"unsupported coverage header in {path}: {header!r}")
        for line_no, line in enumerate(f, 2):
            line = line.rstrip("\n")
            if not line:
                continue
            if not line.startswith("C '") or "' " not in line:
                raise ValueError(f"malformed coverage record {path}:{line_no}")
            identity, count_text = line[3:].rsplit("' ", 1)
            count = int(count_text)
            fields: list[tuple[str, str]] = []
            for field in identity.split("\x01"):
                if not field:
                    continue
                key, sep, value = field.partition("\x02")
                if not sep:
                    raise ValueError(f"malformed field {path}:{line_no}: {field!r}")
                fields.append((key, value))
            canonical = "|".join(f"{key}={value}" for key, value in fields)
            if canonical in points:
                raise ValueError(f"duplicate point identity in {path}:{line_no}")
            points[canonical] = count
    return points


def identity_sha(identity: str) -> str:
    return hashlib.sha256(identity.encode("utf-8")).hexdigest()


@lru_cache(maxsize=1)
def main_product_sources() -> set[str]:
    manifest = json.loads(
        (SOURCE / "round4_dataset_manifest.json").read_text()
    )
    return {
        str(Path(path).as_posix()).removeprefix("rtl/")
        for path in manifest["datasets"]["main_subsystem"]["compiled_product_sources"]
    }


def point_scope(identity: str) -> str:
    fields = dict(field.split("=", 1) for field in identity.split("|") if "=" in field)
    source = fields.get("f", "").replace("\\", "/")
    # Verilator may emit source paths relative to the generated object
    # directory (for example ``bus/axi/Foo.sv``), so classify against the
    # compiled Main Top source manifest rather than relying on an ``rtl/``
    # prefix being present in the coverage record.
    normalized = source
    while normalized.startswith("../"):
        normalized = normalized[3:]
    normalized = normalized.removeprefix("rtl/")
    if normalized in main_product_sources():
        return "PRODUCT_RTL"
    if "/dv/" in source or source.startswith("dv/") or "/tests/" in source:
        return "TESTBENCH"
    return "GENERATED_OTHER"


def classify(row: dict[str, str]) -> str:
    reach = row.get("legal_reachability", "")
    if reach.startswith("Legal recovery when a line disappears"):
        return "REACHABLE_UNHIT"
    if reach.startswith("Legal and directed: valid output can be held"):
        return "REACHABLE_UNHIT"
    if reach.startswith("Legal; grant and L2 read acceptance may occur"):
        return "REACHABLE_UNHIT"
    # No record is promoted to proven-unreachable, tool-limited, or waived on
    # a heuristic. These are triage labels pending evidence/review.
    return "REQUIRES_INVESTIGATION"


def write_point_delta() -> dict[str, object]:
    baseline_path = RAW / "main_round3_frozen.dat.gz"
    canary_path = RAW / "main_canary_seed_3237998081.dat.gz"
    merged_path = RAW / "main_round3_plus_canary.dat.gz"
    baseline = parse_dat(baseline_path)
    canary = parse_dat(canary_path)
    merged = parse_dat(merged_path)
    sets = (set(baseline), set(canary), set(merged))
    if not (sets[0] == sets[1] == sets[2]):
        raise ValueError(
            "point identity mismatch: "
            f"baseline-only={len(sets[0]-sets[1])}, "
            f"canary-only={len(sets[1]-sets[0])}, "
            f"merged-only={len(sets[2]-sets[0])}"
        )
    bad = [identity for identity in baseline if merged[identity] != baseline[identity] + canary[identity]]
    if bad:
        raise ValueError(f"coverage merge is not additive for {len(bad)} point identities")

    out = DOCS / "round4_point_id_delta.csv"
    counts = Counter()
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow([
            "dataset", "point_id_sha256", "canonical_identity", "scope",
            "baseline_count", "canary_count", "merged_count", "delta", "transition",
        ])
        for identity in sorted(baseline):
            before, stimulus, after = baseline[identity], canary[identity], merged[identity]
            scope = point_scope(identity)
            if before == 0 and after > 0:
                transition = "ZERO_TO_HIT"
            elif before > 0 and after == 0:
                transition = "HIT_LOST"
            elif after != before:
                transition = "COUNT_CHANGE"
            else:
                transition = "UNCHANGED"
            counts[transition] += 1
            if scope == "PRODUCT_RTL" and transition == "ZERO_TO_HIT":
                counts["PRODUCT_RTL_ZERO_TO_HIT"] += 1
            w.writerow([
                "Main subsystem (CoherentCacheSubsystem_tb)", identity_sha(identity), identity,
                scope, before, stimulus, after, after - before, transition,
            ])
    return {
        "baseline_points": len(baseline),
        "canary_points": len(canary),
        "merged_points": len(merged),
        "identity_mismatch_count": 0,
        "non_additive_point_count": 0,
        "transitions": dict(counts),
        "output": str(out.relative_to(ROOT)),
        "baseline_sha256": sha256(baseline_path),
        "canary_sha256": sha256(canary_path),
        "merged_sha256": sha256(merged_path),
    }


def write_round3_round4_raw_delta() -> dict[str, object]:
    """Compare frozen and current Main Top point counts without merging datasets."""
    old_manifest = json.loads((SOURCE / "round3_dataset_manifest.json").read_text())
    new_manifest = json.loads((SOURCE / "round4_dataset_manifest.json").read_text())
    old_ds = old_manifest["datasets"]["main_subsystem"]
    new_ds = new_manifest["datasets"]["main_subsystem"]

    # Reject comparisons across different elaborations or stimulus contracts.
    for field in ("top", "filelist", "filelist_sha256", "compile_options", "tests", "compiled_product_sources"):
        if old_ds.get(field) != new_ds.get(field):
            raise ValueError(f"Main Top baseline/current incompatible field: {field}")
    if old_manifest.get("product_rtl_fingerprint") != new_manifest.get("product_rtl_fingerprint"):
        raise ValueError("Product RTL fingerprint changed; point-by-point comparison requires review")

    old_path = RAW / "main_round3_frozen.dat.gz"
    new_path = RAW / "main_round4_current.dat.gz"
    old_points = parse_dat(old_path)
    new_points = parse_dat(new_path)
    old_ids, new_ids = set(old_points), set(new_points)
    if old_ids != new_ids:
        raise ValueError(
            "Main Top point identity set changed: "
            f"Round3-only={len(old_ids-new_ids)}, Round4-only={len(new_ids-old_ids)}"
        )

    counts = Counter()
    out = DOCS / "round3_round4_raw_point_id_delta.csv"
    with out.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow([
            "point_id_sha256", "canonical_identity", "scope", "metric", "rtl_source",
            "source_line", "round3_count", "round4_count", "count_delta", "transition",
            "round3_dataset_fingerprint", "round4_dataset_fingerprint", "comparison_only",
        ])
        for identity in sorted(old_ids):
            before, after = old_points[identity], new_points[identity]
            fields = dict(field.split("=", 1) for field in identity.split("|") if "=" in field)
            scope = point_scope(identity)
            if before == 0 and after > 0:
                transition = "ZERO_TO_HIT"
            elif before > 0 and after == 0:
                transition = "HIT_LOST"
            elif after > before:
                transition = "COUNT_INCREASE"
            elif after < before:
                transition = "COUNT_DECREASE"
            else:
                transition = "UNCHANGED"
            counts[transition] += 1
            writer.writerow([
                identity_sha(identity), identity, scope, fields.get("t", ""),
                fields.get("f", ""), fields.get("l", ""), before, after,
                after - before, transition, old_ds["dataset_fingerprint"],
                new_ds["dataset_fingerprint"], "YES; never merge counts across these runs",
            ])

    return {
        "round3_dataset_fingerprint": old_ds["dataset_fingerprint"],
        "round4_dataset_fingerprint": new_ds["dataset_fingerprint"],
        "round3_raw_sha256": old_ds["raw_sha256"],
        "round4_raw_sha256": new_ds["raw_sha256"],
        # Compare the decompressed native .dat payloads. gzip embeds metadata,
        # so different .gz bytes do not imply different coverage data.
        "raw_contents_identical": old_ds["raw_sha256"] == new_ds["raw_sha256"],
        "compressed_artifacts_byte_identical": sha256(old_path) == sha256(new_path),
        "point_identity_count": len(old_ids),
        "transitions": dict(counts),
        "output": str(out.relative_to(ROOT)),
        "interpretation": "Comparison only; no cross-run coverage merge or denominator aggregation.",
    }


def write_matrix_identity_delta() -> dict[str, int]:
    current_path = SOURCE / "round4_current_point_matrix.csv"
    old_path = SOURCE / "round3_point_matrix.csv"
    with current_path.open(newline="", encoding="utf-8") as f:
        current_rows = list(csv.DictReader(f))
    with old_path.open(newline="", encoding="utf-8") as f:
        old_rows = list(csv.DictReader(f))
    current = {r["point_id"] for r in current_rows}
    old = {r["point_id"] for r in old_rows}
    if len(current) != len(current_rows) or len(old) != len(old_rows):
        raise ValueError("duplicate point IDs found in one of the closure matrices")
    out = DOCS / "round3_round4_matrix_point_id_delta.csv"
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["point_id", "comparison", "round3_dataset", "round4_dataset", "note"])
        for pid in sorted(old - current):
            w.writerow([pid, "ROUND3_ONLY", "Round 3 matrix", "", "Historical zero-count record absent from regenerated Round 4 matrix; absence is not a closure claim."])
        for pid in sorted(current - old):
            w.writerow([pid, "ROUND4_ONLY", "", "Round 4 matrix", "Newly emitted zero-count observation; remains OPEN."])
    return {
        "round3_rows": len(old_rows), "round4_rows": len(current_rows),
        "shared_point_ids": len(old & current), "round3_only": len(old - current),
        "round4_only": len(current - old), "output": str(out.relative_to(ROOT)),
    }


def write_triage() -> dict[str, object]:
    src = SOURCE / "round4_current_point_matrix.csv"
    out = DOCS / "round4_coverage_gap_triage.csv"
    manifest = json.loads((SOURCE / "round4_dataset_manifest.json").read_text())
    dataset_by_label = {v["label"]: (key, v) for key, v in manifest["datasets"].items()}
    with src.open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    counts = Counter()
    fields = [
        "dataset", "dataset_key", "top", "point_id", "metric", "coverage_type",
        "rtl_source", "source_line", "block", "coverage_point", "feature_spec",
        "category", "root_cause", "reachability_basis", "trigger_condition",
        "planned_test", "checker_or_proof", "raw_evidence_path", "risk",
        "disposition", "closure_status", "review_status",
    ]
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        for row in rows:
            label = row["raw_dataset"]
            key, ds = dataset_by_label[label]
            category = classify(row)
            metric = row["metric"]
            coverage_type = (
                "LINE" if "line" in metric.lower() else
                "BRANCH" if "branch" in metric.lower() else
                "FSM_STATE" if "state" in metric.lower() else
                "FSM_ARC" if "arc" in metric.lower() else "OTHER"
            )
            record = {
                "dataset": label,
                "dataset_key": key,
                "top": ds.get("top", ""),
                "point_id": row["point_id"],
                "metric": metric,
                "coverage_type": coverage_type,
                "rtl_source": row["rtl_source"],
                "source_line": row["source_line"],
                "block": row["block"],
                "coverage_point": row["coverage_point"],
                "feature_spec": row["feature_spec"],
                "category": category,
                "root_cause": row["why_unhit"],
                "reachability_basis": row["legal_reachability"],
                "trigger_condition": row["recommended_action"],
                "planned_test": row["remaining_action"],
                "checker_or_proof": row["testcase_checker_formal_evidence"],
                "raw_evidence_path": ds.get("raw_file", ""),
                "risk": row["risk"],
                "disposition": "OPEN; no waiver approved",
                "closure_status": "OPEN",
                "review_status": "Triage only; point-level human review remains required",
            }
            w.writerow(record)
            counts[category] += 1
    expected = {
        "REACHABLE_UNHIT": 79,
        "REQUIRES_INVESTIGATION": 919,
    }
    if len(rows) != 998 or dict(counts) != expected:
        raise ValueError(f"unexpected triage row/category counts: rows={len(rows)} categories={dict(counts)}")
    return {"rows": len(rows), "categories": dict(counts), "all_open": True, "output": str(out.relative_to(ROOT))}


def write_directed_matrix() -> dict[str, int]:
    """Record what current evidence says; do not infer that PASS closes raw points."""
    rows = [
        ["D01", "Main Top unsupported APB CSR address", "Select an unmapped CSR address and complete APB setup/access", "APB response/error contract; CSR read data", "No Main Top stimulus in CoherentCacheSubsystem_tb; CSR is exercised in a separate bus/AXI dataset", "No Main Top Point ID delta expected from the present canary", "Bus blocks raw dataset; separate top, not mergeable into Main", "OPEN for Main Top; separate bus block regression PASS"],
        ["D02", "Four overlapping CPU miss transactions", "CPU0 A/B and CPU1 C/D are distinct lines/sets; all four requests accepted before first CPU response", "Per-core request/response association and data checker", "Main canary reports peak=2, ctx2_cycles=0, ctx3_cycles=0", "No Main Top zero-to-hit Point ID", "DirectoryMshrBank block separately tests four contexts; does not prove 4 CPU misses in Main Top", "OPEN"],
        ["D03", "Probe during Miss / PutM / Owner-data Snoop", "Create an active miss/replacement and legally issue peer probe while owner has dirty data", "Check snoop response, full line data, metadata/Directory update, and transaction retirement", "Standalone SharedLineEngine tests PutM and dirty owner snoop; Main top has distinct replacement/snoop cases, but this exact overlap is not evidenced by canary", "No Main Top zero-to-hit Point ID", "Block evidence remains scoped to SharedLineEngine_tb", "OPEN for requested combined scenario"],
        ["D04", "Reset during refill and release", "Assert reset at selected refill/retirement phase and then issue recovery read", "No stale response; no leaked context; recovery data correct", "Main canary has refill/response/snoop/writeback reset cases; no new raw point activated", "No Main Top zero-to-hit Point ID", "Main canary log plus current Main raw dataset", "Existing scenario PASS; raw gaps remain OPEN"],
        ["D05", "AXI backpressure and legal error response", "Independently stall R/B or AXI request channels; inject contract-defined response error", "ID/beat/last routing, payload stability, fail-stop/recovery", "AXI subsystem and bus block regressions run as independent tops", "No Main Top zero-to-hit Point ID", "AXI top and bus block raw datasets; never merge into Main", "Separate tops PASS; full-system combined scenario OPEN"],
        ["D06", "Replacement / Directory arbitration conflicts", "Cause same-set or shared-write-port contention with valid replacement, snoop, or grant offers", "Stable offer payload, exactly-once commit, correct victim/data and forward progress", "Main canary includes phase4 replacement race; DirectoryMshrBank block covers offer competition/backpressure", "No Main Top zero-to-hit Point ID", "Main raw plus separate DirectoryMshrBank block raw", "Partial; contention variants remain OPEN"],
    ]
    out = DOCS / "round4_directed_test_matrix.csv"
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["test_id", "scenario", "trigger_condition", "checker_contract", "observed_result", "raw_point_delta", "evidence_scope", "status"])
        w.writerows(rows)
    return {"rows": len(rows), "main_zero_to_hit_from_canary": 0}


def write_raw_manifest() -> dict[str, int]:
    manifest = json.loads((SOURCE / "round4_dataset_manifest.json").read_text())
    datasets = []
    for key, ds in manifest["datasets"].items():
        raw_name = {
            "main_subsystem": "main_round4_current.dat.gz",
            "axi_subsystem": "coherent_cache_axi_subsystem.dat.gz",
            "bus_blocks": "bus_blocks.dat.gz",
            "directory_controller": "directory_controller.dat.gz",
            "directory_mshr_bank": "directory_mshr_bank.dat.gz",
            "mesi_l1_controller": "mesi_l1_controller.dat.gz",
            "shared_l2_directory_array": "shared_l2_directory_array.dat.gz",
            "shared_line_engine": "shared_line_engine.dat.gz",
        }[key]
        artifact = RAW / raw_name
        if not artifact.exists():
            raise FileNotFoundError(artifact)
        with gzip.open(artifact, "rb") as f:
            h = hashlib.sha256()
            for block in iter(lambda: f.read(1024 * 1024), b""):
                h.update(block)
        raw_sha = h.hexdigest()
        if raw_sha != ds["raw_sha256"]:
            raise ValueError(f"raw SHA mismatch for {key}: {raw_sha} != {ds['raw_sha256']}")
        datasets.append({
            "dataset_key": key, "label": ds["label"], "top": ds["top"],
            "raw_artifact": f"raw/{raw_name}", "raw_sha256": raw_sha,
            "compressed_sha256": sha256(artifact), "dataset_fingerprint": ds["dataset_fingerprint"],
            "filelist": ds["filelist"], "filelist_sha256": ds["filelist_sha256"],
            "tests": "; ".join(ds["tests"]), "source_head": manifest["repository_head"],
            "scope": ds["scope"], "compile_options": " ; ".join(ds["compile_options"]),
            "regression_gate": ds["regression_gate"],
        })
    out = DOCS / "round4_raw_run_manifest.csv"
    with out.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(datasets[0]))
        writer.writeheader()
        writer.writerows(datasets)

    # The merge pipeline artifacts are evidence about the coverage-tool data
    # path, not additional independent Main Top datasets. Keep them in a
    # separate inventory so they cannot accidentally be counted as another
    # top or be merged into the Round 4 release dataset.
    pipeline_rows = []
    pipeline_artifacts = [
        ("round3_baseline", "main_round3_frozen.dat.gz", "Main Top frozen Round 3 baseline"),
        ("canary", "main_canary_seed_3237998081.dat.gz", "Main Top controlled canary run"),
        ("merged_expected", "main_round3_plus_canary.dat.gz", "Main Top baseline + canary expected merge"),
        ("round4_current", "main_round4_current.dat.gz", "Main Top current Round 4 audited capture"),
    ]
    for role, raw_name, description in pipeline_artifacts:
        artifact = RAW / raw_name
        with gzip.open(artifact, "rb") as f:
            h = hashlib.sha256()
            size = 0
            for block in iter(lambda: f.read(1024 * 1024), b""):
                h.update(block)
                size += len(block)
        pipeline_rows.append({
            "role": role,
            "description": description,
            "top": "CoherentCacheSubsystem_tb",
            "raw_artifact": f"raw/{raw_name}",
            "uncompressed_size_bytes": size,
            "raw_sha256": h.hexdigest(),
            "compressed_sha256": sha256(artifact),
            "dataset_fingerprint": "" if role in {"canary", "merged_expected"} else
                manifest["datasets"]["main_subsystem"]["dataset_fingerprint"],
            "use_for_closure": "NO; pipeline validation only" if role != "round4_current" else
                "Round 4 Main Top raw dataset; standalone, not merged with Round 3",
        })
    pipeline_out = DOCS / "round4_pipeline_artifact_manifest.csv"
    with pipeline_out.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(pipeline_rows[0]))
        writer.writeheader()
        writer.writerows(pipeline_rows)
    return {"datasets": len(datasets), "pipeline_artifacts": len(pipeline_rows)}


def write_summary(point: dict[str, object], matrix: dict[str, int], triage: dict[str, object], directed: dict[str, int], raw_delta: dict[str, object]) -> None:
    manifest = json.loads((SOURCE / "round4_dataset_manifest.json").read_text())
    main = manifest["datasets"]["main_subsystem"]
    text = f"""# Round 4 Coverage Closure Summary

## Result

**Status: OPEN.** Round 4 confirms the coverage capture/merge pipeline arithmetic, but it did not create a new Main Top zero-to-hit Product RTL point. Required full regression, stress, mutation, formal, and release-gate closure were not run in this round.

## Main Top raw baseline

- Source snapshot: `{manifest['repository_head']}`; branch `{manifest['branch']}`.
- Top: `{main['top']}`; dataset fingerprint `{main['dataset_fingerprint']}`; filelist SHA-256 `{main['filelist_sha256']}`.
- Line {main['metrics']['line']['hit']}/{main['metrics']['line']['total']}; branch {main['metrics']['branch']['hit']}/{main['metrics']['branch']['total']}; toggle {main['metrics']['toggle']['hit']}/{main['metrics']['toggle']['total']}; FSM state {main['metrics']['fsm_state']['hit']}/{main['metrics']['fsm_state']['total']}; FSM arc {main['metrics']['fsm_arc']['hit']}/{main['metrics']['fsm_arc']['total']}.
- Main Raw `.dat` SHA-256: `{main['raw_sha256']}`.

## Canary/merge evidence

- Round 3 baseline, canary, and merged Raw `.dat` each contain {point['baseline_points']:,} identical native point identities.
- Pointwise merged counts equal baseline + canary for every point; identity mismatch={point['identity_mismatch_count']}, non-additive points={point['non_additive_point_count']}.
- Product RTL zero-to-hit points: {point['transitions'].get('PRODUCT_RTL_ZERO_TO_HIT', 0)}. Total zero-to-hit is {point['transitions'].get('ZERO_TO_HIT', 0)}.
- Count changes are not coverage closure. Canary observed peak L1 miss context occupancy 2; context 2/3 cycles were zero.
- Round 3 → Round 4 Main raw point comparison: {raw_delta['point_identity_count']:,} identities; decompressed Raw `.dat` contents identical: {raw_delta['raw_contents_identical']}; compressed `.gz` artifacts byte-identical: {raw_delta['compressed_artifacts_byte_identical']}; transitions `{json.dumps(raw_delta['transitions'], sort_keys=True)}`. The run fingerprints differ, so this is comparison evidence only and their counts were not merged.

## OPEN review

- Current Dataset-scoped matrix rows: {triage['rows']}; categories: `{json.dumps(triage['categories'], sort_keys=True)}`. Every row remains OPEN; no waiver was approved.
- Round 3 matrix rows {matrix['round3_rows']}; Round 4 rows {matrix['round4_rows']}; shared {matrix['shared_point_ids']}; Round3-only {matrix['round3_only']}; Round4-only {matrix['round4_only']}. Missing historical row is not a closure claim.
- Six directed risk scenarios are mapped in `round4_directed_test_matrix.csv`; where evidence exists only in standalone Block/AXI tops, it is explicitly not transferred to Main Top.
- Formal: NOT RUN in this round (deferred); waiver approvals: 0.

## Regression status

- `make COHERENCE_JOBS=2 coherence_coverage_audit`: first attempt stopped with exit 143; rerun completed with exit 0. Details and raw run inventory are in `round4_coverage_pipeline_audit.md`.
- Independent Block/AXI coverage datasets are reported separately; their numerators/denominators are not added to Main Top.
- `coherence_verify`, full-system verify, stress, mutation, formal and release gate: NOT RUN as a complete Round 4 final regression set.

This package is evidence for an audit round only. It is not Code Coverage Closure or Release Sign-off.
"""
    (DOCS / "round4_summary.md").write_text(text, encoding="utf-8")


def main() -> None:
    DOCS.mkdir(parents=True, exist_ok=True)
    point = write_point_delta()
    raw_delta = write_round3_round4_raw_delta()
    matrix_delta = write_matrix_identity_delta()
    triage = write_triage()
    directed = write_directed_matrix()
    raw = write_raw_manifest()
    write_summary(point, matrix_delta, triage, directed, raw_delta)
    result = {"point_delta": point, "round3_round4_raw_delta": raw_delta, "matrix_point_id_delta": matrix_delta, "triage": triage, "directed_tests": directed, "raw_manifest": raw}
    (ROUND4 / "final_evidence/round4_generation_check.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
