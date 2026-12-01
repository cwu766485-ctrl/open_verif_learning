// System-level bounded proof of the MESI invariants on the complete
// CoherentCacheSubsystem (two L1 controllers + arrays, request/snoop
// arbiters, four-context Directory, inclusive L2, shared line engine and
// memory refill MSHRs).
//
// Reduced geometry: 2 L1 sets x 4 ways per core, 2 L2 sets x 8 ways. Both
// cores issue fully symbolic loads/stores to four cache lines (three share a
// set), so every interleaving of GetS/GetM/Upgrade, snoops, stale Upgrades,
// ownership transfer and hit-under-miss bypass up to the proof depth is
// explored. Backing memory is a deterministic one-transaction responder with
// a symbolic stall input.
//
// Asserted every cycle:
//   SWMR       no line is E/M in one L1 while valid in the other
//   INCLUSION  every valid L1 line is valid in L2
//   TRACKED    the Directory records every L1 copy (sharer or DIR_U owner)
//   OWNER      every E/M L1 copy is the Directory owner
//   NO_ERROR   no protocol/fatal error flag is ever raised
// TRACKED/OWNER exclude the one line a core is evicting, exactly as the
// simulation checker dv/sva/coherence_invariants_sva.sv does.
module CoherenceSubsystemSwmrFormal (
  input logic clock,
  input logic reset_after_init,
  input logic req_valid_in [0:1],
  input logic req_write_in [0:1],
  input logic [1:0] req_line_sel [0:1],
  input logic resp_ready_in [0:1],
  input logic mem_stall
);
  import coherence_protocol_pkg::*;

  localparam int L1_SETS = 2;
  localparam int L2_SETS = 2;
  localparam int L1_TAG_W = 26 - $clog2(L1_SETS);
  localparam int L2_TAG_W = 26 - $clog2(L2_SETS);
  localparam int TXN_W = 3;

  logic reset;
  logic [1:0] init_reset_count = 2'b00;
  always_comb reset = (init_reset_count < 2) || reset_after_init;
  always_ff @(posedge clock)
    if (init_reset_count < 2) init_reset_count <= init_reset_count + 1'b1;

  // Four cacheable lines. Bits [14:7] are equal so the memory MSHR bank's
  // fixed [14:6] set compare matches the 2-set L2 index (bit 6).
  function automatic logic [31:0] line_addr(input logic [1:0] sel);
    case (sel)
      2'd0: line_addr = 32'h0000_8000;  // tag 1, set 0
      2'd1: line_addr = 32'h0001_0000;  // tag 2, set 0
      2'd2: line_addr = 32'h0001_8000;  // tag 3, set 0
      default: line_addr = 32'h0000_8040;  // tag 1, set 1
    endcase
  endfunction

  // ---------------------------------------------------------------- CPU side
  logic cpu_req_valid [0:1], cpu_req_ready [0:1];
  logic [31:0] cpu_req_addr [0:1];
  logic cpu_req_write [0:1];
  logic [7:0] cpu_req_wmask [0:1];
  logic [63:0] cpu_req_wdata [0:1];
  logic cpu_resp_valid [0:1], cpu_resp_ready [0:1];
  // Hold an offered request stable until accepted (LSU contract).
  logic held_q [0:1];
  logic held_write_q [0:1];
  logic [1:0] held_sel_q [0:1];
  for (genvar c = 0; c < 2; c++) begin : g_cpu
    always_comb begin
      cpu_req_valid[c] = held_q[c] || req_valid_in[c];
      cpu_req_write[c] = held_q[c] ? held_write_q[c] : req_write_in[c];
      cpu_req_addr[c] = line_addr(held_q[c] ? held_sel_q[c] : req_line_sel[c]);
      cpu_req_wmask[c] = 8'hFF;
      cpu_req_wdata[c] = 64'(c + 1);
      cpu_resp_ready[c] = resp_ready_in[c];
    end
    always_ff @(posedge clock) begin
      if (reset) begin
        held_q[c] <= 1'b0;
        held_write_q[c] <= 1'b0;
        held_sel_q[c] <= '0;
      end else begin
        held_q[c] <= cpu_req_valid[c] && !cpu_req_ready[c];
        if (!held_q[c]) begin
          held_write_q[c] <= req_write_in[c];
          held_sel_q[c] <= req_line_sel[c];
        end
      end
    end
  end

  // ------------------------------------------------------ backing memory
  logic mem_rd_req_valid, mem_rd_req_ready;
  logic [31:0] mem_rd_req_addr;
  logic [TXN_W-1:0] mem_rd_req_txn_id;
  logic mem_rd_data_valid, mem_rd_data_ready;
  logic [TXN_W-1:0] mem_rd_data_txn_id;
  logic [2:0] mem_rd_data_beat_idx;
  logic mem_rd_data_last;
  logic mem_wr_req_valid, mem_wr_req_ready;
  logic [TXN_W-1:0] mem_wr_req_txn_id;
  logic mem_wr_data_valid, mem_wr_data_ready;
  logic mem_wr_data_last;
  logic mem_wr_rsp_valid, mem_wr_rsp_ready;
  logic [TXN_W-1:0] mem_wr_rsp_txn_id;

  logic rd_busy_q;
  logic [TXN_W-1:0] rd_id_q;
  logic [2:0] rd_beat_q;
  logic wr_busy_q, wr_rsp_q, wr_data_done_q;
  logic [TXN_W-1:0] wr_id_q;

  always_comb begin
    mem_rd_req_ready = !rd_busy_q;
    mem_rd_data_valid = rd_busy_q && !mem_stall;
    mem_rd_data_txn_id = rd_id_q;
    mem_rd_data_beat_idx = rd_beat_q;
    mem_rd_data_last = (rd_beat_q == 3'd7);
    mem_wr_req_ready = !wr_busy_q;
    mem_wr_data_ready = wr_busy_q && !wr_data_done_q && !mem_stall;
    mem_wr_rsp_valid = wr_rsp_q;
    mem_wr_rsp_txn_id = wr_id_q;
  end

  always_ff @(posedge clock) begin
    if (reset) begin
      rd_busy_q <= 1'b0;
      rd_id_q <= '0;
      rd_beat_q <= '0;
      wr_busy_q <= 1'b0;
      wr_rsp_q <= 1'b0;
      wr_data_done_q <= 1'b0;
      wr_id_q <= '0;
    end else begin
      if (mem_rd_req_valid && mem_rd_req_ready) begin
        rd_busy_q <= 1'b1;
        rd_id_q <= mem_rd_req_txn_id;
        rd_beat_q <= '0;
      end else if (mem_rd_data_valid && mem_rd_data_ready) begin
        rd_beat_q <= rd_beat_q + 3'd1;
        if (mem_rd_data_last) rd_busy_q <= 1'b0;
      end
      if (mem_wr_req_valid && mem_wr_req_ready) begin
        wr_busy_q <= 1'b1;
        wr_id_q <= mem_wr_req_txn_id;
        wr_data_done_q <= 1'b0;
      end
      if (mem_wr_data_valid && mem_wr_data_ready && mem_wr_data_last) begin
        wr_data_done_q <= 1'b1;
        wr_rsp_q <= 1'b1;
      end
      if (mem_wr_rsp_valid && mem_wr_rsp_ready) begin
        wr_rsp_q <= 1'b0;
        wr_busy_q <= 1'b0;
      end
    end
  end

  // --------------------------------------------------------------- DUT
  logic [1:0] l1_controller_protocol_error, l1_array_protocol_error;
  logic directory_protocol_error, l2_protocol_error;
  logic memory_adapter_protocol_error, memory_adapter_error;
  logic fatal_error, mmio_protocol_error;

  /* verilator lint_off PINCONNECTEMPTY */
  CoherentCacheSubsystem #(
    .TXN_ID_WIDTH(TXN_W), .NUM_MSHRS(4),
    .L1_SETS(L1_SETS), .L2_SETS(L2_SETS)
  ) dut (
    .clock(clock), .reset(reset), .external_fatal_error(1'b0),
    .cpu_req_valid(cpu_req_valid), .cpu_req_ready(cpu_req_ready),
    .cpu_req_addr(cpu_req_addr), .cpu_req_write(cpu_req_write),
    .cpu_req_wmask(cpu_req_wmask), .cpu_req_wdata(cpu_req_wdata),
    .cpu_resp_valid(cpu_resp_valid), .cpu_resp_ready(cpu_resp_ready),
    .cpu_resp_addr(), .cpu_resp_write(), .cpu_resp_rdata(),
    .cpu_resp_txn_id(),
    .mmio_req_valid(), .mmio_req_ready(1'b0), .mmio_req_addr(),
    .mmio_req_size(), .mmio_req_write(), .mmio_req_wmask(),
    .mmio_req_wdata(), .mmio_resp_valid(1'b0), .mmio_resp_ready(),
    .mmio_resp_rdata(64'b0),
    .mem_rd_req_valid(mem_rd_req_valid), .mem_rd_req_ready(mem_rd_req_ready),
    .mem_rd_req_addr(mem_rd_req_addr), .mem_rd_req_txn_id(mem_rd_req_txn_id),
    .mem_rd_data_valid(mem_rd_data_valid),
    .mem_rd_data_ready(mem_rd_data_ready),
    .mem_rd_data_txn_id(mem_rd_data_txn_id),
    .mem_rd_data_beat_idx(mem_rd_data_beat_idx),
    .mem_rd_data(64'b0), .mem_rd_data_last(mem_rd_data_last),
    .mem_rd_data_error(1'b0),
    .mem_wr_req_valid(mem_wr_req_valid), .mem_wr_req_ready(mem_wr_req_ready),
    .mem_wr_req_addr(), .mem_wr_req_txn_id(mem_wr_req_txn_id),
    .mem_wr_data_valid(mem_wr_data_valid),
    .mem_wr_data_ready(mem_wr_data_ready),
    .mem_wr_data_txn_id(), .mem_wr_data_beat_idx(), .mem_wr_data(),
    .mem_wr_data_last(mem_wr_data_last),
    .mem_wr_rsp_valid(mem_wr_rsp_valid), .mem_wr_rsp_ready(mem_wr_rsp_ready),
    .mem_wr_rsp_txn_id(mem_wr_rsp_txn_id), .mem_wr_rsp_error(1'b0),
    .l1_controller_protocol_error(l1_controller_protocol_error),
    .l1_array_protocol_error(l1_array_protocol_error),
    .directory_protocol_error(directory_protocol_error),
    .l2_protocol_error(l2_protocol_error),
    .memory_adapter_protocol_error(memory_adapter_protocol_error),
    .memory_adapter_error(memory_adapter_error),
    .fatal_error(fatal_error), .mmio_protocol_error(mmio_protocol_error)
  );
  /* verilator lint_on PINCONNECTEMPTY */

  // ------------------------------------------------------- invariants
  logic swmr_bad, inclusion_bad, tracked_bad, owner_bad;
  always_comb begin
    swmr_bad = 1'b0;
    inclusion_bad = 1'b0;
    tracked_bad = 1'b0;
    owner_bad = 1'b0;
    for (int s = 0; s < L1_SETS; s++) begin
      for (int a = 0; a < 4; a++) begin
        for (int b = 0; b < 4; b++) begin
          if (dut.l1_cluster.cores[0].l1_array.valid_array[s][a] &&
              dut.l1_cluster.cores[1].l1_array.valid_array[s][b] &&
              (dut.l1_cluster.cores[0].l1_array.tag_array[s][a] ==
               dut.l1_cluster.cores[1].l1_array.tag_array[s][b]) &&
              ((dut.l1_cluster.cores[0].l1_array.state_array[s][a] inside {MESI_E, MESI_M}) ||
               (dut.l1_cluster.cores[1].l1_array.state_array[s][b] inside {MESI_E, MESI_M})))
            swmr_bad = 1'b1;
        end
      end
    end
  end

  for (genvar c = 0; c < 2; c++) begin : g_track
    logic inc_bad, trk_bad, own_bad;
    always_comb begin
      inc_bad = 1'b0;
      trk_bad = 1'b0;
      own_bad = 1'b0;
      for (int s = 0; s < L1_SETS; s++) begin
        for (int w = 0; w < 4; w++) begin
          if (dut.l1_cluster.cores[c].l1_array.valid_array[s][w]) begin
            automatic logic [31:0] line =
              {dut.l1_cluster.cores[c].l1_array.tag_array[s][w], 1'(s), 6'b0};
            automatic int l2s = int'(line[6]);
            automatic logic found = 1'b0;
            automatic logic owned = 1'b0;
            automatic logic tracked = 1'b0;
            // Exempt the line being evicted and the line the core's snoop
            // FSM is serving (see dv/sva/coherence_invariants_sva.sv).
            automatic logic evicting =
              ((dut.l1_cluster.cores[c].replace_state_q != '0) &&
               (dut.l1_cluster.cores[c].replace_line_addr_q[31:6] == line[31:6])) ||
              ((dut.l1_cluster.cores[c].controller_snoop_state != 3'd0) &&
               (dut.l1_cluster.cores[c].l1_controller.snoop_addr_q[31:6] == line[31:6]));
            for (int v = 0; v < 8; v++) begin
              if (dut.l2_array.valid_array[l2s][v] &&
                  (dut.l2_array.tag_array[l2s][v] == line[31:7])) begin
                found = 1'b1;
                owned = (dut.l2_array.dir_state_array[l2s][v] == DIR_U) &&
                        (dut.l2_array.owner_array[l2s][v] == 1'(c));
                tracked = owned || dut.l2_array.sharer_array[l2s][v][c];
              end
            end
            if (!found) inc_bad = 1'b1;
            else if (!evicting && !tracked) trk_bad = 1'b1;
            else if (!evicting && !owned &&
                     (dut.l1_cluster.cores[c].l1_array.state_array[s][w]
                        inside {MESI_E, MESI_M}))
              own_bad = 1'b1;
          end
        end
      end
    end
  end

  logic any_error;
  assign any_error = (|l1_controller_protocol_error) ||
                     (|l1_array_protocol_error) || directory_protocol_error ||
                     l2_protocol_error || memory_adapter_protocol_error ||
                     memory_adapter_error || fatal_error || mmio_protocol_error;

  always_ff @(posedge clock) begin
    if (!reset) begin
      assert (!swmr_bad);
      assert (!g_track[0].inc_bad && !g_track[1].inc_bad);
      assert (!g_track[0].trk_bad && !g_track[1].trk_bad);
      assert (!g_track[0].own_bad && !g_track[1].own_bad);
      assert (!any_error);
    end
  end

  // Reachability witnesses (run with the _cover task).
  always_ff @(posedge clock) begin
    if (!reset) begin
      // Same line shared by both cores.
      cover (dut.l1_cluster.cores[0].l1_array.state_array[0][0] == MESI_S &&
             dut.l1_cluster.cores[1].l1_array.valid_array[0][0] &&
             dut.l1_cluster.cores[1].l1_array.state_array[0][0] == MESI_S);
      // A dirty line moved from one core to the other.
      cover (dut.monitor_owner_data_valid);
      // Hit-under-miss bypass accepted.
      cover (dut.l1_cluster.cores[0].hit_under_miss_accept);
      // Both cores have a request in flight in the Directory.
      cover (dut.monitor_directory_active_contexts == 4'b0011);
    end
  end
endmodule
