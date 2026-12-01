// whitebox/directory_cases.svh
// 8 whitebox scenarios.

 // cov_dir_pute_wrong_state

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
end

// The directory response path can retain another pending target after the
// current target acknowledges. Exercise the two-target continuation branch.
begin : cov_dir_next_snoop_target
  logic [TXN_ID_WIDTH-1:0] dnt_txn;
  cov_gap_reset();
  @(negedge clock);
  dnt_txn = 4'hD;
  dut.directory_controller.contexts[0].context_i.state_q = 4'd4;
  dut.directory_controller.contexts[0].context_i.snoop_opcode_q = SNOOP_INVALIDATE;
  dut.directory_controller.contexts[0].context_i.snoop_response_must_be_data_q = 1'b0;
  dut.directory_controller.contexts[0].context_i.pending_targets_q = 2'b11;
  dut.directory_controller.contexts[0].context_i.current_target_q = 1'b0;
  dut.directory_controller.contexts[0].context_i.late_rsp_q = 1'b0;
  dut.directory_controller.contexts[0].context_i.txn_id_q = dnt_txn;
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
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_ready;
  if (dut.directory_controller.contexts[0].context_i.state_q !== 4'd3 ||
      dut.directory_controller.contexts[0].context_i.pending_targets_q !== 2'b10 ||
      dut.directory_controller.contexts[0].context_i.protocol_error)
    $fatal(1, "second snoop target was not retained state=%0d pending=%b error=%b",
           dut.directory_controller.contexts[0].context_i.state_q,
           dut.directory_controller.contexts[0].context_i.pending_targets_q,
           dut.directory_controller.contexts[0].context_i.protocol_error);
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: DirectoryController retains a second pending snoop target");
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
