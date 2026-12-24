// ============================================================================
// pf_coverage.svh - Functional coverage collector (17 covergroups, monitored)
// ============================================================================
`ifndef PF_COVERAGE_SVH
`define PF_COVERAGE_SVH

class pf_coverage extends uvm_component;
  `uvm_component_utils(pf_coverage)

  virtual pf_probe_if probe_vif;
  uvm_analysis_imp#(pf_host_item, pf_coverage) host_imp;

  // Sampled fields for covergroups
  logic [3:0]  c_op;
  logic [2:0]  c_r, c_pin;
  logic        c_dir, c_val;
  pf_data_cls_e c_dcls;
  logic [23:0] c_wait_n;
  logic [5:0]  c_pc, c_target;
  logic        c_taken, c_is_fwd, c_is_bwd, c_is_self;
  int          c_djnz_cls;    // 0=r0, 1=r1, 2=r>1
  int          c_wp_outcome;  // 0=first, 1=mid, 2=final, 3=timeout, 4=to1_pass, 5=to1_fail
  int          c_ill_bit;     // 0..27 reserved bit walking-1, 28=wait_zero, 29=wp_to_zero
  logic [7:0]  c_fault_code;
  int          c_trap_cls;    // 0=0, 1=1, 2=127, 3=other
  int          c_abort_coll;  // 0=none, 1=halt, 2=trap, 3=timeout, 4=overflow
  int          c_pc63_cls;    // 0=halt, 1=trap, 2=taken, 3=fall_nonbr, 4=djnz_nt, 5=br_nt
  int          c_gpio_pin, c_gpio_mode; // 0=in, 1=pp0, 2=pp1, 3=od0, 4=od_rel
  bit          c_safe_od, c_unsafe_od, c_mask_empty, c_mask_full;
  int          c_state, c_prev_state, c_event; // ev: 0=none,1=abort,2=rst,3=ena0,4=start
  logic [7:0]  c_hcmd, c_haddr;
  bit          c_hb_start, c_hb_end, c_hacc;
  int          c_hlen, c_hlen_cls; // 0=short, 1=exact, 2=long
  int          c_cs_phase, c_sck_phase;
  int          c_rst_src, c_rst_act; // src: 0=rst_n,1=ena; act: 0=idle,1=frame,2=run,3=wait,4=miso,5=proto
  int          c_reload_evt; // 0=inv_load, 1=partial, 2=restart, 3=prot_ab
  int          c_proto_id;   // 0=uart_tx,1=uart_rx,2=spi,3=i2c_wr,4=i2c_rd
  int          c_proto_spd, c_proto_sub; // sub: data class / err / ack-nack-stretch-stuck
  bit          proto_active = 1'b0;      // Set by protocol vseqs for cg_reset.proto

  // ---- Covergroups ----
  covergroup cg_instr;
    cp_op:  coverpoint c_op  { bins all_ops[] = {[0:15]}; }
    cp_r:   coverpoint c_r   { bins r[] = {[0:7]}; }
    cp_pin: coverpoint c_pin { bins p[] = {[0:7]}; }
    cp_dir: coverpoint c_dir { bins lsb = {0}; bins msb = {1}; }
    cx_op_r: cross cp_op, cp_r {
      // Ignore ops that do not use register field r[27:25]
      ignore_bins no_r = binsof(cp_op) intersect {
        OP_NOP, OP_SET_OUT, OP_SET_OE, OP_SET_OD, OP_WAIT, OP_JMP,
        OP_BR_PIN, OP_WAIT_PIN, OP_HALT, OP_TRAP
      };
    }
    cx_sh_pin_dir: cross cp_op, cp_pin, cp_dir {
      ignore_bins non_shift = !binsof(cp_op) intersect {OP_SHOUT, OP_SHIN};
    }
  endgroup

  covergroup cg_data;
    cp_op:  coverpoint c_op {
      bins data_ops[] = {OP_SET_OUT, OP_SET_OE, OP_SET_OD, OP_MOVI, OP_SHOUT, OP_SHIN, OP_SAMPLE, OP_OUTREG};
    }
    cp_cls: coverpoint c_dcls {
      bins zero   = {DATA_00};
      bins allone = {DATA_FF};
      bins pat55  = {DATA_55};
      bins pataa  = {DATA_AA};
      bins onehot = {DATA_ONEHOT};
      bins other  = {DATA_OTHER};
    }
    cx_op_data: cross cp_op, cp_cls;
  endgroup

  covergroup cg_wait;
    cp_n: coverpoint c_wait_n {
      bins b1       = {24'd1};
      bins b2       = {24'd2};
      bins b3_15    = {[24'd3:24'd15]};
      bins b16_255  = {[24'd16:24'd255]};
      bins b256_65k = {[24'd256:24'd65535]};
      bins b65k_max = {[24'd65536:24'hFFFFFE]};
      bins bmax     = {24'hFFFFFF};
    }
  endgroup

  covergroup cg_waitpin;
    cp_pin: coverpoint c_pin { bins p[] = {[0:7]}; }
    cp_val: coverpoint c_val { bins v0 = {0}; bins v1 = {1}; }
    cp_out: coverpoint c_wp_outcome {
      bins first    = {0};
      bins mid      = {1};
      bins final_ok = {2};
      bins timeout  = {3};
      bins to1_pass = {4};
      bins to1_fail = {5};
    }
    cx_wp: cross cp_pin, cp_val, cp_out;
  endgroup

  covergroup cg_flow;
    cp_op: coverpoint c_op { bins br[] = {OP_DJNZ, OP_JMP, OP_BR_PIN}; }
    cp_dj: coverpoint c_djnz_cls { bins r0 = {0}; bins r1 = {1}; bins rgt1 = {2}; }
    cp_tk: coverpoint c_taken { bins nt = {0}; bins tk = {1}; }
    cp_pc: coverpoint c_pc { bins p0 = {0}; bins pmid = {[1:62]}; bins p63 = {63}; }
    cp_tg: coverpoint c_target { bins t0 = {0}; bins tmid = {[1:62]}; bins t63 = {63}; }
    cp_jmp_dir: coverpoint {c_is_fwd, c_is_bwd, c_is_self} {
      bins fwd  = {3'b100};
      bins bwd  = {3'b010};
      bins self = {3'b001};
    }
    cx_br_out: cross cp_op, cp_tk {
      // JMP is unconditional (always taken)
      ignore_bins jmp_nt = binsof(cp_op) intersect {OP_JMP} && binsof(cp_tk) intersect {0};
    }
  endgroup

  covergroup cg_illegal;
    cp_op:  coverpoint c_op { bins all_ops[] = {[0:15]}; }
    cp_bit: coverpoint c_ill_bit {
      bins rsv_bits[] = {[0:27]};
      bins wait_zero  = {28};
      bins wp_to_zero = {29};
    }
  endgroup

  covergroup cg_fault;
    cp_code: coverpoint c_fault_code {
      bins invalid  = {FLT_INVALID};
      bins illegal  = {FLT_ILLEGAL};
      bins timeout  = {FLT_TIMEOUT};
      bins abort_f  = {FLT_ABORT};
      bins overflow = {FLT_OVERFLOW};
      bins trap     = {[8'h80:8'hFF]};
    }
    cp_trap: coverpoint c_trap_cls {
      bins t0 = {0}; bins t1 = {1}; bins t127 = {2}; bins tother = {3};
    }
    cp_coll: coverpoint c_abort_coll {
      bins halt = {1}; bins trap = {2}; bins timeout = {3}; bins overflow = {4};
    }
  endgroup

  covergroup cg_pc63;
    cp_op:  coverpoint c_op { bins all_ops[] = {[0:15]}; }
    cp_cls: coverpoint c_pc63_cls {
      bins halt       = {0};
      bins trap       = {1};
      bins taken      = {2};
      bins fall_nonbr = {3};
      bins djnz_nt    = {4};
      bins br_nt      = {5};
    }
  endgroup

  covergroup cg_gpio;
    cp_pin:  coverpoint c_gpio_pin  { bins p[] = {[0:7]}; }
    cp_mode: coverpoint c_gpio_mode {
      bins in_hi = {0}; bins pp0 = {1}; bins pp1 = {2}; bins od_low = {3}; bins od_rel = {4};
    }
    cp_safe:   coverpoint c_safe_od   { bins yes = {1}; }
    cp_unsafe: coverpoint c_unsafe_od { bins yes = {1}; }
    cp_mempty: coverpoint c_mask_empty { bins yes = {1}; }
    cp_mfull:  coverpoint c_mask_full  { bins yes = {1}; }
    cx_pin_mode: cross cp_pin, cp_mode;
  endgroup

  covergroup cg_state;
    cp_st: coverpoint c_state {
      bins idle = {0}; bins run = {1}; bins wait_cyc = {2};
      bins wait_pin = {3}; bins done = {4}; bins fault = {5};
    }
    cp_ev: coverpoint c_event {
      bins abort_e = {1}; bins rst_e = {2}; bins ena0_e = {3}; bins start_e = {4};
    }
    cx_st_ev: cross cp_st, cp_ev {
      // Host rejects START while engine is active (tracked in cg_host_cmd)
      ignore_bins start_while_busy =
        binsof(cp_st) intersect {1, 2, 3} && binsof(cp_ev) intersect {4};
    }
  endgroup

  covergroup cg_host_cmd;
    cp_cmd: coverpoint c_hcmd {
      bins wr_ins  = {CMD_WRITE_INS};
      bins wr_reg  = {CMD_WRITE_REG};
      bins rd_reg  = {CMD_READ_REG};
      bins status  = {CMD_STATUS};
      bins start_c = {CMD_START};
      bins abort_c = {CMD_ABORT};
      bins clear_c = {CMD_CLEAR};
      bins inval_c = {CMD_INVAL};
      bins unknown = default;
    }
    cp_bs:  coverpoint c_hb_start { bins idle = {0}; bins busy = {1}; }
    cp_be:  coverpoint c_hb_end   { bins idle = {0}; bins busy = {1}; }
    cp_acc: coverpoint c_hacc     { bins rej = {0}; bins acc = {1}; }
    cx_cmd_busy: cross cp_cmd, cp_bs, cp_be {
      // Single host: engine cannot become busy during a frame that started idle
      // (START only sets busy after CS rises, on commit edge)
      ignore_bins idle_to_busy = binsof(cp_bs) intersect {0} && binsof(cp_be) intersect {1};
      // Busy-to-idle mid-frame can happen if a program finishes during a frame;
      // keep those bins reachable only for long/status/abort frames as exercised.
    }
  endgroup

  covergroup cg_host_len;
    cp_len: coverpoint c_hlen {
      bins l0    = {0};
      bins l1_7  = {[1:7]};
      bins l8    = {8};
      bins l16   = {16};
      bins l24   = {24};
      bins l32   = {32};
      bins l47   = {47};
      bins l48   = {48};
      bins l49   = {49};
      bins l50p  = {[50:128]};
      bins other = default;
    }
    cp_cmd: coverpoint c_hcmd {
      bins known[] = {CMD_WRITE_INS, CMD_WRITE_REG, CMD_READ_REG, CMD_STATUS,
                      CMD_START, CMD_ABORT, CMD_CLEAR, CMD_INVAL};
    }
    cp_cls: coverpoint c_hlen_cls { bins short_l = {0}; bins exact_l = {1}; bins long_l = {2}; }
    cx_cmd_len: cross cp_cmd, cp_cls;
  endgroup

  covergroup cg_host_addr;
    cp_ins_a: coverpoint c_haddr {
      bins a0 = {0}; bins amid = {[1:62]}; bins a63 = {63}; bins aoob = {[64:255]};
    }
    cp_reg_a: coverpoint c_haddr {
      bins r_ok[] = {[0:7]}; bins r_oob = {[8:255]};
    }
    cp_start_v: coverpoint c_hacc { bins invalid = {0}; bins valid = {1}; }
  endgroup

  covergroup cg_phase;
    cp_cs:  coverpoint c_cs_phase  { bins b[8] = {[0:49]}; }
    cp_sck: coverpoint c_sck_phase { bins b[8] = {[0:49]}; }
  endgroup

  covergroup cg_reset;
    cp_src: coverpoint c_rst_src { bins rst_n = {0}; bins ena = {1}; }
    cp_act: coverpoint c_rst_act {
      bins idle = {0}; bins frame = {1}; bins run = {2};
      bins wait_s = {3}; bins miso = {4}; bins proto = {5};
    }
    cx_rst: cross cp_src, cp_act;
  endgroup

  covergroup cg_reload;
    cp_evt: coverpoint c_reload_evt {
      bins inv_load = {0}; bins partial = {1}; bins restart = {2}; bins prot_ab = {3};
    }
  endgroup

  covergroup cg_protocol;
    cp_id:  coverpoint c_proto_id  {
      bins uart_tx = {0}; bins uart_rx = {1}; bins spi = {2};
      bins i2c_wr  = {3}; bins i2c_rd  = {4};
    }
    cp_spd: coverpoint c_proto_spd { bins slow = {0}; bins fast = {1}; }
    cp_sub: coverpoint c_proto_sub { bins s[] = {[0:5]}; }
  endgroup

  function new(string name = "pf_coverage", uvm_component parent = null);
    super.new(name, parent);
    host_imp   = new("host_imp", this);
    cg_instr   = new();
    cg_data    = new();
    cg_wait    = new();
    cg_waitpin = new();
    cg_flow    = new();
    cg_illegal = new();
    cg_fault   = new();
    cg_pc63    = new();
    cg_gpio    = new();
    cg_state   = new();
    cg_host_cmd= new();
    cg_host_len= new();
    cg_host_addr=new();
    cg_phase   = new();
    cg_reset   = new();
    cg_reload  = new();
    cg_protocol= new();
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual pf_probe_if)::get(this, "", "probe_vif", probe_vif))
      `uvm_fatal("NO_VIF", "pf_coverage missing probe_vif")
  endfunction

  function void write(pf_host_item tr);
    int exp_l = expected_cmd_len(tr.obs_cmd);
    c_hcmd     = tr.obs_cmd;
    c_haddr    = tr.obs_addr;
    c_hb_start = tr.busy_at_start;
    c_hb_end   = tr.busy_at_end;
    c_hlen     = tr.bit_len;
    c_hacc     = (exp_l > 0) && (tr.bit_len == exp_l) &&
                 (!tr.busy_at_start || tr.obs_cmd == CMD_STATUS || tr.obs_cmd == CMD_ABORT);
    if (exp_l > 0) begin
      if (tr.bit_len < exp_l)       c_hlen_cls = 0;
      else if (tr.bit_len == exp_l) c_hlen_cls = 1;
      else                          c_hlen_cls = 2;
    end else begin
      c_hlen_cls = 0;
    end
    cg_host_len.sample();
    cg_host_cmd.sample();
    if (tr.obs_cmd inside {CMD_WRITE_INS, CMD_WRITE_REG, CMD_READ_REG, CMD_START})
      cg_host_addr.sample();
    if (tr.obs_cs_phase_ns >= 0) begin
      c_cs_phase  = tr.obs_cs_phase_ns;
      c_sck_phase = (tr.obs_sck_phase_ns >= 0) ? tr.obs_sck_phase_ns : tr.obs_cs_phase_ns;
      cg_phase.sample();
    end
  endfunction

  function void sample_reload(int evt);
    c_reload_evt = evt;
    cg_reload.sample();
  endfunction

  function void sample_protocol(int id, int spd, int sub);
    c_proto_id  = id;
    c_proto_spd = spd;
    c_proto_sub = sub;
    cg_protocol.sample();
  endfunction

  virtual task run_phase(uvm_phase phase);
    int wp_samples = 0;
    logic [5:0] prev_wp_pc = 6'd0;
    bit prev_wp_active = 1'b0;
    logic [7:0] prev_code = 8'd0;
    logic [7:0] rval;

    forever begin
      @(posedge probe_vif.clk);

      // Reset / ena sampling
      if (!probe_vif.rst_n || !probe_vif.ena) begin
        c_rst_src = !probe_vif.rst_n ? 0 : 1;
        if (proto_active)             c_rst_act = 5;
        else if (probe_vif.uo_out[0]) c_rst_act = 4;
        else if (probe_vif.host_active) c_rst_act = 1;
        else if (probe_vif.waiting)   c_rst_act = 3;
        else if (probe_vif.busy)      c_rst_act = 2;
        else                          c_rst_act = 0;
        cg_reset.sample();
        c_event = !probe_vif.rst_n ? 2 : 3;
        cg_state.sample();
        prev_wp_active = 1'b0;
        continue;
      end

      // State transitions
      c_state = int'(probe_vif.get_state());
      if (probe_vif.aborting)   c_event = 1;
      else if (probe_vif.start) c_event = 4;
      else                      c_event = 0;
      cg_state.sample();

      // Fault sampling
      if (probe_vif.release_pins && probe_vif.reason != FLT_OK) begin
        c_fault_code = probe_vif.reason;
        c_op         = probe_vif.op;
        if (probe_vif.reason[7]) begin
          if (probe_vif.reason[6:0] == 7'd0)        c_trap_cls = 0;
          else if (probe_vif.reason[6:0] == 7'd1)   c_trap_cls = 1;
          else if (probe_vif.reason[6:0] == 7'd127) c_trap_cls = 2;
          else                                      c_trap_cls = 3;
        end
        c_abort_coll = 0;
        if (probe_vif.aborting && probe_vif.busy && probe_vif.loaded) begin
          if (probe_vif.op == OP_HALT)                                              c_abort_coll = 1;
          else if (probe_vif.op == OP_TRAP)                                         c_abort_coll = 2;
          else if (probe_vif.op == OP_WAIT_PIN && probe_vif.left == 24'd1)          c_abort_coll = 3;
          else if (probe_vif.pc == 6'd63 && !probe_vif.taken && !probe_vif.waiting) c_abort_coll = 4;
        end
        cg_fault.sample();
      end

      // Illegal bit walking-1 sampling
      if (probe_vif.busy && probe_vif.loaded && probe_vif.illegal) begin
        c_op = probe_vif.op;
        if (probe_vif.op == OP_WAIT && probe_vif.ins[23:0] == 24'd0) begin
          c_ill_bit = 28; cg_illegal.sample();
        end else if (probe_vif.op == OP_WAIT_PIN && probe_vif.ins[23:0] == 24'd0) begin
          c_ill_bit = 29; cg_illegal.sample();
        end else begin
          for (int b = 0; b < 28; b++) begin
            if (probe_vif.ins[b]) begin
              c_ill_bit = b; cg_illegal.sample();
            end
          end
        end
      end

      // Safe / unsafe SET_OD & mask coverage
      if (probe_vif.busy && probe_vif.loaded && probe_vif.op == OP_SET_OD) begin
        c_safe_od    = !probe_vif.unsafe_mode;
        c_unsafe_od  = probe_vif.unsafe_mode;
        c_mask_empty = (probe_vif.ins[15:8] == 8'h00);
        c_mask_full  = (probe_vif.ins[15:8] == 8'hFF);
        cg_gpio.sample();
      end

      // Retired instruction coverage
      if (probe_vif.busy && probe_vif.loaded && !probe_vif.illegal && !probe_vif.unsafe_mode && !probe_vif.waiting) begin
        c_op  = probe_vif.op;
        c_r   = probe_vif.r;
        c_pin = (probe_vif.op inside {OP_SHOUT, OP_SHIN}) ? probe_vif.ins[24:22] : probe_vif.ins[27:25];
        c_dir = probe_vif.ins[21];
        c_val = probe_vif.ins[24];
        cg_instr.sample();

        rval = probe_vif.get_rf(probe_vif.r);
        case (probe_vif.op)
          OP_SET_OUT, OP_SET_OE, OP_SET_OD: begin
            c_dcls = classify_byte(probe_vif.ins[15:8]); cg_data.sample();
            c_dcls = classify_byte(probe_vif.ins[7:0]);  cg_data.sample();
          end
          OP_MOVI, OP_OUTREG: begin
            c_dcls = classify_byte(probe_vif.ins[7:0]);  cg_data.sample();
          end
          OP_SHOUT, OP_SHIN, OP_SAMPLE: begin
            c_dcls = classify_byte(rval);                cg_data.sample();
          end
          OP_WAIT: begin
            c_wait_n = probe_vif.ins[23:0];
            cg_wait.sample();
          end
          default: ;
        endcase

        // Branch / flow coverage
        if (probe_vif.op inside {OP_DJNZ, OP_JMP, OP_BR_PIN}) begin
          c_pc     = probe_vif.pc;
          c_target = probe_vif.ins[5:0];
          c_taken  = probe_vif.taken;
          c_is_fwd = (c_target > c_pc);
          c_is_bwd = (c_target < c_pc);
          c_is_self= (c_target == c_pc);
          if (rval == 8'd0)      c_djnz_cls = 0;
          else if (rval == 8'd1) c_djnz_cls = 1;
          else                   c_djnz_cls = 2;
          cg_flow.sample();
        end

        // PC == 63 coverage
        if (probe_vif.pc == 6'd63) begin
          if (probe_vif.op == OP_HALT)                         c_pc63_cls = 0;
          else if (probe_vif.op == OP_TRAP)                    c_pc63_cls = 1;
          else if (probe_vif.taken)                            c_pc63_cls = 2;
          else if (probe_vif.op == OP_DJNZ)                    c_pc63_cls = 4;
          else if (probe_vif.op == OP_BR_PIN)                  c_pc63_cls = 5;
          else                                                 c_pc63_cls = 3;
          cg_pc63.sample();
        end
      end

      // WAIT_PIN outcome coverage
      if (probe_vif.busy && probe_vif.loaded && !probe_vif.illegal && probe_vif.op == OP_WAIT_PIN) begin
        if (!prev_wp_active || probe_vif.pc != prev_wp_pc) wp_samples = 1;
        else                                               wp_samples++;
        prev_wp_active = probe_vif.waiting;
        prev_wp_pc     = probe_vif.pc;
        c_pin = probe_vif.ins[27:25];
        c_val = probe_vif.ins[24];
        if (!probe_vif.waiting) begin
          if (probe_vif.ins[23:0] == 24'd1)         c_wp_outcome = 4;
          else if (wp_samples == 1)                 c_wp_outcome = 0;
          else if (probe_vif.left == 24'd1)         c_wp_outcome = 2;
          else                                      c_wp_outcome = 1;
          cg_waitpin.sample();
          prev_wp_active = 1'b0;
        end else if (probe_vif.reason == FLT_TIMEOUT) begin
          c_wp_outcome = (probe_vif.ins[23:0] == 24'd1) ? 5 : 3;
          cg_waitpin.sample();
          prev_wp_active = 1'b0;
        end
      end else begin
        prev_wp_active = 1'b0;
      end

      // Per-pin GPIO mode sampling
      for (int p = 0; p < 8; p++) begin
        c_gpio_pin = p;
        if (!probe_vif.oe[p])        c_gpio_mode = 0;
        else if (!probe_vif.od[p])   c_gpio_mode = probe_vif.dout[p] ? 2 : 1;
        else                         c_gpio_mode = probe_vif.dout[p] ? 4 : 3;
        cg_gpio.sample();
      end
      prev_code = probe_vif.code;
    end
  endtask
endclass

`endif
