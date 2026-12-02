# NutShell Cache v1.3 回归状态

本快照对应 **22c47823af8a6feca85067a9f8d0caeadf675b8e**，源码指纹 **9455197d1dacc8b60f181c3bac3f000c6a6d14a685e3c542678a4426ff7dca2b**。

| 命令 | 实测状态 |
| --- | --- |
| make doctor | PASS |
| make COHERENCE_JOBS=2 coherence_verify | PENDING |
| make COHERENCE_JOBS=2 coherence_full_system_verify | PENDING |
| make COHERENCE_JOBS=2 coherence_hit_under_miss | PENDING |
| make COHERENCE_JOBS=2 coherence_full_system_cross_closure | PENDING |
| make COHERENCE_JOBS=2 coherence_full_system_stress | PENDING |
| make COHERENCE_JOBS=2 coherence_coverage_audit | PENDING |
| make COHERENCE_JOBS=2 coherence_full_system_evidence_gate | PENDING |
| make COHERENCE_JOBS=2 coherence_full_system_replay_closure | PENDING |
| make coherence_rtl_fsm_gate | PASS |
| make COHERENCE_JOBS=2 coherence_release_gate | OPEN |

FSM 门禁执行完整采样并检查收敛。Native FSM 和 RTL-derived 转移矩阵分别保留。

Stress、Formal、Mutation、Litmus、Cross、Replay 与 Benchmark 随所属门禁记录。

[回归状态](../closure/rtl_release_gate_status.json) · [GitHub PR #4](https://github.com/cwu766485-ctrl/open_verif_learning/pull/4)
