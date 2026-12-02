module mmio_state_encoding (
  input logic clock, reset,
  input logic [1:0] state
);
  logic reset_seen = 1'b0;

  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb if (reset_seen)
    assert (state != 2'b11);
endmodule

bind CpuMmioRouter mmio_state_encoding check_mmio_state (
  .clock(clock), .reset(reset), .state(mmio_state_q)
);
