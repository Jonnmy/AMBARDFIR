@echo off
:: AMBARDFIR v3.1 - Verificacion de los sellos encadenados de los registros.
:: Uso:  Verificar-Sellos.bat "<carpeta Logs>" ["PREFIJO_ANTIGUO=PREFIJO_NUEVO"]
:: Ejemplo: Verificar-Sellos.bat "F:\Evidencias\CASO-01\Logs" "E:\=F:\"
:: Solo LEE: no modifica ningun registro ni el archivo de sellos.
setlocal
set "NoDefaultCurrentDirectoryInExePath=1"
set "PSX=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if "%~1"=="" (
    echo Uso: %~nx0 "carpeta Logs" ["PREFIJO_ANTIGUO=PREFIJO_NUEVO"]
    exit /b 2
)
:: La barra final se quita: "E:\Logs\" llegaria a PowerShell como E:\Logs" (argv).
set "LD=%~1"
if "%LD:~-1%"=="\" set "LD=%LD:~0,-1%"
:: El remapeo viaja por variable de entorno por el mismo motivo ("E:\=F:\").
set "AMB_REMAP=%~2"
"%PSX%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Sistema\lib\journal_seal.ps1" -Mode Verify -LogDir "%LD%"
set "RC=%errorlevel%"
echo.
if not defined AMB_NO_PAUSE pause
exit /b %RC%
