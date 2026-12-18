#requires -Version 5.1
<#
.SYNOPSIS
  NS25 native compatibility witness: create -> save -> reopen -> export a map
  with Node Graph v2 + Shader Graph, then launch the SAME exported folder in
  real Battlezone 2.0.185 under Stock, VRV and an available compatible custom
  Workshop mod without BZ_MAP_MAG asset profiles or linked folders.

.DESCRIPTION
  Uses tools/Start-Playtest.ps1 for real launches. Every run must reach
  MISSION/RUN, exit normally and contain zero SAVEGAME CORRUPT lines. The
  exported folder is self-contained (native map files, Lua script, verified
  Stock LuaMission.dll). VSR is reported blocked because the installed VSR
  Workshop profile is missing dependency 3627212766; it is never claimed.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string] $Godot,
    [Parameter(Mandatory = $true)][string] $Game,
    [Parameter(Mandatory = $true)][string] $VrvSource,
    [string] $OutDir = '',
    [int] $SettleSeconds = 3,
    [int] $LaunchTimeoutSec = 90,
    [switch] $KeepWork
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
$app = Join-Path $repo 'app'
$startPlaytest = Join-Path $PSScriptRoot 'Start-Playtest.ps1'
$stopOwned = Join-Path $PSScriptRoot 'Stop-OwnedProcesses.ps1'
$cleanBuild = Join-Path $PSScriptRoot 'Clean-Build.ps1'
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')

if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Godot executable missing: $Godot" }
if (-not (Test-Path -LiteralPath $Game -PathType Container)) { throw "Game directory missing: $Game" }
if (-not (Test-Path -LiteralPath $VrvSource -PathType Container)) { throw "VRV source missing: $VrvSource" }
if (-not (Get-Process steam -ErrorAction SilentlyContinue)) { throw 'Steam is not running; a real BZCC launch is impossible.' }
if (Get-Process battlezone2 -ErrorAction SilentlyContinue) {
    $ext = Get-Process battlezone2 -ErrorAction SilentlyContinue | Select-Object -First 1
    throw "External battlezone2.exe session already running (PID $($ext.Id)); refusing to disturb the operator session."
}
$plgr = Join-Path $Game 'maps/Missions/Instant/PLGR/plgr.bzn'
if (-not (Test-Path -LiteralPath $plgr -PathType Leaf)) { throw "Stock plgr.bzn fixture missing: $plgr" }

if (-not $OutDir) {
    $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-ns25-native-' + [guid]::NewGuid().ToString('N'))
}
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$workDir = Join-Path $OutDir 'fixture'
if (Test-Path -LiteralPath $workDir) { Remove-Item -LiteralPath $workDir -Recurse -Force }
New-Item -ItemType Directory -Path $workDir -Force | Out-Null
$logPath = Join-Path $OutDir 'ns25-native-game.log'
$trace = [System.Collections.Generic.List[string]]::new()

function Add-Trace([string] $line) {
    $trace.Add($line)
    Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
}

function Get-Sha([string] $path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-LogText([string] $path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    try {
        $fs = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $sr = New-Object IO.StreamReader($fs)
        $text = $sr.ReadToEnd(); $sr.Close(); $fs.Close()
        return $text
    } catch { return '' }
}

if (-not ('BzNs25Win32' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class BzNs25Win32 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
    public static IntPtr FindMainWindow(uint targetPid) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint p; GetWindowThreadProcessId(h, out p);
            if (p == targetPid) {
                var t = new StringBuilder(256); GetWindowText(h, t, 256);
                if (t.ToString().Contains("BZCC") || t.ToString().Contains("Battlezone")) { found = h; return false; }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}
"@
}

$gameSlot = $null
$results = [System.Collections.Generic.List[object]]::new()
$overallOk = $false
try {
    $gameSlot = Enter-BzmagGameSlot $repo 'ns25-native'
    Add-Trace ("NS25_NATIVE_ENV godot=$Godot game=$Game vrv=$VrvSource out=$OutDir")

    # 1. Generate the map with Node Graph v2 + Shader Graph, save/reopen and export.
    $fixtureLog = Join-Path $OutDir 'fixture.log'
    $psArgs = @('--headless', '--log-file', $fixtureLog, '--path', $app, '--script', 'res://tests/ns25_native_fixture.gd', '--', $plgr, $workDir, $Game, $VrvSource)
    $fixturePsi = [Diagnostics.ProcessStartInfo]::new()
    $fixturePsi.FileName = $Godot
    $fixturePsi.UseShellExecute = $false
    $fixturePsi.CreateNoWindow = $true
    foreach ($fixtureArg in $psArgs) { $fixturePsi.ArgumentList.Add([string]$fixtureArg) }
    $fixtureProc = [Diagnostics.Process]::Start($fixturePsi)
    $null = $fixtureProc.WaitForExit(300000)
    $fixtureProc.Dispose()
    $fixtureText = if (Test-Path -LiteralPath $fixtureLog -PathType Leaf) { Get-Content -LiteralPath $fixtureLog -Raw -Encoding UTF8 } else { '' }
    if ($fixtureText -notmatch 'FAILURES: 0') {
        throw "Native fixture generation failed. See $fixtureLog"
    }
    $bznMatch = [regex]::Match($fixtureText, '^NS25_NATIVE_BNZ=(.+)$', [Text.RegularExpressions.RegexOptions]::Multiline)
    if (-not $bznMatch.Success) { throw 'Fixture did not print NS25_NATIVE_BNZ.' }
    $exportedBzn = $bznMatch.Groups[1].Value.Trim()
    if (-not (Test-Path -LiteralPath $exportedBzn -PathType Leaf)) { throw "Exported BZN missing: $exportedBzn" }
    $exportFolder = Split-Path -Parent $exportedBzn
    Add-Trace ("NS25_NATIVE_FIXTURE bzn=$exportedBzn folder=$exportFolder files=" + (@(Get-ChildItem -LiteralPath $exportFolder -File).Count))
    Add-Trace ("NS25_NATIVE_FIXTURE sha256=" + (Get-Sha $exportedBzn))

    # 2. Launch the same exported folder in Stock, VRV and a complete compatible custom Workshop mod.
    $profiles = @(
        @{ Name = 'stock'; Mod = 'stock'; MissionProfile = 'lua'; UseVrv = $false },
        @{ Name = 'vrv'; Mod = 'vrv'; MissionProfile = 'lua'; UseVrv = $true },
        @{ Name = 'custom-ws-1603658658'; Mod = 'custom:ws-1603658658'; MissionProfile = 'lua'; UseVrv = $false }
    )
    $docsDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games/Battlezone Combat Commander'

    foreach ($prof in $profiles) {
        $name = [string]$prof.Name
        $mod = [string]$prof.Mod
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $beforeNames = @{}
        Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue | ForEach-Object { $beforeNames[$_.Name] = $true }
        $startUtc = [DateTime]::UtcNow.AddSeconds(-2)
        $startArgs = @{
            Game = $Game; Godot = $Godot; ModProfile = $mod
            MissionProfile = [string]$prof.MissionProfile; Mission = $exportedBzn
        }
        if ([bool]$prof.UseVrv) { $startArgs['VrvSource'] = $VrvSource }
        $launch = & $startPlaytest @startArgs
        $bzPid = [int]$launch.ProcessId
        $runDir = [string]$launch.Run
        $runToken = Split-Path -Leaf $runDir
        Add-Trace ("NS25_NATIVE_LAUNCH profile=$name mod=$mod pid=$bzPid run=$runToken")
        $reached = $false
        $deadline = [DateTime]::UtcNow.AddSeconds($LaunchTimeoutSec)
        $liveLog = $null
        while ([DateTime]::UtcNow -lt $deadline) {
            $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
            $cand = Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
                Where-Object { -not $beforeNames.ContainsKey($_.Name) -or $_.LastWriteTimeUtc -ge $startUtc } |
                Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
            if ($cand) {
                $liveLog = $cand.FullName
                $text = Get-LogText $cand.FullName
                if ($text -match '\[Main\] Entering run code \[MISSION\]' -and $text -match '\[Mission\] Entering run code \[RUN\]') {
                    $reached = $true
                    break
                }
            }
            if (-not $p -or $p.HasExited) { break }
            Start-Sleep -Milliseconds 400
        }
        if ($reached) {
            Start-Sleep -Seconds $SettleSeconds
            $hwnd = [BzNs25Win32]::FindMainWindow([uint32]$bzPid)
            if ($hwnd -ne [IntPtr]::Zero) {
                [void][BzNs25Win32]::PostMessage($hwnd, 0x0112, [IntPtr]0xF060, [IntPtr]::Zero)
                Start-Sleep -Milliseconds 400
                $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                if ($p -and -not $p.HasExited) {
                    [void][BzNs25Win32]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
                }
            } else {
                $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                if ($p -and -not $p.HasExited) { $null = $p.CloseMainWindow() }
            }
            $exWait = [DateTime]::UtcNow.AddSeconds(25)
            while ([DateTime]::UtcNow -lt $exWait) {
                $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                if (-not $p -or $p.HasExited) { break }
                Start-Sleep -Milliseconds 300
            }
        }
        $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
        if ($p -and -not $p.HasExited) {
            & $stopOwned -Apply -RunToken $runToken | Out-Null
        }
        if (Test-Path -LiteralPath $runDir -PathType Container) {
            & $cleanBuild -Keep 0 -Apply | Out-Null
        }
        Start-Sleep -Milliseconds 800
        $finalLog = Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
            Where-Object { -not $beforeNames.ContainsKey($_.Name) -or $_.LastWriteTimeUtc -ge $startUtc } |
            Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
        $logRaw = if ($finalLog) { Get-LogText $finalLog.FullName } else { '' }
        $normalExit = $logRaw -match 'System shutdown normally'
        $corrupt = $logRaw -match 'SAVEGAME CORRUPT'
        $crashedName = $finalLog -and $finalLog.Name -like 'Battlezone-Crashed*'
        $ok = $reached -and $finalLog -and (-not $corrupt) -and $normalExit -and (-not $crashedName)
        $sw.Stop()
        $rec = [pscustomobject]@{
            name = $name
            modProfile = $mod
            status = if ($ok) { 'PASS' } else { 'FAIL' }
            durationSec = [Math]::Round($sw.Elapsed.TotalSeconds, 2)
            reachedMission = $reached
            normalExit = $normalExit
            crashedLog = [bool]$crashedName
            savegameCorrupt = [bool]$corrupt
            log = if ($finalLog) { $finalLog.Name } else { '' }
            logSha256 = if ($finalLog) { Get-Sha $finalLog.FullName } else { '' }
            exportedBzn = $exportedBzn
        }
        $results.Add($rec)
        Add-Trace ("NS25_NATIVE_RESULT profile=$name status=$($rec.status) dur=$($rec.durationSec)s reached=$reached normalExit=$normalExit corrupt=$corrupt log=$($rec.log) sha256=$($rec.logSha256)")
    }

    # Honest environment disposition for VSR (installed profile is incomplete).
    $vsrRec = [pscustomobject]@{
        name = 'vsr'
        modProfile = 'vsr'
        status = 'SKIPPED_WITH_REASON'
        reason = 'Installed VSR Workshop profile is incomplete: missing dependency 3627212766; not launched or claimed.'
    }
    $results.Add($vsrRec)
    Add-Trace ("NS25_NATIVE_RESULT profile=vsr status=SKIPPED_WITH_REASON reason=" + $vsrRec.reason)

    $allPass = @($results | Where-Object { $_.status -eq 'FAIL' }).Count -eq 0 -and @($results | Where-Object { $_.status -eq 'PASS' }).Count -eq 3
    $overallOk = $allPass
    $summary = [pscustomobject]@{
        schema = 'bzmag.ns25-native-game/1'
        status = if ($allPass) { 'PASS' } else { 'FAIL' }
        exportedBzn = $exportedBzn
        profiles = @($results.ToArray())
    }
    $resultPath = Join-Path $OutDir 'ns25-native-game-results.json'
    $summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $resultPath -Encoding UTF8
    Add-Trace ("NS25_NATIVE_SUMMARY status=$($summary.status) results=$resultPath")
}
catch {
    Add-Trace ("NS25_NATIVE_ERROR " + $_.Exception.Message)
    if (-not (Test-Path -LiteralPath $OutDir -PathType Container)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
    try {
        [pscustomobject]@{ schema = 'bzmag.ns25-native-game/1'; status = 'FAIL'; error = $_.Exception.Message; profiles = @($results.ToArray()) } |
            ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $OutDir 'ns25-native-game-results.json') -Encoding UTF8
    } catch {}
}
finally {
    if ($gameSlot) {
        try { Exit-BzmagGameSlot $gameSlot } catch {}
    }
    if (-not $KeepWork) {
        try {
            if (Test-Path -LiteralPath $workDir) { Remove-Item -LiteralPath $workDir -Recurse -Force }
        } catch {}
    }
}
Write-Output (Get-Content -LiteralPath $logPath -Raw)
if ($overallOk) {
    Write-Output 'PASS: NS25 portable native game witness (Stock, VRV, custom Workshop mod; VSR skipped with reason)'
    Write-Output 'FAILURES: 0'
    exit 0
} else { exit 1 }
