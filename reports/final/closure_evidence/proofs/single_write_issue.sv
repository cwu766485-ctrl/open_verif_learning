module single_write_issue_obligation (
  input logic clock, reset, request_valid, request_fire, response_fire,
  input logic request_state, occupied_state
);
  logic reset_seen = 1'b0;
  logic issued;
  always @(posedge clock) begin
    if (reset) begin
      reset_seen <= 1'b1;
      issued <= 1'b0;
    end else if (response_fire) begin
      issued <= 1'b0;
    end else if (request_fire) begin
      issued <= 1'b1;
    end
  end
  always_comb begin
    // The integrated subsystem asserts mem_wr_req_valid in VICTIM_WRITE_REQ.
    assume (!request_valid || request_state);
    if (reset_seen && issued) begin
      assert (occupied_state);
      assert (!request_fire);
    end
  end
endmodule

bind SharedLineEngine single_write_issue_obligation single_write_issue (
  .clock(clock), .reset(reset), .request_valid(mem_wr_req_valid),
  .request_fire(mem_wr_req_valid && mem_wr_req_ready),
  .response_fire(mem_wr_rsp_valid && mem_wr_rsp_ready),
  .request_state(engine_state_q == ENGINE_VICTIM_WRITE_REQ),
  .occupied_state(engine_state_q == ENGINE_VICTIM_WRITE_STREAM ||
                  engine_state_q == ENGINE_VICTIM_WRITE_WAIT_RSP ||
                  engine_state_q == ENGINE_ERROR)
);
