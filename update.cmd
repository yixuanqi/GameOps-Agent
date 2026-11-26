@echo off
setlocal
cd /d "%~dp0"
git rev-parse --is-inside-work-tree >nul 2>&1
if errorlevel 1 goto fail
git diff --quiet
if errorlevel 1 goto dirty
git diff --cached --quiet
if errorlevel 1 goto dirty
set "BRANCH="
for /f "delims=" %%B in ('git branch --show-current') do set "BRANCH=%%B"
if not "%BRANCH%"=="main" goto fail
set "REMOTE="
for /f "delims=" %%R in ('git remote get-url origin') do set "REMOTE=%%R"
if /i "%REMOTE%"=="https://github.com/yixuanqi/GameOps-Agent.git" goto fetch
if /i "%REMOTE%"=="https://github.com/yixuanqi/GameOps-Agent" goto fetch
if /i "%REMOTE%"=="git@github.com:yixuanqi/GameOps-Agent.git" goto fetch
goto fail
:fetch
git fetch origin main
if errorlevel 1 goto fail
git merge --ff-only origin/main
if errorlevel 1 goto fail
echo Updated. Review changes; run install.cmd for dependency updates and tests.
set "RC=0"
goto finish
:dirty
echo Local tracked changes detected. Commit or review them manually. Nothing reset.
goto fail
:fail
echo Update stopped. Requires a clean main checkout and the expected origin.
set "RC=1"
:finish
if /i not "%~1"=="--ci" pause
exit /b %RC%
