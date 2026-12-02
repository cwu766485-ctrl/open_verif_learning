module SharedL2DirectoryArray_tb;
  import coherence_protocol_pkg::*;

  logic clock = 0;
  logic reset = 1;
  always #5 clock = ~clock;

  logic [31:0] lookup_addr;
  logic lookup_hit;
  logic [0:0] lookup_way;
  directory_state_t lookup_dir_state;
  logic [1:0] lookup_sharers;
  logic lookup_owner_id;
  logic dir_write_valid;
  logic dir_write_ready;
  logic [31:0] dir_write_line_addr;
  directory_state_t dir_write_state;
  logic [1:0] dir_write_sharers;
  logic dir_write_owner_id;
  logic [31:0] alloc_addr;
  logic alloc_victim_valid;
  logic [0:0] alloc_way;
  logic [31:0] alloc_victim_addr;
  directory_state_t alloc_victim_dir_state;
  logic [1:0] alloc_victim_sharers;
  logic alloc_victim_owner_id;
  logic alloc_victim_dirty;
  logic entry_invalidate_valid;
  logic entry_invalidate_ready;
  logic [31:0] entry_invalidate_line_addr;
  logic mark_clean_valid;
  logic mark_clean_ready;
  logic [31:0] mark_clean_line_addr;
  logic line_wr_valid;
  logic line_wr_ready;
  logic [31:0] line_wr_addr;
  logic line_wr_dirty;
  logic [2:0] line_wr_beat_idx;
  logic [63:0] line_wr_data;
  logic line_wr_last;
  logic line_rd_valid;
  logic line_rd_ready;
  logic [31:0] line_rd_addr;
  // Block tests read lines in beat order; critical-word-first start is
  // exercised by the subsystem and Python regressions.
  logic [2:0] line_rd_start_beat = 3'd0;
  logic gnt_rd_valid [0:1] = '{1'b0, 1'b0};
  logic gnt_rd_ready [0:1];
  logic [31:0] gnt_rd_addr [0:1] = '{32'd0, 32'd0};
  logic [2:0] gnt_rd_start_beat [0:1] = '{3'd0, 3'd0};
  logic gnt_rd_hit [0:1];
  logic gnt_data_valid [0:1];
  logic gnt_data_ready [0:1] = '{1'b0, 1'b0};
  logic [2:0] gnt_data_beat_idx [0:1];
  logic [63:0] gnt_data [0:1];
  logic gnt_data_last [0:1];
  logic line_rd_hit;
  logic line_data_valid;
  logic line_data_ready;
  logic [2:0] line_data_beat_idx;
  logic [63:0] line_data;
  logic line_data_last;
  logic protocol_error;

  SharedL2DirectoryArray #(.SETS(4), .WAYS(2), .TAG_WIDTH(24)) dut (.*);

  task automatic tick;
    @(posedge clock); #1;
  endtask

  task automatic write_line(input logic [31:0] addr, input logic dirty,
                            input logic [63:0] base);
    for (int beat = 0; beat < 8; beat++) begin
      @(negedge clock);
      line_wr_valid = 1; line_wr_addr = addr; line_wr_dirty = dirty;
      line_wr_beat_idx = beat[2:0]; line_wr_data = base + beat;
      line_wr_last = (beat == 7); #1;
      if (!line_wr_ready) $fatal(1, "L2 write backpressured beat %0d", beat);
      tick();
    end
    @(negedge clock); line_wr_valid = 0; line_wr_last = 0;
  endtask

  task automatic write_directory(input logic [31:0] addr,
                                 input directory_state_t state,
                                 input logic [1:0] sharers,
                                 input logic owner);
    @(negedge clock);
    dir_write_valid = 1; dir_write_line_addr = addr;
    dir_write_state = state; dir_write_sharers = sharers;
    dir_write_owner_id = owner; #1;
    if (!dir_write_ready) $fatal(1, "directory metadata write not ready");
    tick();
    @(negedge clock); dir_write_valid = 0;
  endtask

  task automatic test_dual_grant_streams;
    localparam logic [31:0] ADDR [0:1] = '{32'hffff_ff80, 32'h0000_0080};
    localparam logic [63:0] BASE [0:1] = '{64'hffff_ffff_ffff_fffa, 64'h5555_5555_aaaa_aaaa};
    localparam logic [2:0] START [0:1] = '{3'd7, 3'd4};
    int accepted [0:1];
    write_line(ADDR[0], 1'b0, BASE[0]);
    write_line(ADDR[1], 1'b0, BASE[1]);
    for (int line = 0; line < 2; line++) begin
      lookup_addr = ADDR[line];
      alloc_addr = ADDR[line];
      #1;
      if (!lookup_hit || alloc_victim_valid || alloc_way != lookup_way)
        $fatal(1, "Allocating a resident line did not select its way");
    end

    // The two lines share a set but occupy distinct ways. Swap them between
    // the grant ports and stall core 1 while core 0 streams independently.
    for (int swap = 0; swap < 2; swap++) begin
      @(negedge clock);
      for (int core = 0; core < 2; core++) begin
        accepted[core] = 0;
        gnt_rd_valid[core] = 1'b1;
        gnt_rd_addr[core] = ADDR[core ^ swap];
        gnt_rd_start_beat[core] = START[core ^ swap];
      end
      #1;
      if (!gnt_rd_ready[0] || !gnt_rd_ready[1] || !gnt_rd_hit[0] || !gnt_rd_hit[1])
        $fatal(1, "Concurrent L2 grant headers did not accept both resident lines");
      tick();
      @(negedge clock);
      gnt_rd_valid = '{default: 1'b0};
      for (int cycle = 0; cycle < 12; cycle++) begin
        gnt_data_ready[0] = 1'b1;
        gnt_data_ready[1] = cycle >= 4;
        #1;
        for (int core = 0; core < 2; core++) begin
          logic [2:0] beat;
          beat = START[core ^ swap] + 3'(accepted[core]);
          if (accepted[core] == 8) begin
            if (gnt_data_valid[core] || !gnt_rd_ready[core])
              $fatal(1, "L2 grant stream did not retire after eight beats core=%0d", core);
          end else begin
            if (!gnt_data_valid[core] || gnt_rd_ready[core] ||
                gnt_data_beat_idx[core] != beat || gnt_data[core] != BASE[core ^ swap] + 64'(beat) ||
                gnt_data_last[core] != (accepted[core] == 7))
              $fatal(1, "L2 grant data, ordering or hold mismatch core=%0d accepted=%0d",
                     core, accepted[core]);
            if (gnt_data_ready[core]) accepted[core]++;
          end
        end
        tick();
        @(negedge clock);
      end
      if (accepted[0] != 8 || accepted[1] != 8 || gnt_data_valid[0] || gnt_data_valid[1])
        $fatal(1, "Concurrent L2 grant streams did not complete exactly eight beats each");
    end

    gnt_data_ready = '{default: 1'b0};
    gnt_rd_valid = '{default: 1'b1};
    gnt_rd_addr = '{32'hffff_fe80, 32'h0000_0180};
    #1;
    if (!gnt_rd_ready[0] || !gnt_rd_ready[1] || gnt_rd_hit[0] || gnt_rd_hit[1])
      $fatal(1, "Absent L2 grant line was falsely reported as a hit");
    tick();
    @(negedge clock);
    gnt_rd_valid = '{default: 1'b0};
    #1;
    if (gnt_data_valid[0] || gnt_data_valid[1] || protocol_error)
      $fatal(1, "Absent grant line generated data or a false protocol error");
    $display("PASS: concurrent L2 grants hold each core's data, wrap critical beats and handle misses");
  endtask

  task automatic reset_l2_case;
    @(negedge clock);
    reset = 1'b1;
    repeat (2) tick();
    @(negedge clock);
    reset = 1'b0;
    #1;
    if (protocol_error) $fatal(1, "L2 reset left a sticky protocol error");
  endtask

  task automatic test_rejected_l2_operations;
    localparam logic [31:0] ADDR = 32'hdfff_ff80;
    for (int mode = 0; mode < 3; mode++) begin
      reset_l2_case();
      lookup_addr = ADDR;
      if (mode < 2) begin
        write_directory(ADDR, DIR_U, 2'b00, 1'b1);
        if (mode == 0) begin
          write_directory(ADDR, DIR_I, 2'b01, 1'b0);
        end else begin
          entry_invalidate_valid = 1'b1;
          entry_invalidate_line_addr = ADDR;
          #1;
          if (!entry_invalidate_ready) $fatal(1, "Live invalidation was never checked");
          tick();
          @(negedge clock);
          entry_invalidate_valid = 1'b0;
        end
        #1;
        if (!protocol_error || !lookup_hit || lookup_dir_state != DIR_U ||
            lookup_sharers != 0 || !lookup_owner_id)
          $fatal(1, "Rejected metadata or invalidation changed a live L2 line mode=%0d", mode);
      end else begin
        line_wr_valid = 1'b1;
        line_wr_addr = ADDR;
        line_wr_beat_idx = 3'd6;
        line_wr_last = 1'b1;
        #1;
        if (!line_wr_ready) $fatal(1, "First-beat LAST was never checked");
        tick();
        @(negedge clock);
        line_wr_valid = 1'b0;
        line_wr_last = 1'b0;
        #1;
        if (!protocol_error || lookup_hit)
          $fatal(1, "First-beat LAST incorrectly installed an L2 line");
      end
    end
    $display("PASS: L2 rejects inconsistent metadata, live invalidation and first-beat LAST");
  endtask

  initial begin
    lookup_addr = 0; dir_write_valid = 0; dir_write_line_addr = 0;
    dir_write_state = DIR_I; dir_write_sharers = 0; dir_write_owner_id = 0;
    alloc_addr = 0; entry_invalidate_valid = 0;
    entry_invalidate_line_addr = 0; mark_clean_valid = 0;
    mark_clean_line_addr = 0; line_wr_valid = 0; line_wr_addr = 0;
    line_wr_dirty = 0; line_wr_beat_idx = 0; line_wr_data = 0;
    line_wr_last = 0; line_rd_valid = 0; line_rd_addr = 0;
    line_data_ready = 0;
    repeat (3) tick();
    @(negedge clock); reset = 0;

    write_directory(32'h1000, DIR_U, 2'b00, 1'b0);
    write_line(32'h1000, 1'b1, 64'hC000_0000_0000_0000);
    lookup_addr = 32'h1000; #1;
    if (!lookup_hit || lookup_dir_state != DIR_U || lookup_owner_id != 0 ||
        lookup_sharers != 0)
      $fatal(1, "L2 directory lookup mismatch");

    // Eight-beat read port must hold its beat and payload while stalled.
    @(negedge clock); line_rd_valid = 1; line_rd_addr = 32'h1000; #1;
    if (!line_rd_ready || !line_rd_hit) $fatal(1, "L2 line read miss");
    tick();
    @(negedge clock); line_rd_valid = 0; #1;
    if (!line_data_valid || line_data_beat_idx != 0 ||
        line_data != 64'hC000_0000_0000_0000 || line_data_last)
      $fatal(1, "L2 beat zero mismatch");
    repeat (2) begin tick(); #1;
      if (!line_data_valid || line_data_beat_idx != 0 ||
          line_data != 64'hC000_0000_0000_0000)
        $fatal(1, "L2 read payload changed under stall");
    end
    for (int beat = 0; beat < 8; beat++) begin
      if (!line_data_valid || line_data_beat_idx != beat[2:0] ||
          line_data != (64'hC000_0000_0000_0000 + beat) ||
          line_data_last != (beat == 7))
        $fatal(1, "L2 line data mismatch beat %0d", beat);
      @(negedge clock); line_data_ready = 1; tick();
      @(negedge clock); line_data_ready = 0; #1;
    end

    // A second tag in this set fills the last way; third allocation reports
    // the live round-robin victim without evicting it automatically.
    write_directory(32'h1100, DIR_S, 2'b11, 1'b0);
    write_line(32'h1100, 1'b0, 64'hD000_0000_0000_0000);
    alloc_addr = 32'h1200; #1;
    if (!alloc_victim_valid || alloc_victim_addr != 32'h1000 ||
        alloc_victim_dir_state != DIR_U || !alloc_victim_dirty)
      $fatal(1, "L2 live victim report mismatch");

    // Reclaim is allowed only after directory is invalid and data is clean.
    write_directory(32'h1000, DIR_I, 2'b00, 1'b0);
    @(negedge clock); mark_clean_valid = 1; mark_clean_line_addr = 32'h1000;
    #1; if (!mark_clean_ready) $fatal(1, "mark-clean not ready");
    tick(); @(negedge clock); mark_clean_valid = 0;
    @(negedge clock); entry_invalidate_valid = 1;
    entry_invalidate_line_addr = 32'h1000; #1;
    if (!entry_invalidate_ready) $fatal(1, "entry invalidate not ready");
    tick(); @(negedge clock); entry_invalidate_valid = 0;
    alloc_addr = 32'h1200; #1;
    if (alloc_victim_valid || alloc_way != 1)
      $fatal(1, "invalidated slot was not made allocatable");

    if (protocol_error) $fatal(1, "unexpected L2 protocol_error");

    test_dual_grant_streams();
    test_rejected_l2_operations();

    // Reset, then send a skipped write beat and require a sticky protocol
    // fault instead of accepting an incomplete cache line as complete.
    reset_l2_case();
    line_wr_valid = 1; line_wr_addr = 32'h4000; line_wr_dirty = 1;
    line_wr_beat_idx = 0; line_wr_data = 64'h1; line_wr_last = 0;
    tick(); @(negedge clock);
    line_wr_beat_idx = 2; line_wr_data = 64'h3;
    #1; if (!line_wr_ready) $fatal(1, "malformed L2 write beat was not accepted");
    tick(); @(negedge clock); line_wr_valid = 0;
    if (!protocol_error) $fatal(1, "malformed L2 write did not latch protocol_error");
    $display("PASS SharedL2DirectoryArray_tb");
    $finish;
  end
endmodule
