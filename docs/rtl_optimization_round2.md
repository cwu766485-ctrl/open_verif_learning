# RTL 性能优化第二轮：O3 直通发射 + L2 fill 直通 + L1 early restart（2026-11-26）

## 1. 方法

1. **先测瓶颈，再选优化**。在 Python 平台上用 monitor 引脚做逐拍阶段追踪，把一次 L2 miss 和一次 L2 hit 拆到每一拍（见第 2 节）。原计划（`docs/upgrade_plan.md` §2）按 RTL 静态估算排了顺序，实测后做了调整。
2. **每一步都做 A/B**：
   - `tests/coherence/test_perf_ab.py`：专用微基准，结果写入 `reports/perf/perf_ab.json`，按 `PERF_LABEL` 分版本保存；
   - 官方 benchmark v4：`make coherence_benchmark_v4`；
   - 真实负载：`tests/coherence/test_trace_replay.py`。
3. **每一步都做完整回归**：Python 回归加 SVA 全开、litmus 300 次 × 20 组、SV 块级和子系统 TB、full-system AXI 平台、子系统级 SWMR formal。

## 2. 实测瓶颈（优化前）

**L2 miss**（内存延迟 4）：同一行数据被**串行搬了三次，每次 8 拍**。

| 拍 | 阶段 |
|---|---|
| 3～7 | CPU 请求 → Directory 接收 → L2 lookup miss → 发 AXI 读 |
| 10～17 | 内存返回 8 拍，存进 refill MSHR |
| 18～19 | 空闲 |
| 20～27 | **8 拍全部到齐后**才开始写 L2（store-and-forward） |
| 29～30 | Directory commit，发 Grant |
| 31～38 | 从 L2 读出整行，流 8 拍给 L1 |
| 39～40 | L1 meta write，**然后**才回 CPU 响应 |

**L2 hit（需要先淘汰一个干净的 victim）**：15 拍里有 8 拍是 PutE/PutS 和 Directory 的往返（REPLACE_CHECK → Put → commit → PutAck → 失效 victim → REPLAY），之后才发出真正的 GetS。

## 3. 三项优化

### O3：hit 和空闲 way 的 miss 直通进控制器（`DualL1MesiCluster`）

原设计中，cluster 接收请求后要在 `REPLACE_REPLAY` 里等一拍，下一拍才送进 L1 控制器。现在只要不需要替换，就在接收的**同一拍**直接送进控制器（`direct_issue`），需要替换的 miss 仍然走 CHECK → Put → REPLAY。

不会形成 ready/valid 组合环，原因有两条：cluster 的 `snoop_ready` 只由控制器的 snoop 状态和替换寄存器决定，不依赖 CPU valid；控制器的 `cpu_req_ready` 依赖 valid，这是协议允许的方向。Verilator `-Wall` 没有报 UNOPTFLAT。

### O1a：L2 fill 直通（`MemoryRefillMshrBank`、`L2LineWriteArbiter`、`CoherentCacheSubsystem`）

fill writer 在第 0 拍数据进入 MSHR 后就启动，第 k 拍到达就写第 k 拍（`mem_fill_beat_valid`），fill 期间允许出现空拍。

没有死锁：`mem_rd_data_ready` 恒为 1，内存 beat 一定能前进，所以占着 L2 写口等 beat 的 fill 一定会结束。原来"fill 期间每拍都必须在写"的断言放宽为"有可写 beat 时必须在写"。

### O1b：L1 early restart（`DualL1MesiCluster`）

读 miss 在 refill 期间，目标 word 那一拍写进 array 时，同时锁存进 `early_resp_*` 寄存器并立即回给 CPU。控制器之后走到 `CPU_RESP` 时，它自己的那次响应在内部被吃掉，不再送给 CPU。响应优先级：hit-under-miss 旁路 > early restart > 控制器自己的响应。

正确性论证：
- 数据在 Directory commit 时已经确定，提前返回不改变 coherence 顺序；
- refill 期间 `cpu_snoop_lock` 挡住同一 line 的 snoop；
- 控制器忙时不接收新请求（旁路只在 SEND/WAIT 状态打开），所以不引入新的乱序；
- store miss 不走这条路径，store 提交的时机不变。

## 4. 结果

### 4.1 微基准（`reports/perf/perf_ab.json`，驱动侧计数，内存延迟 20）

| 指标 | 基线 | +O3 | +O1a | +O1b |
|---|---:|---:|---:|---:|
| L1 hit | 3 | **2** | 2 | 2 |
| L2 hit（含干净替换），word 0 / 3 / 7 | 23 / 23 / 23 | 23 / 23 / 23 | 23 / 23 / 23 | **15 / 18 / 22** |
| L2 miss，word 0 / 7 | 60 / 54 | 60 / 53 | **53 / 46** | **45 / 45** |
| 单核冷流式读（B/cycle） | 1.155 | 1.176 | 1.350 | **1.381** |
| 双核冷流式读（B/cycle） | 1.177 | 1.188 | 1.366 | **1.459** |

### 4.2 官方 benchmark v4（AMAT，单位 cycle）

| 工作负载 | 优化前 | 优化后 | 变化 |
|---|---:|---:|---:|
| B01 热 L1 读：吞吐 | 0.25 ops/cycle | 0.33 ops/cycle | +31% |
| B03 64 KiB / 256 KiB（L1 miss，L2 hit） | 22 | **15** | −32% |
| B03 512 KiB（L2 miss） | 42 | **28** | −33% |
| B03 512 KiB 带宽 | 1.455 B/cycle | **1.778 B/cycle** | +22% |
| B04 L1 同 set 5 行 | 25.8 | 17.4 | −33% |
| B05 读写混合 50/50 | 14.9 | 12.2 | −18% |
| B06 双核并行 miss 带宽（内存延迟 2 / 100） | 2.51 / 0.859 | **3.67 / 0.963** | +46% / +12% |
| B06 双核相对串行加速比（内存延迟 2 / 100） | 1.45× / 1.81× | 1.58× / 1.89× | |
| B07 ownership 来回迁移 | 25.6 | 25.6 | 不变 |
| B08 false sharing（同 line） | 14.7 | 14.8 | 不变 |

### 4.3 真实负载（`reports/workloads/trace_replay.json`，每核 IPC）

| Kernel | 优化前 | 优化后 | 变化 |
|---|---:|---:|---:|
| matmul | 0.500 | 0.588 | +18% |
| stream | 0.308 | 0.356 | +15% |
| histogram | 0.187 | 0.206 | +10% |
| ptrchase | 0.080 | 0.089 | +11% |

## 5. 验证

- Python 回归（SVA 全开）65 项、litmus 300 次 × 20 组：0 违例。
- SV：cluster 块级 TB 通过；子系统 TB 加 5 个 seed 的回归通过，39/39 个功能 bin，行覆盖率 91.3%。
- full-system AXI 平台：smoke 8/8、mixed 4/4、stress 280/280（第一次跑时有 5 个 reset × AR 停顿的 seed 失败，修正激励后整个 recovery 文件 60/60 通过，见下表最后一行），AXI Python 3/3。
- 子系统级 SWMR formal：在优化后的 RTL 上重跑，深度 40 PASS（abc bmc3，和回归并行跑，用时 90 分钟）。

**优化改变了时序约定，有 7 处测试、检查器或激励需要同步修改。它们都是对旧时序的假设，不是 RTL bug，逐条记录如下：**

| 位置 | 旧假设 | 修改 |
|---|---|---|
| `tests/coherence/test_message_passing.py` | 周期性反压一定会撞上某个读请求 | 改用 `arm_stall` 主动制造反压 |
| `tests/coherence/test_recovery.py`（stale Upgrade） | 上一个读的响应回来时，控制器已经空闲 | 竞争开始前先等控制器空闲 |
| `dv/blocks/dual_l1_mesi_cluster/.../cluster_agents.svh` | 响应只在 refill 结束后出现 | refill 期间也检查响应；要求恰好一次；commit 单独等待 |
| `dv/blocks/coherent_cache_subsystem/.../cpu_drivers.svh`、`hit_under_miss_coverage.svh` | 响应回来时 MESI 状态已经提交 | 检查状态之前先等发出响应的那个核空闲（`wait_l1_idle`） |
| `dv/env/full_system_env.py` | 同上 | `cpu_access` / `cpu_access_pair` 等核空闲后再结束事务窗口 |
| `tests/full_system/test_randomized_recovery.py` + `dv/agents/axi4_backing_memory_agent.py` | 周期为 2 的 AR 停顿一定会撞上 AR | 新增 `force_ar_stall()` 激励，`ar_stall` 阶段主动制造停顿 |
| `dv/coverage/coherence_map.json` | — | 补注册 `mshr_bank.offer_lock_write_grant`（11-15 的本地改动漏掉了，与本轮优化无关） |

**面试可以讲的点**：early restart 把"响应时刻"和"状态提交时刻"拆开了。这对系统没有影响，因为数据在 Directory commit 时就已经确定；但所有"拿到响应就去检查 MESI 状态"的检查器都隐含了一个时序假设，需要逐个找出来改掉。这正是性能优化会改变验证契约的一个真实例子。

## 6. 下一轮候选（按实测收益排序）

1. **Put 移出关键路径**：干净 victim 的 Put 往返占了替换型 L2 hit 15 拍中的 8 拍，ptrchase 这类负载每次 miss 都要付这个代价。需要处理的问题：grant 和 commit 通道按 txn/opcode 分流；替换和 CPU 两个 txn 计数器的编号空间要分开；refill 写 way 之前 victim 必须已经失效（array 的 `refill_way_available` 已经提供了天然的互锁）。
2. **owner → requester 直传（DCT 风格）**：B07 的 ownership 迁移和 histogram 都卡在 snoop 数据要先写 L2、再从 L2 读出来这条路径上。
3. **Critical-word-first**：让 L2 hit 的 word 3 / word 7 也降到 15 拍（平均再省约 3 拍）。需要把 word 偏移带进 Directory 请求和 grant，L2 读口和 L1 refill 改成回绕计数。
4. **128 bit 数据通路**和 **L1 2-entry MSHR**：带宽类的收益，工作量最大。
