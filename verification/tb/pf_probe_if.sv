`default_nettype wire
// ============================================================================
// pf_probe_if.sv - Read-only whitebox probe interface bound to DUT top
// Uses packed rf_flat for 100% Questa/VCS portability.
// ============================================================================
interface pf_probe_if (
  input logic        clk,
  input logic        reset,
  // Top-level pins
  input logic [7:0]  ui_in,
  input logic [7:0]  uo_out,
  input logic [7:0]  uio_in,
  input logic [7:0]  uio_out,
  input logic [7:0]  uio_oe,
  input logic        ena,
  input logic        rst_n,
  // Engine state
  input logic [5:0]  pc,
  input logic        busy,
  input logic        done,
  input logic [7:0]  code,
  input logic [23:0] left,
  input logic [3:0]  op,
  input logic [2:0]  r,
  input logic        core_we,
  input logic        issue,
  input logic        release_pins,
  input logic        illegal,
  input logic        unsafe_mode,
  input logic        waiting,
  input logic        taken,
  input logic [31:0] ins,
  input logic [7:0]  reason,
  // Register file (packed {rf[7],...,rf[0]})
  input logic [63:0] rf_flat,
  // GPIO bank
  input logic [7:0]  dout,
  input logic [7:0]  oe,
  input logic [7:0]  od,
  input logic [7:0]  pads,
  // Program RAM
  input logic [63:0] valid_map,
  input logic        loaded,
  input logic        entry_valid,
  // Host SPI
  input logic        host_err,
  input logic        occupied,
  input logic [5:0]  host_count,
  input logic [7:0]  host_cmd,
  input logic [7:0]  host_addr,
  input logic        host_finish,
  input logic        host_active,
  input logic        host_sync_cs,
  input logic        host_sync_sck,
  input logic        ram_we,
  input logic        host_we,
  input logic        read_ok,
  input logic        status_ok,
  input logic        start,
  input logic        aborting,
  input logic        clear,
  input logic        invalidate,
  input logic [7:0]  flags
);
  function automatic logic [7:0] get_rf(input int idx);
    return rf_flat[idx*8 +: 8];
  endfunction

  function automatic logic [7:0] get_valid_bit(input int idx);
    return {7'b0, valid_map[idx]};
  endfunction

  // Convenient derived strobe matching RTL host_spi.v valid-command acceptance
  logic host_cmd_ok;
  assign host_cmd_ok = ram_we | host_we | read_ok | status_ok | start | aborting | clear | invalidate;

  // Monitored engine state encoding for coverage/debug
  typedef enum logic [2:0] {
    ST_IDLE     = 3'd0,
    ST_RUN      = 3'd1,
    ST_WAIT_CYC = 3'd2,
    ST_WAIT_PIN = 3'd3,
    ST_DONE     = 3'd4,
    ST_FAULT    = 3'd5
  } eng_state_e;

  function automatic eng_state_e get_state();
    if (busy) begin
      if (waiting && op == 4'h4)      return ST_WAIT_CYC;
      else if (waiting && op == 4'hc) return ST_WAIT_PIN;
      else                            return ST_RUN;
    end else if (code != 8'h00) begin
      return ST_FAULT;
    end else if (done) begin
      return ST_DONE;
    end else begin
      return ST_IDLE;
    end
  endfunction
endinterface
