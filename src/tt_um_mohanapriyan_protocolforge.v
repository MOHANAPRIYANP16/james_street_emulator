`default_nettype none
`include "isa_defs.vh"
/*
 * Copyright (c) 2026 Mohanapriyan
 * SPDX-License-Identifier: Apache-2.0
 */


module tt_um_mohanapriyan_protocolforge (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // Low masks OE immediately and resets state on the next rising edge
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

 wire reset = !rst_n || !ena;
 wire busy, done, start, aborting, clear, invalidate, ram_we, host_we;
 wire loaded, entry_valid, core_we, issue, release_pins, unsafe_mode, miso;
 wire [2:0] r, host_idx;
 wire [3:0] op;
 wire [5:0] entry, pc;
 wire [7:0] flags, code, rd, x, result, pads, io_mask, io_value;
 wire [31:0] data, ins;
 assign uo_out = {2'b0,flags[`PF_ERROR_BIT],flags[`PF_FAULT_BIT],
                  flags[`PF_DONE_BIT],flags[`PF_BUSY_BIT],flags[`PF_READY_BIT],
                  miso & ~ui_in[2]};

 host_spi host (
   .clk(clk), .reset(reset), .busy(busy), .done(done), .entry_valid(entry_valid),
   .serial(ui_in[2:0]),
   .code(code), .rd(rd),
   .pc(pc),
   .miso(miso), .start(start), .aborting(aborting), .clear(clear), .invalidate(invalidate), .ram_we(ram_we), .host_we(host_we),
   .entry(entry),
   .host_idx(host_idx),
   .data(data),
   .flags(flags)
 );

 protocol_engine engine (
   .clk(clk), .reset(reset), .start(start), .aborting(aborting), .clear(clear), .loaded(loaded), .unsafe_mode(unsafe_mode),
   .entry(entry),
   .ins(ins),
   .x(x), .pads(pads),
   .pc(pc),
   .busy(busy), .done(done),
   .code(code),
   .op(op),
   .r(r),
   .core_we(core_we), .issue(issue), .release_pins(release_pins),
   .result(result),
   .io_mask(io_mask), .io_value(io_value)
 );

 program_ram memory (
   .clk(clk), .reset(reset), .invalidate(invalidate), .ram_we(ram_we),
   .pc(pc), .entry(entry),
   .data(data),
   .ins(ins),
   .loaded(loaded), .entry_valid(entry_valid)
 );

 register_file registers (
   .clk(clk), .reset(reset), .busy(busy), .host_we(host_we), .core_we(core_we),
   .host_idx(host_idx), .r(r),
   .host_data(data[7:0]), .result(result),
   .rd(rd), .x(x)
 );

 gpio_bank gpio (
   .clk(clk), .reset(reset), .start(start), .release_pins(release_pins), .issue(issue),
   .op(op),
   .uio_in(uio_in), .io_mask(io_mask), .io_value(io_value),
   .uio_out(uio_out), .uio_oe(uio_oe),
   .unsafe_mode(unsafe_mode),
   .pads(pads)
 );
endmodule
