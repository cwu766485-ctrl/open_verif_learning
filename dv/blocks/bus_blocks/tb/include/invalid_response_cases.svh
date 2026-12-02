    // A response with the wrong AXI ID is both surfaced as a line error and
    // latched as an adapter protocol failure.
    @(negedge clock);
    line_rd_req_valid = 1'b1;
    line_rd_req_addr = 32'h0000_a000;
    line_rd_req_id = 4'h7;
    axi_arready = 1'b0;
    tick();
    @(negedge clock);
    line_rd_req_valid = 1'b0;
    axi_arready = 1'b1;
    tick();
    @(negedge clock);
    axi_arready = 1'b0;
    axi_rid = 4'h8;
    axi_rresp = 2'b00;
    axi_rlast = 1'b1;
    axi_rvalid = 1'b1;
    line_rd_data_ready = 1'b1;
    #1;
    if (line_rd_data_valid || !axi_rready)
      $fatal(1, "unknown AXI RID was not drained independently of line data");
    tick();
    @(negedge clock);
    axi_rvalid = 1'b0;
    line_rd_data_ready = 1'b0;
    if (!adapter_protocol_error)
      $fatal(1, "AXI RID mismatch did not set adapter protocol_error");

    // Early RLAST returns one terminal, errored beat and releases the ID.
    @(negedge clock);
    reset = 1'b1;
    tick();
    @(negedge clock);
    reset = 1'b0;
    submit_read(0);
    axi_arready = 1'b1;
    tick();
    @(negedge clock);
    axi_arready = 1'b0;
    axi_rid = 4'h1;
    axi_rvalid = 1'b1;
    axi_rlast = 1'b1;
    line_rd_data_ready = 1'b1;
    #1;
    if (!line_rd_data_valid || !line_rd_data_error || !line_rd_data_last ||
        line_rd_data_id != axi_rid || line_rd_data_beat != 0 || !axi_rready)
      $fatal(1, "Early RLAST was not forwarded as a terminal line error");
    tick();
    @(negedge clock);
    axi_rvalid = 1'b0;
    if (!adapter_protocol_error) $fatal(1, "Early RLAST did not latch a protocol error");
    submit_read(0);
    $display("PASS: standalone AXI early RLAST terminates the read and releases its ID");

    // SLVERR without RLAST holds the ID until the remaining beats drain.
    reset = 1'b1;
    tick();
    @(negedge clock);
    reset = 1'b0;
    submit_read(1);
    axi_arready = 1'b1;
    tick();
    @(negedge clock);
    axi_arready = 1'b0;
    axi_rid = 4'h2;
    axi_rvalid = 1'b1;
    axi_rlast = 1'b0;
    axi_rresp = 2'b10;
    #1;
    if (!line_rd_data_valid || !line_rd_data_error || !line_rd_data_last || !axi_rready)
      $fatal(1, "SLVERR was not returned as a terminal line error");
    tick();
    @(negedge clock);
    axi_rresp = 2'b00;
    line_rd_data_ready = 1'b0;
    for (int drain_beat = 1; drain_beat < 8; drain_beat++) begin
      axi_rlast = drain_beat == 7;
      #1;
      if (!axi_rready || line_rd_data_valid || line_rd_req_ready || adapter_protocol_error)
        $fatal(1, "AXI drain exposed an errored burst, reused its ID or latched a protocol error");
      tick();
      @(negedge clock);
    end
    axi_rvalid = 1'b0;
    submit_read(1);
    $display("PASS: standalone AXI drains all remaining beats before reusing the errored ID");

    // Unmatched and out-of-order line-side writes are independent faults.
    for (int matched = 0; matched < 2; matched++) begin
      reset = 1'b1;
      tick();
      @(negedge clock);
      reset = 1'b0;
      if (matched != 0) submit_write(0);
      line_wr_data_valid = 1'b1;
      line_wr_data_id = 4'h1;
      line_wr_data_beat = 3'd1;
      line_wr_data_last = 1'b0;
      #1;
      if (!line_wr_data_ready) $fatal(1, "Adapter did not accept a malformed line write");
      tick();
      @(negedge clock);
      line_wr_data_valid = 1'b0;
      if (!adapter_protocol_error || axi_wvalid || line_wr_rsp_valid)
        $fatal(1, "Malformed line write launched AXI data or missed the protocol fault");
    end
    $display("PASS: standalone AXI catches unmatched and out-of-order line writes");

    $display("PASS: AXI4 burst adapter and APB performance CSR");
    $finish;
  end
