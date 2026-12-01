# NutShell Cache v1.3 覆盖率收敛报告

> 生成日期：2026-11-23（Asia/Singapore）  
> 结论：**Coverage Audit PASS；Code Coverage Closure / Release Gate 仍为 OPEN。**  
> 本轮没有修改产品 RTL，没有运行 Formal，也没有执行完整 release regression。

## 1. 范围与基线

本轮按真实协议行为分组复核并重新运行覆盖率目标，重点检查 Directory MSHR Offer Lock、Grant Read Stall、Directory 事务完成/错误恢复、双 MSHR 请求关联及 Reset/反压行为。目标是补充真实观察并固定新基线，不以提高百分比为唯一目标。

- 基线提交：`12926eeed4484c82033c6b0a0d9da0431220b867`（detached HEAD）。
- RTL Source Manifest：21 个文件，与编译器 `__verFiles.dat` 中的产品 RTL 源文件 21/21 对齐。
- Product RTL fingerprint：`74e2655e765befe206cff85cb437f4ceb202fa872d9ee6163e1a864c65cc672f`。修改前后相同。
- 本次全源快照 fingerprint：`e534ccf31fcbe0f7db202620d93f7e1cf500f6e355a8c8ce7a186073dec21426`。它与提交态 fingerprint 不同：当前隔离工作树有既存的 DV、文档和报告修改；因此本报告标识的是**该精确工作快照**，不能把它说成干净提交 SHA 的 CI 证据。
- Verilator：`Verilator 5.053 devel rev v5.052-521-g6388139f7 (mod)`；Python：`3.12.3`。
- 工作树有未提交修改，且原用户目录和另一个 signoff worktree 均未清理或覆盖；本轮没有新建提交或推送。

覆盖报告、Raw Dataset 和回归日志绑定于提交基线、全源 fingerprint、Product RTL fingerprint、Dataset fingerprint 及文件 SHA。源码哈希和原始数据清单见本目录 `final_evidence/`。

## 2. 本轮执行与状态

实际执行命令：

```bash
source scripts/env.sh
make COHERENCE_JOBS=2 coherence_coverage_audit
```

**退出码：0。** 审计目标完成主 Subsystem 覆盖仿真（smoke、multi-snoop、5 个固定 seed）和 7 个独立 Block/Subsystem 覆盖构建及仿真；八类数据集分别保存，绝不跨不同 Elaborated Top 合并。完整 stdout/stderr 见 `final_evidence/coherence_coverage_audit_signoff.log`。

| Gate / 检查 | 状态 | 说明 |
|---|---|---|
| Coverage infrastructure audit | PASS | 产品 RTL Manifest 21/21 对齐；LCOV 分类与分母核对一致 |
| Main Subsystem coverage regression | PASS | smoke、multi-snoop、固定 seeds；含同核双 MSHR 和数据/响应 Checker |
| 7 个独立 block/top coverage runs | PASS | AXI subsystem、Directory Controller/MSHR、SharedLineEngine、MESI L1 Controller、L2 Array、Bus blocks |
| Python Functional/Cross closure | 未在本目标重跑 | 不计入 RTL Code Coverage，不从旧数字推断本轮结果 |
| Formal | **NOT RUN（按用户要求暂缓）** | 不能作为不可达证明或本轮 PASS |
| `coherence_verify` 完整总门禁 | NOT RUN | 本轮只执行 Coverage Audit 目标 |
| full-system / stress / mutation / release gate | NOT RUN | 因此不能宣布 Release Sign-off |

Verilator 输出了对“reset 分支多重赋值状态变量”的 FSM coverage extraction 限制告警。此类未提取点保留为工具限制/N/A 或 OPEN，不伪装成命中，也不据此推导不可达。

## 3. 重新建立的覆盖率基线

### 3.1 Main Subsystem：同一 Top 的 Before/After

Before 与 After 使用相同的 `CoherentCacheSubsystem_tb`、RTL Manifest、instrumentation 参数和 smoke/multi-snoop/五固定 seed 场景；验证源码/Checker 变化由不同 Dataset fingerprint 记录。产品 RTL fingerprint 与分母不变。

| 指标 | Before | After | 新增命中 | 丢失命中 | 分母变化 |
|---|---:|---:|---:|---:|---:|
| line | 893/1024 | 896/1024 | +3 | 0 | 无 |
| branch | 552/684 | 587/684 | +35 | 0 | 无 |
| toggle | 25866/33746 | 26131/33746 | +265 | 0 | 无 |
| fsm_state | 42/80 | 47/80 | +5 | 0 | 无 |
| fsm_arc | 17/70 | 18/70 | +1 | 0 | 无 |

合计 **309 个新增 Raw Point Hit、0 个 Lost Hit**；行/分支/FSM/Toggle 分母完全未变。309 是 Before/After 原始点集合逐 ID 比较结果，不表示这 309 个点都由单一测试触发，也不等价于已关闭的覆盖义务。

新增 Raw Point 分布：

| RTL 源 | 新增 Line | 新增 Branch | 新增 FSM State | 新增 FSM Arc | 新增 Toggle | 合计 |
|---|---:|---:|---:|---:|---:|---:|
| `rtl/cluster/DualL1MesiCluster.sv` | 3 | 19 | 0 | 0 | 123 | 145 |
| `rtl/directory/DirectoryMshrBank.sv` | 0 | 0 | 0 | 0 | 24 | 24 |
| `rtl/l1/MesiL1Array.sv` | 0 | 1 | 0 | 0 | 0 | 1 |
| `rtl/l1/MesiL1MissContext.sv` | 0 | 15 | 5 | 1 | 108 | 129 |
| `rtl/top/CoherentCacheSubsystem.sv` | 0 | 0 | 0 | 0 | 10 | 10 |

Main Subsystem After：

| 指标 | Raw 命中 / 总数 | 未命中 |
|---|---:|---:|
| Line | 896 / 1024（87.50%） | 128 |
| Branch | 587 / 684（85.82%） | 97 |
| Toggle | 26131 / 33746（77.44%） | 7615 |
| FSM State | 47 / 80（58.75%） | 33 |
| FSM Arc | 18 / 70（25.71%） | 52 |

当前 Main dataset fingerprint：`1c388037f078b8c771b4b95b48485d60dad53435b6cac11dc1eda012743a5044`；原始 `.dat` SHA-256：`0fe6c7faebdd3967768de2457b910b7c189c8de226abbea38a2fb86a7c44227a`；原始 `.info` SHA-256：`4797d70a77b85d9c6c9df324598fae6923111636f92c8b2f590b53b7ee2a078d`。Before Main dataset fingerprint：`2a6ff2c07d522f53d0c810ebe7c66cfcb659f77443e23f97fb7a2404a0b3ac83`；Before `.dat` SHA-256：`d042e3fe9ba11f6efa454b3292d79fa676193b1b366014c78a8ee67fc101495d`。精确 Point ID 对比见 `main_before_after_points.csv` 和 `new_raw_hit_points_final.csv`。

### 3.2 互相独立的 Top / Block 数据集

以下是各自 Raw 结果，不能将分子或分母相加。FSM 0/0 表示该 Dataset 未生成 FSM points，不是 FSM 100%。

| Dataset / Elaborated Top | Line | Branch | Toggle | FSM State | FSM Arc |
|---|---:|---:|---:|---:|---:|
| `axi_subsystem` / `CoherentCacheAxiSubsystem_tb` | 930/1100 | 588/760 | 18350/38604 | 42/80 | 6/70 |
| `bus_blocks` / `CacheBusBlocks_tb` | 67/68 | 70/76 | 1100/2450 | N/A (0 points) | N/A (0 points) |
| `directory_controller` / `DirectoryController_tb` | 178/182 | 37/42 | 260/612 | 10/10 | 3/9 |
| `directory_mshr_bank` / `DirectoryMshrBank_tb` | 167/286 | 100/128 | 1249/2904 | 31/40 | 11/36 |
| `main_subsystem` / `CoherentCacheSubsystem_tb` | 896/1024 | 587/684 | 26131/33746 | 47/80 | 18/70 |
| `mesi_l1_controller` / `MesiL1Controller_tb` | 127/135 | 46/50 | 1257/3204 | 13/13 | 5/11 |
| `shared_l2_directory_array` / `SharedL2DirectoryArray_tb` | 75/79 | 65/74 | 197/1778 | N/A (0 points) | N/A (0 points) |
| `shared_line_engine` / `SharedLineEngine_tb` | 101/104 | 44/52 | 304/648 | N/A (0 points) | N/A (0 points) |

各 Top 的 Dataset fingerprint、filelist、编译选项、测试列表、Raw 文件 SHA、Info 文件 SHA 见 `final_evidence/rtl_coverage_dataset_manifest.json` 和 `final_evidence/coverage_raw_runs.md`。Block Top 的命中只证明其 Block Dataset 的行为，不转移到 Main Subsystem 数据集。

### 3.3 LCOV 分类核对

| 类别 | 命中 | 总数 | 未命中 | 核对 |
|---|---:|---:|---:|---|
| Product RTL | 896 | 1024 | 128 | 896 + 128 = 1024 |
| Testbench | 863 | 875 | 12 | 863 + 12 = 875 |
| Generated/Other | 0 | 0 | 0 | 0 + 0 = 0 |
| 全部 LCOV 记录 | 1759 | 1899 | 140 | 1759 + 140 = 1899 |

## 4. 协议路径与 checker 证据

本轮 Raw audit 使用的测试日志证明了以下场景确实执行且 Checker/断言通过。其功能检查与 Raw Code Coverage 分开记录：

| 场景 | 观测证据 | 判定/边界 |
|---|---|---|
| 同核双 Miss / Hit-under-Miss | `PASS: raw RTL Hit-under-Miss...`；双 MSHR 独立地址、Directory 握手、响应停顿下顺序响应和数据快照检查 | Main Subsystem 定向场景通过；不意味着所有 miss 组合已覆盖 |
| Directory MSHR Offer Lock | refill-start 反压 5 周期后地址/ID/context/source 稳定且只完成一次；Context 1/2/3 write/grant offer 经 Context 0 竞争后完成 | Block Dataset 定向检查通过；Main Top 仍按自己的 Raw 数据统计 |
| 多 Context 和 Snoop 并发 | 四 Directory Context/out-of-order fill；Snoop 阻塞的 Context 不阻塞其余三个 MSHR；四个活跃 Context reset cancellation | Block Dataset 通过；不证明所有 L1/Directory/MSHR 同时满载系统场景 |
| SharedLineEngine Grant Read | Grant Read 反压下状态保持、8 个接受 beat 后退休；L2 hit grant stream 等待 final beat | Block Checker 通过，见 `shared_line_engine_run.log` |
| Directory 状态/恢复 | 两 requester 的 shared/unique/last-sharer/stale-Put permission matrix；unique Upgrade/non-owner Put 检查；9 项接口 fault fail-stop/reset 恢复 | Block Checker 通过 |
| DIR_I + Upgrade | 明确作为非法组合：`protocol_error=1`、fail-stop，禁止 Grant/refill；不是合法 refill 路径 | 原先过期描述已按 RTL 现状纠正；不把错误保护分支计入合法功能覆盖 |
| Dirty victim / Owner Snoop | Main Top 现有场景检查 PutM、L2 live victim invalidation、owner data writeback、恢复读取；Block Engine 也检查 dirty owner 数据收集与写回 | 对所列场景通过；双 MSHR 同时活跃、同 Set 替换与 Owner Snoop 的所有排列仍需独立收敛 |
| 协议异常 | SharedLineEngine 测错 ID、beat、early last、内存响应错误、无事务写响应及非法 opcode；Directory Controller fault cases | Block fault-injection Checker 通过；这些是错误路径证据，不算正常功能命中 |
| Reset / Backpressure | Subsystem reset cancel active refill、CPU/MMIO response stall、owner snoop stream、dirty writeback beat；DMB 四 Context reset | 列出的既有定向检查通过；并非所有通道与所有活动阶段的 Cartesian product |

## 5. 未命中点审查与收敛状态

当前 `reports/final/coverage_closure_matrix.csv` 含 **999 条 Dataset-scoped zero-count 记录**：**999 OPEN，0 Waiver**。其中 Main Subsystem 的行/分支/FSM State/FSM Arc 未命中共 **310 条**（128 + 97 + 33 + 52）。Toggle 另有 **7615 个零翻转 point**，不混在上述 999 行计数中。其他 Top 的零点保留在各自 Dataset 范围内。

| 主题 | 本轮结论 | 状态 |
|---|---|---|
| 合法可达 Line/Branch | 已有针对 MSHR、Grant Read、Directory 和同核双 Miss 的定向证据；仍有 128 行/97 分支 Raw miss，必须逐点对照条件及 Checker | OPEN |
| FSM States/Arcs | Main Top 47/80 State、18/70 Arc；未命中 33/52。需按 RTL Guard 区分正常完成、Reset、协议错误及工具未提取 | OPEN |
| 协议错误/防御逻辑 | 有 Block Fault-Injection 证据，但未覆盖的点仍需逐个映射，未批准任何 waiver | OPEN |
| Toggle | 7615 个未翻转点尚未按信号/位/实例全部人工审核 | OPEN |
| Formal/可达性 | 本轮没有 Formal 结果；不能据此将零命中点判为不可达 | OPEN / NOT RUN |
| Release Gate | 必需 zero-count obligations 未全部处置，完整 regression/CI 也未执行 | **OPEN** |

审计未自动 Waive，也没有删除 RTL、削弱 Checker、改变 Functional Bin ID 或降低 coverage denominator。无法用 Python Functional Coverage 替代 Verilator Raw Code Coverage。

## 6. 下一轮最小闭环次序

1. **人工分组审阅 Main Top 的 310 条非-toggle miss**：先识别能从合法输入到达的 Directory/MESI/MSHR 完成、Retry、Snoop/Replacement 竞争和 Reset 路径；每条保留稳定 Point ID、RTL 行号、guard、precondition、Checker 和 disposition。
2. **优先补可达路径**：针对尚未命中的具体 guard 扩展 directed sequence；运行同一 `CoherentCacheSubsystem_tb` 仪表化 Top，并用独立 Checker 先验正确性。Block Dataset 已命中不能替代 Main Top Raw Hit。
3. **错误/防御路径**：通过 Block 端口注入错误 ID/Beat/Last/Opcode/异常响应，核验 fail-stop 和无错误 Grant/Metadata commit；如不能到达，保持 OPEN，待获得可信证明后再申请审核处置。
4. **FSM**：从 RTL 枚举当前态、条件、下态，逐个把遗漏 ID 归为正常终止、Reset/Error 终止或 N/A/tool-extraction；不能仅通过增加随机 seed 处理。
5. **Toggle**：从未翻转 point ID 出发按模块/信号/位确定激励或结构原因，不批量 waive。
6. 变更后在同一个已提交 Source SHA 上重跑审计、相关回归与 Evidence Gate；Formal 当前可暂缓，但在无 Formal/可达性证据的情况下相关 obligations 不得宣称闭合。

## 7. 复现与证据包

在 `workspace/nutshell_cache/` 中复现：

```bash
source scripts/env.sh
make COHERENCE_JOBS=2 coherence_coverage_audit
```

本轮命令退出码 0；运行快照标识和日志哈希见 `final_evidence/README.md`。本报告与证据目录是新建交付文件，不覆盖旧报告。**这不是完整 v1.3 Release Sign-off；无 Formal、全量回归或 CI 证据，最终结论保持 OPEN。**
