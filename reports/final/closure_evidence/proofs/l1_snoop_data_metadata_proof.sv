module l1_snoop_data_metadata_proof (
  input logic clock, reset, read_or_send_data, needs_metadata, legal_cpu_state, legal_snoop_state
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;
  always_comb if (reset_seen) begin
    assert (legal_cpu_state);
    assert (legal_snoop_state);
    if (read_or_send_data) assert (needs_metadata);
  end
endmodule

bind MesiL1Controller l1_snoop_data_metadata_proof check_data_metadata (
  .clock(clock), .reset(reset), .read_or_send_data(snoop_state_q == SNP_READ_LINE || snoop_state_q == SNP_SEND_DATA),
  .needs_metadata(snoop_state_change_q), .legal_cpu_state(cpu_state_q <= CPU_ERROR),
  .legal_snoop_state(snoop_state_q <= SNP_ERROR)
);

