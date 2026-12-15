[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')

function New-FixtureDirectory([string] $Path) {
    return [IO.Directory]::CreateDirectory($Path).FullName
}

function Assert-Hygiene([bool] $Condition, [string] $Message) {
    if (-not $Condition) { throw $Message }
}

# A just-started process is visible to CIM before its command line is populated.
# The ownership probe decides identity from that command line, so a fixture that
# asserts immediately after Start-Process races the operating system under load.
function Wait-ObservedCommandLine($Process, [int] $TimeoutMs = 15000) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.ElapsedMilliseconds -lt $TimeoutMs) {
        $live = Get-CimInstance Win32_Process -Filter "ProcessId = $($Process.Id)" -ErrorAction SilentlyContinue
        if ($live -and -not [string]::IsNullOrWhiteSpace([string]$live.CommandLine)) { return $true }
        Start-Sleep -Milliseconds 100
    }
    return $false
}

$fixture = New-FixtureDirectory (Join-Path $repo ('build/test-' + [guid]::NewGuid().ToString('N')))
$workspace = New-FixtureDirectory (Join-Path $fixture 'workspace')
$bin = New-FixtureDirectory (Join-Path $workspace 'tools')
$docs = New-FixtureDirectory (Join-Path $workspace 'docs')
$evidence = Join-Path $docs 'EVIDENCE.md'
foreach ($script in 'Clean-Build.ps1','Clean-TempEvidence.ps1','Clean-PlaytestProfiles.ps1','Stop-OwnedProcesses.ps1','Run-Ownership.ps1','Acceptance-Lock.ps1') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $script) -Destination $bin
}
$cleanBuild = Join-Path $bin 'Clean-Build.ps1'
$cleanTemp = Join-Path $bin 'Clean-TempEvidence.ps1'
$cleanProfiles = Join-Path $bin 'Clean-PlaytestProfiles.ps1'
$stop = Join-Path $bin 'Stop-OwnedProcesses.ps1'
$build = New-FixtureDirectory (Join-Path $workspace 'build')
$preview = New-FixtureDirectory (Join-Path $build 'object-preview')
$oracle = Join-Path $build 'terrain_oracle.exe'
[IO.File]::WriteAllText($oracle, 'protected')
foreach ($group in 'BZMAG','bzn-185','sdk','t71-focused') {
    for ($index = 0; $index -lt 3; $index++) {
        $path = New-FixtureDirectory (Join-Path $build ($group + '-' + [guid]::NewGuid().ToString('N')))
        [IO.Directory]::SetLastWriteTimeUtc($path, [DateTime]::UtcNow.AddHours(-$index))
    }
}
foreach ($keep in 0, 1, 2) {
    $expired = @(& $cleanBuild -Keep $keep)
    Assert-Hygiene ($expired.Count -eq 4 * (3 - $keep)) "Wrong build retention for Keep $keep."
    Assert-Hygiene (@($expired | Where-Object Present).Count -eq $expired.Count) 'Build dry-run deleted a fixture.'
}
$null = & $cleanBuild -Keep 1 -Apply
Assert-Hygiene (@(& $cleanBuild -Keep 0).Count -eq 4) 'Build Keep 1 did not protect one member per group.'
$null = & $cleanBuild -Keep 0 -Apply
Assert-Hygiene (@(& $cleanBuild).Count -eq 0) 'Build cleanup is not idempotent.'
Assert-Hygiene ((Test-Path -LiteralPath $preview) -and (Test-Path -LiteralPath $oracle)) 'Build cleanup touched protected tools.'

foreach ($keep in 0, 1, 2) {
    $temp = New-FixtureDirectory (Join-Path $fixture "temp-$keep")
    $foreign = New-FixtureDirectory (Join-Path $temp 'native-route-probe')
    $entries = for ($index = 0; $index -lt 7; $index++) {
        $path = New-FixtureDirectory (Join-Path $temp ('bzmag-terrain-' + [guid]::NewGuid().ToString('N')))
        $record = New-BzmagRunRecord $workspace $path $null
        $log = Join-Path $path 'godot.log'
        [IO.File]::WriteAllText($log, "evidence $index")
        Complete-BzmagRunRecord $record $log ($index -notin 1, 4)
        [IO.Directory]::SetLastWriteTimeUtc($path, [DateTime]::UtcNow.AddHours(-$index - 2))
        if ($index -lt 6) { "$($record.token) $($record.log_sha256)" | Add-Content -LiteralPath $evidence }
        [pscustomobject]@{ Path = $path; Token = $record.token; Hash = $record.log_sha256 }
    }
    $tempArg = if ($keep -eq 1) { $temp + '\' } else { $temp }
    $dry = @(& $cleanTemp -TempRoot $tempArg -Keep $keep 6>&1 | ForEach-Object ToString)
    Assert-Hygiene (@($dry -match '^REMOVE ').Count -eq (4 - $keep)) "Wrong temp retention for Keep $keep."
    Assert-Hygiene (@(Get-ChildItem -LiteralPath $temp -Directory).Count -eq 8) 'Temp dry-run deleted a fixture.'
    $null = & $cleanTemp -TempRoot $tempArg -Keep $keep -Apply 6>&1
    Assert-Hygiene (@(Get-ChildItem -LiteralPath $temp -Directory).Count -eq (4 + $keep)) "Wrong temp removal for Keep $keep."
    foreach ($path in $foreign,$entries[0].Path,$entries[1].Path,$entries[6].Path) {
        Assert-Hygiene (Test-Path -LiteralPath $path -PathType Container) 'Cleanup deleted a protected run.'
    }
    $repeat = @(& $cleanTemp -TempRoot $tempArg -Keep $keep 6>&1 | ForEach-Object ToString)
    Assert-Hygiene (@($repeat -match '^REMOVE ').Count -eq 0) 'Temp cleanup is not idempotent.'
}

$temp = New-FixtureDirectory (Join-Path $fixture 'process-runs')
$worker = Join-Path $workspace 'worker.ps1'
'param([string] $Run); Start-Sleep -Seconds 120' | Set-Content -LiteralPath $worker -Encoding UTF8
$runner = (Get-Command powershell.exe).Source
$owned = $untracked = $null
try {
    $path = New-FixtureDirectory (Join-Path $temp ('bzmag-terrain-' + [guid]::NewGuid().ToString('N')))
    $otherPath = New-FixtureDirectory (Join-Path $temp ('bzmag-terrain-' + [guid]::NewGuid().ToString('N')))
    $owned = Start-Process -FilePath $runner -ArgumentList ('-NoProfile -File "{0}" "{1}"' -f $worker, $path) -WindowStyle Hidden -PassThru
    $untracked = Start-Process -FilePath $runner -ArgumentList ('-NoProfile -File "{0}" "{1}"' -f $worker, $otherPath) -WindowStyle Hidden -PassThru
    $record = New-BzmagRunRecord $workspace $path $owned
    $liveLog = Join-Path $path 'godot.log'
    [IO.File]::WriteAllText($liveLog, 'recorded but still in use')
    Complete-BzmagRunRecord $record $liveLog $true
    "$($record.token) $($record.log_sha256)" | Add-Content -LiteralPath $evidence
    $newest = New-FixtureDirectory (Join-Path $temp ('bzmag-terrain-' + [guid]::NewGuid().ToString('N')))
    $newestRecord = New-BzmagRunRecord $workspace $newest $null
    Complete-BzmagRunRecord $newestRecord (Join-Path $newest 'godot.log') $true
    [IO.Directory]::SetLastWriteTimeUtc($path, [DateTime]::UtcNow.AddHours(-1))
    $retention = @(& $cleanTemp -TempRoot $temp -Keep 0 6>&1 | ForEach-Object ToString)
    Assert-Hygiene (@($retention -match "KEEP $($record.token) \(live reference\)").Count -eq 1) 'Cleanup missed a live reference.'
    Assert-Hygiene ((Wait-ObservedCommandLine $owned) -and (Wait-ObservedCommandLine $untracked)) 'Fixture children never exposed their command line to the ownership probe.'
    $shown = @(& $stop -TempRoot $temp 6>&1 | ForEach-Object ToString)
    Assert-Hygiene (@($shown -match "^Owned PID $($owned.Id) ").Count -eq 1 -and
        @($shown -match "^Owned PID $($untracked.Id) ").Count -eq 0) 'Dry run did not distinguish registered and untracked children.'
    Assert-Hygiene (-not $owned.HasExited -and -not $untracked.HasExited) 'The dry run stopped a child.'
    $started = $record.started
    $record.started = '1'
    Write-BzmagRunRecord $record
    $null = & $stop -TempRoot $temp -RunToken $record.token -Apply 6>&1
    Assert-Hygiene (-not $owned.HasExited) 'A stale PID record authorized a stop.'
    $record.started = $started
    Write-BzmagRunRecord $record
    $null = & $stop -TempRoot $temp -RunToken $record.token -Apply 6>&1
    Assert-Hygiene ($owned.WaitForExit(10000) -and -not $untracked.HasExited) 'Apply did not isolate the intended child.'
} finally {
    foreach ($child in $owned,$untracked) {
        if ($child -and -not $child.HasExited) {
            $child.Kill()
            [void]$child.WaitForExit(10000)
        }
    }
}

# Verify Clean-PlaytestProfiles.ps1: dry-run removes 0, -Apply removes ONLY safe
# config-only legacy BZMAG-<32hex> profile folders while preserving BZMAG_Playtest,
# user folders, AND any legacy folder containing saves or unexpected user files.
$fakeDocs = New-FixtureDirectory (Join-Path $fixture 'my-games-bzcc')
$keepReuse = New-FixtureDirectory (Join-Path $fakeDocs 'BZMAG_Playtest')
$keepVrv = New-FixtureDirectory (Join-Path $fakeDocs 'VRV')
$keepPilots = New-FixtureDirectory (Join-Path $fakeDocs 'pilots')
$legacyProfiles = for ($index = 0; $index -lt 3; $index++) {
    $lp = New-FixtureDirectory (Join-Path $fakeDocs ('BZMAG-' + [guid]::NewGuid().ToString('N')))
    [IO.File]::WriteAllText((Join-Path $lp 'render.cfg'), 'test')
    $lp
}
$legacyWithSave = New-FixtureDirectory (Join-Path $fakeDocs ('BZMAG-' + [guid]::NewGuid().ToString('N')))
$savedSub = New-FixtureDirectory (Join-Path $legacyWithSave 'saved')
[IO.File]::WriteAllText((Join-Path $savedSub 'campaign.sav'), 'user save data')
$legacyWithUnexpected = New-FixtureDirectory (Join-Path $fakeDocs ('BZMAG-' + [guid]::NewGuid().ToString('N')))
[IO.File]::WriteAllText((Join-Path $legacyWithUnexpected 'user_notes.txt'), 'do not delete')

$dryProf = @(& $cleanProfiles -DocumentsRoot $fakeDocs 3>$null)
Assert-Hygiene ($dryProf.Count -eq 5 -and (@($dryProf | Where-Object Present).Count -eq 5)) 'Profile cleanup dry-run did not report 5 intact legacy folders.'
Assert-Hygiene ((@($dryProf | Where-Object SafeToRemove).Count -eq 3) -and (@($dryProf | Where-Object { -not $_.SafeToRemove }).Count -eq 2)) 'Profile inventory did not distinguish safe config-only vs user-data legacy folders.'
$appliedProf = @(& $cleanProfiles -DocumentsRoot $fakeDocs -Apply 3>$null)
Assert-Hygiene ((@($appliedProf | Where-Object { -not $_.Present }).Count -eq 3) -and (@($appliedProf | Where-Object Present).Count -eq 2)) 'Profile cleanup -Apply did not remove exactly the 3 safe legacy folders.'
Assert-Hygiene ((Test-Path -LiteralPath (Join-Path $savedSub 'campaign.sav') -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $legacyWithUnexpected 'user_notes.txt') -PathType Leaf)) 'Profile cleanup deleted user save or unexpected file inside legacy folder.'
foreach ($kept in $keepReuse,$keepVrv,$keepPilots) {
    Assert-Hygiene (Test-Path -LiteralPath $kept -PathType Container) "Profile cleanup touched protected folder $kept."
}
Assert-Hygiene ((@(& $cleanProfiles -DocumentsRoot $fakeDocs -Apply 3>$null | Where-Object { -not $_.Present }).Count -eq 0)) 'Profile cleanup is not idempotent.'

# Verify Wave F Playtest ownership cleanup & BZMAG_Playtest concurrency lock (Run-Ownership.ps1).
$lockProfile = New-FixtureDirectory (Join-Path $fixture 'lock-profile')
$lockA = Acquire-BzmagPlaytestLock $lockProfile 'BZMAG_Playtest' $workspace (Join-Path $build 'BZMAG-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')
$lockRefused = $false
try {
    $null = Acquire-BzmagPlaytestLock $lockProfile 'BZMAG_Playtest' $workspace (Join-Path $build 'BZMAG-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb')
} catch {
    if ($_.Exception.Message -match 'already active') { $lockRefused = $true }
}
Assert-Hygiene $lockRefused 'Concurrent BZMAG_Playtest lock acquisition was not refused.'
# Non-blocking handoff: release file handle while recording a live child PID -> second caller MUST STILL refuse until child exits!
$lockChild = Start-Process -FilePath $runner -ArgumentList ('-NoProfile -File "{0}" "{1}"' -f $worker, $lockProfile) -WindowStyle Hidden -PassThru
try {
    $childStart = $lockChild.StartTime.ToFileTimeUtc().ToString()
    Update-BzmagPlaytestLock $lockA $lockChild.Id $childStart
    Release-BzmagPlaytestLock $lockA $false
    $liveRefused = $false
    try {
        $null = Acquire-BzmagPlaytestLock $lockProfile 'BZMAG_Playtest' $workspace (Join-Path $build 'BZMAG-cccccccccccccccccccccccccccccccc')
    } catch {
        if ($_.Exception.Message -match "game PID=$($lockChild.Id)") { $liveRefused = $true }
    }
    Assert-Hygiene $liveRefused 'BZMAG_Playtest lock did not refuse second launch while recorded game PID was alive.'
    $lockChild.Kill()
    [void]$lockChild.WaitForExit(10000)
    # After crash/exit of recorded PID, lock is cleanly reclaimed for repeated Playtest!
    $lockB = Acquire-BzmagPlaytestLock $lockProfile 'BZMAG_Playtest' $workspace (Join-Path $build 'BZMAG-dddddddddddddddddddddddddddddddd')
    Release-BzmagPlaytestLock $lockB $true
} finally {
    if ($lockChild -and -not $lockChild.HasExited) { $lockChild.Kill(); [void]$lockChild.WaitForExit(10000) }
}

# Ownership-safe Clear-BzmagStalePlaytestRuns / Remove-BzmagOwnedPlaytestRun:
$psCleanWs = New-FixtureDirectory (Join-Path $fixture 'ps-clean-ws')
$psCleanBuild = New-FixtureDirectory (Join-Path $psCleanWs 'build')
$extTarget = New-FixtureDirectory (Join-Path $fixture 'ext-junction-target')
[IO.File]::WriteAllText((Join-Path $extTarget 'precious.dat'), 'must survive')
$runOwnedClean = New-FixtureDirectory (Join-Path $psCleanBuild 'BZMAG-11111111111111111111111111111111')
$runOwnedGame = New-FixtureDirectory (Join-Path $runOwnedClean 'game')
New-Item -ItemType Junction -Path (Join-Path $runOwnedGame 'linked') -Target $extTarget | Out-Null
$recClean = New-BzmagRunRecord $psCleanWs $runOwnedClean $null
Complete-BzmagRunRecord $recClean '' $true
[IO.File]::WriteAllText((Join-Path $runOwnedClean 'playtest.json'), '{}')

$runOwnedUser = New-FixtureDirectory (Join-Path $psCleanBuild 'BZMAG-22222222222222222222222222222222')
$recUser = New-BzmagRunRecord $psCleanWs $runOwnedUser $null
Complete-BzmagRunRecord $recUser '' $true
[IO.File]::WriteAllText((Join-Path $runOwnedUser 'playtest.json'), '{}')
[IO.File]::WriteAllText((Join-Path $runOwnedUser 'unrelated.txt'), 'keep me')

$runNoMark = New-FixtureDirectory (Join-Path $psCleanBuild 'BZMAG-33333333333333333333333333333333')
[IO.File]::WriteAllText((Join-Path $runNoMark 'playtest.json'), '{}')
[IO.File]::WriteAllText((Join-Path $runNoMark 'mystery.bin'), 'unmarked')

$runLive = New-FixtureDirectory (Join-Path $psCleanBuild 'BZMAG-44444444444444444444444444444444')
$liveSelf = Get-Process -Id $PID
$null = New-BzmagRunRecord $psCleanWs $runLive $liveSelf
[IO.File]::WriteAllText((Join-Path $runLive 'playtest.json'), '{}')

Clear-BzmagStalePlaytestRuns $psCleanWs -IgnoreLiveGameCheck 3>$null
Assert-Hygiene (-not (Test-Path -LiteralPath $runOwnedClean)) 'Owned completed build run with junction was not cleanly removed.'
Assert-Hygiene (Test-Path -LiteralPath (Join-Path $extTarget 'precious.dat') -PathType Leaf) 'Junction unlink corrupted external junction target!'
Assert-Hygiene ((Test-Path -LiteralPath (Join-Path $runOwnedUser 'unrelated.txt') -PathType Leaf) -and -not (Test-Path -LiteralPath (Join-Path $runOwnedUser 'playtest.json'))) 'Owned run with unknown file did not preserve unrelated.txt while cleaning playtest.json.'
Assert-Hygiene ((Test-Path -LiteralPath (Join-Path $runNoMark 'playtest.json') -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $runNoMark 'mystery.bin') -PathType Leaf)) 'Unmarked GUID folder was mutated!'
Assert-Hygiene (Test-Path -LiteralPath (Join-Path $runLive 'playtest.json') -PathType Leaf) 'Active owned PID run was deleted!'

# T-113: a preserved handoff is byte-bound evidence. Every source markdown in
# docs/handoffs must have a sidecar whose first token is its exact SHA-256; a
# missing sidecar or a drifted byte fails hygiene instead of silently shrinking
# the operator contract to a summary.
$handoffDir = Join-Path $repo 'docs/handoffs'
$handoffCount = 0
if (Test-Path -LiteralPath $handoffDir -PathType Container) {
    foreach ($handoff in Get-ChildItem -LiteralPath $handoffDir -Filter 'SAIHANDOFF-*.md' -File) {
        $sidecar = $handoff.FullName + '.sha256'
        Assert-Hygiene (Test-Path -LiteralPath $sidecar -PathType Leaf) ("Handoff source has no recorded SHA-256 sidecar: " + $handoff.Name)
        $recorded = (Get-Content -LiteralPath $sidecar -Raw).Trim().Split(' ')[0].ToLowerInvariant()
        $actual = (Get-FileHash -LiteralPath $handoff.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        Assert-Hygiene ($recorded -eq $actual) ("Handoff source drifted from its recorded SHA-256: " + $handoff.Name)
        $handoffCount += 1
    }
}

# T-144: an unguarded diagnostic redirect can create a reserved Windows device
# name in the repository root. Enumerating names is safe; the guard never opens
# such an entry and fails hygiene before it can reach an archive or release.
$reservedStems = @('CON', 'PRN', 'AUX', 'NUL')
for ($index = 1; $index -le 9; $index++) {
    $reservedStems += ('COM' + $index)
    $reservedStems += ('LPT' + $index)
}
foreach ($rootPath in [IO.Directory]::GetFileSystemEntries($repo)) {
    $rootName = [IO.Path]::GetFileName($rootPath)
    $rootStem = $rootName.Split('.')[0].ToUpperInvariant()
    Assert-Hygiene ($reservedStems -notcontains $rootStem) ("Repository root contains a reserved Windows device name: " + $rootName)
}

# NS21 Wave H (F86-07): the current-wave requirement derives from one
# maintained registry. Exactly one wave is current, its ledger exists, and the
# audapack execution-ledgers contract carries both the registry and that ledger
# -- a hardcoded wave name in the contract would go stale again.
$registryPath = Join-Path $repo 'docs/WAVE_REGISTRY.json'
Assert-Hygiene (Test-Path -LiteralPath $registryPath -PathType Leaf) 'Wave registry is missing: docs/WAVE_REGISTRY.json'
$registry = [IO.File]::ReadAllText($registryPath, (New-Object Text.UTF8Encoding($false))) | ConvertFrom-Json
$currentWaves = @($registry.waves | Where-Object { $_.current })
Assert-Hygiene ($currentWaves.Count -eq 1) ("Wave registry must name exactly one current wave (found " + $currentWaves.Count + ")")
$currentLedger = [string]$currentWaves[0].ledger
Assert-Hygiene ($currentLedger -ne '') 'Current wave has no ledger path.'
Assert-Hygiene (Test-Path -LiteralPath (Join-Path $repo $currentLedger) -PathType Leaf) ("Current wave ledger is missing: " + $currentLedger)
$auditPath = Join-Path $repo '.audapack/audit.json'
Assert-Hygiene (Test-Path -LiteralPath $auditPath -PathType Leaf) 'Project audit contract is missing.'
$audit = [IO.File]::ReadAllText($auditPath, (New-Object Text.UTF8Encoding($false))) | ConvertFrom-Json
$ledgerContracts = @($audit.evidence_contracts | Where-Object { $_.name -eq 'execution-ledgers' })
Assert-Hygiene ($ledgerContracts.Count -eq 1) 'Audapack execution-ledgers contract is missing or duplicated.'
$ledgerPaths = @($ledgerContracts[0].paths)
Assert-Hygiene ($ledgerPaths -contains $currentLedger) ("Audapack does not list the current wave ledger from the registry: " + $currentLedger)
Assert-Hygiene ($ledgerPaths -contains 'docs/WAVE_REGISTRY.json') 'Audapack does not list docs/WAVE_REGISTRY.json.'

"PASS: build, profile, temp, concurrency lock, ownership-safe cleanup, $handoffCount byte-bound handoff source(s), and no reserved root names ($fixture)"
