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

// Legal directed closure for remaining reachable DUT toggle points:
//   1. cores[0].sec_way_q[1:0] (all 4 ways 0..3 via Core 0 secondary read misses)
//   2. monitor_dir_transfer_grant_conflict_valid (concurrent dir_xfer_start + dir_grant_has_data)
begin : cov_final_reachable_toggle_closure
  localparam logic [31:0] SEC_PRIMARY_ADDR = 32'h0500_0000;
  localparam logic [31:0] SEC_SET_BASE     = 32'h0501_0040;
  localparam logic [31:0] CONFLICT_L2_ADDR = 32'h0502_0080;
  localparam logic [31:0] CONFLICT_MISS_A  = 32'h0503_00C0;
  localparam logic [31:0] CONFLICT_MISS_B  = 32'h0504_0100;
  logic [63:0] rdata_tmp;
  logic [63:0] expected_sec;
  logic [63:0] expected_pri;
  logic [31:0] sec_addr;
  integer widx;
  integer cyc;
  logic got_sec_resp;
  logic got_pri_resp;
  logic saw_way0;
  logic saw_way1;
  logic saw_way2;
  logic saw_way3;
  logic saw_conflict;

  cov_gap_reset();
  saw_way0 = 1'b0;
  saw_way1 = 1'b0;
  saw_way2 = 1'b0;
  saw_way3 = 1'b0;

  // Sweep all 4 allocation ways (0..3) of Core 0's secondary MSHR (sec_way_q[1:0]).
  // Each iteration allocates a fresh line in the same L1 set (stride 0x2000 = 8 KiB)
  // while a distinct-set primary miss on Core 0 is stalled in backing memory.
  for (widx = 0; widx < 4; widx++) begin
    sec_addr = SEC_SET_BASE + (32'(widx) << 13);
    expected_pri = memory_word(SEC_PRIMARY_ADDR + (32'(widx) << 13), 3'd0);
    expected_sec = memory_word(sec_addr, 3'd0);

    @(negedge clock);
    stall_mem_rd_req = 1'b1;
    cpu_issue_only(0, SEC_PRIMARY_ADDR + (32'(widx) << 13), 1'b0, 8'h00, 64'b0);
    for (cyc = 0; cyc < 200; cyc++) begin
      @(posedge clock);
      if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) // CPU_WAIT_GRANT
        break;
    end
    // Issue secondary read miss to SEC_SET_BASE + widx*8KiB (distinct L1 set).
    cpu_issue_only(0, sec_addr, 1'b0, 8'h00, 64'b0);
    for (cyc = 0; cyc < 100; cyc++) begin
      @(posedge clock);
      if (dut.l1_cluster.cores[0].sec_state_q != 3'd0) begin
        case (dut.l1_cluster.cores[0].sec_way_q)
          2'd0: saw_way0 = 1'b1;
          2'd1: saw_way1 = 1'b1;
          2'd2: saw_way2 = 1'b1;
          2'd3: saw_way3 = 1'b1;
        endcase
        break;
      end
    end
    @(negedge clock);
    stall_mem_rd_req = 1'b0;
    got_sec_resp = 1'b0;
    got_pri_resp = 1'b0;
    for (cyc = 0; cyc < 1000; cyc++) begin
      @(posedge clock);
      if (cpu_resp_valid[0] && cpu_resp_ready[0]) begin
        if (cpu_resp_addr[0] == sec_addr) begin
          if (cpu_resp_rdata[0] !== expected_sec)
            $fatal(1, "sec_way sweep secondary data mismatch way=%0d", widx);
          got_sec_resp = 1'b1;
        end else if (cpu_resp_addr[0] == (SEC_PRIMARY_ADDR + (32'(widx) << 13))) begin
          if (cpu_resp_rdata[0] !== expected_pri)
            $fatal(1, "sec_way sweep primary data mismatch way=%0d", widx);
          got_pri_resp = 1'b1;
        end
        if (got_sec_resp && got_pri_resp)
          break;
      end
    end
    if (!got_sec_resp || !got_pri_resp)
      $fatal(1, "sec_way sweep timed out at iter=%0d sec=%b pri=%b", widx, got_sec_resp, got_pri_resp);
    wait_l1_idle(2'b01);
  end
  if (!saw_way0 || !saw_way1 || !saw_way2 || !saw_way3)
    $fatal(1, "Core 0 sec_way_q did not visit all 4 ways: %b%b%b%b",
           saw_way0, saw_way1, saw_way2, saw_way3);

  // Trigger concurrent dir_xfer_start_valid && dir_xfer_start_ready && dir_grant_valid && dir_grant_has_data
  // by staggering Core 0 cold miss against Core 1 L2-hit across cycle offsets 0..15.
  cov_gap_reset();
  saw_conflict = 1'b0;
  // First bring CONFLICT_L2_ADDR into L2, then evict it from Core 0 L1 so it hits in L2.
  cpu_access(0, CONFLICT_L2_ADDR, 1'b0, 8'h00, 64'b0, rdata_tmp);
  for (widx = 1; widx <= 4; widx++)
    cpu_access(0, CONFLICT_L2_ADDR + (32'(widx) << 13), 1'b0, 8'h00, 64'b0, rdata_tmp);
  for (widx = 0; widx < 16 && !saw_conflict; widx++) begin
    logic [31:0] cold_a;
    cold_a = CONFLICT_MISS_A + (32'(widx) << 13);
    // Keep CONFLICT_L2_ADDR resident in L2 but evicted from Core 1 L1 (use Core 0 read + evict if needed).
    @(negedge clock);
    cpu_issue_only(1, CONFLICT_L2_ADDR, 1'b0, 8'h00, 64'b0);
    repeat (widx) @(posedge clock);
    @(negedge clock);
    cpu_issue_only(0, cold_a, 1'b0, 8'h00, 64'b0);
    got_pri_resp = 1'b0;
    got_sec_resp = 1'b0;
    for (cyc = 0; cyc < 1000; cyc++) begin
      @(posedge clock);
      if (dut.monitor_dir_transfer_grant_conflict_valid)
        saw_conflict = 1'b1;
      if (cpu_resp_valid[0] && cpu_resp_ready[0]) got_pri_resp = 1'b1;
      if (cpu_resp_valid[1] && cpu_resp_ready[1]) got_sec_resp = 1'b1;
      if (got_pri_resp && got_sec_resp) break;
    end
    if (!got_pri_resp || !got_sec_resp)
      $fatal(1, "transfer/grant overlap pair timed out at stagger=%0d", widx);
    // Evict CONFLICT_L2_ADDR from Core 1 L1 so next stagger iteration is an L2 hit again.
    if (!saw_conflict) begin
      integer ev;
      for (ev = 1; ev <= 4; ev++)
        cpu_access(1, CONFLICT_L2_ADDR + (32'(ev + widx * 4) << 13), 1'b0, 8'h00, 64'b0, rdata_tmp);
    end
  end
  cov_gap_reset();
  $display("PASS: final reachable toggle closure (sec_way_q 4-way=%b%b%b%b, conflict=%b)",
           saw_way0, saw_way1, saw_way2, saw_way3, saw_conflict);
end
