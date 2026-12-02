  function automatic logic [63:0] writeback_pattern(input int line, input int beat);
    case (beat)
      0: return 64'h0000_0000_0000_0000;
      1: return 64'hffff_ffff_ffff_ffff;
      2: return 64'h5555_5555_5555_5555 ^ 64'(line);
      3: return 64'haaaa_aaaa_aaaa_aaaa ^ 64'(line);
      4: return 64'hffff_0000_0000_ffff ^ (64'(line) << 24);
      5: return 64'h0000_ffff_ffff_0000 ^ (64'(line) << 24);
      6: return 64'h0123_4567_89ab_cdef ^ (64'(line) << 40);
      7: return 64'hfedc_ba98_7654_3210 ^ (64'(line) << 40);
      default: return 'x;
    endcase
  endfunction

  task automatic check_axi_writeback_payload(input logic [31:0] base = 32'h0100_0000);
    localparam logic [31:0] STRIDE = 32'h8000;
    logic [31:0] replacement;
    logic [31:0] evicted_line;
    int evicted_index;
    int read_requests, read_beats;
    replacement = base + 8*STRIDE;
    reset_axi_case();
    evicted_index = -1;
    evicted_line = '0;
    for (int line = 0; line < 8; line++)
      for (int beat = 0; beat < 8; beat++)
        cpu_access(line & 1, 1'b1, base + 32'(line)*STRIDE + 32'(beat)*8,
                   writeback_pattern(line, beat), 1'b0, '0);
    if (accepted_aw_count_q != 0 || accepted_ar_count_q != 8 || fatal_error)
      $fatal(1, "AXI payload setup did not fill all eight congruent L2 lines");

    fork
      begin
        cpu_access(0, 1'b0, replacement, '0, 1'b1, cold_word(replacement));
      end
      begin
        int beat;
        beat = 0;
        for (int cycle = 0; cycle < 500 && beat < 8; cycle++) begin
          @(posedge clock);
          if (axi_awvalid && axi_awready) begin
            evicted_line = axi_awaddr;
            evicted_index = int'((evicted_line - base) / STRIDE);
            if (evicted_index < 0 || evicted_index >= 8 ||
                evicted_line != base + 32'(evicted_index)*STRIDE)
              $fatal(1, "AXI evicted an unexpected line %08x", evicted_line);
          end
          if (axi_wvalid && axi_wready) begin
            if (evicted_index < 0 || axi_wstrb !== 8'hff || axi_wlast !== (beat == 7) ||
                axi_wdata !== writeback_pattern(evicted_index, beat))
              $fatal(1, "AXI writeback corrupted or reordered data at beat %0d", beat);
            beat++;
          end
        end
        if (beat != 8) $fatal(1, "AXI payload test did not receive the complete writeback");
      end
    join
    if (accepted_aw_count_q != 1 || accepted_w_beat_count_q != 8 || returned_b_count_q != 1 ||
        fatal_error)
      $fatal(1, "AXI payload test did not retire one complete AW/W/B transaction");

    for (int cycle = 0; cycle < 200 && returned_r_beat_count_q != 72; cycle++) @(negedge clock);
    if (returned_r_beat_count_q != 72)
      $fatal(1, "AXI replacement refill did not retire all of its data");
    read_requests = accepted_ar_count_q;
    read_beats = returned_r_beat_count_q;
    for (int word = 7; word >= 0; word--)
      cpu_access(1 - (evicted_index & 1), 1'b0, evicted_line + 32'(word)*8, '0,
                 1'b1, writeback_pattern(evicted_index, word));
    for (int cycle = 0; cycle < 200 && returned_r_beat_count_q != read_beats + 8; cycle++)
      @(negedge clock);
    if (accepted_ar_count_q != read_requests + 1 || returned_r_beat_count_q != read_beats + 8 ||
        fatal_error)
      $fatal(1, "AXI readback did not retrieve the evicted line in one new eight-beat refill");
    $display("PASS: AXI writeback and refetch preserve all eight data words");
  endtask

  task automatic check_writeback_stalls_and_cancellation;
    localparam logic [31:0] BASE = 32'h0300_0000;
    localparam logic [31:0] STRIDE = 32'h8000;
    localparam logic [31:0] REPLACEMENT = BASE + 8*STRIDE;
    localparam logic [31:0] PEER = 32'h0400_20c0;
    localparam logic [63:0] DIRTY = 64'h96a5_f0c3_4287_bd1e;
    logic [31:0] held_awaddr;
    logic [TXN_ID_WIDTH-1:0] held_awid;
    logic [63:0] held_wdata;
    bit peer_completed, replacement_completed, overlap_seen;
    for (int cancel = 0; cancel < 2; cancel++) begin
      reset_axi_case();
      for (int line = 0; line < 8; line++)
        cpu_access(line & 1, 1'b1, BASE + 32'(line)*STRIDE, DIRTY, 1'b0, '0);

      @(negedge clock);
      hold_read_responses = 1'b1;
      hold_write_address = 1'b1;
      hold_write_data = 1'b1;
      hold_write_response = 1'b1;
      issue_cpu_request(1, 1'b0, PEER, '0);
      wait_for_ar_count(9);
      issue_cpu_request(0, 1'b0, REPLACEMENT, '0);
      for (int cycle = 0; cycle < 200 && !axi_awvalid; cycle++) @(negedge clock);
      held_awaddr = axi_awaddr;
      held_awid = axi_awid;
      repeat (5) begin
        @(posedge clock);
        if (!axi_awvalid || axi_awready || axi_awaddr !== held_awaddr ||
            axi_awid !== held_awid || cpu_resp_valid[0] || fatal_error)
          $fatal(1, "Backpressured dirty writeback address tag or payload changed");
      end
      @(negedge clock);
      hold_write_address = 1'b0;
      for (int cycle = 0; cycle < 80 && !axi_wvalid; cycle++) @(negedge clock);
      held_wdata = axi_wdata;
      repeat (5) begin
        @(posedge clock);
        if (!axi_wvalid || axi_wready || axi_wlast || axi_wstrb !== 8'hff ||
            axi_wdata !== held_wdata || cpu_resp_valid[0] || fatal_error)
          $fatal(1, "First writeback data beat changed while W was stalled");
      end
      if (held_awaddr < BASE || held_awaddr >= REPLACEMENT ||
          (held_awaddr - BASE) % STRIDE != 0 || held_wdata !== DIRTY)
        $fatal(1, "Writeback did not select and return a checked dirty victim");
      @(negedge clock);
      hold_write_data = 1'b0;
      for (int cycle = 0; cycle < 200 && accepted_w_beat_count_q != 8; cycle++) @(negedge clock);
      if (accepted_aw_count_q != 1 || accepted_w_beat_count_q != 8 || returned_b_count_q ||
          cpu_resp_valid[0] || cpu_resp_valid[1] || fatal_error)
        $fatal(1, "Held B or R response completed before the backing responder released it");

      if (cancel != 0) begin
        reset_axi_case();
        repeat (6) begin
          @(negedge clock);
          if (axi_awvalid || axi_wvalid || axi_bvalid || axi_arvalid || axi_rvalid ||
              cpu_resp_valid[0] || cpu_resp_valid[1] || fatal_error)
            $fatal(1, "Reset left a completion from a canceled read or write transaction");
        end
        cpu_access(0, 1'b0, REPLACEMENT, '0, 1'b1, cold_word(REPLACEMENT));
        $display("PASS: AXI reset cancels an outstanding B and R together and allows a fresh read");
      end else begin
        hold_read_responses = 1'b0;
        peer_completed = 1'b0;
        overlap_seen = 1'b0;
        // An offered R can coexist with an outstanding B. CPU retirement
        // still depends on the coherency engine's shared data path.
        repeat (20) begin
          @(posedge clock);
          if (axi_rvalid) overlap_seen = 1'b1;
          if (cpu_resp_valid[0] || returned_b_count_q || fatal_error)
            $fatal(1, "Replacement completed before its writeback while a peer refill was offered");
          if (cpu_resp_valid[1]) begin
            if (peer_completed || cpu_resp_addr[1] !== PEER || cpu_resp_write[1] ||
                cpu_resp_rdata[1] !== cold_word(PEER))
              $fatal(1, "Concurrent peer refill lost its address or data");
            peer_completed = 1'b1;
          end
        end
        if (!overlap_seen) $fatal(1, "Responder did not offer an R beat while B was withheld");
        @(negedge clock);
        hold_write_response = 1'b0;
        replacement_completed = 1'b0;
        for (int cycle = 0; cycle < 250 && !(replacement_completed && peer_completed); cycle++) begin
          @(posedge clock);
          if (cpu_resp_valid[0]) begin
            if (replacement_completed || returned_b_count_q != 1 ||
                cpu_resp_addr[0] !== REPLACEMENT || cpu_resp_write[0] ||
                cpu_resp_rdata[0] !== cold_word(REPLACEMENT) || fatal_error)
              $fatal(1, "Replacement completion did not follow its matching B response");
            replacement_completed = 1'b1;
          end
          if (cpu_resp_valid[1]) begin
            if (peer_completed || cpu_resp_addr[1] !== PEER || cpu_resp_write[1] ||
                cpu_resp_rdata[1] !== cold_word(PEER) || fatal_error)
              $fatal(1, "Concurrent peer refill duplicated or lost data after B was released");
            peer_completed = 1'b1;
          end
        end
        if (!(replacement_completed && peer_completed))
          $fatal(1, "The replacement and the peer refill did not both retire");
        $display("PASS: AXI dirty eviction holds AW and W, then retires when the overlapping R and B are released");
      end
    end
  endtask

  task automatic check_writeback_address_sweep;
    logic [31:0] address;
    for (int bit_index = 6; bit_index < 32; bit_index++) begin
      address = (32'b1 << bit_index) | ((bit_index == 30) ? 32'h8000_0000 : 32'b0);
      check_axi_writeback_payload(address);
    end
    $display("PASS: AXI writeback/refetch scoreboard walks backing-memory address bits");
  endtask
