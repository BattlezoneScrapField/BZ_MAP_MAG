[CmdletBinding()]
param(
    [string] $Repo = ''
)

# NS19 Wave A3 (F84-04): mutation fixtures for the versioned source digest.
# V1 preserves the historical algorithm byte-for-byte (the certified
# pointer/manifest sourceDigest recomputes under V1 on the live tree);
# V2 (current) admits every build-affecting input by denylist, so a PNG,
# ICO, .uid, resource file or newly admitted resource type changes the
# digest instead of being silently excluded. tests/ and .godot/ stay
# documented non-inputs under both algorithms.

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path }
. (Join-Path $Repo 'tools/Playtest-Assets.ps1')

$script:assertions = 0
$script:failures = @()
function Assert-Id([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Host "FAIL: $Message" }
}

$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-digest-fixture-' + [guid]::NewGuid().ToString('N'))
$fix = Join-Path $fixtureRoot 'app'
try {
    [IO.Directory]::CreateDirectory((Join-Path $fix 'assets')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $fix 'tests')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $fix '.godot/imported')) | Out-Null
    $utf8 = New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText((Join-Path $fix 'main.gd'), 'extends Node' + "`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $fix 'project.godot'), '; fixture' + "`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $fix 'assets/icon.png'), 'png-bytes-v1', $utf8)
    [IO.File]::WriteAllText((Join-Path $fix 'assets/icon.ico'), 'ico-bytes-v1', $utf8)
    [IO.File]::WriteAllText((Join-Path $fix 'main.gd.uid'), 'uid:abc123' + "`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $fix 'tests/harness.gd'), 'extends SceneTree' + "`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $fix '.godot/imported/cache.bin'), 'cache-v1', $utf8)

    $v1Base = Get-BzmagAppSourceDigestV1 $fix
    $v2Base = Get-BzmagAppSourceDigestV2 $fix
    Assert-Id (($v1Base -match '^[0-9a-f]{64}$') -and ($v2Base -match '^[0-9a-f]{64}$')) 'Both digest versions produce lowercase SHA-256.'
    Assert-Id ($v1Base -ne $v2Base) 'V1 and V2 differ on a tree whose admitted sets differ (png/ico/uid present).'
    Assert-Id ((Get-BzmagAppSourceDigest $fix) -eq $v2Base) 'Get-BzmagAppSourceDigest is the current (V2) algorithm.'

    # PNG mutation: V2 reacts, V1 (historical) does not -- by design; the
    # point is that NEW builds no longer carry the blind spot.
    [IO.File]::WriteAllText((Join-Path $fix 'assets/icon.png'), 'png-bytes-v2', $utf8)
    Assert-Id ((Get-BzmagAppSourceDigestV2 $fix) -ne $v2Base) 'PNG mutation must change the V2 digest.'
    Assert-Id ((Get-BzmagAppSourceDigestV1 $fix) -eq $v1Base) 'PNG mutation must NOT change the historical V1 digest (preserved algorithm).'
    [IO.File]::WriteAllText((Join-Path $fix 'assets/icon.png'), 'png-bytes-v1', $utf8)

    # ICO mutation.
    [IO.File]::WriteAllText((Join-Path $fix 'assets/icon.ico'), 'ico-bytes-v2', $utf8)
    Assert-Id ((Get-BzmagAppSourceDigestV2 $fix) -ne $v2Base) 'ICO mutation must change the V2 digest.'
    [IO.File]::WriteAllText((Join-Path $fix 'assets/icon.ico'), 'ico-bytes-v1', $utf8)

    # .uid mutation (script identity sidecar).
    [IO.File]::WriteAllText((Join-Path $fix 'main.gd.uid'), 'uid:xyz789' + "`n", $utf8)
    Assert-Id ((Get-BzmagAppSourceDigestV2 $fix) -ne $v2Base) '.uid mutation must change the V2 digest.'
    [IO.File]::WriteAllText((Join-Path $fix 'main.gd.uid'), 'uid:abc123' + "`n", $utf8)

    # Newly admitted resource type: a file type neither version knew about
    # must still enter V2 (denylist admission, no silent exclusion).
    [IO.File]::WriteAllText((Join-Path $fix 'assets/theme.tres'), 'theme-v1', $utf8)
    Assert-Id ((Get-BzmagAppSourceDigestV2 $fix) -ne $v2Base) 'New resource-type file must enter the V2 digest.'
    [IO.File]::WriteAllText((Join-Path $fix 'assets/theme.tres'), 'theme-v2', $utf8)
    $v2WithTheme2 = Get-BzmagAppSourceDigestV2 $fix
    Assert-Id ($v2WithTheme2 -ne $v2Base) 'New resource-type mutation must change the V2 digest.'
    Remove-Item -LiteralPath (Join-Path $fix 'assets/theme.tres') -Force
    Assert-Id ((Get-BzmagAppSourceDigestV2 $fix) -eq $v2Base) 'Removing the new-type file restores the V2 baseline.'

    # Documented non-inputs stay non-inputs under both algorithms.
    [IO.File]::WriteAllText((Join-Path $fix 'tests/harness.gd'), 'extends SceneTree # mutated' + "`n", $utf8)
    Assert-Id ((Get-BzmagAppSourceDigestV2 $fix) -eq $v2Base) 'tests/ mutation must not change the V2 digest (export-filtered non-input).'
    Assert-Id ((Get-BzmagAppSourceDigestV1 $fix) -eq $v1Base) 'tests/ mutation must not change the V1 digest.'
    [IO.File]::WriteAllText((Join-Path $fix '.godot/imported/cache.bin'), 'cache-v2', $utf8)
    Assert-Id ((Get-BzmagAppSourceDigestV2 $fix) -eq $v2Base) '.godot/ mutation must not change the V2 digest (import-cache non-input).'

    # Live-tree anchors (Review I disposition): the pointer digest is in
    # the manifest's OWN algorithm. A V2-built pointer (NS19+) must
    # recompute under V2; a V1-built pointer (pre-NS19) under V1. Either
    # way the live recomputation in that algorithm must match exactly --
    # and the OTHER algorithm must NOT be silently reinterpreted as the
    # owner. (The NS18 pointer ba1ded43... spot-check lives in the NS19
    # ledger: V1 recomputed it byte-for-byte before recertification.)
    $liveApp = Join-Path $Repo 'app'
    $pointer = Get-Content -LiteralPath (Join-Path $Repo 'BZ_MAP_MAG.release.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $liveV1 = Get-BzmagAppSourceDigestV1 $liveApp
    $liveV2 = Get-BzmagAppSourceDigestV2 $liveApp
    $ptrDigest = [string] $pointer.sourceDigest
    Assert-Id (($ptrDigest -eq $liveV2) -or ($ptrDigest -eq $liveV1)) "Pointer sourceDigest must recompute under its own algorithm on the live tree (pointer=$ptrDigest v1=$liveV1 v2=$liveV2)."
    Assert-Id ($liveV2 -ne $liveV1) 'Live V2 digest must differ from V1 (png/ico/uid inputs now admitted).'
} finally {
    Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: source digest contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: source digest contract ($($script:assertions) assertions: V1 historical recompute on live tree, V2 png/ico/uid/new-type mutation sensitivity, tests/.godot non-inputs)"
Write-Output 'FAILURES: 0'
exit 0
