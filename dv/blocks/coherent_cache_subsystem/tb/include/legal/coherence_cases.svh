// legal/coherence_cases.svh
// 9 legal scenarios.

// Natural subsystem traffic and data/address variation through CPU ports.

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
end
