module l1_cluster_state_encoding (
  input logic clock, reset,
  input logic [3:0] replace_0, replace_1,
  input logic [2:0] secondary_0, secondary_1
);
  logic reset_seen = 1'b0;

  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb if (reset_seen) begin
    assert (replace_0 != 4'd1 && replace_0 <= 4'd10);
    assert (replace_1 != 4'd1 && replace_1 <= 4'd10);
    assert (secondary_0 <= 3'd5);
    assert (secondary_1 <= 3'd5);
  end
endmodule

bind DualL1MesiCluster l1_cluster_state_encoding check_cluster_state (
  .clock(clock), .reset(reset),
  .replace_0(cores[0].replace_state_q), .replace_1(cores[1].replace_state_q),
  .secondary_0(cores[0].sec_state_q), .secondary_1(cores[1].sec_state_q)
);
