# Workspace 索引

这里是本次学习任务的可复现材料，不包含本机工具链和编译产物。

| 目录 | 用途 | 入口命令 |
| --- | --- | --- |
| `picker_fifo/` | Picker：同步 FIFO 的 Python DUT、复位/读写/波形测试 | `make -C picker_fifo test` |
| `toffee_fifo/` | Toffee：Bundle、Agent、参考模型和功能覆盖率 | `make -C toffee_fifo report` |
| [NutShell Cache](../README.md) | 双核 MESI Cache RTL、DV 和覆盖率 | 在仓库根目录运行 `make coherence_verify` |
| `nutshell_src/` | NutShell 的 Chisel/Scala 源码和 Cache 模块化说明 | 见 `nutshell_src/CACHE_REFACTOR.md` |

Cache 的当前覆盖率和签核口径见 [FSM 报告说明](../docs/rtl_fsm_coverage.md) 与 [发布门禁报告](../reports/final/rtl_coverage_signoff.md)。学习笔记见 [工具和课程资料](../docs/learning.md)。

报告中的 `reports/`、`Cache/`、`generated/`、`build/`、`out/`、波形和 native library 都是本地可再生文件，已被 Git 忽略。
