`default_nettype wire
// ============================================================================
// pf_rst_item.svh - Reset (rst_n) and Enable (ena) pulse transaction item
// ============================================================================
`ifndef PF_RST_ITEM_SVH
`define PF_RST_ITEM_SVH

typedef enum int {
  RST_BOTH_DEASSERT = 0,
  RST_N_PULSE       = 1,
  ENA_LOW_PULSE     = 2,
  BOTH_LOW_PULSE    = 3
} pf_rst_kind_e;

class pf_rst_item extends uvm_sequence_item;
  rand pf_rst_kind_e kind;
  rand int           hold_clks;
  rand int           delay_clks;

  constraint c_def {
    soft hold_clks inside {[2:10]};
    soft delay_clks inside {[0:5]};
  }

  `uvm_object_utils_begin(pf_rst_item)
    `uvm_field_enum(pf_rst_kind_e, kind, UVM_ALL_ON)
    `uvm_field_int(hold_clks,  UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(delay_clks, UVM_ALL_ON | UVM_DEC)
  `uvm_object_utils_end

  function new(string name = "pf_rst_item");
    super.new(name);
  endfunction
endclass

`endif
