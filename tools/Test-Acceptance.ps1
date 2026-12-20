[CmdletBinding()]
param(
    [string] $Godot = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe',
    [string] $Game = 'V:/__STORE_V/_SOFT/Steam/steamapps/common/BZ2R',
    [string] $VrvSource = 'V:/___VAC/__K/__CODE/_MISC/_BZDECOMP/vrv',
    [ValidateSet('FAST','INTEGRATION','GUI','PERFORMANCE','GAME','RELEASE')]
    [string] $Level = 'INTEGRATION',
    [switch] $WithGpu,
    [switch] $IncludeGame,
    [switch] $RequireGame,
    [string] $ReportPath,
    # Per-stage wall-clock cap. The FAST asset stage runs a headless Godot asset
    # scan whose duration follows disk temperature, so a slower host needs room
    # beyond the historical 240 s without weakening any check.
    [int] $StageTimeoutMs = 240000
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')
. (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')
. (Join-Path $PSScriptRoot 'Publication.ps1')
. (Join-Path $PSScriptRoot 'Acceptance-Verdict.ps1')
. (Join-Path $PSScriptRoot 'Acceptance-Graphics.ps1')

$repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
$app = Join-Path $repo 'app'

# Two agent sessions on one checkout used to run this suite at the same time, and
# the later one deleted the earlier one's staged scratch (Clean-Build -Keep 0) and
# fought over the single BZCC process slot, producing FAILs and BLOCKED GAME rows
# that were not product defects. One run owns the checkout at a time; a lock left
# by a dead or recycled process is reclaimed instead of wedging every later run.
$withGameSlot = ($Level -eq 'GAME') -or [bool]$IncludeGame -or [bool]$RequireGame
$locks = Enter-AcceptanceLocks $repo $withGameSlot
$runRoot = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('bzmag-accept-' + [guid]::NewGuid().ToString('N'))) -Force).FullName
$masterLog = Join-Path $runRoot 'godot.log'
$runRecord = New-BzmagRunRecord $repo $runRoot $null

function Get-OptionalFileSha256([string] $Path) {
    if ($Path -and (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    return ''
}

# Process-tree profiling (NS19 Wave C2, F84-05): cpuSec historically held
# the WRAPPER process only (for PowerShell stages, the runner shell --
# playtest-assets showed cpu 78.9 s vs wall 177.4 s because its Godot
# children were never counted). The tree sampler below accumulates
# wrapper+descendant CPU and the peak SIMULTANEOUS tree working set by
# polling the process table during the wait. cpuSec stays as the wrapper
# fact; treeCpuSec/peakTreeWorkingSetMB are the honest totals, and the
# taxonomy in docs/PERFORMANCE_METRICS.md forbids presenting one as the
# other. Enumeration is by parent-PID descent from the root process;
# processes the sampler cannot read are skipped, never fatal.
function Get-BzmagProcessTreeIds([int] $RootId) {
    $byParent = @{}
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
        $ppid = [int]$p.ParentProcessId
        if (-not $byParent.ContainsKey($ppid)) { $byParent[$ppid] = @() }
        $byParent[$ppid] += [int]$p.ProcessId
    }
    $ids = [System.Collections.Generic.List[int]]::new()
    $stack = [System.Collections.Generic.Stack[int]]::new()
    $stack.Push($RootId)
    $seen = @{}
    while ($stack.Count -gt 0) {
        $id = $stack.Pop()
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $ids.Add($id)
        if ($byParent.ContainsKey($id)) { foreach ($child in $byParent[$id]) { $stack.Push($child) } }
    }
    return [int[]] $ids.ToArray()
}
function Sample-BzmagProcessTree($RootProcess, $SeenCpu) {
    # $SeenCpu is a hashtable pid -> last cumulative TotalProcessorTime:
    # tree CPU ACCUMULATES each member's lifetime total once (Review II:
    # sequential children must sum, not max). A member that exits between
    # polls contributes its last sampled total via $SeenCpu retention.
    $result = [pscustomobject]@{ CpuSec = 0.0; WorkingSetBytes = 0L; Members = 0 }
    try {
        foreach ($id in @(Get-BzmagProcessTreeIds $RootProcess.Id)) {
            try {
                $p = Get-Process -Id $id -ErrorAction Stop
                try {
                    $SeenCpu[$id] = $p.TotalProcessorTime.TotalSeconds
                    $result.WorkingSetBytes += [long]$p.WorkingSet64
                    $result.Members++
                } finally { $p.Dispose() }
            } catch {}
        }
    } catch {}
    $sum = 0.0
    foreach ($v in $SeenCpu.Values) { $sum += [double]$v }
    $result.CpuSec = $sum
    return $result
}
# PeakWorkingSet64 is only readable while the process object is alive; after
# exit it is empty on this host. Poll while waiting so the reported peak is a
# measurement rather than a zero placeholder.
# Bounded output-drain wait (NS20 Wave D, F85-06): a descendant that
# inherits the wrapper's stdout/stderr pipe handles keeps ReadToEndAsync
# incomplete long after the wrapper exits; an unbounded GetResult() then
# outlives the stage timeout entirely. Waits at most $DrainMs.
function Wait-BzmagDrainTask($Task, [int] $DrainMs) {
    if ($null -eq $Task) { return [pscustomobject]@{ Completed = $true; Text = '' } }
    try {
        if ($Task.Wait($DrainMs)) {
            return [pscustomobject]@{ Completed = $true; Text = [string]$Task.GetAwaiter().GetResult() }
        }
    } catch {
        return [pscustomobject]@{ Completed = $true; Text = '' }
    }
    return [pscustomobject]@{ Completed = $false; Text = '' }
}

function Wait-BzmagStageExit($Process, [int] $TimeoutMs, [ref] $PeakBytes) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while (-not $Process.WaitForExit(250)) {
        try {
            $sample = [long]$Process.PeakWorkingSet64
            if ($sample -gt $PeakBytes.Value) { $PeakBytes.Value = $sample }
        } catch {}
        if ($clock.ElapsedMilliseconds -ge $TimeoutMs) { return $false }
    }
    try {
        $sample = [long]$Process.PeakWorkingSet64
        if ($sample -gt $PeakBytes.Value) { $PeakBytes.Value = $sample }
    } catch {}
    return $true
}
# Tree-aware wait: same timeout contract, plus peak simultaneous tree
# working set and the last sampled tree CPU. Used by both stage runners.
function Wait-BzmagStageExitTree($Process, [int] $TimeoutMs, [ref] $PeakBytes, [ref] $TreePeakBytes, [ref] $TreeCpuSec) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $seenCpu = @{}
    $pollsSinceSample = 0
    while (-not $Process.WaitForExit(100)) {
        if ($clock.ElapsedMilliseconds -ge $TimeoutMs) { return $false }
        # Sample the tree every ~1 s, not every 250 ms poll (Review II):
        # a full Win32_Process enumeration per poll costs hundreds of ms
        # and perturbs the stage being measured. The timeout check runs
        # BEFORE sampling so a slow query cannot overshoot the deadline.
        $pollsSinceSample++
        if ($pollsSinceSample -ge 10) {
            $pollsSinceSample = 0
            $tree = Sample-BzmagProcessTree $Process $seenCpu
            if ($tree.WorkingSetBytes -gt $TreePeakBytes.Value) { $TreePeakBytes.Value = $tree.WorkingSetBytes }
            if ($tree.CpuSec -gt $TreeCpuSec.Value) { $TreeCpuSec.Value = $tree.CpuSec }
        }
        try {
            $sample = [long]$Process.PeakWorkingSet64
            if ($sample -gt $PeakBytes.Value) { $PeakBytes.Value = $sample }
        } catch {}
        if ($clock.ElapsedMilliseconds -ge $TimeoutMs) { return $false }
    }
    $tree = Sample-BzmagProcessTree $Process $seenCpu
    if ($tree.WorkingSetBytes -gt $TreePeakBytes.Value) { $TreePeakBytes.Value = $tree.WorkingSetBytes }
    if ($tree.CpuSec -gt $TreeCpuSec.Value) { $TreeCpuSec.Value = $tree.CpuSec }
    try {
        $sample = [long]$Process.PeakWorkingSet64
        if ($sample -gt $PeakBytes.Value) { $PeakBytes.Value = $sample }
    } catch {}
    return $true
}

function Get-GitStateInfo([string] $RepoRoot) {
    $head = try { (& git -C $RepoRoot rev-parse HEAD 2>$null | Out-String).Trim() } catch { '' }
    $dirtyLines = try { @(& git -C $RepoRoot status --porcelain 2>$null | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) } catch { @() }
    $dirty = ($dirtyLines.Count -gt 0)
    $dirtyFp = ''
    if ($dirty) {
        $diffText = try { (& git -C $RepoRoot diff 2>$null | Out-String) } catch { '' }
        $blob = ($dirtyLines -join "`n") + "`n---DIFF---`n" + $diffText
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $dirtyFp = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($blob))).Replace('-', '').ToLowerInvariant() }
        finally { $sha.Dispose() }
    }
    return [ordered]@{
        head = $head
        dirty = $dirty
        dirtyCount = $dirtyLines.Count
        dirtyFingerprint = $dirtyFp
    }
}

$gitInfo = Get-GitStateInfo $repo
# NS19 Wave A3: the summary sourceDigest is the CURRENT (v2) algorithm.
# A historical manifest/pointer digest verifies under V1 only; binding it
# as the current digest would silently reinterpret it under v2 (never).
$srcDigest = Get-BzmagAppSourceDigestV2 $app
$srcDigestV1 = Get-BzmagAppSourceDigestV1 $app
$helperProv = Get-BzmagHelperProvenance $repo

# Artifact identity is a separate fact from source identity: Godot's import
# cache changes a few node_ids inside two exported scenes, so equal source does
# not imply equal PCK bytes. A RELEASE verdict binds the exact package whose
# pck/exe bytes match this manifest and whose source digest matches this tree.
$artifact = [ordered]@{
    present = $false
    schema = ''
    buildRevision = ''
    sourceRevision = ''
    sourceDigest = ''
    artifactDigest = ''
    pckSha256 = ''
    exeSha256 = ''
    helpersDigest = ''
    godotVersion = ''
    buildEnvironment = $null
    sourceDigestV1Match = $false
    verified = $false
}
$rootManifest = Join-Path $repo 'BZ_MAP_MAG.manifest.json'
if (Test-Path -LiteralPath $rootManifest -PathType Leaf) {
    try {
        $am = Get-Content -LiteralPath $rootManifest -Raw -Encoding UTF8 | ConvertFrom-Json
        $artifact.present = $true
        $artifact.schema = [string]$am.schema
        $artifact.buildRevision = [string]$am.buildRevision
        $artifact.sourceRevision = [string]$am.sourceRevision
        $artifact.sourceDigest = [string]$am.sourceDigest
        if ($am.PSObject.Properties.Name -contains 'artifactDigest') { $artifact.artifactDigest = [string]$am.artifactDigest }
        $artifact.pckSha256 = [string]$am.pckSha256
        $artifact.exeSha256 = [string]$am.exeSha256
        $artifact.helpersDigest = [string]$am.helpersDigest
        $artifact.godotVersion = [string]$am.godotVersion
        if ($am.PSObject.Properties.Name -contains 'buildEnvironment') { $artifact.buildEnvironment = $am.buildEnvironment }
        $rootPck = Join-Path $repo 'BZ_MAP_MAG.pck'
        $rootExe = Join-Path $repo 'BZ_MAP_MAG.exe'
        $livePck = if (Test-Path -LiteralPath $rootPck -PathType Leaf) { (Get-FileHash -LiteralPath $rootPck -Algorithm SHA256).Hash.ToLowerInvariant() } else { '' }
        $liveExe = if (Test-Path -LiteralPath $rootExe -PathType Leaf) { (Get-FileHash -LiteralPath $rootExe -Algorithm SHA256).Hash.ToLowerInvariant() } else { '' }
        $artifact.sourceDigestV1Match = $artifact.sourceDigest -and ($artifact.sourceDigest -eq $srcDigestV1)
        $artifact.verified = $artifact.sourceDigest -and ($artifact.sourceDigest -eq $srcDigest) -and
            $artifact.pckSha256 -and ($artifact.pckSha256 -eq $livePck) -and
            $artifact.exeSha256 -and ($artifact.exeSha256 -eq $liveExe) -and
            $artifact.helpersDigest -and ($artifact.helpersDigest -eq $helperProv.Digest)
        if ($artifact.artifactDigest) {
            $artifact.verified = $artifact.verified -and
                ([string]$artifact.artifactDigest -eq (Get-BzmagArtifactDigest $artifact.pckSha256 $artifact.exeSha256 $artifact.helpersDigest))
        }
    } catch {
        $artifact.verified = $false
    }
}
$godotVer = if (Test-Path -LiteralPath $Godot -PathType Leaf) {
    try { (& $Godot --version 2>$null | Out-String).Trim() } catch { '' }
} else { '' }
$bzccExe = if ($Game) { Join-Path $Game 'battlezone2.exe' } else { '' }
$bzccVer = if ($bzccExe -and (Test-Path -LiteralPath $bzccExe -PathType Leaf)) {
    (Get-Item -LiteralPath $bzccExe).VersionInfo.FileVersion
} else { '' }

$braveBzn = Join-Path $repo 'map_references/Brave Lil Toaster/braveliltoaster.bzn'
$blankBzn = Join-Path $repo 'map_references/blank_map1/duel_map_27_autosave_01.bzn'
$vsr1197Bzn = Join-Path $repo 'map_references/vsr_1197/vsrterrace2.bzn'
$bolt1200Bzn = Join-Path $repo 'map_references/stbolt_1200_text/STBolt.bzn'
$plgrBzn = if ($Game) { Join-Path $Game 'maps/Missions/Instant/PLGR/plgr.bzn' } else { '' }
$plgrSky = if ($Game) { Join-Path $Game 'maps/Missions/Instant/PLGR/plgr.SKY' } else { '' }

$fixtureHashes = [ordered]@{
    braveBzn = Get-OptionalFileSha256 $braveBzn
    blankBzn = Get-OptionalFileSha256 $blankBzn
    vsr1197Bzn = Get-OptionalFileSha256 $vsr1197Bzn
    bolt1200Bzn = Get-OptionalFileSha256 $bolt1200Bzn
    plgrBzn = Get-OptionalFileSha256 $plgrBzn
    plgrSky = Get-OptionalFileSha256 $plgrSky
}

$stages = [System.Collections.Generic.List[object]]::new()
$script:CurrentGraphicsMode = 'not-run'
$script:StageScreenshotsPerformed = 0
$script:StageScreenshotsSkipped = 0

function Add-StageResult(
    [string] $Name,
    [string] $StageLevel,
    [string] $Status,
    [int] $ExitCode,
    [string] $Command,
    [double] $DurationSec,
    [string] $LogPath,
    [string] $Reason = '',
    [double] $CpuSec = 0,
    [long] $PeakWorkingSetBytes = 0,
    [double] $TreeCpuSec = 0,
    [long] $PeakTreeWorkingSetBytes = 0
) {
    $sha = Get-OptionalFileSha256 $LogPath
    $entry = [ordered]@{
        graphicsMode = $script:CurrentGraphicsMode
        # NS17 Wave C fix: non-Godot stages (build-integrity, GAME skips)
        # inherit the previous stage's counters unless their runner reset
        # them; Add-StageResult consumes-on-read so counts can never leak
        # across stages (found by the first NS17 RELEASE: 19 PNGs recorded
        # on four stages). Skipped stages record 0 by status.
        screenshotsPerformed = $(if ($Status -eq 'SKIPPED_WITH_REASON') { 0 } else { $script:StageScreenshotsPerformed })
        screenshotsSkipped = $(if ($Status -eq 'SKIPPED_WITH_REASON') { 0 } else { $script:StageScreenshotsSkipped })
        name = $Name
        level = $StageLevel
        status = $Status
        exitCode = $ExitCode
        command = $Command
        durationSec = [Math]::Round($DurationSec, 2)
        cpuSec = [Math]::Round($CpuSec, 2)
        treeCpuSec = [Math]::Round($TreeCpuSec, 2)
        peakWorkingSetMB = [Math]::Round($PeakWorkingSetBytes / 1MB, 1)
        peakTreeWorkingSetMB = [Math]::Round($PeakTreeWorkingSetBytes / 1MB, 1)
        logPath = $LogPath
        logSha256 = $sha
        reason = $Reason
    }
    $stages.Add($entry)
    # Consume-on-read: a following stage that never resets its counters
    # (inline PS stages, reason-coded skips) must record 0, not inherit.
    $script:StageScreenshotsPerformed = 0
    $script:StageScreenshotsSkipped = 0
    $line = "[{0,-19}] {1,-24} ({2,-11}) exit={3} dur={4:N1}s{5}" -f $Status, $Name, $StageLevel, $ExitCode, $DurationSec, $(if ($Reason) { " — $Reason" } else { '' })
    Write-Output $line
}

function Invoke-GodotScriptStage(
    [string] $Name,
    [string] $StageLevel,
    [string] $ScriptRes,
    [string[]] $ScriptArgs,
    [bool] $UseGpu = $false,
    [int] $TimeoutMs = 300000,
    [bool] $AllowExpectedEngineError = $false
) {
    if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
        Add-StageResult $Name $StageLevel 'BLOCKED' -1 $ScriptRes 0 '' "Godot executable not found: $Godot"
        return
    }
    $stageDir = (New-Item -ItemType Directory -Path (Join-Path $runRoot $Name) -Force).FullName
    $logFile = Join-Path $stageDir 'godot.log'
    $script:CurrentGraphicsMode = if ($UseGpu) { 'gpu-backed' } else { 'headless-state-only' }
    $script:StageScreenshotsPerformed = 0
    $script:StageScreenshotsSkipped = 0
    $mode = if ($UseGpu) { '--resolution 1280x720' } else { '--headless' }
    $quotedArgs = ($ScriptArgs | ForEach-Object { '"{0}"' -f $_ }) -join ' '
    $argLine = "$mode --path `"$app`" --log-file `"$logFile`" --script $ScriptRes -- $quotedArgs"
    $cmdDisplay = "`"$Godot`" $argLine"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $peakBytes = 0L
    $treePeakBytes = 0L
    $treeCpuSec = 0.0
    $proc = Start-Process -FilePath $Godot -ArgumentList $argLine -WindowStyle Hidden -PassThru
    $timedOut = -not (Wait-BzmagStageExitTree $proc $TimeoutMs ([ref]$peakBytes) ([ref]$treePeakBytes) ([ref]$treeCpuSec))
    if ($timedOut) {
        $proc.Kill()
        $null = $proc.WaitForExit(10000)
    }
    $sw.Stop()
    $cpuSec = 0.0
    try { $cpuSec = $proc.TotalProcessorTime.TotalSeconds } catch {}
    $lines = if (Test-Path -LiteralPath $logFile -PathType Leaf) { @(Get-Content -LiteralPath $logFile) } else { @() }
    $hasScriptErr = (@($lines -match 'SCRIPT ERROR')).Count -gt 0
    $hasEngineErr = if ($AllowExpectedEngineError) { $false } else { (@($lines -match '^ERROR:')).Count -gt 0 }
    $hasZeroFail = ($lines -contains 'FAILURES: 0')
    $ok = (-not $timedOut) -and ($proc.ExitCode -eq 0) -and (-not $hasScriptErr) -and (-not $hasEngineErr) -and $hasZeroFail
    $reason = if ($timedOut) { "Timed out after $TimeoutMs ms" }
        elseif ($ok) { 'FAILURES: 0' }
        else {
            $failLines = @($lines | Where-Object { $_ -match '^FAIL:|SCRIPT ERROR|^ERROR:|FAILURES:' } | Select-Object -First 4) -join ' | '
            if ($failLines) { $failLines } else { "ExitCode=$($proc.ExitCode)" }
        }
    $script:StageScreenshotsPerformed = @(Get-ChildItem -LiteralPath $stageDir -Recurse -File -Filter '*.png' -ErrorAction SilentlyContinue).Count
    if ($script:CurrentGraphicsMode -eq 'headless-state-only') {
        $skippedMatch = [regex]::Matches(($lines -join "`n"), 'capturesSkipped=(\d+)')
        if ($skippedMatch.Count -gt 0) { $script:StageScreenshotsSkipped = [int]$skippedMatch[$skippedMatch.Count - 1].Groups[1].Value }
    }
    Add-StageResult $Name $StageLevel $(if ($ok) { 'PASS' } else { 'FAIL' }) $(if ($timedOut) { 124 } else { $proc.ExitCode }) $cmdDisplay $sw.Elapsed.TotalSeconds $logFile $reason $cpuSec $peakBytes $treeCpuSec $treePeakBytes
}

function Quote-PsNativeArgument([string] $Value) {
    if ($null -eq $Value -or $Value.Length -eq 0) { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }
    # Windows CommandLineToArgvW rules: double backslashes before a quote and
    # double any literal quote; trailing backslashes before the closing quote
    # must also be doubled. Paths with spaces or non-ASCII text stay intact.
    $quoted = '"' + ($Value -replace '(\\*)"', '$1$1\"') + '"'
    $trailing = [regex]::Match($Value, '\\*$').Value
    if ($trailing.Length -gt 0) {
        $quoted = $quoted.Insert($quoted.Length - 1 - $trailing.Length, ('\' * $trailing.Length))
    }
    return $quoted
}

function Invoke-PsScriptStage(
    [string] $Name,
    [string] $StageLevel,
    [string] $ScriptPath,
    [string[]] $ArgsList = @(),
    [int] $StageTimeoutMs = 0
) {
    if ($StageTimeoutMs -le 0) { $StageTimeoutMs = $script:StageTimeoutMs }
    $stageDir = (New-Item -ItemType Directory -Path (Join-Path $runRoot $Name) -Force).FullName
    $script:CurrentGraphicsMode = 'powershell-no-window'
    $script:StageScreenshotsPerformed = 0
    $script:StageScreenshotsSkipped = 0
    $logFile = Join-Path $stageDir 'stage.log'
    $psExe = (Get-Command powershell.exe).Source
    # NS19 Review: prefer pwsh 7 when present -- stages call Get-FileHash
    # (absent in the 5.1 compat session some hosts resolve) and modern APIs.
    $pwshCmd = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwshCmd) { $psExe = $pwshCmd.Source }
    $allArgs = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath) + $ArgsList
    $cmdDisplay = "powershell " + (($allArgs | ForEach-Object { Quote-PsNativeArgument $_ }) -join ' ')
    $outFile = Join-Path $stageDir 'stdout.log'
    $errFile = Join-Path $stageDir 'stderr.log'
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $psExe
    $psi.Arguments = (($allArgs | ForEach-Object { Quote-PsNativeArgument $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $proc = [Diagnostics.Process]::new()
    $proc.StartInfo = $psi
    $peakBytes = 0L
    $treePeakBytes = 0L
    $treeCpuSec = 0.0
    $null = $proc.Start()
    $childPid = $proc.Id
    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()
    $timedOut = -not (Wait-BzmagStageExitTree $proc $StageTimeoutMs ([ref]$peakBytes) ([ref]$treePeakBytes) ([ref]$treeCpuSec))
    if ($timedOut) {
        # Owned child only: never kill unrelated PowerShell/Steam/Game processes.
        # The .NET Process handle proves identity (PID + start time are bound by
        # the OS), so Kill here cannot touch a recycled or unrelated process.
        try { $proc.Kill() } catch {}
        $null = $proc.WaitForExit(10000)
        # Any nested run this stage launched is named under its own private
        # token inside runRoot; only those exact records may be stopped.
        foreach ($owned in Get-ChildItem -LiteralPath $runRoot -Directory -ErrorAction SilentlyContinue) {
            if ($owned.Name -match '^(BZMAG|bzmag-(terrain|layout|autosave|accept))-[a-f0-9]{32}$') {
                $null = & (Join-Path $PSScriptRoot 'Stop-OwnedProcesses.ps1') -Apply -RunToken $owned.Name 2>&1
            }
        }
    } else {
        $null = $proc.WaitForExit()
    }
    $exitCode = if ($timedOut) { 124 } else { $proc.ExitCode }
    $cpuSec = 0.0
    try { $cpuSec = $proc.TotalProcessorTime.TotalSeconds } catch {}
    # Bounded drain (NS20 Wave D, F85-06): 10 s per stream past process
    # exit. A descendant holding the pipe open makes the drain
    # incomplete -- recorded as truncated output (never a PASS); the
    # stage log marker below makes the truncation explicit.
    $drainBudgetMs = 10000
    $stdoutDrain = Wait-BzmagDrainTask $stdoutTask $drainBudgetMs
    $stderrDrain = Wait-BzmagDrainTask $stderrTask $drainBudgetMs
    $drainTruncated = (-not $stdoutDrain.Completed) -or (-not $stderrDrain.Completed)
    [IO.File]::WriteAllText($outFile, $stdoutDrain.Text, [Text.Encoding]::UTF8)
    [IO.File]::WriteAllText($errFile, $stderrDrain.Text, [Text.Encoding]::UTF8)
    $proc.Dispose()
    $sw.Stop()
    $textLines = @()
    foreach ($file in @($outFile, $errFile)) {
        if (Test-Path -LiteralPath $file -PathType Leaf) {
            $textLines += @(Get-Content -LiteralPath $file)
        }
    }
    [IO.File]::WriteAllLines($logFile, $textLines, [Text.Encoding]::UTF8)
    $ok = (-not $timedOut) -and ($exitCode -eq 0) -and (-not $drainTruncated)
    $reason = if ($drainTruncated) {
        "OUTPUT_DRAIN_TRUNCATED after ${drainBudgetMs} ms (descendant holds pipe); output incomplete, never PASS"
    } elseif ($timedOut) {
        "TIMEOUT after $StageTimeoutMs ms; stage command: $cmdDisplay"
    } elseif ($ok) {
        $tail = @($textLines | Where-Object { $_ -match '^PASS:|FAILURES: 0' } | Select-Object -Last 2) -join ' | '
        if ($tail) { $tail } else { 'Exit 0' }
    } else {
        ($textLines | Select-Object -Last 4) -join ' | '
    }
    Add-StageResult $Name $StageLevel $(if ($timedOut) { 'TIMEOUT' } elseif ($ok) { 'PASS' } else { 'FAIL' }) $exitCode $cmdDisplay $sw.Elapsed.TotalSeconds $logFile $reason $cpuSec $peakBytes $treeCpuSec $treePeakBytes
}

$gpuRequested = [bool]$WithGpu
# NS16 B1 (T-220): requested and effective graphics modes are separate facts.
# Effective GPU stays mandatory for GUI/PERFORMANCE/RELEASE so strict RELEASE
# readiness still requires GPU-backed stages; FAST/INTEGRATION without -WithGpu
# is the explicit independently testable headless/synthetic route. Neither bit
# alone claims GPU-backed execution: stages record their own mode (below).
$useGpuEffective = $gpuRequested -or ($Level -in 'GUI','PERFORMANCE','RELEASE')
$runCore = $Level -in 'FAST','INTEGRATION','GUI','RELEASE'
$runIntegration = $Level -in 'INTEGRATION','GUI','RELEASE'
$runPerf = $Level -in 'GUI','PERFORMANCE','RELEASE'
$runBuild = $Level -in 'INTEGRATION','GUI','RELEASE'
$runGame = $withGameSlot

Write-Output "BZ_MAP_MAG Canonical Acceptance Runner | Level=$Level | GPU=$useGpuEffective | GPURequested=$gpuRequested | Head=$($gitInfo.head.Substring(0, [Math]::Min(7, $gitInfo.head.Length))) | Dirty=$($gitInfo.dirty) | Run=$runRoot"

# 1. FAST: BZN Layouts, Autosave Store, Playtest Asset Safety, Run Hygiene
if ($runCore) {
    Invoke-PsScriptStage 'acceptance-verdict' 'FAST' (Join-Path $PSScriptRoot 'Test-AcceptanceVerdict.ps1') @()
    Invoke-PsScriptStage 'acceptance-graphics' 'FAST' (Join-Path $PSScriptRoot 'Test-AcceptanceGraphics.ps1') @()
    Invoke-PsScriptStage 'bzn-layouts' 'FAST' (Join-Path $PSScriptRoot 'Test-BznLayouts.ps1') @('-Godot', $Godot)
    Invoke-PsScriptStage 'autosave-store' 'FAST' (Join-Path $PSScriptRoot 'Test-AutosaveStore.ps1') @('-Godot', $Godot)
    Invoke-PsScriptStage 'autosave-cadence' 'FAST' (Join-Path $PSScriptRoot 'Test-AutosaveCadence.ps1') @('-Godot', $Godot, '-TimeoutMs', [string]$StageTimeoutMs)
    Invoke-PsScriptStage 'autosave-cross-process' 'FAST' (Join-Path $PSScriptRoot 'Test-AutosaveCrossProcess.ps1') @('-Godot', $Godot)
    Invoke-PsScriptStage 'launch-route' 'FAST' (Join-Path $PSScriptRoot 'Test-LaunchRoute.ps1') @()
    if (-not (Test-Path -LiteralPath $braveBzn -PathType Leaf)) {
        Add-StageResult 'draft-safety' 'FAST' 'BLOCKED' -1 'res://tests/draft_safety.gd' 0 '' 'Missing Brave fixture.'
        Add-StageResult 'shader-draft-safety' 'FAST' 'BLOCKED' -1 'res://tests/ns24_shader_draft_safety.gd' 0 '' 'Missing Brave fixture.'
        Add-StageResult 'ns25-architecture' 'FAST' 'BLOCKED' -1 'res://tests/ns25_architecture.gd' 0 '' 'Missing Brave fixture.'
        Add-StageResult 'decoder-fuzz' 'FAST' 'BLOCKED' -1 'tools/Test-DecoderFuzz.ps1' 0 '' 'Missing Brave fixture.'
    } else {
        $dsScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'draft-safety-scratch') -Force).FullName
        Invoke-GodotScriptStage 'draft-safety' 'FAST' 'res://tests/draft_safety.gd' @($braveBzn, $dsScratch) $false 300000
        # NS24 Wave C/F91-07: Shader Graph draft user-data safety, conflict-aware
        # commit, document-wide draft save decision, partial recovery and async
        # Shader evaluation lifecycle.
        $sdScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'shader-draft-safety-scratch') -Force).FullName
        Invoke-GodotScriptStage 'shader-draft-safety' 'FAST' 'res://tests/ns24_shader_draft_safety.gd' @($braveBzn, $sdScratch) $false 300000
        $ns25ArchScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'ns25-architecture-scratch') -Force).FullName
        Invoke-GodotScriptStage 'ns25-architecture' 'FAST' 'res://tests/ns25_architecture.gd' @($braveBzn, $ns25ArchScratch) $false 180000
        $mcScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'mask-continuity-scratch') -Force).FullName
        Invoke-GodotScriptStage 'mask-continuity' 'FAST' 'res://tests/mask_continuity.gd' @($braveBzn, $mcScratch) $false 240000
        Invoke-GodotScriptStage 't80-texture-thumb-cache' 'FAST' 'res://tests/t80_texture_thumb_cache.gd' @() $false 180000
        $cgScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 't80-close-guard-scratch') -Force).FullName
        Invoke-GodotScriptStage 't80-close-guard' 'FAST' 'res://tests/t80_close_guard.gd' @($braveBzn, $cgScratch) $false 240000
        $flScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 't81-focus-loss-scratch') -Force).FullName
        Invoke-GodotScriptStage 't81-focus-loss' 'FAST' 'res://tests/t81_focus_loss.gd' @($braveBzn, $flScratch) $false 240000
        $ocScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 't81-open-cancel-scratch') -Force).FullName
        Invoke-GodotScriptStage 't81-open-cancel' 'FAST' 'res://tests/t81_open_cancel.gd' @($braveBzn, $ocScratch) $false 240000
        $atScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 't81-asset-truth-scratch') -Force).FullName
        Invoke-GodotScriptStage 't81-asset-truth' 'FAST' 'res://tests/t81_asset_truth.gd' @($atScratch) $false 120000
        $ecScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'external-change-scratch') -Force).FullName
        Invoke-GodotScriptStage 'external-change' 'FAST' 'res://tests/external_change.gd' @($ecScratch) $false 120000
        $crScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'conflict-recovery-scratch') -Force).FullName
        Invoke-GodotScriptStage 'conflict-recovery' 'FAST' 'res://tests/conflict_recovery.gd' @($braveBzn, $crScratch) $false 180000
        $smScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'semantic-merge-scratch') -Force).FullName
        Invoke-GodotScriptStage 'semantic-merge' 'FAST' 'res://tests/semantic_merge.gd' @($braveBzn, $smScratch) $false 600000
        $muScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'merge-ui-scratch') -Force).FullName
        Invoke-GodotScriptStage 'merge-ui' 'FAST' 'res://tests/merge_ui.gd' @($braveBzn, $muScratch) $false 420000
        $omScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'object-merge-scratch') -Force).FullName
        Invoke-GodotScriptStage 'object-merge' 'FAST' 'res://tests/object_merge.gd' @($braveBzn, $omScratch) $false 300000
        # NS14 E2 wiring: durable decoder fuzz as a mandatory FAST stage. The
        # Brave fixture is proven present by this branch; timeout 300 s bounds
        # the default 300/target sweep with headroom on the reference host.
        Invoke-PsScriptStage 'decoder-fuzz' 'FAST' (Join-Path $PSScriptRoot 'Test-DecoderFuzz.ps1') @('-Godot', $Godot) 300000
    }
    if (-not (Test-Path -LiteralPath $Game -PathType Container) -or -not (Test-Path -LiteralPath $VrvSource -PathType Container)) {
        Add-StageResult 'playtest-assets' 'FAST' 'BLOCKED' -1 'tools/Test-PlaytestAssets.ps1' 0 '' 'Missing BZCC game dir or VRV checkout required by Test-PlaytestAssets.ps1.'
    } else {
        # This stage traverses real Workshop dependency graphs on the installed
        # game; it measures ~230 s on the reference host, so the FAST default of
        # 240 s sits inside normal variance. Give it its own bound instead of
        # letting load turn a slow pass into a TIMEOUT.
        # NS19 measured justification for 900000: attempt-5 RELEASE measured
        # 302.4 s PASS; the declared-suite INTEGRATION run on the same tree
        # under heavier concurrent load reached the 480 s bound mid-sequence
        # (validations at 6-10 s under load) and TIMEOUTed with the tail
        # incomplete. 900 s matches the terrain-workflow class; the canonical
        # 480000 suite timeout parameter is unchanged and this stage must
        # still finish inside it on the reference host.
        Invoke-PsScriptStage 'playtest-assets' 'FAST' (Join-Path $PSScriptRoot 'Test-PlaytestAssets.ps1') @('-Game', $Game, '-Godot', $Godot, '-VrvSource', $VrvSource) 900000
    }
    Invoke-PsScriptStage 'run-hygiene' 'FAST' (Join-Path $PSScriptRoot 'Test-RunHygiene.ps1') @()
} else {
    foreach ($n in 'acceptance-verdict','acceptance-graphics','bzn-layouts','autosave-store','autosave-cadence','autosave-cross-process','draft-safety','shader-draft-safety','ns25-architecture','mask-continuity','t80-texture-thumb-cache','t80-close-guard','playtest-assets','run-hygiene','launch-route','t81-focus-loss','t81-open-cancel','t81-asset-truth','external-change','conflict-recovery','semantic-merge','merge-ui','object-merge','decoder-fuzz') {
        Add-StageResult $n 'FAST' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    }
}

# 2. INTEGRATION / GUI: Core Terrain Workflow, Compatibility Truth, Object Authoring, Environment & Mission
if ($runIntegration) {
    if (-not (Test-Path -LiteralPath $braveBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $blankBzn -PathType Leaf)) {
        Add-StageResult 'terrain-workflow' $(if ($useGpuEffective) { 'GUI' } else { 'INTEGRATION' }) 'BLOCKED' -1 'res://tests/terrain_workflow.gd' 0 '' 'Missing Brave or Blank map_references fixture.'
    } else {
        $twScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'terrain-workflow-scratch') -Force).FullName
        Invoke-GodotScriptStage 'terrain-workflow' $(if ($useGpuEffective) { 'GUI' } else { 'INTEGRATION' }) 'res://tests/terrain_workflow.gd' @($braveBzn, $blankBzn, $twScratch) $useGpuEffective 600000
    }

    # NS24 Wave D/D2/D3: Node Graph v2 correctness, migration parity and the
    # Node Studio multi-instance GUI vertical slice.
    if (-not (Test-Path -LiteralPath $braveBzn -PathType Leaf)) {
        Add-StageResult 'node-graph-v2' 'INTEGRATION' 'BLOCKED' -1 'res://tests/ns24_node_graph_v2.gd' 0 '' 'Missing Brave fixture.'
    } else {
        $ngv2Scratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'node-graph-v2-scratch') -Force).FullName
        Invoke-GodotScriptStage 'node-graph-v2' 'INTEGRATION' 'res://tests/ns24_node_graph_v2.gd' @($braveBzn, $ngv2Scratch) $false 300000
    }

    if (-not (Test-Path -LiteralPath $plgrBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $Game -PathType Container)) {
        Add-StageResult 'ns25-export' 'INTEGRATION' 'BLOCKED' -1 'res://tests/ns25_export.gd' 0 '' "Missing Stock plgr.bzn or game dir ($plgrBzn)."
    } else {
        $ns25ExportScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'ns25-export-scratch') -Force).FullName
        $ns25ExportArgs = @($plgrBzn, $Game, $ns25ExportScratch)
        if ($VrvSource -and (Test-Path -LiteralPath $VrvSource -PathType Container)) { $ns25ExportArgs += $VrvSource }
        Invoke-GodotScriptStage 'ns25-export' 'INTEGRATION' 'res://tests/ns25_export.gd' $ns25ExportArgs $false 300000
    }

    # NS21: camera motion lifecycle and activity-aware frame policy. The
    # oracle is fixture-free (synthetic terrain) and asserts Back history
    # across an idle boundary plus the policy transitions.
    $cvScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'camera-views-scratch') -Force).FullName
    Invoke-GodotScriptStage 'camera-views' $(if ($useGpuEffective) { 'GUI' } else { 'INTEGRATION' }) 'res://tests/camera_views.gd' @($cvScratch) $useGpuEffective 120000

    if (-not (Test-Path -LiteralPath $Game -PathType Container) -or -not (Test-Path -LiteralPath $braveBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $blankBzn -PathType Leaf)) {
        Add-StageResult 'compatibility-truth' 'INTEGRATION' 'BLOCKED' -1 'res://tests/compatibility_truth.gd' 0 '' 'Missing real BZCC game dir or map_references fixtures.'
    } else {
        $ctScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'compatibility-truth-scratch') -Force).FullName
        $ctArgs = @($braveBzn, $blankBzn, $ctScratch, $Game)
        if ($VrvSource -and (Test-Path -LiteralPath $VrvSource -PathType Container)) { $ctArgs += $VrvSource }
        # NS18: measured justification for the stage exception -- the oracle
        # walks the full Stock corpus + T-248 wingman lifecycle; quiet-host
        # wall was 45.49 s (NS17) but loaded-host runs exceed 240 s (NS18
        # attempt 1 timeout with the tail complete). 420000 matches the
        # merge-ui exception class; the canonical 480000 suite timeout is
        # unchanged and this stage must still finish inside it.
        Invoke-GodotScriptStage 'compatibility-truth' 'INTEGRATION' 'res://tests/compatibility_truth.gd' $ctArgs $false 420000
    }

    if (-not (Test-Path -LiteralPath $plgrBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $Game -PathType Container)) {
        Add-StageResult 'object-authoring' 'INTEGRATION' 'BLOCKED' -1 'res://tests/object_authoring.gd' 0 '' "Missing Stock plgr.bzn or game dir ($plgrBzn)."
    } else {
        $oaScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'object-authoring-scratch') -Force).FullName
        $oaArgs = @($plgrBzn, $Game, $oaScratch)
        if ($VrvSource -and (Test-Path -LiteralPath $VrvSource -PathType Container)) { $oaArgs += $VrvSource }
        Invoke-GodotScriptStage 'object-authoring' 'INTEGRATION' 'res://tests/object_authoring.gd' $oaArgs $false 240000
    }

    if (-not (Test-Path -LiteralPath $plgrBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $braveBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $Game -PathType Container)) {
        Add-StageResult 'env-and-mission' 'INTEGRATION' 'BLOCKED' -1 'res://tests/env_and_mission.gd' 0 '' "Missing Stock plgr.bzn, Brave fixture or game dir."
    } else {
        $emScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'env-and-mission-scratch') -Force).FullName
        $emArgs = @($plgrBzn, $braveBzn, $Game, $emScratch)
        if ($VrvSource -and (Test-Path -LiteralPath $VrvSource -PathType Container)) { $emArgs += $VrvSource }
        Invoke-GodotScriptStage 'env-and-mission' 'INTEGRATION' 'res://tests/env_and_mission.gd' $emArgs $false 240000
    }
    Invoke-GodotScriptStage 't80-wire-static-geometry' 'INTEGRATION' 'res://tests/t80_wire_static_geometry.gd' @() $false 300000
    Invoke-GodotScriptStage 't81-wire-progressive' 'INTEGRATION' 'res://tests/t81_wire_progressive.gd' @() $false 240000
    $vmScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 't82-view-mode-rebuild-scratch') -Force).FullName
    Invoke-GodotScriptStage 't82-view-mode-rebuild' 'INTEGRATION' 'res://tests/t82_view_mode_rebuild.gd' @($braveBzn, $vmScratch) $false 300000
    $ogScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'object-gestures-scratch') -Force).FullName
    Invoke-GodotScriptStage 'object-gestures' 'INTEGRATION' 'res://tests/object_gestures.gd' @($ogScratch) $false 180000
    Invoke-GodotScriptStage 't80-dock-persistence' 'INTEGRATION' 'res://tests/t80_dock_persistence.gd' @() $false 180000
} else {
    foreach ($n in 'terrain-workflow','node-graph-v2','ns25-export','camera-views','compatibility-truth','object-authoring','env-and-mission','t80-wire-static-geometry','t81-wire-progressive','t82-view-mode-rebuild','object-gestures','t80-dock-persistence') {
        Add-StageResult $n 'INTEGRATION' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    }
}

# 3. PERFORMANCE + MULTI-RES UI BATTERY + UNIFIED DCC WORKSPACE DOCK
if ($runPerf) {
    if (-not (Test-Path -LiteralPath $braveBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $plgrBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $Game -PathType Container)) {
        Add-StageResult 'perf-and-ui-battery' 'PERFORMANCE' 'BLOCKED' -1 'res://tests/perf_and_ui_battery.gd' 0 '' 'Missing Brave, plgr.bzn or game dir.'
    } else {
        $puScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'perf-ui-scratch') -Force).FullName
        $puArgs = @($braveBzn, $plgrBzn, $Game, $puScratch)
        if ($VrvSource -and (Test-Path -LiteralPath $VrvSource -PathType Container)) { $puArgs += $VrvSource }
        Invoke-GodotScriptStage 'perf-and-ui-battery' 'PERFORMANCE' 'res://tests/perf_and_ui_battery.gd' $puArgs $useGpuEffective 360000
    }
    if (-not (Test-Path -LiteralPath $braveBzn -PathType Leaf)) {
        Add-StageResult 'gpu-merge-metrics' 'PERFORMANCE' 'BLOCKED' -1 'res://tests/gpu_merge_metrics.gd' 0 '' 'Missing Brave fixture.'
    } else {
        $gmScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'gpu-metrics-scratch') -Force).FullName
        Invoke-GodotScriptStage 'gpu-merge-metrics' 'PERFORMANCE' 'res://tests/gpu_merge_metrics.gd' @($braveBzn, $gmScratch) $useGpuEffective 300000
    }
    # NS19 Wave C1 (F84-05): calibrated stall detector -- knows its
    # injected delays, so a monitor that misses them goes RED here.
    Invoke-GodotScriptStage 'stall-calibration' 'PERFORMANCE' 'res://tests/stall_calibration.gd' @() $false 120000
    if (-not (Test-Path -LiteralPath $braveBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $plgrBzn -PathType Leaf)) {
        Add-StageResult 'ns25-edit-cost' 'PERFORMANCE' 'BLOCKED' -1 'res://tests/ns25_edit_cost.gd' 0 '' 'Missing Brave or plgr.bzn fixture.'
    } else {
        $ecScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'ns25-edit-cost-scratch') -Force).FullName
        Invoke-GodotScriptStage 'ns25-edit-cost' 'PERFORMANCE' 'res://tests/ns25_edit_cost.gd' @($braveBzn, $plgrBzn, $ecScratch) $useGpuEffective 360000
    }
} else {
    Add-StageResult 'perf-and-ui-battery' 'PERFORMANCE' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Omitted for level '$Level'; run with -Level GUI, PERFORMANCE or RELEASE."
    Add-StageResult 'gpu-merge-metrics' 'PERFORMANCE' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Omitted for level '$Level'; run with -Level GUI, PERFORMANCE or RELEASE."
    Add-StageResult 'stall-calibration' 'PERFORMANCE' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Omitted for level '$Level'; run with -Level PERFORMANCE or RELEASE."
    Add-StageResult 'ns25-edit-cost' 'PERFORMANCE' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Omitted for level '$Level'; run with -Level GUI, PERFORMANCE or RELEASE."
}

if ($runIntegration -or $runPerf) {
    if (-not (Test-Path -LiteralPath $plgrBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $braveBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $Game -PathType Container)) {
        Add-StageResult 'workspace-dock' 'GUI' 'BLOCKED' -1 'res://tests/workspace_dock.gd' 0 '' 'Missing plgr.bzn, Brave or game dir.'
    } else {
        $wdScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'workspace-dock-scratch') -Force).FullName
        $wdArgs = @($plgrBzn, $braveBzn, $Game, $wdScratch)
        if ($VrvSource -and (Test-Path -LiteralPath $VrvSource -PathType Container)) { $wdArgs += $VrvSource }
        Invoke-GodotScriptStage 'workspace-dock' 'GUI' 'res://tests/workspace_dock.gd' $wdArgs $useGpuEffective 240000
    }
    # NS19 Wave E: end-to-end beginner journey from a blank BZN (create ->
    # sculpt -> layers -> nodes -> objects -> paths -> save/reopen ->
    # isolated native export/reimport), independent of the game fixtures.
    if (-not (Test-Path -LiteralPath $blankBzn -PathType Leaf)) {
        Add-StageResult 'beginner-journey' 'GUI' 'BLOCKED' -1 'res://tests/beginner_journey.gd' 0 '' 'Missing blank-map fixture.'
    } else {
        $bjScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'beginner-journey-scratch') -Force).FullName
        Invoke-GodotScriptStage 'beginner-journey' 'GUI' 'res://tests/beginner_journey.gd' @($blankBzn, $bjScratch) $false 300000
    }
    # NS20 Wave G: dialog-level journey (wizard activation -> create ->
    # open -> shell toggles). SYNTHETIC_GUI_VERIFIED only; no physical
    # or native claim is made by this stage.
    if (-not (Test-Path -LiteralPath $blankBzn -PathType Leaf)) {
        Add-StageResult 'gui-journey' 'GUI' 'BLOCKED' -1 'res://tests/gui_journey.gd' 0 '' 'Missing blank-map fixture.'
    } else {
        $gjScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'gui-journey-scratch') -Force).FullName
        $gjArgs = @($blankBzn, $gjScratch)
        if ($Game) { $gjArgs += $Game }
        Invoke-GodotScriptStage 'gui-journey' 'GUI' 'res://tests/gui_journey.gd' $gjArgs $false 300000
    }
    if (-not (Test-Path -LiteralPath $plgrBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $braveBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $Game -PathType Container)) {
        Add-StageResult 't80-ui-and-ux' 'GUI' 'BLOCKED' -1 'res://tests/t80_ui_and_ux.gd' 0 '' 'Missing plgr.bzn, Brave or game dir.'
    } else {
        $t80Scratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 't80-ui-scratch') -Force).FullName
        $t80Args = @($braveBzn, $plgrBzn, $Game, $t80Scratch)
        if ($VrvSource -and (Test-Path -LiteralPath $VrvSource -PathType Container)) { $t80Args += $VrvSource }
        Invoke-GodotScriptStage 't80-ui-and-ux' 'GUI' 'res://tests/t80_ui_and_ux.gd' $t80Args $useGpuEffective 420000
    }
    $t82Scratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 't82-dock-scratch') -Force).FullName
    Invoke-GodotScriptStage 't82-dock-matrix' 'GUI' 'res://tests/t82_dock_matrix.gd' @($t82Scratch) $useGpuEffective 300000
    if (-not (Test-Path -LiteralPath $braveBzn -PathType Leaf)) {
        Add-StageResult 'ns25-desktop-ux' 'GUI' 'BLOCKED' -1 'res://tests/ns25_desktop_ux.gd' 0 '' 'Missing Brave fixture.'
    } else {
        $nuScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'ns25-desktop-ux-scratch') -Force).FullName
        Invoke-GodotScriptStage 'ns25-desktop-ux' 'GUI' 'res://tests/ns25_desktop_ux.gd' @($braveBzn, $nuScratch) $useGpuEffective 240000
    }
    if (-not (Test-Path -LiteralPath $plgrBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $Game -PathType Container)) {
        Add-StageResult 'interaction-audit' 'GUI' 'BLOCKED' -1 'res://tests/interaction_audit.gd' 0 '' 'Missing plgr.bzn or game dir.'
    } else {
        # NS14 B1 promotion (T-203): the real-editor audit is a mandatory GUI
        # stage. T-207 degrade (verified through this runner, NS15 A3/T-211):
        # GPU runs capture 19 PNGs and require them; headless runs execute the
        # full state-assertion set and report captures SKIPPED_HEADLESS
        # (report separates scenarioRows/pngsSaved/capturesSkipped), so a
        # routine non-GPU RELEASE PASSes on state evidence, mirroring
        # workspace-dock. Only missing fixtures BLOCK here.
        # NS17 Wave C (T-241): the audit scratch lives INSIDE the stage dir so
        # the generic per-stage PNG count (stageDir recurse) sees the captures
        # this stage produced; previously the sibling scratch dir made the
        # stage record 0 while 19 PNGs existed on disk.
        $iaScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'interaction-audit/interaction-audit-scratch') -Force).FullName
        $iaArgs = @($plgrBzn, $Game, $iaScratch)
        if ($VrvSource -and (Test-Path -LiteralPath $VrvSource -PathType Container)) { $iaArgs += $VrvSource }
        Invoke-GodotScriptStage 'interaction-audit' 'GUI' 'res://tests/interaction_audit.gd' $iaArgs $useGpuEffective 600000
    }
    # Stage 7 (stranger's eyes): first-run clarity, disabled-control reasons,
    # menu truth, stale tooltip recovery and 1120x690 layout at font 24.
    # Headless by design so it never steals desktop focus in a GPU run.
    if (-not (Test-Path -LiteralPath $braveBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $Game -PathType Container)) {
        Add-StageResult 'stranger-eyes' 'GUI' 'BLOCKED' -1 'res://tests/stranger_eyes.gd' 0 '' 'Missing Brave fixture or game dir.'
    } else {
        $seScratch = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'stranger-eyes-scratch') -Force).FullName
        Invoke-GodotScriptStage 'stranger-eyes' 'GUI' 'res://tests/stranger_eyes.gd' @($braveBzn, $Game, $seScratch) $false 240000
    }
} else {
    Add-StageResult 'workspace-dock' 'GUI' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    Add-StageResult 'beginner-journey' 'GUI' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    Add-StageResult 'gui-journey' 'GUI' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    Add-StageResult 't80-ui-and-ux' 'GUI' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    Add-StageResult 't82-dock-matrix' 'GUI' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    Add-StageResult 'ns25-desktop-ux' 'GUI' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    Add-StageResult 'interaction-audit' 'GUI' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
    Add-StageResult 'stranger-eyes' 'GUI' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
}

# 4. BUILD INTEGRITY
if ($runBuild) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $bLog = Join-Path $runRoot 'build-integrity.log'
    $bNotes = [System.Collections.Generic.List[string]]::new()
    $bOk = $true
    $bExit = 0
    try {
        $rootExe = Join-Path $repo 'BZ_MAP_MAG.exe'
        $rootPck = Join-Path $repo 'BZ_MAP_MAG.pck'
        $rootMan = Join-Path $repo 'BZ_MAP_MAG.manifest.json'
        $rootRel = Join-Path $repo 'BZ_MAP_MAG.release.json'
        foreach ($req in $rootExe,$rootPck,$rootMan,$rootRel) {
            if (-not (Test-Path -LiteralPath $req -PathType Leaf)) {
                throw "Missing build artifact: $(Split-Path -Leaf $req) (rebuild with tools/Build-Desktop.ps1 -ToRoot)"
            }
        }
        $man = Get-Content -LiteralPath $rootMan -Raw -Encoding UTF8 | ConvertFrom-Json
        $rel = Get-Content -LiteralPath $rootRel -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($man.schema -notin @('bzmag.build-manifest/3', 'bzmag.build-manifest/4', 'bzmag.build-manifest/5')) { throw "Unexpected manifest schema: $($man.schema)" }
        if ($man.sourceDigest -ne $srcDigest) { throw "Stale BZ_MAP_MAG.pck: manifest sourceDigest $($man.sourceDigest) != live current (v2) $srcDigest (historical v1 live: $srcDigestV1)" }
        if ($man.helpersDigest -ne $helperProv.Digest) { throw "Stale helpersDigest: manifest $($man.helpersDigest) != live $($helperProv.Digest)" }
        # Verify the complete publication graph, not only the root files: the
        # pointer, the immutable release directory, its manifest, and every
        # packaged helper byte. A root PCK that differs from the referenced
        # release directory is exactly the artifact-identity collision the old
        # source-only buildRevision allowed (T-91).
        $graphProblems = @(Test-BzmagPublicationGraph $repo)
        if ($graphProblems.Count -gt 0) {
            throw ("Publication graph invalid: " + ($graphProblems -join '; '))
        }
        $bNotes.Add("Publication graph verified: buildRevision=$($man.buildRevision) releaseDir=$($rel.releaseDir) artifactDigest=$($man.artifactDigest)")

        $smokeLog = Join-Path $runRoot 'build-smoke.log'
        $smokeProfile = Join-Path $runRoot 'build-smoke-profile'
        [IO.Directory]::CreateDirectory($smokeProfile) | Out-Null
        $previousAppData = $env:APPDATA
        $smoke = $null
        $smokeFinished = $false
        try {
            $env:APPDATA = $smokeProfile
            $smoke = Start-Process -FilePath $rootExe -ArgumentList "--headless --log-file `"$smokeLog`" --quit" -WorkingDirectory $repo -WindowStyle Hidden -PassThru
            $smokeFinished = $smoke.WaitForExit(30000)
        } finally {
            if ($null -eq $previousAppData) { Remove-Item Env:APPDATA -ErrorAction SilentlyContinue } else { $env:APPDATA = $previousAppData }
        }
        if (-not $smokeFinished) {
            if ($null -ne $smoke) { try { Stop-Process -Id $smoke.Id -Force -ErrorAction SilentlyContinue } catch {} }
            throw "BZ_MAP_MAG.exe --headless --quit timed out after 30000 ms"
        }
        if ($smoke.ExitCode -ne 0) {
            throw "BZ_MAP_MAG.exe --headless --quit failed (exit $($smoke.ExitCode))"
        }
        $bNotes.Add("Packaged BZ_MAP_MAG.exe --headless --quit exited 0 (private APPDATA profile)")

        $validateMission = ''
        $emLogForBuild = Join-Path $runRoot 'env-and-mission\godot.log'
        if (Test-Path -LiteralPath $emLogForBuild -PathType Leaf) {
            $mExp = Select-String -Path $emLogForBuild -Pattern '^EXPORTED_W567_PLAYTEST_BZN=(.+)$' | Select-Object -First 1
            if ($mExp) {
                $candExp = $mExp.Matches[0].Groups[1].Value.Trim()
                if (Test-Path -LiteralPath $candExp -PathType Leaf) { $validateMission = $candExp }
            }
        }
        if (-not $validateMission -and (Test-Path -LiteralPath $plgrBzn -PathType Leaf)) {
            $stageDir = Join-Path $runRoot 'build-validate-stock'
            New-Item -ItemType Directory -Path $stageDir -Force | Out-Null
            foreach ($item in Get-ChildItem -LiteralPath (Split-Path -Parent $plgrBzn) -Filter 'plgr.*' -File) {
                Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $stageDir $item.Name) -Force
            }
            $stageInf = Join-Path $stageDir 'plgr.inf'
            if (-not (Test-Path -LiteralPath $stageInf -PathType Leaf)) {
                [IO.File]::WriteAllText($stageInf, "[DESCRIPTION]`r`nmissionName = `"plgr`"`r`n", [Text.Encoding]::ASCII)
            }
            $validateMission = Join-Path $stageDir 'plgr.bzn'
        }
        if ($validateMission) {
            $valOut = & (Join-Path $PSScriptRoot 'Start-Playtest.ps1') -Game $Game -ModProfile stock -Mission $validateMission -WithoutMissionScript -ValidateOnly
            if ($valOut.LaunchRoute -ne 'native' -or $valOut.BznVersion -ne 1192) {
                throw "Packaged validator returned unexpected route=$($valOut.LaunchRoute) ver=$($valOut.BznVersion)"
            }
            $bNotes.Add("Packaged Start-Playtest.ps1 -ValidateOnly (no -Godot) admitted Stock 1192 native ($validateMission)")
        }
    } catch {
        $bOk = $false
        $bExit = 1
        $bNotes.Add("FAIL: $($_.Exception.Message)")
    }
    $sw.Stop()
    [IO.File]::WriteAllLines($bLog, $bNotes, [Text.Encoding]::UTF8)
    Add-StageResult 'build-integrity' 'INTEGRATION' $(if ($bOk) { 'PASS' } else { 'FAIL' }) $bExit 'Build manifest v3 + EXE smoke + packaged -ValidateOnly' $sw.Elapsed.TotalSeconds $bLog ($bNotes[-1])
} else {
    Add-StageResult 'build-integrity' 'INTEGRATION' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Not in selected level '$Level'."
}

# 5. OPTIONAL REAL BZCC GAME ACCEPTANCE
if ($runGame) {
    $gLog = Join-Path $runRoot 'game-playtest.log'
    if (-not (Test-Path -LiteralPath $bzccExe -PathType Leaf) -or $bzccVer -ne '2.0.185') {
        Add-StageResult 'game-playtest' 'GAME' 'BLOCKED' -1 'Start-Playtest.ps1' 0 '' "BZCC 2.0.185 executable missing ($bzccExe, ver=$bzccVer)."
    } elseif (-not (Get-Process steam -ErrorAction SilentlyContinue)) {
        Add-StageResult 'game-playtest' 'GAME' 'BLOCKED' -1 'Start-Playtest.ps1' 0 '' 'Steam is not running.'
    } elseif (Get-Process battlezone2 -ErrorAction SilentlyContinue) {
        $extBz = Get-Process battlezone2 -ErrorAction SilentlyContinue | Select-Object -First 1
        Add-StageResult 'game-playtest' 'GAME' 'BLOCKED' -1 'Start-Playtest.ps1' 0 '' "External battlezone2.exe session already running (PID $($extBz.Id)); refusing to disturb user session."
    } else {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $emLog = Join-Path $runRoot 'env-and-mission\godot.log'
        $exportedBzn = ''
        $colorBzn = ''
        $colorRgb = ''
        $colorSample = ''
        $launchColorFixture = $true
        if (Test-Path -LiteralPath $emLog -PathType Leaf) {
            $mColor = Select-String -Path $emLog -Pattern '^EXPORTED_COLOR_LAYER_BZN=(.+)$' | Select-Object -First 1
            if ($mColor) { $colorBzn = $mColor.Matches[0].Groups[1].Value.Trim() }
            $mRgb = Select-String -Path $emLog -Pattern '^COLOR_LAYER_EXPECTED_RGB=(.+)$' | Select-Object -First 1
            if ($mRgb) { $colorRgb = $mRgb.Matches[0].Groups[1].Value.Trim() }
            $mSample = Select-String -Path $emLog -Pattern '^COLOR_LAYER_SAMPLE_INDEX=(.+)$' | Select-Object -First 1
            if ($mSample) { $colorSample = $mSample.Matches[0].Groups[1].Value.Trim() }
            $m = Select-String -Path $emLog -Pattern '^EXPORTED_W567_PLAYTEST_BZN=(.+)$' | Select-Object -First 1
            if ($m) { $exportedBzn = $m.Matches[0].Groups[1].Value.Trim() }
        }
        # T-47: the game stage must launch the Color Layer fixture, never a
        # generic BZN left over from another test. Missing marker is a hard fail.
        if ($colorBzn -and (Test-Path -LiteralPath $colorBzn -PathType Leaf) -and $colorRgb -match '^[0-9A-Fa-f]{6}$') {
            $exportedBzn = $colorBzn
        } else {
            Add-StageResult 'game-playtest' 'GAME' 'FAIL' 1 'Color Layer fixture' 0 $gLog 'Missing or invalid EXPORTED_COLOR_LAYER_BZN / COLOR_LAYER_EXPECTED_RGB from env-and-mission.'
            $launchColorFixture = $false
        }
        if ($launchColorFixture -and (-not $exportedBzn -or -not (Test-Path -LiteralPath $exportedBzn -PathType Leaf))) {
            Add-StageResult 'game-playtest' 'GAME' 'FAIL' 1 'Color Layer fixture' 0 $gLog "Color Layer fixture BZN missing: $exportedBzn"
            $launchColorFixture = $false
        }
        if ($launchColorFixture) {
        $docsDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games/Battlezone Combat Commander'
        $startUtc = [DateTime]::UtcNow.AddSeconds(-2)
        $beforeNames = @{}
        Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue | ForEach-Object { $beforeNames[$_.Name] = $true }
        try {
            $launch = & (Join-Path $PSScriptRoot 'Start-Playtest.ps1') -Game $Game -Godot $Godot -ModProfile stock -MissionProfile strategy -Mission $exportedBzn
            $bzPid = [int]$launch.ProcessId
            $runToken = Split-Path -Leaf ([string]$launch.Run)
            $reached = $false
            $deadline = [DateTime]::UtcNow.AddSeconds(75)
            while ([DateTime]::UtcNow -lt $deadline) {
                $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                $cand = Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
                    Where-Object { -not $beforeNames.ContainsKey($_.Name) -or $_.LastWriteTimeUtc -ge $startUtc } |
                    Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
                if ($cand) {
                    try {
                        $fs = [IO.File]::Open($cand.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                        $sr = New-Object IO.StreamReader($fs)
                        $txt = $sr.ReadToEnd(); $sr.Close(); $fs.Close()
                        if ($txt -match '\[Main\] Entering run code \[MISSION\]' -and $txt -match '\[Mission\] Entering run code \[RUN\]') {
                            $reached = $true; break
                        }
                    } catch {}
                }
                if (-not $p -or $p.HasExited) { break }
                Start-Sleep -Milliseconds 500
            }
            if ($reached) {
                Start-Sleep -Seconds 3
                if (-not ('BzAcceptWin32' -as [type])) {
                    Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class BzAcceptWin32 {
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
                $hwnd = [BzAcceptWin32]::FindMainWindow([uint32]$bzPid)
                if ($hwnd -ne [IntPtr]::Zero) {
                    [void][BzAcceptWin32]::PostMessage($hwnd, 0x0112, [IntPtr]0xF060, [IntPtr]::Zero)
                    Start-Sleep -Milliseconds 400
                    $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                    if ($p -and -not $p.HasExited) {
                        [void][BzAcceptWin32]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
                    }
                } else {
                    $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                    if ($p -and -not $p.HasExited) { $null = $p.CloseMainWindow() }
                }
                $exWait = [DateTime]::UtcNow.AddSeconds(20)
                while ([DateTime]::UtcNow -lt $exWait) {
                    $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
                    if (-not $p -or $p.HasExited) { break }
                    Start-Sleep -Milliseconds 300
                }
            }
            $p = Get-Process -Id $bzPid -ErrorAction SilentlyContinue
            if ($p -and -not $p.HasExited) {
                & (Join-Path $PSScriptRoot 'Stop-OwnedProcesses.ps1') -Apply -RunToken $runToken | Out-Null
            }
            if ($launch.Run -and (Test-Path -LiteralPath $launch.Run -PathType Container)) {
                & (Join-Path $PSScriptRoot 'Clean-Build.ps1') -Keep 0 -Apply | Out-Null
            }
            Start-Sleep -Seconds 1
            $finalLog = Get-ChildItem -LiteralPath $docsDir -Filter 'Battlezone*.log' -ErrorAction SilentlyContinue |
                Where-Object { -not $beforeNames.ContainsKey($_.Name) -or $_.LastWriteTimeUtc -ge $startUtc } |
                Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
            $sw.Stop()
            $logRaw = if ($finalLog) { Get-Content -LiteralPath $finalLog.FullName -Raw } else { '' }
            $gOk = $reached -and $finalLog -and ($logRaw -notmatch 'SAVEGAME CORRUPT') -and ($logRaw -match 'System shutdown normally') -and ($finalLog.Name -notlike 'Battlezone-Crashed*')
            $gSha = if ($finalLog) { Get-OptionalFileSha256 $finalLog.FullName } else { '' }
            $summary = "colorLayerRgb=$colorRgb sample=$colorSample mission=$exportedBzn log=$($finalLog.Name) sha256=$gSha reachedRun=$reached normalExit=$($logRaw -match 'System shutdown normally')"
            [IO.File]::WriteAllText($gLog, $summary, [Text.Encoding]::UTF8)
            Add-StageResult 'game-playtest' 'GAME' $(if ($gOk) { 'PASS' } else { 'FAIL' }) $(if ($gOk) { 0 } else { 1 }) "Start-Playtest.ps1 -ModProfile stock -Mission `"$exportedBzn`"" $sw.Elapsed.TotalSeconds $gLog $summary
        } catch {
            $sw.Stop()
            [IO.File]::WriteAllText($gLog, $_.Exception.Message, [Text.Encoding]::UTF8)
            Add-StageResult 'game-playtest' 'GAME' 'FAIL' 1 "Start-Playtest.ps1" $sw.Elapsed.TotalSeconds $gLog $_.Exception.Message
        }
        }
    }
} else {
    Add-StageResult 'game-playtest' 'GAME' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Real BZCC Playtest omitted; pass -IncludeGame, -RequireGame or -Level GAME."
}

# 6. REAL BZCC TILETEXTURE WITNESS (SRC-036 Wave D)
# The painted fixture only differs from the control in native tile lanes, so this
# stage proves engine-appearance change against an identical-build noise baseline.
if ($runGame) {
    $tileScript = Join-Path $PSScriptRoot 'Test-TileTextureGame.ps1'
    $emLog = Join-Path $runRoot 'env-and-mission\godot.log'
    $paintedBzn = ''
    $controlBzn = ''
    if (Test-Path -LiteralPath $emLog -PathType Leaf) {
        $mPainted = Select-String -Path $emLog -Pattern '^EXPORTED_TILE_PAINTED_BZN=(.+)$' | Select-Object -First 1
        if ($mPainted) { $paintedBzn = $mPainted.Matches[0].Groups[1].Value.Trim() }
        $mControl = Select-String -Path $emLog -Pattern '^TILE_CONTROL_BZN=(.+)$' | Select-Object -First 1
        if ($mControl) { $controlBzn = $mControl.Matches[0].Groups[1].Value.Trim() }
    }
    if (-not (Test-Path -LiteralPath $tileScript -PathType Leaf)) {
        Add-StageResult 'tile-texture-playtest' 'GAME' 'BLOCKED' -1 'tools/Test-TileTextureGame.ps1' 0 '' 'Tile witness script is missing.'
    } elseif ($bzccVer -ne '2.0.185') {
        Add-StageResult 'tile-texture-playtest' 'GAME' 'BLOCKED' -1 'tools/Test-TileTextureGame.ps1' 0 '' "BZCC 2.0.185 executable missing ($bzccExe, ver=$bzccVer)."
    } elseif (-not (Get-Process steam -ErrorAction SilentlyContinue)) {
        Add-StageResult 'tile-texture-playtest' 'GAME' 'BLOCKED' -1 'tools/Test-TileTextureGame.ps1' 0 '' 'Steam is not running.'
    } elseif (Get-Process battlezone2 -ErrorAction SilentlyContinue) {
        $extBz = Get-Process battlezone2 -ErrorAction SilentlyContinue | Select-Object -First 1
        Add-StageResult 'tile-texture-playtest' 'GAME' 'BLOCKED' -1 'tools/Test-TileTextureGame.ps1' 0 '' "External battlezone2.exe session already running (PID $($extBz.Id)); refusing to disturb the user session."
    } elseif (-not $paintedBzn -or -not $controlBzn -or -not (Test-Path -LiteralPath $paintedBzn -PathType Leaf) -or -not (Test-Path -LiteralPath $controlBzn -PathType Leaf)) {
        Add-StageResult 'tile-texture-playtest' 'GAME' 'BLOCKED' -1 'tools/Test-TileTextureGame.ps1' 0 '' 'Tile fixtures missing: env-and-mission did not print EXPORTED_TILE_PAINTED_BZN / TILE_CONTROL_BZN.'
    } else {
        $tileOut = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'tile-texture-proof') -Force).FullName
        $tileArgs = @('-Godot', $Godot, '-Game', $Game, '-PaintedBzn', $paintedBzn, '-ControlBzn', $controlBzn, '-OutDir', $tileOut)
        Invoke-PsScriptStage 'tile-texture-playtest' 'GAME' $tileScript $tileArgs 900000 | Out-Null
    }
} else {
    Add-StageResult 'tile-texture-playtest' 'GAME' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Real BZCC Playtest omitted; pass -IncludeGame, -RequireGame or -Level GAME."
}

# 7. NS25 NATIVE PORTABILITY + NODE V2/SHADER GRAPH LAUNCH WITNESS
if ($runGame) {
    $ns25GameScript = Join-Path $PSScriptRoot 'Test-Ns25NativeGame.ps1'
    if (-not (Test-Path -LiteralPath $ns25GameScript -PathType Leaf)) {
        Add-StageResult 'ns25-native-game' 'GAME' 'BLOCKED' -1 'tools/Test-Ns25NativeGame.ps1' 0 '' 'NS25 native game witness script is missing.'
    } elseif ($bzccVer -ne '2.0.185') {
        Add-StageResult 'ns25-native-game' 'GAME' 'BLOCKED' -1 'tools/Test-Ns25NativeGame.ps1' 0 '' "BZCC 2.0.185 executable missing ($bzccExe, ver=$bzccVer)."
    } elseif (-not (Test-Path -LiteralPath $VrvSource -PathType Container)) {
        Add-StageResult 'ns25-native-game' 'GAME' 'BLOCKED' -1 'tools/Test-Ns25NativeGame.ps1' 0 '' 'VRV source checkout missing for VRV launch.'
    } elseif (-not (Get-Process steam -ErrorAction SilentlyContinue)) {
        Add-StageResult 'ns25-native-game' 'GAME' 'BLOCKED' -1 'tools/Test-Ns25NativeGame.ps1' 0 '' 'Steam is not running.'
    } elseif (Get-Process battlezone2 -ErrorAction SilentlyContinue) {
        $extBz = Get-Process battlezone2 -ErrorAction SilentlyContinue | Select-Object -First 1
        Add-StageResult 'ns25-native-game' 'GAME' 'BLOCKED' -1 'tools/Test-Ns25NativeGame.ps1' 0 '' "External battlezone2.exe session already running (PID $($extBz.Id)); refusing to disturb the user session."
    } else {
        $ns25Out = (New-Item -ItemType Directory -Path (Join-Path $runRoot 'ns25-native-game') -Force).FullName
        $ns25GameArgs = @('-Godot', $Godot, '-Game', $Game, '-VrvSource', $VrvSource, '-OutDir', $ns25Out)
        Invoke-PsScriptStage 'ns25-native-game' 'GAME' $ns25GameScript $ns25GameArgs 600000 | Out-Null
    }
} else {
    Add-StageResult 'ns25-native-game' 'GAME' 'SKIPPED_WITH_REASON' 0 '' 0 '' "Real BZCC Playtest omitted; pass -IncludeGame, -RequireGame or -Level GAME."
}

$verdictInfo = Get-BzmagAcceptanceVerdict -Level $Level -Stages $stages.ToArray() `
    -GameRequested $withGameSlot -GameSlotAcquired $withGameSlot `
    -GpuEffective ([bool]$useGpuEffective) -ArtifactVerified ([bool]$artifact.verified) `
    -GitDirty ([bool]$gitInfo.dirty)
$counts = $verdictInfo.counts
$script:GraphicsSummary = Get-BzmagGraphicsSummary $stages.ToArray() $runRoot
$outcome = Get-BzmagAcceptanceOutcome $verdictInfo -GraphicsReconciliationOk ([bool]$script:GraphicsSummary.screenshotReconciliation.ok)
$verdict = $outcome.verdict

# Structured failure inventory (NS20 Wave C, F85-03): every non-PASS,
# non-skip stage gets a bounded machine-readable record so a compact
# archive can diagnose a failed mandatory verification without the
# original temp directory. Fields: stage, status, exitCode, timeout,
# classification, logSha256, bounded diagnostic excerpt. Classification
# is mechanical from status/reason text, never invented per-stage.
$failureInventory = @()
foreach ($stageEntry in $stages) {
    if ($stageEntry.status -in @('PASS', 'SKIPPED_WITH_REASON')) { continue }
    $classText = [string]$stageEntry.reason
    $classification = if ($stageEntry.status -eq 'TIMEOUT') { 'TIMEOUT' }
        elseif ($classText -match 'OUTPUT_DRAIN_TRUNCATED') { 'OUTPUT_TRUNCATED' }
        elseif ($classText -match 'Missing|not found|No such') { 'MISSING_DEPENDENCY' }
        elseif ($classText -match 'SCRIPT ERROR') { 'SCRIPT_ERROR' }
        elseif ($classText -match 'FAIL') { 'ASSERTION' }
        else { 'OTHER' }
    $excerpt = ($classText -replace '[
]+', ' ')
    if ($excerpt.Length -gt 300) { $excerpt = $excerpt.Substring(0, 300) }
    $failureInventory += [ordered]@{
        stage = $stageEntry.name
        status = $stageEntry.status
        exitCode = $stageEntry.exitCode
        timeout = ($stageEntry.status -eq 'TIMEOUT')
        classification = $classification
        logSha256 = $stageEntry.logSha256
        diagnostic = $excerpt
    }
}

$report = [ordered]@{
    schema = 'bzmag.acceptance-report/2'
    generatedAtUtc = [DateTime]::UtcNow.ToString('o')
    level = $Level
    gpuEnabled = $useGpuEffective
    # NS16 B1 (T-220): switch-as-passed vs enforced mode vs what stages actually
    # executed. gpuEnabled stays the effective bit for report/2 compatibility.
    # NS17 Wave C (T-241): gpuBackedStages means GPU-capable stages that PASSed;
    # capable/skipped/failed are separate lists and screenshot totals reconcile
    # with on-disk PNGs and the interaction-audit report (see
    # Acceptance-Graphics.ps1). A skipped GPU-capable stage is never GPU
    # execution evidence.
    graphics = [ordered]@{
        requested = $gpuRequested
        effective = $useGpuEffective
        gpuCapableStages = @($script:GraphicsSummary.gpuCapableStages)
        gpuBackedStages = @($script:GraphicsSummary.gpuBackedStages)
        gpuSkippedStages = @($script:GraphicsSummary.gpuSkippedStages)
        gpuFailedStages = @($script:GraphicsSummary.gpuFailedStages)
        headlessStages = @($script:GraphicsSummary.headlessStages)
        headlessSkippedStages = @($script:GraphicsSummary.headlessSkippedStages)
        notRunStages = @($script:GraphicsSummary.notRunStages)
        screenshotsPerformed = [int]$script:GraphicsSummary.screenshotsPerformed
        screenshotsSkipped = [int]$script:GraphicsSummary.screenshotsSkipped
        screenshotReconciliation = $script:GraphicsSummary.screenshotReconciliation
        schema = $script:GraphicsSummary.schema
    }
    stageTimeoutMs = $StageTimeoutMs
    invocation = "tools/Test-Acceptance.ps1 -Level $Level$(if ($gpuRequested) { ' -WithGpu' }) -StageTimeoutMs $StageTimeoutMs"
    verdict = $verdict
    exitCode = $outcome.exitCode
    sourceRevision = $gitInfo.head
    gitDirty = $gitInfo.dirty
    gitDirtyCount = $gitInfo.dirtyCount
    dirtyFingerprint = $gitInfo.dirtyFingerprint
    sourceDigest = $srcDigest
    helpersDigest = $helperProv.Digest
    artifact = $artifact
    toolVersions = [ordered]@{
        godot = $godotVer
        powershell = $PSVersionTable.PSVersion.ToString()
        bzcc = $bzccVer
    }
    fixtureHashes = $fixtureHashes
    counts = $counts
    failures = @($failureInventory)
    runRoot = $runRoot
    stages = $stages
    # Readiness is split into the two facts a consumer actually needs: the
    # synthetic gate (stages, tree, GPU, artifact) and the separately requested
    # native witnesses. Routine RELEASE keeps the GAME witnesses opt-in.
    syntheticReadiness = [ordered]@{
        schema = 'bzmag.synthetic-readiness/2'
        # Complete and PASS for the requested level's synthetic inventory. A FAST
        # run satisfies this without being strict RELEASE-ready.
        profileComplete = $verdictInfo.syntheticProfileComplete
        # Adds the RELEASE prerequisites: clean tree, GPU, verified artifact.
        strictReleaseReady = $verdictInfo.strictSyntheticReady
        # Compatibility alias for profileComplete (report/1 consumers).
        ready = $verdictInfo.syntheticProfileComplete
        missingStages = $verdictInfo.missingStages
        skippedRequiredStages = $verdictInfo.skippedRequiredStages
        duplicateStages = $verdictInfo.duplicateStages
        unknownStageNames = $verdictInfo.unknownStageNames
        unexpectedStatuses = $verdictInfo.unexpectedStatuses
        malformedRecords = $verdictInfo.malformedRecords
        missingSkipReasons = $verdictInfo.missingSkipReasons
        structuralDefects = $verdictInfo.structuralDefects
    }
    nativeVerification = $verdictInfo.nativeVerification
    runRecord = [ordered]@{
        verdict = $outcome.runRecordVerdict
        ok = $outcome.runRecordOk
        receiptResult = $outcome.receiptResult
    }
    requiredStages = $verdictInfo.requiredStages
    optionalStages = $verdictInfo.optionalStages
    missingStages = $verdictInfo.missingStages
    verificationPolicy = [ordered]@{
        schema = 'bzmag.verification-policy/1'
        level = $Level
        syntheticOnly = (-not $withGameSlot)
        gameRequested = [bool]$withGameSlot
        gameSlotAcquired = [bool]$withGameSlot
        gameOptIn = [bool]($IncludeGame -or $RequireGame)
        permittedGameSkips = (-not $withGameSlot)
        requireCleanTree = ($Level -eq 'RELEASE')
        requireGpu = ($Level -eq 'RELEASE')
        requireVerifiedArtifact = ($Level -eq 'RELEASE')
    }
}

$finalReportPath = if ($ReportPath) { $ReportPath } else { Join-Path $runRoot 'acceptance-report.json' }
$reportJson = $report | ConvertTo-Json -Depth 6
[IO.File]::WriteAllText($finalReportPath, $reportJson, [Text.Encoding]::UTF8)

$logSummary = @(
    "BZ_MAP_MAG Acceptance Report ($verdict)"
    "Level=$Level GPU=$useGpuEffective GPURequested=$gpuRequested Head=$($gitInfo.head) Dirty=$($gitInfo.dirty) SourceDigest=$srcDigest"
    "Artifact=$($artifact.buildRevision) Pck=$($artifact.pckSha256) Exe=$($artifact.exeSha256) Verified=$($artifact.verified)"
    "Counts: PASS=$($counts.pass) FAIL=$($counts.fail) TIMEOUT=$($counts.timeout) BLOCKED=$($counts.blocked) SKIPPED=$($counts.skipped)"
    "Policy: exit=$($outcome.exitCode) record=$($outcome.runRecordVerdict) receipt=$($outcome.receiptResult) structuralDefects=$($verdictInfo.structuralDefects)"
    "Policy: syntheticProfileComplete=$($verdictInfo.syntheticProfileComplete) strictSyntheticReady=$($verdictInfo.strictSyntheticReady) native=$($verdictInfo.nativeVerification.status)"
    "Policy: missing=[$($verdictInfo.missingStages -join ',')] skippedRequired=[$($verdictInfo.skippedRequiredStages -join ',')] duplicates=[$($verdictInfo.duplicateStages -join ',')] unknown=[$($verdictInfo.unknownStageNames -join ',')] unexpectedStatuses=[$($verdictInfo.unexpectedStatuses -join ',')] missingSkipReasons=[$($verdictInfo.missingSkipReasons -join ',')]"
    "Report: $finalReportPath"
) + @($stages | ForEach-Object { "$($_.status) $($_.name) exit=$($_.exitCode) log=$($_.logPath) sha=$($_.logSha256) $($_.reason)" }) + @(
    # Structural policy failures (missing/duplicate/unknown/unreasoned rows) are
    # counted here too: a NOT_READY report must never print FAILURES: 0.
    "FAILURES: $($outcome.failuresLine)"
)
[IO.File]::WriteAllLines($masterLog, $logSummary, [Text.Encoding]::UTF8)
Complete-BzmagRunRecord $runRecord $masterLog ([bool]$outcome.runRecordOk)
# Finalize the run with a structured evidence receipt so temp cleanup can prove
# ownership and the exact master-log hash without parsing prose (T-92 Wave B).
$receiptResult = $outcome.receiptResult
try { $null = Write-BzmagEvidenceReceipt $repo $runRecord $masterLog $receiptResult } catch { Write-Warning "Evidence receipt was not written: $($_.Exception.Message)" }

Exit-AcceptanceLocks $locks

Write-Output "VERDICT=$verdict EXIT=$($outcome.exitCode) PASS=$($counts.pass) FAIL=$($counts.fail) TIMEOUT=$($counts.timeout) BLOCKED=$($counts.blocked) SKIPPED=$($counts.skipped)"
Write-Output "REPORT=$finalReportPath"
Write-Output "MASTER_LOG=$masterLog SHA256=$($runRecord.log_sha256)"

exit $outcome.exitCode
