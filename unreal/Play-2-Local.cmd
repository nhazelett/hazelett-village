@echo off
cd /d "%~dp0"
python -B Tools\play.py 2
if errorlevel 1 pause
