# RTL 状态转移覆盖率

```bash
make COHERENCE_JOBS=2 coherence_rtl_fsm_coverage
make COHERENCE_JOBS=2 coherence_rtl_fsm_gate
```

覆盖率任务运行双核子系统的外部接口场景、定向白盒/故障注入场景，以及 SharedLineEngine 的独立模块测试。结果写入 `reports/coherence/rtl_fsm/`。其中 `summary.md` 给出两套指标，`transition_matrix.csv` 列出逐实例覆盖点和命中来源，`summary.json` 记录测试日志及源码指纹。签核任务将状态、运行转移、MMIO 事件、复位转移和非法编码恢复全部纳入门禁。任一必测点未命中或出现清单外转移时返回失败。

- **Native FSM Coverage** 读取 FSM-clean 构建的 Verilator 原生数据。v1.3 冻结数据为 **14/14 State、12/12 Arc**。该矩阵的 12 条 Arc 来自两个 L1 Primary Controller；边的目的状态是 `CPU_IDLE`，其中包括复位路径。[冻结版 Native 矩阵](../reports/final/fsm_transition_matrix.csv)
- **RTL-derived FSM Coverage** 在正沿采样 DUT 状态寄存器，再于非阻塞赋值提交后读取新状态。统计正常时钟更新、同步复位、非法编码恢复和 MMIO 协议事件。等待期间状态不变的周期不进入转移分母。白盒或协议注错命中在独立列保留；同名转移按实际实例计数。

| 范围 | 观测点 |
| --- | --- |
| L1 Primary Controller | Core 0、1 的 `cpu_state_q`，包括请求、等待 Grant、Refill、Metadata 写入与响应 |
| L1 Secondary MSHR | Core 0、1 的 `sec_state_q` |
| Directory Controller | Context 0–3 各自的 `state_q` |
| Shared Line Engine | 集成实例与独立块实例的 `engine_state_q` 各自统计，覆盖传输、等待、回写及错误进入 |
| Snoop Controller | Core 0、1 的 `snoop_state_q`，包括读行、发数据、Metadata 更新及恢复 |
| MMIO Router | `mmio_state_q`，另有请求及响应反压、双核同时请求和意外响应错误锁存 |

分母来自被观测寄存器在 RTL 中的状态和赋值路径。清单在 `dv/coverage/rtl_fsm_coverage.py`，每个实例的排除项在矩阵附有理由。集成 SharedLineEngine 的 Grant 输入接地，Grant 状态由独立块测试取证。集成白盒测试即使覆写该输入并命中相关路径，也只在诊断列保留命中。

`HIT` 表示至少一个适用测例观测到该状态、边或事件。读取 Natural、Diagnostic 或 Block 列即可确认命中来源。以共享模块中的全局异常优先分支为例，各可进入状态到 `ENGINE_ERROR` 的边逐条保留，未观察到时列为 `OPEN`。更新控制状态机后，应同步检查状态编码、转移清单和排除理由。

定向用例使用同一双核子系统层级。MMIO 请求从 CPU 端口进入，并校验两个优先级下的响应归属和数据。Directory、Core 1 Primary 与 Snoop 的防御路径通过控制器端口注入并校验重试、协议错误和恢复结果。Shared Line Engine 回归先经正常激励进入指定状态，再在模块输入注入 malformed-read 指示并校验 fail-stop。每个注错回放只为指定的异常边记分。同步复位回放从完整测试日志中选择已经进入目标状态的场景，在下一时钟沿之前拉高 DUT 同步复位。监视器确认当前编码来自上一次时钟更新，并检查复位沿后的 IDLE 编码。非法编码恢复按每个实例的 RTL default 路径测试一个代表编码。

## 本轮实测

`make COHERENCE_JOBS=8 coherence_rtl_fsm_gate` 通过，必测缺口和清单外命中均为 0。

| 指标 | 状态 | 状态转移 | MMIO 协议事件 |
| --- | ---: | ---: | ---: |
| Verilator Native FSM | 14/14 | 12/12 | — |
| RTL-derived 双核子系统 | 95/95 | 146/146 | 5/5 |
| RTL-derived SharedLineEngine 独立块 | 16/16 | 39/39 | — |

同步复位转移 **98/98**，非法编码恢复 **13/13**。42 条此前未命中的复位边均有独立回放记录，非法编码统计包含新增的 SharedLineEngine 独立块 default 分支。[本地回归摘要](../reports/coherence/rtl_fsm/summary.md) · [逐实例明细](../reports/coherence/rtl_fsm/transition_matrix.csv)
