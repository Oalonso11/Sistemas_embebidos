# Tests del proyecto.
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'python'))
from protocol import Reading, crc8, encode, decode, demo_decision, DEMO_CASES
from fpga_reference import decision

class ProtocolTests(unittest.TestCase):
    def test_four_classes(self):
        self.assertEqual([decision(r) for r in DEMO_CASES],
                         ['LOW_ALERT','REVIEW','AVOID','INVALID'])
    def test_packet_length_crc_and_roundtrip(self):
        for r in DEMO_CASES:
            packet=encode(r)
            self.assertEqual(len(packet),11)
            self.assertEqual(packet[-1],crc8(packet[:-1]))
            self.assertEqual(decode(packet),r)
    def test_crc_standard_vector(self):
        self.assertEqual(crc8(b"123456789"), 0xF4)
    def test_corrupt_byte(self):
        corrupted=bytearray(encode(DEMO_CASES[0])); corrupted[3]^=1
        with self.assertRaises(ValueError): decode(bytes(corrupted))
    def test_negative_temperature(self):
        r=Reading(725,900,200,-200,0x0F)
        self.assertEqual(decode(encode(r)),r)
    def test_out_of_sensor_range_is_invalid(self):
        self.assertEqual(demo_decision(Reading(725,900,1001,2500)), 'INVALID')

if __name__ == '__main__': unittest.main()
