  task automatic reset_axi_case;
    @(negedge clock);
    reset = 1'b1;
    hold_read_responses = 1'b0;
    reverse_read_order = 1'b0;
    wide_read_payloads = 1'b0;
    hold_write_address = 1'b0;
    hold_write_data = 1'b0;
    hold_write_response = 1'b0;
    for (int core = 0; core < 2; core++) cpu_latency_count_q[core] = 0;
    inject_read_slverr = 1'b0;
    inject_write_slverr = 1'b0;
    inject_early_rlast = 1'b0;
    inject_wrong_rid = 1'b0;
    inject_wrong_bid = 1'b0;
    repeat (3) @(posedge clock);
    @(negedge clock);
    if (fatal_error || axi_adapter_protocol_error || memory_adapter_error ||
        memory_adapter_protocol_error || cpu_resp_valid[0] || cpu_resp_valid[1] ||
        axi_arvalid || axi_awvalid || axi_wvalid)
      $fatal(1, "AXI subsystem reset did not clear outstanding traffic and errors");
    reset = 1'b0;
  endtask

  task automatic wait_for_ar_count(input integer expected);
    for (int cycle = 0; cycle < 200; cycle++) begin
      @(negedge clock);
      if (fatal_error || cpu_resp_valid[0] || cpu_resp_valid[1])
        $fatal(1, "A blocked AXI refill completed or entered fail-stop");
      if (accepted_ar_count_q == expected) return;
    end
    $fatal(1, "Only %0d of %0d expected AXI ARs issued under response stall",
           accepted_ar_count_q, expected);
  endtask

  task automatic check_stalled_refill_responses;
    logic [1:0] observed;
    logic [31:0] first_addr [0:1];
    logic [TXN_ID_WIDTH-1:0] first_id [0:1];
    observed = '0;
    for (int cycle = 0; cycle < 200 && observed != '1; cycle++) begin
      @(negedge clock);
      for (int core = 0; core < 2; core++) begin
        if (observed[core]) begin
          if (!cpu_resp_valid[core] || cpu_resp_addr[core] !== first_addr[core] ||
              cpu_resp_txn_id[core] !== first_id[core] || cpu_resp_write[core] ||
              cpu_resp_rdata[core] !== cold_word(first_addr[core]))
            $fatal(1, "Stalled refill response changed while the other core completed");
        end else if (cpu_resp_valid[core]) begin
          observed[core] = 1'b1;
          first_addr[core] = cpu_resp_addr[core];
          first_id[core] = cpu_resp_txn_id[core];
        end
      end
    end
    if (observed != '1 || fatal_error)
      $fatal(1, "Neither CPU sink accepted data while waiting for both held refills");
    repeat (4) begin
      @(negedge clock);
      for (int core = 0; core < 2; core++)
        if (!cpu_resp_valid[core] || cpu_resp_addr[core] !== first_addr[core] ||
            cpu_resp_txn_id[core] !== first_id[core] || cpu_resp_write[core] ||
            cpu_resp_rdata[core] !== cold_word(first_addr[core]))
          $fatal(1, "Backpressured CPU refill did not preserve its first visible response");
    end
    $display("PASS: AXI concurrent refills hold response payloads for both CPU sinks");
  endtask

  task automatic check_four_refills(
    input logic [31:0] addresses [0:1][0:1], input bit reverse_order
  );
    logic [3:0] completed;
    int slot;
    completed = '0;
    reverse_read_order = reverse_order;
    hold_read_responses = 1'b1;
    for (int miss = 0; miss < 2; miss++) begin
      for (int core = 0; core < 2; core++)
        issue_cpu_request(core, 1'b0, addresses[core][miss], '0);
      wait_for_ar_count((miss + 1)*2);
    end
    if (peak_read_outstanding_q != 4 || returned_r_beat_count_q != 0)
      $fatal(1, "Both primary and secondary AXI misses did not remain outstanding");
    // The memory model gives each new AR up to six cycles of service delay.
    // Wait for all four before deliberately selecting the last-issued ID.
    if (reverse_order) repeat (7) @(negedge clock);
    cpu_resp_ready = '{default: 1'b0};
    hold_read_responses = 1'b0;
    check_stalled_refill_responses();
    cpu_resp_ready = '{default: 1'b1};

    for (int cycle = 0; cycle < 500 && completed != '1; cycle++) begin
      @(posedge clock);
      for (int core = 0; core < 2; core++) begin
        if (cpu_resp_valid[core] && cpu_resp_ready[core]) begin
          slot = (cpu_resp_addr[core] == addresses[core][0]) ? 0 : 1;
          if (cpu_resp_addr[core] !== addresses[core][slot] || cpu_resp_write[core] ||
              cpu_resp_rdata[core] !== cold_word(addresses[core][slot]) ||
              completed[core*2 + slot] || cpu_resp_txn_id[core][TXN_ID_WIDTH-2] != 1'(slot))
            $fatal(1, "Concurrent AXI refill response duplicated, corrupt or misrouted");
          completed[core*2 + slot] = 1'b1;
        end
      end
    end
    for (int cycle = 0; cycle < 64 && returned_r_beat_count_q != 32; cycle++) begin
      @(negedge clock);
      if (cpu_resp_valid[0] || cpu_resp_valid[1])
        $fatal(1, "Four outstanding reads produced a duplicate CPU response");
    end
    if (completed != '1 || returned_r_beat_count_q != 32 || fatal_error)
      $fatal(1, "Four outstanding AXI reads did not complete with full burst accounting");
    if (reverse_order && first_returned_r_id_q !== last_accepted_ar_id_q)
      $fatal(1, "AXI memory did not return the last-issued read first");
    $display("PASS: AXI four outstanding refills preserve both cores and miss contexts");

  endtask

  task automatic check_parallel_refills_and_reset;
    logic [31:0] addresses [0:1][0:1];
    for (int core = 0; core < 2; core++)
      for (int miss = 0; miss < 2; miss++)
        addresses[core][miss] = 32'h0001_0000 + 32'(core*2 + miss)*32'h440 + 32'(miss)*8;
    check_four_refills(addresses, 1'b0);
    reset_axi_case();
    hold_read_responses = 1'b1;
    for (int core = 0; core < 2; core++)
      issue_cpu_request(core, 1'b0, addresses[core][0], '0);
    wait_for_ar_count(2);
    reset_axi_case();
    repeat (8) begin
      @(negedge clock);
      if (cpu_resp_valid[0] || cpu_resp_valid[1] || axi_arvalid || axi_rvalid)
        $fatal(1, "An AXI request or response escaped from before reset");
    end
    for (int core = 0; core < 2; core++)
      cpu_access(core, 1'b0, addresses[core][0], '0, 1'b1, cold_word(addresses[core][0]));
    if (accepted_ar_count_q != 2 || fatal_error)
      $fatal(1, "Post-reset AXI requests did not allocate two new backing refills");
    $display("PASS: AXI reset cancels two issued reads and permits fresh refills");
  endtask

  task automatic expect_memory_slverr(input bit writeback);
    bit errored_beat_seen;
    errored_beat_seen = 1'b0;
    for (int cycle = 0; cycle < 500; cycle++) begin
      @(posedge clock);
      if (cpu_resp_valid[0] || cpu_resp_valid[1])
        $fatal(1, "Faulted AXI transaction fabricated a CPU completion");
      if (writeback ? (axi_bvalid && axi_bready && axi_bresp == 2'b10) :
                      (axi_rvalid && axi_rready && axi_rresp == 2'b10))
        errored_beat_seen = 1'b1;
      @(negedge clock);
      if (fatal_error) begin
        if (!errored_beat_seen || !memory_adapter_error || axi_adapter_protocol_error ||
            memory_adapter_protocol_error)
          $fatal(1, "AXI SLVERR was not classified as a memory error");
        return;
      end
    end
    $fatal(1, "AXI SLVERR did not enter fail-stop");
  endtask

  task automatic check_owner_retry(input bit owner, input bit dirty);
    localparam logic [31:0] STRIDE = 32'h8000;
    localparam logic [63:0] DIRTY_WORD = 64'hA11C_1234_5678_9ABC;
    bit peer;
    logic [31:0] victim, replacement;
    logic [63:0] expected;
    logic [1:0] completed;
    bit put_seen, snoop_seen, missing_ack, retry_hit, grant_seen;
    logic [TXN_ID_WIDTH-1:0] snoop_txn;
    int delays [9] = '{0, 1, 2, 3, 4, 6, 8, 10, 12};

    peer = !owner;
    reset_axi_case();
    for (int attempt = 0; attempt < 9; attempt++) begin
      victim = 32'h0300_0000 + 32'(attempt)*64;
      replacement = victim + 4*STRIDE;
      expected = dirty ? DIRTY_WORD : cold_word(victim);
      cpu_access(int'(owner), dirty, victim, DIRTY_WORD, !dirty, expected);
      for (int way = 1; way < 4; way++)
        cpu_access(int'(owner), 1'b0, victim + 32'(way)*STRIDE,
                   '0, 1'b1, cold_word(victim + 32'(way)*STRIDE));
      completed = '0;
      put_seen = 1'b0;
      snoop_seen = 1'b0;
      missing_ack = 1'b0;
      retry_hit = 1'b0;
      grant_seen = 1'b0;
      fork
        cpu_access(int'(owner), 1'b1, replacement, DIRTY_WORD ^ 64'h1, 1'b0, '0);
        begin
          repeat (delays[attempt]) @(posedge clock);
          cpu_access(int'(peer), 1'b0, victim, '0, 1'b1, expected);
        end
        begin
          // Sample real handshakes to distinguish ordinary owner data from
          // an ACK followed by a re-fetch of the authoritative L2 copy.
          for (int cycle = 0; cycle < 400 && completed != '1; cycle++) begin
            @(posedge clock);
            if (axi_arvalid && axi_arready && axi_araddr == victim)
              $fatal(1, "Owner recovery fetched the victim from backing memory");
            if (dut.cache_core.monitor_dir_req_accept_valid &&
                dut.cache_core.monitor_dir_req_accept_addr == victim &&
                dut.cache_core.monitor_dir_req_accept_src_id == owner &&
                dut.cache_core.monitor_dir_req_accept_opcode == (dirty ? REQ_PUTM : REQ_PUTE))
              put_seen = 1'b1;
            if (dut.cache_core.dir_snoop_valid && dut.cache_core.dir_snoop_ready &&
                dut.cache_core.dir_snoop_addr == victim && dut.cache_core.dir_snoop_target == owner &&
                dut.cache_core.dir_snoop_opcode == SNOOP_READ) begin
              snoop_seen = 1'b1;
              snoop_txn = dut.cache_core.dir_snoop_txn_id;
            end
            if (snoop_seen && dut.cache_core.dir_snoop_rsp_valid &&
                dut.cache_core.dir_snoop_rsp_ready && dut.cache_core.dir_snoop_rsp_src == owner &&
                dut.cache_core.dir_snoop_rsp_txn_id == snoop_txn &&
                dut.cache_core.dir_snoop_rsp_opcode == SNOOP_RSP_ACK) begin
              if (!put_seen) $fatal(1, "Owner-missing ACK preceded its replacement Put");
              missing_ack = 1'b1;
            end
            if (missing_ack && dut.cache_core.monitor_l2_lookup_valid &&
                dut.cache_core.monitor_l2_lookup_addr == victim) begin
              if (!dut.cache_core.monitor_l2_lookup_hit)
                $fatal(1, "Owner-missing ACK retry did not hit L2");
              retry_hit = 1'b1;
            end
            if (retry_hit && dut.cache_core.monitor_dir_grant_accept_valid &&
                dut.cache_core.monitor_dir_grant_accept_addr == victim &&
                dut.cache_core.monitor_dir_grant_accept_txn_id == snoop_txn &&
                dut.cache_core.monitor_dir_grant_accept_dst == peer &&
                dut.cache_core.monitor_dir_grant_accept_opcode == GRANT_DATA_E)
              grant_seen = 1'b1;
            for (int core = 0; core < 2; core++) begin
              if (cpu_resp_valid[core] && cpu_resp_ready[core])
                completed[core] = 1'b1;
            end
          end
        end
      join
      if (fatal_error || completed != '1 || (missing_ack && !(retry_hit && grant_seen)))
        $fatal(1, "Owner retry failed to complete with the matching L2 hit and grant");
      if (missing_ack) begin
        $display("PASS: AXI owner-missing ACK retries from L2 core=%0d dirty=%0d delay=%0d",
                 owner, dirty, delays[attempt]);
        return;
      end
    end
    $fatal(1, "AXI owner replacement/GetS sweep did not reach the ACK recovery core=%0d dirty=%0d",
           owner, dirty);
  endtask

  task automatic check_hit_during_axi_refill(
    input int core, input logic [31:0] hit_addr = 32'h0040_4088,
    input bit warm_store = 1'b0, input logic [63:0] stored = '0
  );
    localparam logic [31:0] MISS_ADDR = 32'h0040_4008;
    logic [63:0] expected_hit;
    logic [TXN_ID_WIDTH-1:0] miss_id, hit_id, previous_id;
    bit wrapped;
    reset_axi_case();
    expected_hit = warm_store ? stored : cold_word(hit_addr);
    cpu_access(core, warm_store, hit_addr, stored, !warm_store, expected_hit);
    for (int cycle = 0; cycle < 200 && returned_r_beat_count_q != 8; cycle++)
      @(negedge clock);
    if (returned_r_beat_count_q != 8 || accepted_ar_count_q != 1 || fatal_error)
      $fatal(1, "Resident-hit setup did not retire the warm-up AXI burst");
    @(negedge clock);
    hold_read_responses = 1'b1;
    fork
      begin
        issue_cpu_request(core, 1'b0, MISS_ADDR, '0);
      end
      begin
        bit directory_seen, axi_seen;
        directory_seen = 1'b0;
        axi_seen = 1'b0;
        for (int cycle = 0; cycle < 200 && !axi_seen; cycle++) begin
          @(posedge clock);
          if (dut.cache_core.monitor_dir_req_accept_valid &&
              dut.cache_core.monitor_dir_req_accept_addr == (MISS_ADDR & 32'hffff_ffc0)) begin
            miss_id = dut.cache_core.monitor_dir_req_accept_txn_id;
            directory_seen = 1'b1;
          end
          if (axi_arvalid && axi_arready) begin
            if (axi_araddr != (MISS_ADDR & 32'hffff_ffc0))
              $fatal(1, "Pending miss issued the wrong AXI address");
            axi_seen = 1'b1;
          end
        end
        if (!axi_seen || !directory_seen)
          $fatal(1, "Resident-hit setup did not issue the pending Directory refill and AXI read");
      end
    join
    @(negedge clock);
    cpu_resp_ready[core] = 1'b0;
    wrapped = 1'b0;
    previous_id = '0;
    for (int request = 0; request < (1 << TXN_ID_WIDTH) + 1; request++) begin
      issue_cpu_request(core, 1'b0, hit_addr, '0);
      for (int cycle = 0; cycle < 60 && !cpu_resp_valid[core]; cycle++)
        @(negedge clock);
      hit_id = cpu_resp_txn_id[core];
      for (int stall = 0; stall < 4; stall++) begin
        if (!cpu_resp_valid[core] || cpu_resp_write[core] ||
            cpu_resp_addr[core] !== hit_addr || cpu_resp_rdata[core] !== expected_hit ||
            cpu_resp_txn_id[core] !== hit_id || hit_id == miss_id)
          $fatal(1, "Resident hit changed under backpressure or reused the pending miss ID");
        @(negedge clock);
      end
      if (request != 0 && hit_id < previous_id) wrapped = 1'b1;
      previous_id = hit_id;
      cpu_resp_ready[core] = 1'b1;
      @(negedge clock);
      cpu_resp_ready[core] = 1'b0;
    end
    if (!wrapped || accepted_ar_count_q != 2 || returned_r_beat_count_q != 8 || fatal_error)
      $fatal(1, "Resident hit wrap or pending refill failed: wrap=%b AR=%0d R=%0d err=%b",
             wrapped, accepted_ar_count_q, returned_r_beat_count_q, fatal_error);
    cpu_resp_ready[core] = 1'b1;
    hold_read_responses = 1'b0;
    for (int cycle = 0; cycle < 200; cycle++) begin
      @(posedge clock);
      if (cpu_resp_valid[core]) begin
        if (cpu_resp_write[core] || cpu_resp_addr[core] !== MISS_ADDR ||
            cpu_resp_rdata[core] !== cold_word(MISS_ADDR) || cpu_resp_txn_id[core] !== miss_id ||
            fatal_error)
          $fatal(1, "Pending miss lost its address, data or ID after resident hits");
        $display("PASS: AXI hit under refill holds data, wraps IDs and preserves the pending miss core=%0d", core);
        return;
      end
    end
    $fatal(1, "Pending miss did not retire after resident hits");
  endtask

  task automatic check_data_and_address_patterns;
    logic [31:0] line;
    logic [63:0] expected;
    logic [63:0] payload;
    reset_axi_case();

    // Walk cacheable AXI address bits, then drive both directions in each
    // data lane with alternating byte enables. A peer load checks every store.
    for (int addr_bit = 6; addr_bit < 32; addr_bit++) begin
      line = (32'(1) << addr_bit) | ((addr_bit == 30) ? 32'h8000_0000 : 32'b0);
      cpu_access(addr_bit & 1, 1'b0, line, '0, 1'b1, cold_word(line));
    end
    for (int beat = 0; beat < 8; beat++) begin
      line = 32'h0080_2000 + 32'(beat)*8;
      expected = cold_word(line);
      for (int phase = 0; phase < 4; phase++) begin
        logic [7:0] mask;
        mask = phase[0] ? 8'h55 : 8'hAA;
        payload = phase[1] ? '0 : '1;
        for (int lane = 0; lane < 8; lane++)
          if (mask[lane]) expected[8*lane +: 8] = payload[8*lane +: 8];
        cpu_access(phase & 1, 1'b1, line, payload, 1'b0, '0, mask);
        cpu_access(1 - (phase & 1), 1'b0, line, '0, 1'b1, expected);
      end
    end
    if (fatal_error)
      $fatal(1, "Checked address and byte-mask pattern entered fail-stop");
    $display("PASS: AXI address walk and bidirectional masked data checked across cores");
  endtask

  task automatic check_shared_victim;
    localparam logic [31:0] BASE = 32'h0040_0018;
    localparam logic [31:0] STRIDE = 32'h8000;
    localparam logic [31:0] VICTIM = BASE + 6*STRIDE;
    localparam logic [31:0] REPLACEMENT = BASE + 8*STRIDE;
    logic [1:0] invalidated;
    logic wrote_victim;
    reset_axi_case();
    invalidated = '0;
    wrote_victim = 1'b0;
    for (int way = 0; way < 7; way++)
      cpu_access(0, 1'b0, BASE + 32'(way)*STRIDE, '0,
                 1'b1, cold_word(BASE + 32'(way)*STRIDE));
    cpu_access(1, 1'b0, VICTIM, '0, 1'b1, cold_word(VICTIM));
    cpu_access(0, 1'b0, BASE + 7*STRIDE, '0, 1'b1, cold_word(BASE + 7*STRIDE));
    fork
      begin
        cpu_access(1, 1'b0, REPLACEMENT, '0, 1'b1, cold_word(REPLACEMENT));
      end
      begin
        for (int cycle = 0; cycle < 300 && !wrote_victim; cycle++) begin
          @(posedge clock);
          if (dut.cache_core.monitor_victim_snoop_accept_valid &&
              dut.cache_core.monitor_victim_snoop_accept_addr == (VICTIM & 32'hffff_ffc0)) begin
            if (invalidated[dut.cache_core.monitor_victim_snoop_accept_core])
              $fatal(1, "Shared victim invalidated one core twice");
            invalidated[dut.cache_core.monitor_victim_snoop_accept_core] = 1'b1;
          end
          if (axi_awvalid && axi_awready) begin
            if (axi_awaddr != (VICTIM & 32'hffff_ffc0) || invalidated != '1)
              $fatal(1, "Shared victim writeback had the wrong address or preceded invalidation");
            wrote_victim = 1'b1;
          end
        end
        if (invalidated != '1)
          $fatal(1, "Shared victim did not invalidate both sharers: %b", invalidated);
      end
    join
    // The owner-to-shared downgrade streams data into L2 and marks it dirty.
    if (!wrote_victim || accepted_aw_count_q != 1 || accepted_w_beat_count_q != 8 ||
        returned_b_count_q != 1 || fatal_error)
      $fatal(1, "Shared victim did not complete exactly one AXI writeback");
    for (int beat = 0; beat < 8; beat++) begin
      logic [31:0] address;
      address = (VICTIM & 32'hffff_ffc0) + 32'(beat)*8;
      if (memory_read_word(address) !== cold_word(address))
        $fatal(1, "Shared victim writeback changed data at %08x", address);
    end
    $display("PASS: AXI shared victim invalidates both sharers before one checked writeback");
  endtask

`include "include/external_port_cases.svh"
`include "include/writeback_payload_case.svh"
`include "include/address_and_mmio_sweeps.svh"

  task automatic check_axi_write_fault(input bit wrong_id);
    localparam logic [31:0] VICTIM_BASE = 32'h0003_8000;
    reset_axi_case();
    inject_write_slverr = !wrong_id;
    inject_wrong_bid = wrong_id;
    for (int line_idx = 0; line_idx < 8; line_idx++)
      cpu_access(line_idx & 1, 1'b1, VICTIM_BASE + 32'(line_idx)*32'h8000,
                 64'h0456_789a_bcde_f123 ^ 64'(line_idx), 1'b0, '0);
    issue_cpu_request(0, 1'b1, VICTIM_BASE + 32'h4_0000, 64'h0456_789a_bcde_f124);
    if (wrong_id) begin
      bit fault_seen;
      fault_seen = 1'b0;
      for (int cycle = 0; cycle < 500; cycle++) begin
        @(posedge clock);
        if (cpu_resp_valid[0] || cpu_resp_valid[1])
          $fatal(1, "Unknown AXI BID produced a CPU success");
        if (axi_bvalid && axi_bready && axi_bid != b_hold_id_q && axi_bresp == 2'b00)
          fault_seen = 1'b1;
        @(negedge clock);
        if (fatal_error) break;
      end
      if (!fault_seen || !fatal_error || !axi_adapter_protocol_error || memory_adapter_error)
        $fatal(1, "Unknown AXI BID was not classified as an adapter protocol error");
    end else begin
      expect_memory_slverr(1'b1);
    end
    if (accepted_aw_count_q != 1 || accepted_w_beat_count_q != 8 || returned_b_count_q != 1)
      $fatal(1, "Faulted victim writeback did not deliver one complete AW/W/B transaction");
    reset_axi_case();
    cpu_access(1, 1'b0, VICTIM_BASE, '0, 1'b1, cold_word(VICTIM_BASE));
    if (wrong_id)
      $display("PASS: AXI unknown BID fails closed and recovers after reset");
    else
      $display("PASS: AXI B SLVERR fails closed and recovers after reset");
  endtask

  task automatic run_axi_coverage_cases;
    localparam logic [31:0] COLD_LINE = 32'h0002_4018;
    check_parallel_refills_and_reset();
    for (int core = 0; core < 2; core++)
      for (int dirty = 0; dirty < 2; dirty++)
        check_owner_retry(1'(core), 1'(dirty));
    reset_axi_case();

    inject_read_slverr = 1'b1;
    issue_cpu_request(0, 1'b0, COLD_LINE, '0);
    expect_memory_slverr(1'b0);
    for (int cycle = 0; cycle < 100 && returned_r_beat_count_q != 8; cycle++) begin
      @(negedge clock);
      if (cpu_resp_valid[0] || cpu_resp_valid[1])
        $fatal(1, "AXI R drain fabricated a CPU response after SLVERR");
    end
    if (returned_r_beat_count_q != 8 || accepted_ar_count_q != 1)
      $fatal(1, "AXI adapter did not drain the errored R burst to RLAST");
    reset_axi_case();
    cpu_access(0, 1'b0, COLD_LINE, '0, 1'b1, cold_word(COLD_LINE));
    $display("PASS: AXI R SLVERR fails closed, drains the burst and recovers after reset");

    check_axi_write_fault(1'b0);
    check_axi_write_fault(1'b1);
    check_shared_victim();
    check_axi_writeback_payload();
    check_writeback_stalls_and_cancellation();
    for (int core = 0; core < 2; core++)
      check_hit_during_axi_refill(core);
    check_data_and_address_patterns();
    check_external_mmio_and_apb();
    check_external_cache_counters();
    check_malformed_axi_reads();
    check_cache_set_way_sweep();
    check_reordered_refill_address_sweep();
    check_writeback_address_sweep();
    check_resident_payload_sweep();
    check_apb_decode_sweep();
    check_mmio_masked_write_sweep();
  endtask
