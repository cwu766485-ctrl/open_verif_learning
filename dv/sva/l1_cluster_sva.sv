// Interface and white-box assertions for DualL1MesiCluster, one instance per
// core (bound by dv/sva/coherence_sva_binds.sv).
//
// Handshake rules: once a producer raises valid it holds valid and payload
// until the consumer accepts. These cover every channel the L1 *drives*
// (CPU response, Directory request, snoop response, Put/snoop data, grant
// commit). Channels the Directory drives into the L1 are checked by
// DirectoryChannelSva.
//
// White-box rules protect the hit-under-miss bypass and the store commit:
// the two bugs found by the litmus suite (docs/bug_case_studies.md 4 and 5).
module L1CoreSva #(
  parameter int TXN_ID_WIDTH = 3,
  parameter int CORE = 0
) (
  input logic clock,
  input logic reset,
  // CPU side
  input logic cpu_req_valid,
  input logic cpu_req_ready,
  input logic cpu_req_write,
  input logic cpu_resp_valid,
  input logic cpu_resp_ready,
  input logic [31:0] cpu_resp_addr,
  input logic cpu_resp_write,
  input logic [63:0] cpu_resp_rdata,
  input logic [TXN_ID_WIDTH-1:0] cpu_resp_txn_id,
  // L1 -> Directory snoop response and data
  input logic snoop_rsp_valid,
  input logic snoop_rsp_ready,
  input logic [1:0] snoop_rsp_opcode,
  input logic [TXN_ID_WIDTH-1:0] snoop_rsp_txn_id,
  input logic snoop_data_valid,
  input logic snoop_data_ready,
  input logic [2:0] snoop_data_beat_idx,
  input logic [63:0] snoop_data,
  input logic snoop_data_last,
  input logic put_data_valid,
  input logic put_data_ready,
  input logic [2:0] put_data_beat_idx,
  input logic [63:0] put_data,
  input logic put_data_last,
  input logic grant_commit_valid,
  input logic grant_commit_ready,
  input logic [TXN_ID_WIDTH-1:0] grant_commit_txn_id,
  input logic grant_valid,
  input logic grant_ready,
  input logic [2:0] grant_opcode,
  input logic grant_data_valid,
  input logic grant_data_ready,
  input logic [2:0] grant_data_beat_idx,
  input logic grant_data_last,
  // White-box
  input logic hit_under_miss_accept,
  input logic pending_cpu_write_q,
  input logic [31:0] pending_cpu_addr_q,
  input logic [31:0] cpu_req_addr,
  input logic sec_accept,
  input logic sec_busy,
  input logic [31:0] sec_pending_addr,
  input logic controller_protocol_error,
  input logic array_protocol_error
);
  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  // ---------------------------------------------------------------- CPU side
  a_cpu_resp_hold: assert property (
    cpu_resp_valid && !cpu_resp_ready |=>
      cpu_resp_valid && $stable(cpu_resp_addr) && $stable(cpu_resp_write) &&
      $stable(cpu_resp_rdata) && $stable(cpu_resp_txn_id))
    else $error("SVA core%0d CPU response changed before acceptance", CORE);

  // Per-core outstanding request accounting: a response requires an
  // accepted request, and at most two requests (one blocking miss plus one
  // hit-under-miss bypass) are ever in flight.
  logic [2:0] outstanding_q;
  logic req_fire, resp_fire;
  assign req_fire = cpu_req_valid && cpu_req_ready;
  assign resp_fire = cpu_resp_valid && cpu_resp_ready;
  always_ff @(posedge clock) begin
    if (reset) outstanding_q <= '0;
    else outstanding_q <= outstanding_q + 3'(req_fire) - 3'(resp_fire);
  end
  a_cpu_no_orphan_response: assert property (
    resp_fire |-> (outstanding_q != 0) || req_fire)
    else $error("SVA core%0d CPU response without an outstanding request", CORE);
  a_cpu_outstanding_bound: assert property (outstanding_q <= 3'd2)
    else $error("SVA core%0d more than two CPU requests outstanding", CORE);

  // ------------------------------------------------------ L1-driven channels
  a_snoop_rsp_hold: assert property (
    snoop_rsp_valid && !snoop_rsp_ready |=>
      snoop_rsp_valid && $stable(snoop_rsp_opcode) && $stable(snoop_rsp_txn_id))
    else $error("SVA core%0d snoop response changed before acceptance", CORE);
  a_snoop_data_hold: assert property (
    snoop_data_valid && !snoop_data_ready |=>
      snoop_data_valid && $stable(snoop_data_beat_idx) &&
      $stable(snoop_data) && $stable(snoop_data_last))
    else $error("SVA core%0d snoop data changed before acceptance", CORE);
  a_put_data_hold: assert property (
    put_data_valid && !put_data_ready |=>
      put_data_valid && $stable(put_data_beat_idx) && $stable(put_data) &&
      $stable(put_data_last))
    else $error("SVA core%0d Put data changed before acceptance", CORE);
  a_grant_commit_hold: assert property (
    grant_commit_valid && !grant_commit_ready |=>
      grant_commit_valid && $stable(grant_commit_txn_id))
    else $error("SVA core%0d grant commit changed before acceptance", CORE);

  // Line streams are exactly eight in-order beats with LAST on beat 7.
  // Owner data may start at the requester's critical word and wrap; LAST is
  // the eighth beat and the eight beats cover the whole line.
  logic [2:0] snoop_count_q;
  logic [7:0] snoop_seen_q;
  always_ff @(posedge clock) begin
    if (reset) begin
      snoop_count_q <= '0;
      snoop_seen_q <= '0;
    end else if (snoop_data_valid && snoop_data_ready) begin
      snoop_count_q <= snoop_data_last ? 3'd0 : snoop_count_q + 3'd1;
      snoop_seen_q <= snoop_data_last ? 8'd0 :
                      (snoop_seen_q | (8'd1 << snoop_data_beat_idx));
    end
  end
  a_snoop_data_last: assert property (
    snoop_data_valid |-> (snoop_data_last == (snoop_count_q == 3'd7)))
    else $error("SVA core%0d snoop data LAST is not the eighth beat", CORE);
  a_snoop_data_no_repeat: assert property (
    snoop_data_valid |-> !snoop_seen_q[snoop_data_beat_idx])
    else $error("SVA core%0d snoop data beat repeated within a line", CORE);
  a_put_data_last: assert property (
    put_data_valid |-> (put_data_last == (put_data_beat_idx == 3'd7)))
    else $error("SVA core%0d Put data LAST/beat mismatch", CORE);
  logic sexp_valid_q;
  logic [2:0] sexp_beat_q;
  always_ff @(posedge clock) begin
    if (reset) begin
      sexp_valid_q <= 1'b0;
      sexp_beat_q <= '0;
    end else if (snoop_data_valid && snoop_data_ready) begin
      sexp_valid_q <= !snoop_data_last;
      sexp_beat_q <= snoop_data_beat_idx + 3'd1;
    end
  end
  a_snoop_data_order: assert property (
    snoop_data_valid && sexp_valid_q |-> snoop_data_beat_idx == sexp_beat_q)
    else $error("SVA core%0d snoop data beats out of order", CORE);

  // ------------------------------------------------- hit-under-miss safety
  a_bypass_only_behind_read_miss: assert property (
    hit_under_miss_accept |-> !pending_cpu_write_q)
    else $error("SVA core%0d read bypassed a pending store (W->R reorder)", CORE);
  a_bypass_different_line: assert property (
    hit_under_miss_accept |-> (cpu_req_addr[31:6] != pending_cpu_addr_q[31:6]))
    else $error("SVA core%0d read bypassed a miss to the same line", CORE);
  a_bypass_read_only: assert property (hit_under_miss_accept |-> !cpu_req_write)
    else $error("SVA core%0d store took the read-hit bypass", CORE);

  // Secondary (miss-under-miss) admission: reads only, different line and
  // set from the controller's pending miss, and never two at once.
  a_sec_read_only: assert property (sec_accept |-> !cpu_req_write)
    else $error("SVA core%0d store took the secondary-miss path", CORE);
  a_sec_different_line: assert property (
    sec_accept |-> (cpu_req_addr[31:6] != pending_cpu_addr_q[31:6]))
    else $error("SVA core%0d secondary miss to the pending line", CORE);
  a_sec_single: assert property (sec_accept |-> !sec_busy)
    else $error("SVA core%0d second secondary miss while one is busy", CORE);
  c_sec_miss: cover property (sec_accept);

  a_no_l1_protocol_error: assert property (
    !controller_protocol_error && !array_protocol_error)
    else $error("SVA core%0d L1 protocol error flag raised", CORE);

  // ---------------------------------------------------------------- covers
  c_bypass_hit: cover property (hit_under_miss_accept);
  c_bypass_hit_backpressured: cover property (
    hit_under_miss_accept ##1 cpu_resp_valid && !cpu_resp_ready);
  c_two_outstanding: cover property (outstanding_q == 3'd2);
  c_grant_data_m: cover property (grant_valid && grant_ready &&
                                  (grant_opcode == 3'b010));
  c_snoop_data_backpressure: cover property (snoop_data_valid && !snoop_data_ready);
endmodule
