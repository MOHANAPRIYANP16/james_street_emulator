`default_nettype wire
// ============================================================================
// pf_scoreboard.svh - Cycle-accurate scoreboard comparing pins & probe state
// Stops on first mismatch and dumps the last 20 executed instructions.
// ============================================================================
`ifndef PF_SCOREBOARD_SVH
`define PF_SCOREBOARD_SVH

class pf_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(pf_scoreboard)

  virtual pf_probe_if probe_vif;
  pf_ref_model        ref_m;
  bit                 enable_check = 1'b1;
  bit                 stop_on_err  = 1'b1;
  bit                 armed        = 1'b0;
  int unsigned        checked_cycles;
  int unsigned        mismatches;

  // Ring buffer of last 20 executed instructions for mismatch diagnostics
  typedef struct {
    time         t;
    logic [5:0]  pc;
    logic [31:0] ins;
    logic [7:0]  code;
    logic [23:0] left;
    logic [7:0]  dout;
    logic [7:0]  oe;
    logic [7:0]  od;
  } hist_t;
  hist_t hist[$];

  function new(string name = "pf_scoreboard", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual pf_probe_if)::get(this, "", "probe_vif", probe_vif))
      `uvm_fatal("NO_VIF", "pf_scoreboard missing probe_vif")
    ref_m = pf_ref_model::type_id::create("ref_m");
  endfunction

  function void dump_history();
    `uvm_info("SB_HIST", $sformatf("---- Last %0d instruction events ----", hist.size()), UVM_LOW)
    foreach (hist[i]) begin
      `uvm_info("SB_HIST",
        $sformatf("  [%02d] t=%0t pc=%02d ins=%08h code=%02h left=%0d dout=%02h oe=%02h od=%02h",
                  i, hist[i].t, hist[i].pc, hist[i].ins, hist[i].code,
                  hist[i].left, hist[i].dout, hist[i].oe, hist[i].od), UVM_LOW)
    end
  endfunction

  virtual task run_phase(uvm_phase phase);
    logic [7:0] exp_uo, exp_o, exp_oe;
    logic       rst_n_s, ena_s;
    logic [7:0] ui_s, uio_in_s;
    hist_t      ev;

    forever begin
      @(posedge probe_vif.clk);
      // Sample inputs just before the posedge update settles
      rst_n_s  = probe_vif.rst_n;
      ena_s    = probe_vif.ena;
      ui_s     = probe_vif.ui_in;
      uio_in_s = probe_vif.uio_in;

      // Record instruction history when engine is busy
      if (probe_vif.busy) begin
        ev.t    = $time;
        ev.pc   = probe_vif.pc;
        ev.ins  = probe_vif.loaded ? probe_vif.ins : 32'hDEAD_BEEF;
        ev.code = probe_vif.code;
        ev.left = probe_vif.left;
        ev.dout = probe_vif.dout;
        ev.oe   = probe_vif.oe;
        ev.od   = probe_vif.od;
        hist.push_back(ev);
        if (hist.size() > 20) void'(hist.pop_front());
      end

      if (!rst_n_s || !ena_s) armed = 1'b1;

      if (armed) begin
        ref_m.step_cycle(rst_n_s, ena_s, ui_s, uio_in_s);
      end

      // Let NBA updates settle, then compare DUT vs ref model
      #1ns;
      if (armed && enable_check) begin
        ref_m.get_comb_outputs(probe_vif.rst_n, probe_vif.ena, probe_vif.ui_in,
                               exp_uo, exp_o, exp_oe);
        checked_cycles++;
        if ((probe_vif.uo_out   !== exp_uo)            ||
            (probe_vif.uio_out  !== exp_o)             ||
            (probe_vif.uio_oe   !== exp_oe)            ||
            (probe_vif.pc       !== ref_m.pc)          ||
            (probe_vif.busy     !== ref_m.busy)        ||
            (probe_vif.done     !== ref_m.done)        ||
            (probe_vif.code     !== ref_m.code)        ||
            (probe_vif.left     !== ref_m.left)        ||
            (probe_vif.rf_flat  !== ref_m.get_rf_flat()) ||
            (probe_vif.dout     !== ref_m.dout)        ||
            (probe_vif.oe       !== ref_m.oe)          ||
            (probe_vif.od       !== ref_m.od)          ||
            (probe_vif.pads     !== ref_m.pads)        ||
            (probe_vif.valid_map!== ref_m.valid)       ||
            (probe_vif.host_err !== ref_m.err)         ||
            (probe_vif.occupied !== ref_m.occupied)    ||
            (probe_vif.host_count!== ref_m.count)      ||
            (probe_vif.host_cmd !== ref_m.cmd)         ||
            (probe_vif.host_addr!== ref_m.addr)) begin
          mismatches++;
          dump_history();
          `uvm_error("SB_MISMATCH",
            $sformatf({"Mismatch at cycle=%0d t=%0t:\n",
                       "  uo_out : dut=%02h exp=%02h | uio_out: dut=%02h exp=%02h | uio_oe: dut=%02h exp=%02h\n",
                       "  pc     : dut=%0d exp=%0d | busy=%0b/%0b done=%0b/%0b code=%02h/%02h left=%0d/%0d\n",
                       "  rf_flat: dut=%016h exp=%016h\n",
                       "  gpio   : dout=%02h/%02h oe=%02h/%02h od=%02h/%02h pads=%02h/%02h\n",
                       "  valid  : dut=%016h exp=%016h\n",
                       "  host   : err=%0b/%0b occ=%0b/%0b cnt=%0d/%0d cmd=%02h/%02h addr=%02h/%02h"},
              checked_cycles, $time,
              probe_vif.uo_out, exp_uo, probe_vif.uio_out, exp_o, probe_vif.uio_oe, exp_oe,
              probe_vif.pc, ref_m.pc, probe_vif.busy, ref_m.busy, probe_vif.done, ref_m.done,
              probe_vif.code, ref_m.code, probe_vif.left, ref_m.left,
              probe_vif.rf_flat, ref_m.get_rf_flat(),
              probe_vif.dout, ref_m.dout, probe_vif.oe, ref_m.oe, probe_vif.od, ref_m.od,
              probe_vif.pads, ref_m.pads,
              probe_vif.valid_map, ref_m.valid,
              probe_vif.host_err, ref_m.err, probe_vif.occupied, ref_m.occupied,
              probe_vif.host_count, ref_m.count, probe_vif.host_cmd, ref_m.cmd,
              probe_vif.host_addr, ref_m.addr))
          if (stop_on_err) `uvm_fatal("SB_STOP", "Stopping on first scoreboard mismatch")
        end
      end
    end
  endtask

  virtual function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info("SB_SUM",
      $sformatf("Scoreboard checked %0d cycles, mismatches=%0d", checked_cycles, mismatches),
      UVM_LOW)
  endfunction
endclass

`endif
