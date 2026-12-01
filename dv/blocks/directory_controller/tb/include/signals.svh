  import coherence_protocol_pkg::*;

  logic clock = 0;
  logic reset = 1;
  always #5 clock = ~clock;

  logic req_valid, req_ready, req_src_id;
  request_opcode_t req_opcode;
  logic [31:0] req_line_addr;
  logic [TXN_ID_WIDTH-1:0] req_txn_id;
  directory_state_t lookup_dir_state;
  logic [1:0] lookup_sharers;
  logic lookup_owner_id;
  logic dir_write_valid, dir_write_ready;
  logic [31:0] dir_write_line_addr;
  directory_state_t dir_write_state;
  logic [1:0] dir_write_sharers;
  logic dir_write_owner_id;
  logic snoop_req_valid, snoop_req_ready, snoop_target_id;
  snoop_opcode_t snoop_req_opcode;
  logic [31:0] snoop_req_line_addr;
  logic [TXN_ID_WIDTH-1:0] snoop_req_txn_id;
  logic snoop_rsp_valid, snoop_rsp_ready, snoop_rsp_src_id;
  snoop_response_t snoop_rsp_opcode;
  logic [TXN_ID_WIDTH-1:0] snoop_rsp_txn_id;
  logic line_xfer_start_valid, line_xfer_start_ready;
  line_xfer_kind_t line_xfer_kind;
  logic [31:0] line_xfer_addr;
  logic line_xfer_src_id;
  logic [TXN_ID_WIDTH-1:0] line_xfer_txn_id;
  logic line_xfer_done_valid, line_xfer_done_ready;
  logic [TXN_ID_WIDTH-1:0] line_xfer_done_txn_id;
  logic grant_valid, grant_ready, grant_dst_id, grant_has_data;
  grant_opcode_t grant_opcode;
  logic [31:0] grant_line_addr;
  logic [TXN_ID_WIDTH-1:0] grant_txn_id;
  logic grant_commit_valid, grant_commit_ready;
  logic [TXN_ID_WIDTH-1:0] grant_commit_txn_id;
  logic snoop_data_to_l2, protocol_error;
  logic [3:0] protocol_error_code;

  // Owner-to-requester early continue is exercised at subsystem level.
  logic owner_data_first_beat = 1'b0;
  DirectoryController dut (.*);
