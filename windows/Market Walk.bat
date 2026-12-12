@echo off
setlocal
cd /d "%~dp0" || exit /b 1
if not exist "Hazelett Village.exe" (
  echo Extract the whole ZIP first. Keep Market Walk.bat beside Hazelett Village.exe.
  pause
  exit /b 1
)
set "options="
if /I "%~1"=="--verify-walk" set "options=--headless --log-file market-check.log"
start "" /wait "%~dp0Hazelett Village.exe" %options% -- --market-walk %*
exit /b %errorlevel%
