@echo off
setlocal
cd /d "%~dp0"
set "PYTHONUTF8=1"
if not exist ".venv\Scripts\python.exe" goto missing
".venv\Scripts\python.exe" -m pytest -q
set "RC=%ERRORLEVEL%"
goto finish
:missing
echo Run install.cmd first.
set "RC=2"
:finish
if /i not "%~1"=="--ci" pause
exit /b %RC%
