`default_nettype wire
// ============================================================================
// rst_if.sv - Active-low reset (rst_n) and enable (ena) interface
// ============================================================================
interface rst_if (input logic clk);
  logic rst_n;
  logic ena;

  clocking mon_cb @(posedge clk);
    input rst_n, ena;
  endclocking
endinterface
