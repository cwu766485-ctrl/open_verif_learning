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

  task automatic check_axi_writeback_payload;
    localparam logic [31:0] BASE = 32'h0100_0000;
    localparam logic [31:0] STRIDE = 32'h8000;
    localparam logic [31:0] REPLACEMENT = BASE + 8*STRIDE;
    logic [31:0] evicted_line;
    int evicted_index;
    int read_requests, read_beats;
    reset_axi_case();
    evicted_index = -1;
    evicted_line = '0;
    for (int line = 0; line < 8; line++)
      for (int beat = 0; beat < 8; beat++)
        cpu_access(line & 1, 1'b1, BASE + 32'(line)*STRIDE + 32'(beat)*8,
                   writeback_pattern(line, beat), 1'b0, '0);
    if (accepted_aw_count_q != 0 || accepted_ar_count_q != 8 || fatal_error)
      $fatal(1, "AXI payload setup did not fill all eight congruent L2 lines");

    fork
      begin
        cpu_access(0, 1'b0, REPLACEMENT, '0, 1'b1, cold_word(REPLACEMENT));
      end
      begin
        int beat;
        beat = 0;
        for (int cycle = 0; cycle < 500 && beat < 8; cycle++) begin
          @(posedge clock);
          if (axi_awvalid && axi_awready) begin
            evicted_line = axi_awaddr;
            evicted_index = int'((evicted_line - BASE) / STRIDE);
            if (evicted_index < 0 || evicted_index >= 8 ||
                evicted_line != BASE + 32'(evicted_index)*STRIDE)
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
