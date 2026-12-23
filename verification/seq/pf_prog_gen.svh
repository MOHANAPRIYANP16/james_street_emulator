`default_nettype wire
// ============================================================================
// pf_prog_gen.svh - ISA encoders & constrained-random bounded program generator
// ============================================================================
`ifndef PF_PROG_GEN_SVH
`define PF_PROG_GEN_SVH

function automatic logic [31:0] enc_nop();
  return 32'h0000_0000;
endfunction

function automatic logic [31:0] enc_set_out(input logic [7:0] mask, input logic [7:0] val);
  return {OP_SET_OUT, 12'd0, mask, val};
endfunction

function automatic logic [31:0] enc_set_oe(input logic [7:0] mask, input logic [7:0] val);
  return {OP_SET_OE, 12'd0, mask, val};
endfunction

function automatic logic [31:0] enc_set_od(input logic [7:0] mask, input logic [7:0] val);
  return {OP_SET_OD, 12'd0, mask, val};
endfunction

function automatic logic [31:0] enc_wait(input logic [23:0] n);
  return {OP_WAIT, 4'd0, n};
endfunction

function automatic logic [31:0] enc_movi(input logic [2:0] r, input logic [7:0] imm);
  return {OP_MOVI, r, 17'd0, imm};
endfunction

function automatic logic [31:0] enc_shout(input logic [2:0] r, input logic [2:0] pin, input logic dir);
  return {OP_SHOUT, r, pin, dir, 21'd0};
endfunction

function automatic logic [31:0] enc_shin(input logic [2:0] r, input logic [2:0] pin, input logic dir);
  return {OP_SHIN, r, pin, dir, 21'd0};
endfunction

function automatic logic [31:0] enc_sample(input logic [2:0] r);
  return {OP_SAMPLE, r, 25'd0};
endfunction

function automatic logic [31:0] enc_djnz(input logic [2:0] r, input logic [5:0] addr);
  return {OP_DJNZ, r, 19'd0, addr};
endfunction

function automatic logic [31:0] enc_jmp(input logic [5:0] addr);
  return {OP_JMP, 22'd0, addr};
endfunction

function automatic logic [31:0] enc_br_pin(input logic [2:0] pin, input logic val, input logic [5:0] addr);
  return {OP_BR_PIN, pin, val, 18'd0, addr};
endfunction

function automatic logic [31:0] enc_wait_pin(input logic [2:0] pin, input logic val, input logic [23:0] to);
  return {OP_WAIT_PIN, pin, val, to};
endfunction

function automatic logic [31:0] enc_outreg(input logic [2:0] r, input logic [7:0] mask);
  return {OP_OUTREG, r, 17'd0, mask};
endfunction

function automatic logic [31:0] enc_halt();
  return 32'hE000_0000;
endfunction

function automatic logic [31:0] enc_trap(input logic [6:0] code);
  return {OP_TRAP, 21'd0, code};
endfunction

// Constrained-random bounded program generator with optional fault injection
class pf_prog_gen extends uvm_object;
  `uvm_object_utils(pf_prog_gen)

  rand int prog_len;
  rand bit inject_illegal;
  rand bit inject_trap;
  rand bit inject_timeout;
  rand bit inject_unsafe_od;
  rand bit inject_overflow;
  logic [31:0] words[$];

  constraint c_prog {
    prog_len inside {[8:40]};
    soft inject_illegal   == 1'b0;
    soft inject_trap      == 1'b0;
    soft inject_timeout   == 1'b0;
    soft inject_unsafe_od == 1'b0;
    soft inject_overflow  == 1'b0;
  }

  function new(string name = "pf_prog_gen");
    super.new(name);
  endfunction

  function void build_program();
    logic [2:0]  r, pin;
    logic [7:0]  m, v;
    logic [23:0] w;
    logic [5:0]  tgt;
    int choice;
    bit dir;

    words.delete();
    if (inject_unsafe_od) begin
      words.push_back(enc_set_oe(8'h01, 8'h01));
      words.push_back(enc_set_od(8'h01, 8'h01));
      words.push_back(enc_halt());
      return;
    end
    if (inject_overflow) begin
      for (int i = 0; i < 63; i++) words.push_back(enc_nop());
      words.push_back(enc_movi(3'd3, 8'hA5));
      return;
    end

    for (int i = 0; i < prog_len; i++) begin
      r   = $urandom_range(0, 7);
      pin = $urandom_range(0, 7);
      m   = $urandom_range(0, 255);
      v   = $urandom_range(0, 255);
      dir = $urandom_range(0, 1);
      w   = $urandom_range(1, 8);
      tgt = (i + 1 < prog_len) ? $urandom_range(i + 1, prog_len - 1) : prog_len;
      choice = $urandom_range(0, 11);
      case (choice)
        0:  words.push_back(enc_nop());
        1:  words.push_back(enc_set_out(m, v));
        2:  words.push_back(enc_set_oe(m, 8'h00)); // keep safe for random OD
        3:  words.push_back(enc_set_od(m, v));
        4:  words.push_back(enc_wait(w));
        5:  words.push_back(enc_movi(r, v));
        6:  words.push_back(enc_shout(r, pin, dir));
        7:  words.push_back(enc_shin(r, pin, dir));
        8:  words.push_back(enc_sample(r));
        9:  words.push_back(enc_outreg(r, m));
        10: words.push_back(enc_br_pin(pin, dir, tgt));
        11: words.push_back(enc_jmp(tgt));
        default: words.push_back(enc_nop());
      endcase
    end

    if (inject_illegal) begin
      words.push_back(32'h0000_0001);
    end else if (inject_trap) begin
      words.push_back(enc_trap($urandom_range(0, 127)));
    end else if (inject_timeout) begin
      words.push_back(enc_wait_pin(3'd0, 1'b0, 24'd3));
    end
    words.push_back(enc_halt());
  endfunction
endclass

`endif
