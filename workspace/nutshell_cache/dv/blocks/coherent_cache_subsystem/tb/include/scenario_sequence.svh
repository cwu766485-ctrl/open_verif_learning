`ifdef R6_BRANCH_PROBES_ONLY
  initial begin
    if (!$test$plusargs("r6_simultaneous_shared_puts") &&
        !$test$plusargs("r6_dirty_putm_wait") &&
        !$test$plusargs("r6_directory_write_collision") &&
        !$test$plusargs("r6_invalid_same_line_opcode"))
      $fatal(1, "Select a Round 6 branch probe plusarg");
`include "include/r6_branch_probes.svh"
  end
`else
  initial begin
    logic [63:0] ignored;
    logic [31:0] line_addr;
    logic [31:0] word_addr;
    logic [63:0] initial_word;
    logic [63:0] value0;
    logic [63:0] value1;
    logic [63:0] value2;
    logic [63:0] value3;
    logic [63:0] value4;
    logic [63:0] masked_value;
    logic [31:0] clean_owner_line;
    logic [31:0] clean_owner_word_addr;
    logic [63:0] clean_owner_value;
    logic [31:0] mmio_addr;
    logic [63:0] mmio_initial;
    logic [63:0] mmio_masked;
    logic [63:0] mmio_data;
    integer mmio_count_before;
    logic [31:0] eviction_line_addr;
    logic [31:0] eviction_word_addr;
    logic [31:0] l2_test_addr [0:8];
    logic [63:0] l2_dirty_value;
    logic fanout_victim_written;
    logic [31:0] shared_addr;
    logic [31:0] snoop_write_race_addr;
    logic [63:0] snoop_write_race_data;
    logic [63:0] snoop_write_race_readback;
    logic [31:0] different_snoop_cpu_addr;
    logic [31:0] different_snoop_target_addr;
    logic [63:0] different_snoop_cpu_data;
    logic [63:0] different_snoop_target_data;
    logic [31:0] random_addr;
    logic [31:0] random_state;
    logic [31:0] random_seed;
    logic [63:0] random_data;
    logic [63:0] concurrent_data0;
    logic [63:0] concurrent_data1;
    logic [63:0] stalled_data;
    logic last_writer;
    integer cycles;
    integer random_index;
    integer random_core;
    logic [7:0] random_mask;
    integer line_number;
    integer core;
    integer l2_line_number;
    integer memory_slot_index;
    integer invalid_snoop_cycles;
    logic invalid_snoop_injected;
    logic [31:0] invalid_snoop_line;
    logic found_written_victim;
    logic failed_victim_found;
    logic failed_victim_dirty;

    reset = 1'b1;
    stall_mem_rd_req = 1'b0;
    stall_mem_rd_data = 1'b0;
    stall_mem_wr_req = 1'b0;
    stall_mem_wr_data = 1'b0;
    stall_mem_wr_rsp = 1'b0;
    stall_mmio_req = 1'b0;
    inject_periodic_stalls = 1'b0;
    inject_next_mem_rd_error = 1'b0;
    inject_next_mem_wr_error = 1'b0;
    cycle_count = 0;
    benchmark_read_hit_count = 0;
    benchmark_read_hit_cycles = 0;
    benchmark_write_hit_count = 0;
    benchmark_write_hit_cycles = 0;
    benchmark_upgrade_count = 0;
    benchmark_upgrade_cycles = 0;
    benchmark_l1_miss_count = 0;
    benchmark_l1_miss_cycles = 0;
    benchmark_request_ready_stall_cycles = 0;
    benchmark_model_accept_hit_count = 0;
    benchmark_model_accept_miss_count = 0;
    benchmark_rtl_hit_count = 0;
    benchmark_rtl_miss_count = 0;
    benchmark_measure_enable = 1'b1;
    for (integer core = 0; core < 2; core = core + 1) begin
      benchmark_accept_pending[core] = 1'b0;
      benchmark_accept_write[core] = 1'b0;
      benchmark_accept_state[core] = MESI_I;
      benchmark_accept_cycle[core] = 0;
    end
    reference_entries = 0;
    for (integer entry = 0; entry < DATA_MODEL_ENTRIES; entry = entry + 1) begin
      reference_valid[entry] = 1'b0;
      reference_addr[entry] = '0;
      reference_data[entry] = '0;
    end
    for (integer entry = 0; entry < STATE_MODEL_ENTRIES; entry = entry + 1) begin
      state_model_valid[entry] = 1'b0;
      state_model_line[entry] = '0;
      state_model_mesi[entry][0] = MESI_I;
      state_model_mesi[entry][1] = MESI_I;
    end
    state_model_entries_used = 0;
    mmio_saved_addr_q = '0;
    mmio_saved_data_q = '0;
    mmio_saved_valid_q = 1'b0;
    for (integer slot = 0; slot < 128; slot = slot + 1) begin
      memory_slot_valid[slot] = 1'b0;
      memory_slot_addr[slot] = '0;
      for (integer beat = 0; beat < 8; beat = beat + 1)
        backing_store[slot][beat] = '0;
    end
    for (core = 0; core < 2; core = core + 1) begin
      cpu_req_valid[core] = 1'b0;
      cpu_req_addr[core] = 32'b0;
      cpu_req_write[core] = 1'b0;
      cpu_req_wmask[core] = 8'b0;
      cpu_req_wdata[core] = 64'b0;
      cpu_resp_ready[core] = 1'b1;
    end

    cpu_req_valid[0] = 1'b1;
    cpu_req_addr[0] = 32'h0000_1000;
    cpu_req_valid[1] = 1'b1;
    cpu_req_addr[1] = 32'h3000_0000;
    #1;
    if (cpu_req_ready[0] || cpu_req_ready[1] || mmio_req_valid ||
        mem_rd_req_valid || mem_wr_req_valid || cpu_resp_valid[0] ||
        cpu_resp_valid[1])
      $fatal(1, "reset must block all external cache and MMIO handshakes");
    repeat (4) @(posedge clock);
    @(negedge clock);
    cpu_req_valid[0] = 1'b0;
    cpu_req_valid[1] = 1'b0;
    reset = 1'b0;

    // Keep malformed-protocol fault coverage out of the legal Main Top
    // regression dataset. Run it separately with +invalid_snoop_fault_only.
    if ($test$plusargs("invalid_snoop_fault_only")) begin
      reference_clear();
      invalid_snoop_line = 32'h0018_0000;
      cpu_access(0, invalid_snoop_line + 32'd24, 1'b1, 8'hFF,
                 64'hD1CE_0008_A55A_3CC3, ignored);
      cpu_issue_only(1, invalid_snoop_line + 32'd24,
                     1'b0, 8'h00, 64'b0);
      invalid_snoop_injected = 1'b0;
      for (invalid_snoop_cycles = 0; invalid_snoop_cycles < 1000;
           invalid_snoop_cycles = invalid_snoop_cycles + 1) begin
        @(negedge clock);
        if (dut.snoop_rsp_valid_core[0] &&
            dut.snoop_rsp_ready_core[0] &&
            (dut.snoop_rsp_opcode_core[0] == SNOOP_RSP_DATA)) begin
          force dut.snoop_rsp_opcode_core[0] = snoop_response_t'(2'b11);
          @(posedge clock);
          #1;
          release dut.snoop_rsp_opcode_core[0];
          invalid_snoop_injected = 1'b1;
          break;
        end
      end
      if (!invalid_snoop_injected || !dut.directory_protocol_error ||
          (dut.directory_protocol_error_code != 4'd8) || !fatal_error)
        $fatal(1, "invalid SnoopRead response did not raise Directory error code 8");
      @(negedge clock);
      reset = 1'b1;
      reference_clear();
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      if (fatal_error || dut.directory_protocol_error ||
          (dut.monitor_l1_mshr_valid != 4'b0000) ||
          (dut.monitor_directory_active_contexts != 4'b0000))
        $fatal(1, "reset after invalid Snoop response did not clear the failed transaction");
      $display("PASS: isolated invalid SnoopRead response raises Directory error code 8; reset clears the failed context");
      $finish;
    end

`include "include/r6_directed_modes.svh"

    line_addr = 32'h0000_1000;
    word_addr = line_addr + 32'd24;
    initial_word = memory_word(line_addr, 3'd3);
    value0 = 64'h0123_4567_89AB_CDEF;
    value1 = 64'hFEDC_BA98_7654_3210;
    value2 = 64'h1122_3344_5566_7788;
    value3 = 64'hAABB_CCDD_EEFF_0011;
    value4 = 64'hDEAD_BEEF_CAFE_1234;
    clean_owner_line = 32'h0000_6000;
    clean_owner_word_addr = clean_owner_line + 32'd24;
    clean_owner_value = 64'h7654_3210_FEDC_BA98;
    mmio_addr = 32'h3000_0018;
    mmio_initial = mmio_initial_word(mmio_addr);
    mmio_masked = (mmio_initial & 64'hFFFF_FFFF_0000_0000) |
                  (value3 & 64'h0000_0000_FFFF_FFFF);
    mmio_count_before = mmio_request_count;

`include "include/l2_multisnoop_victim.svh"

`include "include/backpressure_cases.svh"

`include "include/hit_under_miss_coverage.svh"

`include "include/same_core_miss_under_miss_coverage.svh"

`include "include/four_cpu_miss_pressure.svh"

`include "include/four_context_owner_snoop.svh"

`include "include/mesi_and_concurrency_cases.svh"

`include "include/replacement_and_l2_victims.svh"

`include "include/phase4_replacement_race.svh"

`include "include/risk_closure_patterns.svh"

`include "include/r5_data_address_sweep.svh"

`include "include/r5_replacement_pointer_sweep.svh"

`include "include/r5_mshr_write_payload.svh"

`include "include/r5_hit_under_miss_toggle.svh"

`include "include/r5_four_context_address_toggle.svh"

`include "include/r5_mmio_data_toggle.svh"

`include "include/risk_reset_states.svh"

`include "include/random_and_reset_cases.svh"

`include "include/error_and_summary_cases.svh"
`endif
