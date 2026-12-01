# RTL 性能优化第四轮：owner 回写 critical-word-first + 放宽同 L2 set 阻挡（2026-11-27）

第三轮之后留下两个候选：GetM 请求 word 5 比 word 0 多 3 拍；B03 的 L2 hit（13 拍）比微基准（11 拍）慢。这一轮把两项都做了。另外，**这一轮的实测纠正了我在第三轮报告里对 ptrchase 的一个错误解释**，见第 3 节。

## 1. R4a：owner 回写从请求的 word 开始

第三轮之后，请求者的 grant 流从 critical word 开始，但 owner 的回写仍然从 beat 0 开始。请求者如果要 word 5，就得等 owner 写到第 5 拍。

**起始 beat 怎么来**：Directory 的 snoop 目标一定是 owner，请求者一定是另一个核（一个核不会 snoop 自己），而请求者在等 grant 期间，它的在途地址保持不变。所以子系统里直接取 `snoop_start_beat[c] = critical_word[!c]`；L2 victim 回收的 snoop 仍然用 0（engine 那条路径按顺序检查 beat）。cluster 在 snoop 握手时锁存这个值，L1 array 行读做 snoop 读时用它，做 PutM 淘汰读时用 0。

**改动**：
- `MesiL1Array`：行读从 `line_rd_start_beat` 开始回绕，LAST 按计数产生；
- `MesiL1Controller`：SNP_SEND_DATA 接受任意起始 beat，按模 8 递增，第 8 拍带 LAST；
- `SharedL2DirectoryArray`：行写同样改成"第一拍任意、模 8 递增、第 8 拍带 LAST"。内存 fill、PutM、victim snoop 这三种写入者仍然从 0 开始，同样兼容；
- `CoherentCacheSubsystem`：Directory 的"第一拍"脉冲改成按数据流的第一拍判断（`!owner_stream_active_q`），不再要求 beat 编号是 0；
- SVA：snoop data 的 LAST 改成按第 8 拍判断，新增 `a_snoop_data_no_repeat`，要求一行内 8 个 beat 各不相同、恰好覆盖整行。

## 2. R4b：放宽同 L2 set 阻挡（`DirectoryMshrBank`）

`active_set_conflict` 的存在理由是：L2 miss 的 refill 会在这个 set 里挑 victim 淘汰，可能正好挑中同 set 里另一个活跃上下文正在操作的那一行。新的放宽条件：活跃上下文是**干净的 Put（PutS/PutE）**，而且新请求**在 L2 里命中**。干净的 Put 只改写一个已有 L2 条目的 Directory 状态，不分配也不淘汰 way，也不写 L2 数据口；L2 命中的请求不会触发 refill，也就不会挑 victim。

- bank 为每个上下文记 `clean_put_q`，并新增 `lookup_hit` 输入。Directory 的请求 valid 被 `dir_lookup_available` 门控，所以 bank 看到请求时，L2 lookup 口查的一定是这个请求的地址；
- 之后如果有 L2 miss 落到同一个 set，它仍然会被挡住（lookup 不命中），不会有 refill 挑中 Put 那一行；
- 同一 line 的情况仍由 `duplicate_line` 单独处理；PutM（要写 L2 数据）不放宽；
- 块级 TB 和组件 formal 里 `lookup_hit` 接 0，保持组件级原有的行为。

## 3. 更正：ptrchase 的瓶颈不是同 set 阻挡

第三轮报告把 ptrchase 提升小归因于 `active_set_conflict`。这只是推测，没有实测验证过。R4b 落地后 ptrchase 的结果**完全没变**（IPC 0.0899，延迟 25.36），于是我在回放 ptrchase 时逐拍统计了各个状态机：

| 统计项（102525 拍） | 数值 | 含义 |
|---|---:|---|
| 共享 line engine 处于 GRANT_STREAM | 49162 拍（48%） | = 6146 次 grant × 8 拍；两个核的 grant 流全部串行挤在**一个 engine、一条 64 bit 通道**上 |
| 每核每次 miss 在 WAIT_GRANT 中 | 约 18 拍 | 主要在等另一个核的 grant 流 |
| 每核每次 miss 在 REFILL 中 | 8 拍 | 8 拍数据流 |
| Directory 请求被挡住 | 9704 拍，其中 9221 拍是 L2 lookup 口冲突 | 请求和 transfer/grant 共用同一个 lookup 口 |

**结论**：ptrchase 是**数据通路带宽受限**，瓶颈在共享的单个 grant engine 上。要改善它，需要 128 bit 数据通路（8 拍降到 4 拍）或者每个核各一个 grant engine。而 B03 和 B04 确实受同 set 阻挡影响，R4b 对它们是有效的（见第 4 节）。

## 4. 结果

### 4.1 微基准（`reports/perf/perf_ab.json`）

| 指标 | 第三轮后 | 第四轮后 |
|---|---:|---:|
| 所有权迁移 GetM，word 0 / 5 | 17 / 20 | **17 / 17** |
| 所有权迁移 GetS，word 0 / 5 | 9 / 12 | **9 / 9** |
| 替换型 L2 hit，word 0 / 3 / 7 | 11 / 11 / 11 | 11 / 11 / 11 |

### 4.2 benchmark v4（AMAT，单位 cycle）

| 工作负载 | 最初 | 第三轮后 | 第四轮后 |
|---|---:|---:|---:|
| B03 64 / 256 KiB（L2 hit） | 22 | 13 | **11** |
| B04 L1 同 set 5 行 | 25.8 | 15.4 | **13.8** |
| B07 ownership 来回迁移 / B08 false sharing | 25.6 / 14.7 | 16.8 / 10.3 | 16.8 / 10.3 |
| 其余工作负载 | — | — | 不变 |

B07 和 B08 不变，因为它们访问的都是 word 0，本来就是最优情况。R4a 的收益只体现在非 0 的 word 上。

### 4.3 真实负载（每核 IPC）

| Kernel | 最初 | 第三轮后 | 第四轮后 |
|---|---:|---:|---:|
| histogram | 0.187 | 0.228 | **0.235**（共享 bin 分散在各个 word 上，用得上 R4a） |
| matmul | 0.500 | 0.592 | 0.592 |
| stream | 0.308 | 0.356 | 0.356 |
| ptrchase | 0.080 | 0.090 | 0.090（数据通路带宽受限，见第 3 节） |

## 5. 验证

见第 6 节最终记录。**同步修改的测试和检查器**（都是"owner 数据从 beat 0 开始、按顺序到达"的旧假设）：

| 位置 | 修改 |
|---|---|
| `dv/monitors/snoop_data_monitor.py` | 按 beat 编号重组 owner 数据，接受回绕顺序 |
| `dv/blocks/mesi_l1_controller/.../reset_and_protocol_error_cases.svh` | "单独一拍 beat 7 且无 LAST"的 snoop 用例，改成 beat 0～6 合法、第 8 拍缺 LAST |
| `dv/sequences/cross_agent_sequences.py`、`tests/full_system/test_resource_aware_random.py`、`test_hit_under_miss_axi.py`、`test_owner_transfer_apb_cross.py` | beat 集合和数据按 beat 编号比较；LAST 按时间上的最后一拍检查，并要求只有一个 |
| cluster、L1 array 块级 TB（`.*` 连接） | 新端口固定为 0 |
| `tests/full_system/test_owner_transfer_apb_cross.py` | 这个测试要求 APB 采样落在远端 GetS 的生命周期之内，而原来的触发点是"看到 owner 的 snoop 响应"。重叠之后，请求者早于 owner 响应完成，这个触发点已经来不及了。改为在 snoop **被接收**时触发（snoop 计数器本来就在接收时加 1），原来那条严格的生命周期断言因此得以保留 |

另外，这一轮第一次把**整个 `tests/full_system` 目录**完整跑了一遍（之前各轮只跑了 smoke/mixed/stress 这几个 make 目标），又发现 4 个没被覆盖到的时序假设。它们很可能从第二轮起就已经失败，只是一直没被跑到：

| 位置 | 问题 | 修改 |
|---|---|---|
| `test_cross_agent_directed.py`（CR05）、`test_full_system_signoff.py`（APB 计数器 + 2 个复位用例） | 周期性 AR/AW 停顿已经撞不上提前了的请求 | AXI 模型新增 `force_aw_stall()`（和第二轮的 `force_ar_stall()` 对称），在关键请求之前主动制造停顿 |
| `dv/agents/axi4_backing_memory_agent.py` | 复位协程在同一拍里晚于模型的循环开头生效，复位导致的 VALID 撤销被误报为协议违例（原来 1 拍的停顿碰巧掩盖了这个问题） | 稳定性检查里再判断一次复位（AXI 规定复位期间 VALID 必须为低）；复位时清掉强制停顿的计数 |

## 6. 最终验证记录（最终 RTL）

| 验证项 | 结果 |
|---|---|
| Python 回归（SVA 全开）+ litmus 300 次 × 20 组 | 65/65 通过，0 次违例 |
| 长随机压力：标准 / 同 set 密集 | 20/20、20/20 |
| SV：全部块级 TB + 子系统 TB 加 5 个 seed 回归 | 通过（243 个 PASS），39/39 个功能 bin |
| 组件级 formal（7 个目标） | 全部 PASS |
| full-system stress | 280/280 |
| 整个 `tests/full_system` 目录 | 69 通过、1 跳过；`test_replay_closure` 失败，原因是 `git rev-parse HEAD`（本地目录不是 git 仓库，更新日志 11-25 已有记录，与本轮无关） |
| 子系统级 SWMR formal（深度 40） | PASS |
