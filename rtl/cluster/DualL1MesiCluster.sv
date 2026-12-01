// Two P1 MESI controllers wired to their 32 KiB L1 arrays, plus the shared
// request arbiter. The Directory/L2 line engine connects through the exposed
// request, snoop, grant, and eight-beat data channels.
module DualL1MesiCluster #(
  parameter int TXN_ID_WIDTH = coherence_protocol_pkg::TXN_ID_WIDTH,
  // L1 sets per core (4 ways, 64-byte lines). 128 sets = 32 KiB. Smaller
  // values exist only so formal harnesses can shrink the arrays.
  parameter int L1_SETS = 128
) (
  input logic clock,
  input logic reset,

  input  logic cpu_req_valid [0:1],
  output logic cpu_req_ready [0:1],
  input  logic [31:0] cpu_req_addr [0:1],
  input  logic cpu_req_write [0:1],
  input  logic [7:0] cpu_req_wmask [0:1],
  input  logic [63:0] cpu_req_wdata [0:1],
  output logic cpu_resp_valid [0:1],
  input  logic cpu_resp_ready [0:1],
  output logic [31:0] cpu_resp_addr [0:1],
  output logic cpu_resp_write [0:1],
  output logic [63:0] cpu_resp_rdata [0:1],
  output logic [TXN_ID_WIDTH-1:0] cpu_resp_txn_id [0:1],
  output logic cpu_hit_event [0:1],
  output logic cpu_miss_event [0:1],
  // Stable verification tap: reports metadata writes only after the L1 array
  // accepts them, rather than exposing controller intent or private signals.
  output logic metadata_commit_valid [0:1],
  output logic [31:0] metadata_commit_line_addr [0:1],
  output coherence_protocol_pkg::mesi_state_t metadata_commit_state [0:1],
  output logic metadata_commit_is_snoop [0:1],

  output logic dir_req_valid,
  input  logic dir_req_ready_from_directory,
  output logic dir_req_src_id,
  output coherence_protocol_pkg::request_opcode_t dir_req_opcode,
  output logic [31:0] dir_req_line_addr,
  output logic [TXN_ID_WIDTH-1:0] dir_req_txn_id,

  // PutM data starts when the Directory grants the line-transfer slot.
  input  logic put_xfer_start [0:1],
  input  logic [31:0] put_xfer_addr [0:1],
  input  logic [TXN_ID_WIDTH-1:0] put_xfer_txn_id [0:1],
  output logic put_data_valid [0:1],
  input  logic put_data_ready [0:1],
  output logic [2:0] put_data_beat_idx [0:1],
  output logic [63:0] put_data [0:1],
  output logic put_data_last [0:1],

  input  logic grant_valid [0:1],
  output logic grant_ready [0:1],
  input  coherence_protocol_pkg::grant_opcode_t grant_opcode [0:1],
  input  logic [TXN_ID_WIDTH-1:0] grant_txn_id [0:1],
  input  logic grant_data_valid [0:1],
  output logic grant_data_ready [0:1],
  input  logic [TXN_ID_WIDTH-1:0] grant_data_txn_id [0:1],
  input  logic [2:0] grant_data_beat_idx [0:1],
  input  logic [63:0] grant_data [0:1],
  input  logic grant_data_last [0:1],
  output logic grant_commit_valid [0:1],
  input  logic grant_commit_ready [0:1],
  output logic [TXN_ID_WIDTH-1:0] grant_commit_txn_id [0:1],

  input  logic snoop_valid [0:1],
  output logic snoop_ready [0:1],
  input  logic [31:0] snoop_line_addr [0:1],
  input  coherence_protocol_pkg::snoop_opcode_t snoop_opcode [0:1],
  input  logic [TXN_ID_WIDTH-1:0] snoop_txn_id [0:1],
  output logic snoop_rsp_valid [0:1],
  input  logic snoop_rsp_ready [0:1],
  output coherence_protocol_pkg::snoop_response_t snoop_rsp_opcode [0:1],
  output logic [TXN_ID_WIDTH-1:0] snoop_rsp_txn_id [0:1],
  output logic snoop_rsp_has_data [0:1],
  output logic snoop_data_valid [0:1],
  input  logic snoop_data_ready [0:1],
  output logic [TXN_ID_WIDTH-1:0] snoop_data_txn_id [0:1],
  output logic [2:0] snoop_data_beat_idx [0:1],
  output logic [63:0] snoop_data [0:1],
  output logic snoop_data_last [0:1],

  output logic replace_valid [0:1],
  output logic [1:0] replace_way [0:1],
  output coherence_protocol_pkg::mesi_state_t replace_state [0:1],
  output logic [31:0] replace_line_addr [0:1],
  output logic [1:0] controller_protocol_error,
  output logic [1:0] array_protocol_error,
  output logic [5:0] monitor_cpu_state,
  output logic [5:0] monitor_snoop_state,
  output logic [63:0] monitor_cpu_active_addr,
  // Word offset of each core's outstanding CPU miss. A blocking L1 has at
  // most one data grant pending, so the line engine can stream that word
  // first (critical word first).
  output logic [2:0] dir_req_critical_word [0:1],
  // First beat for an owner-data snoop stream (the requester's critical
  // word); sampled when the snoop is accepted. 0 for L2 victim snoops.
  input  logic [2:0] snoop_start_beat [0:1],
  output logic [7:0] monitor_replace_state
);
  import coherence_protocol_pkg::*;

  request_opcode_t controller_req_opcode [0:1];
  logic [31:0] controller_req_addr [0:1];
  logic [TXN_ID_WIDTH-1:0] controller_req_txn_id [0:1];
  logic [1:0] controller_req_valid;
  logic [1:0] controller_req_ready;
  logic [1:0] arb_req_valid;
  logic [1:0] arb_req_ready;
  request_opcode_t arb_req_opcode [0:1];
  logic [31:0] arb_req_addr [0:1];
  logic [TXN_ID_WIDTH-1:0] arb_req_txn_id [0:1];

  typedef enum logic [3:0] {
    REPLACE_IDLE,
    REPLACE_CHECK,
    REPLACE_SEND_PUT,
    REPLACE_WAIT_XFER,
    REPLACE_READ_REQ,
    REPLACE_STREAM_M,
    REPLACE_WAIT_ACK,
    REPLACE_WAIT_COMMIT,
    REPLACE_INVALIDATE,
    REPLACE_REPLAY,
    REPLACE_ERROR,
    // Unused since the clean-victim invalidation runs alongside SEND_PUT;
    // kept so the existing state encodings (monitor pins) do not change.
    REPLACE_EARLY_INV
  } replace_state_t;

  for (genvar core = 0; core < 2; core = core + 1) begin : cores
    // MesiL1Controller's CPU_SEND_REQ and CPU_WAIT_GRANT enum encodings.
    // Hit-under-miss is intentionally limited to the pre-refill wait window.
    localparam logic [2:0] CPU_SEND_REQ_STATE = 3'd1;
    localparam logic [2:0] CPU_WAIT_GRANT_STATE = 3'd2;
    localparam logic [2:0] CPU_REFILL_STATE = 3'd3;
    logic [31:0] lookup_addr;
    logic ctrl_cpu_req_valid;
    logic ctrl_cpu_req_ready;
    logic request_needs_replace;
    logic [31:0] ctrl_cpu_req_addr;
    logic ctrl_cpu_req_write;
    logic lookup_hit;
    logic [1:0] lookup_way;
    mesi_state_t lookup_state;
    logic [63:0] lookup_word;
    logic snoop_lookup_hit;
    mesi_state_t snoop_lookup_state;
    logic [1:0] allocation_way_q;
    logic [7:0] store_wmask_q;
    logic [63:0] store_wdata_q;
    logic [2:0] controller_cpu_state;
    logic [2:0] controller_snoop_state;
    logic [31:0] controller_cpu_active_addr;

    assign monitor_cpu_state[core*3 +: 3] = controller_cpu_state;
    assign monitor_snoop_state[core*3 +: 3] = controller_snoop_state;
    assign monitor_cpu_active_addr[core*32 +: 32] =
      controller_cpu_active_addr;
    assign dir_req_critical_word[core] = controller_cpu_active_addr[5:3];

    logic ctrl_resp_valid;
    logic ctrl_resp_ready;
    logic [31:0] ctrl_resp_addr;
    logic ctrl_resp_write;
    logic [TXN_ID_WIDTH-1:0] ctrl_resp_txn_id;
    logic hit_resp_valid_q;
    logic [31:0] hit_resp_addr_q;
    logic [63:0] hit_resp_data_q;
    logic [TXN_ID_WIDTH-1:0] hit_resp_txn_id_q;
    logic hit_bypass_started_q;
    logic [TXN_ID_WIDTH-1:0] hit_next_txn_id_q;
    logic [TXN_ID_WIDTH-1:0] hit_alloc_txn_id;
    logic [TXN_ID_WIDTH-1:0] hit_alloc_txn_id_safe;
    logic [TXN_ID_WIDTH-1:0] hit_next_txn_id;
    logic [TXN_ID_WIDTH-1:0] hit_next_txn_id_safe;
    logic hit_under_miss_ready;
    // Put-off-critical-path state: early_inv_q marks a clean-victim Put whose
    // L1 copy is already invalid; replay_pending_q is the CPU request waiting
    // to (re)enter the controller while that Put is still in flight.
    logic early_inv_q;
    logic inv_pending_q;
    logic replay_pending_q;
    logic putack_grant;
    logic replace_commit_offer;
    // ---- Secondary read miss (miss-under-miss, MSHR phase B) ----------
    // One extra read miss may be outstanding while the controller waits for
    // the grant of an earlier *read* miss: different line, different L1 set,
    // free way in its set (no replacement). Stores, replacements and further
    // requests wait until it retires; hit-under-miss is disabled meanwhile.
    localparam int SETW = $clog2(L1_SETS);
    localparam logic [2:0] SEC_IDLE = 3'd0, SEC_SEND = 3'd1, SEC_WAIT_GRANT = 3'd2,
                           SEC_REFILL = 3'd3, SEC_META = 3'd4, SEC_COMMIT = 3'd5;
    logic [2:0] sec_state_q;
    logic [31:0] sec_addr_q;
    logic [1:0] sec_way_q;
    logic [TXN_ID_WIDTH-1:0] sec_txn_q;
    logic sec_txn_toggle_q;
    grant_opcode_t sec_grant_opcode_q;
    logic sec_resp_valid_q;
    logic [63:0] sec_resp_data_q;
    logic sec_ready, sec_accept, sec_busy;
    logic sec_grant_match, sec_req_fire, sec_refill_active;
    logic sec_meta_offer, sec_commit_offer, sec_protocol_error_q;
    logic grant_data_valid_ctrl;
    logic [2:0] snoop_start_beat_q;
    // O1b early restart: a read miss answers the CPU as soon as its own word
    // is written by the refill stream; the controller's later response for
    // the same transaction is then consumed internally.
    logic early_resp_valid_q;
    logic early_resp_done_q;
    logic [31:0] early_resp_addr_q;
    logic [63:0] early_resp_data_q;
    logic [TXN_ID_WIDTH-1:0] early_resp_txn_id_q;
    logic early_capture;
    logic ctrl_resp_visible;
    logic hit_under_miss_accept;
    logic refill_valid;
    logic [2:0] refill_beat_idx;
    logic [63:0] refill_data;
    logic refill_last;
    logic snoop_meta_write_valid;
    logic snoop_meta_write_ready;
    logic [31:0] snoop_meta_write_line_addr;
    mesi_state_t snoop_meta_write_state;
    logic snoop_line_rd_valid;
    logic snoop_line_rd_ready;
    logic [31:0] snoop_line_rd_addr;
    logic array_line_data_valid;
    logic ctrl_snoop_array_data_ready;
    logic [2:0] array_line_data_beat_idx;
    logic [63:0] array_line_data;
    logic array_line_data_last;
    logic array_line_data_valid_int;
    logic [2:0] array_line_data_beat_idx_int;
    logic [63:0] array_line_data_int;
    logic array_line_data_last_int;
    logic array_line_data_ready;
    logic array_line_rd_valid;
    logic array_line_rd_ready;
    logic [31:0] array_line_rd_addr;
    logic snoop_line_rd_ready_int;
    logic evict_line_rd_valid;
    logic evict_line_rd_ready;
    logic array_rd_active_q;
    logic array_rd_owner_evict_q;
    logic array_rd_select_evict;
    logic ctrl_grant_valid;
    logic ctrl_grant_ready;
    logic [TXN_ID_WIDTH-1:0] ctrl_grant_txn_id;
    grant_opcode_t ctrl_grant_opcode;
    logic ctrl_grant_commit_valid;
    logic ctrl_grant_commit_ready;
    logic ctrl_snoop_valid;
    logic ctrl_snoop_ready;
    logic [TXN_ID_WIDTH-1:0] ctrl_grant_commit_txn_id;
    logic ctrl_cpu_meta_write_valid;
    logic ctrl_cpu_meta_write_ready;
    logic [31:0] ctrl_cpu_meta_write_line_addr;
    mesi_state_t ctrl_cpu_meta_write_state;
    logic array_cpu_meta_write_valid;
    logic array_cpu_meta_write_ready;
    logic [31:0] array_cpu_meta_write_line_addr;
    mesi_state_t array_cpu_meta_write_state;
    logic [1:0] replace_way_int;
    mesi_state_t replace_state_int;
    logic [31:0] replace_line_addr_int;
    replace_state_t replace_state_q;
    request_opcode_t replace_opcode_q;
    logic [31:0] replace_line_addr_q;
    logic [31:0] pending_cpu_addr_q;
    logic pending_cpu_write_q;
    logic [TXN_ID_WIDTH-1:0] replace_txn_q;
    logic [TXN_ID_WIDTH-1:0] replace_txn_counter_q;
    logic replace_protocol_error_q;
    logic snoop_active_q;
    logic replacement_snoop_available;
    assign monitor_replace_state[core*4 +: 4] = replace_state_q;
    logic arb_req_is_replace;
    logic evict_grant_ready;
    logic ctrl_protocol_error;
    logic array_refill_ready;
    logic array_store_ready;
    logic array_line_rd_hit_int;

    assign ctrl_cpu_req_addr =
      ((replace_state_q == REPLACE_CHECK) ||
       (replace_state_q == REPLACE_REPLAY) || replay_pending_q) ?
        pending_cpu_addr_q : cpu_req_addr[core];
    assign ctrl_cpu_req_write =
      ((replace_state_q == REPLACE_CHECK) ||
       (replace_state_q == REPLACE_REPLAY) || replay_pending_q) ?
        pending_cpu_write_q : cpu_req_write[core];
    assign lookup_addr = ctrl_resp_valid ? ctrl_resp_addr : ctrl_cpu_req_addr;
    assign request_needs_replace = !lookup_hit && replace_valid[core];
    // O3 direct issue: a hit or a miss with a free way enters the controller
    // in the same cycle the cluster accepts it (previously it waited one
    // cycle in REPLACE_REPLAY). Only a miss that needs a victim still goes
    // through REPLACE_CHECK -> Put -> REPLAY. No ready/valid loop forms:
    // snoop_ready does not depend on CPU valid, and the controller's ready
    // may legally depend on its valid.
    logic direct_issue;
    assign direct_issue = (replace_state_q == REPLACE_IDLE) && !replay_pending_q &&
                          !snoop_active_q && !sec_busy &&
                          !(snoop_valid[core] && snoop_ready[core]) &&
                          !request_needs_replace && !hit_under_miss_ready;
    assign ctrl_cpu_req_valid = (replace_state_q == REPLACE_REPLAY) ||
                                replay_pending_q ||
                                (cpu_req_valid[core] && direct_issue);
    // While a different *read* miss waits for its Directory grant, permit a
    // resident read hit to bypass the blocking miss FSM. One response slot
    // preserves payload under backpressure; writes, misses, snoops and refill
    // cycles remain on the existing serialized path.
    //
    // The in-flight request must be a read (GetS) on a different line. A
    // pending store (GetM/Upgrade) must not be overtaken: for the same line the
    // bypass would return the pre-store value (CoWR / read-own-write
    // violation), and for another line it would expose W->R reordering that
    // the LSU contract does not allow. Found by the two-thread litmus suite.
    assign hit_under_miss_ready =
      ((controller_cpu_state == CPU_SEND_REQ_STATE) ||
       (controller_cpu_state == CPU_WAIT_GRANT_STATE)) &&
      !pending_cpu_write_q &&
      (cpu_req_addr[core][31:6] != pending_cpu_addr_q[31:6]) &&
      (replace_state_q == REPLACE_IDLE) && !replay_pending_q && !snoop_active_q &&
      !sec_busy &&
      !snoop_valid[core] && lookup_hit && !cpu_req_write[core] &&
      (!hit_resp_valid_q || cpu_resp_ready[core]);
    // Secondary miss admission (see declarations).
    assign sec_busy = (sec_state_q != SEC_IDLE) || sec_resp_valid_q;
    assign sec_ready =
      ((controller_cpu_state == CPU_SEND_REQ_STATE) ||
       (controller_cpu_state == CPU_WAIT_GRANT_STATE)) &&
      !pending_cpu_write_q && !sec_busy &&
      (replace_state_q == REPLACE_IDLE) && !replay_pending_q && !snoop_active_q &&
      !snoop_valid[core] && !cpu_req_write[core] && !lookup_hit &&
      !replace_valid[core] &&
      (cpu_req_addr[core][6 +: SETW] != pending_cpu_addr_q[6 +: SETW]) &&
      !hit_resp_valid_q && !early_resp_valid_q;
    assign sec_accept = cpu_req_valid[core] && sec_ready;
    assign hit_under_miss_accept = cpu_req_valid[core] &&
                                   hit_under_miss_ready;
    assign hit_alloc_txn_id = hit_bypass_started_q ? hit_next_txn_id_q :
      ctrl_resp_txn_id + TXN_ID_WIDTH'(1);
    // Keep every bypass ID distinct from the still-active miss ID. This
    // matters when a long hit stream wraps the finite transaction-ID space.
    assign hit_alloc_txn_id_safe =
      (hit_alloc_txn_id == ctrl_resp_txn_id) ?
        hit_alloc_txn_id + TXN_ID_WIDTH'(1) : hit_alloc_txn_id;
    assign hit_next_txn_id = hit_alloc_txn_id_safe + TXN_ID_WIDTH'(1);
    assign hit_next_txn_id_safe = (hit_next_txn_id == ctrl_resp_txn_id) ?
      hit_next_txn_id + TXN_ID_WIDTH'(1) : hit_next_txn_id;
    assign cpu_req_ready[core] =
      ((replace_state_q == REPLACE_IDLE) && !replay_pending_q && !snoop_active_q &&
       !sec_busy &&
       !(snoop_valid[core] && snoop_ready[core]) && ctrl_cpu_req_ready) ||
      hit_under_miss_ready || sec_ready;
    // A read hit needs an existing MESI copy. A write hit is silent only in
    // E/M; an S-state store requires a Directory Upgrade and counts as a miss.
    assign cpu_hit_event[core] = !reset && cpu_req_valid[core] &&
      cpu_req_ready[core] && lookup_hit &&
      (!cpu_req_write[core] || (lookup_state == MESI_E) ||
       (lookup_state == MESI_M));
    assign cpu_miss_event[core] = !reset && cpu_req_valid[core] &&
      cpu_req_ready[core] && !cpu_hit_event[core];
    // Early restart capture: the refill beat that carries the requested word
    // of a read miss. Stores never take this path (their data merges into the
    // line after refill), so store commit timing is unchanged.
    assign early_capture = (controller_cpu_state == CPU_REFILL_STATE) &&
                           !pending_cpu_write_q && !early_resp_done_q &&
                           refill_valid && array_refill_ready &&
                           (refill_beat_idx == ctrl_resp_addr[5:3]);
    assign ctrl_resp_visible = ctrl_resp_valid && !early_resp_done_q &&
                               (!ctrl_resp_write || array_store_ready);
    // Response priority: hit-under-miss bypass, early restart, secondary
    // miss, then the controller's own response.
    assign cpu_resp_valid[core] = hit_resp_valid_q || early_resp_valid_q ||
                                  sec_resp_valid_q || ctrl_resp_visible;
    assign cpu_resp_addr[core] = hit_resp_valid_q ? hit_resp_addr_q :
                                 early_resp_valid_q ? early_resp_addr_q :
                                 sec_resp_valid_q ? sec_addr_q :
                                                    ctrl_resp_addr;
    assign cpu_resp_write[core] =
      (hit_resp_valid_q || early_resp_valid_q || sec_resp_valid_q) ?
        1'b0 : ctrl_resp_write;
    assign cpu_resp_txn_id[core] = hit_resp_valid_q ? hit_resp_txn_id_q :
                                   early_resp_valid_q ? early_resp_txn_id_q :
                                   sec_resp_valid_q ? sec_txn_q :
                                                      ctrl_resp_txn_id;
    assign cpu_resp_rdata[core] = hit_resp_valid_q ? hit_resp_data_q :
                                  early_resp_valid_q ? early_resp_data_q :
                                  sec_resp_valid_q ? sec_resp_data_q :
                                                     lookup_word;
    // Once the early response was delivered, retire the controller's response
    // internally (no CPU handshake) so it returns to idle.
    assign ctrl_resp_ready = early_resp_done_q ?
      (ctrl_resp_valid && !early_resp_valid_q) :
      (!hit_resp_valid_q && !early_resp_valid_q && !sec_resp_valid_q &&
       cpu_resp_ready[core] &&
       ctrl_resp_valid && (!ctrl_resp_write || array_store_ready));

    assign arb_req_is_replace = (replace_state_q == REPLACE_SEND_PUT);
    // Request channel priority: replacement Put, controller, secondary miss.
    logic arb_req_is_sec;
    assign arb_req_is_sec = !arb_req_is_replace && !controller_req_valid[core] &&
                            (sec_state_q == SEC_SEND);
    assign arb_req_valid[core] = arb_req_is_replace ? 1'b1 :
                                 controller_req_valid[core] ? 1'b1 : arb_req_is_sec;
    assign arb_req_opcode[core] = arb_req_is_replace ? replace_opcode_q :
                                  arb_req_is_sec ? REQ_GETS :
                                                   controller_req_opcode[core];
    assign arb_req_addr[core] = arb_req_is_replace ? replace_line_addr_q :
                                arb_req_is_sec ? line_align(sec_addr_q) :
                                                 controller_req_addr[core];
    assign arb_req_txn_id[core] = arb_req_is_replace ? replace_txn_q :
                                  arb_req_is_sec ? sec_txn_q :
                                                   controller_req_txn_id[core];
    assign controller_req_ready[core] = arb_req_ready[core] && !arb_req_is_replace;
    assign sec_req_fire = arb_req_is_sec && arb_req_ready[core];

    // Route grants by opcode: a PutAck belongs to the replacement FSM, every
    // other grant to the controller. With the Put off the critical path both
    // can be outstanding at once, so state-based steering would let a data
    // grant block the PutAck behind it on the shared channel.
    assign putack_grant = (grant_opcode[core] == GRANT_PUT_ACK);
    assign sec_grant_match = !putack_grant && (sec_state_q == SEC_WAIT_GRANT) &&
                             (grant_txn_id[core] == sec_txn_q);
    assign ctrl_grant_valid = grant_valid[core] && !putack_grant && !sec_grant_match;
    assign ctrl_grant_opcode = grant_opcode[core];
    assign ctrl_grant_txn_id = grant_txn_id[core];
    assign ctrl_grant_commit_ready = grant_commit_ready[core] &&
                                     !replace_commit_offer;
    assign sec_commit_offer = (sec_state_q == SEC_COMMIT) &&
                              !replace_commit_offer && !ctrl_grant_commit_valid;
    assign evict_grant_ready = (grant_txn_id[core] == replace_txn_q) &&
                               (grant_opcode[core] == GRANT_PUT_ACK);
    assign grant_ready[core] = putack_grant ?
      ((replace_state_q == REPLACE_WAIT_ACK) && evict_grant_ready) :
      sec_grant_match ? 1'b1 : ctrl_grant_ready;
    assign replace_commit_offer = (replace_state_q == REPLACE_WAIT_COMMIT) &&
                                  !inv_pending_q;
    assign grant_commit_valid[core] =
      replace_commit_offer || ctrl_grant_commit_valid || sec_commit_offer;
    assign grant_commit_txn_id[core] =
      replace_commit_offer ? replace_txn_q :
      ctrl_grant_commit_valid ? ctrl_grant_commit_txn_id : sec_txn_q;

    // Replacement owns the L1 array only while it reads/streams the victim or
    // commits its invalidation. During the protocol wait states it has no array
    // port reservation, so allow a different-line Snoop to make progress. This
    // is required when an L2 victim Snoop targets an L1 that is waiting for a
    // PutAck: serializing all Snoops behind that replacement deadlocks the
    // shared line engine. A Snoop for the replacement's own line remains
    // serialized until the Put transaction retires.
    always_comb begin
      replacement_snoop_available = 1'b0;
      case (replace_state_q)
        REPLACE_IDLE: replacement_snoop_available = 1'b1;
        REPLACE_SEND_PUT,
        REPLACE_WAIT_XFER,
        REPLACE_WAIT_ACK,
        REPLACE_WAIT_COMMIT:
          replacement_snoop_available =
            (line_align(snoop_line_addr[core]) != replace_line_addr_q);
        default: replacement_snoop_available = 1'b0;
      endcase
    end
    assign ctrl_snoop_valid = snoop_valid[core] &&
                              replacement_snoop_available;
    assign snoop_ready[core] = ctrl_snoop_ready &&
                               replacement_snoop_available;

    logic replace_owns_meta;
    // The clean-victim invalidation (inv_pending_q) runs in parallel with
    // sending the Put; the dirty-victim invalidation still follows PutAck.
    assign replace_owns_meta = (replace_state_q == REPLACE_INVALIDATE) ||
                               inv_pending_q;
    assign sec_meta_offer = (sec_state_q == SEC_META) && !replace_owns_meta &&
                            !ctrl_cpu_meta_write_valid;
    assign array_cpu_meta_write_valid =
      replace_owns_meta ? 1'b1 : (ctrl_cpu_meta_write_valid || sec_meta_offer);
    assign array_cpu_meta_write_line_addr =
      replace_owns_meta ? replace_line_addr_q :
      ctrl_cpu_meta_write_valid ? ctrl_cpu_meta_write_line_addr :
                                  line_align(sec_addr_q);
    assign array_cpu_meta_write_state =
      replace_owns_meta ? MESI_I :
      ctrl_cpu_meta_write_valid ? ctrl_cpu_meta_write_state :
                                  grant_to_mesi(sec_grant_opcode_q);
    assign ctrl_cpu_meta_write_ready = array_cpu_meta_write_ready &&
                                       !replace_owns_meta;
    assign metadata_commit_is_snoop[core] =
      snoop_meta_write_valid && snoop_meta_write_ready;
    assign metadata_commit_valid[core] = metadata_commit_is_snoop[core] ||
      (array_cpu_meta_write_valid && array_cpu_meta_write_ready);
    assign metadata_commit_line_addr[core] = metadata_commit_is_snoop[core] ?
      snoop_meta_write_line_addr : array_cpu_meta_write_line_addr;
    assign metadata_commit_state[core] = metadata_commit_is_snoop[core] ?
      snoop_meta_write_state : array_cpu_meta_write_state;

    assign evict_line_rd_valid = (replace_state_q == REPLACE_READ_REQ);
    assign array_line_data_valid = array_rd_active_q && !array_rd_owner_evict_q &&
                                   array_line_data_valid_int;
    assign array_line_data_ready = array_rd_active_q &&
      (array_rd_owner_evict_q ? put_data_ready[core] :
                                ctrl_snoop_array_data_ready);
    assign put_data_valid[core] = array_rd_active_q && array_rd_owner_evict_q &&
                                  array_line_data_valid_int &&
                                  (replace_state_q == REPLACE_STREAM_M);
    assign put_data_beat_idx[core] = array_line_data_beat_idx_int;
    assign put_data[core] = array_line_data_int;
    assign put_data_last[core] = array_line_data_last_int;

    always_comb begin
      array_line_rd_valid = 1'b0;
      array_line_rd_addr = snoop_line_rd_addr;
      array_rd_select_evict = 1'b0;
      if (!array_rd_active_q) begin
        if (snoop_line_rd_valid) begin
          array_line_rd_valid = 1'b1;
          array_line_rd_addr = snoop_line_rd_addr;
        end else if (evict_line_rd_valid) begin
          array_line_rd_valid = 1'b1;
          array_line_rd_addr = replace_line_addr_q;
          array_rd_select_evict = 1'b1;
        end
      end
      snoop_line_rd_ready_int = array_line_rd_ready && !array_rd_active_q &&
                                snoop_line_rd_valid;
      evict_line_rd_ready = array_line_rd_ready && !array_rd_active_q &&
                            !snoop_line_rd_valid && evict_line_rd_valid;
    end

    always_ff @(posedge clock) begin
      if (reset) begin
        allocation_way_q <= '0;
        store_wmask_q <= '0;
        store_wdata_q <= '0;
        replace_state_q <= REPLACE_IDLE;
        replace_opcode_q <= REQ_PUTS;
        replace_line_addr_q <= '0;
        pending_cpu_addr_q <= '0;
        pending_cpu_write_q <= 1'b0;
        replace_txn_q <= '0;
        replace_txn_counter_q <= '0;
        replace_protocol_error_q <= 1'b0;
        early_inv_q <= 1'b0;
        inv_pending_q <= 1'b0;
        snoop_start_beat_q <= '0;
        replay_pending_q <= 1'b0;
        array_rd_active_q <= 1'b0;
        array_rd_owner_evict_q <= 1'b0;
        snoop_active_q <= 1'b0;
        hit_resp_valid_q <= 1'b0;
        hit_resp_addr_q <= '0;
        hit_resp_data_q <= '0;
        hit_resp_txn_id_q <= '0;
        hit_bypass_started_q <= 1'b0;
        hit_next_txn_id_q <= '0;
        early_resp_valid_q <= 1'b0;
        early_resp_done_q <= 1'b0;
        early_resp_addr_q <= '0;
        early_resp_data_q <= '0;
        early_resp_txn_id_q <= '0;
      end else begin
        if (replay_pending_q && ctrl_cpu_req_valid && ctrl_cpu_req_ready)
          replay_pending_q <= 1'b0;
        if (snoop_valid[core] && snoop_ready[core])
          snoop_start_beat_q <= snoop_start_beat[core];
        if (inv_pending_q && array_cpu_meta_write_valid &&
            array_cpu_meta_write_ready)
          inv_pending_q <= 1'b0;
        if (early_capture) begin
          early_resp_valid_q <= 1'b1;
          early_resp_done_q <= 1'b1;
          early_resp_addr_q <= ctrl_resp_addr;
          early_resp_data_q <= refill_data;
          early_resp_txn_id_q <= ctrl_resp_txn_id;
        end else if (early_resp_valid_q && !hit_resp_valid_q &&
                     cpu_resp_ready[core]) begin
          early_resp_valid_q <= 1'b0;
        end
        if (early_resp_done_q && ctrl_resp_valid && ctrl_resp_ready)
          early_resp_done_q <= 1'b0;

        if (hit_under_miss_accept) begin
          hit_resp_valid_q <= 1'b1;
          hit_resp_addr_q <= cpu_req_addr[core];
          hit_resp_data_q <= lookup_word;
          // Bypass responses advance through the ID space while skipping the
          // active miss ID, so outstanding transactions remain distinguishable.
          hit_resp_txn_id_q <= hit_alloc_txn_id_safe;
          hit_next_txn_id_q <= hit_next_txn_id_safe;
          hit_bypass_started_q <= 1'b1;
        end else if (hit_resp_valid_q && cpu_resp_ready[core]) begin
          hit_resp_valid_q <= 1'b0;
        end

        // Neither a hit-under-miss bypass nor a secondary miss touches the
        // controller's pending-request registers.
        if (cpu_req_valid[core] && cpu_req_ready[core] &&
            !hit_under_miss_accept && !sec_accept) begin
          hit_bypass_started_q <= 1'b0;
          pending_cpu_addr_q <= cpu_req_addr[core];
          pending_cpu_write_q <= cpu_req_write[core];
          store_wmask_q <= cpu_req_wmask[core];
          store_wdata_q <= cpu_req_wdata[core];
          if (request_needs_replace) begin
            // Victim selection is known combinationally in the accepting
            // cycle, so the former REPLACE_CHECK cycle is folded in here.
            allocation_way_q <= replace_way_int;
            replace_line_addr_q <= replace_line_addr_int;
            replace_txn_q <= {1'b1, replace_txn_counter_q[TXN_ID_WIDTH-2:0]};
            replace_txn_counter_q <= replace_txn_counter_q + 1'b1;
            case (replace_state_int)
              MESI_S, MESI_E: begin
                // Clean victim: invalidate locally while the Put is sent.
                replace_opcode_q <= (replace_state_int == MESI_S) ? REQ_PUTS : REQ_PUTE;
                early_inv_q <= 1'b1;
                inv_pending_q <= 1'b1;
                replace_state_q <= REPLACE_SEND_PUT;
              end
              MESI_M: begin
                replace_opcode_q <= REQ_PUTM;
                replace_state_q <= REPLACE_SEND_PUT;
              end
              default: begin
                replace_protocol_error_q <= 1'b1;
                replace_state_q <= REPLACE_ERROR;
              end
            endcase
          end else begin
            // A hit or a cold miss with a free way skips REPLACE_CHECK and was
            // issued to the controller in this same cycle (direct_issue).
            // Capture the allocation way for a later refill.
            //
            // On a hit, allocate the hit way, not the replacement pointer. An
            // S-state store becomes an Upgrade; if a racing Snoop invalidates
            // the line before the Grant, the Directory answers with DataM and
            // the L1 refills. The hit way is then the only way guaranteed to
            // be free: the replacement pointer may name another live line in
            // a full set, which made refill_ready stay low forever (deadlock
            // found by the S-shape litmus test).
            allocation_way_q <= lookup_hit ? lookup_way : replace_way_int;
            // The controller accepted the request this same cycle (direct
            // issue), so the replacement FSM stays idle.
            replace_state_q <= REPLACE_IDLE;
          end
        end else if (!hit_under_miss_accept) begin
          if (snoop_valid[core] && snoop_ready[core])
            snoop_active_q <= 1'b1;
          if (snoop_rsp_valid[core] && snoop_rsp_ready[core])
            snoop_active_q <= 1'b0;
          if (!array_rd_active_q && array_line_rd_valid && array_line_rd_ready) begin
            array_rd_active_q <= 1'b1;
            array_rd_owner_evict_q <= array_rd_select_evict;
          end else if (array_rd_active_q && array_line_data_valid_int &&
                       array_line_data_ready && array_line_data_last_int) begin
            array_rd_active_q <= 1'b0;
          end

          case (replace_state_q)
          REPLACE_CHECK: begin
            allocation_way_q <= replace_way_int;
            if (request_needs_replace) begin
              replace_line_addr_q <= replace_line_addr_int;
              // Replacement Puts use the upper half of the txn space; the
              // controller uses the lower half. They can be in the Directory
              // at the same time, which matches commits by (src, txn).
              replace_txn_q <= {1'b1, replace_txn_counter_q[TXN_ID_WIDTH-2:0]};
              replace_txn_counter_q <= replace_txn_counter_q + 1'b1;
              case (replace_state_int)
                MESI_S: begin replace_opcode_q <= REQ_PUTS; replace_state_q <= REPLACE_EARLY_INV; end
                MESI_E: begin replace_opcode_q <= REQ_PUTE; replace_state_q <= REPLACE_EARLY_INV; end
                MESI_M: begin replace_opcode_q <= REQ_PUTM; replace_state_q <= REPLACE_SEND_PUT; end
                default: begin
                  replace_protocol_error_q <= 1'b1;
                  replace_state_q <= REPLACE_ERROR;
                end
              endcase
            end else begin
              replace_state_q <= REPLACE_REPLAY;
            end
          end
          REPLACE_SEND_PUT: begin
            if (arb_req_valid[core] && arb_req_ready[core]) begin
              if (replace_opcode_q == REQ_PUTM)
                replace_state_q <= REPLACE_WAIT_XFER;
              else
                replace_state_q <= REPLACE_WAIT_ACK;
              // The victim way is already free: release the CPU request now
              // instead of after PutAck + commit + invalidate.
              if (early_inv_q)
                replay_pending_q <= 1'b1;
            end
          end
          REPLACE_WAIT_XFER: begin
            if (put_xfer_start[core] &&
                (put_xfer_addr[core] == replace_line_addr_q) &&
                (put_xfer_txn_id[core] == replace_txn_q))
              replace_state_q <= REPLACE_READ_REQ;
          end
          REPLACE_READ_REQ: begin
            if (evict_line_rd_valid && evict_line_rd_ready)
              replace_state_q <= REPLACE_STREAM_M;
          end
          REPLACE_STREAM_M: begin
            if (put_data_valid[core] && put_data_ready[core] &&
                put_data_last[core])
              replace_state_q <= REPLACE_WAIT_ACK;
          end
          REPLACE_WAIT_ACK: begin
            if (grant_valid[core] && grant_ready[core] && putack_grant)
              replace_state_q <= REPLACE_WAIT_COMMIT;
          end
          REPLACE_WAIT_COMMIT: begin
            if (grant_commit_valid[core] && grant_commit_ready[core]) begin
              if (early_inv_q) begin
                // The commit is held until the local invalidation is done
                // (see grant_commit_valid), so the Put is fully retired here.
                early_inv_q <= 1'b0;
                replace_state_q <= REPLACE_IDLE;
              end else begin
                replace_state_q <= REPLACE_INVALIDATE;
              end
            end
          end
          REPLACE_INVALIDATE: begin
            if (array_cpu_meta_write_valid && array_cpu_meta_write_ready)
              replace_state_q <= REPLACE_REPLAY;
          end
          REPLACE_REPLAY: begin
            if (ctrl_cpu_req_valid && ctrl_cpu_req_ready)
              replace_state_q <= REPLACE_IDLE;
          end
          default: begin end
          endcase
        end
      end
    end

    logic ctrl_grant_data_ready;
    assign sec_refill_active = (sec_state_q == SEC_REFILL) &&
                               (grant_data_txn_id[core] == sec_txn_q);
    assign grant_data_valid_ctrl = grant_data_valid[core] && !sec_refill_active;
    assign grant_data_ready[core] = sec_refill_active ? array_refill_ready :
                                                        ctrl_grant_data_ready;

    always_ff @(posedge clock) begin : secondary_miss
      if (reset) begin
        sec_state_q <= SEC_IDLE;
        sec_addr_q <= '0;
        sec_way_q <= '0;
        sec_txn_q <= '0;
        sec_txn_toggle_q <= 1'b0;
        sec_grant_opcode_q <= GRANT_DATA_S;
        sec_resp_valid_q <= 1'b0;
        sec_resp_data_q <= '0;
        sec_protocol_error_q <= 1'b0;
      end else begin
        if (sec_resp_valid_q && !hit_resp_valid_q && !early_resp_valid_q &&
            cpu_resp_ready[core])
          sec_resp_valid_q <= 1'b0;
        case (sec_state_q)
          SEC_IDLE: if (sec_accept) begin
            sec_addr_q <= cpu_req_addr[core];
            sec_way_q <= replace_way_int;
            sec_txn_q <= {2'b01, {(TXN_ID_WIDTH-3){1'b0}}, sec_txn_toggle_q};
            sec_txn_toggle_q <= !sec_txn_toggle_q;
            sec_state_q <= SEC_SEND;
          end
          SEC_SEND: if (sec_req_fire) sec_state_q <= SEC_WAIT_GRANT;
          SEC_WAIT_GRANT: if (grant_valid[core] && sec_grant_match) begin
            sec_grant_opcode_q <= grant_opcode[core];
            if (grant_contains_data(grant_opcode[core]))
              sec_state_q <= SEC_REFILL;
            else
              sec_protocol_error_q <= 1'b1;
          end
          SEC_REFILL: if (grant_data_valid[core] && sec_refill_active &&
                          array_refill_ready) begin
            // Early restart for the secondary miss: answer on its own word.
            if (grant_data_beat_idx[core] == sec_addr_q[5:3]) begin
              sec_resp_valid_q <= 1'b1;
              sec_resp_data_q <= grant_data[core];
            end
            if (grant_data_last[core]) sec_state_q <= SEC_META;
          end
          SEC_META: if (sec_meta_offer && array_cpu_meta_write_ready)
            sec_state_q <= SEC_COMMIT;
          SEC_COMMIT: if (sec_commit_offer && grant_commit_ready[core])
            sec_state_q <= SEC_IDLE;
          default: sec_state_q <= SEC_IDLE;
        endcase
      end
    end

    /* verilator lint_off PINCONNECTEMPTY */
    MesiL1Controller #(.TXN_ID_WIDTH(TXN_ID_WIDTH)) l1_controller (
      .clock(clock), .reset(reset),
      .cpu_req_valid(ctrl_cpu_req_valid), .cpu_req_ready(ctrl_cpu_req_ready),
      .cpu_req_addr(ctrl_cpu_req_addr), .cpu_req_write(ctrl_cpu_req_write),
      .cpu_req_hit(lookup_hit), .cpu_req_line_state(lookup_state),
      .cpu_resp_valid(ctrl_resp_valid), .cpu_resp_ready(ctrl_resp_ready),
      .cpu_resp_addr(ctrl_resp_addr), .cpu_resp_write(ctrl_resp_write),
      .cpu_resp_txn_id(ctrl_resp_txn_id),
      .dir_req_valid(controller_req_valid[core]),
      .dir_req_ready(controller_req_ready[core]),
      .dir_req_opcode(controller_req_opcode[core]),
      .dir_req_line_addr(controller_req_addr[core]),
      .dir_req_txn_id(controller_req_txn_id[core]),
      .grant_valid(ctrl_grant_valid), .grant_ready(ctrl_grant_ready),
      .grant_opcode(ctrl_grant_opcode), .grant_txn_id(ctrl_grant_txn_id),
      .grant_data_valid(grant_data_valid_ctrl),
      .grant_data_ready(ctrl_grant_data_ready),
      .grant_data_txn_id(grant_data_txn_id[core]),
      .grant_data_beat_idx(grant_data_beat_idx[core]),
      .grant_data(grant_data[core]), .grant_data_last(grant_data_last[core]),
      .refill_valid(refill_valid), .refill_ready(array_refill_ready),
      .refill_txn_id(), .refill_beat_idx(refill_beat_idx),
      .refill_data(refill_data), .refill_last(refill_last),
      .grant_commit_valid(ctrl_grant_commit_valid),
      .grant_commit_ready(ctrl_grant_commit_ready),
      .grant_commit_txn_id(ctrl_grant_commit_txn_id),
      .snoop_valid(ctrl_snoop_valid), .snoop_ready(ctrl_snoop_ready),
      .snoop_line_addr(snoop_line_addr[core]),
      .snoop_opcode({1'b0, snoop_opcode[core]}), .snoop_txn_id(snoop_txn_id[core]),
      .snoop_tag_hit(snoop_lookup_hit), .snoop_line_state(snoop_lookup_state),
      .snoop_rsp_valid(snoop_rsp_valid[core]),
      .snoop_rsp_ready(snoop_rsp_ready[core]),
      .snoop_rsp_opcode(snoop_rsp_opcode[core]),
      .snoop_rsp_txn_id(snoop_rsp_txn_id[core]),
      .snoop_rsp_has_data(snoop_rsp_has_data[core]),
      .snoop_line_rd_valid(snoop_line_rd_valid),
      .snoop_line_rd_ready(snoop_line_rd_ready),
      .snoop_line_rd_addr(snoop_line_rd_addr),
      .snoop_line_rd_hit(array_line_rd_hit_int),
      .snoop_array_data_valid(array_line_data_valid),
      .snoop_array_data_ready(ctrl_snoop_array_data_ready),
      .snoop_array_beat_idx(array_line_data_beat_idx),
      .snoop_array_data(array_line_data), .snoop_array_last(array_line_data_last),
      .snoop_data_valid(snoop_data_valid[core]),
      .snoop_data_ready(snoop_data_ready[core]),
      .snoop_data_txn_id(snoop_data_txn_id[core]),
      .snoop_data_beat_idx(snoop_data_beat_idx[core]),
      .snoop_data(snoop_data[core]), .snoop_data_last(snoop_data_last[core]),
      .cpu_meta_write_valid(ctrl_cpu_meta_write_valid),
      .cpu_meta_write_ready(ctrl_cpu_meta_write_ready),
      .cpu_meta_write_line_addr(ctrl_cpu_meta_write_line_addr),
      .cpu_meta_write_state(ctrl_cpu_meta_write_state),
      .snoop_meta_write_valid(snoop_meta_write_valid),
      .snoop_meta_write_ready(snoop_meta_write_ready),
      .snoop_meta_write_line_addr(snoop_meta_write_line_addr),
      .snoop_meta_write_state(snoop_meta_write_state),
      .protocol_error(ctrl_protocol_error),
      .monitor_cpu_state(controller_cpu_state),
      .monitor_snoop_state(controller_snoop_state),
      .monitor_cpu_active_addr(controller_cpu_active_addr)
    );

    MesiL1Array #(
      .SETS(L1_SETS), .WAYS(4), .TAG_WIDTH(26 - $clog2(L1_SETS))
    ) l1_array (
      .clock(clock), .reset(reset),
      .cpu_lookup_addr(lookup_addr), .cpu_lookup_hit(lookup_hit),
      .cpu_lookup_way(lookup_way), .cpu_lookup_state(lookup_state),
      .cpu_lookup_word(lookup_word),
      .snoop_lookup_addr(snoop_line_addr[core]),
      .snoop_lookup_hit(snoop_lookup_hit),
      .snoop_lookup_way(),
      .snoop_lookup_state(snoop_lookup_state),
      .replace_valid(replace_valid[core]), .replace_way(replace_way_int),
      .replace_state(replace_state_int),
      .replace_line_addr(replace_line_addr_int),
      .cpu_meta_write_valid(array_cpu_meta_write_valid),
      .cpu_meta_write_ready(array_cpu_meta_write_ready),
      .cpu_meta_write_line_addr(array_cpu_meta_write_line_addr),
      .cpu_meta_write_state(array_cpu_meta_write_state),
      .snoop_meta_write_valid(snoop_meta_write_valid),
      .snoop_meta_write_ready(snoop_meta_write_ready),
      .snoop_meta_write_line_addr(snoop_meta_write_line_addr),
      .snoop_meta_write_state(snoop_meta_write_state),
      // The secondary miss drives the refill port while its data streams
      // (one grant stream per core at a time, so never concurrently).
      .refill_valid(sec_refill_active ? grant_data_valid[core] : refill_valid),
      .refill_ready(array_refill_ready),
      .refill_line_addr(sec_refill_active ? line_align(sec_addr_q) : ctrl_resp_addr),
      .refill_way(sec_refill_active ? sec_way_q : allocation_way_q),
      .refill_beat_idx(sec_refill_active ? grant_data_beat_idx[core] : refill_beat_idx),
      .refill_data(sec_refill_active ? grant_data[core] : refill_data),
      .refill_last(sec_refill_active ? grant_data_last[core] : refill_last),
      // Commit store data only on the controller's own response handshake.
      // cpu_resp_valid also carries the hit-under-miss bypass response, so
      // using it here would write a pending store while the bypass response
      // is consumed, before the store owns the line in E/M.
      .cpu_store_valid(ctrl_resp_ready && ctrl_resp_write),
      .cpu_store_ready(array_store_ready), .cpu_store_addr(ctrl_resp_addr),
      .cpu_store_way(lookup_way), .cpu_store_wmask(store_wmask_q),
      .cpu_store_wdata(store_wdata_q),
      .line_rd_valid(array_line_rd_valid),
      .line_rd_ready(array_line_rd_ready), .line_rd_addr(array_line_rd_addr),
      .line_rd_start_beat(array_rd_select_evict ? 3'd0 : snoop_start_beat_q),
      .line_rd_hit(array_line_rd_hit_int),
      .line_rd_miss_ok(!array_rd_select_evict),
      .line_data_valid(array_line_data_valid_int),
      .line_data_ready(array_line_data_ready),
      .line_data_beat_idx(array_line_data_beat_idx_int),
      .line_data(array_line_data_int), .line_data_last(array_line_data_last_int),
      .protocol_error(array_protocol_error[core])
    );
    /* verilator lint_on PINCONNECTEMPTY */

    assign replace_way[core] = replace_way_int;
    assign replace_state[core] = replace_state_int;
    assign replace_line_addr[core] = replace_line_addr_int;
    assign snoop_line_rd_ready = snoop_line_rd_ready_int;
    assign array_line_data_beat_idx = array_line_data_beat_idx_int;
    assign array_line_data = array_line_data_int;
    assign array_line_data_last = array_line_data_last_int;
    assign controller_protocol_error[core] =
      // MesiL1Array latches a line-read miss into array_protocol_error on the
      // accepted handshake. Do not mirror that event combinationally here:
      // it feeds the subsystem fatal gate while Snoop ready depends on the
      // lookup address, creating a ready/address loop across the Directory.
      ctrl_protocol_error | replace_protocol_error_q | sec_protocol_error_q;
  end

  CoherenceRequestArbiter #(.TXN_ID_WIDTH(TXN_ID_WIDTH)) request_arbiter (
    .clock(clock), .reset(reset),
    .in_valid(arb_req_valid), .in_ready(arb_req_ready),
    .in_opcode(arb_req_opcode), .in_line_addr(arb_req_addr),
    .in_txn_id(arb_req_txn_id), .out_valid(dir_req_valid),
    .out_ready(dir_req_ready_from_directory), .out_src_id(dir_req_src_id),
    .out_opcode(dir_req_opcode), .out_line_addr(dir_req_line_addr),
    .out_txn_id(dir_req_txn_id)
  );

endmodule
