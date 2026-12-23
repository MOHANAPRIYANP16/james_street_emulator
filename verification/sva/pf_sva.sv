`default_nettype wire
// ============================================================================
// pf_sva.sv - ProtocolForge Assertions A1..A13 with non-vacuity cover props
// Bound to tt_um_mohanapriyan_protocolforge via pf_bind.sv.
// ============================================================================
module pf_sva (
  input logic        clk,
  input logic        reset,
  input logic        rst_n,
  input logic        ena,
  input logic [7:0]  ui_in,
  input logic [7:0]  uo_out,
  input logic [7:0]  uio_out,
  input logic [7:0]  uio_oe,
  input logic [5:0]  pc,
  input logic        busy,
  input logic        done,
  input logic [7:0]  code,
  input logic [23:0] left,
  input logic [3:0]  op,
  input logic        core_we,
  input logic        issue,
  input logic        release_pins,
  input logic        illegal,
  input logic        unsafe_mode,
  input logic        waiting,
  input logic [31:0] ins,
  input logic [7:0]  dout,
  input logic [7:0]  oe,
  input logic [7:0]  od,
  input logic [63:0] valid_map,
  input logic        loaded,
  input logic [63:0] rf_flat,
  input logic        ram_we,
  input logic        host_we,
  input logic        read_ok,
  input logic        status_ok,
  input logic        invalidate,
  input logic        clear,
  input logic        start,
  input logic        aborting,
  input logic        host_err,
  input logic        host_finish,
  input logic [7:0]  flags
);

  // Track first reset edge for A12
  logic rst_seen;
  initial rst_seen = 1'b0;
  always @(posedge clk) begin
    if (!rst_n || !ena) rst_seen <= 1'b1;
  end

  // -------------------------------------------------------------------------
  // A1: Reset or ena=0 forces uio_oe=0 immediately; state cleared next edge
  // -------------------------------------------------------------------------
  always @(*) begin
    if ($time > 0 && (!rst_n || !ena)) begin
      a1_comb_oe_zero: assert #0 (uio_oe === 8'h00)
        else $error("A1 FAIL: uio_oe=%0h while rst_n=%0b ena=%0b", uio_oe, rst_n, ena);
    end
  end

  property p_a1_rst_sync_clear;
    @(posedge clk) (!rst_n || !ena) |=> (
      (busy === 1'b0) && (done === 1'b0) && (code === 8'h00) && (pc === 6'd0) &&
      (flags === 8'h10) && (rf_flat === 64'd0) && (valid_map === 64'd0) &&
      (dout === 8'h00) && (oe === 8'h00) && (od === 8'h00) && (uio_oe === 8'h00)
    );
  endproperty
  a1_rst_sync_clear: assert property (p_a1_rst_sync_clear)
    else $error("A1 FAIL: state not cleared on edge after reset/ena=0");
  c1_rst_sync_clear: cover property (p_a1_rst_sync_clear);

  // -------------------------------------------------------------------------
  // A2: Nonzero fault code implies uio_oe=0, BUSY=0, DONE=0
  // -------------------------------------------------------------------------
  property p_a2_fault_safe;
    @(posedge clk) disable iff (reset)
      (code != 8'h00) |-> (uio_oe === 8'h00 && busy === 1'b0 && done === 1'b0);
  endproperty
  a2_fault_safe: assert property (p_a2_fault_safe)
    else $error("A2 FAIL: code=%0h uio_oe=%0h busy=%0b done=%0b", code, uio_oe, busy, done);
  c2_fault_safe: cover property (@(posedge clk) disable iff (reset) (code != 8'h00));

  // -------------------------------------------------------------------------
  // A3: Never BUSY and DONE together; READY == !BUSY
  // -------------------------------------------------------------------------
  property p_a3_busy_done_ready;
    @(posedge clk) disable iff (reset)
      !(busy && done) && (uo_out[1] === !busy);
  endproperty
  a3_busy_done_ready: assert property (p_a3_busy_done_ready)
    else $error("A3 FAIL: busy=%0b done=%0b ready=%0b", busy, done, uo_out[1]);
  c3_busy_seen: cover property (@(posedge clk) disable iff (reset) busy);
  c3_done_seen: cover property (@(posedge clk) disable iff (reset) done);

  // -------------------------------------------------------------------------
  // A4: Open-drain pin with OE set is never driven high
  // -------------------------------------------------------------------------
  property p_a4_od_never_high;
    @(posedge clk) disable iff (reset)
      (((od & uio_oe) & uio_out) === 8'h00);
  endproperty
  a4_od_never_high: assert property (p_a4_od_never_high)
    else $error("A4 FAIL: od=%0h uio_oe=%0h uio_out=%0h", od, uio_oe, uio_out);
  c4_od_active: cover property (@(posedge clk) disable iff (reset) ((od & oe) != 8'h00));

  // -------------------------------------------------------------------------
  // A5: No RAM write, host reg write, invalidate, or clear while busy
  // -------------------------------------------------------------------------
  property p_a5_no_host_mut_busy;
    @(posedge clk) disable iff (reset)
      busy |-> (!ram_we && !host_we && !invalidate && !clear);
  endproperty
  a5_no_host_mut_busy: assert property (p_a5_no_host_mut_busy)
    else $error("A5 FAIL: host mutated state while busy (ram_we=%0b host_we=%0b inv=%0b clr=%0b)",
                ram_we, host_we, invalidate, clear);
  c5_host_fin_busy: cover property (@(posedge clk) disable iff (reset) (busy && host_finish));

  // -------------------------------------------------------------------------
  // A6: No engine register write or GPIO issue while idle
  // -------------------------------------------------------------------------
  property p_a6_no_core_idle;
    @(posedge clk) disable iff (reset)
      !busy |-> (!core_we && !issue);
  endproperty
  a6_no_core_idle: assert property (p_a6_no_core_idle)
    else $error("A6 FAIL: core_we=%0b issue=%0b while idle", core_we, issue);
  c6_core_active: cover property (@(posedge clk) disable iff (reset) (busy && (core_we || issue)));

  // -------------------------------------------------------------------------
  // A7: No instruction with side effects issues from an invalid address
  // -------------------------------------------------------------------------
  property p_a7_no_issue_invalid;
    @(posedge clk) disable iff (reset)
      (busy && !loaded) |-> (!issue && !core_we);
  endproperty
  a7_no_issue_invalid: assert property (p_a7_no_issue_invalid)
    else $error("A7 FAIL: issue=%0b core_we=%0b at unloaded pc=%0d", issue, core_we, pc);
  c7_invalid_fetch: cover property (@(posedge clk) disable iff (reset) (busy && !loaded));

  // -------------------------------------------------------------------------
  // A8: During WAIT / WAIT_PIN, PC is stable and left decrements by 1
  // -------------------------------------------------------------------------
  property p_a8_wait_pc_left;
    @(posedge clk) disable iff (reset)
      (busy && waiting && !release_pins && !start && (left != 24'd0))
      |=> (pc == $past(pc)) && (left == ($past(left) - 24'd1));
  endproperty
  a8_wait_pc_left: assert property (p_a8_wait_pc_left)
    else $error("A8 FAIL: WAIT/WAIT_PIN pc=%0d left=%0d prev_left=%0d",
                pc, left, $past(left));
  c8_wait_pc_left: cover property (p_a8_wait_pc_left);

  // -------------------------------------------------------------------------
  // A9: WAIT n retires after exactly n clocks (auxiliary counter, handles up to 2^24-1)
  // -------------------------------------------------------------------------
  logic        w_active;
  logic        w_check_retire;
  logic [5:0]  w_pc;
  logic [23:0] w_target;
  logic [23:0] w_elapsed;
  logic        w_retire_ok_pulse;
  logic        w_retire_1_pulse;

  always @(posedge clk) begin
    w_retire_ok_pulse <= 1'b0;
    w_retire_1_pulse  <= 1'b0;
    if (reset || aborting || start) begin
      w_active       <= 1'b0;
      w_check_retire <= 1'b0;
      w_elapsed      <= 24'd0;
    end else begin
      if (w_check_retire) begin
        w_check_retire <= 1'b0;
        a9_wait_retire_step: assert (
          (left == 24'd0) &&
          ((pc == (w_pc + 6'd1)) || ((w_pc == 6'd63) && (code == 8'h05)))
        ) else $error("A9 FAIL: WAIT n=%0d at pc=%0d retired wrong (pc=%0d left=%0d code=%0h)",
                      w_target, w_pc, pc, left, code);
        w_retire_ok_pulse <= 1'b1;
      end

      if (!w_active) begin
        if (busy && loaded && !illegal && !unsafe_mode && (op == 4'h4) && (left == 24'd0)) begin
          if (ins[23:0] == 24'd1) begin
            w_pc             <= pc;
            w_target         <= 24'd1;
            w_check_retire   <= 1'b1;
            w_retire_1_pulse <= 1'b1;
          end else begin
            w_active  <= 1'b1;
            w_pc      <= pc;
            w_target  <= ins[23:0];
            w_elapsed <= 24'd1;
          end
        end
      end else begin
        a9_wait_hold: assert (busy && (pc == w_pc) && (left == (w_target - w_elapsed)))
          else $error("A9 FAIL: WAIT n=%0d elapsed=%0d expected_left=%0d got left=%0d pc=%0d busy=%0b",
                      w_target, w_elapsed, (w_target - w_elapsed), left, pc, busy);
        if (w_elapsed == (w_target - 24'd1)) begin
          w_active       <= 1'b0;
          w_check_retire <= 1'b1;
        end else begin
          w_elapsed <= w_elapsed + 24'd1;
        end
      end
    end
  end
  c9_wait_exact_multi: cover property (@(posedge clk) disable iff (reset) w_retire_ok_pulse);
  c9_wait_exact_one:   cover property (@(posedge clk) disable iff (reset) w_retire_1_pulse);

  // -------------------------------------------------------------------------
  // A10: HALT preserves uio_out and uio_oe until next start, abort, or reset
  // -------------------------------------------------------------------------
  property p_a10_halt_hold;
    @(posedge clk) disable iff (reset)
      (done && !start && !aborting) |=> (done ? (uio_out == $past(uio_out) && uio_oe == $past(uio_oe)) : 1'b1);
  endproperty
  a10_halt_hold: assert property (p_a10_halt_hold)
    else $error("A10 FAIL: outputs changed during HALT (out=%0h/%0h oe=%0h/%0h)",
                $past(uio_out), uio_out, $past(uio_oe), uio_oe);
  c10_halt_hold: cover property (@(posedge clk) disable iff (reset) (done && !start && !aborting ##1 done));

  // -------------------------------------------------------------------------
  // A11: MISO is 0 whenever CS_N is high; uo_out[7:6] is always 0
  // -------------------------------------------------------------------------
  property p_a11_miso_cs_and_rsv;
    @(posedge clk) disable iff (reset)
      (uo_out[7:6] === 2'b00) && (ui_in[2] ? (uo_out[0] === 1'b0) : 1'b1);
  endproperty
  a11_miso_cs_and_rsv: assert property (p_a11_miso_cs_and_rsv)
    else $error("A11 FAIL: uo_out=%0h cs_n=%0b", uo_out, ui_in[2]);
  c11_miso_masked: cover property (@(posedge clk) disable iff (reset) (ui_in[2] && uo_out[0] === 1'b0));
  c11_miso_high:   cover property (@(posedge clk) disable iff (reset) (!ui_in[2] && uo_out[0] === 1'b1));

  // -------------------------------------------------------------------------
  // A12: No X/Z on uo_out or uio_oe after the first reset edge
  // -------------------------------------------------------------------------
  property p_a12_no_xz;
    @(posedge clk) rst_seen |-> (!$isunknown(uo_out) && !$isunknown(uio_oe));
  endproperty
  a12_no_xz: assert property (p_a12_no_xz)
    else $error("A12 FAIL: X/Z detected uo_out=%b uio_oe=%b", uo_out, uio_oe);
  c12_no_xz: cover property (p_a12_no_xz);

  // -------------------------------------------------------------------------
  // A13: Rejected frame changes no valid bit, register, or engine state except HOST_ERR
  // -------------------------------------------------------------------------
  wire host_any_ok = ram_we | host_we | read_ok | status_ok | start | aborting | clear | invalidate;
  wire host_reject = host_finish && !host_any_ok;

  property p_a13_reject_pure;
    @(posedge clk) disable iff (reset)
      (host_reject && !busy) |=> (
        (host_err === 1'b1) &&
        (valid_map === $past(valid_map)) &&
        (rf_flat === $past(rf_flat)) &&
        (pc === $past(pc)) &&
        (busy === $past(busy)) &&
        (done === $past(done)) &&
        (code === $past(code)) &&
        (left === $past(left)) &&
        (dout === $past(dout)) &&
        (oe === $past(oe)) &&
        (od === $past(od))
      );
  endproperty
  a13_reject_pure: assert property (p_a13_reject_pure)
    else $error("A13 FAIL: rejected idle frame mutated DUT state");
  c13_reject_idle: cover property (@(posedge clk) disable iff (reset) (host_reject && !busy));

  property p_a13_reject_busy;
    @(posedge clk) disable iff (reset)
      (host_reject && busy) |=> (
        (host_err === 1'b1) &&
        (valid_map === $past(valid_map))
      );
  endproperty
  a13_reject_busy: assert property (p_a13_reject_busy)
    else $error("A13 FAIL: rejected busy frame mutated RAM or missed HOST_ERR");
  c13_reject_busy: cover property (@(posedge clk) disable iff (reset) (host_reject && busy));

endmodule
