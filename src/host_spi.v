`default_nettype none
`include "isa_defs.vh"
module host_spi(
 input wire clk, reset, busy, done, entry_valid,
 input wire [2:0] serial,
 input wire [7:0] code, rd,
 input wire [5:0] pc,
 output wire miso, start, aborting, clear, invalidate, ram_we, host_we,
 output wire [5:0] entry,
 output wire [2:0] host_idx,
 output reg [31:0] data,
 output wire [7:0] flags
);
 reg [7:0] cmd, addr;
 reg [5:0] count;
 reg occupied, err;
 wire finish;
 assign flags[7:5] = 0;
 assign flags[`PF_READY_BIT] = !busy;
 assign flags[`PF_ERROR_BIT] = err;
 assign flags[`PF_FAULT_BIT] = code!=`PF_OK;
 assign flags[`PF_DONE_BIT] = done;
 assign flags[`PF_BUSY_BIT] = busy;
 wire [23:0] status = {flags,code,2'b0,pc};
 assign entry = addr[5:0];
 assign host_idx = addr[2:0];
 // Combinational strobes sampled on the synchronized frame-end edge.
 wire idle_frame = !occupied && !busy;
 wire idle_commit = finish && idle_frame;
 assign ram_we = idle_commit && cmd==8'h10 && count==48 && addr<64;
 assign host_we = idle_commit && cmd==8'h11 && count==24 && addr<8;
 wire read_ok = idle_commit && cmd==8'h12 && count==24 && addr<8;
 wire status_ok = finish && cmd==8'h13 && count==32;
 assign start = idle_commit && cmd==8'h20 && count==16 && addr<64 && entry_valid;
 assign aborting = finish && cmd==8'h21 && count==8;
 assign clear = idle_commit && cmd==8'h22 && count==8;
 assign invalidate = idle_commit && cmd==8'h23 && count==8;
 always @(posedge clk) begin
   if(reset || clear || start) err <= 0;
   else if(finish && !(ram_we || host_we || read_ok || status_ok || aborting || invalidate))
     err <= 1;
 end

 reg [2:0] meta, sync;
 reg cs, sck, active;
 reg [23:0] tx;
 wire [7:0] byte_in = {data[6:0],sync[1]};
 assign finish = active && sync[2];
 assign miso = active && !sync[2] && tx[23];
 always @(posedge clk) begin
   meta <= serial;
   sync <= meta;
   cs <= sync[2];
   sck <= sync[0];
   if(reset) begin
     meta<=4; sync<=4; cs<=1; sck<=0;
     active<=0; count<=0; tx<=0; occupied<=0;
     cmd<=0; addr<=0; data<=0;
   end else if(sync[2]) active<=0;
   else if(cs) begin
     active<=1; occupied<=busy; count<=0;
     cmd<=0; addr<=0; data<=0; tx<=0;
   end else if(active) begin
     if(!sck && sync[0]) begin
       // Saturate one bit beyond the maximum legal frame to prevent wrap.
       if(count<49) count<=count+1'b1;
       data<={data[30:0],sync[1]};
       if(count==7) cmd<=byte_in;
       if(count==15) addr<=byte_in;
     end
     if(sck && !sync[0]) begin
       if(count==8 && cmd==8'h13) tx<=status;
       else if(count==16 && cmd==8'h12 && addr<8 && idle_frame) tx<={rd,16'b0};
       else tx<={tx[22:0],1'b0};
     end
   end
 end
endmodule
