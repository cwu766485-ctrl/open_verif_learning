// The tag-array read is unconstrained. The expression is extracted from the DUT.
module l2_victim_address_slice (
  input logic alloc_victim_valid,
  input logic [16:0] selected_tag,
  input logic [8:0] alloc_set,
  output logic [31:0] alloc_victim_addr
);
  assign alloc_victim_addr = alloc_victim_valid ?
      {selected_tag, alloc_set, 6'b0} : 32'b0;
endmodule
