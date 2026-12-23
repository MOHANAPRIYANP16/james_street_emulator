`default_nettype wire
// ============================================================================
// gpio_if.sv - Bidirectional 8-pin target GPIO interface with wired-AND resolve
// ============================================================================
interface gpio_if (input logic clk);
  logic [7:0] uio_out;
  logic [7:0] uio_oe;
  logic [7:0] ext_drv;  // External pad driver (default 8'hFF pull-up)
  logic [7:0] bus;      // Resolved pad voltage seen on uio_in

  assign bus = (uio_out & uio_oe) | (ext_drv & ~uio_oe);

  clocking mon_cb @(posedge clk);
    input uio_out, uio_oe, ext_drv, bus;
  endclocking
endinterface
