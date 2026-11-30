# 面试深挖题库（自测用）

当前验证基线为 `codex/v1.3-coverage-closure`。覆盖率门禁仍为 `OPEN`，权威 RTL 点矩阵为 `74,831` 点，其中 `43,074` 点命中、`31,757` 点零计数、批准豁免 `0`。题目中的历史周期和旧版本结果应以对应报告的 source SHA 为准，不能直接当作当前门禁统计。

规则：每道题都要能**不看文档**讲出来，并能指到 RTL 里的具体位置。讲不清的题，先回去读代码，再在仿真里跑一遍对应的测试。答案只写要点，细节以代码为准。

## A. 架构与协议

**A1. 一次 L1 read miss（L2 hit）从头到尾经过哪些模块？每一步大约几拍？**
`DualL1MesiCluster`（lookup、REPLACE_REPLAY）→ `MesiL1Controller`（SEND_REQ）→ `CoherenceRequestArbiter` → `DirectoryMshrBank`（L2 lookup，分配 MSHR）→ commit + Grant → `SharedLineEngine`（GRANT_READ + 8 拍 GRANT_STREAM）→ L1 refill → META_WRITE → CPU_RESP。合计约 22 拍，拆解见 `docs/upgrade_plan.md` §2.1。

**A2. GetS 命中 owner 是 E/M 的 line 时会发生什么？**
Directory 向 owner 发 SNOOP_READ → owner 降为 S；如果是脏数据，就带上数据（`SNOOP_RSP_DATA`）→ 数据经 `L2LineWriteArbiter` 写入 L2 → Directory commit S，sharers=11 → engine 从 L2 读出整行，Grant DataS 给请求者。注意数据**绕经 L2**，没有像 CHI 的 DCT 那样直传。

**A3. 为什么 S 态的 store 要发 Upgrade，而不是 GetM？如果 Upgrade 期间自己的副本被 INV 掉了怎么办？**
Upgrade 不需要搬运数据。如果被 INV 掉了，就成了 stale Upgrade：Directory 发现请求者已经不在 sharer 里，直接改回 DataM grant，L1 走 refill。这正是 bug 5 的场景。追问点：refill 往哪个 way 写？答案是命中时记录的那个 way（`allocation_way_q <= lookup_hit ? lookup_way : ...`）。

**A4. Inclusive L2 淘汰一个 L1 里还有副本的 line，流程是什么？**
`SharedLineEngine` 进入 VICTIM_SNOOP_SEND/WAIT，先对 sharer 或 owner 发 INV（脏数据要带回）→ VICTIM_CLEAR_DIR → 如果脏，就写回内存（VICTIM_WRITE_*）→ invalidate L2 条目。必须**先 INV 掉 L1、再清 L2**，否则 inclusion 不变量会被破坏（`a_inclusion` 检查的就是这一条）。

**A5. 4 个 Directory MSHR 为什么不能带来 4 个 CPU miss 的并行？**
每个核最多只有 2 个读 miss 在飞（第五轮加了 secondary read miss），store miss 仍然是阻塞的；同 set 冲突会互锁；L2 写口和 victim 读口是共享资源。4 个 MSHR 主要是让两个核的请求，以及 Put 和 refill 能互相重叠。

**A6. 同一个 line 上的两个请求在 Directory 里怎么串行化？** 看 `DirectoryMshrBank` 中同 line / 同 set 的匹配逻辑（`line_addr_q[i][6 +: L2_SET_INDEX_WIDTH]`）。bug 1 就是这里的准入时序问题。

## B. 握手与死锁

**B1. ready/valid 的基本规则是什么？本项目在哪里违反了，为什么可以接受？**
valid 一旦拉高，必须保持 valid 和 payload 不变，直到握手完成。Directory snoop 是**可撤回的**（`dir_snoop_issue_enable`），目的是让同 line 的 PutM 先排空、避免死锁；L1 只组合地看 valid，没有副作用。这是 SVA 发现的，详见 `docs/bug_case_studies.md` 的设计说明。

**B2. bug 2 为什么会丢事务？** 上游 valid 和下游 ready 用的是不同的条件，结果一端认为握手发生了、另一端认为没有。修复：用同一个准入条件同时生成 valid 和 ready，并加断言"L1 接收了的 snoop，Directory 也必须接收了"。

**B3. 讲一下 bug 3 的死锁环。** 同 set 下：替换流程在等自己的 PutM 完成，PutM 在等 line engine，engine 又被一个 owner-data snoop 占着，而这个 snoop 在等正忙于替换的 L1 响应。修复：在 snoop 还没被接收的窗口内，允许同 line 的 PutM 先走。

**B4. bug 5 为什么 190 次迭代才出现？换你会怎么更快抓到？** 需要同时满足三个条件：set 已满，两个 Upgrade 竞争，替换指针 ≠ 命中 way。更快的办法：在测试开始时先把 set 填满（定向回归就是这么做的）；或者在 formal 里把 L1 缩到 1 个 set（L1_SETS 参数化已经支持）。

## C. 验证方法

**C1. Coherence 和 consistency 的区别？你的 litmus 怎么区分这两者？** 见 `docs/litmus.md` §3。一句话：Co* 测单地址，任何模型下都禁止；MP/SB 等测跨地址顺序，取决于 LSU 的发射策略。框架里每个测试都标注了需要哪种重排（`allowed_by`），断言规则是"只有当前模式允许的重排才可以出现"。

**C2. 为什么 pipelined 模式下 MP 理论上允许违例，实际却没观察到？** 写者的 store 要先 INV 掉读者的副本才能完成；bypass 只能读到当时仍然有效的值。要观察到违例，读者的 GetS 必须在 L1 接收之后、到达 Directory 之前被延迟足够久。

**C3. SWMR 断言怎么写？为什么 TRACKED/OWNER 要排除正在替换的 line？** 双重循环比较两个 L1 中同 set、同 tag 的条目，只要一边是 E/M、另一边是 valid 就报错。Put 可能先被 Directory commit，L1 之后才清掉 way，这中间有一个合法的窗口。但 SWMR 和 inclusion 没有任何例外。

**C4. 子系统级 formal 为什么要缩小几何？深度怎么选？** 原始规模有 2.6 M bit 的数组，求解器不可能处理；所以 L1/L2 各缩到 2 个 set，地址也限制成 4 个 line。深度用 cover 来标定：两核同时有 Directory 事务在第 8 拍就可达，hit-under-miss 旁路要第 40 拍，双核共享 S 态要 40 拍以上，所以这部分由仿真 SVA 兜底。**有界证明只说明"深度 N 以内没有反例"。**

**C5. AXI formal 里的写数据完整性怎么证？** 复位时锁存一个符号化的 (ID, beat)，记录 line 侧这个 beat 的数据，然后在 W 通道上按 AW 顺序找到同一个 burst 的同一个 beat 进行比对。注意：yosys-slang 不支持 `(* anyconst *)`，第一版就因为这个得到了一个假反例。

**C6. trace replay 里的 load 值为什么可以和 ISS 比对？哪些不能比？** 私有数据和只读共享数据的值与交织顺序无关，可以比；被写的共享 line（histogram 的 bins）的值依赖交织顺序，不比，只检查协议的健康状态。没有原子指令时，lost update 是合法行为。

**C7. 怎么证明你的回归测试确实能抓到 bug？** 把修复前的 RTL 单独编译一份，在上面跑新加的回归测试，必须失败（bug 4 报 protocol error 0x100，bug 5 超时），换成修复后的 RTL 再跑必须通过。另外 checker 故障注入 9/9，RTL mutation 2/2。

## D. 性能与 PPA

**D1. L2 hit 原来 22 拍，你是怎么优化的？** 先做逐拍追踪，而不是凭估算下手。追踪发现 L2 miss 里同一行被串行搬了三次，而且要等整行写完才回响应。于是做了三项：O3 直通发射（L1 hit 吞吐 +31%）、L2 fill 直通（L2 miss −7 拍）、L1 early restart（word0 的 L2 hit 23 → 15）。B03 的 AMAT 从 22/42 降到 15/28。下一步是把 Put 移出关键路径，因为替换型 L2 hit 15 拍里有 8 拍花在 Put 往返上。见 `docs/rtl_optimization_round2.md`。

**D1c. 怎么把 Put 移出关键路径而不死锁？** 直接重叠会形成一个环：refill 等 victim 失效，失效等 PutAck，PutAck 被写不进去的 data grant 堵在同一条 grant 通道上。解法是干净 victim 先本地失效（L2 有完整副本，本地丢掉不会丢数据），再和 Put 并行；refill 的 way 已经空了，环就不存在了。另外两个必须同时改的点：grant 按 opcode 分流，txn 编号空间分开（Directory 按 (src, txn) 匹配 commit）。

**D1d. owner→requester 重叠为什么不让 owner 先发响应？** 一是 L2 victim 回收路径要求数据完整之后才能收到响应；二是 owner 在 READ_LINE 时才知道这一行还在不在（可能刚被 PutM 淘汰）。改用"第一拍数据已经写进 L2"作为触发条件，这时读一定已经成功。代价是 Directory 提前 commit 后会有一个追踪窗口：旧 owner 还持有有效副本，但 Directory 已经不再记录它。安全的原因是这一行在旧 owner 里被 snoop FSM 锁住，在 Directory 里被活跃的上下文串行化。SVA `a_dir_tracks_copy` 第一次运行就报出了这个窗口，不变量据此增加了豁免。

**D1e. 第三轮开发中抓到了什么 bug？** 提前继续时把 `pending_targets_q` 清零了，`snoop_target_id` 因此变成 core1，写口仲裁器转去等错误的核，owner 卡在第 1 拍，形成死锁。SV 子系统 TB 的超时检查抓到了它，我在 TB 里加了状态诊断打印，一次就定位到了。

**D1f. ptrchase 为什么优化了几轮都几乎不动？** 我一开始猜是同 L2 set 阻挡，放宽之后它完全没变，说明猜错了。逐拍 profiling 后发现：共享的 line engine 有 48% 的时间在 GRANT_STREAM，两个核的 grant 流全部串行挤在一条 64 bit 通道上，每次 miss 在 WAIT_GRANT 里平均要等 18 拍。所以它是数据通路带宽受限。第五轮给每个核加了独立的 L2 grant 读口，ptrchase IPC 0.090 → 0.105，平均延迟 25.4 → 20.7 拍。这个例子说明优化之前要先测，而且一个改动对一个负载有效（同 set 放宽让 B03 从 13 降到 11），不代表对另一个负载也有效。

**D1g. secondary miss 为什么只做读、而且要求不同 set？** 读 miss 之间只会产生不同 line 的 R→R 乱序，litmus 流水模式本来就允许；store miss 要做 merge 和 forwarding，搞错就是 bug 4 那样的 W→R 乱序，所以放到下一阶段，并且先写 CoWR 断言。要求不同 set，是为了不处理两个 refill 抢同一个 victim way 的问题。怎么证明收益确实来自 MSHR？我用同一份 RTL 去掉 R5b 做了参考构建：流水发射 1470 拍，和阻塞发射一样；加上 R5b 以后是 942 拍。

**D1h. 每核 grant 读口开发时出过什么 bug？** Directory 侧的 `grant_ready` 已经改成"目标核的 grant 读口空闲"，L1 侧的 `grant_valid` 却还沿用旧 engine 的条件。Directory 以为 grant 已经被接收，L1 却没看到 valid，grant 就丢了，ptrchase 卡死。修复是两边用同一个条件，并加一条断言：Directory 握手的那一拍，对应的 L1 也必须握手。

**D1b. early restart 改了 RTL，为什么还要改 7 处测试？** 它把"响应时刻"和"MESI 状态提交时刻"拆开了。数据在 Directory commit 时就已经确定，所以系统层面没有问题；但所有"拿到响应就检查状态"的检查器都隐含了一个时序假设，被打破之后就会误报。这说明性能优化本身就会改变验证契约。

**D2. ptrchase 的 L1 命中率为什么是 0？** 1024 个节点 × 64 B = 64 KiB 的循环链表，是 L1 容量的 2 倍，按固定顺序循环访问，替换策略被完全抖空。依赖链上加 MSHR 也没用，只能靠降低延迟（O1/O2）。

**D3. False sharing 为什么差了 7 倍？** 同一个 line 在两个 L1 之间反复 GetM/INV，每次写都要走一次完整的 ownership 迁移（snoop + 数据绕经 L2）。

**D4. 综合前要改什么？** 数组目前是 flop 加组合读，要改成同步 SRAM。L2 数据用 8 个 4096×64，正好每个 way 一个宏；L1 数据可以做 tag-first 访问（hit 变成 3 拍），或者用 4 个并行宏。单口 SRAM 需要端口仲裁。详见 `docs/upgrade_plan.md` §3。

## E. 自我检查清单

- [ ] 能画出 A1 的完整时序图，并标出每个模块的状态机状态
- [ ] 能手推 bug 4 的最小复现（c0～c5 每一拍发生了什么）
- [ ] 能解释 `hit_under_miss_ready` 里每一个条件存在的理由
- [ ] 能解释 `dir_xfer_start_ready` 里 PutM 特例的理由（bug 3）
- [ ] 能在白板上写出 MP、SB、IRIW 和它们各自的禁止结果
- [ ] 能说出 3 个"有意简化"和 3 个"下一步要做的"
