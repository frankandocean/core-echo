@echo off
setlocal
rem Same rename workaround as run.cmd (GamePP crashes the original exe name).
set "GODOT=D:\DSH CODE\tools\godot\Godot4.exe"
if not exist "%GODOT%" (
  set "GODOT=D:\DSH CODE\tools\godot\Godot_v4.7.2-stable_win64.exe"
)
if not exist "%GODOT%" (
  echo [!] Godot not found under D:\DSH CODE\tools\godot
  pause
  exit /b 1
)
start "" "%GODOT%" --editor --path "%~dp0."
