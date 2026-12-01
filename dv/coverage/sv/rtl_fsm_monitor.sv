`timescale 1ns/1ps

// Testbench-only observer. Compare values around the DUT's registered update.
module RtlFsmMonitor #(
  parameter string ID = "",
  parameter int WIDTH = 3,
  parameter int STATE_COUNT = 1
) (
  input logic clock,
  input logic reset,
  input logic [WIDTH-1:0] state,
  output logic reset_match
);
  localparam int CODES = 2**WIDTH;
  int unsigned counts [3][CODES][CODES];
  int unsigned visits [CODES];
  bit enabled;
  bit sampled;
  logic [WIDTH-1:0] prior;

  bit reset_selected;
  int reset_origin;

  initial begin
    string instance_id;
    enabled = $test$plusargs("rtl_fsm_coverage");
    reset_selected = $value$plusargs("rtl_fsm_reset_instance=%s", instance_id) &&
                     instance_id == ID &&
                     $value$plusargs("rtl_fsm_reset_state=%d", reset_origin);
  end

  assign reset_match = enabled && reset_selected && sampled &&
                       prior === state && int'(state) == reset_origin;

  always @(posedge clock) begin : sample_update
    logic [WIDTH-1:0] before_edge;
    logic resetting, check_reset;
    if (enabled) begin
      before_edge = state;
      resetting = reset;
      check_reset = reset && reset_match;
      #1ps;
      if ($isunknown(state) || $isunknown(resetting))
        $fatal(1, "Unknown RTL FSM sample in %s", ID);
      if (check_reset && state !== '0)
        $fatal(1, "Reset did not return %s from code %0d to IDLE", ID, reset_origin);
      if (sampled && before_edge !== state) begin
        if (int'(before_edge) >= STATE_COUNT && !resetting)
          counts[2][before_edge][state]++;
        else if (before_edge === prior)
          counts[int'(resetting)][before_edge][state]++;
      end
      // An out-of-band change to a legal encoding is a TB deposit or force.
      // Credit only samples continuous with the previous registered value.
      if (resetting || (sampled && before_edge === prior))
        visits[state]++;
      prior = state;
      sampled = 1'b1;
    end
  end

  final if (enabled) begin
    $display("RTL_FSM_MONITOR,%s", ID);
    for (int from_code = 0; from_code < CODES; from_code++) begin
      if (visits[from_code] != 0)
        $display("RTL_FSM,%s,state,%0d,%0d,%0d", ID, from_code, from_code, visits[from_code]);
      for (int to_code = 0; to_code < CODES; to_code++)
        for (int kind = 0; kind < 3; kind++)
          if (counts[kind][from_code][to_code] != 0)
            $display("RTL_FSM,%s,%0d,%0d,%0d,%0d", ID, kind, from_code, to_code,
                     counts[kind][from_code][to_code]);
    end
  end
endmodule
