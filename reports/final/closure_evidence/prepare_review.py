"""Build a candidate-bound inventory and pending-review package from eight raw runs."""
from __future__ import annotations

import argparse
import csv
import gzip
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import re

from dv.coverage import coverage_raw_runs as raw
from dv.coverage import rtl_coverage_dataset_manifest as manifests
from dv.coverage import rtl_release_gate as gate

ROOT = manifests.ROOT
FINAL = ROOT / "reports/final"
EVIDENCE = FINAL / "closure_evidence"
PROOFS = EVIDENCE / "proofs"
AXI_ADDR = {"axi_araddr", "axi_awaddr"}
AXI_FIXED = {"axi_arlen", "axi_awlen", "axi_arsize", "axi_awsize", "axi_arburst",
             "axi_awburst", "axi_arlock", "axi_awlock", "axi_arcache", "axi_awcache",
             "axi_arprot", "axi_awprot", "axi_wstrb"}
BANK_ALIGNED = {"line_addr_q", "write_addr_ctx", "snoop_addr_ctx", "xfer_addr_ctx",
                "grant_addr_ctx", "dir_write_line_addr", "snoop_req_line_addr",
                "line_xfer_addr", "grant_line_addr"}
DIRECTORY_ALIGNED = {"line_addr_q", "dir_write_line_addr", "snoop_req_line_addr",
                     "line_xfer_addr", "grant_line_addr"}

SYSTEM_ALIGNED = {
    "cluster_dir_req_addr",
    "dir_write_addr",
    "gnt_addr_q",
    "gnt_rd_addr",
    "l1_victim_addr",
    "l2_dir_write_addr",
    "l2_line_wr_addr",
    "mem_mshr_addr_q",
    "mem_rd_req_addr",
    "mem_wr_req_addr",
    "metadata_commit_line_addr",
    "monitor_dir_commit_addr",
    "monitor_dir_grant_accept_addr",
    "monitor_dir_lookup_conflict_active_addr",
    "monitor_dir_lookup_conflict_incoming_addr",
    "monitor_dir_req_accept_addr",
    "monitor_dir_req_live_addr",
    "monitor_dir_transfer_grant_conflict_grant_addr",
    "monitor_dir_transfer_grant_conflict_lookup_addr",
    "monitor_engine_addr",
    "monitor_l2_line_wr_addr",
    "monitor_l2_lookup_addr",
    "monitor_snoop_accept_addr",
    "monitor_victim_addr",
    "monitor_victim_snoop_accept_addr",
    "owner_stream_line_q",
    "put_xfer_addr_core",
    "snoop_addr_core",
    "victim_addr_q",
    "engine_addr_q",
    "l2_alloc_victim_addr",
}


def evidence_digest(path: Path) -> str:
    return sha256(path.read_bytes()).hexdigest()


def proof_group(point: dict) -> str:
    dataset, kind = point["dataset_id"], point["metric"]
    file = Path(point["source"]).name
    line = point["source_line"]
    identity = point["identity"]
    integrated = dataset in {"main_subsystem", "axi_subsystem"}
    if kind == "toggle":
        signal = identity.split("|")[2].split(":")[0]
        name = signal.split("[")[0]
        indices = re.findall(r"\[(\d+)\]", signal)
        bit = int(indices[-1]) if indices else None
        if file in {"LineMemoryAxi4Adapter.sv", "CoherentCacheAxiSubsystem.sv"}:
            if name in AXI_FIXED or (name in AXI_ADDR and bit is not None and bit < 6):
                return "axi_constants"
        if integrated and file == "DualL1MesiCluster.sv":
            if re.fullmatch(r"cores\[[01]\]\.sec_protocol_error_q", signal):
                return "secondary_data_grant"
        if dataset == "axi_subsystem" and file == "LineMemoryAxi4Adapter.sv":
            if name in {"wr_valid_q", "wr_id_q", "wr_addr_q"} and indices and int(indices[0]) > 0:
                return "inactive_write_slots"
        if file in {"CpuMmioRouter.sv", "CoherentCacheSubsystem.sv", "CoherentCacheAxiSubsystem.sv"}:
            if (name == "mmio_req_addr" and bit == 31) or name == "mmio_req_size":
                return "mmio_window"
        if (dataset == "directory_mshr_bank" or integrated) and bit is not None and bit < 6:
            if (file == "DirectoryMshrBank.sv" and name in BANK_ALIGNED or
                    file == "DirectoryController.sv" and name in DIRECTORY_ALIGNED):
                return "bank_alignment_proof"
        if integrated and bit is not None and bit < 6:
            if file == "CoherentCacheSubsystem.sv" and name in SYSTEM_ALIGNED:
                return "system_line_alignment"
            if file == "DualL1MesiCluster.sv" and (
                name in {"metadata_commit_line_addr", "replace_line_addr", "dir_req_line_addr"} or
                re.fullmatch(r"cores\[[01]\]\.(replace_line_addr_int|replace_line_addr_q)", signal.rsplit("[", 1)[0])
            ):
                return "system_line_alignment"
        if file == "DirectoryController.sv" and name == "snoop_resume_q":
            if bit in {1, 3} or (bit == 0 and identity.split("|")[2].endswith(":1->0")):
                return "directory_resume_bits"
        if bit == 1 and (
            (file == "DirectoryController.sv" and name in {"line_xfer_kind", "line_xfer_kind_q"}) or
            (file == "DirectoryMshrBank.sv" and name in {"xfer_kind_ctx", "line_xfer_kind"})
        ):
            return "transfer_enum"
        if bit in {2, 3} and file == "MesiL1Controller.sv":
            if name in {"txn_counter_q", "cpu_txn_q", "dir_req_txn_id", "cpu_resp_txn_id",
                        "refill_txn_id", "grant_commit_txn_id"}:
                return "primary_id_width"
        if bit in {2, 3} and file == "DualL1MesiCluster.sv":
            if re.fullmatch(r"cores\[[01]\]\.ctrl_resp_txn_id\[[23]\]", signal):
                return "primary_id_width"
        if integrated and file in {"SharedLineEngine.sv", "CoherentCacheSubsystem.sv"}:
            if name in {"grant_addr_q", "grant_dst_q", "grant_txn_q"}:
                return "engine_grant_tieoff"
    elif kind == "line":
        if file == "DualL1MesiCluster.sv" and line in {662, 663, 672, 673, 674, 675, 676, 677, 681, 792}:
            return "l1_cluster_state_encoding"
        if file == "CpuMmioRouter.sv" and 162 <= line <= 164:
            return "mmio_state_encoding"
        if file == "DirectoryController.sv" and 558 <= line <= 561:
            return "directory_snoop_target_proof"
        if file == "MesiL1Controller.sv" and line in {357, 358, 359, 467, 468, 469}:
            return "l1_snoop_data_metadata_proof"
        if file == "SharedLineEngine.sv" and 366 <= line <= 368:
            return "shared_line_legal_state_proof"
        if dataset == "shared_l2_directory_array" and file == "SharedL2DirectoryArray.sv" and line in {337, 338}:
            return "l2_write_ready_proof"
        if integrated and file == "SharedLineEngine.sv" and (197 <= line <= 208 or 348 <= line <= 361):
            return "engine_grant_tieoff"
    elif kind == "branch":
        branch = identity.split("|")[2]
        if integrated and file == "DualL1MesiCluster.sv" and line == 774 and branch == "else":
            return "secondary_data_grant"
        if file == "DirectoryController.sv" and line == 535 and branch == "cond_then":
            return "directory_snoop_target_proof"
        if file == "MesiL1Controller.sv" and line == 446 and branch == "else":
            return "l1_snoop_data_metadata_proof"
        if file == "LineMemoryAxi4Adapter.sv" and line == 368 and branch == "else":
            return "axi_write_buffer_limit_proof"
        if dataset == "shared_l2_directory_array" and file == "SharedL2DirectoryArray.sv" and line == 333 and branch == "cond_else":
            return "l2_write_ready_proof"
        if integrated and file == "SharedLineEngine.sv" and (line == 195 and branch == "if" or 200 <= line <= 208 or 349 <= line <= 361):
            return "engine_grant_tieoff"
    return ""


def table(path: Path, fields: list[str], rows: list[dict]) -> None:
    with path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=fields, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def save_json(path: Path, payload: dict) -> None:
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
                    encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--main-replay", type=Path, help="provisional replay from verified identical main build inputs")
    parser.add_argument("--baseline", type=Path, required=True, help="refreshed 0101685 canonical inventory")
    args = parser.parse_args()
    if args.main_replay:
        label = "Full coherent subsystem regression"
        _, _, note = raw.DATASETS[label]
        raw.DATASETS[label] = (args.main_replay.resolve() / "coverage.dat", args.main_replay.resolve() / "coverage.info", note)
    manifest = manifests.build_manifest()
    assert len(manifest["datasets"]) == 8
    points = gate.current_point_inventory(manifest)
    old = json.loads(gate.DECISION_LEDGER.read_text(encoding="utf-8"))
    ledger = {"schema_version": 1, "policy": old["policy"],
              "source_fingerprint": manifest["source_fingerprint"], "points": [],
              "stale_decisions": old.get("stale_decisions", []),
              "pending_review_file": "reports/final/coverage_waivers.csv"}
    point_by_id = {p["point_id"]: p for p in points}
    for row in old["points"]:
        p = point_by_id.get(row["point_id"])
        if p and p["count"] == 0 and row.get("status") in {"PROVEN_UNREACHABLE", "REVIEWED_WAIVER"} and not gate.validate_point_decision(p, row, ROOT, manifest["source_fingerprint"]):
            ledger["points"].append(row)
        else:
            ledger["stale_decisions"].append(row)

    open_baseline = gzip.open if args.baseline.suffix == ".gz" else open
    with open_baseline(args.baseline, "rt", encoding="utf-8") as stream:
        baseline = {p["point_id"]: int(p["count"]) for p in csv.DictReader(stream)}
    assert baseline.keys() == point_by_id.keys(), "production coverage point denominator changed"
    delta = Counter()
    approved = {p["point_id"]: p for p in ledger["points"]}
    proof_hashes = {}
    source_lines = {}
    zero_rows = []
    proposed = []
    for point in points:
        pid = point["point_id"]
        if point["count"]:
            if not baseline[pid]:
                delta[(point["dataset_id"], point["metric"], "new")] += 1
            continue
        if baseline[pid]:
            delta[(point["dataset_id"], point["metric"], "lost")] += 1
        group = proof_group(point)
        evidence = PROOFS / (group + ".log")
        ref = ""
        digest = ""
        if group:
            if group not in proof_hashes:
                result = evidence.read_text(encoding="utf-8")
                if "SUCCESS!" not in result or "ERROR:" in result:
                    raise ValueError(f"proof result has no successful SAT/induction check: {evidence}")
                proof_hashes[group] = evidence_digest(evidence)
            ref = evidence.relative_to(ROOT).as_posix()
            digest = proof_hashes[group]
        source = point["source"]
        if source not in source_lines:
            source_lines[source] = (ROOT / source).read_text(encoding="utf-8").splitlines()
        line = point["source_line"]
        guard = source_lines[source][line - 1].strip() if isinstance(line, int) and 0 < line <= len(source_lines[source]) else ""
        review = approved.get(pid, {})
        row = {**point, "status": review.get("status", "OPEN"), "proof_group": group,
               "evidence_path": review.get("evidence_path", ref),
               "evidence_sha256": review.get("evidence_sha256", digest),
               "reviewed_by": review.get("reviewed_by", ""),
               "approved_by": review.get("approved_by", ""),
               "rtl_source_line": guard}
        zero_rows.append(row)
        if group or review:
            proposed.append(row)
    fields = list(zero_rows[0])
    table(EVIDENCE / "remaining_points.csv", fields, zero_rows)
    table(FINAL / "coverage_waivers.csv", fields, proposed)

    save_json(FINAL / "rtl_coverage_dataset_manifest.json", manifest)
    save_json(gate.DECISION_LEDGER, ledger)
    proof_counts = Counter((row["dataset_id"], row["metric"], row["proof_group"])
                           for row in proposed if row["status"] == "OPEN")
    save_json(EVIDENCE / "point_delta.json", {
        "sampled_commit": manifest["repository_head"],
        "source_fingerprint": manifest["source_fingerprint"],
        "same_point_denominators": True,
        "deltas": [dict(dataset_id=d, metric=m, change=c, count=n)
                   for (d, m, c), n in sorted(delta.items())],
        "pending_proof_points": sum(proof_counts.values()),
        "proof_groups": [dict(dataset_id=d, metric=m, group=g, count=n)
                         for (d, m, g), n in sorted(proof_counts.items())],
        "open_zero_points": sum(row["status"] == "OPEN" for row in zero_rows),
    })
    for dataset_id, dataset in manifest["datasets"].items():
        for key, suffix in (("raw_file", "dat"), ("line_info_file", "info")):
            data = (ROOT / dataset[key]).read_bytes()
            (FINAL / "rtl_coverage_raw" / f"{dataset_id}.{suffix}.gz").write_bytes(gzip.compress(data, mtime=0))
    print(f"{len(points)} canonical points, {len(zero_rows)} raw zeros, {len(proposed)} linked proofs/releases")


if __name__ == "__main__":
    main()
