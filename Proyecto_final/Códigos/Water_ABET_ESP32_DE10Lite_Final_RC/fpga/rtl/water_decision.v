// Decisión 0=LOW 1=REVIEW 2=AVOID 3=INVALID; guardias antes que el modelo.
module water_decision #(parameter MODEL_READY=0,
                        parameter [15:0] T_REVIEW=16'd1366,
                        parameter [15:0] T_AVOID=16'd2731)(
  input wire [15:0] ph100, turb_adc, tds_ppm,
  input wire signed [15:0] temp100,
  input wire [7:0] status,
  input wire [15:0] model_score,
  output reg [1:0] state
);
  wire invalid = (status[3:0]!=4'hF) || (status[7:4]!=4'h0) ||
                 (ph100>1000) || (turb_adc>1023) || (tds_ppm>1000) ||
                 (temp100 < -16'sd1000) || (temp100 > 16'sd8500);
  wire severe  = (ph100<550) || (ph100>900) ||
                 (turb_adc<450) || (tds_ppm>800) || (temp100>16'sd4000);
  wire review  = (ph100<650) || (ph100>850) ||
                 (turb_adc<700) || (tds_ppm>500) || (temp100>16'sd3300);
  always @* begin
      if (invalid) state=2'd3;
      else if (severe) state=2'd2;
      else if (review) state=2'd1;
      else if (MODEL_READY && model_score>=T_AVOID) state=2'd2;
      else if (MODEL_READY && model_score>=T_REVIEW) state=2'd1;
      else state=2'd0;
  end
endmodule
