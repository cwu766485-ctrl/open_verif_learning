  // Replay the normal test sequence up to a requested engine state, then
  // inject the global malformed-memory-response indication at the engine input.
  bit rtl_fsm_fault_requested, rtl_fsm_fault_observed;
  int rtl_fsm_fault_state;

  initial begin
    rtl_fsm_fault_requested = $value$plusargs("rtl_fsm_engine_fault=%d", rtl_fsm_fault_state);
    if (rtl_fsm_fault_requested) begin
      do begin
        @(negedge clock);
        #1ps;
      end while (reset || int'(`RTL_FSM_ENGINE_INSTANCE.engine_state_q) != rtl_fsm_fault_state);
      force `RTL_FSM_ENGINE_INSTANCE.mem_r_protocol_bad = 1'b1;
      @(posedge clock);
      #2ps;
      if (`RTL_FSM_ENGINE_INSTANCE.engine_state_q != 5'd15 ||
          !`RTL_FSM_ENGINE_INSTANCE.memory_adapter_protocol_error)
        $fatal(1, "Engine state %0d failed to stop on malformed memory response", rtl_fsm_fault_state);
      release `RTL_FSM_ENGINE_INSTANCE.mem_r_protocol_bad;
      rtl_fsm_fault_observed = 1'b1;
      $display("PASS: Shared Line Engine entered ERROR from state %0d", rtl_fsm_fault_state);
      $finish;
    end
  end

  final if (rtl_fsm_fault_requested && !rtl_fsm_fault_observed)
    $fatal(1, "Engine fault campaign did not reach requested state %0d", rtl_fsm_fault_state);
