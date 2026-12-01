// legal/backpressure_cases.svh
// 1 legal scenarios.

 // cov_secondary_miss

// Keep one primary and one secondary miss outstanding on each core at the
// same time. This drives all four Directory MSHR contexts through a legal
// cacheable request path before the shared memory engine is released.
begin : cov_dual_core_secondary_mshrs
  logic [31:0] request_addr [0:1][0:1];
  logic [63:0] expected_data [0:1][0:1];
  logic response_seen [0:1][0:1];
  integer core;
  integer slot;
  integer wait_cycles;
  integer response_slot;
  integer response_count [0:1];

  cov_gap_reset();
  // Advance core 1's secondary-ID toggle through a checked real miss pair.
  // The following four-context overlap then exercises both low secondary-ID
  // bits in contexts 2 and 3 instead of repeatedly sampling the reset values.
  cov_secondary_miss_pair(1, 32'h00C0_0000, 32'h00C0_1000,
                          1'b0, 2'b00);
  if (dut.l1_cluster.cores[1].sec_txn_toggle_q !== 1'b1)
    $fatal(1, "core1 secondary transaction toggle did not advance before MSHR overlap");

  for (core = 0; core < 2; core++) begin
    request_addr[core][0] = 32'h00D0_0000 + 32'(core) * 32'h0000_2000 +
                            (core ? 32'h0000_0040 : 32'b0);
    request_addr[core][1] = request_addr[core][0] + 32'h0000_1000;
    for (slot = 0; slot < 2; slot++) begin
      reference_get(request_addr[core][slot], expected_data[core][slot]);
      response_seen[core][slot] = 1'b0;
    end
    response_count[core] = 0;
  end

  cpu_resp_ready[0] = 1'b0;
  cpu_resp_ready[1] = 1'b0;
  // Let the refill engine enqueue each memory request so it can move on to
  // the next Directory context, while holding responses until all four
  // contexts and refill MSHRs are allocated.
  force mem_rd_data_valid = 1'b0;
  for (core = 0; core < 2; core++) begin
    cpu_issue_only(core, request_addr[core][0], 1'b0, 8'h00, 64'b0);
    for (wait_cycles = 0; wait_cycles < 400; wait_cycles++) begin
      @(posedge clock);
      if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) ||
          (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state == 3'd2))
        break;
    end
    if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state != 3'd2) ||
        (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state != 3'd2))
      $fatal(1, "dual-core secondary setup core=%0d did not reach WAIT_GRANT", core);

    cpu_issue_only(core, request_addr[core][1], 1'b0, 8'h00, 64'b0);
    for (wait_cycles = 0; wait_cycles < 100; wait_cycles++) begin
      @(posedge clock);
      if ((core == 0 && dut.l1_cluster.cores[0].sec_state_q == 3'd2) ||
          (core == 1 && dut.l1_cluster.cores[1].sec_state_q == 3'd2))
        break;
    end
    if ((core == 0 && dut.l1_cluster.cores[0].sec_state_q != 3'd2) ||
        (core == 1 && dut.l1_cluster.cores[1].sec_state_q != 3'd2))
      $fatal(1, "dual-core secondary request was not accepted on core %0d", core);
  end

  for (wait_cycles = 0; wait_cycles < 200; wait_cycles++) begin
    @(posedge clock);
    if (dut.monitor_directory_active_contexts == 4'b1111)
      break;
  end
  if (dut.monitor_directory_active_contexts != 4'b1111)
    $fatal(1, "dual-core secondary traffic only activated Directory contexts %b",
           dut.monitor_directory_active_contexts);
  if (dut.directory_controller.contexts[2].context_i.line_addr_q[6] !== 1'b1 ||
      dut.directory_controller.grant_addr_ctx[2][6] !== 1'b1)
    $fatal(1, "core1 primary request did not set Directory context 2 address bit 6");
  if (dut.directory_controller.contexts[2].context_i.txn_id_q[0] !== 1'b1 ||
      dut.directory_controller.contexts[3].context_i.txn_id_q[0] !== 1'b1 ||
      dut.directory_controller.contexts[3].context_i.txn_id_q[2] !== 1'b1)
    $fatal(1, "Directory contexts 2/3 did not capture the advanced core1 transaction IDs");

  @(negedge clock);
  release mem_rd_data_valid;
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
  for (wait_cycles = 0; wait_cycles < 8000 &&
       (response_count[0] < 2 || response_count[1] < 2); wait_cycles++) begin
    @(posedge clock);
    for (core = 0; core < 2; core++) begin
      if (cpu_resp_valid[core] && cpu_resp_ready[core]) begin
        response_slot = -1;
        for (slot = 0; slot < 2; slot++) begin
          if (cpu_resp_addr[core] == request_addr[core][slot])
            response_slot = slot;
        end
        if (response_slot < 0 || response_seen[core][response_slot])
          $fatal(1, "unexpected or duplicate dual-core response core=%0d addr=%08x",
                 core, cpu_resp_addr[core]);
        if (cpu_resp_rdata[core] !== expected_data[core][response_slot])
          $fatal(1, "dual-core secondary data mismatch core=%0d slot=%0d got=%016x expected=%016x",
                 core, response_slot, cpu_resp_rdata[core], expected_data[core][response_slot]);
        response_seen[core][response_slot] = 1'b1;
        response_count[core]++;
      end
    end
  end
  if (response_count[0] != 2 || response_count[1] != 2)
    $fatal(1, "dual-core secondary responses missing counts=%0d/%0d",
           response_count[0], response_count[1]);

  for (wait_cycles = 0; wait_cycles < 1024; wait_cycles++) begin
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd0 &&
        dut.l1_cluster.cores[1].controller_cpu_state == 3'd0 &&
        dut.l1_cluster.cores[0].sec_state_q == 3'd0 &&
        dut.l1_cluster.cores[1].sec_state_q == 3'd0)
      break;
    @(posedge clock);
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd0 ||
      dut.l1_cluster.cores[1].controller_cpu_state != 3'd0 ||
      dut.l1_cluster.cores[0].sec_state_q != 3'd0 ||
      dut.l1_cluster.cores[1].sec_state_q != 3'd0)
    $fatal(1, "dual-core primary/secondary refill FSMs did not return to idle");

  for (core = 0; core < 2; core++) begin
    for (slot = 0; slot < 2; slot++)
      state_model_apply_cpu(core, request_addr[core][slot], 1'b0);
  end
  wait_l1_idle(2'b11);
  state_model_check_all();
  cov_gap_reset();
  $display("PASS: both cores complete primary and secondary misses through all four Directory MSHRs");
end
