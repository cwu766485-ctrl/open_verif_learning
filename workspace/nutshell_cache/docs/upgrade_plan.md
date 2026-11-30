# 深度升级、性能目标、28nm 综合准备与双验证平台规划

本文回答四个问题：(1) 深度短板怎么升级；(2) 性能优化后的目标指标和计划；(3) Rocky-8.10 上的 TSMC 28nm 库够不够做综合；(4) Python + UVM 两套验证平台是否值得做。

当前基线来自 `docs/coherence_benchmark_v4_results_2026-10-29.md` 和 `reports/workloads/trace_replay.json`。目标值是**设计预期**，每一项完成后都要用同一套 benchmark 实测替换。

---

## 1. 深度短板的升级路线

### 1.1 Blocking L1 → 非阻塞 L1（2-entry MSHR + hit-under-miss + miss-under-miss）

这是收益最大、也最能体现设计能力的一项。提案已经写在 `docs/l1_2entry_mshr_v2_proposal.md`，这里补充实施顺序和验证要求：

| 阶段 | 内容 | 验收 |
|---|---|---|
| A | 把 `pending_cpu_*` 拆成 2-entry MSHR 数组（line addr、op、mask/data、txn、state）；保持 in-order 响应 | 现有 60 个回归 + litmus blocking 全部通过 |
| B | miss-under-miss：两个**不同 line、不同 set** 的 read miss 同时在 Directory 中 | 流式带宽 A/B 对比；litmus pipelined 增加 RR 两个 miss 的场景 |
| C | store miss 进 MSHR：同 line 的 store merge，store 后续 read 走 forwarding（**这正是 bug 案例 4 的教训**：这一阶段必须先写 CoWR 断言） | CoWR/CoWW 在 pipelined 模式下 0 违例 |
| D | snoop 命中 pending MSHR 的处理：INV 到达时把对应 MSHR 标记为 replay，防止过期的 refill 把已无效的 line 写回 | 新增定向测试 + SVA `a_no_stale_refill_after_inv` |

> **2026-11-27 进度**：阶段 B 已经落地（第五轮 R5b，实现上没有拆数组，而是在原控制器旁边加了一个只处理读 miss 的 secondary 通路，响应按 txn_id 可以乱序返回）。32 个独立读 miss 加速 1.56×，litmus 流水模式 0 违例。阶段 A 的"in-order 响应"没有保留；阶段 C、D 还没做。见 `docs/rtl_optimization_round5.md`。

**面试价值**：能讲清楚"为什么 MSHR 数量不等于并行度"（L1 端口、Directory 同 set 互锁、共享 line engine 都会串行化），以及"非阻塞带来的内存序问题怎么用 litmus 兜底"。

### 1.2 2 核 → N 核参数化（建议做到 4 核，不必更多）

- sharer 向量参数化为 `NUM_CORES` 位；Directory 的 snoop 从"单目标"改为"向量多播 + ACK 计数"（每个 MSHR 加一个 `pending_acks` 计数器）。
- 请求仲裁器从 2 路改为 N 路 round-robin；snoop 响应收集从固定 2 路改为计数器。
- **4 核以后**才能跑 IRIW/WRC 这两个多拷贝原子性测试，litmus 框架只需扩展线程数。
- 可以顺带讨论 sharer 编码的取舍：full-map / limited-pointer / coarse vector。不必实现，能说清楚每种在多少核以上开始划算即可。

### 1.3 自定义 MESI → 和 CHI 对齐

不建议改成完整的 CHI，工作量太大，而且 CHI 规格本身就是几百页。建议做两件事：

1. **写一张映射表**（放进 `docs/cache.md`）：

| 本项目 | AMBA CHI | 说明 |
|---|---|---|
| GetS | ReadShared / ReadNotSharedDirty | |
| GetM | ReadUnique | |
| Upgrade | CleanUnique | stale Upgrade 转 DataM，对应 CHI 的 "CleanUnique 失败后重发 ReadUnique"（本项目由 Directory 直接转换，省掉一次往返） |
| PutS / PutE / PutM | Evict / WriteEvictFull / WriteBackFull | |
| Snoop READ / INV | SnpShared / SnpUnique (SnpMakeInvalid) | |
| Grant DataS/E/M | CompData_SC / UC / UD_PD | |
| GrantM（无数据） | Comp_UC | |
| grant_commit | CompAck | |

2. **说清楚简化了什么**：没有 retry/credit（P-Crd）机制；没有 DCT（Direct Cache Transfer，CHI 里 owner 直接把数据发给请求者，本项目是绕经 L2）；没有 O 态（MOESI）；没有 Exclusive Access（LR/SC）；没有 Atomic 事务。这些都可以拿来回答"如果再给你三个月你会做什么"。

**可选的设计改进**：加 **DCT 风格的 owner → requester 直传**。现在脏数据要先写进 L2，再由 engine 流给请求者（trace replay 里 histogram 的 2405 次 snoop 都要走这条路）。直传可以把 ownership 迁移的延迟砍掉大约 8～10 拍。

---

## 2. 性能：目标指标与优化计划

### 2.1 当前瓶颈拆解（L2 hit 22 拍的构成，按 RTL 估算）

| 阶段 | 约计拍数 | 来源 |
|---|---:|---|
| L1 lookup + `REPLACE_REPLAY` 打一拍 + 控制器发请求 | 3 | `DualL1MesiCluster` 的 replay 寄存器、`MesiL1Controller` 的 SEND_REQ |
| 请求仲裁 + Directory lookup + MSHR 分配 | 3～4 | `CoherenceRequestArbiter`、`DirectoryMshrBank` |
| Directory commit + Grant | 2 | |
| engine GRANT_READ + **8 拍串行 grant stream** | 9 | `SharedLineEngine`，64 bit × 8 beat |
| refill 完成 → meta write → CPU 响应 | 3 | `CPU_REFILL` → `CPU_META_WRITE` → `CPU_RESP` |

结论：**8 拍串行数据传输**和**"等整行 refill 完再响应"**占了一半以上。

### 2.2 优化项与目标

| 优化 | 改动点 | 影响指标 |
|---|---|---|
| O1 Critical-word-first + early restart | grant stream 从请求的 word 开始回绕发送；L1 收到目标 beat 立即响应 CPU，剩余 beat 后台写完 | L2 hit 延迟 −6～−7 拍 |
| O2 数据通路 64 → 128 bit | L1↔L2 数据通道加宽，8 beat → 4 beat | L2 hit −4 拍，带宽 ×2 |
| O3 去掉 `REPLACE_REPLAY` 空拍 | hit/free-way miss 在接收当拍直接进入控制器（需要打破现有的 ready/valid 组合环，提案里有方案） | 所有 miss −1 拍 |
| O4 L1 2-entry MSHR（第 1.1 节） | miss-under-miss | 流式带宽 ×1.7～1.9 |
| O5 L2 next-line prefetch（可选） | L2 miss 时顺带给下一 line 发 AXI 读 | 512 KiB 流式进一步提升 |
| O6 owner→requester 直传（第 1.3 节） | 脏数据迁移不再绕经 L2 | histogram 类写共享负载 |

> **2026-11-26 实测更新**：O3 和 O1 已经落地，另外新增了实测中发现的 O1a（L2 fill 直通）。实测拆解显示 L2 miss 最大的开销是三次串行的 8 拍搬运，而替换型 L2 hit 最大的开销是干净 victim 的 Put 往返。结果和新的优先级见 `docs/rtl_optimization_round2.md`。下表"当前"一列已经换成优化后的实测值。

### 2.3 目标表（提交给面试官的版本必须换成实测值）

| 指标 | 当前 | 目标 | 依赖 |
|---|---:|---:|---|
| L1 read hit | 2 | 2（SRAM 化后可能变成 3，见第 3 节） | — |
| L1 miss / L2 hit 平均延迟 | 22 → **15（实测）** | **≤ 12** | 已完成 O1b + O3；剩余靠 Put 移出关键路径 + CWF + O2 |
| 512 KiB 流式（L2 miss）延迟 | 42 → **28（实测，已达标）** | ≤ 30 | O1a + O1b + O3 |
| 512 KiB 流式带宽 | 1.455 → **1.778 B/cycle（实测）** | **≥ 3.0 B/cycle** | O2 + O4（+O5） |
| 双核独立 cold miss 加速比（delay 100） | 1.81× | ≥ 1.9× | O4 + engine 双数据通路 |
| AXI 顶层混合负载 | 0.0338 ops/cycle | ≥ 0.06 | O1～O4 |
| trace replay：ptrchase IPC | 0.080 → **0.105（实测）** | ≥ 0.13 | 每核 grant 读口已完成；剩余靠 O2（依赖链，MSHR 帮不上） |
| trace replay：stream IPC | 0.308 | ≥ 0.40 | O4 |
| trace replay：histogram IPC | 0.187 | ≥ 0.23 | O6 |
| 综合 Fmax（SS 0.81V 125°C） | 无数据 | **≥ 800 MHz** | 第 3 节 |

**执行顺序**：O3 → O1 → O2 → O4 → O6 → O5。每一步都必须跑完以下三项，并把结果更新到 `reports/workloads/` 和 benchmark v4：
- `make coherence_python_sva`（60 个回归 + SVA）
- `make coherence_python_litmus`
- `pytest tests/coherence/test_trace_replay.py`

**面试讲法**：先给瓶颈拆解表，再讲每个优化"省的是哪一行"，最后给 A/B 实测。这比只报一个"性能提升 X%"可信得多。

---

## 3. Rocky-8.10 上的 28nm 库：够不够用

### 3.1 检查结果（2026-11-25，`~/pdk/README.md` + 实际文件）

| 需要的东西 | 有没有 | 说明 |
|---|---|---|
| 标准单元 .db（综合） | ✅ | TSMC CLN28HPC+ 7T，SVT/HVT/LVT 各 839 个单元，5 个 corner 的 NLDM（SS125 / SSM40 / TT25 / FFM40 / FF125），SVT 有 96 个 corner |
| CCS / SBOCV（签核 STA） | ✅ | 注意每个 CCS 库约占 3.6 GB 内存，一个 PT 会话最多读 2～3 个 |
| SRAM 宏 | ⚠️ 部分 | 只有 16 个固定规格的**单口** SRAM：2048×32 / 2048×64 / 4096×32 / 4096×64，SVT 和 LVT 各一套（带不带 C 后缀的两种版本）。**只有 .lib，没有 .db，需要先用 `lc_shell` 编译**。有 Verilog / LEF / GDS。支持 bit-write（BWEB）。4096×64 SVT：面积约 0.063 mm²，clk→Q 约 0.61～0.94 ns（SS 0.81V 125°C） |
| SRAM / 寄存器堆编译器 | ⚠️ 未解压 | 在 Windows 的 `G:\Research\TSMC28\Memory\` 压缩包里，可以按需解压出任意规格的宏 |
| EDA 工具 | ✅ | DC V-2023.12-SP1、PrimeTime、Formality、ICC2、StarRC、VCS、Verdi、**VC Formal V-2023.12-SP2**、**VC VIP**；license 服务正在运行 |
| 内存 | ⚠️ | WSL 总共 19 GB，当时空闲约 1 GB。flop 实现的 320 KiB 数组根本没法综合，必须用 SRAM 宏 |
| DRC / LVS 签核 | ❌ | 综合和 STA 阶段用不到 |

### 3.2 结论：综合够用，但 **RTL 需要先 SRAM 化**

当前 `MesiL1Array` 和 `SharedL2DirectoryArray` 是用 flop 数组写的，**而且是组合读**（`data_array[set][way][beat]` 直接驱动输出）。直接综合会出两个问题：

1. 2×32 KiB + 256 KiB ≈ 2.6 M 个 flop，DC 会耗尽内存，就算能跑完面积也毫无意义；
2. SRAM 是同步读（地址打一拍才出数据），所有依赖组合读的时序路径都要改。

**宏映射方案**（只用现成的 16 个宏）：

| 阵列 | 规格 | 映射 | 影响 |
|---|---|---|---|
| L2 数据 | 512 set × 8 way × 8 beat × 64b | **8 个 4096×64**，每个 way 一个宏，地址 = {set, beat}，正好装满 | engine 读 L2 多一拍，影响很小 |
| L1 数据（每核） | 128 × 4 × 8 × 64b = 32 KiB | 方案 a：1 个 4096×64，地址 = {set, way, beat}，**先比较 tag 再读 data**；方案 b：4 个 2048×64 并行读（各浪费一半容量） | a：L1 hit 2 → 3 拍，面积最小；b：hit 保持 2 拍，面积 ×2.1 |
| L1 tag + state | 128 × 4 × 21b ≈ 10.7 Kbit | 继续用 flop | 需要多端口（CPU lookup + snoop lookup 同拍），flop 最简单 |
| L2 tag + directory | 512 × 8 × 24b ≈ 98 Kbit | 现成的宏宽度不够（需要 512×192）：短期用 flop；长期从 G: 盘的编译器生成 512×192 的宏 | flop 方案大约 0.05～0.08 mm² 量级，原型可以接受 |

**单口约束**：现有 array 模型允许 CPU 读、snoop 读、refill 写同时发生。SRAM 化需要加端口仲裁，必要时按 beat 或 way 分 bank。这本身也是一个很好的面试话题。

### 3.3 建议流程（"晚些搞"时直接照做）

1. `lc_shell` 把 4096×64 和 2048×64 的 SVT `.lib` 编译成 `.db`（只编 SS125 / TT25 / FF125 三个 corner）；
2. 写 `rtl/sram/SramSp4096x64.sv` 等**行为模型 + 宏实例化**两套实现，用 `ifdef SYNTHESIS` 切换。仿真继续用行为模型，Python / SVA 回归不受影响；
3. 先单独综合 `CoherentCacheSubsystem`（不含 AXI），时钟目标从 1.25 ns（800 MHz）开始，SS125 corner，SVT 为主，LVT 不超过 10%；
4. 报告：面积按 SRAM / 逻辑 / flop 拆分，最差 10 条路径，各模块面积；
5. 用 Formality 做 RTL vs 网表等价性检查；
6. 用 PT 在 SS125 / FF125 上做 setup / hold 检查。

**保密**：PDK 受 NDA 约束。简历和 README 里只写 PPA 数字和工艺节点，不要提交 .lib/.db/LEF/GDS，也不要放带工艺细节的截图。

---

## 4. 两套验证平台（Python/Toffee + SV/UVM）：值得做，但要分工，不要重复

### 4.1 为什么值得

- 国内验证岗的笔试和面试基本都考 UVM（phase、factory、config_db、sequence/sequencer、TLM、RAL、覆盖率）。只会 Python 平台的话，会被质疑能不能上手工业流程。
- Rocky 上有 **VCS + Verdi + VC VIP（含 AXI/APB VIP）+ VC Formal**，环境是现成的，成本主要是写代码的时间。
- 两套平台跑**同一份 SVA**（`dv/sva/*.sv` 已经按 VCS 可用的写法写好）、同一份 testplan，可以做覆盖率交叉对比，这本身就是一个亮点。

### 4.2 分工（避免做成两份一样的东西）

| | Python/Toffee（已有） | SV/UVM（新增） |
|---|---|---|
| 定位 | **系统级**：双核随机、litmus、trace replay、benchmark、fault injection | **块级 + 协议级**：工业标准方法学演示 |
| DUT | `CoherentCacheSubsystem` / AXI 顶层 | ① `LineMemoryAxi4Adapter`（AXI master 侧接 **VC VIP AXI slave**）② `CachePerformanceCsr`（**APB agent + RAL**）③ `DirectoryMshrBank`（自写 agent，约束随机 + covergroup） |
| 参考模型 | Python 独立模型 | ③ 用 SV 写一个轻量 directory 状态参考模型；①② 依靠 VIP 自带的 checker 和 RAL mirror |
| 断言 | 同一份 `dv/sva` | 同一份 `dv/sva` |
| 覆盖率 | 功能 bins + Verilator 行覆盖 | covergroup + VCS 的 line/cond/fsm/toggle 覆盖率 + assertion coverage |
| Formal | SymbiYosys | VC Formal：直接复用 SVA，跑 `CoherenceInvariantsSva` 的有界证明，和 SBY 的结果交叉验证 |

### 4.3 UVM 平台最小可展示集（大约 2～3 周工作量）

1. 用 `uvm_env` 加 `cfg` 对象把 agent 设成 active / passive，所有组件都走 factory 注册，用 `+UVM_TESTNAME` 切换测试；
2. APB RAL：`uvm_reg_block` 描述 7 个计数器寄存器，跑 `uvm_reg_hw_reset_seq` 和 `uvm_reg_access_seq`，演示"只读寄存器写入返回 PSLVERR"（SVA `a_write_is_error` 已经在检查这一条）；
3. AXI adapter：VIP slave 随机注入 R 交织、B 乱序、READY 反压，scoreboard 按 ID 比对；
4. MSHR bank：virtual sequence 编排"同 line 冲突 / 同 set 冲突 / 4 个 context 全满"三类场景，covergroup 包括 `opcode × dir_state × sharers` 的 cross；
5. 回归脚本输出合并后的覆盖率报告（URG）。

### 4.4 面试讲法

> "系统级行为（一致性、内存序、真实负载）用 Python 平台，因为迭代快、建模方便，litmus 和 trace replay 都是在 Python 平台上做的；块级协议和寄存器用 UVM 平台，因为可以复用 VIP 和 RAL，这也是团队里的标准做法；两边共用同一套 SVA，再加上 formal 做三方交叉。"

这比"我会 UVM"或者"我会 Python 验证"都更有说服力。
