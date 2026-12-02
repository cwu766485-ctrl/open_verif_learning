  typedef struct packed {
    directory_state_t state;
    logic [1:0] sharers;
    logic owner;
  } context_metadata_t;

  typedef enum logic [3:0] {
    NO_SNOOP, INVALIDATE_SHARER, INVALIDATE_OWNER, READ_OWNER_EARLY,
    READ_OWNER_LATE_FAULT, INVALIDATE_MISSING_OWNER, READ_OWNER_BAD_REPLY,
    INVALIDATE_OWNER_BAD_REPLY, INVALIDATE_SHARER_BAD_REPLY
  } context_snoop_t;

  typedef struct packed {
    request_opcode_t request_op;
    context_metadata_t initial_metadata;
    context_snoop_t snoop;
    logic transfer;
    context_metadata_t committed_metadata;
    grant_opcode_t grant;
    logic [3:0] fault;
  } context_case_t;

  task automatic accept_context_snoop(
    input context_case_t scenario, input logic source,
    input logic [31:0] addr, input logic [TXN_ID_WIDTH-1:0] txn
  );
    logic target;
    snoop_opcode_t op;
    for (int cycle = 0; cycle < 30 && !snoop_req_valid; cycle++) @(negedge clock);
    target = scenario.snoop inside {INVALIDATE_SHARER, INVALIDATE_SHARER_BAD_REPLY} ?
             !source : scenario.initial_metadata.owner;
    op = scenario.snoop inside {READ_OWNER_EARLY, READ_OWNER_LATE_FAULT, READ_OWNER_BAD_REPLY} ?
         SNOOP_READ : SNOOP_INVALIDATE;
    if (!snoop_req_valid || snoop_req_line_addr !== addr ||
        snoop_target_id !== target || snoop_req_txn_id !== txn || snoop_req_opcode !== op)
      $fatal(1, "Bank snoop metadata mismatch for request %0d", scenario.request_op);
    snoop_req_ready = 1'b1;
    @(posedge clock);
    @(negedge clock);
    snoop_req_ready = 1'b0;

    if (scenario.snoop inside {READ_OWNER_EARLY, READ_OWNER_LATE_FAULT}) begin
      owner_data_first_beat = 1'b1;
      @(posedge clock);
      @(negedge clock);
      owner_data_first_beat = 1'b0;
      if (!dir_write_valid || !snoop_data_to_l2)
        $fatal(1, "First owner beat did not advance the bank while retaining the data route");
      // The return source must match the in-flight snoop, even after early advance.
      snoop_rsp_valid = 1'b1;
      snoop_rsp_src_id = !target;
      snoop_rsp_txn_id = txn;
      snoop_rsp_opcode = SNOOP_RSP_DATA;
      #1;
      if (snoop_rsp_ready) $fatal(1, "Bank accepted an owner response from the wrong source");
      @(posedge clock);
      @(negedge clock);
    end

    snoop_rsp_valid = 1'b1;
    snoop_rsp_src_id = target;
    snoop_rsp_txn_id = txn;
    case (scenario.snoop)
      INVALIDATE_SHARER, INVALIDATE_MISSING_OWNER: snoop_rsp_opcode = SNOOP_RSP_INV_ACK;
      READ_OWNER_LATE_FAULT: snoop_rsp_opcode = SNOOP_RSP_ACK;
      READ_OWNER_BAD_REPLY, INVALIDATE_OWNER_BAD_REPLY: snoop_rsp_opcode = snoop_response_t'(3);
      default: snoop_rsp_opcode = SNOOP_RSP_DATA;
    endcase
    #1;
    if (!snoop_rsp_ready) $fatal(1, "Bank rejected the matching snoop response");
    @(posedge clock);
    @(negedge clock);
    snoop_rsp_valid = 1'b0;
  endtask

  task automatic park_refills(input int count, input logic [31:0] address,
                              input logic source, input logic [TXN_ID_WIDTH-1:0] txn);
    for (int ctx = 0; ctx < count; ctx++) begin
      send_request(address ^ (32'(ctx+1) << 6), source,
                   txn ^ TXN_ID_WIDTH'(ctx+1), DIR_I, 2'b00, 1'b0);
      for (int cycle = 0; cycle < 30 && !line_xfer_start_valid; cycle++) @(negedge clock);
      if (!line_xfer_start_valid || line_xfer_context_id != CTX_W'(ctx) ||
          line_xfer_kind != XFER_L2_REFILL || line_xfer_addr != (address ^ (32'(ctx+1) << 6)))
        $fatal(1, "Background refill did not occupy its expected Directory context");
      line_xfer_start_ready = 1'b1;
      @(posedge clock);
      @(negedge clock);
      line_xfer_start_ready = 1'b0;
    end
  endtask

  task automatic run_context_transaction(
    input context_case_t scenario, input logic source,
    input logic [31:0] addr, input logic [TXN_ID_WIDTH-1:0] txn, input int parked
  );
    logic [CTX_W-1:0] context_id;
    line_xfer_kind_t transfer_kind;
    logic [NUM_MSHRS-1:0] background;
    reset_bank();
    background = NUM_MSHRS'((1 << parked)-1);
    lookup_hit = 1'b0;
    park_refills(parked, addr, source, txn);
    lookup_hit = scenario.initial_metadata.state inside {DIR_S, DIR_U};
    send_request(addr, source, txn, scenario.initial_metadata.state,
                 scenario.initial_metadata.sharers, scenario.initial_metadata.owner,
                 scenario.request_op);
    #1;
    if (monitor_active_contexts != (background | (NUM_MSHRS'(1) << parked)))
      $fatal(1, "Permission transaction was allocated to the wrong Directory context");
    if (scenario.snoop != NO_SNOOP) accept_context_snoop(scenario, source, addr, txn);

    if (scenario.fault != 0) begin
      repeat (3) begin
        if (!protocol_error || protocol_error_code != scenario.fault ||
            line_xfer_start_valid || snoop_req_valid || grant_valid ||
            (scenario.snoop != READ_OWNER_LATE_FAULT && dir_write_valid))
          $fatal(1, "Bank fault mismatch for request %0d: got %0d expected %0d",
                 scenario.request_op, protocol_error_code, scenario.fault);
        @(posedge clock);
        @(negedge clock);
      end
      return;
    end

    if (scenario.transfer) begin
      transfer_kind = scenario.request_op == REQ_PUTM ? XFER_PUTM_TO_L2 : XFER_L2_REFILL;
      for (int cycle = 0; cycle < 30 && !line_xfer_start_valid; cycle++) @(negedge clock);
      context_id = line_xfer_context_id;
      if (!line_xfer_start_valid || dir_write_valid || line_xfer_kind !== transfer_kind ||
          line_xfer_addr !== addr || line_xfer_src_id !== source || line_xfer_txn_id !== txn ||
          context_id != CTX_W'(parked) || !monitor_active_contexts[context_id])
        $fatal(1, "Bank transfer route or payload mismatch for request %0d", scenario.request_op);
      line_xfer_start_ready = 1'b1;
      @(posedge clock);
      @(negedge clock);
      line_xfer_start_ready = 1'b0;
      complete_xfer(context_id);
    end
    for (int cycle = 0; cycle < 30 && !dir_write_valid; cycle++) @(negedge clock);
    if (!dir_write_valid || line_xfer_start_valid || snoop_req_valid ||
        dir_write_line_addr !== addr || dir_write_state !== scenario.committed_metadata.state ||
        dir_write_sharers !== scenario.committed_metadata.sharers ||
        dir_write_owner_id !== scenario.committed_metadata.owner)
      $fatal(1, "Bank directory commit mismatch for request %0d", scenario.request_op);
    dir_write_ready = 1'b1;
    @(posedge clock);
    @(negedge clock);
    dir_write_ready = 1'b0;
    for (int cycle = 0; cycle < 30 && !grant_valid; cycle++) @(negedge clock);
    if (!grant_valid || grant_line_addr !== addr || grant_dst_id !== source ||
        grant_txn_id !== txn || grant_opcode !== scenario.grant ||
        grant_has_data !== grant_contains_data(scenario.grant))
      $fatal(1, "Bank grant response mismatch for request %0d", scenario.request_op);
    grant_ready = 1'b1;
    @(posedge clock);
    @(negedge clock);
    grant_ready = 1'b0;
    grant_commit_valid = 1'b1;
    grant_commit_src_id = source;
    grant_commit_txn_id = txn ^ TXN_ID_WIDTH'(1);
    #1;
    if (grant_commit_ready) $fatal(1, "Bank accepted a grant commit with an unrelated ID");
    @(posedge clock);
    @(negedge clock);
    grant_commit_txn_id = txn;
    #1;
    if (!grant_commit_ready) $fatal(1, "Bank blocked a matching grant commit");
    @(posedge clock);
    @(negedge clock);
    grant_commit_valid = 1'b0;
    for (int cycle = 0; cycle < 8 && monitor_active_contexts != background; cycle++) @(negedge clock);
    if (protocol_error || monitor_active_contexts != background)
      $fatal(1, "Bank failed to retire the checked request %0d", scenario.request_op);
  endtask

  task automatic check_tagged_address_walk;
    for (int bit_index = 6; bit_index < 32; bit_index++) begin
      reset_bank();
      lookup_hit = 1'b0;
      line_xfer_start_ready = 1'b0;
      for (int ctx = 0; ctx < NUM_MSHRS; ctx++) begin
        // Distinct set indices let all four contexts retain an independent
        // copy of the upper address bit under test.
        ctx_addr[ctx] = (32'b1 << bit_index) ^ (32'(ctx) << 6);
        ctx_txn[ctx] = TXN_ID_WIDTH'(bit_index + ctx);
        ctx_src[ctx] = 1'(bit_index + ctx);
        ctx_seen[ctx] = 1'b0;
        ctx_written[ctx] = 1'b0;
        send_request(ctx_addr[ctx], ctx_src[ctx], ctx_txn[ctx], DIR_I, 2'b00, 1'b0);
      end
      if (monitor_active_contexts != '1 || protocol_error)
        $fatal(1, "Tagged address walk did not allocate four distinct contexts");
      line_xfer_start_ready = 1'b1;
      collect_xfers(NUM_MSHRS);
      @(negedge clock);
      line_xfer_start_ready = 1'b0;
      for (int ctx = NUM_MSHRS - 1; ctx >= 0; ctx--) complete_xfer(CTX_W'(ctx));
      accept_directory_writes(NUM_MSHRS);
      accept_grants(NUM_MSHRS);
      for (int cycle = 0; cycle < 8 && monitor_active_contexts != '0; cycle++) @(negedge clock);
      if (monitor_active_contexts != '0 || protocol_error)
        $fatal(1, "Tagged address walk left an active context or protocol error");
    end
    $display("PASS: Directory bank walks every line address bit through all four live contexts");
  endtask

  task automatic test_context_transactions;
    localparam context_metadata_t INVALID = '{DIR_I, 2'b00, 1'b0};
    localparam context_metadata_t SHARED_BOTH = '{DIR_S, 2'b11, 1'b0};
    localparam context_metadata_t SHARED_0 = '{DIR_S, 2'b01, 1'b0};
    localparam context_metadata_t SHARED_1 = '{DIR_S, 2'b10, 1'b0};
    localparam context_metadata_t OWNER_0 = '{DIR_U, 2'b00, 1'b0};
    localparam context_metadata_t OWNER_1 = '{DIR_U, 2'b00, 1'b1};
    // The cases run as core 0. The address walk separately uses both sources.
    localparam context_metadata_t MALFORMED = '{directory_state_t'(3), 2'b00, 1'b0};
    localparam context_metadata_t BAD_SHARERS = '{DIR_I, 2'b11, 1'b0};
    context_case_t cases [33] = '{
      '{REQ_GETS, SHARED_1, NO_SNOOP, 1, SHARED_BOTH, GRANT_DATA_S, 0},
      '{REQ_GETM, INVALID, NO_SNOOP, 1, OWNER_0, GRANT_DATA_M, 0},
      '{REQ_GETM, SHARED_0, NO_SNOOP, 1, OWNER_0, GRANT_DATA_M, 0},
      '{REQ_GETM, SHARED_BOTH, INVALIDATE_SHARER, 1, OWNER_0, GRANT_DATA_M, 0},
      '{REQ_GETM, OWNER_0, INVALIDATE_OWNER, 1, OWNER_0, GRANT_DATA_M, 0},
      '{REQ_GETM, OWNER_1, INVALIDATE_OWNER, 0, OWNER_0, GRANT_DATA_M, 0},
      '{REQ_GETM, OWNER_1, INVALIDATE_MISSING_OWNER, 1, OWNER_0, GRANT_DATA_M, 0},
      '{REQ_UPGRADE, SHARED_0, NO_SNOOP, 0, OWNER_0, GRANT_M, 0},
      '{REQ_UPGRADE, SHARED_BOTH, INVALIDATE_SHARER, 0, OWNER_0, GRANT_M, 0},
      '{REQ_UPGRADE, OWNER_0, NO_SNOOP, 0, OWNER_0, GRANT_M, 0},
      '{REQ_UPGRADE, OWNER_1, INVALIDATE_OWNER, 0, OWNER_0, GRANT_DATA_M, 0},
      '{REQ_PUTS, SHARED_BOTH, NO_SNOOP, 0, SHARED_1, GRANT_PUT_ACK, 0},
      '{REQ_PUTS, SHARED_0, NO_SNOOP, 0, INVALID, GRANT_PUT_ACK, 0},
      '{REQ_PUTS, INVALID, NO_SNOOP, 0, INVALID, GRANT_PUT_ACK, 0},
      '{REQ_PUTE, INVALID, NO_SNOOP, 0, INVALID, GRANT_PUT_ACK, 0},
      '{REQ_PUTM, OWNER_0, NO_SNOOP, 1, INVALID, GRANT_PUT_ACK, 0},
      '{REQ_GETS, OWNER_1, READ_OWNER_EARLY, 0, SHARED_BOTH, GRANT_DATA_S, 0},
      '{REQ_GETS, OWNER_1, READ_OWNER_LATE_FAULT, 0, INVALID, GRANT_DATA_S, 12},
      '{REQ_UPGRADE, SHARED_1, NO_SNOOP, 0, INVALID, GRANT_M, 3},
      '{REQ_UPGRADE, INVALID, NO_SNOOP, 0, INVALID, GRANT_M, 4},
      '{REQ_PUTS, SHARED_1, NO_SNOOP, 0, INVALID, GRANT_PUT_ACK, 5},
      '{REQ_PUTE, OWNER_1, NO_SNOOP, 0, INVALID, GRANT_PUT_ACK, 6},
      '{REQ_PUTM, OWNER_1, NO_SNOOP, 0, INVALID, GRANT_PUT_ACK, 7},
      '{REQ_GETS, BAD_SHARERS, NO_SNOOP, 0, INVALID, GRANT_DATA_E, 1},
      '{REQ_GETS, MALFORMED, NO_SNOOP, 0, INVALID, GRANT_DATA_S, 2},
      '{REQ_GETM, MALFORMED, NO_SNOOP, 0, INVALID, GRANT_DATA_M, 2},
      '{REQ_UPGRADE, MALFORMED, NO_SNOOP, 0, INVALID, GRANT_M, 2},
      '{request_opcode_t'(7), INVALID, NO_SNOOP, 0, INVALID, GRANT_M, 2},
      '{REQ_PUTS, OWNER_0, NO_SNOOP, 0, INVALID, GRANT_PUT_ACK, 5},
      '{REQ_PUTS, OWNER_1, NO_SNOOP, 0, INVALID, GRANT_PUT_ACK, 5},
      '{REQ_GETS, OWNER_1, READ_OWNER_BAD_REPLY, 0, INVALID, GRANT_DATA_S, 8},
      '{REQ_GETM, OWNER_1, INVALIDATE_OWNER_BAD_REPLY, 0, INVALID, GRANT_DATA_M, 10},
      '{REQ_UPGRADE, SHARED_BOTH, INVALIDATE_SHARER_BAD_REPLY, 0, INVALID, GRANT_M, 11}
    };
    line_xfer_start_ready = 1'b0;
    snoop_req_ready = 1'b0;
    dir_write_ready = 1'b0;
    grant_ready = 1'b0;
    for (int context_idx = 0; context_idx < NUM_MSHRS; context_idx++)
      foreach (cases[i])
        run_context_transaction(cases[i], 1'b0, 32'hf0f0_0000 + 32'(i)*64,
                                TXN_ID_WIDTH'(i), context_idx);
    $display("PASS: Directory bank checks permission and fault routing in all four contexts");

    $display("PASS: Directory bank checks permission transactions and owner forwarding");
    check_tagged_address_walk();
    reset_bank();
    lookup_hit = 1'b0;
  endtask
