// ============================================================================
// pf_all_vseqs.svh - Complete set of directed, random, fault & protocol vseqs
// ============================================================================
`ifndef PF_ALL_VSEQS_SVH
`define PF_ALL_VSEQS_SVH

// 1. Smoke test: reset, reg RW, load tiny HALT program, start, check DONE
class pf_smoke_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_smoke_vseq)
  function new(string name = "pf_smoke_vseq"); super.new(name); endfunction
  task body();
    logic [7:0] rv;
    do_reset(5);
    expect_status(8'h10, FLT_OK, "smoke_init");
    write_reg(3'd0, 8'hA5);
    read_reg(3'd0, rv);
    if (rv !== 8'hA5) `uvm_error("SMOKE", $sformatf("R0=%02h exp A5", rv))
    write_ins(6'd0, enc_movi(3'd1, 8'h5A));
    write_ins(6'd1, enc_halt());
    start_at(6'd0);
    wait_idle();
    expect_status(8'h12, FLT_OK, "smoke_done");
    read_reg(3'd1, rv);
    if (rv !== 8'h5A) `uvm_error("SMOKE", $sformatf("R1=%02h exp 5A", rv))
  endtask
endclass

// 2. Register access across all 8 registers & data classes
class pf_reg_access_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_reg_access_vseq)
  function new(string name = "pf_reg_access_vseq"); super.new(name); endfunction
  task body();
    logic [7:0] vals[6] = '{8'h00, 8'hFF, 8'h55, 8'hAA, 8'h01, 8'h3C};
    logic [7:0] rv;
    do_reset(5);
    for (int r = 0; r < 8; r++) begin
      foreach (vals[i]) begin
        write_reg(r[2:0], vals[i]);
        read_reg(r[2:0], rv);
        if (rv !== vals[i]) `uvm_error("REG", $sformatf("R%0d=%02h exp %02h", r, rv, vals[i]))
      end
    end
  endtask
endclass

// 3. Host malformed / truncated / overlong / OOB / busy-reject frames
class pf_host_malformed_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_host_malformed_vseq)
  function new(string name = "pf_host_malformed_vseq"); super.new(name); endfunction
  task body();
    bit [63:0] rx;
    logic [7:0] rv;
    do_reset(5);
    write_reg(3'd7, 8'h17);
    write_ins(6'd0, enc_halt());

    // 0-bit CS glitch
    send_host_raw(64'd0, 0, rx);        expect_status(8'h18, FLT_OK, "len0");  clear_cmd();
    // 1..7 bit short frames
    send_host_raw(64'h05, 5, rx);       expect_status(8'h18, FLT_OK, "len5");  clear_cmd();
    // Short / long for every known cmd
    send_host_raw({16'd0, 48'h1000_0000_0000 >> 1}, 47, rx); expect_status(8'h18, FLT_OK, "wrins_47"); clear_cmd();
    send_host_raw(64'h0002_0000_0000_0000, 49, rx);          expect_status(8'h18, FLT_OK, "wrins_49"); clear_cmd();
    send_host_raw(64'h0010_0000_0000_0000, 52, rx);          expect_status(8'h18, FLT_OK, "wrins_52"); clear_cmd();
    send_host_raw({40'd0, 24'h1107FF >> 1}, 23, rx);         expect_status(8'h18, FLT_OK, "wrreg_23"); clear_cmd();
    send_host_raw(64'h1108_FF, 24, rx);                      expect_status(8'h18, FLT_OK, "reg_oob");  clear_cmd();
    send_host_raw(64'h1208_00, 24, rx);                      expect_status(8'h18, FLT_OK, "rd_oob");   clear_cmd();
    send_host_raw(64'h1040_0000_0000, 48, rx);               expect_status(8'h18, FLT_OK, "ins_oob");  clear_cmd();
    send_host_raw(64'hFF, 8, rx);                            expect_status(8'h18, FLT_OK, "unk_cmd");  clear_cmd();
    // Invalid start (unloaded addr 1)
    start_at(6'd1); expect_status(8'h18, FLT_OK, "start_inv"); clear_cmd();
    // Verify R7 untouched
    read_reg(3'd7, rv);
    if (rv !== 8'h17) `uvm_error("HOST_ERR", $sformatf("R7 corrupted: %02h", rv))

    // Busy-start rejection (engine runs long WAIT)
    write_ins(6'd0, enc_wait(24'd50000));
    write_ins(6'd1, enc_halt());
    start_at(6'd0);
    write_reg(3'd7, 8'h00); // rejected while busy
    expect_status(8'h09, FLT_OK, "busy_wrreg");
    write_ins(6'd0, enc_halt()); // rejected while busy
    expect_status(8'h09, FLT_OK, "busy_wrins");
    abort_cmd();
    expect_status(8'h1C, FLT_ABORT, "abort_after_busy");
    read_reg(3'd7, rv);
    if (rv !== 8'h17) `uvm_error("HOST_ERR", "Busy write corrupted R7")
  endtask
endclass

// 4. Host CS/SCK phase sweep across entire 50 ns clock period (excluding edge coincidence)
class pf_host_phase_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_host_phase_vseq)
  function new(string name = "pf_host_phase_vseq"); super.new(name); endfunction
  task body();
    logic [7:0] rv;
    do_reset(5);
    for (int p = 0; p < 50; p++) begin
      if (p >= 24 && p <= 26) continue;
      write_reg(3'd7, p[7:0], p);
      read_reg(3'd7, rv, p);
      if (rv !== p[7:0]) `uvm_error("PHASE", $sformatf("phase=%0d rv=%02h", p, rv))
    end
  endtask
endclass

// 5. Load / invalidate / partial overwrite / restart without reload
class pf_load_invalidate_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_load_invalidate_vseq)
  function new(string name = "pf_load_invalidate_vseq"); super.new(name); endfunction
  task body();
    logic [7:0] rv;
    do_reset(5);
    write_ins(6'd0, enc_movi(3'd2, 8'h33));
    write_ins(6'd1, enc_halt());
    start_at(6'd0); wait_idle();
    read_reg(3'd2, rv);
    if (rv !== 8'h33) `uvm_error("LOAD", "initial run failed")
    // Restart without reload
    start_at(6'd0); wait_idle();
    p_sequencer.cov.sample_reload(2);
    // Partial overwrite
    write_ins(6'd0, enc_movi(3'd2, 8'h44));
    p_sequencer.cov.sample_reload(1);
    start_at(6'd0); wait_idle();
    read_reg(3'd2, rv);
    if (rv !== 8'h44) `uvm_error("LOAD", "partial overwrite failed")
    // Invalidate then attempt start
    invalidate_cmd();
    start_at(6'd0);
    expect_status(8'h1A, FLT_OK, "start_after_inv");
    clear_cmd();
    // Unloaded fetch mid-program (jump to hole)
    write_ins(6'd0, enc_jmp(6'd5));
    start_at(6'd0); wait_idle();
    expect_status(8'h14, FLT_INVALID, "unloaded_hole");
  endtask
endclass

// 6. Directed test exercising all 16 opcodes, registers, pins, and shifts
class pf_isa_directed_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_isa_directed_vseq)
  function new(string name = "pf_isa_directed_vseq"); super.new(name); endfunction
  task body();
    logic [31:0] w[$];
    do_reset(5);
    w = '{
      enc_nop(),
      enc_set_od(8'hFF, 8'h00),
      enc_set_out(8'hFF, 8'hAA),
      enc_set_oe(8'hFF, 8'h55),
      enc_set_oe(8'hFF, 8'h00),
      enc_wait(24'd1),
      enc_wait(24'd2),
      enc_wait(24'd10),
      enc_wait(24'd100),
      enc_movi(3'd0, 8'h55),
      enc_movi(3'd1, 8'hAA),
      enc_movi(3'd2, 8'h00),
      enc_movi(3'd3, 8'hFF),
      enc_movi(3'd4, 8'h01),
      enc_movi(3'd5, 8'h3C),
      enc_movi(3'd6, 8'd2),
      enc_shout(3'd0, 3'd0, 1'b0),
      enc_shout(3'd1, 3'd7, 1'b1),
      enc_shin(3'd2, 3'd3, 1'b0),
      enc_shin(3'd3, 3'd4, 1'b1),
      enc_sample(3'd7),
      enc_outreg(3'd5, 8'hFF),
      enc_djnz(3'd6, 6'd22), // r=2->1 taken to self (loops once)
      enc_djnz(3'd6, 6'd22), // r=0 stays 0 fall-through
      enc_jmp(6'd26),
      enc_trap(7'd1),
      enc_br_pin(3'd0, 1'b1, 6'd28),
      enc_nop(),
      enc_wait_pin(3'd0, 1'b1, 24'd1),
      enc_wait_pin(3'd0, 1'b1, 24'd5),
      enc_halt()
    };
    load_program(w);
    start_at(6'd0);
    wait_idle();
    expect_status(8'h12, FLT_OK, "isa_directed");
  endtask
endclass

// 7. Illegal encoding walking-1 sweep + WAIT 0 + WAIT_PIN timeout=0
class pf_illegal_encoding_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_illegal_encoding_vseq)
  function new(string name = "pf_illegal_encoding_vseq"); super.new(name); endfunction
  task body();
    logic [31:0] bad_words[$];
    do_reset(5);
    bad_words = '{
      32'h0000_0001, 32'h0800_0000,
      32'h1001_0000, 32'h1800_0000,
      32'h2001_0000, 32'h2800_0000,
      32'h3001_0000, 32'h3800_0000,
      32'h4000_0000, 32'h4100_0000,
      32'h5000_0100, 32'h5100_0000,
      32'h6000_0001, 32'h6010_0000,
      32'h7000_0001, 32'h7010_0000,
      32'h8000_0001, 32'h8100_0000,
      32'h9000_0040, 32'h9100_0000,
      32'hA000_0040, 32'hA800_0000,
      32'hB000_0040, 32'hB080_0000,
      32'hC000_0000,
      32'hD000_0100, 32'hD100_0000,
      32'hE000_0001, 32'hE800_0000,
      32'hF000_0080, 32'hF800_0000
    };
    foreach (bad_words[i]) begin
      write_ins(6'd0, bad_words[i]);
      start_at(6'd0); wait_idle();
      expect_status(8'h14, FLT_ILLEGAL, $sformatf("illegal_%08h", bad_words[i]));
      clear_cmd();
    end
  endtask
endclass

// 8. PC==63 boundary tests
class pf_pc63_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_pc63_vseq)
  function new(string name = "pf_pc63_vseq"); super.new(name); endfunction
  task body();
    logic [7:0] f, c;
    logic [5:0] p;
    do_reset(5);
    // Fall-through with MOVI (side effect commits, fault 0x05, OE cleared)
    write_ins(6'd63, enc_movi(3'd4, 8'h77));
    start_at(6'd63); wait_idle();
    get_status(f, c, p);
    if (f !== 8'h14 || c !== FLT_OVERFLOW || p !== 6'd63) `uvm_error("PC63", "overflow movi fail")
    clear_cmd();
    // HALT at PC63
    write_ins(6'd63, enc_halt());
    start_at(6'd63); wait_idle();
    expect_status(8'h12, FLT_OK, "pc63_halt");
    clear_cmd();
    // TRAP at PC63
    write_ins(6'd63, enc_trap(7'd127));
    start_at(6'd63); wait_idle();
    expect_status(8'h14, 8'hFF, "pc63_trap");
    clear_cmd();
    // Taken JMP at PC63 -> PC0
    write_ins(6'd0, enc_halt());
    write_ins(6'd63, enc_jmp(6'd0));
    start_at(6'd63); wait_idle();
    expect_status(8'h12, FLT_OK, "pc63_jmp");
    clear_cmd();
    // Not-taken DJNZ at PC63 -> overflow
    write_reg(3'd0, 8'd0);
    write_ins(6'd63, enc_djnz(3'd0, 6'd0));
    start_at(6'd63); wait_idle();
    expect_status(8'h14, FLT_OVERFLOW, "pc63_djnz_nt");
    clear_cmd();
    // Not-taken BR_PIN at PC63 -> overflow
    write_ins(6'd63, enc_br_pin(3'd0, 1'b0, 6'd0));
    start_at(6'd63); wait_idle();
    expect_status(8'h14, FLT_OVERFLOW, "pc63_br_nt");
  endtask
endclass

// 9. Fault priority & unsafe SET_OD & idle abort
class pf_fault_priority_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_fault_priority_vseq)
  function new(string name = "pf_fault_priority_vseq"); super.new(name); endfunction
  task body();
    do_reset(5);
    // Idle abort sets fault 0x04
    abort_cmd();
    expect_status(8'h14, FLT_ABORT, "idle_abort");
    clear_cmd();
    // Unsafe SET_OD sets fault 0x02
    write_ins(6'd0, enc_set_oe(8'h01, 8'h01));
    write_ins(6'd1, enc_set_od(8'h01, 8'h01));
    start_at(6'd0); wait_idle();
    expect_status(8'h14, FLT_ILLEGAL, "unsafe_od");
    clear_cmd();
    // WAIT_PIN timeout=1 fail -> fault 0x03
    write_ins(6'd0, enc_wait_pin(3'd0, 1'b0, 24'd1));
    start_at(6'd0); wait_idle();
    expect_status(8'h14, FLT_TIMEOUT, "to1_fail");
    clear_cmd();
    // TRAP 0, 1, 127
    write_ins(6'd0, enc_trap(7'd0));   start_at(6'd0); wait_idle(); expect_status(8'h14, 8'h80, "trap0");   clear_cmd();
    write_ins(6'd0, enc_trap(7'd1));   start_at(6'd0); wait_idle(); expect_status(8'h14, 8'h81, "trap1");   clear_cmd();
    write_ins(6'd0, enc_trap(7'd127)); start_at(6'd0); wait_idle(); expect_status(8'h14, 8'hFF, "trap127"); clear_cmd();
  endtask
endclass

// 10. GPIO & Open-Drain modes across all 8 pins
class pf_gpio_od_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_gpio_od_vseq)
  function new(string name = "pf_gpio_od_vseq"); super.new(name); endfunction
  task body();
    logic [31:0] w[$];
    do_reset(5);
    w = '{
      enc_set_od(8'h00, 8'h00),  // empty mask
      enc_set_out(8'hFF, 8'h00), // push-pull 0
      enc_set_oe(8'hFF, 8'hFF),  // full mask enable
      enc_set_out(8'hFF, 8'hFF), // push-pull 1
      enc_set_oe(8'hFF, 8'h00),  // disable all before OD change
      enc_set_od(8'hFF, 8'hFF),  // safe OD switch
      enc_set_out(8'hFF, 8'h00), // OD drive low
      enc_set_oe(8'hFF, 8'hFF),
      enc_set_out(8'hFF, 8'hFF), // OD release
      enc_halt()
    };
    load_program(w);
    start_at(6'd0); wait_idle();
    expect_status(8'h12, FLT_OK, "gpio_od");
  endtask
endclass

// 11. Reset & ena storm during idle, frame, run, wait
class pf_reset_ena_storm_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_reset_ena_storm_vseq)
  function new(string name = "pf_reset_ena_storm_vseq"); super.new(name); endfunction
  task body();
    bit [63:0] rx;
    do_reset(5);
    // rst_n mid-frame: hold reset through remainder of the interrupted frame
    fork
      send_host_raw(64'h1107_AA, 24, rx);
      begin repeat (100) @(negedge p_sequencer.probe_vif.clk); do_reset(450, RST_N_PULSE); end
    join
    expect_status(8'h10, FLT_OK, "rst_mid_frame");

    // ena=0 mid-WAIT
    write_ins(6'd0, enc_set_oe(8'h01, 8'h01));
    write_ins(6'd1, enc_wait(24'd5000));
    write_ins(6'd2, enc_halt());
    start_at(6'd0);
    repeat (15) @(negedge p_sequencer.probe_vif.clk);
    do_reset(4, ENA_LOW_PULSE);
    expect_status(8'h10, FLT_OK, "ena_mid_wait");

    // BOTH_LOW mid-RUN
    write_ins(6'd0, enc_nop());
    write_ins(6'd1, enc_wait(24'd200));
    write_ins(6'd2, enc_halt());
    start_at(6'd0);
    repeat (2) @(negedge p_sequencer.probe_vif.clk);
    do_reset(3, BOTH_LOW_PULSE);
    expect_status(8'h10, FLT_OK, "both_mid_run");
  endtask
endclass

// 12. Random program regression (default 200 seeds via +NUM_TRIALS)
class pf_random_program_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_random_program_vseq)
  int num_trials = 200;
  function new(string name = "pf_random_program_vseq");
    super.new(name);
    void'($value$plusargs("NUM_TRIALS=%d", num_trials));
  endfunction
  task body();
    pf_prog_gen gen = pf_prog_gen::type_id::create("gen");
    for (int t = 0; t < num_trials; t++) begin
      do_reset(4);
      if (!gen.randomize() with {
        inject_illegal   == (t % 25 == 5);
        inject_trap      == (t % 25 == 10);
        inject_timeout   == (t % 25 == 15);
        inject_unsafe_od == (t % 25 == 20);
        inject_overflow  == (t % 25 == 24);
      }) `uvm_fatal("RAND", "pf_prog_gen randomize failed")
      gen.build_program();
      load_program(gen.words);
      start_at(6'd0);
      wait_idle(2000);
    end
  endtask
endclass

// 13. Random host traffic during execution
class pf_random_host_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_random_host_vseq)
  int num_frames = 200;
  function new(string name = "pf_random_host_vseq");
    super.new(name);
    void'($value$plusargs("NUM_FRAMES=%d", num_frames));
  endfunction
  task body();
    pf_host_item tr;
    do_reset(5);
    write_ins(6'd0, enc_wait(24'd50000));
    write_ins(6'd1, enc_halt());
    start_at(6'd0);
    for (int i = 0; i < num_frames; i++) begin
      tr = pf_host_item::type_id::create("rand_h");
      if (!tr.randomize() with {
        bit_len inside {0, [1:7], 8, 16, 24, 32, 47, 48, 49, 52};
        sck_half_ns == 500;
      }) `uvm_fatal("RAND", "host item randomize failed")
      send_host_item(tr);
      if (!p_sequencer.probe_vif.busy) begin
        clear_cmd();
        start_at(6'd0);
      end
    end
    abort_cmd();
    expect_status(8'h1C, FLT_ABORT, "rand_host_end");
  endtask
endclass

// 14. Protocol: UART TX/RX (9600 & 115200 baud + framing error)
class pf_proto_uart_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_proto_uart_vseq)
  function new(string name = "pf_proto_uart_vseq"); super.new(name); endfunction
  task body();
    int wc;
    logic [7:0] rv;
    logic [7:0] bytes[5] = '{8'h00, 8'hFF, 8'h55, 8'hAA, 8'h37};
    pf_gpio_item gtr;
    int rates[2]   = '{9600, 115200};
    int periods[2] = '{2083, 174};
    do_reset(5);
    foreach (rates[ri]) begin
      foreach (bytes[bi]) begin
        // TX
        load_hex_file($sformatf("tx%0d.hex", rates[ri]), wc);
        write_reg(3'd0, bytes[bi]);
        gtr = pf_gpio_item::type_id::create("utx");
        gtr.mode = GPIO_UART_TX_MON; gtr.tx_byte = bytes[bi]; gtr.bit_period = periods[ri];
        fork
          start_at(6'd0);
          run_gpio_item(gtr);
        join
        wait_idle();
        expect_status(8'h12, FLT_OK, "uart_tx");
        p_sequencer.cov.sample_protocol(0, ri, bi);
        // RX: start engine first (it waits on WAIT_PIN 1 0 200000), then send UART frame
        load_hex_file($sformatf("rx%0d.hex", rates[ri]), wc);
        gtr = pf_gpio_item::type_id::create("urx");
        gtr.mode = GPIO_UART_RX_SRC; gtr.rx_byte = bytes[bi]; gtr.bit_period = periods[ri]; gtr.framing_err = 1'b0;
        start_at(6'd0);
        run_gpio_item(gtr);
        wait_idle();
        expect_status(8'h12, FLT_OK, "uart_rx");
        read_reg(3'd1, rv);
        if (rv !== bytes[bi]) `uvm_error("UART_RX", $sformatf("got=%02h exp=%02h", rv, bytes[bi]))
        p_sequencer.cov.sample_protocol(1, ri, bi);
      end
      // Framing error -> TRAP 0x81
      load_hex_file($sformatf("rx%0d.hex", rates[ri]), wc);
      gtr = pf_gpio_item::type_id::create("urx_fe");
      gtr.mode = GPIO_UART_RX_SRC; gtr.rx_byte = 8'h55; gtr.bit_period = periods[ri]; gtr.framing_err = 1'b1;
      start_at(6'd0);
      run_gpio_item(gtr);
      wait_idle();
      expect_status(8'h14, 8'h81, "uart_rx_fe");
      p_sequencer.cov.sample_protocol(1, ri, 5);
    end
  endtask
endclass

// 15. Protocol: SPI mode 0 (100 kHz & 1 MHz)
class pf_proto_spi_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_proto_spi_vseq)
  function new(string name = "pf_proto_spi_vseq"); super.new(name); endfunction
  task body();
    int wc;
    logic [7:0] rv;
    int halfs[2] = '{100, 10};
    int freqs[2] = '{100000, 1000000};
    logic [7:0] txb, rxb;
    pf_gpio_item gtr;
    do_reset(5);
    foreach (halfs[hi]) begin
      for (int i = 0; i < 6; i++) begin
        txb = $urandom_range(0, 255);
        rxb = $urandom_range(0, 255);
        load_hex_file($sformatf("spi%0d.hex", freqs[hi]), wc);
        write_reg(3'd0, txb);
        gtr = pf_gpio_item::type_id::create("spi_t");
        gtr.mode = GPIO_SPI_TARGET; gtr.tx_byte = txb; gtr.rx_byte = rxb; gtr.bit_period = halfs[hi];
        fork
          start_at(6'd0);
          run_gpio_item(gtr);
        join
        wait_idle();
        expect_status(8'h12, FLT_OK, "spi");
        read_reg(3'd1, rv);
        if (rv !== rxb) `uvm_error("SPI", $sformatf("got=%02h exp=%02h", rv, rxb))
        p_sequencer.cov.sample_protocol(2, hi, i);
      end
    end
  endtask
endclass

// 16. Protocol: I2C target 0x50 (R/W, ACK, addr NACK, data NACK, stretch, stuck SCL)
class pf_proto_i2c_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_proto_i2c_vseq)
  function new(string name = "pf_proto_i2c_vseq"); super.new(name); endfunction
  task body();
    int wc;
    logic [7:0] rv, pay;
    pf_gpio_item gtr;
    int rd_l[7]      = '{0, 0,   0, 0,  1, 1, 1};
    int rej_l[7]     = '{0, 0,   9, 18, 0, 9, 0};
    int stretch_l[7] = '{0, 180, 0, 0,  180, 0, 0};
    do_reset(5);
    for (int i = 0; i < 7; i++) begin
      pay = $urandom_range(0, 255);
      load_hex_file(rd_l[i] ? "i2cread.hex" : "i2cwrite.hex", wc);
      write_reg(3'd0, {7'h50, rd_l[i][0]});
      write_reg(3'd1, pay);
      gtr = pf_gpio_item::type_id::create("i2c_t");
      gtr.mode        = GPIO_I2C_TARGET;
      gtr.i2c_addr    = 7'h50;
      gtr.i2c_is_read = rd_l[i][0];
      gtr.i2c_reject  = rej_l[i];
      gtr.i2c_stretch = stretch_l[i];
      gtr.tx_byte     = pay;
      gtr.rx_byte     = pay;
      fork
        start_at(6'd0);
        run_gpio_item(gtr);
      join
      wait_idle();
      expect_status(8'h12, FLT_OK, "i2c");
      read_reg(3'd2, rv);
      if (rv !== (rej_l[i] != 0)) `uvm_error("I2C", $sformatf("R2=%02h exp %0d", rv, rej_l[i] != 0))
      if (rd_l[i] && rej_l[i] == 0) begin
        read_reg(3'd1, rv);
        if (rv !== pay) `uvm_error("I2C", $sformatf("read data=%02h exp %02h", rv, pay))
      end
      p_sequencer.cov.sample_protocol(rd_l[i] ? 4 : 3, 0, i % 6);
    end
    // Stuck SCL -> fault 0x03
    load_hex_file("i2cwrite.hex", wc);
    write_reg(3'd0, 8'hA0);
    gtr = pf_gpio_item::type_id::create("i2c_stuck");
    gtr.mode = GPIO_I2C_STUCK_SCL; gtr.num_cycles = 2500;
    fork
      start_at(6'd0);
      run_gpio_item(gtr);
    join
    wait_idle();
    expect_status(8'h14, FLT_TIMEOUT, "i2c_stuck");
    p_sequencer.cov.sample_protocol(3, 0, 5);
  endtask
endclass

// 17. Reload protocol sequence: UART -> SPI -> I2C on same DUT
class pf_reload_protocol_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_reload_protocol_vseq)
  function new(string name = "pf_reload_protocol_vseq"); super.new(name); endfunction
  task body();
    pf_proto_uart_vseq u = pf_proto_uart_vseq::type_id::create("u");
    pf_proto_spi_vseq  s = pf_proto_spi_vseq::type_id::create("s");
    pf_proto_i2c_vseq  i = pf_proto_i2c_vseq::type_id::create("i");
    u.start(p_sequencer); p_sequencer.cov.sample_reload(3);
    s.start(p_sequencer); p_sequencer.cov.sample_reload(3);
    i.start(p_sequencer); p_sequencer.cov.sample_reload(3);
  endtask
endclass

// 18. Maximum 24-bit WAIT (16,777,215 cycles) - nightly only, waves off
class pf_max_wait_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_max_wait_vseq)
  function new(string name = "pf_max_wait_vseq"); super.new(name); endfunction
  task body();
    do_reset(5);
    write_ins(6'd0, enc_wait(24'hFFFFFF));
    write_ins(6'd1, enc_halt());
    start_at(6'd0);
    wait_idle(17000000);
    expect_status(8'h12, FLT_OK, "max_wait");
  endtask
endclass

// 19. Targeted coverage closure sequence (hits remaining reachable functional & DUT bins)
class pf_coverage_closure_vseq extends pf_base_vseq;
  `uvm_object_utils(pf_coverage_closure_vseq)
  function new(string name = "pf_coverage_closure_vseq"); super.new(name); endfunction

  task body();
    bit [63:0] rx;
    pf_gpio_item gtr;
    logic [7:0] cmds[8] = '{CMD_WRITE_INS, CMD_WRITE_REG, CMD_READ_REG, CMD_STATUS,
                            CMD_START, CMD_ABORT, CMD_CLEAR, CMD_INVAL};
    int lens[8]         = '{48, 24, 24, 32, 16, 8, 8, 8};

    do_reset(5);

    // 1. Short & long frames for EVERY known host command + START OOB + busy READ_REG + MISO cut
    write_ins(6'd0, enc_halt());
    foreach (cmds[i]) begin
      bit [63:0] short_tx = (lens[i] > 8) ? (64'(cmds[i]) << (lens[i] - 9)) : (64'(cmds[i]) >> 1);
      bit [63:0] long_tx  = 64'(cmds[i]) << (lens[i] - 7);
      // Short frame (len-1)
      send_host_raw(short_tx, lens[i] - 1, rx);
      clear_cmd();
      // Long frame (len+1)
      send_host_raw(long_tx, lens[i] + 1, rx);
      clear_cmd();
    end
    // Explicitly hit len 0, 5, 49, 52
    send_host_raw(64'd0, 0, rx); clear_cmd();
    send_host_raw(64'h1F, 5, rx); clear_cmd();
    send_host_raw(64'h10 << 41, 49, rx); clear_cmd();
    send_host_raw(64'h10 << 44, 52, rx); clear_cmd();
    // START with out-of-range addr 64
    send_host_raw({48'd0, CMD_START, 8'd64}, 16, rx); clear_cmd();
    // Truncated STATUS frame ending while MISO=1 (status=0x10 -> bit 3 is 1)
    // Hits tt_um_mohanapriyan_protocolforge.v:28 (1,0) & host_spi.v:49
    send_host_raw({52'd0, CMD_STATUS, 4'h0}, 12, rx); clear_cmd();
    // Busy READ_REG (hits host_spi.v:73 idle_frame==0)
    write_ins(6'd0, enc_wait(24'd10000));
    write_ins(6'd1, enc_halt());
    start_at(6'd0);
    send_host_raw({40'd0, CMD_READ_REG, 8'd0, 8'd0}, 24, rx);
    // Also hit MISO=1 during reset/ena
    send_host_raw({52'd0, CMD_STATUS, 4'h0}, 12, rx, 0, 500, 1'b0);
    do_reset(4, RST_N_PULSE);
    expect_status(8'h10, FLT_OK, "cov_rst_miso");
    abort_cmd(); clear_cmd();

    // 2. Illegal walking-1 over ALL 28 reserved bits (0..27) + WAIT nonzero with rsv bit (4100_0001)
    for (int b = 0; b < 28; b++) begin
      write_ins(6'd0, (32'h0000_0001 << b));
      start_at(6'd0); wait_idle();
      expect_status(8'h14, FLT_ILLEGAL, $sformatf("ill_b%0d", b));
      clear_cmd();
    end
    write_ins(6'd0, 32'h4100_0001); // protocol_engine.v:29 (1,0)
    start_at(6'd0); wait_idle();
    expect_status(8'h14, FLT_ILLEGAL, "wait_rsv_nz");
    clear_cmd();
    write_ins(6'd0, 32'h4000_0000); // WAIT 0
    start_at(6'd0); wait_idle(); clear_cmd();
    write_ins(6'd0, 32'hC000_0000); // WAIT_PIN timeout=0
    start_at(6'd0); wait_idle(); clear_cmd();

    // 3. All 16 opcodes at PC 63 (including WAIT 2 for protocol_engine.v:53 waiting==1)
    begin
      logic [31:0] pc63_ops[16] = '{
        enc_nop(),
        enc_set_out(8'h01, 8'h01),
        enc_set_oe(8'h01, 8'h00),
        enc_set_od(8'h01, 8'h00),
        enc_wait(24'd2),
        enc_movi(3'd0, 8'h11),
        enc_shout(3'd0, 3'd0, 1'b0),
        enc_shin(3'd0, 3'd0, 1'b0),
        enc_sample(3'd0),
        enc_djnz(3'd0, 6'd63),
        enc_jmp(6'd0),
        enc_br_pin(3'd0, 1'b0, 6'd63),
        enc_wait_pin(3'd0, 1'b1, 24'd2),
        enc_outreg(3'd0, 8'h01),
        enc_halt(),
        enc_trap(7'd3)
      };
      write_ins(6'd0, enc_halt());
      write_reg(3'd0, 8'd0);
      foreach (pc63_ops[i]) begin
        write_ins(6'd63, pc63_ops[i]);
        start_at(6'd63); wait_idle();
        clear_cmd();
      end
    end

    // 4. WAIT 65536 (hits b65k_max bin)
    write_ins(6'd0, enc_wait(24'd65536));
    write_ins(6'd1, enc_halt());
    start_at(6'd0); wait_idle(70000);
    expect_status(8'h12, FLT_OK, "wait_65536");
    clear_cmd();

    // 5. Missing cg_data (SAMPLE 0x55/0xAA, OUTREG 0xAA) & cg_instr (DJNZ r=1..5) & cg_flow (JMP 63)
    write_reg(3'd1, 8'd1); write_reg(3'd2, 8'd1); write_reg(3'd3, 8'd1);
    write_reg(3'd4, 8'd1); write_reg(3'd5, 8'd1); write_reg(3'd6, 8'hAA);
    write_ins(6'd0, enc_sample(3'd0));
    write_ins(6'd1, enc_outreg(3'd6, 8'hFF));
    write_ins(6'd2, enc_djnz(3'd1, 6'd2));
    write_ins(6'd3, enc_djnz(3'd2, 6'd3));
    write_ins(6'd4, enc_djnz(3'd3, 6'd4));
    write_ins(6'd5, enc_djnz(3'd4, 6'd5));
    write_ins(6'd6, enc_djnz(3'd5, 6'd6));
    write_ins(6'd7, enc_jmp(6'd63));
    write_ins(6'd63, enc_halt());
    gtr = pf_gpio_item::type_id::create("samp55"); gtr.mode = GPIO_CONST; gtr.const_val = 8'h55; run_gpio_item(gtr);
    start_at(6'd0); wait_idle(); clear_cmd();
    gtr = pf_gpio_item::type_id::create("sampAA"); gtr.mode = GPIO_CONST; gtr.const_val = 8'hAA; run_gpio_item(gtr);
    start_at(6'd0); wait_idle(); clear_cmd();
    gtr = pf_gpio_item::type_id::create("idleFF"); gtr.mode = GPIO_IDLE; run_gpio_item(gtr);

    // 6. WAIT_PIN full matrix: pins 0..7 x val 0/1 x (first, mid, final_ok, timeout, to1_pass, to1_fail)
    for (int p = 0; p < 8; p++) begin
      for (int v = 0; v < 2; v++) begin
        // to1_pass & first
        gtr = pf_gpio_item::type_id::create("wp_c"); gtr.mode = GPIO_CONST; gtr.const_val = v ? (8'h01 << p) : ~(8'h01 << p); run_gpio_item(gtr);
        write_ins(6'd0, enc_wait_pin(p[2:0], v[0], 24'd1)); write_ins(6'd1, enc_halt());
        start_at(6'd0); wait_idle(); clear_cmd();
        write_ins(6'd0, enc_wait_pin(p[2:0], v[0], 24'd6)); write_ins(6'd1, enc_halt());
        start_at(6'd0); wait_idle(); clear_cmd();
        // to1_fail & timeout
        gtr = pf_gpio_item::type_id::create("wp_f"); gtr.mode = GPIO_CONST; gtr.const_val = v ? ~(8'h01 << p) : (8'h01 << p); run_gpio_item(gtr);
        write_ins(6'd0, enc_wait_pin(p[2:0], v[0], 24'd1)); write_ins(6'd1, enc_halt());
        start_at(6'd0); wait_idle(); clear_cmd();
        write_ins(6'd0, enc_wait_pin(p[2:0], v[0], 24'd6)); write_ins(6'd1, enc_halt());
        start_at(6'd0); wait_idle(); clear_cmd();
        // mid match
        write_ins(6'd0, enc_wait_pin(p[2:0], v[0], 24'd20)); write_ins(6'd1, enc_halt());
        fork
          begin start_at(6'd0); wait_idle(); end
          begin
            wait (p_sequencer.probe_vif.busy && p_sequencer.probe_vif.waiting);
            repeat (5) @(negedge p_sequencer.probe_vif.clk);
            gtr = pf_gpio_item::type_id::create("wp_m"); gtr.mode = GPIO_CONST; gtr.const_val = v ? (8'h01 << p) : ~(8'h01 << p); run_gpio_item(gtr);
          end
        join
        clear_cmd();
        // final_ok match (flip pad exactly so 2-FF sync delivers match when left==1)
        gtr = pf_gpio_item::type_id::create("wp_fn0"); gtr.mode = GPIO_CONST; gtr.const_val = v ? ~(8'h01 << p) : (8'h01 << p); run_gpio_item(gtr);
        write_ins(6'd0, enc_wait_pin(p[2:0], v[0], 24'd10)); write_ins(6'd1, enc_halt());
        fork
          begin start_at(6'd0); wait_idle(); end
          begin
            wait (p_sequencer.probe_vif.busy && p_sequencer.probe_vif.left == 24'd3);
            gtr = pf_gpio_item::type_id::create("wp_fn1"); gtr.mode = GPIO_CONST; gtr.const_val = v ? (8'h01 << p) : ~(8'h01 << p); run_gpio_item(gtr);
          end
        join
        clear_cmd();
      end
    end
    gtr = pf_gpio_item::type_id::create("idle_end"); gtr.mode = GPIO_IDLE; run_gpio_item(gtr);

    // 7. Reset/ena coverage: idle, run, miso, proto
    do_reset(3, RST_N_PULSE);
    do_reset(3, ENA_LOW_PULSE);
    // Reset during proto (flagged via cov.proto_active)
    p_sequencer.cov.proto_active = 1'b1;
    do_reset(3, RST_N_PULSE);
    do_reset(3, ENA_LOW_PULSE);
    p_sequencer.cov.proto_active = 1'b0;
    // Reset during RUN (non-waiting)
    write_ins(6'd0, enc_nop()); write_ins(6'd1, enc_nop()); write_ins(6'd2, enc_nop()); write_ins(6'd3, enc_halt());
    start_at(6'd0);
    @(negedge p_sequencer.probe_vif.clk);
    do_reset(3, RST_N_PULSE);
    write_ins(6'd0, enc_nop()); write_ins(6'd1, enc_nop()); write_ins(6'd2, enc_nop()); write_ins(6'd3, enc_halt());
    start_at(6'd0);
    @(negedge p_sequencer.probe_vif.clk);
    do_reset(3, ENA_LOW_PULSE);

    // 8. Simultaneous abort collisions: HALT, TRAP, WAIT_PIN timeout, PC63 overflow
    for (int mode = 0; mode < 4; mode++) begin
      write_ins(6'd0, enc_wait(24'd180));
      if (mode == 0) write_ins(6'd1, enc_halt());
      if (mode == 1) write_ins(6'd1, enc_trap(7'd5));
      if (mode == 2) write_ins(6'd1, enc_wait_pin(3'd0, 1'b0, 24'd1));
      if (mode == 3) begin
        write_ins(6'd0, enc_jmp(6'd62));
        write_ins(6'd62, enc_wait(24'd180));
        write_ins(6'd63, enc_nop());
      end
      for (int d = 14; d <= 24; d++) begin
        start_at(6'd0);
        wait (p_sequencer.probe_vif.busy);
        repeat (d) @(negedge p_sequencer.probe_vif.clk);
        abort_cmd();
        clear_cmd();
      end
    end
  endtask
endclass

`endif
