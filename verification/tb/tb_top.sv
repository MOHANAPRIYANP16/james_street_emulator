`default_nettype wire
// ============================================================================
// tb_top.sv - Top-level UVM 1.2 testbench for ProtocolForge
// ============================================================================
module tb_top;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import pf_pkg::*;

  // 20 MHz clock (50 ns period)
  logic clk = 1'b0;
  always #25 clk = ~clk;

  // Interfaces
  host_spi_if host_if (.clk(clk));
  gpio_if     gpio_i  (.clk(clk));
  rst_if      rst_i   (.clk(clk));

  wire [7:0] ui_in_w = {host_if.ui_rsv, host_if.cs_n, host_if.mosi, host_if.sck};

  // Bind module (ensures Questa & VCS both elaborate u_probe and u_sva)
  pf_bind u_bind ();

  // DUT instantiation
  tt_um_mohanapriyan_protocolforge dut (
    .ui_in   (ui_in_w),
    .uo_out  (host_if.uo_out),
    .uio_in  (gpio_i.bus),
    .uio_out (gpio_i.uio_out),
    .uio_oe  (gpio_i.uio_oe),
    .ena     (rst_i.ena),
    .clk     (clk),
    .rst_n   (rst_i.rst_n)
  );

  // Initial safe idle values before reset sequence runs
  initial begin
    host_if.sck    = 1'b0;
    host_if.mosi   = 1'b0;
    host_if.cs_n   = 1'b1;
    host_if.ui_rsv = 5'b0;
    gpio_i.ext_drv = 8'hFF;
    rst_i.rst_n    = 1'b0;
    rst_i.ena      = 1'b1;
  end

  // Optional waveform dumping
  initial begin
    string wave_file;
    if ($test$plusargs("VCD")) begin
      if (!$value$plusargs("VCDFILE=%s", wave_file)) wave_file = "waves.vcd";
      $dumpfile(wave_file);
      $dumpvars(0, tb_top);
    end
`ifdef USE_FSDB
    if ($test$plusargs("FSDB")) begin
      if (!$value$plusargs("FSDBFILE=%s", wave_file)) wave_file = "waves.fsdb";
      $fsdbDumpfile(wave_file);
      $fsdbDumpvars(0, tb_top);
    end
`endif
  end

  // Watchdog (override with +WATCHDOG_NS=<val>, default 100 ms; nightly sets higher)
  initial begin
    longint unsigned wd_ns;
    if (!$value$plusargs("WATCHDOG_NS=%d", wd_ns)) wd_ns = 64'd100_000_000;
    #(wd_ns * 1ns);
    `uvm_fatal("WATCHDOG", $sformatf("Simulation exceeded watchdog timeout of %0d ns", wd_ns))
  end

  // Register virtual interfaces & kick off UVM
  initial begin
    uvm_config_db#(virtual host_spi_if)::set(null, "*", "host_vif",  host_if);
    uvm_config_db#(virtual gpio_if)::set(null,     "*", "gpio_vif",  gpio_i);
    uvm_config_db#(virtual rst_if)::set(null,      "*", "rst_vif",   rst_i);
    uvm_config_db#(virtual pf_probe_if)::set(null, "*", "probe_vif", dut.u_probe);
    run_test();
  end
endmodule
