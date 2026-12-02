  task automatic reset_l1_coverage_case;
    @(negedge clock);
    reset = 1'b1;
    tick();
    @(negedge clock);
    reset = 1'b0;
    #1;
    if (protocol_error || cpu_resp_valid || dir_req_valid || snoop_rsp_valid ||
        monitor_cpu_state != 0 || monitor_snoop_state != 0)
      $fatal(1, "L1 reset left a pending error or transaction");
    @(negedge clock);
  endtask

  task automatic test_cpu_bad_request_and_grant;
    reset_l1_coverage_case();
    cpu_req_valid = 1'b1;
    cpu_req_hit = 1'b1;
    cpu_req_write = 1'b0;
    cpu_req_line_state = MESI_I;
    #1;
    if (!cpu_req_ready) $fatal(1, "L1 did not accept malformed hit for validation");
    tick();
    @(negedge clock);
    cpu_req_valid = 1'b0;
    if (!protocol_error || monitor_cpu_state != 3'd6 || cpu_resp_valid || dir_req_valid)
      $fatal(1, "Hit in invalid MESI state produced a CPU or Directory transaction");

    reset_l1_coverage_case();
    cpu_req_valid = 1'b1;
    cpu_req_hit = 1'b0;
    tick();
    @(negedge clock);
    cpu_req_valid = 1'b0;
    dir_req_ready = 1'b1;
    tick();
    @(negedge clock);
    dir_req_ready = 1'b0;
    grant_valid = 1'b1;
    grant_opcode = GRANT_PUT_ACK;
    grant_txn_id = dir_req_txn_id;
    #1;
    if (!grant_ready) $fatal(1, "L1 did not accept matching PutAck for validation");
    tick();
    @(negedge clock);
    grant_valid = 1'b0;
    if (!protocol_error || monitor_cpu_state != 3'd6 ||
        cpu_resp_valid || cpu_meta_write_valid || grant_commit_valid)
      $fatal(1, "Primary miss accepted PutAck as a successful grant");
    $display("PASS: L1 invalid hit and PutAck fail closed");
  endtask

  task automatic test_snoop_no_data;
    reset_l1_coverage_case();
    for (int mode = 0; mode < 4; mode++) begin
      snoop_valid = 1'b1;
      snoop_opcode = (mode == 0 || mode == 3) ? SNOOP_READ : SNOOP_INVALIDATE;
      snoop_line_addr = 32'h5000_00C0;
      snoop_txn_id = TXN_ID_WIDTH'(mode + 9);
      snoop_tag_hit = mode == 0 || mode == 2;
      snoop_line_state = mode == 2 ? MESI_E : MESI_S;
      #1;
      if (!snoop_ready) $fatal(1, "L1 no-data snoop case did not accept the request");
      tick();
      @(negedge clock);
      snoop_valid = 1'b0;
      if (mode == 2) begin
        if (!snoop_line_rd_valid)
          $fatal(1, "Exclusive invalidate did not request an array read");
        snoop_line_rd_ready = 1'b1;
        snoop_line_rd_hit = 1'b0;
        tick();
        @(negedge clock);
        snoop_line_rd_ready = 1'b0;
        snoop_line_rd_hit = 1'b1;
      end
      if (!snoop_rsp_valid || snoop_rsp_has_data || snoop_meta_write_valid ||
          snoop_rsp_txn_id != snoop_txn_id || protocol_error ||
          snoop_rsp_opcode != ((mode == 0 || mode == 3) ? SNOOP_RSP_ACK : SNOOP_RSP_INV_ACK))
        $fatal(1, "L1 returned incorrect no-data snoop response for case %0d", mode);
      snoop_rsp_ready = 1'b1;
      tick();
      @(negedge clock);
      snoop_rsp_ready = 1'b0;
    end
    $display("PASS: L1 shared read, absent read/invalidate and stale exclusive invalidate ACK");
  endtask

  task automatic test_reset_while_cpu_stalled;
    for (int phase = 0; phase < 3; phase++) begin
      reset_l1_coverage_case();
      cpu_req_addr = 32'h5100_0008;
      cpu_req_valid = 1'b1;
      cpu_req_hit = phase == 2;
      cpu_req_write = phase == 2;
      cpu_req_line_state = phase == 2 ? MESI_E : MESI_I;
      #1;
      if (!cpu_req_ready) $fatal(1, "CPU reset scenario was not admitted");
      tick();
      @(negedge clock);
      cpu_req_valid = 1'b0;
      if (phase == 1) begin
        dir_req_ready = 1'b1;
        tick();
        @(negedge clock);
        dir_req_ready = 1'b0;
        grant_valid = 1'b1;
        grant_txn_id = dir_req_txn_id ^ TXN_ID_WIDTH'(1);
        grant_opcode = GRANT_DATA_E;
        #1;
      end
      repeat (2) begin
        if (cpu_resp_valid || protocol_error ||
            (phase == 0 && !dir_req_valid) ||
            (phase == 1 && (dir_req_valid || grant_ready)) ||
            (phase == 2 && (!cpu_meta_write_valid || cpu_meta_write_state != MESI_M)))
          $fatal(1, "CPU reset setup lost its pending transaction in phase %0d", phase);
        tick();
      end
      reset_l1_coverage_case();
      grant_valid = 1'b0;
      if (cpu_meta_write_valid || grant_commit_valid || !cpu_req_ready)
        $fatal(1, "CPU reset left pending state in phase %0d", phase);
    end
    $display("PASS: L1 reset cancels stalled CPU request, grant and metadata phases");
  endtask

  task automatic test_local_hits;
    for (int mode = 0; mode < 2; mode++) begin
      cpu_req_addr = 32'h5100_0008;
      cpu_req_valid = 1'b1;
      cpu_req_hit = 1'b1;
      cpu_req_write = mode == 1;
      cpu_req_line_state = mode == 1 ? MESI_M : MESI_S;
      #1;
      if (!cpu_req_ready) $fatal(1, "Local hit was not admitted");
      tick();
      @(negedge clock);
      cpu_req_valid = 1'b0;
      if (!cpu_resp_valid || cpu_resp_addr != cpu_req_addr || cpu_resp_write != cpu_req_write ||
          dir_req_valid || cpu_meta_write_valid || grant_commit_valid || protocol_error)
        $fatal(1, "Local hit did not complete without Directory or metadata traffic");
      cpu_resp_ready = 1'b1;
      tick();
      @(negedge clock);
      cpu_resp_ready = 1'b0;
    end
    $display("PASS: L1 local shared read and modified write hits");
  endtask
