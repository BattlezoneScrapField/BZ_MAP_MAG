[CmdletBinding()]
param(
    [string] $Repo = '',
    # Certificate facts recorded by the canonical RELEASE run on the exact
    # pointer identity. Required: a checkpoint certificate block must never
    # be minted from prose memory. The timeout and graphics mode are NOT
    # parameters: they are derived from the newest EVIDENCE certificate so
    # generated prose can never disagree with the recorded invocation.
    [Parameter(Mandatory = $true)] [string] $CertificatePassCount,
    [Parameter(Mandatory = $true)] [string] $CertificateRunId,
    [Parameter(Mandatory = $true)] [string] $CertificateMasterLogSha256
)

# NS16 A2 (T-217): regenerates the machine-read certificate block and the
# prose certificate sentence in docs/ROADMAP_BZMAG_CHECKPOINT.md from the
# release pointer, the newest EVIDENCE certificate entry and the live git
# uncertified-implementation delta. Identity fields are generated, never
# hand-edited; tools/Test-ReleaseIdentity.ps1 fails the tree when they drift.
# NS17 A2 (T-239): the prose sections are delimited by explicit GENERATED
# markers, not prose regexes. The old livePattern/certPattern matched zero
# times against the archived NS16 checkpoint (a "Branch" prefix before
# Latest source revision, a descriptive suffix after the certificate
# revision) yet the generator still reported PASS -- a confirmed
# false-green. Now exactly one of each marker pair must exist; missing,
# duplicate or malformed boundaries throw before any write.
# Source is ASCII-only so Windows PowerShell 5.1 (which reads BOM-less files
# as ANSI) parses it identically to PowerShell 7; files are read and written
# as explicit UTF-8, and publication is a same-volume atomic File.Replace
# (with File.Move fallback only when no destination exists yet) so a
# validation failure or interruption never leaves partial output.

$ErrorActionPreference = 'Stop'

if (-not $Repo) {
    $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
}
$checkpointPath = Join-Path $Repo 'docs/ROADMAP_BZMAG_CHECKPOINT.md'
$pointerPath = Join-Path $Repo 'BZ_MAP_MAG.release.json'
$evidencePath = Join-Path $Repo 'docs/EVIDENCE.md'

function Read-Utf8File([string] $Path) {
    return [IO.File]::ReadAllText($Path, (New-Object Text.UTF8Encoding($false)))
}
$script:GenBlockOpen = '<!-- bzmag.generated-current-state:begin -->'
$script:GenBlockClose = '<!-- bzmag.generated-current-state:end -->'
$script:GenCertOpen = '<!-- bzmag.generated-current-certificate:begin -->'
$script:GenCertClose = '<!-- bzmag.generated-current-certificate:end -->'
function Assert-GeneratedSection([string] $Text, [string] $Open, [string] $CloseMarker, [string] $Label) {
    $openCount = ([regex]::Matches($Text, [regex]::Escape($Open))).Count
    $closeCount = ([regex]::Matches($Text, [regex]::Escape($CloseMarker))).Count
    if ($openCount -ne 1 -or $closeCount -ne 1) {
        throw "Checkpoint generated section '$Label' must have exactly one begin and one end marker (found begin=$openCount end=$closeCount); refusing to guess."
    }
    if ($Text.IndexOf($CloseMarker) -lt $Text.IndexOf($Open)) {
        throw "Checkpoint generated section '$Label' end marker precedes its begin marker; refusing to guess."
    }
}
function Set-GeneratedSection([string] $Text, [string] $Open, [string] $CloseMarker, [string] $Body) {
    $a = $Text.IndexOf($Open) + $Open.Length
    $b = $Text.IndexOf($CloseMarker)
    return $Text.Substring(0, $a) + "`r`n" + $Body + "`r`n" + $Text.Substring($b)
}
function Invoke-GitQuiet([string] $RepoDir, [string[]] $GitArgs) {
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $text = & git -C $RepoDir @GitArgs 2>$null | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    return @{ Text = $text; Code = $code }
}

foreach ($required in @($pointerPath, $evidencePath, $checkpointPath)) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) {
        throw "Required checkpoint input is missing: $required"
    }
}
$pointer = (Read-Utf8File $pointerPath | ConvertFrom-Json)
$certFull = [string] $pointer.sourceRevision
if ($certFull -notmatch '^[0-9a-f]{40}$') { throw "Pointer sourceRevision is not a full git SHA: $certFull" }
$certShort = $certFull.Substring(0, 7)

if ($CertificatePassCount -notmatch '^\d+$') { throw "CertificatePassCount must be numeric: $CertificatePassCount" }
if ($CertificateRunId -notmatch '^bzmag-accept-[0-9a-f]{32}$') { throw "CertificateRunId must be bzmag-accept-<32hex>: $CertificateRunId" }
$CertificateMasterLogSha256 = $CertificateMasterLogSha256.ToUpperInvariant()
if ($CertificateMasterLogSha256 -notmatch '^[0-9A-F]{64}$') { throw 'CertificateMasterLogSha256 must be a 64-hex SHA-256.' }

$headResult = Invoke-GitQuiet $Repo @('rev-parse', 'HEAD')
$headFull = $headResult.Text.Trim()
if ($headResult.Code -ne 0 -or $headFull -notmatch '^[0-9a-f]{40}$') {
    throw 'git HEAD is not resolvable; refusing to mint a checkpoint block.'
}
$headShort = $headFull.Substring(0, 7)
$ancestorResult = Invoke-GitQuiet $Repo @('merge-base', '--is-ancestor', $certFull, $headFull)
if ($ancestorResult.Code -ne 0) {
    throw "Certified revision $certShort is not an ancestor of HEAD; refusing to mint a checkpoint block."
}
$deltaFiles = @()
if ($headFull -ne $certFull) {
    # NS18 Wave B (T-251): same scope and machine format as the validator
    # (tools/Test-ReleaseIdentity.ps1) so declared == computed by
    # construction: -z name list plus -z name-status (a rename contributes
    # BOTH paths; --name-only alone silently drops the source path).
    $deltaScope = @('app/', 'tools/', 'app/export_presets.cfg', 'app/project.godot')
    $deltaResult = Invoke-GitQuiet $Repo (@('diff', '--name-only', '-z', "$certFull..$headFull", '--') + $deltaScope)
    if ($deltaResult.Code -ne 0) { throw 'git diff for the uncertified delta failed; refusing to guess.' }
    $nsResult = Invoke-GitQuiet $Repo (@('diff', '--name-status', '-z', "$certFull..$headFull", '--') + $deltaScope)
    if ($nsResult.Code -ne 0) { throw 'git diff --name-status for the uncertified delta failed; refusing to guess.' }
    $deltaSet = @{}
    foreach ($entry in @(($deltaResult.Text.Trim() -split "`0" | Where-Object { $_ -ne '' } | ForEach-Object { $_.Trim().Replace([char]92, '/') }))) { $deltaSet[$entry] = $true }
    $nsTokens = @($nsResult.Text.Trim() -split "`0" | Where-Object { $_ -ne '' } | ForEach-Object { $_.Trim() })
    $ti = 0
    while ($ti -lt $nsTokens.Count) {
        $tok = $nsTokens[$ti]
        if ($tok -match '^[RC]\d*$' -and ($ti + 2) -lt $nsTokens.Count) {
            $deltaSet[($nsTokens[$ti + 1]).Replace([char]92, '/')] = $true
            $deltaSet[($nsTokens[$ti + 2]).Replace([char]92, '/')] = $true
            $ti += 3
        } elseif ($tok -match '^[MADTUXB]$' -and ($ti + 1) -lt $nsTokens.Count) {
            $deltaSet[($nsTokens[$ti + 1]).Replace([char]92, '/')] = $true
            $ti += 2
        } else {
            throw "Unparseable git diff --name-status token '$tok'; refusing to guess the delta."
        }
    }
    $deltaFiles = @(($deltaSet.Keys | Sort-Object))
}

$evidence = Read-Utf8File $evidencePath
$evSections = [regex]::Matches($evidence, '(?m)^### T-\d+.*?(?=^### T-\d+|\z)', [System.Text.RegularExpressions.RegexOptions]::Singleline)
$newestCert = $null
for ($i = $evSections.Count - 1; $i -ge 0; $i--) {
    if ($evSections[$i].Value -match 'READY_FOR_RELEASE' -and $evSections[$i].Value -match 'PASS=\d+') {
        $newestCert = $evSections[$i].Value
        break
    }
}
if ($null -eq $newestCert) { throw 'EVIDENCE.md has no RELEASE certificate section to regenerate from.' }
$evPassMatch = [regex]::Match($newestCert, 'VERDICT=READY_FOR_RELEASE, PASS=(\d+)')
if (-not $evPassMatch.Success) { throw 'Newest EVIDENCE certificate has no PASS count to regenerate from.' }
$evPass = $evPassMatch.Groups[1].Value
if ($CertificatePassCount -ne $evPass) { throw "CertificatePassCount $CertificatePassCount disagrees with the newest EVIDENCE certificate PASS=$evPass; refusing to mint a checkpoint block." }
if (-not $newestCert.Contains($CertificateRunId)) { throw 'Newest EVIDENCE certificate does not record the certificate run id; refusing to mint a checkpoint block.' }
if (-not $newestCert.Contains($CertificateMasterLogSha256)) { throw 'Newest EVIDENCE certificate does not record the certificate master log hash; refusing to mint a checkpoint block.' }
$evTimeoutMatch = [regex]::Match($newestCert, '-StageTimeoutMs (\d+)')
if (-not $evTimeoutMatch.Success) { throw 'Newest EVIDENCE certificate has no StageTimeoutMs invocation to derive from.' }
$evTimeout = $evTimeoutMatch.Groups[1].Value
$evGpuText = if ($newestCert -match '-WithGpu') { '-WithGpu ' } else { '' }
# NS17 final-boundary fix: SKIPPED count is derived from the newest
# certificate like PASS/timeout/GPU — never hardcoded (the NS16 generator
# froze SKIPPED=2 in prose while the machine block stayed correct).
$evSkippedMatch = [regex]::Match($newestCert, 'BLOCKED=0\s+SKIPPED=(\d+)')
if (-not $evSkippedMatch.Success) { throw 'Newest EVIDENCE certificate has no SKIPPED count to derive from.' }
$evSkipped = $evSkippedMatch.Groups[1].Value
# NS18 Wave D (T-251): FAIL/TIMEOUT/BLOCKED counts and the readiness/native/
# artifact facts are derived from the same newest certificate — never
# hardcoded (the NS17 sentence froze FAIL=0 TIMEOUT=0 BLOCKED=0,
# nativeVerification.status=NOT_REQUESTED, syntheticReadiness=true and
# artifact.verified=true). A certificate that omits any fact fails closed
# instead of letting the generator invent it.
function Get-EvidenceCount([string] $Name) {
    $countMatch = [regex]::Match($newestCert, ($Name + '=(\d+)'))
    if (-not $countMatch.Success) { throw "Newest EVIDENCE certificate has no $Name count to derive from." }
    return $countMatch.Groups[1].Value
}
$evFail = Get-EvidenceCount 'FAIL'
$evTimeoutCount = Get-EvidenceCount 'TIMEOUT'
$evBlocked = Get-EvidenceCount 'BLOCKED'
$evStrictMatch = [regex]::Match($newestCert, 'strictReleaseReady=(true|false)')
if (-not $evStrictMatch.Success) { throw 'Newest EVIDENCE certificate has no syntheticReadiness.strictReleaseReady fact to derive from.' }
$evStrict = $evStrictMatch.Groups[1].Value
$evNativeMatch = [regex]::Match($newestCert, 'nativeVerification\.status=([A-Z_]+)')
if (-not $evNativeMatch.Success) { throw 'Newest EVIDENCE certificate has no nativeVerification.status fact to derive from.' }
$evNative = $evNativeMatch.Groups[1].Value
$evArtifactVerifiedMatch = [regex]::Match($newestCert, 'artifact\.verified=(true|false)')
if (-not $evArtifactVerifiedMatch.Success) { throw 'Newest EVIDENCE certificate has no artifact.verified fact to derive from.' }
$evArtifactVerified = $evArtifactVerifiedMatch.Groups[1].Value

$block = [ordered]@{
    sourceRevision    = $certFull
    buildRevision     = [string] $pointer.buildRevision
    sourceDigest      = [string] $pointer.sourceDigest
    artifactDigest    = [string] $pointer.artifactDigest
    pckSha256         = [string] $pointer.pckSha256
    exeSha256         = [string] $pointer.exeSha256
    helpersDigest     = [string] $pointer.helpersDigest
    passCount         = $CertificatePassCount
    runId             = $CertificateRunId
    masterLogSha256   = $CertificateMasterLogSha256
    uncertifiedDelta  = @($deltaFiles)
}
$blockLine = '<!-- bzmag.release-certificate:' + ($block | ConvertTo-Json -Compress) + ' -->'

$emDash = [char]0x2014
$arrow = [char]0x2192
if ($deltaFiles.Count -gt 0) {
    $deltaText = ($deltaFiles | ForEach-Object { '`' + $_ + '`' }) -join ', '
} else {
    $deltaText = 'none ' + $emDash + ' HEAD implementation equals the certified tree'
}
# Generated prose carries NO literal dollar signs at all (values render
# bare, without backtick code spans): a dollar in expandable-string output
# is one escaping mistake away from an unexpanded variable reference.
# The unexpanded-variable guard below independently fails publication if
# any generator variable name survives into a body.
$prose = @(
    "- **Latest source revision:** generated from git at validation time (HEAD begins $headShort)."
    "  **Latest certified implementation revision:** $certShort ($certFull)."
    "  **Certified artifact:** $($pointer.buildRevision) $emDash sourceDigest"
    "  $($pointer.sourceDigest), artifactDigest"
    "  $($pointer.artifactDigest), PCK"
    "  $($pointer.pckSha256), EXE"
    "  $($pointer.exeSha256), helpers"
    "  $($pointer.helpersDigest) (see BZ_MAP_MAG.release.json,"
    "  bzmag.release-pointer/2)."
    "  **Uncertified implementation delta past the certificate:** $deltaText."
) -join "`n"

$certSentence = @(
    "- **Current certificate ($certShort):** tools/Test-Acceptance.ps1 -Level RELEASE"
    "  ${evGpuText}-StageTimeoutMs $evTimeout on clean $certShort $arrow"
    "  VERDICT=READY_FOR_RELEASE PASS=$evPass FAIL=$evFail TIMEOUT=$evTimeoutCount BLOCKED=$evBlocked SKIPPED=$evSkipped (the reason-coded"
    "  opt-in GAME rows; nativeVerification.status=$evNative,"
    "  syntheticReadiness.strictReleaseReady=$evStrict, artifact.verified=$evArtifactVerified, run"
    "  $CertificateRunId, master godot.log SHA-256"
    "  $CertificateMasterLogSha256). Older certificates are superseded history;"
    "  full records in docs/EVIDENCE.md."
) -join "`n"

# Normalized line endings: the checkpoint is a CRLF file on disk; regenerating
# LF-only bodies would churn the whole diff. All replacements below work on
# the normalized text and the file is written back CRLF.
$text = (Read-Utf8File $checkpointPath) -replace "`r`n", "`n"
$blockPattern = '(?m)^<!-- bzmag\.release-certificate:.* -->$'
$blockMatches = [regex]::Matches($text, $blockPattern)
if ($blockMatches.Count -ne 1) {
    throw "Checkpoint must carry exactly one bzmag.release-certificate block (found $($blockMatches.Count)); refusing to guess."
}
$text = [regex]::Replace($text, $blockPattern, [System.Text.RegularExpressions.MatchEvaluator] { param($m) $blockLine }, 1)

Assert-GeneratedSection $text $script:GenBlockOpen $script:GenBlockClose 'current-state'
Assert-GeneratedSection $text $script:GenCertOpen $script:GenCertClose 'current-certificate'
$text = Set-GeneratedSection $text $script:GenBlockOpen $script:GenBlockClose ($prose -replace "`r`n", "`n")
$text = Set-GeneratedSection $text $script:GenCertOpen $script:GenCertClose ($certSentence -replace "`r`n", "`n")

# Never emit an unexpanded variable: the generated bodies must not contain a
# literal PowerShell variable reference (the NS16 backtick-escape defect class).
foreach ($body in @($prose, $certSentence)) {
    if ($body -match '\$(headShort|certShort|certFull|evTimeout|evPass|CertificateRunId|CertificateMasterLogSha256|deltaText|pointer)\b') {
        throw "Generated checkpoint body contains an unexpanded variable reference ($($Matches[1])); refusing to publish."
    }
}
$text = $text -replace "`r(?!\n)|(?<!\r)\n", "`r`n"

# Same-volume atomic publication: write the complete new content to an owned
# temp file beside the destination, flush it, then File.Replace onto the
# destination (atomic rename on NTFS). File.Copy+overwrite truncates the
# destination in place and is NOT atomic. Replace requires an existing
# destination; the Move fallback only covers first creation. The backup file
# Replace leaves behind is ours alone and is removed in finally; an
# unrelated temp file is never touched.
$tmpPath = $checkpointPath + '.tmp-' + [guid]::NewGuid().ToString('N')
$bakPath = $tmpPath + '.bak'
try {
    [IO.File]::WriteAllText($tmpPath, $text, (New-Object Text.UTF8Encoding($false)))
    $stream = [IO.File]::OpenWrite($tmpPath)
    try { $stream.Flush($true) } finally { $stream.Close() }
    if (Test-Path -LiteralPath $checkpointPath -PathType Leaf) {
        [IO.File]::Replace($tmpPath, $checkpointPath, $bakPath, $true)
    } else {
        [IO.File]::Move($tmpPath, $checkpointPath)
    }
} finally {
    if (Test-Path -LiteralPath $bakPath -PathType Leaf) { Remove-Item -LiteralPath $bakPath -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $tmpPath -PathType Leaf) { Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue }
}
Write-Output "PASS: checkpoint certificate regenerated for $($pointer.buildRevision) (pass=$CertificatePassCount run=$CertificateRunId delta=$($deltaFiles.Count) file(s))"
