// reset/reset_in_state_cases.svh
// 1 reset scenarios.

 // cov_l2_array_errors

// ============================================================
// 29. MesiL1Controller state/reset arcs on both core instances
//     Drive the controller through its input handshake pins, then reset
//     while each non-idle state is active. The state register itself is
//     never forced.
// ============================================================
begin : cov_controller_reset_arcs
  integer fsm_core;
  logic [2:0] fsm_state;

  for (fsm_core = 0; fsm_core < 2; fsm_core++) begin
    for (fsm_state = 3'd1; fsm_state <= 3'd6; fsm_state++) begin
      cov_controller_reset_path(fsm_core, fsm_state);
    end
  end
  $display("PASS: MesiL1Controller reset transitions from active CPU states on both cores");
end
