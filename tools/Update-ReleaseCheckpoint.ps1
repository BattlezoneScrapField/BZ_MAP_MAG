[CmdletBinding()]
param(
    [string] $Repo = '',
    # Certificate facts recorded by the canonical RELEASE run on the exact
    # pointer identity. Required: a checkpoint certificate block must never
    # be minted from prose memory.
    [Parameter(Mandatory = $true)] [string] $PassCount,
    [Parameter(Mandatory = $true)] [string] $RunId,
    [Parameter(Mandatory = $true)] [string] $MasterLogSha256
)

# NS15 A1 (T-209): regenerates the machine-read certificate block and the
# prose certificate sentence in docs/ROADMAP_BZMAG_CHECKPOINT.md from the
# release pointer, the newest EVIDENCE certificate entry and the live git
# uncertified-implementation delta. Identity fields are generated, never
# hand-edited; tools/Test-ReleaseIdentity.ps1 fails the tree when they drift.

$ErrorActionPreference = 'Stop'

if (-not $Repo) {
    $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
}
$checkpointPath = Join-Path $Repo 'docs/ROADMAP_BZMAG_CHECKPOINT.md'
$pointerPath = Join-Path $Repo 'BZ_MAP_MAG.release.json'
$evidencePath = Join-Path $Repo 'docs/EVIDENCE.md'

$pointer = (Get-Content -LiteralPath $pointerPath -Raw -Encoding UTF8 | ConvertFrom-Json)
$certFull = [string] $pointer.sourceRevision
$certShort = $certFull.Substring(0, 7)

if ($PassCount -notmatch '^\d+$') { throw "PassCount must be numeric: $PassCount" }
if ($RunId -notmatch '^bzmag-accept-[0-9a-f]{32}$') { throw "RunId must be bzmag-accept-<32hex>: $RunId" }
$MasterLogSha256 = $MasterLogSha256.ToUpperInvariant()
if ($MasterLogSha256 -notmatch '^[0-9A-F]{64}$') { throw "MasterLogSha256 must be a 64-hex SHA-256." }

$headFull = (& git -C $Repo rev-parse HEAD 2>$null | Out-String).Trim()
$headShort = if ($headFull.Length -ge 7) { $headFull.Substring(0, 7) } else { $headFull }
$deltaFiles = @()
if ($headFull -match '^[0-9a-f]{40}$' -and $headFull -ne $certFull) {
    & git -C $Repo merge-base --is-ancestor $certFull $headFull 2>$null
    if ($LASTEXITCODE -eq 0) {
        $deltaFiles = @(& git -C $Repo diff --name-only "$certFull..$headFull" 'app/' 'tools/' 2>$null)
    }
}

$block = [ordered]@{
    sourceRevision    = $certFull
    buildRevision     = [string] $pointer.buildRevision
    sourceDigest      = [string] $pointer.sourceDigest
    artifactDigest    = [string] $pointer.artifactDigest
    pckSha256         = [string] $pointer.pckSha256
    exeSha256         = [string] $pointer.exeSha256
    helpersDigest     = [string] $pointer.helpersDigest
    passCount         = $PassCount
    runId             = $RunId
    masterLogSha256   = $MasterLogSha256
    uncertifiedDelta  = @($deltaFiles)
}
$blockLine = '<!-- bzmag.release-certificate:' + ($block | ConvertTo-Json -Compress) + ' -->'

$deltaText = if ($deltaFiles.Count -gt 0) {
    ($deltaFiles | ForEach-Object { "`$_`" }) -join ', '
} else {
    'none — HEAD implementation equals the certified tree'
}
$prose = @(
    "- **Latest source revision:** generated from git at validation time (HEAD begins `$headShort`)."
    "  **Latest certified implementation revision:** `$certShort` (`$certFull`)."
    "  **Certified artifact:** `$($pointer.buildRevision)` — sourceDigest"
    "  `$($pointer.sourceDigest)`, artifactDigest"
    "  `$($pointer.artifactDigest)`, PCK"
    "  `$($pointer.pckSha256)`, EXE"
    "  `$($pointer.exeSha256)`, helpers"
    "  `$($pointer.helpersDigest)` (see `BZ_MAP_MAG.release.json`,"
    "  `bzmag.release-pointer/2`)."
    "  **Uncertified implementation delta past the certificate:** $deltaText."
) -join "`n"

$evidence = Get-Content -LiteralPath $evidencePath -Raw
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
if ($PassCount -ne $evPass) { throw "PassCount $PassCount disagrees with the newest EVIDENCE certificate PASS=$evPass; refusing to mint a checkpoint block." }
$certSentence = @(
    "- **Current certificate (`$certShort`):** `tools/Test-Acceptance.ps1 -Level RELEASE"
    "  -WithGpu -StageTimeoutMs 480000` on clean `$certShort` →"
    "  `VERDICT=READY_FOR_RELEASE PASS=$evPass FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2` (the two"
    "  reason-coded opt-in GAME rows; `nativeVerification.status=NOT_REQUESTED`,"
    "  `syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`, run"
    "  `$RunId`, master `godot.log` SHA-256"
    "  `$MasterLogSha256`). Older certificates are superseded history;"
    "  full records in `docs/EVIDENCE.md`."
) -join "`n"

$text = Get-Content -LiteralPath $checkpointPath -Raw

if ($text -match '(?m)^<!-- bzmag\.release-certificate:.* -->$') {
    $text = [regex]::Replace($text, '(?m)^<!-- bzmag\.release-certificate:.* -->$', [System.Text.RegularExpressions.MatchEvaluator] { $blockLine }, 1)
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

Set-Content -LiteralPath $checkpointPath -Value $text -Encoding UTF8 -NoNewline
Write-Output "PASS: checkpoint certificate regenerated for $($pointer.buildRevision) (pass=$PassCount run=$RunId delta=$($deltaFiles.Count) file(s))"
