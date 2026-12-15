@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "DOTNET_CLI_TELEMETRY_OPTOUT=1"
set "DOTNET_NOLOGO=1"
set "VSCMD_SKIP_SENDTELEMETRY=1"

title Hazelett Village - Development Tools
set "HV_ROOT=%~dp0"
set "HV_HOME=%LOCALAPPDATA%\Hazelett Village\DevTools"
set "HV_NODE=%HV_HOME%\node-v24.24.0-win-x64"
set "HV_LOG=%HV_HOME%\Setup.log"
set "HV_BATCH=0"
if /i "%~1"=="--unattended" set "HV_BATCH=1"
echo Hazelett Village - Windows x64 development setup
echo Tools will be placed in "%HV_HOME%".
echo The first setup needs internet access and several GB of free space.
if not exist "%HV_ROOT%tools\setup-windows.mjs" goto missing
if not exist "%HV_ROOT%game\characters\settler.glb" goto missing
if not exist "%HV_ROOT%game\art\cabin\cabin-kit.glb" goto missing
if not exist "%HV_ROOT%tools\asset-studio\package-lock.json" goto missing
if /i not "%PROCESSOR_ARCHITECTURE%"=="AMD64" if /i not "%PROCESSOR_ARCHITEW6432%"=="AMD64" goto arch
if not exist "%HV_HOME%" mkdir "%HV_HOME%"
if not exist "%HV_HOME%" goto fail
> "%HV_LOG%" echo Hazelett Village setup %DATE% %TIME%
echo [1/5] Checking Node.js 24.24.0 ...
if exist "%HV_NODE%\node.exe" if exist "%HV_NODE%\node_modules\npm\bin\npm-cli.js" goto ready
echo Downloading and verifying the official Node.js archive ...
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command ^
  "$ErrorActionPreference='Stop'; $stage=Join-Path $env:HV_HOME ([guid]::NewGuid().ToString()); [IO.Directory]::CreateDirectory($stage) | Out-Null;" ^
  "try { $zip=Join-Path $stage 'node.zip'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12;" ^
  "(New-Object Net.WebClient).DownloadFile('https://nodejs.org/dist/v24.24.0/node-v24.24.0-win-x64.zip',$zip);" ^
  "if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne '97cde0e6f2bfc44422cdb37ea507ca06f257b8bd70852ee532d44684e46561fc') { throw 'Node.js checksum mismatch' };" ^
  "Add-Type -AssemblyName System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::ExtractToDirectory($zip,$stage);" ^
  "[IO.Directory]::Move((Join-Path $stage 'node-v24.24.0-win-x64'),$env:HV_NODE) } finally { Remove-Item -LiteralPath $stage -Recurse -Force }" >> "%HV_LOG%" 2>&1
if errorlevel 1 goto fail
:ready
set "PATH=%HV_NODE%;%PATH%"
"%HV_NODE%\node.exe" "%HV_ROOT%tools\setup-windows.mjs"
if errorlevel 1 goto fail
echo.
echo Setup and checks passed. Your tools are in the Launch folder.
if "%HV_BATCH%"=="1" exit /b 0
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "$path=Join-Path ([Environment]::GetFolderPath('Programs')) 'Hazelett Dev Tools.lnk'; if (!(Test-Path -LiteralPath $path)) { $shortcut=(New-Object -ComObject WScript.Shell).CreateShortcut($path); $shortcut.TargetPath=Join-Path $env:HV_HOME 'Launch'; $shortcut.Save() }" >> "%HV_LOG%" 2>&1
start "" "%HV_HOME%\Launch"
if "%HV_BATCH%"=="0" pause
exit /b 0

:missing
echo Setup files are missing. Use Extract All on the ZIP, then run this file from the extracted folder.
goto stop
:arch
echo This installer requires Windows on an Intel or AMD 64-bit PC.
goto stop
:fail
echo Setup could not finish. Close any running tools, check your connection, then try again.
echo See "%HV_LOG%" for details.
if "%HV_BATCH%"=="0" if exist "%HV_LOG%" start "" "%SystemRoot%\System32\notepad.exe" "%HV_LOG%"
:stop
if "%HV_BATCH%"=="0" pause
exit /b 1
