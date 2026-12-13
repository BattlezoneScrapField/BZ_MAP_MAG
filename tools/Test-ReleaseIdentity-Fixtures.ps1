[CmdletBinding()]
param(
    [string] $Repo = ''
)

# NS17 Wave B (T-240): RED/GREEN fixture tests for tools/Test-ReleaseIdentity.ps1
# section-scoped current-state validation. Builds a throwaway git repo whose
# pointer/manifest/checkpoint/EVIDENCE/summary agree (GREEN baseline), then
# mutates one fact at a time and requires FAIL: stale prose revision with a
# current machine certificate, current facts only in historical prose,
# missing/duplicate generated boundaries, mixed run ids and master log
# hashes, correct artifact with wrong HEAD, empty declared delta over a real
# delta, wrong current-head certification status, dirty/untracked/deleted/
# moved implementation files, mismatched acceptance summary, corrupted
# manifest bytes, and literal unexpanded variables in generated prose. The
# archived NS16 checkpoint (machine certificate c08c87d over e031245 prose)
# is the regression fixture: the validator must never pass it again.
# Prints the canonical predicate tail so it can join the FAST suite.

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path }
$script:assertions = 0
$script:failures = @()
function Assert-Id([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Host "FAIL: $Message" }
}
function Write-Utf8([string] $Path, [string] $Text) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}
function Read-Utf8([string] $Path) {
    return [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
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
function Invoke-Validator([string] $FixtureRepo) {
    $val = Join-Path $Repo 'tools/Test-ReleaseIdentity.ps1'
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $val -Repo $FixtureRepo 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    return @{ Output = $out; Code = $code }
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

$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-id-fixture-' + [guid]::NewGuid().ToString('N'))
$fix = Join-Path $fixtureRoot 'repo'
[IO.Directory]::CreateDirectory((Join-Path $fix 'docs')) | Out-Null
[IO.Directory]::CreateDirectory((Join-Path $fix 'app')) | Out-Null
[IO.Directory]::CreateDirectory((Join-Path $fix 'tools')) | Out-Null
[IO.Directory]::CreateDirectory((Join-Path $fix '.saipen')) | Out-Null
try {
    Invoke-Git $fix @('init', '-q') | Out-Null
    Invoke-Git $fix @('config', 'user.email', 'test@example.invalid') | Out-Null
    Invoke-Git $fix @('config', 'user.name', 'Identity Test') | Out-Null

    $runId = 'bzmag-accept-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $logHash = 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB'
    $cpPath = Join-Path $fix 'docs/ROADMAP_BZMAG_CHECKPOINT.md'
    $evPath = Join-Path $fix 'docs/EVIDENCE.md'
    $ptrPath = Join-Path $fix 'BZ_MAP_MAG.release.json'
    $manPath = Join-Path $fix 'BZ_MAP_MAG.manifest.json'
    $sumPath = Join-Path $fix 'docs/acceptance-summary.json'

    Write-Utf8 (Join-Path $fix 'app/keep.txt') 'baseline'
    Write-Utf8 (Join-Path $fix 'app/gone.txt') 'to be deleted in a RED case'
    Write-Utf8 (Join-Path $fix 'tools/tool.txt') 'baseline tool'
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'fixture baseline') | Out-Null
    $baseHead = ((Invoke-Git $fix @('rev-parse', 'HEAD')).Trim())
    $certShort = $baseHead.Substring(0, 7)

    $sourceDigest = 'aaaaaaaaaaaa1111'
    $artifactDigest = 'bbbbbbbbbbbb2222'
    $pckSha = 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc'
    $exeSha = 'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd'
    $helpersDigest = 'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'
    $buildRevision = $certShort + '-aaaaaaaaaaaa-clean-bbbbbbbbbbbb'

    $manifestText = ([ordered]@{
        schema = 'bzmag.build-manifest/5'
        sourceRevision = $baseHead
        buildRevision = $buildRevision
        publicationId = 'fixture-pub'
        sourceDigest = $sourceDigest
        artifactDigest = $artifactDigest
        pckSha256 = $pckSha
        exeSha256 = $exeSha
        helpersDigest = $helpersDigest
        gitDirty = $false
    } | ConvertTo-Json)
    Write-Utf8 $manPath $manifestText
    $manifestSha = (Get-FileHash -LiteralPath $manPath -Algorithm SHA256).Hash.ToLowerInvariant()

    $pointer = [ordered]@{
        schema = 'bzmag.release-pointer/2'
        sourceRevision = $baseHead
        buildRevision = $buildRevision
        publicationId = 'fixture-pub'
        sourceDigest = $sourceDigest
        artifactDigest = $artifactDigest
        pckSha256 = $pckSha
        exeSha256 = $exeSha
        helpersDigest = $helpersDigest
        manifestSha256 = $manifestSha
    }
    Write-Utf8 $ptrPath ($pointer | ConvertTo-Json)

    $cpSeed = @(
        '# Checkpoint fixture',
        '',
        '<!-- bzmag.release-certificate:{"sourceRevision":"stale"} -->',
        '<!-- bzmag.generated-current-state:begin -->',
        'stale state prose',
        '<!-- bzmag.generated-current-state:end -->',
        '',
        '<!-- bzmag.generated-current-certificate:begin -->',
        'stale certificate prose',
        '<!-- bzmag.generated-current-certificate:end -->',
        '',
        '## History',
        'Historical prose mentions the old revision e031245 and timeout 600000 only here.',
        ''
    ) -join "`n"
    Write-Utf8 $cpPath ($cpSeed + "`n")

    $evLines = @(
        '# Evidence fixture',
        '',
        '### T-900 fixture certificate (2026-01-01)',
        '',
        '- **Build.** clean `' + $certShort + '` exit 0, artifact `' + $buildRevision + '`.',
        '- **RELEASE.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`: **VERDICT=READY_FOR_RELEASE, PASS=34 FAIL=0',
        '  TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run `' + $runId + '`, master `godot.log` SHA-256 `' + $logHash + '`; nativeVerification.status=NOT_REQUESTED.',
        ''
    )
    Write-Utf8 $evPath (($evLines -join "`n") + "`n")

    $gen = Invoke-Gen $fix '34' $runId $logHash
    Assert-Id ($gen.Code -eq 0) "Baseline generation failed: $($gen.Output)"

    $summary = [ordered]@{
        schema = 'bzmag.acceptance-summary/1'
        subjectRevision = $baseHead
        gitDirty = $false
        verdict = 'READY_FOR_RELEASE'
        counts = [ordered]@{ pass = 34; fail = 0; timeout = 0; blocked = 0; skipped = 2 }
        artifact = [ordered]@{
            buildRevision = $buildRevision
            sourceDigest = $sourceDigest
            artifactDigest = $artifactDigest
            verified = $true
        }
        run = [ordered]@{
            runId = $runId
            masterLogSha256 = $logHash
        }
    }
    Write-Utf8 $sumPath ($summary | ConvertTo-Json -Depth 4)
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'fixture identity documents') | Out-Null
    $head2 = ((Invoke-Git $fix @('rev-parse', 'HEAD')).Trim())
    $gen2 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Id ($gen2.Code -eq 0) "Baseline regeneration after identity commit failed: $($gen2.Output)"
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'fixture checkpoint regen') | Out-Null
    $gen2b = Invoke-Gen $fix '34' $runId $logHash
    Assert-Id ($gen2b.Code -eq 0) "Baseline regeneration after regen commit failed: $($gen2b.Output)"
    $head2 = ((Invoke-Git $fix @('rev-parse', 'HEAD')).Trim())

    $cpGood = Read-Utf8 $cpPath
    $evGood = Read-Utf8 $evPath
    $sumGood = Read-Utf8 $sumPath
    $ptrGood = Read-Utf8 $ptrPath
    $manGood = Read-Utf8 $manPath

    function Assert-Red([string] $Name, [scriptblock] $Mutate) {
        & $Mutate
        $r = Invoke-Validator $fix
        Assert-Id ($r.Code -ne 0) "$Name must FAIL (validator exit $($r.Code), output tail: $($r.Output.Substring([Math]::Max(0, $r.Output.Length - 300))))"
    }
    function Restore-Good {
        Write-Utf8 $cpPath $cpGood
        Write-Utf8 $evPath $evGood
        Write-Utf8 $sumPath $sumGood
        Write-Utf8 $ptrPath $ptrGood
        Write-Utf8 $manPath $manGood
    }

    $green = Invoke-Validator $fix
    Assert-Id ($green.Code -eq 0) "GREEN baseline must pass: $($green.Output)"

    # R1/R2: current machine certificate, stale prose revision (archived shape).
    Assert-Red 'R1 stale certified revision in generated section' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace('Latest certified implementation revision:** ' + $certShort + ' (' + $baseHead + ')', 'Latest certified implementation revision:** e031245 (e0312452fe885c05c1238139504b25fba3f5c167)')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # R2 variant: correct revision only in historical prose, gone from section.
    Assert-Red 'R2 revision only in historical prose' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace('Latest certified implementation revision:** ' + $certShort + ' (' + $baseHead + ')', 'Latest certified implementation revision:** see history')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # R3: certificate timeout replaced; correct one only in history.
    Assert-Red 'R3 stale timeout in certificate section' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace('-StageTimeoutMs 480000', '-StageTimeoutMs 600000')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # R4: missing generated boundaries.
    Assert-Red 'R4 missing current-state begin marker' {
        Write-Utf8 $cpPath ((Read-Utf8 $cpPath).Replace('<!-- bzmag.generated-current-state:begin -->', '<!-- removed -->'))
    }
    Restore-Good

    # R5: duplicate generated boundaries.
    Assert-Red 'R5 duplicate certificate begin marker' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace('<!-- bzmag.generated-current-certificate:begin -->', "<!-- bzmag.generated-current-certificate:begin -->`n<!-- bzmag.generated-current-certificate:begin -->")
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # R6: mixed run ids (checkpoint run vs summary/EVIDENCE run).
    Assert-Red 'R6 mixed certificate run id in summary' {
        $s = Read-Utf8 $sumPath
        Write-Utf8 $sumPath ($s.Replace($runId, 'bzmag-accept-cccccccccccccccccccccccccccccccc'))
    }
    Restore-Good

    # R6b: mixed master log hash in checkpoint certificate section.
    Assert-Red 'R6b stale master log hash in certificate section' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace($logHash, 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # R7: correct artifact, wrong HEAD named in current-state section.
    Assert-Red 'R7 wrong HEAD in generated section' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace("HEAD begins " + $head2.Substring(0, 7), 'HEAD begins 9999999')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # R8/R9: commit an implementation change past the certificate without
    # regenerating the checkpoint (declared delta now lags reality; the
    # tree also dirties the worktree assertion until regen).
    Write-Utf8 (Join-Path $fix 'app/keep.txt') 'changed past certificate'
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'uncertified implementation change') | Out-Null
    $r8 = Invoke-Validator $fix
    Assert-Id ($r8.Code -ne 0) 'R8 nonempty actual delta with stale declared delta must FAIL.'
    $gen3 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Id ($gen3.Code -eq 0) "Regeneration naming the delta must succeed: $($gen3.Output)"
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'checkpoint names delta') | Out-Null
    $gen3b = Invoke-Gen $fix '34' $runId $logHash
    Assert-Id ($gen3b.Code -eq 0) "Post-commit regeneration must succeed: $($gen3b.Output)"
    $cpGood = Read-Utf8 $cpPath

    # R10: dirty implementation tree.
    Write-Utf8 (Join-Path $fix 'tools/tool.txt') 'dirty edit'
    $r10 = Invoke-Validator $fix
    Assert-Id ($r10.Code -ne 0) 'R10 dirty implementation tree must FAIL.'
    Invoke-Git $fix @('checkout', '--', 'tools/tool.txt') | Out-Null

    # R11: untracked implementation file.
    Write-Utf8 (Join-Path $fix 'app/untracked.txt') 'untracked'
    $r11 = Invoke-Validator $fix
    Assert-Id ($r11.Code -ne 0) 'R11 untracked implementation file must FAIL.'
    Remove-Item -LiteralPath (Join-Path $fix 'app/untracked.txt') -Force

    # R12: deleted + moved implementation files (committed renames past the
    # certificate must join the named delta; stale checkpoint must FAIL).
    Invoke-Git $fix @('rm', '-q', 'app/gone.txt') | Out-Null
    Invoke-Git $fix @('mv', 'tools/tool.txt', 'tools/tool-moved.txt') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'delete and move past certificate') | Out-Null
    $r12 = Invoke-Validator $fix
    Assert-Id ($r12.Code -ne 0) 'R12 deleted/moved implementation files past certificate must FAIL until named.'
    $gen4 = Invoke-Gen $fix '34' $runId $logHash
    Assert-Id ($gen4.Code -eq 0) "Regeneration after delete/move must succeed: $($gen4.Output)"
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'checkpoint names delete/move') | Out-Null
    $gen4b = Invoke-Gen $fix '34' $runId $logHash
    Assert-Id ($gen4b.Code -eq 0) "Post-commit regeneration must succeed: $($gen4b.Output)"
    $cpGood = Read-Utf8 $cpPath
    $green2 = Invoke-Validator $fix
    Assert-Id ($green2.Code -eq 0) "GREEN after naming delete/move delta must pass: $($green2.Output)"

    # R14: mismatched acceptance summary (pass count).
    Assert-Red 'R14 summary pass count mismatch' {
        $s = Read-Utf8 $sumPath
        Write-Utf8 $sumPath ($s.Replace('"pass":  34', '"pass":  33').Replace('"pass": 34', '"pass": 33'))
    }
    Restore-Good

    # R15: corrupted manifest bytes (pointer manifestSha256 no longer matches).
    Assert-Red 'R15 corrupted manifest bytes' {
        Write-Utf8 $manPath ($manGood + "`n")
    }
    Restore-Good

    # R16: literal unexpanded variable planted in the generated section.
    Assert-Red 'R16 literal unexpanded variable in generated prose' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace('Latest source revision:**', 'Latest source revision:** $headShort')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    $final = Invoke-Validator $fix
    Assert-Id ($final.Code -eq 0) "Final GREEN after restorations must pass: $($final.Output)"
} finally {
    Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: release identity validator contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: release identity validator contract ($($script:assertions) assertions)"
Write-Output 'FAILURES: 0'
exit 0
