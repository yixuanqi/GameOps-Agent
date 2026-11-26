@echo off
setlocal
cd /d "%~dp0"
set "PYTHONUTF8=1"
if exist ".venv\Scripts\python.exe" goto verify
python -c "import sys; raise SystemExit(sys.version_info < (3,10))" >nul 2>&1
if not errorlevel 1 goto python
py -3 -c "import sys; raise SystemExit(sys.version_info < (3,10))" >nul 2>&1
if errorlevel 1 goto missing
py -3 -m venv .venv
if errorlevel 1 goto fail
goto verify
:python
python -m venv .venv
if errorlevel 1 goto fail
:verify
".venv\Scripts\python.exe" -c "import sys; raise SystemExit(sys.version_info < (3,10))"
if errorlevel 1 goto fail
".venv\Scripts\python.exe" -m pip install -r requirements-dev.txt
if errorlevel 1 goto fail
".venv\Scripts\python.exe" -m playwright install chromium
if errorlevel 1 goto fail
".venv\Scripts\python.exe" -m pytest -q
if errorlevel 1 goto fail
".venv\Scripts\python.exe" -m gameops.runtime
if errorlevel 1 goto fail
echo Install and offline diagnostic passed.
set "RC=0"
goto finish
:missing
echo Python 3.10+ is required. Install Python from python.org and run again.
:fail
echo Installation or self-test failed. See output above.
set "RC=1"
:finish
if /i not "%~1"=="--ci" pause
exit /b %RC%
