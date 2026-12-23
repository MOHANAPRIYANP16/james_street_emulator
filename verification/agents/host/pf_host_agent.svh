`default_nettype wire
// ============================================================================
// pf_host_agent.svh - Host SPI Mode-0 agent (cfg, sequencer, driver, monitor)
// ============================================================================
`ifndef PF_HOST_AGENT_SVH
`define PF_HOST_AGENT_SVH

class pf_host_cfg extends uvm_object;
  virtual host_spi_if vif;
  uvm_active_passive_enum is_active = UVM_ACTIVE;
  bit check_miso_masked = 1'b1;

  `uvm_object_utils(pf_host_cfg)
  function new(string name = "pf_host_cfg");
    super.new(name);
  endfunction
endclass

typedef uvm_sequencer#(pf_host_item) pf_host_sequencer;

class pf_host_driver extends uvm_driver#(pf_host_item);
  `uvm_component_utils(pf_host_driver)

  virtual host_spi_if vif;
  pf_host_cfg cfg;

  function new(string name = "pf_host_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_host_cfg)::get(this, "", "cfg", cfg)) begin
      if (!uvm_config_db#(virtual host_spi_if)::get(this, "", "host_vif", vif))
        `uvm_fatal("NO_VIF", "pf_host_driver missing host_vif")
    end else begin
      vif = cfg.vif;
    end
  endfunction

  virtual task run_phase(uvm_phase phase);
    pf_host_item tr;
    vif.sck    <= 1'b0;
    vif.mosi   <= 1'b0;
    vif.cs_n   <= 1'b1;
    vif.ui_rsv <= 5'b0;

    forever begin
      seq_item_port.get_next_item(tr);
      drive_frame(tr);
      seq_item_port.item_done();
    end
  endtask

  virtual task drive_frame(pf_host_item tr);
    bit [63:0] rx = 64'd0;
    int b;
    int sck_h = (tr.sck_half_ns > 0) ? tr.sck_half_ns : 500;
    int cs_su = (tr.cs_setup_ns >= 0) ? tr.cs_setup_ns : 200;
    int cs_hd = (tr.cs_hold_ns >= 0) ? tr.cs_hold_ns : 200;
    int cs_gp = (tr.cs_gap_ns >= 0) ? tr.cs_gap_ns : 200;

    // Align to clock edge + requested phase offset
    @(negedge vif.clk);
    #(tr.phase_ns * 1ns);

    // Assert CS_N low
    vif.sck  <= 1'b0;
    vif.mosi <= 1'b0;
    vif.cs_n <= 1'b0;

    if (tr.bit_len <= 0) begin
      // CS glitch frame (0 bits)
      #(cs_su * 1ns);
    end else begin
      for (b = tr.bit_len - 1; b >= 0; b--) begin
        vif.mosi <= tr.tx_bits[b];
        if (b == tr.bit_len - 1) #(cs_su * 1ns);
        else                     #(sck_h * 1ns);
        vif.sck <= 1'b1;
        #1ns;
        rx = {rx[62:0], vif.uo_out[0]};
        #((sck_h - 1) * 1ns);
        vif.sck <= 1'b0;
      end
      #(cs_hd * 1ns);
    end

    // Deassert CS_N
    vif.cs_n <= 1'b1;
    vif.mosi <= 1'b0;
    vif.sck  <= 1'b0;

    tr.rx_bits = rx;

    if (tr.wait_commit) begin
      repeat (3) begin
        @(negedge vif.clk);
        #1ns;
      end
      if (cfg != null && cfg.check_miso_masked && vif.uo_out[0] !== 1'b0) begin
        `uvm_error("HOST_MISO", $sformatf("MISO=%0b while CS_N high after frame", vif.uo_out[0]))
      end
    end
    if (cs_gp > 0) #(cs_gp * 1ns);
  endtask
endclass

class pf_host_monitor extends uvm_monitor;
  `uvm_component_utils(pf_host_monitor)

  virtual host_spi_if vif;
  pf_host_cfg cfg;
  uvm_analysis_port#(pf_host_item) ap;

  time last_posedge_t;

  function new(string name = "pf_host_monitor", uvm_component parent = null);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_host_cfg)::get(this, "", "cfg", cfg)) begin
      if (!uvm_config_db#(virtual host_spi_if)::get(this, "", "host_vif", vif))
        `uvm_fatal("NO_VIF", "pf_host_monitor missing host_vif")
    end else begin
      vif = cfg.vif;
    end
  endfunction

  virtual task run_phase(uvm_phase phase);
    fork
      forever begin
        @(posedge vif.clk);
        last_posedge_t = $time;
      end
      monitor_frames();
    join
  endtask

  virtual task monitor_frames();
    pf_host_item tr;
    bit [63:0] tx_sh, rx_sh;
    int        cnt;
    bit        first_sck;
    int        cs_off, sck_off;

    forever begin
      @(negedge vif.cs_n);
      tx_sh     = 64'd0;
      rx_sh     = 64'd0;
      cnt       = 0;
      first_sck = 1'b1;
      cs_off    = int'($time - last_posedge_t) % 50;
      sck_off   = -1;

      tr = pf_host_item::type_id::create("mon_host_item");
      tr.busy_at_start   = vif.uo_out[2];
      tr.obs_cs_phase_ns = cs_off;

      // Capture MOSI/MISO on rising SCK until CS_N rises
      fork
        begin : samp_loop
          forever begin
            @(posedge vif.sck);
            if (first_sck) begin
              sck_off   = int'($time - last_posedge_t) % 50;
              first_sck = 1'b0;
            end
            tx_sh = {tx_sh[62:0], vif.mosi};
            rx_sh = {rx_sh[62:0], vif.uo_out[0]};
            cnt++;
            if (cnt == 8)  tr.obs_cmd  = tx_sh[7:0];
            if (cnt == 16) tr.obs_addr = tx_sh[7:0];
          end
        end
        begin : wait_cs_hi
          @(posedge vif.cs_n);
        end
      join_any
      disable fork;

      tr.tx_bits          = tx_sh;
      tr.rx_bits          = rx_sh;
      tr.bit_len          = cnt;
      tr.obs_sck_phase_ns = sck_off;
      tr.busy_at_end      = vif.uo_out[2];
      if (cnt < 8)  tr.obs_cmd  = 8'hFF;
      if (cnt < 16) tr.obs_addr = 8'hFF;

      ap.write(tr);
    end
  endtask
endclass

class pf_host_agent extends uvm_agent;
  `uvm_component_utils(pf_host_agent)

  pf_host_cfg       cfg;
  pf_host_sequencer seqr;
  pf_host_driver    drv;
  pf_host_monitor   mon;
  uvm_analysis_port#(pf_host_item) ap;

  function new(string name = "pf_host_agent", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_host_cfg)::get(this, "", "cfg", cfg)) begin
      cfg = pf_host_cfg::type_id::create("cfg");
      if (!uvm_config_db#(virtual host_spi_if)::get(this, "", "host_vif", cfg.vif))
        `uvm_fatal("NO_VIF", "pf_host_agent missing host_vif")
    end
    uvm_config_db#(pf_host_cfg)::set(this, "*", "cfg", cfg);
    mon = pf_host_monitor::type_id::create("mon", this);
    if (cfg.is_active == UVM_ACTIVE) begin
      seqr = pf_host_sequencer::type_id::create("seqr", this);
      drv  = pf_host_driver::type_id::create("drv", this);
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
