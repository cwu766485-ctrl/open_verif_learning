  // Drive Directory requests and replies through the controller ports.
  for (genvar ctx = 0; ctx < 4; ctx++) begin : rtl_fsm_dir_cases
    task automatic request_directory(input request_opcode_t opcode,
                                     input directory_state_t lookup_state);
      @(negedge clock);
      force dut.directory_controller.contexts[ctx].context_i.req_valid = 1'b1;
      force dut.directory_controller.contexts[ctx].context_i.req_opcode = opcode;
      force dut.directory_controller.contexts[ctx].context_i.req_src_id = 1'b1;
      force dut.directory_controller.contexts[ctx].context_i.req_txn_id = TXN_ID_WIDTH'(ctx);
      force dut.directory_controller.contexts[ctx].context_i.lookup_dir_state = lookup_state;
      force dut.directory_controller.contexts[ctx].context_i.lookup_sharers = 2'b00;
      force dut.directory_controller.contexts[ctx].context_i.lookup_owner_id = (opcode == REQ_PUTE);
      @(posedge clock);
      @(negedge clock);
      release dut.directory_controller.contexts[ctx].context_i.req_valid;
      release dut.directory_controller.contexts[ctx].context_i.req_opcode;
      release dut.directory_controller.contexts[ctx].context_i.req_src_id;
      release dut.directory_controller.contexts[ctx].context_i.req_txn_id;
      release dut.directory_controller.contexts[ctx].context_i.lookup_dir_state;
      release dut.directory_controller.contexts[ctx].context_i.lookup_sharers;
      release dut.directory_controller.contexts[ctx].context_i.lookup_owner_id;
    endtask

    task automatic check_snoop_reply(input snoop_response_t reply);
      cov_gap_reset();
      request_directory(REQ_GETS, DIR_U);
      if (dut.directory_controller.contexts[ctx].context_i.state_q != 4'd3)
        $fatal(1, "Context %0d did not issue a SnoopRead", ctx);
      force dut.directory_controller.contexts[ctx].context_i.snoop_req_ready = 1'b1;
      @(posedge clock);
      @(negedge clock);
      release dut.directory_controller.contexts[ctx].context_i.snoop_req_ready;
      if (dut.directory_controller.contexts[ctx].context_i.state_q != 4'd4)
        $fatal(1, "Context %0d did not await the snoop response", ctx);
      force dut.directory_controller.contexts[ctx].context_i.snoop_rsp_valid = 1'b1;
      force dut.directory_controller.contexts[ctx].context_i.snoop_rsp_opcode = reply;
      force dut.directory_controller.contexts[ctx].context_i.snoop_rsp_src_id = 1'b0;
      force dut.directory_controller.contexts[ctx].context_i.snoop_rsp_txn_id = TXN_ID_WIDTH'(ctx);
      @(posedge clock);
      @(negedge clock);
      release dut.directory_controller.contexts[ctx].context_i.snoop_rsp_valid;
      release dut.directory_controller.contexts[ctx].context_i.snoop_rsp_opcode;
      release dut.directory_controller.contexts[ctx].context_i.snoop_rsp_src_id;
      release dut.directory_controller.contexts[ctx].context_i.snoop_rsp_txn_id;
      if (reply == SNOOP_RSP_ACK) begin
        if (dut.directory_controller.contexts[ctx].context_i.state_q != 4'd1 ||
            dut.directory_controller.contexts[ctx].context_i.line_xfer_kind != XFER_L2_REFILL ||
            dut.directory_controller.contexts[ctx].context_i.protocol_error)
          $fatal(1, "Context %0d failed to retry an owner miss from L2", ctx);
      end else begin
        cov_expect_directory_context_error(ctx, 4'd8, TXN_ID_WIDTH'(ctx),
                                           "Malformed owner snoop response");
      end
    endtask

    task automatic run_cases;
      cov_gap_reset();
      request_directory(REQ_PUTE, DIR_U);
      if (dut.directory_controller.contexts[ctx].context_i.state_q != 4'd5 ||
          !dut.directory_controller.contexts[ctx].context_i.dir_write_valid ||
          dut.directory_controller.contexts[ctx].context_i.protocol_error)
        $fatal(1, "Context %0d did not commit a valid clean Put", ctx);
      check_snoop_reply(SNOOP_RSP_ACK);
      check_snoop_reply(snoop_response_t'(2'b11));
    endtask
  end

  task automatic check_core1_primary_errors;
    for (int bad_refill = 0; bad_refill < 2; bad_refill++) begin
      cov_gap_reset();
      cov_force_controller_request(1, 1'b1, 1'b0, MESI_I, 32'h0240_0000, 1'b0, 1'b1);
      cov_force_controller_dir_ready(1, 1'b1);
      @(posedge clock);
      @(negedge clock);
      cov_release_controller_request(1);
      @(posedge clock);
      @(negedge clock);
      cov_expect_controller_state(1, 3'd2, "Core 1 grant fault setup");
      cov_force_controller_grant(1, 1'b1, bad_refill ? GRANT_DATA_E : GRANT_PUT_ACK, '0);
      @(posedge clock);
      @(negedge clock);
      cov_release_controller_inputs(1);
      if (bad_refill) begin
        cov_expect_controller_state(1, 3'd3, "Core 1 refill fault setup");
        // LAST on the first beat violates the eight-beat refill contract.
        force dut.l1_cluster.cores[1].l1_controller.grant_data_valid = 1'b1;
        force dut.l1_cluster.cores[1].l1_controller.grant_data_txn_id = '0;
        force dut.l1_cluster.cores[1].l1_controller.grant_data_last = 1'b1;
        force dut.l1_cluster.cores[1].l1_controller.refill_ready = 1'b1;
        @(posedge clock);
        @(negedge clock);
        release dut.l1_cluster.cores[1].l1_controller.grant_data_valid;
        release dut.l1_cluster.cores[1].l1_controller.grant_data_txn_id;
        release dut.l1_cluster.cores[1].l1_controller.grant_data_last;
        release dut.l1_cluster.cores[1].l1_controller.refill_ready;
      end
      cov_expect_controller_state(1, 3'd6, "Core 1 bad grant or refill");
      if (!l1_controller_protocol_error[1])
        $fatal(1, "Core 1 bad grant/refill did not latch the protocol error");
    end
  endtask

  task automatic check_core1_snoop_recovery;
    for (int bad_data = 0; bad_data < 2; bad_data++) begin
      cov_gap_reset();
      force dut.l1_cluster.cores[1].l1_controller.snoop_valid = 1'b1;
      force dut.l1_cluster.cores[1].l1_controller.snoop_ready = 1'b1;
      force dut.l1_cluster.cores[1].l1_controller.snoop_opcode = SNOOP_READ;
      force dut.l1_cluster.cores[1].l1_controller.snoop_tag_hit = 1'b1;
      force dut.l1_cluster.cores[1].l1_controller.snoop_line_state = MESI_E;
      @(posedge clock);
      @(negedge clock);
      release dut.l1_cluster.cores[1].l1_controller.snoop_valid;
      release dut.l1_cluster.cores[1].l1_controller.snoop_ready;
      release dut.l1_cluster.cores[1].l1_controller.snoop_opcode;
      release dut.l1_cluster.cores[1].l1_controller.snoop_tag_hit;
      release dut.l1_cluster.cores[1].l1_controller.snoop_line_state;
      if (dut.l1_cluster.cores[1].controller_snoop_state != 3'd2)
        $fatal(1, "Core 1 did not issue a snoop line read");
      force dut.l1_cluster.cores[1].l1_controller.snoop_line_rd_ready = 1'b1;
      force dut.l1_cluster.cores[1].l1_controller.snoop_line_rd_hit = (bad_data != 0);
      @(posedge clock);
      @(negedge clock);
      release dut.l1_cluster.cores[1].l1_controller.snoop_line_rd_ready;
      release dut.l1_cluster.cores[1].l1_controller.snoop_line_rd_hit;
      if (!bad_data) begin
        if (dut.l1_cluster.cores[1].controller_snoop_state != 3'd1 ||
            dut.l1_cluster.cores[1].l1_controller.snoop_rsp_opcode != SNOOP_RSP_ACK ||
            dut.l1_cluster.cores[1].l1_controller.snoop_rsp_has_data)
          $fatal(1, "Core 1 snoop array miss did not recover with a no-data ACK");
      end else begin
        if (dut.l1_cluster.cores[1].controller_snoop_state != 3'd3)
          $fatal(1, "Core 1 did not enter snoop data transfer");
        force dut.l1_cluster.cores[1].l1_controller.snoop_array_data_valid = 1'b1;
        force dut.l1_cluster.cores[1].l1_controller.snoop_array_last = 1'b1;
        force dut.l1_cluster.cores[1].l1_controller.snoop_data_ready = 1'b1;
        @(posedge clock);
        @(negedge clock);
        release dut.l1_cluster.cores[1].l1_controller.snoop_array_data_valid;
        release dut.l1_cluster.cores[1].l1_controller.snoop_array_last;
        release dut.l1_cluster.cores[1].l1_controller.snoop_data_ready;
        if (dut.l1_cluster.cores[1].controller_snoop_state != 3'd5 ||
            !l1_controller_protocol_error[1])
          $fatal(1, "Core 1 accepted an early LAST on the snoop data channel");
      end
    end
  endtask

  for (genvar core = 0; core < 2; core++) begin : rtl_fsm_invalid_cases
    task automatic check_primary;
      cov_gap_reset();
      dut.l1_cluster.cores[core].l1_controller.cpu_state_q = 3'd7;
      @(posedge clock);
      #2ps;
      cov_expect_controller_state(core, 3'd0, "illegal primary encoding");
      if (!l1_controller_protocol_error[core])
        $fatal(1, "Core %0d did not flag an illegal primary encoding", core);
    endtask
  end

  task automatic check_core1_invalid_states;
    cov_gap_reset();
    dut.l1_cluster.cores[1].sec_state_q = 3'd7;
    @(posedge clock);
    #2ps;
    if (dut.l1_cluster.cores[1].sec_state_q !== 3'd0 ||
        dut.l1_cluster.cores[1].sec_resp_valid_q)
      $fatal(1, "Core 1 secondary FSM did not recover to idle without a response");

    cov_gap_reset();
    dut.l1_cluster.cores[1].l1_controller.snoop_state_q = 3'd7;
    @(posedge clock);
    #2ps;
    if (dut.l1_cluster.cores[1].controller_snoop_state !== 3'd0 ||
        !l1_controller_protocol_error[1])
      $fatal(1, "Core 1 snoop FSM did not recover and flag an illegal encoding");
  endtask

  task automatic check_mmio_collisions;
    logic [63:0] ignored;
    logic [1:0] accepted, completed;
    // The last single-core operation sets the other core's arbitration priority.
    for (int owner = 0; owner < 2; owner++) begin
      cpu_access(owner, 32'h3000_0020, 1'b0, '0, '0, ignored);
      @(negedge clock);
      accepted = '0;
      completed = '0;
      for (int core = 0; core < 2; core++) begin
        cpu_req_valid[core] = 1'b1;
        cpu_req_addr[core] = 32'h3000_0028 + 32'(core) * 32'd8;
        cpu_req_write[core] = 1'b0;
      end
      #1ns;
      if (!cpu_req_ready[1-owner] || cpu_req_ready[owner])
        $fatal(1, "MMIO collision did not select the core opposite the previous owner");
      for (int cycle = 0; cycle < 100 && completed != 2'b11; cycle++) begin
        @(posedge clock);
        for (int core = 0; core < 2; core++) begin
          if (cpu_req_valid[core] && cpu_req_ready[core])
            accepted[core] = 1'b1;
          if (cpu_resp_valid[core] && cpu_resp_ready[core]) begin
            if (!accepted[core] || completed[core] ||
                cpu_resp_addr[core] !== cpu_req_addr[core] || cpu_resp_write[core] ||
                cpu_resp_rdata[core] !== mmio_initial_word(cpu_req_addr[core]))
              $fatal(1, "MMIO response was duplicated or misrouted to core %0d", core);
            completed[core] = 1'b1;
          end
        end
        @(negedge clock);
        for (int core = 0; core < 2; core++)
          if (accepted[core]) cpu_req_valid[core] = 1'b0;
      end
      if (completed != 2'b11)
        $fatal(1, "MMIO competing requests did not both complete");
    end
    if (fsm_mmio_collision[0] == 0 || fsm_mmio_collision[1] == 0 || fatal_error)
      $fatal(1, "MMIO contention did not complete through both arbitration priorities");
  endtask

  initial begin
    reset = 1'b1;
    external_fatal_error = 1'b0;
    stall_mmio_req = 1'b0;
    benchmark_measure_enable = 1'b0;
    for (int core = 0; core < 2; core++) begin
      cpu_req_valid[core] = 1'b0;
      cpu_req_addr[core] = '0;
      cpu_req_write[core] = 1'b0;
      cpu_req_wmask[core] = '0;
      cpu_req_wdata[core] = '0;
    end
    for (int slot = 0; slot < 128; slot++)
      memory_slot_valid[slot] = 1'b0;
    cov_gap_reset();

    if ($test$plusargs("natural_only")) begin
      check_mmio_collisions();
    end else begin
      check_core1_primary_errors();
      check_core1_snoop_recovery();
      rtl_fsm_dir_cases[0].run_cases();
      rtl_fsm_dir_cases[1].run_cases();
      rtl_fsm_dir_cases[2].run_cases();
      rtl_fsm_dir_cases[3].run_cases();
      rtl_fsm_invalid_cases[0].check_primary();
      rtl_fsm_invalid_cases[1].check_primary();
      check_core1_invalid_states();
      cov_gap_reset();
      // The recovered controllers must accept and complete new cache requests.
      for (int core = 0; core < 2; core++)
        expect_reference_word(core, 32'h0250_0000 + 32'(core) * 32'd64);
      if (fatal_error)
        $fatal(1, "Post-recovery cache requests left a protocol error");
    end
    $display("PASS: directed RTL FSM coverage checks");
    $finish;
  end
