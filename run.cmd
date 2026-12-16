@echo off
setlocal
rem Godot lives under D:\DSH CODE\tools\godot. It is deliberately renamed to Godot4.exe:
rem "游戏加加 / GamePP" injects GPP64.dll into binaries whose name it recognises as a
rem game engine and crashes them (0xC0000005) on this machine.
set "GODOT=D:\DSH CODE\tools\godot\Godot4.exe"
if not exist "%GODOT%" (
  set "GODOT=D:\DSH CODE\tools\godot\Godot_v4.7.2-stable_win64.exe"
)
if not exist "%GODOT%" (
  echo [!] Godot not found under D:\DSH CODE\tools\godot
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0."
