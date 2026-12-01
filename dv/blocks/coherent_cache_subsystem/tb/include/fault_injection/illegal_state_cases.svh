// fault_injection/illegal_state_cases.svh
// 7 fault injection scenarios.

 // cov_replace_check

// 7. DualL1MesiCluster SEC FSM default (line 792)
//    Force sec_state_q to an invalid value (3'd7).
begin : cov_sec_default
  cov_gap_reset();
  @(negedge clock);
  dut.l1_cluster.cores[0].sec_state_q = 3'd7;
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].sec_state_q !== 3'd0)
    $fatal(1, "secondary FSM default did not recover to SEC_IDLE, state=%0d",
           dut.l1_cluster.cores[0].sec_state_q);
  cov_gap_reset();
  $display("PASS: DualL1MesiCluster SEC FSM default force-injection covered");
end // cov_sec_default

// 8. SharedLineEngine FSM default (lines 366-368)
//    Force engine_state_q to 5'd31 (invalid).
begin : cov_engine_default
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd31;
  @(posedge clock);
  @(negedge clock);
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.memory_adapter_protocol_error)
    $fatal(1, "SharedLineEngine default state=%0d protocol_error=%b",
           dut.shared_line_engine.engine_state_q,
           dut.memory_adapter_protocol_error);
  cov_gap_reset();
  $display("PASS: SharedLineEngine FSM default force-injection covered");
end // cov_engine_default

// 9. CpuMmioRouter FSM default (lines 162-164)
//    Force mmio_state_q to 2'd3 (invalid; only 0/1/2 are valid).
begin : cov_mmio_default
  cov_gap_reset();
  @(negedge clock);
  dut.mmio_router.mmio_state_q = 2'd3;
  @(posedge clock);
  @(negedge clock);
  if (dut.mmio_router.mmio_state_q !== 2'd0 ||
      !dut.mmio_router.protocol_error)
    $fatal(1, "MMIO state default did not recover and report error, state=%0d error=%b",
           dut.mmio_router.mmio_state_q, dut.mmio_router.protocol_error);
  cov_gap_reset();
  $display("PASS: CpuMmioRouter FSM default force-injection covered");
end // cov_mmio_default

// 10. MesiL1Controller CPU_ERROR + outer default (lines 352-357)
//     Force cpu_state_q to CPU_ERROR (stays stuck), then to 3'd7
//     (invalid → outer default).
// This profile forces CPU state encodings to exercise illegal-state recovery.
// The unforced coverage run skips it so FSM instrumentation observes real transitions.
`ifndef COHERENCE_COVERAGE_FSM_SAMPLE
if (!$test$plusargs("skip_cpu_state_force")) begin : cov_cpu_error_default
  cov_gap_reset();
  // CPU_ERROR follows CPU_RESP in the controller's declared state order.
  @(negedge clock);
  dut.l1_cluster.cores[0].l1_controller.cpu_state_q = 3'd6; // CPU_ERROR
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].l1_controller.cpu_state_q != 3'd6)
    $fatal(1, "CPU_ERROR state did not remain sticky");
  // Deposit invalid state (3'd7) for the outer default.
  dut.l1_cluster.cores[0].l1_controller.cpu_state_q = 3'd7;
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd0 ||
      !dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "CPU state default result state=%0d error=%b",
           dut.l1_cluster.cores[0].controller_cpu_state,
           dut.l1_cluster.cores[0].l1_controller.protocol_error);
  cov_gap_reset();
  $display("PASS: MesiL1Controller CPU_ERROR + outer default force-injection covered");
end // cov_cpu_error_default
`endif

// 11. MesiL1Controller SNP_ERROR + snoop default (lines 463-467)
//     Force snoop_state_q to SNP_ERROR (5'd6?), then to invalid.
begin : cov_snp_error_default
  cov_gap_reset();
  @(negedge clock);
  // SNP_ERROR follows SNP_META_WRITE in the controller's declared state order.
  dut.l1_cluster.cores[0].l1_controller.snoop_state_q = 3'd5; // SNP_ERROR
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd5)
    $fatal(1, "SNP_ERROR state did not remain sticky");
  dut.l1_cluster.cores[0].l1_controller.snoop_state_q = 3'd7; // invalid
  @(posedge clock);
  @(negedge clock);
  if (dut.l1_cluster.cores[0].controller_snoop_state != 3'd0 ||
      !dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "snoop state default did not recover to IDLE and latch protocol_error");
  cov_gap_reset();
  $display("PASS: MesiL1Controller SNP_ERROR + snoop default force-injection covered");
end // cov_snp_error_default

// 12. DirectoryController outer FSM default (lines 558-561)
//     Force context 0 state_q to 4'd15 (invalid).
begin : cov_dir_fsm_default
  cov_gap_reset();
  @(negedge clock);
  dut.directory_controller.contexts[0].context_i.state_q = 4'd15;
  @(posedge clock);
  @(negedge clock);
  if (dut.directory_controller.contexts[0].context_i.state_q !== 4'd9 ||
      !dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.protocol_error_code !== 4'd9)
    $fatal(1, "Directory FSM default state=%0d error=%b code=%0d",
           dut.directory_controller.contexts[0].context_i.state_q,
           dut.directory_controller.contexts[0].context_i.protocol_error,
           dut.directory_controller.contexts[0].context_i.protocol_error_code);
  cov_gap_reset();
  $display("PASS: DirectoryController outer FSM default force-injection covered");
end // cov_dir_invalid_opcode

// Exercise protocol-error storage in every Directory MSHR context. Each
// context remains fail-stopped after an error, so each error code is tested
// in a fresh reset epoch while the four requests within that epoch allocate
// contexts 0 through 3.
begin : cov_directory_error_context_toggle
  integer error_case;
  integer context_idx;
  logic [TXN_ID_WIDTH-1:0] expected_txn_id;
  logic [3:0] expected_code;
  request_opcode_t injected_opcode;
  directory_state_t injected_state;
  logic [1:0] injected_sharers;

  for (error_case = 0; error_case < 4; error_case++) begin
    cov_gap_reset();
    expected_code = 4'd0;
    injected_opcode = REQ_GETS;
    injected_state = DIR_I;
    injected_sharers = 2'b00;
    case (error_case)
      0: begin
        expected_code = 4'd1;
        injected_sharers = 2'b01;
      end
      1: begin
        expected_code = 4'd2;
        injected_state = directory_state_t'(2'd3);
      end
      2: begin
        expected_code = 4'd4;
        injected_opcode = REQ_UPGRADE;
      end
      default: expected_code = 4'd9;
    endcase

    if (error_case == 3)
      force dut.directory_controller.line_xfer_start_ready = 1'b0;
    for (context_idx = 0; context_idx < 4; context_idx++) begin
      cov_issue_directory_request(
        error_case == 3 ? REQ_GETS : injected_opcode,
        injected_state, injected_sharers, 1'b0, 1'b0,
        32'h0180_0000 + (32'(error_case) << 16) +
                        (32'(context_idx) << 12),
        TXN_ID_WIDTH'(context_idx + error_case * 4));
    end

    if (error_case == 3) begin
      if (dut.monitor_directory_active_contexts !== 4'b1111)
        $fatal(1, "Directory error setup did not allocate all contexts: %b",
               dut.monitor_directory_active_contexts);
      @(negedge clock);
      dut.directory_controller.contexts[0].context_i.state_q = 4'd15;
      dut.directory_controller.contexts[1].context_i.state_q = 4'd15;
      dut.directory_controller.contexts[2].context_i.state_q = 4'd15;
      dut.directory_controller.contexts[3].context_i.state_q = 4'd15;
      @(posedge clock);
      @(negedge clock);
      release dut.directory_controller.line_xfer_start_ready;
    end

    for (context_idx = 0; context_idx < 4; context_idx++) begin
      expected_txn_id = TXN_ID_WIDTH'(context_idx + error_case * 4);
      cov_expect_directory_context_error(context_idx, expected_code, expected_txn_id,
                                         "Directory multi-context error coverage");
    end
  end

  cov_gap_reset();
  begin : cov_illegal_state_post_reset_recovery
    logic [63:0] rec_wr_ignored;
    logic [63:0] rec_val;
    cpu_access(0, 32'h0190_0008, 1'b1, 8'hFF, 64'hA5A5_5A5A_1357_2468, rec_wr_ignored);
    cpu_access(1, 32'h0190_0008, 1'b0, 8'h00, 64'h0, rec_val);
    if (rec_val !== 64'hA5A5_5A5A_1357_2468 ||
        mmio_protocol_error || (|l1_controller_protocol_error) ||
        (|l1_array_protocol_error) || directory_protocol_error ||
        l2_protocol_error || memory_adapter_protocol_error)
      $fatal(1, "post-illegal-state reset recovery failed: data=%016x err=%b%b%b%b%b%b",
             rec_val, mmio_protocol_error, |l1_controller_protocol_error,
             |l1_array_protocol_error, directory_protocol_error,
             l2_protocol_error, memory_adapter_protocol_error);
  end
  $display("PASS: Directory error codes and transaction IDs toggle across all four MSHR contexts");
end
