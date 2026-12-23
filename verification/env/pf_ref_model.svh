`default_nettype wire
// ============================================================================
// pf_ref_model.svh - Independent cycle-accurate SV reference model
// Written from docs/info.md and docs/spec.md (does NOT call RTL internals).
// ============================================================================
`ifndef PF_REF_MODEL_SVH
`define PF_REF_MODEL_SVH

class pf_ref_model extends uvm_object;
  `uvm_object_utils(pf_ref_model)

  // Host SPI state
  logic [2:0]  meta_s, sync_s;
  logic        cs_d, sck_d, active, occupied, err;
  logic [5:0]  count;
  logic [7:0]  cmd, addr;
  logic [31:0] data;
  logic [23:0] tx;

  // Program RAM
  logic [31:0] ram [0:63];
  logic [63:0] valid;

  // Register file
  logic [7:0]  rf [0:7];

  // GPIO bank
  logic [7:0]  meta_p, pads, dout, oe, od;

  // Engine state
  logic [5:0]  pc;
  logic        busy, done;
  logic [7:0]  code;
  logic [23:0] left;

  function new(string name = "pf_ref_model");
    super.new(name);
    init_state();
  endfunction

  function void init_state();
    meta_s   = 3'b100;
    sync_s   = 3'b100;
    cs_d     = 1'b1;
    sck_d    = 1'b0;
    active   = 1'b0;
    occupied = 1'b0;
    err      = 1'b0;
    count    = 6'd0;
    cmd      = 8'd0;
    addr     = 8'd0;
    data     = 32'd0;
    tx       = 24'd0;
    valid    = 64'd0;
    for (int i = 0; i < 64; i++) ram[i] = 32'd0;
    for (int i = 0; i < 8; i++)  rf[i]  = 8'd0;
    meta_p   = 8'd0;
    pads     = 8'd0;
    dout     = 8'd0;
    oe       = 8'd0;
    od       = 8'd0;
    pc       = 6'd0;
    busy     = 1'b0;
    done     = 1'b0;
    code     = FLT_OK;
    left     = 24'd0;
  endfunction

  function logic [63:0] get_rf_flat();
    return {rf[7], rf[6], rf[5], rf[4], rf[3], rf[2], rf[1], rf[0]};
  endfunction

  function logic [7:0] get_flags();
    return {3'b000, !busy, err, (code != FLT_OK), done, busy};
  endfunction

  function void get_comb_outputs(
    input  logic       rst_n,
    input  logic       ena,
    input  logic [7:0] ui_in,
    output logic [7:0] uo_out,
    output logic [7:0] uio_out,
    output logic [7:0] uio_oe
  );
    logic rst = (!rst_n || !ena);
    logic miso_int = active && !sync_s[2] && tx[23];
    // Exact bit packing: {2'b0, err, fault, done, busy, ready, miso_masked}
    uo_out  = {2'b00, err, (code != FLT_OK), done, busy, !busy, (miso_int & ~ui_in[2])};
    uio_out = dout & ~od;
    uio_oe  = rst ? 8'h00 : (oe & ~(od & dout));
  endfunction

  // Optional backdoor load for engine stress tests (matches spec)
  function void backdoor_load(input logic [5:0] a, input logic [31:0] word);
    ram[a]   = word;
    valid[a] = 1'b1;
  endfunction

  // Step the reference model across one rising clk edge with sampled pins
  function void step_cycle(
    input logic       rst_n,
    input logic       ena,
    input logic [7:0] ui_in,
    input logic [7:0] uio_in
  );
    logic       rst;
    logic [2:0] serial;
    logic       finish, idle_frame, idle_commit;
    logic       ram_we, host_we, read_ok, status_ok, start_cmd, abort_cmd, clear_cmd, inval_cmd;
    logic [7:0] flags_cur;
    logic [23:0] status_vec;
    logic [7:0] byte_in;
    logic [5:0] entry_idx;
    logic [2:0] host_idx;

    // Engine combinational decode
    logic [31:0] ins;
    logic        loaded, entry_valid;
    logic [3:0]  op;
    logic [2:0]  r, pin;
    logic [7:0]  imm, io_mask, io_value, x_val, result_val, reason;
    logic        match, illegal, unsafe_mode, taken, waiting, release_pins, issue, core_we;
    logic [23:0] ticks;

    // Next-state temporaries
    logic [2:0]  n_meta_s, n_sync_s;
    logic        n_cs_d, n_sck_d, n_active, n_occupied, n_err;
    logic [5:0]  n_count;
    logic [7:0]  n_cmd, n_addr;
    logic [31:0] n_data;
    logic [23:0] n_tx;
    logic [7:0]  n_meta_p, n_pads, n_dout, n_oe, n_od;
    logic [5:0]  n_pc;
    logic        n_busy, n_done;
    logic [7:0]  n_code;
    logic [23:0] n_left;

    rst         = (!rst_n || !ena);
    serial      = ui_in[2:0];
    entry_idx   = addr[5:0];
    host_idx    = addr[2:0];
    entry_valid = valid[entry_idx];
    flags_cur   = get_flags();
    status_vec  = {flags_cur, code, 2'b00, pc};

    // Host SPI combinational strobes at frame end
    finish      = active && sync_s[2];
    idle_frame  = !occupied && !busy;
    idle_commit = finish && idle_frame;
    ram_we      = idle_commit && (cmd == CMD_WRITE_INS) && (count == 6'd48) && (addr < 8'd64);
    host_we     = idle_commit && (cmd == CMD_WRITE_REG) && (count == 6'd24) && (addr < 8'd8);
    read_ok     = idle_commit && (cmd == CMD_READ_REG)  && (count == 6'd24) && (addr < 8'd8);
    status_ok   = finish      && (cmd == CMD_STATUS)    && (count == 6'd32);
    start_cmd   = idle_commit && (cmd == CMD_START)     && (count == 6'd16) && (addr < 8'd64) && entry_valid;
    abort_cmd   = finish      && (cmd == CMD_ABORT)     && (count == 6'd8);
    clear_cmd   = idle_commit && (cmd == CMD_CLEAR)     && (count == 6'd8);
    inval_cmd   = idle_commit && (cmd == CMD_INVAL)     && (count == 6'd8);

    // Engine combinational decode
    ins      = ram[pc];
    loaded   = valid[pc];
    op       = ins[31:28];
    r        = ins[27:25];
    pin      = ins[24:22];
    imm      = ins[7:0];
    x_val    = rf[r];
    match    = (pads[r] == ins[24]);
    ticks    = (left == 24'd0) ? ins[23:0] : left;
    illegal  = loaded ? is_illegal_insn(ins) : 1'b0;
    io_mask  = (op == OP_SHOUT) ? (8'h01 << pin) : (op == OP_OUTREG) ? imm : ins[15:8];
    io_value = (op == OP_SHOUT) ? {8{ins[21] ? x_val[7] : x_val[0]}} : (op == OP_OUTREG) ? x_val : imm;
    unsafe_mode = (op == OP_SET_OD) && (|(oe & io_mask & (od ^ io_value)));

    taken   = (op == OP_JMP) || (op == OP_DJNZ && x_val > 8'd1) || (op == OP_BR_PIN && match);
    waiting = (op == OP_WAIT && ticks > 24'd1) || (op == OP_WAIT_PIN && !match);

    reason = FLT_OK;
    if (abort_cmd)      reason = FLT_ABORT;
    else if (busy) begin
      if (!loaded)                              reason = FLT_INVALID;
      else if (illegal || unsafe_mode)          reason = FLT_ILLEGAL;
      else if (op == OP_TRAP)                   reason = FLT_USER | {1'b0, ins[6:0]};
      else if (op == OP_WAIT_PIN && !match && ticks == 24'd1) reason = FLT_TIMEOUT;
      else if (pc == 6'd63 && !taken && !waiting && op != OP_HALT) reason = FLT_OVERFLOW;
    end

    release_pins = (reason != FLT_OK);
    issue        = busy && (!release_pins || reason == FLT_OVERFLOW) && !waiting && (op != OP_HALT);
    core_we      = issue && (op == OP_MOVI || op == OP_SHOUT || op == OP_SHIN ||
                             op == OP_SAMPLE || (op == OP_DJNZ && x_val != 8'd0));

    case (op)
      OP_SHOUT:  result_val = ins[21] ? (x_val << 1) : (x_val >> 1);
      OP_SHIN:   result_val = ins[21] ? {x_val[6:0], pads[pin]} : {pads[pin], x_val[7:1]};
      OP_SAMPLE: result_val = pads;
      OP_DJNZ:   result_val = x_val - 8'd1;
      default:   result_val = imm;
    endcase

    // Default next-state = current
    n_meta_s   = serial;
    n_sync_s   = meta_s;
    n_cs_d     = sync_s[2];
    n_sck_d    = sync_s[0];
    n_active   = active;
    n_occupied = occupied;
    n_err      = err;
    n_count    = count;
    n_cmd      = cmd;
    n_addr     = addr;
    n_data     = data;
    n_tx       = tx;
    n_meta_p   = rst ? 8'd0 : uio_in;
    n_pads     = rst ? 8'd0 : meta_p;
    n_dout     = dout;
    n_oe       = oe;
    n_od       = od;
    n_pc       = pc;
    n_busy     = busy;
    n_done     = done;
    n_code     = code;
    n_left     = left;
    byte_in    = {data[6:0], sync_s[1]};

    // Host SPI updates
    if (rst || clear_cmd || start_cmd) n_err = 1'b0;
    else if (finish && !(ram_we || host_we || read_ok || status_ok || abort_cmd || inval_cmd))
      n_err = 1'b1;

    if (rst) begin
      n_meta_s   = 3'b100;
      n_sync_s   = 3'b100;
      n_cs_d     = 1'b1;
      n_sck_d    = 1'b0;
      n_active   = 1'b0;
      n_count    = 6'd0;
      n_tx       = 24'd0;
      n_occupied = 1'b0;
      n_cmd      = 8'd0;
      n_addr     = 8'd0;
      n_data     = 32'd0;
    end else if (sync_s[2]) begin
      n_active = 1'b0;
    end else if (cs_d) begin
      n_active   = 1'b1;
      n_occupied = busy;
      n_count    = 6'd0;
      n_cmd      = 8'd0;
      n_addr     = 8'd0;
      n_data     = 32'd0;
      n_tx       = 24'd0;
    end else if (active) begin
      if (!sck_d && sync_s[0]) begin
        if (count < 6'd49) n_count = count + 6'd1;
        n_data = {data[30:0], sync_s[1]};
        if (count == 6'd7)  n_cmd  = byte_in;
        if (count == 6'd15) n_addr = byte_in;
      end
      if (sck_d && !sync_s[0]) begin
        if (count == 6'd8 && cmd == CMD_STATUS)
          n_tx = status_vec;
        else if (count == 6'd16 && cmd == CMD_READ_REG && addr < 8'd8 && idle_frame)
          n_tx = {rf[host_idx], 16'd0};
        else
          n_tx = {tx[22:0], 1'b0};
      end
    end

    // Program RAM updates (contents preserved across reset/invalidate)
    if (rst || inval_cmd) begin
      valid = 64'd0;
    end else if (ram_we) begin
      ram[entry_idx]   = data;
      valid[entry_idx] = 1'b1;
    end

    // Register file updates
    if (rst) begin
      for (int i = 0; i < 8; i++) rf[i] = 8'd0;
    end else if (busy) begin
      if (core_we) rf[r] = result_val;
    end else if (host_we) begin
      rf[host_idx] = data[7:0];
    end

    // GPIO updates
    if (rst || start_cmd) begin
      n_dout = 8'd0;
      n_oe   = 8'd0;
      n_od   = 8'd0;
    end else begin
      if (issue) begin
        case (op)
          OP_SET_OUT, OP_SHOUT, OP_OUTREG: n_dout = (dout & ~io_mask) | (io_value & io_mask);
          OP_SET_OE:                       n_oe   = (oe   & ~io_mask) | (io_value & io_mask);
          OP_SET_OD:                       n_od   = (od   & ~io_mask) | (io_value & io_mask);
          default: ;
        endcase
      end
      if (release_pins) n_oe = 8'd0;
    end

    // Engine updates
    if (rst || start_cmd) begin
      n_pc   = rst ? 6'd0 : entry_idx;
      n_busy = !rst;
      n_done = 1'b0;
      n_code = FLT_OK;
      n_left = 24'd0;
    end else if (release_pins) begin
      n_busy = 1'b0;
      n_done = 1'b0;
      n_code = reason;
      n_left = 24'd0;
    end else if (clear_cmd) begin
      n_done = 1'b0;
      n_code = FLT_OK;
    end else if (busy) begin
      if (op == OP_HALT) begin
        n_busy = 1'b0;
        n_done = 1'b1;
      end else if (waiting) begin
        n_left = ticks - 24'd1;
      end else begin
        n_left = 24'd0;
        n_pc   = taken ? ins[5:0] : (pc + 6'd1);
      end
    end

    // Commit
    meta_s   = n_meta_s;
    sync_s   = n_sync_s;
    cs_d     = n_cs_d;
    sck_d    = n_sck_d;
    active   = n_active;
    occupied = n_occupied;
    err      = n_err;
    count    = n_count;
    cmd      = n_cmd;
    addr     = n_addr;
    data     = n_data;
    tx       = n_tx;
    meta_p   = n_meta_p;
    pads     = n_pads;
    dout     = n_dout;
    oe       = n_oe;
    od       = n_od;
    pc       = n_pc;
    busy     = n_busy;
    done     = n_done;
    code     = n_code;
    left     = n_left;
  endfunction
endclass

`endif
