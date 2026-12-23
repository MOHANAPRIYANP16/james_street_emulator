`default_nettype none
module register_file(
 input wire clk, reset, busy, host_we, core_we,
 input wire [2:0] host_idx, r,
 input wire [7:0] host_data, result,
 output wire [7:0] rd, x
);
 reg [7:0] rf [0:7];
 integer i;
 assign rd = rf[host_idx];
 assign x = rf[r];
 always @(posedge clk) begin
   if(reset) begin
     for(i=0;i<8;i=i+1) rf[i] <= 0;
   end else if(busy) begin
     if(core_we) rf[r] <= result;
   end else if(host_we) rf[host_idx] <= host_data;
 end
endmodule
