begin : r5_four_context_address_toggle
  logic [31:0] context_addr [0:3];
  logic [31:0] base_addr [0:3];
  logic [63:0] context_pattern;
  logic [63:0] context_expected [0:3];
  logic [TXN_ID_WIDTH-1:0] context_txn [0:3];
  logic [63:0] ignored_context_data;
  logic context_response_seen;
  integer context_wave;
  integer context_cycles;
  integer context_response_index;
  integer context_response_core;
  integer context_read_count_before;
  integer context_memory_slot [0:3][0:3];
  integer context_free_slot;

  base_addr[0] = 32'h2000_1000;
  base_addr[1] = 32'h2000_1040;
  base_addr[2] = 32'h2000_1080;
  base_addr[3] = 32'h2000_10C0;

  // Reset once, then keep the context registers live while four unique miss
  // addresses walk A -> complement -> A-with-one-tag-bit -> complement-with-
  // that-tag-bit-restored. Every phase is a real four-refill overlap.
  @(negedge clock);
  reset = 1'b1;
  cpu_req_valid[0] = 1'b0;
  cpu_req_valid[1] = 1'b0;
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
  stall_mem_rd_req = 1'b0;
  stall_mem_rd_data = 1'b0;
  stall_mem_wr_req = 1'b0;
  stall_mem_wr_data = 1'b0;
  inject_periodic_stalls = 1'b0;
  reference_clear();
  repeat (3) @(posedge clock);
  @(negedge clock);
  reset = 1'b0;

  // Reserve four free backing-store rows for realistic deterministic memory
  // contents. This is model initialization; all DUT reads still use the
  // ordinary memory Ready/Valid interface and response IDs.
  for (integer context_wave_idx = 0; context_wave_idx < 4;
       context_wave_idx++) begin
    for (integer context_idx = 0; context_idx < 4; context_idx++) begin
      context_free_slot = -1;
      for (integer slot = 0; slot < 128; slot++)
        if (!memory_slot_valid[slot] && (context_free_slot < 0))
          context_free_slot = slot;
      if (context_free_slot < 0)
        $fatal(1, "R5-MSHR-08 could not reserve sixteen deterministic memory rows");
      context_memory_slot[context_wave_idx][context_idx] = context_free_slot;
      memory_slot_valid[context_free_slot] = 1'b1;
      memory_slot_addr[context_free_slot] = 32'hFFFF_FFC0 +
        (32'(context_wave_idx * 4 + context_idx) << 6);
    end
  end

  for (context_wave = 0; context_wave < 4; context_wave++) begin
    case (context_wave)
      0: context_pattern = 64'hFFFF_FFFF_FFFF_FFFF;
      1: context_pattern = 64'h0000_0000_0000_0000;
      2: context_pattern = 64'hAAAA_AAAA_AAAA_AAAA;
      default: context_pattern = 64'h5555_5555_5555_5555;
    endcase
    for (integer context_idx = 0; context_idx < 4; context_idx++) begin
      case (context_wave)
        0: context_addr[context_idx] = base_addr[context_idx];
        1: context_addr[context_idx] = base_addr[context_idx] ^ 32'hFFFF_FFC0;
        2: context_addr[context_idx] = base_addr[context_idx] ^ 32'h0000_2000;
        default: context_addr[context_idx] =
                  (base_addr[context_idx] ^ 32'hFFFF_FFC0) ^ 32'h0000_2000;
      endcase
      memory_slot_addr[context_memory_slot[context_wave][context_idx]] =
        context_addr[context_idx];
      for (integer beat = 0; beat < 8; beat++)
        backing_store[context_memory_slot[context_wave][context_idx]][beat] =
          context_pattern;
      reference_get(context_addr[context_idx],
                    context_expected[context_idx]);
    end

    benchmark_measure_enable = 1'b0;
    inject_periodic_stalls = 1'b0;
    stall_mem_rd_req = 1'b1;
    stall_mem_rd_data = 1'b1;
    context_read_count_before = memory_read_count;
    cpu_resp_ready[0] = 1'b0;
    cpu_resp_ready[1] = 1'b0;

    cpu_issue_only(0, context_addr[0], 1'b0, 8'h00, 64'b0);
    context_response_seen = 1'b0;
    for (context_cycles = 0; context_cycles < 300; context_cycles++) begin
      @(posedge clock);
      if (mem_rd_req_valid && !mem_rd_req_ready) begin
        context_response_seen = 1'b1;
        break;
      end
    end
    if (!context_response_seen)
      $fatal(1, "R5-MSHR-08 first miss did not reach the memory Ready stall wave=%0d",
             context_wave);

    cpu_issue_only(1, context_addr[1], 1'b0, 8'h00, 64'b0);
    cpu_issue_only(0, context_addr[2], 1'b0, 8'h00, 64'b0);
    cpu_issue_only(1, context_addr[3], 1'b0, 8'h00, 64'b0);

    for (context_cycles = 0; context_cycles < 500; context_cycles++) begin
      @(posedge clock);
      #1;
      if ((dut.monitor_l1_mshr_valid == 4'b1111) &&
          (dut.monitor_directory_active_contexts == 4'b1111))
        break;
    end
    if (context_cycles == 500)
      $fatal(1, "R5-MSHR-08 failed to occupy four L1/Directory contexts wave=%0d L1=%b Directory=%b",
             context_wave, dut.monitor_l1_mshr_valid,
             dut.monitor_directory_active_contexts);

    for (integer context_idx = 0; context_idx < 4; context_idx++) begin
      if (dut.directory_controller.line_addr_q[context_idx] !==
          context_addr[context_idx])
        $fatal(1, "R5-MSHR-08 Directory context mapping changed wave=%0d context=%0d got=%08x expected=%08x",
               context_wave, context_idx,
               dut.directory_controller.line_addr_q[context_idx],
               context_addr[context_idx]);
    end

    context_txn[0] = dut.l1_cluster.cores[0].l1_mshr_txn_id_q[0];
    context_txn[1] = dut.l1_cluster.cores[1].l1_mshr_txn_id_q[0];
    context_txn[2] = dut.l1_cluster.cores[0].l1_mshr_txn_id_q[1];
    context_txn[3] = dut.l1_cluster.cores[1].l1_mshr_txn_id_q[1];
    if ((context_txn[0] == context_txn[2]) ||
        (context_txn[1] == context_txn[3]))
      $fatal(1, "R5-MSHR-08 reused a live CPU transaction ID wave=%0d",
             context_wave);

    stall_mem_rd_req = 1'b0;
    for (context_cycles = 0; context_cycles < 1500; context_cycles++) begin
      @(posedge clock);
      #1;
      if (($countones(dut.monitor_mem_mshr_valid) == 4) &&
          (memory_read_count >= context_read_count_before + 4))
        break;
    end
    if (context_cycles == 1500)
      $fatal(1, "R5-MSHR-08 failed to occupy four refill MSHRs wave=%0d valid=%b",
             context_wave, dut.monitor_mem_mshr_valid);

    @(negedge clock);
    stall_mem_rd_data = 1'b0;
    context_response_seen = 1'b0;
    for (context_cycles = 0; context_cycles < 5000; context_cycles++) begin
      @(posedge clock);
      #1;
      if (cpu_resp_valid[0] && cpu_resp_valid[1] &&
          dut.l1_cluster.cores[0].secondary_resp_valid &&
          dut.l1_cluster.cores[0].secondary_resp_data_valid_q &&
          dut.l1_cluster.cores[1].secondary_resp_valid &&
          dut.l1_cluster.cores[1].secondary_resp_data_valid_q) begin
        context_response_seen = 1'b1;
        break;
      end
    end
    if (!context_response_seen)
      $fatal(1, "R5-MSHR-08 did not retain all four response snapshots wave=%0d",
             context_wave);

    if (cpu_resp_addr[0] !== context_addr[0] ||
        cpu_resp_txn_id[0] !== context_txn[0] ||
        cpu_resp_rdata[0] !== context_expected[0] ||
        dut.l1_cluster.cores[0].secondary_resp_addr !== context_addr[2] ||
        dut.l1_cluster.cores[0].secondary_resp_txn_id !== context_txn[2] ||
        dut.l1_cluster.cores[0].secondary_resp_data_q !== context_expected[2] ||
        cpu_resp_addr[1] !== context_addr[1] ||
        cpu_resp_txn_id[1] !== context_txn[1] ||
        cpu_resp_rdata[1] !== context_expected[1] ||
        dut.l1_cluster.cores[1].secondary_resp_addr !== context_addr[3] ||
        dut.l1_cluster.cores[1].secondary_resp_txn_id !== context_txn[3] ||
        dut.l1_cluster.cores[1].secondary_resp_data_q !== context_expected[3])
      $fatal(1, "R5-MSHR-08 response snapshots lost address/ID/data association wave=%0d",
             context_wave);

    for (context_response_index = 0; context_response_index < 4;
         context_response_index++) begin
      case (context_response_index)
        0: context_response_core = 0;
        1: context_response_core = 1;
        2: context_response_core = 0;
        default: context_response_core = 1;
      endcase
      @(negedge clock);
      cpu_resp_ready[context_response_core] = 1'b1;
      context_response_seen = 1'b0;
      for (context_cycles = 0; context_cycles < 1000; context_cycles++) begin
        @(posedge clock);
        if (cpu_resp_valid[context_response_core]) begin
          context_response_seen = 1'b1;
          if (cpu_resp_addr[context_response_core] !==
                context_addr[context_response_index] ||
              cpu_resp_txn_id[context_response_core] !==
                context_txn[context_response_index] ||
              cpu_resp_rdata[context_response_core] !==
                context_expected[context_response_index])
            $fatal(1, "R5-MSHR-08 ordered response mismatch wave=%0d index=%0d",
                   context_wave, context_response_index);
          break;
        end
      end
      if (!context_response_seen)
        $fatal(1, "R5-MSHR-08 response timed out wave=%0d index=%0d",
               context_wave, context_response_index);
      @(negedge clock);
      cpu_resp_ready[context_response_core] = 1'b0;
      state_model_apply_cpu(context_response_core,
                            context_addr[context_response_index], 1'b0);
    end

    state_model_check_all();
    if (dut.monitor_l1_mshr_valid != 4'b0000)
      $fatal(1, "R5-MSHR-08 left live CPU misses after drain wave=%0d valid=%b",
             context_wave, dut.monitor_l1_mshr_valid);
    $display("PASS: R5-MSHR-08 four-context complementary-address wave=%0d drained all refill and CPU IDs in order",
             context_wave);
    cpu_resp_ready[0] = 1'b1;
    cpu_resp_ready[1] = 1'b1;
  end

  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
  $display("PASS: R5-MSHR-08 four Directory contexts observed A/complement/tag-bit-return address patterns across four legal four-refill overlaps");
end
