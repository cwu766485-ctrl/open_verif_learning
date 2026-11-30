# Final Code Coverage Closure: Raw Run Inventory

Each row below is an independent Verilator elaboration/test definition. Values are never summed across the rows. The five-seed AXI top is merged only across those five runs because they share the same build, instrumentation, top and testcase definition.

Coverage ratios are raw observations, not signoff closure by themselves. Functional coverage and Python/Toffee observations are not merged into RTL LCOV or native point counts.

## Full coherent subsystem regression

Main subsystem smoke, multisnoop and five seeded regressions, all from one common subsystem elaboration and coverage definition. The standalone Directory MSHR regression is a separate dataset and is not included here.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 1053/1053 | 0 |
| branch | 632/632 | 0 |
| toggle | 27138/29838 | 2700 |
| fsm_state | 14/14 | 0 |
| fsm_arc | 12/12 | 0 |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/bus/axi/MemoryRefillMshrBank.sv` | 37/37 | 34/34 | 656/740 | N/A | N/A |
| `rtl/cluster/DualL1MesiCluster.sv` | 79/79 | 152/152 | 7208/7764 | N/A | N/A |
| `rtl/coherence/SharedLineEngine.sv` | 104/104 | 52/52 | 508/648 | N/A | N/A |
| `rtl/directory/DirectoryController.sv` | 186/186 | 46/46 | 535/616 | N/A | N/A |
| `rtl/directory/DirectoryMshrBank.sv` | 107/107 | 82/82 | 1872/2304 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiter.sv` | 5/5 | N/A | 354/414 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiterCore.sv` | 22/22 | 4/4 | 224/260 | N/A | N/A |
| `rtl/interconnect/CpuMmioRouter.sv` | 34/34 | 20/20 | 1814/1872 | N/A | N/A |
| `rtl/interconnect/L2LineWriteArbiter.sv` | 50/50 | 4/4 | 1304/1376 | N/A | N/A |
| `rtl/l1/MesiL1Array.sv` | 62/62 | 62/62 | 1979/2072 | N/A | N/A |
| `rtl/l1/MesiL1Controller.sv` | 131/131 | 42/42 | 1408/1546 | 14/14 | 12/12 |
| `rtl/l1/MesiL1SnoopArbiter.sv` | 6/6 | N/A | 236/272 | N/A | N/A |
| `rtl/l2/SharedL2DirectoryArray.sv` | 107/107 | 76/76 | 1844/1970 | N/A | N/A |
| `rtl/top/CoherentCacheSubsystem.sv` | 123/123 | 58/58 | 7196/7984 | N/A | N/A |

No Product RTL points emitted in this run:

- `rtl/bus/apb/CachePerformanceCsr.sv`
- `rtl/bus/axi/LineMemoryAxi4Adapter.sv`
- `rtl/common/CoherenceProtocol.sv`
- `rtl/top/CoherentCacheAxiSubsystem.sv`

## AXI cache subsystem E2E (five fixed seeds)

Five official AXI E2E seeds merged only within this identical top/build/test definition.

| Metric | Hit / total | Miss |
| --- | ---: | ---: |
| line | 941/1127 | 186 |
| branch | 565/714 | 149 |
| toggle | 16631/34696 | 18065 |
| fsm_state | 12/14 | 2 |
| fsm_arc | 2/12 | 10 |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/bus/apb/CachePerformanceCsr.sv` | 13/17 | 7/8 | 117/558 | N/A | N/A |
| `rtl/bus/axi/LineMemoryAxi4Adapter.sv` | 50/51 | 57/68 | 771/1892 | N/A | N/A |
| `rtl/bus/axi/MemoryRefillMshrBank.sv` | 37/37 | 32/34 | 271/740 | N/A | N/A |
| `rtl/cluster/DualL1MesiCluster.sv` | 55/79 | 111/152 | 4120/7764 | N/A | N/A |
| `rtl/coherence/SharedLineEngine.sv` | 65/104 | 29/52 | 272/648 | N/A | N/A |
| `rtl/directory/DirectoryController.sv` | 117/186 | 30/46 | 282/616 | N/A | N/A |
| `rtl/directory/DirectoryMshrBank.sv` | 92/105 | 73/86 | 644/2304 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiter.sv` | 5/5 | N/A | 155/414 | N/A | N/A |
| `rtl/interconnect/CoherenceRequestArbiterCore.sv` | 22/22 | 4/4 | 105/260 | N/A | N/A |
| `rtl/interconnect/CpuMmioRouter.sv` | 29/34 | 9/20 | 855/1872 | N/A | N/A |
| `rtl/interconnect/L2LineWriteArbiter.sv` | 50/50 | 4/4 | 1000/1376 | N/A | N/A |
| `rtl/l1/MesiL1Array.sv` | 62/62 | 52/62 | 817/2072 | N/A | N/A |
| `rtl/l1/MesiL1Controller.sv` | 104/131 | 27/42 | 893/1546 | 12/14 | 2/12 |
| `rtl/l1/MesiL1SnoopArbiter.sv` | 6/6 | N/A | 63/272 | N/A | N/A |
| `rtl/l2/SharedL2DirectoryArray.sv` | 103/107 | 72/78 | 989/1970 | N/A | N/A |
| `rtl/top/CoherentCacheAxiSubsystem.sv` | 8/8 | N/A | 1225/2408 | N/A | N/A |
| `rtl/top/CoherentCacheSubsystem.sv` | 123/123 | 58/58 | 4052/7984 | N/A | N/A |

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
| line | 168/291 | 123 |
| branch | 101/132 | 31 |
| toggle | 1065/2920 | 1855 |
| fsm_state | N/A | N/A |
| fsm_arc | N/A | N/A |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/directory/DirectoryController.sv` | 63/186 | 20/46 | 276/616 | N/A | N/A |
| `rtl/directory/DirectoryMshrBank.sv` | 105/105 | 81/86 | 789/2304 | N/A | N/A |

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
| line | 114/137 | 23 |
| branch | 37/42 | 5 |
| toggle | 691/1818 | 1127 |
| fsm_state | 7/7 | 0 |
| fsm_arc | 3/6 | 3 |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/l1/MesiL1Controller.sv` | 108/131 | 37/42 | 593/1546 | 7/7 | 3/6 |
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
| line | 97/107 | 10 |
| branch | 66/78 | 12 |
| toggle | 217/2380 | 2163 |
| fsm_state | N/A | N/A |
| fsm_arc | N/A | N/A |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/l2/SharedL2DirectoryArray.sv` | 97/107 | 66/78 | 217/2380 | N/A | N/A |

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
| line | 68/68 | 0 |
| branch | 70/76 | 6 |
| toggle | 1100/2450 | 1350 |
| fsm_state | N/A | N/A |
| fsm_arc | N/A | N/A |

| Product RTL source | Line | Branch | Toggle | FSM state | FSM arc |
| --- | ---: | ---: | ---: | ---: | ---: |
| `rtl/bus/apb/CachePerformanceCsr.sv` | 17/17 | 8/8 | 433/558 | N/A | N/A |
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
