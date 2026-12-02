module l2_write_ready_proof (
  input logic started_new_write, existing_line, free_way
);
  always_comb if (started_new_write) assert (existing_line || free_way);
endmodule

bind SharedL2DirectoryArray l2_write_ready_proof check_write_ready (
  .started_new_write(line_wr_valid && line_wr_ready && !line_wr_pending_q),
  .existing_line(line_wr_hit), .free_way(line_wr_free_found)
);
