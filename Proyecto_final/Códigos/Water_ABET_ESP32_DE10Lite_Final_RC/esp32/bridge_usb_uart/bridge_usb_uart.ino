// ABET SO4 — puente binario USB-Serial -> UART2 FPGA para ESP32 clasico.
// PC/Python: USB Serial 115200 bps. DE10-Lite: GPIO17 TX2 -> Arduino header D2 (PIN_AB7), 9600 8N1.
// No sensores. No conversion/calibracion. La inferencia Ridge ocurre EXCLUSIVAMENTE en la FPGA.
// Conectar tambien GND ESP32 -> GND DE10-Lite. NO conectar VCC, 5V ni TX0 al FPGA.
// Cambiar PIN_TX_FPGA si el modelo de ESP32 no dispone de GPIO17.
#include <Arduino.h>

static const int PIN_RX_UNUSED = 16;
static const int PIN_TX_FPGA = 17;
static const unsigned long HOST_BAUD = 115200;
static const unsigned long FPGA_BAUD = 9600;
static const uint8_t FRAME_SIZE = 11;
static const unsigned long RX_GAP_TIMEOUT_MS = 250;

uint8_t frame[FRAME_SIZE];
uint8_t framePos = 0;
unsigned long lastByteMs = 0;

void setup() {
  Serial.begin(HOST_BAUD);
  Serial2.begin(FPGA_BAUD, SERIAL_8N1, PIN_RX_UNUSED, PIN_TX_FPGA);
  // El hardware UART configura TX y mantiene el estado de reposo alto.
}

void loop() {
  if (framePos != 0 && (millis() - lastByteMs) > RX_GAP_TIMEOUT_MS) {
    framePos = 0; // descartar un paquete incompleto de PC.
  }

  while (Serial.available() > 0) {
    const uint8_t b = static_cast<uint8_t>(Serial.read());
    lastByteMs = millis();
    if (framePos == 0) {
      if (b != 0xA5) continue; // buscar SYNC
      frame[framePos++] = b;
    } else {
      frame[framePos++] = b;
      if (framePos == FRAME_SIZE) {
        // El ESP32 no decide ni comprueba CRC: se conserva la verificacion en la FPGA.
        Serial2.write(frame, FRAME_SIZE);
        Serial2.flush();
        framePos = 0;
      }
    }
  }
}
