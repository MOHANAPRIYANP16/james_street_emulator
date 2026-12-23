`default_nettype wire
// ============================================================================
// pf_rst_agent.svh - Reset / ena agent (cfg, sequencer, driver, monitor)
// ============================================================================
`ifndef PF_RST_AGENT_SVH
`define PF_RST_AGENT_SVH

class pf_rst_cfg extends uvm_object;
  virtual rst_if vif;
  uvm_active_passive_enum is_active = UVM_ACTIVE;

  `uvm_object_utils(pf_rst_cfg)
  function new(string name = "pf_rst_cfg");
    super.new(name);
  endfunction
endclass

typedef uvm_sequencer#(pf_rst_item) pf_rst_sequencer;

class pf_rst_driver extends uvm_driver#(pf_rst_item);
  `uvm_component_utils(pf_rst_driver)

  virtual rst_if vif;
  pf_rst_cfg cfg;

  function new(string name = "pf_rst_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_rst_cfg)::get(this, "", "cfg", cfg)) begin
      if (!uvm_config_db#(virtual rst_if)::get(this, "", "rst_vif", vif))
        `uvm_fatal("NO_VIF", "pf_rst_driver missing rst_vif")
    end else begin
      vif = cfg.vif;
    end
  endfunction

  virtual task run_phase(uvm_phase phase);
    pf_rst_item tr;
    vif.rst_n <= 1'b0;
    vif.ena   <= 1'b1;
    forever begin
      seq_item_port.get_next_item(tr);
      if (tr.delay_clks > 0) repeat (tr.delay_clks) @(negedge vif.clk);
      case (tr.kind)
        RST_N_PULSE: begin
          vif.rst_n <= 1'b0;
          vif.ena   <= 1'b1;
          repeat (tr.hold_clks) @(negedge vif.clk);
          vif.rst_n <= 1'b1;
        end
        ENA_LOW_PULSE: begin
          vif.ena   <= 1'b0;
          vif.rst_n <= 1'b1;
          repeat (tr.hold_clks) @(negedge vif.clk);
          vif.ena   <= 1'b1;
        end
        BOTH_LOW_PULSE: begin
          vif.rst_n <= 1'b0;
          vif.ena   <= 1'b0;
          repeat (tr.hold_clks) @(negedge vif.clk);
          vif.rst_n <= 1'b1;
          vif.ena   <= 1'b1;
        end
        default: begin
          vif.rst_n <= 1'b1;
          vif.ena   <= 1'b1;
        end
      endcase
      repeat (2) @(negedge vif.clk);
      seq_item_port.item_done();
    end
  endtask
endclass

class pf_rst_monitor extends uvm_monitor;
  `uvm_component_utils(pf_rst_monitor)

  virtual rst_if vif;
  pf_rst_cfg cfg;
  uvm_analysis_port#(pf_rst_item) ap;

  function new(string name = "pf_rst_monitor", uvm_component parent = null);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_rst_cfg)::get(this, "", "cfg", cfg)) begin
      if (!uvm_config_db#(virtual rst_if)::get(this, "", "rst_vif", vif))
        `uvm_fatal("NO_VIF", "pf_rst_monitor missing rst_vif")
    end else begin
      vif = cfg.vif;
    end
  endfunction

  virtual task run_phase(uvm_phase phase);
    logic prev_rst = 1'b1, prev_ena = 1'b1;
    pf_rst_item tr;
    forever begin
      @(posedge vif.clk);
      if (vif.rst_n !== prev_rst || vif.ena !== prev_ena) begin
        if (!vif.rst_n || !vif.ena) begin
          tr = pf_rst_item::type_id::create("mon_rst");
          if (!vif.rst_n && !vif.ena) tr.kind = BOTH_LOW_PULSE;
          else if (!vif.rst_n)        tr.kind = RST_N_PULSE;
          else                        tr.kind = ENA_LOW_PULSE;
          ap.write(tr);
        end
        prev_rst = vif.rst_n;
        prev_ena = vif.ena;
      end
    end
  endtask
endclass

class pf_rst_agent extends uvm_agent;
  `uvm_component_utils(pf_rst_agent)

  pf_rst_cfg       cfg;
  pf_rst_sequencer seqr;
  pf_rst_driver    drv;
  pf_rst_monitor   mon;
  uvm_analysis_port#(pf_rst_item) ap;

  function new(string name = "pf_rst_agent", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_rst_cfg)::get(this, "", "cfg", cfg)) begin
      cfg = pf_rst_cfg::type_id::create("cfg");
      if (!uvm_config_db#(virtual rst_if)::get(this, "", "rst_vif", cfg.vif))
        `uvm_fatal("NO_VIF", "pf_rst_agent missing rst_vif")
    end
    uvm_config_db#(pf_rst_cfg)::set(this, "*", "cfg", cfg);
    mon = pf_rst_monitor::type_id::create("mon", this);
    if (cfg.is_active == UVM_ACTIVE) begin
      seqr = pf_rst_sequencer::type_id::create("seqr", this);
      drv  = pf_rst_driver::type_id::create("drv", this);
    end
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    ap = mon.ap;
    if (cfg.is_active == UVM_ACTIVE) begin
      drv.seq_item_port.connect(seqr.seq_item_export);
    end
  endfunction
endclass

`endif
