@echo off
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0ClockAngel-PC-Optimizer.ps1"
if errorlevel 1 (
  echo.
  echo Ocorreu um erro ao abrir o Clock Angel PC Optimizer.
  pause
)
