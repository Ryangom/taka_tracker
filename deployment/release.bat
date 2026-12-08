@echo off
setlocal EnableExtensions

title Taka Tracker - One-Click Release

set "SCRIPT_DIR=%~dp0"
set "NO_PAUSE="
set "FILTERED_ARGS="

:parse_args
if "%~1"=="" goto run_script
if /I "%~1"=="--no-pause" (
  set "NO_PAUSE=1"
  shift
  goto parse_args
)
if /I "%~1"=="-DryRun" (
  set "NO_PAUSE=1"
)
set "FILTERED_ARGS=%FILTERED_ARGS% %1"
shift
goto parse_args

:run_script
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%release.ps1"%FILTERED_ARGS%
set "EXIT_CODE=%ERRORLEVEL%"

echo.
if "%EXIT_CODE%"=="0" (
  echo ============================================================
  echo   RELEASE PROCESS FINISHED SUCCESSFULLY
  echo ============================================================
) else (
  echo ============================================================
  echo   RELEASE PROCESS FAILED ^(Exit Code: %EXIT_CODE%^)
  echo ============================================================
)

if not defined NO_PAUSE (
  echo.
  pause
)

exit /b %EXIT_CODE%
