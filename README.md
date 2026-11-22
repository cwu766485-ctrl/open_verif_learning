# NutShell Cache Verification Project

[![NutShell Cache DV CI](https://github.com/cwu766485-ctrl/open_verif_learning/actions/workflows/nutshell-cache-dv.yml/badge.svg?branch=codex%2Fnutshell-cache-dv)](https://github.com/cwu766485-ctrl/open_verif_learning/actions/workflows/nutshell-cache-dv.yml)

这是一个双核、目录式 MESI Cache 子系统及其 Python/Toffee 验证项目。架构包括每核 32 KiB L1、共享 inclusive L2 与 Directory、AXI4 line-memory adapter、MMIO 路径和 APB 性能 CSR。v1.3 为每个 L1 配置两个 miss context；设计和验证边界见 [`workspace/nutshell_cache/README.md`](workspace/nutshell_cache/README.md)。

当前分支以可复现验证和风险收敛为重点。基线完整回归已在 v1.3 sign-off 分支的 WP0 执行；本轮最终数字与签核状态将在 [`workspace/nutshell_cache/docs/dv/v1.3_signoff.md`](workspace/nutshell_cache/docs/dv/v1.3_signoff.md) 更新。此项目不代表芯片级 PPA、STA、真实 SRAM macro 或物理签核结果。

## 项目导航

| 路径 | 内容 |
| --- | --- |
| [`workspace/nutshell_cache/rtl/`](workspace/nutshell_cache/rtl/) | Legacy L1 与 MESI Cache RTL |
| [`workspace/nutshell_cache/dv/`](workspace/nutshell_cache/dv/) | Python/Toffee agents、monitor、reference model、scoreboard、checker 与 coverage |
| [`workspace/nutshell_cache/tests/`](workspace/nutshell_cache/tests/) | pytest 功能、压力、litmus、MSHR 与集成验证入口 |
| [`workspace/nutshell_cache/formal/`](workspace/nutshell_cache/formal/) | SymbiYosys harness、properties 与 mutation 目标 |
| [`workspace/nutshell_cache/benchmarks/`](workspace/nutshell_cache/benchmarks/) | 固定 workload、Benchmark v3/v4 和独立 Miss-under-Miss A/B |
| [`workspace/nutshell_cache/docs/`](workspace/nutshell_cache/docs/) | 规格、架构、验证计划、Benchmark 与签核文档 |
| [`docs/`](docs/) | 万众一芯课程与开源验证学习笔记 |
| [`workspace/picker_fifo/`](workspace/picker_fifo/) | Picker FIFO 入门练习 |
| [`workspace/toffee_fifo/`](workspace/toffee_fifo/) | Toffee FIFO 入门练习 |

## 验证方式

Ubuntu/WSL 下先进入 Cache 工程并加载仓库工具环境：

```bash
cd workspace/nutshell_cache
source scripts/env.sh
make doctor
make COHERENCE_JOBS=2 coherence_verify
```

Full-system、stress、formal、coverage 和 benchmark 的独立入口及其限制见 [Cache 项目 README](workspace/nutshell_cache/README.md) 和 [DV 文档](workspace/nutshell_cache/docs/dv/)。工具环境不提交到仓库；生成文件由各自的 clean target 和 `.gitignore` 管理。

## 学习记录

本仓库最初用于记录万众一芯开放验证新手任务：先学习 Picker、Toffee 和 pytest，再把这些工具用于 FIFO 和 Cache 验证。下列材料保留课程背景和提交资料，不是 Cache v1.3 验证状态的来源。

- [`docs/`](docs/)：芯片验证基础、Picker、Toffee 及课程笔记。
- [`workspace/picker_fifo/`](workspace/picker_fifo/)：Picker 生成 Python DUT，测试复位、读写和波形。
- [`workspace/toffee_fifo/`](workspace/toffee_fifo/)：Toffee Bundle、Agent、参考模型和功能覆盖率。
- [`workspace/nutshell_src/`](workspace/nutshell_src/)：NutShell Chisel/Scala 源码副本及模块重构笔记。
- [`workspace/SUBMISSION.md`](workspace/SUBMISSION.md)：提交材料索引。
- [`workspace/SUBMISSION_POST.md`](workspace/SUBMISSION_POST.md)：Discussion #13 可复制提交文字。

课程来源：[万众一芯新手任务](https://open-verify.cc/beginner/task/)、[Picker](https://open-verify.cc/beginner/task/course/2-picker/)、[Toffee](https://open-verify.cc/beginner/task/toffee/) 和 [XS-MLVP](https://github.com/XS-MLVP)。本仓库为个人学习项目，不代表课程或开源组织的官方项目或背书。第三方材料的归属与许可见 [NOTICE.md](NOTICE.md)。
