# NutShell MESI Cache Subsystem — v1.3

[![Cache CI](https://github.com/cwu766485-ctrl/open_verif_learning/actions/workflows/nutshell-cache-dv.yml/badge.svg?branch=cache_coherence)](https://github.com/cwu766485-ctrl/open_verif_learning/actions/workflows/nutshell-cache-dv.yml)

这是一个双核目录式 MESI Cache 子系统及 Python/Toffee 验证工程。系统包含每核 32 KiB L1、共享 inclusive L2/Directory、AXI4 line-memory adapter、MMIO bypass 和 APB 性能 CSR。当前基线为 v1.3 两个 miss context/L1；本轮收敛冻结产品 RTL，只补充验证、证据和文档。

## 架构与并发边界

```mermaid
flowchart TB
  LSU0[LSU / Core 0] --> L10[L1D 0 · 2 miss contexts]
  LSU1[LSU / Core 1] --> L11[L1D 1 · 2 miss contexts]
  L10 <--> MESI[Shared per-L1 MESI controller / Snoop path]
  L11 <--> MESI
  MESI <--> DIR[Shared Directory · 4 contexts]
  DIR <--> L2[Inclusive Shared L2 · refill MSHRs]
  L2 <--> AXI[AXI4 line-memory adapter]
  AXI <--> MEM[AXI memory model]
  DIR --> CSR[APB performance CSR]
```

- 每个 L1 可跟踪两个不同 Cache Line 的未完成 miss；系统最多有四个已分配 L1 miss context。现有 CPU 端口没有请求 ID，内部 transaction tag 用于 grant/refill 路由，miss 响应按每核接受顺序退休。
- 已有定向读流量曾观察到每核两个 context 同时活动，以及四个 L1 context、Directory context、refill MSHR 和 AXI R outstanding；这些峰值来自特定测试和资源层，不能推导为任意冲突下都能持续四路推进。
- 同一 Line 的重复 miss 会反压；同 Set/victim 竞争、Replacement PutM 与 owner-data Snoop 的某些重叠受序列化约束。共享 line engine、L1 array 单端口仲裁和下游 backpressure 仍可能限制进展。详细规则及开放项见 [v1.3 miss-under-miss contract](docs/l1_miss_under_miss_v1_3_phase2_contract.md)。
- 单一 MESI 控制器/Snoop 路径与两个 miss 记录共同工作；双 MSHR 不等于复制两个独立 MESI FSM，也不等于无冲突的四路执行。
- 64-bit AXI4 adapter 使用 8-beat、64-byte line 事务，并按 ID 路由读写响应；AXI transaction 数、Directory context、refill MSHR 和 L1 context 是不同资源指标。
- APB CSR 提供性能计数器；项目没有自建 JTAG TAP。未完成的 PPA、物理 SRAM macro、STA 和 SoC/CPU 集成不在本验证签核范围内。

## 当前验证状态

本轮签核数字将在 `docs/dv/v1.3_signoff.md` 中以同一源码 SHA 的最终实跑结果回填。WP0 基线命令已在隔离分支 `codex/v1.3-signoff` 的 `e29f8582` 执行；此处先保留占位，避免将历史报告、脏工作区快照或不同源码版本的结果混写。

| 验证项 | WP8 同 SHA 最终结果 |
| --- | --- |
| Legacy / MESI 完整回归 | 待 WP8 回填 |
| Full-system Functional / Cross Checked Coverage | 待 WP8 回填 |
| 同核 miss-under-miss 与双核四 miss | 待 WP8 回填 |
| Stress / Reset / Backpressure | 待 WP8 回填 |
| Formal / Mutation / Fault Injection | 待 WP8 回填 |
| RTL Raw Coverage 与逐点处置 | 待 WP8 回填 |
| GitHub Actions | 待 PR CI 回填 |

验收结果、运行命令、工具版本、OPEN 项和限制统一记录于 [v1.3 sign-off 报告](docs/dv/v1.3_signoff.md)。Full-system pytest/functional coverage 不能抵充 Verilator RTL Raw Code Coverage；不同 elaborated top 的分母也不合并。

## 快速开始

在 Ubuntu/WSL 工程目录运行：

```bash
source scripts/env.sh
make doctor

# Legacy L1 基线
make gen_dut && make test

# MESI 子模块、系统集成、AXI、Formal 与常规回归
make COHERENCE_JOBS=2 coherence_verify

# 按需运行独立目标
make coherence_full_system_verify
make coherence_full_system_stress
make coherence_nonblocking_l1_mshr
make coherence_hit_under_miss
make coherence_coverage_audit
```

Benchmark v4 的 Cache-only workload 和 Miss-under-Miss A/B 是不同测量；复现方式、数据边界与结果路径见 [Benchmark 文档](docs/coherence_benchmark.md) 与 `benchmarks/`。仿真周期和 bytes/cycle 不等同于真实 CPU 应用性能、DRAM 带宽或 PPA。

## 目录

- `rtl/`：MESI 子系统、AXI/APB、Memory model 接口及 `rtl/legacy_l1/` 中的原单 L1 RTL。
- `dv/`：Python/Toffee Agent、monitor、独立 reference model、scoreboard、checker、coverage 与故障注入。
- `dv/blocks/`：按 DUT Block 组织的 SystemVerilog block/subsystem testbench、filelist 与 testplan。
- `tests/`：pytest 测试入口；包含 Legacy L1 与 MESI/full-system 验证。
- `formal/`：SymbiYosys harness、性质与 mutation 回归。
- `benchmarks/`：固定 workload、版本化 JSON/CSV 和性能分析脚本。
- `docs/`、`reports/`：SPEC、架构、测试映射、审计与签核证据。

## 关键文档

- [Cache SPEC](docs/cache.md)
- [RTL ownership / module architecture](docs/rtl_architecture.md)
- [Verification environment](dv/README.md)
- [Miss-under-Miss rules](docs/l1_miss_under_miss_v1_3_phase2_contract.md)
- [v1.3 validation history](docs/dv/v1.3_nonblocking_l1_validation.md)
- [Benchmark v4 plan/results](docs/coherence_benchmark_v4_plan.md)
- [Testplan-to-Coverage Matrix](docs/testplan_to_coverage_matrix.md)
- [v1.3 sign-off](docs/dv/v1.3_signoff.md) (本轮交付)
