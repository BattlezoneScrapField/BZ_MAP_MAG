@echo off
setlocal
rem tools\test.cmd                      the tests that need nothing but this repository
rem tools\test.cmd -Only merge_*        only these of them
rem tools\test.cmd -Groups any,game     also those that need the game. If it is not in Steam's
rem                                     usual folder, set BZCC_FOLDER to its folder
rem The list of the tests is tools\tests.txt. Needs PowerShell 7.
for %%I in ("%~dp0..") do set "ROOT=%%~fI"
call "%~dp0_godot.cmd" || exit /b 2
"%GODOT_EXE%" --headless --path "%ROOT%\app" --import >nul 2>&1
pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0test.ps1" %*
exit /b %ERRORLEVEL%
