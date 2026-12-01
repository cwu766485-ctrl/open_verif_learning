// Attach the SVA checkers to the MESI subsystem without touching product RTL.
// Used by `make coherence_python_build_sva` (Verilator --assert) and intended
// for VCS / VC Formal as-is.

bind CoherentCacheSubsystem CoherenceInvariantsSva #(
  .L1_SETS(128), .L1_WAYS(4), .L1_TAG_WIDTH(19),
  .L2_SETS(512), .L2_WAYS(8), .L2_TAG_WIDTH(17)
) u_coherence_invariants_sva (
  .clock(clock), .reset(reset),
  .l1_valid_0(l1_cluster.cores[0].l1_array.valid_array),
  .l1_tag_0(l1_cluster.cores[0].l1_array.tag_array),
  .l1_state_0(l1_cluster.cores[0].l1_array.state_array),
  .l1_valid_1(l1_cluster.cores[1].l1_array.valid_array),
  .l1_tag_1(l1_cluster.cores[1].l1_array.tag_array),
  .l1_state_1(l1_cluster.cores[1].l1_array.state_array),
  .l2_valid(l2_array.valid_array),
  .l2_tag(l2_array.tag_array),
  .l2_dir_state(l2_array.dir_state_array),
  .l2_sharers(l2_array.sharer_array),
  .l2_owner(l2_array.owner_array),
  .replace_busy_0(l1_cluster.cores[0].replace_state_q != '0),
  .replace_busy_1(l1_cluster.cores[1].replace_state_q != '0),
  .replace_line_addr_0(l1_cluster.cores[0].replace_line_addr_q),
  .replace_line_addr_1(l1_cluster.cores[1].replace_line_addr_q),
  .snoop_busy_0(l1_cluster.cores[0].controller_snoop_state != 3'd0),
  .snoop_busy_1(l1_cluster.cores[1].controller_snoop_state != 3'd0),
  .snoop_line_addr_0(l1_cluster.cores[0].l1_controller.snoop_addr_q),
  .snoop_line_addr_1(l1_cluster.cores[1].l1_controller.snoop_addr_q)
);

bind CoherentCacheSubsystem DirectoryChannelSva #(
  .TXN_ID_WIDTH(TXN_ID_WIDTH)
) u_directory_channel_sva (
  .clock(clock), .reset(reset),
  .dir_req_valid(cluster_dir_req_valid), .dir_req_ready(dir_req_ready),
  .dir_req_src_id(cluster_dir_req_src_id),
  .dir_req_opcode(cluster_dir_req_opcode),
  .dir_req_addr(cluster_dir_req_addr),
  .dir_req_txn_id(cluster_dir_req_txn_id),
  .grant_valid(grant_valid_core), .grant_ready(grant_ready_core),
  .grant_opcode(grant_opcode_core), .grant_txn_id(grant_txn_id_core),
  .grant_data_valid(grant_data_valid_core),
  .grant_data_ready(cluster_grant_data_ready_core),
  .grant_data_beat_idx(grant_data_beat_idx_core),
  .grant_data_last(grant_data_last_core),
  .snoop_valid(snoop_valid_core), .snoop_ready(snoop_ready_core),
  .snoop_addr(snoop_addr_core), .snoop_opcode(snoop_opcode_core),
  .snoop_txn_id(snoop_txn_id_core),
  .active_contexts(monitor_directory_active_contexts)
);

`define L1_CORE_SVA_BIND(C) \
bind DualL1MesiCluster L1CoreSva #(.TXN_ID_WIDTH(TXN_ID_WIDTH), .CORE(C)) \
  u_l1_core``C``_sva ( \
  .clock(clock), .reset(reset), \
  .cpu_req_valid(cpu_req_valid[C]), .cpu_req_ready(cpu_req_ready[C]), \
  .cpu_req_write(cpu_req_write[C]), \
  .cpu_resp_valid(cpu_resp_valid[C]), .cpu_resp_ready(cpu_resp_ready[C]), \
  .cpu_resp_addr(cpu_resp_addr[C]), .cpu_resp_write(cpu_resp_write[C]), \
  .cpu_resp_rdata(cpu_resp_rdata[C]), .cpu_resp_txn_id(cpu_resp_txn_id[C]), \
  .snoop_rsp_valid(snoop_rsp_valid[C]), .snoop_rsp_ready(snoop_rsp_ready[C]), \
  .snoop_rsp_opcode(snoop_rsp_opcode[C]), \
  .snoop_rsp_txn_id(snoop_rsp_txn_id[C]), \
  .snoop_data_valid(snoop_data_valid[C]), \
  .snoop_data_ready(snoop_data_ready[C]), \
  .snoop_data_beat_idx(snoop_data_beat_idx[C]), \
  .snoop_data(snoop_data[C]), .snoop_data_last(snoop_data_last[C]), \
  .put_data_valid(put_data_valid[C]), .put_data_ready(put_data_ready[C]), \
  .put_data_beat_idx(put_data_beat_idx[C]), .put_data(put_data[C]), \
  .put_data_last(put_data_last[C]), \
  .grant_commit_valid(grant_commit_valid[C]), \
  .grant_commit_ready(grant_commit_ready[C]), \
  .grant_commit_txn_id(grant_commit_txn_id[C]), \
  .grant_valid(grant_valid[C]), .grant_ready(grant_ready[C]), \
  .grant_opcode(grant_opcode[C]), \
  .grant_data_valid(grant_data_valid[C]), \
  .grant_data_ready(grant_data_ready[C]), \
  .grant_data_beat_idx(grant_data_beat_idx[C]), \
  .grant_data_last(grant_data_last[C]), \
  .hit_under_miss_accept(cores[C].hit_under_miss_accept), \
  .pending_cpu_write_q(cores[C].pending_cpu_write_q), \
  .pending_cpu_addr_q(cores[C].pending_cpu_addr_q), \
  .cpu_req_addr(cpu_req_addr[C]), \
  .sec_accept(cores[C].sec_accept), .sec_busy(cores[C].sec_busy), \
  .sec_pending_addr(cores[C].sec_addr_q), \
  .controller_protocol_error(controller_protocol_error[C]), \
  .array_protocol_error(array_protocol_error[C]) \
);

`L1_CORE_SVA_BIND(0)
`L1_CORE_SVA_BIND(1)
`undef L1_CORE_SVA_BIND

bind MesiL1Array MesiL1ArraySva #(
  .SETS(SETS), .WAYS(WAYS), .TAG_WIDTH(TAG_WIDTH)
) u_l1_array_sva (
  .clock(clock), .reset(reset),
  .cpu_store_valid(cpu_store_valid), .cpu_store_ready(cpu_store_ready),
  .store_line_ok(valid_array[store_set][cpu_store_way] &&
                 (tag_array[store_set][cpu_store_way] == store_tag) &&
                 ((state_array[store_set][cpu_store_way] ==
                   coherence_protocol_pkg::MESI_E) ||
                  (state_array[store_set][cpu_store_way] ==
                   coherence_protocol_pkg::MESI_M))),
  .refill_valid(refill_valid), .refill_ready(refill_ready),
  .refill_beat_idx(refill_beat_idx), .refill_last(refill_last),
  .cpu_meta_write_valid(cpu_meta_write_valid),
  .cpu_meta_write_ready(cpu_meta_write_ready),
  .snoop_meta_write_valid(snoop_meta_write_valid),
  .snoop_meta_write_ready(snoop_meta_write_ready)
);

bind LineMemoryAxi4Adapter Axi4MasterSva #(
  .ID_WIDTH(ID_WIDTH), .MAX_OUTSTANDING(MAX_OUTSTANDING)
) u_axi4_master_sva (
  .clock(clock), .reset(reset),
  .arid(axi_arid), .araddr(axi_araddr), .arlen(axi_arlen),
  .arsize(axi_arsize), .arburst(axi_arburst),
  .arvalid(axi_arvalid), .arready(axi_arready),
  .rvalid(axi_rvalid), .rready(axi_rready), .rlast(axi_rlast),
  .awid(axi_awid), .awaddr(axi_awaddr), .awlen(axi_awlen),
  .awsize(axi_awsize), .awburst(axi_awburst),
  .awvalid(axi_awvalid), .awready(axi_awready),
  .wdata(axi_wdata), .wstrb(axi_wstrb), .wlast(axi_wlast),
  .wvalid(axi_wvalid), .wready(axi_wready),
  .bvalid(axi_bvalid), .bready(axi_bready)
);

bind CachePerformanceCsr ApbSlaveSva u_apb_slave_sva (
  .clock(clock), .reset(reset),
  .psel(apb_psel), .penable(apb_penable), .pwrite(apb_pwrite),
  .paddr(apb_paddr), .pready(apb_pready), .prdata(apb_prdata),
  .pslverr(apb_pslverr)
);


