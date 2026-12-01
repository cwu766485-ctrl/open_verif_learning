    begin : owner_retry
      logic [NUM_MSHRS-1:0] snooped;
      int slot;

      reset_bank();
      snooped = '0;
      snoop_req_ready = 1'b0;
      line_xfer_start_ready = 1'b0;
      for (int idx = 0; idx < NUM_MSHRS; idx++) begin
        ctx_seen[idx] = 1'b0;
        ctx_written[idx] = 1'b0;
        ctx_addr[idx] = 32'h0000_A000 + 32'(idx)*64;
        ctx_txn[idx] = TXN_ID_WIDTH'(idx+1);
        ctx_src[idx] = 1'(idx);
        send_request(ctx_addr[idx], ctx_src[idx], ctx_txn[idx], DIR_U, '0, !ctx_src[idx]);
      end
      if (monitor_active_contexts != '1)
        $fatal(1, "Owner retry setup did not allocate all Directory contexts");
      for (int idx = 0; idx < NUM_MSHRS; idx++) begin
        @(negedge clock);
        snoop_req_ready = 1'b1;
        for (cycles = 0; cycles < 30; cycles++) begin
          @(posedge clock);
          if (snoop_req_valid) break;
        end
        if (cycles == 30) $fatal(1, "owner retry snoop timed out");
        slot = -1;
        for (int n = 0; n < NUM_MSHRS; n++)
          if (ctx_addr[n] == snoop_req_line_addr) slot = n;
        if (slot < 0 || snooped[slot] || snoop_target_id == ctx_src[slot] ||
            snoop_req_txn_id != ctx_txn[slot] || snoop_req_opcode != SNOOP_READ)
          $fatal(1, "owner retry snoop did not match its Directory context");
        snooped[slot] = 1'b1;
        @(negedge clock);
        snoop_req_ready = 1'b0;
        snoop_rsp_valid = 1'b1;
        snoop_rsp_src_id = !ctx_src[slot];
        snoop_rsp_txn_id = ctx_txn[slot];
        snoop_rsp_opcode = SNOOP_RSP_ACK;
        @(posedge clock);
        if (!snoop_rsp_ready) $fatal(1, "Directory rejected a matching owner ACK");
        @(negedge clock);
        snoop_rsp_valid = 1'b0;
      end

      line_xfer_start_ready = 1'b1;
      collect_xfers(NUM_MSHRS);
      for (int idx = NUM_MSHRS - 1; idx >= 0; idx--)
        complete_xfer(CTX_W'(idx));
      accept_directory_writes(NUM_MSHRS);
      accept_grants(NUM_MSHRS);
      repeat (3) @(posedge clock);
      if (snooped != '1 || protocol_error || monitor_active_contexts != '0)
        $fatal(1, "Not all Directory owner retries retired cleanly");
      $display("PASS: Four Directory owner ACKs retry from L2 and retire their original contexts");
    end
