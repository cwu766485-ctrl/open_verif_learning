begin : r5_replacement_pointer_sweep
  logic [31:0] replacement_line;
  logic [31:0] oldest_line;
  logic [63:0] replacement_data;
  logic [63:0] oldest_data;
  logic [63:0] ignored_replacement_data;
  logic [1:0] expected_pointer;
  integer replacement_group;

  // Reset in small groups to keep the scoreboard bounded while covering all
  // 128 real L1 sets. Each set receives four distinct tags, then a fifth dirty
  // owner line that must replace the pointer-selected way.
  inject_periodic_stalls = 1'b0;
  for (replacement_group = 0; replacement_group < 128;
       replacement_group = replacement_group + 16) begin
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
    reference_clear();
    repeat (3) @(posedge clock);
    @(negedge clock);
    reset = 1'b0;

    for (integer set_idx = replacement_group;
         set_idx < replacement_group + 16; set_idx++) begin
      oldest_line = 32'h2000_0000 | (32'(set_idx) << 6);
      oldest_data = '0;
      for (integer way_idx = 0; way_idx < 5; way_idx++) begin
        replacement_line = 32'h2000_0000 |
                           (32'(way_idx) << 13) |
                           (32'(set_idx) << 6);
        replacement_data = 64'hC0DE_0000_0000_0000 ^
                           (64'(set_idx) << 8) ^ 64'(way_idx);
        if (way_idx == 0)
          oldest_data = replacement_data;
        cpu_access(0, replacement_line + 32'd24, 1'b1, 8'hFF,
                   replacement_data, ignored_replacement_data);
        expected_pointer = 2'((way_idx + 1) % 4);
        if (dut.l1_cluster.cores[0].l1_array.replacement_ptr[set_idx] !==
            expected_pointer)
          $fatal(1, "L1 replacement pointer mismatch set=%0d fill=%0d got=%0d expected=%0d",
                 set_idx, way_idx,
                 dut.l1_cluster.cores[0].l1_array.replacement_ptr[set_idx],
                 expected_pointer);
      end

      // The fifth dirty fill evicts way zero from the cold set. Read it from
      // the peer to verify that the replacement PutM preserved the victim.
      expect_word(1, oldest_line + 32'd24, oldest_data);
    end
  end

  $display("PASS: R5-MSHR-05 filled four ways then replaced one dirty victim in each of 128 L1 sets; pointer rotation and peer data readback passed");
  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
end
