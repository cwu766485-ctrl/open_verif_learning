// fault_injection/protocol_error_cases.svh
// 23 fault injection scenarios.

 // cov_snp_meta_write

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
  logic [3:0] expected_replace_state;

  for (rc_cycle = 0; rc_cycle < 4; rc_cycle++) begin : rc_cases
    cov_gap_reset();
    case (rc_cycle)
      0, 1: expected_replace_state = 4'd11; // REPLACE_EARLY_INV
      2: expected_replace_state = 4'd2;     // REPLACE_SEND_PUT
      default: expected_replace_state = 4'd10; // REPLACE_ERROR
    endcase
    @(negedge clock);
    // Deposit the dead REPLACE_CHECK value so its clocked branch can update it.
    dut.l1_cluster.cores[0].replace_state_q = 4'd1;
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
    release dut.l1_cluster.cores[0].lookup_hit;
    release dut.l1_cluster.replace_valid[0];
    release dut.l1_cluster.cores[0].replace_state_int;
    if (dut.l1_cluster.cores[0].replace_state_q !== expected_replace_state ||
        dut.l1_cluster.cores[0].replace_protocol_error_q !== (rc_cycle == 3))
      $fatal(1, "REPLACE_CHECK victim state=%0d error=%b case=%0d expected_state=%0d",
             dut.l1_cluster.cores[0].replace_state_q,
             dut.l1_cluster.cores[0].replace_protocol_error_q,
             rc_cycle, expected_replace_state);
    cov_gap_reset();
  end
  $display("PASS: DualL1MesiCluster REPLACE_CHECK force-injection covered (all 4 inner cases)");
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
  if (!dut.l1_cluster.cores[0].l1_controller.protocol_error ||
      dut.l1_cluster.cores[0].controller_cpu_state != 3'd6)
    $fatal(1, "MESI_I reported as a hit did not enter the checked CPU_ERROR state");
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
  if (!dut.l1_cluster.cores[0].replace_protocol_error_q ||
      dut.l1_cluster.cores[0].replace_state_q != 4'd10)
    $fatal(1, "invalid replacement victim did not enter REPLACE_ERROR");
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
  logic [3:0] expected_replace_wait_state;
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
        expected_replace_wait_state = 4'd3; // WAIT_XFER
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
      end
      1: begin
        expected_replace_wait_state = 4'd4; // READ_REQ
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
        force dut.l1_cluster.cores[0].evict_line_rd_ready = 1'b0;
      end
      2: begin
        expected_replace_wait_state = 4'd7; // WAIT_COMMIT
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
      end
      3: begin
        expected_replace_wait_state = 4'd8; // INVALIDATE
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
        force dut.l1_cluster.cores[0].array_cpu_meta_write_valid = 1'b0;
        force dut.l1_cluster.cores[0].array_cpu_meta_write_ready = 1'b0;
      end
      4: begin
        expected_replace_wait_state = 4'd9; // REPLAY
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
        force dut.l1_cluster.cores[0].ctrl_cpu_req_valid = 1'b0;
        force dut.l1_cluster.cores[0].ctrl_cpu_req_ready = 1'b0;
      end
    endcase
    @(posedge clock);
    @(negedge clock);
    if (dut.l1_cluster.cores[0].replace_state_q !== expected_replace_wait_state)
      $fatal(1, "replacement wait state advanced case=%0d state=%0d expected=%0d",
             rdb_case, dut.l1_cluster.cores[0].replace_state_q,
             expected_replace_wait_state);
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
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "unexpected write response did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine unexpected write rsp");

  // ENGINE_GRANT_READ: an accepted L2 miss is a protocol error (348, 353-354).
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd10; // ENGINE_GRANT_READ
  force dut.shared_line_engine.l2_line_rd_valid     = 1'b1;
  force dut.shared_line_engine.l2_line_rd_ready     = 1'b1;
  force dut.shared_line_engine.l2_line_rd_hit       = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  release dut.shared_line_engine.l2_line_rd_hit;
  if (!dut.shared_line_engine.memory_adapter_protocol_error ||
      dut.shared_line_engine.engine_state_q !== 5'd15)
    $fatal(1, "SharedLineEngine grant-read miss state=%0d protocol_error=%b",
           dut.shared_line_engine.engine_state_q,
           dut.shared_line_engine.memory_adapter_protocol_error);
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
  dut.shared_line_engine.engine_state_q = 5'd0;
  force dut.shared_line_engine.dir_xfer_start_valid     = 1'b1;
  force dut.shared_line_engine.dir_xfer_start_ready     = 1'b1;
  force dut.dir_xfer_kind                              = 2'd3; // invalid
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_xfer_start_valid;
  release dut.shared_line_engine.dir_xfer_start_ready;
  release dut.dir_xfer_kind;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "invalid transfer kind did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine invalid xfer_kind");

  // ENGINE_VICTIM_WRITE_STREAM beat error (232-235)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd3; // VICTIM_WRITE_STREAM
  force dut.shared_line_engine.victim_expected_beat_q = 3'd1;
  force dut.shared_line_engine.mem_wr_data_valid    = 1'b1;
  force dut.shared_line_engine.mem_wr_data_ready    = 1'b1;
  force dut.shared_line_engine.mem_wr_data_beat_idx = 3'd3;
  force dut.shared_line_engine.mem_wr_data_last     = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.victim_expected_beat_q;
  release dut.shared_line_engine.mem_wr_data_valid;
  release dut.shared_line_engine.mem_wr_data_ready;
  release dut.shared_line_engine.mem_wr_data_beat_idx;
  release dut.shared_line_engine.mem_wr_data_last;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "victim write beat mismatch did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim write beat error");

  // ENGINE_VICTIM_WRITE_WAIT_RSP wrong txn ID (246-248)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd4; // VICTIM_WRITE_WAIT_RSP
  force dut.shared_line_engine.engine_txn_q   = 4'd5;
  force dut.shared_line_engine.mem_wr_rsp_valid  = 1'b1;
  force dut.shared_line_engine.mem_wr_rsp_ready  = 1'b1;
  force mem_wr_rsp_txn_id = 4'hC; // wrong
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_txn_q;
  release dut.shared_line_engine.mem_wr_rsp_valid;
  release dut.shared_line_engine.mem_wr_rsp_ready;
  release mem_wr_rsp_txn_id;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "wrong write response transaction ID did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim write rsp wrong txn ID");

  // ENGINE_VICTIM_SNOOP_WAIT snoop data beat error (276-280)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd13; // VICTIM_SNOOP_WAIT
  force dut.shared_line_engine.mem_expected_beat_q      = 3'd1;
  force dut.shared_line_engine.victim_snoop_data_to_l2  = 1'b1;
  force dut.shared_line_engine.l2_line_wr_valid         = 1'b1;
  force dut.shared_line_engine.l2_line_wr_ready         = 1'b1;
  force dut.shared_line_engine.l2_line_wr_beat_idx      = 3'd3;
  force dut.shared_line_engine.l2_line_wr_last          = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.mem_expected_beat_q;
  release dut.shared_line_engine.victim_snoop_data_to_l2;
  release dut.shared_line_engine.l2_line_wr_valid;
  release dut.shared_line_engine.l2_line_wr_ready;
  release dut.shared_line_engine.l2_line_wr_beat_idx;
  release dut.shared_line_engine.l2_line_wr_last;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "victim snoop data beat mismatch did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim snoop beat error");

  // ENGINE_PUTM_STREAM L2 write beat error (331-334)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd7; // PUTM_STREAM
  force dut.shared_line_engine.mem_expected_beat_q = 3'd1;
  force dut.shared_line_engine.l2_line_wr_valid    = 1'b1;
  force dut.shared_line_engine.l2_line_wr_ready    = 1'b1;
  force dut.shared_line_engine.l2_line_wr_beat_idx = 3'd3;
  force dut.shared_line_engine.l2_line_wr_last     = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.mem_expected_beat_q;
  release dut.shared_line_engine.l2_line_wr_valid;
  release dut.shared_line_engine.l2_line_wr_ready;
  release dut.shared_line_engine.l2_line_wr_beat_idx;
  release dut.shared_line_engine.l2_line_wr_last;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "PutM stream beat mismatch did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine PUTM stream beat error");

  $display("PASS: all SharedLineEngine error paths covered");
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
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 line write without a hit or free entry did not report error");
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
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 line-write beat/last mismatch did not report error");
  cov_gap_reset();
  $display("PASS: SharedL2DirectoryArray protocol errors covered");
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
  begin : cov_protocol_error_post_reset_recovery
    logic [63:0] rec_wr_ignored;
    logic [63:0] rec_val;
    cpu_access(1, 32'h0C40_0010, 1'b1, 8'hFF, 64'h55AA_CC33_DEAD_BEEF, rec_wr_ignored);
    cpu_access(0, 32'h0C40_0010, 1'b0, 8'h00, 64'h0, rec_val);
    if (rec_val !== 64'h55AA_CC33_DEAD_BEEF ||
        mmio_protocol_error || (|l1_controller_protocol_error) ||
        (|l1_array_protocol_error) || directory_protocol_error ||
        l2_protocol_error || memory_adapter_protocol_error)
      $fatal(1, "post-protocol-error reset recovery failed: data=%016x err=%b%b%b%b%b%b",
             rec_val, mmio_protocol_error, |l1_controller_protocol_error,
             |l1_array_protocol_error, directory_protocol_error,
             l2_protocol_error, memory_adapter_protocol_error);
  end
  $display("PASS: L1 snoop ACK/race, invalid store, E-to-M store, and metadata error paths");
end
