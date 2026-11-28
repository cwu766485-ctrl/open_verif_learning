    // Exercise primary and secondary write commits while the primary refill
    // is held by legal external memory-request backpressure.
    if ($test$plusargs("r6_write_mshr_overlap")) begin : r6_write_mshr_overlap
      logic [31:0] r6_write_addr [0:1];
      logic [63:0] r6_write_data [0:1];
      logic [63:0] r6_ignored;
      logic r6_primary_store_seen;
      logic r6_secondary_store_seen;
      logic r6_primary_response_seen;
      logic r6_secondary_response_seen;
      integer r6_cycles;

      benchmark_measure_enable = 1'b0;
      inject_periodic_stalls = 1'b0;
      stall_mem_rd_req = 1'b0;
      stall_mem_rd_data = 1'b0;
      stall_mem_wr_req = 1'b0;
      stall_mem_wr_data = 1'b0;
      stall_mem_wr_rsp = 1'b0;
      stall_mmio_req = 1'b0;
      reference_clear();
      cpu_req_valid[0] = 1'b0;
      cpu_req_valid[1] = 1'b0;
      cpu_resp_ready[0] = 1'b0;
      cpu_resp_ready[1] = 1'b1;
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;

      r6_write_addr[0] = 32'h2000_1000;
      r6_write_addr[1] = 32'h2000_1040;
      r6_write_data[0] = 64'hA5A5_5A5A_1357_2468;
      r6_write_data[1] = 64'h5A5A_A5A5_89AB_CDEF;
      r6_primary_store_seen = 1'b0;
      r6_secondary_store_seen = 1'b0;
      r6_primary_response_seen = 1'b0;
      r6_secondary_response_seen = 1'b0;

      // The first write Miss is accepted normally, then the backing memory
      // stalls its request channel while the second legal Miss occupies the
      // distinct secondary L1 MSHR slot and a distinct Directory context.
      stall_mem_rd_req = 1'b1;
      cpu_issue_only(0, r6_write_addr[0] + 32'd24, 1'b1, 8'hFF,
                     r6_write_data[0]);
      for (r6_cycles = 0; r6_cycles < 500; r6_cycles++) begin
        @(posedge clock);
        if (mem_rd_req_valid && !mem_rd_req_ready) break;
      end
      if (!mem_rd_req_valid || mem_rd_req_ready)
        $fatal(1, "R6 first write Miss did not reach external memory backpressure");
      cpu_issue_only(0, r6_write_addr[1] + 32'd24, 1'b1, 8'hFF,
                     r6_write_data[1]);
      if (dut.monitor_l1_mshr_valid[1:0] != 2'b11)
        $fatal(1, "R6 primary/secondary write Misses were not both allocated");
      for (r6_cycles = 0; r6_cycles < 500; r6_cycles++) begin
        @(posedge clock);
        #1;
        if ($countones(dut.monitor_directory_active_contexts) >= 2)
          break;
      end
      if (r6_cycles == 500) begin
        $display("R6_WRITE_MSHR_DIAG: L1=%b issued=%b dir=%b secondary_req=%b/%b controller=%0d/%0d",
                 dut.monitor_l1_mshr_valid, dut.monitor_l1_mshr_issued,
                 dut.monitor_directory_active_contexts,
                 dut.l1_cluster.cores[0].secondary_dir_req_valid,
                 dut.l1_cluster.cores[0].secondary_dir_req_ready,
                 dut.l1_cluster.cores[0].controller_cpu_state,
                 dut.l1_cluster.cores[0].controller_snoop_state);
        $fatal(1, "R6 overlapping writes did not occupy distinct Directory contexts");
      end

      stall_mem_rd_req = 1'b0;
      for (r6_cycles = 0; r6_cycles < 3000; r6_cycles++) begin
        @(posedge clock);
        if (dut.l1_cluster.cores[0].ctrl_mshr_store_commit_pending)
          r6_primary_store_seen = 1'b1;
        if (dut.l1_cluster.cores[0].secondary_mshr_store_commit_pending)
          r6_secondary_store_seen = 1'b1;
        if (cpu_resp_valid[0] &&
            cpu_resp_addr[0] == r6_write_addr[0] + 32'd24) begin
          r6_primary_response_seen = 1'b1;
          break;
        end
      end
      if (!r6_primary_response_seen ||
          cpu_resp_write[0] !== 1'b1 || !r6_primary_store_seen)
        $fatal(1, "R6 primary write commit/response did not complete in order");
      @(negedge clock);
      cpu_resp_ready[0] = 1'b1;
      @(posedge clock);
      reference_write(r6_write_addr[0] + 32'd24, 8'hFF, r6_write_data[0]);
      state_model_apply_cpu(0, r6_write_addr[0] + 32'd24, 1'b1);
      @(negedge clock);
      cpu_resp_ready[0] = 1'b0;

      for (r6_cycles = 0; r6_cycles < 3000; r6_cycles++) begin
        @(posedge clock);
        if (dut.l1_cluster.cores[0].secondary_mshr_store_commit_pending)
          r6_secondary_store_seen = 1'b1;
        if (cpu_resp_valid[0] &&
            cpu_resp_addr[0] == r6_write_addr[1] + 32'd24) begin
          r6_secondary_response_seen = 1'b1;
          break;
        end
      end
      if (!r6_secondary_response_seen ||
          cpu_resp_write[0] !== 1'b1 || !r6_secondary_store_seen)
        $fatal(1, "R6 secondary write commit/response did not complete in order");
      @(negedge clock);
      cpu_resp_ready[0] = 1'b1;
      @(posedge clock);
      reference_write(r6_write_addr[1] + 32'd24, 8'hFF, r6_write_data[1]);
      state_model_apply_cpu(0, r6_write_addr[1] + 32'd24, 1'b1);
      @(negedge clock);

      expect_word(1, r6_write_addr[0] + 32'd24, r6_write_data[0]);
      expect_word(1, r6_write_addr[1] + 32'd24, r6_write_data[1]);
      if (dut.monitor_l1_mshr_valid != 4'b0000 || fatal_error)
        $fatal(1, "R6 primary/secondary writes left an MSHR or protocol error");
      state_model_check_all();
      $display("PASS: R6 overlapping primary/secondary write Misses committed in order under legal memory backpressure");
      $finish;
    end

`include "include/r6_branch_probes.svh"

    // Keep a real cross-core same-line miss outstanding while its peer's
    // Directory request reaches the active-line duplicate guard. The only
    // backpressure is on the external memory request channel.
    if ($test$plusargs("r6_same_line_miss_overlap")) begin : r6_same_line_miss_overlap
      logic [31:0] r6_addr;
      logic [63:0] r6_expected;
      logic r6_duplicate_seen;
      logic r6_response_seen [0:1];
      integer r6_cycles;
      integer r6_core;

      benchmark_measure_enable = 1'b0;
      inject_periodic_stalls = 1'b0;
      stall_mem_rd_req = 1'b0;
      stall_mem_rd_data = 1'b0;
      stall_mem_wr_req = 1'b0;
      stall_mem_wr_data = 1'b0;
      stall_mem_wr_rsp = 1'b0;
      stall_mmio_req = 1'b0;
      cpu_resp_ready[0] = 1'b1;
      cpu_resp_ready[1] = 1'b1;
      cpu_req_valid[0] = 1'b0;
      cpu_req_valid[1] = 1'b0;
      reference_clear();
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;

      r6_addr = 32'h0A20_1038;
      reference_get(r6_addr, r6_expected);
      r6_duplicate_seen = 1'b0;
      r6_response_seen[0] = 1'b0;
      r6_response_seen[1] = 1'b0;

      stall_mem_rd_req = 1'b1;
      cpu_issue_only(0, r6_addr, 1'b0, 8'h00, 64'b0);
      for (r6_cycles = 0; r6_cycles < 1000; r6_cycles++) begin
        @(posedge clock);
        if (mem_rd_req_valid && !mem_rd_req_ready) break;
      end
      if (r6_cycles == 1000)
        $fatal(1, "R6 same-line overlap first miss did not reach memory backpressure");

      cpu_issue_only(1, r6_addr, 1'b0, 8'h00, 64'b0);
      for (r6_cycles = 0; r6_cycles < 1000; r6_cycles++) begin
        @(posedge clock);
        if (dut.directory_controller.req_valid &&
            dut.directory_controller.duplicate_line &&
            dut.directory_controller.req_opcode == REQ_GETS &&
            line_align(dut.directory_controller.req_line_addr) == line_align(r6_addr) &&
            !dut.directory_controller.req_ready) begin
          r6_duplicate_seen = 1'b1;
          break;
        end
      end
      if (!r6_duplicate_seen)
        $fatal(1, "R6 same-line overlap never reached Directory duplicate guard: req=%b duplicate=%b active=%b addr=%08x",
               dut.directory_controller.req_valid,
               dut.directory_controller.duplicate_line,
               dut.monitor_directory_active_contexts,
               dut.directory_controller.req_line_addr);

      stall_mem_rd_req = 1'b0;
      for (r6_cycles = 0; r6_cycles < 6000; r6_cycles++) begin
        @(posedge clock);
        for (r6_core = 0; r6_core < 2; r6_core++) begin
          if (cpu_resp_valid[r6_core] && cpu_resp_ready[r6_core]) begin
            if (r6_response_seen[r6_core])
              $fatal(1, "R6 same-line overlap produced a duplicate response core=%0d", r6_core);
            if (cpu_resp_addr[r6_core] !== r6_addr ||
                cpu_resp_write[r6_core] !== 1'b0 ||
                cpu_resp_rdata[r6_core] !== r6_expected)
              $fatal(1, "R6 same-line overlap response mismatch core=%0d addr=%08x data=%016x expected=%016x",
                     r6_core, cpu_resp_addr[r6_core], cpu_resp_rdata[r6_core], r6_expected);
            r6_response_seen[r6_core] = 1'b1;
          end
        end
        if (r6_response_seen[0] && r6_response_seen[1]) break;
      end
      if (!r6_response_seen[0] || !r6_response_seen[1])
        $fatal(1, "R6 same-line overlap timed out responses=%b%b",
               r6_response_seen[1], r6_response_seen[0]);

      repeat (2) @(posedge clock);
      if (dut.monitor_directory_active_contexts != 4'b0000 ||
          dut.monitor_l1_mshr_valid != 4'b0000 || fatal_error ||
          directory_protocol_error || memory_adapter_protocol_error)
        $fatal(1, "R6 same-line overlap left protocol state/resources active");
      // The protocol monitor has already observed the peer SnoopRead and the
      // resulting E->S downgrade. Record that committed coherence result in
      // the independent reference model before the generic read/check tasks.
      state_model_set(r6_addr, 0, MESI_S);
      state_model_set(r6_addr, 1, MESI_S);
      expect_word(0, r6_addr, r6_expected);
      expect_word(1, r6_addr, r6_expected);
      expect_protocol_state(MESI_S, MESI_S, DIR_S, 2'b11, 1'b0);
      $display("R6_DUPLICATE_GUARD: active same-line GetS was held off until first refill committed");
      $display("PASS: R6 same-line cross-core misses serialized at Directory duplicate guard under legal memory backpressure");
      $finish;
    end

    // Legal, interface-driven closure for a shared MMIO arbitration guard and
    // inclusive-victim owner-data recovery. This mode never overrides a DUT signal.
    if ($test$plusargs("r6_legal_branch_closure")) begin : r6_legal_branch_closure
      logic [31:0] r6_mmio_addr [0:1];
      logic [31:0] r6_line_addr [0:8];
      logic [63:0] r6_dirty_data [0:3];
      logic [63:0] r6_expected;
      logic [63:0] r6_observed;
      logic r6_accepted [0:1];
      logic r6_response_seen [0:1];
      logic r6_victim_seen;
      integer r6_cycles;
      integer r6_core;
      integer r6_first_owner;
      integer r6_second_owner;
      integer r6_line;
      integer r6_mmio_count_before;

      benchmark_measure_enable = 1'b0;
      inject_periodic_stalls = 1'b0;
      stall_mem_rd_req = 1'b0;
      stall_mem_rd_data = 1'b0;
      stall_mem_wr_req = 1'b0;
      stall_mem_wr_data = 1'b0;
      stall_mem_wr_rsp = 1'b0;
      stall_mmio_req = 1'b0;
      reference_clear();

      // Present both legal MMIO requests in one cycle so the real router's
      // two-candidate arbitration branch chooses an owner and serializes them.
      r6_mmio_addr[0] = 32'h3000_0200;
      r6_mmio_addr[1] = 32'h3000_0280;
      r6_mmio_count_before = mmio_request_count;
      r6_accepted[0] = 1'b0;
      r6_accepted[1] = 1'b0;
      r6_first_owner = -1;
      cpu_resp_ready[0] = 1'b0;
      cpu_resp_ready[1] = 1'b0;
      @(negedge clock);
      for (r6_core = 0; r6_core < 2; r6_core++) begin
        cpu_req_valid[r6_core] = 1'b1;
        cpu_req_addr[r6_core] = r6_mmio_addr[r6_core];
        cpu_req_write[r6_core] = 1'b0;
        cpu_req_wmask[r6_core] = 8'h00;
        cpu_req_wdata[r6_core] = 64'b0;
      end
      for (r6_cycles = 0; r6_cycles < 1000; r6_cycles++) begin
        @(posedge clock);
        if (!(dut.mmio_router.mmio_candidates[0] &&
              dut.mmio_router.mmio_candidates[1]))
          $fatal(1, "R6 MMIO dual-candidate guard was not presented to the router");
        for (r6_core = 0; r6_core < 2; r6_core++) begin
          if (cpu_req_ready[r6_core]) begin
            r6_accepted[r6_core] = 1'b1;
            r6_first_owner = r6_core;
          end
        end
        @(negedge clock);
        for (r6_core = 0; r6_core < 2; r6_core++)
          if (r6_accepted[r6_core]) cpu_req_valid[r6_core] = 1'b0;
        if (r6_accepted[0] || r6_accepted[1]) break;
      end
      if (!r6_accepted[0] && !r6_accepted[1])
        $fatal(1, "R6 simultaneous MMIO candidates had no arbitration winner");
      r6_second_owner = 1 - r6_first_owner;
      r6_core = r6_first_owner;
      for (r6_cycles = 0; r6_cycles < 1000; r6_cycles++) begin
        @(posedge clock);
        if (cpu_resp_valid[r6_core]) break;
      end
      if (!cpu_resp_valid[r6_core])
        $fatal(1, "R6 first simultaneous MMIO response timed out core=%0d", r6_core);
      r6_expected = mmio_initial_word(r6_mmio_addr[r6_core]);
      r6_observed = cpu_resp_rdata[r6_core];
      if (cpu_resp_addr[r6_core] !== r6_mmio_addr[r6_core] ||
          cpu_resp_write[r6_core] !== 1'b0 || r6_observed !== r6_expected)
        $fatal(1, "R6 first simultaneous MMIO response mismatch core=%0d", r6_core);
      repeat (2) begin
        @(posedge clock);
        if (!cpu_resp_valid[r6_core] ||
            cpu_resp_addr[r6_core] !== r6_mmio_addr[r6_core] ||
            cpu_resp_rdata[r6_core] !== r6_observed)
          $fatal(1, "R6 first MMIO response changed while CPU Ready was low");
      end
      @(negedge clock);
      cpu_resp_ready[r6_core] = 1'b1;
      @(posedge clock);
      @(negedge clock);
      cpu_resp_ready[r6_core] = 1'b0;
      for (r6_cycles = 0; r6_cycles < 1000; r6_cycles++) begin
        @(posedge clock);
        if (cpu_req_ready[r6_second_owner]) break;
      end
      if (!cpu_req_ready[r6_second_owner])
        $fatal(1, "R6 second simultaneous MMIO request did not hand off");
      @(negedge clock);
      cpu_req_valid[r6_second_owner] = 1'b0;
      for (r6_cycles = 0; r6_cycles < 1000; r6_cycles++) begin
        @(posedge clock);
        if (cpu_resp_valid[r6_second_owner]) break;
      end
      if (!cpu_resp_valid[r6_second_owner])
        $fatal(1, "R6 second simultaneous MMIO response timed out");
      r6_expected = mmio_initial_word(r6_mmio_addr[r6_second_owner]);
      r6_observed = cpu_resp_rdata[r6_second_owner];
      if (cpu_resp_addr[r6_second_owner] !== r6_mmio_addr[r6_second_owner] ||
          cpu_resp_write[r6_second_owner] !== 1'b0 || r6_observed !== r6_expected)
        $fatal(1, "R6 second simultaneous MMIO response mismatch core=%0d", r6_second_owner);
      repeat (2) begin
        @(posedge clock);
        if (!cpu_resp_valid[r6_second_owner] ||
            cpu_resp_addr[r6_second_owner] !== r6_mmio_addr[r6_second_owner] ||
            cpu_resp_rdata[r6_second_owner] !== r6_observed)
          $fatal(1, "R6 second MMIO response changed while CPU Ready was low");
      end
      @(negedge clock);
      cpu_resp_ready[r6_second_owner] = 1'b1;
      @(posedge clock);
      @(negedge clock);
      cpu_resp_ready[r6_second_owner] = 1'b0;
      if (mmio_request_count != r6_mmio_count_before + 2 ||
          memory_read_count != 0 || fatal_error)
        $fatal(1, "R6 simultaneous MMIO arbitration/serialization did not complete");
      $display("PASS: R6 simultaneous MMIO candidates were arbitrated and both responses stayed stable");

      // Fill all eight ways of one L2 set with cacheable lines. The ninth
      // legal GetS selects an exclusive-owner victim; the engine must recover
      // owner data before replacing it. The directory's conservative dirty
      // bit is checked through the actual victim path and not assumed clean.
      @(negedge clock);
      reset = 1'b1;
      reference_clear();
      cpu_resp_ready[0] = 1'b1;
      cpu_resp_ready[1] = 1'b1;
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      for (r6_line = 0; r6_line < 9; r6_line++)
        r6_line_addr[r6_line] = 32'h0240_0000 + (32'(r6_line) * 32'h0000_8000);
      for (r6_line = 0; r6_line < 8; r6_line++) begin
        r6_core = r6_line % 2;
        cpu_access(r6_core, r6_line_addr[r6_line] + 32'd24,
                   1'b0, 8'h00, 64'b0, r6_observed);
        if (r6_observed !== memory_word(r6_line_addr[r6_line], 3'd3))
          $fatal(1, "R6 clean L2 victim fill data mismatch line=%0d", r6_line);
      end
      cpu_resp_ready[0] = 1'b0;
      cpu_issue_only(0, r6_line_addr[8] + 32'd24, 1'b0, 8'h00, 64'b0);
      r6_victim_seen = 1'b0;
      for (r6_cycles = 0; r6_cycles < 3000; r6_cycles++) begin
        @(negedge clock);
        if (dut.l2_alloc_victim_valid) begin
          r6_victim_seen = 1'b1;
        end
        if (dut.engine_state_q == 5'd4)
          r6_victim_seen = 1'b1;
        if (cpu_resp_valid[0]) break;
      end
      if (!r6_victim_seen || !cpu_resp_valid[0] || fatal_error)
        $fatal(1, "R6 L2 owner-data victim path was not observed or did not complete");
      cpu_resp_ready[0] = 1'b1;
      cpu_response_only(0, r6_line_addr[8] + 32'd24,
                        1'b0, 8'h00, 64'b0, r6_observed);
      if (r6_observed !== memory_word(r6_line_addr[8], 3'd3))
        $fatal(1, "R6 owner-data victim refill data mismatch");
      state_model_check_all();
      $display("PASS: R6 natural L2 set pressure recovered owner-data victim and preserved refill data");

      // Exercise a real four-way L1 replacement with Modified data. The five
      // lines share an L1 set; writes make every candidate a legal dirty
      // victim. Verify that the evicted data is observable by the other CPU.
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
      for (r6_line = 0; r6_line < 5; r6_line++)
        r6_line_addr[r6_line] = 32'h0280_0000 +
                                (32'(r6_line) * 32'h0000_2000);
      for (r6_line = 0; r6_line < 4; r6_line++) begin
        cpu_access(0, r6_line_addr[r6_line] + 32'd24,
                   1'b0, 8'h00, 64'b0, r6_observed);
        if (r6_observed !== memory_word(r6_line_addr[r6_line], 3'd3))
          $fatal(1, "R6 L1 replacement setup read mismatch line=%0d", r6_line);
        r6_dirty_data[r6_line] = 64'hD17A_0000_0000_0000 | 64'(r6_line);
      end
      for (r6_line = 0; r6_line < 4; r6_line++)
        cpu_access(0, r6_line_addr[r6_line] + 32'd24,
                   1'b1, 8'hFF, r6_dirty_data[r6_line], r6_observed);
      cpu_access(0, r6_line_addr[4] + 32'd24,
                 1'b0, 8'h00, 64'b0, r6_observed);
      if (r6_observed !== memory_word(r6_line_addr[4], 3'd3))
        $fatal(1, "R6 L1 replacement replay returned incorrect data");
      expect_word(1, r6_line_addr[0] + 32'd24, r6_dirty_data[0]);
      if (fatal_error)
        $fatal(1, "R6 dirty L1 replacement set an unexpected protocol error");
      state_model_check_all();
      $display("PASS: R6 legal L1 set conflict wrote back a Modified victim and replayed the miss");
      $finish;
    end

    // Isolated Snoop/Array boundary fault cases. The Snoop request is driven
    // at the real top-to-cluster interface and its Ready remains DUT-driven;
    // only the Array's line-read Hit response is corrupted in two cases.
    if ($test$plusargs("r6_snoop_boundary_faults")) begin : r6_snoop_boundary_faults
      logic [31:0] r6_addr;
      logic [63:0] r6_ignored;
      logic r6_expected_has_data;
      snoop_response_t r6_expected_rsp;
      integer r6_case;
      integer r6_cycles;

      benchmark_measure_enable = 1'b0;
      inject_periodic_stalls = 1'b0;
      for (r6_case = 0; r6_case < 4; r6_case++) begin
        r6_reset_for_boundary_injection();
        r6_addr = 32'h0640_0018 + (32'(r6_case) * 32'h0000_2000);
        cpu_access(0, r6_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
        if (r6_case == 0)
          cpu_access(1, r6_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
        else
          cpu_access(0, r6_addr, 1'b1, 8'hFF,
                     64'hA660_0000_0000_0000 | 64'(r6_case), r6_ignored);

        if (r6_case == 0) begin
          if (dut.l1_cluster.cores[0].l1_array.snoop_lookup_state != MESI_S)
            $fatal(1, "R6 Snoop boundary setup did not create a Shared line");
          r6_expected_rsp = SNOOP_RSP_ACK;
          r6_expected_has_data = 1'b0;
        end else if (r6_case == 2) begin
          if (dut.l1_cluster.cores[0].l1_array.snoop_lookup_state != MESI_M)
            $fatal(1, "R6 Snoop boundary setup did not create a Modified line");
          r6_expected_rsp = SNOOP_RSP_INV_ACK;
          r6_expected_has_data = 1'b0;
        end else if (r6_case == 1) begin
          if (dut.l1_cluster.cores[0].l1_array.snoop_lookup_state != MESI_M)
            $fatal(1, "R6 Snoop boundary setup did not create a Modified line");
          r6_expected_rsp = SNOOP_RSP_ACK;
          r6_expected_has_data = 1'b0;
        end

        @(negedge clock);
        if ((r6_case == 1) || (r6_case == 2))
          force dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_line_rd_hit = 1'b0;
        force dut.snoop_addr_core[0] = r6_addr;
        force dut.snoop_opcode_core[0] =
          (r6_case == 2) ? SNOOP_INVALIDATE : SNOOP_READ;
        force dut.snoop_txn_id_core[0] = TXN_ID_WIDTH'(r6_case + 1);
        force dut.snoop_valid_core[0] = 1'b1;
        #1;
        if (((r6_case == 1) || (r6_case == 2)) &&
            (dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_line_rd_hit !== 1'b0))
          $fatal(1, "R6 Array-to-SnoopEngine line-read miss injection did not reach the sampled port");
        if (!dut.snoop_ready_core[0])
          $fatal(1, "R6 Snoop boundary request was not accepted by the DUT");
        @(posedge clock);
        #1;
        @(negedge clock);
        release dut.snoop_valid_core[0];
        release dut.snoop_addr_core[0];
        release dut.snoop_opcode_core[0];
        release dut.snoop_txn_id_core[0];

        if (r6_case == 3) begin
          for (r6_cycles = 0; r6_cycles < 100; r6_cycles++) begin
            @(posedge clock);
            #1;
            if ((dut.monitor_l1_snoop_state[2:0] == 3'd3) &&
                dut.snoop_data_valid_core[0])
              break;
          end
          if (r6_cycles == 100 || dut.snoop_data_ready_core[0])
            $fatal(1, "R6 no-consumer SnoopData backpressure was not observed");
          repeat (3) begin
            @(posedge clock);
            #1;
            if (dut.monitor_l1_snoop_state[2:0] != 3'd3 ||
                !dut.snoop_data_valid_core[0] || dut.snoop_data_ready_core[0] ||
                dut.snoop_data_beat_idx_core[0] != 3'd0)
              $fatal(1, "R6 stalled SnoopData payload did not remain stable");
          end
        end else begin
          for (r6_cycles = 0; r6_cycles < 100; r6_cycles++) begin
            @(posedge clock);
            #1;
            if (dut.monitor_snoop_rsp_valid[0]) break;
          end
          if (r6_cycles == 100 ||
              dut.snoop_rsp_opcode_core[0] !== r6_expected_rsp ||
              dut.snoop_rsp_has_data_core[0] !== r6_expected_has_data)
            $fatal(1, "R6 Snoop boundary response mismatch case=%0d opcode=%0d has_data=%b",
                   r6_case, dut.snoop_rsp_opcode_core[0],
                   dut.snoop_rsp_has_data_core[0]);
          repeat (2) begin
            @(posedge clock);
            #1;
            if (!dut.monitor_snoop_rsp_valid[0] ||
                dut.snoop_rsp_opcode_core[0] !== r6_expected_rsp ||
                dut.monitor_snoop_rsp_ready[0])
              $fatal(1, "R6 unconsumed Snoop response was not held stable");
          end
          if ((r6_case == 1) || (r6_case == 2))
            release dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_line_rd_hit;
        end
        if (dut.l1_cluster.cores[0].l1_controller.snoop_protocol_error)
          $fatal(1, "R6 Snoop boundary response raised an unexpected protocol error");
        $display("PASS: R6 Snoop boundary isolation case=%0d", r6_case);
      end
      $display("PASS: R6 Snoop state decode, Array line-read race fallback, response hold, and SnoopData backpressure");
      $finish;
    end

    // Isolated fault injection at array/router module ports. Only malformed
    // Valid/payload combinations are injected; Ready and state registers are
    // left to the DUT. Each failing case is reset before the next probe.
    if ($test$plusargs("r6_array_boundary_faults")) begin : r6_array_boundary_faults
      logic [31:0] r6_addr;
      logic [63:0] r6_ignored;
      integer r6_entry;

      // A refill beat with a changed line address after a legal beat zero.
      r6_reset_for_boundary_injection();
      force dut.l1_cluster.cores[0].l1_array.refill_valid = 1'b1;
      force dut.l1_cluster.cores[0].l1_array.refill_line_addr = 32'h0100_0000;
      force dut.l1_cluster.cores[0].l1_array.refill_way = 2'd0;
      force dut.l1_cluster.cores[0].l1_array.refill_beat_idx = 3'd0;
      force dut.l1_cluster.cores[0].l1_array.refill_data = 64'h0123_4567_89AB_CDEF;
      force dut.l1_cluster.cores[0].l1_array.refill_last = 1'b0;
      @(posedge clock);
      #1;
      release dut.l1_cluster.cores[0].l1_array.refill_line_addr;
      force dut.l1_cluster.cores[0].l1_array.refill_line_addr = 32'h0100_0040;
      release dut.l1_cluster.cores[0].l1_array.refill_beat_idx;
      force dut.l1_cluster.cores[0].l1_array.refill_beat_idx = 3'd1;
      @(posedge clock);
      #1;
      release dut.l1_cluster.cores[0].l1_array.refill_valid;
      release dut.l1_cluster.cores[0].l1_array.refill_line_addr;
      release dut.l1_cluster.cores[0].l1_array.refill_way;
      release dut.l1_cluster.cores[0].l1_array.refill_beat_idx;
      release dut.l1_cluster.cores[0].l1_array.refill_data;
      release dut.l1_cluster.cores[0].l1_array.refill_last;
      if (!dut.l1_cluster.array_protocol_error[0])
        $fatal(1, "R6 malformed L1 refill address was not rejected");

      // CPU metadata update to a line absent from this array.
      r6_reset_for_boundary_injection();
      force dut.l1_cluster.cores[0].l1_array.cpu_meta_write_valid = 1'b1;
      force dut.l1_cluster.cores[0].l1_array.cpu_meta_write_line_addr = 32'h0140_0000;
      force dut.l1_cluster.cores[0].l1_array.cpu_meta_write_state = MESI_E;
      @(posedge clock);
      #1;
      release dut.l1_cluster.cores[0].l1_array.cpu_meta_write_valid;
      release dut.l1_cluster.cores[0].l1_array.cpu_meta_write_line_addr;
      release dut.l1_cluster.cores[0].l1_array.cpu_meta_write_state;
      if (!dut.l1_cluster.array_protocol_error[0])
        $fatal(1, "R6 absent-line L1 metadata update was not rejected");

      // Both sides of the absent-line snoop metadata guard: a legal-to-error
      // non-I update, followed by an idempotent invalidate of an absent line.
      r6_reset_for_boundary_injection();
      force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid = 1'b1;
      force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr = 32'h0180_0000;
      force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state = MESI_S;
      @(posedge clock);
      #1;
      release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid;
      release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr;
      release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state;
      if (!dut.l1_cluster.array_protocol_error[0])
        $fatal(1, "R6 absent-line L1 snoop state update was not rejected");

      r6_reset_for_boundary_injection();
      force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid = 1'b1;
      force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr = 32'h0180_0000;
      force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state = MESI_I;
      @(posedge clock);
      #1;
      release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid;
      release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr;
      release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state;
      if (dut.l1_cluster.array_protocol_error[0])
        $fatal(1, "R6 idempotent absent-line invalidate raised an array error");

      // Invalid write hit and invalid replacement read contracts.
      r6_reset_for_boundary_injection();
      force dut.l1_cluster.cores[0].l1_array.cpu_store_valid = 1'b1;
      force dut.l1_cluster.cores[0].l1_array.cpu_store_addr = 32'h01C0_0000;
      force dut.l1_cluster.cores[0].l1_array.cpu_store_way = 2'd0;
      force dut.l1_cluster.cores[0].l1_array.cpu_store_wmask = 8'hFF;
      force dut.l1_cluster.cores[0].l1_array.cpu_store_wdata = 64'hBAD0_BAD0_BAD0_BAD0;
      @(posedge clock);
      #1;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_valid;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_addr;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_way;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_wmask;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_wdata;
      if (!dut.l1_cluster.array_protocol_error[0])
        $fatal(1, "R6 invalid L1 store was not rejected");

      r6_reset_for_boundary_injection();
      force dut.l1_cluster.cores[0].l1_array.line_rd_valid = 1'b1;
      force dut.l1_cluster.cores[0].l1_array.line_rd_addr = 32'h0200_0000;
      force dut.l1_cluster.cores[0].l1_array.line_rd_miss_ok = 1'b0;
      @(posedge clock);
      #1;
      release dut.l1_cluster.cores[0].l1_array.line_rd_valid;
      release dut.l1_cluster.cores[0].l1_array.line_rd_addr;
      release dut.l1_cluster.cores[0].l1_array.line_rd_miss_ok;
      if (!dut.l1_cluster.array_protocol_error[0])
        $fatal(1, "R6 invalid L1 replacement read was not rejected");

      // Incoherent directory metadata, and invalidating a still-live entry.
      r6_reset_for_boundary_injection();
      force dut.l2_array.dir_write_valid = 1'b1;
      force dut.l2_array.dir_write_line_addr = 32'h0300_0000;
      force dut.l2_array.dir_write_state = DIR_S;
      force dut.l2_array.dir_write_sharers = 2'b00;
      force dut.l2_array.dir_write_owner_id = 1'b0;
      @(posedge clock);
      #1;
      release dut.l2_array.dir_write_valid;
      release dut.l2_array.dir_write_line_addr;
      release dut.l2_array.dir_write_state;
      release dut.l2_array.dir_write_sharers;
      release dut.l2_array.dir_write_owner_id;
      if (!dut.l2_array.protocol_error)
        $fatal(1, "R6 invalid L2 directory metadata was not rejected");

      r6_reset_for_boundary_injection();
      force dut.l2_array.dir_write_valid = 1'b1;
      force dut.l2_array.dir_write_line_addr = 32'h0340_0000;
      force dut.l2_array.dir_write_state = DIR_S;
      force dut.l2_array.dir_write_sharers = 2'b01;
      force dut.l2_array.dir_write_owner_id = 1'b0;
      @(posedge clock);
      #1;
      release dut.l2_array.dir_write_valid;
      release dut.l2_array.dir_write_line_addr;
      release dut.l2_array.dir_write_state;
      release dut.l2_array.dir_write_sharers;
      release dut.l2_array.dir_write_owner_id;
      force dut.l2_array.entry_invalidate_valid = 1'b1;
      force dut.l2_array.entry_invalidate_line_addr = 32'h0340_0000;
      @(posedge clock);
      #1;
      release dut.l2_array.entry_invalidate_valid;
      release dut.l2_array.entry_invalidate_line_addr;
      if (!dut.l2_array.protocol_error)
        $fatal(1, "R6 live L2 directory entry invalidation was not rejected");

      // One malformed beat after reset covers a nonzero first beat, the
      // rejected data-array write guard, and the single-beat dirty fallback.
      r6_reset_for_boundary_injection();
      force dut.l2_array.line_wr_valid = 1'b1;
      force dut.l2_array.line_wr_addr = 32'h0380_0000;
      force dut.l2_array.line_wr_dirty = 1'b1;
      force dut.l2_array.line_wr_beat_idx = 3'd7;
      force dut.l2_array.line_wr_data = 64'hFACE_CAFE_1234_5678;
      force dut.l2_array.line_wr_last = 1'b1;
      @(posedge clock);
      #1;
      release dut.l2_array.line_wr_valid;
      release dut.l2_array.line_wr_addr;
      release dut.l2_array.line_wr_dirty;
      release dut.l2_array.line_wr_beat_idx;
      release dut.l2_array.line_wr_data;
      release dut.l2_array.line_wr_last;
      if (!dut.l2_array.protocol_error)
        $fatal(1, "R6 malformed L2 data beat was not rejected");

      // Fill a real L2 set through legal metadata port handshakes. The ninth
      // line demonstrates the array's no-free-way branch without forcing any
      // internal allocator signal or state.
      r6_reset_for_boundary_injection();
      for (r6_entry = 0; r6_entry < 8; r6_entry++) begin
        r6_addr = 32'h0400_0000 + (32'(r6_entry) * 32'h0000_8000);
        force dut.l2_array.dir_write_valid = 1'b1;
        force dut.l2_array.dir_write_line_addr = r6_addr;
        force dut.l2_array.dir_write_state = DIR_S;
        force dut.l2_array.dir_write_sharers = 2'b01;
        force dut.l2_array.dir_write_owner_id = 1'b0;
        @(posedge clock);
        #1;
        if (!dut.l2_array.dir_write_ready)
          $fatal(1, "R6 legal L2 metadata seed entry %0d was not accepted", r6_entry);
        release dut.l2_array.dir_write_valid;
        release dut.l2_array.dir_write_line_addr;
        release dut.l2_array.dir_write_state;
        release dut.l2_array.dir_write_sharers;
        release dut.l2_array.dir_write_owner_id;
        @(negedge clock);
      end
      r6_addr = 32'h0400_0000 + (32'd8 * 32'h0000_8000);
      force dut.l2_array.line_wr_addr = r6_addr;
      #1;
      if (dut.l2_array.line_wr_free_found || dut.l2_array.line_wr_way != 0)
        $fatal(1, "R6 full-set L2 allocator did not select its specified fallback way");
      release dut.l2_array.line_wr_addr;

      // A response when the MMIO router has no owner is a malformed module
      // boundary response. It tests isolation without manufacturing state.
      r6_reset_for_boundary_injection();
      force dut.mmio_router.mmio_resp_valid = 1'b1;
      force dut.mmio_router.mmio_resp_rdata = 64'hBAD0_BAD0_BAD0_BAD0;
      @(posedge clock);
      #1;
      release dut.mmio_router.mmio_resp_valid;
      release dut.mmio_router.mmio_resp_rdata;
      if (!dut.mmio_router.protocol_error)
        $fatal(1, "R6 stray MMIO response was not rejected");

      // First acquire a real MESI_E line through the Main Top, then exercise
      // the L1Array's accepted-store E->M contract at its child port. The
      // store payload is legal; this is isolated array-boundary evidence,
      // separate from the end-to-end legal coverage profile.
      r6_reset_for_boundary_injection();
      r6_addr = 32'h0500_0018;
      cpu_access(0, r6_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
      r6_entry = -1;
      for (integer r6_way = 0; r6_way < 4; r6_way++) begin
        if (dut.l1_cluster.cores[0].l1_array.valid_array[r6_addr[12:6]][r6_way] &&
            (dut.l1_cluster.cores[0].l1_array.tag_array[r6_addr[12:6]][r6_way] ==
             r6_addr[31:13])) begin
          if (dut.l1_cluster.cores[0].l1_array.state_array[r6_addr[12:6]][r6_way] != MESI_E)
            $fatal(1, "R6 L1Array E->M setup ended in state=%0d",
                   dut.l1_cluster.cores[0].l1_array.state_array[r6_addr[12:6]][r6_way]);
          r6_entry = r6_way;
        end
      end
      if (r6_entry < 0)
        $fatal(1, "R6 L1Array E->M setup line was not resident");
      force dut.l1_cluster.cores[0].l1_array.cpu_store_valid = 1'b1;
      force dut.l1_cluster.cores[0].l1_array.cpu_store_addr = r6_addr;
      force dut.l1_cluster.cores[0].l1_array.cpu_store_way = 2'(r6_entry);
      force dut.l1_cluster.cores[0].l1_array.cpu_store_wmask = 8'hFF;
      force dut.l1_cluster.cores[0].l1_array.cpu_store_wdata = 64'hE2A0_0000_1234_5678;
      if (!dut.l1_cluster.cores[0].l1_array.cpu_store_ready)
        $fatal(1, "R6 L1Array legal E->M child-port store was not ready");
      @(posedge clock);
      #1;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_valid;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_addr;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_way;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_wmask;
      release dut.l1_cluster.cores[0].l1_array.cpu_store_wdata;
      if (dut.l1_cluster.cores[0].l1_array.state_array[r6_addr[12:6]][r6_entry] != MESI_M ||
          dut.l1_cluster.cores[0].l1_array.data_array[r6_addr[12:6]][r6_entry][r6_addr[5:3]] !=
            64'hE2A0_0000_1234_5678 || dut.l1_cluster.array_protocol_error[0])
        $fatal(1, "R6 L1Array accepted E->M store failed state/data/protocol checks");
      $display("PASS: R6 L1Array accepted E->M boundary store preserved state and data");

      $display("PASS: R6 isolated L1/L2 array and MMIO boundary error matrix");
      $finish;
    end

    // Round 6 error-state closure. Each injected fault is at an RTL module
    // boundary; no DUT state, Ready, or normal-path handshake is forced.
    if ($test$plusargs("r6_error_matrix")) begin : r6_error_matrix
      logic [63:0] r6_ignored;
      logic [31:0] r6_addr;
      logic [31:0] r6_owner_line;
      integer r6_target;
      integer r6_core;
      integer r6_context;
      integer r6_cycles;
      integer r6_fill;
      integer r6_owner;
      integer r6_requester;
      integer r6_active_mask;
      logic r6_injected;
      logic [31:0] r6_fill_addr;

      // MesiL1MissContext: malformed early-last on the refill input is a
      // protocol fault. Exercise CPU_ERROR in both primary and secondary
      // instances of both cores, then verify reset clears the failed MSHR.
      for (r6_target = 0; r6_target < 4; r6_target++) begin
        r6_core = r6_target / 2;
        r6_addr = 32'h1200_0000 + (32'(r6_target) * 32'h0000_2000);
        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        cpu_req_valid[0] = 1'b0;
        cpu_req_valid[1] = 1'b0;
        cpu_resp_ready[0] = 1'b1;
        cpu_resp_ready[1] = 1'b1;
        stall_mem_rd_req = 1'b1;
        stall_mem_rd_data = 1'b1;
        stall_mem_wr_rsp = 1'b0;
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;

        cpu_issue_only(r6_core, r6_addr, 1'b0, 8'h00, 64'b0);
        if (r6_target % 2) begin
          cpu_issue_only(r6_core, r6_addr + 32'h0000_0080,
                         1'b0, 8'h00, 64'b0);
        end
        stall_mem_rd_req = 1'b0;
        stall_mem_rd_data = 1'b0;
        if (r6_target % 2 == 0) begin
          r6_injected = 1'b0;
          for (r6_cycles = 0; r6_cycles < 3000; r6_cycles++) begin
            @(negedge clock);
            if ((r6_core == 0) &&
                (int'(dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_state_q) == 3) &&
                dut.l1_cluster.cores[0].l1_controller.cpu_context.grant_data_valid &&
                dut.l1_cluster.cores[0].l1_controller.cpu_context.grant_data_ready &&
                (dut.l1_cluster.cores[0].l1_controller.cpu_context.grant_data_beat_idx == 0)) begin
              force dut.l1_cluster.cores[0].l1_controller.cpu_context.grant_data_last = 1'b1;
              @(posedge clock);
              #1;
              release dut.l1_cluster.cores[0].l1_controller.cpu_context.grant_data_last;
              r6_injected = 1'b1;
              break;
            end else if ((r6_core == 1) &&
                (int'(dut.l1_cluster.cores[1].l1_controller.cpu_context.cpu_state_q) == 3) &&
                dut.l1_cluster.cores[1].l1_controller.cpu_context.grant_data_valid &&
                dut.l1_cluster.cores[1].l1_controller.cpu_context.grant_data_ready &&
                (dut.l1_cluster.cores[1].l1_controller.cpu_context.grant_data_beat_idx == 0)) begin
              force dut.l1_cluster.cores[1].l1_controller.cpu_context.grant_data_last = 1'b1;
              @(posedge clock);
              #1;
              release dut.l1_cluster.cores[1].l1_controller.cpu_context.grant_data_last;
              r6_injected = 1'b1;
              break;
            end
          end
        end else if (r6_core == 0) begin
          r6_injected = 1'b0;
          for (r6_cycles = 0; r6_cycles < 5000; r6_cycles++) begin
            @(negedge clock);
            if ((int'(dut.l1_cluster.cores[0].secondary_miss_context.cpu_state_q) == 3) &&
                dut.l1_cluster.cores[0].secondary_miss_context.grant_data_valid &&
                dut.l1_cluster.cores[0].secondary_miss_context.grant_data_ready &&
                (dut.l1_cluster.cores[0].secondary_miss_context.grant_data_beat_idx == 0)) begin
              force dut.l1_cluster.cores[0].secondary_miss_context.grant_data_last = 1'b1;
              @(posedge clock);
              #1;
              release dut.l1_cluster.cores[0].secondary_miss_context.grant_data_last;
              r6_injected = 1'b1;
              break;
            end
            if (dut.l1_cluster.cores[0].l1_controller.cpu_context.grant_data_valid)
              stall_mem_rd_data = 1'b0;
          end
        end else begin
          r6_injected = 1'b0;
          for (r6_cycles = 0; r6_cycles < 5000; r6_cycles++) begin
            @(negedge clock);
            if ((int'(dut.l1_cluster.cores[1].secondary_miss_context.cpu_state_q) == 3) &&
                dut.l1_cluster.cores[1].secondary_miss_context.grant_data_valid &&
                dut.l1_cluster.cores[1].secondary_miss_context.grant_data_ready &&
                (dut.l1_cluster.cores[1].secondary_miss_context.grant_data_beat_idx == 0)) begin
              force dut.l1_cluster.cores[1].secondary_miss_context.grant_data_last = 1'b1;
              @(posedge clock);
              #1;
              release dut.l1_cluster.cores[1].secondary_miss_context.grant_data_last;
              r6_injected = 1'b1;
              break;
            end
            if (dut.l1_cluster.cores[1].l1_controller.cpu_context.grant_data_valid)
              stall_mem_rd_data = 1'b0;
          end
        end

        if (!r6_injected)
          $fatal(1, "R6 CPU_ERROR injection did not reach first refill beat target=%0d", r6_target);
        stall_mem_rd_data = 1'b0;
        for (r6_cycles = 0; r6_cycles < 20; r6_cycles++) begin
          @(posedge clock);
          #1;
          if ((r6_target % 2 == 0 && r6_core == 0 &&
               int'(dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_state_q) == 6) ||
              (r6_target % 2 == 0 && r6_core == 1 &&
               int'(dut.l1_cluster.cores[1].l1_controller.cpu_context.cpu_state_q) == 6) ||
              (r6_target % 2 == 1 && r6_core == 0 &&
               int'(dut.l1_cluster.cores[0].secondary_miss_context.cpu_state_q) == 6) ||
              (r6_target % 2 == 1 && r6_core == 1 &&
               int'(dut.l1_cluster.cores[1].secondary_miss_context.cpu_state_q) == 6))
              break;
        end
        if (!fatal_error || cpu_resp_valid[r6_core] || dut.dir_grant_commit_valid)
          $fatal(1, "R6 CPU_ERROR isolation failed target=%0d fatal=%b response=%b commit=%b",
                 r6_target, fatal_error, cpu_resp_valid[r6_core], dut.dir_grant_commit_valid);
        $display("PASS: R6 CPU_ERROR target=%0d core=%0d context=%s error isolated without response or commit",
                 r6_target, r6_core, (r6_target % 2) ? "secondary" : "primary");

        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        stall_mem_rd_req = 1'b0;
        stall_mem_rd_data = 1'b0;
        if (fatal_error || dut.monitor_l1_mshr_valid != 4'b0000 ||
            dut.monitor_directory_active_contexts != 4'b0000)
          $fatal(1, "R6 CPU_ERROR reset cleanup failed target=%0d", r6_target);
        cpu_access(r6_core, r6_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
        if (r6_ignored !== memory_word(r6_addr, 3'd0))
          $fatal(1, "R6 CPU_ERROR recovery read mismatch target=%0d", r6_target);
      end

      // MesiL1SnoopEngine: early last on its line-data input must isolate the
      // requesting CPU and enter SNP_ERROR on each primary snoop engine.
      for (r6_core = 0; r6_core < 2; r6_core++) begin
        r6_owner = r6_core;
        r6_requester = 1 - r6_owner;
        r6_addr = 32'h1280_0000 + (32'(r6_core) * 32'h0000_2000);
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
        cpu_access(r6_owner, r6_addr, 1'b1, 8'hFF,
                   64'hA6E0_0000_0000_0000 | 64'(r6_core), r6_ignored);
        cpu_issue_only(r6_requester, r6_addr, 1'b0, 8'h00, 64'b0);
        r6_injected = 1'b0;
        for (r6_cycles = 0; r6_cycles < 3000; r6_cycles++) begin
          @(negedge clock);
          if (r6_core == 0 &&
              dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_data_valid &&
              dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_data_ready &&
              (dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_array_beat_idx == 0)) begin
            force dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_array_last = 1'b1;
            @(posedge clock);
            #1;
            release dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_array_last;
            r6_injected = 1'b1;
            break;
          end else if (r6_core == 1 &&
              dut.l1_cluster.cores[1].l1_controller.snoop_engine.snoop_data_valid &&
              dut.l1_cluster.cores[1].l1_controller.snoop_engine.snoop_data_ready &&
              (dut.l1_cluster.cores[1].l1_controller.snoop_engine.snoop_array_beat_idx == 0)) begin
            force dut.l1_cluster.cores[1].l1_controller.snoop_engine.snoop_array_last = 1'b1;
            @(posedge clock);
            #1;
            release dut.l1_cluster.cores[1].l1_controller.snoop_engine.snoop_array_last;
            r6_injected = 1'b1;
            break;
          end
        end
        if (!r6_injected)
          $fatal(1, "R6 SNP_ERROR injection missed first snoop-data beat core=%0d", r6_core);
        if (!fatal_error || cpu_resp_valid[r6_requester] || dut.dir_grant_commit_valid)
          $fatal(1, "R6 SNP_ERROR isolation failed owner=%0d", r6_owner);
        $display("PASS: R6 SNP_ERROR owner_core=%0d enters error without CPU response or Directory commit", r6_owner);
        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        if (fatal_error || dut.monitor_l1_mshr_valid != 4'b0000 ||
            dut.monitor_directory_active_contexts != 4'b0000)
          $fatal(1, "R6 SNP_ERROR reset cleanup failed owner=%0d", r6_owner);
        cpu_access(r6_requester, r6_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
        if (r6_ignored !== memory_word(r6_addr, 3'd0))
          $fatal(1, "R6 SNP_ERROR recovery read mismatch owner=%0d", r6_owner);
      end

      // DirectoryController DIR_ERROR: keep preceding contexts pending at
      // their ordinary external memory request, then put an owner-data
      // SnoopRead in each bank context in turn. The injected response is at
      // the snoop module boundary and all cleanup is performed by real reset.
      for (r6_context = 0; r6_context < 4; r6_context++) begin
        r6_owner = 0;
        r6_requester = 1;
        r6_owner_line = 32'h1400_0000 + (32'(r6_context) * 32'h0000_2000);
        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        cpu_req_valid[0] = 1'b0;
        cpu_req_valid[1] = 1'b0;
        cpu_resp_ready[0] = 1'b1;
        cpu_resp_ready[1] = 1'b1;
        stall_mem_rd_req = 1'b0;
        stall_mem_rd_data = 1'b0;
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        cpu_access(r6_owner, r6_owner_line, 1'b1, 8'hFF,
                   64'hD1CE_0008_0000_0000 | 64'(r6_context), r6_ignored);
        // Allow every read request to handshake so the memory-request
        // stability checker remains active; hold only returned data to keep
        // allocated contexts resident while the target context is selected.
        stall_mem_rd_req = 1'b0;
        stall_mem_rd_data = 1'b1;

        r6_active_mask = 0;
        for (r6_fill = 0; r6_fill < r6_context; r6_fill++) begin
          if ((r6_context == 3) && (r6_fill == 2)) begin
            r6_core = 1;
          end else begin
            r6_core = 0;
          end
          r6_fill_addr = 32'h1800_0000 + (32'(r6_context * 8 + r6_fill) * 32'h0000_0040);
          cpu_issue_only(r6_core, r6_fill_addr, 1'b0, 8'h00, 64'b0);
          r6_active_mask = (1 << (r6_fill + 1)) - 1;
          for (r6_cycles = 0; r6_cycles < 1000; r6_cycles++) begin
            @(posedge clock);
            #1;
            if (dut.monitor_directory_active_contexts == 4'(r6_active_mask))
              break;
          end
          if (r6_cycles == 1000)
            $fatal(1, "R6 DIR_ERROR setup did not allocate context=%0d filler=%0d mask=%b",
                   r6_context, r6_fill, dut.monitor_directory_active_contexts);
        end

        cpu_issue_only(r6_requester, r6_owner_line, 1'b0, 8'h00, 64'b0);
        r6_injected = 1'b0;
        for (r6_cycles = 0; r6_cycles < 3000; r6_cycles++) begin
          @(negedge clock);
          if (dut.snoop_rsp_valid_core[r6_owner] &&
              dut.snoop_rsp_ready_core[r6_owner] &&
              (dut.snoop_rsp_opcode_core[r6_owner] == SNOOP_RSP_DATA)) begin
            if (r6_owner == 0) begin
              force dut.snoop_rsp_opcode_core[0] = snoop_response_t'(2'b11);
              @(posedge clock);
              #1;
              release dut.snoop_rsp_opcode_core[0];
            end else begin
              force dut.snoop_rsp_opcode_core[1] = snoop_response_t'(2'b11);
              @(posedge clock);
              #1;
              release dut.snoop_rsp_opcode_core[1];
            end
            r6_injected = 1'b1;
            break;
          end
        end
        if (!r6_injected)
          $fatal(1, "R6 DIR_ERROR injection missed SnoopRead response context=%0d", r6_context);
        for (r6_cycles = 0; r6_cycles < 20; r6_cycles++) begin
          @(posedge clock);
          #1;
          case (r6_context)
            0: r6_target = int'(dut.directory_controller.contexts[0].context_i.state_q);
            1: r6_target = int'(dut.directory_controller.contexts[1].context_i.state_q);
            2: r6_target = int'(dut.directory_controller.contexts[2].context_i.state_q);
            default: r6_target = int'(dut.directory_controller.contexts[3].context_i.state_q);
          endcase
          if (r6_target == 9)
            break;
        end
        if ((r6_target != 9) ||
            !dut.directory_protocol_error ||
            (dut.directory_protocol_error_code != 4'd8) ||
            cpu_resp_valid[0] || cpu_resp_valid[1] || dut.dir_grant_commit_valid)
          $fatal(1, "R6 DIR_ERROR isolation/context check failed target=%0d code=%0d state=%0d",
                 r6_context, dut.directory_protocol_error_code, r6_target);
        $display("PASS: R6 DIR_ERROR context=%0d code=8; no CPU response or grant commit", r6_context);

        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        stall_mem_rd_req = 1'b0;
        stall_mem_rd_data = 1'b0;
        if (fatal_error || dut.monitor_l1_mshr_valid != 4'b0000 ||
            dut.monitor_directory_active_contexts != 4'b0000)
          $fatal(1, "R6 DIR_ERROR reset cleanup failed context=%0d", r6_context);
        cpu_access(r6_owner, r6_owner_line, 1'b0, 8'h00, 64'b0, r6_ignored);
        if (r6_ignored !== memory_word(r6_owner_line, 3'd0))
          $fatal(1, "R6 DIR_ERROR recovery read mismatch context=%0d", r6_context);
      end

      $display("PASS: R6 Error Injection Matrix exercised 4 CPU_ERROR, 2 SNP_ERROR, and 4 DIR_ERROR FSM instances with isolated recovery");
      $finish;
    end

    // Exercise SharedLineEngine protocol guards through malformed external
    // memory responses and corrupted L2/Directory child-port data. Ready and
    // engine state are never forced.
    if ($test$plusargs("r6_engine_protocol_faults")) begin : r6_engine_protocol_faults
      logic r6_found;
      logic [31:0] r6_addr;
      logic [31:0] r6_l2_addr [0:8];
      logic [63:0] r6_ignored;
      logic [63:0] r6_dirty_data;
      logic [3:0] r6_bad_txn;
      integer r6_wait;
      integer r6_line;

      // Corrupt a real memory refill response ID at the external memory port.
      @(negedge clock);
      reset = 1'b1;
      reference_clear();
      cpu_req_valid[0] = 1'b0;
      cpu_req_valid[1] = 1'b0;
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      r6_addr = 32'h1F00_0000;
      cpu_issue_only(0, r6_addr, 1'b0, 8'h00, 64'b0);
      r6_found = 1'b0;
      for (r6_wait = 0; r6_wait < 2000; r6_wait++) begin
        @(negedge clock);
        if (mem_rd_data_valid && mem_rd_data_ready) begin
          r6_bad_txn = (mem_rd_data_txn_id == 4'd0) ? 4'd1 : 4'd0;
          force mem_rd_data_txn_id = r6_bad_txn;
          @(posedge clock);
          #1;
          release mem_rd_data_txn_id;
          r6_found = 1'b1;
          break;
        end
      end
      if (!r6_found || !memory_adapter_protocol_error || !fatal_error ||
          cpu_resp_valid[0] || dut.dir_grant_commit_valid)
        $fatal(1, "R6 wrong memory read ID was not isolated found=%b proto=%b fatal=%b",
               r6_found, memory_adapter_protocol_error, fatal_error);
      $display("PASS: R6 corrupt external refill transaction ID entered SharedLineEngine error without CPU response/commit");
      @(negedge clock);
      reset = 1'b1;
      reference_clear();
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      cpu_access(0, r6_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
      if (r6_ignored !== memory_word(r6_addr, 3'd0))
        $fatal(1, "R6 wrong-ID reset recovery data mismatch");

      // Corrupt the transfer-kind and victim-metadata payloads at the
      // Directory/L2-array to SharedLineEngine boundary.
      for (r6_line = 0; r6_line < 2; r6_line++) begin
        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        cpu_req_valid[0] = 1'b0;
        cpu_req_valid[1] = 1'b0;
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        r6_addr = 32'h1F20_0000 + (32'(r6_line) * 32'h0000_2000);
        cpu_issue_only(0, r6_addr, 1'b0, 8'h00, 64'b0);
        r6_found = 1'b0;
        for (r6_wait = 0; r6_wait < 1000; r6_wait++) begin
          @(negedge clock);
          if (dut.dir_xfer_start_valid && dut.dir_xfer_start_ready) begin
            if (r6_line == 0) begin
              force dut.shared_line_engine.dir_xfer_kind = line_xfer_kind_t'(2'b10);
            end else begin
              force dut.shared_line_engine.l2_alloc_victim_valid = 1'b1;
              force dut.shared_line_engine.l2_alloc_victim_state = directory_state_t'(2'b01);
              force dut.shared_line_engine.l2_alloc_victim_sharers = 2'b00;
              force dut.shared_line_engine.l2_alloc_victim_owner = 1'b0;
            end
            @(posedge clock);
            #1;
            if (r6_line == 0) begin
              release dut.shared_line_engine.dir_xfer_kind;
            end else begin
              release dut.shared_line_engine.l2_alloc_victim_valid;
              release dut.shared_line_engine.l2_alloc_victim_state;
              release dut.shared_line_engine.l2_alloc_victim_sharers;
              release dut.shared_line_engine.l2_alloc_victim_owner;
            end
            r6_found = 1'b1;
            break;
          end
        end
        if (!r6_found || !memory_adapter_protocol_error || !fatal_error ||
            cpu_resp_valid[0] || dut.dir_grant_commit_valid)
          $fatal(1, "R6 SharedLineEngine fault case=%0d failed found=%b proto=%b fatal=%b",
                 r6_line, r6_found, memory_adapter_protocol_error, fatal_error);
        $display("PASS: R6 SharedLineEngine malformed transfer/victim metadata case=%0d isolated", r6_line);
        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        cpu_access(0, r6_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
        if (r6_ignored !== memory_word(r6_addr, 3'd0))
          $fatal(1, "R6 SharedLineEngine reset recovery mismatch case=%0d", r6_line);
      end

      // A corrupted L2 line-read hit response must be fail-stopped by the
      // SharedLineEngine before it can expose stale data as a grant.
      @(negedge clock);
      reset = 1'b1;
      reference_clear();
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      r6_addr = 32'h1F40_0000;
      cpu_issue_only(0, r6_addr, 1'b0, 8'h00, 64'b0);
      r6_found = 1'b0;
      for (r6_wait = 0; r6_wait < 3000; r6_wait++) begin
        @(negedge clock);
        if (dut.dir_grant_valid && dut.dir_grant_ready && dut.dir_grant_has_data &&
            dut.l2_line_rd_valid && dut.l2_line_rd_ready) begin
          force dut.shared_line_engine.l2_line_rd_hit = 1'b0;
          @(posedge clock);
          #1;
          release dut.shared_line_engine.l2_line_rd_hit;
          r6_found = 1'b1;
          break;
        end
      end
      if (!r6_found || !memory_adapter_protocol_error || !fatal_error ||
          cpu_resp_valid[0] || dut.dir_grant_commit_valid)
        $fatal(1, "R6 false L2 read-hit fault was not isolated found=%b proto=%b fatal=%b",
               r6_found, memory_adapter_protocol_error, fatal_error);
      $display("PASS: R6 false L2 line-read hit is rejected before grant data/commit");

      // First verify the real dirty-L2-victim precondition, then inject a
      // wrong write-response ID at the external memory interface.
      @(negedge clock);
      reset = 1'b1;
      reference_clear();
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      for (r6_line = 0; r6_line <= 8; r6_line++)
        r6_l2_addr[r6_line] = 32'h0040_0000 + (32'(r6_line) * 32'h0000_8000);
      r6_dirty_data = 64'hCAFE_BABE_0123_4567;
      expect_word(0, r6_l2_addr[1] + 32'd24, memory_word(r6_l2_addr[1], 3'd3));
      expect_word(1, r6_l2_addr[0] + 32'd24, memory_word(r6_l2_addr[0], 3'd3));
      cpu_access(1, r6_l2_addr[0] + 32'd24, 1'b1, 8'hFF, r6_dirty_data, r6_ignored);
      for (r6_line = 2; r6_line <= 4; r6_line++)
        expect_word(0, r6_l2_addr[r6_line] + 32'd24, memory_word(r6_l2_addr[r6_line], 3'd3));
      for (r6_line = 5; r6_line <= 7; r6_line++)
        expect_word(1, r6_l2_addr[r6_line] + 32'd24, memory_word(r6_l2_addr[r6_line], 3'd3));
      cpu_access(1, r6_l2_addr[0] + 32'd24, 1'b1, 8'hFF, r6_dirty_data, r6_ignored);
      cpu_access(1, r6_l2_addr[5] + 32'd24, 1'b1, 8'hFF, r6_dirty_data, r6_ignored);
      cpu_access(1, r6_l2_addr[6] + 32'd24, 1'b1, 8'hFF, r6_dirty_data, r6_ignored);
      cpu_access(1, r6_l2_addr[7] + 32'd24, 1'b1, 8'hFF, r6_dirty_data, r6_ignored);
      cpu_issue_only(0, r6_l2_addr[8] + 32'd24, 1'b0, 8'h00, 64'b0);
      r6_found = 1'b0;
      for (r6_wait = 0; r6_wait < 3000; r6_wait++) begin
        @(negedge clock);
        if ((dut.engine_state_q == 5'd4) && memory_write_response_pending_q &&
            mem_wr_rsp_valid && mem_wr_rsp_ready) begin
          force dut.shared_line_engine.mem_wr_rsp_txn_id = dut.engine_txn_q ^ 4'd1;
          @(posedge clock);
          #1;
          release dut.shared_line_engine.mem_wr_rsp_txn_id;
          r6_found = 1'b1;
          break;
        end
      end
      if (!r6_found || !memory_adapter_protocol_error || !fatal_error ||
          cpu_resp_valid[0] || cpu_resp_valid[1] || dut.dir_grant_commit_valid)
        $fatal(1, "R6 wrong victim-write response ID was not isolated found=%b proto=%b fatal=%b engine=%0d",
               r6_found, memory_adapter_protocol_error, fatal_error, dut.engine_state_q);
      $display("PASS: R6 wrong dirty-victim memory response ID enters error without grant/commit");
      $display("PASS: R6 SharedLineEngine protocol fault batch completed all external/child-port injections");
      $finish;
    end

    // Exercise the victim snoop response ID, victim line-read hit and victim
    // write stream guards with a real dirty L2 owner victim. Only child-port
    // payloads are fault-injected; the DUT generates every Ready and state.
    if ($test$plusargs("r6_engine_guard_faults")) begin : r6_engine_guard_faults
      logic r6_found;
      logic [31:0] r6_base;
      logic [31:0] r6_recovery_addr;
      logic [63:0] r6_ignored;
      integer r6_case;
      integer r6_wait;
      integer r6_target;

      for (r6_case = 0; r6_case < 3; r6_case++) begin
        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        cpu_req_valid[0] = 1'b0;
        cpu_req_valid[1] = 1'b0;
        stall_mem_rd_req = 1'b0;
        stall_mem_rd_data = 1'b0;
        stall_mem_wr_req = 1'b0;
        stall_mem_wr_data = 1'b0;
        stall_mem_wr_rsp = 1'b0;
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        r6_base = 32'h0140_0000 + (32'(r6_case) * 32'h0010_0000);
        r6_prepare_dirty_l2_victim(r6_base);
        r6_found = 1'b0;
        for (r6_wait = 0; r6_wait < 4000; r6_wait++) begin
          @(negedge clock);
          case (r6_case)
            0: begin
              if (dut.shared_line_engine.victim_snoop_rsp_fire) begin
                r6_target = int'(dut.shared_line_engine.victim_snoop_target_q);
                if (r6_target == 0)
                  force dut.snoop_rsp_txn_id_core[0] = dut.engine_txn_q ^ 4'd1;
                else
                  force dut.snoop_rsp_txn_id_core[1] = dut.engine_txn_q ^ 4'd1;
                @(posedge clock);
                #1;
                if (r6_target == 0)
                  release dut.snoop_rsp_txn_id_core[0];
                else
                  release dut.snoop_rsp_txn_id_core[1];
                r6_found = 1'b1;
                break;
              end
            end
            1: begin
              if ((dut.engine_state_q == 5'd1) && dut.l2_line_rd_valid &&
                  dut.l2_line_rd_ready) begin
                force dut.shared_line_engine.l2_line_rd_hit = 1'b0;
                @(posedge clock);
                #1;
                release dut.shared_line_engine.l2_line_rd_hit;
                r6_found = 1'b1;
                break;
              end
            end
            default: begin
              if ((dut.engine_state_q == 5'd3) && mem_wr_data_valid &&
                  mem_wr_data_ready) begin
                force dut.shared_line_engine.mem_wr_data_beat_idx =
                  dut.shared_line_engine.victim_expected_beat_q + 3'd1;
                @(posedge clock);
                #1;
                release dut.shared_line_engine.mem_wr_data_beat_idx;
                r6_found = 1'b1;
                break;
              end
            end
          endcase
        end
        if (!r6_found || !memory_adapter_protocol_error || !fatal_error ||
            cpu_resp_valid[0] || cpu_resp_valid[1] || dut.dir_grant_commit_valid)
          $fatal(1, "R6 SharedLineEngine guard fault=%0d failed found=%b protocol=%b fatal=%b",
                 r6_case, r6_found, memory_adapter_protocol_error, fatal_error);
        $display("PASS: R6 SharedLineEngine dirty-victim guard fault=%0d isolated", r6_case);

        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        r6_recovery_addr = r6_base + 32'h0000_4000;
        expect_word(0, r6_recovery_addr, memory_word(r6_recovery_addr, 3'd0));
        cpu_access(0, r6_recovery_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
        if (r6_ignored !== memory_word(r6_recovery_addr, 3'd0))
          $fatal(1, "R6 SharedLineEngine guard recovery mismatch fault=%0d", r6_case);
      end
      $display("PASS: R6 SharedLineEngine victim response/read/write-stream guards reset and recover");
      $finish;
    end

    // Fault-inject malformed request/metadata/response values at the
    // DirectoryController child-module interface. This is protocol fault
    // testing only; no FSM state or Ready signal is forced.
    if ($test$plusargs("r6_directory_protocol_faults")) begin : r6_directory_protocol_faults
      logic r6_reached;
      logic [3:0] r6_expected_error;
      logic [3:0] r6_observed_error;
      logic [2:0] r6_opcode_bits;
      logic [1:0] r6_lookup_bits;
      logic [1:0] r6_sharers;
      logic r6_owner;
      logic r6_src;
      logic [1:0] r6_bad_response;
      integer r6_case;
      integer r6_wait;
      integer r6_state;

      for (r6_case = 0; r6_case < 21; r6_case++) begin
        r6_opcode_bits = 3'b000;
        r6_lookup_bits = 2'b00;
        r6_sharers = 2'b00;
        r6_owner = 1'b0;
        r6_src = 1'b0;
        r6_expected_error = 4'd0;
        r6_bad_response = 2'b00;
        case (r6_case)
          0: begin r6_opcode_bits = 3'b000; r6_owner = 1'b1; r6_expected_error = 4'd1; end
          1: begin r6_opcode_bits = 3'b000; r6_lookup_bits = 2'b11; r6_expected_error = 4'd2; end
          2: begin r6_opcode_bits = 3'b001; r6_lookup_bits = 2'b11; r6_expected_error = 4'd2; end
          3: begin r6_opcode_bits = 3'b010; r6_lookup_bits = 2'b01; r6_sharers = 2'b10; r6_expected_error = 4'd3; end
          4: begin r6_opcode_bits = 3'b010; r6_expected_error = 4'd4; end
          5: begin r6_opcode_bits = 3'b011; r6_lookup_bits = 2'b01; r6_sharers = 2'b10; r6_expected_error = 4'd5; end
          6: begin r6_opcode_bits = 3'b011; r6_lookup_bits = 2'b10; r6_owner = 1'b1; r6_expected_error = 4'd5; end
          7: begin r6_opcode_bits = 3'b100; r6_lookup_bits = 2'b01; r6_sharers = 2'b10; r6_expected_error = 4'd6; end
          8: begin r6_opcode_bits = 3'b101; r6_lookup_bits = 2'b10; r6_owner = 1'b1; r6_expected_error = 4'd7; end
          9: begin r6_opcode_bits = 3'b110; r6_expected_error = 4'd2; end
          10: begin r6_opcode_bits = 3'b001; r6_lookup_bits = 2'b01; r6_sharers = 2'b10; r6_bad_response = 2'b00; r6_expected_error = 4'd11; end
          11: begin r6_opcode_bits = 3'b001; r6_lookup_bits = 2'b10; r6_owner = 1'b1; r6_bad_response = 2'b11; r6_expected_error = 4'd10; end
          12: begin r6_opcode_bits = 3'b010; r6_lookup_bits = 2'b11; r6_expected_error = 4'd2; end
          13: begin r6_opcode_bits = 3'b011; r6_lookup_bits = 2'b10; r6_owner = 1'b1; r6_src = 1'b1; r6_expected_error = 4'd5; end
          14: begin r6_opcode_bits = 3'b011; r6_expected_error = 4'd0; end
          15: begin r6_opcode_bits = 3'b100; r6_expected_error = 4'd0; end
          16: begin r6_opcode_bits = 3'b001; r6_lookup_bits = 2'b10; r6_owner = 1'b0; r6_expected_error = 4'd0; end
          17: begin r6_opcode_bits = 3'b010; r6_lookup_bits = 2'b10; r6_owner = 1'b0; r6_expected_error = 4'd0; end
          18: begin r6_opcode_bits = 3'b001; r6_lookup_bits = 2'b01; r6_sharers = 2'b01; r6_expected_error = 4'd0; end
          19: begin r6_opcode_bits = 3'b000; r6_lookup_bits = 2'b10; r6_owner = 1'b1; r6_bad_response = 2'b00; r6_expected_error = 4'd0; end
          default: begin r6_opcode_bits = 3'b001; r6_lookup_bits = 2'b10; r6_owner = 1'b1; r6_bad_response = 2'b00; r6_expected_error = 4'd0; end
        endcase

        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        cpu_req_valid[0] = 1'b0;
        cpu_req_valid[1] = 1'b0;
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;

        force dut.directory_controller.contexts[0].context_i.req_valid = 1'b1;
        force dut.directory_controller.contexts[0].context_i.req_src_id = r6_src;
        force dut.directory_controller.contexts[0].context_i.req_opcode = request_opcode_t'(r6_opcode_bits);
        force dut.directory_controller.contexts[0].context_i.req_line_addr = 32'h1E00_0000 + (32'(r6_case) * 32'h0000_2000);
        force dut.directory_controller.contexts[0].context_i.req_txn_id = 4'h2;
        force dut.directory_controller.contexts[0].context_i.lookup_dir_state = directory_state_t'(r6_lookup_bits);
        force dut.directory_controller.contexts[0].context_i.lookup_sharers = r6_sharers;
        force dut.directory_controller.contexts[0].context_i.lookup_owner_id = r6_owner;
        if ((r6_case == 10) || (r6_case == 11) || (r6_case >= 19)) begin
          if (r6_case >= 19) begin
            force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
            force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = r6_owner;
            force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = 4'h2;
          end
          force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = snoop_response_t'(r6_bad_response);
        end

        r6_reached = 1'b0;
        for (r6_wait = 0; r6_wait < 3000; r6_wait++) begin
          @(negedge clock);
          r6_state = int'(dut.directory_controller.contexts[0].context_i.state_q);
          if (((r6_expected_error != 0) && (r6_state == 9)) ||
              ((r6_expected_error == 0) &&
               (((r6_case >= 19) && ((r6_state == 1) || (r6_state == 2))) ||
                ((r6_case < 19) && (r6_state >= 1) && (r6_state <= 8))))) begin
            r6_reached = 1'b1;
            break;
          end
        end
        r6_observed_error = dut.directory_controller.contexts[0].context_i.protocol_error_code;
        if (!r6_reached || (r6_observed_error != r6_expected_error) ||
            (r6_expected_error != 0 && (!dut.directory_controller.contexts[0].context_i.protocol_error ||
             dut.dir_grant_valid || dut.dir_grant_commit_valid || cpu_resp_valid[0] || cpu_resp_valid[1])) ||
            (r6_expected_error == 0 && (dut.directory_controller.contexts[0].context_i.protocol_error || fatal_error)))
          $fatal(1, "R6 Directory protocol case=%0d expected_error=%0d observed=%0d state=%0d grant=%b commit=%b",
                 r6_case, r6_expected_error, r6_observed_error, r6_state,
                 dut.dir_grant_valid, dut.dir_grant_commit_valid);
        $display("PASS: R6 Directory protocol case=%0d error_code=%0d", r6_case, r6_observed_error);

        release dut.directory_controller.contexts[0].context_i.req_valid;
        release dut.directory_controller.contexts[0].context_i.req_src_id;
        release dut.directory_controller.contexts[0].context_i.req_opcode;
        release dut.directory_controller.contexts[0].context_i.req_line_addr;
        release dut.directory_controller.contexts[0].context_i.req_txn_id;
        release dut.directory_controller.contexts[0].context_i.lookup_dir_state;
        release dut.directory_controller.contexts[0].context_i.lookup_sharers;
        release dut.directory_controller.contexts[0].context_i.lookup_owner_id;
        if ((r6_case == 10) || (r6_case == 11) || (r6_case >= 19))
          release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
        if (r6_case >= 19) begin
          release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
          release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
          release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
        end
        @(negedge clock);
        reset = 1'b1;
        reference_clear();
        repeat (3) @(posedge clock);
        @(negedge clock);
        reset = 1'b0;
        if (fatal_error || dut.monitor_directory_active_contexts != 4'b0000)
          $fatal(1, "R6 Directory protocol fault recovery failed case=%0d", r6_case);
      end
      $display("PASS: R6 Directory fault/legal-interface matrix covered metadata, request, Put, snoop, and recovery guards");
      $finish;
    end

    // Reset every legal transient state in all four Directory contexts. The
    // monitor observes state passively; requests and backpressure stay at the
    // external CPU/memory interfaces.
    if ($test$plusargs("r6_reset_directory")) begin : r6_reset_directory
      logic r6_reached;
      logic [31:0] r6_reset_line;
      logic [31:0] r6_fill_addr;
      integer r6_state;
      integer r6_context;
      integer r6_fill;
      integer r6_core;
      integer r6_wait;
      integer r6_active_mask;
      integer r6_observed_state;
      logic [63:0] r6_recovery_word;

      for (r6_context = 0; r6_context < 4; r6_context++) begin
        for (r6_state = 1; r6_state <= 8; r6_state++) begin
          @(negedge clock);
          reset = 1'b1;
          reference_clear();
          cpu_req_valid[0] = 1'b0;
          cpu_req_valid[1] = 1'b0;
          cpu_resp_ready[0] = 1'b1;
          cpu_resp_ready[1] = 1'b1;
          stall_mem_rd_req = 1'b0;
          stall_mem_rd_data = 1'b0;
          repeat (3) @(posedge clock);
          @(negedge clock);
          reset = 1'b0;

          r6_reset_line = 32'h1A00_0000 +
                          (32'(r6_context * 8 + r6_state) * 32'h0000_2000);
          if ((r6_state == 3) || (r6_state == 4)) begin
            // A real dirty owner makes the SnoopRead states reachable.
            cpu_access(0, r6_reset_line, 1'b1, 8'hFF,
                       64'hD1A0_0000_0000_0000 | 64'(r6_state), r6_recovery_word);
          end

          // Keep lower-numbered contexts occupied with accepted external
          // reads whose data return is held. This selects the requested bank
          // context without changing any internal Ready or state signal.
          stall_mem_rd_req = 1'b0;
          stall_mem_rd_data = 1'b1;
          r6_active_mask = 0;
          for (r6_fill = 0; r6_fill < r6_context; r6_fill++) begin
            if ((r6_context == 3) && (r6_fill == 2))
              r6_core = 1;
            else
              r6_core = 0;
            r6_fill_addr = 32'h1B00_0000 +
                           (32'(r6_context * 8 + r6_fill) * 32'h0000_0040);
            cpu_issue_only(r6_core, r6_fill_addr, 1'b0, 8'h00, 64'b0);
            r6_active_mask = (1 << (r6_fill + 1)) - 1;
            for (r6_wait = 0; r6_wait < 1000; r6_wait++) begin
              @(posedge clock);
              #1;
              if (dut.monitor_directory_active_contexts == 4'(r6_active_mask))
                break;
            end
            if (r6_wait == 1000)
              $fatal(1, "R6 reset setup failed to reserve context=%0d filler=%0d active=%b",
                     r6_context, r6_fill, dut.monitor_directory_active_contexts);
          end

          cpu_issue_only(1, r6_reset_line, 1'b0, 8'h00, 64'b0);
          // States 1-4 are visible before a refill completes; state 2 is held
          // by accepted-but-unreturned memory data. Later states need data.
          if (r6_state >= 5)
            stall_mem_rd_data = 1'b0;
          r6_reached = 1'b0;
          for (r6_wait = 0; r6_wait < 2000; r6_wait++) begin
            @(negedge clock);
            case (r6_context)
              0: r6_observed_state = int'(dut.directory_controller.contexts[0].context_i.state_q);
              1: r6_observed_state = int'(dut.directory_controller.contexts[1].context_i.state_q);
              2: r6_observed_state = int'(dut.directory_controller.contexts[2].context_i.state_q);
              default: r6_observed_state = int'(dut.directory_controller.contexts[3].context_i.state_q);
            endcase
            if (r6_observed_state == r6_state) begin
              r6_reached = 1'b1;
              break;
            end
          end
          if (!r6_reached)
            $fatal(1, "R6 reset probe failed context=%0d state=%0d", r6_context, r6_state);

          reset = 1'b1;
          reference_clear();
          repeat (3) @(posedge clock);
          @(negedge clock);
          reset = 1'b0;
          stall_mem_rd_req = 1'b0;
          stall_mem_rd_data = 1'b0;
          for (r6_wait = 0; r6_wait < 5; r6_wait++) begin
            @(posedge clock);
            #1;
            if (fatal_error || cpu_resp_valid[0] || cpu_resp_valid[1] ||
                dut.monitor_l1_mshr_valid != 4'b0000 ||
                dut.monitor_directory_active_contexts != 4'b0000)
              $fatal(1, "R6 reset leaked work context=%0d state=%0d", r6_context, r6_state);
          end
          cpu_access(1, r6_reset_line, 1'b0, 8'h00, 64'b0, r6_recovery_word);
          if (r6_recovery_word !== memory_word(r6_reset_line, 3'd0))
            $fatal(1, "R6 reset recovery mismatch context=%0d state=%0d", r6_context, r6_state);
          $display("PASS: R6 reset Directory context=%0d state=%0d recovered", r6_context, r6_state);
        end
      end
      $display("PASS: R6 reset-in-every-state exercised states 1-8 in all Directory contexts");
      $finish;
    end

    // Reset every reachable non-idle CPU primary/secondary miss state. The
    // waits are created by real requests and external memory/CPU backpressure.
    if ($test$plusargs("r6_reset_miss")) begin : r6_reset_miss
      logic r6_reached;
      logic [31:0] r6_base_addr;
      logic [31:0] r6_target_addr;
      logic [63:0] r6_recovery_word;
      integer r6_instance;
      integer r6_pass;
      integer r6_state;
      integer r6_core;
      integer r6_wait;
      integer r6_observed_state;

      for (r6_instance = 0; r6_instance < 4; r6_instance++) begin
        r6_core = r6_instance / 2;
        for (r6_pass = 0; r6_pass < 5; r6_pass++) begin
          r6_state = r6_pass + 1;
          @(negedge clock);
          reset = 1'b1;
          reference_clear();
          cpu_req_valid[0] = 1'b0;
          cpu_req_valid[1] = 1'b0;
          cpu_resp_ready[0] = (r6_state != 5);
          cpu_resp_ready[1] = (r6_state != 5);
          stall_mem_rd_req = 1'b0;
          // Hold the matching refill before its first beat to keep WAIT_GRANT
          // live. REFILL itself is sampled without stalling its internal sink.
          stall_mem_rd_data = (r6_state == 2);
          repeat (3) @(posedge clock);
          @(negedge clock);
          reset = 1'b0;
          r6_base_addr = 32'h1C00_0000 +
                         (32'(r6_instance * 4 + r6_pass) * 32'h0000_4000);
          r6_target_addr = (r6_instance % 2) ? r6_base_addr + 32'h80 : r6_base_addr;
          cpu_issue_only(r6_core, r6_base_addr, 1'b0, 8'h00, 64'b0);
          if (r6_instance % 2)
            cpu_issue_only(r6_core, r6_target_addr, 1'b0, 8'h00, 64'b0);

          r6_reached = 1'b0;
          for (r6_wait = 0; r6_wait < 2000; r6_wait++) begin
            @(negedge clock);
            case (r6_instance)
              0: r6_observed_state = int'(dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_state_q);
              1: r6_observed_state = int'(dut.l1_cluster.cores[0].secondary_miss_context.cpu_state_q);
              2: r6_observed_state = int'(dut.l1_cluster.cores[1].l1_controller.cpu_context.cpu_state_q);
              default: r6_observed_state = int'(dut.l1_cluster.cores[1].secondary_miss_context.cpu_state_q);
            endcase
            if (r6_observed_state == r6_state) begin
              r6_reached = 1'b1;
              break;
            end
          end
          if (!r6_reached)
            $fatal(1, "R6 CPU reset probe failed instance=%0d state=%0d", r6_instance, r6_state);

          reset = 1'b1;
          reference_clear();
          repeat (3) @(posedge clock);
          @(negedge clock);
          reset = 1'b0;
          for (r6_wait = 0; r6_wait < 5; r6_wait++) begin
            @(posedge clock);
            #1;
            if (fatal_error || cpu_resp_valid[0] || cpu_resp_valid[1] ||
                dut.monitor_l1_mshr_valid != 4'b0000 ||
                dut.monitor_directory_active_contexts != 4'b0000)
              $fatal(1, "R6 CPU reset leaked work instance=%0d state=%0d", r6_instance, r6_state);
          end
          cpu_resp_ready[0] = 1'b1;
          cpu_resp_ready[1] = 1'b1;
          stall_mem_rd_req = 1'b0;
          stall_mem_rd_data = 1'b0;
          cpu_access(r6_core, r6_target_addr, 1'b0, 8'h00, 64'b0, r6_recovery_word);
          if (r6_recovery_word !== memory_word(r6_target_addr, 3'd0))
            $fatal(1, "R6 CPU reset recovery mismatch instance=%0d state=%0d", r6_instance, r6_state);
          $display("PASS: R6 reset CPU miss context instance=%0d state=%0d recovered", r6_instance, r6_state);
        end
      end
      $display("PASS: R6 CPU miss reset probes exercised states 1-5 on all four instances");
      $finish;
    end

    // Reset both snoop engines while each reachable transient state is active.
    // SnoopRead uses a dirty owner; the SEND_RSP case first forms two Shared
    // copies and then issues a legal write upgrade to invalidate one sharer.
    if ($test$plusargs("r6_reset_snoop")) begin : r6_reset_snoop
      logic r6_reached;
      logic [31:0] r6_addr;
      logic [63:0] r6_ignored;
      logic [63:0] r6_recovery_word;
      integer r6_core;
      integer r6_state;
      integer r6_wait;
      integer r6_owner;
      integer r6_requester;
      integer r6_observed_state;

      for (r6_core = 0; r6_core < 2; r6_core++) begin
        r6_owner = r6_core;
        r6_requester = 1 - r6_owner;
        for (r6_state = 1; r6_state <= 4; r6_state++) begin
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
          r6_addr = 32'h1D00_0000 +
                    (32'(r6_core * 8 + r6_state) * 32'h0000_2000);
          cpu_access(r6_owner, r6_addr, 1'b1, 8'hFF,
                     64'h5A00_0000_0000_0000 | 64'(r6_core * 8 + r6_state), r6_ignored);
          if (r6_state == 1) begin
            cpu_access(r6_requester, r6_addr, 1'b0, 8'h00, 64'b0, r6_ignored);
            cpu_issue_only(r6_requester, r6_addr, 1'b1, 8'hFF,
                           64'h51A0_0000_0000_0000 | 64'(r6_core));
          end else begin
            cpu_issue_only(r6_requester, r6_addr, 1'b0, 8'h00, 64'b0);
          end

          r6_reached = 1'b0;
          for (r6_wait = 0; r6_wait < 3000; r6_wait++) begin
            @(negedge clock);
            if (r6_core == 0)
              r6_observed_state = int'(dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_state_q);
            else
              r6_observed_state = int'(dut.l1_cluster.cores[1].l1_controller.snoop_engine.snoop_state_q);
            if (r6_observed_state == r6_state) begin
              r6_reached = 1'b1;
              break;
            end
          end
          if (!r6_reached)
            $fatal(1, "R6 snoop reset probe failed core=%0d state=%0d", r6_core, r6_state);

          reset = 1'b1;
          reference_clear();
          repeat (3) @(posedge clock);
          @(negedge clock);
          reset = 1'b0;
          for (r6_wait = 0; r6_wait < 5; r6_wait++) begin
            @(posedge clock);
            #1;
            if (fatal_error || cpu_resp_valid[0] || cpu_resp_valid[1] ||
                dut.monitor_l1_mshr_valid != 4'b0000 ||
                dut.monitor_directory_active_contexts != 4'b0000)
              $fatal(1, "R6 snoop reset leaked work core=%0d state=%0d", r6_core, r6_state);
          end
          cpu_access(r6_owner, r6_addr, 1'b0, 8'h00, 64'b0, r6_recovery_word);
          if (r6_recovery_word !== memory_word(r6_addr, 3'd0))
            $fatal(1, "R6 snoop reset recovery mismatch core=%0d state=%0d", r6_core, r6_state);
          $display("PASS: R6 reset SnoopEngine core=%0d state=%0d recovered", r6_core, r6_state);
        end
      end
      $display("PASS: R6 reset-in-every-state exercised SnoopEngine states 1-4 in both instances");
      $finish;
    end
