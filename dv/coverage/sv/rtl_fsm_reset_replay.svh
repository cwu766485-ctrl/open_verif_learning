  // The monitor only selects an origin reached by a registered update.
  // Interrupt the existing stimulus by asserting the real synchronous reset.
  bit rtl_fsm_reset_requested, rtl_fsm_reset_observed;

  initial begin
    string instance_id;
    int origin;
    rtl_fsm_reset_requested = $value$plusargs("rtl_fsm_reset_instance=%s", instance_id);
    if (rtl_fsm_reset_requested) begin
      if (!$value$plusargs("rtl_fsm_reset_state=%d", origin) || origin <= 0)
        $fatal(1, "Reset replay requires a non-idle origin code");
      do begin
        @(negedge clock);
        #2ps;
      end while (reset || !(|rtl_fsm_reset_match));
      reset = 1'b1;
      @(posedge clock);
      #2ps;
      // Each selected monitor checks the reset destination after the RTL NBA.
      rtl_fsm_reset_observed = 1'b1;
      $display("PASS: synchronous reset from %s code %0d", instance_id, origin);
      $finish;
    end
  end

  final if (rtl_fsm_reset_requested && !rtl_fsm_reset_observed)
    $fatal(1, "Reset replay did not reach the requested origin");
