@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Activate.ps1" -Stop %*
set "result=%errorlevel%"
if not "%result%"=="0" pause
exit /b %result%
