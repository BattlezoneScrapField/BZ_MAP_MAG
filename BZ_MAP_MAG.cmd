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

rem Wave G (NS21): --certified launches the LAST ACCEPTED artifact from the
rem immutable store, never the current published candidate. The resolver owns
rem the identity checks; this script never promotes a candidate by launching it.
if "%CERTIFIED%"=="1" (
    if "%USE_DEV%"=="1" (
        echo [BZ_MAP_MAG] --certified and --dev are mutually exclusive.
        exit /b 2
    )
    set "CERT_EXE="
    set "CERT_DIR="
    for /f "usebackq delims=" %%I in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%tools\Get-LaunchRoute.ps1" -Repo "%ROOT:~0,-1%" -Field certifiedExe`) do set "CERT_EXE=%%I"
    for /f "usebackq delims=" %%I in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%tools\Get-LaunchRoute.ps1" -Repo "%ROOT:~0,-1%" -Field certifiedWorkDir`) do set "CERT_DIR=%%I"
    if not defined CERT_EXE (
        echo [BZ_MAP_MAG] No certified artifact is available. Launch without --certified for the current published candidate, or run tools\Get-LaunchRoute.ps1 for the exact status.
        powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%tools\Get-LaunchRoute.ps1" -Repo "%ROOT:~0,-1%"
        exit /b 3
    )
    if "%DRY_RUN%"=="1" (
        if defined MAP_ARG (
            echo "!CERT_EXE!" "%MAP_ARG%"
        ) else (
            echo "!CERT_EXE!"
        )
        exit /b 0
    )
    if defined MAP_ARG (
        start "" /D "!CERT_DIR!" "!CERT_EXE!" "%MAP_ARG%"
    ) else (
        start "" /D "!CERT_DIR!" "!CERT_EXE!"
    )
    exit /b 0
)

if "%USE_DEV%"=="0" (
    if exist "%ROOT%BZ_MAP_MAG.exe" if exist "%ROOT%BZ_MAP_MAG.pck" (
        if "%DRY_RUN%"=="1" (
            if defined MAP_ARG (
                echo "%ROOT%BZ_MAP_MAG.exe" "%MAP_ARG%"
            ) else (
                echo "%ROOT%BZ_MAP_MAG.exe"
            )
            exit /b 0
        )
        if defined MAP_ARG (
            start "" /D "%ROOT%" "%ROOT%BZ_MAP_MAG.exe" "%MAP_ARG%"
        ) else (
            start "" /D "%ROOT%" "%ROOT%BZ_MAP_MAG.exe"
        )
        exit /b 0
    )
)

set "GODOT_EXE="
if defined BZ_MAP_MAG_GODOT if exist "%BZ_MAP_MAG_GODOT%" set "GODOT_EXE=%BZ_MAP_MAG_GODOT%"
if not defined GODOT_EXE (
    for /f "delims=" %%I in ('where godot.exe 2^>nul') do (
        if not defined GODOT_EXE set "GODOT_EXE=%%I"
    )
)
if not defined GODOT_EXE (
    if exist "V:\__STORE_V\_SOFT\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64.exe" (
        set "GODOT_EXE=V:\__STORE_V\_SOFT\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64.exe"
    )
)

if not defined GODOT_EXE (
    echo [BZ_MAP_MAG] Neither BZ_MAP_MAG.exe nor Godot 4.7.2 was found.
    echo Set BZ_MAP_MAG_GODOT or run tools\Build-Desktop.ps1 -ToRoot.
    exit /b 1
)

if "%DRY_RUN%"=="1" (
    if defined MAP_ARG (
        echo "%GODOT_EXE%" --path "%ROOT%app" -- "%MAP_ARG%"
    ) else (
        echo "%GODOT_EXE%" --path "%ROOT%app"
    )
    exit /b 0
)
if defined MAP_ARG (
    start "" /D "%ROOT%" "%GODOT_EXE%" --path "%ROOT%app" -- "%MAP_ARG%"
) else (
    start "" /D "%ROOT%" "%GODOT_EXE%" --path "%ROOT%app"
)
exit /b 0
