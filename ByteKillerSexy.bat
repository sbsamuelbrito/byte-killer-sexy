@echo off
setlocal
cd /d "%~dp0"
title BYTE KILLER SEXY // instalador
mode con: cols=100 lines=42 >nul 2>&1
color 0F
cls
echo.
echo   # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
echo    # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
echo.
echo    BYTE KILLER SEXY  //  windows dev + ai installer
echo    winget + instaladores oficiais + fallbacks
echo.
echo   Iniciando o PowerShell...
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0ByteKillerSexy.ps1" %*
set "RC=%ERRORLEVEL%"

echo.
if not "%RC%"=="0" (
    echo   Instalador terminou com codigo %RC%. Veja os detalhes na pasta logs.
) else (
    echo   Instalador finalizado.
)
echo.
echo   Pressione qualquer tecla para fechar.
pause >nul
exit /b %RC%
