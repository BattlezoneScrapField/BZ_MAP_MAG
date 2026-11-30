[CmdletBinding()]
param()

# Synthetic acceptance-verdict matrix. No suite stage is executed and no game
# is launched: every case is built from stage records only, so the RELEASE
# predicate is proven independently of the run that consumes it.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Acceptance-Verdict.ps1')

function Assert-Verdict([bool] $Condition, [string] $Message) {
    if (-not $Condition) { throw "FAIL: $Message" }
}

function New-StageRecord([string] $Name, [string] $Status) {
    return [pscustomobject]@{ name = $Name; status = $Status; level = 'FAST'; exitCode = 0 }
}

function New-SyntheticStages {
    param(
        [string] $Level = 'RELEASE',
        [string] $GameStatus = 'SKIPPED_WITH_REASON',
        [hashtable] $Overrides = @{},
        [string[]] $Remove = @(),
        [string[]] $Duplicate = @()
    )
    $groups = Get-BzmagAcceptanceStageGroups
    $levelGroups = @{
        FAST = @('FAST')
        INTEGRATION = @('FAST', 'INTEGRATION')
        GUI = @('FAST', 'INTEGRATION', 'PERFORMANCE', 'GUI')
        PERFORMANCE = @('PERFORMANCE', 'GUI')
        GAME = @()
        RELEASE = @('FAST', 'INTEGRATION', 'PERFORMANCE', 'GUI')
    }
    $running = @($levelGroups[$Level])
    $records = New-Object System.Collections.Generic.List[object]
    foreach ($group in 'FAST', 'INTEGRATION', 'PERFORMANCE', 'GUI') {
        $status = if ($running -contains $group) { 'PASS' } else { 'SKIPPED_WITH_REASON' }
        foreach ($name in $groups[$group]) {
            if ($Remove -contains $name) { continue }
            $value = if ($Overrides.ContainsKey($name)) { [string]$Overrides[$name] } else { $status }
            $records.Add((New-StageRecord $name $value))
        }
    }
    foreach ($name in $groups['GAME']) {
        if ($Remove -contains $name) { continue }
        $value = if ($Overrides.ContainsKey($name)) { [string]$Overrides[$name] }
            elseif ($Level -eq 'GAME') { 'PASS' }
            else { $GameStatus }
        $records.Add((New-StageRecord $name $value))
    }
    foreach ($name in $Duplicate) {
        $records.Add((New-StageRecord $name 'PASS'))
    }
    return $records.ToArray()
}

function Solve-Verdict {
    param(
        [object[]] $Stages,
        [string] $Level = 'RELEASE',
        [bool] $GameRequested = $false,
        [bool] $Gpu = $true,
        [bool] $Artifact = $true,
        [bool] $Dirty = $false
    )
    return Get-BzmagAcceptanceVerdict -Level $Level -Stages $Stages `
        -GameRequested $GameRequested -GameSlotAcquired $GameRequested `
        -GpuEffective $Gpu -ArtifactVerified $Artifact -GitDirty $Dirty
}

$groups = Get-BzmagAcceptanceStageGroups
Assert-Verdict (@($groups['FAST']).Count -eq 14) 'FAST stage inventory does not match the runner.'
Assert-Verdict (@($groups['INTEGRATION']).Count -eq 10) 'INTEGRATION stage inventory does not match the runner.'
Assert-Verdict (@($groups['PERFORMANCE']).Count -eq 1) 'PERFORMANCE stage inventory does not match the runner.'
Assert-Verdict (@($groups['GUI']).Count -eq 3) 'GUI stage inventory does not match the runner.'
Assert-Verdict (@($groups['GAME']).Count -eq 2) 'GAME stage inventory does not match the runner.'
Assert-Verdict (@(Get-BzmagAcceptanceRequiredStages -Level RELEASE).Count -eq 28) 'RELEASE must require exactly the 28 synthetic stages.'

# 1. Routine synthetic RELEASE: the two opt-in GAME witnesses are the only skips.
$routine = Solve-Verdict (New-SyntheticStages -Level RELEASE)
Assert-Verdict ($routine.verdict -eq 'READY_FOR_RELEASE') "Routine synthetic RELEASE produced $($routine.verdict), not READY_FOR_RELEASE."
Assert-Verdict ($routine.counts.pass -eq 28 -and $routine.counts.skipped -eq 2) "Routine RELEASE counts are PASS=$($routine.counts.pass) SKIPPED=$($routine.counts.skipped)."
Assert-Verdict ($routine.syntheticReady -eq $true) 'Routine synthetic RELEASE is not synthetically ready.'
Assert-Verdict ($routine.nativeVerification.status -eq 'NOT_REQUESTED') 'Routine RELEASE claimed a native verification status.'

# 2. Explicitly requested native RELEASE that passes must reach READY_FOR_RELEASE.
#    This is the exact case the old `(-not $RequireGame)` predicate suppressed.
$native = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS') -GameRequested $true
Assert-Verdict ($native.verdict -eq 'READY_FOR_RELEASE') "Explicit native RELEASE produced $($native.verdict), not READY_FOR_RELEASE."
Assert-Verdict ($native.nativeVerification.status -eq 'PASS') 'Explicit native RELEASE did not report native PASS.'
Assert-Verdict ($native.counts.skipped -eq 0) 'Explicit native RELEASE still contains skipped stages.'

# 3. Requested native witnesses that fail or are missing block readiness.
$nativeFail = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS' -Overrides @{ 'game-playtest' = 'FAIL' }) -GameRequested $true
Assert-Verdict ($nativeFail.verdict -eq 'NOT_READY') 'A requested GAME stage FAIL did not block readiness.'
Assert-Verdict ($nativeFail.nativeVerification.status -eq 'FAIL') 'A requested GAME stage FAIL did not report native FAIL.'
$nativeMissing = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS' -Remove @('tile-texture-playtest')) -GameRequested $true
Assert-Verdict ($nativeMissing.verdict -eq 'NOT_READY') 'A missing requested GAME stage did not block readiness.'
Assert-Verdict ($nativeMissing.nativeVerification.status -eq 'FAIL') 'A missing requested GAME stage did not report native FAIL.'
$nativeSkipped = Solve-Verdict (New-SyntheticStages -Level RELEASE) -GameRequested $true
Assert-Verdict ($nativeSkipped.verdict -eq 'NOT_READY') 'Requested native witnesses that were skipped did not block readiness.'
Assert-Verdict ($nativeSkipped.nativeVerification.status -eq 'NOT_RUN') 'Skipped requested witnesses did not report NOT_RUN.'

# 4. A required non-game skip is never permitted by the RELEASE gate.
$requiredSkip = Solve-Verdict (New-SyntheticStages -Level RELEASE -Overrides @{ 'run-hygiene' = 'SKIPPED_WITH_REASON' })
Assert-Verdict ($requiredSkip.verdict -eq 'NOT_READY') 'A skipped required non-game stage did not block readiness.'
Assert-Verdict (@($requiredSkip.skippedRequiredStages) -contains 'run-hygiene') 'The skipped required stage was not reported.'

# 5. A missing mandatory stage blocks readiness.
$missing = Solve-Verdict (New-SyntheticStages -Level RELEASE -Remove @('build-integrity'))
Assert-Verdict ($missing.verdict -eq 'NOT_READY') 'A missing mandatory stage did not block readiness.'
Assert-Verdict (@($missing.missingStages) -contains 'build-integrity') 'The missing stage was not reported.'

# 6. Duplicate stage identities cannot create a misleading success.
$duplicate = Solve-Verdict (New-SyntheticStages -Level RELEASE -Duplicate @('draft-safety'))
Assert-Verdict ($duplicate.verdict -eq 'NOT_READY') 'A duplicate stage identity did not block readiness.'
Assert-Verdict (@($duplicate.duplicateStages) -contains 'draft-safety') 'The duplicate identity was not reported.'

# 7. Dirty tree degrades a complete run to PASS_PARTIAL but not to READY.
$dirty = Solve-Verdict (New-SyntheticStages -Level RELEASE) -Dirty $true
Assert-Verdict ($dirty.verdict -eq 'PASS_PARTIAL') "A dirty tree produced $($dirty.verdict), not PASS_PARTIAL."

# 8. GPU and artifact prerequisites stay enforced.
$noGpu = Solve-Verdict (New-SyntheticStages -Level RELEASE) -Gpu $false
Assert-Verdict ($noGpu.verdict -eq 'NOT_READY') 'A RELEASE without GPU enforcement claimed readiness.'
$noArtifact = Solve-Verdict (New-SyntheticStages -Level RELEASE) -Artifact $false
Assert-Verdict ($noArtifact.verdict -eq 'NOT_READY') 'A RELEASE with an unverified artifact claimed readiness.'

# 9. FAIL, TIMEOUT, BLOCKED and unknown statuses are fatal.
foreach ($fatalStatus in 'FAIL', 'TIMEOUT', 'BLOCKED') {
    $fatal = Solve-Verdict (New-SyntheticStages -Level RELEASE -Overrides @{ 'env-and-mission' = $fatalStatus })
    Assert-Verdict ($fatal.verdict -eq 'NOT_READY') "A $fatalStatus stage did not block readiness."
}
$unknown = Solve-Verdict (New-SyntheticStages -Level RELEASE -Overrides @{ 'draft-safety' = 'READY' })
Assert-Verdict ($unknown.verdict -eq 'NOT_READY') 'An unknown stage status did not block readiness.'
Assert-Verdict (@($unknown.unexpectedStatuses) -contains 'draft-safety:READY') 'The unknown stage status was not reported.'

# 10. Non-RELEASE levels keep their partial-verdict semantics.
$fast = Solve-Verdict (New-SyntheticStages -Level FAST) -Level FAST
Assert-Verdict ($fast.verdict -eq 'PASS_PARTIAL') "FAST produced $($fast.verdict), not PASS_PARTIAL."
$integration = Solve-Verdict (New-SyntheticStages -Level INTEGRATION) -Level INTEGRATION
Assert-Verdict ($integration.verdict -eq 'PASS_PARTIAL') "INTEGRATION produced $($integration.verdict), not PASS_PARTIAL."
$gameLevel = Solve-Verdict (New-SyntheticStages -Level GAME) -Level GAME -GameRequested $true
Assert-Verdict ($gameLevel.verdict -eq 'PASS_PARTIAL') "GAME produced $($gameLevel.verdict), not PASS_PARTIAL."
Assert-Verdict ($gameLevel.nativeVerification.status -eq 'PASS') 'GAME level did not report its requested witnesses as PASS.'

Write-Output "PASS: acceptance verdict matrix (routine, native opt-in, required skip, missing stage, duplicate identity, dirty tree, GPU/artifact, fatal statuses, partial levels)"
Write-Output 'FAILURES: 0'
