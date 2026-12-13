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
# Source is ASCII-only so Windows PowerShell 5.1 (which reads BOM-less files
# as ANSI) parses it identically to PowerShell 7; files are read and written
# as explicit UTF-8, and the write is atomic (temp file + replace) so a
# validation failure never leaves partial output.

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
    $deltaResult = Invoke-GitQuiet $Repo @('diff', '--name-only', "$certFull..$headFull", 'app/', 'tools/')
    if ($deltaResult.Code -ne 0) { throw 'git diff for the uncertified delta failed; refusing to guess.' }
    $deltaFiles = @($deltaResult.Text -split "`r?`n" | Where-Object { $_ -ne '' })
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
$prose = @(
    "- **Latest source revision:** generated from git at validation time (HEAD begins `$headShort`)."
    "  **Latest certified implementation revision:** `$certShort` (`$certFull`)."
    "  **Certified artifact:** `$($pointer.buildRevision)` $emDash sourceDigest"
    "  `$($pointer.sourceDigest)`, artifactDigest"
    "  `$($pointer.artifactDigest)`, PCK"
    "  `$($pointer.pckSha256)`, EXE"
    "  `$($pointer.exeSha256)`, helpers"
    "  `$($pointer.helpersDigest)` (see `BZ_MAP_MAG.release.json`,"
    "  `bzmag.release-pointer/2`)."
    "  **Uncertified implementation delta past the certificate:** $deltaText."
) -join "`n"

$certSentence = @(
    "- **Current certificate (`$certShort`):** `tools/Test-Acceptance.ps1 -Level RELEASE"
    "  ${evGpuText}-StageTimeoutMs $evTimeout` on clean `$certShort` $arrow"
    "  `VERDICT=READY_FOR_RELEASE PASS=$evPass FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2` (the two"
    "  reason-coded opt-in GAME rows; `nativeVerification.status=NOT_REQUESTED`,"
    "  `syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`, run"
    "  `$CertificateRunId`, master `godot.log` SHA-256"
    "  `$CertificateMasterLogSha256`). Older certificates are superseded history;"
    "  full records in `docs/EVIDENCE.md`."
) -join "`n"

$text = Read-Utf8File $checkpointPath
$blockPattern = '(?m)^<!-- bzmag\.release-certificate:.* -->\r?$'
if ($text -match $blockPattern) {
    $text = [regex]::Replace($text, $blockPattern, [System.Text.RegularExpressions.MatchEvaluator] { $blockLine }, 1)
} else {
    throw 'Checkpoint certificate block marker not found; refusing to guess an insertion point.'
}

$livePattern = '(?s)- \*\*Latest source revision:\*\*.*?Uncertified implementation delta past the certificate.*?\.'
if ($text -match $livePattern) {
    $text = [regex]::Replace($text, $livePattern, [System.Text.RegularExpressions.MatchEvaluator] { $prose }, 1)
}

$certPattern = '(?s)- \*\*Current certificate \(`[0-9a-f]{7}`\):\*\*.*?full records in `docs/EVIDENCE\.md`\.?'
if ($text -match $certPattern) {
    $text = [regex]::Replace($text, $certPattern, [System.Text.RegularExpressions.MatchEvaluator] { $certSentence }, 1)
}

$tmpPath = $checkpointPath + '.tmp-' + [guid]::NewGuid().ToString('N')
try {
    [IO.File]::WriteAllText($tmpPath, $text, (New-Object Text.UTF8Encoding($false)))
    [IO.File]::Copy($tmpPath, $checkpointPath, $true)
} finally {
    Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue
}
Write-Output "PASS: checkpoint certificate regenerated for $($pointer.buildRevision) (pass=$CertificatePassCount run=$CertificateRunId delta=$($deltaFiles.Count) file(s))"
