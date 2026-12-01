// legal/replacement_cases.svh
// 3 legal scenarios.

 // cov_shared_line_engine_handshake_waits

// ============================================================
// 38. L2 set-index address-bit transitions through real replacement
// ============================================================
begin : cov_l2_set_index_victim_sweep
  integer set_bit;
  integer set_polarity;
  logic [31:0] set_bits;

  for (set_bit = 6; set_bit <= 13; set_bit++) begin
    for (set_polarity = 0; set_polarity < 2; set_polarity++) begin
      cov_gap_reset();
      set_bits = set_polarity ? (32'h1 << set_bit) : 32'b0;
      cov_l2_set_index_fill(set_bits);
    end
  end

  $display("PASS: L2 set-index bits 6-13 toggle through checked eight-way replacement");
end // cov_l2_set_index_victim_sweep

// ============================================================
// 39. Core1 L1 replacement high tag-bit transitions
// ============================================================
begin : cov_core1_replace_high_tag_sweep
  integer tag_bit;
  integer tag_index;
  logic [31:0] request_addr;
  logic [63:0] read_data;

  for (tag_bit = 19; tag_bit <= 25; tag_bit++) begin
    if (tag_bit != 20) begin
      cov_gap_reset();
      for (tag_index = 0; tag_index < 4; tag_index++) begin
        request_addr = 32'h0000_0100 | (32'h1 << tag_bit) |
                       (32'(tag_index) << 13);
        cpu_access(1, request_addr, 1'b0, 8'h00, 64'b0, read_data);
      end
      for (tag_index = 4; tag_index <= 8; tag_index++) begin
        request_addr = 32'h0000_0100 | (32'(tag_index) << 13);
        cpu_access(1, request_addr, 1'b0, 8'h00, 64'b0, read_data);
        if ((tag_index == 4 &&
             dut.l1_cluster.cores[1].replace_line_addr_q[tag_bit] !== 1'b1) ||
            (tag_index == 8 &&
             dut.l1_cluster.cores[1].replace_line_addr_q[tag_bit] !== 1'b0))
          $fatal(1, "core1 replacement victim missed tag bit %0d polarity at tag %0d",
                 tag_bit, tag_index);
      end
    end
  end

  $display("PASS: core1 L1 replacements toggle high tag bits 19 and 21-25");
end // cov_word_offset_address_sweep

// Fill every L1 set through all four ways. This exercises every replacement
// pointer entry using completed cacheable refills and checked CPU responses.
begin : cov_l1_replacement_pointer_sweep
  integer set_base;
  integer set_index;
  integer tag_index;
  logic [31:0] line_addr;
  logic [63:0] read_data;
  logic [63:0] expected_data;

  for (set_base = 0; set_base < 128; set_base = set_base + 32) begin
    cov_gap_reset();
    for (set_index = set_base; set_index < set_base + 32; set_index++) begin
      for (tag_index = 0; tag_index < 4; tag_index++) begin
        line_addr = 32'h1000_0000 + (32'(tag_index) << 13) +
                    (32'(set_index) << 6);
        reference_get(line_addr, expected_data);
        cpu_access(0, line_addr, 1'b0, 8'h00, 64'b0, read_data);
        if (read_data !== expected_data)
          $fatal(1, "L1 replacement sweep data mismatch set=%0d tag=%0d",
                 set_index, tag_index);
      end
      if (dut.l1_cluster.cores[0].l1_array.replacement_ptr[set_index] !== 2'b00)
        $fatal(1, "L1 replacement pointer did not wrap set=%0d value=%0d",
               set_index,
               dut.l1_cluster.cores[0].l1_array.replacement_ptr[set_index]);
    end
  end

  cov_gap_reset();
  $display("PASS: all 128 L1 sets advance replacement pointers through four ways");
end
