// DE10-Lite top: ESP32 TX GPIO17 (3.3V) -> Arduino-header D2 -> UART -> FPGA ML.
// LEDR0 LOW, 1 REVIEW, 2 AVOID, 3 INVALID, 4 link, 5 model on,
// LEDR6 RX activity, LEDR7 error since last good frame, LEDR8 timeout, LEDR9 heartbeat.
module water_top #(
    parameter integer CLOCK_HZ=50000000,
    parameter integer BAUD=9600,
    parameter integer WATCHDOG_CYCLES=150000000,
    parameter integer MODEL_READY=1
)(
    input wire MAX10_CLK1_50, input wire KEY0, input wire ARDUINO_IO2,
    output wire [9:0] LEDR
);
    `include "model_coeffs.vh"
    reg [3:0] reset_pipe=4'b0000;
    always @(posedge MAX10_CLK1_50 or negedge KEY0)
       if (!KEY0) reset_pipe<=4'b0000;
       else reset_pipe<={reset_pipe[2:0],1'b1};
    wire reset_n=reset_pipe[3];

    wire [7:0] rx_data;
    wire rx_strobe, pkt_ok,pkt_bad;
    wire [15:0] ph_in,turb_in,tds_in,temp_in;
    wire [7:0] mask_in;
    uart_rx #(.CLOCK_HZ(CLOCK_HZ),.BAUD(BAUD)) rx0 (
       .clk(MAX10_CLK1_50),.reset_n(reset_n),.rx_pin(ARDUINO_IO2),
       .data(rx_data),.valid(rx_strobe));
    packet_rx #(.CLOCK_HZ(CLOCK_HZ)) packet0 (
       .clk(MAX10_CLK1_50),.reset_n(reset_n),.rx_byte(rx_data),.rx_valid(rx_strobe),
       .ph100(ph_in),.turb_adc(turb_in),.tds_ppm(tds_in),.temp100(temp_in),
       .sensor_status(mask_in),.frame_valid(pkt_ok),.frame_error(pkt_bad));

    // These registers preserve one coherent sample throughout the 3-cycle inference.
    reg [15:0] ph_sample,turb_sample,tds_sample,temp_sample;
    reg [7:0] mask_sample;
    always @(posedge MAX10_CLK1_50 or negedge reset_n) begin
      if(!reset_n) begin
        ph_sample<=0;turb_sample<=0;tds_sample<=0;temp_sample<=0;mask_sample<=0;
      end else if(pkt_ok) begin
        ph_sample<=ph_in; turb_sample<=turb_in; tds_sample<=tds_in;
        temp_sample<=temp_in; mask_sample<=mask_in;
      end
    end
    wire signed [15:0] xph,xturb,xtds,xtemp;
    features_q412 features0(
      .ph100(ph_sample),.turb_adc(turb_sample),.tds_ppm(tds_sample),
      .temp100(temp_sample),.x_ph(xph),.x_turb(xturb),.x_tds(xtds),.x_temp(xtemp));
    reg model_start;
    always @(posedge MAX10_CLK1_50 or negedge reset_n)
      if(!reset_n) model_start<=0;
      else model_start<=pkt_ok;
    wire [15:0] score;
    wire score_done;
    model_pipeline #(.BIAS(BIAS_Q12),.W_PH(W_PH_Q12),.W_TURB(W_TURB_Q12),
                     .W_TDS(W_TDS_Q12),.W_TEMP(W_TEMP_Q12)) ml0(
       .clk(MAX10_CLK1_50),.reset_n(reset_n),.start(model_start),
       .x_ph(xph),.x_turb(xturb),.x_tds(xtds),.x_temp(xtemp),
       .score_q12(score),.done(score_done));
    wire [1:0] predicted;
    water_decision #(.MODEL_READY(MODEL_READY),
                     .T_REVIEW(T_REVIEW_Q12),.T_AVOID(T_AVOID_Q12)) decision0(
       .ph100(ph_sample),.turb_adc(turb_sample),.tds_ppm(tds_sample),
       .temp100(temp_sample),.status(mask_sample),.model_score(score),.state(predicted));

    reg [1:0] visible_state;
    reg link_ok, error_seen, timeout_seen;
    reg [31:0] watchdog;
    reg [22:0] rx_light_count;
    reg [31:0] heartbeat_count;
    reg heartbeat;
    always @(posedge MAX10_CLK1_50 or negedge reset_n) begin
      if(!reset_n) begin
        visible_state<=2'd3;link_ok<=0;error_seen<=0;timeout_seen<=0;
        watchdog<=0;rx_light_count<=0;heartbeat_count<=0;heartbeat<=0;
      end else begin
        if (heartbeat_count>= (CLOCK_HZ/2)-1) begin
          heartbeat_count<=0;heartbeat<=~heartbeat;
        end else heartbeat_count<=heartbeat_count+1'b1;
        if(rx_strobe) rx_light_count<=CLOCK_HZ/20;
        else if(rx_light_count!=0) rx_light_count<=rx_light_count-1'b1;
        if(watchdog<WATCHDOG_CYCLES) watchdog<=watchdog+1'b1;
        if(pkt_bad) begin
          visible_state<=2'd3;link_ok<=0;error_seen<=1;
        end else if(pkt_ok) begin
          watchdog<=0;error_seen<=0;timeout_seen<=0;
          // Classification is updated only after the registered score is ready.
          link_ok<=1;
        end else if(watchdog>=WATCHDOG_CYCLES-1) begin
          visible_state<=2'd3; link_ok<=0;timeout_seen<=1;
        end else if(score_done && link_ok) begin
          visible_state<=predicted;
        end
      end
    end
    assign LEDR[0]=(visible_state==2'd0);
    assign LEDR[1]=(visible_state==2'd1);
    assign LEDR[2]=(visible_state==2'd2);
    assign LEDR[3]=(visible_state==2'd3);
    assign LEDR[4]=link_ok;
    assign LEDR[5]=(MODEL_READY!=0);
    assign LEDR[6]=(rx_light_count!=0);
    assign LEDR[7]=error_seen;
    assign LEDR[8]=timeout_seen;
    assign LEDR[9]=heartbeat;
endmodule
