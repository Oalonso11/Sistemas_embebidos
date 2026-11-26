// 11-byte UART protocol: A5, ph[15:0], turb[15:0], TDS[15:0], temp[15:0], mask, CRC8.
// Only commits sensor registers when CRC is correct (no partial/mixed frames).
// Packet TIMEOUT is inter-byte protection; the top separately has a link watchdog.
module packet_rx #(
  parameter integer CLOCK_HZ=50000000,
  parameter integer GAP_MS=30
)(
  input wire clk, input wire reset_n,
  input wire [7:0] rx_byte, input wire rx_valid,
  output reg [15:0] ph100,turb_adc,tds_ppm,temp100,
  output reg [7:0] sensor_status,
  output reg frame_valid,frame_error
);
  localparam integer GAP_CYCLES=(CLOCK_HZ/1000)*GAP_MS;
  reg receiving;
  reg [3:0] pos;
  reg [7:0] crc;
  reg [31:0] gap_count;
  reg [71:0] pending_data;
  function [7:0] crc_step;
    input [7:0] prev,dat;
    reg [7:0] temp;
    integer j;
    begin
      temp=prev ^ dat;
      for(j=0;j<8;j=j+1)
        if (temp[7]) temp=(temp<<1) ^ 8'h07;
        else temp=temp<<1;
      crc_step=temp;
    end
  endfunction
  always @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
      receiving<=0; pos<=0; crc<=0; gap_count<=0;pending_data<=0;
      ph100<=0; turb_adc<=0;tds_ppm<=0;temp100<=0;sensor_status<=0;
      frame_valid<=0; frame_error<=0;
    end else begin
      frame_valid<=0;
      frame_error<=0;
      if (receiving && !rx_valid) begin
        if (gap_count>=GAP_CYCLES-1) begin
          receiving<=0; gap_count<=0; pos<=0;
          frame_error<=1;
        end else gap_count<=gap_count+1'b1;
      end
      if (rx_valid) begin
        gap_count<=0;
        if (!receiving || gap_count>=GAP_CYCLES-1) begin
          if (rx_byte==8'hA5) begin
            receiving<=1;
            pos<=0;
            crc<=crc_step(8'h00,8'hA5);
          end else receiving<=0;
        end else if(pos==9) begin
          if (rx_byte==crc) begin
            {ph100,turb_adc,tds_ppm,temp100,sensor_status}<=pending_data;
            frame_valid<=1;
          end else frame_error<=1;
          receiving<=0;
        end else begin
          pending_data<={pending_data[63:0],rx_byte};
          crc<=crc_step(crc,rx_byte);
          pos<=pos+1'b1;
        end
      end
    end
  end
endmodule
