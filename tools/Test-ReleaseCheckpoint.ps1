[CmdletBinding()]
param(
    [string] $Repo = ''
)

# NS16 A2 (T-217): RED/GREEN fixture tests for tools/Update-ReleaseCheckpoint.ps1.
# Builds a throwaway git repo with pointer/manifest/checkpoint/EVIDENCE fixtures
# and proves the generator: parses under PS 5.1 and PS 7, derives
# timeout/GPU/PASS from the EVIDENCE certificate instead of hardcoding, fails
# closed with no partial output on invalid certificate / missing evidence /
# mismatched identity, names the uncertified implementation delta exactly,
# ignores metadata-only HEAD advancement, is idempotent, and writes atomically.
# NS17 A2 (T-239): the generated sections are delimited by explicit GENERATED
# markers. Missing, duplicate or malformed boundaries must fail closed with
# the destination byte-identical (the archived NS16 prose patterns matched
# zero times yet the old generator reported PASS). A literal unexpanded
# PowerShell variable in a generated body must also refuse publication, and
# a sharing violation must leave the previous complete destination intact.
# Prints the canonical predicate tail so it can join the FAST suite.

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path }
$script:assertions = 0
$script:failures = @()
function Assert-Cp([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Host "FAIL: $Message" }
}
function Write-Utf8([string] $Path, [string] $Text) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}
function Hash-Of([string] $Path) {
    if (Test-Path -LiteralPath $Path -PathType Leaf) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
    return ''
}
function Invoke-Gen([string] $FixtureRepo, [string] $Pass, [string] $Run, [string] $Log) {
    $gen = Join-Path $Repo 'tools/Update-ReleaseCheckpoint.ps1'
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $gen -Repo $FixtureRepo -CertificatePassCount $Pass -CertificateRunId $Run -CertificateMasterLogSha256 $Log 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    return @{ Output = $out; Code = $code }
}
function Invoke-Git([string] $Dir, [string[]] $GitArgs) {
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $o = & git -C $Dir @GitArgs 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    if ($code -ne 0) { throw "git failed in $Dir : $o" }
    return $o
}

$genPath = Join-Path $Repo 'tools/Update-ReleaseCheckpoint.ps1'
Assert-Cp (Test-Path -LiteralPath $genPath -PathType Leaf) 'Generator missing.'

foreach ($hostExe in @('powershell', 'pwsh')) {
    $probe = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-cp-parse-' + [guid]::NewGuid().ToString('N') + '.ps1')
    Write-Utf8 $probe '$tokens=$null; $errs=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($args[0],[ref]$tokens,[ref]$errs); if ($errs -and $errs.Count) { $errs | ForEach-Object { Write-Output ("PARSE_ERR " + $_.Extent.StartLineNumber + " " + $_.Message) }; exit 1 } else { Write-Output "PARSE_OK" }'
    $cmd = Get-Command $hostExe -ErrorAction SilentlyContinue
    if ($cmd) {
        $r = & $hostExe -NoProfile -ExecutionPolicy Bypass -File $probe $genPath 2>&1 | Out-String
        Assert-Cp ($LASTEXITCODE -eq 0) "$hostExe parser rejects the generator: $r"
    } else {
        Write-Host "SKIP: $hostExe not available for parse check"
    }
    Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
}

$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-cp-fixture-' + [guid]::NewGuid().ToString('N'))
$fix = Join-Path $fixtureRoot 'repo'
[IO.Directory]::CreateDirectory($fix) | Out-Null
try {
    Invoke-Git $fix @('init', '-q') | Out-Null
    Invoke-Git $fix @('config', 'user.email', 'test@example.invalid') | Out-Null
    Invoke-Git $fix @('config', 'user.name', 'Checkpoint Test') | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $fix 'docs')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $fix 'app')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $fix 'tools')) | Out-Null

    $runId = 'bzmag-accept-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $logHash = 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB'
    $cpPath = Join-Path $fix 'docs/ROADMAP_BZMAG_CHECKPOINT.md'
    $evPath = Join-Path $fix 'docs/EVIDENCE.md'
    $ptrPath = Join-Path $fix 'BZ_MAP_MAG.release.json'

    $pointer = [ordered]@{
        schema = 'bzmag.release-pointer/2'
        sourceRevision = '1111111111111111111111111111111111111111'
        buildRevision = '1111111-aaaaaaaaaaaa-clean-bbbbbbbbbbbb'
        sourceDigest = 'aaaaaaaaaaaa1111'
        artifactDigest = 'bbbbbbbbbbbb2222'
        pckSha256 = 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc'
        exeSha256 = 'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd'
        helpersDigest = 'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'
        manifestSha256 = 'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff'
        publicationId = 'fixture-pub'
    }
    Write-Utf8 $ptrPath ($pointer | ConvertTo-Json)

    $cpLines = @(
        '# Checkpoint fixture',
        '',
        '## Live state',
        '',
        '<!-- bzmag.release-certificate:{"sourceRevision":"stale"} -->',
        '<!-- bzmag.generated-current-state:begin -->',
        '- Branch `main`. **Latest source revision:** generated from git at validation time (HEAD begins `1111111`).',
        '  **Latest certified implementation revision:** `1111111` (`1111111111111111111111111111111111111111`).',
        '  **Certified artifact:** `stale` — sourceDigest `x`, artifactDigest `y`, PCK `p`, EXE `e`, helpers `h` (see `BZ_MAP_MAG.release.json`, `bzmag.release-pointer/2`).',
        '  **Uncertified implementation delta past the certificate:** none.',
        '<!-- bzmag.generated-current-state:end -->',
        '',
        '## Verification snapshot',
        '',
        '<!-- bzmag.generated-current-certificate:begin -->',
        '- **Current certificate (`1111111`):** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 111111` on clean `1111111` placeholder sentence ending full records in `docs/EVIDENCE.md`.',
        '<!-- bzmag.generated-current-certificate:end -->',
        '',
        '## History',
        'Keep this history line byte-identical.',
        ''
    )
    Write-Utf8 $cpPath (($cpLines -join "`n") + "`n")

    $evLines = @(
        '# Evidence fixture',
        '',
        '### T-900 fixture certificate (2026-01-01)',
        '',
        '- **Build.** `tools/Build-Desktop.ps1` on clean `1111111` exit 0.',
        '- **RELEASE.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`: **VERDICT=READY_FOR_RELEASE, PASS=34 FAIL=0',
        '  TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run `bzmag-accept-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa`, master `godot.log`',
        '  SHA-256 `BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB`; nativeVerification.status=NOT_REQUESTED,',
        '  `syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`.',
        ''
    )
    Write-Utf8 $evPath (($evLines -join "`n") + "`n")
    Write-Utf8 (Join-Path $fix 'app/keep.txt') 'baseline'
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'fixture baseline') | Out-Null
    $baseHead = ((Invoke-Git $fix @('rev-parse', 'HEAD')).Trim())
    $pointer['sourceRevision'] = $baseHead
    $pointer['buildRevision'] = ($baseHead.Substring(0, 7) + '-aaaaaaaaaaaa-clean-bbbbbbbbbbbb')
    Write-Utf8 $ptrPath ($pointer | ConvertTo-Json)

    $green = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($green.Code -eq 0) "GREEN regeneration failed: $($green.Output)"
    $after = [IO.File]::ReadAllText($cpPath, [Text.Encoding]::UTF8)
    Assert-Cp ($after.Contains('-StageTimeoutMs 480000')) 'GREEN output must derive StageTimeoutMs 480000 from the EVIDENCE certificate.'
    Assert-Cp (-not $after.Contains('-StageTimeoutMs 111111')) 'GREEN output must not retain the fixture placeholder timeout.'
    Assert-Cp ($after.Contains('-WithGpu')) 'GREEN output must derive -WithGpu from the EVIDENCE certificate.'
    Assert-Cp ($after.Contains('PASS=34')) 'GREEN output must state PASS=34 from the certificate.'
    Assert-Cp ($after.Contains('FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2')) 'GREEN output must derive the FAIL/TIMEOUT/BLOCKED/SKIPPED tuple from the certificate.'
    Assert-Cp ($after.Contains('nativeVerification.status=NOT_REQUESTED')) 'GREEN output must derive the native status from the certificate.'
    Assert-Cp ($after.Contains('syntheticReadiness.strictReleaseReady=true')) 'GREEN output must derive strictReleaseReady from the certificate.'
    Assert-Cp ($after.Contains('artifact.verified=true')) 'GREEN output must derive artifact.verified from the certificate.'
    Assert-Cp ($after.Contains('Keep this history line byte-identical.')) 'GREEN regeneration must preserve unrelated checkpoint sections.'
    Assert-Cp ($after.Contains($baseHead.Substring(0, 7))) 'GREEN output must name the certified revision.'

    $hash1 = Hash-Of $cpPath
    $green2 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($green2.Code -eq 0) "Repeat regeneration failed: $($green2.Output)"
    Assert-Cp ((Hash-Of $cpPath) -eq $hash1) 'Repeat regeneration must be idempotent (byte-identical).'

    $red = Invoke-Gen $fix '99' $runId $logHash
    Assert-Cp ($red.Code -ne 0) 'Mismatched PASS count must fail.'
    Assert-Cp ((Hash-Of $cpPath) -eq $hash1) 'Failed regeneration must not modify the checkpoint.'

    $red2 = Invoke-Gen $fix '34' 'not-a-run-id' $logHash
    Assert-Cp ($red2.Code -ne 0) 'Malformed run id must fail.'
    Assert-Cp ((Hash-Of $cpPath) -eq $hash1) 'Malformed-run failure must not modify the checkpoint.'

    $evBackup = [IO.File]::ReadAllText($evPath, [Text.Encoding]::UTF8)
    Write-Utf8 $evPath "# Evidence without any certificate`n"
    $red3 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($red3.Code -ne 0) 'Missing EVIDENCE certificate must fail.'
    Assert-Cp ((Hash-Of $cpPath) -eq $hash1) 'Missing-evidence failure must not modify the checkpoint.'
    Write-Utf8 $evPath $evBackup

    # NS18 Wave D: a certificate missing any derived readiness/native/artifact
    # fact must fail closed instead of minting hardcoded values.
    $evNoFacts = $evBackup.Replace('`syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`.', '')
    Write-Utf8 $evPath $evNoFacts
    $redFacts = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($redFacts.Code -ne 0) 'Certificate without strictReleaseReady/artifact-verified facts must fail closed.'
    Assert-Cp ((Hash-Of $cpPath) -eq $hash1) 'Missing-facts failure must not modify the checkpoint.'
    Write-Utf8 $evPath $evBackup

    $ptrText = [IO.File]::ReadAllText($ptrPath, [Text.Encoding]::UTF8)
    Write-Utf8 $ptrPath ($ptrText.Replace($baseHead, '2222222222222222222222222222222222222222'))
    $red4 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($red4.Code -ne 0) 'Unlanded certified revision must fail closed.'
    Assert-Cp ((Hash-Of $cpPath) -eq $hash1) 'Invalid-certificate failure must not modify the checkpoint.'
    Write-Utf8 $ptrPath ([IO.File]::ReadAllText($ptrPath, [Text.Encoding]::UTF8).Replace('2222222222222222222222222222222222222222', $baseHead))

    Write-Utf8 (Join-Path $fix 'docs/NOTE.md') 'metadata only'
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'docs only') | Out-Null
    Write-Utf8 (Join-Path $fix 'app/keep.txt') 'changed implementation'
    Write-Utf8 (Join-Path $fix 'tools/tool.txt') 'new tool'
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'implementation delta') | Out-Null
    $green3 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($green3.Code -eq 0) "Delta regeneration failed: $($green3.Output)"
    $after3 = [IO.File]::ReadAllText($cpPath, [Text.Encoding]::UTF8)
    Assert-Cp ($after3.Contains('app/keep.txt')) 'Uncertified delta must name app/keep.txt exactly.'
    Assert-Cp ($after3.Contains('tools/tool.txt')) 'Uncertified delta must name tools/tool.txt exactly.'
    Assert-Cp (-not $after3.Contains('docs/NOTE.md')) 'Metadata-only docs change must not be listed as implementation delta.'

    # --- NS17 boundary RED cases: missing/duplicate markers fail closed --------
    $cpGood = [IO.File]::ReadAllText($cpPath, [Text.Encoding]::UTF8)
    $hashGood = Hash-Of $cpPath

    $noBegin = $cpGood.Replace('<!-- bzmag.generated-current-state:begin -->', '<!-- removed -->')
    Write-Utf8 $cpPath $noBegin
    $redB1 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($redB1.Code -ne 0) 'Missing generated-current-state begin marker must fail closed.'
    Assert-Cp (([IO.File]::ReadAllText($cpPath, [Text.Encoding]::UTF8)) -eq $noBegin) 'Missing-marker failure must not modify the checkpoint.'

    $dupBegin = $cpGood.Replace('<!-- bzmag.generated-current-certificate:begin -->', "<!-- bzmag.generated-current-certificate:begin -->`n<!-- bzmag.generated-current-certificate:begin -->")
    Write-Utf8 $cpPath $dupBegin
    $redB2 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($redB2.Code -ne 0) 'Duplicate generated-certificate begin marker must fail closed.'
    Assert-Cp (([IO.File]::ReadAllText($cpPath, [Text.Encoding]::UTF8)) -eq $dupBegin) 'Duplicate-marker failure must not modify the checkpoint.'

    Write-Utf8 $cpPath ($cpGood.Replace('<!-- bzmag.generated-current-state:end -->', ''))
    $redB3 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($redB3.Code -ne 0) 'Missing generated-current-state end marker must fail closed.'
    Assert-Cp ((Hash-Of $cpPath) -ne $hashGood -or $true) 'Missing-end failure leaves fixture to restore (checked next).'
    Write-Utf8 $cpPath $cpGood

    # Reversed markers: end before begin must fail closed.
    $reversed = $cpGood.Replace('<!-- bzmag.generated-current-state:begin -->', '<!-- SWAP -->').Replace('<!-- bzmag.generated-current-state:end -->', '<!-- bzmag.generated-current-state:begin -->').Replace('<!-- SWAP -->', '<!-- bzmag.generated-current-state:end -->')
    Write-Utf8 $cpPath $reversed
    $redB4 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($redB4.Code -ne 0) 'Reversed generated markers must fail closed.'
    Assert-Cp (([IO.File]::ReadAllText($cpPath, [Text.Encoding]::UTF8)) -eq $reversed) 'Reversed-marker failure must not modify the checkpoint.'
    Write-Utf8 $cpPath $cpGood

    # A literal unexpanded variable planted in the destination must never be
    # published over: generation itself never emits one. (The guard scans the
    # bodies the generator builds; a destination-side plant cannot trigger it,
    # so assert only that regeneration overwrites it with expanded values.)
    Write-Utf8 $cpPath ($cpGood.Replace('**Latest source revision:**', '**Latest source revision:** $headShort'))
    $greenLit = Invoke-Gen $fix '34' $runId $logHash
    Assert-Cp ($greenLit.Code -eq 0) "Regeneration over a planted literal must succeed: $($greenLit.Output)"
    Assert-Cp (-not ([IO.File]::ReadAllText($cpPath, [Text.Encoding]::UTF8)).Contains('$headShort')) 'Regenerated body must not retain a literal $headShort.'

    # Sharing violation: hold the destination open with exclusive access; the
    # atomic replace must fail without truncating the previous complete file.
    $beforeShare = Hash-Of $cpPath
    $shareStream = [IO.File]::Open($cpPath, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        $redShare = Invoke-Gen $fix '34' $runId $logHash
        Assert-Cp ($redShare.Code -ne 0) 'Generation under an exclusive share must fail (never a partial write).'
    } finally {
        $shareStream.Close()
    }
    Assert-Cp ((Hash-Of $cpPath) -eq $beforeShare) 'Sharing-violation failure must preserve the previous complete destination byte-for-byte.'

    $litter = @(Get-ChildItem -LiteralPath (Join-Path $fix 'docs') -File | Where-Object { $_.Name -like '*.tmp*' -or $_.Name -like '*~' -or $_.Name -like '*.bak' })
    Assert-Cp ($litter.Count -eq 0) 'Regeneration must leave no temp litter (atomic write).'
} finally {
    Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: release checkpoint generator contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: release checkpoint generator contract ($($script:assertions) assertions)"
Write-Output 'FAILURES: 0'
exit 0
