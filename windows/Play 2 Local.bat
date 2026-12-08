@echo off
if "%~1"=="" (
  start "" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0LocalSession.ps1" -Action Play2 -Interactive
  exit /b
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0LocalSession.ps1" -Action Play2 %*
exit /b %errorlevel%
