@echo off
setlocal
set "updater=%~dp0UpdateGame.ps1"
cd /d "%TEMP%" || exit /b 1
start "" /D "%TEMP%" powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%updater%"
exit /b %errorlevel%
