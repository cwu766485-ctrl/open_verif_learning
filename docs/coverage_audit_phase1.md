# Phase 1 Coverage Infrastructure Audit and Baseline Freeze

Generated from the full regression artifacts on 2026-11-30 00:14 +08.

## Scope and source accounting

No RTL behavior, interface, testcase sequence, Functional Coverage Bin ID, or waiver was changed. Product RTL classification uses exact normalized path membership in rtl/Coherence.files.f.

- RTL Source Manifest: **18 files**; Verilator __verFiles.dat RTL source set: **18 files**; exact match: **PASS**.
- LCOV source records: **33**; product RTL manifest files with executable line points: **14**; files with no line points in this selected top/run: **4**.
- A manifest source with no executable LCOV line points is reported as N/A, not as 0% coverage. Such files can still be parsed/compiled but may be packages, unelaborated top wrappers, or blocks outside this simulation top.

### LCOV line reconciliation

Each normalized (source, line) record is counted once. Hit + missed must equal total in every category and globally.

| Category | Hit | Total | Missed | Reconciliation |
| --- | ---: | ---: | ---: | --- |
| Product RTL | 1053 | 1053 | 0 | 1053 + 0 = 1053 |
| Testbench | 1510 | 1541 | 31 | 1510 + 31 = 1541 |
| Generated/Other | 0 | 0 | 0 | 0 + 0 = 0 |
| **All source records** | **2563** | **2594** | **31** | **2563 + 31 = 2594** |

## Native Verilator coverage by source category

Native point totals are parsed from merged coverage.dat by point type; point hit means count > 0. These are independent of LCOV DA line totals.

| Category | Branch hit/total | Toggle hit/total | FSM state hit/total | FSM arc hit/total |
| --- | ---: | ---: | ---: | ---: |
| Product RTL | 632/632 | 27138/29838 | 14/14 | 12/12 |
| Testbench | 309/392 | 5222/6632 | N/A (0 points) | N/A (0 points) |
| Generated/Other | N/A (0 points) | N/A (0 points) | N/A (0 points) | N/A (0 points) |

## Product RTL module raw coverage

Line columns use unique LCOV source-line records. Native columns use point records from coverage.dat. N/A means this build/run emitted no points of that type for the source.

| RTL Source | Line hit/total | Line missed | Branch hit/total | Toggle hit/total | FSM state hit/total | FSM arc hit/total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `rtl/bus/apb/CachePerformanceCsr.sv` | N/A | N/A | N/A | N/A | N/A | N/A |
| `rtl/bus/axi/LineMemoryAxi4Adapter.sv` | N/A | N/A | N/A | N/A | N/A | N/A |
| `rtl/bus/axi/MemoryRefillMshrBank.sv` | 37/37 | 0 | 34/34 | 656/740 | N/A | N/A |
| `rtl/cluster/DualL1MesiCluster.sv` | 79/79 | 0 | 152/152 | 7208/7764 | N/A | N/A |
| `rtl/coherence/SharedLineEngine.sv` | 104/104 | 0 | 52/52 | 508/648 | N/A | N/A |
| `rtl/common/CoherenceProtocol.sv` | N/A | N/A | N/A | N/A | N/A | N/A |
| `rtl/directory/DirectoryController.sv` | 186/186 | 0 | 46/46 | 535/616 | N/A | N/A |
| `rtl/directory/DirectoryMshrBank.sv` | 107/107 | 0 | 82/82 | 1872/2304 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiter.sv` | 5/5 | 0 | N/A | 354/414 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiterCore.sv` | 22/22 | 0 | 4/4 | 224/260 | N/A | N/A |
| `rtl/interconnect/CpuMmioRouter.sv` | 34/34 | 0 | 20/20 | 1814/1872 | N/A | N/A |
| `rtl/interconnect/L2LineWriteArbiter.sv` | 50/50 | 0 | 4/4 | 1304/1376 | N/A | N/A |
| `rtl/l1/MesiL1Array.sv` | 62/62 | 0 | 62/62 | 1979/2072 | N/A | N/A |
| `rtl/l1/MesiL1Controller.sv` | 131/131 | 0 | 42/42 | 1408/1546 | 14/14 | 12/12 |
| `rtl/l1/MesiL1SnoopArbiter.sv` | 6/6 | 0 | N/A | 236/272 | N/A | N/A |
| `rtl/l2/SharedL2DirectoryArray.sv` | 107/107 | 0 | 76/76 | 1844/1970 | N/A | N/A |
| `rtl/top/CoherentCacheAxiSubsystem.sv` | N/A | N/A | N/A | N/A | N/A | N/A |
| `rtl/top/CoherentCacheSubsystem.sv` | 123/123 | 0 | 58/58 | 7196/7984 | N/A | N/A |

## Every uncovered Product RTL line (0 lines)

Each missed executable source line is linked to its original RTL path and line. Categories are source-context review labels: the default/FSM label is only an unreachability candidate, never a proof; error labels identify checks/actions, and legal/recovery labels identify paths for which directed stimulus is appropriate. No category automatically waives a line.

| Review category | Lines |
| --- | ---: |

| Source line | Review category | Source text |
| --- | --- | --- |

## Uncovered-line review and suggested testpoints

| RTL module | Raw gap | Suggested Testpoint / checker |
| --- | ---: | --- |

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
