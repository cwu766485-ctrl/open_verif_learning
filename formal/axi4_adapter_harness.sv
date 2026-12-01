// Formal AXI4-master compliance and data-integrity harness for
// LineMemoryAxi4Adapter (ID_WIDTH=3, MAX_OUTSTANDING=4).
//
// Environment (assumed): the cache-side producer holds requests stable until
// accepted and streams eight in-order write beats per accepted write ID; the
// AXI slave answers R only for issued ARs (any ID interleaving, RLAST on beat
// 8, OKAY) and B only after a burst's last W beat, holding VALID/payload until
// READY.
//
// Proven (asserted): AR/AW/W VALID+payload stability, aligned 8x64-bit INCR
// bursts with full strobes, WLAST exactly on beat 8, at most four reads and
// four writes outstanding, W bursts in AW order, no adapter protocol_error,
// read beats routed to the right line ID in order with LAST on beat 7, write
// responses only for accepted writes, and end-to-end write data integrity for
// a symbolic (ID, beat) pair.
module Axi4AdapterFormal (
  input logic clock,
  input logic reset_after_init,
  // cache side
  input logic line_rd_req_valid,
  input logic [31:0] line_rd_req_addr,
  input logic [2:0] line_rd_req_id,
  input logic line_rd_data_ready,
  input logic line_wr_req_valid,
  input logic [31:0] line_wr_req_addr,
  input logic [2:0] line_wr_req_id,
  input logic line_wr_data_valid,
  input logic [2:0] line_wr_data_id,
  input logic [63:0] line_wr_data,
  input logic line_wr_rsp_ready,
  // AXI slave side
  input logic axi_arready,
  input logic [2:0] axi_rid,
  input logic [63:0] axi_rdata,
  input logic axi_rlast,
  input logic axi_rvalid,
  input logic axi_awready,
  input logic axi_wready,
  input logic [2:0] axi_bid,
  input logic axi_bvalid,
  // Symbolic (ID, beat) to track end-to-end; latched during reset, so it is
  // an arbitrary but fixed choice for the whole trace.
  input logic [2:0] watch_id_in,
  input logic [2:0] watch_beat_in
);
  localparam int N = 4;
  logic reset;
  logic [1:0] init_reset_count = 2'b00;
  always_comb reset = (init_reset_count < 2) || reset_after_init;
  always_ff @(posedge clock)
    if (init_reset_count < 2) init_reset_count <= init_reset_count + 1'b1;

  logic [2:0] watch_id, watch_beat;
  always_ff @(posedge clock)
    if (reset) begin
      watch_id <= watch_id_in;
      watch_beat <= watch_beat_in;
    end

  // Environment bookkeeping (per AXI/line ID; IDs are unique while active).
  logic [2:0] wr_line_beat_q [0:7];   // next line-side write beat per ID
  logic wr_line_active_q [0:7];       // write accepted, data not complete
  logic rd_issued_q [0:7];            // AR handshaken, R not finished
  logic [2:0] rd_beat_q [0:7];        // next R beat per ID
  logic [2:0] aw_fifo_q [0:N-1];      // AW IDs in handshake order
  logic [2:0] aw_head_q, aw_tail_q, aw_count_q;
  logic [2:0] w_beat_q;
  logic b_owed_q [0:7];               // last W sent, B not yet received
  logic wr_req_accepted_q [0:7];      // line write accepted, rsp not yet given
  logic [63:0] watched_data_q;
  logic watched_valid_q;

  logic line_rd_req_ready, line_rd_data_valid, line_rd_data_last;
  logic line_rd_data_error;
  logic [2:0] line_rd_data_id, line_rd_data_beat;
  logic [63:0] line_rd_data;
  logic line_wr_req_ready, line_wr_data_ready;
  logic line_wr_rsp_valid, line_wr_rsp_error;
  logic [2:0] line_wr_rsp_id;
  logic protocol_error;
  logic [2:0] axi_arid, axi_awid;
  logic [31:0] axi_araddr, axi_awaddr;
  logic [7:0] axi_arlen, axi_awlen, axi_wstrb;
  logic [2:0] axi_arsize, axi_awsize, axi_arprot, axi_awprot;
  logic [1:0] axi_arburst, axi_awburst;
  logic axi_arlock, axi_awlock;
  logic [3:0] axi_arcache, axi_awcache;
  logic axi_arvalid, axi_rready, axi_awvalid, axi_wvalid, axi_wlast, axi_bready;
  logic [63:0] axi_wdata;
  logic [2:0] line_wr_data_beat;
  logic line_wr_data_last;

  assign line_wr_data_beat = wr_line_beat_q[line_wr_data_id];
  assign line_wr_data_last = (line_wr_data_beat == 3'd7);

  LineMemoryAxi4Adapter #(.ID_WIDTH(3), .MAX_OUTSTANDING(N)) dut (
    .clock(clock), .reset(reset),
    .line_rd_req_valid(line_rd_req_valid), .line_rd_req_ready(line_rd_req_ready),
    .line_rd_req_addr(line_rd_req_addr), .line_rd_req_id(line_rd_req_id),
    .line_rd_data_valid(line_rd_data_valid), .line_rd_data_ready(line_rd_data_ready),
    .line_rd_data_id(line_rd_data_id), .line_rd_data_beat(line_rd_data_beat),
    .line_rd_data(line_rd_data), .line_rd_data_last(line_rd_data_last),
    .line_rd_data_error(line_rd_data_error),
    .line_wr_req_valid(line_wr_req_valid), .line_wr_req_ready(line_wr_req_ready),
    .line_wr_req_addr(line_wr_req_addr), .line_wr_req_id(line_wr_req_id),
    .line_wr_data_valid(line_wr_data_valid), .line_wr_data_ready(line_wr_data_ready),
    .line_wr_data_id(line_wr_data_id), .line_wr_data_beat(line_wr_data_beat),
    .line_wr_data(line_wr_data), .line_wr_data_last(line_wr_data_last),
    .line_wr_rsp_valid(line_wr_rsp_valid), .line_wr_rsp_ready(line_wr_rsp_ready),
    .line_wr_rsp_id(line_wr_rsp_id), .line_wr_rsp_error(line_wr_rsp_error),
    .protocol_error(protocol_error),
    .axi_arid(axi_arid), .axi_araddr(axi_araddr), .axi_arlen(axi_arlen),
    .axi_arsize(axi_arsize), .axi_arburst(axi_arburst), .axi_arlock(axi_arlock),
    .axi_arcache(axi_arcache), .axi_arprot(axi_arprot),
    .axi_arvalid(axi_arvalid), .axi_arready(axi_arready),
    .axi_rid(axi_rid), .axi_rdata(axi_rdata), .axi_rresp(2'b00),
    .axi_rlast(axi_rlast), .axi_rvalid(axi_rvalid), .axi_rready(axi_rready),
    .axi_awid(axi_awid), .axi_awaddr(axi_awaddr), .axi_awlen(axi_awlen),
    .axi_awsize(axi_awsize), .axi_awburst(axi_awburst), .axi_awlock(axi_awlock),
    .axi_awcache(axi_awcache), .axi_awprot(axi_awprot),
    .axi_awvalid(axi_awvalid), .axi_awready(axi_awready),
    .axi_wdata(axi_wdata), .axi_wstrb(axi_wstrb), .axi_wlast(axi_wlast),
    .axi_wvalid(axi_wvalid), .axi_wready(axi_wready),
    .axi_bid(axi_bid), .axi_bresp(2'b00), .axi_bvalid(axi_bvalid),
    .axi_bready(axi_bready)
  );

  // Previous-cycle copies for stability checks.
  logic past_valid = 1'b0;
  logic p_arvalid, p_arready, p_awvalid, p_awready, p_wvalid, p_wready;
  logic p_rvalid, p_rready, p_bvalid, p_bready;
  logic p_rd_req_valid, p_rd_req_ready, p_wr_req_valid, p_wr_req_ready;
  logic [2:0] p_arid, p_awid, p_rid, p_bid, p_rd_req_id, p_wr_req_id;
  logic [31:0] p_araddr, p_awaddr, p_rd_req_addr, p_wr_req_addr;
  logic [63:0] p_wdata, p_rdata;
  logic p_wlast, p_rlast;
  logic [3:0] rd_out_q, wr_out_q;

  always_ff @(posedge clock) begin
    past_valid <= !reset;
    p_arvalid <= axi_arvalid;  p_arready <= axi_arready;
    p_awvalid <= axi_awvalid;  p_awready <= axi_awready;
    p_wvalid <= axi_wvalid;    p_wready <= axi_wready;
    p_rvalid <= axi_rvalid;    p_rready <= axi_rready;
    p_bvalid <= axi_bvalid;    p_bready <= axi_bready;
    p_arid <= axi_arid;  p_awid <= axi_awid;  p_rid <= axi_rid;  p_bid <= axi_bid;
    p_araddr <= axi_araddr;  p_awaddr <= axi_awaddr;
    p_wdata <= axi_wdata;  p_wlast <= axi_wlast;
    p_rdata <= axi_rdata;  p_rlast <= axi_rlast;
    p_rd_req_valid <= line_rd_req_valid;  p_rd_req_ready <= line_rd_req_ready;
    p_wr_req_valid <= line_wr_req_valid;  p_wr_req_ready <= line_wr_req_ready;
    p_rd_req_id <= line_rd_req_id;  p_rd_req_addr <= line_rd_req_addr;
    p_wr_req_id <= line_wr_req_id;  p_wr_req_addr <= line_wr_req_addr;
  end

  // ------------------------------------------------------ environment
  always_comb begin
    if (!reset && past_valid) begin
      // Cache side holds requests until accepted.
      if (p_rd_req_valid && !p_rd_req_ready)
        assume (line_rd_req_valid && line_rd_req_id == p_rd_req_id &&
                line_rd_req_addr == p_rd_req_addr);
      if (p_wr_req_valid && !p_wr_req_ready)
        assume (line_wr_req_valid && line_wr_req_id == p_wr_req_id &&
                line_wr_req_addr == p_wr_req_addr);
      // AXI slave holds R/B until accepted.
      if (p_rvalid && !p_rready)
        assume (axi_rvalid && axi_rid == p_rid && axi_rdata == p_rdata &&
                axi_rlast == p_rlast);
      if (p_bvalid && !p_bready)
        assume (axi_bvalid && axi_bid == p_bid);
    end
    // Write data only for an accepted, unfinished write; beat order implied.
    if (line_wr_data_valid)
      assume (wr_line_active_q[line_wr_data_id]);
    // A new write request never reuses an ID whose data is still streaming.
    if (line_wr_req_valid)
      assume (!wr_line_active_q[line_wr_req_id] &&
              !wr_req_accepted_q[line_wr_req_id]);
    // R only for issued reads, RLAST exactly on beat 8.
    if (axi_rvalid)
      assume (rd_issued_q[axi_rid] &&
              (axi_rlast == (rd_beat_q[axi_rid] == 3'd7)));
    // B only after the burst's last W beat.
    if (axi_bvalid)
      assume (b_owed_q[axi_bid]);
  end

  // --------------------------------------------- environment state
  always_ff @(posedge clock) begin
    if (reset) begin
      for (int i = 0; i < 8; i++) begin
        wr_line_beat_q[i] <= '0;
        wr_line_active_q[i] <= 1'b0;
        rd_issued_q[i] <= 1'b0;
        rd_beat_q[i] <= '0;
        b_owed_q[i] <= 1'b0;
        wr_req_accepted_q[i] <= 1'b0;
      end
      for (int i = 0; i < N; i++) aw_fifo_q[i] <= '0;
      aw_head_q <= '0; aw_tail_q <= '0; aw_count_q <= '0;
      w_beat_q <= '0;
      rd_out_q <= '0; wr_out_q <= '0;
      watched_valid_q <= 1'b0;
      watched_data_q <= '0;
    end else begin
      if (line_wr_req_valid && line_wr_req_ready) begin
        wr_line_active_q[line_wr_req_id] <= 1'b1;
        wr_line_beat_q[line_wr_req_id] <= '0;
        wr_req_accepted_q[line_wr_req_id] <= 1'b1;
        if (line_wr_req_id == watch_id) watched_valid_q <= 1'b0;
      end
      if (line_wr_data_valid && line_wr_data_ready) begin
        wr_line_beat_q[line_wr_data_id] <= line_wr_data_beat + 3'd1;
        if (line_wr_data_last) wr_line_active_q[line_wr_data_id] <= 1'b0;
        if (line_wr_data_id == watch_id && line_wr_data_beat == watch_beat) begin
          watched_valid_q <= 1'b1;
          watched_data_q <= line_wr_data;
        end
      end
      if (line_wr_rsp_valid && line_wr_rsp_ready)
        wr_req_accepted_q[line_wr_rsp_id] <= 1'b0;
      if (axi_arvalid && axi_arready) begin
        rd_issued_q[axi_arid] <= 1'b1;
        rd_beat_q[axi_arid] <= '0;
      end
      if (axi_rvalid && axi_rready) begin
        rd_beat_q[axi_rid] <= rd_beat_q[axi_rid] + 3'd1;
        if (axi_rlast) rd_issued_q[axi_rid] <= 1'b0;
      end
      if (axi_awvalid && axi_awready) begin
        aw_fifo_q[aw_tail_q[1:0]] <= axi_awid;
        aw_tail_q <= aw_tail_q + 3'd1;
      end
      if (axi_wvalid && axi_wready) begin
        w_beat_q <= axi_wlast ? 3'd0 : w_beat_q + 3'd1;
        if (axi_wlast) begin
          b_owed_q[aw_fifo_q[aw_head_q[1:0]]] <= 1'b1;
          aw_head_q <= aw_head_q + 3'd1;
        end
      end
      if (axi_bvalid && axi_bready) b_owed_q[axi_bid] <= 1'b0;
      case ({axi_awvalid && axi_awready, axi_wvalid && axi_wready && axi_wlast})
        2'b10: aw_count_q <= aw_count_q + 3'd1;
        2'b01: aw_count_q <= aw_count_q - 3'd1;
        default: ;
      endcase
      rd_out_q <= rd_out_q + 4'(axi_arvalid && axi_arready) -
                  4'(axi_rvalid && axi_rready && axi_rlast);
      wr_out_q <= wr_out_q + 4'(axi_awvalid && axi_awready) -
                  4'(axi_bvalid && axi_bready);
    end
  end

  // ------------------------------------------------------- properties
  always_ff @(posedge clock) begin
    if (!reset && past_valid) begin
      // VALID/payload stability (AXI A3.2.1).
      if (p_arvalid && !p_arready)
        assert (axi_arvalid && axi_arid == p_arid && axi_araddr == p_araddr);
      if (p_awvalid && !p_awready)
        assert (axi_awvalid && axi_awid == p_awid && axi_awaddr == p_awaddr);
      if (p_wvalid && !p_wready)
        assert (axi_wvalid && axi_wdata == p_wdata && axi_wlast == p_wlast);
    end
    if (!reset) begin
      // Burst shape.
      if (axi_arvalid)
        assert (axi_arlen == 8'd7 && axi_arsize == 3'd3 &&
                axi_arburst == 2'b01 && axi_araddr[5:0] == 6'd0);
      if (axi_awvalid)
        assert (axi_awlen == 8'd7 && axi_awsize == 3'd3 &&
                axi_awburst == 2'b01 && axi_awaddr[5:0] == 6'd0);
      if (axi_wvalid) begin
        assert (axi_wstrb == 8'hFF);
        assert (axi_wlast == (w_beat_q == 3'd7));
        // W only for a burst whose AW has been accepted (in AW order).
        assert (aw_count_q != 0);
        // End-to-end write data integrity for the watched (ID, beat).
        if (aw_fifo_q[aw_head_q[1:0]] == watch_id && w_beat_q == watch_beat &&
            watched_valid_q)
          assert (axi_wdata == watched_data_q);
      end
      // Outstanding bounds.
      assert (rd_out_q <= 4'(N));
      assert (wr_out_q <= 4'(N));
      // Legal environment never triggers the adapter's error flag.
      assert (!protocol_error);
      // Read routing and beat order.
      if (line_rd_data_valid) begin
        assert (line_rd_data_id == axi_rid);
        assert (line_rd_data_beat == rd_beat_q[axi_rid]);
        assert (line_rd_data_last == (line_rd_data_beat == 3'd7));
        assert (!line_rd_data_error);
        assert (line_rd_data == axi_rdata);
      end
      // Write responses only for accepted writes.
      if (line_wr_rsp_valid) begin
        assert (wr_req_accepted_q[line_wr_rsp_id]);
        assert (!line_wr_rsp_error);
      end
    end
  end

  always_ff @(posedge clock) begin
    if (!reset) begin
      cover (rd_out_q == 4'(N));
      cover (wr_out_q == 4'd2 && axi_bvalid);
      cover (axi_rvalid && axi_rready && rd_out_q >= 4'd2 && !axi_rlast);
    end
  end
endmodule
