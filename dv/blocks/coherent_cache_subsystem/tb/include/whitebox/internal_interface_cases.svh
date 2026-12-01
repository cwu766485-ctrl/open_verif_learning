// whitebox/internal_interface_cases.svh
// 11 whitebox scenarios.

 // cov_core1_secondary_snoop_txn_id

// Exercise the SEC_SEND no-handshake branch with a white-box state deposit.
begin : cov_sec_send_backpressure
  cov_gap_reset();
  @(negedge clock);
  dut.l1_cluster.cores[0].sec_state_q = 3'd1;
  force dut.dir_req_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].sec_state_q != 3'd1)
    $fatal(1, "SEC_SEND advanced without a directory request handshake");
  reset = 1'b1;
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
  force dut.snoop_rsp_ready_core[0] = 1'b0;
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
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd1 ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q !== SNOOP_RSP_ACK ||
      dut.snoop_data_valid_core[0])
    $fatal(1, "snoop tag miss did not produce a no-data ACK state=%0d opcode=%0d data_valid=%b",
           dut.l1_cluster.cores[0].l1_controller.snoop_state_q,
           dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q,
           dut.snoop_data_valid_core[0]);
  release dut.snoop_rsp_ready_core[0];
  cov_gap_reset();
  $display("PASS: MesiL1Controller snoop tag miss (374-377) covered");
end

// Exercise the L1 data-snoop path where no metadata transition is required,
// plus a backpressured metadata write.
begin : cov_l1_snoop_no_change
  cov_gap_reset();
  @(negedge clock);
  dut.l1_cluster.cores[0].l1_controller.snoop_state_q = 3'd3; // SEND_DATA
  dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q = SNOOP_RSP_DATA;
  dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_count_q = 3'd7;
  force dut.l1_cluster.cores[0].l1_controller.snoop_expected_beat_q = 3'd7;
  force dut.l1_cluster.cores[0].l1_controller.snoop_state_change_q = 1'b0;
  force dut.l1_cluster.cores[0].l1_controller.snoop_data_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_data_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_array_last = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_array_beat_idx = 3'd7;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_count_q;
  release dut.l1_cluster.cores[0].l1_controller.snoop_expected_beat_q;
  release dut.l1_cluster.cores[0].l1_controller.snoop_state_change_q;
  release dut.l1_cluster.cores[0].l1_controller.snoop_data_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_data_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_array_last;
  release dut.l1_cluster.cores[0].l1_controller.snoop_array_beat_idx;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q !== 3'd0 ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q !== SNOOP_RSP_DATA ||
      !dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q ||
      dut.l1_cluster.cores[0].l1_controller.snoop_state_change_q ||
      dut.l1_cluster.cores[0].l1_controller.snoop_meta_pending_q ||
      dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "no-change owner-data completion state=%0d opcode=%0d has_data=%b change=%b meta_pending=%b error=%b",
           dut.l1_cluster.cores[0].l1_controller.snoop_state_q,
           dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q,
           dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q,
           dut.l1_cluster.cores[0].l1_controller.snoop_state_change_q,
           dut.l1_cluster.cores[0].l1_controller.snoop_meta_pending_q,
           dut.l1_cluster.cores[0].l1_controller.protocol_error);
  reset = 1'b1;
  cov_gap_reset();

  @(negedge clock);
  dut.l1_cluster.cores[0].l1_controller.snoop_state_q = 3'd4; // META_WRITE
  force dut.l1_cluster.cores[0].l1_controller.snoop_meta_write_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_meta_write_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_meta_write_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_meta_write_ready;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q !== 3'd4)
    $fatal(1, "backpressured SNP_META_WRITE advanced, state=%0d",
           dut.l1_cluster.cores[0].l1_controller.snoop_state_q);
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: L1 snoop no-change completion and metadata backpressure branches");
end

// Cover the inactive outcomes of replacement and secondary-miss wait states.
begin : cov_secondary_and_replacement_waits
  integer sw_case;
  cov_gap_reset();
  @(negedge clock);
  dut.l1_cluster.cores[0].replace_state_q = 4'd1; // REPLACE_CHECK
  force dut.l1_cluster.cores[0].request_needs_replace = 1'b0;
  force dut.l1_cluster.cores[0].hit_under_miss_accept = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].request_needs_replace;
  release dut.l1_cluster.cores[0].hit_under_miss_accept;
  if (dut.l1_cluster.cores[0].replace_state_q !== 4'd9)
    $fatal(1, "REPLACE_CHECK without a victim did not advance to REPLAY, state=%0d",
           dut.l1_cluster.cores[0].replace_state_q);
  cov_gap_reset();

  for (sw_case = 0; sw_case < 3; sw_case++) begin
    @(negedge clock);
    case (sw_case)
      0: begin
        dut.l1_cluster.cores[0].sec_state_q = 3'd3; // SEC_REFILL
        force dut.grant_data_valid_core[0] = 1'b0;
      end
      1: begin
        dut.l1_cluster.cores[0].sec_state_q = 3'd4; // SEC_META
        force dut.l1_cluster.cores[0].sec_meta_offer = 1'b0;
      end
      2: begin
        dut.l1_cluster.cores[0].sec_state_q = 3'd5; // SEC_COMMIT
        force dut.l1_cluster.cores[0].sec_commit_offer = 1'b0;
      end
    endcase
    @(posedge clock);
    @(negedge clock);
    if (dut.l1_cluster.cores[0].sec_state_q !== (3'd3 + 3'(sw_case)))
      $fatal(1, "secondary wait state advanced unexpectedly case=%0d state=%0d",
             sw_case, dut.l1_cluster.cores[0].sec_state_q);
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
  dut.l1_cluster.cores[0].sec_state_q = 3'd3;
  force dut.l1_cluster.cores[0].sec_addr_q = 32'h02C0_0000;
  force dut.l1_cluster.cores[0].sec_txn_q = 4'h5;
  force dut.l1_cluster.cores[0].sec_refill_active = 1'b1;
  force dut.grant_data_valid_core[0] = 1'b1;
  force dut.l1_cluster.cores[0].array_refill_ready = 1'b1;
  force dut.grant_data_beat_idx_core[0] = 3'd1;
  force dut.grant_data_last_core[0] = 1'b1;
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].sec_state_q !== 3'd4 ||
      dut.l1_cluster.cores[0].sec_resp_valid_q)
    $fatal(1, "off-word refill beat did not wait for the requested word state=%0d response=%b",
           dut.l1_cluster.cores[0].sec_state_q,
           dut.l1_cluster.cores[0].sec_resp_valid_q);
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
  dut.shared_line_engine.engine_state_q = 5'd4; // VICTIM_WRITE_WAIT_RSP
  force dut.shared_line_engine.mem_wr_rsp_valid = 1'b0;
  force dut.shared_line_engine.mem_wr_rsp_ready = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.mem_wr_rsp_valid;
  release dut.shared_line_engine.mem_wr_rsp_ready;
  if (dut.shared_line_engine.engine_state_q !== 5'd4 ||
      dut.memory_adapter_protocol_error || dut.memory_adapter_error)
    $fatal(1, "write response wait branch state=%0d protocol_error=%b memory_error=%b",
           dut.shared_line_engine.engine_state_q,
           dut.memory_adapter_protocol_error, dut.memory_adapter_error);
  reset = 1'b1;
  cov_gap_reset();

  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd10; // GRANT_READ
  force dut.shared_line_engine.l2_line_rd_valid = 1'b0;
  force dut.shared_line_engine.l2_line_rd_ready = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  if (dut.shared_line_engine.engine_state_q !== 5'd10 ||
      dut.memory_adapter_protocol_error || dut.memory_adapter_error)
    $fatal(1, "grant read wait branch state=%0d protocol_error=%b memory_error=%b",
           dut.shared_line_engine.engine_state_q,
           dut.memory_adapter_protocol_error, dut.memory_adapter_error);
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: SharedLineEngine write-response and grant-read wait outcomes");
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
end // cov_l1_snoop_and_array_branch_closure

// ============================================================
// 37. SharedLineEngine valid/ready wait branches
// ============================================================
begin : cov_shared_line_engine_handshake_waits
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd5; // VICTIM_MARK_CLEAN
  force dut.shared_line_engine.l2_mark_clean_valid = 1'b1;
  force dut.shared_line_engine.l2_mark_clean_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_mark_clean_valid;
  release dut.shared_line_engine.l2_mark_clean_ready;
  if (dut.shared_line_engine.engine_state_q !== 5'd5 ||
      dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "SharedLineEngine did not wait for mark-clean acceptance");

  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd9; // XFER_DONE
  force dut.shared_line_engine.dir_xfer_done_valid = 1'b1;
  force dut.shared_line_engine.dir_xfer_done_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_xfer_done_valid;
  release dut.shared_line_engine.dir_xfer_done_ready;
  if (dut.shared_line_engine.engine_state_q !== 5'd9 ||
      dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "SharedLineEngine did not wait for transfer-done acceptance");
  cov_gap_reset();
  $display("PASS: SharedLineEngine mark-clean and transfer-done backpressure branches");
end
