[CmdletBinding()]
param()

# Synthetic acceptance-verdict and runner-outcome matrix. No suite stage is
# executed and no game is launched: every case is built from stage records only,
# so the verdict policy, the exit-code mapping and the receipt classification are
# proven independently of the run that consumes them. The receipt section writes
# a real run record and a real evidence receipt into a throwaway directory.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Acceptance-Verdict.ps1')
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')

$script:assertions = 0
function Assert-Verdict([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { throw "FAIL: $Message" }
}

function New-StageRecord([string] $Name, [string] $Status, [string] $Reason = '') {
    if (-not $Reason -and $Status -eq 'SKIPPED_WITH_REASON') { $Reason = 'synthetic profile exclusion' }
    return [pscustomobject]@{ name = $Name; status = $Status; level = 'FAST'; exitCode = 0; reason = $Reason }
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

function Assert-Outcome($Info, [int] $ExitCode, [string] $RecordVerdict, [string] $ReceiptResult) {
    $outcome = Get-BzmagAcceptanceOutcome $Info
    Assert-Verdict ($outcome.exitCode -eq $ExitCode) "Verdict $($Info.verdict) produced exit $($outcome.exitCode), expected $ExitCode."
    Assert-Verdict ($outcome.runRecordVerdict -eq $RecordVerdict) "Verdict $($Info.verdict) produced run record $($outcome.runRecordVerdict), expected $RecordVerdict."
    Assert-Verdict ($outcome.receiptResult -eq $ReceiptResult) "Verdict $($Info.verdict) produced receipt result $($outcome.receiptResult), expected $ReceiptResult."
    Assert-Verdict (($outcome.exitCode -eq 0) -eq ($outcome.runRecordVerdict -eq 'PASS')) 'Exit code and run record completion disagree.'
    return $outcome
}

$groups = Get-BzmagAcceptanceStageGroups
Assert-Verdict (@($groups['FAST']).Count -eq 19) 'FAST stage inventory does not match the runner.'
Assert-Verdict (@($groups['INTEGRATION']).Count -eq 10) 'INTEGRATION stage inventory does not match the runner.'
Assert-Verdict (@($groups['PERFORMANCE']).Count -eq 2) 'PERFORMANCE stage inventory does not match the runner.'
Assert-Verdict (@($groups['GUI']).Count -eq 4) 'GUI stage inventory does not match the runner.'
Assert-Verdict (@($groups['GAME']).Count -eq 2) 'GAME stage inventory does not match the runner.'
Assert-Verdict (@(Get-BzmagAcceptanceRequiredStages -Level RELEASE).Count -eq 35) 'RELEASE must require exactly the 35 synthetic stages.'
Assert-Verdict (@(Get-BzmagAcceptanceKnownStageNames).Count -eq 37) 'The known stage inventory must contain exactly 37 identities.'

# 1. Routine synthetic RELEASE: the two opt-in GAME witnesses are the only skips.
$routine = Solve-Verdict (New-SyntheticStages -Level RELEASE)
Assert-Verdict ($routine.verdict -eq 'READY_FOR_RELEASE') "Routine synthetic RELEASE produced $($routine.verdict), not READY_FOR_RELEASE."
Assert-Verdict ($routine.counts.pass -eq 35 -and $routine.counts.skipped -eq 2) "Routine RELEASE counts are PASS=$($routine.counts.pass) SKIPPED=$($routine.counts.skipped)."
Assert-Verdict ($routine.syntheticReady -eq $true) 'Routine synthetic RELEASE is not synthetically ready.'
Assert-Verdict ($routine.strictSyntheticReady -eq $true) 'Routine synthetic RELEASE is not strictly release ready.'
Assert-Verdict ($routine.nativeVerification.status -eq 'NOT_REQUESTED') 'Routine RELEASE claimed a native verification status.'
Assert-Verdict ($routine.structuralDefects -eq 0) "Routine RELEASE reports $($routine.structuralDefects) structural defects."
$routineOutcome = Assert-Outcome $routine 0 'PASS' 'PASS'
Assert-Verdict ($routineOutcome.failuresLine -eq 0) "Routine RELEASE master log would report FAILURES: $($routineOutcome.failuresLine)."

# 2. Explicitly requested native RELEASE that passes must reach READY_FOR_RELEASE.
#    This is the exact case the old `(-not $RequireGame)` predicate suppressed.
$native = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS') -GameRequested $true
Assert-Verdict ($native.verdict -eq 'READY_FOR_RELEASE') "Explicit native RELEASE produced $($native.verdict), not READY_FOR_RELEASE."
Assert-Verdict ($native.nativeVerification.status -eq 'PASS') 'Explicit native RELEASE did not report native PASS.'
Assert-Verdict ($native.counts.skipped -eq 0) 'Explicit native RELEASE still contains skipped stages.'
Assert-Outcome $native 0 'PASS' 'PASS' | Out-Null

# 3. Requested native witnesses that fail, are missing or are skipped block readiness.
$nativeFail = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS' -Overrides @{ 'game-playtest' = 'FAIL' }) -GameRequested $true
Assert-Verdict ($nativeFail.verdict -eq 'NOT_READY') 'A requested GAME stage FAIL did not block readiness.'
Assert-Verdict ($nativeFail.nativeVerification.status -eq 'FAIL') 'A requested GAME stage FAIL did not report native FAIL.'
$nativeMissing = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS' -Remove @('tile-texture-playtest')) -GameRequested $true
Assert-Verdict ($nativeMissing.verdict -eq 'NOT_READY') 'A missing requested GAME stage did not block readiness.'
Assert-Verdict ($nativeMissing.nativeVerification.status -eq 'FAIL') 'A missing requested GAME stage did not report native FAIL.'
$nativeSkipped = Solve-Verdict (New-SyntheticStages -Level RELEASE) -GameRequested $true
Assert-Verdict ($nativeSkipped.verdict -eq 'NOT_READY') 'Requested native witnesses that were skipped did not block readiness.'
Assert-Verdict ($nativeSkipped.nativeVerification.status -eq 'FAIL') 'Skipped requested witnesses did not report native FAIL.'
$nativeBlocked = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS' -Overrides @{ 'tile-texture-playtest' = 'BLOCKED' }) -GameRequested $true
Assert-Verdict ($nativeBlocked.verdict -eq 'NOT_READY') 'A requested GAME stage BLOCK did not block readiness.'
Assert-Verdict ($nativeBlocked.nativeVerification.status -eq 'FAIL') 'A requested GAME stage BLOCK did not report native FAIL.'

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
Assert-Verdict ($dirty.syntheticReady -eq $true) 'A dirty tree made the synthetic profile incomplete.'
Assert-Verdict ($dirty.strictSyntheticReady -eq $false) 'A dirty tree still claimed strict synthetic readiness.'
Assert-Outcome $dirty 2 'FAIL' 'PASS_PARTIAL' | Out-Null

# 8. GPU and artifact prerequisites stay enforced.
$noGpu = Solve-Verdict (New-SyntheticStages -Level RELEASE) -Gpu $false
Assert-Verdict ($noGpu.verdict -eq 'NOT_READY') 'A RELEASE without GPU enforcement claimed readiness.'
Assert-Verdict ($noGpu.syntheticReady -eq $true) 'Missing GPU enforcement was misreported as a synthetic stage defect.'
Assert-Outcome $noGpu 2 'FAIL' 'NOT_READY' | Out-Null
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
Assert-Verdict ($fast.syntheticProfileComplete -eq $true) 'A complete FAST profile was not reported complete.'
Assert-Verdict ($fast.strictSyntheticReady -eq $false) 'A FAST profile was misreported as strict release ready.'
Assert-Outcome $fast 0 'PASS' 'PASS_PARTIAL' | Out-Null
$integration = Solve-Verdict (New-SyntheticStages -Level INTEGRATION) -Level INTEGRATION
Assert-Verdict ($integration.verdict -eq 'PASS_PARTIAL') "INTEGRATION produced $($integration.verdict), not PASS_PARTIAL."
$gameLevel = Solve-Verdict (New-SyntheticStages -Level GAME) -Level GAME -GameRequested $true
Assert-Verdict ($gameLevel.verdict -eq 'PASS_PARTIAL') "GAME produced $($gameLevel.verdict), not PASS_PARTIAL."
Assert-Verdict ($gameLevel.nativeVerification.status -eq 'PASS') 'GAME level did not report its requested witnesses as PASS.'
Assert-Outcome $gameLevel 0 'PASS' 'PASS_PARTIAL' | Out-Null
$performance = Solve-Verdict (New-SyntheticStages -Level PERFORMANCE) -Level PERFORMANCE
Assert-Verdict ($performance.verdict -eq 'PASS_PARTIAL') "PERFORMANCE produced $($performance.verdict), not PASS_PARTIAL."
$gui = Solve-Verdict (New-SyntheticStages -Level GUI) -Level GUI
Assert-Verdict ($gui.verdict -eq 'PASS_PARTIAL') "GUI produced $($gui.verdict), not PASS_PARTIAL."

# 11. Non-RELEASE incomplete profiles are NOT a partial success (A2).
$emptyFast = Solve-Verdict @() -Level FAST
Assert-Verdict ($emptyFast.verdict -eq 'NOT_READY') "Empty FAST records produced $($emptyFast.verdict), not NOT_READY."
Assert-Outcome $emptyFast 2 'FAIL' 'NOT_READY' | Out-Null
# 19 missing synthetic rows (incl. acceptance-graphics) plus the lost GAME skip inventory = 20 defects.
Assert-Verdict ((Get-BzmagAcceptanceOutcome $emptyFast).failuresLine -eq 20) "An empty FAST report would print FAILURES: $((Get-BzmagAcceptanceOutcome $emptyFast).failuresLine)."
foreach ($case in @(
    @{ Level = 'FAST'; Remove = 'draft-safety' },
    @{ Level = 'FAST'; Remove = 'acceptance-verdict' },
    @{ Level = 'INTEGRATION'; Remove = 'build-integrity' },
    @{ Level = 'PERFORMANCE'; Remove = 'perf-and-ui-battery' },
    @{ Level = 'GUI'; Remove = 'workspace-dock' }
)) {
    $info = Solve-Verdict (New-SyntheticStages -Level $case.Level -Remove @($case.Remove)) -Level $case.Level
    Assert-Verdict ($info.verdict -eq 'NOT_READY') "A $($case.Level) profile missing '$($case.Remove)' produced $($info.verdict)."
    Assert-Outcome $info 2 'FAIL' 'NOT_READY' | Out-Null
}
$fastSkip = Solve-Verdict (New-SyntheticStages -Level FAST -Overrides @{ 'run-hygiene' = 'SKIPPED_WITH_REASON' }) -Level FAST
Assert-Verdict ($fastSkip.verdict -eq 'NOT_READY') 'A skipped required FAST stage produced a partial success.'
$gameMissing = Solve-Verdict (New-SyntheticStages -Level GAME -Remove @('game-playtest')) -Level GAME -GameRequested $true
Assert-Verdict ($gameMissing.verdict -eq 'NOT_READY') 'GAME level with a missing witness produced a partial success.'
Assert-Outcome $gameMissing 2 'FAIL' 'NOT_READY' | Out-Null

# 12. Synthetic and native facts stay separate (A3).
$syntheticPassNativeFail = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS' -Overrides @{ 'game-playtest' = 'FAIL' }) -GameRequested $true
Assert-Verdict ($syntheticPassNativeFail.syntheticProfileComplete -eq $true) 'A native FAIL corrupted the synthetic profile fact.'
Assert-Verdict ($syntheticPassNativeFail.verdict -eq 'NOT_READY') 'Synthetic PASS with native FAIL did not block the requested policy.'
$syntheticPassNativeBlocked = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS' -Overrides @{ 'tile-texture-playtest' = 'BLOCKED' }) -GameRequested $true
Assert-Verdict ($syntheticPassNativeBlocked.syntheticProfileComplete -eq $true) 'A native BLOCK corrupted the synthetic profile fact.'
Assert-Verdict ($syntheticPassNativeBlocked.verdict -eq 'NOT_READY') 'Synthetic PASS with native BLOCKED did not block the requested policy.'
$nativePassSyntheticFail = Solve-Verdict (New-SyntheticStages -Level RELEASE -GameStatus 'PASS' -Overrides @{ 'draft-safety' = 'FAIL' }) -GameRequested $true
Assert-Verdict ($nativePassSyntheticFail.nativeVerification.status -eq 'PASS') 'Native PASS was lost when a synthetic stage failed.'
Assert-Verdict ($nativePassSyntheticFail.verdict -eq 'NOT_READY') 'Synthetic FAIL with native PASS claimed readiness.'
$nativeNotRequested = Solve-Verdict (New-SyntheticStages -Level RELEASE)
Assert-Verdict ($nativeNotRequested.nativeVerification.status -eq 'NOT_REQUESTED') 'Native not requested was misreported.'
Assert-Verdict ($nativeNotRequested.verdict -eq 'READY_FOR_RELEASE') 'A synthetic-only RELEASE was not ready.'
$nativeNotRun = Solve-Verdict (New-SyntheticStages -Level RELEASE) -GameRequested $true
Assert-Verdict ($nativeNotRun.nativeVerification.status -eq 'FAIL') 'Native requested but not executed was misreported as NOT_RUN.'

# 13. Strict stage inventory validates names, records and reasons (A4).
$unknownName = Solve-Verdict ((New-SyntheticStages -Level RELEASE) + @((New-StageRecord 'not-a-stage' 'PASS')))
Assert-Verdict ($unknownName.verdict -eq 'NOT_READY') 'An unknown stage identity did not block readiness.'
Assert-Verdict (@($unknownName.unknownStageNames) -contains 'not-a-stage') 'The unknown stage identity was not reported.'
$emptyName = Solve-Verdict ((New-SyntheticStages -Level RELEASE) + @((New-StageRecord '' 'PASS')))
Assert-Verdict ($emptyName.verdict -eq 'NOT_READY') 'An empty stage name did not block readiness.'
Assert-Verdict (@($emptyName.malformedRecords).Count -ge 1) 'An empty stage name was not reported as malformed.'
$blankStatus = Solve-Verdict ((New-SyntheticStages -Level RELEASE) + @((New-StageRecord 'zz-extra' '')))
Assert-Verdict ($blankStatus.verdict -eq 'NOT_READY') 'A blank stage status did not block readiness.'
$badLevel = New-SyntheticStages -Level RELEASE
$badLevelRec = New-StageRecord 'draft-safety' 'PASS'
$badLevelRec = $badLevelRec.PSObject.Copy()
$badLevelRec.level = 'SOMETHING'
$badLevel = @($badLevel | Where-Object { $_.name -ne 'draft-safety' }) + @($badLevelRec)
$badLevelInfo = Solve-Verdict $badLevel
Assert-Verdict ($badLevelInfo.verdict -eq 'NOT_READY') 'A contradictory stage level did not block readiness.'
$noReasonStages = New-SyntheticStages -Level RELEASE
$noReasonStages = @($noReasonStages | ForEach-Object {
    if ($_.name -eq 'game-playtest') { New-StageRecord 'game-playtest' 'SKIPPED_WITH_REASON' '   ' } else { $_ }
})
$noReason = Solve-Verdict $noReasonStages
Assert-Verdict ($noReason.verdict -eq 'NOT_READY') 'A required skip without a reason did not block readiness.'
Assert-Verdict (@($noReason.missingSkipReasons) -contains 'game-playtest') 'The unreasoned skip was not reported.'
$gameMissingRoutine = Solve-Verdict (New-SyntheticStages -Level RELEASE -Remove @('game-playtest'))
Assert-Verdict ($gameMissingRoutine.verdict -eq 'NOT_READY') 'A routine RELEASE that lost an opt-in GAME skip row claimed readiness.'
Assert-Verdict ($gameMissingRoutine.gameSkipInventoryOk -eq $false) 'The lost GAME skip row was not reported.'

# 14. Runner integration: outcome mapping and receipt classification (A6).
$notReady = Solve-Verdict (New-SyntheticStages -Level RELEASE -Remove @('build-integrity'))
$notReadyOutcome = Assert-Outcome $notReady 2 'FAIL' 'NOT_READY'
Assert-Verdict ($notReadyOutcome.failuresLine -eq 1) "A NOT_READY report would print FAILURES: $($notReadyOutcome.failuresLine), expected 1."
$failed = Solve-Verdict (New-SyntheticStages -Level RELEASE -Overrides @{ 'draft-safety' = 'FAIL' })
$failedOutcome = Assert-Outcome $failed 1 'FAIL' 'NOT_READY'
Assert-Verdict ($failedOutcome.failuresLine -eq 1) 'A stage failure was not counted in the FAILURES line.'

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-verdict-' + [guid]::NewGuid().ToString('N'))
try {
    $workspace = (New-Item -ItemType Directory -Path $tempRoot -Force).FullName
    $runDir = (New-Item -ItemType Directory -Path (Join-Path $workspace 'bzmag-accept-verdict') -Force).FullName
    $logPath = Join-Path $runDir 'godot.log'
    [IO.File]::WriteAllText($logPath, "BZ_MAP_MAG Acceptance Report (synthetic)`r`nFAILURES: 0`r`n", [Text.Encoding]::UTF8)

    $record = New-BzmagRunRecord $workspace $runDir $null
    Complete-BzmagRunRecord $record $logPath ([bool]$routineOutcome.runRecordOk)
    $receipt = Write-BzmagEvidenceReceipt $workspace $record $logPath $routineOutcome.receiptResult
    Assert-Verdict ($null -ne $receipt) 'A successful RELEASE simulation produced no evidence receipt.'
    Assert-Verdict ($record.verdict -eq 'PASS') "A successful RELEASE simulation recorded run verdict $($record.verdict)."
    Assert-Verdict ($receipt.result -eq 'PASS') "A successful RELEASE simulation produced receipt result $($receipt.result)."
    Assert-Verdict ($receipt.ownership.verdict -eq 'PASS') 'The receipt ownership verdict disagrees with the run record.'

    $failDir = (New-Item -ItemType Directory -Path (Join-Path $workspace 'bzmag-accept-verdictfail') -Force).FullName
    $failLog = Join-Path $failDir 'godot.log'
    [IO.File]::WriteAllText($failLog, "BZ_MAP_MAG Acceptance Report (synthetic)`r`nFAILURES: 1`r`n", [Text.Encoding]::UTF8)
    $failRecord = New-BzmagRunRecord $workspace $failDir $null
    Complete-BzmagRunRecord $failRecord $failLog ([bool]$notReadyOutcome.runRecordOk)
    $failReceipt = Write-BzmagEvidenceReceipt $workspace $failRecord $failLog $notReadyOutcome.receiptResult
    Assert-Verdict ($failRecord.verdict -eq 'FAIL') "An incomplete RELEASE simulation recorded run verdict $($failRecord.verdict)."
    Assert-Verdict ($null -ne $failReceipt -and $failReceipt.result -eq 'NOT_READY') 'An incomplete RELEASE receipt did not record NOT_READY.'
    Assert-Verdict ($failReceipt.ownership.verdict -eq 'FAIL') 'The incomplete receipt ownership verdict disagrees with the run record.'
} finally {
    if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
}

# 15. Runner tail wiring: the runner must consume the single outcome mapping and
#     must not keep an independent readiness or exit-code calculation (A1/A5).
$runnerText = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Test-Acceptance.ps1') -Raw
Assert-Verdict ($runnerText -match 'Acceptance-Verdict\.ps1') 'The runner does not load the verdict policy.'
Assert-Verdict ($runnerText -match 'Get-BzmagAcceptanceVerdict') 'The runner does not call the verdict policy.'
Assert-Verdict ($runnerText -match '\$outcome = Get-BzmagAcceptanceOutcome \$verdictInfo') 'The runner does not derive its outcome from the single mapping.'
Assert-Verdict ($runnerText -notmatch '\$releaseReady') 'The runner still references the out-of-scope $releaseReady variable.'
Assert-Verdict ($runnerText -match 'Complete-BzmagRunRecord \$runRecord \$masterLog \(\[bool\]\$outcome\.runRecordOk\)') 'The run record is not completed from the outcome mapping.'
Assert-Verdict ($runnerText -match '\$receiptResult = \$outcome\.receiptResult') 'The evidence receipt does not use the outcome mapping.'
Assert-Verdict ($runnerText -match '"FAILURES: \$\(\$outcome\.failuresLine\)"') 'The master-log FAILURES line does not include structural policy defects.'
Assert-Verdict ($runnerText -match 'exit \$outcome\.exitCode') 'The runner does not exit through the outcome mapping.'
Assert-Verdict (([regex]::Matches($runnerText, '(?m)^\s*exit\s+\d')).Count -eq 0) 'The runner still contains a hard-coded process exit code.'
Assert-Verdict ($runnerText -match 'verdict = \$verdict\s*\r?\n\s*exitCode = \$outcome\.exitCode') 'The JSON report does not carry the outcome exit code next to the verdict.'

Write-Output "PASS: acceptance verdict matrix ($($script:assertions) assertions: routine, native opt-in, required skip, missing stage, duplicate identity, dirty tree, GPU/artifact, fatal statuses, partial levels, incomplete non-RELEASE profiles, synthetic/native separation, strict inventory, runner outcome and receipt classification, runner tail wiring)"
Write-Output 'FAILURES: 0'
