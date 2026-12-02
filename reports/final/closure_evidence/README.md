# v1.3 覆盖复核证据

当前候选保留八个独立 elaborated top。Canonical ID 由发布门禁按 dataset、metric、RTL 源路径和工具点身份生成。

- [完整点矩阵](../rtl_release_point_matrix.csv.gz) 包含测得的 Raw 点及门禁认定状态。
- [零命中点矩阵](remaining_points.csv.gz) 提供逐项源码位置、Point ID、证明分组和 OPEN 状态。
- [待审明细](../coverage_waivers.csv) 提供严格匹配数据集的 evidence SHA256。有效批准由独立审核人写入 [决策清单](../../../dv/coverage/rtl_release_decisions.json)。
- [逐点增量汇总](point_delta.json) 对比参考提交 0101685 的[重新提取库存](reference-canonical-inventory.csv.gz)。[原始清单 SHA256](reference-inventory.sha256) 校验解压后的 CSV。
- [证明口径](proofs/README.md) 说明约束、参数和范围。
- [运行时故障记录](diagnostics/ci-runner-shutdown.log) 保存 GitHub runner 终止证据。

在仓库根目录执行以下命令复现证明，并检查 SAT 或归纳成功标记。

    source scripts/env.sh
    for recipe in reports/final/closure_evidence/proofs/*.ys
    do
        yosys -s "$recipe"
    done

候选最新状态见 [回归汇总](../final_regression_summary.md) 与 [PR #4](https://github.com/cwu766485-ctrl/open_verif_learning/pull/4)。

## 范围提案

保持八个数据集及其分母。AXI 集成接口无法直接触发的内部故障可在对应独立块实测。集成数据集的原点仍须绑定本配置证明或独立审批的例外。正式批准以前，原始和调整后统计均保留这些点。

在当前候选的 Raw 审计完成后，可按以下步骤根据已签入的参考库存重建证据。

    source scripts/env.sh
    export PYTHONPATH="$PWD"
    evidence=reports/final/closure_evidence
    python3 "$evidence/prepare_review.py" --baseline "$evidence/reference-canonical-inventory.csv.gz"
    python3 "$evidence/render_release.py"
