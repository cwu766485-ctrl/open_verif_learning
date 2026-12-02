  task automatic reset_directory_case;
    @(negedge clock);
    reset = 1'b1;
    tick();
    @(negedge clock);
    reset = 1'b0;
    #1;
    if (!req_ready || protocol_error || protocol_error_code != 0 ||
        grant_valid || snoop_req_valid || dir_write_valid || line_xfer_start_valid)
      $fatal(1, "Directory reset left error or pending outputs");
  endtask

  task automatic test_directory_retirements;
    issue_req(1, REQ_UPGRADE, 32'h3000_0010, 4'h1, DIR_S, 2'b10, 0);
    if (snoop_req_valid || line_xfer_start_valid)
      $fatal(1, "Sole-sharer Upgrade should commit without snoop or refill");
    finish_commit(DIR_U, 0, 1);
    finish_grant(4'h1, GRANT_M, 0, 1);

    issue_req(1, REQ_GETM, 32'h3000_0010, 4'h2, DIR_U, 0, 1);
    finish_snoop(1, SNOOP_INVALIDATE, 4'h2, SNOOP_RSP_DATA, 1);
    finish_xfer(4'h2, 32'h3000_0000, XFER_L2_REFILL);
    finish_commit(DIR_U, 0, 1);
    finish_grant(4'h2, GRANT_DATA_M, 1, 1);

    // Duplicate clean Puts after retirement return PutAck without transferring data.
    issue_req(0, REQ_PUTS, 32'h3000_0000, 4'h3, DIR_I, 0, 0);
    finish_commit(DIR_I, 0, 0);
    finish_grant(4'h3, GRANT_PUT_ACK, 0, 0);
    issue_req(1, REQ_PUTE, 32'h3000_0000, 4'h4, DIR_I, 0, 0);
    finish_commit(DIR_I, 0, 0);
    finish_grant(4'h4, GRANT_PUT_ACK, 0, 1);
    if (protocol_error) $fatal(1, "Legal Directory retirement raised an error");
    $display("PASS: Directory self-owner refill, sole-sharer Upgrade and clean Put retirement");
  endtask

  task automatic expect_directory_fail_stop(input logic [3:0] reason);
    #1;
    repeat (3) begin
      if (!protocol_error || protocol_error_code != reason || req_ready ||
          snoop_req_valid || line_xfer_start_valid || dir_write_valid || grant_valid)
        $fatal(1, "Directory expected sticky fault %0d, got %0d with pending outputs", reason, protocol_error_code);
      tick();
    end
    reset_directory_case();
  endtask

  task automatic test_directory_faults;
    typedef struct packed {
      request_opcode_t op;
      directory_state_t state;
      logic [1:0] sharers;
      logic owner;
      logic [3:0] error_code;
    } fault_case_t;
    fault_case_t cases [12] = '{
      '{REQ_GETS, DIR_I, 2'b01, 0, 1},
      '{REQ_GETS, DIR_S, 2'b00, 0, 1},
      '{REQ_GETS, DIR_U, 2'b01, 1, 1},
      '{REQ_GETS, directory_state_t'(3), 2'b00, 0, 2},
      '{REQ_GETM, directory_state_t'(3), 2'b00, 0, 2},
      '{REQ_UPGRADE, directory_state_t'(3), 2'b00, 0, 2},
      '{request_opcode_t'(7), DIR_I, 2'b00, 0, 2},
      '{REQ_UPGRADE, DIR_S, 2'b10, 0, 3},
      '{REQ_PUTS, DIR_S, 2'b10, 0, 5},
      '{REQ_PUTS, DIR_U, 2'b00, 0, 5},
      '{REQ_PUTE, DIR_S, 2'b01, 0, 6},
      '{REQ_PUTM, DIR_U, 2'b00, 1, 7}
    };
    foreach (cases[i]) begin
      issue_req(0, cases[i].op, 32'h3000_0000, TXN_ID_WIDTH'(i),
                cases[i].state, cases[i].sharers, cases[i].owner);
      expect_directory_fail_stop(cases[i].error_code);
    end
    issue_req(0, REQ_PUTS, 32'h3000_0000, 4'h1, DIR_U, 0, 1);
    expect_directory_fail_stop(5);
    issue_req(1, REQ_GETS, 32'h3000_0000, 4'h2, DIR_U, 0, 0);
    finish_snoop(0, SNOOP_READ, 4'h2, snoop_response_t'(3), 1);
    expect_directory_fail_stop(8);
    issue_req(1, REQ_GETM, 32'h3000_0000, 4'h3, DIR_U, 0, 0);
    finish_snoop(0, SNOOP_INVALIDATE, 4'h3, snoop_response_t'(3), 1);
    expect_directory_fail_stop(10);
    issue_req(1, REQ_UPGRADE, 32'h3000_0000, 4'h4, DIR_S, 2'b11, 0);
    finish_snoop(0, SNOOP_INVALIDATE, 4'h4, SNOOP_RSP_DATA, 0);
    expect_directory_fail_stop(11);
    $display("PASS: Directory malformed metadata, requests and snoop responses fail closed");
  endtask

  task automatic test_late_owner_response(input snoop_response_t response);
    localparam logic [TXN_ID_WIDTH-1:0] TXN = 4'hA;
    issue_req(1, REQ_GETS, 32'h3000_0000, TXN, DIR_U, 0, 0);
    if (!snoop_req_valid || snoop_req_opcode != SNOOP_READ || snoop_target_id != 0 ||
        snoop_req_txn_id != TXN || !snoop_data_to_l2)
      $fatal(1, "Late-response setup did not issue the owner SnoopRead");
    snoop_req_ready = 1'b1;
    tick();
    @(negedge clock);
    snoop_req_ready = 1'b0;
    owner_data_first_beat = 1'b1;
    tick();
    @(negedge clock);
    owner_data_first_beat = 1'b0;
    finish_commit(DIR_S, 2'b11, 0);
    if (!grant_valid || grant_opcode != GRANT_DATA_S || grant_dst_id != 1 ||
        grant_txn_id != TXN || !grant_has_data || !snoop_data_to_l2)
      $fatal(1, "Early owner beat did not produce the expected shared grant");
    grant_ready = 1'b1;
    tick();
    @(negedge clock);
    grant_ready = 1'b0;
    grant_commit_valid = 1'b1;
    grant_commit_txn_id = TXN;
    snoop_rsp_valid = 1'b1;
    snoop_rsp_opcode = response;
    snoop_rsp_src_id = 1'b1;
    snoop_rsp_txn_id = TXN;
    #1;
    if (grant_commit_ready || snoop_rsp_ready || req_ready)
      $fatal(1, "Wrong source retired a late owner response or unblocked commit");
    tick();
    @(negedge clock);
    snoop_rsp_src_id = 1'b0;
    #1;
    if (!snoop_rsp_ready || grant_commit_ready)
      $fatal(1, "Matching late response must accept before requester commit");
    tick();
    @(negedge clock);
    snoop_rsp_valid = 1'b0;
    #1;
    if ((response == SNOOP_RSP_DATA && (protocol_error || !grant_commit_ready)) ||
        (response != SNOOP_RSP_DATA && (!protocol_error || protocol_error_code != 12)))
      $fatal(1, "Late response outcome did not match its opcode");
    if (response == SNOOP_RSP_DATA) begin
      tick();
      if (snoop_data_to_l2) $fatal(1, "Retired owner continued to drive the L2 route");
    end
    @(negedge clock);
    grant_commit_valid = 1'b0;
    reset_directory_case();
    $display("PASS: Directory late owner response checked opcode=%0d", response);
  endtask
