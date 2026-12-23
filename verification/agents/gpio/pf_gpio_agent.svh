`default_nettype wire
// ============================================================================
// pf_gpio_agent.svh - GPIO driver (personalities + wire-timing checks) & mon
// ============================================================================
`ifndef PF_GPIO_AGENT_SVH
`define PF_GPIO_AGENT_SVH

class pf_gpio_cfg extends uvm_object;
  virtual gpio_if vif;
  uvm_active_passive_enum is_active = UVM_ACTIVE;

  `uvm_object_utils(pf_gpio_cfg)
  function new(string name = "pf_gpio_cfg");
    super.new(name);
  endfunction
endclass

typedef uvm_sequencer#(pf_gpio_item) pf_gpio_sequencer;

class pf_gpio_driver extends uvm_driver#(pf_gpio_item);
  `uvm_component_utils(pf_gpio_driver)

  virtual gpio_if vif;
  pf_gpio_cfg cfg;

  function new(string name = "pf_gpio_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_gpio_cfg)::get(this, "", "cfg", cfg)) begin
      if (!uvm_config_db#(virtual gpio_if)::get(this, "", "gpio_vif", vif))
        `uvm_fatal("NO_VIF", "pf_gpio_driver missing gpio_vif")
    end else begin
      vif = cfg.vif;
    end
  endfunction

  task automatic tick();
    @(negedge vif.clk);
    #1ns;
  endtask

  virtual task run_phase(uvm_phase phase);
    pf_gpio_item tr;
    vif.ext_drv <= 8'hFF;
    forever begin
      seq_item_port.get_next_item(tr);
      tr.proto_ok = 1'b1;
      case (tr.mode)
        GPIO_IDLE:          vif.ext_drv <= 8'hFF;
        GPIO_CONST:         vif.ext_drv <= tr.const_val;
        GPIO_RANDOM:        drive_random(tr);
        GPIO_UART_RX_SRC:   drive_uart_rx(tr);
        GPIO_UART_TX_MON:   check_uart_tx(tr);
        GPIO_SPI_TARGET:    run_spi_target(tr);
        GPIO_I2C_TARGET:    run_i2c_target(tr);
        GPIO_I2C_STUCK_SCL: run_i2c_stuck_scl(tr);
        default:            vif.ext_drv <= 8'hFF;
      endcase
      seq_item_port.item_done();
    end
  endtask

  task automatic drive_random(pf_gpio_item tr);
    int left = tr.num_cycles;
    int hold;
    logic [7:0] val;
    while (left > 0) begin
      hold = $urandom_range(tr.rand_min_gap, tr.rand_max_gap);
      if (hold > left) hold = left;
      val = $urandom_range(0, 255);
      vif.ext_drv <= val;
      repeat (hold) tick();
      left -= hold;
    end
  endtask

  task automatic drive_uart_rx(pf_gpio_item tr);
    logic [9:0] bits = {!tr.framing_err, tr.rx_byte, 1'b0};
    repeat (11) tick();
    for (int i = 0; i < 10; i++) begin
      vif.ext_drv[1] <= bits[i];
      repeat (tr.bit_period) tick();
    end
    vif.ext_drv <= 8'hFF;
  endtask

  task automatic check_uart_tx(pf_gpio_item tr);
    logic [9:0] bits = {1'b1, tr.tx_byte, 1'b0};
    int period = tr.bit_period;
    wait (vif.uio_oe == 8'h01);
    if (vif.uio_out !== 8'h01) begin
      tr.proto_ok = 1'b0;
      `uvm_error("UART_TX", $sformatf("Expected idle high, got uio_out=%0h", vif.uio_out))
    end
    wait (vif.uio_out[0] == 1'b0);
    for (int i = 0; i < 10 * period; i++) begin
      tick();
      if (vif.uio_oe !== 8'h01 || vif.uio_out[0] !== bits[i / period]) begin
        tr.proto_ok = 1'b0;
        `uvm_error("UART_TX", $sformatf("Bit mismatch at tick=%0d expected=%0b got out=%0b oe=%0h",
                   i, bits[i / period], vif.uio_out[0], vif.uio_oe))
        break;
      end
    end
  endtask

  task automatic run_spi_target(pf_gpio_item tr);
    int h = tr.bit_period;
    wait (vif.uio_oe == 8'h0B);
    if (vif.uio_out !== 8'h08) begin
      tr.proto_ok = 1'b0;
      `uvm_error("SPI_TGT", $sformatf("Expected CS_N idle high (08), got %0h", vif.uio_out))
    end
    wait (!vif.uio_out[3]);
    tick();
    for (int i = 7; i >= 0; i--) begin
      vif.ext_drv[2] <= tr.rx_byte[i];
      for (int a = 1; a <= 2*h; a++) begin
        if (i != 7 || a != 1) tick();
        if (vif.uio_out[3] || vif.uio_oe !== 8'h0B ||
            vif.uio_out[0] !== ((a >= h && a < 2*h) ? 1'b1 : 1'b0)) begin
          tr.proto_ok = 1'b0;
          `uvm_error("SPI_TGT", $sformatf("Timing fail bit=%0d a=%0d out=%0h oe=%0h",
                     i, a, vif.uio_out, vif.uio_oe))
        end
        if (a >= 3 && vif.uio_out[1] !== tr.tx_byte[i]) begin
          tr.proto_ok = 1'b0;
          `uvm_error("SPI_TGT", $sformatf("MOSI mismatch bit=%0d exp=%0b got=%0b",
                     i, tr.tx_byte[i], vif.uio_out[1]))
        end
      end
    end
    while (!vif.uio_out[3]) begin
      tick();
      if (vif.uio_out[0]) begin
        tr.proto_ok = 1'b0;
        `uvm_error("SPI_TGT", "Extra SCK edge while CS_N low")
      end
    end
    vif.ext_drv <= 8'hFF;
  endtask

  task automatic run_i2c_target(pf_gpio_item tr);
    logic [7:0] addr_byte = {tr.i2c_addr, tr.i2c_is_read};
    int t_cnt = 0, last_t = 0, fall_t = 0, rise_t = 0, stopbit;
    logic [7:0] prev_bus;

    stopbit = (tr.i2c_reject == 9) ? 9 : 18;
    // Wait for START (SDA low while SCL high)
    wait (vif.bus[1:0] == 2'b01);
    tick(); t_cnt++;
    last_t = t_cnt;
    while (vif.bus[0]) begin
      tick(); t_cnt++;
      if ((vif.uio_out & vif.uio_oe) != 8'h00) begin
        tr.proto_ok = 1'b0;
        `uvm_error("I2C_OD", $sformatf("Open-drain driven high: out=%0h oe=%0h", vif.uio_out, vif.uio_oe))
      end
    end
    if ((t_cnt - last_t) < 100) begin
      tr.proto_ok = 1'b0;
      `uvm_error("I2C_TIM", $sformatf("START hold too short: %0d ticks", t_cnt - last_t))
    end

    for (int i = 1; i <= stopbit; i++) begin
      fall_t = t_cnt;
      if (i == 9 || (i == 18 && !tr.i2c_is_read))
        vif.ext_drv[1] <= (tr.i2c_reject == i);
      else if (i >= 10 && i <= 17 && tr.i2c_is_read)
        vif.ext_drv[1] <= tr.rx_byte[17 - i];
      else
        vif.ext_drv[1] <= 1'b1;

      if (i == 4 && tr.i2c_stretch > 0) begin
        vif.ext_drv[0] <= 1'b0;
        repeat (tr.i2c_stretch) begin tick(); t_cnt++; end
        vif.ext_drv[0] <= 1'b1;
      end

      while (!vif.bus[0]) begin tick(); t_cnt++; end
      rise_t = t_cnt;
      if ((rise_t - fall_t) < 100 || (i == 4 && tr.i2c_stretch > 0 && (rise_t - fall_t) < tr.i2c_stretch)) begin
        tr.proto_ok = 1'b0;
        `uvm_error("I2C_TIM", $sformatf("SCL low too short at bit %0d: %0d", i, rise_t - fall_t))
      end
      if (i <= 8 && vif.bus[1] !== addr_byte[8 - i]) begin
        tr.proto_ok = 1'b0;
        `uvm_error("I2C_ADDR", $sformatf("Bit %0d exp=%0b got=%0b", i, addr_byte[8 - i], vif.bus[1]))
      end
      if (i >= 10 && i <= 17 && !tr.i2c_is_read && vif.bus[1] !== tr.tx_byte[17 - i]) begin
        tr.proto_ok = 1'b0;
        `uvm_error("I2C_DATA", $sformatf("Bit %0d exp=%0b got=%0b", i, tr.tx_byte[17 - i], vif.bus[1]))
      end
      if ((i == 9 || i == 18 || (tr.i2c_is_read && i > 9)) && vif.uio_oe[1]) begin
        tr.proto_ok = 1'b0;
        `uvm_error("I2C_REL", $sformatf("DUT did not release SDA at bit %0d", i))
      end
      if (i == 18 && tr.i2c_is_read && !vif.bus[1]) begin
        tr.proto_ok = 1'b0;
        `uvm_error("I2C_NACK", "DUT did not send final NACK on read")
      end
      prev_bus = vif.bus;
      while (vif.bus[0]) begin
        tick(); t_cnt++;
        if (vif.bus[1] !== prev_bus[1]) begin
          tr.proto_ok = 1'b0;
          `uvm_error("I2C_HOLD", $sformatf("SDA changed while SCL high at bit %0d", i))
        end
      end
      if ((t_cnt - rise_t) < 100) begin
        tr.proto_ok = 1'b0;
        `uvm_error("I2C_TIM", $sformatf("SCL high too short at bit %0d: %0d", i, t_cnt - rise_t))
      end
    end

    vif.ext_drv <= 8'hFF;
    while (!vif.bus[0]) begin tick(); t_cnt++; end
    if (vif.bus[1]) begin
      tr.proto_ok = 1'b0;
      `uvm_error("I2C_STOP", "Missing STOP setup (SDA high when SCL rose)")
    end
    last_t = t_cnt;
    while (!vif.bus[1]) begin
      tick(); t_cnt++;
      if (!vif.bus[0]) begin
        tr.proto_ok = 1'b0;
        `uvm_error("I2C_STOP", "Unexpected SCL low before STOP")
      end
    end
    if ((t_cnt - last_t) < 100) begin
      tr.proto_ok = 1'b0;
      `uvm_error("I2C_TIM", $sformatf("STOP setup too short: %0d", t_cnt - last_t))
    end
  endtask

  task automatic run_i2c_stuck_scl(pf_gpio_item tr);
    wait (vif.uio_oe[0] == 1'b1);
    vif.ext_drv[0] <= 1'b0;
    repeat (tr.num_cycles > 0 ? tr.num_cycles : 2500) tick();
    vif.ext_drv <= 8'hFF;
  endtask
endclass

class pf_gpio_monitor extends uvm_monitor;
  `uvm_component_utils(pf_gpio_monitor)

  virtual gpio_if vif;
  pf_gpio_cfg cfg;
  uvm_analysis_port#(pf_gpio_item) ap;

  function new(string name = "pf_gpio_monitor", uvm_component parent = null);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_gpio_cfg)::get(this, "", "cfg", cfg)) begin
      if (!uvm_config_db#(virtual gpio_if)::get(this, "", "gpio_vif", vif))
        `uvm_fatal("NO_VIF", "pf_gpio_monitor missing gpio_vif")
    end else begin
      vif = cfg.vif;
    end
  endfunction

  virtual task run_phase(uvm_phase phase);
    pf_gpio_item tr;
    logic [7:0] prev_out = 8'hxx, prev_oe = 8'hxx, prev_bus = 8'hxx;
    forever begin
      @(posedge vif.clk);
      if (vif.uio_out !== prev_out || vif.uio_oe !== prev_oe || vif.bus !== prev_bus) begin
        tr = pf_gpio_item::type_id::create("mon_gpio");
        tr.obs_uio_out = vif.uio_out;
        tr.obs_uio_oe  = vif.uio_oe;
        tr.obs_bus     = vif.bus;
        ap.write(tr);
        prev_out = vif.uio_out;
        prev_oe  = vif.uio_oe;
        prev_bus = vif.bus;
      end
    end
  endtask
endclass

class pf_gpio_agent extends uvm_agent;
  `uvm_component_utils(pf_gpio_agent)

  pf_gpio_cfg       cfg;
  pf_gpio_sequencer seqr;
  pf_gpio_driver    drv;
  pf_gpio_monitor   mon;
  uvm_analysis_port#(pf_gpio_item) ap;

  function new(string name = "pf_gpio_agent", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(pf_gpio_cfg)::get(this, "", "cfg", cfg)) begin
      cfg = pf_gpio_cfg::type_id::create("cfg");
      if (!uvm_config_db#(virtual gpio_if)::get(this, "", "gpio_vif", cfg.vif))
        `uvm_fatal("NO_VIF", "pf_gpio_agent missing gpio_vif")
    end
    uvm_config_db#(pf_gpio_cfg)::set(this, "*", "cfg", cfg);
    mon = pf_gpio_monitor::type_id::create("mon", this);
    if (cfg.is_active == UVM_ACTIVE) begin
      seqr = pf_gpio_sequencer::type_id::create("seqr", this);
      drv  = pf_gpio_driver::type_id::create("drv", this);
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
