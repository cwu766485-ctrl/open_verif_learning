begin : four_context_owner_data_snoop
  localparam logic [31:0] owner_a = 32'h1000_1000;
  localparam logic [31:0] owner_b = 32'h1000_1040;
  localparam logic [31:0] owner_c = 32'h1000_1080;
  localparam logic [31:0] owner_cold = 32'h1000_10C0;
  logic [63:0] expected_owner_data [0:3];
  logic [TXN_ID_WIDTH-1:0] owner_txn [0:3];
  logic [63:0] ignored_owner_data;
  integer owner_cycles;
  integer owner_snoop_data_responses;
  integer owner_response_count [0:1];
  integer max_owner_l1;
  integer max_owner_directory;
  integer observed_owner_l1;
  integer observed_owner_directory;
  logic [2:0] owner_context_snoop_seen;
  logic owner_snapshots_ready;
  logic owner_txn_captured;

  // A stalled cold refill overlaps legal GetS transactions that target
  // dirty-M owners. The test records the natural Directory occupancy and
  // owner Snoop activity before releasing memory backpressure, then checks
  // that all owners and responses drain without forcing internal Ready.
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

  cpu_access(0, owner_a + 32'd24, 1'b1, 8'hFF,
             64'hA0A0_1111_2222_3333, ignored_owner_data);
  cpu_access(0, owner_b + 32'd24, 1'b1, 8'hFF,
             64'hB1B1_4444_5555_6666, ignored_owner_data);
  cpu_access(1, owner_c + 32'd24, 1'b1, 8'hFF,
             64'hC2C2_7777_8888_9999, ignored_owner_data);
  reference_get(owner_cold + 32'd24, expected_owner_data[0]);
  reference_get(owner_c + 32'd24, expected_owner_data[1]);
  reference_get(owner_a + 32'd24, expected_owner_data[2]);
  reference_get(owner_b + 32'd24, expected_owner_data[3]);

  benchmark_measure_enable = 1'b0;
  cpu_resp_ready[0] = 1'b0;
  cpu_resp_ready[1] = 1'b0;
  stall_mem_rd_req = 1'b1;
  stall_mem_rd_data = 1'b1;
  owner_snoop_data_responses = 0;
  owner_context_snoop_seen = 3'b000;
  owner_txn_captured = 1'b0;
  max_owner_l1 = 0;
  max_owner_directory = 0;

  // Core0's primary cold miss occupies context 0 and stalls at memory Ready.
  cpu_issue_only(0, owner_cold + 32'd24, 1'b0, 8'h00, 64'b0);
  for (owner_cycles = 0; owner_cycles < 300; owner_cycles++) begin
    @(posedge clock);
    if (mem_rd_req_valid && !mem_rd_req_ready)
      break;
  end
  if (owner_cycles == 300)
    $fatal(1, "cold miss did not reach the natural memory Ready stall");

  // Core0's secondary request reads Core1's M line. Core1's primary and
  // secondary requests read two Core0 M lines. All remain outstanding while
  // the first memory request keeps the shared line engine occupied.
  cpu_issue_only(0, owner_c + 32'd24, 1'b0, 8'h00, 64'b0);
  cpu_issue_only(1, owner_a + 32'd24, 1'b0, 8'h00, 64'b0);
  cpu_issue_only(1, owner_b + 32'd24, 1'b0, 8'h00, 64'b0);

  for (owner_cycles = 0; owner_cycles < 5000; owner_cycles++) begin
    @(posedge clock);
    if (dut.monitor_dir_snoop_rsp_valid && dut.monitor_dir_snoop_rsp_ready &&
        (dut.monitor_dir_snoop_rsp_opcode == SNOOP_RSP_DATA))
      owner_snoop_data_responses++;
    #1;
    observed_owner_l1 = $countones(dut.monitor_l1_mshr_valid);
    observed_owner_directory =
      $countones(dut.monitor_directory_active_contexts);
    if (observed_owner_l1 > max_owner_l1)
      max_owner_l1 = observed_owner_l1;
    if (observed_owner_directory > max_owner_directory)
      max_owner_directory = observed_owner_directory;

    if (int'(dut.directory_controller.contexts[1].context_i.state_q) inside {3, 4})
      owner_context_snoop_seen[0] = 1'b1;
    if (int'(dut.directory_controller.contexts[2].context_i.state_q) inside {3, 4})
      owner_context_snoop_seen[1] = 1'b1;
    if (int'(dut.directory_controller.contexts[3].context_i.state_q) inside {3, 4})
      owner_context_snoop_seen[2] = 1'b1;

    if (!owner_txn_captured && (dut.monitor_l1_mshr_valid == 4'b1111)) begin
      owner_txn[0] = dut.monitor_l1_mshr_txn_id[0*TXN_ID_WIDTH +: TXN_ID_WIDTH];
      owner_txn[1] = dut.monitor_l1_mshr_txn_id[1*TXN_ID_WIDTH +: TXN_ID_WIDTH];
      owner_txn[2] = dut.monitor_l1_mshr_txn_id[2*TXN_ID_WIDTH +: TXN_ID_WIDTH];
      owner_txn[3] = dut.monitor_l1_mshr_txn_id[3*TXN_ID_WIDTH +: TXN_ID_WIDTH];
      owner_txn_captured = 1'b1;
    end
    if ((observed_owner_l1 == 4) && (observed_owner_directory >= 3) &&
        (owner_snoop_data_responses >= 1) &&
        (owner_context_snoop_seen != 3'b000) && owner_txn_captured)
      break;
  end

  if ((max_owner_l1 != 4) || (max_owner_directory < 3) ||
      (owner_snoop_data_responses < 1) ||
      (owner_context_snoop_seen == 3'b000) || !owner_txn_captured)
    $fatal(1, "owner-data overlap setup failed: L1=%0d Directory=%0d DATA=%0d snoop_contexts=%b txn_ids=%0d",
           max_owner_l1, max_owner_directory, owner_snoop_data_responses,
           owner_context_snoop_seen, owner_txn_captured);
  if ((owner_txn[0] == owner_txn[1]) || (owner_txn[2] == owner_txn[3]))
    $fatal(1, "owner-data overlap reused a live same-core transaction ID");

  // Release natural memory backpressure once the four L1 misses and owner
  // Snoop activity overlap; the queued owners then drain through the bank.
  @(negedge clock);
  stall_mem_rd_req = 1'b0;
  stall_mem_rd_data = 1'b0;
  owner_snapshots_ready = 1'b0;
  for (owner_cycles = 0; owner_cycles < 5000; owner_cycles++) begin
    @(posedge clock);
    if (dut.monitor_dir_snoop_rsp_valid && dut.monitor_dir_snoop_rsp_ready &&
        (dut.monitor_dir_snoop_rsp_opcode == SNOOP_RSP_DATA))
      owner_snoop_data_responses++;
    #1;
    if (cpu_resp_valid[0] &&
        (cpu_resp_addr[0] !== owner_cold + 32'd24 ||
         cpu_resp_rdata[0] !== expected_owner_data[0]))
      $fatal(1, "Core0 cold-miss response has wrong address/data");
    if (cpu_resp_valid[1] &&
        (cpu_resp_addr[1] !== owner_a + 32'd24 ||
         cpu_resp_rdata[1] !== expected_owner_data[2]))
      $fatal(1, "Core1 owner-data response has wrong address/data");
    if (cpu_resp_valid[0] &&
        dut.l1_cluster.cores[0].secondary_resp_valid &&
        dut.l1_cluster.cores[0].secondary_resp_data_valid_q &&
        cpu_resp_valid[1] &&
        dut.l1_cluster.cores[1].secondary_resp_valid &&
        dut.l1_cluster.cores[1].secondary_resp_data_valid_q) begin
      owner_snapshots_ready = 1'b1;
      break;
    end
  end
  if (!owner_snapshots_ready)
    $fatal(1, "owner-data overlap did not reach all four checked response snapshots");
  if (owner_snoop_data_responses < 2)
    $fatal(1, "owner-data overlap completed only %0d DATA snoops (minimum 2)",
           owner_snoop_data_responses);
  if (dut.l1_cluster.cores[0].secondary_resp_addr !== owner_c + 32'd24 ||
      dut.l1_cluster.cores[0].secondary_resp_data_q !== expected_owner_data[1] ||
      dut.l1_cluster.cores[0].secondary_resp_txn_id !== owner_txn[1] ||
      dut.l1_cluster.cores[1].secondary_resp_addr !== owner_b + 32'd24 ||
      dut.l1_cluster.cores[1].secondary_resp_data_q !== expected_owner_data[3] ||
      dut.l1_cluster.cores[1].secondary_resp_txn_id !== owner_txn[3])
    $fatal(1, "secondary owner-data response snapshot lost address/ID/data association");
  if (cpu_resp_txn_id[0] !== owner_txn[0] ||
      cpu_resp_txn_id[1] !== owner_txn[2])
    $fatal(1, "primary owner-data response snapshot lost its transaction ID");

  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
  owner_response_count[0] = 0;
  owner_response_count[1] = 0;
  for (owner_cycles = 0; owner_cycles < 1000; owner_cycles++) begin
    @(posedge clock);
    if (cpu_resp_valid[0] && cpu_resp_ready[0]) begin
      if (owner_response_count[0] == 0) begin
        if (cpu_resp_addr[0] !== owner_cold + 32'd24 ||
            cpu_resp_txn_id[0] !== owner_txn[0] ||
            cpu_resp_rdata[0] !== expected_owner_data[0])
          $fatal(1, "Core0 primary cold-miss response retired incorrectly");
        state_model_apply_cpu(0, owner_cold + 32'd24, 1'b0);
      end else if (owner_response_count[0] == 1) begin
        if (cpu_resp_addr[0] !== owner_c + 32'd24 ||
            cpu_resp_txn_id[0] !== owner_txn[1] ||
            cpu_resp_rdata[0] !== expected_owner_data[1])
          $fatal(1, "Core0 secondary owner-data response retired out of order");
        state_model_apply_cpu(0, owner_c + 32'd24, 1'b0);
      end else
        $fatal(1, "unexpected extra Core0 owner-data response");
      owner_response_count[0]++;
    end
    if (cpu_resp_valid[1] && cpu_resp_ready[1]) begin
      if (owner_response_count[1] == 0) begin
        if (cpu_resp_addr[1] !== owner_a + 32'd24 ||
            cpu_resp_txn_id[1] !== owner_txn[2] ||
            cpu_resp_rdata[1] !== expected_owner_data[2])
          $fatal(1, "Core1 primary owner-data response retired incorrectly");
        state_model_apply_cpu(1, owner_a + 32'd24, 1'b0);
      end else if (owner_response_count[1] == 1) begin
        if (cpu_resp_addr[1] !== owner_b + 32'd24 ||
            cpu_resp_txn_id[1] !== owner_txn[3] ||
            cpu_resp_rdata[1] !== expected_owner_data[3])
          $fatal(1, "Core1 secondary owner-data response retired out of order");
        state_model_apply_cpu(1, owner_b + 32'd24, 1'b0);
      end else
        $fatal(1, "unexpected extra Core1 owner-data response");
      owner_response_count[1]++;
    end
    if ((owner_response_count[0] == 2) &&
        (owner_response_count[1] == 2))
      break;
  end
  if ((owner_response_count[0] != 2) || (owner_response_count[1] != 2))
    $fatal(1, "four owner-data responses did not drain in per-core FIFO order");
  state_model_check_all();
  if (fatal_error || directory_protocol_error || l2_protocol_error ||
      memory_adapter_protocol_error || memory_adapter_error)
    $fatal(1, "legal four-context owner-data traffic raised a protocol error");
  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
  $display("PASS: R5-MSHR-03 four L1 misses overlapped with Directory peak=%0d; owner DATA snoops=%0d, response FIFO, payload and final MESI checks passed",
           max_owner_directory, owner_snoop_data_responses);
end
