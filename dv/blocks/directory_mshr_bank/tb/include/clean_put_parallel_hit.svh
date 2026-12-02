    begin : clean_put_parallel_hit
      localparam logic [31:0] PUT_ADDR = 32'h0000_B000;
      localparam logic [31:0] HIT_ADDR = PUT_ADDR + 32'h8000;
      localparam logic [TXN_ID_WIDTH-1:0] PUT_ID = 4'h6, HIT_ID = 4'h7;

      reset_bank();
      dir_write_ready = 1'b0;
      grant_ready = 1'b0;
      line_xfer_start_ready = 1'b0;
      req_opcode = REQ_PUTE;
      req_valid = 1'b1;
      req_src_id = 1'b0;
      req_txn_id = PUT_ID;
      req_line_addr = PUT_ADDR;
      lookup_dir_state = DIR_U;
      lookup_owner_id = 1'b0;
      lookup_sharers = '0;
      lookup_hit = 1'b1;
      @(posedge clock);
      if (!req_ready) $fatal(1, "Clean Put was not allocated");
      @(negedge clock);

      req_opcode = REQ_GETS;
      req_src_id = 1'b1;
      req_txn_id = HIT_ID;
      req_line_addr = HIT_ADDR;
      lookup_dir_state = DIR_I;
      lookup_hit = 1'b0;
      repeat (2) begin
        @(posedge clock);
        if (req_ready || !dir_write_valid)
          $fatal(1, "Same-set miss bypassed an active clean Put");
      end
      @(negedge clock);
      lookup_hit = 1'b1;
      @(posedge clock);
      if (!req_ready || !dir_write_valid || dir_write_line_addr != PUT_ADDR)
        $fatal(1, "Same-set hit did not bypass a stalled clean Put");
      @(negedge clock);
      req_valid = 1'b0;
      lookup_hit = 1'b0;
      if (!line_xfer_start_valid || line_xfer_addr != HIT_ADDR ||
          line_xfer_txn_id != HIT_ID || line_xfer_context_id != CTX_W'(1) ||
          line_xfer_kind != XFER_L2_REFILL || !line_xfer_src_id)
        $fatal(1, "Clean Put bypass routed the new refill to the wrong context");
      line_xfer_start_ready = 1'b1;
      @(posedge clock);
      @(negedge clock);
      line_xfer_start_ready = 1'b0;
      complete_xfer(CTX_W'(1));

      // The hit can now commit, but it must stay behind the offered clean Put.
      if (!dir_write_valid || dir_write_line_addr != PUT_ADDR || dir_write_state != DIR_I ||
          dir_write_sharers != 0 || dir_write_owner_id != 0)
        $fatal(1, "Parallel hit disturbed the held clean Put metadata");
      dir_write_ready = 1'b1;
      @(posedge clock);
      @(negedge clock);
      dir_write_ready = 1'b0;
      if (!grant_valid || grant_opcode != GRANT_PUT_ACK || grant_has_data ||
          grant_txn_id != PUT_ID || grant_dst_id != 0)
        $fatal(1, "Retiring clean Put did not return PutAck to the original source");
      grant_ready = 1'b1;
      @(posedge clock);
      @(negedge clock);
      grant_ready = 1'b0;
      grant_commit_src_id = 1'b0;
      grant_commit_txn_id = PUT_ID;
      grant_commit_valid = 1'b1;
      @(posedge clock);
      if (!grant_commit_ready) $fatal(1, "Clean Put commit did not retire");
      @(negedge clock);
      grant_commit_valid = 1'b0;
      ctx_addr[1] = HIT_ADDR;
      ctx_txn[1] = HIT_ID;
      ctx_src[1] = 1'b1;
      ctx_written[1] = 1'b0;
      accept_directory_writes(1);
      accept_grants(1);
      if (protocol_error || monitor_active_contexts != 0)
        $fatal(1, "Same-set hit and clean Put left an active context or error");
      $display("PASS: Directory clean Put allows same-set hit, serializes miss and preserves commit order");
    end
