module axi_response_ready_obligation (
  input logic reset, line_rd_ready, line_wr_ready, r_ready, b_ready,
  input logic matching_write, write_burst_done
);
  always_comb begin
    // The integrated cache ties both cache-facing ready signals to !reset.
    assume (line_rd_ready == !reset && line_wr_ready == !reset);
    assert (r_ready == !reset);
    if (!reset && matching_write && write_burst_done) assert (b_ready);
  end
endmodule

bind LineMemoryAxi4Adapter axi_response_ready_obligation response_ready (
  .reset(reset), .line_rd_ready(line_rd_data_ready), .line_wr_ready(line_wr_rsp_ready),
  .r_ready(axi_rready), .b_ready(axi_bready),
  .matching_write(wr_rsp_match_found), .write_burst_done(wr_w_done_q[wr_rsp_match_slot])
);
