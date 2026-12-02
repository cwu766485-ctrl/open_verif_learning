module directory_snoop_target_proof (
  input logic clock, reset, waiting_for_snoop, legal_resume_state, legal_directory_state,
  input logic [1:0] pending_targets, remaining_targets
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb if (reset_seen) begin
    assert (legal_directory_state);
    assert (legal_resume_state);
    assert (pending_targets != 2'b11);
    if (waiting_for_snoop) assert (remaining_targets == 2'b00);
  end
endmodule

bind DirectoryController directory_snoop_target_proof check_snoop_targets (
  .clock(clock), .reset(reset), .waiting_for_snoop(state_q == DIR_WAIT_SNOOP),
  .legal_directory_state(state_q <= DIR_ERROR),
  .legal_resume_state(snoop_resume_q == DIR_COMMIT || snoop_resume_q == DIR_START_XFER),
  .pending_targets(pending_targets_q), .remaining_targets(targets_after_current)
);
