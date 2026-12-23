`default_nettype none
module program_ram(
 input wire clk, reset, invalidate, ram_we,
 input wire [5:0] pc, entry,
 input wire [31:0] data,
 output wire [31:0] ins,
 output wire loaded, entry_valid
);
 reg [31:0] ram [0:63];
 reg [63:0] valid;
 // Combinational fetch keeps issue latency independent of host activity.
 assign ins = ram[pc];
 assign loaded = valid[pc];
 assign entry_valid = valid[entry];
 always @(posedge clk) begin
   if(reset || invalidate) valid <= 0;
   else if(ram_we) begin
     ram[entry] <= data;
     valid[entry] <= 1;
   end
 end
endmodule
