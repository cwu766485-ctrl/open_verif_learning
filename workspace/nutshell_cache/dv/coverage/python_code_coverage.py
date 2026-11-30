"""Merge and summarize Verilator code coverage captured from Picker/Toffee tests.

Each Picker wrapper (``CoherentCachePythonWrapper``,
``CoherentCacheAxiPythonWrapper``, ``LineMemoryAxi4PythonWrapper``) is its own
elaborated top, so each is reported as an independent dataset. Raw files are
merged only within one dataset; nothing is added across datasets or to the SV
testbench datasets. Wrapper and Picker-generated sources are excluded from the
summary through the product RTL manifest (``rtl/Coherence.files.f``).

Usage:
    python3 -m dv.coverage.python_code_coverage --dataset coherent_python \
        --raw-dir reports/python_code_coverage/raw/coherent_python \
        --out-dir reports/python_code_coverage/coherent_python
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

from dv.coverage import coherence_gap_review as audit
from dv.coverage.coverage_raw_runs import (
    POINT_TYPES,
    PRODUCT,
    fmt,
    metric_counts,
    read_line_info,
    read_points,
)

ROOT = audit.ROOT
SV_MAIN_DAT = ROOT / "reports/coherence/coverage.dat"


def check_expected(raw_dir: Path) -> tuple[list[Path], list[str]]:
    present = sorted(raw_dir.glob("*.dat"))
    expected_file = raw_dir / "expected.txt"
    missing: list[str] = []
    if expected_file.is_file():
        for raw in expected_file.read_text(encoding="utf-8").splitlines():
            path, _, nodeid = raw.partition("\t")
            if path and not Path(path).is_file():
                missing.append(f"{nodeid} -> {path}")
    return present, missing


def run(cmd: list[str]) -> None:
    subprocess.run(cmd, check=True)


def product_only_info(src: Path, dst: Path) -> None:
    """Keep only product RTL records and drop branch records (line view)."""
    out: list[str] = []
    block: list[str] = []
    keep = False
    for raw in src.read_text(encoding="utf-8", errors="replace").splitlines():
        if raw.startswith("SF:"):
            block, keep = [raw], audit.canonical_path(raw[3:]) in PRODUCT
            continue
        if raw.startswith(("BRDA:", "BRF:", "BRH:")):
            continue
        block.append(raw)
        if raw == "end_of_record":
            if keep:
                out.extend(block)
            block, keep = [], False
    dst.write_text("\n".join(out) + "\n", encoding="utf-8")


# Instance path of CoherentCacheSubsystem inside each elaborated top. Only
# datasets listed here can be compared point-by-point with the SV main top.
SUBSYSTEM_PREFIXES = {
    "sv_main": ("CoherentCacheSubsystem_tb.dut.",),
    "coherent_python": (
        "TOP.CoherentCachePythonWrapper_top.CoherentCachePythonWrapper.cache.",
        "CoherentCachePythonWrapper_top.CoherentCachePythonWrapper.cache.",
    ),
}
COMPARE_TYPES = ("branch", "toggle", "fsm_state", "fsm_arc")


def _strip(value: str, prefixes: tuple[str, ...]) -> str:
    for prefix in prefixes:
        value = value.replace(prefix, "")
    return value


def read_portable_points(path: Path, prefixes: tuple[str, ...]) -> dict[tuple, int]:
    """Read points keyed independently of the enclosing top.

    Verilator's ``page`` carries a per-elaboration specialization suffix
    (``Module__T3``) and FSM ``o`` fields embed the full top hierarchy, so raw
    keys never match across tops. Key on source position plus the hierarchy
    relative to the CoherentCacheSubsystem instance instead.
    """
    points: dict[tuple, int] = {}
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if not raw.startswith("C ") or "'" not in raw:
            continue
        try:
            fields = dict(c.split("\x02", 1) for c in raw.split("'", 2)[1].split("\x01")
                          if "\x02" in c)
            count = int(raw.rsplit(" ", 1)[1])
        except (IndexError, ValueError):
            continue
        kind = fields.get("t", "")
        source = audit.canonical_path(fields.get("f", "")) if fields.get("f") else ""
        if kind not in COMPARE_TYPES or source not in PRODUCT:
            continue
        key = (source, kind, fields.get("l", ""), fields.get("n", ""), fields.get("S", ""),
               _strip(fields.get("o", ""), prefixes), _strip(fields.get("h", ""), prefixes))
        points[key] = points.get(key, 0) + count
    return points


def compare_with_sv_main(dataset: str, merged: Path) -> dict | None:
    """Per-type point overlap with the SV main top (informational only)."""
    if dataset not in SUBSYSTEM_PREFIXES or not SV_MAIN_DAT.is_file():
        return None
    here = read_portable_points(merged, SUBSYSTEM_PREFIXES[dataset])
    sv = read_portable_points(SV_MAIN_DAT, SUBSYSTEM_PREFIXES["sv_main"])
    result = {}
    for kind in COMPARE_TYPES:
        a = {k for k in here if k[1] == kind}
        b = {k for k in sv if k[1] == kind}
        common = a & b
        result[kind] = {
            "here": len(a), "sv_main": len(b), "matched": len(common),
            "hit_here_zero_in_sv": sorted("|".join(k) for k in common
                                          if here[k] > 0 and sv[k] == 0),
            "hit_in_sv_zero_here": len([k for k in common if sv[k] > 0 and here[k] == 0]),
        }
    return result


def render_md(dataset: str, summary: dict) -> str:
    totals = summary["product_rtl_totals"]
    lines = [
        f"# Python/Toffee RTL Code Coverage: `{dataset}`",
        "",
        f"- Raw files merged: **{summary['raw_files']}**"
        f" (expected {summary['expected_files']}, missing {len(summary['missing'])})",
        "- Scope: product RTL from `rtl/Coherence.files.f`; wrapper/Picker sources excluded.",
        "- Independent dataset: do not add these numbers to SV testbench datasets.",
        "",
        "| Metric | Hit / Total | % |",
        "| --- | ---: | ---: |",
    ]
    for kind in POINT_TYPES:
        hit, total = totals[kind]
        pct = f"{100.0 * hit / total:.2f}" if total else "N/A"
        lines.append(f"| {kind} | {fmt((hit, total))} | {pct} |")
    cmp = summary.get("compare_with_sv_main")
    if cmp is not None:
        lines += ["", "Comparison with the SV main top `reports/coherence/coverage.dat` "
                  "(informational; points matched by source position and hierarchy relative "
                  "to the CoherentCacheSubsystem instance; the SV main data may be from an "
                  "older run):", "",
                  "| Type | Points here / SV main / matched | Hit here, zero in SV | Hit in SV, zero here |",
                  "| --- | ---: | ---: | ---: |"]
        for kind, row in cmp.items():
            lines.append(f"| {kind} | {row['here']} / {row['sv_main']} / {row['matched']} | "
                         f"{len(row['hit_here_zero_in_sv'])} | {row['hit_in_sv_zero_here']} |")
    lines += ["", "| RTL Source | " + " | ".join(POINT_TYPES) + " |",
              "| --- |" + " ---: |" * len(POINT_TYPES)]
    for source in sorted(summary["per_source"]):
        row = summary["per_source"][source]
        lines.append(f"| `{source}` | " + " | ".join(fmt(tuple(row[k])) for k in POINT_TYPES) + " |")
    if summary["missing"]:
        lines += ["", "## Missing raw files (DUT never reached Finish)", ""]
        lines += [f"- {item}" for item in summary["missing"]]
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", required=True)
    parser.add_argument("--raw-dir", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--allow-missing", action="store_true",
                        help="do not fail when an expected raw file is absent")
    parser.add_argument("--no-html", action="store_true")
    args = parser.parse_args()

    present, missing = check_expected(args.raw_dir)
    if not present:
        print(f"No raw coverage files in {args.raw_dir}; was RTL_CODE_COV_DIR set?",
              file=sys.stderr)
        return 2
    out = args.out_dir
    out.mkdir(parents=True, exist_ok=True)
    merged = out / "merged.dat"
    all_info = out / "all_line.info"
    product_info = out / "product_line.info"

    run(["verilator_coverage", "--write", str(merged), *map(str, present)])
    run(["verilator_coverage", "--filter-type", "line", "--write-info", str(all_info), str(merged)])
    product_only_info(all_info, product_info)
    if not args.no_html:
        html = out / "html"
        shutil.rmtree(html, ignore_errors=True)
        run(["genhtml", "--quiet", str(product_info), "--output-directory", str(html)])

    line_info = read_line_info(product_info)
    points = read_points(merged)
    totals, per_source = metric_counts(line_info, points)
    expected_count = len(present) + len(missing)
    summary = {
        "dataset": args.dataset,
        "raw_files": len(present),
        "expected_files": expected_count,
        "missing": missing,
        "product_rtl_totals": totals,
        "per_source": per_source,
        "compare_with_sv_main": compare_with_sv_main(args.dataset, merged),
    }
    (out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    (out / "summary.md").write_text(render_md(args.dataset, summary), encoding="utf-8")
    print(render_md(args.dataset, summary).split("\n| RTL Source")[0])
    if missing and not args.allow_missing:
        print(f"FAIL: {len(missing)} expected raw coverage file(s) missing", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
