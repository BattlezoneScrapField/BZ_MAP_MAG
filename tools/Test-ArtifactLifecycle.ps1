[CmdletBinding()]
param(
    [string] $Repo = '',
    [string] $OlderArtifactDir = '',
    [string] $Game = 'V:/__STORE_V/_SOFT/Steam/steamapps/common/BZ2R',
    [string] $MissionFixture = '',
    [string] $ScratchRoot = '',
    [switch] $KeepScratch
)

# Stage 9 portable artifact road: install an older release bundle, seed real
# user settings, start it, upgrade over it with the current clean artifact,
# verify byte identity and preserved settings, validate a real map through the
# packaged validator, uninstall the app folder and confirm user settings stay.
# Every artifact start gets a private APPDATA; the operator profile is never
# read or written by this probe.

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path }
$Repo = (Resolve-Path -LiteralPath $Repo).Path
. (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')
. (Join-Path $PSScriptRoot 'Publication.ps1')

$script:assertions = 0
$script:failures = @()
function Assert-Life([bool] $Condition, [string] $Message) {
    $script:assertions++
    if ($Condition) {
        Write-Host "PASS: $Message"
    } else {
        $script:failures += $Message
        Write-Host "FAIL: $Message"
    }
}
function Read-Json([string] $Path) {
    return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
}
function Test-BundleHashes([string] $BundleDir, [string] $Label, $Manifest) {
    $ok = $true
    $exePath = Join-Path $BundleDir 'BZ_MAP_MAG.exe'
    $pckPath = Join-Path $BundleDir 'BZ_MAP_MAG.pck'
    $manPath = Join-Path $BundleDir 'BZ_MAP_MAG.manifest.json'
    foreach ($p in @($exePath, $pckPath, $manPath)) {
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { $ok = $false; Write-Host "  missing $Label companion: $p" }
    }
    if ($ok) {
        if ((Get-BzmagSha256 $exePath) -ne ([string]$Manifest.exeSha256).ToLowerInvariant()) { $ok = $false; Write-Host "  $Label EXE hash != manifest" }
        if ((Get-BzmagSha256 $pckPath) -ne ([string]$Manifest.pckSha256).ToLowerInvariant()) { $ok = $false; Write-Host "  $Label PCK hash != manifest" }
    }
    if ($Manifest.PSObject.Properties.Name -contains 'helpers') {
        foreach ($entry in @($Manifest.helpers.PSObject.Properties)) {
            $leaf = Split-Path -Leaf ([string]$entry.Name)
            $helperPath = Join-Path (Join-Path $BundleDir 'tools') $leaf
            if (-not (Test-Path -LiteralPath $helperPath -PathType Leaf)) { $ok = $false; Write-Host "  $Label helper missing: $leaf" }
            elseif ((Get-BzmagSha256 $helperPath) -ne ([string]$entry.Value).ToLowerInvariant()) { $ok = $false; Write-Host "  $Label helper hash mismatch: $leaf" }
        }
    } else {
        $ok = $false
        Write-Host "  $Label manifest has no helpers map"
    }
    return $ok
}
function Copy-Bundle([string] $SourceDir, [string] $DestDir) {
    [IO.Directory]::CreateDirectory($DestDir) | Out-Null
    foreach ($name in @('BZ_MAP_MAG.exe', 'BZ_MAP_MAG.pck', 'BZ_MAP_MAG.manifest.json')) {
        Copy-Item -LiteralPath (Join-Path $SourceDir $name) -Destination (Join-Path $DestDir $name) -Force
    }
    $toolsSource = Join-Path $SourceDir 'tools'
    $toolsDest = Join-Path $DestDir 'tools'
    if (Test-Path -LiteralPath $toolsDest) { Remove-Item -LiteralPath $toolsDest -Recurse -Force }
    [IO.Directory]::CreateDirectory($toolsDest) | Out-Null
    if (Test-Path -LiteralPath $toolsSource -PathType Container) {
        foreach ($f in @(Get-ChildItem -LiteralPath $toolsSource -File)) {
            Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $toolsDest $f.Name) -Force
        }
    }
}
function Invoke-ArtifactHeadless([string] $ExePath, [string] $WorkingDir, [string] $LogPath, [string] $ProfileAppData, [string[]] $ExtraArgs) {
    $previous = $env:APPDATA
    $argLine = "--headless --log-file `"$LogPath`""
    foreach ($arg in $ExtraArgs) { $argLine += " `"$($arg.Replace('"', '\"'))`"" }
    try {
        $env:APPDATA = $ProfileAppData
        $proc = Start-Process -FilePath $ExePath -ArgumentList $argLine -WorkingDirectory $WorkingDir -WindowStyle Hidden -PassThru
        $finished = $proc.WaitForExit(45000)
        if (-not $finished) {
            try { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue } catch {}
            return @{ ExitCode = -999; TimedOut = $true }
        }
        return @{ ExitCode = $proc.ExitCode; TimedOut = $false }
    } finally {
        if ($null -eq $previous) { Remove-Item Env:APPDATA -ErrorAction SilentlyContinue } else { $env:APPDATA = $previous }
    }
}
function Get-LogProblems([string] $LogPath) {
    if (-not (Test-Path -LiteralPath $LogPath -PathType Leaf)) { return @('log file missing') }
    $text = [IO.File]::ReadAllText($LogPath)
    $problems = @()
    if ($text -match 'SCRIPT ERROR') { $problems += 'SCRIPT ERROR in log' }
    if ($text -match '(?m)^Parse Error:') { $problems += 'Parse Error in log' }
    # Godot's --quit fast teardown prints known RID/ObjectDB/resource-leak
    # diagnostics even for source Godot (exit 0). Anything else in the log is
    # an unexpected runtime diagnostic and must fail the probe.
    $allowedTeardown = @(
        '^Godot Engine v[0-9]',
        '^ERROR: \d+ RID allocations of type ''.+'' were leaked at exit\.$',
        '^ERROR: \d+ resources still in use at exit \(run with --verbose for details\)\.$',
        '^WARNING: \d+ RID of type ".+" was leaked\.$',
        '^WARNING: \d+ RIDs of type ".+" were leaked\.$',
        '^WARNING: \d+ ObjectDB instances were leaked at exit \(run with --verbose for details\)\.$',
        '^\s+at: _free_rids \(servers/rendering/renderer_canvas_cull\.cpp:\d+\)$',
        '^\s+at: cleanup \(core/object/object\.cpp:\d+\)$',
        '^\s+at: clear \(core/io/resource\.cpp:\d+\)$'
    )
    foreach ($raw in ($text -split "`r?`n")) {
        $line = $raw.TrimEnd()
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $ok = $false
        foreach ($pattern in $allowedTeardown) {
            if ($line -match $pattern) { $ok = $true; break }
        }
        if (-not $ok) { $problems += ("unexpected log line: " + $line) }
    }
    return $problems
}

$pointer = Read-Json (Join-Path $Repo 'BZ_MAP_MAG.release.json')
$rootManifest = Read-Json (Join-Path $Repo 'BZ_MAP_MAG.manifest.json')
$currentBuild = [string]$pointer.buildRevision

# 1. Current root artifact identity and complete publication graph.
$graphProblems = @(Test-BzmagPublicationGraph $Repo)
Assert-Life ($graphProblems.Count -eq 0) ("current publication graph valid: " + ($(if ($graphProblems.Count -eq 0) { $currentBuild } else { $graphProblems -join '; ' })))
$currentReleaseDir = Join-Path $Repo ([string]$pointer.releaseDir)
Assert-Life (Test-Path -LiteralPath $currentReleaseDir -PathType Container) "current immutable release directory exists: $currentReleaseDir"
Assert-Life ([string]$rootManifest.buildRevision -eq $currentBuild -and [string]$rootManifest.schema -eq 'bzmag.build-manifest/5') "root manifest matches release pointer buildRevision $currentBuild"

# 2. Choose the older release bundle (prefer the last certified artifact, then
# newest other complete release directory).
$olderDir = ''
if ($OlderArtifactDir) {
    $olderDir = (Resolve-Path -LiteralPath $OlderArtifactDir).Path
} else {
    $summaryPath = Join-Path $Repo 'docs/acceptance-summary.json'
    $preferred = ''
    if (Test-Path -LiteralPath $summaryPath -PathType Leaf) {
        try { $preferred = [string](Read-Json $summaryPath).artifact.buildRevision } catch { $preferred = '' }
    }
    if ($preferred -and $preferred -ne $currentBuild) {
        $candidate = Join-Path $Repo (Join-Path 'build/releases' $preferred)
        if (Test-Path -LiteralPath (Join-Path $candidate 'BZ_MAP_MAG.manifest.json') -PathType Leaf) { $olderDir = $candidate }
    }
    if (-not $olderDir) {
        $releasesRoot = Join-Path $Repo 'build/releases'
        $choices = @()
        if (Test-Path -LiteralPath $releasesRoot -PathType Container) {
            foreach ($d in @(Get-ChildItem -LiteralPath $releasesRoot -Directory)) {
                if ($d.Name -eq $currentBuild) { continue }
                $manPath = Join-Path $d.FullName 'BZ_MAP_MAG.manifest.json'
                if (-not (Test-Path -LiteralPath $manPath -PathType Leaf)) { continue }
                if (-not (Test-Path -LiteralPath (Join-Path $d.FullName 'BZ_MAP_MAG.exe') -PathType Leaf)) { continue }
                if (-not (Test-Path -LiteralPath (Join-Path $d.FullName 'BZ_MAP_MAG.pck') -PathType Leaf)) { continue }
                try {
                    $m = Read-Json $manPath
                    if ([string]$m.schema -ne 'bzmag.build-manifest/5') { continue }
                    $choices += [pscustomobject]@{ Path = $d.FullName; Built = [string]$m.builtAtUtc; Rev = [string]$m.buildRevision }
                } catch { continue }
            }
        }
        if ($choices.Count -gt 0) {
            $olderDir = ($choices | Sort-Object Built -Descending | Select-Object -First 1).Path
        }
    }
}
Assert-Life ([bool]$olderDir -and (Test-Path -LiteralPath (Join-Path $olderDir 'BZ_MAP_MAG.manifest.json') -PathType Leaf)) "older release bundle available: $olderDir"
if (-not $olderDir) {
    Write-Output ("FAIL: artifact lifecycle contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
$olderManifest = Read-Json (Join-Path $olderDir 'BZ_MAP_MAG.manifest.json')
Assert-Life ([string]$olderManifest.buildRevision -ne $currentBuild) "older bundle $($olderManifest.buildRevision) is a different version from current $currentBuild"
Assert-Life (Test-BundleHashes $olderDir 'older' $olderManifest) "older bundle EXE/PCK/helper hashes match its manifest"
Assert-Life (Test-BundleHashes $currentReleaseDir 'current' $rootManifest) "current bundle EXE/PCK/helper hashes match root manifest"

# 3. Prepare isolated scratch: app folder, private APPDATA and real settings.
$scratchBase = if ($ScratchRoot) { $ScratchRoot } elseif (Test-Path -LiteralPath 'V:/_TEMP_' -PathType Container) { 'V:/_TEMP_' } else { [IO.Path]::GetTempPath() }
$scratch = Join-Path $scratchBase ('bzmag-lifecycle-' + [guid]::NewGuid().ToString('N'))
$installDir = Join-Path $scratch 'install'
$profileAppData = Join-Path $scratch 'appdata'
$profileDir = Join-Path $profileAppData 'Godot/app_userdata/BZ_MAP_MAG'
$cfgPath = Join-Path $profileDir 'editor.cfg'
$autosavesDir = Join-Path $scratch 'autosaves'
$liveCfg = Join-Path $env:APPDATA 'Godot/app_userdata/BZ_MAP_MAG/editor.cfg'
$liveCfgExisted = Test-Path -LiteralPath $liveCfg -PathType Leaf
$liveCfgHash = if ($liveCfgExisted) { Get-BzmagSha256 $liveCfg } else { '' }
$liveCfgMtime = if ($liveCfgExisted) { (Get-Item -LiteralPath $liveCfg).LastWriteTimeUtc } else { [DateTime]::MinValue }

$fixtureDir = Join-Path $scratch 'fixture'
$validateOut = Join-Path $scratch 'validation.json'
$oldLog = Join-Path $scratch 'start-old.log'
$newLog = Join-Path $scratch 'start-new.log'
$validateLog = Join-Path $scratch 'validate.log'
try {
    [IO.Directory]::CreateDirectory($profileDir) | Out-Null
    [IO.Directory]::CreateDirectory($autosavesDir) | Out-Null
    Copy-Bundle $olderDir $installDir
    $gameCfgValue = $Game.Replace('\', '/')
    $autosaveCfgValue = $autosavesDir.Replace('\', '/')
    $settingsText = @"
[upgrade_probe]

marker="keep-me"
count=7

[workspace]

left_width=168
right_width=224
split_ratio=0.68
left_tab=1
center_mode=0
preset=0

[camera]

profile="rts"
speed=1.75

[playtest]

game="$gameCfgValue"
vrv=""

[autosave]

root="$autosaveCfgValue"

[ui]

theme="vintageclassic"
font_size=18
compact=true
"@
    $utf8 = New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($cfgPath, $settingsText, $utf8)
    [IO.File]::WriteAllText((Join-Path $autosavesDir 'user-recovery-sentinel.bzmag'), '{"userData":true}', $utf8)
    $seedHash = Get-BzmagSha256 $cfgPath

    # 4. Install old bundle and start it with real settings.
    Assert-Life (Test-Path -LiteralPath (Join-Path $installDir 'BZ_MAP_MAG.exe') -PathType Leaf) "older bundle installed into portable app folder"
    $oldRun = Invoke-ArtifactHeadless (Join-Path $installDir 'BZ_MAP_MAG.exe') $installDir $oldLog $profileAppData @('--quit')
    Assert-Life (-not $oldRun.TimedOut -and $oldRun.ExitCode -eq 0) "older installed artifact started headless (exit $($oldRun.ExitCode), timedOut=$($oldRun.TimedOut))"
    $oldLogProblems = @(Get-LogProblems $oldLog)
    Assert-Life ($oldLogProblems.Count -eq 0) ("older artifact log contains only expected startup output: " + ($(if ($oldLogProblems.Count -eq 0) { 'ok' } else { $oldLogProblems -join '; ' })))
    $oldCfgText = [IO.File]::ReadAllText($cfgPath)
    $oldSettingsIntact = ($oldCfgText -match '(?s)\[upgrade_probe\].*?marker="keep-me"' -and
        $oldCfgText -match '(?s)\[upgrade_probe\].*?count=7' -and
        $oldCfgText -match '(?s)\[camera\].*?profile="rts"' -and
        $oldCfgText -match '(?s)\[camera\].*?speed=1\.75' -and
        $oldCfgText -match '(?s)\[ui\].*?theme="vintageclassic"' -and
        $oldCfgText -match '(?s)\[ui\].*?font_size=18' -and
        $oldCfgText -match '(?s)\[ui\].*?compact=true')
    Assert-Life $oldSettingsIntact "older version preserved real settings values and unknown [upgrade_probe] section"
    Assert-Life ((Test-Path -LiteralPath (Join-Path $autosavesDir 'user-recovery-sentinel.bzmag') -PathType Leaf)) "older version left seeded user autosave data untouched"
    $postOldHash = Get-BzmagSha256 $cfgPath

    # 5. Upgrade by copying the current clean artifact over the installation.
    Copy-Bundle $currentReleaseDir $installDir
    $installedManifest = Read-Json (Join-Path $installDir 'BZ_MAP_MAG.manifest.json')
    Assert-Life ([string]$installedManifest.buildRevision -eq $currentBuild) "upgrade installed current manifest $currentBuild over $($olderManifest.buildRevision)"
    Assert-Life (Test-BundleHashes $installDir 'upgraded' $installedManifest) "upgraded installed EXE/PCK/helpers match current manifest"
    $newCfgHashBefore = Get-BzmagSha256 $cfgPath
    $newCfgMtimeBefore = (Get-Item -LiteralPath $cfgPath).LastWriteTimeUtc

    # 6. Start the upgraded artifact: settings bytes and mtime must stay untouched.
    $newRun = Invoke-ArtifactHeadless (Join-Path $installDir 'BZ_MAP_MAG.exe') $installDir $newLog $profileAppData @('--quit')
    Assert-Life (-not $newRun.TimedOut -and $newRun.ExitCode -eq 0) "upgraded artifact started headless (exit $($newRun.ExitCode), timedOut=$($newRun.TimedOut))"
    $newLogProblems = @(Get-LogProblems $newLog)
    Assert-Life ($newLogProblems.Count -eq 0) ("upgraded artifact log contains only expected startup output: " + ($(if ($newLogProblems.Count -eq 0) { 'ok' } else { $newLogProblems -join '; ' })))
    $newCfgHashAfter = Get-BzmagSha256 $cfgPath
    $newCfgMtimeAfter = (Get-Item -LiteralPath $cfgPath).LastWriteTimeUtc
    Assert-Life ($newCfgHashAfter -eq $postOldHash) "upgraded artifact preserved settings bytes and unknown [upgrade_probe] section"
    Assert-Life ($newCfgMtimeAfter -eq $newCfgMtimeBefore) "upgraded artifact startup did not rewrite editor.cfg (mtime unchanged)"

    # 7. Run the packaged validator from the upgraded artifact on a real Stock map.
    if (-not $MissionFixture) {
        $MissionFixture = Join-Path $Game 'maps/Missions/Instant/PLGR/plgr.bzn'
    }
    $fixtureSourceDir = Split-Path -Parent $MissionFixture
    Assert-Life (Test-Path -LiteralPath $Game -PathType Container) "game dependency directory exists: $Game"
    Assert-Life (Test-Path -LiteralPath $MissionFixture -PathType Leaf) "validator map fixture exists: $MissionFixture"
    if ((Test-Path -LiteralPath $MissionFixture -PathType Leaf) -and (Test-Path -LiteralPath $Game -PathType Container)) {
        [IO.Directory]::CreateDirectory($fixtureDir) | Out-Null
        $stem = [IO.Path]::GetFileNameWithoutExtension($MissionFixture)
        foreach ($f in @(Get-ChildItem -LiteralPath $fixtureSourceDir -File -Filter "$stem.*")) {
            Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $fixtureDir $f.Name) -Force
        }
        $infPath = Join-Path $fixtureDir "$stem.inf"
        if (-not (Test-Path -LiteralPath $infPath -PathType Leaf)) {
            [IO.File]::WriteAllText($infPath, "[DESCRIPTION]`r`nmissionName = `"$stem`"`r`n", [Text.Encoding]::ASCII)
        }
        $stageBzn = Join-Path $fixtureDir "$stem.bzn"
        $valRun = Invoke-ArtifactHeadless (Join-Path $installDir 'BZ_MAP_MAG.exe') $installDir $validateLog $profileAppData @('--', '--validate-playtest', $stageBzn, $validateOut, '--game', $Game, '--mod', 'stock', '--noscript')
        Assert-Life (-not $valRun.TimedOut -and $valRun.ExitCode -eq 0) "packaged validator command exited 0 (exit $($valRun.ExitCode))"
        $valLogProblems = @(Get-LogProblems $validateLog)
        Assert-Life ($valLogProblems.Count -eq 0) ("packaged validator log contains only expected output: " + ($(if ($valLogProblems.Count -eq 0) { 'ok' } else { $valLogProblems -join '; ' })))
        $valJson = $null
        if (Test-Path -LiteralPath $validateOut -PathType Leaf) {
            try { $valJson = Read-Json $validateOut } catch { $valJson = $null }
        }
        Assert-Life ($null -ne $valJson) "packaged validator wrote valid JSON"
        if ($null -ne $valJson) {
            Assert-Life ([string]$valJson.route -eq 'native' -and [int]$valJson.version -eq 1192) "packaged validator admitted Stock 1192 native route"
            Assert-Life ($valJson.compatibility.ok -eq $true -and [string]$valJson.compatibility.playtestStatus -eq 'READY' -and [bool]$valJson.compatibility.profileCompatible -eq $true) "packaged validator READY and profile compatible"
        }
    }

    # 8. Uninstall removes the app folder and leaves user settings + data.
    Remove-Item -LiteralPath $installDir -Recurse -Force
    Assert-Life (-not (Test-Path -LiteralPath $installDir)) "uninstall removed the portable app folder"
    Assert-Life ((Test-Path -LiteralPath $cfgPath -PathType Leaf) -and ((Get-BzmagSha256 $cfgPath) -eq $postOldHash)) "uninstall left user settings intact (editor.cfg bytes unchanged)"
    Assert-Life (Test-Path -LiteralPath (Join-Path $autosavesDir 'user-recovery-sentinel.bzmag') -PathType Leaf) "uninstall left user autosave data intact"

    # 9. The operator's live profile was never touched by any of this.
    $liveAfterExists = Test-Path -LiteralPath $liveCfg -PathType Leaf
    if ($liveCfgExisted) {
        $liveHashAfter = if ($liveAfterExists) { Get-BzmagSha256 $liveCfg } else { '' }
        $liveMtimeAfter = if ($liveAfterExists) { (Get-Item -LiteralPath $liveCfg).LastWriteTimeUtc } else { [DateTime]::MinValue }
        Assert-Life ($liveAfterExists -and $liveHashAfter -eq $liveCfgHash -and $liveMtimeAfter -eq $liveCfgMtime) "operator live editor.cfg untouched (bytes and mtime unchanged)"
    } else {
        Assert-Life (-not $liveAfterExists) "operator live editor.cfg still absent (probe stayed isolated)"
    }
} finally {
    if (-not $KeepScratch) {
        Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
    } else {
        Write-Host "scratch kept: $scratch"
    }
}

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: artifact lifecycle contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: artifact lifecycle contract ($($script:assertions) assertions: publication graph, old install with real settings, upgrade hash identity, preserved settings incl mtime and unknown section, packaged validator READY, uninstall keeps user data, operator profile untouched)"
Write-Output 'FAILURES: 0'
exit 0
