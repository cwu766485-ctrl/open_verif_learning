# 项目一页纸：双核 MESI Cache 子系统（设计 + 验证）

## 当前覆盖率闭环状态

当前分支是 `codex/v1.3-coverage-closure`。权威 RTL 门禁为 `OPEN`，统计 `74,831` 个点、`43,074` 个原始命中、`31,757` 个零计数点和 `0` 个批准豁免。门禁单测 `17/17` 通过，但零计数点尚未逐点审阅，不能把历史功能/cross 或 formal 结果当作 RTL 覆盖率豁免。权威产物是 [`rtl_release_gate_status.json`](../reports/closure/rtl_release_gate_status.json) 和 [`rtl_release_point_matrix.csv.gz`](../reports/final/rtl_release_point_matrix.csv.gz)。

## 做了什么

一个双核、基于 Directory 的 MESI cache 子系统 RTL，以及一整套开源验证环境。

```
LSU0 ─ L1D0 (32 KiB, 4-way) ─┐                        ┌─ AXI4 adapter (4 outstanding R/W) ─ Memory
                             ├─ Request/Snoop Arbiter ─ Directory (4 MSHR) + Inclusive L2 (256 KiB, 8-way)
LSU1 ─ L1D1 (32 KiB, 4-way) ─┘                        └─ APB perf CSR
```

- 产品 RTL 约 5.5k 行 SystemVerilog。L1 带 hit-under-miss 和一个 secondary read miss（miss-under-miss）；协议是自定义 MESI（和 CHI 的对应关系见 `docs/upgrade_plan.md` §1.3）。
- 验证代码约 23k 行 Python/Toffee，另有 SV 块级 TB、SVA、SymbiYosys formal 和 GitHub CI。

## 验证方法栈（每一层抓的是不同的东西）

| 层 | 内容 | 抓到 / 证明了什么 |
|---|---|---|
| 定向 + 约束随机 | 双核 Python agent，独立参考模型，按事务比对的 scoreboard | Bug 1～3 |
| **Litmus** | 10 个测试（MP/SB/LB/2+2W/S/R/CoRR/CoWW/CoRW/CoWR）× 阻塞 / 流水两种发射模式，随机 MESI 初态、偏移和延迟 | **Bug 4、5**；结论："阻塞发射下是 SC，流水发射下最多 SC+RR，coherence 在两种模式下都成立" |
| **SVA** | 4 个全局不变量（SWMR、inclusion、directory 追踪、owner）+ 约 40 条通道 / AXI / APB 协议断言 + cover，用 bind 挂载 | 60 个回归全开断言通过；发现 snoop 可撤回这一非标准握手（设计评审项） |
| **Formal** | 组件级 7 个目标 + **子系统级 SWMR 有界证明**（缩小几何）+ **AXI4 master 合规与写数据端到端完整性** | 见 `formal/README.md` 中各目标的深度 |
| **真实负载** | 自写 RV64IM ISS，跑 4 个编译出来的 C kernel，抓 trace 后在双核上回放，每个 load 都和 ISS 结果比对 | IPC、延迟、命中率；写共享的 ping-pong 现象可以量化 |
| 覆盖率 / 变异 | 功能 bins + LCOV 行覆盖率 91.6%；checker 故障注入 9/9；RTL mutation 2/2 | |

## 5 个真实 bug（面试主线）

1. **Directory lookup 竞争**：MSHR 分配和共享 lookup 端口没有原子地准入，导致 Directory 快照和数据对应的不是同一个 line。
2. **Grant/Snoop 的 ready/valid 不一致**：两端对"握手是否发生"的判断不同，导致事务丢失、系统挂死。
3. **同 set 的 PutM / owner-data Snoop 死锁**：dense-set 压力测试修复前 20 个 seed 里有 14 个失败。
4. **hit-under-miss 旁路越过了在途 store**：读到自己写之前的旧值，接着 array 报错、系统挂死。这是性能优化引入的回归，**被 litmus 抓到**。
5. **stale Upgrade 在满 set 中 refill 死锁**：分配 way 用的是替换指针而不是命中 way，大约第 190 次迭代才触发，**被 litmus 抓到**。

每个 bug 都写成了"现象 → 根因 → 修复 → 回归（在修复前的 RTL 上确认会失败）→ 教训"的完整链条：`docs/bug_case_studies.md`。

## 关键数据

| 指标 | 值 |
|---|---|
| L1 hit / L2 hit / L2 miss 平均延迟 | 2 / **11** / **26** cycles（优化前 2 / 22 / 42） |
| 所有权迁移 / false sharing | **16.8 / 10.3** cycles（优化前 25.6 / 14.7） |
| 512 KiB 流式带宽 | 1.882 B/cycle（优化前 1.455） |
| 真实负载 IPC（每核，内存延迟 20） | matmul 0.59，stream 0.36，histogram 0.235，ptrchase 0.105（优化前 0.50 / 0.31 / 0.19 / 0.08） |
| 写共享负载（histogram） | 2 个核共 2405 次 snoop，L1 命中率 60%（stream 是 92%） |
| False sharing A/B | 同 line 0.068 ops/cycle，分开放 0.496 ops/cycle（7.3×） |
| Litmus | 20 个配置 × 300 次，0 次违例 |

## 性能优化（先测瓶颈再优化）

逐拍追踪发现：一次 L2 miss 里，同一行数据被串行搬了三次（内存 → MSHR → L2 → L1，每次 8 拍），而且要等整行写完才回响应。据此做了三项优化：O3 直通发射、L2 fill 直通、L1 early restart。L2 hit 延迟降低 32%，L2 miss 延迟降低 33%，真实负载 IPC 提升 10～18%。优化改变了"响应时刻 = 状态提交时刻"这一隐含约定，因此还同步修改了 7 处带有旧时序假设的测试和检查器。详见 `docs/rtl_optimization_round2.md`。

第三轮又做了三项：干净 victim 的 Put 移出关键路径（先本地失效，再和 Put 并行；grant 按 opcode 分流；txn 编号空间分开）、critical-word-first（起始 word 在 grant 时取目标核的在途地址，Directory 不用改）、owner→requester 重叠（owner 第一拍写进 L2 后 Directory 就 commit 并发 grant，grant 流按 beat 直通）。所有权迁移 −35%，false sharing −31%。开发中，SV 子系统 TB 抓到一个由 `pending_targets_q` 清零导致的死锁，SVA 抓到 Directory 提前 commit 带来的"追踪窗口"。前者是 bug，已修复；后者是协议上的有意变化，已在不变量里加了豁免。详见 `docs/rtl_optimization_round3.md`。

## 已知边界（主动说出来）

- L1 的 miss-under-miss 只做了第一阶段：只支持读 miss，两个 miss 必须在不同 L1 set，secondary 忙时新请求一律等待。store miss 进 MSHR（store merge、forwarding）是下一阶段。
- L2 数据阵列现在是寄存器阵列，两个 grant 读口和 victim 读口可以同时读；SRAM 化时需要按 bank 拆分并加读口仲裁。
- 只有 2 个核，所以没有 IRIW/WRC；没有 fence 和原子指令。
- 还没有综合和时序数据。28nm 综合需要先把数组 SRAM 化，方案见 `docs/upgrade_plan.md` §3。
- Formal 是有界证明，不是无界证明；子系统级证明用的是缩小后的几何。

## 下一步

第五轮已经做完：每核独立的 L2 grant 读口（ptrchase IPC 0.090 → 0.105，延迟 25.4 → 20.7 拍）和 L1 secondary read miss（32 个独立读 miss 1.56× 加速，见 `docs/rtl_optimization_round5.md`）。接下来按顺序：验证收敛和 SpyGlass lint/CDC，然后 SRAM 化，用 28nm 跑综合和 DFT，Fmax 目标 ≥ 800 MHz @SS。UVM 块级平台和 Python 系统级平台共用同一套 SVA（`docs/upgrade_plan.md` §4）。
