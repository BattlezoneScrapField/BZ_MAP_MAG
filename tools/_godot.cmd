@echo off
rem Sets GODOT_EXE and fetches the converter. The other files here call it.
set "GODOT_EXE=%GODOT%"
rem A file of your own that stays on your computer: set "GODOT_EXE=C:\...\Godot.exe"
if not defined GODOT_EXE if exist "%~dp0godot.local.cmd" call "%~dp0godot.local.cmd"
if not defined GODOT_EXE for %%I in (godot.exe) do set "GODOT_EXE=%%~$PATH:I"
if not defined GODOT_EXE (
  echo Godot 4.7.2 was not found.
  echo Add godot.exe to PATH or set the GODOT environment variable to the Godot executable.
  exit /b 2
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0get-converter.ps1"
exit /b %ERRORLEVEL%
