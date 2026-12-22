@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Activate.ps1" %*
set "result=%errorlevel%"
if not "%result%"=="0" (
    echo.
    echo Startup failed. Review the message above.
    pause
)
exit /b %result%
