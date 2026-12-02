# RTL Code Coverage Release Gate

**Decision: OPEN**

- Repository HEAD: `fef31448af3934f36fe7eb23456849ca34da13c9`
- Verification source fingerprint: `9455197d1dacc8b60f181c3bac3f000c6a6d14a685e3c542678a4426ff7dca2b`
- Raw points inventoried: 80268; zero-count points requiring review: 11028
- Raw-hit execution attestations: 0/69240; unattested hits: 69240
- Zero-point decisions recorded: 0 (COVERED=0, PROVEN_UNREACHABLE=0, REVIEWED_WAIVER=0, OPEN=0, BLOCKED=0); zero OPEN/BLOCKED: 11028
- Archived stale historical decisions: 19; unreviewed zero-count rows: 11028
- Reviewed waivers accepted: 0

Coverage remains separated by elaborated top and metric; these tables are not summed across datasets.
RAW_COVERED means only that a nonzero point was observed in the exact hashed dataset under the recorded Top/source/tool/test/checker contract and required regression. It does not establish functional correctness; key protocol behavior requires the independent Functional-System Evidence Gate. Candidate counts exclude only independently reviewed unreachable/waiver points.

| Dataset | Metric | Raw hit/total | Candidate hit/total after approved exclusions | Candidate misses |
| --- | --- | ---: | ---: | ---: |
| axi_subsystem | branch | 626/708 | 626/708 | 82 |
| axi_subsystem | fsm_arc | 6/12 | 6/12 | 6 |
| axi_subsystem | fsm_state | 12/14 | 12/14 | 2 |
| axi_subsystem | line | 990/1129 | 990/1129 | 139 |
| axi_subsystem | toggle | 30680/34696 | 30680/34696 | 4016 |
| bus_blocks | branch | 75/76 | 75/76 | 1 |
| bus_blocks | line | 68/68 | 68/68 | 0 |
| bus_blocks | toggle | 1110/2450 | 1110/2450 | 1340 |
| directory_controller | branch | 45/46 | 45/46 | 1 |
| directory_controller | line | 182/186 | 182/186 | 4 |
| directory_controller | toggle | 264/616 | 264/616 | 352 |
| directory_mshr_bank | branch | 127/128 | 127/128 | 1 |
| directory_mshr_bank | line | 289/293 | 289/293 | 4 |
| directory_mshr_bank | toggle | 2525/2920 | 2525/2920 | 395 |
| main_subsystem | branch | 632/632 | 632/632 | 0 |
| main_subsystem | fsm_arc | 6/12 | 6/12 | 6 |
| main_subsystem | fsm_state | 8/14 | 8/14 | 6 |
| main_subsystem | line | 1053/1053 | 1053/1053 | 0 |
| main_subsystem | toggle | 27674/29838 | 27674/29838 | 2164 |
| mesi_l1_controller | branch | 41/42 | 41/42 | 1 |
| mesi_l1_controller | fsm_arc | 6/6 | 6/6 | 0 |
| mesi_l1_controller | fsm_state | 7/7 | 7/7 | 0 |
| mesi_l1_controller | line | 131/137 | 131/137 | 6 |
| mesi_l1_controller | toggle | 737/1818 | 737/1818 | 1081 |
| shared_l2_directory_array | branch | 75/76 | 75/76 | 1 |
| shared_l2_directory_array | line | 105/107 | 105/107 | 2 |
| shared_l2_directory_array | toggle | 1298/2380 | 1298/2380 | 1082 |
| shared_line_engine | branch | 52/52 | 52/52 | 0 |
| shared_line_engine | line | 101/104 | 101/104 | 3 |
| shared_line_engine | toggle | 315/648 | 315/648 | 333 |

## Open gate findings by dataset and metric

- axi_subsystem / branch: 82 unresolved finding(s)
- axi_subsystem / fsm_arc: 6 unresolved finding(s)
- axi_subsystem / fsm_state: 2 unresolved finding(s)
- axi_subsystem / line: 139 unresolved finding(s)
- axi_subsystem / toggle: 4016 unresolved finding(s)
- bus_blocks / branch: 1 unresolved finding(s)
- bus_blocks / toggle: 1340 unresolved finding(s)
- directory_controller / branch: 1 unresolved finding(s)
- directory_controller / line: 4 unresolved finding(s)
- directory_controller / toggle: 352 unresolved finding(s)
- directory_mshr_bank / branch: 1 unresolved finding(s)
- directory_mshr_bank / line: 4 unresolved finding(s)
- directory_mshr_bank / toggle: 395 unresolved finding(s)
- main_subsystem / fsm_arc: 6 unresolved finding(s)
- main_subsystem / fsm_state: 6 unresolved finding(s)
- main_subsystem / toggle: 2164 unresolved finding(s)
- manifest / infrastructure: 9 unresolved finding(s)
- mesi_l1_controller / branch: 1 unresolved finding(s)
- mesi_l1_controller / line: 6 unresolved finding(s)
- mesi_l1_controller / toggle: 1081 unresolved finding(s)
- shared_l2_directory_array / branch: 1 unresolved finding(s)
- shared_l2_directory_array / line: 2 unresolved finding(s)
- shared_l2_directory_array / toggle: 1082 unresolved finding(s)
- shared_line_engine / line: 3 unresolved finding(s)
- shared_line_engine / toggle: 333 unresolved finding(s)
- 11037 total point-level/infrastructure finding(s); see the machine-readable gate JSON and point matrix for stable IDs and details.

A PASS requires current source and dataset fingerprints, hashed regression logs for all required gates, valid Test/Checker source contracts, and an individual accepted disposition for every zero-count point. A zero-count point cannot be marked COVERED; it must first be observed in this exact dataset. PROVEN_UNREACHABLE and REVIEWED_WAIVER require evidence and independent approval. Raw hits are never transferred across elaborated Tops, and no disposition changes Raw Coverage.
