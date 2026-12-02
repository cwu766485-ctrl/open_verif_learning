module system_line_alignment #(parameter int N=1) (
  input logic clock, reset,
  input logic [31:0] array_addr [0:2], checked_addr [0:N-1]
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  for (genvar i=0; i<3; i++)
    always_comb assume (array_addr[i][5:0] == 6'b0);

  for (genvar i=0; i<N; i++)
    always_comb if (reset_seen) assert (checked_addr[i][5:0] == 6'b0);
endmodule

bind CoherentCacheSubsystem system_line_alignment #(.N(38)) check_line_alignment (
  .clock(clock), .reset(reset),
  .array_addr('{l1_victim_addr[0], l1_victim_addr[1], l2_alloc_victim_addr}),
  .checked_addr('{
    owner_stream_line_q,
    gnt_rd_addr[0],
    gnt_rd_addr[1],
    gnt_addr_q[0],
    gnt_addr_q[1],
    mem_mshr_addr_q[0],
    mem_mshr_addr_q[1],
    mem_mshr_addr_q[2],
    mem_mshr_addr_q[3],
    metadata_commit_line_addr[0],
    monitor_snoop_accept_addr[0],
    snoop_addr_core[0],
    put_xfer_addr_core[0],
    l1_victim_addr[0],
    metadata_commit_line_addr[1],
    monitor_snoop_accept_addr[1],
    snoop_addr_core[1],
    put_xfer_addr_core[1],
    l1_victim_addr[1],
    monitor_victim_snoop_accept_addr,
    monitor_dir_commit_addr,
    monitor_dir_lookup_conflict_incoming_addr,
    monitor_dir_lookup_conflict_active_addr,
    monitor_dir_transfer_grant_conflict_lookup_addr,
    monitor_dir_transfer_grant_conflict_grant_addr,
    monitor_dir_req_accept_addr,
    monitor_l2_lookup_addr,
    monitor_dir_grant_accept_addr,
    monitor_l2_line_wr_addr,
    monitor_engine_addr,
    monitor_victim_addr,
    monitor_dir_req_live_addr,
    mem_rd_req_addr,
    mem_wr_req_addr,
    l2_line_wr_addr,
    l2_dir_write_addr,
    cluster_dir_req_addr,
    dir_write_addr
  })
);

module aligned_address_register (
  input logic clock, reset,
  input logic [31:0] address
);
  logic reset_seen = 1'b0;

  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb if (reset_seen) assert (address[5:0] == 6'b0);
endmodule

bind DirectoryController aligned_address_register check_saved_line (
  .clock(clock), .reset(reset), .address(line_addr_q)
);

bind MesiL1Controller aligned_address_register check_snoop_line (
  .clock(clock), .reset(reset), .address(snoop_addr_q)
);

bind DualL1MesiCluster aligned_address_register check_core0_replace_line (
  .clock(clock), .reset(reset), .address(cores[0].replace_line_addr_q)
);

bind DualL1MesiCluster aligned_address_register check_core1_replace_line (
  .clock(clock), .reset(reset), .address(cores[1].replace_line_addr_q)
);
