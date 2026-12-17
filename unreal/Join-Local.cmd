@echo off
cd /d "%~dp0"
python -B Tools\play.py --join 3
if errorlevel 1 pause
