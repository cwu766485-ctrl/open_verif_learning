# Phase 1 Coverage Infrastructure Audit and Baseline Freeze

Generated from the full regression artifacts on 2026-11-26 20:57 +08.

## Scope and source accounting

No RTL behavior, interface, testcase sequence, Functional Coverage Bin ID, or waiver was changed. Product RTL classification uses exact normalized path membership in rtl/Coherence.files.f.

- RTL Source Manifest: **18 files**; Verilator __verFiles.dat RTL source set: **18 files**; exact match: **PASS**.
- LCOV source records: **31**; product RTL manifest files with executable line points: **14**; files with no line points in this selected top/run: **4**.
- A manifest source with no executable LCOV line points is reported as N/A, not as 0% coverage. Such files can still be parsed/compiled but may be packages, unelaborated top wrappers, or blocks outside this simulation top.

### LCOV line reconciliation

Each normalized (source, line) record is counted once. Hit + missed must equal total in every category and globally.

| Category | Hit | Total | Missed | Reconciliation |
| --- | ---: | ---: | ---: | --- |
| Product RTL | 868 | 1021 | 153 | 868 + 153 = 1021 |
| Testbench | 764 | 776 | 12 | 764 + 12 = 776 |
| Generated/Other | 0 | 0 | 0 | 0 + 0 = 0 |
| **All source records** | **1632** | **1797** | **165** | **1632 + 165 = 1797** |

## Native Verilator coverage by source category

Native point totals are parsed from merged coverage.dat by point type; point hit means count > 0. These are independent of LCOV DA line totals.

| Category | Branch hit/total | Toggle hit/total | FSM state hit/total | FSM arc hit/total |
| --- | ---: | ---: | ---: | ---: |
| Product RTL | 495/582 | 20507/28072 | 12/14 | 4/12 |
| Testbench | 240/276 | 4048/6630 | N/A (0 points) | N/A (0 points) |
| Generated/Other | N/A (0 points) | N/A (0 points) | N/A (0 points) | N/A (0 points) |

## Product RTL module raw coverage

Line columns use unique LCOV source-line records. Native columns use point records from coverage.dat. N/A means this build/run emitted no points of that type for the source.

| RTL Source | Line hit/total | Line missed | Branch hit/total | Toggle hit/total | FSM state hit/total | FSM arc hit/total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `rtl/bus/apb/CachePerformanceCsr.sv` | N/A | N/A | N/A | N/A | N/A | N/A |
| `rtl/bus/axi/LineMemoryAxi4Adapter.sv` | N/A | N/A | N/A | N/A | N/A | N/A |
| `rtl/bus/axi/MemoryRefillMshrBank.sv` | 37/37 | 0 | 32/34 | 433/740 | N/A | N/A |
| `rtl/cluster/DualL1MesiCluster.sv` | 60/71 | 11 | 94/104 | 5537/7252 | N/A | N/A |
| `rtl/coherence/SharedLineEngine.sv` | 73/104 | 31 | 36/52 | 456/648 | N/A | N/A |
| `rtl/common/CoherenceProtocol.sv` | N/A | N/A | N/A | N/A | N/A | N/A |
| `rtl/directory/DirectoryController.sv` | 118/186 | 68 | 32/46 | 499/616 | N/A | N/A |
| `rtl/directory/DirectoryMshrBank.sv` | 94/104 | 10 | 71/86 | 956/2294 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiter.sv` | 5/5 | 0 | N/A | 276/414 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiterCore.sv` | 22/22 | 0 | 4/4 | 183/260 | N/A | N/A |
| `rtl/interconnect/CpuMmioRouter.sv` | 31/34 | 3 | 18/20 | 1509/1872 | N/A | N/A |
| `rtl/interconnect/L2LineWriteArbiter.sv` | 50/50 | 0 | 4/4 | 1217/1376 | N/A | N/A |
| `rtl/l1/MesiL1Array.sv` | 61/61 | 0 | 54/62 | 1320/2060 | N/A | N/A |
| `rtl/l1/MesiL1Controller.sv` | 104/129 | 25 | 31/44 | 1277/1538 | 12/14 | 4/12 |
| `rtl/l1/MesiL1SnoopArbiter.sv` | 6/6 | 0 | N/A | 195/272 | N/A | N/A |
| `rtl/l2/SharedL2DirectoryArray.sv` | 76/80 | 4 | 67/74 | 1004/1336 | N/A | N/A |
| `rtl/top/CoherentCacheAxiSubsystem.sv` | N/A | N/A | N/A | N/A | N/A | N/A |
| `rtl/top/CoherentCacheSubsystem.sv` | 131/132 | 1 | 52/52 | 5645/7394 | N/A | N/A |

## Every uncovered Product RTL line (153 lines)

Each missed executable source line is linked to its original RTL path and line. Categories are source-context review labels: the default/FSM label is only an unreachability candidate, never a proof; error labels identify checks/actions, and legal/recovery labels identify paths for which directed stimulus is appropriate. No category automatically waives a line.

| Review category | Lines |
| --- | ---: |
| FSM/default 防御分支（不可达候选，未证明） | 10 |
| MMIO FSM 非法编码 default：防御性复位，未证明不可达 | 3 |
| Refill beat/last 异常：CPU fail-stop 错误路径 | 2 |
| 合法 Grant Read / L2 Hit 等待路径（独立 Block 有命中） | 1 |
| 合法 ready/valid Offer Lock（独立 Block 有命中） | 7 |
| 合法恢复 / 重试路径未命中 | 6 |
| 合法路径未命中 | 25 |
| 非法协议检测 / 错误处理 | 99 |

| Source line | Review category | Source text |
| --- | --- | --- |
| [`rtl/cluster/DualL1MesiCluster.sv:558`](../rtl/cluster/DualL1MesiCluster.sv#L558) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/cluster/DualL1MesiCluster.sv:559`](../rtl/cluster/DualL1MesiCluster.sv#L559) | 非法协议检测 / 错误处理 | `replace_protocol_error_q <= 1'b1;` |
| [`rtl/cluster/DualL1MesiCluster.sv:560`](../rtl/cluster/DualL1MesiCluster.sv#L560) | 非法协议检测 / 错误处理 | `replace_state_q <= REPLACE_ERROR;` |
| [`rtl/cluster/DualL1MesiCluster.sv:594`](../rtl/cluster/DualL1MesiCluster.sv#L594) | 合法路径未命中 | `REPLACE_CHECK: begin` |
| [`rtl/cluster/DualL1MesiCluster.sv:595`](../rtl/cluster/DualL1MesiCluster.sv#L595) | 合法路径未命中 | `allocation_way_q <= replace_way_int;` |
| [`rtl/cluster/DualL1MesiCluster.sv:604`](../rtl/cluster/DualL1MesiCluster.sv#L604) | 合法路径未命中 | `MESI_S: begin replace_opcode_q <= REQ_PUTS; replace_state_q <= REPLACE_EARLY_INV; end` |
| [`rtl/cluster/DualL1MesiCluster.sv:605`](../rtl/cluster/DualL1MesiCluster.sv#L605) | 合法路径未命中 | `MESI_E: begin replace_opcode_q <= REQ_PUTE; replace_state_q <= REPLACE_EARLY_INV; end` |
| [`rtl/cluster/DualL1MesiCluster.sv:606`](../rtl/cluster/DualL1MesiCluster.sv#L606) | 合法路径未命中 | `MESI_M: begin replace_opcode_q <= REQ_PUTM; replace_state_q <= REPLACE_SEND_PUT; end` |
| [`rtl/cluster/DualL1MesiCluster.sv:607`](../rtl/cluster/DualL1MesiCluster.sv#L607) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/cluster/DualL1MesiCluster.sv:608`](../rtl/cluster/DualL1MesiCluster.sv#L608) | 非法协议检测 / 错误处理 | `replace_protocol_error_q <= 1'b1;` |
| [`rtl/cluster/DualL1MesiCluster.sv:609`](../rtl/cluster/DualL1MesiCluster.sv#L609) | 非法协议检测 / 错误处理 | `replace_state_q <= REPLACE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:133`](../rtl/coherence/SharedLineEngine.sv#L133) | 非法协议检测 / 错误处理 | `if (mem_r_protocol_bad) begin` |
| [`rtl/coherence/SharedLineEngine.sv:134`](../rtl/coherence/SharedLineEngine.sv#L134) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:135`](../rtl/coherence/SharedLineEngine.sv#L135) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:141`](../rtl/coherence/SharedLineEngine.sv#L141) | 非法协议检测 / 错误处理 | `(engine_state_q != ENGINE_VICTIM_WRITE_WAIT_RSP)) begin` |
| [`rtl/coherence/SharedLineEngine.sv:142`](../rtl/coherence/SharedLineEngine.sv#L142) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:143`](../rtl/coherence/SharedLineEngine.sv#L143) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:182`](../rtl/coherence/SharedLineEngine.sv#L182) | 非法协议检测 / 错误处理 | `end else begin` |
| [`rtl/coherence/SharedLineEngine.sv:183`](../rtl/coherence/SharedLineEngine.sv#L183) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:184`](../rtl/coherence/SharedLineEngine.sv#L184) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:191`](../rtl/coherence/SharedLineEngine.sv#L191) | 非法协议检测 / 错误处理 | `end else begin` |
| [`rtl/coherence/SharedLineEngine.sv:192`](../rtl/coherence/SharedLineEngine.sv#L192) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:193`](../rtl/coherence/SharedLineEngine.sv#L193) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:232`](../rtl/coherence/SharedLineEngine.sv#L232) | 非法协议检测 / 错误处理 | `if ((mem_wr_data_beat_idx != victim_expected_beat_q) \|\|` |
| [`rtl/coherence/SharedLineEngine.sv:233`](../rtl/coherence/SharedLineEngine.sv#L233) | 非法协议检测 / 错误处理 | `(mem_wr_data_last != (mem_wr_data_beat_idx == 3'd7))) begin` |
| [`rtl/coherence/SharedLineEngine.sv:234`](../rtl/coherence/SharedLineEngine.sv#L234) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:235`](../rtl/coherence/SharedLineEngine.sv#L235) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:246`](../rtl/coherence/SharedLineEngine.sv#L246) | 非法协议检测 / 错误处理 | `if (mem_wr_rsp_txn_id != engine_txn_q) begin` |
| [`rtl/coherence/SharedLineEngine.sv:247`](../rtl/coherence/SharedLineEngine.sv#L247) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:248`](../rtl/coherence/SharedLineEngine.sv#L248) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:276`](../rtl/coherence/SharedLineEngine.sv#L276) | 非法协议检测 / 错误处理 | `if ((l2_line_wr_beat_idx != mem_expected_beat_q) \|\|` |
| [`rtl/coherence/SharedLineEngine.sv:278`](../rtl/coherence/SharedLineEngine.sv#L278) | 非法协议检测 / 错误处理 | `(snoop_data_txn_id_core[victim_snoop_target_q] != engine_txn_q)) begin` |
| [`rtl/coherence/SharedLineEngine.sv:279`](../rtl/coherence/SharedLineEngine.sv#L279) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:280`](../rtl/coherence/SharedLineEngine.sv#L280) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:331`](../rtl/coherence/SharedLineEngine.sv#L331) | 非法协议检测 / 错误处理 | `if ((l2_line_wr_beat_idx != mem_expected_beat_q) \|\|` |
| [`rtl/coherence/SharedLineEngine.sv:332`](../rtl/coherence/SharedLineEngine.sv#L332) | 非法协议检测 / 错误处理 | `(l2_line_wr_last != (l2_line_wr_beat_idx == 3'd7))) begin` |
| [`rtl/coherence/SharedLineEngine.sv:333`](../rtl/coherence/SharedLineEngine.sv#L333) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:334`](../rtl/coherence/SharedLineEngine.sv#L334) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/coherence/SharedLineEngine.sv:348`](../rtl/coherence/SharedLineEngine.sv#L348) | 合法 Grant Read / L2 Hit 等待路径（独立 Block 有命中） | `ENGINE_GRANT_READ: begin` |
| [`rtl/coherence/SharedLineEngine.sv:366`](../rtl/coherence/SharedLineEngine.sv#L366) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/coherence/SharedLineEngine.sv:367`](../rtl/coherence/SharedLineEngine.sv#L367) | 非法协议检测 / 错误处理 | `memory_adapter_protocol_error <= 1'b1;` |
| [`rtl/coherence/SharedLineEngine.sv:368`](../rtl/coherence/SharedLineEngine.sv#L368) | 非法协议检测 / 错误处理 | `engine_state_q <= ENGINE_ERROR;` |
| [`rtl/directory/DirectoryController.sv:259`](../rtl/directory/DirectoryController.sv#L259) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/directory/DirectoryController.sv:260`](../rtl/directory/DirectoryController.sv#L260) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:261`](../rtl/directory/DirectoryController.sv#L261) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd2;` |
| [`rtl/directory/DirectoryController.sv:262`](../rtl/directory/DirectoryController.sv#L262) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:320`](../rtl/directory/DirectoryController.sv#L320) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/directory/DirectoryController.sv:321`](../rtl/directory/DirectoryController.sv#L321) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:322`](../rtl/directory/DirectoryController.sv#L322) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd2;` |
| [`rtl/directory/DirectoryController.sv:323`](../rtl/directory/DirectoryController.sv#L323) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:374`](../rtl/directory/DirectoryController.sv#L374) | 合法路径未命中 | `DIR_I: begin` |
| [`rtl/directory/DirectoryController.sv:379`](../rtl/directory/DirectoryController.sv#L379) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:380`](../rtl/directory/DirectoryController.sv#L380) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd4;` |
| [`rtl/directory/DirectoryController.sv:381`](../rtl/directory/DirectoryController.sv#L381) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:383`](../rtl/directory/DirectoryController.sv#L383) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/directory/DirectoryController.sv:384`](../rtl/directory/DirectoryController.sv#L384) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:385`](../rtl/directory/DirectoryController.sv#L385) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd2;` |
| [`rtl/directory/DirectoryController.sv:386`](../rtl/directory/DirectoryController.sv#L386) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:405`](../rtl/directory/DirectoryController.sv#L405) | 非法协议检测 / 错误处理 | `end else if ((lookup_dir_state == DIR_U) &&` |
| [`rtl/directory/DirectoryController.sv:406`](../rtl/directory/DirectoryController.sv#L406) | 合法路径未命中 | `(lookup_owner_id == req_src_id)) begin` |
| [`rtl/directory/DirectoryController.sv:409`](../rtl/directory/DirectoryController.sv#L409) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:410`](../rtl/directory/DirectoryController.sv#L410) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd5;` |
| [`rtl/directory/DirectoryController.sv:411`](../rtl/directory/DirectoryController.sv#L411) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:412`](../rtl/directory/DirectoryController.sv#L412) | 合法路径未命中 | `grant_opcode_q <= GRANT_PUT_ACK;` |
| [`rtl/directory/DirectoryController.sv:413`](../rtl/directory/DirectoryController.sv#L413) | 非法协议检测 / 错误处理 | `end else if (lookup_dir_state != DIR_I) begin` |
| [`rtl/directory/DirectoryController.sv:414`](../rtl/directory/DirectoryController.sv#L414) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:415`](../rtl/directory/DirectoryController.sv#L415) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd5;` |
| [`rtl/directory/DirectoryController.sv:416`](../rtl/directory/DirectoryController.sv#L416) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:417`](../rtl/directory/DirectoryController.sv#L417) | 非法协议检测 / 错误处理 | `end else begin` |
| [`rtl/directory/DirectoryController.sv:418`](../rtl/directory/DirectoryController.sv#L418) | 合法路径未命中 | `state_q <= DIR_COMMIT;` |
| [`rtl/directory/DirectoryController.sv:430`](../rtl/directory/DirectoryController.sv#L430) | 非法协议检测 / 错误处理 | `end else if (lookup_dir_state == DIR_I) begin` |
| [`rtl/directory/DirectoryController.sv:431`](../rtl/directory/DirectoryController.sv#L431) | 合法路径未命中 | `state_q <= DIR_COMMIT;` |
| [`rtl/directory/DirectoryController.sv:432`](../rtl/directory/DirectoryController.sv#L432) | 非法协议检测 / 错误处理 | `end else begin` |
| [`rtl/directory/DirectoryController.sv:433`](../rtl/directory/DirectoryController.sv#L433) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:434`](../rtl/directory/DirectoryController.sv#L434) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd6;` |
| [`rtl/directory/DirectoryController.sv:435`](../rtl/directory/DirectoryController.sv#L435) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:455`](../rtl/directory/DirectoryController.sv#L455) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/directory/DirectoryController.sv:456`](../rtl/directory/DirectoryController.sv#L456) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:457`](../rtl/directory/DirectoryController.sv#L457) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd2;` |
| [`rtl/directory/DirectoryController.sv:458`](../rtl/directory/DirectoryController.sv#L458) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:494`](../rtl/directory/DirectoryController.sv#L494) | 合法恢复 / 重试路径未命中 | `if (((snoop_rsp_opcode == SNOOP_RSP_INV_ACK) \|\|` |
| [`rtl/directory/DirectoryController.sv:497`](../rtl/directory/DirectoryController.sv#L497) | 合法恢复 / 重试路径未命中 | `snoop_response_must_be_data_q)) begin` |
| [`rtl/directory/DirectoryController.sv:502`](../rtl/directory/DirectoryController.sv#L502) | 合法恢复 / 重试路径未命中 | `next_dir_state_q <= DIR_U;` |
| [`rtl/directory/DirectoryController.sv:503`](../rtl/directory/DirectoryController.sv#L503) | 合法恢复 / 重试路径未命中 | `next_sharers_q <= 2'b00;` |
| [`rtl/directory/DirectoryController.sv:504`](../rtl/directory/DirectoryController.sv#L504) | 合法恢复 / 重试路径未命中 | `next_owner_q <= src_id_q;` |
| [`rtl/directory/DirectoryController.sv:505`](../rtl/directory/DirectoryController.sv#L505) | 合法恢复 / 重试路径未命中 | `grant_has_data_q <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:510`](../rtl/directory/DirectoryController.sv#L510) | 合法路径未命中 | `line_xfer_kind_q <= XFER_L2_REFILL;` |
| [`rtl/directory/DirectoryController.sv:511`](../rtl/directory/DirectoryController.sv#L511) | 合法路径未命中 | `snoop_response_must_be_data_q <= 1'b0;` |
| [`rtl/directory/DirectoryController.sv:512`](../rtl/directory/DirectoryController.sv#L512) | 合法路径未命中 | `snoop_resume_q <= DIR_COMMIT;` |
| [`rtl/directory/DirectoryController.sv:513`](../rtl/directory/DirectoryController.sv#L513) | 合法路径未命中 | `pending_targets_q <= 2'b00;` |
| [`rtl/directory/DirectoryController.sv:514`](../rtl/directory/DirectoryController.sv#L514) | 合法路径未命中 | `state_q <= DIR_START_XFER;` |
| [`rtl/directory/DirectoryController.sv:515`](../rtl/directory/DirectoryController.sv#L515) | 非法协议检测 / 错误处理 | `end else if ((snoop_opcode_q == SNOOP_READ) &&` |
| [`rtl/directory/DirectoryController.sv:516`](../rtl/directory/DirectoryController.sv#L516) | 非法协议检测 / 错误处理 | `(snoop_rsp_opcode != SNOOP_RSP_DATA)) begin` |
| [`rtl/directory/DirectoryController.sv:517`](../rtl/directory/DirectoryController.sv#L517) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:518`](../rtl/directory/DirectoryController.sv#L518) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd8;` |
| [`rtl/directory/DirectoryController.sv:519`](../rtl/directory/DirectoryController.sv#L519) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:520`](../rtl/directory/DirectoryController.sv#L520) | 非法协议检测 / 错误处理 | `end else if ((snoop_opcode_q == SNOOP_INVALIDATE) &&` |
| [`rtl/directory/DirectoryController.sv:522`](../rtl/directory/DirectoryController.sv#L522) | 非法协议检测 / 错误处理 | `(snoop_rsp_opcode != SNOOP_RSP_DATA)) begin` |
| [`rtl/directory/DirectoryController.sv:523`](../rtl/directory/DirectoryController.sv#L523) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:524`](../rtl/directory/DirectoryController.sv#L524) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd10;` |
| [`rtl/directory/DirectoryController.sv:525`](../rtl/directory/DirectoryController.sv#L525) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:528`](../rtl/directory/DirectoryController.sv#L528) | 非法协议检测 / 错误处理 | `(snoop_rsp_opcode != SNOOP_RSP_INV_ACK)) begin` |
| [`rtl/directory/DirectoryController.sv:529`](../rtl/directory/DirectoryController.sv#L529) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:530`](../rtl/directory/DirectoryController.sv#L530) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd11;` |
| [`rtl/directory/DirectoryController.sv:531`](../rtl/directory/DirectoryController.sv#L531) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:556`](../rtl/directory/DirectoryController.sv#L556) | 非法协议检测 / 错误处理 | `DIR_ERROR: state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryController.sv:558`](../rtl/directory/DirectoryController.sv#L558) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/directory/DirectoryController.sv:559`](../rtl/directory/DirectoryController.sv#L559) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/directory/DirectoryController.sv:560`](../rtl/directory/DirectoryController.sv#L560) | 非法协议检测 / 错误处理 | `protocol_error_code <= 4'd9;` |
| [`rtl/directory/DirectoryController.sv:561`](../rtl/directory/DirectoryController.sv#L561) | 非法协议检测 / 错误处理 | `state_q <= DIR_ERROR;` |
| [`rtl/directory/DirectoryMshrBank.sv:340`](../rtl/directory/DirectoryMshrBank.sv#L340) | 合法 ready/valid Offer Lock（独立 Block 有命中） | `if (dir_write_valid && !dir_write_ready && !write_offer_lock_q) begin` |
| [`rtl/directory/DirectoryMshrBank.sv:341`](../rtl/directory/DirectoryMshrBank.sv#L341) | 合法 ready/valid Offer Lock（独立 Block 有命中） | `write_offer_lock_q <= 1'b1;` |
| [`rtl/directory/DirectoryMshrBank.sv:342`](../rtl/directory/DirectoryMshrBank.sv#L342) | 合法路径未命中 | `write_offer_idx_q <= write_sel;` |
| [`rtl/directory/DirectoryMshrBank.sv:363`](../rtl/directory/DirectoryMshrBank.sv#L363) | 合法 ready/valid Offer Lock（独立 Block 有命中） | `if (line_xfer_start_valid && !line_xfer_start_ready &&` |
| [`rtl/directory/DirectoryMshrBank.sv:364`](../rtl/directory/DirectoryMshrBank.sv#L364) | 合法 ready/valid Offer Lock（独立 Block 有命中） | `!xfer_offer_lock_q) begin` |
| [`rtl/directory/DirectoryMshrBank.sv:365`](../rtl/directory/DirectoryMshrBank.sv#L365) | 合法 ready/valid Offer Lock（独立 Block 有命中） | `xfer_offer_lock_q <= 1'b1;` |
| [`rtl/directory/DirectoryMshrBank.sv:366`](../rtl/directory/DirectoryMshrBank.sv#L366) | 合法路径未命中 | `xfer_offer_idx_q <= xfer_sel;` |
| [`rtl/directory/DirectoryMshrBank.sv:373`](../rtl/directory/DirectoryMshrBank.sv#L373) | 合法 ready/valid Offer Lock（独立 Block 有命中） | `if (grant_valid && !grant_ready && !grant_offer_lock_q) begin` |
| [`rtl/directory/DirectoryMshrBank.sv:374`](../rtl/directory/DirectoryMshrBank.sv#L374) | 合法 ready/valid Offer Lock（独立 Block 有命中） | `grant_offer_lock_q <= 1'b1;` |
| [`rtl/directory/DirectoryMshrBank.sv:375`](../rtl/directory/DirectoryMshrBank.sv#L375) | 合法路径未命中 | `grant_offer_idx_q <= grant_sel;` |
| [`rtl/interconnect/CpuMmioRouter.sv:162`](../rtl/interconnect/CpuMmioRouter.sv#L162) | MMIO FSM 非法编码 default：防御性复位，未证明不可达 | `default: begin` |
| [`rtl/interconnect/CpuMmioRouter.sv:163`](../rtl/interconnect/CpuMmioRouter.sv#L163) | MMIO FSM 非法编码 default：防御性复位，未证明不可达 | `protocol_error <= 1'b1;` |
| [`rtl/interconnect/CpuMmioRouter.sv:164`](../rtl/interconnect/CpuMmioRouter.sv#L164) | MMIO FSM 非法编码 default：防御性复位，未证明不可达 | `mmio_state_q <= MMIO_IDLE;` |
| [`rtl/l1/MesiL1Controller.sv:258`](../rtl/l1/MesiL1Controller.sv#L258) | 非法协议检测 / 错误处理 | `if (cpu_req_hit && (cpu_req_line_state == MESI_I)) begin` |
| [`rtl/l1/MesiL1Controller.sv:259`](../rtl/l1/MesiL1Controller.sv#L259) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/l1/MesiL1Controller.sv:260`](../rtl/l1/MesiL1Controller.sv#L260) | 非法协议检测 / 错误处理 | `cpu_state_q <= CPU_ERROR;` |
| [`rtl/l1/MesiL1Controller.sv:291`](../rtl/l1/MesiL1Controller.sv#L291) | 非法协议检测 / 错误处理 | `if (grant_opcode == GRANT_PUT_ACK) begin` |
| [`rtl/l1/MesiL1Controller.sv:292`](../rtl/l1/MesiL1Controller.sv#L292) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/l1/MesiL1Controller.sv:293`](../rtl/l1/MesiL1Controller.sv#L293) | 非法协议检测 / 错误处理 | `cpu_state_q <= CPU_ERROR;` |
| [`rtl/l1/MesiL1Controller.sv:314`](../rtl/l1/MesiL1Controller.sv#L314) | 非法协议检测 / 错误处理 | `if ((refill_count_q != 3'd0 &&` |
| [`rtl/l1/MesiL1Controller.sv:316`](../rtl/l1/MesiL1Controller.sv#L316) | 非法协议检测 / 错误处理 | `(grant_data_last != (refill_count_q == 3'd7))) begin` |
| [`rtl/l1/MesiL1Controller.sv:317`](../rtl/l1/MesiL1Controller.sv#L317) | Refill beat/last 异常：CPU fail-stop 错误路径 | `protocol_error <= 1'b1;` |
| [`rtl/l1/MesiL1Controller.sv:318`](../rtl/l1/MesiL1Controller.sv#L318) | Refill beat/last 异常：CPU fail-stop 错误路径 | `cpu_state_q <= CPU_ERROR;` |
| [`rtl/l1/MesiL1Controller.sv:350`](../rtl/l1/MesiL1Controller.sv#L350) | 非法协议检测 / 错误处理 | `CPU_ERROR: cpu_state_q <= CPU_ERROR;` |
| [`rtl/l1/MesiL1Controller.sv:352`](../rtl/l1/MesiL1Controller.sv#L352) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/l1/MesiL1Controller.sv:353`](../rtl/l1/MesiL1Controller.sv#L353) | 合法路径未命中 | `cpu_state_q <= CPU_IDLE;` |
| [`rtl/l1/MesiL1Controller.sv:354`](../rtl/l1/MesiL1Controller.sv#L354) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/l1/MesiL1Controller.sv:370`](../rtl/l1/MesiL1Controller.sv#L370) | 合法路径未命中 | `if (!snoop_tag_hit \|\| (snoop_line_state == MESI_I)) begin` |
| [`rtl/l1/MesiL1Controller.sv:371`](../rtl/l1/MesiL1Controller.sv#L371) | 合法路径未命中 | `snoop_rsp_opcode_q <= (snoop_opcode == SNOOP_INVALIDATE) ?` |
| [`rtl/l1/MesiL1Controller.sv:373`](../rtl/l1/MesiL1Controller.sv#L373) | 合法路径未命中 | `snoop_state_q <= SNP_SEND_RSP;` |
| [`rtl/l1/MesiL1Controller.sv:399`](../rtl/l1/MesiL1Controller.sv#L399) | 非法协议检测 / 错误处理 | `end else begin` |
| [`rtl/l1/MesiL1Controller.sv:400`](../rtl/l1/MesiL1Controller.sv#L400) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/l1/MesiL1Controller.sv:444`](../rtl/l1/MesiL1Controller.sv#L444) | 合法路径未命中 | `(snoop_array_beat_idx == 3'd7)) begin` |
| [`rtl/l1/MesiL1Controller.sv:445`](../rtl/l1/MesiL1Controller.sv#L445) | 非法协议检测 / 错误处理 | `snoop_state_q <= SNP_ERROR;` |
| [`rtl/l1/MesiL1Controller.sv:459`](../rtl/l1/MesiL1Controller.sv#L459) | 非法协议检测 / 错误处理 | `SNP_ERROR: snoop_state_q <= SNP_ERROR;` |
| [`rtl/l1/MesiL1Controller.sv:461`](../rtl/l1/MesiL1Controller.sv#L461) | FSM/default 防御分支（不可达候选，未证明） | `default: begin` |
| [`rtl/l1/MesiL1Controller.sv:462`](../rtl/l1/MesiL1Controller.sv#L462) | 合法路径未命中 | `snoop_state_q <= SNP_IDLE;` |
| [`rtl/l1/MesiL1Controller.sv:463`](../rtl/l1/MesiL1Controller.sv#L463) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/l2/SharedL2DirectoryArray.sv:317`](../rtl/l2/SharedL2DirectoryArray.sv#L317) | 非法协议检测 / 错误处理 | `if (!line_wr_hit && !line_wr_free_found)` |
| [`rtl/l2/SharedL2DirectoryArray.sv:318`](../rtl/l2/SharedL2DirectoryArray.sv#L318) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/l2/SharedL2DirectoryArray.sv:330`](../rtl/l2/SharedL2DirectoryArray.sv#L330) | 非法协议检测 / 错误处理 | `(line_wr_beat_idx != line_wr_expected_beat_q)) begin` |
| [`rtl/l2/SharedL2DirectoryArray.sv:331`](../rtl/l2/SharedL2DirectoryArray.sv#L331) | 非法协议检测 / 错误处理 | `protocol_error <= 1'b1;` |
| [`rtl/top/CoherentCacheSubsystem.sv:801`](../rtl/top/CoherentCacheSubsystem.sv#L801) | 合法路径未命中 | `l2_line_rd_start_beat = cluster_critical_word[grant_dst_q];` |

## Uncovered-line review and suggested testpoints

| RTL module | Raw gap | Suggested Testpoint / checker |
| --- | ---: | --- |
| `rtl/cluster/DualL1MesiCluster.sv` | 11 (558–560, 594–595, 604–609) | Target unhit defensive/error paths with a source-specific checker; classify results before considering any waiver. |
| `rtl/coherence/SharedLineEngine.sv` | 31 (133–135, 141–143, 182–184, 191–193, 232–235, 246–248, 276, 278–280, 331–334, 348, 366–368) | Target unhit defensive/error paths with a source-specific checker; classify results before considering any waiver. |
| `rtl/directory/DirectoryController.sv` | 68 (259–262, 320–323, 374, 379–381, 383–386, 405–406, 409–418, 430–435, 455–458, 494, 497, 502–505, 510–520, 522–525, 528–531, 556, 558–561) | Target unhit defensive/error paths with a source-specific checker; classify results before considering any waiver. |
| `rtl/directory/DirectoryMshrBank.sv` | 10 (340–342, 363–366, 373–375) | Target unhit defensive/error paths with a source-specific checker; classify results before considering any waiver. |
| `rtl/interconnect/CpuMmioRouter.sv` | 3 (162–164) | Target unhit defensive/error paths with a source-specific checker; classify results before considering any waiver. |
| `rtl/l1/MesiL1Controller.sv` | 25 (258–260, 291–293, 314, 316–318, 350, 352–354, 370–371, 373, 399–400, 444–445, 459, 461–463) | Target unhit defensive/error paths with a source-specific checker; classify results before considering any waiver. |
| `rtl/l2/SharedL2DirectoryArray.sv` | 4 (317–318, 330–331) | Target unhit defensive/error paths with a source-specific checker; classify results before considering any waiver. |
| `rtl/top/CoherentCacheSubsystem.sv` | 1 (801) | Target unhit defensive/error paths with a source-specific checker; classify results before considering any waiver. |

## Functional Coverage map and checker closure

- Python Functional Coverage: **49/49 PASS**; Cross Coverage: **19/19 PASS**; closure status: **PASS**.
- The IDs below are compared in order against the generated closure artifact. Every mapped bin retains a non-empty checker description. No Bin ID or closure logic was edited.
- Closure logic counts sampled feature/cross counters and fails on missing bins. Checker descriptions are audited as map metadata; the current closure script does not machine-prove that each checker ran for each bin. The full regression passed its existing Scoreboard/Monitor checks, but per-bin checker invocation remains an infrastructure gap.

| Bin ID | Feature / Cross | Testpoint | Checker |
| --- | --- | --- | --- |
| `mesi.cold_read` | `cold_read` | Independent cold GetS data check | CoherenceScoreboard response/data model |
| `mesi.cold_write` | `cold_write` | Cold GetM stores to the dual-core set-pressure sequence | CoherenceScoreboard byte-accurate data and MESI invariants |
| `mesi.remote_read_e` | `remote_read_from_E` | Core1 reads Core0 E line | Independent MESI state transition and returned data |
| `mesi.remote_read_m` | `remote_read_from_M` | Remote read observes latest M-owner data | Independent MESI state transition and returned data |
| `mesi.shared_upgrade` | `shared_upgrade` | Core0 byte-masked S-to-M store | Byte-merge data comparison and MESI transition |
| `l1.replacement` | `l1_eviction` | Five same-index lines exceed one L1 set capacity | Independent 4-way L1 replacement model |
| `l1.replacement_put_match` | `l1_replacement_put_match` | Predicted L1 victim line/state matches the accepted Put opcode and address | Independent round-robin replacement scoreboard compared with Directory Put handshakes |
| `l2.refill_hit` | `l2_refill_hit` | Re-read L1-evicted line retained in shared L2 | DUT L2 event and no backing-memory read |
| `l2.refill_miss` | `l2_refill_miss` | Cold line refill absent from shared L2 | DUT L2 event and backing-memory read |
| `l2.live_victim` | `l2_live_eviction` | Ninth same-set line evicts a line still owned by the other L1 | Directory/L1 reference state plus snoop, owner data, and L2 victim model |
| `l2.live_victim_dirty_owner` | `l2_live_victim_dirty_owner` | Dirty M owner is back-invalidated, written back, and reloaded with the same data | Independent Directory/MESI model, accepted Snoop, eight-beat memory writeback, and reload data |
| `l2.live_victim_shared` | `l2_live_victim_shared` | Shared L2 victim with two live S copies is invalidated at both L1s | Independent Directory/L1 model compared with both accepted snoops and any required memory writeback data |
| `cpu.dual_miss_overlap` | `parallel_cold_miss_pair` | Both CPU lanes present independent cold misses together | Single packed DualCoreCpuDriver handshakes and matches each response |
| `cpu.byte_mask` | `byte_mask_write` | Masked store followed by remote read | Architectural byte-lane merge comparison |
| `cpu.byte_mask_m_hit` | `byte_mask_m_hit` | Second byte-masked store hits a Modified line | Independent byte-merge model and local/remote data checks |
| `memory.dirty_writeback` | `dirty_writeback` | Dirty inclusive L2 victim writes all eight beats | Writable memory contents, beat count, and later victim reload |
| `memory.write_response` | `write_response` | CPU transaction completes after memory write response | ID-matched write response handshake count |
| `reset.active_refill` | `reset_during_refill` | Reset cancels a memory-accepted refill without a stale CPU response; the same line works after recovery | CPU response monitor, reset-aware line memory and post-reset data scoreboard |
| `backpressure.cpu_response` | `cpu_response_backpressure` | CPU response payload remains stable while ready is held low | Packed-lane driver checks address, operation and data through the stall |
| `backpressure.memory_read_request` | `memory_read_request_backpressure` | Cold refill request holds through deterministic memory-ready stalls | Accepted line-request queue and ready/valid stall counter |
| `backpressure.memory_write_request` | `memory_write_request_backpressure` | Dirty victim write request holds through deterministic memory-ready stalls | Accepted write-request queue and ready/valid stall counter |
| `backpressure.memory_write_data` | `memory_write_data_backpressure` | All eight dirty-victim beats survive deterministic write-data stalls | Beat-index checker, writable memory model and ready/valid stall counter |
| `memory.read_response_gaps` | `memory_read_response_gaps` | Read refill beats complete with deterministic response-valid gaps | ID/beat-aware memory queue and returned architectural data |
| `directory.lookup_race_regression` | `directory_lookup_race_regression` | Different-address owner transfer and cold grant contend for the L2 lookup | Blocked-lookup monitor plus independent data, snoop-beat, and Directory scoreboard checks |
| `directory.lookup_conflict_transfer` | `directory_lookup_conflict_transfer` | A waiting request is held while an active owner-transfer lookup uses the shared port | Accepted transfer address remains distinct from blocked incoming request |
| `directory.lookup_conflict_grant` | `directory_lookup_conflict_grant` | A waiting request is held while an active grant lookup uses the shared port | Accepted grant address remains distinct from blocked incoming request |
| `directory.snoop_ack_l2_retry` | `snoop_ack_l2_retry` | A same-set Put removes the snapshotted E/M owner before SnoopRead response in either core direction; Directory retries from retained L2 data | Accepted ACK/Snoop transaction ID, PutE/PutM-to-PutAck and GetS-to-DATA_E ID matching, post-ACK L2 hit, no owner beats or DRAM read, data integrity, and independent MESI/Directory commit |
| `directory.mshr_dual_context_backpressure` | `directory_mshr_dual_context_backpressure` | Two distinct-set cold misses hold independent Directory contexts and refill MSHRs during memory request/response stalls | Dual-core driver response matching, unique memory IDs, peak MSHR/Directory occupancy, independent data and Directory model, and protocol-error check |
| `directory.replacement_replay_s_core0` | `replacement_replay_s_core0` | Core0 replacement PutS races a Core1 same-line GetM and replays the miss | Independent replacement predictor, accepted Put/Snoop/Grant monitors, REPLACE_REPLAY state sample, final data and Directory model |
| `directory.replacement_replay_s_core1` | `replacement_replay_s_core1` | Core1 replacement PutS races a Core0 same-line GetM and replays the miss | Independent replacement predictor, accepted Put/Snoop/Grant monitors, REPLACE_REPLAY state sample, final data and Directory model |
| `directory.replacement_replay_e_core0` | `replacement_replay_e_core0` | Core0 replacement PutE races a Core1 same-line GetS and replays the miss | Independent replacement predictor, accepted Put/Snoop/Grant monitors, REPLACE_REPLAY state sample, final data and Directory model |
| `directory.replacement_replay_e_core1` | `replacement_replay_e_core1` | Core1 replacement PutE races a Core0 same-line GetS and replays the miss | Independent replacement predictor, accepted Put/Snoop/Grant monitors, REPLACE_REPLAY state sample, final data and Directory model |
| `directory.replacement_replay_m_core0` | `replacement_replay_m_core0` | Core0 dirty replacement PutM races a Core1 same-line GetS and replays the miss | Independent replacement predictor, accepted Put/Snoop/Grant monitors, dirty data comparison, REPLACE_REPLAY sample, and final Directory model |
| `directory.replacement_replay_m_core1` | `replacement_replay_m_core1` | Core1 dirty replacement PutM races a Core0 same-line GetS and replays the miss | Independent replacement predictor, accepted Put/Snoop/Grant monitors, dirty data comparison, REPLACE_REPLAY sample, and final Directory model |
| `directory.snoop_ack_retry_e_owner_core0` | `snoop_ack_l2_retry_e_owner_core0` | Core0's E line is replaced before its SnoopRead ACK; Core1 retries from L2 | Accepted PutE/PutAck and GetS/DATA_E transaction matching, L2 hit, no DRAM/owner stream, and independent data/Directory model |
| `directory.snoop_ack_retry_e_owner_core1` | `snoop_ack_l2_retry_e_owner_core1` | Core1's E line is replaced before its SnoopRead ACK; Core0 retries from L2 | Accepted PutE/PutAck and GetS/DATA_E transaction matching, L2 hit, no DRAM/owner stream, and independent data/Directory model |
| `directory.snoop_ack_retry_m_owner_core0` | `snoop_ack_l2_retry_m_owner_core0` | Core0's M line is replaced before its SnoopRead ACK; Core1 retries dirty data from L2 | Accepted PutM/PutAck and GetS/DATA_E transaction matching, L2 hit, no DRAM/owner stream, and independent dirty-data/Directory model |
| `directory.snoop_ack_retry_m_owner_core1` | `snoop_ack_l2_retry_m_owner_core1` | Core1's M line is replaced before its SnoopRead ACK; Core0 retries dirty data from L2 | Accepted PutM/PutAck and GetS/DATA_E transaction matching, L2 hit, no DRAM/owner stream, and independent dirty-data/Directory model |
| `cpu.same_line_dual_lane` | `same_line_dual_lane` | Both CPU lanes read then write disjoint bytes of one line concurrently | Independent byte-accurate scoreboard and final readback |
| `litmus.message_passing` | `litmus_message_passing` | Core0 completes DATA then READY stores; Core1 observes READY and the latest DATA on distinct lines | Independent byte-accurate MESI/data scoreboard and accepted Directory metadata monitor |
| `false_sharing.same_line` | `false_sharing_same_line` | Two cores repeatedly write different words in one 64-byte line | Independent data scoreboard, snoop/request monitor, and final word readback |
| `false_sharing.separate_lines` | `false_sharing_separate_lines` | Matched two-core write workload on distinct 64-byte lines | Independent data scoreboard and final word readback |
| `false_sharing.final_data` | `false_sharing_data_checked` | A/B cases preserve both final word values | Independent architectural data scoreboard |
| `litmus.generation_100` | `litmus_generation_counter_100` | 100 distinct DATA/READY/ACK generations complete without skip, duplicate consumption, or stale data | Independent scoreboard, generation sequence checker, and Directory monitor |
| `litmus.generation_backpressure` | `litmus_generation_backpressure` | Generation handshake remains correct with memory request/response gaps and CPU response stalls | Ready/valid driver checks, memory agent stall counters, and scoreboard |
| `cpu.seeded_random` | `randomized_seeded_regression` | Four reproducible mixed read/write seeds pass the independent model | Seeded Python sequence, byte-accurate MESI/data scoreboard and protocol error output |
| `cpu.random_dual_lane` | `random_dual_lane_pairs` | Seeded regression issues independent requests on both packed CPU lanes | Single dual-core driver and per-core response matching |
| `coherence.dirty_owner_fill_port` | `dirty_owner_snoop_during_l2_fill` | Both core directions transfer an M-owner line while an unrelated L2 refill is active | Eight-beat owner-data scoreboard, independent Directory model, and shared L2 write-port collision monitor |
| `directory.stale_upgrade_recovery` | `stale_upgrade_recovery` | A queued shared-copy Upgrade is invalidated by the winning peer Upgrade, then recovers ownership | Independent byte-accurate MESI model, accepted request/grant order, owner-data beats, and Directory commit monitor |
| `cross.cold_read_from_memory` | Cross: `I:from_I:read:core0:source_memory:l2_miss:snoop_none:beats_8` | Invalid L1 cold GetS from memory after an L2 miss, with no snoop and an eight-beat line transfer | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.remote_m_owner_read` | Cross: `I:from_M:read:core0:source_remote_owner:l2_hit:snoop_core1:beats_8` | Core0 GetS while Core1 owns M, sourced from the remote owner with an eight-beat transfer | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.remote_m_owner_read_core1` | Cross: `I:from_M:read:core1:source_remote_owner:l2_hit:snoop_core0:beats_8` | Core1 GetS while Core0 owns M, including an overlapping independent Directory context | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.shared_upgrade_snoop` | Cross: `S:from_S:write:core1:source_l1:l2_none:snoop_core0:beats_0` | Core1 S-to-M upgrade snoops Core0 without a line-data transfer | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.modified_hit_masked_store` | Cross: `M:from_I:write:core0:source_l1:l2_none:snoop_none:beats_0` | Core0 byte-masked M-hit store updates only selected byte lanes | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.l2_hit_after_l1_eviction` | Cross: `I:from_I:read:core0:source_shared_l2:l2_hit:snoop_none:beats_8` | L1-evicted line refills from shared L2 without a snoop | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.lookup_conflict_during_transfer` | Cross: `interleaving:active_transfer_distinct_address_ready_stall` | Another line request is blocked during an owner-transfer lookup while randomized memory ready stalls are active | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.lookup_conflict_during_grant` | Cross: `interleaving:active_grant_distinct_address_ready_stall` | Another line request is blocked during a grant lookup while randomized memory ready stalls are active | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.dirty_owner_waits_for_fill_port` | Cross: `interleaving:dirty_owner_waits_for_l2_fill_port` | Dirty owner writeback waits until the refill releases the shared L2 array port | CoherenceScoreboard MESI/data/Directory checks plus accepted request, snoop-beat, and Directory-commit monitor checks |
| `cross.message_passing` | Cross: `interleaving:message_passing_distinct_lines` | Ordered producer DATA/READY stores are observed by the consumer on separate lines | CoherenceScoreboard byte-accurate data/MESI checks, plus test-specific READY/ACK, address separation, and accepted transaction checks |
| `cross.false_sharing` | Cross: `interleaving:false_sharing_same_line_ping_pong` | Same-line different-word stores create ownership traffic absent from matched separate-line stores | CoherenceScoreboard byte-accurate data/MESI checks, plus test-specific READY/ACK, address separation, and accepted transaction checks |
| `cross.generation_counter` | Cross: `interleaving:data_ready_ack_100_generations` | 100 monotonic generations cross producer/consumer with legal backpressure | CoherenceScoreboard byte-accurate data/MESI checks, plus test-specific READY/ACK, address separation, and accepted transaction checks |
| `cross.mshr_two_context_memory_backpressure` | Cross: `interleaving:distinct_set_contexts_read_stalled` | Two different-set contexts remain allocated while memory request and response channels are stalled | Directory MSHR bank checker for context lifecycle, request/response ID routing, stable payloads, and progress under the stated fairness assumptions |
| `cross.replacement_put_s_snoop_core0` | Cross: `interleaving:put_s_snoop_core0` | Core0 PutS overlaps Core1 same-line GetM and reaches the replacement replay path | Independent replacement victim model, accepted Put/Snoop transaction monitor, and final MESI/data/Directory checks |
| `cross.replacement_put_s_snoop_core1` | Cross: `interleaving:put_s_snoop_core1` | Core1 PutS overlaps Core0 same-line GetM and reaches the replacement replay path | Independent replacement victim model, accepted Put/Snoop transaction monitor, and final MESI/data/Directory checks |
| `cross.replacement_put_e_snoop_core0` | Cross: `interleaving:put_e_snoop_core0` | Core0 PutE overlaps Core1 same-line GetS and reaches the replacement replay path | Independent replacement victim model, accepted Put/Snoop transaction monitor, and final MESI/data/Directory checks |
| `cross.replacement_put_e_snoop_core1` | Cross: `interleaving:put_e_snoop_core1` | Core1 PutE overlaps Core0 same-line GetS and reaches the replacement replay path | Independent replacement victim model, accepted Put/Snoop transaction monitor, and final MESI/data/Directory checks |
| `cross.replacement_put_m_snoop_core0` | Cross: `interleaving:put_m_snoop_core0` | Core0 dirty PutM overlaps Core1 same-line GetS and reaches the replacement replay path | Independent replacement victim model, accepted Put/Snoop transaction monitor, and final MESI/data/Directory checks |
| `cross.replacement_put_m_snoop_core1` | Cross: `interleaving:put_m_snoop_core1` | Core1 dirty PutM overlaps Core0 same-line GetS and reaches the replacement replay path | Independent replacement victim model, accepted Put/Snoop transaction monitor, and final MESI/data/Directory checks |

## Tool support and limits

- This run uses the workspace OSS CAD Suite Verilator 5.053 development build. The build requests line, branch, toggle, and FSM instrumentation; the merged native report is generated by verilator_coverage summary/hier.
- Branch points are reported only where Verilator elaborates a branch point. FSM extraction is experimental and conservative: 0 extracted state/arc points means N/A for this design/run, not 0% design FSM coverage.
- Verilator emitted a COVERIGN warning for one TB FSM whose state variable is assigned multiple times in a reset branch; that machine was not extracted. FSM percentages therefore cover only machines Verilator extracted, not every RTL/TB state variable.
- Toggle points may be absent for signals filtered by Verilator defaults (including underscore-prefixed signals unless coverage-underscore is enabled), unsupported/generated constructs, or signals optimized away. Report emitted points only; no denominator is inferred from RTL declarations.
- Hierarchy summaries collapse some hierarchy paths and are not precise per-instance results. The source/module table uses native point identity grouped by original source path.
- Product sources outside the selected simulation top or without executable coverage points are N/A. The AXI top, CSR and some uninstantiated wrappers require their own elaborated block run for meaningful runtime coverage.
- Branch/toggle/FSM instrumentation changes only measurement. Existing test commands, transaction sequences, and expected behavior are unchanged.

## Baseline interpretation

This report freezes the corrected counting boundary. Product RTL is exactly the set in Coherence.files.f, so source folders such as coherence/, interconnect/, common/, and bus/ cannot silently fall into Other. Testbench and Generated/Other records remain separate. Missed lines are reviewed individually and are not automatically waived.

PPA, physical SRAM mapping, timing signoff, and full-system CPU memory ordering are outside this coverage audit.
