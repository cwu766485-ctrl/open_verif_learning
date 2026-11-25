  task automatic r6_prepare_dirty_l2_victim(input logic [31:0] base_addr);
    logic [31:0] line_addr [0:8];
    logic [63:0] ignored;
    logic [63:0] dirty_data;
    integer idx;
    begin
      for (idx = 0; idx <= 8; idx = idx + 1)
        line_addr[idx] = base_addr + (32'(idx) * 32'h0000_8000);
      dirty_data = 64'hCAFE_BABE_0123_4567;
      expect_word(0, line_addr[1] + 32'd24, memory_word(line_addr[1], 3'd3));
      expect_word(1, line_addr[0] + 32'd24, memory_word(line_addr[0], 3'd3));
      cpu_access(1, line_addr[0] + 32'd24, 1'b1, 8'hFF, dirty_data, ignored);
      for (idx = 2; idx <= 4; idx = idx + 1)
        expect_word(0, line_addr[idx] + 32'd24, memory_word(line_addr[idx], 3'd3));
      for (idx = 5; idx <= 7; idx = idx + 1)
        expect_word(1, line_addr[idx] + 32'd24, memory_word(line_addr[idx], 3'd3));
      cpu_access(1, line_addr[0] + 32'd24, 1'b1, 8'hFF, dirty_data, ignored);
      cpu_access(1, line_addr[5] + 32'd24, 1'b1, 8'hFF, dirty_data, ignored);
      cpu_access(1, line_addr[6] + 32'd24, 1'b1, 8'hFF, dirty_data, ignored);
      cpu_access(1, line_addr[7] + 32'd24, 1'b1, 8'hFF, dirty_data, ignored);
      cpu_issue_only(0, line_addr[8] + 32'd24, 1'b0, 8'h00, 64'b0);
    end
  endtask

  task automatic r6_reset_for_boundary_injection;
    begin
      @(negedge clock);
      reset = 1'b1;
      reference_clear();
      cpu_req_valid[0] = 1'b0;
      cpu_req_valid[1] = 1'b0;
      cpu_resp_ready[0] = 1'b1;
      cpu_resp_ready[1] = 1'b1;
      stall_mem_rd_req = 1'b0;
      stall_mem_rd_data = 1'b0;
      stall_mem_wr_req = 1'b0;
      stall_mem_wr_data = 1'b0;
      stall_mem_wr_rsp = 1'b0;
      stall_mmio_req = 1'b0;
      repeat (3) @(posedge clock);
      @(negedge clock);
      reset = 1'b0;
      @(posedge clock);
      #1;
    end
  endtask
