# Bank Context 背压与复用的隔离仿真

同一 Verilator 版本与 Bank 审计选项下，用隔离测试补丁令每个 Context 的 refill offer 连续等待三个时钟。Checker 检查 valid、地址、事务 ID、发起源、类型、Context 和 Directory 写入次序。随后在同一 Context 连续完成两笔发往相反 owner 的 GetS，逐笔检查 snoop、grant 和事务退休。Bank 测试全部通过。

新增命中的 Canonical Point ID 如下。

- `RCP-TOGGLE-DEF21AAA4AB5E150D286`
- `RCP-TOGGLE-78D1ADF12EDAB326F819`
- `RCP-TOGGLE-C15D318E1C2FEDD95E41`
- `RCP-TOGGLE-F472B57D66155D477400`

两份库存均为 3,341 点，Canonical ID 集合完全相同。隔离测试补丁、运行日志和原始数据在本目录。当前冻结候选的 Raw 覆盖和 Release Gate 根据登记测试来源计算，这四点仍在候选 OPEN 清单。
