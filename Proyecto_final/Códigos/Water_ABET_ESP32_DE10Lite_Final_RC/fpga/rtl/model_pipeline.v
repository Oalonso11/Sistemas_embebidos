// Hardware inference: parallel products + registered accumulation + saturation.
// Coefficients trained offline, Q4.12 signed (16-bit); output is [0, 4096].
// At most four 16x16 multipliers; timing/resource targets require Quartus report.
module model_pipeline #(
  parameter signed [15:0] BIAS=16'sd0,
  parameter signed [15:0] W_PH=16'sd0,
  parameter signed [15:0] W_TURB=16'sd0,
  parameter signed [15:0] W_TDS=16'sd0,
  parameter signed [15:0] W_TEMP=16'sd0
)(
  input wire clk, input wire reset_n, input wire start,
  input wire signed [15:0] x_ph,x_turb,x_tds,x_temp,
  output reg [15:0] score_q12,
  output reg done
);
  reg signed [31:0] p_ph,p_turb,p_tds,p_temp;
  reg signed [47:0] acc;
  reg stage1,stage2;
  // Products are 32-bit signed; explicit sign extension avoids silent unsigned addition.
  wire signed [47:0] total = ({{32{BIAS[15]}},BIAS} <<< 12)
      + {{16{p_ph[31]}},p_ph} + {{16{p_turb[31]}},p_turb}
      + {{16{p_tds[31]}},p_tds} + {{16{p_temp[31]}},p_temp};
  wire signed [47:0] shifted = acc >>> 12;
  always @(posedge clk or negedge reset_n) begin
    if (!reset_n) begin
      p_ph<=0; p_turb<=0; p_tds<=0; p_temp<=0;
      acc<=0; stage1<=0; stage2<=0; done<=0; score_q12<=0;
    end else begin
      stage1<=start;
      stage2<=stage1;
      done<=stage2;
      if (start) begin
        p_ph <= $signed(W_PH) * $signed(x_ph);
        p_turb <= $signed(W_TURB) * $signed(x_turb);
        p_tds <= $signed(W_TDS) * $signed(x_tds);
        p_temp <= $signed(W_TEMP) * $signed(x_temp);
      end
      if (stage1) acc<=total;
      if (stage2) begin
        if (shifted < 0) score_q12 <= 16'd0;
        else if (shifted > 48'sd4096) score_q12 <= 16'd4096;
        else score_q12 <= shifted[15:0];
      end
    end
  end
endmodule
