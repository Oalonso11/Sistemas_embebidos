# Protocolo UART de 11 bytes con CRC-8.
from dataclasses import dataclass


def crc8(data: bytes) -> int:
    acc = 0
    for byte in data:
        acc ^= byte
        for _ in range(8):
            acc = ((acc << 1) ^ (0x07 if acc & 0x80 else 0)) & 0xFF
    return acc


@dataclass(frozen=True)
class Reading:
    ph100: int
    turb_adc: int
    tds_ppm: int
    temp100: int
    status: int = 0x0F


def encode(reading: Reading) -> bytes:
    for v in (reading.ph100, reading.turb_adc, reading.tds_ppm):
        if not 0 <= v <= 65535:
            raise ValueError('campo u16 fuera de rango')
    if not -32768 <= reading.temp100 <= 32767 or not 0 <= reading.status <= 255:
        raise ValueError('temperatura o status fuera de rango')
    data = bytes([0xA5])
    for v in (reading.ph100, reading.turb_adc, reading.tds_ppm):
        data += v.to_bytes(2, 'big')
    data += reading.temp100.to_bytes(2, 'big', signed=True)
    data += bytes([reading.status])
    return data + bytes([crc8(data)])


def decode(frame: bytes) -> Reading:
    if len(frame) != 11 or frame[0] != 0xA5:
        raise ValueError('longitud o sync incorrectos')
    if crc8(frame[:-1]) != frame[-1]:
        raise ValueError('CRC incorrecto')
    return Reading(
        ph100=int.from_bytes(frame[1:3], 'big'),
        turb_adc=int.from_bytes(frame[3:5], 'big'),
        tds_ppm=int.from_bytes(frame[5:7], 'big'),
        temp100=int.from_bytes(frame[7:9], 'big', signed=True),
        status=frame[9],
    )


def demo_decision(r: Reading) -> str:
    if (r.status != 15 or r.ph100 > 1000 or r.turb_adc > 1023 or
            r.tds_ppm > 1000 or not (-1000 <= r.temp100 <= 8500)):
        return 'INVALID'
    if (r.ph100 < 550 or r.ph100 > 900 or r.turb_adc < 450 or
            r.tds_ppm > 800 or r.temp100 > 4000):
        return 'AVOID'
    if (r.ph100 < 650 or r.ph100 > 850 or r.turb_adc < 700 or
            r.tds_ppm > 500 or r.temp100 > 3300):
        return 'REVIEW'
    return 'LOW_ALERT'


DEMO_CASES = (
    Reading(725, 900,  50, 2500, 0x0F),  # trained model LOW
    Reading(725, 900, 175, 2500, 0x0F),  # trained model REVIEW
    Reading(725, 900, 200, 2500, 0x0F),  # trained model AVOID
    Reading(725, 900,  50, 2500, 0x0E),  # INVALID
)

if __name__ == '__main__':
    # Include trained model; demo_decision() above intentionally represents RULES ONLY.
    from fpga_reference import decision, score_q12
    for case in DEMO_CASES:
        print(encode(case).hex(' '), 'score=', score_q12(case), 'state=', decision(case))
