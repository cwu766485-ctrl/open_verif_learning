// Passive RTL-derived transition audit. This monitor reports sampled state
// changes from the actual Main Top instances; Verilator native FSM points stay
// untouched and are reported separately.
`define R6_MONITOR_FSM(TAG, MODULE_NAME, INSTANCE_NAME, SIGNAL) \
  initial begin : r6_fsm_monitor_``TAG \
    integer previous_state; \
    integer current_state; \
    bit previous_valid; \
    previous_valid = 1'b0; \
    forever begin \
      @(negedge clock); \
      current_state = int'(SIGNAL); \
      if (!$isunknown(SIGNAL)) begin \
        if (previous_valid && current_state != previous_state) \
          $display("R6_FSM_TRANSITION: module=%s instance=%s from=%0d to=%0d reset=%0b", \
                   MODULE_NAME, INSTANCE_NAME, previous_state, current_state, reset); \
        previous_state = current_state; \
        previous_valid = 1'b1; \
      end \
    end \
  end

`R6_MONITOR_FSM(dir0, "DirectoryController", "dut.directory_controller.contexts[0].context_i", dut.directory_controller.contexts[0].context_i.state_q)
`R6_MONITOR_FSM(dir1, "DirectoryController", "dut.directory_controller.contexts[1].context_i", dut.directory_controller.contexts[1].context_i.state_q)
`R6_MONITOR_FSM(dir2, "DirectoryController", "dut.directory_controller.contexts[2].context_i", dut.directory_controller.contexts[2].context_i.state_q)
`R6_MONITOR_FSM(dir3, "DirectoryController", "dut.directory_controller.contexts[3].context_i", dut.directory_controller.contexts[3].context_i.state_q)
`R6_MONITOR_FSM(cpu0p, "MesiL1MissContext", "dut.l1_cluster.cores[0].l1_controller.cpu_context", dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_state_q)
`R6_MONITOR_FSM(cpu1p, "MesiL1MissContext", "dut.l1_cluster.cores[1].l1_controller.cpu_context", dut.l1_cluster.cores[1].l1_controller.cpu_context.cpu_state_q)
`R6_MONITOR_FSM(cpu0s, "MesiL1MissContext", "dut.l1_cluster.cores[0].secondary_miss_context", dut.l1_cluster.cores[0].secondary_miss_context.cpu_state_q)
`R6_MONITOR_FSM(cpu1s, "MesiL1MissContext", "dut.l1_cluster.cores[1].secondary_miss_context", dut.l1_cluster.cores[1].secondary_miss_context.cpu_state_q)
`R6_MONITOR_FSM(snp0, "MesiL1SnoopEngine", "dut.l1_cluster.cores[0].l1_controller.snoop_engine", dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_state_q)
`R6_MONITOR_FSM(snp1, "MesiL1SnoopEngine", "dut.l1_cluster.cores[1].l1_controller.snoop_engine", dut.l1_cluster.cores[1].l1_controller.snoop_engine.snoop_state_q)
`R6_MONITOR_FSM(engine, "SharedLineEngine", "dut.shared_line_engine", dut.engine_state_q)

`undef R6_MONITOR_FSM

integer r6_dir_write_stall_cycles;
logic r6_dir_write_stall_previous;
logic [31:0] r6_dir_write_stall_addr;
logic [1:0] r6_dir_write_stall_state;
logic [1:0] r6_dir_write_stall_sharers;
logic r6_dir_write_stall_owner;

initial begin : r6_directory_write_offer_monitor
  r6_dir_write_stall_cycles = 0;
  r6_dir_write_stall_previous = 1'b0;
  forever begin
    @(negedge clock);
    if (!reset && dut.dir_write_valid && !dut.dir_write_ready) begin
      r6_dir_write_stall_cycles = r6_dir_write_stall_cycles + 1;
      $display("R6_DIR_WRITE_BACKPRESSURE: address=%08x state=%0d sharers=%b owner=%b lock=%b engine=%0d",
               dut.dir_write_addr, dut.dir_write_state,
               dut.dir_write_sharers, dut.dir_write_owner,
               dut.directory_controller.write_offer_lock_q, dut.engine_state_q);
      if (r6_dir_write_stall_previous &&
          ((dut.dir_write_addr !== r6_dir_write_stall_addr) ||
           (dut.dir_write_state !== r6_dir_write_stall_state) ||
           (dut.dir_write_sharers !== r6_dir_write_stall_sharers) ||
           (dut.dir_write_owner !== r6_dir_write_stall_owner)))
        $fatal(1, "Directory write payload changed during natural backpressure");
      if (r6_dir_write_stall_previous &&
          !dut.directory_controller.write_offer_lock_q)
        $fatal(1, "Directory write offer lock did not retain its selection during backpressure");
      r6_dir_write_stall_addr = dut.dir_write_addr;
      r6_dir_write_stall_state = dut.dir_write_state;
      r6_dir_write_stall_sharers = dut.dir_write_sharers;
      r6_dir_write_stall_owner = dut.dir_write_owner;
      r6_dir_write_stall_previous = 1'b1;
    end else begin
      r6_dir_write_stall_previous = 1'b0;
    end
  end
end
