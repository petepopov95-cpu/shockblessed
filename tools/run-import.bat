@echo off
rem Double-click me. Copies the Shockblessed history into shockblessed.duckdb
rem and prints a short summary. The game folder is only read, never changed.
cd /d "%~dp0"
where python >nul 2>nul
if errorlevel 1 (
  py -3 shockblessed_import.py --market --report
) else (
  python shockblessed_import.py --market --report
)
echo.
pause
