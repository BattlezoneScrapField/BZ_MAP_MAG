# Acceptance verdict policy for tools/Test-Acceptance.ps1.
#
# The verdict is a deterministic function of the stage records, the selected
# level, the requested verification policy and the release prerequisites. It
# lives outside the runner so tools/Test-AcceptanceVerdict.ps1 can exercise the
# complete matrix with synthetic stage records and no game launch. The runner
# remains the only place that produces real stage records, and the only place
# that consumes Get-BzmagAcceptanceOutcome: exit code, run record and evidence
# receipt all come from that one mapping, so a READY verdict cannot coexist with
# a failing exit code or a FAIL run record.

function Get-BzmagAcceptanceStageGroups {
    return [ordered]@{
        FAST = @(
            'acceptance-verdict'
            'acceptance-graphics'
            'bzn-layouts'
            'autosave-store'
            'autosave-cadence'
            'autosave-cross-process'
            'draft-safety'
            'shader-draft-safety'
            'ns25-architecture'
            'mask-continuity'
            't80-texture-thumb-cache'
            't80-close-guard'
            't81-focus-loss'
            't81-open-cancel'
            't81-asset-truth'
            'external-change'
            'conflict-recovery'
            'semantic-merge'
            'merge-ui'
            'object-merge'
            'decoder-fuzz'
            'playtest-assets'
            'run-hygiene'
            'launch-route'
        )
        INTEGRATION = @(
            'terrain-workflow'
            'node-graph-v2'
            'ns25-export'
            'camera-views'
            'compatibility-truth'
            'object-authoring'
            'env-and-mission'
            't80-wire-static-geometry'
            't81-wire-progressive'
            't82-view-mode-rebuild'
            'object-gestures'
            't80-dock-persistence'
            'build-integrity'
        )
        PERFORMANCE = @('perf-and-ui-battery', 'gpu-merge-metrics', 'stall-calibration', 'ns25-edit-cost')
        GUI = @('workspace-dock', 'beginner-journey', 'gui-journey', 't80-ui-and-ux', 't82-dock-matrix', 'ns25-desktop-ux', 'interaction-audit', 'stranger-eyes')
        GAME = @('game-playtest', 'tile-texture-playtest', 'ns25-native-game')
    }
}

function Get-BzmagAcceptanceRequiredStages {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('FAST', 'INTEGRATION', 'GUI', 'PERFORMANCE', 'GAME', 'RELEASE')]
        [string] $Level
    )
    $groups = Get-BzmagAcceptanceStageGroups
    $fast = @($groups['FAST'])
    $integration = @($groups['INTEGRATION'])
    $performance = @($groups['PERFORMANCE'])
    $gui = @($groups['GUI'])
    # GAME level runs only the opt-in witnesses; every synthetic group is a
    # reason-coded skip and therefore not required. RELEASE requires every
    # non-game group; the two GAME witnesses stay optional unless requested.
    switch ($Level) {
        'FAST' { return $fast }
        'INTEGRATION' { return @($fast + $integration) }
        'GUI' { return @($fast + $integration + $performance + $gui) }
        'PERFORMANCE' { return @($performance + $gui) }
        'GAME' { return @() }
        'RELEASE' { return @($fast + $integration + $performance + $gui) }
    }
    throw "Unhandled acceptance level '$Level'."
}

function Get-BzmagAcceptanceKnownStageNames {
    $groups = Get-BzmagAcceptanceStageGroups
    $names = @()
    foreach ($group in 'FAST', 'INTEGRATION', 'PERFORMANCE', 'GUI', 'GAME') { $names += @($groups[$group]) }
    return $names
}

function Get-BzmagAcceptanceVerdict {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('FAST', 'INTEGRATION', 'GUI', 'PERFORMANCE', 'GAME', 'RELEASE')]
        [string] $Level,
        [object[]] $Stages = @(),
        [bool] $GameRequested = $false,
        [bool] $GameSlotAcquired = $false,
        [bool] $GpuEffective = $false,
        [bool] $ArtifactVerified = $false,
        [bool] $GitDirty = $false
    )

    $groups = Get-BzmagAcceptanceStageGroups
    $gameNames = @($groups['GAME'])
    $knownNames = @(Get-BzmagAcceptanceKnownStageNames)
    $knownLevels = @('FAST', 'INTEGRATION', 'GUI', 'PERFORMANCE', 'GAME', 'RELEASE')
    $strict = ($Level -eq 'RELEASE')

    # The synthetic required list never contains a GAME witness: native
    # verification is a separate fact that cannot make a synthetic stage missing.
    $required = @(Get-BzmagAcceptanceRequiredStages -Level $Level)
    $requiredNative = if ($GameRequested) { $gameNames } else { @() }

    # Index by stage identity. A repeated name makes the record ambiguous, so it
    # blocks readiness instead of letting one PASS mask a conflicting sibling.
    $byName = @{}
    $duplicates = New-Object System.Collections.Generic.List[string]
    $malformed = New-Object System.Collections.Generic.List[string]
    $unknownNames = New-Object System.Collections.Generic.List[string]
    foreach ($stage in @($Stages)) {
        $name = [string]$stage.name
        $status = [string]$stage.status
        $stageLevel = [string]$stage.level
        if ([string]::IsNullOrWhiteSpace($name)) {
            $malformed.Add(('{0}:empty-name' -f $status))
            continue
        }
        if ([string]::IsNullOrWhiteSpace($status)) { $malformed.Add(('{0}:empty-status' -f $name)) }
        if ($stageLevel -and ($knownLevels -notcontains $stageLevel)) { $malformed.Add(('{0}:invalid-level={1}' -f $name, $stageLevel)) }
        if ($knownNames -notcontains $name) { $unknownNames.Add($name) }
        if ($byName.ContainsKey($name)) {
            if (-not $duplicates.Contains($name)) { $duplicates.Add($name) }
        } else {
            $byName[$name] = New-Object System.Collections.Generic.List[object]
        }
        $byName[$name].Add($stage)
    }

    $counts = [ordered]@{
        pass = @($Stages | Where-Object { [string]$_.status -eq 'PASS' }).Count
        fail = @($Stages | Where-Object { [string]$_.status -eq 'FAIL' }).Count
        timeout = @($Stages | Where-Object { [string]$_.status -eq 'TIMEOUT' }).Count
        blocked = @($Stages | Where-Object { [string]$_.status -eq 'BLOCKED' }).Count
        skipped = @($Stages | Where-Object { [string]$_.status -eq 'SKIPPED_WITH_REASON' }).Count
    }

    $knownStatuses = @('PASS', 'FAIL', 'TIMEOUT', 'BLOCKED', 'SKIPPED_WITH_REASON')
    $unexpected = @($Stages |
        Where-Object { $_.name -and $knownStatuses -notcontains [string]$_.status } |
        ForEach-Object { '{0}:{1}' -f $_.name, $_.status })

    # A skip is permitted only when it carries the reason that makes it a
    # deliberate profile exclusion; an unreasoned skip is an incomplete report.
    $missingSkipReasons = @($Stages |
        Where-Object { ([string]$_.status -eq 'SKIPPED_WITH_REASON') -and [string]::IsNullOrWhiteSpace([string]$_.reason) } |
        ForEach-Object { [string]$_.name })

    # Synthetic facts are computed over the non-GAME records only: a native
    # witness failure must not corrupt the synthetic profile, and a synthetic
    # failure must not be hidden by a native PASS.
    $syntheticRecords = @($Stages | Where-Object { $gameNames -notcontains [string]$_.name })
    $syntheticDuplicates = @($duplicates | Where-Object { $gameNames -notcontains $_ })
    $syntheticUnexpected = @($unexpected | Where-Object { $gameNames -notcontains ([string]$_ -replace ':.*$', '') })
    $syntheticFatal = (@($syntheticRecords | Where-Object { [string]$_.status -in @('FAIL', 'TIMEOUT', 'BLOCKED') }).Count -gt 0) -or
        ($syntheticUnexpected.Count -gt 0) -or ($syntheticDuplicates.Count -gt 0) -or
        ($malformed.Count -gt 0) -or ($unknownNames.Count -gt 0) -or ($missingSkipReasons.Count -gt 0)

    $missing = @($required | Where-Object { -not $byName.ContainsKey([string]$_) })

    $skippedRequired = New-Object System.Collections.Generic.List[string]
    foreach ($name in $required) {
        if (-not $byName.ContainsKey([string]$name)) { continue }
        $found = @($byName[[string]$name] | Where-Object { [string]$_.status -eq 'SKIPPED_WITH_REASON' })
        if ($found.Count -gt 0) { $skippedRequired.Add([string]$name) }
    }

    $gameStatuses = [ordered]@{}
    foreach ($name in $gameNames) {
        if (-not $byName.ContainsKey($name)) {
            $gameStatuses[$name] = 'MISSING'
        } else {
            $statuses = @($byName[$name] | ForEach-Object { [string]$_.status })
            $gameStatuses[$name] = if ($statuses.Count -eq 1) { $statuses[0] } else { ($statuses -join '+') }
        }
    }

    $nativeStatus = 'NOT_REQUESTED'
    if ($GameRequested) {
        $bad = @($gameNames | Where-Object { $gameStatuses[$_] -in @('MISSING', 'FAIL', 'TIMEOUT', 'BLOCKED', 'SKIPPED_WITH_REASON') })
        $passed = @($gameNames | Where-Object { $gameStatuses[$_] -eq 'PASS' })
        if ($bad.Count -gt 0) { $nativeStatus = 'FAIL' }
        elseif ($passed.Count -eq $gameNames.Count) { $nativeStatus = 'PASS' }
        else { $nativeStatus = 'NOT_RUN' }
    }

    # In a routine synthetic profile the two opt-in witnesses must be present as
    # reason-coded skips: a MISSING row means the report lost the record, which is
    # an incomplete inventory rather than a permitted exclusion.
    $gameSkipInventoryOk = $true
    if (-not $GameRequested) {
        foreach ($name in $gameNames) {
            if ($gameStatuses[$name] -ne 'SKIPPED_WITH_REASON') { $gameSkipInventoryOk = $false }
        }
    }

    $fatal = $syntheticFatal -or
        ($counts.fail -gt 0) -or ($counts.timeout -gt 0) -or ($counts.blocked -gt 0) -or
        ($unexpected.Count -gt 0) -or ($duplicates.Count -gt 0) -or ($malformed.Count -gt 0) -or
        ($unknownNames.Count -gt 0)

    $structuralDefects = $missing.Count + $skippedRequired.Count + $duplicates.Count +
        $unexpected.Count + $malformed.Count + $unknownNames.Count + $missingSkipReasons.Count
    if (-not $gameSkipInventoryOk) { $structuralDefects++ }

    # syntheticProfileComplete: every mandatory synthetic identity of the
    # requested level is present exactly once and PASS, the inventory has no
    # unknown/malformed/duplicate/unauthorized rows. It says nothing about the
    # tree, the GPU, the artifact or the native witnesses.
    $syntheticProfileComplete = (-not $syntheticFatal) -and
        ($missing.Count -eq 0) -and
        ($skippedRequired.Count -eq 0) -and
        $gameSkipInventoryOk

    # strictSyntheticReady adds the RELEASE-only prerequisites: the strict
    # inventory, a clean tree, GPU enforcement and a verified artifact identity.
    $strictSyntheticReady = $strict -and $syntheticProfileComplete -and (-not $GitDirty) -and $GpuEffective -and $ArtifactVerified

    $nativeRequestedSatisfied = (-not $GameRequested) -or ($nativeStatus -eq 'PASS')
    $requestedPolicySatisfied = $syntheticProfileComplete -and $nativeRequestedSatisfied -and
        ((-not $strict) -or ($strictSyntheticReady))

    $verdict = 'PASS'
    if ($fatal -or (-not $syntheticProfileComplete) -or (-not $nativeRequestedSatisfied)) {
        # Fatal stage results, an incomplete synthetic profile (missing /
        # duplicated / unknown / unreasoned skip) or requested native witnesses
        # that did not all pass are never a partial success.
        $verdict = 'NOT_READY'
    } elseif ($strict) {
        # Only the clean-tree prerequisite degrades a complete RELEASE run to
        # PASS_PARTIAL; a missing GPU or artifact prerequisite is NOT_READY.
        if ($strictSyntheticReady) {
            $verdict = 'READY_FOR_RELEASE'
        } else {
            $verdict = if ($GitDirty -and $GpuEffective -and $ArtifactVerified) { 'PASS_PARTIAL' } else { 'NOT_READY' }
        }
    } elseif (($counts.skipped -gt 0) -or $GitDirty) {
        $verdict = 'PASS_PARTIAL'
    }

    return [ordered]@{
        schema = 'bzmag.acceptance-verdict/2'
        verdict = $verdict
        counts = $counts
        requiredStages = @($required)
        optionalStages = @($gameNames | Where-Object { $required -notcontains $_ })
        requiredNativeStages = @($requiredNative)
        missingStages = @($missing)
        skippedRequiredStages = $skippedRequired.ToArray()
        duplicateStages = $duplicates.ToArray()
        unknownStageNames = $unknownNames.ToArray()
        unexpectedStatuses = @($unexpected)
        malformedRecords = $malformed.ToArray()
        missingSkipReasons = @($missingSkipReasons)
        gameSkipInventoryOk = [bool]$gameSkipInventoryOk
        structuralDefects = [int]$structuralDefects
        # Compatibility alias: the requested level's synthetic inventory is
        # complete and PASS. It is NOT strict release readiness; consumers that
        # gate a release must read strictSyntheticReady / syntheticReadiness.strictReleaseReady.
        syntheticReady = [bool]$syntheticProfileComplete
        syntheticProfileComplete = [bool]$syntheticProfileComplete
        strictSyntheticReady = [bool]$strictSyntheticReady
        requestedPolicySatisfied = [bool]$requestedPolicySatisfied
        nativeVerification = [ordered]@{
            requested = [bool]$GameRequested
            status = $nativeStatus
            stages = $gameStatuses
        }
        gameRequested = [bool]$GameRequested
        gameSlotAcquired = [bool]$GameSlotAcquired
        strictReleaseGate = [bool]$strict
    }
}

# One authoritative mapping from the verdict to every consumer: process exit
# code, run-record completion, evidence-receipt result and the master-log
# FAILURES line. The runner calls this once; the oracle calls it for every
# synthetic matrix case, so a READY verdict with a non-zero exit cannot return.
function Get-BzmagAcceptanceOutcome {
    param(
        [Parameter(Mandatory = $true)] $VerdictInfo,
        # NS17 Wave C (T-241): screenshot reconciliation failure is a fatal
        # evidence defect - a report whose PNG totals disagree is NOT_READY
        # with a failing exit code, never a green PASS over broken counts.
        $GraphicsReconciliationOk = $true
    )

    $verdict = [string]$VerdictInfo.verdict
    $fatalCount = [int]$VerdictInfo.counts.fail + [int]$VerdictInfo.counts.blocked + [int]$VerdictInfo.counts.timeout
    $strict = [bool]$VerdictInfo.strictReleaseGate
    $reconDefects = if ($GraphicsReconciliationOk) { 0 } else { 1 }
    if ($reconDefects -gt 0 -and $verdict -eq 'READY_FOR_RELEASE') { $verdict = 'NOT_READY' }

    $exitCode = if ($fatalCount -gt 0 -or $reconDefects -gt 0) { 1 }
        elseif ($strict -and $verdict -ne 'READY_FOR_RELEASE') { 2 }
        elseif ($verdict -eq 'NOT_READY') { 2 }
        else { 0 }

    $ok = ($exitCode -eq 0)
    $receiptResult = if ($verdict -eq 'READY_FOR_RELEASE') { 'PASS' } else { $verdict }
    $receiptAllowed = $verdict -in @('READY_FOR_RELEASE', 'PASS', 'PASS_PARTIAL', 'NOT_READY')

    return [ordered]@{
        verdict = $verdict
        exitCode = [int]$exitCode
        runRecordOk = [bool]$ok
        runRecordVerdict = $(if ($ok) { 'PASS' } else { 'FAIL' })
        receiptResult = $receiptResult
        receiptAllowed = [bool]$receiptAllowed
        failuresLine = [int]($fatalCount + [int]$VerdictInfo.structuralDefects + $reconDefects)
    }
}
