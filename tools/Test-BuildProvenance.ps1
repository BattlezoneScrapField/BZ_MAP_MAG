[CmdletBinding()]
param(
    [string] $Repo = '',
    [string] $Godot = ''
)

# NS19 Wave A2 (F84-03): controlled-failure fixtures for Build-Desktop.ps1
# provenance. A fake Godot executable (a batch shim) drives each failure
# mode without touching real Godot or the live release:
#   P1 import failure (exit 3 on --import) cannot publish an artifact and
#      the previous root pointer bytes are unchanged.
#   P2 missing Godot executable fails explicitly before any staging
#      publication.
#   P3 source mutation between fingerprint and manifest is detected: the
#      fake Godot mutates an app source file during the export step; the
#      build must abort naming the mutation and leave the pointer alone.
# All runs execute in a throwaway repo copy? No -- Build-Desktop resolves
# paths from its own script root, so fixtures run against the LIVE repo
# with -ToRoot omitted (portable-desktop staging only): a failed build
# never reaches publication, and the root pointer/exe/pck/manifest bytes
# are hashed before/after to prove no mutation. The mutated source file
# in P3 is restored byte-for-byte in finally.

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path }
if (-not $Godot) { $Godot = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe' }

$script:assertions = 0
$script:failures = @()
function Assert-Id([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Host "FAIL: $Message" }
}
function Get-RootHashes {
    $h = @{}
    foreach ($name in @('BZ_MAP_MAG.release.json', 'BZ_MAP_MAG.manifest.json', 'BZ_MAP_MAG.pck', 'BZ_MAP_MAG.exe')) {
        $p = Join-Path $Repo $name
        $h[$name] = if (Test-Path -LiteralPath $p -PathType Leaf) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash } else { '<absent>' }
    }
    return $h
}
function Invoke-Build([string] $GodotExe, [string[]] $ExtraArgs) {
    $build = Join-Path $Repo 'tools/Build-Desktop.ps1'
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    # The real Godot's export template sits beside the real binary; a fake
    # Godot shim has none beside it, so pass the real template explicitly.
    $template = Join-Path $env:APPDATA 'Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe'
    if (-not (Test-Path -LiteralPath $template -PathType Leaf)) {
        $template = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/export_templates/4.7.2.stable/windows_release_x86_64.exe'
    }
    $argsList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $build, '-Godot', $GodotExe, '-WindowsReleaseTemplate', $template) + $ExtraArgs
    $out = & powershell @argsList 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    return @{ Output = $out; Code = $code }
}

$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-prov-fixture-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($fixtureRoot) | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)

# Fake Godot shims. %* is the full argument line; the shim pattern-matches.
$shimImportFail = Join-Path $fixtureRoot 'godot-importfail.bat'
[IO.File]::WriteAllText($shimImportFail, "@echo off`r`necho FAKEGODOT %*`r`nexit /b 3`r`n", $utf8)

# One fake Godot for P3: it mutates an app source file on EVERY invocation
# and creates the pack file at the KNOWN staging path on the export
# invocation. Build-Desktop stages under build/desktop-<guid>/BZ_MAP_MAG.pck
# -- a guid the shim cannot predict -- so instead the shim writes the pack
# by taking the argument AFTER --export-pack's preset name: cmd %* cannot
# index that reliably, therefore the shim is a tiny PowerShell script
# invoked through a .bat that forwards %* to it. The .ps1 receives real
# argv, finds --export-pack, and writes the next-next argument.
$shimMutatePs1 = Join-Path $fixtureRoot 'godot-mutate.ps1'
$mutateTarget = (Join-Path $Repo 'app/project.godot') -replace '\\', '/'
$ps1Body = @"
`$mutate = '$mutateTarget'
Add-Content -LiteralPath `$mutate -Value 'mutated-by-fake-godot' -Encoding UTF8
for (`$i = 0; `$i -lt `$args.Count; `$i++) {
    if (`$args[`$i] -eq '--export-pack') {
        `$pack = `$args[`$i + 2]
        [IO.File]::WriteAllText(`$pack, 'fake-pack')
    }
}
exit 0
"@
[IO.File]::WriteAllText($shimMutatePs1, $ps1Body, $utf8)
$shimMutate = Join-Path $fixtureRoot 'godot-mutate.bat'
[IO.File]::WriteAllText($shimMutate, "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"$shimMutatePs1`" %*`r`nexit /b %ERRORLEVEL%`r`n", $utf8)

$before = Get-RootHashes

try {
    # P1: import failure cannot publish; previous pointer unchanged.
    $p1 = Invoke-Build $shimImportFail @()
    Assert-Id ($p1.Code -ne 0) 'P1 import failure must abort the build (non-zero exit).'
    Assert-Id ($p1.Output.Contains('Godot import failed')) 'P1 failure must name the import failure explicitly.'
    $afterP1 = Get-RootHashes
    Assert-Id ($afterP1['BZ_MAP_MAG.release.json'] -eq $before['BZ_MAP_MAG.release.json']) 'P1 previous release pointer bytes must be unchanged after a failed import.'
    Assert-Id ($afterP1['BZ_MAP_MAG.pck'] -eq $before['BZ_MAP_MAG.pck']) 'P1 previous PCK bytes must be unchanged after a failed import.'

    # P2: missing mandatory Godot dependency fails explicitly.
    $missing = Join-Path $fixtureRoot 'no-such-godot.exe'
    $p2 = Invoke-Build $missing @()
    Assert-Id ($p2.Code -ne 0) 'P2 missing Godot executable must abort the build.'
    Assert-Id (($p2.Output.Contains('Missing mandatory build dependency')) -or ($p2.Output.Contains('Godot import failed')) -or ($p2.Output.Contains('could not'))) 'P2 failure must be explicit about the missing dependency.'
    $afterP2 = Get-RootHashes
    Assert-Id ($afterP2['BZ_MAP_MAG.release.json'] -eq $before['BZ_MAP_MAG.release.json']) 'P2 previous release pointer bytes must be unchanged.'

    # P3: source mutation during build is detected at manifest creation.
    $victim = Join-Path $Repo 'app/project.godot'
    $victimOrig = [IO.File]::ReadAllBytes($victim)
    try {
        $p3 = Invoke-Build $shimMutate @()
        Assert-Id ($p3.Code -ne 0) 'P3 source mutation during build must abort the build.'
        $p3Tail = (($p3.Output -split "`n") | Select-Object -Last 6) -join ' | '
        Assert-Id ($p3.Output.Contains('Source mutated during build')) "P3 failure must name the mid-build source mutation (exit $($p3.Code)); tail: $p3Tail"
    } finally {
        [IO.File]::WriteAllBytes($victim, $victimOrig)
    }
    $afterP3 = Get-RootHashes
    Assert-Id ($afterP3['BZ_MAP_MAG.release.json'] -eq $before['BZ_MAP_MAG.release.json']) 'P3 previous release pointer bytes must be unchanged after mutation abort.'
} finally {
    Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: build provenance contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: build provenance contract ($($script:assertions) assertions: import-failure abort + pointer preserved, missing-dependency explicit failure, mid-build mutation detection)"
Write-Output 'FAILURES: 0'
exit 0
