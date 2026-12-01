# Round 5 Main Top Coverage Convergence

**Status: OPEN.** The legal Main Top workload now meets the 90% Toggle goal. Line, Branch, FSM State and FSM Arc remain below the requested goals; no fault-only data or standalone block coverage is used to raise these numbers.

## Official legal Main Top result

The merge contains seven raw profiles from one `CoherentCacheSubsystem_tb` build: smoke, L2 multisnoop, and seeds `00000001`, `00001234`, `5EEDC0DE`, `DEADBEEF`, and `2468ACE0`. The invalid-Snoop fault run is separate. The standalone Directory MSHR log is used only by the functional-bin checker, never by the RTL merge.

| Metric | Round 4 | Round 5 legal | Hit gain | Goal | More hits needed |
| --- | ---: | ---: | ---: | ---: | ---: |
| Line | 896/1024 (87.50%) | 904/1025 (88.20%) | +8 | 95% | 70 |
| Branch | 587/684 (85.82%) | 610/688 (88.66%) | +23 | 95% | 44 |
| Toggle | 26131/33746 (77.44%) | 30434/33746 (90.19%) | +4303 | 90% | 0; 62 above target |
| FSM State | 47/80 (58.75%) | 70/80 (87.50%) | +23 | 90% | 2 |
| FSM Arc | 18/70 (25.71%) | 21/70 (30.00%) | +3 | 90% | 42 |

Target hit counts use the Round 5 denominators: 974 lines, 654 branches, 30372 toggles, 72 states, and 63 arcs. The line denominator grew by one and the branch denominator by four from Round 4 as the elaborated RTL point set changed.

## Directed work

- **R5-MSHR-02 — four refill misses:** a legal external memory Ready stall reached four live L1 MSHRs, four Directory contexts and four refill MSHRs. Payload stability and per-core response order were checked. The Directory grant-offer lock was not observed and is not claimed as covered.
- **R5-MSHR-03 — owner data under pressure:** four L1 misses overlapped with Directory peak occupancy of three and two accepted owner SnoopData streams. IDs, data, FIFO order and final MESI state were checked.
- **R5-MSHR-04 — address/data sweep:** all 128 L1 set indices were exercised with zero/one, AA/55, walking-one and walking-zero patterns and peer owner-data reads.
- **R5-MSHR-05 — replacement pointer:** all 128 L1 sets received four fills and a fifth dirty replacement; pointer movement and evicted-line readback were checked.
- **R5-MSHR-06 — primary/secondary write payload:** both CPUs exercised primary and secondary write misses with all-one then all-zero payloads; MSHR contents, IDs, ordered responses and readback were checked.
- **R5-MSHR-07 — hit under miss:** both CPUs streamed checked resident hits across address bits and word offsets while a cold miss remained pending.
- **R5-MSHR-08 — four-context address activity:** four legal refill misses were repeated across four complementary address patterns, checking context mapping and ordered responses.
- **R5-MSHR-09 — MMIO data:** both CPUs performed full-width all-one/zero writes and readbacks through the ordinary MMIO path.
- **R5-MSHR-10 — delayed dirty-victim response:** the memory model held a legal L2-victim write response for three cycles. The Engine remained in its wait state, no CPU response escaped early, and refill data matched after release. This added one Main Top Branch hit.

Three additional exploratory random seeds produced no new Line, Branch, Toggle or FSM points, so they are excluded from the official seven-profile merge.

## Remaining closure work

- **Line:** 121 product RTL lines remain unhit. The largest useful Main Top review targets remain DirectoryController, SharedLineEngine and Directory write-offer backpressure at `DirectoryMshrBank.sv` lines 339–341.
- **Branch:** 78 outcomes remain unhit. Some are error-only; normal Ready/Valid stalls and replacement/snoop interleavings need point-level review and directed stimulus.
- **FSM State:** the ten misses are error states: four `DIR_ERROR`, four primary/secondary `CPU_ERROR`, and two `SNP_ERROR`. Keep fault injection separately reported; it does not close the legal Main Top state result.
- **FSM Arc:** the native extracted result is 21/70. The remaining 49 arcs need an RTL transition/extraction audit, including reset-related points. No arcs are waived.
- **SharedLineEngine grant-read:** lines 348–354 remain unobserved. The Main Top has one serialized L2 line-read producer, so the wait state appears structurally difficult to enter through legal traffic; prove that from RTL/monitor evidence before any disposition.

The separate invalid-Snoop response run passes Directory error-code and reset-cleanup checks. It is not merged into legal RTL coverage. The functional checker reports 38/38 bins when given the seven Main Top logs plus the standalone Directory MSHR functional log; this is separate evidence and does not change the table above.

## Reproducible artifacts

All profiles and reports are under `reports/coherence/r5_round5_final_r5mshr11/`:

- `main_legal_merged.dat` — the seven legal profiles only.
- `main_legal_line.info` and `main_legal.info` — line extraction and functional-closure LCOV input.
- `coherence_closure.md` / `.json` — 38/38 functional-bin result.
- `fault_invalid_snoop.dat` / `.log` — separate fault-only evidence.
- `smoke.log`, `multisnoop.log`, and five `seed_*.log` files — run evidence from the same build.

SHA-256 fingerprints:

| Artifact | SHA-256 |
| --- | --- |
| `main_legal_merged.dat` | `ac49ff53584a63ca239d2f7a326905b091f2eaddf5af2f4d4b5fea30677dd9b9` |
| `main_legal_line.info` | `172c33528195e050481b8aeef0a8cdcdd64edcffb9b7be8fbbb9167530945ede` |
| `fault_invalid_snoop.dat` (separate) | `61bd2e0b2f6f932594f31e40118b42eee0893bf65be144b29875d86738f7e0fe` |
| `CoherentCacheSubsystem.sv` | `aa8a27344d12a6a779adc5226269f25111826238ea733e9811e947a180f1146f` |
| `replacement_and_l2_victims.svh` | `c7ff3480d975cbe1e9126fa3544f29f631c5adb29e62d244295370d0aef896f4` |
| `memory_model.svh` | `f655acc5a592ceabbc25fbb0c40c6678dbf9d45840a50cbbffa94914d5c2a290` |
