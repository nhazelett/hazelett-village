@echo off
if "%~1"=="" (
  start "" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0LocalSession.ps1" -Action Play4 -Interactive
  exit /b
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0LocalSession.ps1" -Action Play4 %*
exit /b %errorlevel%
