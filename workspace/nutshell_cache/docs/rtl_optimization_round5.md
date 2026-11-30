# RTL 优化第五轮：每核独立 grant 数据通路 + L1 secondary miss（2026-11-27）

第四轮之后，设计上还有两处结构性短板：

1. **L1 是 blocking 的**：每个核同一时间最多一个 miss 在飞，Directory 的 4 个 MSHR 用不满；
2. **grant 数据通路是共享的**：两个核的 grant 流串行挤在 `SharedLineEngine` 一条 64 bit 通道上，ptrchase 期间 engine 有 48% 的时间在 GRANT_STREAM（第四轮第 3 节的 profiling）。

这一轮先把这两处修掉，再进入验证收敛和 SpyGlass。

## 1. R5a：每核独立的 grant 读口

**改动**
- `SharedL2DirectoryArray` 新增两个 per-core grant 读口：`gnt_rd_*`（发起，带 `start_beat`）和 `gnt_data_*`（8 拍数据流）。每个读口有自己的 `busy/set/way/beat/count` 寄存器，可以从任意 beat 开始回绕，第 8 拍带 LAST。
- `CoherentCacheSubsystem`：Directory 的 data grant 在握手那一拍直接启动目标核的 grant 读口，起始 beat 取该核的 critical word。`SharedLineEngine` 的 `dir_grant_valid` 接 0，共享行读口只剩 L2 victim 读用。
- 握手条件：`dir_grant_ready = grant_ready_core[dst] && (!has_data || gnt_rd_ready[dst])`。

**开发中引入并修掉的 bug**：`grant_valid_core[dst]` 一开始还沿用旧 engine 的条件，和 `dir_grant_ready` 不一致。Directory 认为 grant 已经被接收，L1 却没有看到 valid，grant 就丢了，ptrchase 卡死。修复方法是让两边使用同一个条件，并加了一条即时断言："Directory grant 握手了，但对应的 L1 grant 没握手"。

**SRAM 化的注意事项**：现在 L2 数据阵列是寄存器阵列，两个 grant 读口加一个 victim 读口可以同时组合读。换成 SRAM macro 以后，需要按 way 或按 bank 拆分阵列，并在两个口读同一个 bank 时加仲裁；否则就得用多读口 SRAM，面积代价很高。这一项会在综合前和 SRAM 映射一起做。

## 2. R5b：L1 secondary read miss（miss-under-miss）

每个核在原有控制器（primary miss）之外，再加一个只处理读 miss 的 secondary 通路，状态机为 `SEC_IDLE → SEND → WAIT_GRANT → REFILL → COMMIT`。

**准入条件**（全部满足才接收）：
- primary 是一个读 miss，并且处在 SEND_REQ 或 WAIT_GRANT；
- 新请求是读、L1 miss、和 primary 不在同一个 L1 set，并且目标 set 有空闲 way；
- 当前没有 replace、replay、snoop 在进行，也没有待返回的 hit/early 响应。

**资源共享**：Directory 请求通道、meta 写口和 commit 通道的优先级都是 replace > primary > secondary。grant 和 grant data 按 txn 路由。txn 编号空间拆成三段：primary 用 `00x`，secondary 用 `01x`，replace 用 `1xx`。Directory 按 (src, txn) 匹配，三段之间不会冲突。

**范围限制**（有意为之）：
- 只支持读 miss。store miss 进 MSHR 需要做 store merge 和 store→load forwarding，第一阶段先不做，避免重演 bug 案例 4 那类 W→R 乱序；
- 每核最多两个 miss 在飞（primary 一个，secondary 一个）；secondary 在忙的时候，所有新请求（包括 hit-under-miss）都会被挡住；
- secondary 和 primary 必须在不同的 L1 set，这样不用处理两个 refill 抢同一个 victim way 的问题；
- 两个读 miss 的响应可能乱序返回，用 `cpu_resp_txn_id` 区分。这只是不同 line 之间的 R→R 乱序，litmus 流水模式本来就允许这种乱序（见 `docs/litmus.md`）。

**新增 SVA**（`dv/sva/l1_cluster_sva.sv`）：`a_sec_read_only`、`a_sec_different_line`、`a_sec_single`，以及 cover `c_sec_miss`。

## 3. SVA 改写：去掉 `$past`

`a_grant_data_order` 和 `a_snoop_data_order` 原来用 `$past(beat_idx) + 1` 判断 beat 连续。R5a 之后 grant 流可以和前一行的最后一拍紧挨着，Verilator 在这种情况下给出了"beat 2 after 0"的误报，原因是 `$past` 的采样时刻和握手不对齐。现在改成显式寄存器：握手时记下"下一拍应该是几"（`gexp_*`、`sexp_*`），valid 时直接比较。这样写不依赖仿真器对 `$past` 的实现，换到 VCS 或 Jasper 上语义也一样。

## 4. 结果

### 4.1 MLP 微基准（新增 `tests/coherence/test_mlp_ab.py`）

单核向 32 个不同 L1 set 发冷读 miss，memory delay 20 拍。

| 配置 | 阻塞发射 | 流水发射（最多 2 个在飞） | 加速比 |
|---|---:|---:|---:|
| 无 secondary MSHR（同一 RTL 去掉 R5b 的参考构建） | 1465 拍 | 1470 拍 | 1.00× |
| **R5b** | 1465 拍 | **942 拍** | **1.56×** |

参考构建证明：加速确实来自 miss-under-miss，而不是驱动方式的差别。没有 MSHR 时，流水发射和阻塞发射一样快。

### 4.2 微基准和真实负载

| 指标 | 第四轮后 | 第五轮后 |
|---|---:|---:|
| 双核独立 stream（B/cycle） | 1.459 | **1.511** |
| ptrchase IPC（每核） | 0.0899 | **0.1047** |
| ptrchase 平均访问延迟（cycle） | 25.36 | **20.66** |
| ptrchase 总周期 | 102526 | **88086** |
| matmul / stream / histogram IPC | 0.592 / 0.356 / 0.235 | 不变 |

ptrchase 的收益全部来自 R5a：两个核的 grant 流不再串行等待同一个 engine。R5b 对它没有帮助，因为指针追逐的每一次 load 都依赖上一次 load 的结果，不存在可以并行的独立 miss。

### 4.3 benchmark v4

24 行结果和第四轮完全相同（B03 11、B04 13.8、B07 16.8、B08 10.3）。v4 的 LSU agent 是阻塞发射，并且每个核只访问一条流，所以 R5b 的收益在 v4 里体现不出来。这也是要单独写 `test_mlp_ab` 的原因。

## 5. 验证

| 流程 | 结果 |
|---|---|
| Python/Toffee 回归 + litmus（300 次 × 10 测试 × 2 模式） | 66 passed，0 违例 |
| coherence stress / dense-set stress | 20/20 × 2 |
| SV 模块 + 总线块 + 子系统回归 | 全部通过，功能覆盖 39/39 bins |
| 组件 formal（Directory、MSHR bank、L1 控制器等） | 全部 PASS |
| full-system stress | 280 passed |
| `tests/full_system` 全目录 | 70 passed，1 skipped（修了 2 处测试问题，见下） |
| 子系统 SWMR BMC（depth 40，abc bmc3） | PASS，无反例；耗时 3 小时 18 分钟（第四轮约 19 分钟，新增状态让后几步的求解时间成倍增长） |

**full-system 全目录里修的两个测试问题**（都不是 RTL bug）：
1. `test_dirty_l2_victim_snoops_live_modified_owner`：测试只按 AXI txn_id 收集 victim 写回的 beat。末尾重新读 target 时，同一个 L2 set 里的另一条脏行被淘汰，也用 AXI ID 1 写回，于是收集到了 16 个 beat，event ref ID 重复。现在改成同时按 line 地址匹配。
2. `test_replay_closure`：worker 用 `git rev-parse HEAD`（`check=True`）记录源码版本，而当前工作区不是 git 仓库。改成和 `conftest.py` 一样，取不到时记为 `"unknown"`。

**流程上的教训**：SV 回归的 Makefile 目标会执行 `rm -f reports/coherence/*.log`，和 benchmark v4 并行跑时，把 benchmark 正在写的日志删掉了，导致收集脚本报"missing log"。结果本身没有问题，已经从运行日志恢复。以后这两个目标不要并行跑。

## 6. 现在还剩什么

- **SRAM 化**：见第 1 节。这是综合之前必须做的；
- **MSHR 第二阶段**：store miss 进 MSHR（store merge 和 forwarding），并允许同 set 的 secondary。做之前要先写 CoWR/CoWW 的断言；
- **128 bit 数据通路**：进一步降低每次 refill 的 8 拍占用，等综合有了时序数据以后再权衡。
