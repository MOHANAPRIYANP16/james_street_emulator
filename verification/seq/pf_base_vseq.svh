// ============================================================================
// pf_base_vseq.svh - Base virtual sequence with host/reset/loader helpers
// ============================================================================
`ifndef PF_BASE_VSEQ_SVH
`define PF_BASE_VSEQ_SVH

class pf_item_seq #(type T = uvm_sequence_item) extends uvm_sequence#(T);
  `uvm_object_param_utils(pf_item_seq#(T))
  T item;
  function new(string name = "pf_item_seq");
    super.new(name);
  endfunction
  virtual task body();
    start_item(item);
    finish_item(item);
  endtask
endclass

class pf_base_vseq extends uvm_sequence;
  `uvm_object_utils(pf_base_vseq)
  `uvm_declare_p_sequencer(pf_virtual_sequencer)

  string prog_dir = "../../programs";

  function new(string name = "pf_base_vseq");
    super.new(name);
    void'($value$plusargs("PROG_DIR=%s", prog_dir));
  endfunction

  task automatic do_reset(int hold_clks = 5, pf_rst_kind_e kind = RST_N_PULSE);
    pf_rst_item tr = pf_rst_item::type_id::create("rst_tr");
    pf_item_seq#(pf_rst_item) w = pf_item_seq#(pf_rst_item)::type_id::create("rst_w");
    tr.kind       = kind;
    tr.hold_clks  = hold_clks;
    tr.delay_clks = 0;
    w.item = tr;
    w.start(p_sequencer.rst_seqr);
  endtask

  task automatic send_host_item(pf_host_item tr);
    pf_item_seq#(pf_host_item) w = pf_item_seq#(pf_host_item)::type_id::create("host_w");
    w.item = tr;
    w.start(p_sequencer.host_seqr);
  endtask

  task automatic send_host_raw(
    input  bit [63:0] tx_bits,
    input  int        bit_len,
    output bit [63:0] rx_bits,
    input  int        phase_ns = 0,
    input  int        sck_half_ns = 500,
    input  bit        wait_commit = 1'b1
  );
    pf_host_item tr = pf_host_item::type_id::create("host_tr");
    tr.tx_bits     = tx_bits;
    tr.bit_len     = bit_len;
    tr.phase_ns    = phase_ns;
    tr.sck_half_ns = sck_half_ns;
    tr.cs_setup_ns = 200;
    tr.cs_hold_ns  = 200;
    tr.cs_gap_ns   = 200;
    tr.wait_commit = wait_commit;
    send_host_item(tr);
    rx_bits = tr.rx_bits;
  endtask

  task automatic write_ins(input logic [5:0] addr, input logic [31:0] word, input int phase_ns = 0);
    bit [63:0] rx;
    send_host_raw({16'd0, CMD_WRITE_INS, 2'b00, addr, word}, 48, rx, phase_ns);
  endtask

  task automatic write_reg(input logic [2:0] idx, input logic [7:0] val, input int phase_ns = 0);
    bit [63:0] rx;
    send_host_raw({40'd0, CMD_WRITE_REG, 5'd0, idx, val}, 24, rx, phase_ns);
  endtask

  task automatic read_reg(input logic [2:0] idx, output logic [7:0] val, input int phase_ns = 0);
    bit [63:0] rx;
    send_host_raw({40'd0, CMD_READ_REG, 5'd0, idx, 8'h00}, 24, rx, phase_ns);
    val = rx[7:0];
  endtask

  task automatic get_status(
    output logic [7:0] flags,
    output logic [7:0] code,
    output logic [5:0] pc,
    input  int         phase_ns = 0
  );
    bit [63:0] rx;
    send_host_raw({32'd0, CMD_STATUS, 24'h00_0000}, 32, rx, phase_ns);
    flags = rx[23:16];
    code  = rx[15:8];
    pc    = rx[5:0];
  endtask

  task automatic start_at(input logic [5:0] entry, input int phase_ns = 0);
    bit [63:0] rx;
    send_host_raw({48'd0, CMD_START, 2'b00, entry}, 16, rx, phase_ns);
  endtask

  task automatic abort_cmd(input int phase_ns = 0);
    bit [63:0] rx;
    send_host_raw({56'd0, CMD_ABORT}, 8, rx, phase_ns);
  endtask

  task automatic clear_cmd(input int phase_ns = 0);
    bit [63:0] rx;
    send_host_raw({56'd0, CMD_CLEAR}, 8, rx, phase_ns);
  endtask

  task automatic invalidate_cmd(input int phase_ns = 0);
    bit [63:0] rx;
    send_host_raw({56'd0, CMD_INVAL}, 8, rx, phase_ns);
  endtask

  task automatic expect_status(
    input logic [7:0] exp_flags,
    input logic [7:0] exp_code,
    input string      tag = ""
  );
    logic [7:0] f, c;
    logic [5:0] p;
    get_status(f, c, p);
    if (f !== exp_flags || c !== exp_code) begin
      `uvm_error("EXP_STAT", $sformatf("[%s] flags=%02h(exp %02h) code=%02h(exp %02h) pc=%0d",
                 tag, f, exp_flags, c, exp_code, p))
    end
  endtask

  task automatic wait_idle(input int max_clks = 500000);
    int n = 0;
    while (p_sequencer.probe_vif.busy && n < max_clks) begin
      @(negedge p_sequencer.probe_vif.clk);
      n++;
    end
    if (p_sequencer.probe_vif.busy)
      `uvm_error("WAIT_IDLE", $sformatf("Engine stayed busy > %0d clocks", max_clks))
  endtask

  task automatic load_program(input logic [31:0] words[$]);
    abort_cmd();
    clear_cmd();
    invalidate_cmd();
    foreach (words[i]) begin
      write_ins(i[5:0], words[i]);
    end
    p_sequencer.cov.sample_reload(0);
  endtask

  task automatic load_hex_file(input string fname, output int word_count);
    string full_path = {prog_dir, "/", fname};
    int fd;
    logic [31:0] w;
    logic [31:0] words[$];
    fd = $fopen(full_path, "r");
    if (fd == 0) `uvm_fatal("HEX_OPEN", $sformatf("Cannot open %s", full_path))
    while ($fscanf(fd, "%h", w) == 1) begin
      words.push_back(w);
    end
    $fclose(fd);
    word_count = words.size();
    load_program(words);
  endtask

  task automatic run_gpio_item(pf_gpio_item gtr);
    pf_item_seq#(pf_gpio_item) w = pf_item_seq#(pf_gpio_item)::type_id::create("gpio_w");
    w.item = gtr;
    w.start(p_sequencer.gpio_seqr);
  endtask
endclass

`endif
