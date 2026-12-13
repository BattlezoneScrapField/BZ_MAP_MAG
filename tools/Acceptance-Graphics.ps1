# NS17 Wave C (T-241): unambiguous graphics/screenshot evidence for the
# acceptance report. A skipped GPU-capable stage is not GPU execution
# evidence, and screenshot totals must reconcile with the PNG files and the
# interaction-audit report that actually produced them.
#
# Vocabulary (schema bzmag.acceptance-graphics/1):
#   requested / effective        - the -WithGpu switch vs the enforced mode
#   gpuCapableStages             - stages whose runner used GPU mode
#                                  (graphicsMode=gpu-backed), any status
#   gpuBackedStages              - gpu-capable stages that PASSed executed
#   gpuSkippedStages             - gpu-capable stages SKIPPED_WITH_REASON
#   gpuFailedStages              - gpu-capable stages FAIL/TIMEOUT/BLOCKED
#   headlessStages               - headless-state-only stages executed
#                                  (PASS/FAIL/TIMEOUT/BLOCKED, not skipped)
#   headlessSkippedStages        - headless-capable stages skipped
#   notRunStages                 - stages never given a mode (not-run)
#   screenshotsPerformed         - PNG files counted on disk under runRoot
#   screenshotsSkipped           - captures skipped, from audit reports and
#                                  headless capturesSkipped log lines
#   screenshotReconciliation     - per-source counts that must agree:
#                                  onDisk vs audit-report pngsSaved vs the
#                                  interaction-audit stage record; when the
#                                  audit ran, all three must be equal or the
#                                  report carries reconciliationOk=false.

function Get-BzmagGraphicsSummary([object[]] $Stages, [string] $RunRoot) {
    $capable = @($Stages | Where-Object { [string]$_.graphicsMode -eq 'gpu-backed' })
    $headlessAll = @($Stages | Where-Object { [string]$_.graphicsMode -eq 'headless-state-only' })
    $executed = @('PASS', 'FAIL', 'TIMEOUT', 'BLOCKED')
    $gpuPassed = @($capable | Where-Object { [string]$_.status -eq 'PASS' } | ForEach-Object { [string]$_.name })
    $gpuSkipped = @($capable | Where-Object { [string]$_.status -eq 'SKIPPED_WITH_REASON' } | ForEach-Object { [string]$_.name })
    $gpuFailed = @($capable | Where-Object { [string]$_.status -in @('FAIL', 'TIMEOUT', 'BLOCKED') } | ForEach-Object { [string]$_.name })
    $headlessRan = @($headlessAll | Where-Object { [string]$_.status -in $executed } | ForEach-Object { [string]$_.name })
    $headlessSkipped = @($headlessAll | Where-Object { [string]$_.status -eq 'SKIPPED_WITH_REASON' } | ForEach-Object { [string]$_.name })
    $notRun = @($Stages | Where-Object { [string]$_.graphicsMode -eq 'not-run' } | ForEach-Object { [string]$_.name })

    $onDisk = 0
    $skippedFromReports = 0
    $auditPngs = -1
    $auditScenarios = -1
    $auditSkipped = -1
    if ($RunRoot -and (Test-Path -LiteralPath $RunRoot -PathType Container)) {
        $onDisk = @(Get-ChildItem -LiteralPath $RunRoot -Recurse -File -Filter '*.png' -ErrorAction SilentlyContinue).Count
        $auditReport = Get-ChildItem -LiteralPath $RunRoot -Recurse -File -Filter 'audit-report.json' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($auditReport) {
            try {
                $ar = Get-Content -LiteralPath $auditReport.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $auditPngs = [int]$ar.pngsSaved
                $auditScenarios = [int]$ar.scenarioRows
                $auditSkipped = [int]$ar.capturesSkipped
                $skippedFromReports += $auditSkipped
            } catch {}
        }
    }
    $stageSkippedSum = [int](($Stages | ForEach-Object { [int]$_.screenshotsSkipped } | Measure-Object -Sum).Sum)
    $stagePerformedSum = [int](($Stages | ForEach-Object { [int]$_.screenshotsPerformed } | Measure-Object -Sum).Sum)
    # Per-stage records count PNGs under their own stage dir; the
    # interaction-audit stage writes beside its stage dir, so the on-disk
    # total and the audit report are authoritative when present.
    $performed = if ($auditPngs -ge 0) { $auditPngs } elseif ($onDisk -gt 0) { $onDisk } else { $stagePerformedSum }
    $skipped = [Math]::Max($skippedFromReports, $stageSkippedSum)
    $iaStage = @($Stages | Where-Object { [string]$_.name -eq 'interaction-audit' } | Select-Object -First 1)
    $iaPerformed = if ($iaStage) { [int]$iaStage[0].screenshotsPerformed } else { -1 }
    $reconcileParts = @()
    if ($auditPngs -ge 0) { $reconcileParts += $auditPngs }
    if ($onDisk -gt 0 -or $auditPngs -ge 0) { $reconcileParts += $onDisk }
    if ($iaPerformed -ge 0 -and $iaStage -and [string]$iaStage[0].status -in $executed) { $reconcileParts += $iaPerformed }
    $reconciliationOk = $true
    if ($reconcileParts.Count -gt 1) {
        $first = $reconcileParts[0]
        foreach ($p in $reconcileParts) { if ($p -ne $first) { $reconciliationOk = $false } }
    }
    return [ordered]@{
        schema = 'bzmag.acceptance-graphics/1'
        gpuCapableStages = @($capable | ForEach-Object { [string]$_.name })
        gpuBackedStages = $gpuPassed
        gpuSkippedStages = $gpuSkipped
        gpuFailedStages = $gpuFailed
        headlessStages = $headlessRan
        headlessSkippedStages = $headlessSkipped
        notRunStages = $notRun
        screenshotsPerformed = [int]$performed
        screenshotsSkipped = [int]$skipped
        screenshotReconciliation = [ordered]@{
            onDiskPngs = [int]$onDisk
            auditReportPngsSaved = [int]$auditPngs
            auditReportScenarios = [int]$auditScenarios
            auditReportCapturesSkipped = [int]$auditSkipped
            interactionAuditStagePngs = [int]$iaPerformed
            stageRecordSum = [int]$stagePerformedSum
            ok = [bool]$reconciliationOk
        }
    }
}
