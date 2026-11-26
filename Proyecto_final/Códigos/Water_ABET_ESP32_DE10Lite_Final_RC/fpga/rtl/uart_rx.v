// Receptor UART 8N1, 9600 baud a 50 MHz.
module uart_rx #(parameter integer CLOCK_HZ=50000000,
                 parameter integer BAUD=9600)(
    input wire clk, input wire reset_n, input wire rx_pin,
    output reg [7:0] data, output reg valid);
    localparam integer CPB = CLOCK_HZ / BAUD;
    localparam [1:0] IDLE=0, START=1, DATA=2, STOP=3;
    reg [1:0] state;
    reg rx_meta, rx_sync;
    reg [15:0] clocks;
    reg [2:0] bit_idx;
    reg [7:0] shift;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin rx_meta<=1; rx_sync<=1; end
        else begin rx_meta<=rx_pin; rx_sync<=rx_meta; end
    end
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state<=IDLE; clocks<=0; bit_idx<=0; shift<=0; data<=0; valid<=0;
        end else begin
            valid<=0;
            case (state)
                IDLE: if (!rx_sync) begin clocks<=CPB/2-1; state<=START; end
                START: if (clocks!=0) clocks<=clocks-1;
                       else if (!rx_sync) begin clocks<=CPB-1; bit_idx<=0; state<=DATA; end
                       else state<=IDLE;
                DATA: if (clocks!=0) clocks<=clocks-1;
                      else begin
                          shift[bit_idx]<=rx_sync;
                          clocks<=CPB-1;
                          if (bit_idx==7) state<=STOP;
                          else bit_idx<=bit_idx+1'b1;
                      end
                STOP: if (clocks!=0) clocks<=clocks-1;
                      else begin
                          if (rx_sync) begin data<=shift; valid<=1; end
                          state<=IDLE;
                      end
            endcase
        end
    end
endmodule
