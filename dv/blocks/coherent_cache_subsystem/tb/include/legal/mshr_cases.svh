// legal/mshr_cases.svh
// 2 legal scenarios.

 // cov_controller_reset_arcs

// ============================================================
// 30. L1 set, way, refill-beat and address-bit sweep
//     Cacheable reads fill five congruent lines per set and read every word
//     in each refill. Address-bit traffic then covers both cores, hit responses,
//     stores and dirty replacement while keeping the reference model bounded.
// ============================================================
begin : cov_l1_refill_sweep
  integer sweep_base;
  integer sweep_set;
  integer sweep_tag;
  integer sweep_word;
  integer sweep_bit;
  integer sweep_core;
  logic [31:0] sweep_addr;
  logic [63:0] sweep_data;

  for (sweep_base = 0; sweep_base < 128; sweep_base = sweep_base + 20) begin
    cov_gap_reset();
    for (sweep_set = sweep_base;
         sweep_set < sweep_base + 20 && sweep_set < 128;
         sweep_set = sweep_set + 1) begin
      for (sweep_tag = 0; sweep_tag < 5; sweep_tag = sweep_tag + 1) begin
        for (sweep_word = 0; sweep_word < 8; sweep_word = sweep_word + 1) begin
          sweep_addr = 32'h0800_0000 + (32'(sweep_set) << 6) +
                       (32'(sweep_tag) << 13) + (32'(sweep_word) << 3);
          cpu_access(0, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
        end
      end
    end
  end

  // Core 0 owns the full set sweep above. Populate the selected power-of-two
  // sets in core 1 as well so its independent replacement-address path sees
  // each low set-index bit while displacing a clean line.
  cov_gap_reset();
  for (sweep_bit = 6; sweep_bit <= 11; sweep_bit = sweep_bit + 1) begin
    sweep_set = 1 << (sweep_bit - 6);
    for (sweep_tag = 0; sweep_tag < 5; sweep_tag = sweep_tag + 1) begin
      sweep_addr = 32'h0800_0000 + (32'(sweep_set) << 6) +
                   (32'(sweep_tag) << 13);
      cpu_access(1, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
    end
  end

  cov_gap_reset();
  // Exercise the same upper address bits through cacheable line traffic.
  // The following MMIO sweep intentionally keeps bit 31 set and cannot
  // exercise the L1, Directory, or L2 line-address datapaths.
  sweep_addr = 32'h0000_0000;
  for (sweep_core = 0; sweep_core < 2; sweep_core++) begin
    cpu_access(sweep_core, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
    cpu_access(sweep_core, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
  end
  for (sweep_bit = 6; sweep_bit < 30; sweep_bit = sweep_bit + 1) begin
    sweep_addr = 32'h1 << sweep_bit;
    for (sweep_core = 0; sweep_core < 2; sweep_core++) begin
      cpu_access(sweep_core, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
      cpu_access(sweep_core, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
    end
    cpu_access(0, sweep_addr, 1'b1, 8'hFF,
               64'hA5A5_5A5A_F0F0_0F0F, sweep_data);
  end
  sweep_addr = 32'h0000_0000;
  cpu_access(0, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);

  for (sweep_bit = 6; sweep_bit < 31; sweep_bit = sweep_bit + 1) begin
    sweep_addr = 32'h8000_0000;
    cpu_access(0, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
    sweep_addr = 32'h8000_0000 | (32'h1 << sweep_bit);
    cpu_access(0, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
  end
  sweep_addr = 32'h1000_0000;
  cpu_access(0, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);
  sweep_addr = 32'h9000_0000;
  cpu_access(0, sweep_addr, 1'b0, 8'h00, 64'b0, sweep_data);

  $display("PASS: L1 set/way/refill and cacheable address-bit sweep");
end // cov_hit_under_miss_id_wrap

// Exercise the upper bits of core 1's legal hit-under-miss response IDs while
// a different core-1 miss remains live at the memory request boundary.
begin : cov_core1_hit_under_miss_id_width
  logic [63:0] resident_expected;
  logic [63:0] miss_expected;
  logic [63:0] response_data;
  logic [TXN_ID_WIDTH-1:0] pending_miss_id;
  logic [31:0] hit_addr;
  logic pending_seen;
  logic response_seen;
  logic saw_id_zero;
  logic saw_id_eight;
  integer hit_index;
  integer wait_cycles;

  localparam logic [31:0] CORE1_ID_RESIDENT = 32'h0000_D000;
  localparam logic [31:0] CORE1_ID_MISS = 32'h0000_E000;

  cov_gap_reset();
  cpu_access(1, CORE1_ID_RESIDENT, 1'b0, 8'h00, 64'b0, response_data);
  reference_get(CORE1_ID_RESIDENT, resident_expected);
  reference_get(CORE1_ID_MISS, miss_expected);
  stall_mem_rd_req = 1'b1;
  cpu_issue_only(1, CORE1_ID_MISS, 1'b0, 8'h00, 64'b0);
  pending_seen = 1'b0;
  for (wait_cycles = 0; wait_cycles < 200; wait_cycles++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[1].controller_cpu_state == 3'd2 &&
        mem_rd_req_valid && !mem_rd_req_ready) begin
      pending_seen = 1'b1;
      break;
    end
  end
  if (!pending_seen)
    $fatal(1, "core1 hit-under-miss ID setup did not hold its miss at CPU_WAIT_GRANT");
  pending_miss_id = dut.l1_cluster.cores[1].ctrl_resp_txn_id;

  cpu_resp_ready[1] = 1'b1;
  saw_id_zero = 1'b0;
  saw_id_eight = 1'b0;
  for (hit_index = 0; hit_index < 10; hit_index++) begin
    hit_addr = CORE1_ID_RESIDENT;
    cpu_issue_only(1, hit_addr, 1'b0, 8'h00, 64'b0);
    response_seen = 1'b0;
    for (wait_cycles = 0; wait_cycles < 32; wait_cycles++) begin
      @(posedge clock);
      if (cpu_resp_valid[1] && cpu_resp_ready[1]) begin
        if (cpu_resp_addr[1] !== hit_addr ||
            cpu_resp_rdata[1] !== resident_expected ||
            cpu_resp_txn_id[1] == pending_miss_id)
          $fatal(1, "core1 hit-under-miss response mismatch at ID sweep index %0d",
                 hit_index);
        saw_id_zero |= !cpu_resp_txn_id[1][3];
        saw_id_eight |= cpu_resp_txn_id[1][3];
        response_seen = 1'b1;
        break;
      end
    end
    if (!response_seen)
      $fatal(1, "core1 hit-under-miss ID sweep response timed out at index %0d",
             hit_index);
  end
  if (!saw_id_zero || !saw_id_eight)
    $fatal(1, "core1 hit-under-miss responses missed a txn ID bit-3 polarity");

  @(negedge clock);
  stall_mem_rd_req = 1'b0;
  cpu_resp_ready[1] = 1'b0;
  response_seen = 1'b0;
  for (wait_cycles = 0; wait_cycles < 1000; wait_cycles++) begin
    @(posedge clock);
    if (cpu_resp_valid[1]) begin
      if (cpu_resp_addr[1] !== CORE1_ID_MISS ||
          cpu_resp_rdata[1] !== miss_expected ||
          cpu_resp_txn_id[1] !== pending_miss_id)
        $fatal(1, "core1 hit-under-miss ID sweep changed the pending miss response");
      response_seen = 1'b1;
      break;
    end
  end
  if (!response_seen)
    $fatal(1, "core1 hit-under-miss ID sweep pending response timed out");

  @(negedge clock);
  cpu_resp_ready[1] = 1'b1;
  @(posedge clock);
  state_model_apply_cpu(1, CORE1_ID_RESIDENT, 1'b0);
  state_model_apply_cpu(1, CORE1_ID_MISS, 1'b0);
  wait_l1_idle(2'b10);
  state_model_check_all();
  cov_gap_reset();
  $display("PASS: core1 hit-under-miss response IDs exercise bit 3 without changing the live miss ID");
end
