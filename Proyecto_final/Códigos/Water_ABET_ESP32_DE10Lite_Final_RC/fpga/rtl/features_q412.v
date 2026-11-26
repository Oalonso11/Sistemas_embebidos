// Convierte lecturas a features Q4.12 (igual que train_model.py).
module features_q412(
    input wire [15:0] ph100, turb_adc, tds_ppm,
    input wire signed [15:0] temp100,
    output wire signed [15:0] x_ph, x_turb, x_tds, x_temp
);
    wire [15:0] delta_ph = (ph100 > 16'd750) ? ph100-16'd750 : 16'd750-ph100;
    wire [15:0] delta_temp = (temp100 > 16'sd2500) ?
               (temp100-16'sd2500) : (16'sd2500-temp100);
    wire [17:0] ph_scaled = {delta_ph,2'b00};
    wire [17:0] turb_scaled = (18'd1023 - {2'b00,turb_adc}) << 2;
    wire [17:0] tds_scaled = {tds_ppm,2'b00};
    assign x_ph   = (ph_scaled > 4096) ? 16'sd4096 : ph_scaled[15:0];
    assign x_turb = (turb_scaled > 4096) ? 16'sd4096 : turb_scaled[15:0];
    assign x_tds  = (tds_scaled > 4096) ? 16'sd4096 : tds_scaled[15:0];
    assign x_temp = (delta_temp > 4096) ? 16'sd4096 : delta_temp[15:0];
endmodule
