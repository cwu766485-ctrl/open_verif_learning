begin : same_core_miss_under_miss_raw_coverage
  logic [63:0] miss_a_expected;
  logic [63:0] miss_b_expected;
  logic [TXN_ID_WIDTH-1:0] miss_a_txn_id;
  logic [TXN_ID_WIDTH-1:0] miss_b_txn_id;
  logic miss_a_dir_accepted;
  logic miss_b_dir_accepted;
  logic first_miss_stalled;
  logic primary_response_seen;
  logic secondary_snapshot_seen;
  integer miss_under_miss_cycles;
  integer miss_under_miss_responses;

  // Keep the first memory request pending while allocating a second, distinct
  // same-core L1 miss. This checks the two-entry L1 MSHR and Directory request
  // path in the instrumented subsystem top, independently of Python coverage.
  reference_get(32'h0000_B000, miss_a_expected);
  reference_get(32'h0000_C000, miss_b_expected);
  benchmark_measure_enable = 1'b0;
  inject_periodic_stalls = 1'b0;
  stall_mem_rd_req = 1'b1;
  cpu_resp_ready[0] = 1'b0;
  cpu_issue_only(0, 32'h0000_B000, 1'b0, 8'h00, 64'b0);

  miss_a_dir_accepted = 1'b0;
  miss_b_dir_accepted = 1'b0;
  first_miss_stalled = 1'b0;
  primary_response_seen = 1'b0;
  for (miss_under_miss_cycles = 0; miss_under_miss_cycles < 200;
       miss_under_miss_cycles++) begin
    @(posedge clock);
    if (dut.cluster_dir_req_valid && dut.dir_req_ready &&
        dut.cluster_dir_req_src_id == 1'b0 &&
        dut.cluster_dir_req_addr == 32'h0000_B000) begin
      miss_a_dir_accepted = 1'b1;
      miss_a_txn_id = dut.cluster_dir_req_txn_id;
    end
    if ((dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) &&
        mem_rd_req_valid && !mem_rd_req_ready) begin
      first_miss_stalled = 1'b1;
    end
    if (miss_a_dir_accepted && first_miss_stalled)
      break;
  end
  if (!miss_a_dir_accepted || !first_miss_stalled)
    $fatal(1, "first miss did not both handshake at Directory and stall at memory");
  if (dut.l1_cluster.cores[0].l1_mshr_txn_id_q[0] !== miss_a_txn_id)
    $fatal(1, "first MSHR transaction ID differs from accepted Directory request");

  cpu_issue_only(0, 32'h0000_C000, 1'b0, 8'h00, 64'b0);
  if (dut.monitor_l1_mshr_valid[1:0] !== 2'b11)
    $fatal(1, "two distinct same-core L1 MSHRs were not simultaneously active: %b",
           dut.monitor_l1_mshr_valid[1:0]);
  miss_b_txn_id = dut.l1_cluster.cores[0].l1_mshr_txn_id_q[1];
  if (miss_a_txn_id == miss_b_txn_id)
    $fatal(1, "same-core outstanding misses were assigned duplicate transaction IDs");

  // Require both Directory request handshakes before allowing the first AXI
  // read to proceed. The request IDs must remain associated with A and B.
  for (miss_under_miss_cycles = 0; miss_under_miss_cycles < 200;
       miss_under_miss_cycles++) begin
    @(posedge clock);
    if (dut.cluster_dir_req_valid && dut.dir_req_ready &&
        dut.cluster_dir_req_src_id == 1'b0) begin
      if (dut.cluster_dir_req_addr == 32'h0000_C000 &&
          dut.cluster_dir_req_txn_id == miss_b_txn_id)
        miss_b_dir_accepted = 1'b1;
    end
    if (miss_a_dir_accepted && miss_b_dir_accepted)
      break;
  end
  if (!(miss_a_dir_accepted && miss_b_dir_accepted))
    $fatal(1, "both same-core misses did not complete Directory request handshakes");

  stall_mem_rd_req = 1'b0;
  primary_response_seen = 1'b0;
  for (miss_under_miss_cycles = 0; miss_under_miss_cycles < 2000;
       miss_under_miss_cycles++) begin
    @(posedge clock);
    if (cpu_resp_valid[0]) begin
      primary_response_seen = 1'b1;
      if (cpu_resp_addr[0] !== 32'h0000_B000 ||
          cpu_resp_txn_id[0] !== miss_a_txn_id ||
          cpu_resp_rdata[0] !== miss_a_expected)
        $fatal(1, "first miss response association/data mismatch under backpressure");
      break;
    end
  end
  if (!primary_response_seen)
    $fatal(1, "first same-core miss response did not arrive");

  // The first CPU response remains stalled while the second transaction runs.
  // Observe the second context's real response snapshot before retiring A.
  secondary_snapshot_seen = 1'b0;
  for (miss_under_miss_cycles = 0; miss_under_miss_cycles < 2000;
       miss_under_miss_cycles++) begin
    @(posedge clock);
    if (!cpu_resp_valid[0] || cpu_resp_addr[0] !== 32'h0000_B000 ||
        cpu_resp_txn_id[0] !== miss_a_txn_id ||
        cpu_resp_rdata[0] !== miss_a_expected)
      $fatal(1, "older CPU response changed while younger miss was in flight");
    if (dut.l1_cluster.cores[0].secondary_resp_valid &&
        dut.l1_cluster.cores[0].secondary_resp_data_valid_q) begin
      secondary_snapshot_seen = 1'b1;
      if (dut.l1_cluster.cores[0].secondary_resp_addr !== 32'h0000_C000 ||
          dut.l1_cluster.cores[0].secondary_resp_txn_id !== miss_b_txn_id ||
          dut.l1_cluster.cores[0].secondary_resp_data_q !== miss_b_expected)
        $fatal(1, "secondary miss snapshot was misassociated or has incorrect data");
      break;
    end
  end
  if (!secondary_snapshot_seen)
    $fatal(1, "younger same-core miss did not reach its checked response snapshot");

  // Release response backpressure and check in-order retirement and payloads.
  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  miss_under_miss_responses = 0;
  for (miss_under_miss_cycles = 0; miss_under_miss_cycles < 1000;
       miss_under_miss_cycles++) begin
    @(posedge clock);
    if (cpu_resp_valid[0] && cpu_resp_ready[0]) begin
      if (miss_under_miss_responses == 0) begin
        if (cpu_resp_addr[0] !== 32'h0000_B000 ||
            cpu_resp_txn_id[0] !== miss_a_txn_id ||
            cpu_resp_rdata[0] !== miss_a_expected)
          $fatal(1, "same-core miss responses did not retire in request order (A)");
      end else if (miss_under_miss_responses == 1) begin
        if (cpu_resp_addr[0] !== 32'h0000_C000 ||
            cpu_resp_txn_id[0] !== miss_b_txn_id ||
            cpu_resp_rdata[0] !== miss_b_expected)
          $fatal(1, "same-core miss responses did not retire in request order (B)");
      end
      miss_under_miss_responses++;
      if (miss_under_miss_responses == 2)
        break;
    end
  end
  if (miss_under_miss_responses != 2)
    $fatal(1, "same-core two-MSHR response retirement timed out, count=%0d",
           miss_under_miss_responses);

  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  state_model_apply_cpu(0, 32'h0000_B000, 1'b0);
  state_model_apply_cpu(0, 32'h0000_C000, 1'b0);
  state_model_check_all();
  if (dut.monitor_l1_mshr_valid[1:0] !== 2'b00)
    $fatal(1, "same-core MSHR entries did not retire after both CPU responses");
  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
  $display("PASS: same-core two-MSHR miss association, Directory handshakes, stalled ordered responses and data snapshots");
end
