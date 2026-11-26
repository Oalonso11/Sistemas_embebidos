// Regresión lineal Q4.12: score = clip(B + suma W*x).
module model_q412 #(
    parameter signed [15:0] BIAS=16'sd2048,
    parameter signed [15:0] W_PH=16'sd0,
    parameter signed [15:0] W_TURB=16'sd0,
    parameter signed [15:0] W_TDS=16'sd0,
    parameter signed [15:0] W_TEMP=16'sd0
)(
    input wire signed [15:0] x_ph, x_turb, x_tds, x_temp,
    output reg [15:0] score_q12
);
    wire signed [47:0] total = ($signed(BIAS) <<< 12)
                                + ($signed(W_PH)*$signed(x_ph))
                                + ($signed(W_TURB)*$signed(x_turb))
                                + ($signed(W_TDS)*$signed(x_tds))
                                + ($signed(W_TEMP)*$signed(x_temp));
    wire signed [47:0] shifted = total >>> 12;
    always @* begin
        if (shifted < 0) score_q12=0;
        else if (shifted > 48'sd4096) score_q12=16'd4096;
        else score_q12=shifted[15:0];
    end
endmodule
