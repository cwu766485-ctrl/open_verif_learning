    // Make both cores naturally evict the same shared line in one window.
    // Their legal PutS requests then contend for one active Directory line;
    // observe the same-line guard and verify both replacement misses retire.
    if ($test$plusargs("r6_simultaneous_shared_puts")) begin : r6_simultaneous_shared_puts
      logic [31:0] r6_addr [0:5];
      logic [63:0] r6_observed;
      logic r6_req_accepted [0:1];
      logic r6_response_seen [0:1];
      logic r6_same_line_put_guard_seen;
      logic [1:0] r6_put_accepted;
      integer r6_core;
      integer r6_line;
      integer r6_cycles;

      benchmark_measure_enable = 1'b0;
      inject_periodic_stalls = 1'b0;
      stall_mem_rd_req = 1'b0;
      stall_mem_rd_data = 1'b0;
      stall_mem_wr_req = 1'b0;
      stall_mem_wr_data = 1'b0;
      stall_mem_wr_rsp = 1'b0;
      stall_mmio_req = 1'b0;
      cpu_req_valid[0] = 1'b0;
      cpu_req_valid[1] = 1'b0;
      cpu_resp_ready[0] = 1'b1;
      cpu_resp_ready[1] = 1'b1;
      reference_clear();
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;

      r6_addr[0] = 32'h0800_1000; // First allocated way and next shared victim.
      r6_addr[1] = 32'h0800_3000; // Shared set, second way.
      r6_addr[2] = 32'h0800_5000; // Shared set, third way.
      r6_addr[3] = 32'h0800_7000; // Shared set, fourth way.
      r6_addr[4] = 32'h0800_9000; // Core 0 replacement miss.
      r6_addr[5] = 32'h0800_B000; // Core 1 replacement miss.

      for (r6_core = 0; r6_core < 2; r6_core++) begin
        for (r6_line = 0; r6_line < 2; r6_line++) begin
          cpu_access(r6_core, r6_addr[r6_line] + 32'd24,
                     1'b0, 8'h00, 64'b0, r6_observed);
          if (r6_observed !== memory_word(r6_addr[r6_line], 3'd3))
            $fatal(1, "R6 shared PutS setup mismatch core=%0d line=%0d",
                   r6_core, r6_line);
        end
      end
      for (r6_core = 0; r6_core < 2; r6_core++) begin
        cpu_access(r6_core, r6_addr[2] + 32'd24,
                   1'b0, 8'h00, 64'b0, r6_observed);
        if (r6_observed !== memory_word(r6_addr[2], 3'd3))
          $fatal(1, "R6 shared PutS target-line setup mismatch core=%0d", r6_core);
      end
      for (r6_core = 0; r6_core < 2; r6_core++) begin
        cpu_access(r6_core, r6_addr[3] + 32'd24,
                   1'b0, 8'h00, 64'b0, r6_observed);
        if (r6_observed !== memory_word(r6_addr[3], 3'd3))
          $fatal(1, "R6 shared PutS final-way setup mismatch core=%0d", r6_core);
      end
      expect_protocol_state(MESI_S, MESI_S, DIR_S, 2'b11, 1'b0);

      r6_req_accepted[0] = 1'b0;
      r6_req_accepted[1] = 1'b0;
      r6_response_seen[0] = 1'b0;
      r6_response_seen[1] = 1'b0;
      r6_same_line_put_guard_seen = 1'b0;
      r6_put_accepted = '0;
      @(negedge clock);
      for (r6_core = 0; r6_core < 2; r6_core++) begin
        cpu_req_addr[r6_core] = r6_addr[4+r6_core] + 32'd24;
        cpu_req_write[r6_core] = 1'b0;
        cpu_req_wmask[r6_core] = 8'h00;
        cpu_req_wdata[r6_core] = 64'b0;
        cpu_req_valid[r6_core] = 1'b1;
      end
      for (r6_cycles = 0; r6_cycles < 1000; r6_cycles++) begin
        @(posedge clock);
        if (dut.directory_controller.req_valid &&
            dut.directory_controller.req_opcode == REQ_PUTS) begin
          if (dut.directory_controller.req_line_addr !== r6_addr[0])
            $fatal(1, "R6 shared PutS selected an unexpected victim: %08x",
                   dut.directory_controller.req_line_addr);
          if (!dut.directory_controller.req_ready &&
              dut.directory_controller.same_line_active &&
              !dut.directory_controller.put_snoop_bypass &&
              dut.directory_controller.same_line_put_conflict)
            r6_same_line_put_guard_seen = 1'b1;
          if (dut.directory_controller.req_ready) begin
            if (r6_put_accepted[dut.directory_controller.req_src_id])
              $fatal(1, "R6 shared PutS accepted a duplicate eviction");
            r6_put_accepted[dut.directory_controller.req_src_id] = 1'b1;
          end
        end
        for (r6_core = 0; r6_core < 2; r6_core++)
          if (cpu_req_valid[r6_core] && cpu_req_ready[r6_core])
            r6_req_accepted[r6_core] = 1'b1;
        @(negedge clock);
        for (r6_core = 0; r6_core < 2; r6_core++)
          if (r6_req_accepted[r6_core]) cpu_req_valid[r6_core] = 1'b0;
        if (r6_req_accepted[0] && r6_req_accepted[1]) break;
      end
      if (!r6_req_accepted[0] || !r6_req_accepted[1])
        $fatal(1, "R6 simultaneous shared PutS replacement requests were not accepted");

      for (r6_cycles = 0; r6_cycles < 4000; r6_cycles++) begin
        @(posedge clock);
        if (dut.directory_controller.req_valid &&
            dut.directory_controller.req_opcode == REQ_PUTS) begin
          if (dut.directory_controller.req_line_addr !== r6_addr[0])
            $fatal(1, "R6 shared PutS selected an unexpected victim: %08x",
                   dut.directory_controller.req_line_addr);
          if (!dut.directory_controller.req_ready &&
              dut.directory_controller.same_line_active &&
              !dut.directory_controller.put_snoop_bypass &&
              dut.directory_controller.same_line_put_conflict)
            r6_same_line_put_guard_seen = 1'b1;
          if (dut.directory_controller.req_ready) begin
            if (r6_put_accepted[dut.directory_controller.req_src_id])
              $fatal(1, "R6 shared PutS accepted a duplicate eviction");
            r6_put_accepted[dut.directory_controller.req_src_id] = 1'b1;
          end
        end
        for (r6_core = 0; r6_core < 2; r6_core++) begin
          if (cpu_resp_valid[r6_core] && cpu_resp_ready[r6_core]) begin
            if (r6_response_seen[r6_core] ||
                cpu_resp_addr[r6_core] !== r6_addr[4+r6_core] + 32'd24 ||
                cpu_resp_write[r6_core] !== 1'b0 ||
                cpu_resp_rdata[r6_core] !== memory_word(r6_addr[4+r6_core], 3'd3))
              $fatal(1, "R6 shared PutS replacement response mismatch core=%0d addr=%08x data=%016x",
                     r6_core, cpu_resp_addr[r6_core], cpu_resp_rdata[r6_core]);
            r6_response_seen[r6_core] = 1'b1;
            state_model_apply_cpu(r6_core, r6_addr[4+r6_core] + 32'd24, 1'b0);
          end
        end
        if (r6_response_seen[0] && r6_response_seen[1] &&
            r6_same_line_put_guard_seen) break;
      end
      if (!r6_same_line_put_guard_seen ||
          !r6_response_seen[0] || !r6_response_seen[1])
        $fatal(1, "R6 shared PutS conflict/replacement incomplete guard=%b responses=%b%b",
               r6_same_line_put_guard_seen,
               r6_response_seen[1], r6_response_seen[0]);
      if (r6_put_accepted != 2'b11)
        $fatal(1, "R6 shared PutS did not accept exactly one eviction from each core");
      state_model_set(r6_addr[0], 0, MESI_I);
      state_model_set(r6_addr[0], 1, MESI_I);
      expect_word(0, r6_addr[4] + 32'd24, memory_word(r6_addr[4], 3'd3));
      expect_word(1, r6_addr[5] + 32'd24, memory_word(r6_addr[5], 3'd3));
      if (dut.monitor_directory_active_contexts != 4'b0000 ||
          dut.monitor_l1_mshr_valid != 4'b0000 || fatal_error ||
          directory_protocol_error || memory_adapter_protocol_error)
        $fatal(1, "R6 shared PutS conflict left resources active or raised an error");
      state_model_check_all();
      $display("R6_SHARED_PUTS: same-line-conflict=%b both shared victims retired", r6_same_line_put_guard_seen);
      $display("PASS: R6 concurrent legal PutS requests serialized against the same active Directory line");
      $finish;
    end

    // Occupy the line engine with a real external memory request while the
    // other core's dirty replacement PutM is accepted by the Directory.
    if ($test$plusargs("r6_dirty_putm_wait")) begin : r6_dirty_putm_wait
      localparam logic [31:0] VICTIM = 32'h0900_1018;
      localparam logic [31:0] REPLACEMENT = VICTIM + 4 * 8192;
      localparam logic [31:0] BLOCKING_MISS = 32'h0880_0818;
      localparam logic [63:0] DIRTY_WORD = 64'h7D01_A7C5_F229_655B;
      logic [63:0] observed;
      int wait_cycles;

      benchmark_measure_enable = 1'b0;
      inject_periodic_stalls = 1'b0;
      reset = 1'b1;
      reference_clear();
      cpu_req_valid[0] = 1'b0;
      cpu_req_valid[1] = 1'b0;
      cpu_resp_ready[0] = 1'b1;
      cpu_resp_ready[1] = 1'b1;
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;

      cpu_access(0, VICTIM, 1'b1, 8'hFF, DIRTY_WORD, observed);
      for (int way = 1; way < 4; way++)
        expect_reference_word(0, VICTIM + 8192 * way);

      @(negedge clock);
      stall_mem_rd_req = 1'b1;
      cpu_resp_ready[0] = 1'b0;
      cpu_resp_ready[1] = 1'b0;
      cpu_issue_only(1, BLOCKING_MISS, 1'b0, 8'h00, 64'b0);
      for (wait_cycles = 0; wait_cycles < 500; wait_cycles++) begin
        @(negedge clock);
        if (mem_rd_req_valid && !mem_rd_req_ready) break;
      end
      if (wait_cycles == 500)
        $fatal(1, "R6 dirty PutM did not reach the external memory stall");

      cpu_issue_only(0, REPLACEMENT, 1'b0, 8'h00, 64'b0);
      for (wait_cycles = 0; wait_cycles < 500; wait_cycles++) begin
        @(negedge clock);
        if (dut.l1_cluster.cores[0].replace_state_q == dut.l1_cluster.REPLACE_WAIT_XFER &&
            !dut.put_xfer_start_core[0])
          break;
      end
      if (wait_cycles == 500)
        $fatal(1, "R6 dirty PutM never waited for its accepted transfer");
      repeat (3) begin
        @(posedge clock);
        if (dut.l1_cluster.cores[0].replace_state_q != dut.l1_cluster.REPLACE_WAIT_XFER ||
            dut.put_xfer_start_core[0] || !mem_rd_req_valid || mem_rd_req_ready)
          $fatal(1, "R6 dirty PutM did not remain pending during the memory stall");
      end
      @(negedge clock);
      stall_mem_rd_req = 1'b0;
      for (wait_cycles = 0; wait_cycles < 1500; wait_cycles++) begin
        @(negedge clock);
        if (cpu_resp_valid[0] && cpu_resp_valid[1]) break;
      end
      if (wait_cycles == 1500)
        $fatal(1, "R6 dirty PutM did not drain both CPU transactions");
      state_model_set(VICTIM, 0, MESI_I);
      state_model_apply_cpu(0, REPLACEMENT, 1'b0);
      state_model_apply_cpu(1, BLOCKING_MISS, 1'b0);
      cpu_resp_ready[0] = 1'b1;
      cpu_response_only(0, REPLACEMENT, 1'b0, 8'h00, 64'b0, observed);
      cpu_resp_ready[1] = 1'b1;
      cpu_response_only(1, BLOCKING_MISS, 1'b0, 8'h00, 64'b0, observed);
      expect_word(1, VICTIM, DIRTY_WORD);
      if (fatal_error || dut.monitor_l1_mshr_valid != '0 ||
          dut.monitor_directory_active_contexts != '0)
        $fatal(1, "R6 dirty PutM left resources active or raised an error");
      $display("PASS: R6 dirty PutM waited for the busy line engine and preserved the victim data");
      $finish;
    end
    if ($test$plusargs("r6_directory_write_collision")) begin : r6_directory_write_collision
      localparam logic [31:0] L2_SET = 32'h0240_0018;
      localparam logic [31:0] EVICT_LINE = 32'h0A00_0858;
      localparam logic [31:0] L1_MISS = EVICT_LINE + 4 * 8192;
      localparam logic [31:0] L2_MISS = L2_SET + 8 * 32768;
      logic [31:0] victim;
      logic [63:0] observed;
      logic stalled;
      logic released;
      int cycles;

      benchmark_measure_enable = 1'b0;
      inject_periodic_stalls = 1'b0;
      for (int offset = 0; offset < 32; offset++) begin
        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        cpu_req_valid[0] = 1'b0;
        cpu_req_valid[1] = 1'b0;
        cpu_resp_ready[0] = 1'b1;
        cpu_resp_ready[1] = 1'b1;
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        for (int way = 0; way < 8; way++)
          expect_reference_word(way % 2, L2_SET + 32768 * way);
        for (int way = 0; way < 4; way++)
          expect_reference_word(1, EVICT_LINE + 8192 * way);

        @(negedge clock);
        cpu_resp_ready[0] = 1'b0;
        cpu_resp_ready[1] = 1'b0;
        cpu_issue_only(0, L2_MISS, 1'b0, 8'h00, 64'b0);
        fork
          begin
            repeat (offset) @(posedge clock);
            cpu_issue_only(1, L1_MISS, 1'b0, 8'h00, 64'b0);
          end
          begin
            victim = '0;
            stalled = 1'b0;
            released = 1'b0;
            for (cycles = 0; cycles < 1000; cycles++) begin
              @(posedge clock);
              if (dut.engine_state_q == dut.ENGINE_VICTIM_CLEAR_DIR) begin
                victim = dut.victim_addr_q;
                if (dut.dir_write_valid && !dut.dir_write_ready)
                  stalled = 1'b1;
              end
              if (stalled && dut.directory_controller.write_offer_lock_q &&
                  dut.dir_write_valid && dut.dir_write_ready)
                released = 1'b1;
              if (cpu_resp_valid[0] && cpu_resp_valid[1]) break;
            end
          end
        join
        if (cycles == 1000)
          $fatal(1, "R6 Directory write collision did not drain, offset=%0d", offset);
        state_model_set(EVICT_LINE, 1, MESI_I);
        if (victim != '0) begin
          state_model_set(victim, 0, MESI_I);
          state_model_set(victim, 1, MESI_I);
        end
        state_model_apply_cpu(0, L2_MISS, 1'b0);
        state_model_apply_cpu(1, L1_MISS, 1'b0);
        @(negedge clock);
        cpu_resp_ready[0] = 1'b1;
        cpu_response_only(0, L2_MISS, 1'b0, 8'h00, 64'b0, observed);
        cpu_resp_ready[1] = 1'b1;
        cpu_response_only(1, L1_MISS, 1'b0, 8'h00, 64'b0, observed);
        if (fatal_error || dut.monitor_l1_mshr_valid != '0 ||
            dut.monitor_directory_active_contexts != '0)
          $fatal(1, "R6 Directory write collision left resources active");
        if (stalled && released) begin
          $display("PASS: R6 victim metadata write delayed a Directory commit at offset=%0d", offset);
          $finish;
          break;
        end
      end
      if (!stalled || !released)
        $fatal(1, "R6 Directory write timing sweep found no offer-lock window");
    end
    // Isolate a malformed opcode at the Directory request boundary while a
    // real transaction already owns that line. Ready and FSMs are DUT-driven.
    if ($test$plusargs("r6_invalid_same_line_opcode")) begin : r6_invalid_same_line_opcode
      localparam logic [31:0] ADDRESS = 32'h0B00_1018;
      int cycles;

      benchmark_measure_enable = 1'b0;
      inject_periodic_stalls = 1'b0;
      reset = 1'b1;
      reference_clear();
      cpu_req_valid[0] = 1'b0;
      cpu_req_valid[1] = 1'b0;
      cpu_resp_ready[0] = 1'b1;
      cpu_resp_ready[1] = 1'b1;
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      stall_mem_rd_req = 1'b1;

      cpu_issue_only(0, ADDRESS, 1'b0, 8'h00, 64'b0);
      for (cycles = 0; cycles < 500; cycles++) begin
        @(negedge clock);
        if (mem_rd_req_valid && !mem_rd_req_ready) break;
      end
      if (cycles == 500) $fatal(1, "R6 opcode probe did not establish an active line");
      cpu_issue_only(1, ADDRESS, 1'b0, 8'h00, 64'b0);
      for (cycles = 0; cycles < 500; cycles++) begin
        @(negedge clock);
        if (dut.directory_controller.req_valid &&
            dut.directory_controller.same_line_active &&
            dut.directory_controller.req_opcode == REQ_GETS &&
            !dut.directory_controller.req_ready)
          break;
      end
      if (cycles == 500) $fatal(1, "R6 opcode probe did not reach the same-line guard");
      force dut.directory_controller.req_opcode = request_opcode_t'('1);
      @(posedge clock);
      #1;
      release dut.directory_controller.req_opcode;
      if (!directory_protocol_error || dut.directory_protocol_error_code != 4'd2 ||
          !fatal_error || cpu_resp_valid[0] || cpu_resp_valid[1] ||
          dut.dir_write_valid || dut.dir_grant_valid)
        $fatal(1, "R6 malformed same-line opcode escaped error isolation");

      @(negedge clock);
      reset = 1'b1;
      reference_clear();
      stall_mem_rd_req = 1'b0;
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      if (fatal_error || dut.monitor_l1_mshr_valid != '0 ||
          dut.monitor_directory_active_contexts != '0)
        $fatal(1, "R6 malformed same-line opcode leaked resources after reset");
      expect_reference_word(1, ADDRESS);
      $display("PASS: R6 malformed same-line opcode raised Directory error 2 and recovered on reset");
      $finish;
    end
