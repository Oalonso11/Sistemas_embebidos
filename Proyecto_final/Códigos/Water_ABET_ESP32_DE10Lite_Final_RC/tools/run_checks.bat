@echo off
setlocal
cd /d "%~dp0.."
echo [1] Tests Python (no requiere ESP32 ni Quartus)
python -m unittest discover -s tests -v
if errorlevel 1 exit /b 1
echo.
echo [2] DEMO Python sin puerto COM
python python/send_to_esp32.py --dry-run
if errorlevel 1 exit /b 1
echo.
echo OK: pruebas software. Validar RTL y FPGA fisica por separado.
endlocal
