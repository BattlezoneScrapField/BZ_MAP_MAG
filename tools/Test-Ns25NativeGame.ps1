#requires -Version 5.1
<#
.SYNOPSIS
  Native compatibility witness: create -> save -> reopen -> export a map with
  Node Graph v2 + Shader Graph, relocate the package to an independent folder
  without source/asset roots, then launch the SAME exported map folder in real
  Battlezone 2.0.185 under Stock, VRV, VSR and an available compatible custom
  Workshop mod.

.DESCRIPTION
  Uses tools/Start-Playtest.ps1 for ValidateOnly + real launches. Every run must
  be READY with the environment-authentic verified mission DLL, reach MISSION/RUN,
  exit normally and contain zero SAVEGAME CORRUPT lines. The exported map files
  are byte-identical across profiles; VSR intentionally uses its own verified
  LuaMission.dll (Stock's DLL is refused for VSR by HASH_MISMATCH) while Stock,
  VRV and the custom mod use the verified Stock DLL through VRV's explicit
  inheritance / custom inheritance rules. The original fixture project and
  exported files are hash-checked as untouched after all runs.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string] $Godot,
    [Parameter(Mandatory = $true)][string] $Game,
    [Parameter(Mandatory = $true)][string] $VrvSource,
    [string] $OutDir = '',
    [string] $CustomModProfile = '',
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

$workshopRoot = Join-Path (Split-Path (Split-Path $Game -Parent) -Parent) 'workshop/content/624970'
$stockLuaDll = Join-Path $Game 'Missions/LuaMission.dll'
$vsrLuaDll = Join-Path $workshopRoot '1325933293/VSR/Missions/LuaMission.dll'
if (-not (Test-Path -LiteralPath $stockLuaDll -PathType Leaf)) { throw "Stock LuaMission.dll missing: $stockLuaDll" }
if (-not (Test-Path -LiteralPath $vsrLuaDll -PathType Leaf)) { throw "VSR LuaMission.dll missing: $vsrLuaDll" }
if (-not $CustomModProfile) {
    foreach ($candidate in @('custom:ws-2319244444', 'custom:ws-3728347411', 'custom:ws-2344006579', 'custom:ws-1603658658')) {
        $cid = $candidate -replace '^custom:ws-', ''
        if (Test-Path -LiteralPath (Join-Path $workshopRoot $cid) -PathType Container) {
            $CustomModProfile = $candidate
            break
        }
    }
}
if (-not $CustomModProfile) { throw 'No installed compatible custom Workshop config mod found for the portability witness.' }

if (-not $OutDir) {
    $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-ns25-native-' + [guid]::NewGuid().ToString('N'))
}
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$workDir = Join-Path $OutDir 'fixture'
if (Test-Path -LiteralPath $workDir) { Remove-Item -LiteralPath $workDir -Recurse -Force }
New-Item -ItemType Directory -Path $workDir -Force | Out-Null
$logPath = Join-Path $OutDir 'ns25-native-game.log'
$trace = [System.Collections.Generic.List[string]]::new()
$relocRoot = ''

function Add-Trace([string] $line) {
    $trace.Add($line)
    Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
}

function Get-Sha([string] $path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { return '' }
    return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-FileHashMap([string] $dir) {
    $map = @{}
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return $map }
    $rootFull = [IO.Path]::GetFullPath($dir).TrimEnd('\', '/')
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Recurse -File)) {
        $rel = $f.FullName.Substring($rootFull.Length).TrimStart('\', '/').Replace('\', '/')
        $map[$rel] = Get-Sha $f.FullName
    }
    return $map
}

function Copy-Tree([string] $src, [string] $dst) {
    $rootFull = [IO.Path]::GetFullPath($src).TrimEnd('\', '/')
    foreach ($f in @(Get-ChildItem -LiteralPath $src -Recurse -File)) {
        $rel = $f.FullName.Substring($rootFull.Length).TrimStart('\', '/')
        $out = Join-Path $dst $rel
        $parent = Split-Path -Parent $out
        if ($parent) { [IO.Directory]::CreateDirectory($parent) | Out-Null }
        Copy-Item -LiteralPath $f.FullName -Destination $out -Force
    }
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

function ConvertTo-QuotedArgument([string] $Value) {
    if ($Value -notmatch '[\s"]') { return $Value }
    $out = ''
    $backslashes = 0
    foreach ($ch in $Value.ToCharArray()) {
        if ($ch -eq '\') { $backslashes++; continue }
        if ($ch -eq '"') {
            $out += ('\' * ($backslashes * 2 + 1)) + '"'
            $backslashes = 0
            continue
        }
        if ($backslashes -gt 0) { $out += ('\' * $backslashes); $backslashes = 0 }
        $out += $ch
    }
    if ($backslashes -gt 0) { $out += ('\' * ($backslashes * 2)) }
    return '"' + $out + '"'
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
$originalIntact = $false
$originalPackage = $null
try {
    $gameSlot = Enter-BzmagGameSlot $repo 'ns25-native'
    Add-Trace ("NS25_NATIVE_ENV godot=$Godot game=$Game vrv=$VrvSource out=$OutDir custom=$CustomModProfile vsrDll=$vsrLuaDll")

    # 1. Generate the map with Node Graph v2 + Shader Graph, save/reopen and export.
    $fixtureLog = Join-Path $OutDir 'fixture.log'
    $psArgs = @('--headless', '--log-file', $fixtureLog, '--path', $app, '--script', 'res://tests/ns25_native_fixture.gd', '--', $plgr, $workDir, $Game, $VrvSource)
    $fixturePsi = [Diagnostics.ProcessStartInfo]::new()
    $fixturePsi.FileName = $Godot
    $fixturePsi.UseShellExecute = $false
    $fixturePsi.CreateNoWindow = $true
    $fixturePsi.Arguments = (@($psArgs | ForEach-Object { ConvertTo-QuotedArgument ([string]$_) }) -join ' ')
    $fixtureProc = [Diagnostics.Process]::Start($fixturePsi)
    $null = $fixtureProc.WaitForExit(300000)
    $fixtureProc.Dispose()
    $fixtureText = if (Test-Path -LiteralPath $fixtureLog -PathType Leaf) { Get-Content -LiteralPath $fixtureLog -Raw -Encoding UTF8 } else { '' }
    if ($fixtureText -notmatch 'FAILURES: 0') {
        throw "Native fixture generation failed. See $fixtureLog"
    }
    $bznMatch = [regex]::Match($fixtureText, '^NS25_NATIVE_BNZ=(.+)$', [Text.RegularExpressions.RegexOptions]::Multiline)
    if (-not $bznMatch.Success) { throw 'Fixture did not print NS25_NATIVE_BNZ.' }
    $projectMatch = [regex]::Match($fixtureText, '^NS25_NATIVE_PROJECT=(.+)$', [Text.RegularExpressions.RegexOptions]::Multiline)
    $sourceProject = if ($projectMatch.Success) { $projectMatch.Groups[1].Value.Trim() } else { '' }
    $exportedBzn = $bznMatch.Groups[1].Value.Trim()
    if (-not (Test-Path -LiteralPath $exportedBzn -PathType Leaf)) { throw "Exported BZN missing: $exportedBzn" }
    $exportFolder = Split-Path -Parent $exportedBzn
    $sourceMapDir = Split-Path -Parent $exportedBzn
    $originalHashes = Get-FileHashMap $exportFolder
    $originalProjectSha = Get-Sha $sourceProject
    Add-Trace ("NS25_NATIVE_FIXTURE bzn=$exportedBzn folder=$exportFolder files=" + $originalHashes.Count + " sha256=" + (Get-Sha $exportedBzn) + " projectSha256=" + $originalProjectSha)

    # 2. Relocate to a completely independent directory (no source roots, no asset profile).
    $relocRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-ns25-reloc-' + [guid]::NewGuid().ToString('N'))
    $relocDir = Join-Path $relocRoot 'map'
    $relocVsrDir = Join-Path $relocRoot 'map-vsr'
    New-Item -ItemType Directory -Path $relocDir -Force | Out-Null
    Copy-Tree $exportFolder $relocDir
    $relocHashes = Get-FileHashMap $relocDir
    $copyExact = ($relocHashes.Count -eq $originalHashes.Count)
    if ($copyExact) {
        foreach ($k in $originalHashes.Keys) {
            if (-not $relocHashes.ContainsKey($k) -or $relocHashes[$k] -ne $originalHashes[$k]) { $copyExact = $false; break }
        }
    }
    if (-not $copyExact) { throw 'Relocated package copy is not byte-identical to the exported package.' }
    New-Item -ItemType Directory -Path $relocVsrDir -Force | Out-Null
    Copy-Tree $exportFolder $relocVsrDir
    Copy-Item -LiteralPath $vsrLuaDll -Destination (Join-Path $relocVsrDir 'LuaMission.dll') -Force
    $vsrHashes = Get-FileHashMap $relocVsrDir
    $vsrOnlyDllDiff = ($vsrHashes.Count -eq $originalHashes.Count)
    if ($vsrOnlyDllDiff) {
        foreach ($k in $originalHashes.Keys) {
            if ($k -eq 'LuaMission.dll') { continue }
            if (-not $vsrHashes.ContainsKey($k) -or $vsrHashes[$k] -ne $originalHashes[$k]) { $vsrOnlyDllDiff = $false; break }
        }
    }
    if (-not $vsrOnlyDllDiff) { throw 'VSR relocated package changed files other than LuaMission.dll.' }
    $relocatedBzn = Join-Path $relocDir (Split-Path -Leaf $exportedBzn)
    $relocatedVsrBzn = Join-Path $relocVsrDir (Split-Path -Leaf $exportedBzn)
    Add-Trace ("NS25_NATIVE_RELOC source=$exportFolder relocated=$relocDir vsrVariant=$relocVsrDir files=$($originalHashes.Count) copyExact=$copyExact vsrOnlyDllDiff=$vsrOnlyDllDiff stockDllSha=" + (Get-Sha $stockLuaDll) + " vsrDllSha=" + (Get-Sha $vsrLuaDll) + " vsrPackageDllSha=" + (Get-Sha (Join-Path $relocVsrDir 'LuaMission.dll')))

    # 3. Validate and launch the SAME relocated map assets in Stock, VRV, VSR and custom Workshop.
    $profiles = @(
        @{ Name = 'stock'; Mod = 'stock'; MissionProfile = 'lua'; UseVrv = $false; PackageDir = $relocDir; Bzn = $relocatedBzn; Variant = 'canonical-stock-dll' },
        @{ Name = 'vrv'; Mod = 'vrv'; MissionProfile = 'lua'; UseVrv = $true; PackageDir = $relocDir; Bzn = $relocatedBzn; Variant = 'canonical-stock-dll' },
        @{ Name = 'vsr'; Mod = 'vsr'; MissionProfile = 'lua'; UseVrv = $false; PackageDir = $relocVsrDir; Bzn = $relocatedVsrBzn; Variant = 'vsr-runtime-dll' },
        @{ Name = (($CustomModProfile -replace '^custom:ws-', 'custom-ws-')); Mod = $CustomModProfile; MissionProfile = 'lua'; UseVrv = $false; PackageDir = $relocDir; Bzn = $relocatedBzn; Variant = 'canonical-stock-dll' }
    )
    $docsDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games/Battlezone Combat Commander'

    foreach ($prof in $profiles) {
        $name = [string]$prof.Name
        $mod = [string]$prof.Mod
        $packageDir = [string]$prof.PackageDir
        $bzn = [string]$prof.Bzn
        $valArgs = @{
            Game = $Game; Godot = $Godot; ModProfile = $mod
            MissionProfile = [string]$prof.MissionProfile; Mission = $bzn
            ValidateOnly = $true
        }
        if ([bool]$prof.UseVrv) { $valArgs['VrvSource'] = $VrvSource }
        $validated = & $startPlaytest @valArgs
        $valStatus = [string]$validated.Compatibility.validationStatus
        $playStatus = [string]$validated.Compatibility.playtestStatus
        $dllStatus = [string]$validated.DllIdentity.Status
        $dllMatchedMod = [string]$validated.DllIdentity.MatchedMod
        $dllPath = ([string]$validated.DllIdentity.Path).replace('\', '/')
        $luaPath = ([string]$validated.LuaScript).replace('\', '/')
        $pkgNorm = $packageDir.replace('\', '/').TrimEnd('/').ToLowerInvariant()
        $luaInPackage = $luaPath.ToLowerInvariant().StartsWith($pkgNorm + '/')
        $dllInPackage = $dllPath.ToLowerInvariant().StartsWith($pkgNorm + '/')
        $missingMod = @($validated.MissingModDependencies)
        $missingOdfs = @($validated.MissingOdfs)
        $validationOk = ($valStatus -eq 'READY' -and $playStatus -eq 'READY' -and $dllStatus -in @('VERIFIED_EXACT', 'VERIFIED_EXPLICIT_INHERITANCE') -and $luaInPackage -and $dllInPackage -and $missingMod.Count -eq 0 -and $missingOdfs.Count -eq 0)
        Add-Trace ("NS25_NATIVE_VALIDATE profile=$name mod=$mod variant=$($prof.Variant) status=$valStatus play=$playStatus dll=$dllStatus dllMod=$dllMatchedMod dllInPackage=$dllInPackage lua=$luaInPackage missingMod=$($missingMod -join ',') missingOdfs=$($missingOdfs -join ',') ok=$validationOk")

        $sw = [Diagnostics.Stopwatch]::StartNew()
        $beforeNames = @{}
        Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue | ForEach-Object { $beforeNames[$_.Name] = $true }
        $startUtc = [DateTime]::UtcNow.AddSeconds(-2)
        $startArgs = @{
            Game = $Game; Godot = $Godot; ModProfile = $mod
            MissionProfile = [string]$prof.MissionProfile; Mission = $bzn
        }
        if ([bool]$prof.UseVrv) { $startArgs['VrvSource'] = $VrvSource }
        $launch = $null
        $bzPid = 0
        $runDir = ''
        $runToken = ''
        if ($validationOk) {
            $slotDeadline = [DateTime]::UtcNow.AddSeconds(15)
            while ([DateTime]::UtcNow -lt $slotDeadline -and (Get-Process battlezone2 -ErrorAction SilentlyContinue)) {
                Start-Sleep -Milliseconds 500
            }
            $launch = & $startPlaytest @startArgs
            $bzPid = [int]$launch.ProcessId
            $runDir = [string]$launch.Run
            $runToken = Split-Path -Leaf $runDir
            Add-Trace ("NS25_NATIVE_LAUNCH profile=$name mod=$mod pid=$bzPid run=$runToken")
        }
        $reached = $false
        if ($validationOk -and $bzPid -gt 0) {
            $deadline = [DateTime]::UtcNow.AddSeconds($LaunchTimeoutSec)
            while ([DateTime]::UtcNow -lt $deadline) {
                $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                $cand = Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
                    Where-Object { -not $beforeNames.ContainsKey($_.Name) -or $_.LastWriteTimeUtc -ge $startUtc } |
                    Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
                if ($cand) {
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
            if ($runDir -and (Test-Path -LiteralPath $runDir -PathType Container)) {
                & $cleanBuild -Keep 0 -Apply | Out-Null
            }
            Start-Sleep -Milliseconds 800
        }
        $finalLog = Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
            Where-Object { -not $beforeNames.ContainsKey($_.Name) -or $_.LastWriteTimeUtc -ge $startUtc } |
            Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
        $logRaw = if ($finalLog) { Get-LogText $finalLog.FullName } else { '' }
        $normalExit = $logRaw -match 'System shutdown normally'
        $corrupt = $logRaw -match 'SAVEGAME CORRUPT'
        $crashedName = $finalLog -and $finalLog.Name -like 'Battlezone-Crashed*'
        $ok = $validationOk -and $reached -and $finalLog -and (-not $corrupt) -and $normalExit -and (-not $crashedName)
        $sw.Stop()
        $rec = [pscustomobject]@{
            name = $name
            modProfile = $mod
            packageVariant = [string]$prof.Variant
            validationStatus = $valStatus
            playtestStatus = $playStatus
            dllStatus = $dllStatus
            dllMatchedMod = $dllMatchedMod
            dllInPackage = $dllInPackage
            luaInPackage = $luaInPackage
            missingModDependencies = @($missingMod)
            missingOdfs = @($missingOdfs)
            status = if ($ok) { 'PASS' } else { 'FAIL' }
            durationSec = [Math]::Round($sw.Elapsed.TotalSeconds, 2)
            reachedMission = $reached
            normalExit = $normalExit
            crashedLog = [bool]$crashedName
            savegameCorrupt = [bool]$corrupt
            log = if ($finalLog) { $finalLog.Name } else { '' }
            logSha256 = if ($finalLog) { Get-Sha $finalLog.FullName } else { '' }
            relocatedBzn = $bzn
        }
        $results.Add($rec)
        Add-Trace ("NS25_NATIVE_RESULT profile=$name status=$($rec.status) dur=$($rec.durationSec)s reached=$reached normalExit=$normalExit corrupt=$corrupt validation=$valStatus dll=$dllStatus log=$($rec.log) sha256=$($rec.logSha256)")
    }

    # 4. Original fixture project and exported package must be untouched.
    $afterHashes = Get-FileHashMap $exportFolder
    $originalIntact = ($afterHashes.Count -eq $originalHashes.Count)
    if ($originalIntact) {
        foreach ($k in $originalHashes.Keys) {
            if (-not $afterHashes.ContainsKey($k) -or $afterHashes[$k] -ne $originalHashes[$k]) { $originalIntact = $false; break }
        }
    }
    $projectIntact = ((Get-Sha $sourceProject) -eq $originalProjectSha)
    $originalIntact = $originalIntact -and $projectIntact
    Add-Trace ("NS25_NATIVE_ORIGINAL_INTACT exportBytes=$originalIntact project=$projectIntact projectSha256=$originalProjectSha")

    $allPass = @($results | Where-Object { $_.status -eq 'FAIL' }).Count -eq 0 -and @($results | Where-Object { $_.status -eq 'PASS' }).Count -eq 4 -and $originalIntact
    $overallOk = $allPass
    $summary = [pscustomobject]@{
        schema = 'bzmag.ns25-native-game/1'
        status = if ($allPass) { 'PASS' } else { 'FAIL' }
        exportedBzn = $exportedBzn
        originalPackageIntact = $originalIntact
        relocatedPackage = $relocDir
        vsrPackageVariant = $relocVsrDir
        packageFileHashes = $originalHashes
        vsrVariantOnlyDllChanged = $vsrOnlyDllDiff
        stockLuaDllSha256 = (Get-Sha $stockLuaDll)
        vsrLuaDllSha256 = (Get-Sha $vsrLuaDll)
        customModProfile = $CustomModProfile
        profiles = @($results.ToArray())
    }
    $resultPath = Join-Path $OutDir 'ns25-native-game-results.json'
    $summary | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $resultPath -Encoding UTF8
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
            if ($workDir -and (Test-Path -LiteralPath $workDir)) { Remove-Item -LiteralPath $workDir -Recurse -Force }
            if ($relocRoot -and (Test-Path -LiteralPath $relocRoot)) { Remove-Item -LiteralPath $relocRoot -Recurse -Force }
        } catch {}
    }
}
Write-Output (Get-Content -LiteralPath $logPath -Raw)
if ($overallOk) {
    Write-Output 'PASS: NS25 portable native game witness (Stock, VRV, VSR, custom Workshop mod; relocated package; original intact)'
    Write-Output 'FAILURES: 0'
    exit 0
} else { exit 1 }
