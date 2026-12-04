# Tamizaje de calidad del agua con inferencia en FPGA

**Proyecto final de Sistemas Embebidos | Universidad de las Américas Puebla | Otoño 2026**  
**Integrantes:** Ana Paola Vargas González y Oscar Pelayo Alonso Pérez

Este proyecto parte de una idea que trabajamos durante el semestre: llevar un modelo entrenado en Python a un circuito digital que pueda procesar nuevas entradas sin depender del programa que lo entrenó. Elegimos cuatro indicadores fisicoquímicos del agua —pH, turbidez relativa, sólidos disueltos totales (TDS) y temperatura— para poner a prueba esa integración.

El prototipo final utiliza **Python, un ESP32 y una DE10-Lite con FPGA Intel MAX 10**. Python genera las muestras, el ESP32 las transmite y la FPGA ejecuta la inferencia, revisa los datos y muestra una clasificación mediante sus LEDs. Para la demostración optamos por **datos simulados y no por sensores físicos**, lo que nos permitió repetir las pruebas y modificar una variable a la vez.

> **Alcance del proyecto.** El sistema es una prueba de procesamiento digital y clasificación experimental. Un resultado `LOW_ALERT` no significa que el agua sea potable ni sustituye un análisis de laboratorio.

## 1. Objetivo y alcance

Nos propusimos comprobar que un modelo de regresión, entrenado fuera del hardware, podía implementarse en Verilog usando aritmética de punto fijo. También necesitábamos que el sistema respondiera de manera controlada cuando recibiera datos incompletos, inválidos o corruptos.

El trabajo se concentró en tres partes: preparar y transmitir las lecturas, realizar la inferencia dentro de la FPGA y verificar la respuesta con casos reproducibles. El montaje no incluye sondas conectadas al agua; las cuatro variables se construyen desde la terminal y conservan el mismo formato binario que utilizaría una etapa de adquisición.

## 2. Arquitectura del sistema

```mermaid
flowchart TD
    P[Python: lecturas de pH, turbidez, TDS y temperatura]
    E[ESP32: puente USB serial a UART]
    U[DE10-Lite: recepción y validación de trama]
    M[Normalización Q4.12 y modelo Ridge]
    D[Reglas de seguridad y clasificación]
    L[LEDR0 a LEDR3: resultado]
    Q[Quartus: programación del diseño]

    P -->|USB serial, 115200 baudios| E
    E -->|GPIO17 TX a JP1 pin 1, 9600 baudios, 8N1| U
    U --> M --> D --> L
    Q -.->|USB-Blaster / JTAG| U
```

| Elemento | Responsabilidad en la implementación |
|---|---|
| **Python** | Forma las lecturas sintéticas, arma los paquetes y presenta el cálculo de referencia. |
| **ESP32** | Recibe los bytes de la computadora y los retransmite sin calcular la clasificación. |
| **DE10-Lite** | Recibe UART, comprueba CRC-8, ejecuta el modelo Ridge y controla los estados y los LEDs. |
| **Quartus** | Compila los módulos Verilog y programa el archivo `.sof` por JTAG. |

El ESP32 fue una forma práctica de enviar UART de 3.3 V a la tarjeta. La conexión USB-Blaster tiene otra función: sirve para cargar el diseño en la FPGA y **no** transporta las muestras al receptor UART del proyecto.

![Montaje del equipo durante la demostración](docs/img/demostracion_pantalla_fpga.jpg)

*Montaje utilizado en el laboratorio. En la terminal se observan los valores enviados y el resultado de referencia; la tarjeta indica su propia clasificación con los LEDs.*

**[Video de la demostración](https://youtube.com/shorts/BXDstK5nv7Y)**

## 3. Comunicación y formato de datos

Trabajamos con dos enlaces seriales independientes. Python abre el puerto del ESP32 a **115200 baudios**; el ESP32 recibe los paquetes completos y los transmite a la DE10-Lite por **UART a 9600 baudios, 8N1**. Estas velocidades no necesitan coincidir entre sí: cada extremo de un mismo enlace utiliza su propia velocidad acordada. Elegimos 9600 en la FPGA porque resulta suficiente para la frecuencia de envío de las muestras y facilita la implementación del receptor.

El reloj interno de la FPGA funciona a **50 MHz**. Ese valor indica cuántos ciclos realiza el circuito por segundo; no es la velocidad de la transmisión. El módulo `uart_rx.v` utiliza el reloj y contadores para muestrear correctamente los bits que llegan por UART.

Cada lectura se envía como una trama de **11 bytes**:

| Campo | Tamaño | Contenido |
|---|---:|---|
| Sincronización | 1 byte | `0xA5` |
| pH | 2 bytes | pH × 100 (por ejemplo, 7.25 se transmite como 725) |
| Turbidez relativa | 2 bytes | Valor ADC simulado entre 0 y 1023 |
| TDS | 2 bytes | Valor simulado en ppm |
| Temperatura | 2 bytes | °C × 100, con signo |
| Estado | 1 byte | Máscara de validez, normalmente `0x0F` |
| CRC-8 | 1 byte | Comprobación de integridad, polinomio `0x07` |

Con el formato 8N1 cada byte ocupa diez bits en la línea. Una trama de once bytes necesita **110 bits**, equivalentes a **11.46 ms a 9600 baudios**. La FPGA actualiza sus registros cuando recibe una trama completa y pasa la comprobación de CRC. Si no recibe una muestra válida durante aproximadamente tres segundos, muestra `INVALID` por pérdida de comunicación.

## 4. Modelo de inferencia en la FPGA

Para el procesamiento usamos una **regresión Ridge** entrenada previamente en Python. Los pesos generados se incorporaron al diseño mediante `fpga/rtl/model_coeffs.vh`. La DE10-Lite no entrena el modelo; calcula una puntuación para cada entrada nueva con las constantes ya obtenidas:

\[
S = \beta_0 + \beta_1 x_{pH} + \beta_2 x_{turb} + \beta_3 x_{TDS} + \beta_4 x_T
\]

En `features_q412.v` transformamos las variables a la escala utilizada por el modelo. Después, `model_pipeline.v` realiza las multiplicaciones y la acumulación en **punto fijo Q4.12**, usando registros entre etapas. Elegimos esta representación para implementar los cálculos con multiplicadores, sumadores y desplazamientos, sin incorporar aritmética de punto flotante.

El resultado se compara con dos umbrales internos (1824 y 1920 en escala Q4.12). Antes de publicar una clasificación se revisan condiciones de validez y límites predefinidos, de manera que una muestra incorrecta no aparezca como favorable.

| Estado | Indicador | Interpretación dentro del prototipo |
|---|---|---|
| `LOW_ALERT` | LEDR0 | Puntuación por debajo del primer umbral, sin reglas de alerta activadas. |
| `REVIEW` | LEDR1 | Puntuación o condición que requiere revisión. |
| `AVOID` | LEDR2 | Nivel alto de alerta según el modelo o las reglas. |
| `INVALID` | LEDR3 | Datos no válidos, falla de comunicación o vencimiento del tiempo de espera. |

LEDR4 señala que se aceptó una trama; LEDR5 indica que el modelo está habilitado; LEDR6–LEDR8 muestran actividad, errores y timeout; y LEDR9 parpadea como señal de funcionamiento del reloj. En la prueba de laboratorio observamos el cambio entre LEDR0–LEDR3, con LEDR4 y LEDR5 encendidos durante la recepción normal y LEDR9 parpadeando.

## 5. Implementación y pruebas en laboratorio

Comenzamos comprobando la compilación en Quartus y el funcionamiento independiente de la tarjeta. Después asignamos la entrada serial al **pin `PIN_V10`**, correspondiente al **pin físico 1 del conector JP1**, y conectamos el TX del ESP32. Una vez cargado el `.sof` correcto, la FPGA comenzó a reflejar las muestras enviadas desde Python.

### Casos de clasificación

Primero enviamos cuatro lecturas conocidas para comprobar los estados. Los valores de puntuación son los resultados de referencia del modelo en Python; los LEDs permiten observar la clasificación ejecutada en la FPGA.

| Prueba | pH | Turbidez sim. | TDS (ppm) | Temperatura | Score Q4.12 de referencia | Salida |
|---|---:|---:|---:|---:|---:|---|
| 1 | 7.25 | 900 | 50 | 25 °C | 1338 | `LOW_ALERT` / LEDR0 |
| 2 | 7.25 | 900 | 175 | 25 °C | 1851 | `REVIEW` / LEDR1 |
| 3 | 7.25 | 900 | 200 | 25 °C | 1954 | `AVOID` / LEDR2 |
| 4 | 7.25 | 900 | 50 | 25 °C | — | `INVALID` / LEDR3 (estado `0x0E`) |

### Barrido de TDS

Para la segunda prueba mantuvimos **pH = 7.25**, **turbidez relativa = 900** y **temperatura = 25 °C**, mientras aumentábamos TDS desde 50 hasta 250 ppm. Así comprobamos la sensibilidad del modelo a una sola variable y evitamos que las transiciones dependieran de una lista fija de cuatro estados.

![Puntuación de referencia durante el barrido de TDS](docs/img/barrido_tds.png)

Con esas condiciones, la referencia numérica entra en `REVIEW` desde **169 ppm** y en `AVOID` desde **192 ppm**. Al transmitir los valores del barrido, observamos que los LEDs cambiaban en el orden esperado. Los números son umbrales de **nuestro clasificador**, no límites sanitarios oficiales para TDS.

| FPGA durante la prueba | Barrido enviado desde Python |
|---|---|
| ![FPGA DE10-Lite y LEDs de clasificación](docs/img/de10_lite_en_prueba.jpg) | ![Terminal con el barrido de TDS](docs/img/barrido_en_terminal.jpg) |

### Síntesis y resultados

En el reporte del equipo se registró una utilización de **1,189 elementos lógicos de 49,760** (alrededor del 2 %) y una **frecuencia máxima reportada de 90.8 MHz**, superior al reloj de trabajo de 50 MHz. Estos datos corresponden al reporte de síntesis y temporización documentado. La respuesta de los LEDs, por su parte, comprueba el funcionamiento visible del sistema, no mide por sí sola la exactitud del score interno.

## 6. Reproducción de la demostración

### Equipo y conexiones

Se necesita una DE10-Lite, un ESP32 con GPIO17 accesible, dos cables USB, cables jumper y una computadora con Quartus, Arduino IDE y Python con `pyserial`.

| ESP32 | DE10-Lite (JP1) |
|---|---|
| GPIO17 / TX2 | Pin físico 1, `GPIO[0]` / `PIN_V10` |
| GND | Pin físico 12, GND |

Las tarjetas se alimentan mediante sus respectivas conexiones USB. Compartimos tierra para que la señal UART tenga la misma referencia eléctrica; **no unimos los pines de alimentación** de ambas placas.

### Configuración de Quartus y ESP32

1. En Quartus, agregar los módulos de `fpga/rtl/`, seleccionar `water_top` como entidad principal y el dispositivo `10M50DAF484C7G`.
2. Verificar las asignaciones del reloj (`PIN_P11`), entrada UART (`PIN_V10`), botón (`PIN_B8`) y LEDs; compilar y programar por USB-Blaster/JTAG el `.sof` recién generado.
3. En Arduino IDE, cargar `esp32/bridge_usb_uart/bridge_usb_uart.ino` al ESP32. El firmware utiliza USB serial a 115200 y UART2 a 9600, con salida por GPIO17.
4. Cerrar el monitor serial de Arduino IDE para dejar libre el puerto COM del ESP32.

**Nota:** en el ZIP de desarrollo inicial la entrada `ARDUINO_IO2` podía estar asignada a `PIN_AB7` (conector Arduino D2). Para el montaje que usamos en el laboratorio la trasladamos a `PIN_V10` (JP1). Después de cambiar el Pin Planner es necesario recompilar.

### Ejecución desde Python

Desde la raíz del repositorio, en PowerShell:

```powershell
py -m pip install pyserial
py python\send_to_esp32.py --list-ports
py python\send_to_esp32.py --port COM4 --loop
```

Para una muestra concreta o el barrido experimental:

```powershell
py python\send_to_esp32.py --port COM4 --case REVIEW --repeat 5
py python\barrido_tds.py --port COM4 --loop
```

En el montaje del laboratorio utilizamos `COM4` para el ESP32; el puerto puede cambiar en otra computadora. La transmisión continua se detiene con `Ctrl + C`. En Python 3.7 puede ser necesario sustituir `packet.hex(" ")` por `packet.hex()` en el transmisor original, únicamente para la impresión de los bytes en consola.

## 7. Organización del repositorio

| Ruta | Contenido |
|---|---|
| `python/protocol.py` | Codificación de tramas, CRC-8 y casos de prueba. |
| `python/send_to_esp32.py` | Envío de muestras por el puerto serial. |
| `python/barrido_tds.py` | Prueba de variación progresiva de TDS. |
| `python/fpga_reference.py` | Implementación numérica de referencia. |
| `python/train_model.py` | Entrenamiento y exportación de coeficientes. |
| `esp32/bridge_usb_uart/bridge_usb_uart.ino` | Puente entre USB serial y UART de 3.3 V. |
| `fpga/rtl/` | Receptor UART, validador, normalización, Ridge y decisión en Verilog. |
| `fpga/quartus/` | Proyecto y restricciones de compilación de la DE10-Lite. |
| `fpga/tb/` y `tests/` | Testbenches HDL y comprobaciones de software. |
| `docs/` | Fotografías, gráfica y memoria del proyecto en LaTeX/PDF. |

## 8. Alcances y trabajo posterior

El conjunto público utilizado como fuente se describe con **100,800 lecturas**, mientras que el archivo adaptado para la implementación contiene **5,040 registros**. Sus etiquetas de entrenamiento incluyen `LOW_ALERT` y `AVOID`, pero no ejemplos etiquetados como `REVIEW`; esa categoría se define mediante los umbrales de la puntuación. La turbidez convertida tiene además una variación limitada. Estas condiciones restringen cualquier afirmación sobre precisión del clasificador fuera de nuestras pruebas.

El resultado de esta etapa es una demostración reproducible de **transmisión, validación e inferencia en hardware**. La evaluación de agua real requeriría integrar sensores, calibrarlos y contrastar las clases con resultados independientes de laboratorio. No realizamos esa validación sanitaria en este proyecto.

---

**Material de referencia:** [Reporte del equipo](docs/Proyecto_Agua_DE10Lite.pdf) · [Video de la demostración](https://youtube.com/shorts/BXDstK5nv7Y) · [Dataset de agua de Kenia (Mendeley Data)](https://doi.org/10.17632/575ctg3nnr.1) · [DE10-Lite, Terasic](https://www.terasic.com.tw/cgi-bin/page/archive.pl?Language=English&No=1021).
