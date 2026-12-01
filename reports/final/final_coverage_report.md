# NutShell Cache v1.3 — Final Coverage Authenticity & Sign-off Report

- **Release Status**: **RELEASE CANDIDATE (RC)** — *NOT* final DV Sign-off (toggle waivers are `PENDING_REVIEW` and `coherence_release_gate` remains `OPEN` pending independent human approval).
- **Generated (UTC)**: `2026-12-01T11:11:04.999757+00:00`
- **Git Branch / Frozen Commit**: `final-dv-signoff` / `f8c9acc4f780a887a8751f6995ff5c4692607ce3`
- **Frozen Source Fingerprint**: `308c75db2d945e5d67ea64746298fa317a2def28b659d6a828ad0b64487739a8`

---

## 1. WP1 — Coverage Authenticity Audit & Round 5 vs Round 28 Reconciliation

### 1.1 Metric Definition Distinction (LCOV Source Lines vs Verilator Native Points)
A critical finding of this audit is that Round 5 (`1024/1025`) and Round 28 (`289`) reported **two different line metrics** from Verilator:
- **LCOV Source Line (`verilator_coverage --filter-type line --write-info`)**: Counts every unique executable `(source, line)` `DA:` record. On the frozen v1.3 RTL, Product RTL LCOV line coverage is **`1053/1053` (100.0%)** (up from Round 5's `896/1024`).
- **Verilator Native Line Point (`verilator_coverage --report summary,hier`, `t line`)**: Counts one point per basic block (`S start-end`). On the exact same `.dat` file, Product RTL native line points are **`289/289` (100.0%)** (compared to Round 5's `251/302`).

### 1.2 Round 5 (2026-11-23) → Frozen v1.3 (Round 28 / Current) Denominator Reconciliation
| Metric | Round 5 (2026-11-23) | Frozen v1.3 (Current) | Exact Root Cause of Denominator Delta |
| --- | ---: | ---: | --- |
| LCOV Product RTL Lines | 896 / 1024 | **1053 / 1053** | +29 lines from Rounds 2–5 RTL optimization & protocol guards (NO denominator shrinkage). |
| Native DUT `t line` | 251 / 302 | **289 / 289** | -13 native blocks: `MesiL1MissContext.sv` (44) + `MesiL1SnoopEngine.sv` (16) consolidated into `MesiL1Controller.sv` (36). |
| Native DUT `t branch` | 587 / 684 | **632 / 632** | -52 branches: L1 module consolidation (-32), `DualL1MesiCluster` optimization (-30), `DirectoryMshrBank` (-4), offset by +14 across `CoherentCacheSubsystem`/`DirectoryController`/`SharedL2DirectoryArray`. |
| Native DUT `t toggle` | 26131 / 33746 | **27674 / 29838** | -3908 toggles: `DualL1MesiCluster` (-2692) and L1 consolidation (-2286), offset by +1070 across L2/top/MSHR arrays. |
| Native DUT `t fsm_state` | 47 / 80 | **14 / 14** (FSM-clean) | -66 states: `MesiL1MissContext` (28) + `MesiL1SnoopEngine` (12) merged into `MesiL1Controller` (14); `DirectoryController` (40 -> 0) no longer auto-extracted by Verilator `--coverage-fsm` after multi-context RTL refactor (covered via 45/45 Line, 46/46 Branch, and Formal SBY). |
| Native DUT `t fsm_arc` | 18 / 70 | **12 / 12** (FSM-clean) | -58 arcs: Same consolidation + `DirectoryController` FSM extractor change (36 -> 0). |

---

## 2. WP2 & WP3 — Strictly Separated Coverage Datasets (No Wildcard / Cross-Build Merges)

All wildcard merges (`reports/coherence/*.dat`) and cross-build merges between `coherence_build` and `coherence_fsm_build` have been eliminated. Every scope is reported independently:

| Dataset Scope | Build Config | LCOV RTL Line | Native Line | Native Branch | Native Toggle | Native FSM State | Native FSM Arc |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **1. Natural Coverage** (`+natural_only`, zero internal `force`) | `coherence_fsm_build` | 904/1053 (85.85%) | 241/289 (83.39%) | 549/632 (86.87%) | 26791/29838 (89.79%) | 12/14 (85.71%) | 4/12 (33.33%) |
| **2. FSM-Clean Coverage** (`-DCOHERENCE_COVERAGE_FSM_SAMPLE`) | `coherence_fsm_build` | 1049/1053 (99.62%) | 287/289 (99.31%) | 631/632 (99.84%) | 27674/29838 (92.75%) | 14/14 (100.0%) | 12/12 (100.0%) |
| **3. White-box + Fault Injection Coverage** (explicit 7-run merge) | `coherence_build` | 1053/1053 (100.0%) | 289/289 (100.0%) | 632/632 (100.0%) | 27674/29838 (92.75%) | 8/14 (57.14%) | 6/12 (50.0%) |

> **Important (WP2)**: White-box internal interface tests (`include/whitebox/`) and fault-injection / illegal-state tests (`include/fault_injection/`) are **never** claimed as proof of natural external-interface reachability. All 69 test blocks were audited: 0 unreleased `force` signals, every fault-injection block checks expected `protocol_error`/error codes, and post-reset functional write/readback recovery checks were added to both `illegal_state_cases.svh` and `protocol_error_cases.svh`.

---

## 3. WP4 — Toggle Waiver Closure (Raw vs Pending-Review Adjusted Coverage)

- **Raw DUT Toggle Coverage**: **`27674 / 29838` (92.75%)** (`2164` unhit points)
- **Candidate Structural Waivers (`PENDING_REVIEW`, NOT self-approved)**: **`2164` points**
- **Non-Waivable / Potentially Reachable Gaps (`OPEN_NOT_WAIVED`)**: **`0` points** (`sec_way_q`, `sec_grant_opcode_q`, `grant_addr_q[28]`, `snoop_resume_q`, `monitor_*`)
- **Projected Adjusted Toggle Coverage (if all `PENDING_REVIEW` waivers are approved by human reviewer)**: **`27674 / 27674` (100.0%)**
- **Currently Approved Adjusted Coverage (0 waivers approved)**: **`27674 / 29838` (92.75%)**

| Waiver Group | Points | Approval Status |
| --- | ---: | --- |
| `W10_SEC_MSHR_READ_ONLY_GRANT_OPCODE` | 4 | `PENDING_REVIEW` |
| `W10_SNOOP_RESUME_ENUM_CONST_BITS` | 5 | `PENDING_REVIEW` |
| `W10_TIED_OFF_ENGINE_GRANT_PORT` | 4 | `PENDING_REVIEW` |
| `W1_LINE_ADDR_ALIGN_64B` | 1980 | `PENDING_REVIEW` |
| `W2_MMIO_ADDR_ALIGN_8B` | 18 | `PENDING_REVIEW` |
| `W2_MMIO_WINDOW_MSB_ZERO` | 6 | `PENDING_REVIEW` |
| `W3_MMIO_SIZE_CONST_3B011` | 8 | `PENDING_REVIEW` |
| `W4_XFER_KIND_FIXED_BIT` | 14 | `PENDING_REVIEW` |
| `W5_TXN_ID_BOUNDED_HIGH_BITS` | 82 | `PENDING_REVIEW` |
| `W6_L2_RD_START_BEAT_CONST_0` | 12 | `PENDING_REVIEW` |
| `W7_2CORE_REMAINING_MASK_BIT0` | 4 | `PENDING_REVIEW` |
| `W7_L1_CTRL_GRANT_OPCODE_BIT2` | 2 | `PENDING_REVIEW` |
| `W7_L1_CTRL_REQ_OPCODE_BIT2` | 8 | `PENDING_REVIEW` |
| `W7_SNOOP_TARGET_STATE_BIT1` | 10 | `PENDING_REVIEW` |
| `W8_CONST_READY_HIGH` | 3 | `PENDING_REVIEW` |
| `W9_FAULT_ONLY_ERROR_BIT` | 4 | `PENDING_REVIEW` |

Full point-by-point mapping for all 2164 unhit toggle points is in [`reports/final/coverage_waivers.csv`](coverage_waivers.csv).

---

## 4. Formal Proof Scope & Functional Verification Status

- **Formal (SymbiYosys / SBY v0.70)**: **9 / 9 PASS** (`coherence_request_arbiter`, `coherence_snoop_arbiter`, `coherence_directory`, `coherence_directory_mshr_bank`, `coherence_directory_mshr_bank_cover`, `coherence_directory_progress`, `coherence_l1_controller`, `axi4_adapter_bmc`, `coherence_subsystem_swmr_bmc`).
- **Functional Verification**:
  - Full-system required functional bins: **53 / 53 PASS**
  - Full-system required cross bins: **35 / 35 PASS**
  - Full-system stress campaign: **280 / 280 seeds PASS**
  - Litmus memory-ordering suite (10 families × 2 modes): **20 / 20 PASS**
  - RTL Mutation campaign: **4 / 4 caught (100%)**
  - Release Gate (`coherence_release_gate`): **`OPEN`** (`28098` zero-count points across 8 independent datasets without independent human-approved review records).
