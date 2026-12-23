`default_nettype wire
// ============================================================================
// pf_virtual_sequencer.svh - Coordinates host, GPIO, and reset sequencers
// ============================================================================
`ifndef PF_VIRTUAL_SEQUENCER_SVH
`define PF_VIRTUAL_SEQUENCER_SVH

class pf_virtual_sequencer extends uvm_sequencer;
  `uvm_component_utils(pf_virtual_sequencer)

  pf_host_sequencer host_seqr;
  pf_gpio_sequencer gpio_seqr;
  pf_rst_sequencer  rst_seqr;
  virtual pf_probe_if probe_vif;
  pf_coverage       cov;

  function new(string name = "pf_virtual_sequencer", uvm_component parent = null);
    super.new(name, parent);
  endfunction
endclass

`endif
