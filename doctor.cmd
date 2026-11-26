@echo off
setlocal
cd /d "%~dp0"
set "PYTHONUTF8=1"
if not exist ".venv\Scripts\python.exe" goto missing
if /i "%~1"=="--offline" goto offline
if /i "%~1"=="--probe" goto probe
echo Public read-only access checks for TapTap and Xiaohongshu.
echo No login, posting, retries or export of page contents.
choice /C YN /N /M "Run public platform checks? [Y/N] "
if errorlevel 2 goto offline
if errorlevel 1 goto probe
goto offline
:probe
".venv\Scripts\python.exe" -m gameops.runtime --probe all
goto result
:offline
".venv\Scripts\python.exe" -m gameops.runtime
:result
set "RC=%ERRORLEVEL%"
echo Report: runtime\doctor.json
echo Exit code: %RC% (0=ready, 2=local failure, 3=platform incomplete)
goto finish
:missing
echo Run install.cmd first.
set "RC=2"
:finish
if /i "%~1"=="--offline" exit /b %RC%
if /i "%~1"=="--probe" exit /b %RC%
pause
exit /b %RC%
