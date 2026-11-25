begin : r5_data_address_sweep
  logic [31:0] sweep_line;
  logic [31:0] pattern_line;
  logic [63:0] pattern_data;
  logic [63:0] ignored_sweep_data;

  // Start this directed phase from an empty cache/reference state. The sweep
  // only uses cacheable addresses and natural CPU handshakes.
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

  // Exercise every L1 set index with a separate cold line. This also walks
  // every low L2 index bit through real Directory and refill transactions.
  for (integer set_idx = 0; set_idx < 128; set_idx++) begin
    sweep_line = 32'h2000_0000 | (32'(set_idx) << 6);
    expect_word(0, sweep_line + 32'd24,
                memory_word(sweep_line, 3'd3));
  end

  // Drive both polarities of every data bit through stores, then read the
  // resulting full line from the peer so dirty-owner SnoopData transports
  // the tested payload through the second L1 path.
  pattern_line = 32'h2800_0000;
  for (integer pattern_idx = 0; pattern_idx < 4; pattern_idx++) begin
    case (pattern_idx)
      0: pattern_data = 64'h0000_0000_0000_0000;
      1: pattern_data = 64'hFFFF_FFFF_FFFF_FFFF;
      2: pattern_data = 64'hAAAA_AAAA_AAAA_AAAA;
      default: pattern_data = 64'h5555_5555_5555_5555;
    endcase
    for (integer beat = 0; beat < 8; beat++)
      cpu_access(0, pattern_line + (beat * 8), 1'b1, 8'hFF,
                 pattern_data, ignored_sweep_data);
    for (integer beat = 0; beat < 8; beat++)
      expect_word(1, pattern_line + (beat * 8), pattern_data);
  end

  // Walking-one and walking-zero patterns touch every source data bit while
  // rotating across all eight words of the cache line.
  for (integer bit_idx = 0; bit_idx < 64; bit_idx++) begin
    pattern_data = 64'h1 << bit_idx;
    cpu_access(0, pattern_line + ((bit_idx % 8) * 8), 1'b1, 8'hFF,
               pattern_data, ignored_sweep_data);
    cpu_access(0, pattern_line + ((bit_idx % 8) * 8), 1'b1, 8'hFF,
               ~pattern_data, ignored_sweep_data);
  end
  for (integer beat = 0; beat < 8; beat++) begin
    pattern_data = ~(64'h1 << (56 + beat));
    expect_word(1, pattern_line + (beat * 8), pattern_data);
  end

  $display("PASS: R5-MSHR-04 swept all 128 L1 set indices and checked zero/one, AA/55, walking-one/zero payloads through peer owner-data reads");
  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
end
