// Testbench: compara el RTL contra model_vectors.hex (Python).
`timescale 1ns/1ps
module tb_model_vectors;
    `include "model_coeffs.vh"
    localparam MAXV = 8192;
    reg [15:0] mem [0:MAXV*6-1];
    reg [15:0] ph, turb, tds, temp, exp_score, exp_state;
    wire signed [15:0] x_ph, x_turb, x_tds, x_temp;
    wire [15:0] score; wire [1:0] state;
    integer i, n, errs;
    features_q412 f0(.ph100(ph),.turb_adc(turb),.tds_ppm(tds),.temp100(temp),
                     .x_ph(x_ph),.x_turb(x_turb),.x_tds(x_tds),.x_temp(x_temp));
    model_q412 #(.BIAS(BIAS_Q12),.W_PH(W_PH_Q12),.W_TURB(W_TURB_Q12),
                 .W_TDS(W_TDS_Q12),.W_TEMP(W_TEMP_Q12)) m0(
                 .x_ph(x_ph),.x_turb(x_turb),.x_tds(x_tds),.x_temp(x_temp),.score_q12(score));
    water_decision #(.MODEL_READY(1),.T_REVIEW(T_REVIEW_Q12),.T_AVOID(T_AVOID_Q12)) d0(
                 .ph100(ph),.turb_adc(turb),.tds_ppm(tds),.temp100(temp),
                 .status(8'h0F),.model_score(score),.state(state));
    initial begin
        for (i=0;i<MAXV*6;i=i+1) mem[i]=16'hxxxx;
        $readmemh("fpga/tb/model_vectors.hex", mem);
        errs=0; n=0;
        for (i=0; i<MAXV && mem[i*6]!==16'hxxxx; i=i+1) begin
            {ph,turb,tds,temp,exp_score,exp_state} =
                {mem[i*6],mem[i*6+1],mem[i*6+2],mem[i*6+3],mem[i*6+4],mem[i*6+5]};
            #1;
            if (score!==exp_score || state!==exp_state[1:0]) begin
                errs=errs+1;
                $display("FAIL v%0d: score %0d (esp %0d) estado %0d (esp %0d)",
                         i, score, exp_score, state, exp_state);
            end
            n=n+1;
        end
        $display("%0d vectores, %0d errores -> %s", n, errs, errs==0 ? "PASS" : "FAIL");
        $finish;
    end
endmodule
