module directory_resume_bits (
  input logic clock, reset,
  input logic [3:0] resume_state
);
  logic reset_seen = 1'b0;

  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb if (reset_seen)
    assert (resume_state[3:0] == 4'd1 || resume_state[3:0] == 4'd5);
endmodule

bind DirectoryController directory_resume_bits check_resume_bits (
  .clock(clock), .reset(reset), .resume_state(snoop_resume_q)
);
