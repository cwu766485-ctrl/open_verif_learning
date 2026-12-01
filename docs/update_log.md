# Update Log

所有记录按时间倒序，简要说明变更、发现的问题和修复思路。

## 2026-11-27（v1.2 候选，第五轮：去掉两处结构性短板）

- **R5a 每核独立 grant 读口**（`SharedL2DirectoryArray`、`CoherentCacheSubsystem`）：两个核的 data grant 不再串行挤在 `SharedLineEngine` 的一条 64 bit 通道上。ptrchase IPC 0.0899 → 0.1047，平均延迟 25.36 → 20.66；双核 stream 1.459 → 1.511 B/cycle。开发中引入过一个 grant valid/ready 条件不一致导致 grant 丢失的 bug，已修复并加断言。
- **R5b L1 secondary read miss**（`DualL1MesiCluster`、`MesiL1Controller` txn 编号）：primary 读 miss 在飞时，可以再接收一个不同 set 的读 miss。新增 `tests/coherence/test_mlp_ab.py`：32 个独立读 miss，流水发射 942 拍，阻塞发射 1465 拍，加速 1.56×；去掉 R5b 的参考构建为 1470 拍。新增 SVA `a_sec_*`。
- **SVA**：`a_grant_data_order`、`a_snoop_data_order` 去掉 `$past`，改成显式的期望 beat 寄存器，消除了紧挨着的数据流上的误报。
- **测试修复**：`test_dirty_l2_victim_snoops_live_modified_owner` 改为按 AXI ID 和 line 地址收集 victim beat（AXI ID 会被同 set 的另一次脏写回复用）；replay closure 在非 git 工作区记录 `source_sha="unknown"`。报告见 `docs/rtl_optimization_round5.md`。

## 2026-11-27（v1.2 候选，第四轮性能优化）

- **R4a owner 回写 critical-word-first**（`MesiL1Array`、`MesiL1Controller`、`SharedL2DirectoryArray`、`DualL1MesiCluster`、`CoherentCacheSubsystem`）：Directory snoop 的 owner 数据从请求者（另一个核）的 critical word 开始回绕；L1 行读、snoop 数据流和 L2 行写都接受任意起始 beat。GetM word0 / word5：17 / 20 → 17 / 17。
- **R4b 放宽同 L2 set 阻挡**（`DirectoryMshrBank`）：活跃上下文是干净的 Put、而且新请求 L2 命中时，不再串行化。B03 L2 hit 13 → 11，B04 15.4 → 13.8。
- **更正第三轮的结论**：ptrchase 不受同 set 阻挡限制。实测 profiling 显示它受限于共享 grant engine 的 64 bit 数据通路（engine 有 48% 的时间在传数据）。
- **验证契约同步**：Python snoop monitor、L1 控制器 TB、4 个 full-system 检查改成按 beat 编号比较、按时间判断 LAST；`test_owner_transfer_apb_cross` 的 APB 采样触发点从"看到 snoop 响应"改为"snoop 被接收"（计数器本来就在接收时计数），恢复了原有的严格生命周期断言。报告见 `docs/rtl_optimization_round4.md`。

## 2026-11-26（v1.2 候选，第三轮性能优化）

- **R3a 干净 victim 的 Put 移出关键路径**（`DualL1MesiCluster`、`MesiL1Controller`）：接收时就决定替换动作；本地失效和发 Put 并行；Put 被接收后立即重放 CPU 请求；grant 按 opcode 分流；替换和控制器的 txn 编号分别用高、低半区。
- **R3b critical-word-first**（`SharedL2DirectoryArray`、`CoherentCacheSubsystem`、`DualL1MesiCluster`、`MesiL1Controller`、`MesiL1Array`）：L2 行读从目标核的在途 word 开始回绕；L1 refill 接受任意起始 beat。
- **R3c owner→requester 重叠**（`DirectoryController`、`DirectoryMshrBank`、`CoherentCacheSubsystem`）：owner 第一拍写进 L2 后 Directory 就提前 commit 并发 grant，晚到的响应由 `late_rsp_q` 接收；grant 流按 `owner_beats_q` 直通。开发中修复了一个 `pending_targets_q` 提前清零导致的死锁（由 SV 子系统 TB 发现）。
- **结果**：benchmark v4 中 L2 hit 15 → 13，512 KiB 28 → 26，ownership 来回迁移 25.6 → 16.8，false sharing 14.8 → 10.3，读写混合 50/50 12.2 → 9.3；微基准中 L2 hit 各 word 都是 11 拍；histogram IPC 0.206 → 0.228。报告见 `docs/rtl_optimization_round3.md`。

## 2026-11-26（v1.2 候选，第二轮性能优化）

- **先测瓶颈。** 新增 `tests/coherence/test_perf_ab.py`（结果写入 `reports/perf/perf_ab.json`），并用 monitor 引脚做逐拍阶段追踪：L2 miss 中同一行串行搬运三次（内存 → MSHR、MSHR → L2、L2 → L1，各 8 拍），响应要等整行写完；替换型 L2 hit 中，干净 victim 的 Put 往返占 8 拍。
- **O3 直通发射**（`DualL1MesiCluster`）：hit 和空闲 way 的 miss 在接收当拍直接送进控制器，不再经过 `REPLACE_REPLAY`。
- **O1a L2 fill 直通**（`MemoryRefillMshrBank`、`L2LineWriteArbiter`、`CoherentCacheSubsystem`）：第 0 拍数据到达就开始写 L2，逐拍跟随。
- **O1b L1 early restart**（`DualL1MesiCluster`）：读 miss 的目标 word 写进 array 时就回给 CPU，控制器之后的那次响应在内部吃掉。
- **结果。** benchmark v4：L2 hit 22 → 15，512 KiB 42 → 28（1.455 → 1.778 B/cycle），热 L1 吞吐 0.25 → 0.33 ops/cycle，双核加速比（内存延迟 100）1.81× → 1.89×；真实负载 IPC +10～18%。报告见 `docs/rtl_optimization_round2.md`。
- **验证契约同步。** 7 处测试、检查器或激励带有"响应即提交"或固定时序的旧假设，已修改并逐条记录在报告 §5；另外补注册了一个历史遗留未登记的覆盖率 bin（`mshr_bank.offer_lock_write_grant`）。

## 2026-11-26（v1.2 候选）

- **Litmus 框架。** 新增 `dv/sequences/litmus.py` 与 `tests/coherence/test_litmus_suite.py`：10 个两线程测试 × 阻塞/流水发射，随机 MESI 初态、偏移、指令间隔、内存延迟，失败时打印可重放 plan。原理见 `docs/litmus.md`。300 次 × 20 组 0 违例。
- **修复 RTL bug 4（`DualL1MesiCluster`）。** hit-under-miss 旁路可越过在途 store：同 line 读到旧值（CoWR 违例）且消费旁路响应时误提交 store 数据，array 报错挂死。旁路限定为"在途为读 miss 且不同 line"；store 数据只在控制器自身握手时提交。
- **修复 RTL bug 5（`DualL1MesiCluster`，v1.0.1 已存在）。** S 态 store 命中时 `allocation_way_q` 记录替换指针而非命中 way；stale Upgrade 转 DataM refill 时在满 set 中写向被占用的 way，`refill_ready` 永久为 0。改为命中时分配命中 way。两个定向回归 `tests/coherence/test_litmus_regressions.py` 在修复前 RTL 上失败、修复后通过（已用旧 RTL 单独构建验证）。
- **SVA。** 新增 `dv/sva/`（全局 SWMR/inclusion/Directory 追踪/owner 不变量，Directory/L1/AXI/APB 协议断言与 cover），`make coherence_python_build_sva` 以 bind + Verilator `--assert` 构建；60 个回归全部通过。断言发现 Directory snoop 为"可撤回 offer"（有意的死锁规避），记为设计评审项。
- **Formal。** `CoherentCacheSubsystem`/`DualL1MesiCluster` 新增 `L1_SETS`/`L2_SETS` 参数（默认值不变）；新增 `formal/coherence_subsystem_swmr.sby`（缩小几何的系统级不变量有界证明）与 `formal/axi4_adapter.sby`（AXI4 合规 + 写数据端到端完整性）。`SharedL2DirectoryArray` 复位循环由阻塞赋值改为非阻塞赋值（混用阻塞/非阻塞赋值无法被 yosys-slang 与综合工具接受，仿真行为不变）。
- **真实负载。** `tools/rv64_iss.py`（RV64IM ISS）+ `workloads/`（stream/matmul/ptrchase/histogram）+ `dv/sequences/trace_replay.py`：每核按 trace 回放，load 值与 ISS 比对。结果写入 `reports/workloads/trace_replay.json`。
- **文档与仓库整理。** 新增 `docs/PROJECT_SUMMARY.md`、`docs/interview_deep_dive.md`、`docs/upgrade_plan.md`；过程性文档移到 `docs/archive/verification_process/`，根目录的一次性脚本和 demo PDF 移到 `docs/archive/legacy/`；`.gitignore` 放行新源码目录。

## 2026-11-25

- **接通 Python/Toffee 链路的 RTL Code Coverage。** 问题：Picker 已用 `-c` 插桩，但 `ToffeeRequest.create_dut` 在未传 `--toffee-report` 时忽略 `coverage_filename`，所有 DUT 写同一个默认 `V<top>_coverage.dat`，后一个覆盖前一个，Makefile 也从未收集。修复：新增 `dv/coverage/code_coverage_capture.py`，在 `RTL_CODE_COV_DIR` 设置时为每个 DUT 实例调用 `SetCoverage()` 写独立 raw 文件并登记 `expected.txt`；实测同进程内各 DUT 实例计数独立、不累加。新增 `dv/coverage/python_code_coverage.py` 合并、过滤为产品 RTL、生成 LCOV/HTML/summary，并在缺失 raw 文件时失败。新增 `make coherence_python_code_coverage`、`coherence_axi_python_code_coverage`、`coherence_full_system_code_coverage`、`coherence_python_code_coverage_all`，功能覆盖/trace 副产物重定向到 `reports/python_code_coverage/<dataset>/side_outputs/`，不覆盖正式证据。三个 Wrapper Top 各为独立 Dataset，不与 SV Testbench Dataset 相加。
- **首轮结果（初步）。** `coherent_python` 37/37 raw：line 908/1058、branch 466/556、FSM state 34/54、FSM arc 9/48；`line_axi_python` 3/3 raw：line 51/51、branch 62/68；`coherent_axi_python` 70/70 raw：line 987/1137、branch 540/632。与 SV main top 按相对层次匹配后，`coherent_python` 命中了 SV main 为 0 的 13 个 branch、4 个 FSM state、3 个 FSM arc。运行期间同目录有另一会话在修改 RTL/测试，且本目录不是 git 仓库，结果未绑定 SHA，需在静止且已提交的源码上重跑后才能作为证据。`test_replay_closure.py::test_controlled_failure_replay_and_legal_prelude_minimization` 因 `git rev-parse HEAD` 在非 git 目录失败，与本改动无关（未开启采集时同样失败）。

## 2026-11-04

- **闭环配对 Miss 顺序、同 Set 重复替换和 refill MSHR 生命周期。** 新增独立 `MshrLifecycleChecker`，仅使用 handshake Monitor 事件和 CPU 返回值关联 MSHR slot/AXI ID、Line 地址、8 拍 R burst、8 拍 L2 refill、Directory grant 和最终 CPU 响应；新增同 Set 的反序配对冷 Miss 和两轮配对替换场景。首轮测试发现同 Set interlock 会串行执行两笔 Miss，并在 burst 完成后复用相同 AXI ID；Checker 原先只按 ID 聚合，错误把两条 Line 的 16 个 R beat 当作一次 burst。改为按 `ID + Line` 区分 burst，并检查从 Directory 接收到 CPU 返回的时序。完整 `make coherence_full_system_coverage` 通过：45 passed、1 条条件性 Trace Replay 跳过；Required Functional 42/42、Cross 20/20。仅为 DV/文档/覆盖报告变更，RTL 功能和接口未改。

## 2026-11-03

- **配对访问下的脏 L2 victim Checker。** 新增双核并发场景：一个 Core 命中已有行，另一个 Core 冷 miss 到同一已满 L2 Set，并让参考模型预测的 victim 由 M Owner 持有。Checker 按实际接受顺序更新独立模型（Miss 取 Directory 握手，Hit 取 CPU 握手），再核对 victim、Directory、Snoop、8 拍 Owner 数据、AXI 写回和两个 CPU 返回值。初次失败定位到 Toffee 调度下被动 Monitor 会漏掉快速命中请求的短握手脉冲；Hit 使用 Driver 已采样的握手时刻，Miss 仍要求 Directory Monitor 观察到接受事件。定向用例和完整覆盖回归通过：43 passed、1 条条件性 Trace Replay 跳过，Required Functional 39/39、Cross 17/17。该证据仅覆盖此 hit+miss 组合，不代表 paired miss/miss 或所有 MSHR 生命周期已闭环。

- **验证缺口收敛：APB Counter Wrap。** `CachePerformanceCsr` 的六个 32-bit 计数器按模 `2^32` 回绕，原有测试未触及边界。新增 Block 边界场景：测试平台将计数器 Q 值置于最大值附近，再经真实事件输入递增，并通过 APB 检查回绕读数；测试后复位恢复基线。产品 RTL 与接口未修改。
- **修复并验证 Dirty Owner Inclusive Victim 场景。** 新增系统级场景：Core0 将目标行持有为 M，随后通过同 L2 Set 填充触发该行驱逐；Checker 比较独立模型预测的 victim/Directory、Core0 反失效、8 拍 Owner 数据、AXI AW/W/B 与 backing memory，并检查随后重新读取。首次失败暴露的是 Test 对“L2 阵列 dirty 位”的误读：最新数据仍在 M 态 L1 Owner 时，L2 阵列自身 dirty 可以为 0。
- **修正 L2 victim 灰盒监视器字段解码。** Wrapper 暴露的是单个共享 victim 的标量地址、Directory 状态、Owner ID/dirty，以及两核 Sharer bitmap；原监视器错误地按 Core 拆分标量字段。改为按真实字段宽度记录，避免把核号误记为 victim 槽号。
- **扩展独立 L2 Replacement Checker。** Reference Model 记录每次独立预测的 L2 victim、Directory 状态、Sharer/Owner 和原 L1 MESI 状态；Full-System Env 核对 RTL victim、所有驻留副本反失效；U Owner eviction 还核对整行数据和 AXI 写回。Clean 与 Dirty Owner 两个 directed test 通过。
- **扩展 Reset × Stall 定向验证。** 新增复位分别发生在 AXI ARREADY 停顿、AXI RVALID 间隙、AWREADY 停顿、WREADY 停顿、CPU 响应 READY 低和 MMIO 请求 READY 低期间。6 个用例全部通过，并检查 reset epoch、旧事务取消、无陈旧响应及可恢复场景。AXI RREADY/BREADY 在集成顶层固定可接收，APB PREADY 立即响应，不将它们报告为可施加的顶层反压。
- **Reset × Stall 覆盖闭环。** 将上述 6 个实际可施加的 Reset/停顿组合加入稳定 Required Cross Bin，并在每个用例的协议、取消和恢复检查通过后采样；完整 Full-System 覆盖回归再次通过，Required Functional 38/38、Cross 16/16。没有为顶层无法施加的 AXI RREADY/BREADY 或 APB PREADY 停顿新增 Bin。
- **收敛状态。** `make coherence_bus_blocks` PASS；`make coherence_full_system_stress` 的 60 个 seeded 场景 PASS；完整 `make coherence_full_system_coverage` 为 42 passed、1 conditional replay skipped，Required Functional 38/38、Cross 16/16。完整 `make COHERENCE_JOBS=2 coherence_verify` 本地运行到 Benchmark v4 并通过，包含 Block、Formal、集成回归、Python/AXI、Stress、Mutation 和 Benchmark 目标。运行仍有 Verilator empty-pin / unused-signal warnings，不表示 lint 无警告。对应 GitHub Actions 尚未核验。
