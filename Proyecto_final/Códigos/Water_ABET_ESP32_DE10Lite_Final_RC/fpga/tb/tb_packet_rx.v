`timescale 1ns/1ps
module tb_packet_rx;
reg clk=0, reset_n=0, rx_valid=0;
reg [7:0] rx_byte=0;
wire [15:0] ph100,turb_adc,tds_ppm,temp100;
wire [7:0] sensor_status;
wire frame_valid,frame_error;
integer good_count=0,bad_count=0;
packet_rx #(.CLOCK_HZ(1000000),.GAP_MS(5)) dut(
 .clk(clk),.reset_n(reset_n),.rx_byte(rx_byte),.rx_valid(rx_valid),
 .ph100(ph100),.turb_adc(turb_adc),.tds_ppm(tds_ppm),
 .temp100(temp100),.sensor_status(sensor_status),
 .frame_valid(frame_valid),.frame_error(frame_error));
always #10 clk=~clk;
always @(posedge clk) begin
 if(frame_valid) good_count=good_count+1;
 if(frame_error) bad_count=bad_count+1;
end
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
task send_byte(input [7:0] b);
 begin @(negedge clk);rx_byte=b;rx_valid=1;
       @(negedge clk);rx_valid=0;end
endtask
task send_frame(input [15:0] ph,turb,tds,t,
                input [7:0] status,input bad_crc);
 reg [7:0] c;
 begin
 c=0;
 send_byte(8'hA5);c=crc_step(c,8'hA5);
 send_byte(ph[15:8]);c=crc_step(c,ph[15:8]);
 send_byte(ph[7:0]);c=crc_step(c,ph[7:0]);
 send_byte(turb[15:8]);c=crc_step(c,turb[15:8]);
 send_byte(turb[7:0]);c=crc_step(c,turb[7:0]);
 send_byte(tds[15:8]);c=crc_step(c,tds[15:8]);
 send_byte(tds[7:0]);c=crc_step(c,tds[7:0]);
 send_byte(t[15:8]);c=crc_step(c,t[15:8]);
 send_byte(t[7:0]);c=crc_step(c,t[7:0]);
 send_byte(status);c=crc_step(c,status);
 send_byte(c^(bad_crc?8'h01:8'h00));
 end
endtask
initial begin
 #80;reset_n=1;
 send_frame(725,900,50,2500,8'h0F,0);
 #40;
 if(good_count!=1 || ph100!=725 || tds_ppm!=50 || temp100!=2500)
   $fatal(1,"Trama valida incorrecta");
 send_frame(400,200,900,3000,8'h0F,1);
 #40;
 if(bad_count!=1 || ph100!=725 || tds_ppm!=50)
   $fatal(1,"CRC debe rechazar trama y conservar ultimo estado bueno");
 // Un frame que se interrumpe debe emitir error después de GAP_MS.
 send_byte(8'hA5);send_byte(8'h01);
 #7000000;
 if(bad_count!=2) $fatal(1,"Timeout entre bytes no detectado");
 send_frame(725,900,50,2500,8'h0F,0);
 #40;
 if(good_count!=2) $fatal(1,"Fallo recuperación después de timeout");
 $display("PASS packet CRC + atomic commit + gap timeout + recovery");$finish;
end
endmodule
