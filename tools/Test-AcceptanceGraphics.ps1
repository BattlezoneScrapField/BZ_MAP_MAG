[CmdletBinding()]
param(
    [string] $Repo = ''
)

# NS17 Wave C (T-241): fixture tests for tools/Acceptance-Graphics.ps1
# (Get-BzmagGraphicsSummary). Proves: a skipped GPU-capable stage is not GPU
# execution evidence; gpuCapable/gpuBacked/gpuSkipped/gpuFailed and the
# headless lists partition by executed status; screenshot totals reconcile
# across on-disk PNGs, the interaction-audit report and the stage record;
# and Get-BzmagAcceptanceOutcome turns a reconciliation failure into
# NOT_READY with a failing exit code (never a green over broken counts).
# Prints the canonical predicate tail so it can join the FAST suite.

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path }
. (Join-Path $PSScriptRoot 'Acceptance-Graphics.ps1')
. (Join-Path $PSScriptRoot 'Acceptance-Verdict.ps1')

$script:assertions = 0
$script:failures = @()
function Assert-Gfx([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Host "FAIL: $Message" }
}
function Stage([string] $Name, [string] $Mode, [string] $Status, [int] $Pngs = 0, [int] $Skipped = 0) {
    return [pscustomobject]@{
        name = $Name
        graphicsMode = $Mode
        status = $Status
        screenshotsPerformed = $Pngs
        screenshotsSkipped = $Skipped
    }
}

$runRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-gfx-fixture-' + [guid]::NewGuid().ToString('N'))
$iaDir = Join-Path $runRoot 'interaction-audit/interaction-audit-scratch'
[IO.Directory]::CreateDirectory($iaDir) | Out-Null
try {
    for ($i = 1; $i -le 19; $i++) {
        [IO.File]::WriteAllText((Join-Path $iaDir ('shot-{0:D2}.png' -f $i)), 'png')
    }
    $auditReport = [ordered]@{
        scenarioRows = 19
        pngsSaved = 19
        capturesSkipped = 0
    }
    [IO.File]::WriteAllText((Join-Path $iaDir 'audit-report.json'), ($auditReport | ConvertTo-Json), [Text.Encoding]::UTF8)

    # The NS16 archived shape: 8 synthetic GPU stages PASS, 2 native stages
    # skipped but GPU-capable, interaction-audit saved 19 PNGs.
    $stages = @(
        (Stage 'terrain-workflow' 'gpu-backed' 'PASS'),
        (Stage 'perf-and-ui-battery' 'gpu-backed' 'PASS'),
        (Stage 'gpu-merge-metrics' 'gpu-backed' 'PASS'),
        (Stage 'workspace-dock' 'gpu-backed' 'PASS'),
        (Stage 'interaction-audit' 'gpu-backed' 'PASS' 19 0),
        (Stage 'build-integrity' 'gpu-backed' 'PASS'),
        (Stage 'game-playtest' 'gpu-backed' 'SKIPPED_WITH_REASON'),
        (Stage 'tile-texture-playtest' 'gpu-backed' 'SKIPPED_WITH_REASON'),
        (Stage 'draft-safety' 'headless-state-only' 'PASS'),
        (Stage 'semantic-merge' 'headless-state-only' 'PASS'),
        (Stage 'acceptance-verdict' 'powershell-no-window' 'PASS')
    )
    $g = Get-BzmagGraphicsSummary $stages $runRoot
    Assert-Gfx ($g.schema -eq 'bzmag.acceptance-graphics/1') 'Summary must carry schema bzmag.acceptance-graphics/1.'
    Assert-Gfx ($g.gpuCapableStages.Count -eq 8) "gpuCapableStages must list all 8 GPU-mode stages (got $($g.gpuCapableStages.Count))."
    Assert-Gfx ($g.gpuBackedStages.Count -eq 6) "gpuBackedStages must be PASSed GPU stages only (got $($g.gpuBackedStages -join ','))."
    Assert-Gfx ("game-playtest" -in $g.gpuSkippedStages) 'Skipped native stage must be in gpuSkippedStages.'
    Assert-Gfx ("game-playtest" -notin $g.gpuBackedStages) 'Skipped GPU-capable stage must NOT be GPU execution evidence.'
    Assert-Gfx ($g.gpuFailedStages.Count -eq 0) 'No GPU failures expected in the archived shape.'
    Assert-Gfx ($g.headlessStages.Count -eq 2) "headlessStages must list executed headless stages (got $($g.headlessStages -join ','))."
    Assert-Gfx ($g.screenshotsPerformed -eq 19) "screenshotsPerformed must reconcile to 19 (got $($g.screenshotsPerformed))."
    Assert-Gfx ($g.screenshotReconciliation.onDiskPngs -eq 19) 'RunRoot PNG count must be 19 in this fixture (only IA PNGs exist).'
    Assert-Gfx ($g.screenshotReconciliation.auditStagePngs -eq 19) 'IA-scoped stage PNG count must be 19.'
    Assert-Gfx ($g.screenshotReconciliation.auditReportPngsSaved -eq 19) 'Audit report pngsSaved must be 19.'
    Assert-Gfx ($g.screenshotReconciliation.interactionAuditStagePngs -eq 19) 'Stage record PNGs must be 19.'
    Assert-Gfx ($g.screenshotReconciliation.ok -eq $true) 'Reconciliation must be ok when all sources agree at 19.'

    # IA-scoped reconciliation must still hold when OTHER stages save PNGs:
    # runRoot total (19 IA + 7 others = 26) legitimately differs from the
    # audit count; the three IA sources agreeing at 19 keeps ok=true.
    $otherDir = Join-Path $runRoot 'workspace-dock-scratch'
    [IO.Directory]::CreateDirectory($otherDir) | Out-Null
    for ($i = 1; $i -le 7; $i++) { [IO.File]::WriteAllText((Join-Path $otherDir ('other-{0}.png' -f $i)), 'png') }
    $gOther = Get-BzmagGraphicsSummary $stages $runRoot
    Assert-Gfx ($gOther.screenshotReconciliation.runRootPngs -eq 26) 'RunRoot total must include other stages PNGs (26).'
    Assert-Gfx ($gOther.screenshotReconciliation.ok -eq $true) 'IA-scoped reconciliation (19=19=19) must hold despite other-stage PNGs.'

    # Broken reconciliation: audit report claims 19, IA stage dir has 18.
    Remove-Item -LiteralPath (Join-Path $iaDir 'shot-19.png') -Force
    $g2 = Get-BzmagGraphicsSummary $stages $runRoot
    Assert-Gfx ($g2.screenshotReconciliation.ok -eq $false) 'Reconciliation must fail when IA disk (18) disagrees with audit report (19).'
    $verdictInfo = [pscustomobject]@{
        verdict = 'READY_FOR_RELEASE'
        counts = [pscustomobject]@{ fail = 0; blocked = 0; timeout = 0 }
        strictReleaseGate = $true
        structuralDefects = 0
    }
    $bad = Get-BzmagAcceptanceOutcome $verdictInfo -GraphicsReconciliationOk $false
    Assert-Gfx ($bad.verdict -eq 'NOT_READY') 'Reconciliation failure must demote READY_FOR_RELEASE to NOT_READY.'
    Assert-Gfx ($bad.exitCode -ne 0) 'Reconciliation failure must produce a failing exit code.'
    Assert-Gfx ($bad.failuresLine -ge 1) 'Reconciliation failure must count in FAILURES.'
    $good = Get-BzmagAcceptanceOutcome $verdictInfo -GraphicsReconciliationOk $true
    Assert-Gfx ($good.verdict -eq 'READY_FOR_RELEASE') 'Clean reconciliation keeps READY_FOR_RELEASE.'
    Assert-Gfx ($good.exitCode -eq 0) 'Clean reconciliation keeps exit 0.'

    # Headless interaction-audit: scenarios ran, captures skipped.
    [IO.Directory]::Delete($iaDir, $true)
    [IO.Directory]::CreateDirectory($iaDir) | Out-Null
    [IO.File]::WriteAllText((Join-Path $iaDir 'audit-report.json'), (([ordered]@{ scenarioRows = 19; pngsSaved = 0; capturesSkipped = 19 }) | ConvertTo-Json), [Text.Encoding]::UTF8)
    $headlessStages = @(
        (Stage 'interaction-audit' 'headless-state-only' 'PASS' 0 19),
        (Stage 'draft-safety' 'headless-state-only' 'PASS')
    )
    $g3 = Get-BzmagGraphicsSummary $headlessStages $runRoot
    Assert-Gfx ($g3.screenshotsPerformed -eq 0) 'Headless run performs no captures.'
    Assert-Gfx ($g3.screenshotsSkipped -eq 19) "Headless capturesSkipped must total 19 (got $($g3.screenshotsSkipped))."
    Assert-Gfx ($g3.screenshotReconciliation.ok -eq $true) 'Headless reconciliation (0=0=0) must be ok.'
    Assert-Gfx ($g3.gpuBackedStages.Count -eq 0) 'Headless run has no GPU-backed stages.'
} finally {
    Remove-Item -LiteralPath $runRoot -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: acceptance graphics contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: acceptance graphics contract ($($script:assertions) assertions)"
Write-Output 'FAILURES: 0'
exit 0
