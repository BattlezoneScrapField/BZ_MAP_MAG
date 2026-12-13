[CmdletBinding()]
param(
    [string] $Repo = ''
)

# NS15 A1/A4 (T-209): one mechanically validated current-state contract.
#
# The release pointer (BZ_MAP_MAG.release.json), the root manifest
# (BZ_MAP_MAG.manifest.json), the current-state checkpoint
# (docs/ROADMAP_BZMAG_CHECKPOINT.md) and the newest certificate entry in
# docs/EVIDENCE.md must all name the same certified implementation. The
# certified revision must be landed in git history (an ancestor of, or equal
# to, HEAD) and every implementation file changed past it must be named in
# the checkpoint's uncertified-delta list -- a later commit may never pass
# as certified by inheritance, and a stale checkpoint block may never
# contradict the pointer.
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
function Assert-Identity([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) {
        $script:failures += $Message
        Write-Host "FAIL: $Message"
    }
}

function Get-JsonFile([string] $Path) {
    return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Get-CertifiedShort([string] $Full) {
    if ($Full.Length -lt 7) { return $Full }
    return $Full.Substring(0, 7)
}

$pointerPath = Join-Path $Repo 'BZ_MAP_MAG.release.json'
$manifestPath = Join-Path $Repo 'BZ_MAP_MAG.manifest.json'
$checkpointPath = Join-Path $Repo 'docs/ROADMAP_BZMAG_CHECKPOINT.md'
$evidencePath = Join-Path $Repo 'docs/EVIDENCE.md'
$ledger14Path = Join-Path $Repo 'docs/NIGHT_SHIFT_14_LEDGER.md'

foreach ($required in @($pointerPath, $manifestPath, $checkpointPath, $evidencePath)) {
    Assert-Identity (Test-Path -LiteralPath $required -PathType Leaf) "Missing identity source: $required"
}
if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: release identity contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}

$pointer = Get-JsonFile $pointerPath
$manifest = Get-JsonFile $manifestPath
$checkpoint = Get-Content -LiteralPath $checkpointPath -Raw
$evidence = Get-Content -LiteralPath $evidencePath -Raw

$certFull = [string] $pointer.sourceRevision
$certShort = Get-CertifiedShort $certFull

# --- pointer <-> manifest agreement -------------------------------------------
Assert-Identity ($pointer.schema -eq 'bzmag.release-pointer/2') "Release pointer schema is $($pointer.schema), expected bzmag.release-pointer/2."
Assert-Identity ($manifest.schema -eq 'bzmag.build-manifest/5') "Manifest schema is $($manifest.schema), expected bzmag.build-manifest/5."
Assert-Identity ([string] $manifest.sourceRevision -eq $certFull) "Manifest sourceRevision $($manifest.sourceRevision) != pointer sourceRevision $certFull."
Assert-Identity ([string] $manifest.buildRevision -eq [string] $pointer.buildRevision) "Manifest buildRevision != pointer buildRevision."
Assert-Identity ([string] $manifest.publicationId -eq [string] $pointer.publicationId) "Manifest publicationId != pointer publicationId."
Assert-Identity ([string] $manifest.artifactDigest -eq [string] $pointer.artifactDigest) "Manifest artifactDigest != pointer artifactDigest."
Assert-Identity ([string] $manifest.sourceDigest -eq [string] $pointer.sourceDigest) "Manifest sourceDigest != pointer sourceDigest."
Assert-Identity ([string] $manifest.pckSha256 -eq [string] $pointer.pckSha256) "Manifest pckSha256 != pointer pckSha256."
Assert-Identity ([string] $manifest.exeSha256 -eq [string] $pointer.exeSha256) "Manifest exeSha256 != pointer exeSha256."
Assert-Identity ([string] $manifest.helpersDigest -eq [string] $pointer.helpersDigest) "Manifest helpersDigest != pointer helpersDigest."
# manifestSha256 lives only in the pointer (Build-Desktop.ps1:216 hashes the
# manifest file); validate it against the actual root manifest bytes, not a
# manifest field that does not exist.
$manifestBytesHash = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-Identity ($manifestBytesHash -eq ([string] $pointer.manifestSha256).ToLowerInvariant()) "Root manifest file SHA-256 $manifestBytesHash != pointer manifestSha256 $($pointer.manifestSha256)."
Assert-Identity ($manifest.gitDirty -eq $false) "Certified manifest gitDirty must be false (clean-tree publication)."
Assert-Identity ($pointer.buildRevision -match ('^' + [regex]::Escape($certShort) + '-[0-9a-f]{12}-clean-[0-9a-f]{12}$')) "buildRevision $($pointer.buildRevision) is not <short>-<sourceDigest12>-clean-<artifactDigest12>."

# --- certified revision landed in git -----------------------------------------
$headFull = (& git -C $Repo rev-parse HEAD 2>$null | Out-String).Trim()
Assert-Identity ($headFull -match '^[0-9a-f]{40}$') "git HEAD is not resolvable: $headFull"
$ancestor = $false
if ($headFull -match '^[0-9a-f]{40}$') {
    & git -C $Repo merge-base --is-ancestor $certFull $headFull 2>$null
    $ancestor = ($LASTEXITCODE -eq 0)
}
Assert-Identity $ancestor "Certified revision $certShort is not an ancestor of HEAD (worktree pointer or unlanded build)."

# --- checkpoint names the same certificate ------------------------------------
# The checkpoint's Machine-read certificate block is generated from the
# release pointer (tools/Update-ReleaseCheckpoint.ps1); this validator holds
# the generated block and the prose certificate sentence to the same values.
Assert-Identity ($checkpoint -match '(?m)^<!-- bzmag.release-certificate:([^>]+) -->') "Checkpoint is missing the generated bzmag.release-certificate block (run tools/Update-ReleaseCheckpoint.ps1)."
$blockJson = $null
$certPass = ''
$certRun = ''
$certLog = ''
if ($checkpoint -match '(?m)^<!-- bzmag.release-certificate:([^>]+) -->') {
    try { $blockJson = ($Matches[1] | ConvertFrom-Json) } catch { $blockJson = $null }
}
Assert-Identity ($null -ne $blockJson) "Checkpoint certificate block is not valid JSON."
if ($null -ne $blockJson) {
    Assert-Identity ([string] $blockJson.sourceRevision -eq $certFull) "Checkpoint block sourceRevision != pointer sourceRevision."
    Assert-Identity ([string] $blockJson.buildRevision -eq [string] $pointer.buildRevision) "Checkpoint block buildRevision != pointer buildRevision."
    Assert-Identity ([string] $blockJson.sourceDigest -eq [string] $pointer.sourceDigest) "Checkpoint block sourceDigest != pointer sourceDigest."
    Assert-Identity ([string] $blockJson.artifactDigest -eq [string] $pointer.artifactDigest) "Checkpoint block artifactDigest != pointer artifactDigest."
    Assert-Identity ([string] $blockJson.pckSha256 -eq [string] $pointer.pckSha256) "Checkpoint block pckSha256 != pointer pckSha256."
    Assert-Identity ([string] $blockJson.exeSha256 -eq [string] $pointer.exeSha256) "Checkpoint block exeSha256 != pointer exeSha256."
    Assert-Identity ([string] $blockJson.helpersDigest -eq [string] $pointer.helpersDigest) "Checkpoint block helpersDigest != pointer helpersDigest."
    $certPass = [string] $blockJson.passCount
    $certRun = [string] $blockJson.runId
    $certLog = [string] $blockJson.masterLogSha256
    Assert-Identity ($certPass -match '^\d+$') "Checkpoint block passCount is not numeric: $certPass"
    Assert-Identity ($certRun -match '^bzmag-accept-[0-9a-f]{32}$') "Checkpoint block runId is malformed: $certRun"
    Assert-Identity ($certLog -match '^[0-9A-Fa-f]{64}$') "Checkpoint block masterLogSha256 is malformed."
}
Assert-Identity ($checkpoint.Contains([string] $pointer.buildRevision)) "Checkpoint does not name the certified artifact $($pointer.buildRevision)."
Assert-Identity ($checkpoint.Contains($certFull)) "Checkpoint does not name the certified source revision $certFull."
if ($certPass) {
    Assert-Identity ($checkpoint -match ("PASS=" + [regex]::Escape($certPass))) "Checkpoint does not state the certificate PASS count $certPass."
}

# --- EVIDENCE newest certificate agrees ---------------------------------------
# The newest certificate section in EVIDENCE (the last T-### G2/final-boundary
# entry) must name the pointer revision and artifact; older certificates
# remain as history earlier in the file.
$evSections = [regex]::Matches($evidence, '(?m)^### T-\d+.*?(?=^### T-\d+|\z)', [System.Text.RegularExpressions.RegexOptions]::Singleline)
$newestCert = $null
for ($i = $evSections.Count - 1; $i -ge 0; $i--) {
    if ($evSections[$i].Value -match 'READY_FOR_RELEASE' -and $evSections[$i].Value -match 'PASS=\d+') {
        $newestCert = $evSections[$i].Value
        break
    }
}
Assert-Identity ($null -ne $newestCert) "EVIDENCE.md has no RELEASE certificate section to validate against the pointer."
if ($null -ne $newestCert) {
    Assert-Identity ($newestCert.Contains("``$certShort``") -or $newestCert.Contains($certFull)) "Newest EVIDENCE certificate does not name pointer revision $certShort."
    Assert-Identity ($newestCert.Contains([string] $pointer.buildRevision)) "Newest EVIDENCE certificate does not name the certified artifact $($pointer.buildRevision)."
    $evPassMatch = [regex]::Match($newestCert, 'VERDICT=READY_FOR_RELEASE, PASS=(\d+)')
    Assert-Identity ($evPassMatch.Success) "Newest EVIDENCE certificate has no PASS count."
    if ($evPassMatch.Success -and $certPass) {
        Assert-Identity ($evPassMatch.Groups[1].Value -eq $certPass) "Newest EVIDENCE certificate PASS=$($evPassMatch.Groups[1].Value) != checkpoint block passCount $certPass."
    }
}
if ($certRun) {
    Assert-Identity ($evidence.Contains($certRun)) "EVIDENCE does not record the certificate run $certRun."
}
if ($certLog) {
    Assert-Identity ($evidence.Contains($certLog.ToUpperInvariant()) -or $evidence.Contains($certLog.ToLowerInvariant())) "EVIDENCE does not record the certificate master log hash."
}

# --- uncertified implementation delta past the certificate is named ----------
# NS16 A3 (T-218): exact equality between the computed implementation delta
# (certified..HEAD over app/ + tools/) and the machine-read declared list in
# the checkpoint certificate block. The old substring check passed vacuously
# whenever a changed path appeared anywhere else in the prose, and never
# detected a declared entry the tree does not contain.
$deltaFiles = @()
$deltaOk = $true
if ($ancestor -and $headFull -ne $certFull) {
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $deltaText = (& git -C $Repo diff --name-only "$certFull..$headFull" 'app/' 'tools/' 2>$null | Out-String)
    $deltaCode = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    if ($deltaCode -ne 0) { $deltaOk = $false }
    $deltaFiles = @($deltaText -split "`r?`n" | Where-Object { $_ -ne '' } | ForEach-Object { $_.Replace([char]92, '/') })
}
Assert-Identity $deltaOk 'git diff for the uncertified implementation delta failed (fail-closed).'
$declaredDelta = @()
if ($null -ne $blockJson -and $null -ne $blockJson.PSObject.Properties['uncertifiedDelta']) {
    $declaredDelta = @($blockJson.uncertifiedDelta | ForEach-Object { ([string] $_).Replace([char]92, '/') })
}
$computedSorted = @($deltaFiles | Sort-Object)
$declaredSorted = @($declaredDelta | Sort-Object)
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

# --- A3: working-tree awareness, certificate binding, invocation truth -------
# An implementation edit in the worktree is an unnamed delta even before it
# is committed; documentation/SAIPEN metadata edits are regenerable and do
# notumber the certified identity.
$implDirty = @()
$prevPref = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$porcelain = (& git -C $Repo status --porcelain 2>$null | Out-String)
$porcelainCode = $LASTEXITCODE
$ErrorActionPreference = $prevPref
Assert-Identity ($porcelainCode -eq 0) 'git status --porcelain failed; working-tree state is unknown (fail-closed).'
if ($porcelainCode -eq 0) {
    foreach ($line in ($porcelain -split "`r?`n")) {
        if ($line.Length -lt 4) { continue }
        $rel = $line.Substring(3).Trim().Replace([char]92, '/')
        if ($rel -like 'app/*' -or $rel -like 'tools/*') { $implDirty += $rel }
    }
}
Assert-Identity ($implDirty.Count -eq 0) ("Working tree carries uncommitted implementation changes past the certificate: " + ($implDirty -join ', ') + ". Commit them (they join the named delta) or revert them; never certify around them.")

# Run id, master log hash and PASS count must belong to the SAME newest
# certificate section, and that section must record the actual canonical
# invocation (timeout + graphics mode) the prose claims.
if ($null -ne $newestCert) {
    if ($certRun) {
        Assert-Identity ($newestCert.Contains($certRun)) 'Newest EVIDENCE certificate does not record the checkpoint run id (certificates must not be mixed).'
    }
    if ($certLog) {
        Assert-Identity ($newestCert.Contains($certLog.ToUpperInvariant()) -or $newestCert.Contains($certLog.ToLowerInvariant())) 'Newest EVIDENCE certificate does not record the checkpoint master log hash (certificates must not be mixed).'
    }
    $certTimeoutMatch = [regex]::Match($newestCert, '-StageTimeoutMs (\d+)')
    Assert-Identity ($certTimeoutMatch.Success) 'Newest EVIDENCE certificate records no StageTimeoutMs invocation.'
    if ($certTimeoutMatch.Success) {
        $evTimeout = $certTimeoutMatch.Groups[1].Value
        Assert-Identity ($checkpoint.Contains("-StageTimeoutMs $evTimeout")) "Checkpoint does not state the certificate StageTimeoutMs $evTimeout."
    }
    $evGpu = ($newestCert -match '-WithGpu')
    if ($evGpu) {
        Assert-Identity ($checkpoint.Contains('-WithGpu')) 'Certificate was recorded with -WithGpu but the checkpoint prose omits it.'
    }
}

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

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: release identity contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: release identity contract ($($script:assertions) assertions: pointer/manifest agreement, certified revision ancestor of HEAD, checkpoint certificate block, EVIDENCE certificate, uncertified delta named, NS16 exact-delta/worktree/certificate-binding, NS14 ledger dispositions)"
Write-Output 'FAILURES: 0'
exit 0
