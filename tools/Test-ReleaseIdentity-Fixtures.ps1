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

    # NS18 fixtures implement the real publication identities (not arbitrary
    # strings): artifactDigest recomputes from pck/exe/helpers, publicationId
    # equals buildRevision, and the manifest carries gitHead. The verdict
    # module is copied into the fixture repo so the validator derives the
    # known-stage inventory from the same single authority as production.
    Copy-Item -LiteralPath (Join-Path $Repo 'tools/Acceptance-Verdict.ps1') -Destination (Join-Path $fix 'tools/Acceptance-Verdict.ps1') -Force
    $sourceDigest = 'aaaaaaaaaaaa1111'
    $pckSha = 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc'
    $exeSha = 'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd'
    $helpersDigest = 'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'
    $artifactText = "bzmag-artifact/1`npck:$pckSha`nexe:$exeSha`nhelpers:$helpersDigest"
    $shaAlg = [Security.Cryptography.SHA256]::Create()
    try {
        $artifactDigest = ([BitConverter]::ToString($shaAlg.ComputeHash([Text.Encoding]::UTF8.GetBytes($artifactText)))).Replace('-', '').ToLowerInvariant()
    } finally { $shaAlg.Dispose() }
    $buildRevision = $certShort + '-aaaaaaaaaaaa-clean-' + $artifactDigest.Substring(0, 12)

    $manifestText = ([ordered]@{
        schema = 'bzmag.build-manifest/5'
        sourceRevision = $baseHead
        buildRevision = $buildRevision
        publicationId = $buildRevision
        sourceDigest = $sourceDigest
        artifactDigest = $artifactDigest
        pckSha256 = $pckSha
        exeSha256 = $exeSha
        helpersDigest = $helpersDigest
        gitDirty = $false
        gitHead = $baseHead
    } | ConvertTo-Json)
    Write-Utf8 $manPath $manifestText
    $manifestSha = (Get-FileHash -LiteralPath $manPath -Algorithm SHA256).Hash.ToLowerInvariant()

    $pointer = [ordered]@{
        schema = 'bzmag.release-pointer/2'
        sourceRevision = $baseHead
        buildRevision = $buildRevision
        publicationId = $buildRevision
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
        '- **RELEASE.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`: **VERDICT=READY_FOR_RELEASE, PASS=38 FAIL=0',
        '  TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run `' + $runId + '`, master `godot.log` SHA-256 `' + $logHash + '`; nativeVerification.status=NOT_REQUESTED,',
        '  `syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`.',
        ''
    )
    Write-Utf8 $evPath (($evLines -join "`n") + "`n")

    $gen = Invoke-Gen $fix '38' $runId $logHash
    Assert-Id ($gen.Code -eq 0) "Baseline generation failed: $($gen.Output)"

    # NS18 Wave C: the GREEN fixture implements the complete durable summary
    # schema (bzmag.acceptance-summary/1) the validator now binds exactly:
    # pointer copy, artifact copy, graphics partitions, readiness/native
    # blocks, invocation/level/timeout and a full 37-record stage inventory
    # whose recomputed aggregates equal every declared aggregate.
    $fixtureLogSha = 'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff'
    $fixtureStages = @()
    foreach ($stageName in @('acceptance-verdict','acceptance-graphics','bzn-layouts','autosave-store','draft-safety','mask-continuity','t80-texture-thumb-cache','t80-close-guard','t81-focus-loss','t81-open-cancel','t81-asset-truth','external-change','conflict-recovery','semantic-merge','merge-ui','object-merge','decoder-fuzz','playtest-assets','run-hygiene','terrain-workflow','compatibility-truth','object-authoring','env-and-mission','t80-wire-static-geometry','t81-wire-progressive','t82-view-mode-rebuild','object-gestures','t80-dock-persistence','perf-and-ui-battery','gpu-merge-metrics','stall-calibration','workspace-dock','beginner-journey','gui-journey','t80-ui-and-ux','t82-dock-matrix','interaction-audit','build-integrity')) {
        $fixtureStages += [ordered]@{ name = $stageName; status = 'PASS'; durationSec = 1.0; graphicsMode = 'powershell-no-window'; logSha256 = $fixtureLogSha; exitCode = 0; screenshotsPerformed = 0; screenshotsSkipped = 0 }
    }
    $fixtureStages += [ordered]@{ name = 'game-playtest'; status = 'SKIPPED_WITH_REASON'; durationSec = 0; graphicsMode = 'gpu-backed'; logSha256 = ''; exitCode = 0; screenshotsPerformed = 0; screenshotsSkipped = 0 }
    $fixtureStages += [ordered]@{ name = 'tile-texture-playtest'; status = 'SKIPPED_WITH_REASON'; durationSec = 0; graphicsMode = 'gpu-backed'; logSha256 = ''; exitCode = 0; screenshotsPerformed = 0; screenshotsSkipped = 0 }
    $summary = [ordered]@{
        schema = 'bzmag.acceptance-summary/1'
        subjectRevision = $baseHead
        gitDirty = $false
        verdict = 'READY_FOR_RELEASE'
        exitCode = 0
        level = 'RELEASE'
        invocation = 'tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000'
        stageTimeoutMs = 480000
        sourceDigest = $sourceDigest
        helpersDigest = $helpersDigest
        counts = [ordered]@{ pass = 38; fail = 0; timeout = 0; blocked = 0; skipped = 2 }
        artifact = [ordered]@{
            present = $true
            schema = 'bzmag.build-manifest/5'
            buildRevision = $buildRevision
            sourceRevision = $baseHead
            sourceDigest = $sourceDigest
            artifactDigest = $artifactDigest
            pckSha256 = $pckSha
            exeSha256 = $exeSha
            helpersDigest = $helpersDigest
            verified = $true
        }
        pointer = [ordered]@{
            schema = 'bzmag.release-pointer/2'
            buildRevision = $buildRevision
            publicationId = $buildRevision
            artifactDigest = $artifactDigest
            pckSha256 = $pckSha
            exeSha256 = $exeSha
            sourceRevision = $baseHead
            sourceDigest = $sourceDigest
            helpersDigest = $helpersDigest
            manifestSha256 = $manifestSha
        }
        graphics = [ordered]@{
            schema = 'bzmag.acceptance-graphics/1'
            requested = $true
            effective = $true
            gpuCapableStages = @('game-playtest', 'tile-texture-playtest')
            gpuBackedStages = @()
            gpuSkippedStages = @('game-playtest', 'tile-texture-playtest')
            gpuFailedStages = @()
            headlessStages = @()
            headlessSkippedStages = @()
            notRunStages = @()
            screenshotsPerformed = 0
            screenshotsSkipped = 0
            screenshotReconciliation = [ordered]@{ auditReportPngsSaved = 0; auditStagePngs = 0; interactionAuditStagePngs = 0; onDiskPngs = 0; runRootPngs = 0; auditReportScenarios = 0; auditReportCapturesSkipped = 0; stageRecordSum = 0; ok = $true }
        }
        syntheticReadiness = [ordered]@{
            schema = 'bzmag.synthetic-readiness/2'
            profileComplete = $true
            strictReleaseReady = $true
            ready = $true
            missingStages = @()
            skippedRequiredStages = @()
            duplicateStages = @()
            unknownStageNames = @()
            unexpectedStatuses = @()
            malformedRecords = @()
            missingSkipReasons = @()
            structuralDefects = 0
        }
        nativeVerification = [ordered]@{
            requested = $false
            status = 'NOT_REQUESTED'
            stages = [ordered]@{ 'game-playtest' = 'SKIPPED_WITH_REASON'; 'tile-texture-playtest' = 'SKIPPED_WITH_REASON' }
        }
        run = [ordered]@{
            runId = $runId
            masterLogSha256 = $logHash
        }
        stages = @($fixtureStages)
    }
    Write-Utf8 $sumPath ($summary | ConvertTo-Json -Depth 6)
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'fixture identity documents') | Out-Null
    $head2 = ((Invoke-Git $fix @('rev-parse', 'HEAD')).Trim())
    $gen2 = Invoke-Gen $fix '38' $runId $logHash
    Assert-Id ($gen2.Code -eq 0) "Baseline regeneration after identity commit failed: $($gen2.Output)"
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'fixture checkpoint regen') | Out-Null
    $gen2b = Invoke-Gen $fix '38' $runId $logHash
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
    # NS18 Wave A: prove the previously unreachable generated-certificate
    # assertions actually execute. Redact the entire cert section body but
    # keep the boundaries: the verdict must FAIL naming the section facts.
    function Assert-RedOutput([string] $Name, [string] $Needle, [scriptblock] $Mutate) {
        & $Mutate
        $r = Invoke-Validator $fix
        Assert-Id (($r.Code -ne 0) -and ($r.Output.Contains($Needle))) "$Name must FAIL naming '$Needle' (exit $($r.Code))."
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
    $gen3 = Invoke-Gen $fix '38' $runId $logHash
    Assert-Id ($gen3.Code -eq 0) "Regeneration naming the delta must succeed: $($gen3.Output)"
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'checkpoint names delta') | Out-Null
    $gen3b = Invoke-Gen $fix '38' $runId $logHash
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
    $gen4 = Invoke-Gen $fix '38' $runId $logHash
    Assert-Id ($gen4.Code -eq 0) "Regeneration after delete/move must succeed: $($gen4.Output)"
    Invoke-Git $fix @('add', '-A') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'checkpoint names delete/move') | Out-Null
    $gen4b = Invoke-Gen $fix '38' $runId $logHash
    Assert-Id ($gen4b.Code -eq 0) "Post-commit regeneration must succeed: $($gen4b.Output)"
    $cpGood = Read-Utf8 $cpPath
    $green2 = Invoke-Validator $fix
    Assert-Id ($green2.Code -eq 0) "GREEN after naming delete/move delta must pass: $($green2.Output)"

    # R14: mismatched acceptance summary (pass count).
    Assert-Red 'R14 summary pass count mismatch' {
        $s = Read-Utf8 $sumPath
        Write-Utf8 $sumPath (($s -replace '("pass":\s*)38\b', '${1}34'))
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

    # --- NS18 Wave A/C mandatory mutation fixtures (handoff §2/§4) ----------
    # Wrong timeout only inside the generated certificate (correct timeout
    # survives only in the EVIDENCE history entry): must FAIL.
    Assert-Red 'M01 wrong timeout only inside generated certificate' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace('-StageTimeoutMs 480000', '-StageTimeoutMs 600000'))
    }
    Restore-Good

    # Correct timeout planted in unrelated history lines while the generated
    # section is emptied: must FAIL (empty section carries no authority).
    Assert-RedOutput 'M02 empty certificate section with valid boundaries' 'Generated current-certificate section is empty' {
        $cp = Read-Utf8 $cpPath
        $cp = [regex]::Replace($cp, '(?s)(<!-- bzmag.generated-current-certificate:begin -->).*?(<!-- bzmag.generated-current-certificate:end -->)', '$1' + "`n" + '$2')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # FAIL=1 only inside the generated certificate: must FAIL.
    Assert-Red 'M03 FAIL=1 inside generated certificate' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace('FAIL=0', 'FAIL=1'))
    }
    Restore-Good

    # TIMEOUT=1 only inside the generated certificate: must FAIL.
    Assert-Red 'M04 TIMEOUT=1 inside generated certificate' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace('TIMEOUT=0', 'TIMEOUT=1'))
    }
    Restore-Good

    # BLOCKED=1 only inside the generated certificate: must FAIL.
    Assert-Red 'M05 BLOCKED=1 inside generated certificate' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace('BLOCKED=0', 'BLOCKED=1'))
    }
    Restore-Good

    # Wrong PASS only inside the generated certificate: must FAIL.
    Assert-Red 'M06 wrong PASS inside generated certificate' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace('PASS=38', 'PASS=34'))
    }
    Restore-Good

    # Wrong SKIPPED only inside the generated certificate: must FAIL.
    Assert-Red 'M07 wrong SKIPPED inside generated certificate' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace('SKIPPED=2', 'SKIPPED=3'))
    }
    Restore-Good

    # Wrong verdict inside the generated certificate: must FAIL.
    Assert-Red 'M08 wrong verdict inside generated certificate' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace('VERDICT=READY_FOR_RELEASE', 'VERDICT=NOT_READY'))
    }
    Restore-Good

    # Missing -WithGpu inside the generated certificate: must FAIL.
    Assert-Red 'M09 missing -WithGpu inside generated certificate' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace('-WithGpu ', ''))
    }
    Restore-Good

    # Wrong requested/effective GPU state in the summary: must FAIL.
    Assert-Red 'M10 summary graphics effective=false' {
        $s = Read-Utf8 $sumPath
        Write-Utf8 $sumPath (($s -replace '("effective":\s*)true', '${1}false'))
    }
    Restore-Good

    # Incorrect native status in the summary: must FAIL.
    Assert-Red 'M11 summary native status PASS without request' {
        $s = Read-Utf8 $sumPath
        Write-Utf8 $sumPath (($s -replace '"status":\s*"NOT_REQUESTED"', '"status": "PASS"'))
    }
    Restore-Good

    # Correct values planted as unrelated lines inside the section while the
    # authoritative facts are wrong: contradictory duplicates must FAIL.
    Assert-Red 'M12 duplicated contradictory PASS in certificate section' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace('- **Current certificate', '- PASS=99 planted line. - **Current certificate')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # Duplicated contradictory identity fields in the machine block value
    # (sourceRevision mutated): must FAIL.
    Assert-Red 'M13 contradictory machine-block sourceRevision' {
        $cp = Read-Utf8 $cpPath
        Write-Utf8 $cpPath ($cp.Replace($baseHead, '2222222222222222222222222222222222222222'))
    }
    Restore-Good

    # Missing required machine certificate field: must FAIL.
    Assert-Red 'M14 missing machine-block runId field' {
        $cp = Read-Utf8 $cpPath
        $cp = $cp.Replace('"runId":"' + $runId + '",', '')
        Write-Utf8 $cpPath $cp
    }
    Restore-Good

    # Malformed summary schema: must FAIL.
    Assert-Red 'M15 malformed summary schema' {
        $s = Read-Utf8 $sumPath
        Write-Utf8 $sumPath ($s.Replace('"bzmag.acceptance-summary/1"', '"bzmag.acceptance-summary/99"'))
    }
    Restore-Good

    # Missing mandatory summary field (invocation): must FAIL.
    Assert-Red 'M16 missing mandatory summary invocation' {
        $s = Read-Utf8 $sumPath
        $s = [regex]::Replace($s, '"invocation":\s*"[^"]*",?\s*', '')
        Write-Utf8 $sumPath $s
    }
    Restore-Good

    # Stage-record mutation: one PASS stage flipped to FAIL in the summary
    # records while aggregates still claim PASS: recomputation must FAIL.
    Assert-Red 'M17 flipped stage status vs aggregates' {
        $s = Read-Utf8 $sumPath
        $s = $s.Replace('"name": "draft-safety"', '"name": "draft-safety"').Replace('"name":"draft-safety"', '"name":"draft-safety"')
        $start = $s.IndexOf('draft-safety')
        $statusAt = $s.IndexOf('"status"', $start)
        $tail = $s.Substring($statusAt)
        $tail = [regex]::Replace($tail, '"PASS"', '"FAIL"', 1)
        $s = $s.Substring(0, $statusAt) + $tail
        Write-Utf8 $sumPath $s
    }
    Restore-Good

    # GPU partition lie: a backed stage listed as skipped in declared
    # partitions while records say otherwise: must FAIL.
    Assert-Red 'M18 GPU partition contradiction' {
        $s = Read-Utf8 $sumPath
        # PS5.1 ConvertTo-Json pads differently than PS7; match the bracket.
        $s = [regex]::Replace($s, '"gpuSkippedStages":\s*\[', [System.Text.RegularExpressions.MatchEvaluator] { param($m) $m.Value + '"draft-safety",' })
        Write-Utf8 $sumPath $s
    }
    Restore-Good

    # Artifact verified=false under a READY verdict: must FAIL.
    Assert-Red 'M19 artifact.verified false under READY' {
        $s = Read-Utf8 $sumPath
        Write-Utf8 $sumPath (($s -replace '("verified":\s*)true', '${1}false'))
    }
    Restore-Good

    # --- NS19 Wave A1 (F84-01): independent dirty facts --------------------
    # At this point HEAD (head2) differs from the certificate (baseHead) by
    # metadata-only commits; the tree is clean, so the baseline above is
    # IMPLEMENTATION_EQUIVALENT, never EXACT_HEAD_CERTIFIED. Mutations below
    # pin the independent facts: an altered implementation must never be
    # reported as certified, whatever HEAD says.

    # N01: clean tree past the certificate with a NAMED implementation delta
    # (R8-R12 commits) -> CURRENT_IMPLEMENTATION_UNCERTIFIED, and neither
    # EXACT_HEAD_CERTIFIED nor CERTIFIED_COMMIT_MATCHES_HEAD.
    $n01 = Invoke-Validator $fix
    Assert-Id (($n01.Code -eq 0) -and ($n01.Output.Contains('CURRENT_IMPLEMENTATION_UNCERTIFIED')) -and (-not $n01.Output.Contains('EXACT_HEAD_CERTIFIED')) -and (-not $n01.Output.Contains('CERTIFIED_COMMIT_MATCHES_HEAD'))) "N01 clean tree with named delta must be CURRENT_IMPLEMENTATION_UNCERTIFIED only: $($n01.Output.Substring([Math]::Max(0, $n01.Output.Length - 600)))"

    # N02: modified tracked implementation file -> FAIL, WORKTREE_DIRTY, and
    # no unqualified certification status of any kind.
    Write-Utf8 (Join-Path $fix 'app/keep.txt') 'ns19 dirty tracked edit'
    $n02 = Invoke-Validator $fix
    Assert-Id (($n02.Code -ne 0) -and ($n02.Output.Contains('WORKTREE_DIRTY')) -and (-not $n02.Output.Contains('EXACT_HEAD_CERTIFIED'))) 'N02 modified tracked implementation file must FAIL as WORKTREE_DIRTY without EXACT_HEAD_CERTIFIED.'
    Invoke-Git $fix @('checkout', '--', 'app/keep.txt') | Out-Null

    # N03: staged implementation modification -> FAIL + WORKTREE_DIRTY.
    Write-Utf8 (Join-Path $fix 'app/keep.txt') 'ns19 staged edit'
    Invoke-Git $fix @('add', 'app/keep.txt') | Out-Null
    $n03 = Invoke-Validator $fix
    Assert-Id (($n03.Code -ne 0) -and ($n03.Output.Contains('WORKTREE_DIRTY'))) 'N03 staged implementation modification must FAIL as WORKTREE_DIRTY.'
    Invoke-Git $fix @('reset', '-q', 'HEAD', '--', 'app/keep.txt') | Out-Null
    Invoke-Git $fix @('checkout', '--', 'app/keep.txt') | Out-Null

    # N04: untracked implementation file -> FAIL + WORKTREE_DIRTY.
    Write-Utf8 (Join-Path $fix 'app/ns19-untracked.txt') 'untracked'
    $n04 = Invoke-Validator $fix
    Assert-Id (($n04.Code -ne 0) -and ($n04.Output.Contains('WORKTREE_DIRTY'))) 'N04 untracked implementation file must FAIL as WORKTREE_DIRTY.'
    Remove-Item -LiteralPath (Join-Path $fix 'app/ns19-untracked.txt') -Force

    # N05: deleted (unstaged) implementation file -> FAIL + WORKTREE_DIRTY.
    Remove-Item -LiteralPath (Join-Path $fix 'app/keep.txt') -Force
    $n05 = Invoke-Validator $fix
    Assert-Id (($n05.Code -ne 0) -and ($n05.Output.Contains('WORKTREE_DIRTY'))) 'N05 deleted implementation file must FAIL as WORKTREE_DIRTY.'
    Invoke-Git $fix @('checkout', '--', 'app/keep.txt') | Out-Null

    # N06: staged rename FROM implementation scope TO metadata scope ->
    # the source endpoint is implementation dirtiness; must FAIL (the old
    # parser consumed the source token and lost this fact).
    Invoke-Git $fix @('mv', 'app/keep.txt', 'docs/keep-moved.txt') | Out-Null
    $n06 = Invoke-Validator $fix
    Assert-Id (($n06.Code -ne 0) -and ($n06.Output.Contains('WORKTREE_DIRTY')) -and ($n06.Output.Contains('app/keep.txt'))) 'N06 rename out of implementation scope must FAIL naming the implementation source endpoint.'
    Invoke-Git $fix @('reset', '-q', 'HEAD') | Out-Null
    Invoke-Git $fix @('checkout', '--', '.') | Out-Null
    Remove-Item -LiteralPath (Join-Path $fix 'docs/keep-moved.txt') -Force -ErrorAction SilentlyContinue

    # N07: staged rename INTO implementation scope -> destination endpoint
    # is implementation dirtiness; must FAIL. The source is a spare docs
    # file (renaming EVIDENCE.md itself would break the validator's own
    # inputs before the fact could be reported).
    # The spare source for the rename-into-scope mutation is a tracked
    # docs file no validator input reads. It is COMMITTED (one spare
    # commit), the checkpoint is regenerated and left as WORKTREE dirt
    # exactly like the R12 green2 cadence (section names current HEAD),
    # and $cpGood snapshots that regenerated worktree state. The staged
    # rename then layers on top; reset+checkout must NOT touch the
    # checkpoint -- restore it from $cpGood afterwards.
    Write-Utf8 (Join-Path $fix 'docs/ns19-spare.md') 'spare metadata file'
    Invoke-Git $fix @('add', 'docs/ns19-spare.md') | Out-Null
    Invoke-Git $fix @('commit', '-qm', 'ns19 spare metadata file') | Out-Null
    $genN07 = Invoke-Gen $fix '38' $runId $logHash
    Assert-Id ($genN07.Code -eq 0) "N07 regeneration after spare commit must succeed: $($genN07.Output)"
    $cpGood = Read-Utf8 $cpPath
    Invoke-Git $fix @('mv', 'docs/ns19-spare.md', 'app/ns19-spare.md') | Out-Null
    $n07 = Invoke-Validator $fix
    Assert-Id (($n07.Code -ne 0) -and ($n07.Output.Contains('WORKTREE_DIRTY')) -and ($n07.Output.Contains('app/ns19-spare.md'))) 'N07 rename into implementation scope must FAIL naming the implementation destination endpoint.'
    Invoke-Git $fix @('reset', '-q', 'HEAD') | Out-Null
    Invoke-Git $fix @('checkout', '--', 'docs/ns19-spare.md') | Out-Null
    Remove-Item -LiteralPath (Join-Path $fix 'app/ns19-spare.md') -Force -ErrorAction SilentlyContinue
    Write-Utf8 $cpPath $cpGood

    # N08: documentation-only uncommitted change -> METADATA_ONLY_DIRTY, no
    # WORKTREE_DIRTY, validator still green (metadata dirt never blocks).
    # The dirt is a NEW docs file: appending to EVIDENCE.md would change a
    # validator input instead of pure metadata dirt. The section check
    # accepts HEAD named anywhere in the generated section, so no regen
    # is needed for uncommitted dirt (HEAD itself does not move).
    Write-Utf8 (Join-Path $fix 'docs/ns19-dirt.md') "ns19 metadata dirt`n"
    $n08 = Invoke-Validator $fix
    Assert-Id (($n08.Code -eq 0) -and ($n08.Output.Contains('METADATA_ONLY_DIRTY')) -and (-not $n08.Output.Contains('WORKTREE_DIRTY'))) "N08 documentation-only dirt must pass as METADATA_ONLY_DIRTY (exit $($n08.Code)); inner failures: $(($n08.Output -split "`n" | Where-Object { $_ -like 'FAIL:*' }) -join ' | ')"
    Remove-Item -LiteralPath (Join-Path $fix 'docs/ns19-dirt.md') -Force
    Restore-Good

    # N09: invalid certificate with matching HEAD semantics -- corrupt the
    # pointer while HEAD still descends from the certificate: the status
    # block must report CERTIFICATE_IDENTITY_INVALID and must never emit
    # EXACT_HEAD_CERTIFIED (validity is independent of HEAD equality).
    Assert-RedOutput 'N09 invalid certificate never EXACT_HEAD_CERTIFIED' 'CERTIFICATE_IDENTITY_INVALID' {
        $p = Read-Utf8 $ptrPath
        Write-Utf8 $ptrPath ($p.Replace($pckSha, '9999999999999999999999999999999999999999999999999999999999999999'))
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
