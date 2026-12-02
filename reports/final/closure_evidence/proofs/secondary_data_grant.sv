module secondary_directory_grant (
  input logic clock, reset, active, grant_valid,
  input logic [3:0] saved_id,
  input coherence_protocol_pkg::request_opcode_t saved_opcode,
  input coherence_protocol_pkg::grant_opcode_t grant_opcode
);
  import coherence_protocol_pkg::*;
  logic reset_seen = 1'b0;

  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb if (reset_seen && active) begin
    if (saved_id[3:2] == 2'b01) assert (saved_opcode == REQ_GETS);
    if (saved_opcode == REQ_GETS)
      assert (grant_opcode == GRANT_DATA_E || grant_opcode == GRANT_DATA_S);
    if (grant_valid && saved_id[3:2] == 2'b01)
      assert (grant_contains_data(grant_opcode));
  end
endmodule

module secondary_cluster_grant (
  input logic clock, reset,
  input logic [1:0] req_valid, secondary_active, secondary_error, primary_id_high,
  input coherence_protocol_pkg::request_opcode_t req_opcode [0:1],
  input logic [3:0] req_id [0:1], secondary_id [0:1]
);
  import coherence_protocol_pkg::*;
  logic reset_seen = 1'b0;

  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  for (genvar core = 0; core < 2; core++) begin : obligations
    always_comb if (reset_seen) begin
      assert (!primary_id_high[core]);
      assert (!secondary_error[core]);
      if (secondary_active[core]) assert (secondary_id[core][3:2] == 2'b01);
      if (req_valid[core] && req_id[core][3:2] == 2'b01)
        assert (req_opcode[core] == REQ_GETS);
    end
  end
endmodule

bind DirectoryController secondary_directory_grant check_secondary_directory_grant (
  .clock(clock), .reset(reset), .active(state_q != DIR_IDLE && state_q != DIR_ERROR),
  .grant_valid(grant_valid), .saved_id(txn_id_q), .saved_opcode(req_opcode_q), .grant_opcode(grant_opcode)
);

bind DualL1MesiCluster secondary_cluster_grant check_secondary_cluster_grant (
  .clock(clock), .reset(reset), .req_valid(arb_req_valid), .req_id(arb_req_txn_id), .req_opcode(arb_req_opcode),
  .secondary_active({cores[1].sec_state_q != 0, cores[0].sec_state_q != 0}),
  .secondary_error({cores[1].sec_protocol_error_q, cores[0].sec_protocol_error_q}),
  .primary_id_high({|controller_req_txn_id[1][3:2], |controller_req_txn_id[0][3:2]}),
  .secondary_id('{cores[0].sec_txn_q, cores[1].sec_txn_q})
);
