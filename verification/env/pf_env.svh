`default_nettype wire
// ============================================================================
// pf_env.svh - Top-level UVM verification environment
// ============================================================================
`ifndef PF_ENV_SVH
`define PF_ENV_SVH

class pf_env extends uvm_env;
  `uvm_component_utils(pf_env)

  pf_host_agent        host_agt;
  pf_gpio_agent        gpio_agt;
  pf_rst_agent         rst_agt;
  pf_scoreboard        sb;
  pf_coverage          cov;
  pf_virtual_sequencer vseqr;
  virtual pf_probe_if  probe_vif;

  function new(string name = "pf_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual pf_probe_if)::get(this, "", "probe_vif", probe_vif))
      `uvm_fatal("NO_VIF", "pf_env missing probe_vif")

    host_agt = pf_host_agent::type_id::create("host_agt", this);
    gpio_agt = pf_gpio_agent::type_id::create("gpio_agt", this);
    rst_agt  = pf_rst_agent::type_id::create("rst_agt", this);
    sb       = pf_scoreboard::type_id::create("sb", this);
    cov      = pf_coverage::type_id::create("cov", this);
    vseqr    = pf_virtual_sequencer::type_id::create("vseqr", this);
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    host_agt.ap.connect(cov.host_imp);
    vseqr.host_seqr = host_agt.seqr;
    vseqr.gpio_seqr = gpio_agt.seqr;
    vseqr.rst_seqr  = rst_agt.seqr;
    vseqr.probe_vif = probe_vif;
    vseqr.cov       = cov;
  endfunction
endclass

`endif
