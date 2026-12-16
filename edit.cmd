@echo off
setlocal
rem Use GODOT_EXE if set, otherwise find a Godot 4 executable on PATH.
set "GODOT=%GODOT_EXE%"
if not defined GODOT for /f "delims=" %%P in ('where godot4.exe 2^>nul') do if not defined GODOT set "GODOT=%%P"
if not defined GODOT for /f "delims=" %%P in ('where godot.exe 2^>nul') do if not defined GODOT set "GODOT=%%P"
if not defined GODOT (
  echo [!] Godot 4 not found. Set GODOT_EXE to the full path of Godot 4.7.x, or add it to PATH.
  pause
  exit /b 1
)
start "" "%GODOT%" --editor --path "%~dp0."
