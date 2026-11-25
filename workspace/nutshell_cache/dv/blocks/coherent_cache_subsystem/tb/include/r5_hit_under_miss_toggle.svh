begin : r5_hit_under_miss_toggle
  logic [31:0] hit_base_addr;
  logic [31:0] hit_alt_addr;
  logic [31:0] pending_miss_addr;
  logic [31:0] observed_hit_addr;
  logic [63:0] observed_hit_data;
  logic [63:0] expected_hit_data;
  logic [63:0] expected_pending_data;
  logic [63:0] ignored_hit_data;
  logic [TXN_ID_WIDTH-1:0] pending_miss_txn;
  logic [TXN_ID_WIDTH-1:0] bypass_hit_txn;
  logic bypass_response_seen;
  logic pending_response_seen;
  integer hit_core;
  integer hit_bit_idx;
  integer hit_set_idx;
  integer hit_cycles;
  integer hit_phase;
  integer hit_beat;
  integer hit_word_offset;

  // Build paired resident lines that differ in exactly one address bit.
  // Their beat-zero payloads alternate between all ones and all zeros.
  // Core1 reads every line after Core0 writes it, leaving a checked shared
  // copy in both L1s for the later bypass stream.
  @(negedge clock);
  reset = 1'b1;
  cpu_req_valid[0] = 1'b0;
  cpu_req_valid[1] = 1'b0;
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
  stall_mem_rd_req = 1'b0;
  stall_mem_rd_data = 1'b0;
  stall_mem_wr_req = 1'b0;
  stall_mem_wr_data = 1'b0;
  inject_periodic_stalls = 1'b0;
  reference_clear();
  repeat (3) @(posedge clock);
  @(negedge clock);
  reset = 1'b0;

  for (hit_bit_idx = 6; hit_bit_idx < 32; hit_bit_idx++) begin
    case (hit_bit_idx)
      6: hit_set_idx = 64;
      7: hit_set_idx = 68;
      8: hit_set_idx = 67;
      9: hit_set_idx = 66;
      10: hit_set_idx = 69;
      11: hit_set_idx = 72;
      12: hit_set_idx = 73;
      default: hit_set_idx = 32 + (hit_bit_idx - 13);
    endcase
    hit_base_addr = 32'hA100_0000 | (32'(hit_set_idx) << 6);
    hit_alt_addr = hit_base_addr ^ (32'b1 << hit_bit_idx);
    cpu_access(0, hit_base_addr, 1'b1, 8'hFF,
               64'hFFFF_FFFF_FFFF_FFFF, ignored_hit_data);
    cpu_access(0, hit_alt_addr, 1'b1, 8'hFF,
               64'h0000_0000_0000_0000, ignored_hit_data);
  end
  for (hit_bit_idx = 6; hit_bit_idx < 32; hit_bit_idx++) begin
    case (hit_bit_idx)
      6: hit_set_idx = 64;
      7: hit_set_idx = 68;
      8: hit_set_idx = 67;
      9: hit_set_idx = 66;
      10: hit_set_idx = 69;
      11: hit_set_idx = 72;
      12: hit_set_idx = 73;
      default: hit_set_idx = 32 + (hit_bit_idx - 13);
    endcase
    hit_base_addr = 32'hA100_0000 | (32'(hit_set_idx) << 6);
    hit_alt_addr = hit_base_addr ^ (32'b1 << hit_bit_idx);
    expect_word(1, hit_base_addr, 64'hFFFF_FFFF_FFFF_FFFF);
    expect_word(1, hit_alt_addr, 64'h0000_0000_0000_0000);
  end

  benchmark_measure_enable = 1'b0;
  inject_periodic_stalls = 1'b0;
  for (hit_core = 0; hit_core < 2; hit_core++) begin
    pending_miss_addr = (hit_core == 0) ? 32'hB200_0000 : 32'hB200_0040;
    reference_get(pending_miss_addr, expected_pending_data);
    stall_mem_rd_req = 1'b1;
    cpu_resp_ready[hit_core] = 1'b0;
    cpu_issue_only(hit_core, pending_miss_addr, 1'b0, 8'h00, 64'b0);

    pending_response_seen = 1'b0;
    for (hit_cycles = 0; hit_cycles < 200; hit_cycles++) begin
      @(posedge clock);
      if (mem_rd_req_valid && !mem_rd_req_ready) begin
        pending_response_seen = 1'b1;
        break;
      end
    end
    if (!pending_response_seen)
      $fatal(1, "R5-MSHR-07 miss did not remain pending at the memory Ready stall core=%0d",
             hit_core);
    if (hit_core == 0)
      pending_miss_txn = dut.l1_cluster.cores[0].ctrl_resp_txn_id;
    else
      pending_miss_txn = dut.l1_cluster.cores[1].ctrl_resp_txn_id;

    // Walk every word offset in both directions to toggle address[5:3].
    case (hit_core)
      0: hit_base_addr = 32'hA100_1000;
      default: hit_base_addr = 32'hA100_1080;
    endcase
    for (hit_beat = 0; hit_beat < 16; hit_beat++) begin
      hit_word_offset = (hit_beat < 8) ? hit_beat : (15 - hit_beat);
      observed_hit_addr = hit_base_addr + (hit_word_offset * 8);
      reference_get(observed_hit_addr, expected_hit_data);
      cpu_issue_only(hit_core, observed_hit_addr, 1'b0, 8'h00, 64'b0);
      bypass_response_seen = 1'b0;
      for (hit_cycles = 0; hit_cycles < 100; hit_cycles++) begin
        @(posedge clock);
        if (cpu_resp_valid[hit_core]) begin
          bypass_response_seen = 1'b1;
          break;
        end
      end
      if (!bypass_response_seen ||
          cpu_resp_addr[hit_core] !== observed_hit_addr ||
          cpu_resp_write[hit_core] !== 1'b0 ||
          cpu_resp_rdata[hit_core] !== expected_hit_data ||
          cpu_resp_txn_id[hit_core] === pending_miss_txn)
        $fatal(1, "R5-MSHR-07 word-offset bypass response mismatch core=%0d addr=%08x",
               hit_core, observed_hit_addr);
      bypass_hit_txn = cpu_resp_txn_id[hit_core];
      repeat (2) begin
        @(posedge clock);
        if (!cpu_resp_valid[hit_core] ||
            cpu_resp_addr[hit_core] !== observed_hit_addr ||
            cpu_resp_rdata[hit_core] !== expected_hit_data ||
            cpu_resp_txn_id[hit_core] !== bypass_hit_txn)
          $fatal(1, "R5-MSHR-07 word-offset bypass changed while held core=%0d",
                 hit_core);
      end
      @(negedge clock);
      cpu_resp_ready[hit_core] = 1'b1;
      @(posedge clock);
      if (!cpu_resp_valid[hit_core] || !cpu_resp_ready[hit_core])
        $fatal(1, "R5-MSHR-07 word-offset bypass did not handshake core=%0d",
               hit_core);
      @(negedge clock);
      cpu_resp_ready[hit_core] = 1'b0;
      state_model_apply_cpu(hit_core, observed_hit_addr, 1'b0);
    end

    // For every variable address bit, read base/alternate/base while the
    // miss is still blocked. This produces both toggle polarities and checks
    // that each bypass stays independent from the pending transaction.
    for (hit_bit_idx = 6; hit_bit_idx < 32; hit_bit_idx++) begin
      case (hit_bit_idx)
        6: hit_set_idx = 64;
        7: hit_set_idx = 68;
        8: hit_set_idx = 67;
        9: hit_set_idx = 66;
        10: hit_set_idx = 69;
        11: hit_set_idx = 72;
        12: hit_set_idx = 73;
        default: hit_set_idx = 32 + (hit_bit_idx - 13);
      endcase
      hit_base_addr = 32'hA100_0000 | (32'(hit_set_idx) << 6);
      hit_alt_addr = hit_base_addr ^ (32'b1 << hit_bit_idx);
      for (hit_phase = 0; hit_phase < 3; hit_phase++) begin
        observed_hit_addr = (hit_phase == 1) ? hit_alt_addr : hit_base_addr;
        reference_get(observed_hit_addr, expected_hit_data);
        cpu_issue_only(hit_core, observed_hit_addr, 1'b0, 8'h00, 64'b0);
        bypass_response_seen = 1'b0;
        for (hit_cycles = 0; hit_cycles < 100; hit_cycles++) begin
          @(posedge clock);
          if (cpu_resp_valid[hit_core]) begin
            bypass_response_seen = 1'b1;
            break;
          end
        end
        if (!bypass_response_seen ||
            cpu_resp_addr[hit_core] !== observed_hit_addr ||
            cpu_resp_write[hit_core] !== 1'b0 ||
            cpu_resp_rdata[hit_core] !== expected_hit_data ||
            cpu_resp_txn_id[hit_core] === pending_miss_txn)
          $fatal(1, "R5-MSHR-07 address-bit bypass mismatch core=%0d bit=%0d phase=%0d addr=%08x",
                 hit_core, hit_bit_idx, hit_phase, observed_hit_addr);
        bypass_hit_txn = cpu_resp_txn_id[hit_core];
        repeat (2) begin
          @(posedge clock);
          if (!cpu_resp_valid[hit_core] ||
              cpu_resp_addr[hit_core] !== observed_hit_addr ||
              cpu_resp_rdata[hit_core] !== expected_hit_data ||
              cpu_resp_txn_id[hit_core] !== bypass_hit_txn)
            $fatal(1, "R5-MSHR-07 address-bit bypass changed while held core=%0d bit=%0d",
                   hit_core, hit_bit_idx);
        end
        @(negedge clock);
        cpu_resp_ready[hit_core] = 1'b1;
        @(posedge clock);
        if (!cpu_resp_valid[hit_core] || !cpu_resp_ready[hit_core])
          $fatal(1, "R5-MSHR-07 address-bit bypass did not handshake core=%0d bit=%0d",
                 hit_core, hit_bit_idx);
        @(negedge clock);
        cpu_resp_ready[hit_core] = 1'b0;
        state_model_apply_cpu(hit_core, observed_hit_addr, 1'b0);
      end
    end

    stall_mem_rd_req = 1'b0;
    pending_response_seen = 1'b0;
    for (hit_cycles = 0; hit_cycles < 1500; hit_cycles++) begin
      @(posedge clock);
      if (cpu_resp_valid[hit_core]) begin
        pending_response_seen = 1'b1;
        break;
      end
    end
    if (!pending_response_seen ||
        cpu_resp_addr[hit_core] !== pending_miss_addr ||
        cpu_resp_write[hit_core] !== 1'b0 ||
        cpu_resp_rdata[hit_core] !== expected_pending_data ||
        cpu_resp_txn_id[hit_core] !== pending_miss_txn)
      $fatal(1, "R5-MSHR-07 pending miss response mismatch core=%0d",
             hit_core);
    repeat (2) begin
      @(posedge clock);
      if (!cpu_resp_valid[hit_core] ||
          cpu_resp_addr[hit_core] !== pending_miss_addr ||
          cpu_resp_rdata[hit_core] !== expected_pending_data ||
          cpu_resp_txn_id[hit_core] !== pending_miss_txn)
        $fatal(1, "R5-MSHR-07 pending miss changed while response was held core=%0d",
               hit_core);
    end
    @(negedge clock);
    cpu_resp_ready[hit_core] = 1'b1;
    @(posedge clock);
    if (!cpu_resp_valid[hit_core] || !cpu_resp_ready[hit_core])
      $fatal(1, "R5-MSHR-07 pending miss did not handshake core=%0d", hit_core);
    @(negedge clock);
    state_model_apply_cpu(hit_core, pending_miss_addr, 1'b0);
    state_model_check_all();
  end

  if (dut.monitor_l1_mshr_valid != 4'b0000 || fatal_error)
    $fatal(1, "R5-MSHR-07 left an outstanding miss or protocol error valid=%b fatal=%b",
           dut.monitor_l1_mshr_valid, fatal_error);
  $display("PASS: R5-MSHR-07 both CPUs streamed checked hit-under-miss responses across all variable address bits, word offsets, all-one/zero data and stable pending-miss IDs");
  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
end
