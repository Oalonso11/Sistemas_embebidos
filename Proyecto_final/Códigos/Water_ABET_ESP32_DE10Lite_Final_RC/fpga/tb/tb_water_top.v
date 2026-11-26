`timescale 1ns/1ps
// Accelerated clock/baud test of the complete hardware UART -> ML -> LED path.
module tb_water_top;
 reg clk=0,key=0,rx=1;
 wire [9:0] led;
 integer k;
 localparam integer BIT_NS=10000;  // 1 MHz clock / 100 kbaud = 10 clk/bit.
 water_top #(.CLOCK_HZ(1000000),.BAUD(100000),
             .WATCHDOG_CYCLES(5000)) dut(
             .MAX10_CLK1_50(clk),.KEY0(key),.ARDUINO_IO2(rx),.LEDR(led));
 always #500 clk=~clk;
 function [7:0] crc_step;
 input [7:0] prev,dat;
 reg [7:0] c;
 integer j;
 begin
  c=prev^dat;
  for(j=0;j<8;j=j+1) c=c[7]?((c<<1)^8'h07):(c<<1);
  crc_step=c;
 end
 endfunction
 task send_uart(input [7:0] b);
 begin
   rx=0;#(BIT_NS);
   for(k=0;k<8;k=k+1) begin rx=b[k];#(BIT_NS);end
   rx=1;#(BIT_NS);
 end
 endtask
 task send_frame(input [15:0] ph,turb,tds,temp,input [7:0] mask,input corrupt);
 reg [7:0] c;
 begin
   c=0;
   send_uart(8'hA5);c=crc_step(c,8'hA5);
   send_uart(ph[15:8]);c=crc_step(c,ph[15:8]);
   send_uart(ph[7:0]);c=crc_step(c,ph[7:0]);
   send_uart(turb[15:8]);c=crc_step(c,turb[15:8]);
   send_uart(turb[7:0]);c=crc_step(c,turb[7:0]);
   send_uart(tds[15:8]);c=crc_step(c,tds[15:8]);
   send_uart(tds[7:0]);c=crc_step(c,tds[7:0]);
   send_uart(temp[15:8]);c=crc_step(c,temp[15:8]);
   send_uart(temp[7:0]);c=crc_step(c,temp[7:0]);
   send_uart(mask);c=crc_step(c,mask);
   send_uart(c^(corrupt?8'h01:8'h00));
 end
 endtask
 task check(input [1:0] expect, input exp_link);
 begin
   #5000;
   if (led[3:0] !== (4'b0001 << expect))
     $fatal(1,"LED state incorrect state=%0d LEDs=%b",expect,led[3:0]);
   if (led[4] !== exp_link)
     $fatal(1,"link incorrect LEDs=%b",led);
 end
 endtask
 initial begin
   #8000;key=1;
   #8000;
   check(3,0); // startup INVALID
   send_frame(725,900,50,2500,8'h0F,0);check(0,1);
   send_frame(725,900,175,2500,8'h0F,0);check(1,1);
   send_frame(725,900,200,2500,8'h0F,0);check(2,1);
   send_frame(725,900,50,2500,8'h0E,0);check(3,1);
   send_frame(725,900,50,2500,8'h0F,1);check(3,0);
   if(led[7]!==1) $fatal(1,"crc LED7 not latched");
   send_frame(725,900,50,2500,8'h0F,0);check(0,1);
   #6000000;check(3,0);
   if(led[8]!==1) $fatal(1,"watchdog LED8 not latched");
   $display("PASS water_top: serial -> parser -> ML -> LED (4 classes), crc and watchdog");
   $finish;
 end
endmodule
