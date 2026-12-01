# RTL Code Coverage Release Gate

**Decision: OPEN**

- Repository HEAD: `488a85cd05d124f6f3c08a8cf4de6611411e5d18`
- Verification source fingerprint: `624c86272c6ef7a9aaa0b0cd45d94759c03f5aa308aca9f667d05658dbb765d0`
- Raw points inventoried: 80268; zero-count points requiring review: 28098
- Raw-hit execution attestations: 52170/52170; unattested hits: 0
- Zero-point decisions recorded: 0 (COVERED=0, PROVEN_UNREACHABLE=0, REVIEWED_WAIVER=0, OPEN=0, BLOCKED=0); zero OPEN/BLOCKED: 28098
- Archived stale historical decisions: 19; unreviewed zero-count rows: 28098
- Reviewed waivers accepted: 0

Coverage remains separated by elaborated top and metric; these tables are not summed across datasets.
RAW_COVERED means only that a nonzero point was observed in the exact hashed dataset under the recorded Top/source/tool/test/checker contract and required regression. It does not establish functional correctness; key protocol behavior requires the independent Functional-System Evidence Gate. Candidate counts exclude only independently reviewed unreachable/waiver points.

| Dataset | Metric | Raw hit/total | Candidate hit/total after approved exclusions | Candidate misses |
| --- | --- | ---: | ---: | ---: |
| axi_subsystem | branch | 561/708 | 561/708 | 147 |
| axi_subsystem | fsm_arc | 2/12 | 2/12 | 10 |
| axi_subsystem | fsm_state | 12/14 | 12/14 | 2 |
| axi_subsystem | line | 943/1129 | 943/1129 | 186 |
| axi_subsystem | toggle | 16631/34696 | 16631/34696 | 18065 |
| bus_blocks | branch | 70/76 | 70/76 | 6 |
| bus_blocks | line | 68/68 | 68/68 | 0 |
| bus_blocks | toggle | 1100/2450 | 1100/2450 | 1350 |
| directory_controller | branch | 31/46 | 31/46 | 15 |
| directory_controller | line | 122/186 | 122/186 | 64 |
| directory_controller | toggle | 250/616 | 250/616 | 366 |
| directory_mshr_bank | branch | 98/128 | 98/128 | 30 |
| directory_mshr_bank | line | 170/293 | 170/293 | 123 |
| directory_mshr_bank | toggle | 1065/2920 | 1065/2920 | 1855 |
| main_subsystem | branch | 632/632 | 632/632 | 0 |
| main_subsystem | fsm_arc | 6/12 | 6/12 | 6 |
| main_subsystem | fsm_state | 8/14 | 8/14 | 6 |
| main_subsystem | line | 1053/1053 | 1053/1053 | 0 |
| main_subsystem | toggle | 27668/29838 | 27668/29838 | 2170 |
| mesi_l1_controller | branch | 37/42 | 37/42 | 5 |
| mesi_l1_controller | fsm_arc | 3/6 | 3/6 | 3 |
| mesi_l1_controller | fsm_state | 7/7 | 7/7 | 0 |
| mesi_l1_controller | line | 114/137 | 114/137 | 23 |
| mesi_l1_controller | toggle | 691/1818 | 691/1818 | 1127 |
| shared_l2_directory_array | branch | 65/76 | 65/76 | 11 |
| shared_l2_directory_array | line | 97/107 | 97/107 | 10 |
| shared_l2_directory_array | toggle | 217/2380 | 217/2380 | 2163 |
| shared_line_engine | branch | 44/52 | 44/52 | 8 |
| shared_line_engine | line | 101/104 | 101/104 | 3 |
| shared_line_engine | toggle | 304/648 | 304/648 | 344 |

## Open gate findings by dataset and metric

- axi_subsystem / branch: 147 unresolved finding(s)
- axi_subsystem / fsm_arc: 10 unresolved finding(s)
- axi_subsystem / fsm_state: 2 unresolved finding(s)
- axi_subsystem / line: 186 unresolved finding(s)
- axi_subsystem / toggle: 18065 unresolved finding(s)
- bus_blocks / branch: 6 unresolved finding(s)
- bus_blocks / toggle: 1350 unresolved finding(s)
- directory_controller / branch: 15 unresolved finding(s)
- directory_controller / line: 64 unresolved finding(s)
- directory_controller / toggle: 366 unresolved finding(s)
- directory_mshr_bank / branch: 30 unresolved finding(s)
- directory_mshr_bank / line: 123 unresolved finding(s)
- directory_mshr_bank / toggle: 1855 unresolved finding(s)
- main_subsystem / fsm_arc: 6 unresolved finding(s)
- main_subsystem / fsm_state: 6 unresolved finding(s)
- main_subsystem / toggle: 2170 unresolved finding(s)
- mesi_l1_controller / branch: 5 unresolved finding(s)
- mesi_l1_controller / fsm_arc: 3 unresolved finding(s)
- mesi_l1_controller / line: 23 unresolved finding(s)
- mesi_l1_controller / toggle: 1127 unresolved finding(s)
- shared_l2_directory_array / branch: 11 unresolved finding(s)
- shared_l2_directory_array / line: 10 unresolved finding(s)
- shared_l2_directory_array / toggle: 2163 unresolved finding(s)
- shared_line_engine / branch: 8 unresolved finding(s)
- shared_line_engine / line: 3 unresolved finding(s)
- shared_line_engine / toggle: 344 unresolved finding(s)
- 28098 total point-level/infrastructure finding(s); see the machine-readable gate JSON and point matrix for stable IDs and details.

A PASS requires current source and dataset fingerprints, hashed regression logs for all required gates, valid Test/Checker source contracts, and an individual accepted disposition for every zero-count point. A zero-count point cannot be marked COVERED; it must first be observed in this exact dataset. PROVEN_UNREACHABLE and REVIEWED_WAIVER require evidence and independent approval. Raw hits are never transferred across elaborated Tops, and no disposition changes Raw Coverage.
