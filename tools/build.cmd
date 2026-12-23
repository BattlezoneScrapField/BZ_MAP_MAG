@echo off
setlocal
rem Builds the program, one exe, into build\. Needs the export templates of Godot.
for %%I in ("%~dp0..") do set "ROOT=%%~fI"
call "%~dp0_godot.cmd" || exit /b 2
"%GODOT_EXE%" --headless --path "%ROOT%\app" --import || exit /b 1
if not exist "%ROOT%\build" mkdir "%ROOT%\build"
"%GODOT_EXE%" --headless --path "%ROOT%\app" --export-release "Windows Desktop" "%ROOT%\build\BZ_MAP_MAG.exe"
exit /b %ERRORLEVEL%
