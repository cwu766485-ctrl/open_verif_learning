// coverage_gap_tasks.svh
//
// Module-level task helpers used by the coverage-gap scenario includes (which are
// included inside the initial begin block of scenario_sequence.svh).
// This file is included at module scope in CoherentCacheSubsystem_tb.sv
// before scenario_sequence.svh.

task automatic cov_gap_reset;
  if (clock !== 1'b0)
    @(negedge clock);
  reset = 1'b1;
  reference_clear();
  stall_mem_rd_req  = 1'b0;
  stall_mem_wr_req  = 1'b0;
  stall_mem_wr_data = 1'b0;
  inject_next_mem_rd_error = 1'b0;
  inject_next_mem_wr_error = 1'b0;
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
  inject_periodic_stalls = 1'b0;
  repeat (3) @(posedge clock);
  @(negedge clock);
  reset = 1'b0;
endtask

task automatic cov_force_controller_request(
  input integer core,
  input logic valid,
  input logic hit,
  input mesi_state_t line_state,
  input logic [31:0] addr,
  input logic is_write,
  input logic resp_ready
);
  begin
    if (core == 0) begin
      force dut.l1_cluster.cores[0].l1_controller.cpu_req_valid = valid;
      force dut.l1_cluster.cores[0].l1_controller.cpu_req_hit = hit;
      force dut.l1_cluster.cores[0].l1_controller.cpu_req_line_state = line_state;
      force dut.l1_cluster.cores[0].l1_controller.cpu_req_addr = addr;
      force dut.l1_cluster.cores[0].l1_controller.cpu_req_write = is_write;
      force dut.l1_cluster.cores[0].l1_controller.cpu_resp_ready = resp_ready;
    end else begin
      force dut.l1_cluster.cores[1].l1_controller.cpu_req_valid = valid;
      force dut.l1_cluster.cores[1].l1_controller.cpu_req_hit = hit;
      force dut.l1_cluster.cores[1].l1_controller.cpu_req_line_state = line_state;
      force dut.l1_cluster.cores[1].l1_controller.cpu_req_addr = addr;
      force dut.l1_cluster.cores[1].l1_controller.cpu_req_write = is_write;
      force dut.l1_cluster.cores[1].l1_controller.cpu_resp_ready = resp_ready;
    end
  end
endtask

task automatic cov_force_controller_dir_ready(input integer core, input logic ready);
  begin
    if (core == 0)
      force dut.l1_cluster.cores[0].l1_controller.dir_req_ready = ready;
    else
      force dut.l1_cluster.cores[1].l1_controller.dir_req_ready = ready;
  end
endtask

task automatic cov_force_controller_grant(
  input integer core,
  input logic valid,
  input grant_opcode_t opcode,
  input logic [TXN_ID_WIDTH-1:0] txn_id
);
  begin
    if (core == 0) begin
      force dut.l1_cluster.cores[0].l1_controller.grant_valid = valid;
      force dut.l1_cluster.cores[0].l1_controller.grant_opcode = opcode;
      force dut.l1_cluster.cores[0].l1_controller.grant_txn_id = txn_id;
    end else begin
      force dut.l1_cluster.cores[1].l1_controller.grant_valid = valid;
      force dut.l1_cluster.cores[1].l1_controller.grant_opcode = opcode;
      force dut.l1_cluster.cores[1].l1_controller.grant_txn_id = txn_id;
    end
  end
endtask

task automatic cov_release_controller_inputs(input integer core);
  begin
    if (core == 0) begin
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_valid;
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_hit;
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_line_state;
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_addr;
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_write;
      release dut.l1_cluster.cores[0].l1_controller.cpu_resp_ready;
      release dut.l1_cluster.cores[0].l1_controller.cpu_meta_write_ready;
      release dut.l1_cluster.cores[0].l1_controller.dir_req_ready;
      release dut.l1_cluster.cores[0].l1_controller.grant_valid;
      release dut.l1_cluster.cores[0].l1_controller.grant_opcode;
      release dut.l1_cluster.cores[0].l1_controller.grant_txn_id;
    end else begin
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_valid;
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_hit;
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_line_state;
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_addr;
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_write;
      release dut.l1_cluster.cores[1].l1_controller.cpu_resp_ready;
      release dut.l1_cluster.cores[1].l1_controller.cpu_meta_write_ready;
      release dut.l1_cluster.cores[1].l1_controller.dir_req_ready;
      release dut.l1_cluster.cores[1].l1_controller.grant_valid;
      release dut.l1_cluster.cores[1].l1_controller.grant_opcode;
      release dut.l1_cluster.cores[1].l1_controller.grant_txn_id;
    end
  end
endtask

task automatic cov_release_controller_request(input integer core);
  begin
    if (core == 0) begin
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_valid;
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_hit;
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_line_state;
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_addr;
      release dut.l1_cluster.cores[0].l1_controller.cpu_req_write;
      release dut.l1_cluster.cores[0].l1_controller.cpu_resp_ready;
    end else begin
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_valid;
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_hit;
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_line_state;
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_addr;
      release dut.l1_cluster.cores[1].l1_controller.cpu_req_write;
      release dut.l1_cluster.cores[1].l1_controller.cpu_resp_ready;
    end
  end
endtask

task automatic cov_expect_controller_state(
  input integer core,
  input logic [2:0] expected_state,
  input string case_name
);
  logic [2:0] observed_state;
  begin
    if (core == 0)
      observed_state = dut.l1_cluster.cores[0].controller_cpu_state;
    else
      observed_state = dut.l1_cluster.cores[1].controller_cpu_state;
    if (observed_state !== expected_state)
      $fatal(1, "%s: core%0d state=%0d expected=%0d",
             case_name, core, observed_state, expected_state);
  end
endtask

task automatic cov_reset_controller_state(input integer core, input string case_name);
  begin
    reset = 1'b1;
    @(posedge clock);
    @(negedge clock);
    cov_expect_controller_state(core, 3'd0, case_name);
    cov_release_controller_inputs(core);
    cov_gap_reset();
  end
endtask

task automatic cov_controller_reset_path(input integer core, input logic [2:0] target_state);
  logic [31:0] test_addr;
  begin
    test_addr = 32'h0700_0000 + 32'(core) * 32'h0001_0000 +
                32'(target_state) * 32'h0000_0040;
    cov_gap_reset();

    if (target_state == 3'd1 || target_state == 3'd2 ||
        target_state == 3'd3 || target_state == 3'd4) begin
      cov_force_controller_request(core, 1'b1, 1'b0, MESI_I,
                                   test_addr, 1'b0, 1'b1);
      cov_force_controller_dir_ready(core, target_state != 3'd1);
      @(posedge clock);
      @(negedge clock);
      cov_release_controller_request(core);
      cov_expect_controller_state(core, 3'd1, "CPU_SEND_REQ setup");
      if (target_state != 3'd1) begin
        @(posedge clock);
        @(negedge clock);
        cov_expect_controller_state(core, 3'd2, "CPU_WAIT_GRANT setup");
      end
      if (target_state == 3'd3 || target_state == 3'd4) begin
        cov_force_controller_grant(
          core, 1'b1,
          target_state == 3'd3 ? GRANT_DATA_S : GRANT_M,
          '0
        );
        @(posedge clock);
        @(negedge clock);
        cov_release_controller_inputs(core);
        cov_expect_controller_state(core, target_state,
                                    target_state == 3'd3 ? "CPU_REFILL setup" : "CPU_META_WRITE setup");
      end
      if (target_state == 3'd4) begin
        if (core == 0)
          force dut.l1_cluster.cores[0].l1_controller.cpu_meta_write_ready = 1'b0;
        else
          force dut.l1_cluster.cores[1].l1_controller.cpu_meta_write_ready = 1'b0;
        @(posedge clock);
        @(negedge clock);
        cov_expect_controller_state(core, 3'd4, "CPU_META_WRITE backpressure");
        if (core == 0)
          release dut.l1_cluster.cores[0].l1_controller.cpu_meta_write_ready;
        else
          release dut.l1_cluster.cores[1].l1_controller.cpu_meta_write_ready;
      end
    end else if (target_state == 3'd5) begin
      cov_force_controller_request(core, 1'b1, 1'b1, MESI_S,
                                   test_addr, 1'b0, 1'b0);
      @(posedge clock);
      @(negedge clock);
      cov_release_controller_inputs(core);
      cov_expect_controller_state(core, 3'd5, "CPU_RESP setup");
    end else if (target_state == 3'd6) begin
      cov_force_controller_request(core, 1'b1, 1'b1, MESI_I,
                                   test_addr, 1'b0, 1'b1);
      @(posedge clock);
      @(negedge clock);
      cov_release_controller_inputs(core);
      cov_expect_controller_state(core, 3'd6, "CPU_ERROR setup");
    end else begin
      $fatal(1, "unsupported controller reset target state %0d", target_state);
    end

    cov_reset_controller_state(core, "controller reset transition");
  end
endtask

task automatic cov_issue_directory_request(
  input request_opcode_t opcode,
  input directory_state_t lookup_state,
  input logic [1:0] lookup_sharers,
  input logic lookup_owner,
  input logic src_id,
  input logic [31:0] line_addr,
  input logic [TXN_ID_WIDTH-1:0] txn_id
);
  begin
    @(negedge clock);
    force dut.directory_controller.lookup_hit = 1'b1;
    force dut.directory_controller.lookup_dir_state = lookup_state;
    force dut.directory_controller.lookup_sharers = lookup_sharers;
    force dut.directory_controller.lookup_owner_id = lookup_owner;
    force dut.directory_controller.req_src_id = src_id;
    force dut.directory_controller.req_opcode = opcode;
    force dut.directory_controller.req_line_addr = line_addr;
    force dut.directory_controller.req_txn_id = txn_id;
    force dut.directory_controller.req_valid = 1'b1;
    #1;
    if (!dut.directory_controller.req_ready)
      $fatal(1, "coverage injection: Directory request was not ready");
    @(posedge clock);
    @(negedge clock);
    release dut.directory_controller.req_valid;
    release dut.directory_controller.req_src_id;
    release dut.directory_controller.req_opcode;
    release dut.directory_controller.req_line_addr;
    release dut.directory_controller.req_txn_id;
    release dut.directory_controller.lookup_hit;
    release dut.directory_controller.lookup_dir_state;
    release dut.directory_controller.lookup_sharers;
    release dut.directory_controller.lookup_owner_id;
  end
endtask

task automatic cov_expect_directory_error(
  input logic [3:0] expected_code,
  input string case_name
);
  integer cycles;
  begin
    for (cycles = 0; cycles < 8; cycles = cycles + 1) begin
      @(negedge clock);
      if (dut.directory_controller.contexts[0].context_i.state_q == 4'd9 &&
          dut.directory_controller.contexts[0].context_i.protocol_error &&
          dut.directory_controller.contexts[0].context_i.protocol_error_code == expected_code)
        break;
    end
    if (cycles == 8)
      $fatal(1, "%s: expected DIR_ERROR code %0d, state=%0d error=%b code=%0d",
             case_name, expected_code,
             dut.directory_controller.contexts[0].context_i.state_q,
             dut.directory_controller.contexts[0].context_i.protocol_error,
             dut.directory_controller.contexts[0].context_i.protocol_error_code);
  end
endtask

task automatic cov_expect_directory_context_error(
  input integer context_idx,
  input logic [3:0] expected_code,
  input logic [TXN_ID_WIDTH-1:0] expected_txn_id,
  input string case_name
);
  integer cycles;
  begin
    case (context_idx)
      0: begin
        for (cycles = 0; cycles < 8; cycles++) begin
          @(negedge clock);
          if (dut.directory_controller.contexts[0].context_i.state_q == 4'd9 &&
              dut.directory_controller.contexts[0].context_i.protocol_error &&
              dut.directory_controller.contexts[0].context_i.protocol_error_code == expected_code)
            break;
        end
        if (cycles == 8 || dut.directory_controller.error_code_ctx[0] !== expected_code ||
            dut.directory_controller.contexts[0].context_i.txn_id_q !== expected_txn_id)
          $fatal(1, "%s context 0 code/txn mismatch code=%0d expected=%0d txn=%0h",
                 case_name, dut.directory_controller.error_code_ctx[0], expected_code,
                 dut.directory_controller.contexts[0].context_i.txn_id_q);
      end
      1: begin
        for (cycles = 0; cycles < 8; cycles++) begin
          @(negedge clock);
          if (dut.directory_controller.contexts[1].context_i.state_q == 4'd9 &&
              dut.directory_controller.contexts[1].context_i.protocol_error &&
              dut.directory_controller.contexts[1].context_i.protocol_error_code == expected_code)
            break;
        end
        if (cycles == 8 || dut.directory_controller.error_code_ctx[1] !== expected_code ||
            dut.directory_controller.contexts[1].context_i.txn_id_q !== expected_txn_id)
          $fatal(1, "%s context 1 code/txn mismatch code=%0d expected=%0d txn=%0h",
                 case_name, dut.directory_controller.error_code_ctx[1], expected_code,
                 dut.directory_controller.contexts[1].context_i.txn_id_q);
      end
      2: begin
        for (cycles = 0; cycles < 8; cycles++) begin
          @(negedge clock);
          if (dut.directory_controller.contexts[2].context_i.state_q == 4'd9 &&
              dut.directory_controller.contexts[2].context_i.protocol_error &&
              dut.directory_controller.contexts[2].context_i.protocol_error_code == expected_code)
            break;
        end
        if (cycles == 8 || dut.directory_controller.error_code_ctx[2] !== expected_code ||
            dut.directory_controller.contexts[2].context_i.txn_id_q !== expected_txn_id)
          $fatal(1, "%s context 2 code/txn mismatch code=%0d expected=%0d txn=%0h",
                 case_name, dut.directory_controller.error_code_ctx[2], expected_code,
                 dut.directory_controller.contexts[2].context_i.txn_id_q);
      end
      3: begin
        for (cycles = 0; cycles < 8; cycles++) begin
          @(negedge clock);
          if (dut.directory_controller.contexts[3].context_i.state_q == 4'd9 &&
              dut.directory_controller.contexts[3].context_i.protocol_error &&
              dut.directory_controller.contexts[3].context_i.protocol_error_code == expected_code)
            break;
        end
        if (cycles == 8 || dut.directory_controller.error_code_ctx[3] !== expected_code ||
            dut.directory_controller.contexts[3].context_i.txn_id_q !== expected_txn_id)
          $fatal(1, "%s context 3 code/txn mismatch code=%0d expected=%0d txn=%0h",
                 case_name, dut.directory_controller.error_code_ctx[3], expected_code,
                 dut.directory_controller.contexts[3].context_i.txn_id_q);
      end
      default: $fatal(1, "%s requested invalid Directory context %0d", case_name, context_idx);
    endcase
  end
endtask

task automatic cov_expect_directory_context_txn(
  input integer context_idx,
  input logic [TXN_ID_WIDTH-1:0] expected_txn_id,
  input string case_name
);
  begin
    case (context_idx)
      0: if (dut.directory_controller.contexts[0].context_i.txn_id_q !== expected_txn_id)
           $fatal(1, "%s context 0 txn=%0h expected=%0h", case_name,
                  dut.directory_controller.contexts[0].context_i.txn_id_q,
                  expected_txn_id);
      1: if (dut.directory_controller.contexts[1].context_i.txn_id_q !== expected_txn_id)
           $fatal(1, "%s context 1 txn=%0h expected=%0h", case_name,
                  dut.directory_controller.contexts[1].context_i.txn_id_q,
                  expected_txn_id);
      2: if (dut.directory_controller.contexts[2].context_i.txn_id_q !== expected_txn_id)
           $fatal(1, "%s context 2 txn=%0h expected=%0h", case_name,
                  dut.directory_controller.contexts[2].context_i.txn_id_q,
                  expected_txn_id);
      3: if (dut.directory_controller.contexts[3].context_i.txn_id_q !== expected_txn_id)
           $fatal(1, "%s context 3 txn=%0h expected=%0h", case_name,
                  dut.directory_controller.contexts[3].context_i.txn_id_q,
                  expected_txn_id);
      default: $fatal(1, "%s requested invalid Directory context %0d", case_name,
                      context_idx);
    endcase
  end
endtask

task automatic cov_wait_directory_snoop(
  input logic expected_must_be_data,
  input logic expected_opcode,
  input string case_name
);
  integer cycles;
  begin
    // Keep the synthetic context transaction local to DirectoryController.
    // The request/response pins are injected at that module boundary below.
    force dut.directory_controller.snoop_req_valid = 1'b0;
    for (cycles = 0; cycles < 500; cycles = cycles + 1) begin
      @(negedge clock);
      if (dut.directory_controller.contexts[0].context_i.state_q == 4'd3 ||
          dut.directory_controller.contexts[0].context_i.state_q == 4'd4)
        break;
    end
    if (cycles == 500)
      $fatal(1, "%s: Directory context 0 did not reach snoop send/wait, state=%0d error=%b code=%0d",
             case_name,
             dut.directory_controller.contexts[0].context_i.state_q,
             dut.directory_controller.contexts[0].context_i.protocol_error,
             dut.directory_controller.contexts[0].context_i.protocol_error_code);
    if (dut.directory_controller.contexts[0].context_i.snoop_response_must_be_data_q !==
          expected_must_be_data ||
        dut.directory_controller.contexts[0].context_i.snoop_opcode_q !== expected_opcode)
      $fatal(1, "%s: wrong snoop setup, must_be_data=%b opcode=%b",
             case_name,
             dut.directory_controller.contexts[0].context_i.snoop_response_must_be_data_q,
             dut.directory_controller.contexts[0].context_i.snoop_opcode_q);
    if (dut.directory_controller.contexts[0].context_i.state_q == 4'd3) begin
      force dut.directory_controller.contexts[0].context_i.snoop_req_ready = 1'b1;
      @(posedge clock);
      @(negedge clock);
      release dut.directory_controller.contexts[0].context_i.snoop_req_ready;
    end
    if (dut.directory_controller.contexts[0].context_i.state_q != 4'd4)
      $fatal(1, "%s: Directory did not enter DIR_WAIT_SNOOP after request accept", case_name);
    release dut.directory_controller.snoop_req_valid;
  end
endtask

task automatic cov_start_clean_victim_snoop(
  input logic [TXN_ID_WIDTH-1:0] txn_id
);
  begin
    cov_gap_reset();
    @(negedge clock);
    force dut.shared_line_engine.dir_xfer_start_valid = 1'b1;
    force dut.shared_line_engine.dir_xfer_start_ready = 1'b1;
    force dut.shared_line_engine.dir_xfer_kind = XFER_L2_REFILL;
    force dut.shared_line_engine.dir_xfer_addr = 32'h0900_0000;
    force dut.shared_line_engine.dir_xfer_txn_id = txn_id;
    force dut.shared_line_engine.dir_xfer_context_id = 2'd0;
    force dut.shared_line_engine.l2_lookup_hit = 1'b0;
    force dut.shared_line_engine.l2_alloc_victim_valid = 1'b1;
    force dut.shared_line_engine.l2_alloc_victim_state = DIR_S;
    force dut.shared_line_engine.l2_alloc_victim_sharers = 2'b01;
    force dut.shared_line_engine.l2_alloc_victim_owner = 1'b0;
    force dut.shared_line_engine.l2_alloc_victim_dirty = 1'b0;
    @(posedge clock);
    @(negedge clock);
    release dut.shared_line_engine.dir_xfer_start_valid;
    release dut.shared_line_engine.dir_xfer_start_ready;
    release dut.shared_line_engine.dir_xfer_kind;
    release dut.shared_line_engine.dir_xfer_addr;
    release dut.shared_line_engine.dir_xfer_txn_id;
    release dut.shared_line_engine.dir_xfer_context_id;
    release dut.shared_line_engine.l2_lookup_hit;
    release dut.shared_line_engine.l2_alloc_victim_valid;
    release dut.shared_line_engine.l2_alloc_victim_state;
    release dut.shared_line_engine.l2_alloc_victim_sharers;
    release dut.shared_line_engine.l2_alloc_victim_owner;
    release dut.shared_line_engine.l2_alloc_victim_dirty;
    if (dut.shared_line_engine.engine_state_q != 5'd12)
      $fatal(1, "clean DIR_S victim did not enter VICTIM_SNOOP_SEND");

    force dut.snoop_valid_core[0] = 1'b1;
    force dut.snoop_ready_core[0] = 1'b0;
    @(posedge clock);
    @(negedge clock);
    if (dut.shared_line_engine.engine_state_q != 5'd12 ||
        dut.shared_line_engine.memory_adapter_protocol_error)
      $fatal(1, "backpressured victim snoop did not remain pending");

    force dut.snoop_ready_core[0] = 1'b1;
    @(posedge clock);
    @(negedge clock);
    release dut.snoop_valid_core[0];
    release dut.snoop_ready_core[0];
    if (dut.shared_line_engine.engine_state_q != 5'd13)
      $fatal(1, "accepted victim snoop did not enter VICTIM_SNOOP_WAIT");
  end
endtask

task automatic cov_secondary_miss_pair(
  input integer core,
  input logic [31:0] primary_addr,
  input logic [31:0] secondary_addr,
  input logic check_secondary_way,
  input logic [1:0] expected_secondary_way
);
  logic [63:0] expected_primary;
  logic [63:0] expected_secondary;
  logic primary_seen;
  logic secondary_seen;
  integer wait_cycles;
  integer response_count;
  begin
    if ((core != 0) && (core != 1))
      $fatal(1, "unsupported secondary-miss core %0d", core);
    reference_get(primary_addr, expected_primary);
    reference_get(secondary_addr, expected_secondary);

    stall_mem_rd_req = 1'b1;
    cpu_resp_ready[core] = 1'b0;
    cpu_issue_only(core, primary_addr, 1'b0, 8'h00, 64'b0);
    for (wait_cycles = 0; wait_cycles < 400; wait_cycles++) begin
      @(posedge clock);
      if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) ||
          (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state == 3'd2))
        break;
    end
    if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state != 3'd2) ||
        (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state != 3'd2))
      $fatal(1,
             "secondary-miss core %0d did not reach WAIT_GRANT primary=%08x secondary=%08x",
             core, primary_addr, secondary_addr);

    cpu_issue_only(core, secondary_addr, 1'b0, 8'h00, 64'b0);
    for (wait_cycles = 0; wait_cycles < 100; wait_cycles++) begin
      @(posedge clock);
      if ((core == 0 && dut.l1_cluster.cores[0].sec_state_q != 3'd0) ||
          (core == 1 && dut.l1_cluster.cores[1].sec_state_q != 3'd0))
        break;
    end
    if ((core == 0 && dut.l1_cluster.cores[0].sec_state_q == 3'd0) ||
        (core == 1 && dut.l1_cluster.cores[1].sec_state_q == 3'd0))
      $fatal(1, "secondary-miss core %0d did not start", core);
    if (check_secondary_way &&
        ((core == 0 && dut.l1_cluster.cores[0].sec_way_q !== expected_secondary_way) ||
         (core == 1 && dut.l1_cluster.cores[1].sec_way_q !== expected_secondary_way)))
      $fatal(1, "secondary-miss core %0d selected way %0d expected %0d",
             core,
             core == 0 ? dut.l1_cluster.cores[0].sec_way_q :
                         dut.l1_cluster.cores[1].sec_way_q,
             expected_secondary_way);

    stall_mem_rd_req = 1'b0;
    cpu_resp_ready[core] = 1'b1;
    primary_seen = 1'b0;
    secondary_seen = 1'b0;
    response_count = 0;
    for (wait_cycles = 0; wait_cycles < 2000 && response_count < 2; wait_cycles++) begin
      @(posedge clock);
      if (cpu_resp_valid[core] && cpu_resp_ready[core]) begin
        response_count++;
        if (cpu_resp_addr[core] == primary_addr) begin
          primary_seen = 1'b1;
          if (cpu_resp_rdata[core] !== expected_primary)
            $fatal(1, "secondary-miss primary response core=%0d got=%016x expected=%016x",
                   core, cpu_resp_rdata[core], expected_primary);
        end else if (cpu_resp_addr[core] == secondary_addr) begin
          secondary_seen = 1'b1;
          if (cpu_resp_rdata[core] !== expected_secondary)
            $fatal(1, "secondary-miss secondary response core=%0d got=%016x expected=%016x",
                   core, cpu_resp_rdata[core], expected_secondary);
        end else begin
          $fatal(1, "secondary-miss core %0d returned unexpected address %08x",
                 core, cpu_resp_addr[core]);
        end
      end
    end
    if (!primary_seen || !secondary_seen)
      $fatal(1, "secondary-miss responses missing core=%0d primary=%b secondary=%b",
             core, primary_seen, secondary_seen);

    for (wait_cycles = 0; wait_cycles < 2000; wait_cycles++) begin
      @(posedge clock);
      if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state == 3'd0 &&
                       dut.l1_cluster.cores[0].sec_state_q == 3'd0) ||
          (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state == 3'd0 &&
                       dut.l1_cluster.cores[1].sec_state_q == 3'd0))
        break;
    end
    if ((core == 0 && (dut.l1_cluster.cores[0].controller_cpu_state != 3'd0 ||
                       dut.l1_cluster.cores[0].sec_state_q != 3'd0)) ||
        (core == 1 && (dut.l1_cluster.cores[1].controller_cpu_state != 3'd0 ||
                       dut.l1_cluster.cores[1].sec_state_q != 3'd0)))
      $fatal(1, "secondary-miss core %0d did not return to idle", core);

    state_model_apply_cpu(core, primary_addr, 1'b0);
    state_model_apply_cpu(core, secondary_addr, 1'b0);
    wait_l1_idle(2'b01 << core);
    state_model_check_all();
  end
endtask

task automatic cov_l2_set_index_fill(input logic [31:0] set_bits);
  logic [31:0] request_addr;
  logic [63:0] read_data;
  logic victim_seen;
  integer tag_index;
  integer monitor_cycles;
  begin
    victim_seen = 1'b0;
    fork
      begin
        for (tag_index = 0; tag_index <= 8; tag_index++) begin
          request_addr = 32'h2000_0000 | set_bits |
                         (32'(tag_index) << 15);
          cpu_access(0, request_addr, 1'b0, 8'h00, 64'b0, read_data);
        end
      end
      begin
        for (monitor_cycles = 0; monitor_cycles < 50000; monitor_cycles++) begin
          @(posedge clock);
          if (dut.l2_victim_valid)
            victim_seen = 1'b1;
        end
      end
    join_any
    disable fork;
    if (!victim_seen)
      $fatal(1, "L2 set %08x did not produce a victim after eight fills", set_bits);
  end
endtask

task automatic cov_payload_hit_under_miss(
  input integer core,
  input logic [31:0] hit_addr,
  input logic [31:0] miss_addr,
  input logic [63:0] expected_hit_data
);
  logic [63:0] expected_miss_data;
  logic hit_seen;
  logic miss_seen;
  logic [TXN_ID_WIDTH-1:0] miss_txn_id;
  integer wait_cycles;
  begin
    if ((core != 0) && (core != 1))
      $fatal(1, "unsupported hit-under-miss core %0d", core);
    reference_get(miss_addr, expected_miss_data);
    stall_mem_rd_req = 1'b1;
    cpu_resp_ready[core] = 1'b0;
    cpu_issue_only(core, miss_addr, 1'b0, 8'h00, 64'b0);
    for (wait_cycles = 0; wait_cycles < 200; wait_cycles++) begin
      @(posedge clock);
      if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) ||
          (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state == 3'd2))
        break;
    end
    if ((core == 0 && dut.l1_cluster.cores[0].controller_cpu_state != 3'd2) ||
        (core == 1 && dut.l1_cluster.cores[1].controller_cpu_state != 3'd2))
      $fatal(1, "hit-under-miss core %0d did not reach WAIT_GRANT", core);

    cpu_issue_only(core, hit_addr, 1'b0, 8'h00, 64'b0);
    hit_seen = 1'b0;
    for (wait_cycles = 0; wait_cycles < 32; wait_cycles++) begin
      @(posedge clock);
      if (cpu_resp_valid[core]) begin
        hit_seen = 1'b1;
        if (cpu_resp_addr[core] != hit_addr ||
            cpu_resp_rdata[core] !== expected_hit_data)
          $fatal(1, "hit-under-miss core %0d hit response got addr=%08x data=%016x",
                 core, cpu_resp_addr[core], cpu_resp_rdata[core]);
        break;
      end
    end
    if (!hit_seen)
      $fatal(1, "hit-under-miss core %0d hit response timed out", core);

    if (core == 0)
      miss_txn_id = dut.l1_cluster.cores[0].ctrl_resp_txn_id;
    else
      miss_txn_id = dut.l1_cluster.cores[1].ctrl_resp_txn_id;
    @(negedge clock);
    cpu_resp_ready[core] = 1'b1;
    @(posedge clock);
    @(negedge clock);
    cpu_resp_ready[core] = 1'b0;
    stall_mem_rd_req = 1'b0;

    miss_seen = 1'b0;
    for (wait_cycles = 0; wait_cycles < 1000; wait_cycles++) begin
      @(posedge clock);
      if (cpu_resp_valid[core]) begin
        miss_seen = 1'b1;
        if (cpu_resp_addr[core] != miss_addr ||
            cpu_resp_rdata[core] !== expected_miss_data ||
            cpu_resp_txn_id[core] != miss_txn_id)
          $fatal(1, "hit-under-miss core %0d miss response changed", core);
        break;
      end
    end
    if (!miss_seen)
      $fatal(1, "hit-under-miss core %0d miss response timed out", core);

    @(negedge clock);
    cpu_resp_ready[core] = 1'b1;
    @(posedge clock);
    state_model_apply_cpu(core, hit_addr, 1'b0);
    state_model_apply_cpu(core, miss_addr, 1'b0);
    wait_l1_idle(2'b01 << core);
    state_model_check_all();
  end
endtask
