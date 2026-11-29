[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Game,
    [Parameter(Mandatory)] [string] $Mission,
    [string] $Godot,
    [string] $VrvSource,
    [string] $Converter,
    [string] $ModProfile,
    [string] $MissionProfile,
    [string[]] $AssetRoots = @(),
    [string] $AssetProfile,
    [string] $ResultFile,
    [string] $PreparedRun,
    [switch] $WaitForGame,
    [switch] $KeepBznLayout,
    [switch] $StartInEditor,
    [switch] $WithoutMissionScript,
    [switch] $ValidateOnly
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')
$preparedRuntime = $null
$junctions = [System.Collections.Generic.List[string]]::new()
$script:PlaytestProfileName = 'BZMAG_Playtest'
$script:PlaytestLockHandle = $null
$script:OwnedRunRecord = $null
$script:GameSlotHandle = $null

function Acquire-BzmagPlaytestProfileLock([string] $ProfileDir, [string] $Workspace, [string] $RunDir) {
    $script:PlaytestLockHandle = Acquire-BzmagPlaytestLock $ProfileDir $script:PlaytestProfileName $Workspace $RunDir
}

function Update-BzmagPlaytestProfileLock([int] $GamePid, [string] $GameStartedUtc, [string] $Workspace, [string] $RunDir) {
    Update-BzmagPlaytestLock $script:PlaytestLockHandle $GamePid $GameStartedUtc
}

function Release-BzmagPlaytestProfileLock([bool] $ClearFile = $true) {
    Release-BzmagPlaytestLock $script:PlaytestLockHandle $ClearFile
    $script:PlaytestLockHandle = $null
}

function Invoke-BzmagPython([string[]] $PyArgs) {
    if ($env:BZMAG_PYTHON -and (Test-Path -LiteralPath $env:BZMAG_PYTHON -PathType Leaf)) {
        return (& $env:BZMAG_PYTHON @PyArgs)
    }
    $pyCmd = Get-Command python -ErrorAction SilentlyContinue
    if ($pyCmd -and $pyCmd.Source -notlike '*\WindowsApps\python.exe') {
        return (& $pyCmd.Source @PyArgs)
    }
    $py3Cmd = Get-Command python3 -ErrorAction SilentlyContinue
    if ($py3Cmd -and $py3Cmd.Source -notlike '*\WindowsApps\python3.exe') {
        return (& $py3Cmd.Source @PyArgs)
    }
    $pyLauncher = Get-Command py -ErrorAction SilentlyContinue
    if ($pyLauncher) {
        $null = & $pyLauncher.Source -3 --version 2>$null
        if ($LASTEXITCODE -eq 0) {
            return (& $pyLauncher.Source -3 @PyArgs)
        }
    }
    foreach ($regRoot in 'HKCU:\SOFTWARE\Python\PythonCore','HKLM:\SOFTWARE\Python\PythonCore') {
        if (-not (Test-Path $regRoot)) { continue }
        foreach ($verKey in (Get-ChildItem $regRoot -ErrorAction SilentlyContinue | Sort-Object PSChildName -Descending)) {
            $inst = Get-ItemProperty (Join-Path $verKey.PSPath 'InstallPath') -ErrorAction SilentlyContinue
            $exePath = if ($inst -and $inst.ExecutablePath) { [string]$inst.ExecutablePath } elseif ($inst -and $inst.'(default)') { Join-Path ([string]$inst.'(default)') 'python.exe' } else { '' }
            if ($exePath -and (Test-Path -LiteralPath $exePath -PathType Leaf)) {
                return (& $exePath @PyArgs)
            }
        }
    }
    throw 'Python 3 runtime not found on PATH (checked BZMAG_PYTHON, python, python3, py -3, and Python registry). Install Python 3 to convert 1196 BZN maps.'
}

function Remove-BzmagRunDirectory([string] $RunDir, [string] $Workspace = '') {
    $resolvedWs = if ($Workspace) { $Workspace } else { (Split-Path -Parent $PSScriptRoot) }
    Remove-BzmagOwnedPlaytestRun $RunDir $resolvedWs
}

function Clear-StaleBuildPlaytestRuns([string] $RepoRoot) {
    Clear-BzmagStalePlaytestRuns $RepoRoot
}

function Clear-PreparedRuntime {
    if (-not $preparedRuntime) { return }
    $gameFolder = Get-Item -LiteralPath $preparedRuntime -Force -ErrorAction SilentlyContinue
    if (-not $gameFolder -or $gameFolder.FullName -ne (Join-Path $run 'game') -or
        ($gameFolder.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return }
    foreach ($path in $junctions) {
        $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        if ($item -and $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            [IO.Directory]::Delete($item.FullName, $false)
        }
    }
    $pending = [System.Collections.Generic.Stack[string]]::new()
    $pending.Push($gameFolder.FullName)
    while ($pending.Count) {
        foreach ($entry in Get-ChildItem -LiteralPath $pending.Pop() -Force) {
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
            if ($entry.PSIsContainer) { $pending.Push($entry.FullName) }
        }
    }
    Remove-Item -LiteralPath $gameFolder.FullName -Recurse -Force
}

function Clear-OwnedRunIfComplete {
    if ($PreparedRun -or -not $run) { return }
    if ($ResultFile) {
        $runPrefix = $run.TrimEnd('\') + '\'
        if ([IO.Path]::GetFullPath($ResultFile).StartsWith($runPrefix, [StringComparison]::OrdinalIgnoreCase)) {
            return
        }
    }
    Remove-BzmagRunDirectory $run
}

function Get-ValidatedPackage([string] $MissionPath) {
    $root = Split-Path -Parent $PSScriptRoot
    $app = Join-Path $root 'app'
    $validator = $Godot
    $project = ''
    if (Test-Path -LiteralPath (Join-Path $app 'project.godot') -PathType Leaf) {
        if (-not $validator) {
            $rootExe = Join-Path $root 'BZ_MAP_MAG.exe'
            if ((Test-Path -LiteralPath $rootExe -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $root 'BZ_MAP_MAG.pck') -PathType Leaf)) {
                $validator = $rootExe
            } else {
                $validator = (Get-Command godot.exe -ErrorAction SilentlyContinue).Source
            }
        }
        if (-not $validator) { throw 'Pass -Godot with the Godot executable used by this checkout.' }
        if ((Split-Path -Leaf $validator) -ine 'BZ_MAP_MAG.exe') {
            $project = "--path `"$app`""
        } else {
            $valDir = Split-Path -Parent (Resolve-Path -LiteralPath $validator).Path
            $pckFile = Join-Path $valDir 'BZ_MAP_MAG.pck'
            $manifestFile = Join-Path $valDir 'BZ_MAP_MAG.manifest.json'
            if (-not (Test-Path -LiteralPath $pckFile -PathType Leaf) -or -not (Test-Path -LiteralPath $manifestFile -PathType Leaf)) {
                throw 'Stale or unverified packaged validator: BZ_MAP_MAG.manifest.json is missing. Rebuild with tools/Build-Desktop.ps1 -ToRoot or pass -Godot.'
            }
            $manifest = Get-Content -LiteralPath $manifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
            $liveDigest = Get-BzmagAppSourceDigest $app
            $livePckHash = (Get-FileHash -LiteralPath $pckFile -Algorithm SHA256).Hash.ToLowerInvariant()
            $liveExeHash = (Get-FileHash -LiteralPath $validator -Algorithm SHA256).Hash.ToLowerInvariant()
            $liveHelperProv = Get-BzmagHelperProvenance $root
            $exeMismatch = ($manifest.PSObject.Properties.Name -contains 'exeSha256') -and $manifest.exeSha256 -and ($manifest.exeSha256 -ne $liveExeHash)
            $helperMismatch = ($manifest.PSObject.Properties.Name -contains 'helpersDigest') -and $manifest.helpersDigest -and ($manifest.helpersDigest -ne $liveHelperProv.Digest)
            if ($manifest.sourceDigest -ne $liveDigest -or $manifest.pckSha256 -ne $livePckHash -or $exeMismatch -or $helperMismatch) {
                throw 'Stale or unverified packaged validator: BZ_MAP_MAG.pck, BZ_MAP_MAG.exe or runtime helpers do not match live workspace sources. Rebuild with tools/Build-Desktop.ps1 -ToRoot or pass -Godot.'
            }
        }
    } elseif (-not $validator) {
        $validator = Join-Path $root 'BZ_MAP_MAG.exe'
    }
    $validator = (Resolve-Path -LiteralPath $validator).Path
    $response = [IO.Path]::GetTempFileName()
    $log = "$response.log"
    try {
        $extraValArgs = @()
        if ($Game) { $extraValArgs += "--game `"$Game`"" }
        $convVal = if ($Converter) { $Converter } else { $VrvSource }
        if ($convVal) { $extraValArgs += "--vrv `"$convVal`"" }
        if ($ModProfile) { $extraValArgs += "--mod `"$ModProfile`"" }
        if ($MissionProfile) { $extraValArgs += "--mission `"$MissionProfile`"" }
        if ($AssetProfile) { $extraValArgs += "--asset-profile `"$AssetProfile`"" }
        if ($AssetRoots -and $AssetRoots.Count -gt 0) { $extraValArgs += "--asset-roots `"$($AssetRoots -join ';')`"" }
        if ($WithoutMissionScript) { $extraValArgs += '--noscript' }
        $extraJoined = if ($extraValArgs.Count -gt 0) { ' ' + ($extraValArgs -join ' ') } else { '' }
        $argsLine = "--headless $project --log-file `"$log`" -- --validate-playtest `"$MissionPath`" `"$response`"$extraJoined"
        $process = Start-Process -FilePath $validator -ArgumentList $argsLine -WorkingDirectory $root -WindowStyle Hidden -PassThru
        if (-not $process.WaitForExit(30000)) {
            $process.Kill()
            $process.WaitForExit()
            throw 'Playtest package validation timed out.'
        }
        if ($process.ExitCode -ne 0 -or (Get-Item -LiteralPath $response).Length -eq 0) {
            $detail = if (Test-Path -LiteralPath $log) { (Get-Content -LiteralPath $log -Tail 6) -join ' ' }
            throw "Playtest package validator failed. $detail"
        }
        return Get-Content -LiteralPath $response -Raw -Encoding UTF8 | ConvertFrom-Json
    } finally {
        Remove-Item -LiteralPath $response,$log -Force -ErrorAction SilentlyContinue
    }
}

trap {
    $failure = $_
    if ($ResultFile) {
        try { Write-BzmagJsonFile $ResultFile @{ error = $failure.Exception.Message } }
        catch { Write-Warning "Could not write Playtest failure status. $($_.Exception.Message)" }
    }
    if (-not $gameProcess -or $gameProcess.HasExited) {
        Release-BzmagPlaytestProfileLock $true
        Exit-BzmagGameSlot $script:GameSlotHandle
        if ($script:OwnedRunRecord) {
            try { Complete-BzmagRunRecord $script:OwnedRunRecord '' $false } catch {}
        }
        Clear-PreparedRuntime
        Clear-OwnedRunIfComplete
    } else {
        Release-BzmagPlaytestProfileLock $false
        Exit-BzmagGameSlot $script:GameSlotHandle -KeepGameRecord
    }
    throw $failure
}
$Game = (Resolve-Path -LiteralPath $Game).Path
$Mission = (Resolve-Path -LiteralPath $Mission).Path
$exe = Join-Path $Game 'battlezone2.exe'
if ((Get-Item -LiteralPath $exe).VersionInfo.FileVersion -ne '2.0.185') {
    throw 'This launcher is verified only for the 2.0.185 executable.'
}
if ((Split-Path -Leaf $Mission) -notmatch '^[A-Za-z0-9_][A-Za-z0-9_. -]*\.bzn$') {
    throw 'Unsupported mission filename.'
}
$missionName = Split-Path -Leaf $Mission
$stem = [IO.Path]::GetFileNameWithoutExtension($missionName)
$sourceFolder = Split-Path -Parent $Mission
if ($PreparedRun -and -not $ValidateOnly) {
    $run = (Resolve-Path -LiteralPath $PreparedRun).Path
    $session = Split-Path -Leaf $run
    $clone = Join-Path $run 'game'
    $pack = Join-Path $clone 'snapshot'
    if ($session -notmatch '^BZMAG-[a-f0-9]{32}$' -or $sourceFolder -ne $pack -or -not $WaitForGame) {
        throw 'Invalid prepared Playtest session.'
    }
    foreach ($directory in $run,$clone,$pack) {
        if ((Get-Item -LiteralPath $directory -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Prepared Playtest paths must be private local directories.'
        }
    }
    if (@(Get-ChildItem -LiteralPath $clone -Force).Count -ne 1) { throw 'Prepared Playtest session is already in use.' }
    $preparedRuntime = $clone
}
$package = Get-ValidatedPackage $Mission
if ($package.error) { throw $package.error }
$launchRoute = $package.route
$bznVersion = $package.version
if ($launchRoute -notin 'native','convert' -or -not $package.files) { throw 'Invalid Playtest validation result.' }
if ($launchRoute -eq 'convert' -and $KeepBznLayout) {
    throw '-KeepBznLayout requires a confirmed native 2.0.185 layout (version 1192). This map is version 1196 and needs the verified conversion.'
}
if ($launchRoute -eq 'convert') {
    $converterArg = if ($Converter) { $Converter } else { $VrvSource }
    if (-not $converterArg) {
        throw 'This 1196 map needs the verified VRV conversion adapter. Pass -Converter (or legacy -VrvSource) pointing at the converter checkout with tools/bzn_compat.py.'
    }
    $resolvedConv = (Resolve-Path -LiteralPath $converterArg).Path
    $converter = if ((Test-Path -LiteralPath $resolvedConv -PathType Leaf) -and $resolvedConv.EndsWith('.py', [StringComparison]::OrdinalIgnoreCase)) {
        $resolvedConv
    } else {
        Join-Path $resolvedConv 'tools/bzn_compat.py'
    }
    if (-not (Test-Path -LiteralPath $converter -PathType Leaf)) {
        throw "The VRV layout converter is missing at $converter."
    }
    $probe = Invoke-BzmagPython @($converter, 'inspect', $Mission)
    if ($LASTEXITCODE) { throw 'VRV could not identify this BZN layout.' }
    $layout = $probe | ConvertFrom-Json
}

$odfs = if ($package.PSObject.Properties.Name -contains 'odfs') { @($package.odfs) } else { @() }
$compatResult = if ($package.PSObject.Properties.Name -contains 'compatibility') { $package.compatibility } else { $null }
$assetPlan = Get-PlaytestAssetPlan $Game $Mission $AssetProfile $VrvSource ([bool]$WithoutMissionScript) $AssetRoots $odfs '' $ModProfile $Converter $MissionProfile
if ($ValidateOnly) {
    return $assetPlan | Add-Member -Force -PassThru -NotePropertyMembers @{
        LaunchRoute = $launchRoute
        BznVersion = $bznVersion
        MissionProfile = $MissionProfile
        KeepRequested = [bool]$KeepBznLayout
        VrvConverterRequired = ($launchRoute -eq 'convert')
        Compatibility = $compatResult
    }
}
if ($null -ne $compatResult) {
    $compatStatus = if ($compatResult.PSObject.Properties.Name -contains 'validationStatus') { [string]$compatResult.validationStatus } else { '' }
    # Trust the contract's terminal refusal states. MISSING_ASSETS/UNKNOWN are
    # intentionally not gated here: the PowerShell asset plan resolves those
    # from the live install (a prepared run may legitimately supply them).
    if ($compatStatus -in 'MISSION_UNVERIFIED','MISSING_DLL','FORMAT_UNSUPPORTED','ENGINE_UNVERIFIED') {
        $reasons = if ($compatResult.PSObject.Properties.Name -contains 'refusalReasons') { (@($compatResult.refusalReasons) -join '; ') } else { '' }
        throw "Refusing Playtest due to compatibility validation [$compatStatus]: $reasons"
    }
}
if (-not $WithoutMissionScript) {
    if ($null -ne $assetPlan.DllIdentity) {
        $dllStatus = $assetPlan.DllIdentity.Status
        if ($dllStatus -in 'DLL_NAME_MISMATCH','MISSION_PROFILE_MISMATCH','HASH_MISMATCH','MISSING' -or
            ($dllStatus -eq 'HASH_UNVERIFIED' -and $ModProfile -in 'stock','vsr','vrv')) {
            throw "Refusing Playtest due to mission DLL identity failure [$dllStatus]: $($assetPlan.DllIdentity.Detail)"
        }
    }
    if ($null -ne $compatResult -and ($compatResult.PSObject.Properties.Name -contains 'dllIdentity') -and $null -ne $compatResult.dllIdentity) {
        $cDllStatus = $compatResult.dllIdentity.status
        if ($cDllStatus -in 'DLL_NAME_MISMATCH','MISSION_PROFILE_MISMATCH','HASH_MISMATCH','MISSING' -or
            ($cDllStatus -eq 'HASH_UNVERIFIED' -and $ModProfile -in 'stock','vsr','vrv')) {
            throw "Refusing Playtest due to compatibility DLL identity failure [$cDllStatus]: $($compatResult.dllIdentity.detail)"
        }
    }
}
if (Get-Process battlezone2 -ErrorAction SilentlyContinue) { throw 'Close your current Battlezone session before Playtest.' }
if (-not (Get-Process steam -ErrorAction SilentlyContinue)) { throw 'Start Steam before launching this installation.' }

# The slot is taken before this launcher mutates build/: a run folder that exists
# while no game has started yet is still live work, and a sibling cleanup command
# must be able to see an owner (T-88).
$repoRootPath = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
$script:GameSlotHandle = Enter-BzmagGameSlot $repoRootPath 'playtest'

if (-not $PreparedRun) {
    $repo = Split-Path -Parent $PSScriptRoot
    Clear-StaleBuildPlaytestRuns $repo
    $session = 'BZMAG-' + [guid]::NewGuid().ToString('N')
    $run = (New-Item -ItemType Directory -Path (Join-Path $repo ('build/' + $session)) -Force).FullName
    $script:OwnedRunRecord = New-BzmagRunRecord $repo $run $null
    $clone = (New-Item -ItemType Directory -Path (Join-Path $run 'game')).FullName
    $preparedRuntime = $clone
    $pack = (New-Item -ItemType Directory -Path (Join-Path $clone 'snapshot')).FullName
    Get-ChildItem -LiteralPath $sourceFolder -File | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $pack
    }
}
foreach ($file in $package.files.PSObject.Properties) {
    $staged = Join-Path $pack $file.Name
    if (-not (Test-Path -LiteralPath $staged -PathType Leaf) -or
        (Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash -ne $file.Value) {
        throw "Map snapshot changed after validation: $($file.Name)"
    }
}

# --- Conversion stage: materialize the verified 185 layout in the staged snapshot copy ---
$bznCopy = Join-Path $pack $missionName
if ($launchRoute -eq 'convert') {
    if ($layout.schema -ne '185') {
        $conversion = Join-Path $run 'migration'
        Invoke-BzmagPython @($converter, 'convert', $bznCopy, '--to', '185', '--output-dir', $conversion)
        if ($LASTEXITCODE) { throw 'BZN layout review or conversion failed.' }
        Copy-Item -LiteralPath (Join-Path $conversion $missionName) -Destination $bznCopy -Force
        $verify = Invoke-BzmagPython @($converter, 'inspect', $bznCopy)
        if ($LASTEXITCODE) { throw 'The converted BZN could not be re-inspected.' }
        $verified = $verify | ConvertFrom-Json
        if ($verified.schema -ne '185') {
            throw 'The conversion did not produce the verified 185 schema; the original BZN stays untouched.'
        }
    }
}

$extensions = @('.exe','.dll','.cfg','.ini','.fnt','.pak')
Get-ChildItem -LiteralPath $Game -File | Where-Object { $_.Extension -in $extensions } | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination $clone
}
foreach ($name in 'bz2r_res','bz2r_loc','Missions') {
    $resource = Join-Path $Game $name
    if (-not (Test-Path -LiteralPath $resource -PathType Container)) { throw "Game is missing $name" }
    $link = Join-Path $clone $name
    if ($name -eq 'Missions' -and $assetPlan.MissionDll -and (Split-Path -Parent $assetPlan.MissionDll) -ne $resource) {
        $null = [IO.Directory]::CreateDirectory($link)
        foreach ($native in [IO.Directory]::EnumerateFiles($resource)) {
            Copy-Item -LiteralPath $native -Destination $link
        }
        Copy-Item -LiteralPath $assetPlan.MissionDll -Destination $link -Force
        continue
    }
    New-Item -ItemType Junction -Path $link -Target $resource | Out-Null
    $junctions.Add($link)
}
$assetLines = ''
if ($assetPlan.LuaScript -and -not (Test-Path -LiteralPath (Join-Path $pack (Split-Path -Leaf $assetPlan.LuaScript)))) {
    Copy-Item -LiteralPath $assetPlan.LuaScript -Destination $pack
}
$folders = @($assetPlan.AssetRoots)
if ($folders.Count) {
    $localDeps = [IO.Directory]::CreateDirectory((Join-Path $clone 'linkedassets')).FullName
    for ($index = 0; $index -lt $folders.Count; $index++) {
        $folder = $folders[$index]
        $rootPrefix = $folder.TrimEnd('\') + '\'
        if (($run.TrimEnd('\') + '\').StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Asset folder contains the prepared Playtest session: $folder"
        }
        $name = "assets-$index"
        $link = Join-Path $localDeps $name
        New-Item -ItemType Junction -Path $link -Target $folder | Out-Null
        $junctions.Add($link)
        $assetLines += '        AddDirRecurse("@rootdir\linkedassets\' + $name + '");' + [Environment]::NewLine
    }
}
Set-Content -LiteralPath (Join-Path $clone 'steam_appid.txt') -Value '624970' -Encoding ASCII
@"
ConfigureFileSystem()
{
    AppendToMyDocs("$script:PlaytestProfileName");
    ConfigureStream("base")
    {
        AddDirRecurse("@rootdir\snapshot");
$assetLines
        AddDirRecurse("@rootdir\bz2r_res");
        AddLangDir("@rootdir\bz2r_loc");
        AddDir("@rootdir\bz2r_loc");
    }
    SetActiveStream("base");
    SetPilotsDirectory("@mydocsdir\pilots");
    SetSavesDirectory("@mydocsdir\saved");
    SetEditorDirectory("@mydocsdir\EditorSaves");
}
"@ | Set-Content -LiteralPath (Join-Path $clone 'bzmag.cfg') -Encoding ASCII
if ($StartInEditor) { $mode = '/startedit' } else { $mode = '' }
$scriptMode = if ($WithoutMissionScript) { '/noscript' } else { '' }
$arguments = "/win /nointro /binarymesh 0 /config bzmag.cfg /logconsole $mode $scriptMode `"$missionName`""
$profile = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games/Battlezone Combat Commander/$script:PlaytestProfileName"
Acquire-BzmagPlaytestProfileLock $profile $repoRootPath $run
# Exclusive launch window: two delegated siblings inheriting one slot cannot
# both create a game process. The gate is released when the PID is recorded.
$null = Enter-BzmagGameLaunchGate $script:GameSlotHandle
$gameProcess = Start-Process -FilePath (Join-Path $clone 'battlezone2.exe') -WorkingDirectory $clone -ArgumentList $arguments -WindowStyle Normal -PassThru
$gameStartUtc = ''
try { $gameStartUtc = $gameProcess.StartTime.ToFileTimeUtc().ToString() } catch {}
$gameStartIso = ''
try { $gameStartIso = $gameProcess.StartTime.ToUniversalTime().ToString('o') } catch {}
Update-BzmagPlaytestProfileLock $gameProcess.Id $gameStartUtc $repoRootPath $run
if (-not (Set-BzmagGameSlotGame $script:GameSlotHandle $gameProcess.Id $gameStartIso)) {
    throw "COULD_NOT_RECORD_GAME: Battlezone started (PID $($gameProcess.Id)) but the machine-wide slot record could not name it. Close that game before the next launch."
}
try {
    $script:OwnedRunRecord = New-BzmagRunRecord $repoRootPath $run $gameProcess
} catch {
    Write-Warning "Could not record Playtest process ownership for $session. $($_.Exception.Message)"
}
$result = [pscustomobject]@{ ProcessId = $gameProcess.Id; Run = $run; Profile = $profile; CommandLine = $arguments; AssetPlan = $assetPlan }
if ($ResultFile) {
    Write-BzmagJsonFile $ResultFile $result
}
$result
if ($WaitForGame) {
    $gameProcess.WaitForExit()
    $exitCode = $gameProcess.ExitCode
    if ($script:OwnedRunRecord) {
        try { Complete-BzmagRunRecord $script:OwnedRunRecord '' ($exitCode -eq 0) } catch {}
    }
    Clear-PreparedRuntime
    if ($ResultFile) {
        $result | Add-Member -NotePropertyName ExitCode -NotePropertyValue $exitCode
        Write-BzmagJsonFile $ResultFile $result
    }
    Release-BzmagPlaytestProfileLock $true
    Exit-BzmagGameSlot $script:GameSlotHandle
    Clear-OwnedRunIfComplete
} else {
    Release-BzmagPlaytestProfileLock $false
    $gameExited = $true
    try { $gameExited = [bool]$gameProcess.HasExited } catch { $gameExited = $true }
    if ($gameExited) {
        Exit-BzmagGameSlot $script:GameSlotHandle
    } else {
        Exit-BzmagGameSlot $script:GameSlotHandle -KeepGameRecord
    }
}
