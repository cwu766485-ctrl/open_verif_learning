module axi_write_buffer_limit_proof (
  input logic accepting_data, matching_id,
  input logic [3:0] buffered_beats
);
  always_comb if (accepting_data && matching_id)
    assert (buffered_beats < 4'd8);
endmodule

bind LineMemoryAxi4Adapter axi_write_buffer_limit_proof check_write_buffer (
  .accepting_data(wr_data_fire), .matching_id(wr_data_match_found),
  .buffered_beats(wr_data_count_q[wr_data_match_slot])
);
