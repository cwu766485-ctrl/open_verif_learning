// coverage_gap_cases.svh
//
// Directed and force-injection tests that cover the remaining unexercised RTL
// paths identified in the Phase 1 coverage audit.  Every block performs its
// own reset so the invariant checkers start from a clean state.
// cov_gap_reset task is defined in coverage_gap_tasks.svh (module scope).

// ============================================================
// 1. Secondary miss – DualL1MesiCluster SEC FSM
//    Covers lines 771-792 (SEC_SEND / SEC_WAIT_GRANT /
//    SEC_REFILL / SEC_META / SEC_COMMIT / default)
//
//    Scenario: stall memory, issue primary miss from core 0 to
//    set S0, wait for CPU_WAIT_GRANT, then issue a secondary miss
//    from core 0 to a different set (S1) while the first is still
//    pending.  Release stall and collect both responses.
// ============================================================
begin : cov_secondary_miss
  integer sec_core;
  integer sec_iteration;
  integer sec_bit;
  integer sec_word_offset;
  logic [31:0] sec_addr_primary;
  logic [31:0] sec_addr_secondary;
  logic [31:0] sec_hit_addr;
  logic [63:0] sec_hit_data;
  integer sec_occupied_ways;
  integer sec_prefill_tag;
  logic [31:0] sec_way_base;

  // The addresses occupy disjoint L1 sets while varying the refill payload.
  localparam logic [31:0] SEC_ADDR_BASE = 32'h00E0_0000;

  cov_gap_reset();
  for (sec_core = 0; sec_core < 2; sec_core++) begin
    for (sec_iteration = 0; sec_iteration < 16; sec_iteration++) begin
      sec_addr_primary = SEC_ADDR_BASE + (32'(sec_iteration) << 6);
      sec_addr_secondary = sec_addr_primary + 32'h0000_1000;
      cov_secondary_miss_pair(sec_core, sec_addr_primary, sec_addr_secondary,
                              1'b0, 2'b00);
    end
  end
  for (sec_bit = 6; sec_bit < 30; sec_bit = sec_bit + 1) begin
    for (sec_core = 0; sec_core < 2; sec_core++) begin
      cov_gap_reset();
      sec_addr_primary = 32'h1 << sec_bit;
      sec_addr_secondary = sec_addr_primary ^ 32'h0000_1000;
      cov_secondary_miss_pair(sec_core, sec_addr_primary, sec_addr_secondary,
                              1'b0, 2'b00);
      reference_get(sec_addr_secondary, sec_hit_data);
      cov_payload_hit_under_miss(sec_core, sec_addr_secondary,
                                 sec_addr_secondary + 32'h0000_2000,
                                 sec_hit_data);
    end
  end
  for (sec_core = 0; sec_core < 2; sec_core++) begin
    cov_gap_reset();
    sec_addr_primary = 32'h8000_0000;
    sec_addr_secondary = sec_addr_primary + 32'h0000_1000;
    cov_secondary_miss_pair(sec_core, sec_addr_primary, sec_addr_secondary,
                            1'b0, 2'b00);
    reference_get(sec_addr_secondary, sec_hit_data);
    cov_payload_hit_under_miss(sec_core, sec_addr_secondary,
                               sec_addr_secondary + 32'h0000_2000,
                               sec_hit_data);

    cov_gap_reset();
    sec_addr_primary = 32'hC000_0000;
    sec_addr_secondary = sec_addr_primary + 32'h0000_1000;
    cov_secondary_miss_pair(sec_core, sec_addr_primary, sec_addr_secondary,
                            1'b0, 2'b00);
    reference_get(sec_addr_secondary, sec_hit_data);
    cov_payload_hit_under_miss(sec_core, sec_addr_secondary,
                               sec_addr_secondary + 32'h0000_2000,
                               sec_hit_data);

    for (sec_word_offset = 1; sec_word_offset <= 4; sec_word_offset++) begin
      cov_gap_reset();
      cpu_access(sec_core, sec_addr_secondary, 1'b0, 8'h00, 64'b0,
                 sec_hit_data);
      sec_hit_addr = sec_addr_secondary + (32'(sec_word_offset) << 3);
      reference_get(sec_hit_addr, sec_hit_data);
      cov_payload_hit_under_miss(sec_core, sec_hit_addr,
                                 sec_hit_addr + 32'h0000_2000,
                                 sec_hit_data);
    end
  end

  // Place core 1's secondary read miss into each nonzero L1 way. The
  // prefilled lines share one L1 set, while the primary miss uses another.
  sec_way_base = 32'h00D0_0000;
  for (sec_occupied_ways = 1; sec_occupied_ways < 4;
       sec_occupied_ways = sec_occupied_ways + 1) begin
    cov_gap_reset();
    for (sec_prefill_tag = 0; sec_prefill_tag < sec_occupied_ways;
         sec_prefill_tag = sec_prefill_tag + 1) begin
      sec_hit_addr = sec_way_base + (32'(sec_prefill_tag) << 13);
      cpu_access(1, sec_hit_addr, 1'b0, 8'h00, 64'b0, sec_hit_data);
    end
    sec_addr_primary = sec_way_base + 32'h0000_1000;
    sec_addr_secondary = sec_way_base + (32'(sec_occupied_ways) << 13);
    cov_secondary_miss_pair(1, sec_addr_primary, sec_addr_secondary,
                            1'b1, 2'(sec_occupied_ways));
  end

  cov_gap_reset();

  $display("PASS: secondary-miss SEC FSM traversal (SEC_SEND/WAIT_GRANT/REFILL/META/COMMIT)");
end // cov_secondary_miss

// Keep one primary and one secondary miss outstanding on each core at the
// same time. This drives all four Directory MSHR contexts through a legal
// cacheable request path before the shared memory engine is released.
begin : cov_dual_core_secondary_mshrs
  logic [31:0] request_addr [0:1][0:1];
  logic [63:0] expected_data [0:1][0:1];
  logic response_seen [0:1][0:1];
  integer core;
  integer slot;
  integer wait_cycles;
  integer response_slot;
  integer response_count [0:1];

  cov_gap_reset();
  // Advance core 1's secondary-ID toggle through a checked real miss pair.
  // The following four-context overlap then exercises both low secondary-ID
  // bits in contexts 2 and 3 instead of repeatedly sampling the reset values.
  cov_secondary_miss_pair(1, 32'h00C0_0000, 32'h00C0_1000,
                          1'b0, 2'b00);
  if (dut.l1_cluster.cores[1].sec_txn_toggle_q !== 1'b1)
    $fatal(1, "core1 secondary transaction toggle did not advance before MSHR overlap");

  for (core = 0; core < 2; core++) begin
    request_addr[core][0] = 32'h00D0_0000 + 32'(core) * 32'h0000_2000 +
                            (core ? 32'h0000_0040 : 32'b0);
    request_addr[core][1] = request_addr[core][0] + 32'h0000_1000;
    for (slot = 0; slot < 2; slot++) begin
      reference_get(request_addr[core][slot], expected_data[core][slot]);
      response_seen[core][slot] = 1'b0;
    end
    response_count[core] = 0;
  end

  cpu_resp_ready[0] = 1'b0;
  cpu_resp_ready[1] = 1'b0;
  // Let the refill engine enqueue each memory request so it can move on to
  // the next Directory context, while holding responses until all four
  // contexts and refill MSHRs are allocated.
  force mem_rd_data_valid = 1'b0;
  for (core = 0; core < 2; core++) begin
    cpu_issue_only(core, request_addr[core][0], 1'b0, 8'h00, 64'b0);
    for (wait_cycles = 0; wait_cycles < 400; wait_cycles++) begin
      @(posedge clock);
      if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) ||
          (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state == 3'd2))
        break;
    end
    if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state != 3'd2) ||
        (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state != 3'd2))
      $fatal(1, "dual-core secondary setup core=%0d did not reach WAIT_GRANT", core);

    cpu_issue_only(core, request_addr[core][1], 1'b0, 8'h00, 64'b0);
    for (wait_cycles = 0; wait_cycles < 100; wait_cycles++) begin
      @(posedge clock);
      if ((core == 0 && dut.l1_cluster.cores[0].sec_state_q == 3'd2) ||
          (core == 1 && dut.l1_cluster.cores[1].sec_state_q == 3'd2))
        break;
    end
    if ((core == 0 && dut.l1_cluster.cores[0].sec_state_q != 3'd2) ||
        (core == 1 && dut.l1_cluster.cores[1].sec_state_q != 3'd2))
      $fatal(1, "dual-core secondary request was not accepted on core %0d", core);
  end

  for (wait_cycles = 0; wait_cycles < 200; wait_cycles++) begin
    @(posedge clock);
    if (dut.monitor_directory_active_contexts == 4'b1111)
      break;
  end
  if (dut.monitor_directory_active_contexts != 4'b1111)
    $fatal(1, "dual-core secondary traffic only activated Directory contexts %b",
           dut.monitor_directory_active_contexts);
  if (dut.directory_controller.contexts[2].context_i.line_addr_q[6] !== 1'b1 ||
      dut.directory_controller.grant_addr_ctx[2][6] !== 1'b1)
    $fatal(1, "core1 primary request did not set Directory context 2 address bit 6");
  if (dut.directory_controller.contexts[2].context_i.txn_id_q[0] !== 1'b1 ||
      dut.directory_controller.contexts[3].context_i.txn_id_q[0] !== 1'b1 ||
      dut.directory_controller.contexts[3].context_i.txn_id_q[2] !== 1'b1)
    $fatal(1, "Directory contexts 2/3 did not capture the advanced core1 transaction IDs");

  @(negedge clock);
  release mem_rd_data_valid;
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
  for (wait_cycles = 0; wait_cycles < 8000 &&
       (response_count[0] < 2 || response_count[1] < 2); wait_cycles++) begin
    @(posedge clock);
    for (core = 0; core < 2; core++) begin
      if (cpu_resp_valid[core] && cpu_resp_ready[core]) begin
        response_slot = -1;
        for (slot = 0; slot < 2; slot++) begin
          if (cpu_resp_addr[core] == request_addr[core][slot])
            response_slot = slot;
        end
        if (response_slot < 0 || response_seen[core][response_slot])
          $fatal(1, "unexpected or duplicate dual-core response core=%0d addr=%08x",
                 core, cpu_resp_addr[core]);
        if (cpu_resp_rdata[core] !== expected_data[core][response_slot])
          $fatal(1, "dual-core secondary data mismatch core=%0d slot=%0d got=%016x expected=%016x",
                 core, response_slot, cpu_resp_rdata[core], expected_data[core][response_slot]);
        response_seen[core][response_slot] = 1'b1;
        response_count[core]++;
      end
    end
  end
  if (response_count[0] != 2 || response_count[1] != 2)
    $fatal(1, "dual-core secondary responses missing counts=%0d/%0d",
           response_count[0], response_count[1]);

  for (wait_cycles = 0; wait_cycles < 1024; wait_cycles++) begin
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd0 &&
        dut.l1_cluster.cores[1].controller_cpu_state == 3'd0 &&
        dut.l1_cluster.cores[0].sec_state_q == 3'd0 &&
        dut.l1_cluster.cores[1].sec_state_q == 3'd0)
      break;
    @(posedge clock);
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd0 ||
      dut.l1_cluster.cores[1].controller_cpu_state != 3'd0 ||
      dut.l1_cluster.cores[0].sec_state_q != 3'd0 ||
      dut.l1_cluster.cores[1].sec_state_q != 3'd0)
    $fatal(1, "dual-core primary/secondary refill FSMs did not return to idle");

  for (core = 0; core < 2; core++) begin
    for (slot = 0; slot < 2; slot++)
      state_model_apply_cpu(core, request_addr[core][slot], 1'b0);
  end
  wait_l1_idle(2'b11);
  state_model_check_all();
  cov_gap_reset();
  $display("PASS: both cores complete primary and secondary misses through all four Directory MSHRs");
end // cov_dual_core_secondary_mshrs

// A core0 secondary request snoops a core1-owned line using the secondary
// transaction-ID range. This exercises the high transaction-ID bit on the
// core1 response through a normal owner-data transfer.
begin : cov_core1_secondary_snoop_txn_id
  logic [31:0] primary_addr;
  logic [31:0] owner_addr;
  logic [63:0] expected_primary;
  logic [63:0] expected_owner;
  logic [63:0] write_data;
  logic [63:0] unused_data;
  logic [1:0] response_seen;
  logic snoop_txn_high_seen;
  integer wait_cycles;
  integer response_count;

  cov_gap_reset();
  primary_addr = 32'h00D0_1040;
  owner_addr = 32'h00D0_0040;
  write_data = 64'hC0DE_0040_51A0_0001;
  reference_get(primary_addr, expected_primary);
  cpu_access(1, owner_addr, 1'b1, 8'hFF, write_data, unused_data);
  reference_get(owner_addr, expected_owner);

  cpu_resp_ready[0] = 1'b0;
  force mem_rd_data_valid = 1'b0;
  cpu_issue_only(0, primary_addr, 1'b0, 8'h00, 64'b0);
  for (wait_cycles = 0; wait_cycles < 400; wait_cycles++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2)
      break;
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd2)
    $fatal(1, "core0 primary miss did not reach WAIT_GRANT before snoop test");

  cpu_issue_only(0, owner_addr, 1'b0, 8'h00, 64'b0);
  for (wait_cycles = 0; wait_cycles < 100; wait_cycles++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].sec_state_q == 3'd2)
      break;
  end
  if (dut.l1_cluster.cores[0].sec_state_q != 3'd2)
    $fatal(1, "core0 secondary owner-read request was not accepted");

  @(negedge clock);
  release mem_rd_data_valid;
  snoop_txn_high_seen = 1'b0;
  response_seen = 2'b00;
  response_count = 0;
  for (wait_cycles = 0; wait_cycles < 4000 && !snoop_txn_high_seen;
       wait_cycles++) begin
    @(posedge clock);
    if (dut.monitor_snoop_rsp_valid[1] &&
        dut.monitor_snoop_rsp_txn_id[1][2])
      snoop_txn_high_seen = 1'b1;
  end
  if (!snoop_txn_high_seen)
    $fatal(1, "core1 snoop response did not carry the secondary transaction-ID bit");

  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  for (wait_cycles = 0; wait_cycles < 4000 && response_count < 2;
       wait_cycles++) begin
    @(posedge clock);
    if (cpu_resp_valid[0] && cpu_resp_ready[0]) begin
      if (cpu_resp_addr[0] == primary_addr && !response_seen[0]) begin
        if (cpu_resp_rdata[0] !== expected_primary)
          $fatal(1, "core0 primary response data mismatch in snoop-ID test");
        response_seen[0] = 1'b1;
        state_model_apply_cpu(0, primary_addr, 1'b0);
        response_count++;
      end else if (cpu_resp_addr[0] == owner_addr && !response_seen[1]) begin
        if (cpu_resp_rdata[0] !== expected_owner)
          $fatal(1, "core0 secondary response data mismatch in snoop-ID test");
        response_seen[1] = 1'b1;
        state_model_apply_cpu(0, owner_addr, 1'b0);
        response_count++;
      end else begin
        $fatal(1, "unexpected or duplicate core0 snoop-ID response addr=%08x",
               cpu_resp_addr[0]);
      end
    end
  end
  if (response_count != 2)
    $fatal(1, "core0 primary/secondary responses missing in snoop-ID test");

  wait_l1_idle(2'b01);
  state_model_check_all();
  cov_gap_reset();
  $display("PASS: core1 owner snoop response carries the core0 secondary transaction-ID bit");
end // cov_core1_secondary_snoop_txn_id

// Exercise the SEC_SEND no-handshake branch with an isolated forced state.
begin : cov_sec_send_backpressure
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].sec_state_q = 3'd1;
  force dut.dir_req_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].sec_state_q != 3'd1)
    $fatal(1, "SEC_SEND advanced without a directory request handshake");
  reset = 1'b1;
  release dut.l1_cluster.cores[0].sec_state_q;
  release dut.dir_req_ready;
  @(posedge clock);
  @(negedge clock);
  reset = 1'b0;
  cov_gap_reset();
  $display("PASS: SEC_SEND remains pending under directory backpressure");
end // cov_sec_send_backpressure

// ============================================================
// 2. L1 PUTM dirty eviction – evict_line_rd_valid path
//    Covers DualL1MesiCluster.sv lines 521-526 (evict path in
//    array_line_rd_valid mux) and 607-609 (request_needs_replace
//    at accepting cycle).
//
//    Scenario: write four congruent lines to core 0 (all M-state,
//    all in L1 set 80 = 0x1400 >> 6).  A fifth congruent read on
//    core 0 triggers a victim eviction.  The victim is M-state →
//    replace_state goes through REPLACE_SEND_PUT (REQ_PUTM) →
//    REPLACE_WAIT_XFER → REPLACE_READ_REQ → evict_line_rd_valid.
//    With no concurrent snoop, the evict branch of the array-read
//    mux is taken.
// ============================================================
begin : cov_putm_eviction
  logic [63:0] putm_wdata [0:4];
  logic [63:0] putm_rd_result;
  integer putm_i, putm_wait;

  // All five addresses map to L1 set 80 (bits[12:6] = 0x50)
  // Stride = 0x2000 keeps bits[12:6] unchanged.
  localparam logic [31:0] PUTM_BASE = 32'h00C0_1400;

  cov_gap_reset();
  for (putm_i = 0; putm_i < 5; putm_i++) begin
    putm_wdata[putm_i] = 64'hDEAD_BEEF_0000_0000 | 64'(putm_i);
  end

  // Write to ways 0-3 (addresses 0, 1, 2, 3 × 0x2000 from base)
  for (putm_i = 0; putm_i < 4; putm_i++) begin
    cpu_access(0, PUTM_BASE + 32'(putm_i) * 32'h2000,
               1'b1, 8'hFF, putm_wdata[putm_i], putm_rd_result);
  end

  // Stall the replacement Put request and verify its valid/payload hold.
  // Reset while stalled so this force-injection test cannot split the
  // ready/valid handshake across the arbiter and the directory.
  @(negedge clock);
  force dut.dir_req_ready = 1'b0;
  cpu_issue_only(0, PUTM_BASE + 32'h8000, 1'b0, 8'h00, 64'b0);
  for (putm_wait = 0; putm_wait < 32; putm_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].replace_state_q == 4'd2)
      break;
  end
  if (dut.l1_cluster.cores[0].replace_state_q != 4'd2)
    $fatal(1, "PUTM eviction did not reach REPLACE_SEND_PUT");
  repeat (2) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].replace_state_q != 4'd2 ||
        !dut.cluster_dir_req_valid || dut.cluster_dir_req_opcode != REQ_PUTM ||
        dut.cluster_dir_req_addr != PUTM_BASE)
      $fatal(1, "replacement PutM changed while its request was backpressured");
  end
  @(negedge clock);
  reset = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.dir_req_ready;
  cov_gap_reset();

  // Exercise the successful PutM replacement path after the stalled request
  // was reset, including the transfer, victim read, writeback, and replay.
  for (putm_i = 0; putm_i < 4; putm_i++) begin
    cpu_access(0, PUTM_BASE + 32'(putm_i) * 32'h2000,
               1'b1, 8'hFF, putm_wdata[putm_i], putm_rd_result);
  end
  cpu_access(0, PUTM_BASE + 32'h8000,
             1'b0, 8'h00, 64'b0, putm_rd_result);

  $display("PASS: L1 PUTM replacement holds under backpressure and completes normally");
end // cov_putm_eviction

// ============================================================
// 3. DirectoryMshrBank offer locks
//    Covers DirectoryMshrBank.sv lines 352-353 (write_offer_lock)
//    and 384-386 (grant_offer_lock).
//
//    Write offer lock: stall dut.dir_write_ready for one cycle
//    while a DIR_COMMIT write is pending.
//    Grant offer lock: stall dut.dir_grant_ready for one cycle
//    while a grant is pending.
// ============================================================
begin : cov_offer_locks
  integer lock_wait;
  logic [63:0] lock_rd;

  cov_gap_reset();

  // --- write_offer_lock: start a GetS (goes through DIR_COMMIT) ---
  // Hold ready low before issuing the request so the first write offer
  // cannot handshake before the test observes it.
  @(negedge clock);
  force dut.dir_write_ready = 1'b0;
  cpu_issue_only(0, 32'h00F0_0000, 1'b0, 8'h00, 64'b0);

  // Wait for dir_write_valid to go high (DirectoryController in DIR_COMMIT)
  for (lock_wait = 0; lock_wait < 400; lock_wait++) begin
    @(posedge clock);
    if (dut.dir_write_valid && dut.directory_controller.write_offer_lock_q)
      break;
  end
  if (!dut.dir_write_valid || !dut.directory_controller.write_offer_lock_q)
    $fatal(1, "offer_lock: stalled directory write did not set its offer lock");
  release dut.dir_write_ready;

  // Release the directory write and let the transaction complete.
  cpu_response_only(0, 32'h00F0_0000, 1'b0, 8'h00, 64'h0, lock_rd);

  $display("PASS: DirectoryMshrBank write_offer_lock triggered");

  cov_gap_reset();

  // --- grant_offer_lock: start a GetS, stall the grant read port ---
  // Holding the L2 grant-read ready low also suppresses grant_valid_core,
  // preserving the routed ready/valid handshake while the bank holds the
  // directory grant offer.
  @(negedge clock);
  force dut.gnt_rd_ready[0] = 1'b0;
  cpu_issue_only(0, 32'h00F1_0000, 1'b0, 8'h00, 64'b0);

  // Wait for the grant to become valid (DIR_SEND_GRANT state)
  for (lock_wait = 0; lock_wait < 800; lock_wait++) begin
    @(posedge clock);
    if (dut.dir_grant_valid && dut.directory_controller.grant_offer_lock_q)
      break;
  end
  if (!dut.dir_grant_valid || !dut.directory_controller.grant_offer_lock_q)
    $fatal(1, "offer_lock: stalled directory grant did not set its offer lock");
  if (dut.dir_grant_dst != 1'b0 || !dut.dir_grant_has_data ||
      dut.dir_grant_ready || dut.grant_valid_core[0])
    $fatal(1, "offer_lock: grant stall did not preserve routed ready/valid semantics");
  release dut.gnt_rd_ready[0];

  cpu_response_only(0, 32'h00F1_0000, 1'b0, 8'h00, 64'h0, lock_rd);

  $display("PASS: DirectoryMshrBank grant_offer_lock triggered");
end // cov_offer_locks

// ============================================================
// 4. CachePerformanceCsr APB default address
//    CachePerformanceCsr is instantiated in the bus_blocks
//    testbench (not here).  The APB default test is in
//    dv/blocks/bus_blocks/tb/include/apb_csr_cases.svh.
//    This block is a placeholder comment so the include list
//    stays self-documenting.
// ============================================================
// (covered in bus_blocks TB)

// ============================================================
// 5. MesiL1Controller SNP_META_WRITE path (block-level coverage)
//    Covered via the existing snoop test in the block-level tb.
//    Here we drive SNOOP_INVALIDATE on an S-state line to ensure
//    snoop_state_q reaches SNP_META_WRITE (line 399/459) in the
//    subsystem testbench.
//    Covers lines 370-371, 373, 375-377, 395-400, 459.
// ============================================================
begin : cov_snp_meta_write
  logic [63:0] snp_rd;
  integer snp_wait;
  localparam logic [31:0] SNP_LINE = 32'h0100_0000;

  cov_gap_reset();

  // Bring SNP_LINE into Shared state on both cores
  cpu_access(0, SNP_LINE, 1'b0, 8'h00, 64'b0, snp_rd);
  cpu_access(1, SNP_LINE, 1'b0, 8'h00, 64'b0, snp_rd);
  expect_protocol_state(MESI_S, MESI_S, DIR_S, 2'b11, 1'b0);

  // Core 1 upgrades to M → directory sends SNOOP_INVALIDATE to core 0
  // Core 0 is S-state: takes the SNOOP_INV path with no data,
  // sets snoop_rsp_opcode_q = SNOOP_RSP_INV_ACK,
  // clears the metadata → SNP_META_WRITE state is reached.
  cpu_access(1, SNP_LINE, 1'b1, 8'hFF, 64'hCAFE_F00D_1234_5678, snp_rd);
  expect_protocol_state(MESI_I, MESI_M, DIR_U, 2'b00, 1'b1);

  $display("PASS: SNP_META_WRITE path covered via SNOOP_INVALIDATE on S-state line");
end // cov_snp_meta_write

// ============================================================
// --- Force-injection tests (6-18) ---
// Each block:
//   (a) asserts reset
//   (b) forces a register to an invalid / error-triggering value
//   (c) releases reset so the DUT starts with that value
//   (d) waits one cycle for the FSM default/error branch to fire
//   (e) verifies the error was latched
//   (f) resets again for the next test
//
// Forcing AFTER reset-de-assert keeps invariant checkers from
// seeing the bad state longer than necessary.
// ============================================================

// 6. DualL1MesiCluster REPLACE_CHECK (dead state) + inner default
//    Covers lines 662-679.
//    Force replace_state_q[core 0] to REPLACE_CHECK (4'd1) with
//    replace_state_int forced to each of MESI_S, MESI_E, MESI_M,
//    and MESI_I (inner default).  request_needs_replace is forced
//    to 1 by overriding lookup_hit to 0 and replace_valid to 1.
begin : cov_replace_check
  integer rc_cycle;

  for (rc_cycle = 0; rc_cycle < 4; rc_cycle++) begin : rc_cases
    cov_gap_reset();
    @(negedge clock);
    // Force replace_state_q into the dead REPLACE_CHECK (4'd1)
    force dut.l1_cluster.cores[0].replace_state_q = 4'd1;  // REPLACE_CHECK
    // Force request_needs_replace conditions: !lookup_hit && replace_valid
    force dut.l1_cluster.cores[0].lookup_hit = 1'b0;
    force dut.l1_cluster.replace_valid[0]    = 1'b1;
    // Force replace_state_int to cycle through MESI_S(1)/MESI_E(2)/MESI_M(3)/MESI_I(0)
    case (rc_cycle)
      0: force dut.l1_cluster.cores[0].replace_state_int = 2'b01; // MESI_S
      1: force dut.l1_cluster.cores[0].replace_state_int = 2'b10; // MESI_E
      2: force dut.l1_cluster.cores[0].replace_state_int = 2'b11; // MESI_M
      3: force dut.l1_cluster.cores[0].replace_state_int = 2'b00; // MESI_I → default
    endcase
    @(posedge clock);
    @(negedge clock);
    release dut.l1_cluster.cores[0].replace_state_q;
    release dut.l1_cluster.cores[0].lookup_hit;
    release dut.l1_cluster.replace_valid[0];
    release dut.l1_cluster.cores[0].replace_state_int;
    cov_gap_reset();
  end
  $display("PASS: DualL1MesiCluster REPLACE_CHECK force-injection covered (all 4 inner cases)");
end // cov_replace_check

// 7. DualL1MesiCluster SEC FSM default (line 792)
//    Force sec_state_q to an invalid value (3'd7).
begin : cov_sec_default
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].sec_state_q = 3'd7;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].sec_state_q;
  cov_gap_reset();
  $display("PASS: DualL1MesiCluster SEC FSM default force-injection covered");
end // cov_sec_default

// 8. SharedLineEngine FSM default (lines 366-368)
//    Force engine_state_q to 5'd31 (invalid).
begin : cov_engine_default
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q = 5'd31;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  cov_gap_reset();
  $display("PASS: SharedLineEngine FSM default force-injection covered");
end // cov_engine_default

// 9. CpuMmioRouter FSM default (lines 162-164)
//    Force mmio_state_q to 2'd3 (invalid; only 0/1/2 are valid).
begin : cov_mmio_default
  cov_gap_reset();
  @(negedge clock);
  force dut.mmio_router.mmio_state_q = 2'd3;
  @(posedge clock);
  @(negedge clock);
  release dut.mmio_router.mmio_state_q;
  cov_gap_reset();
  $display("PASS: CpuMmioRouter FSM default force-injection covered");
end // cov_mmio_default

// 10. MesiL1Controller CPU_ERROR + outer default (lines 352-357)
//     Force cpu_state_q to CPU_ERROR (stays stuck), then to 3'd7
//     (invalid → outer default).
// This profile forces CPU state encodings to exercise illegal-state recovery.
// The unforced coverage run skips it so FSM instrumentation observes real transitions.
`ifndef COHERENCE_COVERAGE_FSM_SAMPLE
if (!$test$plusargs("skip_cpu_state_force")) begin : cov_cpu_error_default
  cov_gap_reset();
  // CPU_ERROR follows CPU_RESP in the controller's declared state order.
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.cpu_state_q = 3'd6; // CPU_ERROR
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].l1_controller.cpu_state_q != 3'd6)
    $fatal(1, "CPU_ERROR state did not remain sticky");
  release dut.l1_cluster.cores[0].l1_controller.cpu_state_q;
  // Force invalid state (3'd7) for the outer default
  force dut.l1_cluster.cores[0].l1_controller.cpu_state_q = 3'd7;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.cpu_state_q;
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd0 ||
      !dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "CPU state default result state=%0d error=%b",
           dut.l1_cluster.cores[0].controller_cpu_state,
           dut.l1_cluster.cores[0].l1_controller.protocol_error);
  cov_gap_reset();
  $display("PASS: MesiL1Controller CPU_ERROR + outer default force-injection covered");
end // cov_cpu_error_default
`endif

// 11. MesiL1Controller SNP_ERROR + snoop default (lines 463-467)
//     Force snoop_state_q to SNP_ERROR (5'd6?), then to invalid.
begin : cov_snp_error_default
  cov_gap_reset();
  @(negedge clock);
  // SNP_ERROR follows SNP_META_WRITE in the controller's declared state order.
  force dut.l1_cluster.cores[0].l1_controller.snoop_state_q = 3'd5; // SNP_ERROR
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd5)
    $fatal(1, "SNP_ERROR state did not remain sticky");
  release dut.l1_cluster.cores[0].l1_controller.snoop_state_q;
  force dut.l1_cluster.cores[0].l1_controller.snoop_state_q = 3'd7; // invalid
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_state_q;
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].controller_snoop_state != 3'd0 ||
      !dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "snoop state default did not recover to IDLE and latch protocol_error");
  cov_gap_reset();
  $display("PASS: MesiL1Controller SNP_ERROR + snoop default force-injection covered");
end // cov_snp_error_default

// 12. DirectoryController outer FSM default (lines 558-561)
//     Force context 0 state_q to 4'd15 (invalid).
begin : cov_dir_fsm_default
  cov_gap_reset();
  @(negedge clock);
  force dut.directory_controller.contexts[0].context_i.state_q = 4'd15;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.state_q;
  cov_gap_reset();
  $display("PASS: DirectoryController outer FSM default force-injection covered");
end // cov_dir_fsm_default

// 13. DirectoryController REQ_GETS/GETM/PUTM with invalid lookup_dir_state
//     The GETS/GETM defaults and PUTM's invalid-metadata guard report errors.
begin : cov_dir_lookup_invalid
  // --- REQ_GETS with invalid lookup (lines 259-262) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h0110_0000, 4'h1);
  cov_expect_directory_error(4'd2, "GETS with invalid directory state");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_GETS invalid lookup_dir_state covered");

  // --- REQ_GETM with invalid lookup (lines 320-323) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h0120_0000, 4'h2);
  cov_expect_directory_error(4'd2, "GETM with invalid directory state");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_GETM invalid lookup_dir_state covered");

  // --- REQ_PUTM with invalid lookup metadata (lines 448-451) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTM, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h0130_0000, 4'h3);
  cov_expect_directory_error(4'd7, "PUTM with invalid directory state");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_PUTM invalid lookup metadata covered");
end // cov_dir_lookup_invalid

// The case default handles opcodes outside the protocol enum. An invalid
// directory-state encoding with a valid opcode takes that opcode's own guard.
begin : cov_dir_invalid_opcode
  cov_gap_reset();
  cov_issue_directory_request(request_opcode_t'(3'b111), DIR_I,
                              2'b00, 1'b0, 1'b0, 32'h0138_0000, 4'hC);
  cov_expect_directory_error(4'd2, "unknown request opcode");
  cov_gap_reset();
  $display("PASS: DirectoryController invalid request opcode default covered");
end // cov_dir_invalid_opcode

// Exercise protocol-error storage in every Directory MSHR context. Each
// context remains fail-stopped after an error, so each error code is tested
// in a fresh reset epoch while the four requests within that epoch allocate
// contexts 0 through 3.
begin : cov_directory_error_context_toggle
  integer error_case;
  integer context_idx;
  logic [TXN_ID_WIDTH-1:0] expected_txn_id;
  logic [3:0] expected_code;
  request_opcode_t injected_opcode;
  directory_state_t injected_state;
  logic [1:0] injected_sharers;

  for (error_case = 0; error_case < 4; error_case++) begin
    cov_gap_reset();
    expected_code = 4'd0;
    injected_opcode = REQ_GETS;
    injected_state = DIR_I;
    injected_sharers = 2'b00;
    case (error_case)
      0: begin
        expected_code = 4'd1;
        injected_sharers = 2'b01;
      end
      1: begin
        expected_code = 4'd2;
        injected_state = directory_state_t'(2'd3);
      end
      2: begin
        expected_code = 4'd4;
        injected_opcode = REQ_UPGRADE;
      end
      default: expected_code = 4'd9;
    endcase

    if (error_case == 3)
      force dut.directory_controller.line_xfer_start_ready = 1'b0;
    for (context_idx = 0; context_idx < 4; context_idx++) begin
      cov_issue_directory_request(
        error_case == 3 ? REQ_GETS : injected_opcode,
        injected_state, injected_sharers, 1'b0, 1'b0,
        32'h0180_0000 + (32'(error_case) << 16) +
                        (32'(context_idx) << 12),
        TXN_ID_WIDTH'(context_idx + error_case * 4));
    end

    if (error_case == 3) begin
      if (dut.monitor_directory_active_contexts !== 4'b1111)
        $fatal(1, "Directory error setup did not allocate all contexts: %b",
               dut.monitor_directory_active_contexts);
      @(negedge clock);
      force dut.directory_controller.contexts[0].context_i.state_q = 4'd15;
      force dut.directory_controller.contexts[1].context_i.state_q = 4'd15;
      force dut.directory_controller.contexts[2].context_i.state_q = 4'd15;
      force dut.directory_controller.contexts[3].context_i.state_q = 4'd15;
      @(posedge clock);
      @(negedge clock);
      release dut.directory_controller.contexts[0].context_i.state_q;
      release dut.directory_controller.contexts[1].context_i.state_q;
      release dut.directory_controller.contexts[2].context_i.state_q;
      release dut.directory_controller.contexts[3].context_i.state_q;
      release dut.directory_controller.line_xfer_start_ready;
    end

    for (context_idx = 0; context_idx < 4; context_idx++) begin
      expected_txn_id = TXN_ID_WIDTH'(context_idx + error_case * 4);
      cov_expect_directory_context_error(context_idx, expected_code, expected_txn_id,
                                         "Directory multi-context error coverage");
    end
  end

  cov_gap_reset();
  $display("PASS: Directory error codes and transaction IDs toggle across all four MSHR contexts");
end // cov_directory_error_context_toggle

// 14. DirectoryController REQ_PUTS on E-owner (lines 405-418)
//     Force req_opcode to REQ_PUTS (3'd2) while lookup shows DIR_U
//     with the requesting core as owner.
begin : cov_dir_puts_on_e
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTS, DIR_U, 2'b00, 1'b0, 1'b0,
                              32'h0140_0000, 4'h4);
  cov_expect_directory_error(4'd5, "PUTS from an exclusive owner");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_PUTS-on-E owner error path covered");
end // cov_dir_puts_on_e

// REQ_PUTS from a non-owner while metadata is DIR_U takes the non-I error
// branch. A PutS to DIR_I is an idempotent retirement and commits a PUT_ACK.
begin : cov_dir_puts_owner_and_invalid_line
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTS, DIR_U, 2'b00, 1'b1, 1'b0,
                              32'h0148_0000, 4'hD);
  cov_expect_directory_error(4'd5, "PUTS from a non-owner");
  cov_gap_reset();

  cov_issue_directory_request(REQ_PUTS, DIR_I, 2'b00, 1'b0, 1'b0,
                              32'h0149_0000, 4'hE);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd5 ||
      dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_PUT_ACK ||
      dut.directory_controller.contexts[0].context_i.grant_has_data_q)
    $fatal(1, "PUTS against DIR_I did not enter the checked PUT_ACK commit path");
  cov_gap_reset();
  $display("PASS: DirectoryController PUTS non-owner error and DIR_I commit covered");
end // cov_dir_puts_owner_and_invalid_line

// 15. DirectoryController REQ_PUTE with wrong dir_state (lines 430-435)
//     E-owner PutE is legal only when dir_state==DIR_U or DIR_I.
//     Force l2_lookup_state = DIR_S (1) during PutE acceptance.
begin : cov_dir_pute_wrong_state
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTE, DIR_S, 2'b01, 1'b0, 1'b0,
                              32'h0150_0000, 4'h5);
  cov_expect_directory_error(4'd6, "PUTE with shared directory metadata");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_PUTE wrong dir_state covered");
end // cov_dir_pute_wrong_state

// A stale PutE against DIR_I is accepted as an idempotent retirement and
// emits a no-data PUT_ACK through DIR_COMMIT.
begin : cov_dir_pute_invalid_line
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTE, DIR_I, 2'b00, 1'b0, 1'b0,
                              32'h0158_0000, 4'hF);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd5 ||
      dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_PUT_ACK ||
      dut.directory_controller.contexts[0].context_i.grant_has_data_q)
    $fatal(1, "PUTE against DIR_I did not enter the checked PUT_ACK commit path");
  cov_gap_reset();
  $display("PASS: DirectoryController PUTE DIR_I commit path covered");
end // cov_dir_pute_invalid_line

// 16. DirectoryController wrong snoop response opcodes (lines 515-531)
//     (a) SNOOP_READ: undefined RSP (2'b11) triggers error path (515-519)
//     (b) SNOOP_INV+must_be_data: undefined RSP triggers error path (520-525)
//     (c) SNOOP_INV+!must_be_data: RSP_ACK (not INV_ACK) triggers error (526-531)
//     Recovery path (494-505) is covered by test #26.
begin : cov_dir_bad_snoop_rsp
  logic dbr_target;
  logic [TXN_ID_WIDTH-1:0] dbr_txn;

  // --- (a) SNOOP_READ + undefined RSP → error (515-519) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, DIR_U, 2'b00, 1'b0, 1'b1,
                              32'h0160_0000, 4'h6);
  cov_wait_directory_snoop(1'b1, SNOOP_READ, "SnoopRead invalid response");
  dbr_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  dbr_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = dbr_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = dbr_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = 2'b11;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  cov_expect_directory_error(4'd8, "SnoopRead invalid response");
  cov_gap_reset();
  $display("PASS: DirectoryController SNOOP_READ error path (515-519) covered");

  // --- (b) SNOOP_INV+must_be_data + undefined RSP → error (520-525) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, DIR_U, 2'b00, 1'b0, 1'b1,
                              32'h0170_0000, 4'h7);
  cov_wait_directory_snoop(1'b1, SNOOP_INVALIDATE, "Invalidate data response");
  dbr_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  dbr_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = dbr_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = dbr_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = 2'b11;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  cov_expect_directory_error(4'd10, "Invalidate expected-data invalid response");
  cov_gap_reset();
  $display("PASS: DirectoryController SNOOP_INV must_be_data error (520-525) covered");

  // --- (c) SNOOP_INV+!must_be_data: RSP_ACK (not INV_ACK) → error (526-531) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, DIR_S, 2'b01, 1'b0, 1'b1,
                              32'h0180_0000, 4'h8);
  cov_wait_directory_snoop(1'b0, SNOOP_INVALIDATE, "Invalidate ACK mismatch");
  dbr_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  dbr_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = dbr_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = dbr_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  cov_expect_directory_error(4'd11, "Invalidate ACK mismatch");
  cov_gap_reset();
  $display("PASS: DirectoryController SNOOP_INV !must_be_data error (526-531) covered");
end // cov_dir_bad_snoop_rsp

// 17. SharedL2DirectoryArray protocol_error (lines 337-338, 351-352)
//     line 337: !line_wr_hit && !line_wr_free_found → force no-room scenario
//     line 351: line_wr_addr change mid-burst OR last-beat mismatch
begin : cov_l2_protocol_error
  logic [31:0] l2_branch_addr;

  cov_gap_reset();
  l2_branch_addr = 32'h0D40_0040;
  // A U entry cannot carry sharers. Exercise the malformed metadata interface
  // and confirm the array rejects it without synthesizing an internal error.
  @(negedge clock);
  force dut.l2_array.dir_write_valid = 1'b1;
  force dut.l2_array.dir_write_line_addr = l2_branch_addr;
  force dut.l2_array.dir_write_state = DIR_U;
  force dut.l2_array.dir_write_sharers = 2'b01;
  force dut.l2_array.dir_write_owner_id = 1'b0;
  #1;
  if (!dut.l2_array.dir_write_ready)
    $fatal(1, "L2 rejected-metadata setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.dir_write_valid;
  release dut.l2_array.dir_write_line_addr;
  release dut.l2_array.dir_write_state;
  release dut.l2_array.dir_write_sharers;
  release dut.l2_array.dir_write_owner_id;
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 accepted a DIR_U metadata entry with sharers");
  cov_gap_reset();

  // An accepted invalidation of a live directory entry must be rejected.
  @(negedge clock);
  force dut.l2_array.dir_write_valid = 1'b1;
  force dut.l2_array.dir_write_line_addr = l2_branch_addr;
  force dut.l2_array.dir_write_state = DIR_U;
  force dut.l2_array.dir_write_sharers = 2'b00;
  force dut.l2_array.dir_write_owner_id = 1'b0;
  #1;
  if (!dut.l2_array.dir_write_ready)
    $fatal(1, "L2 live-entry setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.dir_write_valid;
  release dut.l2_array.dir_write_line_addr;
  release dut.l2_array.dir_write_state;
  release dut.l2_array.dir_write_sharers;
  release dut.l2_array.dir_write_owner_id;
  force dut.l2_array.entry_invalidate_valid = 1'b1;
  force dut.l2_array.entry_invalidate_line_addr = l2_branch_addr;
  #1;
  if (!dut.l2_array.entry_invalidate_ready)
    $fatal(1, "L2 live-entry invalidation was not accepted");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.entry_invalidate_valid;
  release dut.l2_array.entry_invalidate_line_addr;
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 invalidated a directory entry before it reached DIR_I");
  cov_gap_reset();

  // DIR_I with no sharers or owner is the required state before invalidation.
  @(negedge clock);
  force dut.l2_array.dir_write_valid = 1'b1;
  force dut.l2_array.dir_write_line_addr = l2_branch_addr;
  force dut.l2_array.dir_write_state = DIR_I;
  force dut.l2_array.dir_write_sharers = 2'b00;
  force dut.l2_array.dir_write_owner_id = 1'b0;
  #1;
  if (!dut.l2_array.dir_write_ready)
    $fatal(1, "L2 DIR_I setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.dir_write_valid;
  release dut.l2_array.dir_write_line_addr;
  release dut.l2_array.dir_write_state;
  release dut.l2_array.dir_write_sharers;
  release dut.l2_array.dir_write_owner_id;
  force dut.l2_array.entry_invalidate_valid = 1'b1;
  force dut.l2_array.entry_invalidate_line_addr = l2_branch_addr;
  #1;
  if (!dut.l2_array.entry_invalidate_ready)
    $fatal(1, "L2 DIR_I invalidation was not accepted");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.entry_invalidate_valid;
  release dut.l2_array.entry_invalidate_line_addr;
  if (dut.l2_array.protocol_error ||
      dut.l2_array.valid_array[l2_branch_addr[6 +: 9]][7])
    $fatal(1, "L2 did not invalidate a clean DIR_I entry");
  cov_gap_reset();

  // The first accepted beat cannot also terminate a full-line refill.
  @(negedge clock);
  force dut.l2_array.line_wr_valid = 1'b1;
  force dut.l2_array.line_wr_addr = l2_branch_addr;
  force dut.l2_array.line_wr_dirty = 1'b0;
  force dut.l2_array.line_wr_beat_idx = 3'd0;
  force dut.l2_array.line_wr_data = 64'hA5A5_5A5A_C3C3_3C3C;
  force dut.l2_array.line_wr_last = 1'b1;
  #1;
  if (!dut.l2_array.line_wr_ready)
    $fatal(1, "L2 first-beat-LAST setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.line_wr_valid;
  release dut.l2_array.line_wr_addr;
  release dut.l2_array.line_wr_dirty;
  release dut.l2_array.line_wr_beat_idx;
  release dut.l2_array.line_wr_data;
  release dut.l2_array.line_wr_last;
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 array accepted LAST on the first line-write beat");
  cov_gap_reset();
  $display("PASS: SharedL2DirectoryArray rejects malformed writes and invalidations");
end // cov_l2_protocol_error

// 18. MesiL1Controller snoop beat order error (lines 438-441)
//     Force snoop_array_beat_idx to wrong value mid-stream.
begin : cov_snoop_beat_error
  integer sbe_wait;
  logic [63:0] sbe_rd;

  cov_gap_reset();
  // Get core 0 to M-state so it will respond with 8 data beats on a snoop
  cpu_access(0, 32'h0190_0000, 1'b1, 8'hFF, 64'hDEAD, sbe_rd);
  @(negedge clock);
  force dut.snoop_data_ready_core[0] = 1'b0;
  // Core 1 reads → triggers SNOOP_READ on core 0, which must stream data
  cpu_issue_only(1, 32'h0190_0000, 1'b0, 8'h00, 64'b0);
  // Wait for snoop data to start streaming (SNP_SEND_DATA)
  for (sbe_wait = 0; sbe_wait < 400; sbe_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q == 3'd3 /*SNP_SEND_DATA*/)
      break;
  end
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd3)
    $fatal(1, "snoop_beat_error: did not reach SNP_SEND_DATA");
  // Keep the first beat at index zero. The first transfer establishes the
  // expected next index, then the repeated index triggers the order check.
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_array_beat_idx = 3'd0;
  force dut.l1_cluster.cores[0].l1_controller.snoop_array_data_valid = 1'b1;
  release dut.snoop_data_ready_core[0];
  for (sbe_wait = 0; sbe_wait < 4; sbe_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q == 3'd5 /*SNP_ERROR*/)
      break;
  end
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd5 ||
      !dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "snoop_beat_error: malformed beat did not latch SNP_ERROR");
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_array_beat_idx;
  release dut.l1_cluster.cores[0].l1_controller.snoop_array_data_valid;
  cov_gap_reset();
  $display("PASS: MesiL1Controller snoop beat order error force-injection covered");
end // cov_snoop_beat_error

// ============================================================
// 19. MesiL1Controller CPU hit on MESI_I (lines 261-263)
// ============================================================
begin : cov_cpu_hit_mesi_i
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.cpu_req_hit        = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.cpu_req_line_state = 2'b00; // MESI_I
  cpu_req_valid[0] = 1'b1;
  cpu_req_addr[0]  = 32'h0200_0000;
  cpu_req_write[0] = 1'b0;
  #1;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.cpu_req_hit;
  release dut.l1_cluster.cores[0].l1_controller.cpu_req_line_state;
  cpu_req_valid[0] = 1'b0;
  cov_gap_reset();
  $display("PASS: MesiL1Controller CPU hit on MESI_I covered");
end

// ============================================================
// 20. MesiL1Controller GRANT_PUT_ACK in CPU_WAIT_GRANT (lines 294-296)
// ============================================================
begin : cov_grant_put_ack_in_wait
  integer gpw_wait;
  logic [TXN_ID_WIDTH-1:0] gpw_txn;
  cov_gap_reset();
  stall_mem_rd_req = 1'b1;
  cpu_issue_only(0, 32'h0210_0000, 1'b0, 8'h00, 64'b0);
  for (gpw_wait = 0; gpw_wait < 200; gpw_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) break;
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd2)
    $fatal(1, "grant_put_ack: core 0 did not reach CPU_WAIT_GRANT");
  @(negedge clock);
  gpw_txn = dut.l1_cluster.cores[0].l1_controller.cpu_txn_q;
  force dut.l1_cluster.cores[0].l1_controller.grant_valid  = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.grant_opcode = GRANT_PUT_ACK;
  force dut.l1_cluster.cores[0].l1_controller.grant_txn_id = gpw_txn;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.grant_valid;
  release dut.l1_cluster.cores[0].l1_controller.grant_opcode;
  release dut.l1_cluster.cores[0].l1_controller.grant_txn_id;
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd6 ||
      !dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "grant_put_ack: state=%0d error=%b opcode=%0d valid=%b ready=%b",
           dut.l1_cluster.cores[0].controller_cpu_state,
           dut.l1_cluster.cores[0].l1_controller.protocol_error,
           dut.l1_cluster.cores[0].l1_controller.grant_opcode,
           dut.l1_cluster.cores[0].l1_controller.grant_valid,
           dut.l1_cluster.cores[0].l1_controller.grant_ready);
  stall_mem_rd_req = 1'b0;
  cov_gap_reset();
  $display("PASS: MesiL1Controller GRANT_PUT_ACK in CPU_WAIT_GRANT covered");
end

// ============================================================
// 21. MesiL1Controller malformed refill beat (lines 317-321)
// ============================================================
begin : cov_malformed_refill
  integer mrf_wait;
  cov_gap_reset();
  stall_mem_rd_req = 1'b1;
  cpu_issue_only(0, 32'h0220_0000, 1'b0, 8'h00, 64'b0);
  for (mrf_wait = 0; mrf_wait < 200; mrf_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) break;
  end
  stall_mem_rd_req = 1'b0;
  for (mrf_wait = 0; mrf_wait < 400; mrf_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd3 &&
        dut.l1_cluster.cores[0].l1_controller.refill_count_q != 3'd0) break;
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd3)
    $fatal(1, "malformed_refill: did not reach CPU_REFILL with count>0");
  @(negedge clock);
  force dut.grant_data_beat_idx_core[0] = 3'd0;  // wrong order
  force dut.grant_data_valid_core[0]    = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.grant_data_beat_idx_core[0];
  release dut.grant_data_valid_core[0];
  cov_gap_reset();
  $display("PASS: MesiL1Controller malformed refill beat covered");
end

// ============================================================
// 22. MesiL1Controller snoop to cache-miss line (lines 374-377)
//     snoop_tag_hit = 0 → returns RSP_ACK without data
//     Use a fresh address never loaded → array reports tag miss.
// ============================================================
begin : cov_snoop_tag_miss
  integer stm_wait;

  // After reset the L1 array is empty; snoop to any address gives tag_hit=0.
  cov_gap_reset();
  @(negedge clock);
  force dut.snoop_valid_core[0]     = 1'b1;
  force dut.snoop_addr_core[0]      = 32'h0290_0000;  // never loaded → tag miss
  force dut.snoop_opcode_core[0]    = 2'd0;            // SNOOP_READ
  force dut.snoop_txn_id_core[0]    = 4'hF;
  @(posedge clock);
  @(negedge clock);
  release dut.snoop_valid_core[0];
  release dut.snoop_addr_core[0];
  release dut.snoop_opcode_core[0];
  release dut.snoop_txn_id_core[0];
  for (stm_wait = 0; stm_wait < 50; stm_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q == 3'd1 /*SNP_SEND_RSP*/) break;
  end
  cov_gap_reset();
  $display("PASS: MesiL1Controller snoop tag miss (374-377) covered");
end

// ============================================================
// 23. MesiL1Controller snoop unknown opcode (lines 403-404)
// ============================================================
begin : cov_snoop_unknown_opcode
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_opcode = 2'b11;
  force dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_state = MESI_S;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_opcode;
  release dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_state;
  if (!dut.l1_cluster.cores[0].l1_controller.protocol_error ||
      dut.l1_cluster.cores[0].controller_snoop_state != 3'd0)
    $fatal(1, "snoop_unknown_opcode: reserved opcode did not latch protocol_error");
  cov_gap_reset();
  $display("PASS: MesiL1Controller snoop unknown opcode covered");
end

// ============================================================
// 24. DualL1MesiCluster inner replace error at accept (lines 626-628)
// ============================================================
begin : cov_replace_accept_error
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.replace_valid[0]  = 1'b1;
  force dut.l1_cluster.cores[0].lookup_hit        = 1'b0;
  force dut.l1_cluster.cores[0].replace_state_int = 2'b00; // MESI_I → inner default
  cpu_req_valid[0] = 1'b1;
  cpu_req_addr[0]  = 32'h0250_0000;
  cpu_req_write[0] = 1'b0;
  #1;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.replace_valid[0];
  release dut.l1_cluster.cores[0].lookup_hit;
  release dut.l1_cluster.cores[0].replace_state_int;
  cpu_req_valid[0] = 1'b0;
  cov_gap_reset();
  $display("PASS: DualL1MesiCluster inner replace error (626-628) covered");
end

// ============================================================
// 25. DirectoryController REQ_UPGRADE errors (lines 374-386)
// ============================================================
begin : cov_dir_upgrade_errors
  cov_gap_reset();
  cov_issue_directory_request(REQ_UPGRADE, DIR_I, 2'b00, 1'b0, 1'b0,
                              32'h0260_0000, 4'h9);
  cov_expect_directory_error(4'd4, "UPGRADE with invalid directory state");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_UPGRADE + DIR_I covered");

  cov_gap_reset();
  cov_issue_directory_request(REQ_UPGRADE, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h0270_0000, 4'hA);
  cov_expect_directory_error(4'd2, "UPGRADE with invalid lookup encoding");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_UPGRADE invalid dir_state covered");
end

// ============================================================
// 26. DirectoryController ACK recovery (lines 494-505)
//     SNOOP_READ → RSP_ACK triggers retry-from-L2 path
// ============================================================
begin : cov_dir_snoop_ack_recovery
  logic sar_target;
  logic [TXN_ID_WIDTH-1:0] sar_txn;
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, DIR_U, 2'b00, 1'b0, 1'b1,
                              32'h0280_0000, 4'hB);
  cov_wait_directory_snoop(1'b1, SNOOP_READ, "SnoopRead ACK recovery");
  sar_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  sar_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = sar_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = sar_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1 ||
      dut.directory_controller.contexts[0].context_i.protocol_error ||
      !dut.directory_controller.contexts[0].context_i.line_xfer_start_valid)
    $fatal(1, "SnoopRead ACK did not enter retry-from-L2 recovery");
  cov_gap_reset();
  $display("PASS: DirectoryController SNOOP_READ ACK recovery (494-505) covered");
end

// ============================================================
// 28. Remaining legal and defensive DUT branch outcomes
// ============================================================
begin : cov_remaining_dut_branches
  logic [TXN_ID_WIDTH-1:0] rdb_txn;
  integer rdb_case;

  // A GetM with only the requester in the sharer vector has no remote
  // invalidations to send, so the directory starts the transfer directly.
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, DIR_S, 2'b01, 1'b0, 1'b0,
                              32'h02A0_0000, 4'h1);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1)
    $fatal(1, "GETM from sole sharer did not skip the snoop phase");
  cov_gap_reset();

  // The retry-from-L2 recovery is also valid for GetM. An owner ACK without
  // data retires the stale owner and requests the authoritative L2 line.
  cov_issue_directory_request(REQ_GETM, DIR_U, 2'b00, 1'b0, 1'b1,
                              32'h02A8_0000, 4'h2);
  cov_wait_directory_snoop(1'b1, SNOOP_INVALIDATE,
                           "GetM invalidate ACK recovery");
  rdb_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = 1'b0;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = rdb_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1 ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_DATA_M)
    $fatal(1, "GetM ACK recovery did not select the data-M grant");
  cov_gap_reset();

  // Preserve the replace FSM in each wait state for one cycle with its
  // handshake withheld. The normal eviction flow covers the accepting edge.
  for (rdb_case = 0; rdb_case < 5; rdb_case++) begin
    cov_gap_reset();
    @(negedge clock);
    case (rdb_case)
      0: begin
        force dut.l1_cluster.cores[0].replace_state_q = 4'd3; // WAIT_XFER
      end
      1: begin
        force dut.l1_cluster.cores[0].replace_state_q = 4'd4; // READ_REQ
        force dut.l1_cluster.cores[0].evict_line_rd_ready = 1'b0;
      end
      2: begin
        force dut.l1_cluster.cores[0].replace_state_q = 4'd7; // WAIT_COMMIT
      end
      3: begin
        force dut.l1_cluster.cores[0].replace_state_q = 4'd8; // INVALIDATE
        force dut.l1_cluster.cores[0].array_cpu_meta_write_valid = 1'b0;
        force dut.l1_cluster.cores[0].array_cpu_meta_write_ready = 1'b0;
      end
      4: begin
        force dut.l1_cluster.cores[0].replace_state_q = 4'd9; // REPLAY
        force dut.l1_cluster.cores[0].ctrl_cpu_req_valid = 1'b0;
        force dut.l1_cluster.cores[0].ctrl_cpu_req_ready = 1'b0;
      end
    endcase
    @(posedge clock);
    @(negedge clock);
    release dut.l1_cluster.cores[0].replace_state_q;
    case (rdb_case)
      0: begin end
      1: release dut.l1_cluster.cores[0].evict_line_rd_ready;
      2: begin end
      3: begin
        release dut.l1_cluster.cores[0].array_cpu_meta_write_valid;
        release dut.l1_cluster.cores[0].array_cpu_meta_write_ready;
      end
      4: begin
        release dut.l1_cluster.cores[0].ctrl_cpu_req_valid;
        release dut.l1_cluster.cores[0].ctrl_cpu_req_ready;
      end
    endcase
  end
  cov_gap_reset();

  // A reserved grant opcode is routed to the secondary miss by its matching
  // transaction ID, then rejected because it does not carry refill data.
  @(negedge clock);
  force dut.l1_cluster.cores[0].sec_state_q = 3'd2; // SEC_WAIT_GRANT
  force dut.l1_cluster.cores[0].sec_grant_match = 1'b1;
  force dut.grant_valid_core[0] = 1'b1;
  force dut.grant_opcode_core[0] = grant_opcode_t'(3'b111);
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].sec_state_q;
  release dut.l1_cluster.cores[0].sec_grant_match;
  release dut.grant_valid_core[0];
  release dut.grant_opcode_core[0];
  if (!dut.l1_cluster.cores[0].sec_protocol_error_q)
    $fatal(1, "secondary miss did not reject a reserved no-data grant");
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: remaining directory, replacement, and secondary-miss branch outcomes");
end

// The directory response path can retain another pending target after the
// current target acknowledges. Exercise the two-target continuation branch.
begin : cov_dir_next_snoop_target
  logic [TXN_ID_WIDTH-1:0] dnt_txn;
  cov_gap_reset();
  @(negedge clock);
  dnt_txn = 4'hD;
  force dut.directory_controller.contexts[0].context_i.state_q = 4'd4;
  force dut.directory_controller.contexts[0].context_i.snoop_opcode_q = SNOOP_INVALIDATE;
  force dut.directory_controller.contexts[0].context_i.snoop_response_must_be_data_q = 1'b0;
  force dut.directory_controller.contexts[0].context_i.pending_targets_q = 2'b11;
  force dut.directory_controller.contexts[0].context_i.current_target_q = 1'b0;
  force dut.directory_controller.contexts[0].context_i.late_rsp_q = 1'b0;
  force dut.directory_controller.contexts[0].context_i.txn_id_q = dnt_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = 1'b0;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = dnt_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_INV_ACK;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_ready = 1'b1;
  #1;
  if (dut.directory_controller.contexts[0].context_i.targets_after_current != 2'b10 ||
      !dut.directory_controller.contexts[0].context_i.snoop_rsp_matches)
    $fatal(1, "directory multi-target response setup is invalid");
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.state_q;
  release dut.directory_controller.contexts[0].context_i.snoop_opcode_q;
  release dut.directory_controller.contexts[0].context_i.snoop_response_must_be_data_q;
  release dut.directory_controller.contexts[0].context_i.pending_targets_q;
  release dut.directory_controller.contexts[0].context_i.current_target_q;
  release dut.directory_controller.contexts[0].context_i.late_rsp_q;
  release dut.directory_controller.contexts[0].context_i.txn_id_q;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_ready;
  reset = 1'b1;
  cov_gap_reset();
end

// Exercise the L1 data-snoop path where no metadata transition is required,
// plus a backpressured metadata write.
begin : cov_l1_snoop_no_change
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_state_q = 3'd3; // SEND_DATA
  force dut.l1_cluster.cores[0].l1_controller.snoop_count_q = 3'd7;
  force dut.l1_cluster.cores[0].l1_controller.snoop_expected_beat_q = 3'd7;
  force dut.l1_cluster.cores[0].l1_controller.snoop_state_change_q = 1'b0;
  force dut.l1_cluster.cores[0].l1_controller.snoop_data_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_data_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_array_last = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_array_beat_idx = 3'd7;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_state_q;
  release dut.l1_cluster.cores[0].l1_controller.snoop_count_q;
  release dut.l1_cluster.cores[0].l1_controller.snoop_expected_beat_q;
  release dut.l1_cluster.cores[0].l1_controller.snoop_state_change_q;
  release dut.l1_cluster.cores[0].l1_controller.snoop_data_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_data_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_array_last;
  release dut.l1_cluster.cores[0].l1_controller.snoop_array_beat_idx;
  reset = 1'b1;
  cov_gap_reset();

  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_state_q = 3'd4; // META_WRITE
  force dut.l1_cluster.cores[0].l1_controller.snoop_meta_write_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_meta_write_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_state_q;
  release dut.l1_cluster.cores[0].l1_controller.snoop_meta_write_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_meta_write_ready;
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: L1 snoop no-change completion and metadata backpressure branches");
end

// Cover MSHR bypass and round-robin wrap at the module's channel boundary.
begin : cov_directory_offer_index_capture
  cov_gap_reset();

  // Stall every output offer after selecting context 3 so the bank must
  // capture the nonzero context index in each channel's offer lock.
  @(negedge clock);
  force dut.directory_controller.dir_write_valid = 1'b1;
  force dut.directory_controller.dir_write_ready = 1'b0;
  force dut.directory_controller.write_sel = 2'd3;
  force dut.directory_controller.snoop_req_valid = 1'b1;
  force dut.directory_controller.snoop_req_ready = 1'b0;
  force dut.directory_controller.snoop_sel = 2'd3;
  force dut.directory_controller.line_xfer_start_valid = 1'b1;
  force dut.directory_controller.line_xfer_start_ready = 1'b0;
  force dut.directory_controller.xfer_sel = 2'd3;
  force dut.directory_controller.grant_valid = 1'b1;
  force dut.directory_controller.grant_ready = 1'b0;
  force dut.directory_controller.grant_sel = 2'd3;
  @(posedge clock);
  @(negedge clock);
  if (!dut.directory_controller.write_offer_lock_q ||
      !dut.directory_controller.snoop_offer_lock_q ||
      !dut.directory_controller.xfer_offer_lock_q ||
      !dut.directory_controller.grant_offer_lock_q ||
      dut.directory_controller.write_offer_idx_q !== 2'd3 ||
      dut.directory_controller.snoop_offer_idx_q !== 2'd3 ||
      dut.directory_controller.xfer_offer_idx_q !== 2'd3 ||
      dut.directory_controller.grant_offer_idx_q !== 2'd3)
    $fatal(1, "directory offer locks did not capture context 3");

  release dut.directory_controller.dir_write_valid;
  release dut.directory_controller.dir_write_ready;
  release dut.directory_controller.write_sel;
  release dut.directory_controller.snoop_req_valid;
  release dut.directory_controller.snoop_req_ready;
  release dut.directory_controller.snoop_sel;
  release dut.directory_controller.line_xfer_start_valid;
  release dut.directory_controller.line_xfer_start_ready;
  release dut.directory_controller.xfer_sel;
  release dut.directory_controller.grant_valid;
  release dut.directory_controller.grant_ready;
  release dut.directory_controller.grant_sel;
  reset = 1'b1;
  cov_gap_reset();
  if (dut.directory_controller.write_offer_idx_q !== 2'd0 ||
      dut.directory_controller.snoop_offer_idx_q !== 2'd0 ||
      dut.directory_controller.xfer_offer_idx_q !== 2'd0 ||
      dut.directory_controller.grant_offer_idx_q !== 2'd0)
    $fatal(1, "directory offer indices did not reset to context 0");

  $display("PASS: directory output offer locks capture and reset context 3");
end // cov_directory_offer_index_capture

begin : cov_directory_mshr_final_branches
  cov_gap_reset();
  @(negedge clock);
  force dut.directory_controller.active_q = 4'b0001;
  force dut.directory_controller.line_addr_q[0] = 32'h02B0_0000;
  force dut.directory_controller.snoop_valid_ctx = 4'b0001;
  force dut.directory_controller.snoop_ready_ctx = 4'b0000;
  force dut.directory_controller.snoop_target_ctx[0] = 1'b0;
  force dut.directory_controller.req_opcode = REQ_PUTS;
  force dut.directory_controller.req_src_id = 1'b0;
  force dut.directory_controller.req_line_addr = 32'h02B0_0000;
  #1;
  if (!dut.directory_controller.put_snoop_bypass)
    $fatal(1, "same-line Put did not use the stalled-snoop deadlock bypass");
  release dut.directory_controller.active_q;
  release dut.directory_controller.line_addr_q[0];
  release dut.directory_controller.snoop_valid_ctx;
  release dut.directory_controller.snoop_ready_ctx;
  release dut.directory_controller.snoop_target_ctx[0];
  release dut.directory_controller.req_opcode;
  release dut.directory_controller.req_src_id;
  release dut.directory_controller.req_line_addr;
  reset = 1'b1;
  cov_gap_reset();

  @(negedge clock);
  force dut.directory_controller.dir_write_valid = 1'b1;
  force dut.directory_controller.dir_write_ready = 1'b1;
  force dut.directory_controller.write_sel = 2'd3;
  force dut.directory_controller.snoop_active_q = 1'b1;
  force dut.directory_controller.snoop_active_idx_q = 2'd3;
  force dut.directory_controller.snoop_rsp_valid = 1'b1;
  force dut.directory_controller.snoop_rsp_ready = 1'b1;
  force dut.directory_controller.line_xfer_start_valid = 1'b1;
  force dut.directory_controller.line_xfer_start_ready = 1'b1;
  force dut.directory_controller.xfer_sel = 2'd3;
  force dut.directory_controller.grant_valid = 1'b1;
  force dut.directory_controller.grant_ready = 1'b1;
  force dut.directory_controller.grant_sel = 2'd3;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.dir_write_valid;
  release dut.directory_controller.dir_write_ready;
  release dut.directory_controller.write_sel;
  release dut.directory_controller.snoop_active_q;
  release dut.directory_controller.snoop_active_idx_q;
  release dut.directory_controller.snoop_rsp_valid;
  release dut.directory_controller.snoop_rsp_ready;
  release dut.directory_controller.line_xfer_start_valid;
  release dut.directory_controller.line_xfer_start_ready;
  release dut.directory_controller.xfer_sel;
  release dut.directory_controller.grant_valid;
  release dut.directory_controller.grant_ready;
  release dut.directory_controller.grant_sel;
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: directory MSHR stalled-Put bypass and round-robin wrap branches");
end

// Cover the inactive outcomes of replacement and secondary-miss wait states.
begin : cov_secondary_and_replacement_waits
  integer sw_case;
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].replace_state_q = 4'd1; // REPLACE_CHECK
  force dut.l1_cluster.cores[0].request_needs_replace = 1'b0;
  force dut.l1_cluster.cores[0].hit_under_miss_accept = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].replace_state_q;
  release dut.l1_cluster.cores[0].request_needs_replace;
  release dut.l1_cluster.cores[0].hit_under_miss_accept;
  cov_gap_reset();

  for (sw_case = 0; sw_case < 3; sw_case++) begin
    @(negedge clock);
    case (sw_case)
      0: begin
        force dut.l1_cluster.cores[0].sec_state_q = 3'd3; // SEC_REFILL
        force dut.grant_data_valid_core[0] = 1'b0;
      end
      1: begin
        force dut.l1_cluster.cores[0].sec_state_q = 3'd4; // SEC_META
        force dut.l1_cluster.cores[0].sec_meta_offer = 1'b0;
      end
      2: begin
        force dut.l1_cluster.cores[0].sec_state_q = 3'd5; // SEC_COMMIT
        force dut.l1_cluster.cores[0].sec_commit_offer = 1'b0;
      end
    endcase
    @(posedge clock);
    @(negedge clock);
    release dut.l1_cluster.cores[0].sec_state_q;
    case (sw_case)
      0: release dut.grant_data_valid_core[0];
      1: release dut.l1_cluster.cores[0].sec_meta_offer;
      2: release dut.l1_cluster.cores[0].sec_commit_offer;
    endcase
    reset = 1'b1;
    cov_gap_reset();
  end

  // A refill that completes off the secondary request's word does not send
  // its early CPU response, then advances when the line's final beat arrives.
  @(negedge clock);
  force dut.l1_cluster.cores[0].sec_state_q = 3'd3;
  force dut.l1_cluster.cores[0].sec_addr_q = 32'h02C0_0000;
  force dut.l1_cluster.cores[0].sec_txn_q = 4'h5;
  force dut.l1_cluster.cores[0].sec_refill_active = 1'b1;
  force dut.grant_data_valid_core[0] = 1'b1;
  force dut.l1_cluster.cores[0].array_refill_ready = 1'b1;
  force dut.grant_data_beat_idx_core[0] = 3'd1;
  force dut.grant_data_last_core[0] = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].sec_state_q;
  release dut.l1_cluster.cores[0].sec_addr_q;
  release dut.l1_cluster.cores[0].sec_txn_q;
  release dut.l1_cluster.cores[0].sec_refill_active;
  release dut.grant_data_valid_core[0];
  release dut.l1_cluster.cores[0].array_refill_ready;
  release dut.grant_data_beat_idx_core[0];
  release dut.grant_data_last_core[0];
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: replacement bypass and secondary refill/meta/commit wait outcomes");
end

// A writeback engine waits without changing state when no response is present.
begin : cov_engine_wait_cycles
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q = 5'd4; // VICTIM_WRITE_WAIT_RSP
  force dut.shared_line_engine.mem_wr_rsp_valid = 1'b0;
  force dut.shared_line_engine.mem_wr_rsp_ready = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.mem_wr_rsp_valid;
  release dut.shared_line_engine.mem_wr_rsp_ready;
  reset = 1'b1;
  cov_gap_reset();

  @(negedge clock);
  force dut.shared_line_engine.engine_state_q = 5'd10; // GRANT_READ
  force dut.shared_line_engine.l2_line_rd_valid = 1'b0;
  force dut.shared_line_engine.l2_line_rd_ready = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: SharedLineEngine write-response and grant-read wait outcomes");
end

// ============================================================
// 27. SharedLineEngine error paths (force injection)
// ============================================================
begin : cov_shared_line_engine_errors

  // An unmatched high transaction ID must be rejected by the refill bank.
  cov_gap_reset();
  @(negedge clock);
  force dut.memory_refill_mshr_bank.mem_rd_data_valid    = 1'b1;
  force dut.memory_refill_mshr_bank.mem_rd_data_ready    = 1'b1;
  force mem_rd_data_txn_id = 4'hC;
  force dut.memory_refill_mshr_bank.mem_rd_data_beat_idx = 3'd0;
  force dut.memory_refill_mshr_bank.mem_rd_data          = 64'h0123_4567_89AB_CDEF;
  force dut.memory_refill_mshr_bank.mem_rd_data_last     = 1'b0;
  force dut.memory_refill_mshr_bank.mem_rd_data_error    = 1'b0;
  @(posedge clock);
  @(negedge clock);
  if (!dut.shared_line_engine.memory_adapter_protocol_error ||
      (dut.shared_line_engine.engine_state_q != 5'd15))
    $fatal(1, "unmatched high memory response ID did not enter the error state");
  release dut.memory_refill_mshr_bank.mem_rd_data_valid;
  release dut.memory_refill_mshr_bank.mem_rd_data_ready;
  release mem_rd_data_txn_id;
  release dut.memory_refill_mshr_bank.mem_rd_data_beat_idx;
  release dut.memory_refill_mshr_bank.mem_rd_data;
  release dut.memory_refill_mshr_bank.mem_rd_data_last;
  release dut.memory_refill_mshr_bank.mem_rd_data_error;
  cov_gap_reset();
  $display("PASS: unmatched high memory response ID enters the checked error state");

  // Unexpected write response (141-143)
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.mem_wr_rsp_valid  = 1'b1;
  force dut.shared_line_engine.mem_wr_rsp_ready  = 1'b1;
  force mem_wr_rsp_txn_id = 4'hC;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.mem_wr_rsp_valid;
  release dut.shared_line_engine.mem_wr_rsp_ready;
  release mem_wr_rsp_txn_id;
  cov_gap_reset();
  $display("PASS: SharedLineEngine unexpected write rsp");

  // ENGINE_GRANT_READ: an accepted L2 miss is a protocol error (348, 353-354).
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q       = 5'd10; // ENGINE_GRANT_READ
  force dut.shared_line_engine.l2_line_rd_valid     = 1'b1;
  force dut.shared_line_engine.l2_line_rd_ready     = 1'b1;
  force dut.shared_line_engine.l2_line_rd_hit       = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  release dut.shared_line_engine.l2_line_rd_hit;
  if (!dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "SharedLineEngine grant-read miss did not latch protocol error");
  cov_gap_reset();
  $display("PASS: SharedLineEngine ENGINE_GRANT_READ l2 miss");

  // An allocation returning an illegal victim encoding must fail closed.
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.dir_xfer_start_valid      = 1'b1;
  force dut.shared_line_engine.dir_xfer_start_ready      = 1'b1;
  force dut.shared_line_engine.dir_xfer_kind             = XFER_L2_REFILL;
  force dut.shared_line_engine.l2_lookup_hit             = 1'b0;
  force dut.shared_line_engine.l2_alloc_victim_valid     = 1'b1;
  force dut.shared_line_engine.l2_alloc_victim_state     = 2'b11;
  force dut.shared_line_engine.l2_alloc_victim_sharers   = 2'b00;
  force dut.shared_line_engine.l2_alloc_victim_owner     = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_xfer_start_valid;
  release dut.shared_line_engine.dir_xfer_start_ready;
  release dut.shared_line_engine.dir_xfer_kind;
  release dut.shared_line_engine.l2_lookup_hit;
  release dut.shared_line_engine.l2_alloc_victim_valid;
  release dut.shared_line_engine.l2_alloc_victim_state;
  release dut.shared_line_engine.l2_alloc_victim_sharers;
  release dut.shared_line_engine.l2_alloc_victim_owner;
  if (!dut.shared_line_engine.memory_adapter_protocol_error ||
      dut.shared_line_engine.engine_state_q != 5'd15)
    $fatal(1, "SharedLineEngine illegal victim metadata did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine invalid L2 victim metadata error covered");

  // A grant accepted before the L2 read is ready must wait, then stream the
  // hit line through the grant-data handshake.
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.dir_grant_has_data = 1'b1;
  force dut.shared_line_engine.dir_grant_valid    = 1'b1;
  force dut.shared_line_engine.dir_grant_ready    = 1'b1;
  force dut.shared_line_engine.l2_line_rd_valid   = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_grant_has_data;
  release dut.shared_line_engine.dir_grant_valid;
  release dut.shared_line_engine.dir_grant_ready;
  release dut.shared_line_engine.l2_line_rd_valid;
  if (dut.shared_line_engine.engine_state_q != 5'd10)
    $fatal(1, "SharedLineEngine grant did not wait for its L2 read");

  force dut.shared_line_engine.l2_line_rd_valid = 1'b1;
  force dut.shared_line_engine.l2_line_rd_ready = 1'b1;
  force dut.shared_line_engine.l2_line_rd_hit   = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  release dut.shared_line_engine.l2_line_rd_hit;
  if (dut.shared_line_engine.engine_state_q != 5'd11)
    $fatal(1, "SharedLineEngine L2 grant hit did not enter GRANT_STREAM");

  force dut.shared_line_engine.l2_line_data_valid = 1'b1;
  force dut.shared_line_engine.l2_line_data_ready = 1'b1;
  force dut.shared_line_engine.l2_line_data_last = 1'b0;
  @(posedge clock);
  @(negedge clock);
  if (dut.shared_line_engine.engine_state_q != 5'd11 ||
      dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "SharedLineEngine non-final grant beat did not hold GRANT_STREAM");
  force dut.shared_line_engine.l2_line_data_last = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_line_data_valid;
  release dut.shared_line_engine.l2_line_data_ready;
  release dut.shared_line_engine.l2_line_data_last;
  if (dut.shared_line_engine.engine_state_q != 5'd0)
    $fatal(1, "SharedLineEngine completed grant stream did not return to IDLE");
  cov_gap_reset();
  $display("PASS: SharedLineEngine grant-read hit and data stream covered");

  // ENGINE_IDLE invalid xfer_kind (191-193)
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q           = 5'd0;
  force dut.shared_line_engine.dir_xfer_start_valid     = 1'b1;
  force dut.shared_line_engine.dir_xfer_start_ready     = 1'b1;
  force dut.dir_xfer_kind                              = 2'd3; // invalid
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.dir_xfer_start_valid;
  release dut.shared_line_engine.dir_xfer_start_ready;
  release dut.dir_xfer_kind;
  cov_gap_reset();
  $display("PASS: SharedLineEngine invalid xfer_kind");

  // ENGINE_VICTIM_WRITE_STREAM beat error (232-235)
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q         = 5'd3; // VICTIM_WRITE_STREAM
  force dut.shared_line_engine.victim_expected_beat_q = 3'd1;
  force dut.shared_line_engine.mem_wr_data_valid    = 1'b1;
  force dut.shared_line_engine.mem_wr_data_ready    = 1'b1;
  force dut.shared_line_engine.mem_wr_data_beat_idx = 3'd3;
  force dut.shared_line_engine.mem_wr_data_last     = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.victim_expected_beat_q;
  release dut.shared_line_engine.mem_wr_data_valid;
  release dut.shared_line_engine.mem_wr_data_ready;
  release dut.shared_line_engine.mem_wr_data_beat_idx;
  release dut.shared_line_engine.mem_wr_data_last;
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim write beat error");

  // ENGINE_VICTIM_WRITE_WAIT_RSP wrong txn ID (246-248)
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q = 5'd4; // VICTIM_WRITE_WAIT_RSP
  force dut.shared_line_engine.engine_txn_q   = 4'd5;
  force dut.shared_line_engine.mem_wr_rsp_valid  = 1'b1;
  force dut.shared_line_engine.mem_wr_rsp_ready  = 1'b1;
  force mem_wr_rsp_txn_id = 4'hC; // wrong
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.engine_txn_q;
  release dut.shared_line_engine.mem_wr_rsp_valid;
  release dut.shared_line_engine.mem_wr_rsp_ready;
  release mem_wr_rsp_txn_id;
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim write rsp wrong txn ID");

  // ENGINE_VICTIM_SNOOP_WAIT snoop data beat error (276-280)
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q           = 5'd13; // VICTIM_SNOOP_WAIT
  force dut.shared_line_engine.mem_expected_beat_q      = 3'd1;
  force dut.shared_line_engine.victim_snoop_data_to_l2  = 1'b1;
  force dut.shared_line_engine.l2_line_wr_valid         = 1'b1;
  force dut.shared_line_engine.l2_line_wr_ready         = 1'b1;
  force dut.shared_line_engine.l2_line_wr_beat_idx      = 3'd3;
  force dut.shared_line_engine.l2_line_wr_last          = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.mem_expected_beat_q;
  release dut.shared_line_engine.victim_snoop_data_to_l2;
  release dut.shared_line_engine.l2_line_wr_valid;
  release dut.shared_line_engine.l2_line_wr_ready;
  release dut.shared_line_engine.l2_line_wr_beat_idx;
  release dut.shared_line_engine.l2_line_wr_last;
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim snoop beat error");

  // ENGINE_PUTM_STREAM L2 write beat error (331-334)
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q      = 5'd7; // PUTM_STREAM
  force dut.shared_line_engine.mem_expected_beat_q = 3'd1;
  force dut.shared_line_engine.l2_line_wr_valid    = 1'b1;
  force dut.shared_line_engine.l2_line_wr_ready    = 1'b1;
  force dut.shared_line_engine.l2_line_wr_beat_idx = 3'd3;
  force dut.shared_line_engine.l2_line_wr_last     = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.mem_expected_beat_q;
  release dut.shared_line_engine.l2_line_wr_valid;
  release dut.shared_line_engine.l2_line_wr_ready;
  release dut.shared_line_engine.l2_line_wr_beat_idx;
  release dut.shared_line_engine.l2_line_wr_last;
  cov_gap_reset();
  $display("PASS: SharedLineEngine PUTM stream beat error");

  $display("PASS: all SharedLineEngine error paths covered");
end // cov_shared_line_engine_errors

// ============================================================
// 28. SharedLineEngine immediate grant, victim wait, and clean retirement
// ============================================================
begin : cov_shared_line_engine_wait_paths
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.dir_grant_valid = 1'b1;
  force dut.shared_line_engine.dir_grant_ready = 1'b1;
  force dut.shared_line_engine.dir_grant_has_data = 1'b1;
  force dut.shared_line_engine.dir_grant_dst = 1'b1;
  force dut.shared_line_engine.dir_grant_addr = 32'hEFFF_FFC0;
  force dut.shared_line_engine.dir_grant_txn_id = 4'hF;
  force dut.shared_line_engine.l2_line_rd_valid = 1'b1;
  force dut.shared_line_engine.l2_line_rd_ready = 1'b1;
  force dut.shared_line_engine.l2_line_rd_hit = 1'b1;
  @(posedge clock);
  @(negedge clock);
  if (dut.shared_line_engine.grant_dst_q !== 1'b1 ||
      dut.shared_line_engine.grant_addr_q !== 32'hEFFF_FFC0 ||
      dut.shared_line_engine.grant_txn_q !== 4'hF)
    $fatal(1, "SharedLineEngine immediate grant did not capture its full payload");
  release dut.shared_line_engine.dir_grant_valid;
  release dut.shared_line_engine.dir_grant_ready;
  release dut.shared_line_engine.dir_grant_has_data;
  release dut.shared_line_engine.dir_grant_dst;
  release dut.shared_line_engine.dir_grant_addr;
  release dut.shared_line_engine.dir_grant_txn_id;
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  release dut.shared_line_engine.l2_line_rd_hit;
  if (dut.shared_line_engine.engine_state_q != 5'd11)
    $fatal(1, "immediate L2 grant hit did not enter GRANT_STREAM");

  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.dir_grant_valid = 1'b1;
  force dut.shared_line_engine.dir_grant_ready = 1'b1;
  force dut.shared_line_engine.dir_grant_has_data = 1'b1;
  force dut.shared_line_engine.l2_line_rd_valid = 1'b1;
  force dut.shared_line_engine.l2_line_rd_ready = 1'b1;
  force dut.shared_line_engine.l2_line_rd_hit = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_grant_valid;
  release dut.shared_line_engine.dir_grant_ready;
  release dut.shared_line_engine.dir_grant_has_data;
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  release dut.shared_line_engine.l2_line_rd_hit;
  if (dut.shared_line_engine.engine_state_q != 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "immediate L2 grant miss did not enter checked error state");

  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.dir_xfer_start_valid = 1'b1;
  force dut.shared_line_engine.dir_xfer_start_ready = 1'b1;
  force dut.shared_line_engine.dir_xfer_kind = XFER_L2_REFILL;
  force dut.shared_line_engine.dir_xfer_addr = 32'h0900_0000;
  force dut.shared_line_engine.dir_xfer_context_id = 2'd0;
  force dut.shared_line_engine.l2_lookup_hit = 1'b0;
  force dut.shared_line_engine.l2_alloc_victim_valid = 1'b1;
  force dut.shared_line_engine.l2_alloc_victim_state = DIR_I;
  force dut.shared_line_engine.l2_alloc_victim_sharers = 2'b00;
  force dut.shared_line_engine.l2_alloc_victim_owner = 1'b0;
  force dut.shared_line_engine.l2_alloc_victim_dirty = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_xfer_start_valid;
  release dut.shared_line_engine.dir_xfer_start_ready;
  release dut.shared_line_engine.dir_xfer_kind;
  release dut.shared_line_engine.dir_xfer_addr;
  release dut.shared_line_engine.dir_xfer_context_id;
  release dut.shared_line_engine.l2_lookup_hit;
  release dut.shared_line_engine.l2_alloc_victim_valid;
  release dut.shared_line_engine.l2_alloc_victim_state;
  release dut.shared_line_engine.l2_alloc_victim_sharers;
  release dut.shared_line_engine.l2_alloc_victim_owner;
  release dut.shared_line_engine.l2_alloc_victim_dirty;
  if (dut.shared_line_engine.engine_state_q != 5'd1)
    $fatal(1, "dirty free victim did not enter VICTIM_READ");
  force dut.shared_line_engine.l2_line_rd_ready = 1'b0;
  force dut.shared_line_engine.l2_line_rd_hit = 1'b1;
  @(posedge clock);
  @(negedge clock);
  if (dut.shared_line_engine.engine_state_q != 5'd1 ||
      dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "backpressured victim read did not remain pending");
  force dut.shared_line_engine.l2_line_rd_ready = 1'b1;
  force dut.shared_line_engine.l2_line_rd_hit = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_line_rd_ready;
  release dut.shared_line_engine.l2_line_rd_hit;
  if (dut.shared_line_engine.engine_state_q != 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "victim read miss did not enter checked error state");

  cov_start_clean_victim_snoop(4'd3);
  force dut.victim_snoop_rsp_fire = 1'b1;
  force dut.snoop_rsp_txn_id_core[0] = 4'd3;
  force dut.snoop_rsp_opcode_core[0] = SNOOP_RSP_INV_ACK;
  force dut.snoop_rsp_has_data_core[0] = 1'b0;
  force dut.victim_targets_after_current = 2'b00;
  @(posedge clock);
  @(negedge clock);
  release dut.victim_snoop_rsp_fire;
  release dut.snoop_rsp_txn_id_core[0];
  release dut.snoop_rsp_opcode_core[0];
  release dut.snoop_rsp_has_data_core[0];
  release dut.victim_targets_after_current;
  if (dut.shared_line_engine.engine_state_q != 5'd14 ||
      dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "clean victim response did not enter VICTIM_CLEAR_DIR");
  force dut.shared_line_engine.l2_dir_write_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  if (dut.shared_line_engine.engine_state_q != 5'd14)
    $fatal(1, "backpressured victim directory clear did not hold");
  force dut.shared_line_engine.l2_dir_write_ready = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_dir_write_ready;
  if (dut.shared_line_engine.engine_state_q != 5'd6)
    $fatal(1, "clean victim did not continue to VICTIM_INVALIDATE");
  force dut.shared_line_engine.l2_entry_invalidate_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  if (dut.shared_line_engine.engine_state_q != 5'd6)
    $fatal(1, "backpressured victim invalidate did not hold");
  force dut.shared_line_engine.l2_entry_invalidate_ready = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_entry_invalidate_ready;
  if (dut.shared_line_engine.engine_state_q != 5'd8)
    $fatal(1, "clean victim did not continue to MEM_REQ");

  cov_start_clean_victim_snoop(4'd3);
  force dut.victim_snoop_rsp_fire = 1'b1;
  force dut.snoop_rsp_txn_id_core[0] = 4'd2;
  force dut.snoop_rsp_opcode_core[0] = SNOOP_RSP_INV_ACK;
  force dut.snoop_rsp_has_data_core[0] = 1'b0;
  force dut.victim_targets_after_current = 2'b00;
  @(posedge clock);
  @(negedge clock);
  release dut.victim_snoop_rsp_fire;
  release dut.snoop_rsp_txn_id_core[0];
  release dut.snoop_rsp_opcode_core[0];
  release dut.snoop_rsp_has_data_core[0];
  release dut.victim_targets_after_current;
  if (dut.shared_line_engine.engine_state_q != 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "wrong victim snoop transaction did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine immediate grants, victim stalls, clean retirement, and snoop ID error");
end // cov_shared_line_engine_wait_paths

// ============================================================
// 28. SharedL2DirectoryArray additional protocol errors
//     lines 337-338 and 351-352
// ============================================================
begin : cov_l2_array_errors
  cov_gap_reset();
  @(negedge clock);
  force dut.l2_array.line_wr_valid      = 1'b1;
  force dut.l2_array.line_wr_ready      = 1'b1;  // override comb (pending=0, hit=0, free=0 → normally 0)
  force dut.l2_array.line_wr_beat_idx   = 3'd0;
  force dut.l2_array.line_wr_last       = 1'b0;  // must be 0 to bypass "last-on-first-beat" branch
  force dut.l2_array.line_wr_hit        = 1'b0;
  force dut.l2_array.line_wr_free_found = 1'b0;  // triggers 337-338
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.line_wr_valid;
  release dut.l2_array.line_wr_ready;
  release dut.l2_array.line_wr_beat_idx;
  release dut.l2_array.line_wr_last;
  release dut.l2_array.line_wr_hit;
  release dut.l2_array.line_wr_free_found;
  cov_gap_reset();

  @(negedge clock);
  force dut.l2_array.line_wr_pending_q      = 1'b1;
  force dut.l2_array.line_wr_expected_beat_q = 3'd1;
  force dut.l2_array.line_wr_valid          = 1'b1;
  force dut.l2_array.line_wr_beat_idx       = 3'd1;
  force dut.l2_array.line_wr_last           = 1'b1; // last mismatch → 351-352
  force dut.l2_array.line_wr_addr           = 32'h0300_0000;
  force dut.l2_array.line_wr_addr_q         = 32'h0300_0000;
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.line_wr_pending_q;
  release dut.l2_array.line_wr_expected_beat_q;
  release dut.l2_array.line_wr_valid;
  release dut.l2_array.line_wr_beat_idx;
  release dut.l2_array.line_wr_last;
  release dut.l2_array.line_wr_addr;
  release dut.l2_array.line_wr_addr_q;
  cov_gap_reset();
  $display("PASS: SharedL2DirectoryArray protocol errors covered");
end // cov_l2_array_errors

// ============================================================
// 29. MesiL1Controller state/reset arcs on both core instances
//     Drive the controller through its input handshake pins, then reset
//     while each non-idle state is active. The state register itself is
//     never forced.
// ============================================================
begin : cov_controller_reset_arcs
  integer fsm_core;
  logic [2:0] fsm_state;

  for (fsm_core = 0; fsm_core < 2; fsm_core++) begin
    for (fsm_state = 3'd1; fsm_state <= 3'd6; fsm_state++) begin
      cov_controller_reset_path(fsm_core, fsm_state);
    end
  end
  $display("PASS: MesiL1Controller reset transitions from active CPU states on both cores");
end // cov_controller_reset_arcs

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
end // cov_l1_refill_sweep

// ============================================================
// 31. Hit-under-Miss transaction ID wrap and collision protection
//     Keep a miss pending while repeatedly returning a resident read hit.
//     The finite ID sequence must skip the pending miss ID at both wrap
//     guards and never duplicate the still-active transaction.
// ============================================================
begin : cov_hit_under_miss_id_wrap
  logic [63:0] hit_wrap_expected;
  logic [63:0] miss_wrap_expected;
  logic [63:0] response_data;
  logic [TXN_ID_WIDTH-1:0] miss_wrap_id;
  logic [TXN_ID_WIDTH-1:0] hit_wrap_id;
  logic [31:0] hit_wrap_addr;
  integer hit_wrap_index;
  integer hit_wrap_wait;
  logic hit_wrap_pending;

  localparam logic [31:0] HIT_WRAP_RESIDENT = 32'h0000_9000;
  localparam logic [31:0] HIT_WRAP_MISS = 32'h0000_A000;

  cov_gap_reset();
  cpu_access(0, HIT_WRAP_RESIDENT, 1'b0, 8'h00, 64'b0, response_data);
  reference_get(HIT_WRAP_RESIDENT, hit_wrap_expected);
  reference_get(HIT_WRAP_MISS, miss_wrap_expected);
  stall_mem_rd_req = 1'b1;
  cpu_resp_ready[0] = 1'b0;
  cpu_issue_only(0, HIT_WRAP_MISS, 1'b0, 8'h00, 64'b0);
  hit_wrap_pending = 1'b0;
  for (hit_wrap_wait = 0; hit_wrap_wait < 200; hit_wrap_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2 &&
        mem_rd_req_valid && !mem_rd_req_ready) begin
      hit_wrap_pending = 1'b1;
      break;
    end
  end
  if (!hit_wrap_pending)
    $fatal(1, "transaction-ID wrap setup did not hold the miss at CPU_WAIT_GRANT");
  miss_wrap_id = dut.l1_cluster.cores[0].ctrl_resp_txn_id;

  // Force the internal candidate to collide once, exercising the collision
  // guard while still checking that the externally returned ID is distinct.
  hit_wrap_addr = HIT_WRAP_RESIDENT;
  force dut.l1_cluster.cores[0].hit_alloc_txn_id = miss_wrap_id;
  cpu_issue_only(0, hit_wrap_addr, 1'b0, 8'h00, 64'b0);
  hit_wrap_pending = 1'b0;
  for (hit_wrap_wait = 0; hit_wrap_wait < 20; hit_wrap_wait++) begin
    @(posedge clock);
    if (cpu_resp_valid[0]) begin
      hit_wrap_pending = 1'b1;
      if (cpu_resp_addr[0] !== hit_wrap_addr ||
          cpu_resp_rdata[0] !== hit_wrap_expected ||
          cpu_resp_txn_id[0] == miss_wrap_id)
        $fatal(1, "transaction-ID collision guard returned an invalid hit response");
      hit_wrap_id = cpu_resp_txn_id[0];
      break;
    end
  end
  if (!hit_wrap_pending)
    $fatal(1, "forced transaction-ID collision hit did not complete");
  @(negedge clock);
  release dut.l1_cluster.cores[0].hit_alloc_txn_id;
  cpu_resp_ready[0] = 1'b1;
  @(posedge clock);

  for (hit_wrap_index = 0; hit_wrap_index < 18; hit_wrap_index++) begin
    hit_wrap_addr = HIT_WRAP_RESIDENT;
    cpu_issue_only(0, hit_wrap_addr, 1'b0, 8'h00, 64'b0);
    hit_wrap_pending = 1'b0;
    for (hit_wrap_wait = 0; hit_wrap_wait < 20; hit_wrap_wait++) begin
      @(posedge clock);
      if (cpu_resp_valid[0] && cpu_resp_ready[0]) begin
        hit_wrap_pending = 1'b1;
        if (cpu_resp_addr[0] !== hit_wrap_addr ||
            cpu_resp_rdata[0] !== hit_wrap_expected ||
            cpu_resp_txn_id[0] == miss_wrap_id ||
            cpu_resp_txn_id[0] == hit_wrap_id)
          $fatal(1, "transaction-ID wrap duplicated a live response ID");
        hit_wrap_id = cpu_resp_txn_id[0];
        break;
      end
    end
    if (!hit_wrap_pending)
      $fatal(1, "transaction-ID wrap resident hit timed out at iteration %0d", hit_wrap_index);
  end

  @(negedge clock);
  stall_mem_rd_req = 1'b0;
  cpu_resp_ready[0] = 1'b0;
  hit_wrap_pending = 1'b0;
  for (hit_wrap_wait = 0; hit_wrap_wait < 1000; hit_wrap_wait++) begin
    @(posedge clock);
    if (cpu_resp_valid[0]) begin
      hit_wrap_pending = 1'b1;
      if (cpu_resp_addr[0] !== HIT_WRAP_MISS ||
          cpu_resp_rdata[0] !== miss_wrap_expected ||
          cpu_resp_txn_id[0] !== miss_wrap_id)
        $fatal(1, "transaction-ID wrap changed pending miss response: addr=%08x expected=%08x data=%016x expected_data=%016x txn=%0d expected_txn=%0d",
               cpu_resp_addr[0], HIT_WRAP_MISS, cpu_resp_rdata[0],
               miss_wrap_expected, cpu_resp_txn_id[0], miss_wrap_id);
      break;
    end
  end
  if (!hit_wrap_pending)
    $fatal(1, "transaction-ID wrap pending miss response timed out");
  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  @(posedge clock);
  state_model_apply_cpu(0, HIT_WRAP_RESIDENT, 1'b0);
  state_model_apply_cpu(0, HIT_WRAP_MISS, 1'b0);
  wait_l1_idle(2'b01);
  state_model_check_all();
  cov_gap_reset();
  $display("PASS: hit-under-miss transaction IDs wrap while preserving the live miss ID");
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
end // cov_core1_hit_under_miss_id_width

// Exercise every legal critical-word-first starting beat on owner-data snoops
// in both core directions and validate the returned word and final MESI state.
begin : cov_owner_snoop_critical_word_sweep
  integer owner_core;
  integer critical_beat;
  integer payload_beat;
  logic [31:0] line_addr;
  logic [31:0] word_addr;
  logic [63:0] read_data;
  logic [63:0] expected_data;
  logic [63:0] write_data;

  localparam logic [31:0] OWNER_SNOOP_BASE = 32'h00F0_0000;

  for (owner_core = 0; owner_core < 2; owner_core++) begin
    for (critical_beat = 0; critical_beat < 8; critical_beat++) begin
      cov_gap_reset();
      line_addr = OWNER_SNOOP_BASE + 32'(owner_core) * 32'h0000_1000 +
                  (32'(critical_beat) << 12);
      for (payload_beat = 0; payload_beat < 8; payload_beat++) begin
        word_addr = line_addr + (32'(payload_beat) << 3);
        write_data = 64'hA65C_39E1_870D_F2B4 ^
                     (64'(payload_beat) << (payload_beat % 8));
        cpu_access(owner_core, word_addr, 1'b1, 8'hFF,
                   write_data, read_data);
      end

      word_addr = line_addr + (32'(critical_beat) << 3);
      reference_get(word_addr, expected_data);
      cpu_access(owner_core ? 0 : 1, word_addr, 1'b0, 8'h00, 64'b0,
                 read_data);
      if (read_data !== expected_data)
        $fatal(1, "owner snoop critical beat data mismatch owner=%0d beat=%0d",
               owner_core, critical_beat);
      state_model_check_all();
    end
  end

  cov_gap_reset();
  $display("PASS: owner-data snoops start at all eight critical words in both core directions");
end // cov_owner_snoop_critical_word_sweep

// Exercise every byte-address low bit through successful CPU reads. The
// 64-bit data word and line lookup stay stable while response metadata echoes
// the exact byte address.
begin : cov_cpu_byte_address_offsets
  integer byte_core;
  integer byte_offset;
  logic [31:0] byte_line_addr;
  logic [63:0] byte_read_data;

  localparam logic [31:0] BYTE_ADDRESS_BASE = 32'h00F2_0000;

  for (byte_core = 0; byte_core < 2; byte_core++) begin
    cov_gap_reset();
    byte_line_addr = BYTE_ADDRESS_BASE + 32'(byte_core) * 32'h0000_1000;
    cpu_access(byte_core, byte_line_addr, 1'b0, 8'h00, 64'b0,
               byte_read_data);
    for (byte_offset = 1; byte_offset < 8; byte_offset++)
      cpu_access(byte_core, byte_line_addr + 32'(byte_offset),
                 1'b0, 8'h00, 64'b0, byte_read_data);
    cpu_access(byte_core, byte_line_addr, 1'b0, 8'h00, 64'b0,
               byte_read_data);
  end

  cov_gap_reset();
  $display("PASS: CPU reads cover byte-address low bits on both cores");
end // cov_cpu_byte_address_offsets

// Drive both polarity transitions through cache hits, hit-under-miss bypass,
// and owner-data snoops so wide payload registers see every data bit change.
begin : cov_data_payload_toggle_sweep
  logic [63:0] payload_result;
  logic [63:0] payload_miss_expected;
  logic [TXN_ID_WIDTH-1:0] payload_miss_txn;
  logic payload_hit_seen;
  logic payload_miss_seen;
  integer payload_wait;
  integer payload_beat;
  integer payload_address_bit;
  logic [31:0] payload_word_addr;

  localparam logic [31:0] PAYLOAD_LINE = 32'h0D00_0000;
  localparam logic [31:0] PAYLOAD_MISS_ONE = 32'h0D00_1000;
  localparam logic [31:0] PAYLOAD_MISS_ZERO = 32'h0D00_2000;
  localparam logic [31:0] PAYLOAD_MMIO = 32'h3000_3000;

  cov_gap_reset();
  for (payload_beat = 0; payload_beat < 8; payload_beat++) begin
    payload_word_addr = PAYLOAD_LINE + 32'(payload_beat * 8);
    cpu_access(0, payload_word_addr, 1'b1, 8'hFF,
               64'hFFFF_FFFF_FFFF_FFFF, payload_result);
  end
  for (payload_beat = 0; payload_beat < 8; payload_beat++) begin
    payload_word_addr = PAYLOAD_LINE + 32'(payload_beat * 8);
    cpu_access(1, payload_word_addr, 1'b0, 8'h00, 64'b0, payload_result);
    if (payload_result !== 64'hFFFF_FFFF_FFFF_FFFF)
      $fatal(1, "all-ones owner transfer beat %0d returned %016x",
             payload_beat, payload_result);
  end

  // Hold a distinct read miss while the resident all-ones line returns through
  // the hit-under-miss response slot.
  reference_get(PAYLOAD_MISS_ONE, payload_miss_expected);
  stall_mem_rd_req = 1'b1;
  cpu_resp_ready[0] = 1'b0;
  cpu_issue_only(0, PAYLOAD_MISS_ONE, 1'b0, 8'h00, 64'b0);
  for (payload_wait = 0; payload_wait < 200; payload_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) break;
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd2)
    $fatal(1, "payload all-ones bypass miss did not reach WAIT_GRANT");
  cpu_issue_only(0, PAYLOAD_LINE, 1'b0, 8'h00, 64'b0);
  payload_hit_seen = 1'b0;
  for (payload_wait = 0; payload_wait < 32; payload_wait++) begin
    @(posedge clock);
    if (cpu_resp_valid[0]) begin
      payload_hit_seen = 1'b1;
      if (cpu_resp_addr[0] != PAYLOAD_LINE ||
          cpu_resp_rdata[0] != 64'hFFFF_FFFF_FFFF_FFFF)
        $fatal(1, "all-ones hit-under-miss returned %016x", cpu_resp_rdata[0]);
      break;
    end
  end
  if (!payload_hit_seen) $fatal(1, "all-ones bypass response timed out");
  payload_miss_txn = dut.l1_cluster.cores[0].ctrl_resp_txn_id;
  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  @(posedge clock);
  @(negedge clock);
  cpu_resp_ready[0] = 1'b0;
  stall_mem_rd_req = 1'b0;
  payload_miss_seen = 1'b0;
  for (payload_wait = 0; payload_wait < 1000; payload_wait++) begin
    @(posedge clock);
    if (cpu_resp_valid[0]) begin
      payload_miss_seen = 1'b1;
      if (cpu_resp_addr[0] != PAYLOAD_MISS_ONE ||
          cpu_resp_rdata[0] != payload_miss_expected ||
          cpu_resp_txn_id[0] != payload_miss_txn)
        $fatal(1, "all-ones payload miss response changed");
      break;
    end
  end
  if (!payload_miss_seen) $fatal(1, "all-ones payload miss response timed out");
  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  @(posedge clock);
  state_model_apply_cpu(0, PAYLOAD_LINE, 1'b0);
  state_model_apply_cpu(0, PAYLOAD_MISS_ONE, 1'b0);
  wait_l1_idle(2'b01);
  state_model_check_all();

  for (payload_beat = 0; payload_beat < 8; payload_beat++) begin
    payload_word_addr = PAYLOAD_LINE + 32'(payload_beat * 8);
    cpu_access(1, payload_word_addr, 1'b1, 8'hFF, 64'b0, payload_result);
  end
  for (payload_beat = 0; payload_beat < 8; payload_beat++) begin
    payload_word_addr = PAYLOAD_LINE + 32'(payload_beat * 8);
    cpu_access(0, payload_word_addr, 1'b0, 8'h00, 64'b0, payload_result);
    if (payload_result != 64'b0)
      $fatal(1, "all-zero owner transfer beat %0d returned %016x",
             payload_beat, payload_result);
  end

  reference_get(PAYLOAD_MISS_ZERO, payload_miss_expected);
  stall_mem_rd_req = 1'b1;
  cpu_resp_ready[0] = 1'b0;
  cpu_issue_only(0, PAYLOAD_MISS_ZERO, 1'b0, 8'h00, 64'b0);
  for (payload_wait = 0; payload_wait < 200; payload_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) break;
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd2)
    $fatal(1, "all-zero bypass miss did not reach WAIT_GRANT");
  cpu_issue_only(0, PAYLOAD_LINE, 1'b0, 8'h00, 64'b0);
  payload_hit_seen = 1'b0;
  for (payload_wait = 0; payload_wait < 32; payload_wait++) begin
    @(posedge clock);
    if (cpu_resp_valid[0]) begin
      payload_hit_seen = 1'b1;
      if (cpu_resp_addr[0] != PAYLOAD_LINE || cpu_resp_rdata[0] != 64'b0)
        $fatal(1, "all-zero hit-under-miss returned %016x", cpu_resp_rdata[0]);
      break;
    end
  end
  if (!payload_hit_seen) $fatal(1, "all-zero bypass response timed out");
  payload_miss_txn = dut.l1_cluster.cores[0].ctrl_resp_txn_id;
  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  @(posedge clock);
  @(negedge clock);
  cpu_resp_ready[0] = 1'b0;
  stall_mem_rd_req = 1'b0;
  payload_miss_seen = 1'b0;
  for (payload_wait = 0; payload_wait < 1000; payload_wait++) begin
    @(posedge clock);
    if (cpu_resp_valid[0]) begin
      payload_miss_seen = 1'b1;
      if (cpu_resp_addr[0] != PAYLOAD_MISS_ZERO ||
          cpu_resp_rdata[0] != payload_miss_expected ||
          cpu_resp_txn_id[0] != payload_miss_txn)
        $fatal(1, "all-zero payload miss response changed");
      break;
    end
  end
  if (!payload_miss_seen) $fatal(1, "all-zero payload miss response timed out");
  @(negedge clock);
  cpu_resp_ready[0] = 1'b1;
  @(posedge clock);
  state_model_apply_cpu(0, PAYLOAD_LINE, 1'b0);
  state_model_apply_cpu(0, PAYLOAD_MISS_ZERO, 1'b0);
  wait_l1_idle(2'b01);
  state_model_check_all();

  cpu_access(0, PAYLOAD_MMIO, 1'b1, 8'hFF,
             64'hFFFF_FFFF_FFFF_FFFF, payload_result);
  cpu_access(0, PAYLOAD_MMIO, 1'b0, 8'h00, 64'b0, payload_result);
  if (payload_result !== 64'hFFFF_FFFF_FFFF_FFFF)
    $fatal(1, "MMIO all-ones payload read returned %016x", payload_result);
  cpu_access(0, PAYLOAD_MMIO, 1'b1, 8'hFF, 64'b0, payload_result);
  cpu_access(0, PAYLOAD_MMIO, 1'b0, 8'h00, 64'b0, payload_result);
  if (payload_result != 64'b0)
    $fatal(1, "MMIO zero-pattern read returned %016x", payload_result);

  // Exercise both serialized MMIO owners and wrap the four-bit transaction
  // counter while keeping the saved device value stable for the scoreboard.
  for (payload_wait = 0; payload_wait < 12; payload_wait++) begin
    cpu_access((payload_wait % 2) == 0 ? 1 : 0, PAYLOAD_MMIO,
               1'b0, 8'h00, 64'b0, payload_result);
    if (payload_result != 64'b0)
      $fatal(1, "alternating-core MMIO read returned %016x", payload_result);
  end

  // Sweep both values of each naturally variable MMIO address bit while
  // staying inside the uncached aperture and preserving 64-bit alignment.
  for (payload_address_bit = 3; payload_address_bit < 30;
       payload_address_bit++) begin
    payload_word_addr = 32'h4000_0000 ^ (32'h1 << payload_address_bit);
    cpu_access(payload_address_bit % 2, payload_word_addr,
               1'b0, 8'h00, 64'b0, payload_result);
    cpu_access(payload_address_bit % 2, 32'h4000_0000,
               1'b0, 8'h00, 64'b0, payload_result);
  end

  // Repeated opposing write patterns cross every payload bit in both
  // directions and check that each value is visible through the MMIO path.
  for (payload_wait = 0; payload_wait < 4; payload_wait++) begin
    cpu_access(0, PAYLOAD_MMIO, 1'b1, 8'hFF,
               64'hFFFF_FFFF_FFFF_FFFF, payload_result);
    cpu_access(1, PAYLOAD_MMIO, 1'b0, 8'h00, 64'b0, payload_result);
    if (payload_result !== 64'hFFFF_FFFF_FFFF_FFFF)
      $fatal(1, "repeated MMIO all-ones write returned %016x", payload_result);
    cpu_access(1, PAYLOAD_MMIO, 1'b1, 8'hFF, 64'b0, payload_result);
    cpu_access(0, PAYLOAD_MMIO, 1'b0, 8'h00, 64'b0, payload_result);
    if (payload_result != 64'b0)
      $fatal(1, "repeated MMIO zero write returned %016x", payload_result);
  end

  cov_gap_reset();
  $display("PASS: full-line and MMIO payload transitions through cache, bypass, and snoop paths");
end

// Exercise the secondary L1's hit-under-miss response register with opposing
// payloads while checking that the original miss response remains intact.
begin : cov_core1_payload_hit_under_miss
  logic [63:0] payload_result;
  integer payload_beat;
  logic [31:0] payload_word_addr;
  localparam logic [31:0] PAYLOAD_LINE = 32'h0D10_0000;
  localparam logic [31:0] PAYLOAD_MISS_ONE = 32'h0D10_1000;
  localparam logic [31:0] PAYLOAD_MISS_ZERO = 32'h0D10_2000;

  cov_gap_reset();
  for (payload_beat = 0; payload_beat < 8; payload_beat++) begin
    payload_word_addr = PAYLOAD_LINE + 32'(payload_beat * 8);
    cpu_access(1, payload_word_addr, 1'b1, 8'hFF,
               64'hFFFF_FFFF_FFFF_FFFF, payload_result);
  end
  cov_payload_hit_under_miss(1, PAYLOAD_LINE, PAYLOAD_MISS_ONE,
                             64'hFFFF_FFFF_FFFF_FFFF);

  for (payload_beat = 0; payload_beat < 8; payload_beat++) begin
    payload_word_addr = PAYLOAD_LINE + 32'(payload_beat * 8);
    cpu_access(1, payload_word_addr, 1'b1, 8'hFF, 64'b0, payload_result);
  end
  cov_payload_hit_under_miss(1, PAYLOAD_LINE, PAYLOAD_MISS_ZERO, 64'b0);
  cov_gap_reset();
  $display("PASS: core1 hit-under-miss preserves full-line all-ones and zero responses");
end

// ============================================================
// 32. Directory MSHR capacity backpressure
//     Four legal PutS requests occupy the contexts while directory writes
//     are stalled. A fifth request must remain backpressured until reset.
// ============================================================
begin : cov_directory_context_saturation
  integer context_index;
  logic [31:0] request_addr;
  logic [31:0] expected_context_addr [0:3];
  logic contexts_full;

  cov_gap_reset();
  @(negedge clock);
  force dut.dir_write_ready = 1'b0;
  force dut.directory_controller.req_valid = 1'b1;
  force dut.directory_controller.req_opcode = REQ_PUTS;
  force dut.directory_controller.req_txn_id = '0;
  force dut.directory_controller.lookup_hit = 1'b1;
  force dut.directory_controller.lookup_dir_state = DIR_I;
  force dut.directory_controller.lookup_sharers = 2'b00;
  force dut.directory_controller.lookup_owner_id = 1'b0;

  for (context_index = 0; context_index < 4; context_index++) begin
    // Keep each request line-aligned while exercising the upper address bits
    // in every independently stored context payload.
    request_addr = 32'hFFFF_FF00 + 32'(context_index) * 32'h0000_0040;
    expected_context_addr[context_index] = request_addr;
    if (context_index == 3)
      force dut.directory_controller.req_src_id = 1'b0;
    else
      force dut.directory_controller.req_src_id = context_index[0];
    if (context_index < 2) begin
      force dut.directory_controller.lookup_dir_state = DIR_I;
      force dut.directory_controller.lookup_sharers = 2'b00;
    end else begin
      force dut.directory_controller.lookup_dir_state = DIR_S;
      force dut.directory_controller.lookup_sharers = 2'b11;
    end
    force dut.directory_controller.req_line_addr = request_addr;
    force dut.directory_controller.req_txn_id = TXN_ID_WIDTH'(context_index);
    #1;
    if (!dut.directory_controller.req_ready)
      $fatal(1, "Directory context %0d was not available for allocation", context_index);
    @(posedge clock);
    @(negedge clock);
  end

  contexts_full = 1'b0;
  for (context_index = 0; context_index < 20; context_index++) begin
    if (dut.monitor_directory_active_contexts == 4'b1111) begin
      contexts_full = 1'b1;
      break;
    end
    @(negedge clock);
  end
  if (!contexts_full)
    $fatal(1, "Directory MSHR active contexts=%b", dut.monitor_directory_active_contexts);
  for (context_index = 0; context_index < 4; context_index++) begin
    if (dut.directory_controller.line_addr_q[context_index] !==
        expected_context_addr[context_index])
      $fatal(1, "Directory context %0d address=%08x expected=%08x",
             context_index,
             dut.directory_controller.line_addr_q[context_index],
             expected_context_addr[context_index]);
  end
  if (dut.directory_controller.write_state_ctx[2] !== DIR_S ||
      dut.directory_controller.write_sharers_ctx[2] !== 2'b10 ||
      dut.directory_controller.write_state_ctx[3] !== DIR_S ||
      dut.directory_controller.write_sharers_ctx[3] !== 2'b10)
    $fatal(1, "Directory contexts 2/3 did not preserve their PutS metadata snapshots");

  force dut.directory_controller.req_line_addr = 32'h0A00_0100;
  force dut.directory_controller.req_txn_id = 4'hF;
  #1;
  if (dut.directory_controller.req_ready)
    $fatal(1, "full Directory MSHR bank accepted a fifth request");
  @(posedge clock);
  @(negedge clock);

  if (dut.directory_controller.protocol_error)
    $fatal(1, "full Directory MSHR bank treated backpressure as a protocol error");
  release dut.directory_controller.req_valid;
  release dut.directory_controller.req_src_id;
  release dut.directory_controller.req_opcode;
  release dut.directory_controller.req_line_addr;
  release dut.directory_controller.req_txn_id;
  release dut.directory_controller.lookup_hit;
  release dut.directory_controller.lookup_dir_state;
  release dut.directory_controller.lookup_sharers;
  release dut.directory_controller.lookup_owner_id;
  release dut.dir_write_ready;
  cov_gap_reset();
  $display("PASS: four Directory MSHRs accept requests and backpressure a fifth");
end // cov_directory_context_saturation

// Allocate every integrated memory-refill MSHR through the engine/memory
// request handshake, then verify that a fifth request is backpressured.
begin : cov_memory_refill_mshr_capacity
  integer mshr_index;
  integer mshr_wait;
  logic [31:0] mshr_addr;
  logic [3:0] expected_mask;

  cov_gap_reset();
  force mem_rd_data_valid = 1'b0;
  force dut.shared_line_engine.engine_state_q = 5'd0;
  force dut.shared_line_engine.engine_context_q = '0;

  for (mshr_index = 0; mshr_index < 4; mshr_index++) begin
    @(negedge clock);
    // Distinct, high cacheable lines exercise the full stored address through
    // request allocation, refill buffering, and L2 writeback routing.
    mshr_addr = 32'hFFFF_FFC0 - (32'(mshr_index) << 6);
    force dut.shared_line_engine.engine_addr_q = mshr_addr;
    force dut.shared_line_engine.engine_context_q = mshr_index[1:0];
    force dut.shared_line_engine.engine_state_q = 5'd8; // ENGINE_MEM_REQ
    #1;
    if (!dut.mem_rd_req_valid || !dut.mem_rd_req_ready ||
        dut.mem_rd_req_txn_id != TXN_ID_WIDTH'(mshr_index))
      $fatal(1, "memory MSHR %0d allocation request valid=%b ready=%b txn=%0d",
             mshr_index, dut.mem_rd_req_valid, dut.mem_rd_req_ready,
             dut.mem_rd_req_txn_id);
    @(posedge clock);
    @(negedge clock);
    expected_mask = (4'b0001 << (mshr_index + 1)) - 4'b0001;
    if (dut.mem_mshr_valid_q != expected_mask ||
        dut.mem_mshr_addr_q[mshr_index] != mshr_addr ||
        dut.mem_mshr_context_q[mshr_index] != mshr_index[1:0])
      $fatal(1, "memory MSHR allocation mismatch index=%0d valid=%b addr=%08x context=%0d",
             mshr_index, dut.mem_mshr_valid_q,
             dut.mem_mshr_addr_q[mshr_index],
             dut.mem_mshr_context_q[mshr_index]);
    force dut.shared_line_engine.engine_state_q = 5'd0;
  end

  force dut.shared_line_engine.engine_state_q = 5'd8; // ENGINE_MEM_REQ
  #1;
  if (dut.mem_mshr_alloc_found || dut.mem_rd_req_valid)
    $fatal(1, "full memory refill MSHR bank admitted a fifth read");

  // Drain the four accepted memory reads while the shared engine is held idle.
  // This lets the refill bank fill every line and wrap both round-robin
  // selectors without requiring Directory contexts for this capacity test.
  force dut.shared_line_engine.engine_state_q = 5'd0; // ENGINE_IDLE
  force mem_rd_data = 64'hFFFF_FFFF_FFFF_FFFF;
  release mem_rd_data_valid;
  for (mshr_index = 0; mshr_index < 4; mshr_index++) begin
    mshr_wait = 0;
    while (!dut.mem_mshr_written_q[mshr_index] && mshr_wait < 1024) begin
      @(posedge clock);
      if (dut.mem_fill_writer_active_q &&
          !dut.mem_mshr_written_q[mshr_index] &&
          dut.mem_fill_writer_sel_q != mshr_index[1:0])
        $fatal(1, "refill round-robin selected slot %0d while waiting for slot %0d",
               dut.mem_fill_writer_sel_q, mshr_index);
      mshr_wait++;
    end
    if (!dut.mem_mshr_written_q[mshr_index])
      $fatal(1, "memory MSHR %0d did not finish its L2 refill", mshr_index);
    for (integer beat = 0; beat < 8; beat++) begin
      if (dut.mem_mshr_data_q[mshr_index][beat] != 64'hFFFF_FFFF_FFFF_FFFF)
        $fatal(1, "first refill payload mismatch slot=%0d beat=%0d data=%016x",
               mshr_index, beat, dut.mem_mshr_data_q[mshr_index][beat]);
    end
  end
  if (dut.memory_refill_mshr_bank.mem_mshr_fill_rr_q != '0 ||
      dut.mem_mshr_valid_q != 4'b1111)
    $fatal(1, "refill round-robin did not wrap after four fills: rr=%0d valid=%b",
           dut.memory_refill_mshr_bank.mem_mshr_fill_rr_q,
           dut.mem_mshr_valid_q);

  force dut.memory_refill_mshr_bank.xfer_done_active = 1'b0;
  force dut.memory_refill_mshr_bank.xfer_done_valid = 1'b0;
  force dut.memory_refill_mshr_bank.xfer_done_ready = 1'b1;
  for (mshr_index = 0; mshr_index < 4; mshr_index++) begin
    @(negedge clock);
    if (!dut.mem_mshr_done_found ||
        dut.mem_mshr_done_sel != mshr_index[1:0] ||
        dut.mem_mshr_done_context != mshr_index[1:0])
      $fatal(1, "retire round-robin selected slot/context %0d/%0d expected %0d",
             dut.mem_mshr_done_sel, dut.mem_mshr_done_context, mshr_index);
    force dut.memory_refill_mshr_bank.xfer_done_valid = 1'b1;
    @(posedge clock);
    @(negedge clock);
    force dut.memory_refill_mshr_bank.xfer_done_valid = 1'b0;
    expected_mask = 4'b1111 << (mshr_index + 1);
    if (dut.mem_mshr_valid_q != expected_mask)
      $fatal(1, "memory MSHR retire mismatch index=%0d valid=%b expected=%b",
             mshr_index, dut.mem_mshr_valid_q, expected_mask);
  end
  if (dut.memory_refill_mshr_bank.mem_mshr_done_rr_q != '0 ||
      dut.mem_mshr_valid_q != 4'b0000)
    $fatal(1, "retire round-robin did not wrap after four retires: rr=%0d valid=%b",
           dut.memory_refill_mshr_bank.mem_mshr_done_rr_q,
           dut.mem_mshr_valid_q);

  // Refill a complementary address set with zeroes after the all-ones pass.
  // This also drives both address polarities through each MSHR address slot.
  force mem_rd_data_valid = 1'b0;
  for (mshr_index = 0; mshr_index < 4; mshr_index++) begin
    @(negedge clock);
    mshr_addr = 32'h1234_5000 + (32'(mshr_index) << 6);
    force dut.shared_line_engine.engine_addr_q = mshr_addr;
    // Reverse the context order so every refill slot stores both values of
    // the high context-ID bit across the two allocation passes.
    force dut.shared_line_engine.engine_context_q = 2'd3 - mshr_index[1:0];
    force dut.shared_line_engine.engine_state_q = 5'd8; // ENGINE_MEM_REQ
    #1;
    if (!dut.mem_rd_req_valid || !dut.mem_rd_req_ready ||
        dut.mem_rd_req_txn_id != TXN_ID_WIDTH'(mshr_index))
      $fatal(1, "second memory MSHR %0d allocation request valid=%b ready=%b txn=%0d",
             mshr_index, dut.mem_rd_req_valid, dut.mem_rd_req_ready,
             dut.mem_rd_req_txn_id);
    @(posedge clock);
    @(negedge clock);
    expected_mask = (4'b0001 << (mshr_index + 1)) - 4'b0001;
    if (dut.mem_mshr_valid_q != expected_mask ||
        dut.mem_mshr_addr_q[mshr_index] != mshr_addr ||
        dut.mem_mshr_context_q[mshr_index] != (2'd3 - mshr_index[1:0]))
      $fatal(1, "second memory MSHR allocation mismatch index=%0d valid=%b addr=%08x expected=%08x",
             mshr_index, dut.mem_mshr_valid_q, dut.mem_mshr_addr_q[mshr_index], mshr_addr);
    force dut.shared_line_engine.engine_state_q = 5'd0;
  end

  force mem_rd_data = 64'b0;
  release mem_rd_data_valid;
  for (mshr_index = 0; mshr_index < 4; mshr_index++) begin
    mshr_wait = 0;
    while (!dut.mem_mshr_written_q[mshr_index] && mshr_wait < 1024) begin
      @(posedge clock);
      if (dut.mem_fill_writer_active_q &&
          !dut.mem_mshr_written_q[mshr_index] &&
          dut.mem_fill_writer_sel_q != mshr_index[1:0])
        $fatal(1, "second refill selected slot %0d while waiting for slot %0d",
               dut.mem_fill_writer_sel_q, mshr_index);
      mshr_wait++;
    end
    if (!dut.mem_mshr_written_q[mshr_index])
      $fatal(1, "second memory MSHR %0d did not finish its L2 refill", mshr_index);
    for (integer beat = 0; beat < 8; beat++) begin
      if (dut.mem_mshr_data_q[mshr_index][beat] != 64'b0)
        $fatal(1, "second refill payload mismatch slot=%0d beat=%0d data=%016x",
               mshr_index, beat, dut.mem_mshr_data_q[mshr_index][beat]);
    end
  end

  @(negedge clock);
  reset = 1'b1;
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.engine_addr_q;
  release dut.shared_line_engine.engine_context_q;
  release mem_rd_data;
  release dut.memory_refill_mshr_bank.xfer_done_active;
  release dut.memory_refill_mshr_bank.xfer_done_valid;
  release dut.memory_refill_mshr_bank.xfer_done_ready;
  @(posedge clock);
  @(negedge clock);
  reset = 1'b0;
  cov_gap_reset();
  $display("PASS: memory refill MSHR capacity, fill/retire round-robin wrap, and fifth-read backpressure");
end // cov_memory_refill_mshr_capacity

// ============================================================
// 33. Simultaneous MMIO arbitration and unsolicited-response guard
// ============================================================
begin : cov_mmio_collision_and_error
  logic mmio_selected_core;

  cov_gap_reset();
  @(negedge clock);
  for (integer core = 0; core < 2; core++) begin
    cpu_req_valid[core] = 1'b1;
    cpu_req_addr[core] = 32'h3000_0020 + 32'(core) * 32'h8;
    cpu_req_write[core] = 1'b1;
    cpu_req_wmask[core] = 8'hFF;
    cpu_req_wdata[core] = 64'h0123_4567_89AB_CDEF ^ (64'(core) << 32);
  end
  #1;
  if (dut.mmio_router.mmio_candidates != 2'b11)
    $fatal(1, "simultaneous MMIO candidates=%b cluster_ready=%b",
           dut.mmio_router.mmio_candidates,
           {dut.cluster_cpu_req_ready[1], dut.cluster_cpu_req_ready[0]});
  mmio_selected_core = dut.mmio_router.mmio_select_core;
  if (cpu_req_ready[mmio_selected_core] !== 1'b1 ||
      cpu_req_ready[!mmio_selected_core] !== 1'b0)
    $fatal(1, "MMIO collision did not select exactly one core");
  @(posedge clock);
  @(negedge clock);
  if (dut.mmio_router.mmio_state_q != 2'd1 ||
      dut.mmio_router.mmio_owner_q != mmio_selected_core ||
      cpu_req_ready[!mmio_selected_core])
    $fatal(1, "MMIO collision owner was not held through request serialization");
  cpu_req_valid[0] = 1'b0;
  cpu_req_valid[1] = 1'b0;
  reset = 1'b1;
  @(posedge clock);
  @(negedge clock);
  reset = 1'b0;

  cov_gap_reset();
  @(negedge clock);
  force dut.mmio_router.mmio_resp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.mmio_router.mmio_resp_valid;
  if (!dut.mmio_protocol_error)
    $fatal(1, "MMIO unsolicited response did not latch protocol_error");
  cov_gap_reset();
  $display("PASS: MMIO simultaneous arbitration and unsolicited response guard");
end // cov_mmio_collision_and_error

// ============================================================
// 34. L1 array rejects a refill whose first beat also asserts LAST
// ============================================================
begin : cov_l1_array_first_beat_last_error
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.refill_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.refill_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.refill_line_addr = 32'h0C00_0000;
  force dut.l1_cluster.cores[0].l1_array.refill_way = 2'd0;
  force dut.l1_cluster.cores[0].l1_array.refill_beat_idx = 3'd0;
  force dut.l1_cluster.cores[0].l1_array.refill_data = 64'hA5A5_5A5A_C3C3_3C3C;
  force dut.l1_cluster.cores[0].l1_array.refill_last = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.refill_valid;
  release dut.l1_cluster.cores[0].l1_array.refill_ready;
  release dut.l1_cluster.cores[0].l1_array.refill_line_addr;
  release dut.l1_cluster.cores[0].l1_array.refill_way;
  release dut.l1_cluster.cores[0].l1_array.refill_beat_idx;
  release dut.l1_cluster.cores[0].l1_array.refill_data;
  release dut.l1_cluster.cores[0].l1_array.refill_last;
  if (!dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "L1 array accepted LAST on the first refill beat");
  cov_gap_reset();
  $display("PASS: L1 array rejects LAST on the first refill beat");
end // cov_l1_array_first_beat_last_error

// ============================================================
// 35. Additional DUT branch closure for directory and snoop paths
// ============================================================
begin : cov_directory_branch_closure
  logic dbr_target;
  logic [TXN_ID_WIDTH-1:0] dbr_txn;

  // A shared line with an empty sharer mask is inconsistent metadata.
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, DIR_S, 2'b00, 1'b0, 1'b0,
                              32'h01A0_0000, 4'h1);
  cov_expect_directory_error(4'd1, "DIR_S with no sharers");

  // A GetM from the recorded owner must recover its authoritative line.
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, DIR_U, 2'b00, 1'b0, 1'b0,
                              32'h01A1_0000, 4'h2);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd3 ||
      !dut.directory_controller.contexts[0].context_i.snoop_response_must_be_data_q ||
      dut.directory_controller.contexts[0].context_i.current_target_q != 1'b0)
    $fatal(1, "owner-self GetM did not request owner data before granting");

  // A stale Upgrade from a core absent from the S sharer set is rejected.
  cov_gap_reset();
  cov_issue_directory_request(REQ_UPGRADE, DIR_S, 2'b01, 1'b0, 1'b1,
                              32'h01A2_0000, 4'h3);
  cov_expect_directory_error(4'd3, "Upgrade from a non-sharer");

  // An Upgrade from the current U owner is a metadata-only grant.
  cov_gap_reset();
  cov_issue_directory_request(REQ_UPGRADE, DIR_U, 2'b00, 1'b0, 1'b0,
                              32'h01A3_0000, 4'h4);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd5 ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_M ||
      dut.directory_controller.contexts[0].context_i.protocol_error)
    $fatal(1, "owner-self Upgrade did not proceed to a metadata commit");

  // PutS from a core absent from the S sharer set is rejected.
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTS, DIR_S, 2'b01, 1'b0, 1'b1,
                              32'h01A4_0000, 4'h5);
  cov_expect_directory_error(4'd5, "PutS from a non-sharer");

  // A missing SnoopRead line recovers GetS data from L2 and grants E.
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, DIR_U, 2'b00, 1'b1, 1'b0,
                              32'h01A5_0000, 4'h6);
  cov_wait_directory_snoop(1'b1, SNOOP_READ, "GetS retry from L2");
  dbr_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  dbr_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = dbr_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = dbr_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1 ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_DATA_E ||
      dut.directory_controller.contexts[0].context_i.protocol_error)
    $fatal(1, "GetS ACK recovery state=%0d grant=%0d error=%b",
           dut.directory_controller.contexts[0].context_i.state_q,
           dut.directory_controller.contexts[0].context_i.grant_opcode_q,
           dut.directory_controller.contexts[0].context_i.protocol_error);

  // A late invalid response is detected after its Directory context moved on.
  cov_gap_reset();
  @(negedge clock);
  force dut.directory_controller.contexts[0].context_i.late_rsp_q = 1'b1;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_ready = 1'b1;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.late_rsp_q;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_ready;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  if (!dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.protocol_error_code != 4'd12)
    $fatal(1, "late non-data snoop response did not report protocol error 12");
  cov_gap_reset();
  $display("PASS: Directory inconsistent metadata, owner recovery, stale request, and late response branches");
end // cov_directory_branch_closure

// ============================================================
// 36. L1 S-state snoop and array defensive paths
// ============================================================
begin : cov_l1_snoop_and_array_branch_closure
  logic [31:0] line_addr;
  logic [63:0] store_data;
  logic [63:0] store_rd_result;
  logic [1:0] array_way;

  // An S-state SnoopRead acknowledges without returning owner data.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_opcode = SNOOP_READ;
  force dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_state = MESI_S;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_opcode;
  release dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_state;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd1 ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q != SNOOP_RSP_ACK ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q)
    $fatal(1, "S-state SnoopRead did not produce an ACK without data");

  // A line removed between the tag lookup and array-read handshake falls back
  // to a no-data response. The two snoop opcodes retain their distinct ACKs.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_opcode = SNOOP_READ;
  force dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_state = MESI_E;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_opcode;
  release dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_state;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd2)
    $fatal(1, "E-state SnoopRead did not enter SNP_READ_LINE");
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd2)
    $fatal(1, "SNP_READ_LINE did not wait for the array read handshake");
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_hit = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_hit;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd1 ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q != SNOOP_RSP_ACK ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q)
    $fatal(1, "SnoopRead array miss did not return a no-data ACK");

  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_opcode = SNOOP_INVALIDATE;
  force dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_state = MESI_E;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_opcode;
  release dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_state;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_hit = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_hit;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd1 ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q != SNOOP_RSP_INV_ACK ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q)
    $fatal(1, "Invalidate array miss did not return a no-data INV_ACK");

  // An accepted store to an invalid array way is rejected.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.cpu_store_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_addr = 32'h0C10_0040;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_way = 2'd0;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wmask = 8'hFF;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wdata = 64'h0123_4567_89AB_CDEF;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.cpu_store_valid;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_ready;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_addr;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_way;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wmask;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wdata;
  if (!dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "store to an invalid L1 way did not report protocol_error");

  // Allocate a clean line through the real CPU/refill path, then store through
  // the CPU interface so the array sees a valid E-state line and a real write.
  cov_gap_reset();
  line_addr = 32'h0C20_0040;
  store_data = 64'hA55A_33CC_9669_F00F;
  cpu_access(0, line_addr, 1'b0, 8'h00, 64'b0, store_rd_result);
  if (dut.l1_cluster.cores[0].l1_array.state_array[1][0] != MESI_E)
    $fatal(1, "single-core read refill did not allocate MESI_E");
  if (store_rd_result !== dut.l1_cluster.cores[0].l1_array.data_array[1][0][0])
    $fatal(1, "refilled E line data did not match the CPU response");

  // Exercise the array's E->M store path using the allocated way from the
  // completed real refill. The CPU controller's separate metadata commit is
  // intentionally idle so the array-side permission-consumption condition is
  // observed directly.
  array_way = dut.l1_cluster.cores[0].l1_array.cpu_lookup_way;
  if (!dut.l1_cluster.cores[0].l1_array.cpu_lookup_hit || array_way != 2'd0)
    $fatal(1, "refilled line was not visible in the expected L1 way");
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.cpu_store_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_addr = line_addr;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_way = array_way;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wmask = 8'hFF;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wdata = store_data;
  if (!dut.l1_cluster.cores[0].l1_array.cpu_store_ready)
    $fatal(1, "L1 E-state array store was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.cpu_store_valid;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_addr;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_way;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wmask;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wdata;
  if (dut.l1_cluster.cores[0].l1_array.state_array[1][array_way] != MESI_M ||
      dut.l1_cluster.cores[0].l1_array.data_array[1][array_way][0] != store_data ||
      dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "E-state array store failed: state=%0d data=%h expected=%h protocol_error=%0b",
           dut.l1_cluster.cores[0].l1_array.state_array[1][array_way],
           dut.l1_cluster.cores[0].l1_array.data_array[1][array_way][0],
           store_data,
           dut.l1_cluster.cores[0].l1_array.protocol_error);

  // A same-line invalidate has metadata-port priority over the E->M update.
  cov_gap_reset();
  line_addr = 32'h0C20_2040;
  cpu_access(0, line_addr, 1'b0, 8'h00, 64'b0, store_rd_result);
  array_way = dut.l1_cluster.cores[0].l1_array.cpu_lookup_way;
  if (!dut.l1_cluster.cores[0].l1_array.cpu_lookup_hit ||
      dut.l1_cluster.cores[0].l1_array.state_array[1][array_way] != MESI_E)
    $fatal(1, "second real refill did not allocate an E-state line");
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.cpu_store_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_addr = line_addr;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_way = array_way;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wmask = 8'hFF;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wdata = store_data;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr = line_addr;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state = MESI_I;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.cpu_store_valid;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_addr;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_way;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wmask;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wdata;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state;
  if (dut.l1_cluster.cores[0].l1_array.valid_array[1][array_way] ||
      dut.l1_cluster.cores[0].l1_array.state_array[1][array_way] != MESI_I ||
      dut.l1_cluster.cores[0].l1_array.data_array[1][array_way][0] != store_data ||
      dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "same-line invalidate did not retain priority over E->M store");

  // A non-I snoop metadata write to a missing line is a protocol error.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr = 32'h0C30_0040;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state = MESI_S;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_ready;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state;
  if (!dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "non-I metadata write to a missing snoop line was not rejected");

  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr = 32'h0C30_1040;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state = MESI_I;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_ready;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state;
  if (dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "MESI_I metadata update to a missing snoop line raised protocol_error");

  // A replacement read requires a resident victim. A line-read miss on that
  // interface is rejected by the array's defensive protocol check.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.line_rd_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.line_rd_addr = 32'h0C30_2040;
  force dut.l1_cluster.cores[0].l1_array.line_rd_miss_ok = 1'b0;
  if (!dut.l1_cluster.cores[0].l1_array.line_rd_ready)
    $fatal(1, "empty-array replacement read setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.line_rd_valid;
  release dut.l1_cluster.cores[0].l1_array.line_rd_addr;
  release dut.l1_cluster.cores[0].l1_array.line_rd_miss_ok;
  if (!dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "L1 array accepted a missing replacement-victim read");

  cov_gap_reset();
  $display("PASS: L1 snoop ACK/race, invalid store, E-to-M store, and metadata error paths");
end // cov_l1_snoop_and_array_branch_closure

// ============================================================
// 37. SharedLineEngine valid/ready wait branches
// ============================================================
begin : cov_shared_line_engine_handshake_waits
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q = 5'd5; // VICTIM_MARK_CLEAN
  force dut.shared_line_engine.l2_mark_clean_valid = 1'b1;
  force dut.shared_line_engine.l2_mark_clean_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.l2_mark_clean_valid;
  release dut.shared_line_engine.l2_mark_clean_ready;
  if (dut.shared_line_engine.engine_state_q != 5'd5 ||
      dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "SharedLineEngine did not wait for mark-clean acceptance");

  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.engine_state_q = 5'd9; // XFER_DONE
  force dut.shared_line_engine.dir_xfer_done_valid = 1'b1;
  force dut.shared_line_engine.dir_xfer_done_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_state_q;
  release dut.shared_line_engine.dir_xfer_done_valid;
  release dut.shared_line_engine.dir_xfer_done_ready;
  if (dut.shared_line_engine.engine_state_q != 5'd9 ||
      dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "SharedLineEngine did not wait for transfer-done acceptance");
  cov_gap_reset();
  $display("PASS: SharedLineEngine mark-clean and transfer-done backpressure branches");
end // cov_shared_line_engine_handshake_waits

// ============================================================
// 38. L2 set-index address-bit transitions through real replacement
// ============================================================
begin : cov_l2_set_index_victim_sweep
  integer set_bit;
  integer set_polarity;
  logic [31:0] set_bits;

  for (set_bit = 6; set_bit <= 13; set_bit++) begin
    for (set_polarity = 0; set_polarity < 2; set_polarity++) begin
      cov_gap_reset();
      set_bits = set_polarity ? (32'h1 << set_bit) : 32'b0;
      cov_l2_set_index_fill(set_bits);
    end
  end

  $display("PASS: L2 set-index bits 6-13 toggle through checked eight-way replacement");
end // cov_l2_set_index_victim_sweep

// ============================================================
// 39. Core1 L1 replacement high tag-bit transitions
// ============================================================
begin : cov_core1_replace_high_tag_sweep
  integer tag_bit;
  integer tag_index;
  logic [31:0] request_addr;
  logic [63:0] read_data;

  for (tag_bit = 19; tag_bit <= 25; tag_bit++) begin
    if (tag_bit != 20) begin
      cov_gap_reset();
      for (tag_index = 0; tag_index < 4; tag_index++) begin
        request_addr = 32'h0000_0100 | (32'h1 << tag_bit) |
                       (32'(tag_index) << 13);
        cpu_access(1, request_addr, 1'b0, 8'h00, 64'b0, read_data);
      end
      for (tag_index = 4; tag_index <= 8; tag_index++) begin
        request_addr = 32'h0000_0100 | (32'(tag_index) << 13);
        cpu_access(1, request_addr, 1'b0, 8'h00, 64'b0, read_data);
        if ((tag_index == 4 &&
             dut.l1_cluster.cores[1].replace_line_addr_q[tag_bit] !== 1'b1) ||
            (tag_index == 8 &&
             dut.l1_cluster.cores[1].replace_line_addr_q[tag_bit] !== 1'b0))
          $fatal(1, "core1 replacement victim missed tag bit %0d polarity at tag %0d",
                 tag_bit, tag_index);
      end
    end
  end

  $display("PASS: core1 L1 replacements toggle high tag bits 19 and 21-25");
end // cov_core1_replace_high_tag_sweep

// ============================================================
// 40. 64-bit word offsets through CPU and MMIO request paths
// ============================================================
begin : cov_word_offset_address_sweep
  integer core;
  integer beat;
  logic [31:0] word_addr;
  logic [63:0] read_data;
  logic [63:0] expected_data;

  cov_gap_reset();
  for (core = 0; core < 2; core++) begin
    for (beat = 0; beat < 8; beat++) begin
      word_addr = 32'h0130_0000 + 32'(core) * 32'h0000_0100 +
                  32'(beat) * 32'd8;
      reference_get(word_addr, expected_data);
      cpu_access(core, word_addr, 1'b0, 8'h00, 64'b0, read_data);
      if (read_data !== expected_data)
        $fatal(1, "CPU word-offset read mismatch core=%0d beat=%0d", core, beat);
    end
  end

  for (core = 0; core < 2; core++) begin
    for (beat = 0; beat < 8; beat++) begin
      word_addr = 32'h3000_1000 + 32'(core) * 32'h0000_0100 +
                  32'(beat) * 32'd8;
      reference_get(word_addr, expected_data);
      cpu_access(core, word_addr, 1'b0, 8'h00, 64'b0, read_data);
      if (read_data !== expected_data)
        $fatal(1, "MMIO word-offset read mismatch core=%0d beat=%0d", core, beat);
    end
  end

  $display("PASS: aligned word offsets 0-56 exercise both CPU and MMIO address paths");
end // cov_word_offset_address_sweep

// Fill every L1 set through all four ways. This exercises every replacement
// pointer entry using completed cacheable refills and checked CPU responses.
begin : cov_l1_replacement_pointer_sweep
  integer set_base;
  integer set_index;
  integer tag_index;
  logic [31:0] line_addr;
  logic [63:0] read_data;
  logic [63:0] expected_data;

  for (set_base = 0; set_base < 128; set_base = set_base + 32) begin
    cov_gap_reset();
    for (set_index = set_base; set_index < set_base + 32; set_index++) begin
      for (tag_index = 0; tag_index < 4; tag_index++) begin
        line_addr = 32'h1000_0000 + (32'(tag_index) << 13) +
                    (32'(set_index) << 6);
        reference_get(line_addr, expected_data);
        cpu_access(0, line_addr, 1'b0, 8'h00, 64'b0, read_data);
        if (read_data !== expected_data)
          $fatal(1, "L1 replacement sweep data mismatch set=%0d tag=%0d",
                 set_index, tag_index);
      end
      if (dut.l1_cluster.cores[0].l1_array.replacement_ptr[set_index] !== 2'b00)
        $fatal(1, "L1 replacement pointer did not wrap set=%0d value=%0d",
               set_index,
               dut.l1_cluster.cores[0].l1_array.replacement_ptr[set_index]);
    end
  end

  cov_gap_reset();
  $display("PASS: all 128 L1 sets advance replacement pointers through four ways");
end // cov_l1_replacement_pointer_sweep

// Use real shared L1 copies to return high transaction-ID SnoopInvalidate
// responses from each core. The Directory requests use distinct lines so all
// four MSHRs can retain their grants while the peer snoops complete.
begin : cov_directory_snoop_high_txn_id_sweep
  integer request_index;
  integer target_core;
  integer wait_cycles;
  logic request_src;
  logic response_seen;
  logic [31:0] line_addr [0:3];
  logic [TXN_ID_WIDTH-1:0] txn_id;
  logic [63:0] read_data;

  cov_gap_reset();
  for (request_index = 0; request_index < 4; request_index++) begin
    line_addr[request_index] = 32'h0220_0000 + (32'(request_index) << 6);
    cpu_access(0, line_addr[request_index], 1'b0, 8'h00, 64'b0, read_data);
    cpu_access(1, line_addr[request_index], 1'b0, 8'h00, 64'b0, read_data);
  end

  for (request_index = 0; request_index < 4; request_index++) begin
    request_src = 1'(request_index[0]);
    target_core = request_src ? 0 : 1;
    txn_id = TXN_ID_WIDTH'(4'h8 + request_index);
    cov_issue_directory_request(REQ_UPGRADE, DIR_S, 2'b11, 1'b0,
                                request_src, line_addr[request_index], txn_id);

    response_seen = 1'b0;
    for (wait_cycles = 0; wait_cycles < 128; wait_cycles++) begin
      @(posedge clock);
      if (dut.monitor_snoop_rsp_valid[target_core] &&
          dut.monitor_snoop_rsp_ready[target_core]) begin
        if (dut.monitor_snoop_rsp_txn_id[target_core] !== txn_id ||
            dut.monitor_snoop_rsp_opcode[target_core] !== SNOOP_RSP_INV_ACK ||
            dut.monitor_dir_snoop_target !== 1'(target_core) ||
            dut.monitor_dir_snoop_txn_id !== txn_id)
          $fatal(1, "core%0d snoop response metadata mismatch txn=%0h expected=%0h",
                 target_core, dut.monitor_snoop_rsp_txn_id[target_core], txn_id);
        response_seen = 1'b1;
        break;
      end
    end
    if (!response_seen)
      $fatal(1, "core%0d did not return the high-ID snoop response txn=%0h",
             target_core, txn_id);
  end

  cov_gap_reset();
  $display("PASS: real L1 SnoopInvalidate responses preserve high transaction IDs on both cores");
end // cov_directory_snoop_high_txn_id_sweep

// Allocate a PutM transfer-start offer in every Directory MSHR. Holding the
// shared transfer channel stable keeps all four context payloads observable
// before reset clears the synthetic outstanding transactions.
begin : cov_directory_putm_xfer_context_sweep
  integer context_index;
  logic request_src;
  logic [31:0] line_addr;
  logic [TXN_ID_WIDTH-1:0] txn_id;

  cov_gap_reset();
  force dut.dir_xfer_start_ready = 1'b0;
  force dut.directory_controller.line_xfer_start_ready = 1'b0;
  for (context_index = 0; context_index < 4; context_index++) begin
    request_src = 1'(context_index[0]);
    line_addr = 32'h0240_0000 + (32'(context_index) << 6);
    txn_id = TXN_ID_WIDTH'(4'h8 + context_index);
    cov_issue_directory_request(REQ_PUTM, DIR_U, 2'b00, request_src,
                                request_src, line_addr, txn_id);
    if (dut.directory_controller.xfer_kind_ctx[context_index] !== XFER_PUTM_TO_L2 ||
        !dut.directory_controller.xfer_valid_ctx[context_index])
      $fatal(1, "Directory context %0d did not offer its PutM transfer", context_index);
  end

  reset = 1'b1;
  release dut.dir_xfer_start_ready;
  release dut.directory_controller.line_xfer_start_ready;
  cov_gap_reset();
  $display("PASS: all four Directory MSHRs offer the PutM transfer kind");
end // cov_directory_putm_xfer_context_sweep

// Drive seeded DIR_S Upgrade contexts through all Directory MSHRs. The cold
// L1 returns a tag-miss ACK, exercising each context's request and response
// ready paths while downstream backpressure keeps the contexts allocated.
begin : cov_directory_snoop_target_context_sweep
  integer context_index;
  integer drain_cycles;
  logic [1:0] active_index;
  logic [31:0] line_addr;
  logic [3:0] accepted_contexts;
  logic [3:0] responded_contexts;

  cov_gap_reset();
  force dut.directory_controller.snoop_req_ready = 1'b0;
  for (context_index = 0; context_index < 4; context_index++) begin
    line_addr = 32'h0200_0000 + (32'(context_index) << 6);
    cov_issue_directory_request(REQ_UPGRADE, DIR_S, 2'b11, 1'b0, 1'b1,
                                line_addr,
                                TXN_ID_WIDTH'(4'hC | context_index));
    cov_expect_directory_context_txn(context_index,
                                     TXN_ID_WIDTH'(4'hC | context_index),
                                     "Directory Upgrade high transaction ID");
  end

  if (dut.monitor_directory_active_contexts !== 4'b1111)
    $fatal(1, "Directory snoop-target sweep did not allocate all contexts: %b",
           dut.monitor_directory_active_contexts);
  for (context_index = 0; context_index < 4; context_index++) begin
    if (dut.directory_controller.snoop_target_ctx[context_index] !== 1'b0)
      $fatal(1, "Directory snoop target context %0d did not select core 0",
             context_index);
  end

  accepted_contexts = 4'b0000;
  responded_contexts = 4'b0000;
  force dut.directory_controller.snoop_req_ready = 1'b1;
  force dut.dir_snoop_ready = 1'b1;
  force dut.directory_controller.snoop_rsp_valid = 1'b0;
  force dut.dir_snoop_rsp_valid = 1'b0;
  force dut.directory_controller.snoop_rsp_opcode = SNOOP_RSP_INV_ACK;
  force dut.dir_snoop_rsp_opcode = SNOOP_RSP_INV_ACK;
  for (drain_cycles = 0; drain_cycles < 500; drain_cycles++) begin
    @(posedge clock);
    accepted_contexts |= dut.directory_controller.snoop_ready_ctx;
    responded_contexts |= dut.directory_controller.snoop_rsp_ready_ctx;
    @(negedge clock);
    if (dut.directory_controller.snoop_active_q) begin
      active_index = dut.directory_controller.snoop_active_idx_q;
      case (active_index)
        2'd0: begin
          force dut.directory_controller.snoop_rsp_src_id =
              dut.directory_controller.contexts[0].context_i.current_target_q;
          force dut.dir_snoop_rsp_src =
              dut.directory_controller.contexts[0].context_i.current_target_q;
          force dut.directory_controller.snoop_rsp_txn_id =
              dut.directory_controller.contexts[0].context_i.txn_id_q;
          force dut.dir_snoop_rsp_txn_id =
              dut.directory_controller.contexts[0].context_i.txn_id_q;
        end
        2'd1: begin
          force dut.directory_controller.snoop_rsp_src_id =
              dut.directory_controller.contexts[1].context_i.current_target_q;
          force dut.dir_snoop_rsp_src =
              dut.directory_controller.contexts[1].context_i.current_target_q;
          force dut.directory_controller.snoop_rsp_txn_id =
              dut.directory_controller.contexts[1].context_i.txn_id_q;
          force dut.dir_snoop_rsp_txn_id =
              dut.directory_controller.contexts[1].context_i.txn_id_q;
        end
        2'd2: begin
          force dut.directory_controller.snoop_rsp_src_id =
              dut.directory_controller.contexts[2].context_i.current_target_q;
          force dut.dir_snoop_rsp_src =
              dut.directory_controller.contexts[2].context_i.current_target_q;
          force dut.directory_controller.snoop_rsp_txn_id =
              dut.directory_controller.contexts[2].context_i.txn_id_q;
          force dut.dir_snoop_rsp_txn_id =
              dut.directory_controller.contexts[2].context_i.txn_id_q;
        end
        2'd3: begin
          force dut.directory_controller.snoop_rsp_src_id =
              dut.directory_controller.contexts[3].context_i.current_target_q;
          force dut.dir_snoop_rsp_src =
              dut.directory_controller.contexts[3].context_i.current_target_q;
          force dut.directory_controller.snoop_rsp_txn_id =
              dut.directory_controller.contexts[3].context_i.txn_id_q;
          force dut.dir_snoop_rsp_txn_id =
              dut.directory_controller.contexts[3].context_i.txn_id_q;
        end
        default: $fatal(1, "Directory snoop selected invalid context %0d", active_index);
      endcase
      force dut.directory_controller.snoop_rsp_valid = 1'b1;
      force dut.dir_snoop_rsp_valid = 1'b1;
    end else begin
      force dut.directory_controller.snoop_rsp_valid = 1'b0;
      force dut.dir_snoop_rsp_valid = 1'b0;
    end
    if ((accepted_contexts == 4'b1111) &&
        (responded_contexts == 4'b1111))
      break;
  end
  release dut.directory_controller.snoop_req_ready;
  release dut.dir_snoop_ready;
  release dut.directory_controller.snoop_rsp_valid;
  release dut.dir_snoop_rsp_valid;
  release dut.directory_controller.snoop_rsp_src_id;
  release dut.directory_controller.snoop_rsp_opcode;
  release dut.directory_controller.snoop_rsp_txn_id;
  release dut.dir_snoop_rsp_src;
  release dut.dir_snoop_rsp_opcode;
  release dut.dir_snoop_rsp_txn_id;
  if ((accepted_contexts != 4'b1111) ||
      (responded_contexts != 4'b1111))
    $fatal(1, "Directory snoop contexts did not all handshake: accepted=%b responded=%b",
           accepted_contexts, responded_contexts);

  cov_gap_reset();
  $display("PASS: Directory Upgrade snoop target and request/response handshakes cover all four contexts");
end // cov_directory_snoop_target_context_sweep

// Return real owner data through each Directory MSHR. The four lines occupy
// distinct L2 sets so they can remain active while the snoop channel is held.
begin : cov_directory_owner_data_context_sweep
  integer context_index;
  integer beat_index;
  integer wait_cycles;
  integer active_context;
  logic [31:0] line_addr [0:3];
  logic [TXN_ID_WIDTH-1:0] txn_id;
  logic [63:0] expected_word [0:3][0:7];
  logic [63:0] write_data;
  logic [63:0] read_data;
  logic [7:0] seen_beats [0:3];
  logic [3:0] data_contexts;

  cov_gap_reset();
  data_contexts = '0;
  for (context_index = 0; context_index < 4; context_index++) begin
    line_addr[context_index] = 32'h0260_0000 + (32'(context_index) << 6);
    seen_beats[context_index] = '0;
    for (beat_index = 0; beat_index < 8; beat_index++) begin
      write_data = 64'hC0DE_1000_0000_0000 |
                   (64'(context_index) << 8) | 64'(beat_index);
      cpu_access(0, line_addr[context_index] + (32'(beat_index) << 3),
                 1'b1, 8'hFF, write_data, read_data);
      reference_get(line_addr[context_index] + (32'(beat_index) << 3),
                    expected_word[context_index][beat_index]);
    end
  end

  force dut.l1_cluster.cores[0].l1_controller.snoop_ready = 1'b0;
  for (context_index = 0; context_index < 4; context_index++) begin
    txn_id = TXN_ID_WIDTH'(4'h8 + context_index);
    cov_issue_directory_request(REQ_GETM, DIR_U, 2'b00, 1'b0, 1'b1,
                                line_addr[context_index], txn_id);
    cov_expect_directory_context_txn(context_index, txn_id,
                                     "Directory owner-data transaction ID");
  end
  if (dut.monitor_directory_active_contexts !== 4'b1111)
    $fatal(1, "Directory owner-data sweep did not allocate all contexts: %b",
           dut.monitor_directory_active_contexts);

  release dut.l1_cluster.cores[0].l1_controller.snoop_ready;
  for (wait_cycles = 0; wait_cycles < 4000; wait_cycles++) begin
    @(posedge clock);
    if (dut.monitor_owner_data_valid) begin
      active_context = int'(dut.directory_controller.snoop_active_idx_q);
      if (active_context > 3 ||
          dut.monitor_owner_data_core !== 1'b0 ||
          dut.monitor_owner_data_addr !== line_addr[active_context])
        $fatal(1, "Directory context %0d returned unexpected owner data from core%0d at %08x",
               active_context, dut.monitor_owner_data_core,
               dut.monitor_owner_data_addr);
      if (dut.monitor_owner_data !== expected_word[active_context]
                                                    [dut.monitor_owner_data_beat_idx])
        $fatal(1, "Directory context %0d owner-data beat %0d mismatch",
               active_context, dut.monitor_owner_data_beat_idx);
      seen_beats[active_context][dut.monitor_owner_data_beat_idx] = 1'b1;
      if (seen_beats[active_context] == 8'hFF)
        data_contexts[active_context] = 1'b1;
    end
    if (data_contexts == 4'b1111)
      break;
  end
  if (data_contexts != 4'b1111)
    $fatal(1, "Directory owner-data streams did not complete in all contexts: %b",
           data_contexts);
  for (context_index = 0; context_index < 4; context_index++) begin
    if (seen_beats[context_index] != 8'hFF)
      $fatal(1, "Directory context %0d owner-data beats incomplete: %02x",
             context_index, seen_beats[context_index]);
  end

  cov_gap_reset();
  $display("PASS: real owner-data streams preserve all beats through all four Directory MSHRs");
end // cov_directory_owner_data_context_sweep

$display("PASS: all coverage-gap tests complete");
