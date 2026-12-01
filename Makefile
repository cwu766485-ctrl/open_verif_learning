SHELL       := /bin/bash
COHERENCE_JOBS ?= 2
ENV_SCRIPT  := ./scripts/env.sh
VSRC_DIR    = ./rtl
PICKER      = picker
NAME        = Cache
NAME_L      = cache
SIM         = verilator
WAVE_FORMAT = fst
TARGET_LANG = python
GTKWAVE 	= gtkwave

# Generate DUT
TOP_ENTRY = ./rtl/legacy_l1/CacheTop.v
RTL_FILELIST = ./rtl/Cache.files.f
TL = python
WAVEFORM = -w cache.fst

gen_dut:
	@rm -rf $(NAME)
	@source $(ENV_SCRIPT); $(PICKER) export --autobuild=true $(TOP_ENTRY) --fs $(RTL_FILELIST) \
		-w $(NAME).$(WAVE_FORMAT) \
		--sname $(NAME) \
		--tdir $(NAME) \
		--lang $(TARGET_LANG) \
		--sim $(SIM) \
		-e -c

.PHONY: wave test test_slow mega_random benchmark coverage rtl_coverage functional_coverage formal fault_injection report gen_dut doctor coherence_build coherence_fsm_build coherence_fsm_coverage coherence_smoke coherence_random coherence_regression coherence_formal coherence_l1_array coherence_l2_array coherence_l1_controller coherence_directory coherence_directory_mshr_bank coherence_request_arbiter coherence_snoop_arbiter coherence_cluster coherence_bus_blocks coherence_axi_lint coherence_axi_build coherence_axi_e2e coherence_axi_backpressure coherence_multisnoop coherence_modules coherence_verify coherence_python_build coherence_python_test coherence_python_litmus coherence_benchmark_v2 coherence_benchmark_v3 coherence_benchmark_v4 coherence_hit_under_miss coherence_python_verify coherence_stress coherence_dense_set_stress coherence_rtl_mutation coherence_axi_python_build coherence_axi_python_test coherence_full_system_build coherence_full_system_smoke coherence_full_system_random coherence_full_system_mixed coherence_full_system_stress coherence_full_system_replay coherence_full_system_replay_trace coherence_full_system_replay_closure coherence_full_system_coverage coherence_full_system_checker_tests coherence_full_system_verify coherence_full_system_cross_closure coherence_full_system_evidence_gate coherence_python_coverage_close coherence_coverage_audit coherence_release_regression coherence_release_gate coherence_shared_line_engine coherence_python_code_coverage coherence_axi_python_code_coverage coherence_full_system_code_coverage coherence_python_code_coverage_all clean

wave:
	@source $(ENV_SCRIPT); $(GTKWAVE) -r .gtkwaverc $(NAME_L).$(WAVE_FORMAT)
# Test
test:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -m pytest -sv -m "not slow and not benchmark"

# Run deterministic DCache performance traces and write a JSON result.
benchmark:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -m pytest -sv -m benchmark benchmarks/test_dcache_benchmark.py

# Long array and mixed-random sweeps are opt-in.
test_slow:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -m pytest -sv -m slow

mega_random:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -m pytest -sv tests/l1/test_random.py::test_mega_randomized_cache_mmio_traffic

coverage: report

rtl_coverage:
	@source $(ENV_SCRIPT); mkdir -p reports/rtl; \
	 shopt -s nullglob; coverage_files=(reports/DUTCache_test_*.dat); \
	 if [ -z "$${coverage_files[0]:-}" ]; then \
	   echo "No per-test Verilator data found; run 'make report' first." >&2; exit 2; \
	 fi; \
	 verilator_coverage --write-info reports/cache.info "$${coverage_files[@]}"; \
	 genhtml reports/cache.info --output-directory reports/rtl

report:
	@rm -f reports/DUTCache_test_*.dat
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -m pytest -sv -m "not slow and not benchmark" --toffee-report --report-dir reports --report-name cache
	$(MAKE) rtl_coverage
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -m dv.coverage.closure reports/cache.info
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -m dv.coverage.functional_closure reports/functional_coverage.json
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -c "from dv.coverage.report import render_html; render_html('reports/functional_coverage.json', 'reports/functional_coverage.html')"
	$(MAKE) fault_injection

functional_coverage: test
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -c "from dv.coverage.report import render_html; render_html('reports/functional_coverage.json', 'reports/functional_coverage.html')"

formal: coherence_formal
	@source $(ENV_SCRIPT); export PATH="$(abspath ../../.tooling/sby-install/bin):$$PATH"; \
	 mkdir -p reports/formal; \
	 sby -f -d reports/formal/replacement_selector formal/replacement_selector.sby && \
	 sby -f -d reports/formal/cache_way_selector formal/cache_way_selector.sby && \
	 sby -f -d reports/formal/cache_stage2_stability formal/cache_stage2_stability.sby && \
	 yosys -Q -l reports/formal/cache_stage3_response_lifecycle_sat.log -s formal/cache_stage3_response_lifecycle.ys && \
	 sby -f -d reports/formal/cache_metadata_invariant formal/cache_metadata_invariant.sby && \
	 yosys -Q -l reports/formal/cache_metadata_stage3_sat.log -s formal/cache_metadata_stage3.ys && \
	 yosys -Q -l reports/formal/cache_stage3_array_sat.log -s formal/cache_stage3_array.ys && \
	 sby -f -d reports/formal/cache_metadata_reachability formal/cache_metadata_reachability.sby && \
	 sby -f -d reports/formal/cache_stage3_reset_cover formal/cache_stage3_reset_cover.sby && \
	 sby -f -d reports/formal/cache_stage3_stall_cover formal/cache_stage3_stall_cover.sby && \
	 sby -f -d reports/formal/cache_stage3_refill_cover formal/cache_stage3_refill_cover.sby && \
	 sby -f -d reports/formal/cache_stage3_dirty_writeback_cover formal/cache_stage3_dirty_writeback_cover.sby && \
	 PYTHONPATH=.:./dv:./Cache:./tests python3 formal/mutations/run.py

coherence_formal:
	@mkdir -p reports/formal
	@source $(ENV_SCRIPT); \
	 sby -f -d reports/formal/coherence_request_arbiter formal/coherence_request_arbiter.sby && \
	 sby -f -d reports/formal/coherence_snoop_arbiter formal/coherence_snoop_arbiter.sby && \
	 sby -f -d reports/formal/coherence_directory formal/coherence_directory.sby && \
	 sby -f -d reports/formal/coherence_directory_mshr_bank formal/coherence_directory_mshr_bank.sby && \
	 sby -f -d reports/formal/coherence_directory_mshr_bank_cover formal/coherence_directory_mshr_bank_cover.sby && \
	 sby -f -d reports/formal/coherence_directory_progress formal/coherence_directory_progress.sby && \
	 sby -f -d reports/formal/coherence_l1_controller formal/coherence_l1_controller.sby

# Long-running formal targets (tens of minutes each): system-level MESI
# invariants on the reduced-geometry subsystem and AXI4 master compliance with
# end-to-end write-data integrity.
coherence_formal_system:
	@mkdir -p reports/formal
	@source $(ENV_SCRIPT); \
	 sby -f -d reports/formal/axi4_adapter_bmc formal/axi4_adapter.sby bmc && \
	 sby -f -d reports/formal/axi4_adapter_cover formal/axi4_adapter.sby cover && \
	 sby -f -d reports/formal/coherence_subsystem_swmr_bmc formal/coherence_subsystem_swmr.sby bmc

# Build the bare-metal RV64IM kernels and replay their traces on both cores.
coherence_workloads: coherence_python_build
	@workloads/build.sh
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q \
	 tests/coherence/test_trace_replay.py

fault_injection:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv:./Cache:./tests python3 -m dv.fault_injection.run

doctor:
	@source $(ENV_SCRIPT); echo "python: $$(command -v python3)"; python3 --version; \
	 echo "pytest: $$(command -v pytest || true)"; python3 -m pytest --version; \
	 python3 -c "import toffee, toffee_test; print('toffee: OK')"; \
	 echo "picker: $$(command -v picker)"; picker --version || true; \
	 echo "sby: $$(command -v sby)"; sby --version; \
	 echo "verilator: $$(command -v verilator)"; verilator --version

# Small subsystem-level directed MESI smoke test; does not run the legacy
# single-L1 Python regression.
coherence_build:
	@mkdir -p reports/coherence/obj_dir
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert --coverage-line --coverage-branch --coverage-toggle --coverage-fsm -j $(COHERENCE_JOBS) -CFLAGS -O0 -Wall -Wno-fatal -Wno-BLKSEQ -Wno-ENUMVALUE \
	  --unroll-count 10000 --top-module CoherentCacheSubsystem_tb \
	  --Mdir ../reports/coherence/obj_dir -f ../dv/blocks/coherent_cache_subsystem/filelist.f

# FSM sampling omits the CPU illegal-state force block at compile time because
# Verilator's FSM instrumentation does not reliably observe a state register
# that is force-driven anywhere in the compiled testbench.
coherence_fsm_build:
	@mkdir -p reports/coherence/fsm_obj_dir
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert --coverage-line --coverage-branch --coverage-toggle --coverage-fsm -j $(COHERENCE_JOBS) -CFLAGS -O0 -Wall -Wno-fatal -Wno-BLKSEQ -Wno-ENUMVALUE \
	  -DCOHERENCE_COVERAGE_FSM_SAMPLE --unroll-count 10000 --top-module CoherentCacheSubsystem_tb \
	  --Mdir ../reports/coherence/fsm_obj_dir -f ../dv/blocks/coherent_cache_subsystem/filelist.f

coherence_fsm_coverage: coherence_fsm_build
	@mkdir -p reports/coherence/fsm_coverage
	@set -o pipefail; reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb \
	  +verilator+coverage+file+reports/coherence/fsm_coverage/fsm_unforced_clean.dat 2>&1 | tee reports/coherence/fsm_coverage/fsm_unforced_clean.log
	@source $(ENV_SCRIPT); verilator_coverage --report summary,hier \
	  reports/coherence/fsm_coverage/fsm_unforced_clean.dat > reports/coherence/fsm_coverage/fsm_unforced_clean_summary.txt

coherence_smoke: coherence_build
	@reports/coherence/obj_dir/VCoherentCacheSubsystem_tb

coherence_random: coherence_build
	@for seed in 00000001 00001234 5EEDC0DE DEADBEEF 2468ACE0; do \
	  echo "=== coherence regression seed=$$seed ==="; \
	  reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +seed=$$seed || exit $$?; \
	done

# Full dual-L1 regression with retained logs, strictly separated Verilator
# coverage datasets (no wildcard or cross-build merges), and explicit
# Feature -> Testpoint -> Bin closure.
COHERENCE_BUILD_DATS := \
	reports/coherence/smoke.dat \
	reports/coherence/multisnoop.dat \
	reports/coherence/seed_00000001.dat \
	reports/coherence/seed_00001234.dat \
	reports/coherence/seed_5EEDC0DE.dat \
	reports/coherence/seed_DEADBEEF.dat \
	reports/coherence/seed_2468ACE0.dat

COHERENCE_NATURAL_DATS := \
	reports/coherence/datasets/natural/smoke.dat \
	reports/coherence/datasets/natural/seed_00000001.dat \
	reports/coherence/datasets/natural/seed_00001234.dat \
	reports/coherence/datasets/natural/seed_5EEDC0DE.dat \
	reports/coherence/datasets/natural/seed_DEADBEEF.dat \
	reports/coherence/datasets/natural/seed_2468ACE0.dat

coherence_regression: coherence_build coherence_fsm_build
	@rm -f reports/coherence/*.dat reports/coherence/*.log reports/coherence/coverage.info reports/coherence/coverage_line.info
	@rm -rf reports/coherence/datasets
	@mkdir -p reports/coherence/datasets/natural reports/coherence/datasets/whitebox_fi reports/coherence/datasets/fsm
	@set -o pipefail; reports/coherence/obj_dir/VCoherentCacheSubsystem_tb \
	  +verilator+coverage+file+reports/coherence/smoke.dat 2>&1 | tee reports/coherence/smoke.log
	@set -o pipefail; reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +l2_multisnoop_only \
	  +verilator+coverage+file+reports/coherence/multisnoop.dat 2>&1 | tee reports/coherence/multisnoop.log
	@for seed in 00000001 00001234 5EEDC0DE DEADBEEF 2468ACE0; do \
	  echo "=== coherence regression (whitebox_fi) seed=$$seed ==="; \
	  set -o pipefail; reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +seed=$$seed \
	    +verilator+coverage+file+reports/coherence/seed_$$seed.dat 2>&1 | \
	    tee reports/coherence/seed_$$seed.log || exit $$?; \
	done
	@echo "=== coherence regression (natural-only, fsm_obj_dir +natural_only) ==="
	@set -o pipefail; reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb +natural_only \
	  +verilator+coverage+file+reports/coherence/datasets/natural/smoke.dat 2>&1 | tee reports/coherence/datasets/natural/smoke.log
	@for seed in 00000001 00001234 5EEDC0DE DEADBEEF 2468ACE0; do \
	  set -o pipefail; reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb +natural_only +seed=$$seed \
	    +verilator+coverage+file+reports/coherence/datasets/natural/seed_$$seed.dat 2>&1 | \
	    tee reports/coherence/datasets/natural/seed_$$seed.log || exit $$?; \
	done
	@echo "=== coherence regression (fsm-clean, fsm_obj_dir) ==="
	@set -o pipefail; reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb \
	  +verilator+coverage+file+reports/coherence/datasets/fsm/fsm_clean.dat 2>&1 | tee reports/coherence/datasets/fsm/fsm_clean.log
	@set -o pipefail; $(MAKE) coherence_directory_mshr_bank 2>&1 | tee reports/coherence/directory_mshr_bank.log
	@source $(ENV_SCRIPT); verilator_coverage --write reports/coherence/coverage.dat $(COHERENCE_BUILD_DATS)
	@cp reports/coherence/coverage.dat reports/coherence/datasets/whitebox_fi/whitebox_fi.dat
	@source $(ENV_SCRIPT); verilator_coverage --write reports/coherence/datasets/natural/natural.dat $(COHERENCE_NATURAL_DATS)
	@source $(ENV_SCRIPT); verilator_coverage --filter-type line --write-info reports/coherence/coverage_line.info reports/coherence/coverage.dat
	@sed '/^BRDA:/d; /^BRF:/d; /^BRH:/d' reports/coherence/coverage_line.info > reports/coherence/coverage.info
	@source $(ENV_SCRIPT); verilator_coverage --report summary,hier reports/coherence/coverage.dat > reports/coherence/coverage_summary.txt
	@source $(ENV_SCRIPT); verilator_coverage --report summary,hier reports/coherence/datasets/natural/natural.dat > reports/coherence/datasets/natural/natural_summary.txt
	@source $(ENV_SCRIPT); verilator_coverage --filter-type line --write-info reports/coherence/datasets/natural/natural_line.info reports/coherence/datasets/natural/natural.dat
	@source $(ENV_SCRIPT); verilator_coverage --report summary,hier reports/coherence/datasets/fsm/fsm_clean.dat > reports/coherence/datasets/fsm/fsm_clean_summary.txt
	@source $(ENV_SCRIPT); verilator_coverage --filter-type line --write-info reports/coherence/datasets/fsm/fsm_clean_line.info reports/coherence/datasets/fsm/fsm_clean.dat
	@source $(ENV_SCRIPT); cd rtl && genhtml ../reports/coherence/coverage.info --output-directory ../reports/coherence/code_html
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv python3 -m dv.coverage.coherence_closure \
	  --log reports/coherence/smoke.log --log reports/coherence/multisnoop.log \
	  --log reports/coherence/directory_mshr_bank.log \
	  --log reports/coherence/seed_00000001.log --log reports/coherence/seed_00001234.log \
	  --log reports/coherence/seed_5EEDC0DE.log --log reports/coherence/seed_DEADBEEF.log \
	  --log reports/coherence/seed_2468ACE0.log --lcov reports/coherence/coverage.info

# Fast array block tests use reduced geometries while preserving the RTL's
# indexing, metadata, replacement, full-line transfer, and backpressure rules.
coherence_l1_array:
	@mkdir -p reports/coherence/l1_array_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module MesiL1Array_tb --Mdir ../reports/coherence/l1_array_obj \
	  -f ../dv/blocks/mesi_l1_array/filelist.f
	@reports/coherence/l1_array_obj/VMesiL1Array_tb

coherence_l2_array:
	@mkdir -p reports/coherence/l2_array_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module SharedL2DirectoryArray_tb --Mdir ../reports/coherence/l2_array_obj \
	  -f ../dv/blocks/shared_l2_directory_array/filelist.f
	@reports/coherence/l2_array_obj/VSharedL2DirectoryArray_tb

coherence_l1_controller:
	@mkdir -p reports/coherence/l1_controller_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module MesiL1Controller_tb --Mdir ../reports/coherence/l1_controller_obj \
	  -f ../dv/blocks/mesi_l1_controller/filelist.f
	@reports/coherence/l1_controller_obj/VMesiL1Controller_tb

coherence_directory:
	@mkdir -p reports/coherence/directory_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module DirectoryController_tb --Mdir ../reports/coherence/directory_obj \
	  -f ../dv/blocks/directory_controller/filelist.f
	@reports/coherence/directory_obj/VDirectoryController_tb

coherence_directory_mshr_bank:
	@mkdir -p reports/coherence/directory_mshr_bank_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module DirectoryMshrBank_tb --Mdir ../reports/coherence/directory_mshr_bank_obj \
	  -f ../dv/blocks/directory_mshr_bank/filelist.f
	@reports/coherence/directory_mshr_bank_obj/VDirectoryMshrBank_tb

coherence_shared_line_engine:
	@mkdir -p reports/coherence/shared_line_engine_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module SharedLineEngine_tb --Mdir ../reports/coherence/shared_line_engine_obj \
	  -f ../dv/blocks/shared_line_engine/filelist.f
	@reports/coherence/shared_line_engine_obj/VSharedLineEngine_tb

coherence_request_arbiter:
	@mkdir -p reports/coherence/request_arbiter_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module CoherenceRequestArbiter_tb --Mdir ../reports/coherence/request_arbiter_obj \
	  common/CoherenceProtocol.sv interconnect/CoherenceRequestArbiterCore.sv \
	  -f ../dv/blocks/coherence_request_arbiter/filelist.f
	@reports/coherence/request_arbiter_obj/VCoherenceRequestArbiter_tb

coherence_snoop_arbiter:
	@mkdir -p reports/coherence/snoop_arbiter_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module MesiL1SnoopArbiter_tb --Mdir ../reports/coherence/snoop_arbiter_obj \
	  -f ../dv/blocks/mesi_l1_snoop_arbiter/filelist.f
	@reports/coherence/snoop_arbiter_obj/VMesiL1SnoopArbiter_tb

coherence_cluster:
	@mkdir -p reports/coherence/cluster_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --unroll-count 10000 --top-module DualL1MesiCluster_tb \
	  --Mdir ../reports/coherence/cluster_obj -f ../dv/blocks/dual_l1_mesi_cluster/filelist.f
	@reports/coherence/cluster_obj/VDualL1MesiCluster_tb

coherence_bus_blocks:
	@mkdir -p reports/coherence/bus_blocks_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module CacheBusBlocks_tb --Mdir ../reports/coherence/bus_blocks_obj \
	  -f ../dv/blocks/bus_blocks/filelist.f
	@reports/coherence/bus_blocks_obj/VCacheBusBlocks_tb

coherence_axi_lint:
	@source $(ENV_SCRIPT); cd rtl && verilator --lint-only --timing --assert -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module CoherentCacheAxiSubsystem -f Coherence.files.f

# End-to-end dual-L1 MESI simulation connected to a backpressured, burst-capable
# AXI RAM model with read/write accounting and an architectural data scoreboard.
coherence_axi_build:
	@mkdir -p reports/coherence/axi_e2e_obj
	@source $(ENV_SCRIPT); cd rtl && verilator --binary --timing --assert -j $(COHERENCE_JOBS) -Wall -Wno-fatal -Wno-BLKSEQ \
	  --top-module CoherentCacheAxiSubsystem_tb --Mdir ../reports/coherence/axi_e2e_obj \
	  -f ../dv/blocks/coherent_cache_axi_subsystem/filelist.f

coherence_axi_e2e: coherence_axi_build
	@mkdir -p reports/coherence
	@set -e; for seed in 6699 24301 12648430 195936478 219540062; do \
	  reports/coherence/axi_e2e_obj/VCoherentCacheAxiSubsystem_tb +seed=$$seed \
	    > reports/coherence/axi_e2e_seed_$$seed.log 2>&1; \
	  cat reports/coherence/axi_e2e_seed_$$seed.log; \
	done
	@set -o pipefail; reports/coherence/axi_e2e_obj/VCoherentCacheAxiSubsystem_tb +coverage_directed \
	  2>&1 | tee reports/coherence/axi_e2e_directed.log
	@python3 benchmarks/collect_axi_top_v3.py

# Integrated top-level RREADY/BREADY stalls. Each mode checks that VALID and
# response payload remain stable until the cache-side consumer accepts them.
coherence_axi_backpressure:
	@if [[ ! -x reports/coherence/axi_e2e_obj/VCoherentCacheAxiSubsystem_tb ]]; then \
	  $(MAKE) coherence_axi_build; \
	fi
	@mkdir -p reports/coherence/axi_backpressure
	@set -e; for mode in r b rb; do \
	  reports/coherence/axi_e2e_obj/VCoherentCacheAxiSubsystem_tb +seed=6699 +stall_$$mode \
	    > reports/coherence/axi_backpressure/$$mode.log 2>&1 || { cat reports/coherence/axi_backpressure/$$mode.log; exit 1; }; \
	  cat reports/coherence/axi_backpressure/$$mode.log; \
	done

# Picker-exported packed-port DUT and the independent Python/Toffee dual-L1
# MESI regression (directed, reset, backpressure, seeded random, and benchmark).
coherence_python_build:
	@rm -rf .tooling/coherent_python
	@source $(ENV_SCRIPT); cd rtl && $(PICKER) export --autobuild=true \
	  --fs Coherence.files.f ../dv/rtl/CoherentCachePythonWrapper.sv \
	  --sname CoherentCachePythonWrapper --tdir ../.tooling/coherent_python \
	  --lang python --sim verilator -e -c

coherence_python_test: coherence_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv -m "not benchmark" tests/coherence && \
	 PYTHONPATH=.:./dv python3 -m dv.coverage.python_closure

# Same Python DUT with every SVA checker in dv/sva bound in and Verilator
# --assert enabled. A failing assertion stops the simulation with its message.
coherence_python_build_sva:
	@rm -rf .tooling/coherent_python
	@mkdir -p .tooling
	@sed 's|^|$(CURDIR)/rtl/|' rtl/Coherence.files.f > .tooling/coherence_sva.files.f
	@sed 's|^|$(CURDIR)/|' dv/sva/sva.files.f >> .tooling/coherence_sva.files.f
	@source $(ENV_SCRIPT); cd rtl && $(PICKER) export --autobuild=true \
	  --fs ../.tooling/coherence_sva.files.f ../dv/rtl/CoherentCachePythonWrapper.sv \
	  --sname CoherentCachePythonWrapper --tdir ../.tooling/coherent_python \
	  --lang python --sim verilator -e -c -V "--assert"

# Python regression (litmus included) on the SVA-instrumented DUT.
coherence_python_sva: coherence_python_build_sva
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q \
	 -m "not benchmark_v4" tests/coherence

# Classic litmus checks plus the randomized two-thread litmus suite
# (MP/SB/LB/2+2W/S/R/CoRR/CoWW/CoRW/CoWR in blocking and pipelined issue).
coherence_python_litmus: coherence_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 -k "message_passing_litmus or false_sharing_ab or generation_counter_litmus" \
	 tests/coherence
	@source $(ENV_SCRIPT); LITMUS_ITERS=$${LITMUS_ITERS:-300} \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q \
	 tests/coherence/test_litmus_suite.py tests/coherence/test_litmus_regressions.py
	@python3 scripts/litmus_report.py

coherence_benchmark_v2: coherence_benchmark_v3

coherence_benchmark_v3: coherence_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv tests/coherence/test_benchmark_v3.py::test_coherence_benchmark_v3

coherence_benchmark_v4:
	@if [[ ! -f .tooling/coherent_python/_UT_CoherentCachePythonWrapper.so ]]; then \
	  $(MAKE) coherence_python_build; \
	fi
	@mkdir -p reports/coherence
	@set -o pipefail; source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 tests/coherence/test_benchmark_v4.py::test_coherence_benchmark_v4 \
	 --junitxml=reports/coherence/benchmark_v4.junit.xml 2>&1 | tee reports/coherence/benchmark_v4.log
	@PYTHONPATH=.:./dv python3 benchmarks/collect_coherence_v4.py

# Focused P1 benchmark and response-hold check for L1 hit-under-miss.
coherence_hit_under_miss: coherence_python_build coherence_full_system_build
	@mkdir -p benchmarks/results reports/rtl_optimization
	@source $(ENV_SCRIPT); HIT_UNDER_MISS_REQUIRED=1 \
	 HIT_UNDER_MISS_RESULT=reports/rtl_optimization/hit_under_miss_after.json \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 tests/coherence/test_hit_under_miss.py
	@python3 benchmarks/collect_hit_under_miss.py
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/hit_under_miss/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/hit_under_miss/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_hit_under_miss_axi.py

# One clean Picker export, then the Python functional DV and Benchmark v2.
coherence_python_verify: coherence_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv -m "not benchmark_v4" tests/coherence && \
	 PYTHONPATH=.:./dv python3 -m dv.coverage.python_closure && \
	 PYTHONPATH=.:./dv python3 -m dv.fault_injection.run

# Inject faults into the real MESI L1 controller RTL and require the
# module-level transaction checker to detect each mutated design.
coherence_rtl_mutation:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv python3 -m dv.mutation_testing.rtl_campaign

# Opt-in extended constrained-random sweep. Every pytest case ID records its
# seed; JUnit and seed configuration are retained for failure replay.
coherence_stress:
	@if [[ ! -f .tooling/coherent_python/_UT_CoherentCachePythonWrapper.so ]]; then \
	  $(MAKE) coherence_python_build; \
	fi
	@mkdir -p reports/coherence/stress
	@python3 -c 'import json; json.dump({"seed_count":20,"operations_per_seed":200,"seeds":[0x5eed]+[0xa0000000+i*0x9e3779b9 for i in range(19)],"address_pool":"10 same-L1-set conflicts spread over four L2 sets plus 16 spread lines, separated from the seed-0x5eed victim prologue sets","eviction_prologue":{"seed":"0x5eed","dirty_owner_victim":True,"two_sharer_shared_victim":True}}, open("reports/coherence/stress/config.json", "w"), indent=2)'
	@source $(ENV_SCRIPT); COHERENCE_STRESS_SEED_COUNT=20 COHERENCE_STRESS_OPERATIONS=200 \
	 COHERENCE_COVERAGE_PATH=benchmarks/results/coherence_python_stress_coverage.json \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 --junitxml=reports/coherence/stress/results.xml \
	 'tests/coherence/test_randomized.py::test_python_seeded_randomized_coherence'

# Regression for directory/victim races when all random traffic collides in
# one L2 set. Different L2 sets may still occupy separate Directory contexts.
coherence_dense_set_stress:
	@if [[ ! -f .tooling/coherent_python/_UT_CoherentCachePythonWrapper.so ]]; then \
	  $(MAKE) coherence_python_build; \
	fi
	@mkdir -p reports/coherence/dense_l2_stress
	@python3 -c 'import json; json.dump({"seed_count":20,"operations_per_seed":200,"seeds":[0x5eed]+[0xa0000000+i*0x9e3779b9 for i in range(19)],"address_pool":"nine random read/write lines in one 8-way L2 set; dual-core pairs and memory backpressure enabled","expected_behavior":"at most one active Directory context per L2 set; four contexts remain available across distinct sets"}, open("reports/coherence/dense_l2_stress/config.json", "w"), indent=2)'
	@source $(ENV_SCRIPT); COHERENCE_STRESS_SEED_COUNT=20 COHERENCE_STRESS_OPERATIONS=200 \
	 COHERENCE_DENSE_L2_SET_STRESS=1 \
	 COHERENCE_COVERAGE_PATH=benchmarks/results/coherence_python_dense_l2_set_coverage.json \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv \
	 --junitxml=reports/coherence/dense_l2_stress/results.xml \
	 'tests/coherence/test_randomized.py::test_python_seeded_randomized_coherence'

# Independent AXI5-channel Python agent against the line-to-AXI adapter.
coherence_axi_python_build:
	@rm -rf .tooling/line_axi_python
	@source $(ENV_SCRIPT); cd rtl && $(PICKER) export --autobuild=true \
	  --fs Coherence.files.f ../dv/rtl/LineMemoryAxi4PythonWrapper.sv \
	  --sname LineMemoryAxi4PythonWrapper --tdir ../.tooling/line_axi_python \
	  --lang python --sim verilator -e -c

coherence_axi_python_test: coherence_axi_python_build
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -sv tests/axi/test_axi4_adapter_python.py

# Python/Toffee verification of the complete AXI, MMIO and APB-integrated top.
# Uses a separate Picker output directory from the line-adapter-only tests.
coherence_full_system_build:
	@rm -rf .tooling/coherent_axi_python
	@source $(ENV_SCRIPT); cd rtl && $(PICKER) export --autobuild=true \
	  --fs Coherence.files.f ../dv/rtl/CoherentCacheAxiPythonWrapper.sv \
	  --sname CoherentCacheAxiPythonWrapper \
	  --tdir ../.tooling/coherent_axi_python --lang python --sim verilator -e -c

coherence_full_system_smoke: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/smoke/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/smoke/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_coherence.py

# Reproducible full-system random regression. Override the seed count and
# operations for the larger functional-random and stress tiers.
FULL_SYSTEM_RANDOM_SEED_COUNT ?= 10
FULL_SYSTEM_RANDOM_OPERATIONS ?= 100
FULL_SYSTEM_RANDOM_BASE_SEED ?= 0xA11CE
FULL_SYSTEM_RANDOM_ADDRESS_COUNT ?= 12

coherence_full_system_random: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_RANDOM_SEED_COUNT=$(FULL_SYSTEM_RANDOM_SEED_COUNT) \
	  FULL_SYSTEM_RANDOM_OPERATIONS=$(FULL_SYSTEM_RANDOM_OPERATIONS) \
	  FULL_SYSTEM_RANDOM_BASE_SEED=$(FULL_SYSTEM_RANDOM_BASE_SEED) \
	  FULL_SYSTEM_RANDOM_ADDRESS_COUNT=$(FULL_SYSTEM_RANDOM_ADDRESS_COUNT) \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/random/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/random/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_random.py \
	    tests/full_system/test_mixed_agent_random.py \
	    tests/full_system/test_resource_aware_random.py

# Four-agent mixed timing stress with independent CPU/MMIO/APB/AXI checks.
coherence_full_system_mixed: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/mixed/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/mixed/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_mixed_agent_random.py

# Directed cross-interface closure: strict CR01-CR10 scenarios where implemented
# scenarios with checked event overlap and independent scoreboards.
coherence_full_system_cross_closure: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/cross_closure/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/cross_closure/full_system_trace.jsonl \
	 FULL_SYSTEM_RECOVERY_SEED_COUNT=4 \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_owner_transfer_apb_cross.py \
	    tests/full_system/test_cross_agent_directed.py \
	    tests/full_system/test_full_system_signoff.py::test_dirty_l1_victim_overlaps_axi_writeback_stall \
	    tests/full_system/test_full_system_signoff.py::test_dirty_l2_victim_snoops_live_modified_owner \
	    tests/full_system/test_hit_under_miss_axi.py::test_axi_top_snoop_completes_during_other_line_pending_miss \
	    tests/full_system/test_full_system_coherence.py::test_dual_cold_misses_overlap_and_route_axi_responses \
	    tests/full_system/test_randomized_recovery.py::test_seeded_reset_during_directory_snoop_pending \
	    tests/full_system/test_randomized_recovery.py::test_seeded_axi_read_error_beat_and_recovery

# Extended state/resource/timing-aware regression. Both the CPU-directed
# stream and the four-role CPU/MMIO/APB/AXI campaign start at 100 x 500.
FULL_SYSTEM_STRESS_SEED_COUNT ?= 100
FULL_SYSTEM_STRESS_OPERATIONS ?= 500
FULL_SYSTEM_MIXED_SEED_COUNT ?= 100
FULL_SYSTEM_MIXED_ROUNDS ?= 500
FULL_SYSTEM_RESOURCE_SEED_COUNT ?= 20
FULL_SYSTEM_RECOVERY_SEED_COUNT ?= 20

coherence_full_system_stress: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_RANDOM_SEED_COUNT=$(FULL_SYSTEM_STRESS_SEED_COUNT) \
	  FULL_SYSTEM_RANDOM_OPERATIONS=$(FULL_SYSTEM_STRESS_OPERATIONS) \
	  FULL_SYSTEM_RANDOM_BASE_SEED=0x57E55 \
	  FULL_SYSTEM_MIXED_SEED_COUNT=$(FULL_SYSTEM_MIXED_SEED_COUNT) \
	  FULL_SYSTEM_MIXED_ROUNDS=$(FULL_SYSTEM_MIXED_ROUNDS) \
	  FULL_SYSTEM_RESOURCE_SEED_COUNT=$(FULL_SYSTEM_RESOURCE_SEED_COUNT) \
	  FULL_SYSTEM_RECOVERY_SEED_COUNT=$(FULL_SYSTEM_RECOVERY_SEED_COUNT) \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/stress/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/stress/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_random.py \
	    tests/full_system/test_mixed_agent_random.py \
	    tests/full_system/test_resource_aware_random.py \
	    tests/full_system/test_randomized_recovery.py
	@PYTHONPATH=.:./dv python3 -m dv.coverage.full_system_stress_summary

FULL_SYSTEM_REPLAY_SEED ?= 0xA11CE
FULL_SYSTEM_REPLAY_OPERATIONS ?= 100

coherence_full_system_replay: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_RANDOM_SEEDS=$(FULL_SYSTEM_REPLAY_SEED) \
	  FULL_SYSTEM_RANDOM_OPERATIONS=$(FULL_SYSTEM_REPLAY_OPERATIONS) \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/replay/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/replay/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_random.py

FULL_SYSTEM_TRACE ?= reports/full_system/full_system_trace.jsonl
FULL_SYSTEM_REPLAY_TEST_ID ?=

coherence_full_system_replay_trace: coherence_full_system_build
	@source $(ENV_SCRIPT); FULL_SYSTEM_REPLAY_TRACE='$(FULL_SYSTEM_TRACE)' \
	  FULL_SYSTEM_REPLAY_TEST_ID='$(FULL_SYSTEM_REPLAY_TEST_ID)' \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/replay_trace/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/replay_trace/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_full_system_replay.py

coherence_full_system_replay_closure: coherence_full_system_build
	@source $(ENV_SCRIPT); \
	  FULL_SYSTEM_REPLAY_CLOSURE_OUTPUT=reports/full_system/replay_closure/controlled_checker_failure.json \
	  FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/replay_closure/full_system_coverage.json \
	  FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/replay_closure/full_system_trace.jsonl \
	  PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system/test_replay_closure.py

coherence_full_system_checker_tests:
	@source $(ENV_SCRIPT); PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -q tests/checkers tests/unit/test_full_system_evidence_gate.py

coherence_full_system_coverage: coherence_full_system_build coherence_full_system_checker_tests
	@source $(ENV_SCRIPT); FULL_SYSTEM_COVERAGE_OUTPUT=reports/full_system/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=reports/full_system/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests \
	  python3 -m pytest -sv tests/full_system
	@PYTHONPATH=.:./dv python3 -m dv.coverage.full_system_closure
	@PYTHONPATH=.:./dv python3 -m dv.coverage.full_system_evidence_gate

coherence_full_system_evidence_gate:
	@PYTHONPATH=.:./dv python3 -m dv.coverage.full_system_evidence_gate

coherence_full_system_verify:
	$(MAKE) COHERENCE_JOBS=$(COHERENCE_JOBS) coherence_verify
	$(MAKE) coherence_full_system_coverage

coherence_python_coverage_close:
	@PYTHONPATH=.:./dv python3 -m dv.coverage.python_closure

# Verilator code coverage from the Picker/Toffee Python tests. Picker already
# builds the wrappers with -c; RTL_CODE_COV_DIR makes every DUT instance write
# its own raw .dat (see dv/coverage/code_coverage_capture.py). Each wrapper top
# is an independent dataset and is never merged with the SV testbench datasets.
# Functional-coverage/trace side outputs are redirected under PY_CODE_COV_DIR
# so these runs never overwrite the official functional evidence files.
# The report is generated even when a test fails; the target still exits nonzero.
PY_CODE_COV_DIR := reports/python_code_coverage

define py_code_cov_run
	@rm -rf $(PY_CODE_COV_DIR)/raw/$(1) $(PY_CODE_COV_DIR)/$(1)
	@mkdir -p $(PY_CODE_COV_DIR)/$(1)/side_outputs
	@source $(ENV_SCRIPT); rc=0; \
	 RTL_CODE_COV_DIR=$(PY_CODE_COV_DIR)/raw \
	 COHERENCE_COVERAGE_PATH=$(PY_CODE_COV_DIR)/$(1)/side_outputs/coherence_python_functional_coverage.json \
	 FULL_SYSTEM_COVERAGE_OUTPUT=$(PY_CODE_COV_DIR)/$(1)/side_outputs/full_system_coverage.json \
	 FULL_SYSTEM_TRACE_OUTPUT=$(PY_CODE_COV_DIR)/$(1)/side_outputs/full_system_trace.jsonl \
	 PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q $(2) \
	   2>&1 | tee $(PY_CODE_COV_DIR)/$(1)/pytest.log; rc=$${PIPESTATUS[0]}; \
	 PYTHONPATH=.:./dv python3 -m dv.coverage.python_code_coverage --dataset $(1) \
	   --raw-dir $(PY_CODE_COV_DIR)/raw/$(1) --out-dir $(PY_CODE_COV_DIR)/$(1) || rc=$$?; \
	 exit $$rc
endef

coherence_python_code_coverage: coherence_python_build
	$(call py_code_cov_run,coherent_python,-m "not benchmark" tests/coherence)

coherence_axi_python_code_coverage: coherence_axi_python_build
	$(call py_code_cov_run,line_axi_python,tests/axi/test_axi4_adapter_python.py)

coherence_full_system_code_coverage: coherence_full_system_build
	$(call py_code_cov_run,coherent_axi_python,tests/full_system)

coherence_python_code_coverage_all: coherence_python_code_coverage coherence_axi_python_code_coverage coherence_full_system_code_coverage

# Collect isolated native coverage for the AXI subsystem and key blocks. Each
# dataset stays separate because these tops elaborate different hierarchy and
# run different testcases; never sum their percentages into the subsystem run.
coherence_coverage_audit: coherence_regression
	@bash scripts/run_coherence_coverage_audit.sh $(COHERENCE_JOBS)
	@PYTHONPATH=.:./dv python3 -m dv.coverage.coherence_gap_review
	@PYTHONPATH=.:./dv python3 -m dv.coverage.coverage_raw_runs
	@PYTHONPATH=.:./dv python3 -m dv.coverage.rtl_coverage_closure
	@PYTHONPATH=.:./dv python3 -m dv.coverage.rtl_coverage_dataset_manifest

# Exact required release regression set. A source fingerprint and per-command
# log/status are recorded so results cannot silently be reused after edits.
coherence_release_regression:
	@source $(ENV_SCRIPT); PYTHONPATH=.:./dv python3 scripts/run_rtl_release_regressions.py 2

# Raw hits are machine-attested against their exact source/dataset/test/checker
# contract. Zero-count points still need an individual current review decision;
# this target stays nonzero while any required zero point remains OPEN/BLOCKED.
coherence_release_gate:
	@PYTHONPATH=.:./dv python3 -m pytest -q tests/unit/test_rtl_release_gate.py tests/unit/test_coverage_manifest_and_gate.py
	@PYTHONPATH=.:./dv python3 -m dv.coverage.rtl_release_gate --check

coherence_multisnoop: coherence_build
	@reports/coherence/obj_dir/VCoherentCacheSubsystem_tb +l2_multisnoop_only

coherence_modules: coherence_l1_array coherence_l2_array coherence_l1_controller coherence_directory coherence_directory_mshr_bank coherence_shared_line_engine coherence_request_arbiter coherence_snoop_arbiter coherence_cluster

coherence_verify:
	$(MAKE) coherence_modules coherence_bus_blocks coherence_axi_lint coherence_axi_e2e coherence_axi_backpressure && $(MAKE) coherence_formal && $(MAKE) coherence_regression && $(MAKE) coherence_python_verify coherence_axi_python_test coherence_stress coherence_dense_set_stress coherence_rtl_mutation coherence_benchmark_v4

# Remove transient build/trace outputs and ignored per-run reports while
# preserving tracked sign-off artifacts and the installed .tooling packages.
clean:
	rm -rf Cache picker_out .pytest_cache reports/coherence/obj_dir
	find . -type d \( -name __pycache__ -o -name .pytest_cache \) -prune -exec rm -rf {} +
	rm -f *.dat *.fst *.vcd *.log *.tmp *.so *.a *.o
	rm -f reports/DUTCache_test_*.dat reports/DUTCache_test_*.fst
	git clean -fdX -- reports/coherence reports/formal reports/full_system

.PHONY: coherence_rtl_fsm_coverage coherence_rtl_fsm_gate
coherence_rtl_fsm_coverage:
	@bash scripts/run_rtl_fsm_coverage.sh $(COHERENCE_JOBS)

# Optional sign-off gate for the independently measured FSM inventory.
coherence_rtl_fsm_gate:
	@bash scripts/run_rtl_fsm_coverage.sh $(COHERENCE_JOBS) --require-closure
