@echo off
setlocal EnableExtensions EnableDelayedExpansion
set "ROOT=%~dp0"
set "USE_DEV=0"
set "DRY_RUN=0"
set "CERTIFIED=0"

:parse_flags
if /i "%~1"=="--dev" (
    set "USE_DEV=1"
    shift
    goto :parse_flags
)
if /i "%~1"=="--dry-run" (
    set "DRY_RUN=1"
    shift
    goto :parse_flags
)
if /i "%~1"=="--certified" (
    set "CERTIFIED=1"
    shift
    goto :parse_flags
)

set "MAP_ARG="
if not "%~1"=="" set "MAP_ARG=%~1"

rem NS22 Wave A (F87-01..03): every packaged launch consumes ONE resolver
rem decision. --certified asks for the last accepted artifact; the default
rem route asks for the current published candidate. A corrupt, incomplete or
rem missing candidate is refused with its diagnostics and a nonzero exit code,
rem never silently launched and never silently falling back to --dev.
if "%CERTIFIED%"=="1" if "%USE_DEV%"=="1" goto :conflict
if "%USE_DEV%"=="1" goto :dev_route

set "ROUTE=default"
if "%CERTIFIED%"=="1" set "ROUTE=certified"
set "PLAN_exit="
set "PLAN_status="
set "PLAN_exe="
set "PLAN_workdir="
set "PLAN_message="
for /f "usebackq tokens=1,* delims==" %%I in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%tools\Get-LaunchRoute.ps1" -Plan -Route !ROUTE! -Repo "%ROOT:~0,-1%"`) do set "PLAN_%%I=%%J"
if not defined PLAN_exit goto :resolver_fail
if not "!PLAN_exit!"=="0" goto :launch_refused
if "%DRY_RUN%"=="1" goto :dry_run
if not "!PLAN_status!"=="AVAILABLE_CERTIFIED" echo [BZ_MAP_MAG] !PLAN_message!
if defined MAP_ARG goto :start_map
start "" /D "!PLAN_workdir!" "!PLAN_exe!"
exit /b 0
:start_map
start "" /D "!PLAN_workdir!" "!PLAN_exe!" -- "%MAP_ARG%"
exit /b 0

:dry_run
if "%ROUTE%"=="default" if not "!PLAN_status!"=="AVAILABLE_CERTIFIED" echo [BZ_MAP_MAG] !PLAN_message! 1>&2
if defined MAP_ARG goto :dry_map
echo "!PLAN_exe!"
exit /b 0
:dry_map
echo "!PLAN_exe!" -- "%MAP_ARG%"
exit /b 0

:conflict
echo [BZ_MAP_MAG] --certified and --dev are mutually exclusive. 1>&2
exit /b 2

:resolver_fail
echo [BZ_MAP_MAG] Launch resolver produced no decision. Run tools\Get-LaunchRoute.ps1 for details. 1>&2
exit /b 1

:launch_refused
echo [BZ_MAP_MAG] !PLAN_message! 1>&2
echo [BZ_MAP_MAG] Launch refused ^(exit !PLAN_exit!^). Use --dev for an explicit development launch. 1>&2
exit /b !PLAN_exit!

rem Explicit development route: run the Godot project from source. This is
rem never a fallback for a failed packaged launch.
:dev_route
set "GODOT_EXE="
if defined BZ_MAP_MAG_GODOT if exist "%BZ_MAP_MAG_GODOT%" set "GODOT_EXE=%BZ_MAP_MAG_GODOT%"
if not defined GODOT_EXE for /f "delims=" %%I in ('where godot.exe 2^>nul') do if not defined GODOT_EXE set "GODOT_EXE=%%I"
if not defined GODOT_EXE if exist "V:\__STORE_V\_SOFT\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64.exe" set "GODOT_EXE=V:\__STORE_V\_SOFT\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64.exe"
if not defined GODOT_EXE goto :dev_missing
if "%DRY_RUN%"=="1" goto :dev_dry
if defined MAP_ARG goto :dev_start_map
start "" /D "%ROOT%" "%GODOT_EXE%" --path "%ROOT%app"
exit /b 0
:dev_start_map
start "" /D "%ROOT%" "%GODOT_EXE%" --path "%ROOT%app" -- "%MAP_ARG%"
exit /b 0
:dev_dry
if defined MAP_ARG goto :dev_dry_map
echo "%GODOT_EXE%" --path "%ROOT%app"
exit /b 0
:dev_dry_map
echo "%GODOT_EXE%" --path "%ROOT%app" -- "%MAP_ARG%"
exit /b 0
:dev_missing
echo [BZ_MAP_MAG] Godot 4.7.2 was not found for the explicit --dev route. 1>&2
echo Set BZ_MAP_MAG_GODOT or run tools\Build-Desktop.ps1 -ToRoot. 1>&2
exit /b 1
