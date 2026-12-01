# NutShell MESI Cache Subsystem (v1.3 Release Candidate)

[![Cache CI](https://github.com/cwu766485-ctrl/open_verif_learning/actions/workflows/coherence.yml/badge.svg?branch=main)](https://github.com/cwu766485-ctrl/open_verif_learning/actions/workflows/coherence.yml)

这是一个面向开源数字 IC 验证的双核 MESI Cache 子系统项目（包含独立双 L1D、共享 inclusive L2 + Directory、AXI4 内存接口与 APB 性能 CSR）。当前处于 **v1.3 Release Candidate**。冻结主子系统数据集记录了 LCOV Line `1053/1053`、Native Line `289/289`、Branch `632/632` 和 Raw Toggle `27674/29838`。FSM-clean 数据集的 Verilator Native FSM 为 **`14/14` State、`12/12` Arc**。逐实例 RTL 状态转移的覆盖情况见独立报告。发布签核仍待完成。PPA、物理 SRAM 映射和芯片级时序不在交付范围内。

> **v1.3 签核证据入口**：[独立 RTL FSM 转移覆盖](docs/rtl_fsm_coverage.md) · [冻结版 Native FSM 矩阵](reports/final/fsm_transition_matrix.csv) · [最终覆盖率审计报告](reports/final/final_coverage_report.md) · [最终回归汇总](reports/final/final_regression_summary.md) · [Toggle Waiver 清单](reports/final/coverage_waivers.csv) · [覆盖率构建隔离清单](reports/final/coverage_scope_manifest.json) · [仓库清理清单](reports/final/cleanup_manifest.csv) · [发布清单](reports/final/release_manifest.json) · [SHA256SUMS](reports/final/SHA256SUMS) · [CHANGELOG](CHANGELOG.md)

FIFO Picker、Toffee 和 NutShell Chisel 学习材料保留在原有工作区目录。[学习材料索引](workspace/README.md)

## 架构

```mermaid
flowchart TB
  LSU0[LSU / Core 0] --> L10[32 KiB L1D 0, 4-way]
  LSU1[LSU / Core 1] --> L11[32 KiB L1D 1, 4-way]
  L10 <--> MESI[自定义 MESI 请求与 Snoop]
  L11 <--> MESI
  MESI <--> DIR[共享 Directory + 256 KiB L2, 8-way]
  DIR <--> AXI[AXI4 Line Memory Adapter]
  AXI <--> MEM[可写 AXI Memory Model]
  DIR --> CSR[APB Performance CSR]
```

- 两个私有 L1D：每核 32 KiB、4-way、64-byte line。
- 共享 inclusive L2 与 Directory：256 KiB、8-way；Directory 与 refill 分别有四个事务上下文/MSHR。
- AXI4 adapter 每个读写方向最多支持四笔活动事务，按 ID 路由响应；AXI 顶层已接入可读写 burst memory model。
- 每个 L1 支持 hit-under-miss 和一个 secondary read miss（每核最多两个 miss 在飞，限不同 L1 set）；每个核有独立的 L2 grant 读口，L2 fill、Snoop 和 dirty writeback 仍共享部分数据资源。因此，adapter 的四笔 outstanding 不代表 Cache 可同时处理四个 CPU miss。
- APB CSR 暴露 Cache hit/miss、Snoop、dirty writeback 和协议错误统计。项目没有自建 JTAG TAP。

## 验证结果

`cache_coherence` 上的开源验证流程覆盖独立模块、双核子系统、AXI 集成、Python/Toffee scoreboard、覆盖率和组件级 bounded formal。完整结果和边界见[最终验证报告](reports/final/nutshell_cache_verification_report.md)与[测试计划映射](docs/testplan_to_coverage_matrix.md)。

| 项目 | 当前证据 |
| --- | --- |
| Legacy 单 L1 回归 | 46 passed；26 skipped、3 deselected（按现有测试标记） |
| MESI RTL/SV 回归 | 38/38 功能 bins；合并 LCOV 3153/3441 行命中（91.6%，其中产品 RTL 1579/1823） |
| Python/Toffee | 26 passed；功能 bins 38/38、cross bins 12/12；checker fault injection 9/9 |
| 并发压力 | 标准与 dense-set 各 20 seeds × 200 操作；dense-set 修复前 14/20 seeds 失败，修复后 20/20 通过 |
| AXI | adapter Python 3/3；集成 benchmark 五个 seed 通过；R-only、B-only、R+B 三种集成响应反压通过 |
| Formal / RTL mutation | 7 个组件级 bounded formal 目标通过；两项真实 L1 RTL mutation 均被测试检测到 |
| Litmus（v1.2） | MP/SB/LB/2+2W/S/R/CoRR/CoWW/CoRW/CoWR × 阻塞/流水发射，各 300 次随机实例，0 违例；发现并修复 2 个 RTL bug（[案例 4、5](docs/bug_case_studies.md)） |
| SVA（v1.2） | `dv/sva/`：SWMR、inclusion、Directory 追踪/owner 四个全局不变量 + Directory/L1/AXI/APB 协议断言，bind 挂载；60 个 Python 回归在 Verilator `--assert` 下全部通过 |
| 系统级 Formal（v1.2） | 缩小几何的完整子系统 SWMR/inclusion/无错误有界证明；AXI4 master 合规 + 写数据端到端完整性（[formal/README.md](formal/README.md)） |
| 真实负载（v1.2） | 自写 RV64IM ISS 运行 4 个 C kernel，trace 双核回放，每个 load 与 ISS 比对（IPC 见下方性能表，[结果](reports/workloads/trace_replay.json)） |

Formal 结果是组件级、有界的证据，不是完整 Cache 子系统的无界证明。覆盖率缺口审阅列出 244 条未命中的产品 RTL 行和 44 条 testbench 行；stale Upgrade 与 Snoop ACK→L2 retry 已由独立 Python/Toffee 测试关闭，其他恢复路径仍列在 [v1.1 验证 backlog](docs/releases/v1.1_verification_backlog.md)，未把它们标记为已覆盖。

## 仿真性能样本

下表来自 Benchmark v4（`benchmarks/results/coherence_benchmark_v4.json`），使用双 LSU agent、10 ns 仿真时钟和可配置的 backing-memory model。v1.2 两轮 RTL 优化（第二轮：O3 直通发射、L2 fill 直通、L1 early restart，[报告](docs/rtl_optimization_round2.md)；第三轮：Put 移出关键路径、critical-word-first、owner→requester 重叠，[报告](docs/rtl_optimization_round3.md)；第四轮：owner 回写 critical-word-first、放宽同 L2 set 阻挡，[报告](docs/rtl_optimization_round4.md)；第五轮：每核独立 grant 读口、L1 secondary read miss，[报告](docs/rtl_optimization_round5.md)）后重新测量，括号内为优化前（[v1.0.1 结果](docs/coherence_benchmark_v4_results_2026-10-29.md)）。周期与 bytes/cycle 描述当前 RTL 和 workload，不是实际 CPU 应用性能、物理频率、DRAM 带宽或 PPA。

| 工作负载 | 测量结果 |
| --- | --- |
| Warm L1 read | L1 read hit 100%；平均延迟 2 cycles；吞吐 0.33 ops/cycle（0.25） |
| L1 miss、L2 hit | 64/256 KiB working set：平均延迟 **11** cycles（22） |
| 512 KiB working set | 平均延迟 **26** cycles（42）；**1.882** B/cycle（1.455） |
| Ownership ping-pong / false sharing | 平均延迟 **16.8 / 10.3** cycles（25.6 / 14.7） |
| 双核独立 cold miss 相对单核串行 | memory delay 2/20/50/100 cycles 时为 1.581×/1.723×/1.824×/1.890×（1.451×/1.594×/1.717×/1.812×） |
| False sharing A/B | 同 line 0.1027 ops/cycle；分离 line 0 snoops、0.6154 ops/cycle |
| 真实负载 IPC（每核） | matmul 0.592 / stream 0.356 / histogram 0.235 / ptrchase **0.105**（0.500 / 0.308 / 0.187 / 0.080） |
| 单核 32 个独立冷读 miss（MLP） | 流水发射 942 cycles，阻塞发射 1465 cycles，**1.56×**；去掉 secondary MSHR 的参考构建为 1470 cycles（`tests/coherence/test_mlp_ab.py`） |
| AXI 顶层五 seed 混合 workload（v3，优化前） | 0.03383 ops/cycle；模型内存流量 0.75415 B/cycle |

## 快速开始

在 Ubuntu/WSL 仓库目录运行。项目提供本地 Python、Picker、Verilator 与 SymbiYosys 工具环境：

```bash
source scripts/env.sh
make doctor

# 原单 L1 DCache 回归
make gen_dut && make test

# MESI 模块、Formal、Python/Toffee、AXI 与压力回归
make COHERENCE_JOBS=2 coherence_verify

# v1.2：SVA 版回归、litmus、真实负载 trace、系统级 formal
make coherence_python_sva
make coherence_python_litmus           # LITMUS_ITERS=300 默认
make coherence_workloads               # 需要 riscv64-unknown-elf-gcc
make coherence_formal_system           # 数十分钟

# 单独重跑长随机压力、Benchmark v3 或 Cache-only Benchmark v4
make COHERENCE_JOBS=2 coherence_stress coherence_dense_set_stress
make COHERENCE_JOBS=2 coherence_benchmark_v3
make coherence_benchmark_v4
```

不要在没有 `source scripts/env.sh` 的系统 Python 环境中直接运行 pytest；项目依赖由仓库环境固定。各目标定义见根目录 [`Makefile`](Makefile)、[DV 说明](dv/README.md)和[Formal 说明](formal/README.md)。

## 目录

- `rtl/`：MESI 子系统与 `rtl/legacy_l1/` 中的原单 L1 RTL。
- `dv/blocks/`：按 DUT 归属整理的 SystemVerilog Block / Subsystem 验证入口与 Testplan。
- `dv/`：Python agents、独立 reference model、scoreboard、monitor、coverage 与 fault injection。
- `tests/`：原单 L1 Python/Toffee 测试与历史测试入口；MESI SystemVerilog Block / Subsystem 验证位于 `dv/blocks/`。
- `formal/`：SymbiYosys harness、性质和 mutation 检查。
- `dv/sva/`：bind 挂载的 SVA checker（Verilator `--assert` 与 VCS 通用）。
- `workloads/`、`tools/rv64_iss.py`：裸机 RV64IM kernel 与记录访存 trace 的指令集模拟器。
- `benchmarks/`：固定 workload、baseline、JSON/CSV 性能结果。
- `docs/`、`reports/final/`：规格、验证计划、[真实 Bug 案例](docs/bug_case_studies.md)和可复现的签核材料。

## 设计与验证边界

- 这是 Cache 子系统原型，不包含完整 CPU、ISA fence/acquire-release 验证或 SoC。
- D01 message-passing 用例只验证测试驱动定义的 Store 完成顺序下的一致性可见性，不证明 RVWMO。
- 四个 Directory context/MSHR；L1 每核最多两个读 miss 在飞（store miss 仍是 blocking），端到端 CPU miss 并行度受 L1 和共享资源约束。
- 当前没有综合、Fmax、面积、功耗、真实 SRAM macro 映射或 STA 结果；Benchmark 不应解释为 PPA。

### 主要文档

- **[一页项目总结](docs/PROJECT_SUMMARY.md)** · [面试深挖题库](docs/interview_deep_dive.md) · [升级规划（深度/性能/28nm/UVM）](docs/upgrade_plan.md) · [Litmus 原理与结果](docs/litmus.md)

- [MESI 架构与接口](docs/cache.md)
- [RTL 模块拆分与信号归属](docs/rtl_architecture.md)
- [验证环境架构](dv/README.md)
- [Benchmark 方法与复现](docs/coherence_benchmark.md)
- [Benchmark v4 指标契约与工作负载](docs/coherence_benchmark_v4_plan.md)
- [Benchmark v4 结果](docs/coherence_benchmark_v4_results_2026-10-29.md)
- [Benchmark v3 结果](docs/coherence_benchmark_v3_results_2026-10-25.md)
- [Testplan-to-Coverage Matrix](docs/testplan_to_coverage_matrix.md)
- [Coverage Gap Review](docs/coherence_coverage_gap_review.md)
- [MESI Bug 案例](docs/bug_case_studies.md)
- [v1.0 冻结清单](docs/releases/v1.0.md)
- [v1.0.1 Release Manifest](docs/releases/v1.0.1.md)
- [归档文档索引](docs/archive/README.md)
- [最终技术与验证报告 PDF](reports/final/nutshell_cache_verification_report.pdf)
