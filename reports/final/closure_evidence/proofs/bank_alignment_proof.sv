module bank_alignment_proof (
  input logic clock, reset,
  input logic [31:0] saved [0:3],
  input logic [31:0] directory_write [0:3],
  input logic [31:0] snoop [0:3],
  input logic [31:0] transfer [0:3],
  input logic [31:0] grant [0:3],
  input logic [31:0] routed_write, routed_snoop, routed_transfer, routed_grant
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  for (genvar ctx=0; ctx<4; ctx++) begin
    always_comb if (reset_seen)
      assert ({saved[ctx][5:0], directory_write[ctx][5:0], snoop[ctx][5:0],
               transfer[ctx][5:0], grant[ctx][5:0]} == '0);
  end

  always_comb if (reset_seen)
    assert ({routed_write[5:0], routed_snoop[5:0],
             routed_transfer[5:0], routed_grant[5:0]} == '0);
endmodule

bind DirectoryMshrBank bank_alignment_proof check_line_alignment (
  .clock(clock), .reset(reset), .saved(line_addr_q),
  .directory_write(write_addr_ctx), .snoop(snoop_addr_ctx),
  .transfer(xfer_addr_ctx), .grant(grant_addr_ctx),
  .routed_write(dir_write_line_addr), .routed_snoop(snoop_req_line_addr),
  .routed_transfer(line_xfer_addr), .routed_grant(grant_line_addr)
);
