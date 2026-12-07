@echo off
if not exist "%~dp0interno\Instalar.ps1" (echo Primero extrae el ZIP completo y vuelve a abrir Instalar. & pause & exit /b 1)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0interno\Instalar.ps1" %* & exit /b
