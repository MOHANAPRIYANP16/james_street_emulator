`default_nettype wire
// ============================================================================
// pf_host_item.svh - Host SPI frame transaction item
// ============================================================================
`ifndef PF_HOST_ITEM_SVH
`define PF_HOST_ITEM_SVH

class pf_host_item extends uvm_sequence_item;
  rand bit [63:0] tx_bits;       // MSB-aligned in [bit_len-1:0]
  rand int        bit_len;       // Supports 0..64 (0 = CS glitch, 49..64 = overlong)
  rand int        sck_half_ns;   // >= 500 ns for legal <= 1 MHz SPI
  rand int        cs_setup_ns;   // >= 200 ns
  rand int        cs_hold_ns;    // >= 200 ns
  rand int        cs_gap_ns;     // >= 200 ns
  rand int        phase_ns;      // 0..49 ns offset relative to negedge clk
  rand bit        wait_commit;   // Wait >=3 clk after CS rises

  // Observed / monitored fields
  bit [63:0]      rx_bits;
  bit [7:0]       obs_cmd;
  bit [7:0]       obs_addr;
  bit             busy_at_start;
  bit             busy_at_end;
  bit             accepted;
  int             obs_cs_phase_ns;
  int             obs_sck_phase_ns;

  constraint c_defaults {
    soft bit_len inside {[0:64]};
    soft sck_half_ns == 500;
    soft cs_setup_ns == 200;
    soft cs_hold_ns  == 200;
    soft cs_gap_ns   == 200;
    // Avoid exact rising edge coincidence (negedge + 25 ns = posedge)
    soft phase_ns inside {[0:23], [27:49]};
    soft wait_commit == 1'b1;
  }

  `uvm_object_utils_begin(pf_host_item)
    `uvm_field_int(tx_bits,          UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(bit_len,          UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(sck_half_ns,      UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(cs_setup_ns,      UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(cs_hold_ns,       UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(cs_gap_ns,        UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(phase_ns,         UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(wait_commit,      UVM_ALL_ON)
    `uvm_field_int(rx_bits,          UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(obs_cmd,          UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(obs_addr,         UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(busy_at_start,    UVM_ALL_ON)
    `uvm_field_int(busy_at_end,      UVM_ALL_ON)
    `uvm_field_int(accepted,         UVM_ALL_ON)
    `uvm_field_int(obs_cs_phase_ns,  UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(obs_sck_phase_ns, UVM_ALL_ON | UVM_DEC)
  `uvm_object_utils_end

  function new(string name = "pf_host_item");
    super.new(name);
  endfunction

  function automatic void set_frame_bytes(input logic [7:0] b[], input int len_bits = -1);
    tx_bits = 64'd0;
    foreach (b[i]) begin
      tx_bits = (tx_bits << 8) | b[i];
    end
    bit_len = (len_bits >= 0) ? len_bits : (b.size() * 8);
  endfunction

  function automatic logic [7:0] get_rx_flags();
    return rx_bits[23:16];
  endfunction

  function automatic logic [7:0] get_rx_code();
    return rx_bits[15:8];
  endfunction

  function automatic logic [5:0] get_rx_pc();
    return rx_bits[5:0];
  endfunction

  function automatic logic [7:0] get_rx_reg();
    return rx_bits[7:0];
  endfunction
endclass

`endif
