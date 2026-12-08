@echo off
if "%~1"=="" (
  start "" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0LocalSession.ps1" -Action Logs -Interactive
  exit /b
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0LocalSession.ps1" -Action Logs %*
exit /b %errorlevel%
