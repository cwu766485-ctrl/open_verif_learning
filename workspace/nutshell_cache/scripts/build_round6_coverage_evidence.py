#!/usr/bin/env python3
"""Build point-preserving Round 6 coverage inventories and run deltas.

This script never changes the coverage denominator. It derives reports from
native Verilator .dat files and Verilator's line-info export, then preserves
the original point identities in CSV/JSON evidence.
"""

from __future__ import annotations

import argparse
import csv
import gzip
import hashlib
import json
import os
import subprocess
import tempfile
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ROUND4 = ROOT / "docs/coverage_closure_v13_round4_20261123"
ROUND6 = ROOT / "docs/coverage_closure_v13_round6_20261125"
POINT_TYPES = {"branch", "toggle", "fsm_state", "fsm_arc"}
METRIC_TYPES = ("line", "branch", "toggle", "fsm_state", "fsm_arc")


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def normalize_source(value: str) -> str:
    value = value.replace("\\", "/")
    while value.startswith("../"):
        value = value[3:]
    return value.removeprefix("rtl/")


def product_sources() -> set[str]:
    manifest = json.loads(
        (ROUND4 / "source/round4_dataset_manifest.json").read_text()
    )
    ds = manifest["datasets"]["main_subsystem"]
    return {normalize_source(p) for p in ds["compiled_product_sources"]}


def testbench_manifest() -> tuple[list[str], str]:
    tb_root = ROOT / "dv/blocks/coherent_cache_subsystem/tb"
    paths = sorted(tb_root.rglob("*.sv")) + sorted(tb_root.rglob("*.svh"))
    paths = sorted(set(paths + [ROOT / "dv/coverage/coherence_map.json"]))
    entries = [
        f"{path.relative_to(ROOT).as_posix()}:{sha256(path)}" for path in paths
    ]
    return [path.relative_to(ROOT).as_posix() for path in paths], hashlib.sha256(
        "\n".join(entries).encode()
    ).hexdigest()


def read_raw(path: Path, products: set[str]) -> dict[str, dict[str, object]]:
    opener = gzip.open if path.suffix == ".gz" else open
    points: dict[str, dict[str, object]] = {}
    with opener(path, "rt", encoding="utf-8", errors="strict") as stream:
        header = stream.readline().rstrip("\n")
        if header != "# SystemC::Coverage-3":
            raise ValueError(f"unsupported coverage header in {path}: {header!r}")
        for line_no, raw in enumerate(stream, 2):
            raw = raw.rstrip("\n")
            if not raw:
                continue
            identity, count_text = raw[3:].rsplit("' ", 1)
            fields: dict[str, str] = {}
            for field in identity.split("\x01"):
                if not field:
                    continue
                key, sep, value = field.partition("\x02")
                if not sep:
                    raise ValueError(f"malformed field in {path}:{line_no}")
                fields[key] = value
            source = normalize_source(fields.get("f", ""))
            kind = fields.get("t", "")
            if source not in products or kind not in POINT_TYPES:
                continue
            fields["f"] = source
            canonical = "|".join(f"{key}={fields[key]}" for key in sorted(fields))
            point_id = hashlib.sha256(canonical.encode()).hexdigest()
            if point_id in points:
                raise ValueError(f"duplicate Product RTL point at {path}:{line_no}")
            points[point_id] = {
                "point_id": point_id,
                "canonical_identity": canonical,
                "fields": fields,
                "count": int(count_text),
                "source": source,
                "kind": kind,
            }
    return points


def run_line_info(dat: Path, output: Path) -> None:
    tool = os.environ.get("VERILATOR_COVERAGE", "verilator_coverage")
    subprocess.run(
        [tool, "--filter-type", "line", "--write-info", str(output), str(dat)],
        cwd=ROOT,
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )


def read_line_info(path: Path, products: set[str]) -> dict[tuple[str, int], int]:
    result: dict[tuple[str, int], int] = {}
    source = ""
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if raw.startswith("SF:"):
            source = normalize_source(raw[3:])
        elif raw.startswith("DA:") and source in products:
            number, count = raw[3:].split(",", 2)[:2]
            key = (source, int(number))
            result[key] = max(result.get(key, 0), int(count))
    return result


def source_line(source: str, line: int) -> str:
    path = ROOT / "rtl" / source
    try:
        return path.read_text(encoding="utf-8").splitlines()[line - 1].strip()
    except (OSError, IndexError):
        return ""


def csv_write(path: Path, columns: list[str], rows: list[dict[str, object]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as stream:
        writer = csv.DictWriter(stream, fieldnames=columns, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def record_for_point(point: dict[str, object]) -> dict[str, object]:
    fields = point["fields"]
    source = str(point["source"])
    line = int(fields.get("l", "0") or 0)
    kind = str(point["kind"])
    return {
        "point_id": point["point_id"],
        "kind": kind,
        "source": source,
        "rtl_line": line,
        "source_text": source_line(source, line) if line else "",
        "hierarchical_instance": fields.get("h", ""),
        "verilator_page": fields.get("page", ""),
        "ordinal": fields.get("n", ""),
        "outcome_or_transition": fields.get("o", ""),
        "fsm_from": fields.get("Ff", ""),
        "fsm_to": fields.get("Ft", ""),
        "fsm_variable": fields.get("Fv", ""),
        "fsm_artificial_tag": fields.get("Fg", ""),
        "count": point["count"],
        "hit": int(int(point["count"]) > 0),
        "canonical_identity": point["canonical_identity"],
    }


def point_inventory(
    points: dict[str, dict[str, object]], lines: dict[tuple[str, int], int]
) -> list[dict[str, object]]:
    rows: list[dict[str, object]] = []
    for point in points.values():
        rows.append(record_for_point(point))
    for (source, line), count in lines.items():
        identity = f"line|{source}|{line}"
        rows.append({
            "point_id": hashlib.sha256(identity.encode()).hexdigest(),
            "kind": "line",
            "source": source,
            "rtl_line": line,
            "source_text": source_line(source, line),
            "hierarchical_instance": "",
            "verilator_page": "",
            "ordinal": "",
            "outcome_or_transition": "",
            "fsm_from": "",
            "fsm_to": "",
            "fsm_variable": "",
            "fsm_artificial_tag": "",
            "count": count,
            "hit": int(count > 0),
            "canonical_identity": identity,
        })
    return sorted(rows, key=lambda r: (str(r["kind"]), str(r["source"]), int(r["rtl_line"]), str(r["point_id"])))


def metric_summary(rows: list[dict[str, object]]) -> dict[str, dict[str, int]]:
    summary = {kind: {"hit": 0, "total": 0, "miss": 0} for kind in METRIC_TYPES}
    for row in rows:
        kind = str(row["kind"])
        summary[kind]["total"] += 1
        summary[kind]["hit"] += int(row["hit"])
    for item in summary.values():
        item["miss"] = item["total"] - item["hit"]
    return summary


def build(args: argparse.Namespace) -> None:
    products = product_sources()
    legal_names = [x.strip() for x in args.legal_profiles.split(",") if x.strip()]
    fault_names = [x.strip() for x in args.fault_profiles.split(",") if x.strip()]
    legal_paths = [args.run_dir / f"{name}.dat" for name in legal_names]
    fault_paths = [args.run_dir / f"{name}.dat" for name in fault_names]
    if not legal_paths or any(not p.is_file() for p in legal_paths + fault_paths):
        raise FileNotFoundError("one or more requested raw profile files are absent")

    args.out_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="round6_cov_") as tmp:
        tmpdir = Path(tmp)
        per_test_points: dict[str, dict[str, dict[str, object]]] = {}
        per_test_lines: dict[str, dict[tuple[str, int], int]] = {}
        for name, path in zip(legal_names + fault_names, legal_paths + fault_paths):
            per_test_points[name] = read_raw(path, products)
            info = tmpdir / f"{name}.info"
            run_line_info(path, info)
            per_test_lines[name] = read_line_info(info, products)

        expected_ids = set(per_test_points[legal_names[0]])
        for name, points in per_test_points.items():
            if set(points) != expected_ids:
                raise ValueError(
                    f"native point inventory mismatch for {name}: "
                    f"missing={len(expected_ids-set(points))}, extra={len(set(points)-expected_ids)}"
                )

        def merge_paths(paths: list[Path], destination: Path) -> None:
            subprocess.run(
                [os.environ.get("VERILATOR_COVERAGE", "verilator_coverage"),
                 "--write", str(destination), *map(str, paths)],
                cwd=ROOT, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                text=True,
            )

        legal_merged = args.out_dir / "main_legal_merged.dat"
        merge_paths(legal_paths, legal_merged)
        fault_merged: Path | None = None
        if fault_paths:
            fault_merged = args.out_dir / "main_fault_merged.dat"
            merge_paths(fault_paths, fault_merged)
        comprehensive: Path | None = None
        if fault_paths:
            comprehensive = args.out_dir / "main_comprehensive_merged.dat"
            merge_paths(legal_paths + fault_paths, comprehensive)

        merged_points = read_raw(legal_merged, products)
        merged_info = tmpdir / "legal_merged.info"
        run_line_info(legal_merged, merged_info)
        merged_lines = read_line_info(merged_info, products)
        legal_inventory = point_inventory(merged_points, merged_lines)
        csv_write(args.out_dir / "point_id_inventory.csv", list(legal_inventory[0]), legal_inventory)
        legal_gaps = [row for row in legal_inventory if int(row["hit"]) == 0]
        csv_write(args.out_dir / "remaining_gap_matrix.csv", list(legal_inventory[0]), legal_gaps)

        fault_inventory: list[dict[str, object]] | None = None
        if fault_merged:
            fault_points = read_raw(fault_merged, products)
            fault_info = tmpdir / "fault_merged.info"
            run_line_info(fault_merged, fault_info)
            fault_inventory = point_inventory(fault_points, read_line_info(fault_info, products))
            csv_write(args.out_dir / "fault_point_id_inventory.csv", list(fault_inventory[0]), fault_inventory)
            csv_write(args.out_dir / "fault_remaining_gap_matrix.csv", list(fault_inventory[0]), [row for row in fault_inventory if int(row["hit"]) == 0])

        comprehensive_inventory: list[dict[str, object]] | None = None
        if comprehensive:
            comp_points = read_raw(comprehensive, products)
            comp_info = tmpdir / "comprehensive.info"
            run_line_info(comprehensive, comp_info)
            comprehensive_inventory = point_inventory(comp_points, read_line_info(comp_info, products))
            csv_write(args.out_dir / "comprehensive_point_id_inventory.csv", list(comprehensive_inventory[0]), comprehensive_inventory)
            csv_write(args.out_dir / "comprehensive_remaining_gap_matrix.csv", list(comprehensive_inventory[0]), [row for row in comprehensive_inventory if int(row["hit"]) == 0])

        # FSM mappings are emitted for the comprehensive view, while legal
        # and fault inventories remain separately available above.
        mapping_inventory = comprehensive_inventory or legal_inventory
        fsm_rows = [row for row in mapping_inventory if row["kind"] in ("fsm_state", "fsm_arc")]
        csv_write(args.out_dir / "fsm_state_arc_mapping.csv", list(mapping_inventory[0]), fsm_rows)

        # Delta attribution uses a point-wise union over legal and fault
        # profiles. It never adds hit totals or substitutes functional data.
        covered_ids: set[str] = set()
        covered_lines: set[tuple[str, int]] = set()
        delta_rows: list[dict[str, object]] = []
        test_summaries: list[dict[str, object]] = []
        for name in legal_names + fault_names:
            points = per_test_points[name]
            lines = per_test_lines[name]
            new_rows: list[dict[str, object]] = []
            for point_id, point in points.items():
                if int(point["count"]) > 0 and point_id not in covered_ids:
                    row = record_for_point(point)
                    row["test"] = name
                    row["profile_kind"] = "legal" if name in legal_names else "fault"
                    new_rows.append(row)
            for (source, line), count in lines.items():
                key = (source, line)
                if count > 0 and key not in covered_lines:
                    ident = f"line|{source}|{line}"
                    row = {
                        "test": name,
                        "profile_kind": "legal" if name in legal_names else "fault",
                        "point_id": hashlib.sha256(ident.encode()).hexdigest(),
                        "kind": "line", "source": source, "rtl_line": line,
                        "source_text": source_line(source, line),
                        "hierarchical_instance": "", "verilator_page": "",
                        "ordinal": "", "outcome_or_transition": "",
                        "fsm_from": "", "fsm_to": "", "fsm_variable": "",
                        "fsm_artificial_tag": "", "count": count, "hit": 1,
                        "canonical_identity": ident,
                    }
                    new_rows.append(row)
                    covered_lines.add(key)
            covered_ids.update(
                point_id for point_id, point in points.items() if int(point["count"]) > 0
            )
            delta_rows.extend(new_rows)
            new_count = Counter(str(row["kind"]) for row in new_rows)
            test_summaries.append({"test": name, "profile_kind": "legal" if name in legal_names else "fault", **{kind: new_count[kind] for kind in METRIC_TYPES}, "zero_to_hit_points": len(new_rows)})
        csv_write(args.out_dir / "per_test_zero_to_hit_delta.csv", list(delta_rows[0]) if delta_rows else ["test", "point_id", "kind"], delta_rows)
        (args.out_dir / "per_test_zero_to_hit_delta.json").write_text(json.dumps(test_summaries, indent=2) + "\n")

        separate: dict[str, object] = {"legal": metric_summary(legal_inventory)}
        if fault_inventory is not None:
            separate["fault"] = metric_summary(fault_inventory)
        if comprehensive_inventory is not None:
            separate["comprehensive"] = metric_summary(comprehensive_inventory)
        tb_sources, tb_fingerprint = testbench_manifest()
        summary = {
            "run_label": args.label,
            "top": "CoherentCacheSubsystem_tb",
            "metrics": separate,
            "legal_profiles": [
                {"name": name, "raw_sha256": sha256(path)}
                for name, path in zip(legal_names, legal_paths)
            ],
            "fault_profiles": [
                {"name": name, "raw_sha256": sha256(path)}
                for name, path in zip(fault_names, fault_paths)
            ],
            "product_rtl_sources": len(products),
            "product_rtl_fingerprint": hashlib.sha256("\n".join(
                f"{source}:{sha256(ROOT / 'rtl' / source)}" for source in sorted(products)
            ).encode()).hexdigest(),
            "filelist_sha256": sha256(ROOT / "dv/blocks/coherent_cache_subsystem/filelist.f"),
            "testbench_sha256": sha256(ROOT / "dv/blocks/coherent_cache_subsystem/tb/CoherentCacheSubsystem_tb.sv"),
            "testbench_source_files": tb_sources,
            "testbench_source_fingerprint": tb_fingerprint,
            "functional_map_sha256": sha256(ROOT / "dv/coverage/coherence_map.json"),
            "elaboration": {
                "top": "CoherentCacheSubsystem_tb",
                "dut": "CoherentCacheSubsystem defaults: TXN_ID_WIDTH=4, NUM_MSHRS=4",
                "instrumentation": [
                    "--binary", "--timing", "--assert", "-j", "1", "-CFLAGS", "-O0",
                    "-Wall", "-Wno-fatal", "-Wno-BLKSEQ", "--unroll-count", "10000",
                ],
                "coverage": ["--coverage-line", "--coverage-branch", "--coverage-toggle", "--coverage-fsm"],
                "filelist": "dv/blocks/coherent_cache_subsystem/filelist.f",
                "jobs": 1,
            },
            "verilator_version": subprocess.run(
                [os.environ.get("VERILATOR", "verilator"), "--version"], cwd=ROOT,
                check=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            ).stdout.strip(),
            "instrumentation": ["coverage-line", "coverage-branch", "coverage-toggle", "coverage-fsm"],
            "legal_merged_sha256": sha256(legal_merged),
            "fault_merged_sha256": sha256(fault_merged) if fault_merged else None,
            "comprehensive_merged_sha256": sha256(comprehensive) if comprehensive else None,
            "inventory_rows": len(legal_inventory),
            "remaining_gap_rows": len(legal_gaps),
            "comprehensive_inventory_rows": len(comprehensive_inventory) if comprehensive_inventory is not None else None,
            "comprehensive_remaining_gap_rows": sum(1 for row in comprehensive_inventory if int(row["hit"]) == 0) if comprehensive_inventory is not None else None,
        }
        (args.out_dir / "coverage_summary.json").write_text(json.dumps(summary, indent=2) + "\n")

    # Compare the frozen Round 4 Main Top point set with this run.
    old_raw = ROUND4 / "raw/main_round4_current.dat.gz"
    old_points = read_raw(old_raw, products)
    r4_dat = args.out_dir / "round4_current_uncompressed.dat"
    with gzip.open(old_raw, "rb") as src, r4_dat.open("wb") as dst:
        dst.write(src.read())
    old_info = args.out_dir / "round4_current_lines.info"
    run_line_info(r4_dat, old_info)
    old_lines = read_line_info(old_info, products)
    old_line_keys, new_line_keys = set(old_lines), set(merged_lines)
    old_ids, new_ids = set(old_points), set(merged_points)
    delta: list[dict[str, object]] = []
    for point_id in sorted(new_ids - old_ids):
        p = merged_points[point_id]
        row = record_for_point(p); row["change"] = "ADDED_POINT_ID"; delta.append(row)
    for point_id in sorted(old_ids - new_ids):
        p = old_points[point_id]
        row = record_for_point(p); row["change"] = "REMOVED_POINT_ID"; delta.append(row)
    for key in sorted(new_line_keys - old_line_keys):
        source, line = key
        ident = f"line|{source}|{line}"
        delta.append({"change": "ADDED_LINE_POINT", "point_id": hashlib.sha256(ident.encode()).hexdigest(), "kind": "line", "source": source, "rtl_line": line, "source_text": source_line(source, line), "canonical_identity": ident})
    for key in sorted(old_line_keys - new_line_keys):
        source, line = key
        ident = f"line|{source}|{line}"
        delta.append({"change": "REMOVED_LINE_POINT", "point_id": hashlib.sha256(ident.encode()).hexdigest(), "kind": "line", "source": source, "rtl_line": line, "source_text": "", "canonical_identity": ident})
    delta_columns = ["change", "point_id", "kind", "source", "rtl_line", "source_text", "hierarchical_instance", "verilator_page", "ordinal", "outcome_or_transition", "fsm_from", "fsm_to", "fsm_variable", "fsm_artificial_tag", "canonical_identity"]
    csv_write(args.out_dir / "round4_round6_legal_point_id_delta.csv", delta_columns, delta)
    counts = Counter((str(row.get("change")), str(row.get("kind"))) for row in delta)
    summary_rows = [
        {"change": change, "kind": kind, "count": count}
        for (change, kind), count in sorted(counts.items())
    ]
    csv_write(args.out_dir / "round4_round6_legal_point_id_delta_summary.csv", ["change", "kind", "count"], summary_rows)

    # Preserve the Round 5 point set and compare it with the comprehensive
    # Round 6 union. This is an identity-preserving hit-state comparison; it
    # does not change denominators or infer hits from functional coverage.
    r5_inventory_path = ROUND6 / "round5_baseline/point_id_inventory.csv"
    with r5_inventory_path.open(newline="", encoding="utf-8") as stream:
        r5_rows = {row["point_id"]: row for row in csv.DictReader(stream)}
    r6_inventory = comprehensive_inventory or legal_inventory
    r6_rows = {str(row["point_id"]): row for row in r6_inventory}
    if set(r5_rows) != set(r6_rows):
        raise ValueError(
            "Round 5/Round 6 point identity changed: "
            f"removed={len(set(r5_rows)-set(r6_rows))}, "
            f"added={len(set(r6_rows)-set(r5_rows))}"
        )
    comparison: dict[str, object] = {
        "point_identity_count_round5": len(r5_rows),
        "point_identity_count_round6": len(r6_rows),
        "point_identity_set_equal": True,
        "metrics": {},
    }
    changed_rows: list[dict[str, object]] = []
    for kind in METRIC_TYPES:
        old_kind = [row for row in r5_rows.values() if row["kind"] == kind]
        new_kind = [row for row in r6_rows.values() if row["kind"] == kind]
        if len(old_kind) != len(new_kind):
            raise ValueError(
                f"{kind} denominator changed Round 5 {len(old_kind)} "
                f"to Round 6 {len(new_kind)}"
            )
        old_hits = sum(int(row["hit"]) for row in old_kind)
        new_hits = sum(int(row["hit"]) for row in new_kind)
        comparison["metrics"][kind] = {
            "round5_hit": old_hits,
            "round6_hit": new_hits,
            "total": len(old_kind),
            "round5_percent": round(100 * old_hits / len(old_kind), 4) if old_kind else 100.0,
            "round6_percent": round(100 * new_hits / len(new_kind), 4) if new_kind else 100.0,
            "zero_to_hit": sum(
                int(r5_rows[point_id]["hit"] == "0" and int(r6_rows[point_id]["hit"]) == 1)
                for point_id in r5_rows
                if r5_rows[point_id]["kind"] == kind
            ),
            "hit_to_zero": sum(
                int(int(r5_rows[point_id]["hit"]) == 1 and int(r6_rows[point_id]["hit"]) == 0)
                for point_id in r5_rows
                if r5_rows[point_id]["kind"] == kind
            ),
        }
    for point_id, old in r5_rows.items():
        new = r6_rows[point_id]
        old_hit, new_hit = int(old["hit"]), int(new["hit"])
        if old_hit == new_hit:
            continue
        changed_rows.append({
            "point_id": point_id,
            "kind": old["kind"],
            "source": old["source"],
            "rtl_line": old["rtl_line"],
            "hierarchical_instance": old["hierarchical_instance"],
            "verilator_page": old["verilator_page"],
            "ordinal": old["ordinal"],
            "outcome_or_transition": old["outcome_or_transition"],
            "fsm_from": old["fsm_from"],
            "fsm_to": old["fsm_to"],
            "fsm_variable": old["fsm_variable"],
            "fsm_artificial_tag": old["fsm_artificial_tag"],
            "round5_count": old["count"],
            "round6_count": new["count"],
            "round5_hit": old_hit,
            "round6_hit": new_hit,
            "delta": "ZERO_TO_HIT" if new_hit else "HIT_TO_ZERO",
            "canonical_identity": old["canonical_identity"],
        })
    csv_write(args.out_dir / "round5_round6_changed_point_ids.csv", list(changed_rows[0]) if changed_rows else ["point_id", "kind", "delta"], changed_rows)
    (args.out_dir / "round5_round6_coverage_comparison.json").write_text(
        json.dumps(comparison, indent=2) + "\n"
    )
    r4_dat.unlink(missing_ok=True)
    old_info.unlink(missing_ok=True)
    print(json.dumps({
        "output": str(args.out_dir),
        "metrics": separate["legal"],
        "point_delta": {f"{change}|{kind}": count for (change, kind), count in counts.items()},
    }, indent=2))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--run-dir", type=Path, default=ROOT / "reports/coherence/r5_round5_final_r5mshr11")
    parser.add_argument("--out-dir", type=Path, default=ROUND6 / "round5_baseline")
    parser.add_argument("--legal-profiles", default="smoke,multisnoop,seed_00000001,seed_00001234,seed_5EEDC0DE,seed_DEADBEEF,seed_2468ACE0")
    parser.add_argument("--fault-profiles", default="fault_invalid_snoop")
    parser.add_argument("--label", default="Round 5 frozen legal baseline")
    build(parser.parse_args())


if __name__ == "__main__":
    main()
