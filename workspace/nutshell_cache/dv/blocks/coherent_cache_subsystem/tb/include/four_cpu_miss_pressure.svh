begin : four_cpu_miss_pressure_raw_coverage
  localparam logic [31:0] miss_a_addr = 32'h1000_1000;
  localparam logic [31:0] miss_b_addr = 32'h1000_3000;
  localparam logic [31:0] miss_c_addr = 32'h1000_2000;
  localparam logic [31:0] miss_d_addr = 32'h1000_6000;
  logic [63:0] miss_expected [0:3];
  logic [TXN_ID_WIDTH-1:0] miss_txn [0:3];
  logic [31:0] held_xfer_addr;
  logic [TXN_ID_WIDTH-1:0] held_xfer_txn;
  logic [1:0] held_xfer_context;
  logic held_xfer_src;
  line_xfer_kind_t held_xfer_kind;
  logic [31:0] held_grant_addr;
  logic [TXN_ID_WIDTH-1:0] held_grant_txn;
  logic held_grant_dst;
  grant_opcode_t held_grant_opcode;
  logic held_grant_has_data;
  logic grant_lock_seen;
  integer pressure_cycles;
  integer response_count [0:1];
  integer max_l1_occupancy;
  integer max_directory_occupancy;
  integer max_refill_occupancy;
  integer observed_l1_occupancy;
  integer observed_directory_occupancy;
  integer observed_refill_occupancy;
  integer read_count_before;

  // Four different lines and four different L2 sets. Each core's two lines
  // also use different L1 sets, so this exercises real queue admission rather
  // than replacement or same-set serialization. Hold the first memory request
  // at the external Ready boundary while all four CPU miss contexts allocate.
  reference_get(miss_a_addr, miss_expected[0]);
  reference_get(miss_b_addr, miss_expected[1]);
  reference_get(miss_c_addr, miss_expected[2]);
  reference_get(miss_d_addr, miss_expected[3]);
  benchmark_measure_enable = 1'b0;
  inject_periodic_stalls = 1'b0;
  stall_mem_rd_req = 1'b1;
  stall_mem_rd_data = 1'b0;
  read_count_before = memory_read_count;
  cpu_resp_ready[0] = 1'b0;
  cpu_resp_ready[1] = 1'b0;

  cpu_issue_only(0, miss_a_addr, 1'b0, 8'h00, 64'b0);
  for (pressure_cycles = 0; pressure_cycles < 300; pressure_cycles++) begin
    @(posedge clock);
    if (mem_rd_req_valid && !mem_rd_req_ready &&
        dut.monitor_l1_mshr_valid[0])
      break;
  end
  if (pressure_cycles == 300)
    $fatal(1, "first miss did not reach the external memory request stall");

  cpu_issue_only(1, miss_b_addr, 1'b0, 8'h00, 64'b0);
  cpu_issue_only(0, miss_c_addr, 1'b0, 8'h00, 64'b0);
  cpu_issue_only(1, miss_d_addr, 1'b0, 8'h00, 64'b0);

  max_l1_occupancy = 0;
  max_directory_occupancy = 0;
  max_refill_occupancy = 0;
  for (pressure_cycles = 0; pressure_cycles < 500; pressure_cycles++) begin
    @(posedge clock);
    #1;
    observed_l1_occupancy = $countones(dut.monitor_l1_mshr_valid);
    observed_directory_occupancy =
      $countones(dut.monitor_directory_active_contexts);
    observed_refill_occupancy = $countones(dut.monitor_mem_mshr_valid);
    if (observed_l1_occupancy > max_l1_occupancy)
      max_l1_occupancy = observed_l1_occupancy;
    if (observed_directory_occupancy > max_directory_occupancy)
      max_directory_occupancy = observed_directory_occupancy;
    if (observed_refill_occupancy > max_refill_occupancy)
      max_refill_occupancy = observed_refill_occupancy;
    if ((dut.monitor_l1_mshr_valid == 4'b1111) &&
        (dut.monitor_l1_mshr_issued == 4'b1111) &&
        (dut.monitor_directory_active_contexts == 4'b1111) &&
        dut.directory_controller.xfer_offer_lock_q)
      break;
  end
  if (pressure_cycles == 500) begin
    $display("R5_MSHR_DIAG: l1_valid=%b l1_active=%b l1_issued=%b dir_active=%b refill=%b xfer=%b/%b xfer_lock=%b xfer_candidates=%b engine=%0d mem_req=%b/%b secondary=%b/%b",
             dut.monitor_l1_mshr_valid, dut.monitor_l1_mshr_active,
             dut.monitor_l1_mshr_issued, dut.monitor_directory_active_contexts,
             dut.monitor_mem_mshr_valid, dut.monitor_dir_xfer_live_valid,
             dut.monitor_dir_xfer_live_ready,
             dut.directory_controller.xfer_offer_lock_q,
             dut.directory_controller.xfer_valid_ctx, dut.monitor_engine_state,
             mem_rd_req_valid, mem_rd_req_ready,
             dut.l1_cluster.cores[0].secondary_dir_req_valid,
             dut.l1_cluster.cores[1].secondary_dir_req_valid);
    $fatal(1, "four CPU/Directory miss contexts and transfer offer lock did not overlap");
  end

  // Check the independently exposed L1 MSHR slots and their address/ID
  // association while the Directory bank is holding the transfer offer.
  if (dut.monitor_l1_mshr_addr[31:0] !== miss_a_addr ||
      dut.monitor_l1_mshr_addr[63:32] !== miss_c_addr ||
      dut.monitor_l1_mshr_addr[95:64] !== miss_b_addr ||
      dut.monitor_l1_mshr_addr[127:96] !== miss_d_addr)
    $fatal(1, "four-miss L1 slots do not match the accepted CPU address order");
  miss_txn[0] = dut.monitor_l1_mshr_txn_id[0*TXN_ID_WIDTH +: TXN_ID_WIDTH];
  miss_txn[2] = dut.monitor_l1_mshr_txn_id[1*TXN_ID_WIDTH +: TXN_ID_WIDTH];
  miss_txn[1] = dut.monitor_l1_mshr_txn_id[2*TXN_ID_WIDTH +: TXN_ID_WIDTH];
  miss_txn[3] = dut.monitor_l1_mshr_txn_id[3*TXN_ID_WIDTH +: TXN_ID_WIDTH];
  if ((miss_txn[0] == miss_txn[2]) || (miss_txn[1] == miss_txn[3]))
    $fatal(1, "same-core primary and secondary misses reused a live transaction ID");
  if ($countones(dut.directory_controller.xfer_valid_ctx) < 2)
    $fatal(1, "transfer offer was not competing with another eligible context");

  held_xfer_addr = dut.dir_xfer_addr;
  held_xfer_txn = dut.dir_xfer_txn_id;
  held_xfer_context = dut.dir_xfer_context_id;
  held_xfer_src = dut.dir_xfer_src;
  held_xfer_kind = dut.dir_xfer_kind;
  repeat (3) begin
    @(posedge clock);
    #1;
    if (!dut.monitor_dir_xfer_live_valid || dut.monitor_dir_xfer_live_ready ||
        !dut.directory_controller.xfer_offer_lock_q ||
        dut.dir_xfer_addr !== held_xfer_addr ||
        dut.dir_xfer_txn_id !== held_xfer_txn ||
        dut.dir_xfer_context_id !== held_xfer_context ||
        dut.dir_xfer_src !== held_xfer_src || dut.dir_xfer_kind !== held_xfer_kind)
      $fatal(1, "transfer offer/context changed during legal engine backpressure");
  end

  if (max_l1_occupancy < 4 || max_directory_occupancy < 4)
    $fatal(1, "four-miss occupancy was not observed at L1 and Directory: %0d/%0d",
           max_l1_occupancy, max_directory_occupancy);

  // Accept four reads while holding response Valid low. This separates the
  // refill-MSHR peak from the Directory-context peak and then allows multiple
  // completed refills to contend for the shared line engine's Grant path.
  stall_mem_rd_data = 1'b1;
  @(negedge clock);
  stall_mem_rd_req = 1'b0;
  grant_lock_seen = 1'b0;
  for (pressure_cycles = 0; pressure_cycles < 1000; pressure_cycles++) begin
    @(posedge clock);
    #1;
    observed_refill_occupancy = $countones(dut.monitor_mem_mshr_valid);
    if (observed_refill_occupancy > max_refill_occupancy)
      max_refill_occupancy = observed_refill_occupancy;
    if ((observed_refill_occupancy == 4) &&
        (memory_read_count >= read_count_before + 4))
      break;
  end
  if (pressure_cycles == 1000)
    $fatal(1, "four accepted Directory misses did not occupy four refill MSHRs");

  // Release read data only after all four refill IDs are live. CPU response
  // Ready stays low so all four payloads remain checkable before retirement.
  @(negedge clock);
  stall_mem_rd_data = 1'b0;
  for (pressure_cycles = 0; pressure_cycles < 5000; pressure_cycles++) begin
    @(posedge clock);
    if ($countones(dut.monitor_mem_mshr_valid) > max_refill_occupancy)
      max_refill_occupancy = $countones(dut.monitor_mem_mshr_valid);

    if (!grant_lock_seen && dut.dir_grant_valid && !dut.dir_grant_ready) begin
      held_grant_addr = dut.dir_grant_addr;
      held_grant_txn = dut.dir_grant_txn_id;
      held_grant_dst = dut.dir_grant_dst;
      held_grant_opcode = dut.dir_grant_opcode;
      held_grant_has_data = dut.dir_grant_has_data;
      #1;
      if (!dut.directory_controller.grant_offer_lock_q)
        $fatal(1, "naturally stalled Main Top grant did not set its offer lock");
      repeat (2) begin
        @(posedge clock);
        #1;
        if (!dut.dir_grant_valid || dut.dir_grant_ready ||
            !dut.directory_controller.grant_offer_lock_q ||
            dut.dir_grant_addr !== held_grant_addr ||
            dut.dir_grant_txn_id !== held_grant_txn ||
            dut.dir_grant_dst !== held_grant_dst ||
            dut.dir_grant_opcode !== held_grant_opcode ||
            dut.dir_grant_has_data !== held_grant_has_data)
          $fatal(1, "grant offer/context changed during legal engine backpressure");
      end
      grant_lock_seen = 1'b1;
    end

    if (cpu_resp_valid[0] &&
        (cpu_resp_addr[0] !== miss_a_addr ||
         cpu_resp_txn_id[0] !== miss_txn[0] ||
         cpu_resp_rdata[0] !== miss_expected[0]))
      $fatal(1, "held Core0 primary miss response has wrong address/ID/data");
    if (cpu_resp_valid[1] &&
        (cpu_resp_addr[1] !== miss_b_addr ||
         cpu_resp_txn_id[1] !== miss_txn[1] ||
         cpu_resp_rdata[1] !== miss_expected[1]))
      $fatal(1, "held Core1 primary miss response has wrong address/ID/data");

    if (cpu_resp_valid[0] && cpu_resp_valid[1] &&
        dut.l1_cluster.cores[0].secondary_resp_valid &&
        dut.l1_cluster.cores[0].secondary_resp_data_valid_q &&
        dut.l1_cluster.cores[1].secondary_resp_valid &&
        dut.l1_cluster.cores[1].secondary_resp_data_valid_q) begin
      if (dut.l1_cluster.cores[0].secondary_resp_addr !== miss_c_addr ||
          dut.l1_cluster.cores[0].secondary_resp_txn_id !== miss_txn[2] ||
          dut.l1_cluster.cores[0].secondary_resp_data_q !== miss_expected[2] ||
          dut.l1_cluster.cores[1].secondary_resp_addr !== miss_d_addr ||
          dut.l1_cluster.cores[1].secondary_resp_txn_id !== miss_txn[3] ||
          dut.l1_cluster.cores[1].secondary_resp_data_q !== miss_expected[3])
        $fatal(1, "held secondary miss response snapshot has wrong address/ID/data");
      break;
    end
  end
  if (pressure_cycles == 5000)
    $fatal(1, "four-miss refill did not reach all four checked response snapshots");
  if (max_refill_occupancy < 4)
    $fatal(1, "four-miss scenario did not occupy all refill MSHRs: %0d",
           max_refill_occupancy);

  // Retire each core's primary then secondary response and match every
  // transaction back to its original request. The regular state model checks
  // the final L1/Directory ownership after the complete drain.
  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
  response_count[0] = 0;
  response_count[1] = 0;
  for (pressure_cycles = 0; pressure_cycles < 5000; pressure_cycles++) begin
    @(posedge clock);
    if (cpu_resp_valid[0] && cpu_resp_ready[0]) begin
      if (response_count[0] == 0) begin
        if (cpu_resp_addr[0] !== miss_a_addr || cpu_resp_txn_id[0] !== miss_txn[0] ||
            cpu_resp_rdata[0] !== miss_expected[0])
          $fatal(1, "Core0 primary miss did not retire with its checked payload");
        state_model_apply_cpu(0, miss_a_addr, 1'b0);
      end else if (response_count[0] == 1) begin
        if (cpu_resp_addr[0] !== miss_c_addr || cpu_resp_txn_id[0] !== miss_txn[2] ||
            cpu_resp_rdata[0] !== miss_expected[2])
          $fatal(1, "Core0 secondary miss did not retire in request order");
        state_model_apply_cpu(0, miss_c_addr, 1'b0);
      end else begin
        $fatal(1, "unexpected extra Core0 response in four-miss drain");
      end
      response_count[0]++;
    end
    if (cpu_resp_valid[1] && cpu_resp_ready[1]) begin
      if (response_count[1] == 0) begin
        if (cpu_resp_addr[1] !== miss_b_addr || cpu_resp_txn_id[1] !== miss_txn[1] ||
            cpu_resp_rdata[1] !== miss_expected[1])
          $fatal(1, "Core1 primary miss did not retire with its checked payload");
        state_model_apply_cpu(1, miss_b_addr, 1'b0);
      end else if (response_count[1] == 1) begin
        if (cpu_resp_addr[1] !== miss_d_addr || cpu_resp_txn_id[1] !== miss_txn[3] ||
            cpu_resp_rdata[1] !== miss_expected[3])
          $fatal(1, "Core1 secondary miss did not retire in request order");
        state_model_apply_cpu(1, miss_d_addr, 1'b0);
      end else begin
        $fatal(1, "unexpected extra Core1 response in four-miss drain");
      end
      response_count[1]++;
    end
    if ((response_count[0] == 2) && (response_count[1] == 2))
      break;
  end
  if ((response_count[0] != 2) || (response_count[1] != 2))
    $fatal(1, "four-miss ordered response drain timed out: Core0=%0d Core1=%0d",
           response_count[0], response_count[1]);

  state_model_check_all();
  for (pressure_cycles = 0; pressure_cycles < 100; pressure_cycles++) begin
    @(posedge clock);
    if ((dut.monitor_l1_mshr_valid == 4'b0000) &&
        (dut.monitor_directory_active_contexts == 4'b0000) &&
        (dut.monitor_mem_mshr_valid == 4'b0000))
      break;
  end
  if (pressure_cycles == 100)
    $fatal(1, "four-miss drain leaked an L1, Directory, or refill context");
  if (fatal_error || directory_protocol_error || l2_protocol_error ||
      memory_adapter_protocol_error || memory_adapter_error)
    $fatal(1, "four-miss traffic raised a protocol or memory error");

  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
  $display("PASS: R5-MSHR-02 four CPU misses reached L1=%0d Directory=%0d Refill=%0d; transfer lock held stable, grant_lock_seen=%0d, and all four responses retired in order",
           max_l1_occupancy, max_directory_occupancy, max_refill_occupancy,
           grant_lock_seen);
end
