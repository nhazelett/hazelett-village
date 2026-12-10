@echo off
setlocal
if "%~1"=="" (
  echo Usage: "Play 8 Local.bat" "path to extracted Windows build" [frame count]
  exit /b 2
)
set "frames=%~2"
if not defined frames set "frames=1200"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~1\LocalSession.ps1" -Action PlayAllHeadless -Headless -QuitAfter %frames% -VerificationScript "%~dp0full_session.gd"
exit /b %errorlevel%
