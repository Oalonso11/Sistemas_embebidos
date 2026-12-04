# Tamizaje de calidad del agua mediante inteligencia artificial en FPGA

### Proyecto final — Sistemas Embebidos
**Universidad de las Américas Puebla | Otoño 2026**

**Integrantes:**
- Ana Paola Vargas González — 180549
- Oscar Pelayo Alonso Pérez — 183729

---

## 1. Introducción

La calidad del agua es un tema importante tanto para el medio ambiente como para la salud. Aunque existen diferentes instrumentos capaces de medir sus características, interpretar varias lecturas al mismo tiempo puede resultar complicado, especialmente cuando se busca identificar condiciones que necesitan una revisión adicional.

A partir de esta problemática desarrollamos un sistema de clasificación basado en cuatro parámetros fisicoquímicos: **pH, turbidez, sólidos disueltos totales (TDS) y temperatura**.

El objetivo principal del proyecto fue implementar un modelo de aprendizaje automático en una FPGA DE10-Lite, aprovechando los conocimientos adquiridos durante el curso de Sistemas Embebidos, principalmente comunicación UART, máquinas de estados, operaciones aritméticas, Verilog y diseño digital.

Para nuestra implementación decidimos trabajar con datos simulados desde Python en lugar de utilizar sensores físicos. Esto nos permitió controlar las entradas, modificar los parámetros individualmente y comprobar cómo respondía el modelo en diferentes situaciones.

El sistema completo utiliza una computadora, un ESP32 y una FPGA Intel MAX 10. Python genera las mediciones, el ESP32 funciona como puente de comunicación y la FPGA realiza el procesamiento y la clasificación mediante el modelo entrenado.

La intención no es determinar de manera definitiva si el agua puede consumirse, sino desarrollar una herramienta experimental que permita interpretar mediciones y señalar cuándo sería necesario realizar una evaluación adicional.

## 2. Objetivo del proyecto

Desarrollar e implementar un sistema embebido capaz de recibir lecturas simuladas de calidad del agua y clasificarlas mediante un modelo de regresión implementado directamente en hardware.

Buscamos integrar tres elementos principales:

- **Comunicación:** transmitir correctamente los datos desde Python hacia la FPGA utilizando un ESP32 y comunicación UART.
- **Procesamiento:** implementar un modelo de regresión Ridge en Verilog mediante aritmética de punto fijo.
- **Validación:** comprobar el funcionamiento con diferentes entradas, detectar errores de comunicación y visualizar los resultados mediante los LEDs de la DE10-Lite.

La parte central del proyecto es que la inteligencia artificial no se ejecuta en la computadora ni en el ESP32. El modelo se entrena previamente en Python, pero las operaciones de inferencia se realizan dentro de la FPGA.

## 3. Arquitectura del sistema

Dividimos el funcionamiento en tres etapas para mantener una estructura sencilla y facilitar la implementación de cada componente.

```mermaid
flowchart TD
    A["Python<br/>Generación de muestras simuladas"]
    B["ESP32<br/>Puente de comunicación"]
    C["DE10-Lite<br/>Receptor UART"]
    D["Validación de datos<br/>CRC-8"]
    E["Normalización<br/>Punto fijo Q4.12"]
    F["Modelo Ridge<br/>Inferencia en Verilog"]
    G["Reglas de seguridad<br/>y clasificación"]
    H["LEDR0 - LEDR3<br/>Resultado"]

    A -->|"USB Serial - 115200 baudios"| B
    B -->|"UART - 9600 baudios"| C
    C --> D
    D --> E
    E --> F
    F --> G
    G --> H
```

### Distribución de responsabilidades

| Elemento | Responsabilidad |
|---|---|
| Python | Genera las lecturas sintéticas, construye los paquetes y calcula los resultados de referencia. |
| ESP32 | Recibe los datos de la computadora y los retransmite mediante UART. |
| DE10-Lite | Valida los paquetes, ejecuta el modelo Ridge y controla los estados de clasificación. |
| Quartus Prime | Permite sintetizar, compilar y programar el diseño Verilog en la FPGA. |

El ESP32 se utiliza exclusivamente como intermediario. No procesa las variables ni ejecuta el modelo de inteligencia artificial.

![Montaje del sistema durante la demostración](./docs/Img/demostracion_pantalla_fpga.jpg)

*Montaje utilizado durante las pruebas en laboratorio, con la computadora enviando las mediciones y la DE10-Lite mostrando los resultados.*

**[Video de la demostración del proyecto](https://youtube.com/shorts/BXDstK5nv7Y)**

## 4. Comunicación entre Python, ESP32 y FPGA

Para transmitir las lecturas utilizamos comunicación serial. En nuestra implementación existen dos enlaces independientes, cada uno configurado con una velocidad diferente.

### 4.1. Comunicación Python–ESP32

Python envía los paquetes mediante el puerto USB serial del ESP32 a una velocidad configurada de **115200 baudios**.

El ESP32 recibe el paquete y lo almacena temporalmente antes de retransmitirlo. Esto nos permite utilizar la computadora para modificar las mediciones sin intervenir directamente en el funcionamiento interno de la FPGA.

### 4.2. Comunicación ESP32–DE10-Lite

La segunda comunicación utiliza UART a **9600 baudios**, con formato 8N1.

Elegimos esta velocidad porque es suficiente para transmitir las cuatro variables y simplifica la implementación del receptor en Verilog.

Las dos velocidades pueden ser diferentes porque corresponden a interfaces independientes. El ESP32 recibe los datos por una interfaz y los retransmite por otra.

La conexión física utilizada fue:

| ESP32 | DE10-Lite |
|---|---|
| GPIO17 (TX) | JP1, pin físico 1 — `PIN_V10` |
| GND | JP1, pin físico 12 — GND |

La conexión utiliza niveles lógicos de 3.3 V. Ambas tarjetas se alimentan mediante sus respectivos cables USB y comparten una referencia de tierra para la comunicación UART.

### 4.3. Formato de los paquetes

Cada lectura se transmite utilizando una trama binaria de 11 bytes.

| Campo | Tamaño | Descripción |
|---|---|---|
| Sincronización | 1 byte | Identificador `0xA5` |
| pH | 2 bytes | Valor multiplicado por 100 |
| Turbidez | 2 bytes | Lectura ADC simulada |
| TDS | 2 bytes | Concentración simulada en ppm |
| Temperatura | 2 bytes | Temperatura multiplicada por 100 |
| Estado | 1 byte | Indicadores de validez |
| CRC-8 | 1 byte | Verificación de integridad |

El formato UART utilizado es 8N1: ocho bits de datos, sin paridad y un bit de parada, además del bit de inicio.

Por esta razón, los 11 bytes necesitan 110 bits de transmisión. A 9600 baudios, el tiempo teórico de envío es de aproximadamente **11.46 ms**.

También implementamos CRC-8 para detectar errores en los paquetes recibidos. Cuando la FPGA identifica una trama incorrecta, no utiliza esos datos como una nueva medición válida.

Adicionalmente, el sistema cuenta con un mecanismo de timeout que detecta cuando dejan de llegar paquetes válidos durante aproximadamente tres segundos.

## 5. Modelo de inteligencia artificial

Para el procesamiento utilizamos un modelo de **regresión Ridge**, una variante de regresión lineal que incorpora regularización durante el entrenamiento.

Elegimos este modelo porque sus operaciones pueden representarse mediante sumas y multiplicaciones, lo que facilita implementarlo directamente en Verilog.

El modelo considera cuatro variables de entrada:

- pH.
- Turbidez relativa.
- Sólidos disueltos totales.
- Temperatura.

Su expresión general es:

$$
S = \beta_0 + \beta_1x_{pH} + \beta_2x_{turb} + \beta_3x_{TDS} + \beta_4x_T
$$

Donde los coeficientes se obtienen durante el entrenamiento en Python y después se incorporan al diseño de la FPGA.

### 5.1. Entrenamiento del modelo

Trabajamos con datos provenientes de un conjunto público de mediciones de calidad del agua de Kenia.

El conjunto original se describe con 100,800 lecturas, mientras que la versión adaptada utilizada para nuestra implementación contiene 5,040 registros.

A partir de estos datos realizamos el procesamiento de las variables, entrenamos el modelo Ridge y obtuvimos los coeficientes necesarios para ejecutar la inferencia en hardware.

El entrenamiento también permitió obtener una referencia numérica para comparar los resultados de la FPGA con los cálculos de Python.

Es importante mencionar que el conjunto adaptado contiene las etiquetas `LOW_ALERT` y `AVOID`. El estado intermedio `REVIEW` se obtiene mediante los umbrales establecidos sobre la puntuación del modelo, por lo que su validación con muestras reales sigue siendo una limitación del proyecto.

### 5.2. Implementación en punto fijo

Para llevar el modelo a la FPGA utilizamos representación numérica **Q4.12**, con 16 bits con signo y 12 bits fraccionarios.

Esta representación nos permite trabajar con números enteros escalados y utilizar recursos digitales como multiplicadores, sumadores y registros.

El cálculo se organiza mediante un pipeline que divide el procesamiento en tres etapas:

1. Multiplicación de las variables normalizadas por sus coeficientes.
2. Acumulación de los productos y el término independiente.
3. Escalamiento y saturación del resultado.

De esta manera, la FPGA realiza la inferencia sin necesidad de ejecutar Python durante el procesamiento de cada muestra.

### 5.3. Clasificación y seguridad

El resultado calculado se compara con dos umbrales definidos en Q4.12:

- `1824`: inicio del nivel REVIEW.
- `1920`: inicio del nivel AVOID.

El sistema puede producir cuatro estados:

| Estado | Significado | Indicador |
|---|---|---|
| `LOW_ALERT` | No se identifica una alerta relevante según el modelo experimental. | LEDR0 |
| `REVIEW` | La muestra presenta una condición que requiere revisión. | LEDR1 |
| `AVOID` | El sistema identifica una condición de alerta elevada. | LEDR2 |
| `INVALID` | La lectura no es confiable o se detecta una falla. | LEDR3 |

Además del modelo, implementamos reglas de seguridad que tienen prioridad sobre la puntuación calculada. Esto evita que una lectura incorrecta sea interpretada como favorable.

## 6. Implementación en Verilog

El diseño de la FPGA se desarrolló mediante diferentes módulos, de manera que cada uno se encargara de una función específica.

| Módulo | Función |
|---|---|
| `uart_rx.v` | Recepción de bytes por UART. |
| `packet_rx.v` | Reconstrucción de paquetes y verificación CRC-8. |
| `features_q412.v` | Normalización de las variables. |
| `model_pipeline.v` | Ejecución del modelo mediante operaciones aritméticas. |
| `model_coeffs.vh` | Almacenamiento de coeficientes y umbrales. |
| `water_decision.v` | Aplicación de reglas y clasificación. |
| `water_top.v` | Integración del sistema y control de LEDs. |

La DE10-Lite utiliza un reloj de **50 MHz**, mientras que la recepción UART funciona a 9600 baudios.

El módulo UART utiliza contadores basados en el reloj principal para identificar los instantes de muestreo de cada bit. Una vez completada la recepción, los datos pasan a las etapas de validación e inferencia.

Esta organización nos permitió trabajar de forma modular y comprobar el funcionamiento de cada parte antes de integrar el sistema completo.

## 7. Pruebas y resultados

Durante el desarrollo realizamos pruebas de comunicación, clasificación y comportamiento del modelo con diferentes entradas.

### 7.1. Pruebas iniciales de clasificación

Primero utilizamos cuatro muestras conocidas para comprobar que la FPGA mostrara los estados esperados.

| pH | Turbidez | TDS (ppm) | Temperatura | Score de referencia | Estado |
|---|---:|---:|---:|---:|---|
| 7.25 | 900 | 50 | 25 °C | 1338 | LOW_ALERT |
| 7.25 | 900 | 175 | 25 °C | 1851 | REVIEW |
| 7.25 | 900 | 200 | 25 °C | 1954 | AVOID |
| 7.25 | 900 | 50 | 25 °C | — | INVALID |

Los resultados observados en los LEDs coincidieron con las categorías esperadas para estas pruebas.

Durante el funcionamiento también utilizamos los demás LEDs para revisar el estado de la comunicación.

| LED | Función |
|---|---|
| LEDR4 | Trama válida aceptada |
| LEDR5 | Modelo habilitado |
| LEDR6 | Actividad UART |
| LEDR7 | Error de paquete |
| LEDR8 | Timeout |
| LEDR9 | Señal de actividad del reloj |

### 7.2. Barrido de TDS

Después de comprobar los estados iniciales, realizamos una prueba adicional para observar cómo respondía el modelo al modificar progresivamente una variable.

Para este experimento mantuvimos constantes:

- pH = 7.25
- Turbidez simulada = 900
- Temperatura = 25 °C

Únicamente modificamos el valor de TDS, desde 50 hasta 250 ppm.

![Gráfica del barrido de TDS](./docs/Img/barrido_tds.png)

Esta prueba permitió observar que la puntuación cambiaba conforme aumentaba la concentración simulada de TDS.

En el cálculo de referencia, bajo las condiciones utilizadas, el estado `REVIEW` aparece desde aproximadamente **169 ppm**, mientras que `AVOID` comienza desde **192 ppm**.

Al ejecutar el barrido en la FPGA observamos las transiciones correspondientes en los LEDs.

Esto fue importante porque comprobamos que el sistema no se limitaba a reproducir una secuencia de cuatro muestras predefinidas, sino que respondía a nuevas entradas de acuerdo con la inferencia implementada.

### 7.3. Evidencia del funcionamiento

| DE10-Lite durante la prueba | Datos enviados desde Python |
|---|---|
| ![DE10-Lite en funcionamiento](./docs/Img/de10_lite_en_prueba.jpg) | ![Barrido desde la terminal](./docs/Img/barrido_en_terminal.jpg) |

La terminal muestra los valores enviados y las puntuaciones calculadas por el modelo de referencia. Por su parte, la FPGA recibe los datos y produce su clasificación mediante los LEDs.

![Detalle de la DE10-Lite](./docs/Img/detalle_de10_lite.jpg)

*Detalle de la tarjeta utilizada durante las pruebas de laboratorio.*

### 7.4. Resultados de síntesis

El proyecto se compiló para la FPGA Intel MAX 10 de la DE10-Lite.

En el reporte de implementación registramos los siguientes resultados:

| Parámetro | Resultado |
|---|---|
| Dispositivo | Intel MAX 10 |
| Modelo | 10M50DAF484C7G |
| Elementos lógicos utilizados | 1,189 |
| Elementos lógicos disponibles | 49,760 |
| Utilización aproximada | 2 % |
| Reloj de operación | 50 MHz |
| Frecuencia máxima reportada | 90.8 MHz |

Estos resultados muestran que el diseño utiliza una proporción pequeña de los recursos lógicos disponibles y que la frecuencia máxima reportada supera la frecuencia de operación seleccionada.

## 8. Ejecución del proyecto

Para reproducir la demostración se necesita:

- Una FPGA DE10-Lite.
- Un ESP32 con GPIO17 disponible.
- Cables USB y jumpers para la conexión UART.
- Quartus Prime Lite.
- Arduino IDE.
- Python con la biblioteca `pyserial`.

### 8.1. Configuración de la FPGA

Abrimos el proyecto en Quartus y seleccionamos:

- Dispositivo `10M50DAF484C7G`.
- Entidad principal `water_top`.
- Reloj en `PIN_P11`.
- Entrada UART en `PIN_V10`.

Después compilamos el proyecto y cargamos el archivo `.sof` mediante USB-Blaster/JTAG.

### 8.2. Configuración del ESP32

Desde Arduino IDE cargamos el firmware:

`esp32/bridge_usb_uart/bridge_usb_uart.ino`

El ESP32 queda configurado para recibir por USB serial a 115200 baudios y transmitir hacia la FPGA por UART a 9600 baudios mediante GPIO17.

### 8.3. Envío de datos desde Python

Con el ESP32 conectado a la computadora, instalamos la biblioteca necesaria:

```powershell
py -m pip install pyserial
```

Después ejecutamos el transmisor desde la raíz del proyecto:

```powershell
py python\send_to_esp32.py --port COM4 --loop
```

Para reproducir el barrido de TDS:

```powershell
py python\barrido_tds.py --port COM4 --loop
```

El puerto `COM4` corresponde al utilizado durante nuestras pruebas y puede cambiar dependiendo de la computadora.

La transmisión puede detenerse con `Ctrl + C`.

## 9. Organización del proyecto

La implementación se divide en las siguientes carpetas:

```text
Proyecto_final/
|
|-- python/
|   |-- protocol.py
|   |-- send_to_esp32.py
|   |-- barrido_tds.py
|   |-- fpga_reference.py
|   |-- train_model.py
|
|-- esp32/
|   |-- bridge_usb_uart/
|       |-- bridge_usb_uart.ino
|
|-- fpga/
|   |-- rtl/
|   |-- quartus/
|   |-- tb/
|
|-- docs/
|   |-- Img/
|
|-- README.md
```

La separación entre software, comunicación e implementación digital facilita revisar los archivos y modificar cada parte sin alterar innecesariamente el resto del sistema.

## 10. Alcances y conclusiones

Al finalizar el proyecto conseguimos implementar una arquitectura funcional que conecta Python, ESP32 y DE10-Lite para transmitir y clasificar lecturas simuladas de calidad del agua.

Una de las partes más importantes fue comprobar que el modelo entrenado previamente podía ejecutarse en hardware utilizando aritmética de punto fijo. La prueba de barrido de TDS nos permitió observar que la FPGA respondía a cambios progresivos en los parámetros de entrada.

También logramos integrar comunicación UART, validación de paquetes, control de estados y visualización mediante LEDs, aplicando diferentes temas vistos durante el semestre.

El prototipo todavía tiene limitaciones. No utilizamos sensores físicos y la validación experimental se concentró en entradas simuladas. Además, el conjunto de entrenamiento adaptado no contiene ejemplos etiquetados para todas las categorías y no permite afirmar que el sistema identifique de manera confiable todos los posibles riesgos del agua.

Por eso, los resultados deben interpretarse como una demostración de procesamiento digital y clasificación experimental, no como una certificación de potabilidad.

Como continuación del proyecto sería posible integrar sensores reales, realizar procesos de calibración y comparar los resultados con análisis independientes de laboratorio.

En general, el desarrollo nos permitió conectar la parte de software con la implementación física de un sistema digital y comprobar el funcionamiento de un modelo de aprendizaje automático sobre una FPGA.

---

## Referencias

- [Video de nuestra demostración](https://youtube.com/shorts/BXDstK5nv7Y)
- [Terasic — DE10-Lite Development Board](https://www.terasic.com.tw/cgi-bin/page/archive.pl?Language=English&No=1021)
- [Mendeley Data — Dataset de calidad del agua](https://doi.org/10.17632/575ctg3nnr.1)
- [Organización Mundial de la Salud — Guidelines for Drinking-water Quality](https://www.who.int/publications/i/item/9789240045064)
