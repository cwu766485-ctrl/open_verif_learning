# RTL 性能优化第三轮：Put 移出关键路径 + Critical-word-first + Owner→Requester 重叠（2026-11-26）

第二轮（`docs/rtl_optimization_round2.md`）实测拆解后列出了三个候选项，这一轮全部落地。方法不变：先追踪再改，每一步都做 A/B，并完整回归。

## 1. R3a：干净 victim 的 Put 移出关键路径（`DualL1MesiCluster`、`MesiL1Controller`）

**实测瓶颈**：替换型 L2 hit 一共 15 拍，其中 8 拍花在这条链上：CHECK → Put → commit → PutAck → WAIT_COMMIT → 失效 victim → REPLAY。走完之后才发出真正的 GetS。

**为什么不能直接让 Put 和 GetS 重叠**：refill 要写 victim 所在的 way，必须等 victim 失效；失效要等 PutAck；PutAck 和 data grant 走同一条 grant 通道；如果 data grant 先到、又写不进去，就会堵住这条通道，PutAck 永远到不了。这是一个死锁环。

**做法**：
1. victim 是 S/E（干净数据，在 inclusive L2 里有完整副本）时，**在请求被接收的那一拍就决定替换动作**（原来的 CHECK 拍被合并掉），本地失效（`inv_pending_q`，走 meta 写口）和发 Put（走请求通道）同时进行；
2. Put 被仲裁器接收后，CPU 请求立即通过 `replay_pending_q` 进入控制器；替换 FSM 在后台继续等 PutAck 和 commit；
3. victim 的 way 在 refill 之前就已经空出来，上面那个死锁环从根上就不存在；
4. **grant 通道按 opcode 分流**：PutAck 交给替换 FSM，其余交给控制器。原来按状态分流，两种事务并发时会互相堵；
5. **txn 编号空间分开**：替换 FSM 用高半区（MSB=1），控制器用低半区。因为 Directory 按 (src, txn) 匹配 commit，两个并发事务不能撞号；
6. Put 的 commit 要等本地失效完成后才发出（`replace_commit_offer`），commit 通道的 txn 选择也改成按它判断。

不变的部分：脏 victim（PutM）仍然走原来的"PutAck → 失效 → REPLAY"流程；同 line 的 snoop 门控（`replacement_snoop_available`）不变，所以 snoop 在整个窗口内仍然被挡住，和原流程一样。

**边界**：新请求如果和在途的 Put 落在**同一个 L2 set**，会被 Directory 的 `active_set_conflict` 挡到 Put 完成，这种情况拿不到收益（但不会死锁，因为 Put 的收尾不需要请求通道）。

## 2. R3b：Critical-word-first（`SharedL2DirectoryArray`、`CoherentCacheSubsystem`、`DualL1MesiCluster`、`MesiL1Controller`、`MesiL1Array`）

- **起始 word 怎么传**：L1 是阻塞的，一个核收到带数据的 grant 时，一定只有一个 CPU miss 在途，而且控制器的 `cpu_addr_q` 保持不变。所以子系统在 grant 握手时直接取目标核的 `dir_req_critical_word`，作为 L2 行读的起始 beat。**请求仲裁器和 Directory 都不用改**。
- **L2 行读**：从起始 beat 开始回绕，`line_data_last` 改成按计数产生。victim 回写仍然从 beat 0 开始（AXI INCR）。
- **L1 refill（控制器和 array）**：第一拍可以是任意 beat，之后按模 8 递增，收满 8 拍结束。也就是说，L1 不需要知道起始 word，从 0 开始的旧数据流和回绕的新数据流都能接收。
- **SVA**：grant data 和 refill 的 LAST 改成按"第 8 拍"判断，并新增 `a_grant_data_no_repeat`，要求一行内 8 个 beat 各不相同，恰好覆盖整行。

## 3. R3c：Owner→Requester 重叠（`DirectoryController`、`DirectoryMshrBank`、`CoherentCacheSubsystem`）

**实测瓶颈**：所有权迁移（core1 对 core0 持有 M 态的行发 GetM）一共 26 拍。owner 先把 8 拍写进 L2，然后发 snoop 响应，Directory 才 commit 并发 grant，engine 再从 L2 读 8 拍给请求者。两段 8 拍完全串行。

**放弃的方案："owner 先发响应"**。原因有两个：
1. L2 victim 回收路径要求数据完整之后才能收到响应；
2. owner 要到 READ_LINE 时才知道这一行还在不在（可能刚被 PutM 淘汰）。如果先发了"带数据"的响应，事后发现 line 已经不在了，就没法收回。

**采用的方案**：
- **触发条件是"owner 的第一拍已经写进 L2"**。这说明 owner 的行读已经成功，剩下的 7 拍一定会到。Directory 上下文在 `DIR_WAIT_SNOOP` 收到这个脉冲（`owner_data_first_beat`）后提前进入 COMMIT 和 SEND_GRANT，同时置位 `late_rsp_q`；
- **真正的 snoop 响应照常在数据之后到达**，由 `late_rsp_q` 接收，并检查它必须是 DATA 类型。在收到之前，`grant_commit_ready` 保持为低，上下文不会结束；
- `snoop_data_to_l2` 在晚收响应期间继续保持，所以 owner 数据流的写口所有权不会中断。Directory bank 同一时刻只有一个 snoop 在途，这个不变量不变；
- **grant 流直通门控**：子系统用 `owner_beats_q` 记录 owner 已经写进 L2 的 beat；grant 流第 k 拍只在 owner 的第 k 拍已经写入后才读出（`grant_beat_ok`）；
- 只对"单目标、owner 数据型、之后直接 commit"的 snoop 启用。需要回退到 L2 重取（`snoop_resume_q == DIR_START_XFER`）的情况仍然走原流程。

**开发过程中被抓到的 bug**：第一版在提前继续时把 `pending_targets_q` 清零了。但 `snoop_target_id` 是由它组合产生的，写口仲裁器靠这个信号判断从哪个核接收剩下的 owner 数据，清零后变成了默认值 core1，owner 写完第 0 拍就再也等不到 ready，形成死锁（engine 等第 3 拍，owner 卡在第 1 拍）。**SV 子系统 TB 的超时检查**抓到了这个问题，诊断打印直接显示 `snoop_tgt=1`、`own_beats=00000001`。修复：`pending_targets_q` 保持到晚到的响应被接收之后再清零。

**协议上的变化**（已同步到 SVA 和 formal）：Directory 在 owner 第一拍到达时就 commit 新 owner，而旧 owner 要等最后一拍发完才失效。这几拍里，旧 owner 的 L1 仍然有有效副本，但 Directory 已经不再记录它。这不会出错：
- SWMR 仍然成立：请求者要等 refill 完成才安装，那时旧 owner 早已失效（snoop 的 meta 写有最高优先级）；
- 这一行在旧 owner 里是锁住的：snoop FSM 正在处理它，同一 line 的 CPU 访问被挡住；
- 在 Directory 里，同一 line 的其他请求被仍然活跃的上下文串行化挡住。

`a_dir_tracks_copy` 第一次运行就报出了这个窗口。TRACKED/OWNER 两个不变量现在增加豁免："该核 snoop FSM 正在处理的那一行"（和已有的"正在替换的那一行"豁免是同一类）。SWMR 和 INCLUSION 仍然没有任何例外。

## 4. 结果

### 4.1 微基准（`reports/perf/perf_ab.json`，驱动侧计数，内存延迟 20）

| 指标 | 第二轮后 | +R3a | +R3b | +R3c |
|---|---:|---:|---:|---:|
| 替换型 L2 hit，word 0 / 3 / 7 | 15 / 18 / 22 | 11 / 14 / 18 | **11 / 11 / 11** | 11 / 11 / 11 |
| L2 miss，word 0 / 7 | 45 / 45 | 41 / 45 | 41 / 38 | 41 / 38 |
| 所有权迁移 GetM，word 0 / 5 | 26（追踪值） | — | — | **17 / 20** |
| 所有权迁移 GetS，word 0 / 5 | — | — | — | **9 / 12** |

GetM word5 比 word0 慢 3 拍，因为 owner 回写仍然从 beat 0 开始，请求者要等第 5 拍写进 L2。如果让 owner 的回写也从 critical word 开始，可以抹平这个差距，这一步这次没有做。

### 4.2 真实负载（每核 IPC）

| Kernel | 最初的基线 | 第二轮后 | 第三轮后 |
|---|---:|---:|---:|
| histogram（共享写竞争） | 0.187 | 0.206 | **0.228** |
| matmul | 0.500 | 0.588 | 0.592 |
| stream | 0.308 | 0.356 | 0.356 |
| ptrchase | 0.080 | 0.089 | 0.090 |

ptrchase 的提升不大：第一圈遍历全部是 L2 miss（主要花在内存延迟上）；而且 victim 和新行约有 1/4 的概率在同一个 L2 set，这时 GetS 会被 `active_set_conflict` 挡到 Put 完成（见 §1 的边界）。

### 4.3 benchmark v4（AMAT，单位 cycle）

| 工作负载 | 最初 | 第二轮后 | 第三轮后 |
|---|---:|---:|---:|
| B03 64 / 256 KiB（L2 hit） | 22 | 15 | **13** |
| B03 512 KiB（L2 miss）/ 带宽 | 42 / 1.455 | 28 / 1.778 | **26 / 1.882 B/cycle** |
| B04 L1 同 set 5 行 | 25.8 | 17.4 | **15.4** |
| B05 读写混合 100/0、80/20、50/50 | 8.9 / 11.4 / 14.9 | 6.2 / 8.5 / 12.2 | **5.1 / 6.8 / 9.3** |
| **B07 ownership 来回迁移** | 25.6 | 25.6 | **16.8**（−35%，吞吐 +50%） |
| **B08 false sharing（同 line）** | 14.7 | 14.8 | **10.3**（−31%，吞吐 0.070 → 0.103 ops/cycle） |
| B06 双核冷 miss | — | 不变 | 不变（不涉及替换和所有权迁移） |

B03 的 L2 hit 只从 15 降到 13（微基准里是 15 → 11）。原因是 B03 的 sweep 里大量 miss 和 victim 落在同一个 L2 set，GetS 会被 `active_set_conflict` 挡到 Put 完成（见 §1 的边界）。

## 5. 验证

- Python 回归（SVA 全开）65 项 + litmus 300 次 × 20 组；
- SV：全部块级 TB、子系统 TB 加 5 个 seed 的回归，39/39 个功能 bin；
- 组件级 formal 7 个目标全部通过（L1 控制器的 harness 直接覆盖了 txn 编号空间和 refill 规则的修改）；
- full-system、长随机压力、子系统级 SWMR formal：见第 6 节。

**同步修改的测试和检查器**（都是旧时序或旧结构的假设，不是 RTL bug）：

| 位置 | 旧假设 | 修改 |
|---|---|---|
| `tests/coherence/test_mshr_arbitration.py` | 替换一定经过 `REPLACE_REPLAY` 状态 | 脏 victim 保留这个白盒检查；干净 victim 改为检查"miss 在 Put 被接收之后才到达 Directory" |
| `dv/blocks/mesi_l1_controller/.../reset_and_protocol_error_cases.svh` | "从 beat 1 开始"和"单独一拍 beat 7 且无 LAST"属于畸形 refill | 改成新规则下仍然非法的形式：beat 1 → 3 跳拍；beat 0～6 合法、第 8 拍缺 LAST |
| `dv/blocks/dual_l1_mesi_cluster/.../interface_and_monitors.svh`、`shared_l2_directory_array` TB | `.*` 连接 | 补上新端口对应的信号（L2 TB 起始 beat 固定为 0） |
| Directory 块级 TB 和 3 个 formal harness | — | `owner_data_first_beat` 接 0，保持组件级原有行为，新功能在子系统级验证 |
| `tests/coherence/test_randomized.py` + `support.py` | 读请求拿到响应时，owner 的数据传输已经结束 | 新增 `_wait_l1_quiescent()`，检查 owner 数据前先等两个核的 FSM 都空闲 |
| `dv/sva/coherence_invariants_sva.sv`、`formal/coherence_subsystem_swmr_harness.sv` | Directory 的 commit 晚于旧 owner 失效 | TRACKED/OWNER 豁免正在被 snoop 的那一行（见 §3） |

## 6. 最终验证记录（最终 RTL）

| 验证项 | 结果 |
|---|---|
| Python 回归（SVA 全开）+ litmus 300 次 × 20 组 | 65/65 通过，0 次违例 |
| 长随机压力：标准 / 同 set 密集 | 20/20、20/20 |
| SV：全部块级 TB + 子系统 TB 加 5 个 seed 回归 | 通过，39/39 个功能 bin |
| full-system：smoke / mixed / stress / AXI | 8/8、4/4、280/280、3/3 |
| 组件级 formal（7 个目标） | 全部 PASS |
| 子系统级 SWMR formal（深度 40，含新的 TRACKED/OWNER 豁免） | PASS（abc bmc3，与回归并行，用时 2 小时 9 分） |
| benchmark v4 / trace replay | 见 §4 |
