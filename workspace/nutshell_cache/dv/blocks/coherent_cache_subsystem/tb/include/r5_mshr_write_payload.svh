begin : r5_mshr_write_payload_sweep
  logic [31:0] write_addr [0:3];
  logic [TXN_ID_WIDTH-1:0] write_txn [0:3];
  logic [63:0] write_data;
  logic write_response_seen;
  integer write_wave;
  integer write_cycles;
  integer write_read_count_before;
  integer write_response_count;
  integer write_response_core;
  integer write_response_index;

  // Exercise write payload capture in both entries of each CPU's two-entry
  // MSHR. A full-zero phase follows a full-one phase without reset so every
  // bit in the secondary MSHR payload crosses in both directions.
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

  for (write_wave = 0; write_wave < 2; write_wave++) begin
    if (write_wave == 0) begin
      write_data = 64'hFFFF_FFFF_FFFF_FFFF;
      write_addr[0] = 32'h2000_1000;
      write_addr[1] = 32'h2000_1040;
      write_addr[2] = 32'h2000_1080;
      write_addr[3] = 32'h2000_10C0;
    end else begin
      write_data = 64'h0000_0000_0000_0000;
      write_addr[0] = 32'h2200_1100;
      write_addr[1] = 32'h2200_1140;
      write_addr[2] = 32'h2200_1180;
      write_addr[3] = 32'h2200_11C0;
    end

    benchmark_measure_enable = 1'b0;
    inject_periodic_stalls = 1'b0;
    stall_mem_rd_req = 1'b1;
    stall_mem_rd_data = 1'b1;
    write_read_count_before = memory_read_count;
    cpu_resp_ready[0] = 1'b0;
    cpu_resp_ready[1] = 1'b0;

    cpu_issue_only(0, write_addr[0], 1'b1, 8'hFF, write_data);
    cpu_issue_only(0, write_addr[1], 1'b1, 8'hFF, write_data);
    cpu_issue_only(1, write_addr[2], 1'b1, 8'hFF, write_data);
    cpu_issue_only(1, write_addr[3], 1'b1, 8'hFF, write_data);

    for (write_cycles = 0; write_cycles < 500; write_cycles++) begin
      @(posedge clock);
      #1;
      if ((dut.monitor_l1_mshr_valid == 4'b1111) &&
          (dut.monitor_directory_active_contexts == 4'b1111))
        break;
    end
    if (write_cycles == 500)
      $fatal(1, "R5-MSHR-06 failed to allocate four write miss contexts wave=%0d L1=%b Directory=%b",
             write_wave, dut.monitor_l1_mshr_valid,
             dut.monitor_directory_active_contexts);

    if ((dut.l1_cluster.cores[0].l1_mshr_wdata_q[0] !== write_data) ||
        (dut.l1_cluster.cores[0].l1_mshr_wdata_q[1] !== write_data) ||
        (dut.l1_cluster.cores[1].l1_mshr_wdata_q[0] !== write_data) ||
        (dut.l1_cluster.cores[1].l1_mshr_wdata_q[1] !== write_data))
      $fatal(1, "R5-MSHR-06 captured wrong primary/secondary write payload wave=%0d",
             write_wave);

    write_txn[0] = dut.l1_cluster.cores[0].l1_mshr_txn_id_q[0];
    write_txn[1] = dut.l1_cluster.cores[0].l1_mshr_txn_id_q[1];
    write_txn[2] = dut.l1_cluster.cores[1].l1_mshr_txn_id_q[0];
    write_txn[3] = dut.l1_cluster.cores[1].l1_mshr_txn_id_q[1];
    if ((write_txn[0] == write_txn[1]) ||
        (write_txn[2] == write_txn[3]))
      $fatal(1, "R5-MSHR-06 reused a live per-core transaction ID wave=%0d",
             write_wave);

    // Hold the refill stream until all four memory IDs are accepted, then
    // release it and retain the resulting CPU snapshots for checking.
    stall_mem_rd_req = 1'b0;
    for (write_cycles = 0; write_cycles < 1500; write_cycles++) begin
      @(posedge clock);
      #1;
      if (($countones(dut.monitor_mem_mshr_valid) == 4) &&
          (memory_read_count >= write_read_count_before + 4))
        break;
    end
    if (write_cycles == 1500)
      $fatal(1, "R5-MSHR-06 did not occupy four refill MSHRs wave=%0d valid=%b reads=%0d",
             write_wave, dut.monitor_mem_mshr_valid, memory_read_count);

    @(negedge clock);
    stall_mem_rd_data = 1'b0;
    for (write_cycles = 0; write_cycles < 5000; write_cycles++) begin
      @(posedge clock);
      #1;
      if (cpu_resp_valid[0] && cpu_resp_valid[1] &&
          dut.l1_cluster.cores[0].secondary_resp_valid &&
          dut.l1_cluster.cores[0].secondary_resp_data_valid_q &&
          dut.l1_cluster.cores[1].secondary_resp_valid &&
          dut.l1_cluster.cores[1].secondary_resp_data_valid_q)
        break;
    end
    if (write_cycles == 5000)
      $fatal(1, "R5-MSHR-06 failed to retain all four write responses wave=%0d",
             write_wave);
    if ((cpu_resp_addr[0] !== write_addr[0]) ||
        (cpu_resp_write[0] !== 1'b1) ||
        (cpu_resp_txn_id[0] !== write_txn[0]) ||
        (dut.l1_cluster.cores[0].secondary_resp_addr !== write_addr[1]) ||
        (dut.l1_cluster.cores[0].secondary_resp_txn_id !== write_txn[1]) ||
        (cpu_resp_addr[1] !== write_addr[2]) ||
        (cpu_resp_write[1] !== 1'b1) ||
        (cpu_resp_txn_id[1] !== write_txn[2]) ||
        (dut.l1_cluster.cores[1].secondary_resp_addr !== write_addr[3]) ||
        (dut.l1_cluster.cores[1].secondary_resp_txn_id !== write_txn[3]))
      $fatal(1, "R5-MSHR-06 response address/ID association mismatch wave=%0d",
             write_wave);

    // Retire one response at a time and update the model without running its
    // all-cache audit until all four concurrently completed misses are known.
    for (write_response_count = 0; write_response_count < 4;
         write_response_count++) begin
      case (write_response_count)
        0: begin write_response_core = 0; write_response_index = 0; end
        1: begin write_response_core = 1; write_response_index = 2; end
        2: begin write_response_core = 0; write_response_index = 1; end
        default: begin write_response_core = 1; write_response_index = 3; end
      endcase
      @(negedge clock);
      cpu_resp_ready[write_response_core] = 1'b1;
      write_response_seen = 1'b0;
      for (write_cycles = 0; write_cycles < 1000; write_cycles++) begin
        @(posedge clock);
        if (cpu_resp_valid[write_response_core] &&
            cpu_resp_ready[write_response_core]) begin
          if ((cpu_resp_addr[write_response_core] !==
               write_addr[write_response_index]) ||
              (cpu_resp_write[write_response_core] !== 1'b1) ||
              (cpu_resp_txn_id[write_response_core] !==
               write_txn[write_response_index]))
            $fatal(1, "R5-MSHR-06 write response order/ID mismatch wave=%0d response=%0d",
                   write_wave, write_response_count);
          write_response_seen = 1'b1;
          break;
        end
      end
      if (!write_response_seen)
        $fatal(1, "R5-MSHR-06 write response timed out wave=%0d response=%0d",
               write_wave, write_response_count);
      @(negedge clock);
      cpu_resp_ready[write_response_core] = 1'b0;
      reference_write(write_addr[write_response_index], 8'hFF, write_data);
      state_model_apply_cpu(write_response_core,
                            write_addr[write_response_index], 1'b1);
    end
    state_model_check_all();
    if (dut.monitor_l1_mshr_valid != 4'b0000)
      $fatal(1, "R5-MSHR-06 write MSHRs did not retire after responses wave=%0d valid=%b",
             write_wave, dut.monitor_l1_mshr_valid);

    cpu_resp_ready[0] = 1'b1;
    cpu_resp_ready[1] = 1'b1;
    expect_word(0, write_addr[0], write_data);
    expect_word(0, write_addr[1], write_data);
    expect_word(1, write_addr[2], write_data);
    expect_word(1, write_addr[3], write_data);
  end

  $display("PASS: R5-MSHR-06 primary/secondary write MSHRs on both CPUs captured all-one then all-zero payloads; IDs, ordered responses, refill occupancy and readback passed");
  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
end
