#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v iverilog >/dev/null; then
 echo "Necesitas instalar Icarus Verilog (iverilog y vvp)." >&2
 exit 2
fi
mkdir -p build
iverilog -g2012 -I fpga/rtl -s tb_uart_rx -o build/t_uart fpga/tb/tb_uart_rx.v fpga/rtl/uart_rx.v
vvp build/t_uart
iverilog -g2012 -I fpga/rtl -s tb_packet_rx -o build/t_packet fpga/tb/tb_packet_rx.v fpga/rtl/packet_rx.v
vvp build/t_packet
iverilog -g2012 -I fpga/rtl -s tb_model_vectors -o build/t_vectors fpga/tb/tb_model_vectors.v fpga/rtl/features_q412.v fpga/rtl/model_q412.v fpga/rtl/water_decision.v
vvp build/t_vectors
iverilog -g2012 -I fpga/rtl -s tb_model_pipeline -o build/t_pipeline fpga/tb/tb_model_pipeline.v fpga/rtl/model_q412.v fpga/rtl/model_pipeline.v
vvp build/t_pipeline
iverilog -g2012 -I fpga/rtl -s tb_water_top -o build/t_end2end fpga/tb/tb_water_top.v fpga/rtl/*.v
vvp build/t_end2end
iverilog -g2012 -I fpga/rtl -s water_top -o build/top_syntax fpga/rtl/*.v
printf 'PASS top elaboration (Icarus)\n'
