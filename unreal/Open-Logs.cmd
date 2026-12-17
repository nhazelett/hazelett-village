@echo off
cd /d "%~dp0"
python -B Tools\session_logs.py
if errorlevel 1 pause
