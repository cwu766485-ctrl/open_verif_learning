module engine_grant_tieoff_obligation #(
  parameter int TXN_WIDTH = 4
)(
  input logic clock, reset, grant_valid, grant_state,
  input logic grant_dst,
  input logic [31:0] grant_addr,
  input logic [TXN_WIDTH-1:0] grant_txn
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;
  always_comb begin
    // CoherentCacheSubsystem connects this instance port to 1'b0.
    assume (!grant_valid);
    if (reset_seen)
      assert (!grant_state && {grant_dst, grant_addr, grant_txn} == '0);
  end
endmodule

bind SharedLineEngine engine_grant_tieoff_obligation #(.TXN_WIDTH(TXN_ID_WIDTH)) disabled_grant (
  .clock(clock), .reset(reset), .grant_valid(dir_grant_valid),
  .grant_state(engine_state_q == ENGINE_GRANT_READ || engine_state_q == ENGINE_GRANT_STREAM),
  .grant_dst(grant_dst_q), .grant_addr(grant_addr_q), .grant_txn(grant_txn_q)
);
