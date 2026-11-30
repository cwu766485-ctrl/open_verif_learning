// Protocol assertions for Directory-driven coherence channels, the L1 array
// write ports, the AXI4 master adapter and the APB3 performance CSR.
// Bound by dv/sva/coherence_sva_binds.sv.

// ---------------------------------------------------------------------------
// Directory -> L1 channels (per core) and the arbitrated L1 -> Directory
// request channel.
module DirectoryChannelSva #(
  parameter int TXN_ID_WIDTH = 3
) (
  input logic clock,
  input logic reset,
  input logic dir_req_valid,
  input logic dir_req_ready,
  input logic dir_req_src_id,
  input logic [2:0] dir_req_opcode,
  input logic [31:0] dir_req_addr,
  input logic [TXN_ID_WIDTH-1:0] dir_req_txn_id,
  input logic grant_valid [0:1],
  input logic grant_ready [0:1],
  input coherence_protocol_pkg::grant_opcode_t grant_opcode [0:1],
  input logic [TXN_ID_WIDTH-1:0] grant_txn_id [0:1],
  input logic grant_data_valid [0:1],
  input logic grant_data_ready [0:1],
  input logic [2:0] grant_data_beat_idx [0:1],
  input logic grant_data_last [0:1],
  input logic snoop_valid [0:1],
  input logic snoop_ready [0:1],
  input logic [31:0] snoop_addr [0:1],
  input coherence_protocol_pkg::snoop_opcode_t snoop_opcode [0:1],
  input logic [TXN_ID_WIDTH-1:0] snoop_txn_id [0:1],
  input logic [3:0] active_contexts
);
  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  a_dir_req_hold: assert property (
    dir_req_valid && !dir_req_ready |=>
      dir_req_valid && $stable(dir_req_src_id) && $stable(dir_req_opcode) &&
      $stable(dir_req_addr) && $stable(dir_req_txn_id))
    else $error("SVA Directory request changed before acceptance");
  a_dir_req_opcode_legal: assert property (dir_req_valid |-> dir_req_opcode <= 3'd5)
    else $error("SVA illegal Directory request opcode %0d", dir_req_opcode);
  a_dir_req_line_aligned: assert property (dir_req_valid |-> dir_req_addr[5:0] == 6'd0)
    else $error("SVA Directory request address %h not line aligned", dir_req_addr);

  for (genvar c = 0; c < 2; c++) begin : g_core
    // Local copies: some simulators cannot apply $stable/$past to an element
    // of an unpacked array port.
    logic gv, gr, gdv, gdr, gdl, sv, sr, sop;
    logic [2:0] gop, gdb;
    logic [TXN_ID_WIDTH-1:0] gtxn, stxn;
    logic [31:0] saddr;
    assign gv = grant_valid[c];          assign gr = grant_ready[c];
    assign gop = grant_opcode[c];        assign gtxn = grant_txn_id[c];
    assign gdv = grant_data_valid[c];    assign gdr = grant_data_ready[c];
    assign gdb = grant_data_beat_idx[c]; assign gdl = grant_data_last[c];
    assign sv = snoop_valid[c];          assign sr = snoop_ready[c];
    assign saddr = snoop_addr[c];        assign sop = snoop_opcode[c];
    assign stxn = snoop_txn_id[c];

    a_grant_hold: assert property (
      gv && !gr |=> gv && $stable(gop) && $stable(gtxn))
      else $error("SVA grant to core%0d changed before acceptance", c);
    a_grant_opcode_legal: assert property (gv |-> gop <= 3'd4)
      else $error("SVA illegal grant opcode to core%0d", c);
    // Critical word first: a grant stream may start at any beat and wraps;
    // LAST marks the eighth beat and the eight beats cover the whole line.
    logic [2:0] gcount_q;
    logic [7:0] gseen_q;
    always_ff @(posedge clock) begin
      if (reset) begin
        gcount_q <= '0;
        gseen_q <= '0;
      end else if (gdv && gdr) begin
        gcount_q <= gdl ? 3'd0 : gcount_q + 3'd1;
        gseen_q <= gdl ? 8'd0 : (gseen_q | (8'd1 << gdb));
      end
    end
    a_grant_data_last: assert property (gdv |-> (gdl == (gcount_q == 3'd7)))
      else $error("SVA grant data LAST is not the eighth beat to core%0d", c);
    a_grant_data_no_repeat: assert property (gdv |-> !gseen_q[gdb])
      else $error("SVA grant data beat %0d repeated within a line to core%0d", gdb, c);
    // Explicit next-beat register (no $past): after a non-final beat, the
    // next beat of the same stream must be the previous index + 1 (mod 8).
    logic gexp_valid_q;
    logic [2:0] gexp_beat_q;
    always_ff @(posedge clock) begin
      if (reset) begin
        gexp_valid_q <= 1'b0;
        gexp_beat_q <= '0;
      end else if (gdv && gdr) begin
        gexp_valid_q <= !gdl;
        gexp_beat_q <= gdb + 3'd1;
      end
    end
    a_grant_data_order: assert property (
      gdv && gexp_valid_q |-> gdb == gexp_beat_q)
      else $error("SVA grant data beats to core%0d out of order: beat %0d, expected %0d",
                  c, gdb, gexp_beat_q);
    // Directory snoops are a *retractable* offer: dir_snoop_issue_enable may
    // withdraw an unaccepted snoop while a same-line PutM owns the line
    // engine (deadlock avoidance, see CoherentCacheSubsystem
    // route_snoop_payload); the MSHR re-offers it later. The L1 only samples
    // valid combinationally, so withdrawal is safe. What must never happen is
    // the payload changing while valid stays asserted.
    a_snoop_payload_stable: assert property (
      sv && !sr ##1 sv |-> $stable(saddr) && $stable(sop) && $stable(stxn))
      else $error("SVA snoop to core%0d payload changed while offered", c);
    c_snoop_withdrawn: cover property (sv && !sr ##1 !sv);
    a_snoop_line_aligned: assert property (sv |-> saddr[5:0] == 6'd0)
      else $error("SVA snoop to core%0d not line aligned", c);
  end

  c_all_contexts_busy: cover property (active_contexts == 4'b1111);
  c_two_snoops_same_cycle: cover property (snoop_valid[0] && snoop_valid[1]);
endmodule

// ---------------------------------------------------------------------------
// L1 array: store and refill writes only target lines this core may write.
module MesiL1ArraySva #(
  parameter int SETS = 128,
  parameter int WAYS = 4,
  parameter int TAG_WIDTH = 19
) (
  input logic clock,
  input logic reset,
  input logic cpu_store_valid,
  input logic cpu_store_ready,
  input logic store_line_ok,
  input logic refill_valid,
  input logic refill_ready,
  input logic [2:0] refill_beat_idx,
  input logic refill_last,
  input logic cpu_meta_write_valid,
  input logic cpu_meta_write_ready,
  input logic snoop_meta_write_valid,
  input logic snoop_meta_write_ready
);
  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  a_store_into_owned_line: assert property (
    cpu_store_valid && cpu_store_ready |-> store_line_ok)
    else $error("SVA store written into a line not held in E/M");
  logic [2:0] refill_count_q;
  always_ff @(posedge clock) begin
    if (reset) refill_count_q <= '0;
    else if (refill_valid && refill_ready)
      refill_count_q <= refill_last ? 3'd0 : refill_count_q + 3'd1;
  end
  a_refill_last: assert property (
    refill_valid && refill_ready |-> (refill_last == (refill_count_q == 3'd7)))
    else $error("SVA L1 refill LAST is not the eighth beat");
  // The single metadata write port gives Snoop priority; both may be
  // offered but only one may fire.
  a_one_meta_write: assert property (
    !(cpu_meta_write_valid && cpu_meta_write_ready &&
      snoop_meta_write_valid && snoop_meta_write_ready))
    else $error("SVA two metadata writes in one cycle");
endmodule

// ---------------------------------------------------------------------------
// AXI4 master compliance for LineMemoryAxi4Adapter (64-bit, 8-beat INCR).
module Axi4MasterSva #(
  parameter int ID_WIDTH = 3,
  parameter int MAX_OUTSTANDING = 4
) (
  input logic clock,
  input logic reset,
  input logic [ID_WIDTH-1:0] arid,
  input logic [31:0] araddr,
  input logic [7:0] arlen,
  input logic [2:0] arsize,
  input logic [1:0] arburst,
  input logic arvalid,
  input logic arready,
  input logic rvalid,
  input logic rready,
  input logic rlast,
  input logic [ID_WIDTH-1:0] awid,
  input logic [31:0] awaddr,
  input logic [7:0] awlen,
  input logic [2:0] awsize,
  input logic [1:0] awburst,
  input logic awvalid,
  input logic awready,
  input logic [63:0] wdata,
  input logic [7:0] wstrb,
  input logic wlast,
  input logic wvalid,
  input logic wready,
  input logic bvalid,
  input logic bready
);
  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  // AXI A3.2.1: once VALID is asserted it stays asserted, with stable
  // payload, until the handshake.
  a_ar_hold: assert property (
    arvalid && !arready |=> arvalid && $stable(arid) && $stable(araddr) &&
      $stable(arlen) && $stable(arsize) && $stable(arburst))
    else $error("SVA AXI AR changed before ARREADY");
  a_aw_hold: assert property (
    awvalid && !awready |=> awvalid && $stable(awid) && $stable(awaddr) &&
      $stable(awlen) && $stable(awsize) && $stable(awburst))
    else $error("SVA AXI AW changed before AWREADY");
  a_w_hold: assert property (
    wvalid && !wready |=> wvalid && $stable(wdata) && $stable(wstrb) &&
      $stable(wlast))
    else $error("SVA AXI W changed before WREADY");

  // Line bursts: 8 x 64-bit INCR, 64-byte aligned, full strobes.
  a_ar_line_burst: assert property (
    arvalid |-> arlen == 8'd7 && arsize == 3'd3 && arburst == 2'b01 &&
      araddr[5:0] == 6'd0)
    else $error("SVA AXI AR is not an aligned 8x64-bit INCR burst");
  a_aw_line_burst: assert property (
    awvalid |-> awlen == 8'd7 && awsize == 3'd3 && awburst == 2'b01 &&
      awaddr[5:0] == 6'd0)
    else $error("SVA AXI AW is not an aligned 8x64-bit INCR burst");
  a_w_full_strobe: assert property (wvalid |-> wstrb == 8'hFF)
    else $error("SVA AXI W strobe is not full");

  // WLAST exactly on the eighth beat of every burst.
  logic [2:0] w_beat_q;
  always_ff @(posedge clock) begin
    if (reset) w_beat_q <= '0;
    else if (wvalid && wready) w_beat_q <= wlast ? 3'd0 : w_beat_q + 3'd1;
  end
  a_wlast_on_beat7: assert property (wvalid |-> (wlast == (w_beat_q == 3'd7)))
    else $error("SVA AXI WLAST not on beat 8 (beat=%0d)", w_beat_q);

  // Outstanding transaction bounds.
  logic [3:0] rd_out_q, wr_out_q;
  always_ff @(posedge clock) begin
    if (reset) begin
      rd_out_q <= '0;
      wr_out_q <= '0;
    end else begin
      rd_out_q <= rd_out_q + 4'(arvalid && arready) -
                  4'(rvalid && rready && rlast);
      wr_out_q <= wr_out_q + 4'(awvalid && awready) - 4'(bvalid && bready);
    end
  end
  a_rd_outstanding_bound: assert property (rd_out_q <= 4'(MAX_OUTSTANDING))
    else $error("SVA AXI more than %0d reads outstanding", MAX_OUTSTANDING);
  a_wr_outstanding_bound: assert property (wr_out_q <= 4'(MAX_OUTSTANDING))
    else $error("SVA AXI more than %0d writes outstanding", MAX_OUTSTANDING);

  c_ar_max_outstanding: cover property (rd_out_q == 4'(MAX_OUTSTANDING));
  c_aw_backpressure: cover property (awvalid && !awready);
  c_w_backpressure: cover property (wvalid && !wready);
endmodule

// ---------------------------------------------------------------------------
// APB3 slave rules for the read-only performance CSR block.
module ApbSlaveSva (
  input logic clock,
  input logic reset,
  input logic psel,
  input logic penable,
  input logic pwrite,
  input logic [31:0] paddr,
  input logic pready,
  input logic [31:0] prdata,
  input logic pslverr
);
  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  a_pready_only_in_access: assert property (pready |-> psel && penable)
    else $error("SVA APB PREADY outside the access phase");
  a_pslverr_only_with_pready: assert property (pslverr |-> pready)
    else $error("SVA APB PSLVERR without PREADY");
  a_write_is_error: assert property (psel && penable && pwrite |-> pslverr)
    else $error("SVA APB write to read-only CSR did not report PSLVERR");
  a_unmapped_is_error: assert property (
    psel && penable && !pwrite && (paddr > 32'h18 || paddr[1:0] != 2'b00)
      |-> pslverr)
    else $error("SVA APB unmapped read did not report PSLVERR");
  a_prdata_zero_when_idle: assert property (!(psel && penable) |-> prdata == '0)
    else $error("SVA APB PRDATA driven outside the access phase");
endmodule
