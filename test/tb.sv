`timescale 1ns/1ps
module tb;
 reg clk=0,rst=0,ena=1;
 reg [7:0] ui=4,ext=255;
 wire [7:0] uo,o,e;
 wire [7:0] bus=(o&e)|(ext&~e);
 tt_um_mohanapriyan_protocolforge d(ui,uo,bus,o,e,ena,clk,rst);
 always #25 clk=~clk;
 integer t=0,k,j,last,phase=0;
 reg [47:0] rx;
 reg [7:0] prev,got;
 reg monitor=0;
 always @(negedge clk) begin
   t=t+1;
   if(monitor && ((o&e)!=0 || (e&252)!=0)) $fatal(1,"OD");
   if((!rst || !ena || uo[4]) && e!==0) $fatal(1,"unsafe");
 end
 // Check arbitration and binding at the actual child module interfaces.
 always @(posedge clk) if(rst && ena) begin
   if(d.host.host_we && d.engine.busy) $fatal(1,"host/core collision");
   if(d.memory.ram_we && d.engine.busy) $fatal(1,"live RAM update");
   if(d.registers.core_we && !d.engine.busy) $fatal(1,"idle core write");
   if(|(d.gpio.od & o)) $fatal(1,"open drain high");
 end
 initial #2000000000 $fatal(1,"watchdog");
 task tick; begin @(negedge clk); #1; end endtask
 task frame(input integer n,input [255:0] value);
   integer b;
   begin
     tick; #(phase); ui=0; rx=0;
     for(b=n-1;b>=0;b=b-1) begin
       ui[1]=value[b];
       if(b==n-1) #200; else #500;
       ui[0]=1; rx={rx[46:0],uo[0]};
       #500; ui[0]=0;
     end
     #200; ui=4;
     repeat(3) tick;
     if(uo[0]!==0) $fatal(1,"MISO");
   end
 endtask
 task expect_status(input [7:0] flags,input [7:0] code);
   begin
     frame(32,32'h13000000);
     if(rx[23:8]!=={flags,code}) $fatal(1,"status %h expected %h %h",rx,flags,code);
   end
 endtask
 task finish_ok;
   begin
     while(uo[2]) tick;
     if(uo!==10) $fatal(1,"state %h code %h pc %d",uo,d.code,d.pc);
   end
 endtask
 task readback(input [7:0] a,input [7:0] val);
   begin
     frame(24,{8'h12,a,8'b0});
     if(rx[23:0]!=={16'b0,val}) $fatal(1,"read %h expected %h",rx,val);
   end
 endtask
 task uart_tx(input integer period,input [7:0] val);
   integer i;
   reg [9:0] bits;
   begin
     bits={1'b1,val,1'b0};
     wait(e==1); if(o!==1) $fatal(1,"idle");
     wait(o==0);
     for(i=0;i<10*period;i=i+1) begin
       tick;
       if(e!==1 || o!==bits[i/period]) $fatal(1,"TX tick %d",i);
     end
     finish_ok;
     if(o!==1 || e!==1) $fatal(1,"halt hold");
   end
 endtask
 task uart_rx(input integer period,input [7:0] val,input bad);
   integer i;
   reg [9:0] bits;
   begin
     bits={!bad,val,1'b0};
     repeat(11) tick;
     for(i=0;i<10;i=i+1) begin
       ext[1]=bits[i]; repeat(period) tick;
     end
     ext=255;
     if(bad) expect_status(20,129);
     else begin finish_ok; readback(1,val); end
   end
 endtask
 task spi(input integer h,input [7:0] tx,input [7:0] reply);
   integer i,a;
   begin
     wait(e==11); if(o!==8) $fatal(1,"SPI idle");
     wait(!o[3]); tick;
     for(i=7;i>=0;i=i-1) begin
       ext[2]=reply[i];
       for(a=1;a<=2*h;a=a+1) begin
         if(i!=7 || a!=1) tick;
         if(o[3] || e!==11 || o[0]!==((a>=h && a<2*h)?1'b1:1'b0))
           $fatal(1,"SPI timing bit %d a %d o %h",i,a,o);
         if(a>=3 && o[1]!==tx[i]) $fatal(1,"MOSI");
       end
     end
     while(!o[3]) begin tick; if(o[0]) $fatal(1,"extra edge"); end
     ext=255; finish_ok; readback(1,reply);
   end
 endtask
 task i2c(input rd,input integer reject,input integer stretch,input [7:0] payload);
   integer i,fall,rise,stopbit;
   reg [7:0] address;
   begin
     address=8'ha0+rd; monitor=1;
     wait(bus[1:0]==1); tick; last=t;
     wait(!bus[0]); tick;
     if(t-last<100) $fatal(1,"START hold");
     stopbit=reject==9?9:18;
     for(i=1;i<=stopbit;i=i+1) begin
       fall=t;
       if(i==9 || (i==18 && !rd)) ext[1]=(reject==i);
       else if(i>=10 && i<=17 && rd) ext[1]=payload[17-i];
       else ext[1]=1;
       if(i==4) begin
         ext[0]=0; repeat(stretch) tick; ext[0]=1;
       end
       while(!bus[0]) tick;
       rise=t;
       if(rise-fall<100 || (i==4 && rise-fall<stretch)) $fatal(1,"SCL low");
       if(i<=8 && bus[1]!==address[8-i]) $fatal(1,"address");
       if(i>=10 && i<=17 && bus[1]!==payload[17-i]) $fatal(1,"data");
       if((i==9 || i==18 || (rd && i>9)) && e[1]) $fatal(1,"release");
       if(i==18 && rd && !bus[1]) $fatal(1,"final NACK");
       prev=bus;
       while(bus[0]) begin tick; if(bus[1]!=prev[1]) $fatal(1,"SDA hold"); end
       if(t-rise<100) $fatal(1,"SCL high");
     end
     ext=255;
     while(!bus[0]) tick;
     if(bus[1]) $fatal(1,"missing STOP setup");
     last=t;
     while(!bus[1]) begin tick; if(!bus[0]) $fatal(1,"extra SCL"); end
     if(t-last<100) $fatal(1,"STOP setup");
     finish_ok; monitor=0;
     readback(2,reject!=0);
     if(rd && !reject) readback(1,payload);
   end
 endtask
 initial begin
   repeat(6) tick; rst=1; repeat(5) tick;
   `include "cases.svh"
   $display("PASS all checks at %d cycles",t);
   $finish;
 end
endmodule
