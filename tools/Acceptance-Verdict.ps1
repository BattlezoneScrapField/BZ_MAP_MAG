# Acceptance verdict policy for tools/Test-Acceptance.ps1.
#
# The verdict is a deterministic function of the stage records, the selected
# level, the requested verification policy and the release prerequisites. It
# lives outside the runner so tools/Test-AcceptanceVerdict.ps1 can exercise the
# complete matrix with synthetic stage records and no game launch. The runner
# remains the only place that produces real stage records.

function Get-BzmagAcceptanceStageGroups {
    return [ordered]@{
        FAST = @(
            'acceptance-verdict'
            'bzn-layouts'
            'autosave-store'
            'draft-safety'
            'mask-continuity'
            't80-texture-thumb-cache'
            't80-close-guard'
            't81-focus-loss'
            't81-open-cancel'
            't81-asset-truth'
            'external-change'
            'conflict-recovery'
            'playtest-assets'
            'run-hygiene'
        )
        INTEGRATION = @(
            'terrain-workflow'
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
        PERFORMANCE = @('perf-and-ui-battery')
        GUI = @('workspace-dock', 't80-ui-and-ux', 't82-dock-matrix')
        GAME = @('game-playtest', 'tile-texture-playtest')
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
    $strict = ($Level -eq 'RELEASE')
    $required = @(Get-BzmagAcceptanceRequiredStages -Level $Level)
    if ($GameRequested -and $strict) {
        $required = @($required + $gameNames)
    }

    # Index by stage identity. A repeated name makes the record ambiguous, so it
    # blocks readiness instead of letting one PASS mask a conflicting sibling.
    $byName = @{}
    $duplicates = New-Object System.Collections.Generic.List[string]
    foreach ($stage in @($Stages)) {
        $name = [string]$stage.name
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
        Where-Object { $knownStatuses -notcontains [string]$_.status } |
        ForEach-Object { '{0}:{1}' -f $_.name, $_.status })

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
        $bad = @($gameNames | Where-Object { $gameStatuses[$_] -in @('MISSING', 'FAIL', 'TIMEOUT', 'BLOCKED') })
        $passed = @($gameNames | Where-Object { $gameStatuses[$_] -eq 'PASS' })
        if ($bad.Count -gt 0) { $nativeStatus = 'FAIL' }
        elseif ($passed.Count -eq $gameNames.Count) { $nativeStatus = 'PASS' }
        else { $nativeStatus = 'NOT_RUN' }
    }

    $fatal = ($counts.fail -gt 0) -or ($counts.timeout -gt 0) -or ($counts.blocked -gt 0) -or
        ($unexpected.Count -gt 0) -or ($duplicates.Count -gt 0)

    # Synthetic readiness never looks at the opt-in GAME witnesses. It also
    # never treats an unexpected skip as a pass: every required non-game stage
    # must be present with PASS. Clean tree, GPU and a verified artifact are
    # strict-RELEASE prerequisites only; INTEGRATION/FAST runs record their own
    # partial verdicts without them.
    $syntheticReady = (-not $fatal) -and
        ($missing.Count -eq 0) -and
        ($skippedRequired.Count -eq 0)
    if ($strict) {
        $syntheticReady = $syntheticReady -and (-not $GitDirty) -and $GpuEffective -and $ArtifactVerified
    }
    $releaseReady = $strict -and $syntheticReady -and ((-not $GameRequested) -or ($nativeStatus -eq 'PASS'))

    $verdict = 'PASS'
    if ($fatal) {
        $verdict = 'NOT_READY'
    } elseif ($releaseReady) {
        $verdict = 'READY_FOR_RELEASE'
    } elseif ($strict) {
        # A dirty tree alone degrades a complete RELEASE run to PASS_PARTIAL.
        # Anything else (missing stage, required skip, absent GPU/artifact,
        # requested but unproven native witnesses) is NOT_READY.
        $onlyDirtyTree = $GitDirty -and (-not $fatal) -and
            ($missing.Count -eq 0) -and ($skippedRequired.Count -eq 0) -and
            $GpuEffective -and $ArtifactVerified -and
            ((-not $GameRequested) -or ($nativeStatus -eq 'PASS'))
        $verdict = if ($onlyDirtyTree) { 'PASS_PARTIAL' } else { 'NOT_READY' }
    } elseif (($counts.skipped -gt 0) -or $GitDirty) {
        $verdict = 'PASS_PARTIAL'
    }

    return [ordered]@{
        verdict = $verdict
        counts = $counts
        requiredStages = @($required)
        optionalStages = @($gameNames | Where-Object { $required -notcontains $_ })
        missingStages = @($missing)
        skippedRequiredStages = $skippedRequired.ToArray()
        duplicateStages = $duplicates.ToArray()
        unexpectedStatuses = @($unexpected)
        syntheticReady = [bool]$syntheticReady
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
