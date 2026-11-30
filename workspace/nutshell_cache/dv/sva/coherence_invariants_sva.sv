// Global MESI invariants checked every cycle across both L1 arrays and the
// shared L2/Directory array. Bound into CoherentCacheSubsystem by
// dv/sva/coherence_sva_binds.sv.
//
//   SWMR      single-writer / multiple-reader: if one L1 holds a line in E or
//             M, the other L1 holds no valid copy of that line.
//   INCLUSION every valid L1 line is present (valid, same tag) in the
//             inclusive L2.
//   TRACKED   the Directory never loses a copy: a valid L1 line is either a
//             recorded sharer or the recorded owner of a DIR_U entry.
//   OWNER     an E/M copy in L1 is the recorded owner of a DIR_U entry.
//
// TRACKED and OWNER are relaxed for (a) the single line a core is currently
// evicting (its Put may be committed by the Directory before the L1 clears
// the way) and (b) the line a core's snoop FSM is currently serving: with the
// owner-to-requester overlap the Directory commits the new owner on the first
// owner-data beat, while the old owner invalidates after its last beat. That
// line is locked in the old owner (same-line CPU access waits for the snoop)
// and serialized in the Directory. SWMR and INCLUSION have no exceptions.
module CoherenceInvariantsSva #(
  parameter int L1_SETS = 128,
  parameter int L1_WAYS = 4,
  parameter int L1_TAG_WIDTH = 19,
  parameter int L2_SETS = 512,
  parameter int L2_WAYS = 8,
  parameter int L2_TAG_WIDTH = 17
) (
  input logic clock,
  input logic reset,
  input logic l1_valid_0 [0:L1_SETS-1][0:L1_WAYS-1],
  input logic [L1_TAG_WIDTH-1:0] l1_tag_0 [0:L1_SETS-1][0:L1_WAYS-1],
  input coherence_protocol_pkg::mesi_state_t
        l1_state_0 [0:L1_SETS-1][0:L1_WAYS-1],
  input logic l1_valid_1 [0:L1_SETS-1][0:L1_WAYS-1],
  input logic [L1_TAG_WIDTH-1:0] l1_tag_1 [0:L1_SETS-1][0:L1_WAYS-1],
  input coherence_protocol_pkg::mesi_state_t
        l1_state_1 [0:L1_SETS-1][0:L1_WAYS-1],
  input logic l2_valid [0:L2_SETS-1][0:L2_WAYS-1],
  input logic [L2_TAG_WIDTH-1:0] l2_tag [0:L2_SETS-1][0:L2_WAYS-1],
  input coherence_protocol_pkg::directory_state_t
        l2_dir_state [0:L2_SETS-1][0:L2_WAYS-1],
  input logic [1:0] l2_sharers [0:L2_SETS-1][0:L2_WAYS-1],
  input logic l2_owner [0:L2_SETS-1][0:L2_WAYS-1],
  input logic replace_busy_0,
  input logic replace_busy_1,
  input logic [31:0] replace_line_addr_0,
  input logic [31:0] replace_line_addr_1,
  input logic snoop_busy_0,
  input logic snoop_busy_1,
  input logic [31:0] snoop_line_addr_0,
  input logic [31:0] snoop_line_addr_1
);
  import coherence_protocol_pkg::*;
  localparam int L1_SET_W = $clog2(L1_SETS);
  localparam int L2_SET_W = $clog2(L2_SETS);

  function automatic logic [31:0] l1_line_addr(
    input logic [L1_TAG_WIDTH-1:0] tag, input int set
  );
    l1_line_addr = {tag, L1_SET_W'(set), 6'b0};
  endfunction

  logic l1_valid [0:1][0:L1_SETS-1][0:L1_WAYS-1];
  logic [L1_TAG_WIDTH-1:0] l1_tag [0:1][0:L1_SETS-1][0:L1_WAYS-1];
  mesi_state_t l1_state [0:1][0:L1_SETS-1][0:L1_WAYS-1];
  logic replace_busy [0:1];
  logic [31:0] replace_line_addr [0:1];
  always_comb begin
    l1_valid[0] = l1_valid_0;  l1_valid[1] = l1_valid_1;
    l1_tag[0] = l1_tag_0;      l1_tag[1] = l1_tag_1;
    l1_state[0] = l1_state_0;  l1_state[1] = l1_state_1;
    replace_busy[0] = replace_busy_0;
    replace_busy[1] = replace_busy_1;
    replace_line_addr[0] = replace_line_addr_0;
    replace_line_addr[1] = replace_line_addr_1;
  end

  logic swmr_violation;
  logic inclusion_violation;
  logic tracked_violation;
  logic owner_violation;
  logic [31:0] bad_line;

  always_comb begin
    swmr_violation = 1'b0;
    inclusion_violation = 1'b0;
    tracked_violation = 1'b0;
    owner_violation = 1'b0;
    bad_line = '0;

    for (int s = 0; s < L1_SETS; s++) begin
      // SWMR: compare every way pair of the two L1s in this set.
      for (int a = 0; a < L1_WAYS; a++) begin
        for (int b = 0; b < L1_WAYS; b++) begin
          if (l1_valid[0][s][a] && l1_valid[1][s][b] &&
              (l1_tag[0][s][a] == l1_tag[1][s][b]) &&
              ((l1_state[0][s][a] inside {MESI_E, MESI_M}) ||
               (l1_state[1][s][b] inside {MESI_E, MESI_M}))) begin
            swmr_violation = 1'b1;
            bad_line = l1_line_addr(l1_tag[0][s][a], s);
          end
        end
      end

      // Inclusion and Directory tracking for every valid L1 line.
      for (int c = 0; c < 2; c++) begin
        for (int w = 0; w < L1_WAYS; w++) begin
          if (l1_valid[c][s][w]) begin
            automatic logic [31:0] line = l1_line_addr(l1_tag[c][s][w], s);
            automatic int l2s = int'(line[6 +: L2_SET_W]);
            automatic logic [L2_TAG_WIDTH-1:0] l2t = line[6+L2_SET_W +: L2_TAG_WIDTH];
            automatic logic found = 1'b0;
            automatic logic tracked = 1'b0;
            automatic logic owned = 1'b0;
            automatic logic evicting =
              (replace_busy[c] && (replace_line_addr[c][31:6] == line[31:6])) ||
              ((c == 0) ? (snoop_busy_0 && (snoop_line_addr_0[31:6] == line[31:6]))
                        : (snoop_busy_1 && (snoop_line_addr_1[31:6] == line[31:6])));
            for (int v = 0; v < L2_WAYS; v++) begin
              if (l2_valid[l2s][v] && (l2_tag[l2s][v] == l2t)) begin
                found = 1'b1;
                owned = (l2_dir_state[l2s][v] == DIR_U) &&
                        (l2_owner[l2s][v] == c[0]);
                tracked = owned || l2_sharers[l2s][v][c];
              end
            end
            if (!found) begin
              inclusion_violation = 1'b1;
              bad_line = line;
            end else if (!evicting && !tracked) begin
              tracked_violation = 1'b1;
              bad_line = line;
            end else if (!evicting &&
                         (l1_state[c][s][w] inside {MESI_E, MESI_M}) &&
                         !owned) begin
              owner_violation = 1'b1;
              bad_line = line;
            end
          end
        end
      end
    end
  end

  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  a_swmr: assert property (!swmr_violation)
    else $error("SVA SWMR violated for line %h", bad_line);
  a_inclusion: assert property (!inclusion_violation)
    else $error("SVA L2 inclusion violated for line %h", bad_line);
  a_dir_tracks_copy: assert property (!tracked_violation)
    else $error("SVA Directory lost track of an L1 copy of line %h", bad_line);
  a_dir_owner_of_exclusive: assert property (!owner_violation)
    else $error("SVA E/M copy of line %h is not the Directory owner", bad_line);
endmodule
