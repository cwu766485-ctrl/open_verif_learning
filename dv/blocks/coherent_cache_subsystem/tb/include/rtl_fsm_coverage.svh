  logic [11:0] rtl_fsm_reset_match;

  for (genvar core = 0; core < 2; core++) begin : rtl_fsm_core
    localparam string CORE = core == 0 ? "0" : "1";
    RtlFsmMonitor #({"l1_primary.", CORE}, 3, 7) primary_fsm (
      clock, reset, dut.l1_cluster.cores[core].l1_controller.cpu_state_q, rtl_fsm_reset_match[core*3]
    );
    RtlFsmMonitor #({"l1_secondary.", CORE}, 3, 6) secondary_fsm (
      clock, reset, dut.l1_cluster.cores[core].sec_state_q, rtl_fsm_reset_match[core*3+1]
    );
    RtlFsmMonitor #({"snoop.", CORE}, 3, 6) snoop_fsm (
      clock, reset, dut.l1_cluster.cores[core].l1_controller.snoop_state_q, rtl_fsm_reset_match[core*3+2]
    );
  end
  for (genvar ctx = 0; ctx < 4; ctx++) begin : rtl_fsm_directory
    localparam string CONTEXT_ID = ctx == 0 ? "0" : ctx == 1 ? "1" : ctx == 2 ? "2" : "3";
    RtlFsmMonitor #({"directory.", CONTEXT_ID}, 4, 10) directory_fsm (
      clock, reset, dut.directory_controller.contexts[ctx].context_i.state_q, rtl_fsm_reset_match[6+ctx]
    );
  end
  RtlFsmMonitor #("shared_line.integrated", 5, 16) engine_fsm (
    clock, reset, dut.shared_line_engine.engine_state_q, rtl_fsm_reset_match[10]
  );
  RtlFsmMonitor #("mmio", 2, 3) mmio_fsm (
    clock, reset, dut.mmio_router.mmio_state_q, rtl_fsm_reset_match[11]
  );
  `include "rtl_fsm_reset_replay.svh"

  int unsigned fsm_mmio_collision [2];
  int unsigned fsm_mmio_req_stall, fsm_mmio_resp_stall, fsm_mmio_unsolicited;

  always @(posedge clock) begin : rtl_fsm_mmio_events
    logic unsolicited;
    if ($test$plusargs("rtl_fsm_coverage") && !reset) begin
      if (dut.mmio_router.mmio_accept && dut.mmio_router.mmio_candidates == 2'b11)
        fsm_mmio_collision[dut.mmio_router.mmio_select_core]++;
      if (mmio_req_valid && !mmio_req_ready)
        fsm_mmio_req_stall++;
      if (mmio_resp_valid && !mmio_resp_ready && dut.mmio_router.mmio_state_q == 2)
        fsm_mmio_resp_stall++;
      unsolicited = dut.mmio_router.mmio_resp_valid &&
                    dut.mmio_router.mmio_state_q != 2 && !mmio_protocol_error;
      #1ps;
      if (unsolicited && mmio_protocol_error)
        fsm_mmio_unsolicited++;
    end
  end

  final if ($test$plusargs("rtl_fsm_coverage")) begin
    $display("RTL_FSM_EVENT,mmio,collision_core0,%0d", fsm_mmio_collision[0]);
    $display("RTL_FSM_EVENT,mmio,collision_core1,%0d", fsm_mmio_collision[1]);
    $display("RTL_FSM_EVENT,mmio,request_stall,%0d", fsm_mmio_req_stall);
    $display("RTL_FSM_EVENT,mmio,response_stall,%0d", fsm_mmio_resp_stall);
    $display("RTL_FSM_EVENT,mmio,unsolicited_response,%0d", fsm_mmio_unsolicited);
  end
