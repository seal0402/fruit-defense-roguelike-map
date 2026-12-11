@echo off
set "GODOT=D:\PC-Migration-20261103\tools\godot-standard-4.7.2\Godot_v4.7.2-stable_win64.exe"
set "PROJ=%~dp0"
if "%PROJ:~-1%"=="\" set "PROJ=%PROJ:~0,-1%"
if not exist "%GODOT%" (
  echo √ª”–’“µΩ Godot£∫%GODOT%
  pause
  exit /b 1
)
"%GODOT%" --path "%PROJ%"
pause
