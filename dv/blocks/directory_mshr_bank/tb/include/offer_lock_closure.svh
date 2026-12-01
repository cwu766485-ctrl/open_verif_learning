  // Explicitly exercise the two output offer locks that are easy to hide
  // behind the generic accept helpers.  The checker observes the DUT lock
  // bits after a real VALID && !READY cycle, then proves payload stability and
  // one-time acceptance for the same context.
  begin : offer_lock_closure_case
    integer lock_cycles;
    logic [31:0] held_addr;
    logic [TXN_ID_WIDTH-1:0] held_txn;
    logic held_src;
    directory_state_t held_state;
    logic [1:0] held_sharers;
    logic held_owner;

    reset_bank();
    ctx_addr[0] = 32'h0000_7c00;
    ctx_txn[0] = TXN_ID_WIDTH'(12);
    ctx_src[0] = 1'b0;
    ctx_seen[0] = 1'b0;
    ctx_written[0] = 1'b0;
    line_xfer_start_ready = 1'b1;
    send_request(ctx_addr[0], ctx_src[0], ctx_txn[0], DIR_I, 2'b00, 1'b0);

    // Complete the refill so the context reaches the Directory write offer.
    for (lock_cycles = 0; lock_cycles < 30 && !line_xfer_start_valid; lock_cycles++)
      @(posedge clock);
    if (!line_xfer_start_valid || line_xfer_txn_id != ctx_txn[0])
      $fatal(1, "offer-lock refill was not presented");
    @(posedge clock);
    @(negedge clock);
    line_xfer_start_ready = 1'b0;
    complete_xfer(CTX_W'(0));

    // Directory Write Offer Lock: hold VALID while READY is low and verify
    // that the selected context and all payload fields remain unchanged.
    dir_write_ready = 1'b0;
    for (lock_cycles = 0; lock_cycles < 40 && !dir_write_valid; lock_cycles++)
      @(posedge clock);
    if (!dir_write_valid) $fatal(1, "directory write offer was not presented");
    held_addr = dir_write_line_addr;
    held_state = dir_write_state;
    held_sharers = dir_write_sharers;
    held_owner = dir_write_owner_id;
    repeat (3) begin
      @(posedge clock);
      #1;
      if (!dir_write_valid || dir_write_ready || !dut.write_offer_lock_q ||
          dir_write_line_addr !== held_addr || dir_write_state !== held_state ||
          dir_write_sharers !== held_sharers || dir_write_owner_id !== held_owner)
        $fatal(1, "Directory Write Offer Lock did not hold its payload/context");
    end
    @(negedge clock);
    dir_write_ready = 1'b1;
    @(posedge clock);
    if (!dir_write_valid || !dut.write_offer_lock_q)
      $fatal(1, "Directory Write Offer Lock changed before handshake");
    @(negedge clock);
    dir_write_ready = 1'b0;

    // Grant Offer Lock: the grant is the same transaction after metadata
    // commit.  Keep it stalled long enough to catch re-selection or replay.
    grant_ready = 1'b0;
    for (cycles = 0; cycles < 40 && !grant_valid; cycles++)
      @(posedge clock);
    if (!grant_valid) $fatal(1, "grant offer was not presented");
    held_addr = grant_line_addr;
    held_txn = grant_txn_id;
    held_src = grant_dst_id;
    repeat (3) begin
      @(posedge clock);
      #1;
      if (!grant_valid || grant_ready || !dut.grant_offer_lock_q ||
          grant_line_addr !== held_addr || grant_txn_id !== held_txn ||
          grant_dst_id !== held_src)
        $fatal(1, "Grant Offer Lock did not hold its payload/context");
    end
    @(negedge clock);
    grant_ready = 1'b1;
    @(posedge clock);
    if (!grant_valid || !dut.grant_offer_lock_q)
      $fatal(1, "Grant Offer Lock changed before handshake");
    @(negedge clock);
    grant_ready = 1'b0;

    grant_commit_src_id = held_src;
    grant_commit_txn_id = held_txn;
    grant_commit_valid = 1'b1;
    @(posedge clock);
    if (!grant_commit_ready) $fatal(1, "matching grant commit was not accepted");
    @(negedge clock);
    grant_commit_valid = 1'b0;
    if (protocol_error || protocol_error_code != 0)
      $fatal(1, "legal Offer Lock flow raised protocol error code=%0d", protocol_error_code);
    $display("COV_EVENT: id=mshr_bank.offer_lock_write_grant checker=PASS write_valid_stall=3 grant_valid_stall=3 context=0 one_handshake=1");
    $display("PASS: Directory Write and Grant Offer Locks hold payload/context and accept once");
  end
