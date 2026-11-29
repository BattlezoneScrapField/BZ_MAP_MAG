# T-91 focused oracle: immutable artifact identity, complete publication-graph
# verification, and transactional root publication with journal recovery.
# Runs entirely in a private temp tree; it never touches build/ or the real root.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Publication.ps1')

$failures = 0
function Check([bool] $Cond, [string] $Label) {
    if (-not $Cond) { $script:failures++; Write-Output ("FAIL: " + $Label) }
}
function New-FileContent([string] $Path, [string] $Text) {
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $parent -Force
    }
    [IO.File]::WriteAllText($Path, $Text, [Text.Encoding]::UTF8)
}
function New-ItemMap([string] $Stage, [string] $Tag) {
    $map = [ordered]@{
        'BZ_MAP_MAG.pck' = Join-Path $Stage "pck-$Tag.bin"
        'BZ_MAP_MAG.exe' = Join-Path $Stage "exe-$Tag.bin"
        'BZ_MAP_MAG.manifest.json' = Join-Path $Stage "manifest-$Tag.json"
        'BZ_MAP_MAG.release.json' = Join-Path $Stage "pointer-$Tag.json"
    }
    foreach ($key in @($map.Keys)) { New-FileContent $map[$key] ("$key/$Tag") }
    return @(
        [pscustomobject]@{ Name = 'BZ_MAP_MAG.pck'; Staged = $map['BZ_MAP_MAG.pck']; Sha256 = Get-BzmagSha256 $map['BZ_MAP_MAG.pck'] },
        [pscustomobject]@{ Name = 'BZ_MAP_MAG.exe'; Staged = $map['BZ_MAP_MAG.exe']; Sha256 = Get-BzmagSha256 $map['BZ_MAP_MAG.exe'] },
        [pscustomobject]@{ Name = 'BZ_MAP_MAG.manifest.json'; Staged = $map['BZ_MAP_MAG.manifest.json']; Sha256 = Get-BzmagSha256 $map['BZ_MAP_MAG.manifest.json'] },
        [pscustomobject]@{ Name = 'BZ_MAP_MAG.release.json'; Staged = $map['BZ_MAP_MAG.release.json']; Sha256 = Get-BzmagSha256 $map['BZ_MAP_MAG.release.json'] }
    )
}
function Test-AllContent([string] $Repo, [string] $Tag) {
    foreach ($name in 'BZ_MAP_MAG.pck', 'BZ_MAP_MAG.exe', 'BZ_MAP_MAG.manifest.json', 'BZ_MAP_MAG.release.json') {
        $path = Join-Path $Repo $name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
        if ((Get-Content -LiteralPath $path -Raw) -ne "$name/$Tag") { return $false }
    }
    return $true
}
function Test-NoScratch([string] $Repo) {
    if (Test-Path -LiteralPath (Get-BzmagRootPublicationJournalPath $Repo)) { return $false }
    return (@(Get-ChildItem -LiteralPath $Repo -File -Force | Where-Object { $_.Name -match '\.(new|bak)$' }).Count -eq 0)
}

$dir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-publication-test-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $dir -Force
$repo = Join-Path $dir 'root'
$stage = Join-Path $dir 'stage'
$null = New-Item -ItemType Directory -Path $repo -Force
$null = New-Item -ItemType Directory -Path $stage -Force

# 1. Artifact identity is derived from bytes, not source identity.
$h1 = Get-BzmagArtifactDigest 'pck1' 'exe1' 'helpers1'
$h2 = Get-BzmagArtifactDigest 'pck2' 'exe1' 'helpers1'
Check ($h1 -ne $h2) 'a different PCK hash produces a different artifact digest'
$rev1 = Get-BzmagPublicationRevision 'abc1234' 'sourcedigest0000' 'clean' $h1
$rev2 = Get-BzmagPublicationRevision 'abc1234' 'sourcedigest0000' 'clean' $h2
Check ($rev1 -ne $rev2) 'the same source with different artifact bytes produces a different publication revision'
# RED control: the pre-fix formula omitted the artifact bytes, so both payloads
# named one directory. This is the collision the publication identity removes.
$oldRev1 = 'abc1234-sourcedigest-clean'
$oldRev2 = 'abc1234-sourcedigest-clean'
Check ($oldRev1 -eq $oldRev2) 'RED: the old source-only revision collides for different artifact bytes'

# 2. Identical payloads reuse one immutable release directory; a corrupt
# directory with the same identity is refused instead of silently reused.
$relRoot = Join-Path $repo 'build/releases'
$relStage = Join-Path $stage 'release'
$null = New-Item -ItemType Directory -Path $relStage -Force
New-FileContent (Join-Path $relStage 'BZ_MAP_MAG.pck') 'pck-bytes'
New-FileContent (Join-Path $relStage 'BZ_MAP_MAG.exe') 'exe-bytes'
New-FileContent (Join-Path $relStage 'tool.ps1') 'tool-bytes'
New-FileContent (Join-Path $relStage 'manifest.json') '{"buildRevision":"rel1"}'
$relFiles = [ordered]@{
    'BZ_MAP_MAG.pck' = Join-Path $relStage 'BZ_MAP_MAG.pck'
    'BZ_MAP_MAG.exe' = Join-Path $relStage 'BZ_MAP_MAG.exe'
    'tools/tool.ps1' = Join-Path $relStage 'tool.ps1'
}
$meta = @{ 'BZ_MAP_MAG.manifest.json' = (Join-Path $relStage 'manifest.json') }
$first = Publish-BzmagReleaseDirectory -ReleasesRoot $relRoot -BuildRevision 'rel1' -Files $relFiles -MetadataFiles $meta
Check (-not $first.Reused -and (Test-Path -LiteralPath $first.ReleaseDir -PathType Container)) 'the first immutable release directory is created'
$second = Publish-BzmagReleaseDirectory -ReleasesRoot $relRoot -BuildRevision 'rel1' -Files $relFiles -MetadataFiles $meta
Check ($second.Reused) 'identical payloads reuse the immutable release directory'
New-FileContent (Join-Path $first.ReleaseDir 'BZ_MAP_MAG.pck') 'tampered'
$conflict = ''
try { $null = Publish-BzmagReleaseDirectory -ReleasesRoot $relRoot -BuildRevision 'rel1' -Files $relFiles -MetadataFiles $meta } catch { $conflict = $_.Exception.Message }
Check ($conflict -like 'IMMUTABLE_RELEASE_CONFLICT:*') 'a directory with the same identity but different bytes is refused'
$traversal = ''
try { $null = Publish-BzmagReleaseDirectory -ReleasesRoot $relRoot -BuildRevision 'rel2' -Files ([ordered]@{ '../escape.bin' = (Join-Path $relStage 'tool.ps1') }) } catch { $traversal = $_.Exception.Message }
Check ($traversal -ne '') 'path traversal in a release file name is refused'

# 3. First-ever publication succeeds; a replacement replaces every byte.
$v1 = New-ItemMap $stage 'v1'
$v2 = New-ItemMap $stage 'v2'
$null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v1 -BuildRevision 'rev-v1'
Check (Test-AllContent $repo 'v1') 'a first-ever root publication writes the complete set'
Check (Test-NoScratch $repo) 'a successful publication leaves no journal or scratch'
$null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v2 -BuildRevision 'rev-v2'
Check (Test-AllContent $repo 'v2') 'a replacement publication writes the complete new set'

# 4. Every interruption point restores the previous valid set.
foreach ($point in 1..4) {
    $null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v1 -BuildRevision 'rev-v1'
    $failed = ''
    try { $null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v2 -BuildRevision 'rev-v2' -SimulateFailureAt $point } catch { $failed = $_.Exception.Message }
    Check ($failed -like '*Simulated root deployment interruption*') "failure after swap $point is reported"
    Check (Test-AllContent $repo 'v1') "failure after swap $point restores the previous release"
    Check (Test-NoScratch $repo) "failure after swap $point leaves no journal or scratch"
}
$failed0 = ''
try { $null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v2 -BuildRevision 'rev-v2' -SimulateFailureBeforeFirstSwap } catch { $failed0 = $_.Exception.Message }
Check ($failed0 -like '*before the first file swap*') 'interruption before the first swap is reported'
Check (Test-AllContent $repo 'v1') 'interruption before the first swap keeps the previous release'

# 5. First-ever publication that fails leaves no partial artifact accepted.
$emptyRepo = Join-Path $dir 'empty-root'
$null = New-Item -ItemType Directory -Path $emptyRepo -Force
$failedFirst = ''
try { $null = Publish-BzmagRootArtifact -RepoRoot $emptyRepo -Items (New-ItemMap $stage 'v3') -BuildRevision 'rev-v3' -SimulateFailureAt 2 } catch { $failedFirst = $_.Exception.Message }
Check ($failedFirst -like '*Simulated*') 'a failed first-ever publication reports the interruption'
Check (@(Get-ChildItem -LiteralPath $emptyRepo -File -Force).Count -eq 0) 'a failed first-ever publication leaves no partial root artifact'

# 6. A locked live executable makes the swap fail, and rollback restores the
# previous set without touching the running bytes.
$null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v1 -BuildRevision 'rev-v1'
$locked = [IO.File]::Open((Join-Path $repo 'BZ_MAP_MAG.exe'), [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
try {
    $lockFailed = ''
    try { $null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v2 -BuildRevision 'rev-v2' } catch { $lockFailed = $_.Exception.Message }
    Check ($lockFailed -ne '') 'a locked root executable makes publication fail'
    Check (Test-AllContent $repo 'v1') 'a locked executable rollback keeps the previous complete set'
} finally { $locked.Dispose() }
Check (Test-NoScratch $repo) 'a locked-executable failure leaves no journal or scratch'

# 7. Hard process termination during publication: the journal is repaired to
# the previous release, or completed when every new byte is already in place.
$killScript = Join-Path $dir 'kill-publish.ps1'
@'
param([string] $PubScript, [string] $Repo, [string] $Stage, [int] $At)
$ErrorActionPreference = 'Stop'
. $PubScript
function NewMap([string] $S, [string] $T) {
    $m = [ordered]@{
        'BZ_MAP_MAG.pck' = Join-Path $S "pck-$T.bin"
        'BZ_MAP_MAG.exe' = Join-Path $S "exe-$T.bin"
        'BZ_MAP_MAG.manifest.json' = Join-Path $S "manifest-$T.json"
        'BZ_MAP_MAG.release.json' = Join-Path $S "pointer-$T.json"
    }
    return @(
        [pscustomobject]@{ Name = 'BZ_MAP_MAG.pck'; Staged = $m['BZ_MAP_MAG.pck']; Sha256 = Get-BzmagSha256 $m['BZ_MAP_MAG.pck'] },
        [pscustomobject]@{ Name = 'BZ_MAP_MAG.exe'; Staged = $m['BZ_MAP_MAG.exe']; Sha256 = Get-BzmagSha256 $m['BZ_MAP_MAG.exe'] },
        [pscustomobject]@{ Name = 'BZ_MAP_MAG.manifest.json'; Staged = $m['BZ_MAP_MAG.manifest.json']; Sha256 = Get-BzmagSha256 $m['BZ_MAP_MAG.manifest.json'] },
        [pscustomobject]@{ Name = 'BZ_MAP_MAG.release.json'; Staged = $m['BZ_MAP_MAG.release.json']; Sha256 = Get-BzmagSha256 $m['BZ_MAP_MAG.release.json'] }
    )
}
$null = Publish-BzmagRootArtifact -RepoRoot $Repo -Items (NewMap $Stage 'v2') -BuildRevision 'rev-v2' -SimulateProcessKillAt $At
'@ | Set-Content -LiteralPath $killScript -Encoding UTF8
$null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v1 -BuildRevision 'rev-v1'
$kill = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $killScript,
    (Join-Path $PSScriptRoot 'Publication.ps1'), $repo, $stage, '2')
Check ($kill.WaitForExit(60000)) 'the hard-kill publisher terminates'
Check ($kill.ExitCode -eq 97) 'the hard kill exits without running rollback'
Check (Test-Path -LiteralPath (Get-BzmagRootPublicationJournalPath $repo) -PathType Leaf) 'the hard kill leaves the publication journal'
$repair = Repair-BzmagRootPublication $repo
Check ($repair.Recovered -and $repair.Action -eq 'rolled-back-mixed') 'recovery rolls a partially swapped publication back'
Check (Test-AllContent $repo 'v1') 'recovery restores the previous complete release'
Check (Test-NoScratch $repo) 'recovery removes the journal and scratch'

$null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v1 -BuildRevision 'rev-v1'
$kill2 = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $killScript,
    (Join-Path $PSScriptRoot 'Publication.ps1'), $repo, $stage, '4')
Check ($kill2.WaitForExit(60000)) 'the fully-swapped hard-kill publisher terminates'
$repair2 = Repair-BzmagRootPublication $repo
Check ($repair2.Recovered -and $repair2.Action -eq 'completed-new') 'recovery completes an already fully-swapped publication'
Check (Test-AllContent $repo 'v2') 'a completed-new recovery keeps the new complete release'

# 8. A journal written before any swap is recognized as the old state.
$journalPath = Get-BzmagRootPublicationJournalPath $repo
$null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $v1 -BuildRevision 'rev-v1'
$journal = [ordered]@{
    schema = 'bzmag.publication-journal/1'
    buildRevision = 'rev-v2'
    pid = $PID
    startedUtc = [DateTime]::UtcNow.ToString('o')
    items = @('BZ_MAP_MAG.pck', 'BZ_MAP_MAG.exe', 'BZ_MAP_MAG.manifest.json', 'BZ_MAP_MAG.release.json' | ForEach-Object {
        [ordered]@{ name = $_; sha256 = 'not-published'; existed = $true; priorSha256 = (Get-BzmagSha256 (Join-Path $repo $_)) }
    })
}
[IO.File]::WriteAllText($journalPath, ($journal | ConvertTo-Json -Depth 6), [Text.Encoding]::UTF8)
New-FileContent (Join-Path $repo 'BZ_MAP_MAG.pck.new') 'partial'
$repair3 = Repair-BzmagRootPublication $repo
Check ($repair3.Recovered -and $repair3.Action -eq 'rolled-back-old') 'a journal before the first swap is recognized as the old state'
Check (Test-AllContent $repo 'v1') 'an unswapped journal leaves the old release intact'
Check (Test-NoScratch $repo) 'an unswapped journal removes its scratch'

# 9. Publication graph verification: a consistent fake graph passes, each
# substitution is rejected.
$graphRepo = Join-Path $dir 'graph-root'
$graphRelease = Join-Path $graphRepo 'build/releases/graph1'
$null = New-Item -ItemType Directory -Path (Join-Path $graphRelease 'tools') -Force
New-FileContent (Join-Path $graphRepo 'BZ_MAP_MAG.pck') 'graph-pck'
New-FileContent (Join-Path $graphRepo 'BZ_MAP_MAG.exe') 'graph-exe'
New-FileContent (Join-Path $graphRelease 'BZ_MAP_MAG.pck') 'graph-pck'
New-FileContent (Join-Path $graphRelease 'BZ_MAP_MAG.exe') 'graph-exe'
New-FileContent (Join-Path $graphRelease 'tools/Start-Playtest.ps1') 'graph-tool'
$graphHelpersDigest = 'helpers-digest'
$graphArtifact = Get-BzmagArtifactDigest (Get-BzmagSha256 (Join-Path $graphRepo 'BZ_MAP_MAG.pck')) (Get-BzmagSha256 (Join-Path $graphRepo 'BZ_MAP_MAG.exe')) $graphHelpersDigest
$graphManifest = [ordered]@{
    schema = 'bzmag.build-manifest/5'
    buildRevision = 'graph1'
    sourceDigest = 'graph-source'
    artifactDigest = $graphArtifact
    helpersDigest = $graphHelpersDigest
    helpers = [ordered]@{ 'tools/Start-Playtest.ps1' = (Get-BzmagSha256 (Join-Path $graphRelease 'tools/Start-Playtest.ps1')) }
    pckSha256 = (Get-BzmagSha256 (Join-Path $graphRepo 'BZ_MAP_MAG.pck'))
    exeSha256 = (Get-BzmagSha256 (Join-Path $graphRepo 'BZ_MAP_MAG.exe'))
}
$graphPointer = [ordered]@{
    schema = 'bzmag.release-pointer/2'
    buildRevision = 'graph1'
    releaseDir = 'build/releases/graph1'
    artifactDigest = $graphArtifact
    pckSha256 = $graphManifest.pckSha256
    exeSha256 = $graphManifest.exeSha256
    sourceDigest = 'graph-source'
    helpersDigest = $graphHelpersDigest
}
New-FileContent (Join-Path $graphRepo 'BZ_MAP_MAG.manifest.json') ($graphManifest | ConvertTo-Json -Depth 6)
New-FileContent (Join-Path $graphRelease 'BZ_MAP_MAG.manifest.json') ($graphManifest | ConvertTo-Json -Depth 6)
New-FileContent (Join-Path $graphRepo 'BZ_MAP_MAG.release.json') ($graphPointer | ConvertTo-Json -Depth 6)
$graphOk = @(Test-BzmagPublicationGraph $graphRepo)
Check ($graphOk.Count -eq 0) ('a consistent publication graph verifies (' + ($graphOk -join '; ') + ')')
New-FileContent (Join-Path $graphRelease 'BZ_MAP_MAG.pck') 'graph-pck-substituted'
$graphBad = @(Test-BzmagPublicationGraph $graphRepo)
Check (@($graphBad | Where-Object { $_ -like 'release PCK hash*' }).Count -gt 0) 'a substituted release PCK is rejected'
New-FileContent (Join-Path $graphRelease 'BZ_MAP_MAG.pck') 'graph-pck'
$graphPointer.releaseDir = 'build/releases/../graph-escape'
New-FileContent (Join-Path $graphRepo 'BZ_MAP_MAG.release.json') ($graphPointer | ConvertTo-Json -Depth 6)
$graphEscape = @(Test-BzmagPublicationGraph $graphRepo)
Check (@($graphEscape | Where-Object { $_ -like 'release pointer*' }).Count -gt 0) 'a pointer that escapes build/releases is rejected'

Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
Write-Output ("FAILURES: " + $failures)
if ($failures -eq 0) { Write-Output 'PASS: immutable artifact identity, publication graph, and transactional root publication' }
exit ($(if ($failures -eq 0) { 0 } else { 1 }))
