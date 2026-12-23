`default_nettype wire
// ============================================================================
// host_spi_if.sv - Host SPI Mode-0 interface (UI[2:0] and UO[5:0])
// ============================================================================
interface host_spi_if (input logic clk);
  logic       sck;      // ui_in[0]
  logic       mosi;     // ui_in[1]
  logic       cs_n;     // ui_in[2]
  logic [4:0] ui_rsv;   // ui_in[7:3]
  logic [7:0] uo_out;   // {2'b0, host_err, fault, done, busy, ready, miso}

  // Convenience views
  logic miso;
  logic ready;
  logic busy;
  logic done;
  logic fault;
  logic host_err;

  assign miso     = uo_out[0];
  assign ready    = uo_out[1];
  assign busy     = uo_out[2];
  assign done     = uo_out[3];
  assign fault    = uo_out[4];
  assign host_err = uo_out[5];

  clocking mon_cb @(posedge clk);
    input sck, mosi, cs_n, ui_rsv, uo_out;
  endclocking
endinterface
