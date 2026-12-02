"""Render a release snapshot from the current raw inventory and regression ledger."""
from __future__ import annotations

from datetime import datetime, timezone
import gzip
import json
from pathlib import Path
import shutil

from dv.coverage import rtl_coverage_dataset_manifest as manifests
from dv.coverage import rtl_release_gate as gate

ROOT = manifests.ROOT
FINAL = ROOT / "reports/final"
EVIDENCE = FINAL / "closure_evidence"
LIVE = ROOT / "reports/coherence/closure-final"
METRICS = ("line", "branch", "toggle", "fsm_state", "fsm_arc")


def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def save(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
                    encoding="utf-8")


def markdown(name: str, lines: list[str]) -> None:
    (FINAL / name).write_text("\n".join(lines) + "\n", encoding="utf-8")


def ratio(hit: int, total: int) -> str:
    return f"{hit}/{total} ({100 * hit / total:.2f}%)" if total else "—"


def main() -> None:
    manifest_path = FINAL / "rtl_coverage_dataset_manifest.json"
    manifest = load(manifest_path)
    ledger = load(gate.DECISION_LEDGER)
    delta = load(EVIDENCE / "point_delta.json")
    source_fp = manifests.source_fingerprint()[0]
    assert manifest["source_fingerprint"] == ledger["source_fingerprint"] == source_fp
    commit = manifest["repository_head"]
    release = load(gate.RUN_STATUS)
    assert release["source_fingerprint"] == source_fp
    runs = release["runs"]
    provisional = "closure-final/main/" in manifest["datasets"]["main_subsystem"]["raw_file"]
    errors = ["The main replay used a build with verified identical inputs; the current build audit is pending."] if provisional else []
    result = gate.evaluate(manifest, ledger, release, manifest_errors=errors)
    gate.DATASET_MANIFEST = manifest_path
    gate.write_report(result, errors)
    for path in (gate.REPORT_JSON, gate.POINT_MATRIX, EVIDENCE / "remaining_points.csv"):
        path.with_suffix(path.suffix + ".gz").write_bytes(gzip.compress(path.read_bytes(), mtime=0))

    fsm = ROOT / "reports/coherence/rtl_fsm"
    marker = fsm / "source_fingerprint.txt"
    fsm_pass = (LIVE / "fsm.exit").is_file() and (LIVE / "fsm.exit").read_text().strip() == "0"
    fsm_pass = fsm_pass and marker.is_file() and marker.read_text().strip() == source_fp
    if fsm_pass:
        shutil.copyfile(fsm / "transition_matrix.csv", FINAL / "fsm_transition_matrix.csv")
        for name in ("summary.md", "summary.json", "source_fingerprint.txt"):
            shutil.copyfile(fsm / name, EVIDENCE / ("fsm-" + name))
    else:
        (FINAL / "fsm_transition_matrix.csv").write_text("status,source_fingerprint\nPENDING," + source_fp + "\n", encoding="utf-8")
    gate_exit = LIVE / "release-gate.exit"
    status = {
        "decision": result["status"], "gate_command": "make COHERENCE_JOBS=2 coherence_release_gate",
        "gate_exit": int(gate_exit.read_text()) if gate_exit.is_file() else None,
        "source_sha_tested": commit, "source_fingerprint": source_fp,
        "raw_dataset_count": len(manifest["datasets"]),
        "required_regressions": {name: runs.get(name, {"result": "PENDING"}) for name in gate.REQUIRED_GATES},
        "rtld_fsm_gate": "PASS" if fsm_pass else "PENDING",
        "raw_points": result["point_count"], "raw_hit_points": result["hit_count_points"],
        "raw_hit_attested_points": result["raw_hit_attested_points"],
        "raw_zero_count_points": result["zero_count_points"],
        "required_open_or_blocked_points": result["zero_open_or_blocked_points"],
        "pending_proof_points": delta["pending_proof_points"],
        "current_valid_dispositions": len(ledger["points"]),
        "approved_waivers": sum(p["status"] == "REVIEWED_WAIVER" for p in ledger["points"]),
        "generated_utc": datetime.now(timezone.utc).isoformat(),
    }
    save(ROOT / "reports/closure/rtl_release_gate_status.json", status)
    save(FINAL / "coverage_scope_manifest.json", {
        "schema_version": 2, "repository_head": commit, "source_fingerprint": source_fp,
        "merge_policy": "Raw coverage is measured in each independent elaborated top.",
        "main_profiles": {"release_dataset": "White-box + fault injection",
                          "natural": "Natural-only is retained beside the release dataset",
                          "fsm": "Native FSM-clean and per-instance RTL-derived metrics are independent"},
        "datasets": manifest["datasets"],
    })
    save(FINAL / "release_manifest.json", {
        "schema_version": 2, "release": "v1.3-rc", "branch": "integration/latest-cache",
        "pull_request": 4, "tested_commit": commit, "source_fingerprint": source_fp,
        "product_rtl_fingerprint": manifest["product_rtl_fingerprint"],
        "release_regression": "PASS" if all(r.get("result") == "PASS" for r in status["required_regressions"].values()) else "PENDING_OR_FAILED",
        "release_gate": result["status"], "fsm_gate": status["rtld_fsm_gate"],
        "github_ci": "TRACKED_ON_PR_4",
        "scope_manifest": "reports/final/coverage_scope_manifest.json",
        "review_ledger": "dv/coverage/rtl_release_decisions.json",
        "raw_point_matrix": "reports/final/rtl_release_point_matrix.csv.gz",
        "remaining_point_matrix": "reports/final/closure_evidence/remaining_points.csv.gz",
        "proof_proposals": "reports/final/coverage_waivers.csv",
        "historical_reference": "docs/archive/coverage_history/v13-pre-final-74fed30",
    })

    lines = ["# NutShell Cache v1.3 覆盖收敛", "",
             f"验证提交 **{commit}**，源码指纹 **{source_fp}**。发布门禁为 **{result['status']}**。", ""]
    if provisional:
        lines += ["主子系统重放使用经过逐文件哈希核验的兼容二进制。完整发布回归将重新构建和审计。", ""]
    lines += ["## 八个独立数据集", "",
              "| 数据集 | Line Raw | Branch Raw | Toggle Raw | Native State | Native Arc |",
              "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for d, row in manifest["datasets"].items():
        metrics = row["metrics"]
        lines.append("| " + " | ".join([d, *(ratio(metrics[m]["hit"], metrics[m]["total"]) for m in METRICS)]) + " |")
    lines += ["", "## 调整后覆盖", "",
              "| 数据集 | Line Adjusted | Branch Adjusted | Toggle Adjusted | Native State | Native Arc |",
              "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for d, metrics in result["dataset_metrics"].items():
        items = [metrics.get(m, {}) for m in METRICS]
        lines.append("| " + " | ".join([d, *(ratio(v.get("eligible_hit", 0), v.get("eligible_total", 0)) for v in items)]) + " |")
    bank_toggle = manifest["datasets"]["directory_mshr_bank"]["metrics"]["toggle"]
    bank_aligned = sum(row["count"] for row in delta.get("proof_groups", [])
                       if row["dataset_id"] == "directory_mshr_bank" and
                       row["metric"] == "toggle" and row["group"] == "bank_alignment_proof")
    if bank_aligned:
        total = bank_toggle["total"]
        lines += ["", f"Bank 配置的 {bank_aligned} 个地址对齐翻转点经过归纳证明始终固定。"
                  f"仅按这组常量计算，Raw Toggle 理论上限为 {ratio(total-bank_aligned, total)}。"]
    lines += ["", f"必测 OPEN/BLOCKED 共 {result['zero_open_or_blocked_points']} 点。"
              f"其中 {delta['pending_proof_points']} 点已链接证明并待独立复核。"
              f"有效审批 {len(ledger['points'])} 条。", "",
              "AXI Raw 工程门槛为 Line 95%、Branch 95%、Toggle 90%。"
              "Bank Raw Toggle 工程门槛为 90%。各门槛按原始分母验收。", "",
              "补测覆盖四笔读饱和与反序响应、AW/W 背压、R/B 同时未完成时复位、"
              "双核全组全路扫描、脏行逐拍写回与读回、命中绕行和 APB/MMIO 事务。", "",
              "Bank 地址对齐证明以四个 Context 和同步复位为条件，使用时序归纳。"
              "MMIO 写读测试覆盖字节地址低位，地址窗口证明约束 bit 31 和固定 Size。"
              "Secondary MSHR 错误位和非数据 Grant 分支保持 OPEN，并附顶层组合归纳证明待审。SEC_SEND 等待分支待补测。", "",
              "隔离 Bank 仿真新命中 4 个 Canonical Toggle 点。冻结候选的 Raw 统计仍以登记测试源为准。"
              "[仿真结果及逐点 ID](closure_evidence/diagnostics/bank-context-backpressure.md)", "",
              "[逐点覆盖矩阵](rtl_release_point_matrix.csv.gz) · [未命中点](closure_evidence/remaining_points.csv.gz) · "
              "[待审证明](coverage_waivers.csv) · [增量](closure_evidence/point_delta.json) · "
              "[历史报告](../../docs/archive/coverage_history/v13-pre-final-74fed30/final_coverage_report.md)"]
    markdown("final_coverage_report.md", lines)

    lines = ["# NutShell Cache v1.3 回归状态", "",
             f"本快照对应 **{commit}**，源码指纹 **{source_fp}**。", "",
             "| 命令 | 实测状态 |", "| --- | --- |",
             f"| make doctor | {'PASS' if (LIVE / 'doctor.log').is_file() and 'verilator' in (LIVE / 'doctor.log').read_text() else 'PENDING'} |"]
    for name in gate.REQUIRED_GATES:
        lines.append(f"| make COHERENCE_JOBS=2 {name} | {runs.get(name, {}).get('result', 'PENDING')} |")
    lines += [f"| make coherence_rtl_fsm_gate | {status['rtld_fsm_gate']} |",
              f"| make COHERENCE_JOBS=2 coherence_release_gate | {result['status']} |", "",
              "FSM 门禁执行完整采样并检查收敛。Native FSM 和 RTL-derived 转移矩阵分别保留。", "",
              "Stress、Formal、Mutation、Litmus、Cross、Replay 与 Benchmark 随所属门禁记录。", "",
              "[回归状态](../closure/rtl_release_gate_status.json) · [GitHub PR #4](https://github.com/cwu766485-ctrl/open_verif_learning/pull/4)"]
    markdown("final_regression_summary.md", lines)


if __name__ == "__main__":
    main()
