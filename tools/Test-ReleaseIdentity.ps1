[CmdletBinding()]
param(
    [string] $Repo = ''
)

# NS15 A1/A4 (T-209) / NS17 Wave B (T-240) / NS18 Waves A-D (T-251): one
# mechanically validated current-state contract.
#
# The release pointer (BZ_MAP_MAG.release.json), the root manifest
# (BZ_MAP_MAG.manifest.json), the current-state checkpoint
# (docs/ROADMAP_BZMAG_CHECKPOINT.md), the newest certificate entry in
# docs/EVIDENCE.md and the compact acceptance summary
# (docs/acceptance-summary.json) must all name the same certified
# implementation. The certified revision must be landed in git history (an
# ancestor of, or equal to, HEAD) and every implementation file changed past
# it must be named in the checkpoint's uncertified-delta list -- a later
# commit may never pass as certified by inheritance, and a stale checkpoint
# block may never contradict the pointer.
#
# NS18 restructure (handoff SAIHANDOFF-BZ_MAP_MAG-83 Waves A-C):
#   * Parse-first architecture: every authoritative input is loaded and
#     schema-validated into typed facts BEFORE any cross-validation. The
#     NS17 validator referenced $newestCert (lines 181-195) ~25 lines before
#     installing it (line 207); because $null -ne $undefined is $false, the
#     entire generated-certificate assertion block was unreachable dead
#     coverage. Structured facts now flow one way: inputs -> schemas ->
#     derived facts -> certificate relationships -> rendered presentation.
#   * Exact summary binding (Wave C): every mandatory acceptance-summary
#     field is bound to the pointer/checkpoint/EVIDENCE certificate, counts
#     and GPU partitions are RECOMPUTED from the stage records (duplicated
#     aggregates are never trusted), and each stage record is validated
#     (known unique name, expected status, reason-coded skip, finite
#     nonnegative duration, resolvable log identity, terminal witness).
#   * Derived statuses (Wave B): the validator prints, on every run,
#     CERTIFICATE_IDENTITY_VALID / CERTIFICATE_IDENTITY_INVALID,
#     EXACT_HEAD_CERTIFIED / IMPLEMENTATION_EQUIVALENT /
#     CURRENT_IMPLEMENTATION_UNCERTIFIED, WORKTREE_DIRTY, NATIVE_* and
#     PUBLICATION_PENDING as structured lines. A documentation-only commit
#     past the certificate may be IMPLEMENTATION_EQUIVALENT; it is never
#     reported as EXACT_HEAD_CERTIFIED when the Git hashes differ.
#   * Machine-format git queries only (-z name lists, ls-files --error-
#     unmatch): no human-readable porcelain parsing (rename arrows,
#     quoting, Unicode paths).
#
# Pure file/git inspection: no suite stage is executed and no game is
# launched. Prints the canonical predicate tail (PASS line + FAILURES: 0)
# so the script can be wired as a FAST stage without weakening evidence.

$ErrorActionPreference = 'Stop'

if (-not $Repo) {
    $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
}

$script:assertions = 0
$script:failures = @()
$script:notes = @()
function Assert-Identity([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) {
        $script:failures += $Message
        Write-Host "FAIL: $Message"
    }
}
# Structured status emission: a successful fact is still operator output.
# (NS17 printed its derived status only inside Assert-Identity($true, ...),
# whose success path is silent -- the status never reached the operator.)
function Write-Status([string] $Line) {
    $script:notes += $Line
    Write-Host "STATUS: $Line"
}

function Get-JsonFile([string] $Path) {
    return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
}
function Get-CertifiedShort([string] $Full) {
    if ($Full.Length -lt 7) { return $Full }
    return $Full.Substring(0, 7)
}
function Has-Prop($Obj, [string] $Name) {
    return ($null -ne $Obj -and $null -ne $Obj.PSObject -and $null -ne $Obj.PSObject.Properties[$Name])
}
function Invoke-GitRaw([string[]] $GitArgs) {
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $text = & git -C $Repo @GitArgs 2>$null | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    return @{ Text = $text; Code = $code }
}
# Parse a `git diff --name-only -z` NUL-separated list. Paths arrive verbatim
# (no quoting, no rename arrows); a rename contributes both sides as changed
# paths via the following --name-status pass, deduped by the caller.
function Import-NulPathList([string] $Text) {
    if (-not $Text) { return @() }
    # Out-String appends a trailing newline after the final NUL; Trim() first
    # so the newline never becomes a pseudo-path token.
    $clean = $Text.Trim()
    if (-not $clean) { return @() }
    return @($clean -split "`0" | Where-Object { $_ -ne '' } | ForEach-Object { $_.Trim().Replace([char]92, '/') })
}

$pointerPath = Join-Path $Repo 'BZ_MAP_MAG.release.json'
$manifestPath = Join-Path $Repo 'BZ_MAP_MAG.manifest.json'
$checkpointPath = Join-Path $Repo 'docs/ROADMAP_BZMAG_CHECKPOINT.md'
$evidencePath = Join-Path $Repo 'docs/EVIDENCE.md'
$summaryPath = Join-Path $Repo 'docs/acceptance-summary.json'
$ledger14Path = Join-Path $Repo 'docs/NIGHT_SHIFT_14_LEDGER.md'

# ===========================================================================
# Phase 1 -- load and parse ALL inputs (fail-closed on absence/malformation)
# ===========================================================================
foreach ($required in @($pointerPath, $manifestPath, $checkpointPath, $evidencePath, $summaryPath)) {
    Assert-Identity (Test-Path -LiteralPath $required -PathType Leaf) "Missing identity source: $required"
}
if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: release identity contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}

$pointer = $null
$manifest = $null
$summary = $null
$parseOk = $true
try { $pointer = Get-JsonFile $pointerPath } catch { $parseOk = $false; Assert-Identity $false "Release pointer is not valid JSON: $($_.Exception.Message)" }
try { $manifest = Get-JsonFile $manifestPath } catch { $parseOk = $false; Assert-Identity $false "Root manifest is not valid JSON: $($_.Exception.Message)" }
try { $summary = Get-JsonFile $summaryPath } catch { $parseOk = $false; Assert-Identity $false "acceptance-summary.json is not valid JSON: $($_.Exception.Message)" }
$checkpoint = Get-Content -LiteralPath $checkpointPath -Raw
$evidence = Get-Content -LiteralPath $evidencePath -Raw
if (-not $parseOk) {
    Write-Output ("FAIL: release identity contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}

# ===========================================================================
# Phase 2 -- schema validation (mandatory fields, formats, internal shape)
# ===========================================================================
$requiredPointer = @('schema', 'sourceRevision', 'buildRevision', 'publicationId', 'sourceDigest', 'artifactDigest', 'pckSha256', 'exeSha256', 'helpersDigest', 'manifestSha256')
foreach ($f in $requiredPointer) {
    Assert-Identity (Has-Prop $pointer $f) "Release pointer is missing mandatory field '$f'."
}
Assert-Identity ((Has-Prop $pointer 'schema') -and ([string] $pointer.schema -eq 'bzmag.release-pointer/2')) "Release pointer schema is $(if (Has-Prop $pointer 'schema') { $pointer.schema } else { '<missing>' }), expected bzmag.release-pointer/2."
$requiredManifest = @('schema', 'sourceRevision', 'buildRevision', 'publicationId', 'sourceDigest', 'artifactDigest', 'pckSha256', 'exeSha256', 'helpersDigest', 'gitDirty', 'gitHead')
foreach ($f in $requiredManifest) {
    Assert-Identity (Has-Prop $manifest $f) "Root manifest is missing mandatory field '$f'."
}
Assert-Identity ((Has-Prop $manifest 'schema') -and ([string] $manifest.schema -eq 'bzmag.build-manifest/5')) "Manifest schema is $(if (Has-Prop $manifest 'schema') { $manifest.schema } else { '<missing>' }), expected bzmag.build-manifest/5."

$certFull = if (Has-Prop $pointer 'sourceRevision') { [string] $pointer.sourceRevision } else { '' }
$certShort = Get-CertifiedShort $certFull
Assert-Identity ($certFull -match '^[0-9a-f]{40}$') "Pointer sourceRevision is not a full git SHA: $certFull"

# --- certified revision landed in git (facts derived before validation) ----
$headResult = Invoke-GitRaw @('rev-parse', 'HEAD')
$headFull = $headResult.Text.Trim()
$headOk = ($headResult.Code -eq 0 -and $headFull -match '^[0-9a-f]{40}$')
Assert-Identity $headOk "git HEAD is not resolvable (code $($headResult.Code))."
$headShort = if ($headOk) { $headFull.Substring(0, 7) } else { '' }
$ancestor = $false
if ($headOk -and $certFull -match '^[0-9a-f]{40}$') {
    $ancResult = Invoke-GitRaw @('merge-base', '--is-ancestor', $certFull, $headFull)
    $ancestor = ($ancResult.Code -eq 0)
}
Assert-Identity $ancestor "Certified revision $certShort is not an ancestor of HEAD (worktree pointer or unlanded build)."

# --- checkpoint generated sections + machine certificate block --------------
$script:GenStateOpen = '<!-- bzmag.generated-current-state:begin -->'
$script:GenStateClose = '<!-- bzmag.generated-current-state:end -->'
$script:GenCertOpen = '<!-- bzmag.generated-current-certificate:begin -->'
$script:GenCertClose = '<!-- bzmag.generated-current-certificate:end -->'
function Get-Section([string] $Text, [string] $Open, [string] $Close, [string] $Label) {
    $openCount = ([regex]::Matches($Text, [regex]::Escape($Open))).Count
    $closeCount = ([regex]::Matches($Text, [regex]::Escape($Close))).Count
    Assert-Identity ($openCount -eq 1 -and $closeCount -eq 1) ("Checkpoint generated section '$Label' must have exactly one begin and one end marker (found begin=$openCount end=$closeCount).")
    if ($openCount -ne 1 -or $closeCount -ne 1) { return '' }
    $a = $Text.IndexOf($Open) + $Open.Length
    $b = $Text.IndexOf($Close)
    Assert-Identity ($b -gt $a) ("Checkpoint generated section '$Label' end marker does not follow its begin marker.")
    if ($b -le $a) { return '' }
    return $Text.Substring($a, $b - $a)
}
$blockCount = ([regex]::Matches($checkpoint, '(?m)^<!-- bzmag\.release-certificate:.* -->')).Count
Assert-Identity ($blockCount -eq 1) "Checkpoint must carry exactly one bzmag.release-certificate block (found $blockCount)."
$blockJson = $null
if ($checkpoint -match '(?m)^<!-- bzmag.release-certificate:([^>]+) -->') {
    try { $blockJson = ($Matches[1] | ConvertFrom-Json) } catch { $blockJson = $null }
}
Assert-Identity ($null -ne $blockJson) "Checkpoint certificate block is not valid JSON."
$stateSection = Get-Section $checkpoint $script:GenStateOpen $script:GenStateClose 'current-state'
$certSection = Get-Section $checkpoint $script:GenCertOpen $script:GenCertClose 'current-certificate'
Assert-Identity ($stateSection.Trim().Length -gt 0) 'Generated current-state section is empty (valid boundaries around nothing carry no current-state authority).'
Assert-Identity ($certSection.Trim().Length -gt 0) 'Generated current-certificate section is empty (valid boundaries around nothing carry no certificate authority).'

# Checkpoint certificate facts (typed, derived once; empty string = absent).
$certPass = ''
$certRun = ''
$certLog = ''
$declaredDelta = @()
if ($null -ne $blockJson) {
    foreach ($f in @('sourceRevision', 'buildRevision', 'sourceDigest', 'artifactDigest', 'pckSha256', 'exeSha256', 'helpersDigest', 'passCount', 'runId', 'masterLogSha256', 'uncertifiedDelta')) {
        Assert-Identity (Has-Prop $blockJson $f) "Checkpoint certificate block is missing mandatory field '$f'."
    }
    $certPass = if (Has-Prop $blockJson 'passCount') { [string] $blockJson.passCount } else { '' }
    $certRun = if (Has-Prop $blockJson 'runId') { [string] $blockJson.runId } else { '' }
    $certLog = if (Has-Prop $blockJson 'masterLogSha256') { [string] $blockJson.masterLogSha256 } else { '' }
    Assert-Identity ($certPass -match '^\d+$') "Checkpoint block passCount is not numeric: $certPass"
    Assert-Identity ($certRun -match '^bzmag-accept-[0-9a-f]{32}$') "Checkpoint block runId is malformed: $certRun"
    Assert-Identity ($certLog -match '^[0-9A-Fa-f]{64}$') "Checkpoint block masterLogSha256 is malformed."
    if (Has-Prop $blockJson 'uncertifiedDelta') {
        $declaredDelta = @($blockJson.uncertifiedDelta | ForEach-Object { ([string] $_).Replace([char]92, '/') })
    }
}

# --- newest EVIDENCE certificate (derived BEFORE any section validation) ----
# NS18 Wave A fix: this derivation used to sit after the generated-certificate
# section checks, whose $null -ne $newestCert guard silently skipped every
# assertion in that block. It now precedes all cross-validation.
$evSections = [regex]::Matches($evidence, '(?m)^### T-\d+.*?(?=^### T-\d+|\z)', [System.Text.RegularExpressions.RegexOptions]::Singleline)
$newestCert = $null
for ($i = $evSections.Count - 1; $i -ge 0; $i--) {
    if ($evSections[$i].Value -match 'VERDICT=READY_FOR_RELEASE' -and $evSections[$i].Value -match 'PASS=\d+') {
        $newestCert = $evSections[$i].Value
        break
    }
}
Assert-Identity ($null -ne $newestCert) "EVIDENCE.md has no READY_FOR_RELEASE certificate section to validate against the pointer."
$evPass = ''
$evTimeout = ''
$evGpu = $false
$evNative = ''
$evStrict = ''
$evArtifactVerified = ''
$evFail = ''
$evTimeoutCount = ''
$evBlocked = ''
$evSkipped = ''
if ($null -ne $newestCert) {
    # The durable certificate entry may wrap the tuple across lines (the
    # 4e98a3b entry breaks after BLOCKED=0) and the final-subject line uses
    # the bare "READY_FOR_RELEASE PASS=35" shape; normalize whitespace and
    # accept either, but always require every count fact to be present.
    $evNormalized = ($newestCert -replace '\s+', ' ')
    $evPassMatch = [regex]::Match($evNormalized, 'VERDICT=READY_FOR_RELEASE, PASS=(\d+) FAIL=(\d+) TIMEOUT=(\d+) BLOCKED=(\d+) SKIPPED=(\d+)')
    if (-not $evPassMatch.Success) {
        $evPassMatch = [regex]::Match($evNormalized, 'READY_FOR_RELEASE PASS=(\d+) FAIL=(\d+) TIMEOUT=(\d+) BLOCKED=(\d+) SKIPPED=(\d+)')
    }
    Assert-Identity $evPassMatch.Success 'Newest EVIDENCE certificate does not state the full VERDICT/PASS/FAIL/TIMEOUT/BLOCKED/SKIPPED tuple.'
    if ($evPassMatch.Success) {
        $evPass = $evPassMatch.Groups[1].Value
        $evFail = $evPassMatch.Groups[2].Value
        $evTimeoutCount = $evPassMatch.Groups[3].Value
        $evBlocked = $evPassMatch.Groups[4].Value
        $evSkipped = $evPassMatch.Groups[5].Value
    }
    $evTimeoutMatch = [regex]::Match($newestCert, '-StageTimeoutMs (\d+)')
    Assert-Identity $evTimeoutMatch.Success 'Newest EVIDENCE certificate records no StageTimeoutMs invocation.'
    if ($evTimeoutMatch.Success) { $evTimeout = $evTimeoutMatch.Groups[1].Value }
    $evGpu = ($newestCert -match '-WithGpu')
    $evNativeMatch = [regex]::Match($newestCert, 'nativeVerification\.status=([A-Z_]+)')
    Assert-Identity $evNativeMatch.Success 'Newest EVIDENCE certificate records no nativeVerification.status fact.'
    if ($evNativeMatch.Success) { $evNative = $evNativeMatch.Groups[1].Value }
    $evStrictMatch = [regex]::Match($newestCert, 'strictReleaseReady=(true|false)')
    Assert-Identity $evStrictMatch.Success 'Newest EVIDENCE certificate records no syntheticReadiness.strictReleaseReady fact.'
    if ($evStrictMatch.Success) { $evStrict = $evStrictMatch.Groups[1].Value }
    $evAvMatch = [regex]::Match($newestCert, 'artifact\.verified=(true|false)')
    Assert-Identity $evAvMatch.Success 'Newest EVIDENCE certificate records no artifact.verified fact.'
    if ($evAvMatch.Success) { $evArtifactVerified = $evAvMatch.Groups[1].Value }
    Assert-Identity ($newestCert.Contains($certShort) -or $newestCert.Contains($certFull)) "Newest EVIDENCE certificate does not name pointer revision $certShort."
    Assert-Identity ($newestCert.Contains([string] $pointer.buildRevision)) "Newest EVIDENCE certificate does not name the certified artifact $($pointer.buildRevision)."
}

# --- acceptance-summary schema (mandatory fields before any binding) --------
$requiredSummary = @('schema', 'subjectRevision', 'gitDirty', 'verdict', 'exitCode', 'level', 'invocation', 'stageTimeoutMs', 'sourceDigest', 'helpersDigest', 'artifact', 'pointer', 'counts', 'graphics', 'syntheticReadiness', 'nativeVerification', 'run', 'stages')
foreach ($f in $requiredSummary) {
    Assert-Identity (Has-Prop $summary $f) "acceptance-summary is missing mandatory field '$f'."
}
if (Has-Prop $summary 'artifact') {
    foreach ($f in @('present', 'schema', 'buildRevision', 'sourceRevision', 'sourceDigest', 'artifactDigest', 'pckSha256', 'exeSha256', 'helpersDigest', 'verified')) {
        Assert-Identity (Has-Prop $summary.artifact $f) "acceptance-summary artifact is missing mandatory field '$f'."
    }
}
if (Has-Prop $summary 'pointer') {
    foreach ($f in @('schema', 'buildRevision', 'publicationId', 'artifactDigest', 'pckSha256', 'exeSha256', 'sourceRevision', 'sourceDigest', 'helpersDigest', 'manifestSha256')) {
        Assert-Identity (Has-Prop $summary.pointer $f) "acceptance-summary pointer block is missing mandatory field '$f'."
    }
}
if (Has-Prop $summary 'counts') {
    foreach ($f in @('pass', 'fail', 'timeout', 'blocked', 'skipped')) {
        Assert-Identity (Has-Prop $summary.counts $f) "acceptance-summary counts is missing mandatory field '$f'."
    }
}
if (Has-Prop $summary 'graphics') {
    foreach ($f in @('schema', 'requested', 'effective', 'gpuCapableStages', 'gpuBackedStages', 'gpuSkippedStages', 'gpuFailedStages', 'headlessStages', 'headlessSkippedStages', 'notRunStages', 'screenshotsPerformed', 'screenshotsSkipped', 'screenshotReconciliation')) {
        Assert-Identity (Has-Prop $summary.graphics $f) "acceptance-summary graphics is missing mandatory field '$f'."
    }
}
if (Has-Prop $summary 'syntheticReadiness') {
    foreach ($f in @('schema', 'profileComplete', 'strictReleaseReady', 'ready', 'missingStages', 'skippedRequiredStages', 'duplicateStages', 'unknownStageNames', 'unexpectedStatuses', 'malformedRecords', 'missingSkipReasons', 'structuralDefects')) {
        Assert-Identity (Has-Prop $summary.syntheticReadiness $f) "acceptance-summary syntheticReadiness is missing mandatory field '$f'."
    }
}
if (Has-Prop $summary 'nativeVerification') {
    foreach ($f in @('requested', 'status', 'stages')) {
        Assert-Identity (Has-Prop $summary.nativeVerification $f) "acceptance-summary nativeVerification is missing mandatory field '$f'."
    }
}
if (Has-Prop $summary 'run') {
    foreach ($f in @('runId', 'masterLogSha256')) {
        Assert-Identity (Has-Prop $summary.run $f) "acceptance-summary run is missing mandatory field '$f'."
    }
}

# --- summary stage records: per-record schema + recomputed aggregates -------
# The known-name inventory is read from the verdict module (single authority)
# instead of a copy that could drift from the runner.
$verdictModule = Join-Path $Repo 'tools/Acceptance-Verdict.ps1'
$knownStageNames = @()
if (Test-Path -LiteralPath $verdictModule -PathType Leaf) {
    . $verdictModule
    $knownStageNames = @(Get-BzmagAcceptanceKnownStageNames)
} else {
    Assert-Identity $false "Verdict module missing ($verdictModule); the known stage inventory cannot be derived."
}
Assert-Identity ($knownStageNames.Count -gt 0) 'Verdict module returned an empty known-stage inventory.'
$summaryStages = @()
if (Has-Prop $summary 'stages') { $summaryStages = @($summary.stages) }
$recompCounts = [ordered]@{ pass = 0; fail = 0; timeout = 0; blocked = 0; skipped = 0 }
$recompCapable = @()
$recompBacked = @()
$recompGpuSkipped = @()
$recompGpuFailed = @()
$recompHeadlessRan = @()
$recompHeadlessSkipped = @()
$recompNotRun = @()
$recompShotsPerformed = 0
$recompShotsSkipped = 0
$seenStageNames = @{}
foreach ($stage in $summaryStages) {
    $sName = if (Has-Prop $stage 'name') { [string] $stage.name } else { '' }
    $label = if ($sName) { $sName } else { '<unnamed>' }
    Assert-Identity ($sName -ne '') "Summary stage record has an empty name."
    if ($sName) {
        Assert-Identity ($knownStageNames -contains $sName) "Summary stage '$sName' is not in the known acceptance inventory."
        Assert-Identity (-not $seenStageNames.ContainsKey($sName)) "Summary stage '$sName' is duplicated (one ambiguous record; readiness is unprovable)."
        $seenStageNames[$sName] = $true
    }
    $sStatus = if (Has-Prop $stage 'status') { [string] $stage.status } else { '' }
    Assert-Identity ($sStatus -in @('PASS', 'FAIL', 'TIMEOUT', 'BLOCKED', 'SKIPPED_WITH_REASON')) "Summary stage '$label' has unexpected status '$sStatus'."
    if ($sStatus -eq 'SKIPPED_WITH_REASON') {
        # The durable summary schema carries skip reasons as a top-level
        # reason map (nativeVerification.stages) plus the synthetic
        # missingSkipReasons=[] witness; per-record 'reason' is used when
        # present (fixture summaries). Either coded source satisfies the
        # reason-coded predicate; neither means the skip is unexplained.
        $sReason = if (Has-Prop $stage 'reason') { [string] $stage.reason } else { '' }
        if ([string]::IsNullOrWhiteSpace($sReason) -and (Has-Prop $summary 'nativeVerification') -and (Has-Prop $summary.nativeVerification 'stages')) {
            $nativeStages = $summary.nativeVerification.stages
            if ($null -ne $nativeStages.PSObject.Properties[$sName]) {
                $sReason = [string] $nativeStages.$sName
            }
        }
        Assert-Identity (-not [string]::IsNullOrWhiteSpace($sReason)) "Summary stage '$label' is SKIPPED_WITH_REASON without a coded reason."
    }
    $sExit = if (Has-Prop $stage 'exitCode') { $stage.exitCode } else { $null }
    Assert-Identity ($null -ne $sExit -and [int] $sExit -eq $sExit) "Summary stage '$label' exitCode is not an integer."
    if ($sStatus -eq 'PASS') {
        Assert-Identity ([int] $sExit -eq 0) "Summary stage '$label' is PASS with non-zero exitCode $sExit."
    }
    $sDurRaw = if (Has-Prop $stage 'durationSec') { $stage.durationSec } else { $null }
    $sDurOk = $false
    if ($null -ne $sDurRaw) {
        try {
            $sDur = [double] $sDurRaw
            $sDurOk = (-not [double]::IsNaN($sDur) -and -not [double]::IsInfinity($sDur) -and $sDur -ge 0)
        } catch { $sDurOk = $false }
    }
    Assert-Identity $sDurOk "Summary stage '$label' durationSec is not a finite nonnegative number."
    $sLog = if (Has-Prop $stage 'logSha256') { [string] $stage.logSha256 } else { '' }
    if ($sStatus -in @('PASS', 'FAIL', 'TIMEOUT', 'BLOCKED')) {
        # Terminal witness predicate: an executed stage leaves a stage log
        # whose SHA-256 is recorded in the report/master log.
        Assert-Identity ($sLog -match '^[0-9a-fA-F]{64}$') "Summary stage '$label' executed but its logSha256 does not resolve to a stage log."
    }
    $sMode = if (Has-Prop $stage 'graphicsMode') { [string] $stage.graphicsMode } else { '' }
    Assert-Identity ($sMode -in @('gpu-backed', 'headless-state-only', 'powershell-no-window', 'not-run')) "Summary stage '$label' has unknown graphicsMode '$sMode'."
    if ($sMode -eq 'gpu-backed') {
        $recompCapable += $sName
        if ($sStatus -eq 'PASS') { $recompBacked += $sName }
        elseif ($sStatus -eq 'SKIPPED_WITH_REASON') { $recompGpuSkipped += $sName }
        else { $recompGpuFailed += $sName }
    }
    if ($sMode -eq 'headless-state-only') {
        if ($sStatus -eq 'SKIPPED_WITH_REASON') { $recompHeadlessSkipped += $sName }
        elseif ($sStatus -in @('PASS', 'FAIL', 'TIMEOUT', 'BLOCKED')) { $recompHeadlessRan += $sName }
    }
    if ($sMode -eq 'not-run') { $recompNotRun += $sName }
    if (Has-Prop $stage 'screenshotsPerformed') { $recompShotsPerformed += [int] $stage.screenshotsPerformed }
    if (Has-Prop $stage 'screenshotsSkipped') { $recompShotsSkipped += [int] $stage.screenshotsSkipped }
    switch ($sStatus) {
        'PASS' { $recompCounts.pass++ }
        'FAIL' { $recompCounts.fail++ }
        'TIMEOUT' { $recompCounts.timeout++ }
        'BLOCKED' { $recompCounts.blocked++ }
        'SKIPPED_WITH_REASON' { $recompCounts.skipped++ }
    }
}
if ((Has-Prop $summary 'stages')) {
    Assert-Identity ($summaryStages.Count -gt 0) 'acceptance-summary stages is empty.'
}

# --- implementation delta + worktree facts (derived before validation) -------
# Scope contract (documented, Wave B): implementation = app/ + tools/
# (runtime sources, tests/verifiers, helper scripts -- the conservative
# superset of sourceDigest's app-source set plus helpersDigest's named
# tools scripts), plus project configuration that changes what the build
# embeds or runs (export presets, project.godot, import configs). Excluded:
# docs/.saipen metadata (non-build-affecting), generated build/ output
# (git-ignored; covered by artifact identity instead), and ignored files
# under app/.godot (Godot cache, covered by importDigest/build env).
# Renamed/deleted paths are named via --name-status -z (both old and new).
$deltaFiles = @()
$deltaOk = $true
$metadataOnly = $false
if ($ancestor -and $headFull -ne $certFull) {
    $nameRes = Invoke-GitRaw @('diff', '--name-only', '-z', "$certFull..$headFull", '--', 'app/', 'tools/', 'app/export_presets.cfg', 'app/project.godot')
    if ($nameRes.Code -ne 0) { $deltaOk = $false }
    $nsRes = Invoke-GitRaw @('diff', '--name-status', '-z', "$certFull..$headFull", '--', 'app/', 'tools/', 'app/export_presets.cfg', 'app/project.godot')
    if ($nsRes.Code -ne 0) { $deltaOk = $false }
    $deltaPathSet = @{}
    foreach ($p in (Import-NulPathList $nameRes.Text)) { $deltaPathSet[$p] = $true }
    # name-status -z: STATUS NUL path NUL [oldpath NUL newpath NUL] ...
    # Out-String appends a trailing newline: trim it before splitting so the
    # final NUL token is not a whitespace pseudo-path.
    $nsText = $nsRes.Text.Trim()
    $tokens = @($nsText -split "`0" | Where-Object { $_ -ne '' } | ForEach-Object { $_.Trim() })
    $ti = 0
    while ($ti -lt $tokens.Count) {
        $tok = $tokens[$ti]
        if ($tok -match '^[RC]\d*$' -and ($ti + 2) -lt $tokens.Count) {
            $deltaPathSet[($tokens[$ti + 1]).Replace([char]92, '/')] = $true
            $deltaPathSet[($tokens[$ti + 2]).Replace([char]92, '/')] = $true
            $ti += 3
        } elseif ($tok -match '^[MADTUXB]$' -and ($ti + 1) -lt $tokens.Count) {
            $deltaPathSet[($tokens[$ti + 1]).Replace([char]92, '/')] = $true
            $ti += 2
        } else {
            $deltaOk = $false
            $ti++
        }
    }
    $deltaFiles = @(($deltaPathSet.Keys | Sort-Object))
    # Metadata-only classification: HEAD moved past the certificate but the
    # implementation delta is empty (documentation/SAIPEN-only commits).
    $metadataOnly = ($deltaFiles.Count -eq 0)
}
Assert-Identity $deltaOk 'git diff for the uncertified implementation delta failed (fail-closed).'

# Working-tree implementation pressure: staged, unstaged and untracked paths
# under the same scope, via machine formats (-z porcelain v2 header parse is
# avoided; `status --porcelain=v1 -z` entries are XY<SP>path NUL, renames
# carry a second NUL path). Ignored build-affecting files are enumerated
# separately and excluded only for the documented Godot cache/report paths
# in-scope: app/.godot/** is cache (importDigest-covered); any other ignored
# file under app/|tools/ is reported as an observation, not a delta fact.
$implDirty = @()
$metadataDirty = @()
$statusRes = Invoke-GitRaw @('status', '--porcelain=v1', '-z', '--untracked-files=all')
Assert-Identity ($statusRes.Code -eq 0) 'git status failed; working-tree state is unknown (fail-closed).'
if ($statusRes.Code -eq 0) {
    # Porcelain v1 -z entries are XY<SP>path NUL. Never Trim() a token: the
    # leading space of an untracked/staged entry is structural (Substring(3)
    # would otherwise land one character into the path).
    # NS19 Wave A1 (F84-01): a rename/copy carries the SOURCE path as the
    # second NUL token; BOTH endpoints join the dirtiness facts (renaming
    # out of implementation scope must not launder the removal, renaming
    # in must not hide the addition). Any other entry consumes no extra
    # token -- the old unconditional skip on [RC] in XY misaligned the
    # stream after a rename and could swallow a following entry.
    $statusText = $statusRes.Text.TrimEnd("`r", "`n")
    $rawTokens = @($statusText -split "`0" | Where-Object { $_ -ne '' })
    $ti = 0
    while ($ti -lt $rawTokens.Count) {
        $tok = $rawTokens[$ti]
        if ($tok.Length -ge 4 -and $tok[2] -eq ' ') {
            $xy = $tok.Substring(0, 2)
            $rel = $tok.Substring(3).Replace([char]92, '/')
            $implPaths = @()
            if ($rel -like 'app/*' -or $rel -like 'tools/*' -or $rel -eq 'app/export_presets.cfg' -or $rel -eq 'app/project.godot') { $implPaths += $rel }
            if ($xy -match '[RC]' -and ($ti + 1) -lt $rawTokens.Count) {
                $srcRel = ([string] $rawTokens[$ti + 1]).Replace([char]92, '/')
                if ($srcRel -like 'app/*' -or $srcRel -like 'tools/*' -or $srcRel -eq 'app/export_presets.cfg' -or $srcRel -eq 'app/project.godot') { $implPaths += $srcRel }
                $ti++
            }
            if ($implPaths.Count -gt 0) { $implDirty += $implPaths }
            elseif ($xy -ne '!!') { $metadataDirty += $rel }
        }
        $ti++
    }
}
$implDirty = @($implDirty | Where-Object { $_ -notlike 'app/.godot/*' } | Sort-Object -Unique)
$metadataDirty = @($metadataDirty | Sort-Object -Unique)

# ===========================================================================
# Phase 3 -- pointer <-> manifest agreement + internal identity recomputation
# ===========================================================================
Assert-Identity ([string] $manifest.sourceRevision -eq $certFull) "Manifest sourceRevision $($manifest.sourceRevision) != pointer sourceRevision $certFull."
Assert-Identity ([string] $manifest.buildRevision -eq [string] $pointer.buildRevision) "Manifest buildRevision != pointer buildRevision."
Assert-Identity ([string] $manifest.publicationId -eq [string] $pointer.publicationId) "Manifest publicationId != pointer publicationId."
Assert-Identity ([string] $manifest.artifactDigest -eq [string] $pointer.artifactDigest) "Manifest artifactDigest != pointer artifactDigest."
Assert-Identity ([string] $manifest.sourceDigest -eq [string] $pointer.sourceDigest) "Manifest sourceDigest != pointer sourceDigest."
Assert-Identity ([string] $manifest.pckSha256 -eq [string] $pointer.pckSha256) "Manifest pckSha256 != pointer pckSha256."
Assert-Identity ([string] $manifest.exeSha256 -eq [string] $pointer.exeSha256) "Manifest exeSha256 != pointer exeSha256."
Assert-Identity ([string] $manifest.helpersDigest -eq [string] $pointer.helpersDigest) "Manifest helpersDigest != pointer helpersDigest."
Assert-Identity ([string] $manifest.gitHead -eq $certFull) "Manifest gitHead $($manifest.gitHead) != pointer sourceRevision $certFull."
# manifestSha256 lives only in the pointer (Build-Desktop.ps1 hashes the
# manifest file); validate it against the actual root manifest bytes, not a
# manifest field that does not exist.
$manifestBytesHash = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-Identity ($manifestBytesHash -eq ([string] $pointer.manifestSha256).ToLowerInvariant()) "Root manifest file SHA-256 $manifestBytesHash != pointer manifestSha256 $($pointer.manifestSha256)."
Assert-Identity ($manifest.gitDirty -eq $false) "Certified manifest gitDirty must be false (clean-tree publication)."
Assert-Identity ($pointer.buildRevision -match ('^' + [regex]::Escape($certShort) + '-[0-9a-f]{12}-clean-[0-9a-f]{12}$')) "buildRevision $($pointer.buildRevision) is not <short>-<sourceDigest12>-clean-<artifactDigest12>."
# Internal recomputation: the publication identity must be self-consistent,
# not merely agree between two files that could both be wrong together.
if ((Has-Prop $pointer 'sourceDigest') -and (Has-Prop $pointer 'artifactDigest') -and $pointer.buildRevision) {
    Assert-Identity ($pointer.buildRevision -eq ($certShort + '-' + ([string] $pointer.sourceDigest).Substring(0, [Math]::Min(12, ([string] $pointer.sourceDigest).Length)) + '-clean-' + ([string] $pointer.artifactDigest).Substring(0, [Math]::Min(12, ([string] $pointer.artifactDigest).Length)))) 'buildRevision does not recompute from pointer sourceDigest/artifactDigest prefixes.'
}
$artifactText = "bzmag-artifact/1`npck:$($pointer.pckSha256)`nexe:$($pointer.exeSha256)`nhelpers:$($pointer.helpersDigest)"
$shaAlg = [Security.Cryptography.SHA256]::Create()
try {
    $computedArtifact = ([BitConverter]::ToString($shaAlg.ComputeHash([Text.Encoding]::UTF8.GetBytes($artifactText)))).Replace('-', '').ToLowerInvariant()
} finally { $shaAlg.Dispose() }
Assert-Identity ($computedArtifact -eq ([string] $pointer.artifactDigest).ToLowerInvariant()) 'Pointer artifactDigest does not recompute from pck/exe/helpers (bzmag-artifact/1).'
Assert-Identity ([string] $pointer.publicationId -eq [string] $pointer.buildRevision) 'Pointer publicationId != buildRevision (publication identity).'

# ===========================================================================
# Phase 4 -- checkpoint machine block <-> pointer agreement
# ===========================================================================
if ($null -ne $blockJson) {
    Assert-Identity ([string] $blockJson.sourceRevision -eq $certFull) "Checkpoint block sourceRevision != pointer sourceRevision."
    Assert-Identity ([string] $blockJson.buildRevision -eq [string] $pointer.buildRevision) "Checkpoint block buildRevision != pointer buildRevision."
    Assert-Identity ([string] $blockJson.sourceDigest -eq [string] $pointer.sourceDigest) "Checkpoint block sourceDigest != pointer sourceDigest."
    Assert-Identity ([string] $blockJson.artifactDigest -eq [string] $pointer.artifactDigest) "Checkpoint block artifactDigest != pointer artifactDigest."
    Assert-Identity ([string] $blockJson.pckSha256 -eq [string] $pointer.pckSha256) "Checkpoint block pckSha256 != pointer pckSha256."
    Assert-Identity ([string] $blockJson.exeSha256 -eq [string] $pointer.exeSha256) "Checkpoint block exeSha256 != pointer exeSha256."
    Assert-Identity ([string] $blockJson.helpersDigest -eq [string] $pointer.helpersDigest) "Checkpoint block helpersDigest != pointer helpersDigest."
}
Assert-Identity ($checkpoint.Contains([string] $pointer.buildRevision)) "Checkpoint does not name the certified artifact $($pointer.buildRevision)."
Assert-Identity ($checkpoint.Contains($certFull)) "Checkpoint does not name the certified source revision $certFull."
if ($certPass) {
    Assert-Identity ($checkpoint -match ("PASS=" + [regex]::Escape($certPass))) "Checkpoint does not state the certificate PASS count $certPass."
}

# ===========================================================================
# Phase 5 -- generated-section validation (exact, section-scoped)
# ===========================================================================
# Document-wide substring checks are not evidence of current-state
# correctness: the archived NS16 checkpoint passed them while its generated
# prose named e031245 and a stale run id. Parse the designated generated
# sections and bind every identity value inside them; historical prose
# outside the markers carries no current-state authority.
if ($stateSection) {
    Assert-Identity $headOk 'git HEAD is not resolvable for the current-state section check.'
    if ($headOk) {
        # The generated section names the HEAD it was generated against.
        # After the certification docs commit, HEAD advances metadata-only
        # past the certificate (IMPLEMENTATION_EQUIVALENT); the section
        # then legitimately names the certified revision, and the derived
        # status line -- not this prose -- carries the live HEAD relation.
        # The failure that matters is a section naming NEITHER as its
        # latest-source revision.
        $namesHead = ($stateSection -match ("(?<![0-9a-f])" + [regex]::Escape($headShort) + "(?![0-9a-f])"))
        $namesCertAsLatest = ($stateSection -match ("Latest source revision:\*\* [^\r\n]*(?<![0-9a-f])" + [regex]::Escape($certShort) + "(?![0-9a-f])"))
        Assert-Identity ($namesHead -or $namesCertAsLatest) "Generated current-state section does not name HEAD $headShort nor the certified revision $certShort as latest source (historical prose is not current-state evidence)."
    }
    Assert-Identity ($stateSection -match ("(?<![0-9a-f])" + [regex]::Escape($certShort) + "(?![0-9a-f])")) "Generated current-state section does not name the certified revision $certShort."
    Assert-Identity ($stateSection.Contains($certFull)) "Generated current-state section does not name the certified full revision $certFull."
    Assert-Identity ($stateSection.Contains([string] $pointer.buildRevision)) "Generated current-state section does not name the certified artifact $($pointer.buildRevision)."
    Assert-Identity ($stateSection.Contains([string] $pointer.sourceDigest)) 'Generated current-state section does not name the pointer sourceDigest.'
    Assert-Identity ($stateSection.Contains([string] $pointer.artifactDigest)) 'Generated current-state section does not name the pointer artifactDigest.'
    Assert-Identity ($stateSection.Contains([string] $pointer.pckSha256)) 'Generated current-state section does not name the pointer PCK SHA-256.'
    Assert-Identity ($stateSection.Contains([string] $pointer.exeSha256)) 'Generated current-state section does not name the pointer EXE SHA-256.'
    Assert-Identity ($stateSection.Contains([string] $pointer.helpersDigest)) 'Generated current-state section does not name the pointer helpers digest.'
    Assert-Identity ($stateSection -notmatch '\$(headShort|certShort|certFull|pointer|deltaText|CertificateRunId|CertificateMasterLogSha256|evTimeout|evPass)\b') 'Generated current-state section contains a literal unexpanded PowerShell variable reference.'
}
if ($certSection) {
    # NS18 Wave A: $newestCert is a Phase-2 fact, so these assertions execute.
    # Each count string is matched EXACTLY (the tuple as a whole plus each
    # wrong-value counter-fact), never by searching for a correct substring
    # somewhere in the section.
    Assert-Identity ($certSection.Contains("Current certificate ($certShort)")) "Generated current-certificate section does not headline the certified revision $certShort."
    if ($certRun) {
        Assert-Identity ($certSection.Contains($certRun)) 'Generated current-certificate section does not name the certificate run id.'
    }
    if ($certLog) {
        Assert-Identity ($certSection.Contains($certLog.ToUpperInvariant()) -or $certSection.Contains($certLog.ToLowerInvariant())) 'Generated current-certificate section does not name the certificate master log SHA-256.'
    }
    if ($null -ne $newestCert) {
        if ($evTimeout) {
            Assert-Identity ($certSection.Contains("-StageTimeoutMs $evTimeout")) "Generated current-certificate section does not state the certificate StageTimeoutMs $evTimeout."
        }
        if ($evGpu) {
            Assert-Identity ($certSection.Contains('-WithGpu')) 'Certificate was recorded with -WithGpu but the generated current-certificate section omits it.'
        } else {
            Assert-Identity (-not $certSection.Contains('-WithGpu')) 'Certificate was recorded without -WithGpu but the generated current-certificate section claims it.'
        }
        if ($evPass) {
            Assert-Identity ($certSection -match ("PASS=" + [regex]::Escape($evPass) + "\b")) "Generated current-certificate section does not state PASS=$evPass."
        }
        if ($evFail) {
            Assert-Identity ($certSection -match ("FAIL=" + [regex]::Escape($evFail) + " TIMEOUT=" + [regex]::Escape($evTimeoutCount) + " BLOCKED=" + [regex]::Escape($evBlocked))) "Generated current-certificate section does not state FAIL=$evFail TIMEOUT=$evTimeoutCount BLOCKED=$evBlocked."
            Assert-Identity ($certSection -notmatch 'FAIL=[1-9]\d*') 'Generated current-certificate section states a non-zero FAIL count.'
            Assert-Identity ($certSection -notmatch 'TIMEOUT=[1-9]\d*') 'Generated current-certificate section states a non-zero TIMEOUT count.'
            Assert-Identity ($certSection -notmatch 'BLOCKED=[1-9]\d*') 'Generated current-certificate section states a non-zero BLOCKED count.'
        }
        if ($evSkipped) {
            Assert-Identity ($certSection -match ("SKIPPED=" + [regex]::Escape($evSkipped) + "\b")) "Generated current-certificate section does not state SKIPPED=$evSkipped."
        }
        Assert-Identity ($certSection.Contains('VERDICT=READY_FOR_RELEASE')) 'Generated current-certificate section does not state VERDICT=READY_FOR_RELEASE.'
        Assert-Identity ($certSection -notmatch 'VERDICT=(NOT_READY|PASS_PARTIAL|PASS)\b') 'Generated current-certificate section contradicts VERDICT=READY_FOR_RELEASE.'
        if ($evNative) {
            Assert-Identity ($certSection.Contains("nativeVerification.status=$evNative") -or $certSection.Contains($(if ($evNative -eq 'NOT_REQUESTED') { 'NATIVE_NOT_RUN' } else { 'NATIVE_VERIFIED' }))) "Generated current-certificate section does not state the native status $evNative."
            if ($evNative -ne 'NOT_REQUESTED') {
                Assert-Identity (-not $certSection.Contains('nativeVerification.status=NOT_REQUESTED')) "Generated current-certificate section claims NOT_REQUESTED but the certificate records $evNative."
            }
        }
        if ($evStrict) {
            Assert-Identity ($certSection.Contains("syntheticReadiness.strictReleaseReady=$evStrict")) "Generated current-certificate section does not state syntheticReadiness.strictReleaseReady=$evStrict."
        }
        if ($evArtifactVerified) {
            Assert-Identity ($certSection.Contains("artifact.verified=$evArtifactVerified")) "Generated current-certificate section does not state artifact.verified=$evArtifactVerified."
        }
    }
    Assert-Identity ($certSection -notmatch '\$(headShort|certShort|certFull|pointer|deltaText|CertificateRunId|CertificateMasterLogSha256|evTimeout|evPass)\b') 'Generated current-certificate section contains a literal unexpanded PowerShell variable reference.'
}
# Exactly one occurrence of each authoritative count fact inside the
# certificate section: a duplicated contradictory value must fail even when
# the correct value is also present.
if ($certSection -and $evPass) {
    foreach ($fact in @(
        @{ Label = 'PASS'; Value = $evPass },
        @{ Label = 'SKIPPED'; Value = $evSkipped }
    )) {
        if (-not $fact.Value) { continue }
        $hits = @([regex]::Matches($certSection, ($fact.Label + '=(\d+)')) | ForEach-Object { $_.Groups[1].Value })
        Assert-Identity (($hits.Count -eq 1) -and ($hits[0] -eq $fact.Value)) "Generated current-certificate section must state exactly one $($fact.Label)=$($fact.Value) (found: $($hits -join ', '))."
    }
}

# ===========================================================================
# Phase 6 -- EVIDENCE certificate <-> checkpoint/summary agreement
# ===========================================================================
if ($null -ne $newestCert) {
    if ($evPass -and $certPass) {
        Assert-Identity ($evPass -eq $certPass) "Newest EVIDENCE certificate PASS=$evPass != checkpoint block passCount $certPass."
    }
    if ($certRun) {
        Assert-Identity ($newestCert.Contains($certRun)) 'Newest EVIDENCE certificate does not record the checkpoint run id (certificates must not be mixed).'
    }
    if ($certLog) {
        Assert-Identity ($newestCert.Contains($certLog.ToUpperInvariant()) -or $newestCert.Contains($certLog.ToLowerInvariant())) 'Newest EVIDENCE certificate does not record the checkpoint master log hash (certificates must not be mixed).'
    }
    if ($evTimeout) {
        Assert-Identity ($checkpoint.Contains("-StageTimeoutMs $evTimeout")) "Checkpoint does not state the certificate StageTimeoutMs $evTimeout."
    }
    if ($evGpu) {
        Assert-Identity ($checkpoint.Contains('-WithGpu')) 'Certificate was recorded with -WithGpu but the checkpoint prose omits it.'
    }
}
if ($certRun) {
    Assert-Identity ($evidence.Contains($certRun)) "EVIDENCE does not record the certificate run $certRun."
}
if ($certLog) {
    Assert-Identity ($evidence.Contains($certLog.ToUpperInvariant()) -or $evidence.Contains($certLog.ToLowerInvariant())) "EVIDENCE does not record the certificate master log hash."
}

# ===========================================================================
# Phase 7 -- acceptance-summary exact binding (Wave C)
# ===========================================================================
# Every authoritative field is bound; aggregates are recomputed from the
# stage records above (counts, GPU partitions, screenshot sums) and never
# trusted from duplicated fields.
Assert-Identity ((Has-Prop $summary 'schema') -and ([string] $summary.schema -eq 'bzmag.acceptance-summary/1')) "acceptance-summary schema is $(if (Has-Prop $summary 'schema') { $summary.schema } else { '<missing>' }), expected bzmag.acceptance-summary/1."
Assert-Identity ([string] $summary.subjectRevision -eq $certFull) 'acceptance-summary subjectRevision != pointer sourceRevision.'
Assert-Identity ([string] $summary.level -eq 'RELEASE') 'acceptance-summary level is not RELEASE (the durable certificate must be the canonical strict route).'
Assert-Identity ([string] $summary.verdict -eq 'READY_FOR_RELEASE') 'acceptance-summary verdict is not READY_FOR_RELEASE.'
Assert-Identity ((Has-Prop $summary 'exitCode') -and [int] $summary.exitCode -eq 0) 'acceptance-summary exitCode is not 0 for a READY_FOR_RELEASE certificate.'
Assert-Identity ($summary.gitDirty -eq $false) 'acceptance-summary gitDirty must be false for the certified run.'
Assert-Identity ([string] $summary.sourceDigest -eq [string] $pointer.sourceDigest) 'acceptance-summary sourceDigest != pointer sourceDigest.'
Assert-Identity ([string] $summary.helpersDigest -eq [string] $pointer.helpersDigest) 'acceptance-summary helpersDigest != pointer helpersDigest.'
Assert-Identity ([int] $summary.stageTimeoutMs -gt 0) 'acceptance-summary stageTimeoutMs must be positive.'
if ($evTimeout) {
    Assert-Identity ([int] $summary.stageTimeoutMs -eq [int] $evTimeout) "acceptance-summary stageTimeoutMs $($summary.stageTimeoutMs) != EVIDENCE certificate timeout $evTimeout."
    Assert-Identity ([string] $summary.invocation -match ('-StageTimeoutMs ' + [regex]::Escape($evTimeout) + '\b')) "acceptance-summary invocation does not state StageTimeoutMs $evTimeout."
}
Assert-Identity ([string] $summary.invocation -match '-Level RELEASE\b') 'acceptance-summary invocation is not a RELEASE invocation.'
if ($evGpu) {
    Assert-Identity ([string] $summary.invocation -match '-WithGpu\b') 'Certificate was recorded with -WithGpu but the summary invocation omits it.'
} else {
    Assert-Identity (-not ([string] $summary.invocation -match '-WithGpu\b')) 'Certificate was recorded without -WithGpu but the summary invocation claims it.'
}
# artifact block
Assert-Identity ($summary.artifact.present -eq $true) 'acceptance-summary artifact.present must be true for the certified subject.'
Assert-Identity ([string] $summary.artifact.schema -eq 'bzmag.build-manifest/5') 'acceptance-summary artifact.schema != bzmag.build-manifest/5.'
Assert-Identity ([string] $summary.artifact.buildRevision -eq [string] $pointer.buildRevision) 'acceptance-summary artifact.buildRevision != pointer buildRevision.'
Assert-Identity ([string] $summary.artifact.sourceRevision -eq $certFull) 'acceptance-summary artifact.sourceRevision != pointer sourceRevision.'
Assert-Identity ([string] $summary.artifact.sourceDigest -eq [string] $pointer.sourceDigest) 'acceptance-summary artifact.sourceDigest != pointer sourceDigest.'
Assert-Identity ([string] $summary.artifact.artifactDigest -eq [string] $pointer.artifactDigest) 'acceptance-summary artifact.artifactDigest != pointer artifactDigest.'
Assert-Identity ([string] $summary.artifact.pckSha256 -eq [string] $pointer.pckSha256) 'acceptance-summary artifact.pckSha256 != pointer pckSha256.'
Assert-Identity ([string] $summary.artifact.exeSha256 -eq [string] $pointer.exeSha256) 'acceptance-summary artifact.exeSha256 != pointer exeSha256.'
Assert-Identity ([string] $summary.artifact.helpersDigest -eq [string] $pointer.helpersDigest) 'acceptance-summary artifact.helpersDigest != pointer helpersDigest.'
# artifact.verified=true is only meaningful with a verified artifact record:
# the summary verdict READY_FOR_RELEASE already requires it (strict gate),
# and the EVIDENCE certificate + generated section must state the same fact.
Assert-Identity ($summary.artifact.verified -eq $true) 'acceptance-summary artifact.verified must be true for a READY_FOR_RELEASE certificate.'
if ($evArtifactVerified) {
    Assert-Identity ($evArtifactVerified -eq 'true') "EVIDENCE certificate artifact.verified=$evArtifactVerified contradicts the verified artifact record."
}
Assert-Identity ($evStrict -eq 'true') "EVIDENCE certificate syntheticReadiness.strictReleaseReady=$evStrict contradicts a READY_FOR_RELEASE summary."
# pointer block (the summary's own copy of the release identity)
Assert-Identity ([string] $summary.pointer.schema -eq 'bzmag.release-pointer/2') 'acceptance-summary pointer.schema != bzmag.release-pointer/2.'
Assert-Identity ([string] $summary.pointer.buildRevision -eq [string] $pointer.buildRevision) 'acceptance-summary pointer.buildRevision != pointer buildRevision.'
Assert-Identity ([string] $summary.pointer.publicationId -eq [string] $pointer.publicationId) 'acceptance-summary pointer.publicationId != pointer publicationId.'
Assert-Identity ([string] $summary.pointer.artifactDigest -eq [string] $pointer.artifactDigest) 'acceptance-summary pointer.artifactDigest != pointer artifactDigest.'
Assert-Identity ([string] $summary.pointer.pckSha256 -eq [string] $pointer.pckSha256) 'acceptance-summary pointer.pckSha256 != pointer pckSha256.'
Assert-Identity ([string] $summary.pointer.exeSha256 -eq [string] $pointer.exeSha256) 'acceptance-summary pointer.exeSha256 != pointer exeSha256.'
Assert-Identity ([string] $summary.pointer.sourceRevision -eq $certFull) 'acceptance-summary pointer.sourceRevision != pointer sourceRevision.'
Assert-Identity ([string] $summary.pointer.sourceDigest -eq [string] $pointer.sourceDigest) 'acceptance-summary pointer.sourceDigest != pointer sourceDigest.'
Assert-Identity ([string] $summary.pointer.helpersDigest -eq [string] $pointer.helpersDigest) 'acceptance-summary pointer.helpersDigest != pointer helpersDigest.'
Assert-Identity (([string] $summary.pointer.manifestSha256).ToLowerInvariant() -eq ([string] $pointer.manifestSha256).ToLowerInvariant()) 'acceptance-summary pointer.manifestSha256 != pointer manifestSha256.'
# run identity + counts (recomputed)
Assert-Identity ([string] $summary.run.runId -eq $certRun) 'acceptance-summary runId != checkpoint certificate runId (certificates must not be mixed).'
Assert-Identity (([string] $summary.run.masterLogSha256).ToLowerInvariant() -eq ([string] $certLog).ToLowerInvariant()) 'acceptance-summary masterLogSha256 != checkpoint certificate masterLogSha256.'
foreach ($ck in @('pass', 'fail', 'timeout', 'blocked', 'skipped')) {
    $declaredCount = if (Has-Prop $summary.counts $ck) { [int] $summary.counts.$ck } else { -1 }
    Assert-Identity ($declaredCount -eq [int] $recompCounts[$ck]) "acceptance-summary counts.$ck=$declaredCount != recomputed $[string]$recompCounts[$ck] from stage records."
}
if ($certPass) {
    Assert-Identity ([int] $recompCounts.pass -eq [int] $certPass) 'Recomputed stage PASS count != checkpoint passCount.'
}
if ($evPass) {
    Assert-Identity ([int] $recompCounts.pass -eq [int] $evPass) 'Recomputed stage PASS count != EVIDENCE certificate PASS count.'
    Assert-Identity ([int] $recompCounts.fail -eq [int] $evFail) 'Recomputed stage FAIL count != EVIDENCE certificate FAIL count.'
    Assert-Identity ([int] $recompCounts.timeout -eq [int] $evTimeoutCount) 'Recomputed stage TIMEOUT count != EVIDENCE certificate TIMEOUT count.'
    Assert-Identity ([int] $recompCounts.blocked -eq [int] $evBlocked) 'Recomputed stage BLOCKED count != EVIDENCE certificate BLOCKED count.'
    Assert-Identity ([int] $recompCounts.skipped -eq [int] $evSkipped) 'Recomputed stage SKIPPED count != EVIDENCE certificate SKIPPED count.'
}
# graphics: requested/effective + partitions + screenshot truth
Assert-Identity ([string] $summary.graphics.schema -eq 'bzmag.acceptance-graphics/1') 'acceptance-summary graphics.schema != bzmag.acceptance-graphics/1.'
Assert-Identity ($summary.graphics.requested -eq $evGpu) "acceptance-summary graphics.requested $($summary.graphics.requested) != certificate GPU request $evGpu."
Assert-Identity ($summary.graphics.effective -eq $evGpu) "acceptance-summary graphics.effective $($summary.graphics.effective) != certificate GPU effectiveness $evGpu (a READY release requires effective GPU)."
function Test-Partition([string] $Label, $Declared, [array] $Recomputed) {
    $declaredSorted = @(@($Declared) | ForEach-Object { [string] $_ } | Sort-Object)
    $recomputedSorted = @($Recomputed | ForEach-Object { [string] $_ } | Sort-Object)
    $same = ($declaredSorted.Count -eq $recomputedSorted.Count)
    if ($same) {
        for ($pi = 0; $pi -lt $declaredSorted.Count; $pi++) {
            if ($declaredSorted[$pi] -ne $recomputedSorted[$pi]) { $same = $false; break }
        }
    }
    Assert-Identity $same ("acceptance-summary graphics.$Label [declared: " + ($declaredSorted -join ', ') + "] != recomputed from stage records [recomputed: " + ($recomputedSorted -join ', ') + "].")
}
Test-Partition 'gpuCapableStages' $summary.graphics.gpuCapableStages $recompCapable
Test-Partition 'gpuBackedStages' $summary.graphics.gpuBackedStages $recompBacked
Test-Partition 'gpuSkippedStages' $summary.graphics.gpuSkippedStages $recompGpuSkipped
Test-Partition 'gpuFailedStages' $summary.graphics.gpuFailedStages $recompGpuFailed
Test-Partition 'headlessStages' $summary.graphics.headlessStages $recompHeadlessRan
Test-Partition 'headlessSkippedStages' $summary.graphics.headlessSkippedStages $recompHeadlessSkipped
Test-Partition 'notRunStages' $summary.graphics.notRunStages $recompNotRun
$recon = $summary.graphics.screenshotReconciliation
Assert-Identity ((Has-Prop $recon 'ok') -and ($recon.ok -eq $true)) 'acceptance-summary screenshotReconciliation.ok must be true for a READY certificate.'
if ((Has-Prop $recon 'auditReportPngsSaved') -and (Has-Prop $recon 'auditStagePngs') -and (Has-Prop $recon 'interactionAuditStagePngs')) {
    $iaValues = @([int] $recon.auditReportPngsSaved, [int] $recon.auditStagePngs, [int] $recon.interactionAuditStagePngs)
    $iaEqual = ($iaValues[0] -eq $iaValues[1] -and $iaValues[1] -eq $iaValues[2])
    Assert-Identity $iaEqual 'Screenshot reconciliation sources disagree (audit-report vs stage-dir vs stage record).'
    if ($iaEqual) {
        Assert-Identity ([int] $summary.graphics.screenshotsPerformed -eq $iaValues[0]) 'graphics.screenshotsPerformed != reconciled interaction PNG count.'
    }
}
Assert-Identity ([int] $summary.graphics.screenshotsSkipped -eq [int] $recompShotsSkipped) 'graphics.screenshotsSkipped != sum of stage screenshotsSkipped records.'
if ((Has-Prop $recon 'stageRecordSum')) {
    Assert-Identity ([int] $recon.stageRecordSum -eq [int] $recompShotsPerformed) 'screenshotReconciliation.stageRecordSum != sum of stage screenshotsPerformed records.'
}
if ((Has-Prop $recon 'runRootPngs') -and (Has-Prop $recon 'onDiskPngs')) {
    # Run-root PNGs are a separate context total, never forced equal to the
    # interaction-audit count (NS17 Wave C). They must at least agree with
    # each other where both are recorded.
    Assert-Identity ([int] $recon.runRootPngs -eq [int] $recon.onDiskPngs) 'screenshotReconciliation runRootPngs != onDiskPngs.'
}
# syntheticReadiness + nativeVerification coherence
Assert-Identity ([string] $summary.syntheticReadiness.schema -eq 'bzmag.synthetic-readiness/2') 'acceptance-summary syntheticReadiness.schema != bzmag.synthetic-readiness/2.'
Assert-Identity ($summary.syntheticReadiness.profileComplete -eq $true) 'acceptance-summary syntheticReadiness.profileComplete must be true for READY_FOR_RELEASE.'
Assert-Identity ($summary.syntheticReadiness.strictReleaseReady -eq $true) 'acceptance-summary syntheticReadiness.strictReleaseReady must be true for READY_FOR_RELEASE.'
Assert-Identity ($summary.syntheticReadiness.ready -eq $summary.syntheticReadiness.profileComplete) 'acceptance-summary syntheticReadiness.ready must alias profileComplete.'
Assert-Identity ([int] $summary.syntheticReadiness.structuralDefects -eq 0) 'acceptance-summary syntheticReadiness.structuralDefects must be 0 for READY_FOR_RELEASE.'
Assert-Identity (@($summary.syntheticReadiness.missingStages).Count -eq 0) 'acceptance-summary syntheticReadiness.missingStages must be empty for READY_FOR_RELEASE.'
Assert-Identity (@($summary.syntheticReadiness.duplicateStages).Count -eq 0) 'acceptance-summary syntheticReadiness.duplicateStages must be empty for READY_FOR_RELEASE.'
Assert-Identity (@($summary.syntheticReadiness.unknownStageNames).Count -eq 0) 'acceptance-summary syntheticReadiness.unknownStageNames must be empty for READY_FOR_RELEASE.'
Assert-Identity (@($summary.syntheticReadiness.missingSkipReasons).Count -eq 0) 'acceptance-summary syntheticReadiness.missingSkipReasons must be empty for READY_FOR_RELEASE.'
$sumNative = [string] $summary.nativeVerification.status
Assert-Identity ($sumNative -eq $evNative) "acceptance-summary nativeVerification.status=$sumNative != EVIDENCE certificate native status $evNative."
$sumNativeRequested = [bool] $summary.nativeVerification.requested
$expectedNativeRequested = $evGpu -and ($sumNative -ne 'NOT_REQUESTED')
# The summary's requested flag must cohere with its own status: an unrequested
# run records NOT_REQUESTED/false; a requested native run records PASS/true.
if ($sumNative -eq 'NOT_REQUESTED') {
    Assert-Identity (-not $sumNativeRequested) 'nativeVerification.requested must be false when status is NOT_REQUESTED.'
} elseif ($sumNative -eq 'PASS') {
    Assert-Identity $sumNativeRequested 'nativeVerification.requested must be true when status is PASS.'
} else {
    Assert-Identity $false "acceptance-summary nativeVerification.status '$sumNative' is not a certifiable READY state."
}
if ($evNative -eq 'NOT_REQUESTED') {
    foreach ($gameName in @('game-playtest', 'tile-texture-playtest')) {
        $gameStage = @($summaryStages | Where-Object { [string] $_.name -eq $gameName })
        if ($gameStage.Count -eq 1) {
            Assert-Identity ([string] $gameStage[0].status -eq 'SKIPPED_WITH_REASON') "Native stage '$gameName' must be a reason-coded skip when native is NOT_REQUESTED."
        }
    }
}

# ===========================================================================
# Phase 8 -- uncertified delta exactness + derived implementation status
# ===========================================================================
$declaredSorted = @($declaredDelta | Sort-Object)
$computedSorted = @($deltaFiles | Sort-Object)
$exactDelta = ($computedSorted.Count -eq $declaredSorted.Count)
if ($exactDelta) {
    for ($di = 0; $di -lt $computedSorted.Count; $di++) {
        if ($computedSorted[$di] -ne $declaredSorted[$di]) { $exactDelta = $false; break }
    }
}
Assert-Identity $exactDelta ("Checkpoint uncertifiedDelta [declared: " + ($declaredSorted -join ', ') + "] != computed implementation delta [computed: " + ($computedSorted -join ', ') + "].")
$unnamed = @()
foreach ($f in $deltaFiles) {
    if (-not $checkpoint.Contains($f)) { $unnamed += $f }
}
Assert-Identity ($unnamed.Count -eq 0) ("Implementation files changed past the certificate are not named in the checkpoint uncertified-delta list: " + ($unnamed -join ', '))
if ($stateSection) {
    $unnamedSection = @()
    foreach ($f in $deltaFiles) {
        if (-not $stateSection.Contains($f)) { $unnamedSection += $f }
    }
    Assert-Identity ($unnamedSection.Count -eq 0) ("Implementation files changed past the certificate are not named inside the generated current-state section: " + ($unnamedSection -join ', '))
}
Assert-Identity ($implDirty.Count -eq 0) ("Working tree carries uncommitted implementation changes past the certificate: " + ($implDirty -join ', ') + ". Commit them (they join the named delta) or revert them; never certify around them.")

# Derived statuses (Wave B vocabulary). IMPLEMENTATION_EQUIVALENT requires a
# mechanically empty implementation delta while HEAD differs from the
# certificate (documentation/metadata-only commits); an exact HEAD match is
# EXACT_HEAD_CERTIFIED. Neither is ever upgraded by prose.
# NS19 Wave A1 (F84-01): the facts are independent. CERTIFIED_COMMIT_MATCHES_HEAD
# is a pure HEAD-equality fact; EXACT_HEAD_CERTIFIED additionally requires a
# valid certificate AND a clean implementation tree -- a matching HEAD with
# uncommitted implementation changes is never an exact certificate of the
# CURRENT implementation. WORKTREE_DIRTY / METADATA_ONLY_DIRTY describe the
# tree regardless of certificate validity.
$headCertified = ($headFull -eq $certFull)
$implEquivalent = (-not $headCertified) -and $ancestor -and ($deltaFiles.Count -eq 0) -and ($implDirty.Count -eq 0)
$identityValid = ($script:failures.Count -eq 0)
$certMatchesHead = $headCertified
$exactHeadCertified = $certMatchesHead -and $identityValid -and ($implDirty.Count -eq 0)
$metadataOnlyDirty = ($implDirty.Count -eq 0) -and ($metadataDirty.Count -gt 0)

# --- NS14 ledger dispositions match the board ---------------------------------
if (Test-Path -LiteralPath $ledger14Path -PathType Leaf) {
    $ledger = Get-Content -LiteralPath $ledger14Path -Raw
    $boardPath = Join-Path $Repo '.saipen/BOARD.md'
    if (Test-Path -LiteralPath $boardPath -PathType Leaf) {
        $board = Get-Content -LiteralPath $boardPath -Raw
        foreach ($tid in @('T-198', 'T-199', 'T-200', 'T-201', 'T-202', 'T-203', 'T-204', 'T-205', 'T-206', 'T-207')) {
            $done = $board -match ('(?m)^- \[x\] ' + $tid + '\b')
            $open = $board -match ('(?m)^- \[/\] ' + $tid + '\b')
            if ($done -or $open) {
                Assert-Identity ($ledger.Contains("| $tid |") -or $ledger.Contains("| $tid \|")) "NS14 ledger disposition table has no row for $tid (A4 reconciliation missing)."
            }
        }
    }
}
$identityValid = ($script:failures.Count -eq 0)
# Review I: refresh AFTER the ledger assertions above -- a failure added
# there must also revoke EXACT_HEAD_CERTIFIED, never emit it beside
# CERTIFICATE_IDENTITY_INVALID.
$exactHeadCertified = $certMatchesHead -and $identityValid -and ($implDirty.Count -eq 0)

# ===========================================================================
# Phase 9 -- structured status emission + canonical predicate tail
# ===========================================================================
Write-Status $(if ($identityValid) { 'CERTIFICATE_IDENTITY_VALID' } else { 'CERTIFICATE_IDENTITY_INVALID' })
if ($certMatchesHead) { Write-Status 'CERTIFIED_COMMIT_MATCHES_HEAD' }
if ($exactHeadCertified) {
    Write-Status 'EXACT_HEAD_CERTIFIED'
} elseif ($implEquivalent) {
    Write-Status "IMPLEMENTATION_EQUIVALENT (HEAD $headFull differs from certified $certFull; metadata-only delta, implementation digest unchanged)"
} else {
    if ($certMatchesHead) {
        Write-Status "CURRENT_IMPLEMENTATION_UNCERTIFIED (HEAD matches the certificate but the current implementation tree is not the certified clean tree; uncommitted implementation: $($implDirty -join ', '))"
    } else {
        Write-Status "CURRENT_IMPLEMENTATION_UNCERTIFIED (HEAD $headFull != certified $certFull; uncertified delta: $(if ($computedSorted.Count) { $computedSorted -join ', ' } else { '<none computed>' }))"
    }
}
if ($implDirty.Count -gt 0) { Write-Status "WORKTREE_DIRTY (implementation: $($implDirty -join ', '))" }
if ($metadataOnlyDirty) { Write-Status "METADATA_ONLY_DIRTY (non-implementation paths: $($metadataDirty -join ', '))" }
if ($metadataOnly) { Write-Status 'METADATA_ONLY_REVISION' }
if ($evNative -eq 'PASS') {
    Write-Status 'NATIVE_VERIFIED'
} elseif ($evNative -eq 'NOT_REQUESTED' -or $evNative -eq '') {
    Write-Status 'NATIVE_NOT_RUN'
} else {
    Write-Status "NATIVE_$evNative"
}
Write-Status 'PUBLICATION_PENDING (remote publication is never inferred from a local artifact)'
Write-Status "certified=$certFull artifact=$($pointer.buildRevision) run=$certRun pass=$certPass"

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: release identity contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: release identity contract ($($script:assertions) assertions: pointer/manifest agreement + internal recomputation, certified revision ancestor of HEAD, checkpoint certificate block, EVIDENCE certificate, exact summary binding with recomputed counts/GPU partitions, NS18 parse-first section validation, exact uncertified delta (name-status -z), worktree awareness, NS14 ledger dispositions)"
Write-Output 'FAILURES: 0'
exit 0
