module shared_line_legal_state_proof (input logic clock, reset, legal_state);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;
  always_comb if (reset_seen) assert (legal_state);
endmodule

bind SharedLineEngine shared_line_legal_state_proof check_engine_state (
  .clock(clock), .reset(reset), .legal_state(engine_state_q <= ENGINE_ERROR)
);
