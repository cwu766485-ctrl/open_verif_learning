`timescale 1ns/1ps

module CoherentCacheSubsystem_tb;
`include "include/signals.svh"

`include "include/performance_monitors.svh"

`include "include/ready_valid_assertions.svh"

`include "include/coherence_invariants.svh"

`include "include/memory_model.svh"

`include "include/reference_data_model.svh"

`include "include/reference_protocol_model.svh"

`include "include/cpu_drivers.svh"

`include "include/transaction_checkers.svh"

`include "include/common/coverage_gap_tasks.svh"

`ifdef COHERENCE_RTL_FSM_MONITOR
`define RTL_FSM_ENGINE_INSTANCE dut.shared_line_engine
`include "rtl_fsm_engine_fault.svh"
`undef RTL_FSM_ENGINE_INSTANCE
`include "include/rtl_fsm_coverage.svh"
`endif

`ifdef COHERENCE_RTL_FSM_DIRECTED
`include "include/rtl_fsm_directed.svh"
`else
`include "include/scenario_sequence.svh"
`endif
endmodule
