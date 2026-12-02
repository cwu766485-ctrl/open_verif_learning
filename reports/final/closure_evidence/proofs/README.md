# 证明范围

所有时序归纳自同步复位检查可达不变量。组合检查覆盖其声明的布尔条件。日志记录实际归纳成功步及工具版本。

| 证明 | 配置与结论 |
| --- | --- |
| axi_constants | AXI line adapter 常量字段及 AR/AW 64B 地址对齐。组合 SAT。 |
| axi_response_ready | 子系统两个内部 ready 均连接到 !reset。组合证明集成 RREADY 与有效完成写事务的 BREADY。提前 B 不在该结论内。 |
| bank_alignment_proof | 四 Context、2 位 Context ID。复位后 20 条内部地址总线及四条输出地址低六位为零。集成配置同为四 Context、2 位 ID 和 9 位 L2 set。 |
| directory_snoop_target_proof | 双核 Directory 的合法状态和单播 snoop 目标。覆盖 Bank 中四个 default 行及二次目标分支。 |
| directory_resume_bits | Directory 恢复寄存器在复位后仅取 START_XFER 或 COMMIT。编码 bit 1、3 恒为零，bit 0 在复位后恒为一。 |
| l1_cluster_state_encoding | 双核替换 FSM 在复位后不进入已合并的 REPLACE_CHECK 或旧的 REPLACE_EARLY_INV。Secondary FSM 仅取 0 至 5。子模块的输出在证明中可任意变化，以覆盖所有合法子模块行为。 |
| mmio_state_encoding | MMIO Router 同步复位后的三个状态保持合法，编码 3 的 default 恢复仅属于非法编码诊断。 |
| transfer_enum | Directory 传输类型仅写入 00 或 01。已复位寄存器和直接路由的最高位为零。 |
| engine_grant_tieoff | Integrated Shared Line Engine 的 grant-valid 接地。接线单独核对，归纳证明 grant 状态和寄存器保持不可达或清零。独立 Engine 测试不使用该约束。 |
| primary_id_width | 4 位 txn 的 L1 primary 使用低两位。计数器、保留 ID 和对应请求、响应口的高两位为零。 |
| mmio_window | 复位后输出地址 bit 31 为零，有效请求地址在 0x30000000 至 0x7fffffff，Size 固定为 3。低地址位由掩码写读测试覆盖。 |
| l1_snoop_data_metadata_proof | L1 两套状态编码合法，读出或发送 snoop 数据时保留元数据更新义务。 |
| shared_line_legal_state_proof | Shared Line Engine 的合法状态域在复位后保持。 |
| axi_write_buffer_limit_proof | 已匹配且接受的写数据 beat 受到缓存未满的 ready 条件保护。 |
| l2_write_ready_proof | 独立 L2 块使用 SETS=4、WAYS=2、TAG_WIDTH=24。新写请求只有命中或有空路时才握手。 |
| single_write_issue | 集成写请求只在 VICTIM_WRITE_REQ 提供。同步复位后，上一次已接受的写请求须等响应，后续写请求才能握手。 |
| inactive_write_slots | 对四槽 AXI adapter 使用上游单写义务。复位后仅槽 0 可分配，槽 1 至 3 的有效位、地址及 ID 保持零。该结论不用于独立 bus blocks。 |
| gets_data_grant | 4 位 txn 的 Directory GetS 活动事务只保留 DataE 或 DataS。该证明以已经离开 IDLE 且未进入 ERROR 为条件。 |
| system_line_alignment | 集成 4 Context 顶层以形式化 cutpoint 抽象阵列。L1 四路、128 组的实际端口经 SAT 确认低六位常量。L2 八路、512 组的唯一 victim 地址赋值抽取为组合模型，tag 和 set 任意。阵列接口义务与实际顶层一并通过时序归纳，覆盖请求、回填、写入、Grant、Snoop 及相应 monitor 地址。 |
| secondary_data_grant | 以 4 位事务 ID、四 Context 的实际 `CoherentCacheSubsystem` 做时序归纳。L1/L2 数据阵列输出用任意值扩大输入集合。Directory 保存的 ID 前缀 01 对应 GetS，活动 Secondary ID 保持前缀 01。由实际 Bank、Grant mux 和 Secondary 状态逻辑归纳两核的 `sec_protocol_error_q` 复位后始终为零。 |

Secondary 非数据 Grant 及错误位仍为 OPEN pending review，关联组合证明 `secondary_data_grant`。SEC_SEND 等待分支需要独立可达性判断。对抗性错误输入与复位状态诊断由各自测试配置记录。

L2 抽取模型由原 RTL 的唯一地址赋值约束。先执行 `python3 reports/final/closure_evidence/proofs/check_l2_victim_address_slice.py` 比较源表达式，再执行同名 SAT 配方。组合证明日志记录两份子证明和实际 RTL 的 SHA256。
