# Final Code Coverage Closure: Raw Run Inventory

Each row below is an independent Verilator elaboration/test definition. Values are never summed across the rows. The five-seed AXI top is merged only across those five runs because they share the same build, instrumentation, top and testcase definition.

Coverage ratios are raw observations, not signoff closure by themselves. Functional coverage and Python/Toffee observations are not merged into RTL LCOV or native point counts.

## Full coherent subsystem regression

Main subsystem smoke, multisnoop and five seeded regressions, all from one common subsystem elaboration and coverage definition. The standalone Directory MSHR regression is a separate dataset and is not included here.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 868/1021 | 153 |
| branch | 495/582 | 87 |
| toggle | 20507/28072 | 7565 |
| fsm_state | 12/14 | 2 |
| fsm_arc | 4/12 | 8 |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/bus/axi/MemoryRefillMshrBank.sv` | 37/37 | 32/34 | 433/740 | N/A | N/A |
| `rtl/cluster/DualL1MesiCluster.sv` | 60/71 | 94/104 | 5537/7252 | N/A | N/A |
| `rtl/coherence/SharedLineEngine.sv` | 73/104 | 36/52 | 456/648 | N/A | N/A |
| `rtl/directory/DirectoryController.sv` | 118/186 | 32/46 | 499/616 | N/A | N/A |
| `rtl/directory/DirectoryMshrBank.sv` | 94/104 | 71/86 | 956/2294 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiter.sv` | 5/5 | N/A | 276/414 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiterCore.sv` | 22/22 | 4/4 | 183/260 | N/A | N/A |
| `rtl/interconnect/CpuMmioRouter.sv` | 31/34 | 18/20 | 1509/1872 | N/A | N/A |
| `rtl/interconnect/L2LineWriteArbiter.sv` | 50/50 | 4/4 | 1217/1376 | N/A | N/A |
| `rtl/l1/MesiL1Array.sv` | 61/61 | 54/62 | 1320/2060 | N/A | N/A |
| `rtl/l1/MesiL1Controller.sv` | 104/129 | 31/44 | 1277/1538 | 12/14 | 4/12 |
| `rtl/l1/MesiL1SnoopArbiter.sv` | 6/6 | N/A | 195/272 | N/A | N/A |
| `rtl/l2/SharedL2DirectoryArray.sv` | 76/80 | 67/74 | 1004/1336 | N/A | N/A |
| `rtl/top/CoherentCacheSubsystem.sv` | 131/132 | 52/52 | 5645/7394 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/bus/apb/CachePerformanceCsr.sv`
- `rtl/bus/axi/LineMemoryAxi4Adapter.sv`
- `rtl/common/CoherenceProtocol.sv`
- `rtl/top/CoherentCacheAxiSubsystem.sv`

## AXI cache subsystem E2E (five fixed seeds)

Five official AXI E2E seeds merged only within this identical top/build/test definition.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 923/1097 | 174 |
| branch | 542/658 | 116 |
| toggle | 16056/32930 | 16874 |
| fsm_state | 12/14 | 2 |
| fsm_arc | 2/12 | 10 |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/bus/apb/CachePerformanceCsr.sv` | 13/17 | 7/8 | 117/558 | N/A | N/A |
| `rtl/bus/axi/LineMemoryAxi4Adapter.sv` | 50/51 | 57/68 | 785/1892 | N/A | N/A |
| `rtl/bus/axi/MemoryRefillMshrBank.sv` | 37/37 | 32/34 | 274/740 | N/A | N/A |
| `rtl/cluster/DualL1MesiCluster.sv` | 53/71 | 90/104 | 4152/7252 | N/A | N/A |
| `rtl/coherence/SharedLineEngine.sv` | 66/104 | 34/52 | 304/648 | N/A | N/A |
| `rtl/directory/DirectoryController.sv` | 117/186 | 31/46 | 284/616 | N/A | N/A |
| `rtl/directory/DirectoryMshrBank.sv` | 95/104 | 74/86 | 627/2294 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiter.sv` | 5/5 | N/A | 155/414 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiterCore.sv` | 22/22 | 4/4 | 105/260 | N/A | N/A |
| `rtl/interconnect/CpuMmioRouter.sv` | 29/34 | 9/20 | 863/1872 | N/A | N/A |
| `rtl/interconnect/L2LineWriteArbiter.sv` | 50/50 | 4/4 | 1000/1376 | N/A | N/A |
| `rtl/l1/MesiL1Array.sv` | 61/61 | 53/62 | 807/2060 | N/A | N/A |
| `rtl/l1/MesiL1Controller.sv` | 104/129 | 28/44 | 907/1538 | 12/14 | 2/12 |
| `rtl/l1/MesiL1SnoopArbiter.sv` | 6/6 | N/A | 63/272 | N/A | N/A |
| `rtl/l2/SharedL2DirectoryArray.sv` | 76/80 | 67/74 | 599/1336 | N/A | N/A |
| `rtl/top/CoherentCacheAxiSubsystem.sv` | 8/8 | N/A | 1241/2408 | N/A | N/A |
| `rtl/top/CoherentCacheSubsystem.sv` | 131/132 | 52/52 | 3773/7394 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/common/CoherenceProtocol.sv`

## DirectoryController block

Standalone DirectoryController directed TB.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 122/186 | 64 |
| branch | 31/46 | 15 |
| toggle | 250/616 | 366 |
| fsm_state | N/A | N/A |
| fsm_arc | N/A | N/A |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/directory/DirectoryController.sv` | 122/186 | 31/46 | 250/616 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/bus/apb/CachePerformanceCsr.sv`
- `rtl/bus/axi/LineMemoryAxi4Adapter.sv`
- `rtl/bus/axi/MemoryRefillMshrBank.sv`
- `rtl/cluster/DualL1MesiCluster.sv`
- `rtl/coherence/SharedLineEngine.sv`
- `rtl/common/CoherenceProtocol.sv`
- `rtl/directory/DirectoryMshrBank.sv`
- `rtl/interconnect/CoherenceRequestArbiter.sv`
- `rtl/interconnect/CoherenceRequestArbiterCore.sv`
- `rtl/interconnect/CpuMmioRouter.sv`
- `rtl/interconnect/L2LineWriteArbiter.sv`
- `rtl/l1/MesiL1Array.sv`
- `rtl/l1/MesiL1Controller.sv`
- `rtl/l1/MesiL1SnoopArbiter.sv`
- `rtl/l2/SharedL2DirectoryArray.sv`
- `rtl/top/CoherentCacheAxiSubsystem.sv`
- `rtl/top/CoherentCacheSubsystem.sv`

## DirectoryMshrBank block

Standalone four-context MSHR directed/stress TB, including transfer-start backpressure.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 167/290 | 123 |
| branch | 101/132 | 31 |
| toggle | 1063/2910 | 1847 |
| fsm_state | N/A | N/A |
| fsm_arc | N/A | N/A |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/directory/DirectoryController.sv` | 63/186 | 20/46 | 276/616 | N/A | N/A |
| `rtl/directory/DirectoryMshrBank.sv` | 104/104 | 81/86 | 787/2294 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/bus/apb/CachePerformanceCsr.sv`
- `rtl/bus/axi/LineMemoryAxi4Adapter.sv`
- `rtl/bus/axi/MemoryRefillMshrBank.sv`
- `rtl/cluster/DualL1MesiCluster.sv`
- `rtl/coherence/SharedLineEngine.sv`
- `rtl/common/CoherenceProtocol.sv`
- `rtl/interconnect/CoherenceRequestArbiter.sv`
- `rtl/interconnect/CoherenceRequestArbiterCore.sv`
- `rtl/interconnect/CpuMmioRouter.sv`
- `rtl/interconnect/L2LineWriteArbiter.sv`
- `rtl/l1/MesiL1Array.sv`
- `rtl/l1/MesiL1Controller.sv`
- `rtl/l1/MesiL1SnoopArbiter.sv`
- `rtl/l2/SharedL2DirectoryArray.sv`
- `rtl/top/CoherentCacheAxiSubsystem.sv`
- `rtl/top/CoherentCacheSubsystem.sv`

## SharedLineEngine block

Standalone immediate/delayed grant read, refill, PutM, multi-sharer clean victim, dirty-owner writeback, backpressure and selected protocol fault cases.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 101/104 | 3 |
| branch | 44/52 | 8 |
| toggle | 304/648 | 344 |
| fsm_state | N/A | N/A |
| fsm_arc | N/A | N/A |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/coherence/SharedLineEngine.sv` | 101/104 | 44/52 | 304/648 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/bus/apb/CachePerformanceCsr.sv`
- `rtl/bus/axi/LineMemoryAxi4Adapter.sv`
- `rtl/bus/axi/MemoryRefillMshrBank.sv`
- `rtl/cluster/DualL1MesiCluster.sv`
- `rtl/common/CoherenceProtocol.sv`
- `rtl/directory/DirectoryController.sv`
- `rtl/directory/DirectoryMshrBank.sv`
- `rtl/interconnect/CoherenceRequestArbiter.sv`
- `rtl/interconnect/CoherenceRequestArbiterCore.sv`
- `rtl/interconnect/CpuMmioRouter.sv`
- `rtl/interconnect/L2LineWriteArbiter.sv`
- `rtl/l1/MesiL1Array.sv`
- `rtl/l1/MesiL1Controller.sv`
- `rtl/l1/MesiL1SnoopArbiter.sv`
- `rtl/l2/SharedL2DirectoryArray.sv`
- `rtl/top/CoherentCacheAxiSubsystem.sv`
- `rtl/top/CoherentCacheSubsystem.sv`

## MesiL1Controller block

Standalone controller refill, snoop, reset and malformed-beat tests.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 110/135 | 25 |
| branch | 39/44 | 5 |
| toggle | 694/1810 | 1116 |
| fsm_state | 7/7 | 0 |
| fsm_arc | 3/6 | 3 |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/l1/MesiL1Controller.sv` | 104/129 | 39/44 | 596/1538 | 7/7 | 3/6 |
| `rtl/l1/MesiL1SnoopArbiter.sv` | 6/6 | N/A | 98/272 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/bus/apb/CachePerformanceCsr.sv`
- `rtl/bus/axi/LineMemoryAxi4Adapter.sv`
- `rtl/bus/axi/MemoryRefillMshrBank.sv`
- `rtl/cluster/DualL1MesiCluster.sv`
- `rtl/coherence/SharedLineEngine.sv`
- `rtl/common/CoherenceProtocol.sv`
- `rtl/directory/DirectoryController.sv`
- `rtl/directory/DirectoryMshrBank.sv`
- `rtl/interconnect/CoherenceRequestArbiter.sv`
- `rtl/interconnect/CoherenceRequestArbiterCore.sv`
- `rtl/interconnect/CpuMmioRouter.sv`
- `rtl/interconnect/L2LineWriteArbiter.sv`
- `rtl/l1/MesiL1Array.sv`
- `rtl/l2/SharedL2DirectoryArray.sv`
- `rtl/top/CoherentCacheAxiSubsystem.sv`
- `rtl/top/CoherentCacheSubsystem.sv`

## SharedL2DirectoryArray block

Standalone L2 array lookup, stream, victim and malformed-write tests.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 76/80 | 4 |
| branch | 65/74 | 9 |
| toggle | 203/1790 | 1587 |
| fsm_state | N/A | N/A |
| fsm_arc | N/A | N/A |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/l2/SharedL2DirectoryArray.sv` | 76/80 | 65/74 | 203/1790 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/bus/apb/CachePerformanceCsr.sv`
- `rtl/bus/axi/LineMemoryAxi4Adapter.sv`
- `rtl/bus/axi/MemoryRefillMshrBank.sv`
- `rtl/cluster/DualL1MesiCluster.sv`
- `rtl/coherence/SharedLineEngine.sv`
- `rtl/common/CoherenceProtocol.sv`
- `rtl/directory/DirectoryController.sv`
- `rtl/directory/DirectoryMshrBank.sv`
- `rtl/interconnect/CoherenceRequestArbiter.sv`
- `rtl/interconnect/CoherenceRequestArbiterCore.sv`
- `rtl/interconnect/CpuMmioRouter.sv`
- `rtl/interconnect/L2LineWriteArbiter.sv`
- `rtl/l1/MesiL1Array.sv`
- `rtl/l1/MesiL1Controller.sv`
- `rtl/l1/MesiL1SnoopArbiter.sv`
- `rtl/top/CoherentCacheAxiSubsystem.sv`
- `rtl/top/CoherentCacheSubsystem.sv`

## Bus blocks

Standalone AXI line adapter and APB CSR tests, including malformed response and outstanding-ID cases.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 67/68 | 1 |
| branch | 70/76 | 6 |
| toggle | 1100/2450 | 1350 |
| fsm_state | N/A | N/A |
| fsm_arc | N/A | N/A |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/bus/apb/CachePerformanceCsr.sv` | 16/17 | 8/8 | 433/558 | N/A | N/A |
| `rtl/bus/axi/LineMemoryAxi4Adapter.sv` | 51/51 | 62/68 | 667/1892 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/bus/axi/MemoryRefillMshrBank.sv`
- `rtl/cluster/DualL1MesiCluster.sv`
- `rtl/coherence/SharedLineEngine.sv`
- `rtl/common/CoherenceProtocol.sv`
- `rtl/directory/DirectoryController.sv`
- `rtl/directory/DirectoryMshrBank.sv`
- `rtl/interconnect/CoherenceRequestArbiter.sv`
- `rtl/interconnect/CoherenceRequestArbiterCore.sv`
- `rtl/interconnect/CpuMmioRouter.sv`
- `rtl/interconnect/L2LineWriteArbiter.sv`
- `rtl/l1/MesiL1Array.sv`
- `rtl/l1/MesiL1Controller.sv`
- `rtl/l1/MesiL1SnoopArbiter.sv`
- `rtl/l2/SharedL2DirectoryArray.sv`
- `rtl/top/CoherentCacheAxiSubsystem.sv`
- `rtl/top/CoherentCacheSubsystem.sv`

## Interpretation limits

- Verilator line, branch, toggle and FSM metrics have separate denominators. FSM metrics include only state machines extracted by this Verilator build; a zero denominator means no extracted machine, not zero design FSM coverage.
- Toggle totals are affected by Verilator instrumentation filters, optimization and elaboration. They are point totals for emitted signals, not all declared RTL bits.
- Python/Toffee uses a different simulator wrapper and does not emit compatible Verilator coverage points. Its passing tests are cited as separate functional evidence; its coverage is not added to RTL reports.
- Source lines absent from an LCOV file have no executable line point in that elaboration. Package-only files can legitimately emit no runtime point; wrapper files may still emit points in the AXI top even when absent in the selected non-AXI subsystem run.
- Block and subsystem coverage are separately reported. They must not be arithmetically combined because parameterization, elaborated hierarchy and stimulus differ.
