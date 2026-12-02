module mmio_window_obligations (
  input logic clock, reset, valid,
  input logic [31:0] address,
  input logic [2:0] size
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;
  always_comb begin
    assert (size == 3'd3);
    if (reset_seen) begin
      assert (!address[31]);
      if (valid)
        assert (address >= 32'h3000_0000 && address < 32'h8000_0000);
    end
  end
endmodule

bind CpuMmioRouter mmio_window_obligations mmio_window_check (
  .clock(clock), .reset(reset), .valid(mmio_req_valid),
  .address(mmio_req_addr), .size(mmio_req_size)
);
