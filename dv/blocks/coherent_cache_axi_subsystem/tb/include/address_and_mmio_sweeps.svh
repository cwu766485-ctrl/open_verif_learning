  task automatic sweep_l1_sets(input int core, input int first_set);
    localparam int BATCH = 16;
    localparam int FILLS = 6;
    logic [31:0] first_line, address;
    for (int set_idx = first_set; set_idx < first_set + BATCH; set_idx++) begin
      // The cores use different L2 sets and the same L1 set index.
      first_line = 32'h0010_0000 + 32'(core)*32'h2000 + 32'(set_idx)*64;
      for (int fill = 0; fill < FILLS; fill++) begin
        address = first_line + (32'(fill) << 15) + 32'(fill)*8;
        cpu_access(core, 1'b0, address, '0, 1'b1, cold_word(address));
      end
      cpu_access(core, 1'b0, first_line, '0, 1'b1, cold_word(first_line));
    end
  endtask

  task automatic check_cache_set_way_sweep;
    localparam int L1_SETS = 128;
    localparam int BATCH = 16;
    for (int first_set = 0; first_set < L1_SETS; first_set += BATCH) begin
      reset_axi_case();
      fork
        sweep_l1_sets(0, first_set);
        sweep_l1_sets(1, first_set);
      join
      if (accepted_ar_count_q != BATCH*6*2 || returned_r_beat_count_q != BATCH*6*2*8 ||
          accepted_aw_count_q != 0 || fatal_error)
        $fatal(1, "AXI set/way sweep did not refill and replay both cores starting at set %0d", first_set);
    end
    $display("PASS: AXI set and way sweep checks replacement and replay in every L1 set");
  endtask

  task automatic check_mmio_masked_write_sweep;
    logic [31:0] address;
    logic [63:0] stored, write_data;
    logic [7:0] mask;
    logic [31:0] status;
    reset_axi_case();
    mmio_req_ready = 1'b0;
    for (int bit_index = 0; bit_index <= 30; bit_index++) begin
      address = bit_index == 30 ? 32'h3000_0000 : 32'h4000_0000 | (32'b1 << bit_index);
      write_data = (bit_index[0] ? '1 : '0) ^ (64'b1 << (bit_index*2));
      mask = 8'b1 << bit_index[2:0];
      stored = 64'h0123_4567_89ab_cdef ^ 64'(address);
      fork
        begin
          cpu_access(int'(bit_index[0]), 1'b1, address, write_data, 1'b0, '0, mask);
          cpu_access(int'(!bit_index[0]), 1'b0, address, '0, 1'b1, stored);
        end
        begin
          for (int phase = 0; phase < 2; phase++) begin
            for (int cycle = 0; cycle < 60 && !mmio_req_valid; cycle++) @(negedge clock);
            repeat (2) begin
              @(posedge clock);
              if (!mmio_req_valid || mmio_req_addr !== address || mmio_req_size != 3'd3 ||
                  mmio_req_write !== (phase == 0) ||
                  (phase == 0 && (mmio_req_wdata !== write_data || mmio_req_wmask !== mask)))
                $fatal(1, "MMIO request changed or was misrouted at address %08x", address);
            end
            @(negedge clock);
            mmio_req_ready = 1'b1;
            @(posedge clock);
            if (phase == 0)
              for (int lane = 0; lane < 8; lane++)
                if (mmio_req_wmask[lane]) stored[lane*8 +: 8] = mmio_req_wdata[lane*8 +: 8];
            @(negedge clock);
            mmio_req_ready = 1'b0;
            mmio_resp_valid = 1'b1;
            mmio_resp_rdata = stored;
            @(posedge clock);
            if (!mmio_resp_ready) $fatal(1, "MMIO response did not reach its requesting core");
            @(negedge clock);
            mmio_resp_valid = 1'b0;
          end
        end
      join
    end
    mmio_req_ready = 1'b1;
    apb_read(32'h10, status);
    if (accepted_ar_count_q || accepted_aw_count_q || fatal_error || status != 0)
      $fatal(1, "MMIO write/read sweep leaked to backing AXI or set an APB error");
    $display("PASS: MMIO masked writes round-trip over both cores and stay off backing AXI");
  endtask

  task automatic check_reordered_refill_address_sweep;
    logic [31:0] addresses [0:1][0:1];
    logic [31:0] bit_pattern;
    for (int bit_index = 6; bit_index < 32; bit_index++) begin
      reset_axi_case();
      wide_read_payloads = 1'b1;
      // The high window keeps bit 30 testable outside the MMIO range.
      bit_pattern = (32'b1 << bit_index) | ((bit_index == 30) ? 32'h8000_0000 : 32'b0);
      for (int miss = 0; miss < 2; miss++)
        for (int core = 0; core < 2; core++)
          addresses[core][miss] = (bit_pattern ^ (32'(2*miss + core) << 6)) |
                                  (32'(bit_index & 7) << 3);
      check_four_refills(addresses, 1'b1);
    end
    $display("PASS: AXI address sweep checks four saturated refills with reversed response order");
  endtask

  task automatic check_resident_payload_sweep;
    logic [31:0] hit_addr;
    for (int bit_index = 3; bit_index < 32; bit_index++) begin
      hit_addr = 32'h0000_2040 ^ (32'b1 << bit_index);
      if (bit_index == 30) hit_addr |= 32'h8000_0000;
      for (int core = 0; core < 2; core++)
        check_hit_during_axi_refill(core, hit_addr, 1'b1, {64{bit_index[0]}});
    end
    $display("PASS: AXI hit bypass preserves both cores' resident data across the address sweep");
  endtask

  task automatic check_apb_decode_sweep;
    reset_axi_case();
    for (int bit_index = 0; bit_index < 32; bit_index++) begin
      @(negedge clock);
      apb_psel = 1'b1;
      apb_penable = 1'b0;
      apb_pwrite = 1'b0;
      apb_paddr = 32'h1 | (32'b1 << bit_index);
      @(negedge clock);
      apb_penable = 1'b1;
      #1;
      if (!apb_pready || !apb_pslverr || apb_prdata != 0)
        $fatal(1, "Unmapped APB decode returned data or failed to signal an error");
      @(negedge clock);
      apb_psel = 1'b0;
      apb_penable = 1'b0;
      apb_paddr = '0;
      // Drive both edges of each high address bit between transfers.
      @(posedge clock);
    end
    $display("PASS: APB rejects each unmapped address used by the decode sweep");
  endtask
