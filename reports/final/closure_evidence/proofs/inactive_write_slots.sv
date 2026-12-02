module inactive_write_slots_obligation (
  input logic clock, reset, request_fire,
  input logic valid_slot [0:3],
  input logic [31:0] address [0:3],
  input logic [3:0] id [0:3]
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb begin
    // The integrated engine proves it cannot accept a second write until
    // the adapter has handshaken the response to the pending write.
    assume (!(request_fire && (valid_slot[0] || valid_slot[1] ||
                               valid_slot[2] || valid_slot[3])));
    if (reset_seen)
      for (int slot = 1; slot < 4; slot++)
        assert (!valid_slot[slot] && address[slot] == '0 && id[slot] == '0);
  end
endmodule

bind LineMemoryAxi4Adapter inactive_write_slots_obligation inactive_write_slots (
  .clock(clock), .reset(reset), .request_fire(wr_req_fire),
  .valid_slot(wr_valid_q), .address(wr_addr_q), .id(wr_id_q)
);
