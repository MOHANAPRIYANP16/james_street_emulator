`default_nettype none
`include "isa_defs.vh"
module gpio_bank(
 input wire clk, reset, start, release_pins, issue,
 input wire [3:0] op,
 input wire [7:0] uio_in, io_mask, io_value,
 output wire [7:0] uio_out, uio_oe,
 output wire unsafe_mode,
 output reg [7:0] pads
);
 reg [7:0] meta, dout, oe, od;
 assign unsafe_mode = op==`PF_SET_OD && |(oe & io_mask & (od ^ io_value));
 assign uio_out = dout & ~od;
 assign uio_oe = reset ? 8'b0 : oe & ~(od & dout);
 always @(posedge clk) begin
   meta <= reset ? 0 : uio_in;
   pads <= reset ? 0 : meta;
   if(reset || start) begin
     dout <= 0;
     oe <= 0;
     od <= 0;
   end else begin
     if(issue) case(op)
       `PF_SET_OUT,`PF_SHOUT,`PF_OUTREG: dout <= (dout & ~io_mask) | (io_value & io_mask);
       `PF_SET_OE: oe <= (oe & ~io_mask) | (io_value & io_mask);
       `PF_SET_OD: od <= (od & ~io_mask) | (io_value & io_mask);
       default: begin end
     endcase
     // Even a retiring SET_OE at PC 63 must yield to overflow.
     if(release_pins) oe <= 0;
   end
 end
endmodule
