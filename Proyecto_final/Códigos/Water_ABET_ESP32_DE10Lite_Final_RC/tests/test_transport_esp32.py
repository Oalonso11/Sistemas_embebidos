"""Prueba del software ESP32 sin hardware: contrato de tramas y CLI simulada."""
import subprocess
import sys
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'python'))
from protocol import DEMO_CASES, encode, decode
from send_to_esp32 import build_packet, choose_cases

class Esp32TransportTests(unittest.TestCase):
    def test_expected_gpio17(self):
        fw = (ROOT/'esp32/bridge_usb_uart/bridge_usb_uart.ino').read_text()
        self.assertIn('PIN_TX_FPGA = 17', fw)
        self.assertIn('Serial2.begin(FPGA_BAUD, SERIAL_8N1', fw)
        self.assertIn('Serial2.write(frame, FRAME_SIZE)', fw)
    def test_frame_bytes_unmodified(self):
        for r in DEMO_CASES:
            self.assertEqual(build_packet(r), encode(r))
            self.assertEqual(decode(build_packet(r)), r)
    def test_corrupt_crc_can_be_injected(self):
        bad = build_packet(DEMO_CASES[0], True)
        self.assertEqual(len(bad), 11)
        with self.assertRaises(ValueError):
            decode(bad)
    def test_case_names_and_sequence(self):
        self.assertEqual(len(choose_cases('ALL')), 4)
        self.assertEqual(len(choose_cases('AVOID')), 1)
    def test_demo_cli_runs_without_pyserial(self):
        cp = subprocess.run([sys.executable, str(ROOT/'python/send_to_esp32.py'), '--dry-run'],
                            text=True, capture_output=True, check=True)
        for expected in ('LOW_ALERT', 'REVIEW', 'AVOID', 'INVALID'):
            self.assertIn(expected, cp.stdout)

if __name__=='__main__': unittest.main()
