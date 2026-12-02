module transfer_enum_obligation(input logic clock, reset, high_kind_bit);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;
  always_comb if (reset_seen) assert (!high_kind_bit);
endmodule

bind DirectoryController transfer_enum_obligation transfer_enum_check (
  .clock(clock), .reset(reset), .high_kind_bit(line_xfer_kind[1])
);
