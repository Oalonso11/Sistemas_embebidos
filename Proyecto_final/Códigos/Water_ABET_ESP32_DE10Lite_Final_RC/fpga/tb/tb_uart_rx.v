// Testbench del receptor UART.
`timescale 1ns/1ps
module tb_uart_rx;
reg clk=0, reset_n=0, rx_pin=1;
wire [7:0] data;
wire valid;
integer i;
uart_rx #(.CLOCK_HZ(50000000),.BAUD(9600)) dut(clk,reset_n,rx_pin,data,valid);
always #10 clk=~clk;
localparam integer BIT_NS=104167;
task send_uart(input [7:0] value);
 begin
   rx_pin=0; #(BIT_NS);
   for (i=0;i<8;i=i+1) begin rx_pin=value[i]; #(BIT_NS); end
   rx_pin=1; #(BIT_NS);
 end
endtask
initial begin
 #100; reset_n=1;
 send_uart(8'hA5);
 if (data!==8'hA5) $fatal(1,"UART: esperaba A5, recibido %02x",data);
 send_uart(8'h3C);
 if (data!==8'h3C) $fatal(1,"UART: esperaba 3C, recibido %02x",data);
 $display("PASS: UART RX 9600 8N1"); $finish;
end
endmodule
