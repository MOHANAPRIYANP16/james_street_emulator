`default_nettype none
`include "isa_defs.vh"
module protocol_engine(
 input wire clk, reset, start, aborting, clear, loaded, unsafe_mode,
 input wire [5:0] entry,
 input wire [31:0] ins,
 input wire [7:0] x, pads,
 output reg [5:0] pc,
 output reg busy, done,
 output reg [7:0] code,
 output wire [3:0] op,
 output wire [2:0] r,
 output wire core_we, issue, release_pins,
 output reg [7:0] result,
 output wire [7:0] io_mask, io_value
);
 reg [23:0] left;
 assign op = ins[31:28];
 assign r = ins[27:25];
 wire [2:0] pin = ins[24:22];
 wire [7:0] imm = ins[7:0];
 wire match = pads[r]==ins[24];
 wire [23:0] ticks = left==0 ? ins[23:0] : left;
 reg illegal;
 always @* begin
   case(op)
    `PF_NOP,`PF_HALT: illegal=|ins[27:0];
    `PF_SET_OUT,`PF_SET_OE,`PF_SET_OD: illegal=|ins[27:16];
    `PF_WAIT: illegal=|ins[27:24] || !ins[23:0];
    `PF_MOVI,`PF_OUTREG: illegal=|ins[24:8];
    `PF_SHOUT,`PF_SHIN: illegal=|ins[20:0];
    `PF_SAMPLE: illegal=|ins[24:0];
    `PF_DJNZ: illegal=|ins[24:6];
    `PF_JMP: illegal=|ins[27:6];
    `PF_BR_PIN: illegal=|ins[23:6];
    `PF_WAIT_PIN: illegal=!ins[23:0];
    `PF_TRAP: illegal=|ins[27:7];
    default: illegal=1;
   endcase
 end

 wire taken = op==`PF_JMP || (op==`PF_DJNZ && x>1) || (op==`PF_BR_PIN && match);
 wire waiting = (op==`PF_WAIT && ticks>1) || (op==`PF_WAIT_PIN && !match);
 reg [7:0] reason;
 always @* begin
   reason = `PF_OK;
   if(aborting) reason = `PF_ABORT;
   else if(busy) begin
     if(!loaded) reason = `PF_INVALID;
     else if(illegal || unsafe_mode) reason = `PF_ILLEGAL;
     else if(op==`PF_TRAP) reason = `PF_USER | {1'b0,ins[6:0]};
     else if(op==`PF_WAIT_PIN && !match && ticks==1) reason = `PF_TIMEOUT;
     else if(pc==63 && !taken && !waiting && op!=`PF_HALT) reason = `PF_OVERFLOW;
   end
 end
 assign release_pins = reason!=`PF_OK;
 // A fall-through fault occurs after instruction side effects.
 assign issue = busy && (!release_pins || reason==`PF_OVERFLOW) && !waiting && op!=`PF_HALT;
 assign core_we = issue && (op==`PF_MOVI || op==`PF_SHOUT || op==`PF_SHIN ||
                            op==`PF_SAMPLE || (op==`PF_DJNZ && x!=0));
 always @* begin
   case(op)
     `PF_SHOUT: result = ins[21] ? x<<1 : x>>1;
     `PF_SHIN: result = ins[21] ? {x[6:0],pads[pin]} : {pads[pin],x[7:1]};
     `PF_SAMPLE: result = pads;
     `PF_DJNZ: result = x-1'b1;
     default: result = imm;
   endcase
 end
 assign io_mask = op==`PF_SHOUT ? (8'b1<<pin) : op==`PF_OUTREG ? imm : ins[15:8];
 assign io_value = op==`PF_SHOUT ? {8{ins[21] ? x[7] : x[0]}} : op==`PF_OUTREG ? x : imm;

 always @(posedge clk) begin
   if(reset || start) begin
     pc <= reset ? 0 : entry;
     busy <= !reset;
     done <= 0;
     code <= `PF_OK;
     left <= 0;
   end else if(release_pins) begin
     busy <= 0;
     done <= 0;
     code <= reason;
     left <= 0;
   end else if(clear) begin
     done <= 0;
     code <= `PF_OK;
   end else if(busy) begin
     if(op==`PF_HALT) begin
       busy <= 0;
       done <= 1;
     end else if(waiting) left <= ticks-1'b1;
     else begin
       left <= 0;
       pc <= taken ? ins[5:0] : pc+1'b1;
     end
   end
 end
endmodule
