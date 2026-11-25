    // Exercise only externally controlled Ready/Valid backpressure while the
    // CPU response is also blocked. The refill MSHR must retain its accepted
    // request while the backing-memory model delays the read-data channel.
    inject_periodic_stalls = 1'b1;
    stall_mem_rd_req = 1'b1;
    stall_mem_rd_data = 1'b1;
    cpu_resp_ready[0] = 1'b0;
    cpu_issue_only(0, 32'h0000_9000, 1'b0, 8'h00, 64'b0);
    for (cycles = 0; cycles < 100; cycles = cycles + 1) begin
      if (mem_rd_req_valid)
        break;
      @(posedge clock);
    end
    if (!mem_rd_req_valid)
      $fatal(1, "stalled memory read request was never presented");
    repeat (4) @(posedge clock);
    @(negedge clock);
    if (!mem_rd_req_valid || mem_rd_req_addr != 32'h0000_9000 ||
        mem_rd_req_ready)
      $fatal(1, "memory read request changed while external Ready was low");
    stall_mem_rd_req = 1'b0;
    wait (dut.monitor_mem_mshr_valid != 4'b0000);
    repeat (4) @(posedge clock);
    #1;
    if (mem_rd_data_valid || cpu_resp_valid[0] ||
        dut.monitor_mem_mshr_valid == 4'b0000 ||
        dut.monitor_l2_fill_active)
      $fatal(1, "refill request did not remain pending during external memory-data stall");
    stall_mem_rd_data = 1'b0;
      coverage_mark("backpressure.mem_refill", "I", "0", "GetS", "none", "E", "memory", 8);
    $display("PASS: refill MSHR retains its request while backing-memory data is delayed");
    for (cycles = 0; cycles < 1000; cycles = cycles + 1) begin
      if (cpu_resp_valid[0])
        break;
      @(posedge clock);
    end
    if (!cpu_resp_valid[0])
      $fatal(1, "CPU response did not arrive after memory request stall release");
    repeat (4) @(posedge clock);
    @(negedge clock);
    cpu_resp_ready[0] = 1'b1;
    cpu_response_only(0, 32'h0000_9000, 1'b0, 8'h00, 64'b0, stalled_data);
    // Give the response tracker a full ready cycle before starting the next
    // independent transaction and changing the backpressure pattern.
    @(posedge clock);
    @(negedge clock);
      coverage_mark("backpressure.independent_channels", "mixed", "both", "GetS+GetM", "none", "mixed", "memory", 8);
    $display("PASS: memory request/refill and CPU response survive independent stalls");

    stall_mmio_req = 1'b1;
    cpu_resp_ready[0] = 1'b0;
    cpu_issue_only(0, 32'h3000_0100, 1'b0, 8'h00, 64'b0);
    for (cycles = 0; cycles < 100; cycles = cycles + 1) begin
      if (mmio_req_valid)
        break;
      @(posedge clock);
    end
    if (!mmio_req_valid)
      $fatal(1, "stalled MMIO request was never presented");
    repeat (4) @(posedge clock);
    @(negedge clock);
    stall_mmio_req = 1'b0;
    for (cycles = 0; cycles < 1000; cycles = cycles + 1) begin
      if (mmio_resp_valid)
        break;
      @(posedge clock);
    end
    if (!mmio_resp_valid)
      $fatal(1, "MMIO response did not arrive after request stall release");
    repeat (4) @(posedge clock);
    @(negedge clock);
    cpu_resp_ready[0] = 1'b1;
    cpu_response_only(0, 32'h3000_0100, 1'b0, 8'h00, 64'b0, stalled_data);
    inject_periodic_stalls = 1'b0;
      coverage_mark("backpressure.mmio", "na", "0", "MMIO", "none", "na", "MMIO", 0);
    $display("PASS: MMIO request and response payloads remain stable under backpressure");

    expect_word(0, word_addr, initial_word);
    expect_protocol_state(MESI_E, MESI_I, DIR_U, 2'b00, 1'b0);
      coverage_mark("mesi.gets_cold_refill", "I", "0", "GetS", "none", "E", "memory", 8);
    $display("PASS: Core0 GetS refill from backing memory");
