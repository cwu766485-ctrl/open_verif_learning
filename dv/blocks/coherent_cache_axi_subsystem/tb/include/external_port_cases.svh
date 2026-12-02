  task automatic check_external_mmio_and_apb;
    localparam logic [31:0] MMIO_BASE = 32'h3000_0040;
    localparam logic [63:0] DATA = 64'hABCD_5555_AAAA_4321;
    reset_axi_case();
    mmio_req_ready = 1'b0;
    cpu_resp_ready[0] = 1'b0;
    cpu_resp_ready[1] = 1'b0;
    fork
      cpu_access(0, 1'b0, MMIO_BASE, '0, 1'b1, DATA);
      cpu_access(1, 1'b0, MMIO_BASE+8, '0, 1'b1, ~DATA);
      begin
        for (int core = 0; core < 2; core++) begin
          @(negedge clock);
          while (!mmio_req_valid) @(negedge clock);
          repeat (3) begin
            @(posedge clock);
            if (!mmio_req_valid || mmio_req_ready ||
                mmio_req_addr !== MMIO_BASE + 32'(core)*8 ||
                mmio_req_write || mmio_req_size != 3'd3)
              $fatal(1, "Contended MMIO requests changed while stalled or used the wrong owner");
          end
          @(negedge clock);
          mmio_req_ready = 1'b1;
          @(posedge clock);
          if (!mmio_req_valid) $fatal(1, "Stalled MMIO request disappeared before acceptance");
          @(negedge clock);
          mmio_req_ready = 1'b0;
          mmio_resp_valid = 1'b1;
          mmio_resp_rdata = core == 0 ? DATA : ~DATA;
          repeat (3) begin
            @(posedge clock);
            if (mmio_resp_ready || !cpu_resp_valid[core] || cpu_resp_valid[1-core] ||
                cpu_resp_addr[core] !== MMIO_BASE + 32'(core)*8 ||
                cpu_resp_rdata[core] !== mmio_resp_rdata)
              $fatal(1, "Backpressured MMIO response lost its owner or payload");
          end
          @(negedge clock);
          cpu_resp_ready[core] = 1'b1;
          @(posedge clock);
          if (!mmio_resp_ready) $fatal(1, "MMIO response did not retire when its owner became ready");
          @(negedge clock);
          mmio_resp_valid = 1'b0;
        end
      end
    join
    if (accepted_ar_count_q || accepted_aw_count_q || fatal_error)
      $fatal(1, "MMIO traffic reached backing AXI or raised an error");
    mmio_req_ready = 1'b1;
    $display("PASS: AXI wrapper arbitrates and backpressures MMIO through external ports");

    for (int mode = 0; mode < 2; mode++) begin
      @(negedge clock);
      apb_psel = 1'b1;
      apb_pwrite = mode == 0;
      apb_paddr = mode == 0 ? 32'h04 : 32'hFC;
      @(negedge clock);
      apb_penable = 1'b1;
      #1;
      if (!apb_pready || !apb_pslverr)
        $fatal(1, "APB failed to reject a read-only write or unmapped read");
      @(negedge clock);
      apb_penable = 1'b0;
      apb_psel = 1'b0;
    end
    apb_pwrite = 1'b0;
    @(negedge clock);
    mmio_resp_valid = 1'b1;
    @(posedge clock);
    @(negedge clock);
    if (!mmio_protocol_error || !fatal_error || mmio_resp_ready ||
        cpu_resp_valid[0] || cpu_resp_valid[1])
      $fatal(1, "Unsolicited external MMIO response did not fail closed");
    mmio_resp_valid = 1'b0;
    reset_axi_case();
    $display("PASS: AXI wrapper rejects APB write/unmapped read and unsolicited MMIO response");
  endtask

  task automatic check_external_cache_counters;
    localparam logic [31:0] ADDR = 32'h0012_8018;
    logic [31:0] value;
    logic [TXN_ID_WIDTH-1:0] hit_id;
    reset_axi_case();
    cpu_access(1, 1'b0, ADDR, '0, 1'b1, cold_word(ADDR));
    for (int cycle = 0; cycle < 200 && returned_r_beat_count_q != 8; cycle++) @(negedge clock);
    if (returned_r_beat_count_q != 8 || accepted_ar_count_q != 1 || fatal_error)
      $fatal(1, "APB counter setup did not complete a single AXI refill");
    @(negedge clock);
    cpu_resp_ready[1] = 1'b0;
    issue_cpu_request(1, 1'b0, ADDR, '0);
    for (int cycle = 0; cycle < 60 && !cpu_resp_valid[1]; cycle++) @(negedge clock);
    hit_id = cpu_resp_txn_id[1];

    apb_read(32'h18, value);
    if (value != 1) $fatal(1, "APB counted a CPU hit before the response handshook");
    repeat (4) begin
      @(posedge clock);
      if (!cpu_resp_valid[1] || cpu_resp_valid[0] || cpu_resp_addr[1] !== ADDR ||
          cpu_resp_rdata[1] !== cold_word(ADDR) || cpu_resp_txn_id[1] !== hit_id ||
          cpu_resp_write[1] || accepted_ar_count_q != 1 || fatal_error)
        $fatal(1, "Resident response lost payload, changed ID or reissued AXI while stalled");
    end
    @(negedge clock);
    cpu_resp_ready[1] = 1'b1;
    @(posedge clock);
    if (!cpu_resp_valid[1]) $fatal(1, "Resident response disappeared at retirement");

    apb_read(32'h00, value);
    if (value != 1) $fatal(1, "APB hit counter disagreed with the resident access");
    apb_read(32'h04, value);
    if (value != 1) $fatal(1, "APB miss counter disagreed with the cold access");
    apb_read(32'h18, value);
    if (value != 2) $fatal(1, "APB completion counter disagreed with CPU handshakes");
    apb_read(32'h14, value);
    if (value <= 2) $fatal(1, "APB did not count cycles while a CPU access was pending");
    $display("PASS: AXI APB counters correlate cold, resident and backpressured CPU accesses");
  endtask

  task automatic check_malformed_axi_reads;
    localparam logic [31:0] ADDR = 32'h0090_2018;
    bit handshook_fault;
    for (int mode = 0; mode < 2; mode++) begin
      reset_axi_case();
      inject_early_rlast = mode == 0;
      inject_wrong_rid = mode == 1;
      issue_cpu_request(0, 1'b0, ADDR, '0);
      handshook_fault = 1'b0;
      for (int cycle = 0; cycle < 150; cycle++) begin
        @(posedge clock);
        if (cpu_resp_valid[0] || cpu_resp_valid[1])
          $fatal(1, "Malformed AXI R produced a CPU success");
        if (axi_rvalid && axi_rready &&
            (inject_wrong_rid || (axi_rlast && r_hold_beat_q == 3'd2)))
          handshook_fault = 1'b1;
        @(negedge clock);
        if (fatal_error) break;
      end
      if (!handshook_fault || !fatal_error || !axi_adapter_protocol_error)
        $fatal(1, "Early RLAST or unknown RID was not rejected by the AXI adapter");
    end
    reset_axi_case();
    cpu_access(0, 1'b0, ADDR, '0, 1'b1, cold_word(ADDR));
    $display("PASS: AXI early RLAST and unknown RID fail closed and recover after reset");
  endtask
