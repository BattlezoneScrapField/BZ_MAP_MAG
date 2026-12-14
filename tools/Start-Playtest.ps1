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
    [switch] $ValidateOnly,
    [string] $ValidatorCache,
    [switch] $NoValidatorCache,
    # Test-harness only. A bounded Workshop observation (item stamps and
    # immediate INI hashes) is incomplete content identity, so it must never
    # acquire authoritative cache authority in production. An inherited
    # environment variable is not an authorization; only this explicit switch
    # turns the controlled-fixture route on.
    [switch] $AllowBoundedWorkshopForTest,
    # Test-harness only: reuse the install-wide dependency identity (game tree,
    # bounded Workshop stamps, converter tools) within one PowerShell process.
    # Mission files and cache decisions are never cached. Production does not
    # pass this switch and always enumerates the current install.
    [switch] $SharedDependencyIdentity,
    # Test-harness only. Allows the client to own subject-key construction,
    # coherence checking and cache publication while the isolated validator
    # service performs the validation. The service itself never reads or writes
    # the cache. Production never combines the service with cache authority.
    [switch] $ServiceCacheAuthority,
    # Test-harness only: a directory served by one headless validator process
    # (--validate-playtest-service). Each call writes one request and waits for
    # its own response. Production callers never pass this; the canonical
    # single-process route, -NoValidatorCache and the concurrency witnesses are
    # retained by the oracle that uses it.
    [string] $ValidatorService,
    # A cold headless validator start measures about 14 s on the reference host;
    # under concurrent Godot/Steam load the same start has exceeded the old 30 s
    # cap and turned a passing validation into a TIMEOUT. This bound tolerates
    # host variance while still refusing a hung validator: the validation result
    # is unchanged, and a non-zero exit or empty response still fails.
    [int] $ValidatorTimeoutMs = 90000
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

# The packaged Playtest validator is a full headless engine process (~12 s per
# launch). Repeated validation of the SAME subject with the SAME environment is
# pure waste, so a caller may opt in to a content-keyed result cache. The key
# covers everything the validator reads: the mission bytes, every sidecar in the
# mission folder, the validator identity, the app source and import digests, the
# asset profile, the asset roots, the game install's bounded discovery surface
# (Missions/mods/Workshop ini and DLL listings) and the converter checkout.
# Production callers pass nothing and always run a real process.
function Get-BzmagValidatorSubject([string] $MissionPath, [string] $ValidatorPath, [string] $ValidatorIdentity, [string] $AppDigest, [string] $ImportDigest, [string[]] $Arguments) {
    # One per-subject result: key, observed mandatory files, dependency
    # completeness, cache-authority eligibility and the specific restriction
    # reason. No script-global restriction state survives into another request.
    $parts = [System.Collections.Generic.List[string]]::new()
    $observed = @{}
    $reasons = [System.Collections.Generic.List[string]]::new()
    $parts.Add("mission=$MissionPath")
    try {
        $parts.Add("missionSha=$((Get-BzmagFileSha256 $MissionPath).ToLowerInvariant())")
    } catch {
        $reasons.Add("The mission file could not be hashed: $($_.Exception.Message)")
    }
    # check_sources() reads the sidecars the BZN references, all in this folder.
    $missionDir = Split-Path -Parent $MissionPath
    try {
        Add-BzmagShallowListing $parts $missionDir 'missionDir'
        foreach ($sidecar in @(Get-ChildItem -LiteralPath $missionDir -File -ErrorAction Stop | Sort-Object Name)) {
            # check_sources() hashes every package member up to MAX_MEMBER_BYTES;
            # a size cap here would let a large sidecar change under a reused key.
            $digest = (Get-BzmagFileSha256 $sidecar.FullName).ToLowerInvariant()
            $observed[$sidecar.Name] = $digest
            $parts.Add("sidecar:$($sidecar.Name)=$digest")
        }
    } catch {
        $parts.Add("missionDir|enumeration-failed")
        $reasons.Add("Mission sidecar enumeration failed: $($_.Exception.Message)")
    }
    $parts.Add("validator=$ValidatorPath")
    $parts.Add("validatorIdentity=$ValidatorIdentity")
    $parts.Add("appDigest=$AppDigest")
    $parts.Add("importDigest=$ImportDigest")
    foreach ($argument in $Arguments) { $parts.Add("arg=$argument") }
    $budget = 268435456L
    $budgetText = [Environment]::GetEnvironmentVariable('BZMAG_VALIDATOR_DEPENDENCY_BUDGET_BYTES')
    if ($budgetText -and $budgetText -match '^[0-9]+$' -and [int64]$budgetText -gt 0) {
        $budget = [int64]$budgetText
    }
    $converterRoot = if ($Converter) { $Converter } elseif ($VrvSource) { $VrvSource } else { '' }
    # Test-harness only: the install-wide dependency identity (game tree,
    # bounded Workshop stamps, converter tools) is immutable for the duration
    # of one oracle process, but a cache-adversarial oracle validates the same
    # install many times. Reuse that slice within this process; mission-specific
    # files and every cache decision are never cached. Production passes no
    # switch and always enumerates fresh.
    $installKey = ''
    $cachedInstall = $null
    if ($SharedDependencyIdentity) {
        $installKey = "game=$Game|converter=$converterRoot|budget=$budget|bounded=$([bool]$AllowBoundedWorkshopForTest)"
        if ($null -eq $global:BzmagSharedDependencyCache) { $global:BzmagSharedDependencyCache = @{} }
        if ($global:BzmagSharedDependencyCache.ContainsKey($installKey)) {
            $cachedInstall = $global:BzmagSharedDependencyCache[$installKey]
        }
    }
    if ($null -ne $cachedInstall) {
        foreach ($part in @($cachedInstall.parts)) { $parts.Add([string]$part) }
        foreach ($reason in @($cachedInstall.reasons)) { $reasons.Add([string]$reason) }
    } else {
        $installPartStart = $parts.Count
        $installReasonStart = $reasons.Count
        if ($Game) {
            try {
                Add-BzmagShallowListing $parts $Game 'game'
                Add-BzmagShallowListing $parts (Join-Path $Game 'Missions') 'gameMissions'
                Add-BzmagShallowListing $parts (Join-Path $Game 'mods') 'gameMods'
                Add-BzmagShallowListing $parts (Join-Path $Game 'VRV') 'gameVrv'
            } catch {
                $parts.Add("game|enumeration-failed")
                $reasons.Add("Game dependency enumeration failed: $($_.Exception.Message)")
            }
            # Nested mod/Mission/VRV dependencies: ODF/PAK/INI/CFG/AIP content across
            # the whole install, not only the immediate child listing.
            $gameDeps = Add-BzmagDependencyTree $parts $Game 'gameDeps' $budget
            if (-not $gameDeps.complete) { $reasons.Add($gameDeps.reason) }
            $ws = [IO.Path]::GetFullPath((Join-Path $Game '../../workshop/content/624970'))
            if (Test-Path -LiteralPath $ws -PathType Container) {
                if ($AllowBoundedWorkshopForTest) {
                    foreach ($item in @(Get-ChildItem -LiteralPath $ws -Directory | Sort-Object Name)) {
                        $parts.Add("wsItem:$($item.Name):$($item.LastWriteTimeUtc.Ticks)")
                        foreach ($ini in @(Get-ChildItem -LiteralPath $item.FullName -File -Filter '*.ini' -ErrorAction SilentlyContinue)) {
                            $parts.Add("wsIni:$($item.Name)/$($ini.Name)=$((Get-BzmagFileSha256 $ini.FullName).ToLowerInvariant())")
                        }
                        # The Steam workshop on this host is ~45 GB and ~100k dependency
                        # files. Full content hashing per validation is not economical;
                        # the item stamp, directory name and INI hashes remain the
                        # bounded identity. This opt-in is for a controlled fixture.
                    }
                } else {
                    # Item directory timestamps are not complete content identity for a
                    # relevant nested ODF/PAK. Without a resolved dependency closure,
                    # the subject cannot acquire authoritative cache authority.
                    $parts.Add("ws|bounded-untrusted")
                    $reasons.Add("Workshop dependency completeness is bounded by item names, directory timestamps and INI hashes; authoritative cache is restricted.")
                }
            }
        }
        if ($converterRoot -and (Test-Path -LiteralPath $converterRoot -PathType Container)) {
            $toolsDir = Join-Path $converterRoot 'tools'
            $converterDeps = Add-BzmagDependencyTree $parts $toolsDir 'converterTools' $budget
            if (-not $converterDeps.complete) { $reasons.Add($converterDeps.reason) }
        }
        if ($SharedDependencyIdentity) {
            $global:BzmagSharedDependencyCache[$installKey] = @{
                parts = $parts.GetRange($installPartStart, $parts.Count - $installPartStart).ToArray()
                reasons = $reasons.GetRange($installReasonStart, $reasons.Count - $installReasonStart).ToArray()
            }
        }
    }
    if ($AssetProfile) {
        $profilePath = if (Test-Path -LiteralPath $AssetProfile -PathType Leaf) { $AssetProfile } else { '' }
        $parts.Add("assetProfile=$profilePath")
        if ($profilePath) {
            try {
                $parts.Add("assetProfileSha=$((Get-BzmagFileSha256 $profilePath).ToLowerInvariant())")
                $profileData = Get-Content -LiteralPath $profilePath -Raw -Encoding UTF8 | ConvertFrom-Json
                foreach ($folderValue in @($profileData.folders)) {
                    if (-not $folderValue) { continue }
                    $folderPath = [string]$folderValue
                    if (-not [IO.Path]::IsPathRooted($folderPath)) {
                        $folderPath = Join-Path (Split-Path -Parent $profilePath) $folderPath
                    }
                    $profileDeps = Add-BzmagDependencyTree $parts $folderPath ('assetProfileDeps:' + $folderPath) $budget
                    if (-not $profileDeps.complete) { $reasons.Add($profileDeps.reason) }
                }
            } catch {
                $parts.Add("assetProfile|parse-failed")
                $reasons.Add("Asset profile parsing failed: $($_.Exception.Message)")
            }
        } else {
            $reasons.Add("Asset profile is missing: $AssetProfile")
        }
    }
    foreach ($rootValue in @($AssetRoots)) {
        if (-not $rootValue) { continue }
        $rootDeps = Add-BzmagDependencyTree $parts ([string]$rootValue) ('assetRootDeps:' + [string]$rootValue) $budget
        if (-not $rootDeps.complete) { $reasons.Add($rootDeps.reason) }
    }
    return [pscustomobject]@{
        key = (Get-StringSha256 ($parts -join "`n"))
        complete = ($reasons.Count -eq 0)
        reason = ($reasons -join '; ')
        observed = $observed
    }
}

# Opt-in stage profiling. Set BZMAG_VALIDATION_TIMING_LOG to a file path; each
# validation appends one TSV line (utc, mode, ms, mission leaf, detail). No
# behavior changes and production never sets it.
function Write-BzmagValidationTiming([string] $Mode, [string] $Mission, [long] $ElapsedMs, [string] $Detail = '') {
    $path = [Environment]::GetEnvironmentVariable('BZMAG_VALIDATION_TIMING_LOG')
    if (-not $path) { return }
    try {
        $leaf = if ($Mission) { Split-Path -Leaf $Mission } else { '' }
        [IO.File]::AppendAllText($path, ("{0}`t{1}`t{2}`t{3}`t{4}`n" -f [DateTime]::UtcNow.ToString('o'), $Mode, $ElapsedMs, $leaf, $Detail), [Text.Encoding]::UTF8)
    } catch {}
}

# Deterministic test hook; production never sets these variables. It suspends
# after validation and before the subject-coherence recheck so a witness can
# change a dependency in that exact window.
function Invoke-BzmagValidatorPublishBarrier() {
    $ready = [Environment]::GetEnvironmentVariable('BZMAG_VALIDATOR_TEST_BEFORE_PUBLISH_READY')
    if (-not $ready) { return }
    [IO.File]::WriteAllText($ready, 'READY', [Text.Encoding]::UTF8)
    $go = [Environment]::GetEnvironmentVariable('BZMAG_VALIDATOR_TEST_BEFORE_PUBLISH_GO')
    if (-not $go) { return }
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    while (-not (Test-Path -LiteralPath $go) -and [DateTime]::UtcNow -lt $deadline) {
        Start-Sleep -Milliseconds 25
    }
}

function Write-BzmagValidatorCacheEntry([string] $CacheFile, [string] $SubjectKey, [object] $Response) {
    if (-not $CacheFile) { return }
    try {
        $resultDigest = Get-BzmagValidatorCacheResultDigest $SubjectKey $Response
        if (-not $resultDigest) { return }
        $stage = "$CacheFile.$([guid]::NewGuid().ToString('N')).tmp"
        $payload = @{
            schema = 'bzmag.validator-result-cache/1'
            subjectKey = $SubjectKey
            response = $Response
            responseSha256 = $resultDigest
        } | ConvertTo-Json -Depth 8 -Compress
        [IO.File]::WriteAllText($stage, $payload, [Text.Encoding]::UTF8)
        # Replace a rejected entry so a corrupt response is repaired. A crash
        # between delete and rename leaves only a cache miss, never a false
        # PASS; any surviving old file stays untouched.
        if (Test-Path -LiteralPath $CacheFile -PathType Leaf) {
            [IO.File]::Delete($CacheFile)
        }
        [IO.File]::Move($stage, $CacheFile)
    } catch {
        # A cache write failure never changes the validated result.
    }
}

# NS16 B3 (T-222): bounded retry for genuinely transient sharing violations
# only (antivirus/indexer briefly holding a just-published JSON). A missing or
# malformed file never retries into a fabricated result: every attempt re-reads
# the exact path, and exhausting the budget throws with the path named.
function Read-BzmagJsonShared([string] $Path) {
    $lastError = $null
    for ($attempt = 1; $attempt -le 6; $attempt++) {
        try {
            return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
        } catch {
            $lastError = $_.Exception.Message
            if ($_.Exception -isnot [IO.IOException] -and $_.Exception -isnot [UnauthorizedAccessException]) { throw }
            Start-Sleep -Milliseconds (50 * $attempt)
        }
    }
    throw "Unreadable JSON after bounded retries: $Path ($lastError)"
}

function Get-ValidatedPackage([string] $MissionPath) {
    $validationWatch = [Diagnostics.Stopwatch]::StartNew()
    $root = Split-Path -Parent $PSScriptRoot
    $app = Join-Path $root 'app'
    $validator = $Godot
    $project = ''
    $validatorIdentity = ''
    $appDigestForCache = ''
    $importDigestForCache = ''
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
            # NS19 Review I: historical manifests verify under V1 only;
            # current manifests under V2. Accept the manifest's own
            # algorithm -- never force a V1 digest through V2 (or back).
            $liveDigestV1 = Get-BzmagAppSourceDigestV1 $app
            $liveDigestV2 = Get-BzmagAppSourceDigestV2 $app
            $liveDigest = $liveDigestV2
            $livePckHash = (Get-FileHash -LiteralPath $pckFile -Algorithm SHA256).Hash.ToLowerInvariant()
            $liveExeHash = (Get-FileHash -LiteralPath $validator -Algorithm SHA256).Hash.ToLowerInvariant()
            $liveHelperProv = Get-BzmagHelperProvenance $root
            $exeMismatch = ($manifest.PSObject.Properties.Name -contains 'exeSha256') -and $manifest.exeSha256 -and ($manifest.exeSha256 -ne $liveExeHash)
            $helperMismatch = ($manifest.PSObject.Properties.Name -contains 'helpersDigest') -and $manifest.helpersDigest -and ($manifest.helpersDigest -ne $liveHelperProv.Digest)
            $digestOk = ([string]$manifest.sourceDigest -eq $liveDigestV2) -or ([string]$manifest.sourceDigest -eq $liveDigestV1)
            if (-not $digestOk -or $manifest.pckSha256 -ne $livePckHash -or $exeMismatch -or $helperMismatch) {
                throw 'Stale or unverified packaged validator: BZ_MAP_MAG.pck, BZ_MAP_MAG.exe or runtime helpers do not match live workspace sources. Rebuild with tools/Build-Desktop.ps1 -ToRoot or pass -Godot.'
            }
            $validatorIdentity = "packaged|$liveExeHash|$livePckHash"
            $appDigestForCache = [string]$manifest.sourceDigest
        }
    } elseif (-not $validator) {
        $validator = Join-Path $root 'BZ_MAP_MAG.exe'
    }
    $validator = (Resolve-Path -LiteralPath $validator).Path
    if (-not $validatorIdentity) {
        $validatorIdentity = "engine|$((Get-BzmagFileSha256 $validator).ToLowerInvariant())"
        if (Test-Path -LiteralPath (Join-Path $app 'project.godot') -PathType Leaf) {
            $appDigestForCache = Get-BzmagAppSourceDigest $app
            $importDigestForCache = Get-BzmagImportDigest $app
        }
    }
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
        $subjectArgs = @(
            "game=$Game", "vrv=$(if ($Converter) { $Converter } else { $VrvSource })", "mod=$ModProfile",
            "missionProfile=$MissionProfile", "assetProfile=$AssetProfile", "assetRoots=$($AssetRoots -join ';')",
            "noscript=$([bool]$WithoutMissionScript)"
        )
        $cacheFile = ''
        $subjectKey = ''
        $cacheSubject = $null
        # The isolated service is a fixed-installation harness: its responses
        # never read or write the production validator cache, so a result made
        # under weaker freshness assumptions cannot acquire cache authority.
        if ($ValidatorCache -and -not $NoValidatorCache -and (-not $ValidatorService -or $ServiceCacheAuthority)) {
            $keyWatch = [Diagnostics.Stopwatch]::StartNew()
            # Completeness is established BEFORE any cache read or publication.
            # The subject result owns the restriction, so one request cannot leak
            # authority state into the next.
            $cacheSubject = Get-BzmagValidatorSubject $MissionPath $validator $validatorIdentity $appDigestForCache $importDigestForCache $subjectArgs
            $keyWatch.Stop()
            if (-not $cacheSubject.complete) {
                Write-BzmagValidationTiming 'cache-restricted' $MissionPath $keyWatch.ElapsedMilliseconds $cacheSubject.reason
            } else {
                $subjectKey = $cacheSubject.key
                Write-BzmagValidationTiming 'key' $MissionPath $keyWatch.ElapsedMilliseconds $subjectKey.Substring(0, 8)
                $null = [IO.Directory]::CreateDirectory($ValidatorCache)
            # A crash between staged write and rename leaves a temp file. Reap
            # only old orphans so a concurrent writer's live stage is untouched.
            $orphanCutoff = [DateTime]::UtcNow.AddMinutes(-10)
            foreach ($stale in @(Get-ChildItem -LiteralPath $ValidatorCache -File -Filter "$subjectKey.*.tmp" -ErrorAction SilentlyContinue)) {
                if ($stale.LastWriteTimeUtc -lt $orphanCutoff) {
                    Remove-Item -LiteralPath $stale.FullName -Force -ErrorAction SilentlyContinue
                }
            }
            $cacheFile = Join-Path $ValidatorCache ($subjectKey + '.json')
            if (Test-Path -LiteralPath $cacheFile -PathType Leaf) {
                try {
                    $cached = Get-Content -LiteralPath $cacheFile -Raw -Encoding UTF8 | ConvertFrom-Json
                    $responseValue = $cached.response
                    $routeValue = if ($null -ne $responseValue -and $responseValue.PSObject.Properties.Name -contains 'route') { [string]$responseValue.route } else { '' }
                    $filesValue = if ($null -ne $responseValue -and $responseValue.PSObject.Properties.Name -contains 'files') { $responseValue.files } else { $null }
                    $filesValid = $null -ne $filesValue -and $filesValue -is [System.Management.Automation.PSCustomObject] -and @($filesValue.PSObject.Properties).Count -gt 0
                    $missionLeaf = Split-Path -Leaf $MissionPath
                    $missionIdentity = ''
                    if ($filesValid -and @($filesValue.PSObject.Properties.Name) -contains $missionLeaf) {
                        $missionIdentity = [string]$filesValue.PSObject.Properties[$missionLeaf].Value
                    }
                    $filesValid = $filesValid -and $missionIdentity -match '^[0-9a-fA-F]{64}$'
                    $compatValue = if ($null -ne $responseValue -and $responseValue.PSObject.Properties.Name -contains 'compatibility') { $responseValue.compatibility } else { $null }
                    $statusValue = if ($null -ne $compatValue -and $compatValue.PSObject.Properties.Name -contains 'validationStatus') { [string]$compatValue.validationStatus } else { '' }
                    $compatOk = if ($null -ne $compatValue -and $compatValue.PSObject.Properties.Name -contains 'ok') { [bool]$compatValue.ok } else { $null }
                    $compatError = if ($null -ne $compatValue -and $compatValue.PSObject.Properties.Name -contains 'error') { [string]$compatValue.error } else { '' }
                    $statusConsistent = ($statusValue -eq 'READY' -and $compatOk -eq $true -and $compatError -eq '') -or ($statusValue -ne 'READY' -and $compatOk -eq $false)
                    $validStatuses = 'READY','MISSING_ASSETS','MISSING_DLL','FORMAT_UNSUPPORTED','ENGINE_UNVERIFIED','MISSION_UNVERIFIED','UNKNOWN'
                    $compatSchemaValid = $null -ne $compatValue -and $compatValue.PSObject.Properties.Name -contains 'schema' `
                        -and [string]$compatValue.schema -eq 'bzmag.compatibility-result/1'
                    # The recorded response digest binds the exact verdict to the
                    # exact subject. A refusal mutated into a syntactically
                    # consistent READY no longer matches, so it is a miss and the
                    # subject is revalidated instead of trusted.
                    $recordedDigest = [string]$cached.responseSha256
                    $digestOk = $recordedDigest -and ($recordedDigest -eq (Get-BzmagValidatorCacheResultDigest $subjectKey $responseValue))
                    # The reported file digests must still describe this exact
                    # mission folder; a valid-looking object with stale or fake
                    # hashes is not proof of a validated subject.
                    $filesMatch = $digestOk
                    if ($filesMatch -and $filesValid) {
                        $actualMissionDigest = [string]$cacheSubject.observed[$missionLeaf]
                        $filesMatch = $actualMissionDigest -and ($missionIdentity.ToLowerInvariant() -eq $actualMissionDigest.ToLowerInvariant())
                        # A nonempty files object is not a complete package identity.
                        # Every observed mandatory member must appear, and no
                        # unobserved member may be reported.
                        $observedLower = @{}
                        foreach ($name in @($cacheSubject.observed.Keys)) { $observedLower[([string]$name).ToLowerInvariant()] = $true }
                        $reportedLower = @{}
                        foreach ($name in @($filesValue.PSObject.Properties.Name)) { $reportedLower[([string]$name).ToLowerInvariant()] = $true }
                        $membershipMatch = ($observedLower.Count -eq $reportedLower.Count)
                        foreach ($name in $observedLower.Keys) {
                            if (-not $reportedLower.ContainsKey($name)) { $membershipMatch = $false; break }
                        }
                        $filesMatch = $filesMatch -and $membershipMatch
                        foreach ($name in @($cacheSubject.observed.Keys)) {
                            if (@($filesValue.PSObject.Properties.Name) -contains $name) {
                                $reported = [string]$filesValue.PSObject.Properties[$name].Value
                                if ($reported.ToLowerInvariant() -ne ([string]$cacheSubject.observed[$name]).ToLowerInvariant()) {
                                    $filesMatch = $false
                                    break
                                }
                            }
                        }
                    }
                    if ($cached.schema -eq 'bzmag.validator-result-cache/1' -and [string]$cached.subjectKey -eq $subjectKey `
                        -and $filesValid -and $filesMatch -and $routeValue -in 'native','convert' -and $compatSchemaValid -and $statusValue -in $validStatuses -and $statusConsistent) {
                        Write-BzmagValidationTiming 'cache-hit' $MissionPath $validationWatch.ElapsedMilliseconds $subjectKey.Substring(0, 8)
                        return $responseValue
                    }
                } catch {
                    # An unreadable cache entry is a miss, never a result.
                }
            }
            }
        }
        if ($ValidatorService) {
            $serviceDir = (Resolve-Path -LiteralPath $ValidatorService).Path
            $requestId = [guid]::NewGuid().ToString('N')
            $requestPath = Join-Path $serviceDir ('req-' + $requestId + '.json')
            $responsePath = Join-Path $serviceDir ('res-' + $requestId + '.json')
            $serviceOptions = [ordered]@{}
            if ($Game) { $serviceOptions['game'] = $Game }
            if ($convVal) { $serviceOptions['vrv'] = $convVal }
            if ($ModProfile) { $serviceOptions['mod'] = $ModProfile }
            if ($MissionProfile) { $serviceOptions['mission'] = $MissionProfile }
            if ($AssetProfile) { $serviceOptions['asset_profile'] = $AssetProfile }
            if ($AssetRoots -and $AssetRoots.Count -gt 0) { $serviceOptions['asset_roots'] = @($AssetRoots) }
            if ($WithoutMissionScript) { $serviceOptions['noscript'] = $true }
            $requestPayload = @{ mission = $MissionPath; options = $serviceOptions } | ConvertTo-Json -Depth 8 -Compress
            $requestStage = $requestPath + '.tmp'
            [IO.File]::WriteAllText($requestStage, $requestPayload, [Text.Encoding]::UTF8)
            [IO.File]::Move($requestStage, $requestPath)
            $deadline = [DateTime]::UtcNow.AddMilliseconds([Math]::Max(1000, $ValidatorTimeoutMs))
            while (-not (Test-Path -LiteralPath $responsePath -PathType Leaf) -and [DateTime]::UtcNow -lt $deadline) {
                Start-Sleep -Milliseconds 25
            }
            if (-not (Test-Path -LiteralPath $responsePath -PathType Leaf)) {
                # Keep the request record: a restarted service can still answer it,
                # and the retained file is the explicit failure evidence. The next
                # call uses a fresh id, so a late response cannot be mistaken for it.
                throw "Playtest validator service timed out after $ValidatorTimeoutMs ms; request kept at $requestPath."
            }
            $parsed = Read-BzmagJsonShared $responsePath
            $serviceSchemaValid = $null -ne $parsed -and $parsed -is [System.Management.Automation.PSCustomObject] `
                -and ($parsed.PSObject.Properties.Name -contains 'route') `
                -and [string]$parsed.route -in 'native','convert' `
                -and ($parsed.PSObject.Properties.Name -contains 'files') `
                -and $parsed.files -is [System.Management.Automation.PSCustomObject] `
                -and @($parsed.files.PSObject.Properties).Count -gt 0 `
                -and ($parsed.PSObject.Properties.Name -contains 'compatibility') `
                -and $parsed.compatibility.PSObject.Properties.Name -contains 'schema' `
                -and [string]$parsed.compatibility.schema -eq 'bzmag.compatibility-result/1'
            if (-not $serviceSchemaValid) {
                $schemaKeys = if ($null -ne $parsed) { @($parsed.PSObject.Properties.Name) -join ',' } else { '<null>' }
                $schemaRoute = if ($null -ne $parsed) { [string]$parsed.route } else { '' }
                $schemaFiles = if ($null -ne $parsed -and $null -ne $parsed.files) { @($parsed.files.PSObject.Properties).Count } else { -1 }
                $schemaError = if ($null -ne $parsed -and ($parsed.PSObject.Properties.Name -contains 'error')) { [string]$parsed.error } else { '' }
                throw ("Unexpected validator service response schema; keys=[{0}] route=[{1}] files={2} error=[{3}] (request {4})." -f $schemaKeys, $schemaRoute, $schemaFiles, $schemaError, $requestPath)
            }
            if ($cacheFile) {
                Invoke-BzmagValidatorPublishBarrier
                # The service is read-only for the cache; the client publishes
                # only when the exact subject it keyed still matches now.
                $coherent = Get-BzmagValidatorSubject $MissionPath $validator $validatorIdentity $appDigestForCache $importDigestForCache $subjectArgs
                if (-not $coherent.complete -or [string]$coherent.key -ne $subjectKey) {
                    Write-BzmagValidationTiming 'cache-stale-subject' $MissionPath $validationWatch.ElapsedMilliseconds $subjectKey.Substring(0, 8)
                } else {
                    Write-BzmagValidatorCacheEntry $cacheFile $subjectKey $parsed
                }
            }
            Remove-Item -LiteralPath $requestPath,$responsePath -Force -ErrorAction SilentlyContinue
            Write-BzmagValidationTiming 'service' $MissionPath $validationWatch.ElapsedMilliseconds ('service ' + $responsePath)
            return $parsed
        }
        $argsLine = "--headless $project --log-file `"$log`" -- --validate-playtest `"$MissionPath`" `"$response`"$extraJoined"
        $process = Start-Process -FilePath $validator -ArgumentList $argsLine -WorkingDirectory $root -WindowStyle Hidden -PassThru
        if (-not $process.WaitForExit([Math]::Max(1000, $ValidatorTimeoutMs))) {
            $process.Kill()
            $process.WaitForExit()
            throw "Playtest package validation timed out after $ValidatorTimeoutMs ms."
        }
        # NS14 E3 false-green guard: a validator run that hit a SCRIPT ERROR
        # must fail closed even if it still wrote a response file and exited 0
        # (the T-193 shape). The response schema check below is not a substitute
        # for the canonical zero-script-error condition.
        $scriptErrors = if (Test-Path -LiteralPath $log) { @((Get-Content -LiteralPath $log) -match 'SCRIPT ERROR').Count } else { 1 }
        if ($process.ExitCode -ne 0 -or $scriptErrors -gt 0 -or (Get-Item -LiteralPath $response).Length -eq 0) {
            $detail = if (Test-Path -LiteralPath $log) { (Get-Content -LiteralPath $log -Tail 6) -join ' ' }
            throw "Playtest package validator failed (exit=$($process.ExitCode), scriptErrors=$scriptErrors). $detail"
        }
        $parsed = Read-BzmagJsonShared $response
        if ($cacheFile) {
            Invoke-BzmagValidatorPublishBarrier
            # Publish only when the exact subject that was validated still has
            # the same identity now. A dependency that changed after the key was
            # constructed or during validation makes this result uncached; the
            # caller keeps a real validation and no stale authoritative entry.
            # Start/end equality is the bounded contract: a transient change that
            # reverts before this recheck is not observable.
            $coherent = Get-BzmagValidatorSubject $MissionPath $validator $validatorIdentity $appDigestForCache $importDigestForCache $subjectArgs
            if (-not $coherent.complete -or [string]$coherent.key -ne $subjectKey) {
                Write-BzmagValidationTiming 'cache-stale-subject' $MissionPath $validationWatch.ElapsedMilliseconds $subjectKey.Substring(0, 8)
            } else {
                Write-BzmagValidatorCacheEntry $cacheFile $subjectKey $parsed
            }
        }
        Write-BzmagValidationTiming 'process' $MissionPath $validationWatch.ElapsedMilliseconds
        return $parsed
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
