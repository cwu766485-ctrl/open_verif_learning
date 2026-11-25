begin : r5_mmio_data_toggle
  logic [31:0] mmio_pattern_addr;
  logic [63:0] mmio_pattern_value;
  logic [63:0] mmio_pattern_readback;

  // Reset router state, then use a fresh MMIO word so its backing-model
  // contents start from the documented address-derived initial value.
  @(negedge clock);
  reset = 1'b1;
  cpu_req_valid[0] = 1'b0;
  cpu_req_valid[1] = 1'b0;
  cpu_resp_ready[0] = 1'b1;
  cpu_resp_ready[1] = 1'b1;
  stall_mmio_req = 1'b0;
  reference_clear();
  repeat (3) @(posedge clock);
  @(negedge clock);
  reset = 1'b0;
  benchmark_measure_enable = 1'b0;
  inject_periodic_stalls = 1'b0;
  mmio_pattern_addr = 32'h4100_20A8;

  mmio_pattern_value = 64'hFFFF_FFFF_FFFF_FFFF;
  cpu_access(0, mmio_pattern_addr, 1'b1, 8'hFF,
             mmio_pattern_value, mmio_pattern_readback);
  cpu_access(1, mmio_pattern_addr, 1'b0, 8'h00,
             64'b0, mmio_pattern_readback);
  if (mmio_pattern_readback !== mmio_pattern_value)
    $fatal(1, "R5-MSHR-09 MMIO all-one readback mismatch got=%016x",
           mmio_pattern_readback);

  mmio_pattern_value = 64'h0000_0000_0000_0000;
  cpu_access(1, mmio_pattern_addr, 1'b1, 8'hFF,
             mmio_pattern_value, mmio_pattern_readback);
  cpu_access(0, mmio_pattern_addr, 1'b0, 8'h00,
             64'b0, mmio_pattern_readback);
  if (mmio_pattern_readback !== mmio_pattern_value)
    $fatal(1, "R5-MSHR-09 MMIO all-zero readback mismatch got=%016x",
           mmio_pattern_readback);

  if (fatal_error || dut.mmio_protocol_error)
    $fatal(1, "R5-MSHR-09 legal MMIO data sweep raised a protocol error");
  $display("PASS: R5-MSHR-09 both CPUs routed checked MMIO all-one/all-zero writes and readbacks with full-width masks");
  benchmark_measure_enable = 1'b1;
  inject_periodic_stalls = 1'b1;
end
