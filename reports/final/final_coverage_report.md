# NutShell Cache v1.3 覆盖收敛

验证提交 **fef31448af3934f36fe7eb23456849ca34da13c9**，源码指纹 **9455197d1dacc8b60f181c3bac3f000c6a6d14a685e3c542678a4426ff7dca2b**。发布门禁为 **OPEN**。

主子系统重放使用经过逐文件哈希核验的兼容二进制。完整发布回归将重新构建和审计。

## 八个独立数据集

| 数据集 | Line Raw | Branch Raw | Toggle Raw | Native State | Native Arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| axi_subsystem | 990/1129 (87.69%) | 626/708 (88.42%) | 30680/34696 (88.43%) | 12/14 (85.71%) | 6/12 (50.00%) |
| bus_blocks | 68/68 (100.00%) | 75/76 (98.68%) | 1110/2450 (45.31%) | — | — |
| directory_controller | 182/186 (97.85%) | 45/46 (97.83%) | 264/616 (42.86%) | — | — |
| directory_mshr_bank | 289/293 (98.63%) | 127/128 (99.22%) | 2525/2920 (86.47%) | — | — |
| main_subsystem | 1053/1053 (100.00%) | 632/632 (100.00%) | 27674/29838 (92.75%) | 8/14 (57.14%) | 6/12 (50.00%) |
| mesi_l1_controller | 131/137 (95.62%) | 41/42 (97.62%) | 737/1818 (40.54%) | 7/7 (100.00%) | 6/6 (100.00%) |
| shared_l2_directory_array | 105/107 (98.13%) | 75/76 (98.68%) | 1298/2380 (54.54%) | — | — |
| shared_line_engine | 101/104 (97.12%) | 52/52 (100.00%) | 315/648 (48.61%) | — | — |

## 调整后覆盖

| 数据集 | Line Adjusted | Branch Adjusted | Toggle Adjusted | Native State | Native Arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| axi_subsystem | 990/1129 (87.69%) | 626/708 (88.42%) | 30680/34696 (88.43%) | 12/14 (85.71%) | 6/12 (50.00%) |
| bus_blocks | 68/68 (100.00%) | 75/76 (98.68%) | 1110/2450 (45.31%) | — | — |
| directory_controller | 182/186 (97.85%) | 45/46 (97.83%) | 264/616 (42.86%) | — | — |
| directory_mshr_bank | 289/293 (98.63%) | 127/128 (99.22%) | 2525/2920 (86.47%) | — | — |
| main_subsystem | 1053/1053 (100.00%) | 632/632 (100.00%) | 27674/29838 (92.75%) | 8/14 (57.14%) | 6/12 (50.00%) |
| mesi_l1_controller | 131/137 (95.62%) | 41/42 (97.62%) | 737/1818 (40.54%) | 7/7 (100.00%) | 6/6 (100.00%) |
| shared_l2_directory_array | 105/107 (98.13%) | 75/76 (98.68%) | 1298/2380 (54.54%) | — | — |
| shared_line_engine | 101/104 (97.12%) | 52/52 (100.00%) | 315/648 (48.61%) | — | — |

Bank 配置的 348 个地址对齐翻转点经过归纳证明始终固定。仅按这组常量计算，Raw Toggle 理论上限为 2572/2920 (88.08%)。

必测 OPEN/BLOCKED 共 11028 点。其中 3198 点已链接证明并待独立复核。有效审批 0 条。

AXI Raw 工程门槛为 Line 95%、Branch 95%、Toggle 90%。Bank Raw Toggle 工程门槛为 90%。各门槛按原始分母验收。

补测覆盖四笔读饱和与反序响应、AW/W 背压、R/B 同时未完成时复位、双核全组全路扫描、脏行逐拍写回与读回、命中绕行和 APB/MMIO 事务。

Bank 地址对齐证明以四个 Context 和同步复位为条件，使用时序归纳。MMIO 写读测试覆盖字节地址低位，地址窗口证明约束 bit 31 和固定 Size。Secondary MSHR 错误位和非数据 Grant 分支保持 OPEN，并附顶层组合归纳证明待审。SEC_SEND 等待分支待补测。

隔离 Bank 仿真新命中 4 个 Canonical Toggle 点。冻结候选的 Raw 统计仍以登记测试源为准。[仿真结果及逐点 ID](closure_evidence/diagnostics/bank-context-backpressure.md)

[逐点覆盖矩阵](rtl_release_point_matrix.csv.gz) · [未命中点](closure_evidence/remaining_points.csv.gz) · [待审证明](coverage_waivers.csv) · [增量](closure_evidence/point_delta.json) · [历史报告](../../docs/archive/coverage_history/v13-pre-final-74fed30/final_coverage_report.md)
