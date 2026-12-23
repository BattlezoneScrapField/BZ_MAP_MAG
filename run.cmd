@echo off
setlocal
rem Starts the program out of its sources with Godot 4.7.2. A map can be dropped on this file.
set "ROOT=%~dp0"
call "%~dp0tools\_godot.cmd" || exit /b 2
if "%~1"=="" (start "" "%GODOT_EXE%" --path "%ROOT%app") else (start "" "%GODOT_EXE%" --path "%ROOT%app" -- "%~1")
