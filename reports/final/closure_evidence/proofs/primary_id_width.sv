module primary_id_width_obligation (
  input logic clock, reset,
  input logic [3:0] counter_id, held_id, request_id, response_id, refill_id, commit_id
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;
  always_comb if (reset_seen)
    assert ({counter_id[3:2], held_id[3:2], request_id[3:2], response_id[3:2],
             refill_id[3:2], commit_id[3:2]} == '0);
endmodule

bind MesiL1Controller primary_id_width_obligation primary_ids (
  .clock(clock), .reset(reset), .counter_id(txn_counter_q), .held_id(cpu_txn_q),
  .request_id(dir_req_txn_id), .response_id(cpu_resp_txn_id),
  .refill_id(refill_txn_id), .commit_id(grant_commit_txn_id)
);
