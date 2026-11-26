"""Envia tramas binarias del simulador Python al ESP32 por USB serial.

Uso:
  python python/send_to_esp32.py --list-ports
  python python/send_to_esp32.py --port COM5 --loop
  python python/send_to_esp32.py --port COM5 --case REVIEW --repeat 5
  python python/send_to_esp32.py --dry-run
  python python/send_to_esp32.py --port COM5 --loop --bad-crc  # demostrar detector CRC FPGA
"""
from __future__ import annotations
import argparse
import itertools
import time
from protocol import DEMO_CASES, encode
from fpga_reference import decision, score_q12

LABELS = ("LOW_ALERT", "REVIEW", "AVOID", "INVALID")


def choose_cases(label: str):
    if label == 'ALL':
        return tuple(enumerate(DEMO_CASES, start=1))
    idx = LABELS.index(label)
    return ((idx + 1, DEMO_CASES[idx]),)


def build_packet(reading, corrupt_crc=False):
    frame = bytearray(encode(reading))
    if corrupt_crc:
        frame[-1] ^= 0x01
    return bytes(frame)


def main(argv=None):
    ap = argparse.ArgumentParser(description='DE10-Lite: transmisor de muestras sinteticas via ESP32')
    ap.add_argument('--port', help='Puerto COM del ESP32, ej. COM5 o /dev/ttyUSB0')
    ap.add_argument('--list-ports', action='store_true', help='Mostrar puertos seriales conectados')
    ap.add_argument('--case', choices=['ALL', *LABELS], default='ALL')
    ap.add_argument('--loop', action='store_true', help='Repetir casos hasta Ctrl+C')
    ap.add_argument('--repeat', type=int, default=1, help='Numero de repeticiones sin --loop')
    ap.add_argument('--interval', type=float, default=1.0, help='Segundos entre muestras; usar <=2')
    ap.add_argument('--bad-crc', action='store_true', help='Corromper CRC para probar LEDR7/INVALID')
    ap.add_argument('--dry-run', action='store_true', help='Mostrar tramas sin conectar ESP32')
    args = ap.parse_args(argv)

    if args.repeat < 1 or args.interval <= 0:
        ap.error('--repeat debe ser >=1 y --interval debe ser >0')
    if args.list_ports:
        try:
            from serial.tools.list_ports import comports
        except ImportError:
            ap.error('Instalar dependencia: python -m pip install pyserial')
        for p in comports():
            print(f'{p.device}: {p.description}')
        return 0
    if not args.port and not args.dry_run:
        ap.error('Indica --port COMx; para saberlo: --list-ports')

    serial_link = None
    if not args.dry_run:
        try:
            import serial
        except ImportError:
            ap.error('Instalar dependencia: python -m pip install pyserial')
        try:
            serial_link = serial.Serial(args.port, 115200, timeout=1, write_timeout=2)
        except serial.SerialException as exc:
            ap.error(f'No pude abrir {args.port}: {exc}. Cierra el Monitor Serial.')
        print(f'ESP32 conectado en {serial_link.port} @ 115200. FPGA UART @ 9600 8N1.')
        time.sleep(2.0)  # Algunos ESP32 reinician al abrir COM por DTR/RTS.

    selected = choose_cases(args.case)
    rounds = itertools.count() if args.loop else range(args.repeat)
    try:
        for _ in rounds:
            for index, r in selected:
                packet = build_packet(r, args.bad_crc)
                if serial_link:
                    serial_link.write(packet)
                    serial_link.flush()
                expected = 'INVALID (CRC)' if args.bad_crc else decision(r)
                score = '—' if r.status != 15 else str(score_q12(r))
                print(f'{index} {expected:>13} pH={r.ph100/100:.2f} turbADC={r.turb_adc} '
                      f'TDS={r.tds_ppm} temp={r.temp100/100:.2f} score_q12={score} '
                      f'frame={packet.hex(" ")}', flush=True)
                if not args.dry_run:
                    time.sleep(args.interval)
    except KeyboardInterrupt:
        print('\nEnvio detenido (Ctrl+C).')
    finally:
        if serial_link:
            serial_link.close()
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
