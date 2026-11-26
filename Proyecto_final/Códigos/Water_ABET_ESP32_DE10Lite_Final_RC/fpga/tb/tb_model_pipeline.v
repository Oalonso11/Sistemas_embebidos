`timescale 1ns/1ps
module tb_model_pipeline;
 `include "model_coeffs.vh"
 reg clk=0,reset_n=0,start=0;
 reg signed [15:0] xph,xturb,xtds,xtemp;
 wire [15:0] out;
 wire done;
 wire [15:0] reference;
 integer i,errors=0;
 model_q412 #(.BIAS(BIAS_Q12),.W_PH(W_PH_Q12),.W_TURB(W_TURB_Q12),
      .W_TDS(W_TDS_Q12),.W_TEMP(W_TEMP_Q12)) ref0(
      .x_ph(xph),.x_turb(xturb),.x_tds(xtds),.x_temp(xtemp),.score_q12(reference));
 model_pipeline #(.BIAS(BIAS_Q12),.W_PH(W_PH_Q12),.W_TURB(W_TURB_Q12),
      .W_TDS(W_TDS_Q12),.W_TEMP(W_TEMP_Q12)) dut(
      .clk(clk),.reset_n(reset_n),.start(start),.x_ph(xph),.x_turb(xturb),
      .x_tds(xtds),.x_temp(xtemp),.score_q12(out),.done(done));
 always #10 clk=~clk;
 task check(input signed [15:0] a,b,c,d);
  reg [15:0] expected;
  begin
   @(negedge clk); xph=a;xturb=b;xtds=c;xtemp=d;start=1;
   #1; expected=reference;
   @(negedge clk);start=0;
   wait(done==1);
   #1;
   if(out!==expected) begin
     $display("FAIL pipeline got=%d expected=%d",out,expected);errors=errors+1;
   end
   @(negedge clk);
  end
 endtask
 initial begin
  xph=0;xturb=0;xtds=0;xtemp=0;
  #70;reset_n=1;
  check(100,492,200,0);
  check(100,492,700,0);
  check(100,492,800,0);
  check(1200,2700,3300,2500);
  check(0,0,0,0);
  if(errors!=0) $fatal(1,"pipeline mismatches=%d",errors);
  $display("PASS pipeline reference bit-exact");$finish;
 end
endmodule
