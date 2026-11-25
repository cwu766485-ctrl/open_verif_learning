# CoherentCacheSubsystem Testplan

## DUT and RTL dependencies

- **DUT:** `CoherentCacheSubsystem` (integrated two-L1 MESI, shared L2 and Directory subsystem).
- **RTL dependencies:** `rtl/Coherence.files.f` (all production RTL dependencies are owned by the canonical coherence filelist).
- **Existing bench:** `tb/CoherentCacheSubsystem_tb.sv`; its stimulus/checkers are unchanged by the move.
- **Shared verification:** the bench contains its existing SV shadow/reference state checks and protocol assertions. Python agents, independent models, scoreboards and coverage tools remain single-source under `dv/`.

## Interface Groups

Two CPU/LSU request-response lanes; L1-to-Directory request/grant/commit; snoop request/response/data; shared L2 lookup/refill/write; backing-memory request/refill/writeback; MMIO; reset/error; protocol and coverage monitors.

## Features, testpoints and checkers

The table is generated as a traceability view of the existing `dv/coverage/coherence_map.json`. It preserves the existing Feature, Testpoint, Checker and Bin ID fields; no bin is added or reclassified.

| Feature | Existing testpoint / testcase | Existing checker | Coverage Bin ID |
|---|---|---|---|
| MESI GetS | PASS: Core0 GetS refill from backing memory | `subsystem_reference_scoreboard_and_protocol_invariants` | `mesi.gets_cold_refill` |
| MESI sharing/intervention | PASS: Core1 GetS shares the full latest line from the M owner | `subsystem_reference_scoreboard_and_protocol_invariants` | `mesi.gets_share_m_owner` |
| MESI GetM / Upgrade | PASS: shared-to-exclusive upgrade invalidates peer; remote read sees M data | `subsystem_reference_scoreboard_and_protocol_invariants` | `mesi.getm_upgrade_s` |
| MESI GetM / intervention | PASS: remote GetM invalidates an M owner and preserves its latest data | `subsystem_reference_scoreboard_and_protocol_invariants` | `mesi.getm_remote_owner` |
| MESI GetM / intervention | PASS: remote GetM invalidates a clean E owner and receives all beats | `subsystem_reference_scoreboard_and_protocol_invariants` | `mesi.getm_remote_clean_e` |
| MESI E-to-M | PASS: E-to-M local write is silent and preserves the full line | `subsystem_reference_scoreboard_and_protocol_invariants` | `mesi.e_to_m_silent` |
| MESI progress | PASS: same-line SnoopRead waits for local E-to-M write commit | `subsystem_reference_scoreboard_and_protocol_invariants` | `mesi.snoop_waits_store_commit` |
| MESI masked write | PASS: byte-masked write is visible after remote owner intervention | `subsystem_reference_scoreboard_and_protocol_invariants` | `mesi.masked_owner_write` |
| Concurrency / same line | PASS: same-line simultaneous GetS/GetM and byte-mask corner cases | `subsystem_reference_scoreboard_and_protocol_invariants` | `cpu_pair.same_line` |
| Concurrency / different lines | PASS: different-address concurrent misses route to the correct cores | `subsystem_reference_scoreboard_and_protocol_invariants` | `cpu_pair.different_lines` |
| Concurrency / Snoop progress | PASS: different-line SnoopInvalidate progresses during a local CPU response stall | `subsystem_reference_scoreboard_and_protocol_invariants` | `cpu_pair.snoop_progress` |
| L1 replacement | PASS: dirty M victim uses PutM, returns to L2, then refills by peer | `subsystem_reference_scoreboard_and_protocol_invariants` | `l1.putm` |
| L1 replacement | PASS: clean E victim is removed with PutE; dirty L2 data is preserved | `subsystem_reference_scoreboard_and_protocol_invariants` | `l1.pute` |
| L1 replacement | PASS: shared S victim is removed with PutS while the peer retains its copy | `subsystem_reference_scoreboard_and_protocol_invariants` | `l1.puts` |
| L2 live victim reclaim | PASS: L2 live victim back-invalidates an M owner and writes back its line | `subsystem_reference_scoreboard_and_protocol_invariants` | `l2.live_u_victim` |
| L2 live victim reclaim | PASS: dirty owner data survives L2 eviction through backing memory | `subsystem_reference_scoreboard_and_protocol_invariants` | `l2.dirty_owner_writeback` |
| L2 shared victim multi-snoop | PASS: DIR_S L2 victim invalidates both sharers and writes back dirty L2 data | `subsystem_reference_scoreboard_and_protocol_invariants` | `l2.shared_multisnoop` |
| MMIO isolation | PASS: MMIO read/write bypasses L1, L2, and backing memory | `subsystem_reference_scoreboard_and_protocol_invariants` | `mmio.bypass` |
| MMIO address decode | PASS: cacheable/MMIO address-domain boundary cases | `subsystem_reference_scoreboard_and_protocol_invariants` | `mmio.address_boundaries` |
| Backpressure | PASS: refill MSHR retains its request while backing-memory data is delayed | `subsystem_reference_scoreboard_and_protocol_invariants` | `backpressure.mem_refill` |
| Backpressure | PASS: memory request/refill and CPU response survive independent stalls | `subsystem_reference_scoreboard_and_protocol_invariants` | `backpressure.independent_channels` |
| Backpressure | PASS: MMIO request and response payloads remain stable under backpressure | `subsystem_reference_scoreboard_and_protocol_invariants` | `backpressure.mmio` |
| Reset cancellation | PASS: reset cancels an active refill without a stale response | `subsystem_reference_scoreboard_and_protocol_invariants` | `reset.refill` |
| Reset cancellation | PASS: reset cancels a backpressured MMIO response | `subsystem_reference_scoreboard_and_protocol_invariants` | `reset.mmio` |
| Reset cancellation | PASS: reset cancels a stalled cache response without replay | `subsystem_reference_scoreboard_and_protocol_invariants` | `reset.cpu_rsp` |
| Reset cancellation | PASS: reset cancels an active owner SnoopData stream | `subsystem_reference_scoreboard_and_protocol_invariants` | `reset.snoop_data` |
| Reset cancellation | PASS: reset cancels a stalled dirty L2 writeback beat | `subsystem_reference_scoreboard_and_protocol_invariants` | `reset.l2_writeback` |
| Main Top raw RTL coverage | R5-MSHR-02: four distinct misses overlap across both cores; natural memory Ready stall holds a transfer offer while all four L1, Directory, and refill contexts are live; all address/ID/data responses retire in per-core order | Four-layer occupancy, transfer output-stability, response-order/data, state-model and error checkers in `four_cpu_miss_pressure.svh`; grant-lock observation is reported separately and is not required by this scenario | Raw RTL evidence only; no new functional Bin ID |
| Main Top raw RTL coverage | R5-MSHR-03: a cold refill is held at memory Ready while GetS requests target dirty-M owner lines across both cores; four L1 MSHRs and at least three Directory contexts overlap before natural backpressure release | `four_context_owner_snoop.svh` checks at least 2 observed owner SnoopData handshakes, all four response IDs/payloads/FIFO order and final state model; does not claim four Directory contexts, three owner-data handshakes, or Context 1-3 Snoop coverage | Raw RTL evidence only; legal protocol traffic |
| Main Top raw RTL coverage | R5-MSHR-04: sweep all 128 L1 set indices, then drive zero/one, AA/55, walking-one and walking-zero words through CPU stores and peer owner-data reads | `r5_data_address_sweep.svh` checks the reference payload at every address/pattern and resets the cache/reference state at phase entry | Raw RTL evidence only; legal protocol traffic |
| Main Top raw RTL coverage | R5-MSHR-05: for each of 128 L1 sets, fill four ways with distinct dirty-owner tags, then issue a fifth line to force pointer-selected replacement | `r5_replacement_pointer_sweep.svh` checks the pointer advances after each refill and checks the evicted dirty line by reading it from the peer | Raw RTL evidence only; legal protocol traffic |
| Main Top raw RTL coverage | R5-MSHR-06: allocate primary and secondary write misses on both CPUs while memory requests are stalled; repeat with all-ones then all-zeros payloads | `r5_mshr_write_payload.svh` checks all four MSHRs, distinct per-core IDs, ordered write responses, committed payload readback, and both toggle directions through the secondary-MSHR write-data registers | Raw RTL evidence only; legal protocol traffic |
| Main Top raw RTL coverage | R5-MSHR-07: keep one miss pending while each CPU streams reads from resident lines with walking address-bit pairs, word offsets, and all-one/all-zero payloads | `r5_hit_under_miss_toggle.svh` checks address/data/ID stability on every bypass response, then verifies the pending miss and the complete two-core state/data model | Raw RTL evidence only; legal protocol traffic |
| Main Top raw RTL coverage | R5-MSHR-08: repeat four simultaneous distinct CPU misses across four complementary address patterns without reset between waves | `r5_four_context_address_toggle.svh` checks all four Directory contexts and refill IDs each wave, primary/secondary response order and data, and the final state model | Raw RTL evidence only; legal protocol traffic |
| Main Top raw RTL coverage | R5-MSHR-09: send full-width MMIO writes/reads with all-one then all-zero data through both CPUs | `r5_mmio_data_toggle.svh` checks write/read payloads, byte masks, address-domain bypass and response ordering through the ordinary MMIO interface | Raw RTL evidence only; legal protocol traffic |
| Main Top raw RTL coverage | R5-MSHR-10: hold the legal memory write response for a dirty L2 victim for three cycles, then release it | `replacement_and_l2_victims.svh` checks the Engine wait state, absence of an early CPU response, and the final refill data | Raw RTL evidence only; legal Ready/Valid backpressure |
| Main Top fault injection | R6 error matrix: inject an early `last` at each primary/secondary CPU refill input and each primary snoop-data input; inject an invalid SnoopRead response into Directory contexts 0–3 | `r6_directed_modes.svh` checks the actual error state/code, absence of a CPU response and grant commit, reset cleanup of all live contexts, and post-reset recovery reads | Independent Fault Raw Coverage; testbench faults are injected only at module data/response inputs, never at state or Ready |
| Main Top reset transition audit | R6 reset sweep: reach Directory states 1–8 in all four contexts, CPU miss states 1–5 in all four primary/secondary instances, and SnoopEngine states 1–4 in both cores; assert external reset and check cleanup/recovery | `r6_directed_modes.svh`; passive `r6_fsm_monitor.svh` logs sampled transitions for Directory, primary/secondary CPU, SnoopEngine, and SharedLineEngine instances | Legal Raw Coverage; retain Native FSM points and RTL-derived monitor evidence as separate datasets |
| Main Top legal branch closure | Simultaneous legal MMIO requests; clean eight-way L2 set pressure; four-way L1 set conflict with Modified victim, PutM writeback, replay, and cross-core data check | `+r6_legal_branch_closure`; CPU/MMIO external interfaces only, payload/order/data checked by the reference model | Legal Raw Coverage; no internal Ready or FSM override |
| Main Top component-boundary fault injection | Malformed refill/metadata/store/line-read payloads at L1 array ports; malformed directory/writeback/invalidate payloads at L2 array ports; stray MMIO response with no owner | `+r6_array_boundary_faults`; each fault checks the component protocol-error result and is followed by reset | Independent Fault Raw Coverage; only child input Valid/payload ports are injected, never Ready or state registers |
| Main Top protocol fault injection | Run separately with `+invalid_snoop_fault_only`; inject a reserved SnoopRead response opcode only at the accepted internal response boundary; verify Directory error code 8 and reset cleanup | Fault-injection checker in `scenario_sequence.svh`; its raw dataset is kept separate from the legal Main Top merge | Raw RTL evidence only; no new functional Bin ID |
| Error handling | PASS: terminal memory read error suppresses success and blocks new requests | `subsystem_reference_scoreboard_and_protocol_invariants` | `error.mem_read` |
| Error handling | PASS: failed write response preserves the valid dirty L2 victim | `subsystem_reference_scoreboard_and_protocol_invariants` | `error.mem_write` |
| Seeded random data/state traffic | PASS: seeded 80-operation coherence/data scoreboard regression seed= | `subsystem_reference_scoreboard_and_protocol_invariants` | `random.seeded_data` |

## Coverage ownership and gaps

- The exact Bin IDs in the table remain owned by `dv/coverage/coherence_map.json`. Directory MSHR bank IDs are collected by its block bench and are mapped separately in `../directory_mshr_bank/testplan.md`.
- Existing directed COV_EVENTs are checked against the map by the existing closure scripts. Seeded/random coverage is limited to what the unchanged testbench actually samples; the directory refactor adds no closure claim.
- Remaining gaps are those reported by the existing coverage closure and gap review, including unhit RTL branches and scenarios not represented in the current map. See [`docs/coherence_coverage_gap_review.md`](../../../docs/coherence_coverage_gap_review.md).
