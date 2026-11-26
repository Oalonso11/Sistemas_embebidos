# Tests del proyecto.
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]

class ProjectContractTests(unittest.TestCase):
    def test_fpga_pin_assignments(self):
        qsf=(ROOT/'fpga/quartus/water_fpga.qsf').read_text()
        for token in ('PIN_P11 -to MAX10_CLK1_50',
                      'PIN_AB7 -to ARDUINO_IO2',
                      'PIN_A8 -to {LEDR[0]}',
                      'PIN_B8 -to KEY0'):
            self.assertIn(token,qsf)
    def test_model_enabled_with_trained_coeffs(self):
        top=(ROOT/'fpga/rtl/water_top.v').read_text()
        self.assertIn('parameter integer MODEL_READY=1',top)
        self.assertIn('`include "model_coeffs.vh"',top)
    def test_required_modules_present(self):
        for mod in ('uart_rx','packet_rx','features_q412','model_q412','model_pipeline','water_decision','water_top'):
            self.assertTrue((ROOT/f'fpga/rtl/{mod}.v').exists())

if __name__=='__main__': unittest.main()
