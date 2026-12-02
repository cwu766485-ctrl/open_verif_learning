module gets_data_grant_obligation (
  input logic clock, reset, active_transaction,
  input coherence_protocol_pkg::request_opcode_t request_op,
  input coherence_protocol_pkg::grant_opcode_t grant_op
);
  import coherence_protocol_pkg::*;
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;
  always_comb if (reset_seen && active_transaction && request_op == REQ_GETS)
    assert (grant_op == GRANT_DATA_E || grant_op == GRANT_DATA_S);
endmodule

bind DirectoryController gets_data_grant_obligation gets_typed_response (
  .clock(clock), .reset(reset), .active_transaction(state_q != DIR_IDLE && state_q != DIR_ERROR),
  .request_op(req_opcode_q), .grant_op(grant_opcode)
);
