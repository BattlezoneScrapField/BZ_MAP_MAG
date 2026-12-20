[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Godot,
    [string] $WindowsReleaseTemplate,
    [switch] $ToRoot,
    [switch] $RequireClean,
    [switch] $SimulatePublishFailure,
    [int] $SimulatePublishFailureAt = 0
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')
. (Join-Path $PSScriptRoot 'Publication.ps1')
$repo = Split-Path -Parent $PSScriptRoot
$app = Join-Path $repo 'app'
function Test-BzmagPythonExecutable([string] $Executable, [string[]] $PrefixArgs = @()) {
    # A broken py launcher or WindowsApps alias can fail on stderr; under
    # ErrorActionPreference=Stop PowerShell 5.1 turns that into a terminating
    # NativeCommandError before the next working candidate is tried.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $probeArgs = @($PrefixArgs) + @('--version')
        $null = & $Executable @probeArgs 2>&1 | Out-String
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    } finally {
        $ErrorActionPreference = $previous
    }
}
function Get-BzmagWorkingPython {
    $pyLauncher = Get-Command 'py' -ErrorAction SilentlyContinue
    $pythonCmd = Get-Command 'python' -ErrorAction SilentlyContinue
    if ($pyLauncher) {
        foreach ($ver in '-3.11', '-3') {
            if (Test-BzmagPythonExecutable $pyLauncher.Source @($ver)) { return @($pyLauncher.Source, $ver) }
        }
    }
    if ($pythonCmd -and $pythonCmd.Source -notlike '*\WindowsApps\*') {
        if (Test-BzmagPythonExecutable $pythonCmd.Source) { return @($pythonCmd.Source) }
    }
    if ($pythonCmd) {
        if (Test-BzmagPythonExecutable $pythonCmd.Source) { return @($pythonCmd.Source) }
    }
    return @()
}
function Get-BzmagPythonArgs([string[]] $Command, [string[]] $ScriptArgs) {
    # A single-element command array (python.exe without a py --version prefix)
    # must not turn into a descending PowerShell range and pass the interpreter
    # path itself as script argument 0.
    $result = @()
    for ($i = 1; $i -lt $Command.Count; $i++) { $result += $Command[$i] }
    foreach ($arg in $ScriptArgs) { $result += $arg }
    return $result
}
# Mandatory build dependencies fail explicitly (F84-03): a missing Godot
# binary must name itself, never surface as a raw Start-Process error
# deep inside the staging sequence.
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Missing mandatory build dependency: Godot executable '$Godot'." }
$runtimeHelpers = @('Start-Playtest.ps1','Playtest-Assets.ps1','Run-Ownership.ps1','Acceptance-Lock.ps1','Find-Bzcc.ps1','New-FlatTerrainSnapshot.ps1','Publication.ps1')
if (-not $WindowsReleaseTemplate) {
    $candidate = Join-Path $env:APPDATA 'Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe'
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
        $WindowsReleaseTemplate = $candidate
    } else {
        # A portable/self-contained Godot install keeps its export templates beside
        # the binary (…/<version>/export_templates/<x.y.z>.stable/). Resolve the
        # newest windows_release_x86_64.exe there instead of refusing outright.
        $templatesRoot = Join-Path (Split-Path -Parent $Godot) 'export_templates'
        $beside = @(Get-ChildItem -LiteralPath $templatesRoot -Directory -ErrorAction SilentlyContinue |
            ForEach-Object { Join-Path $_.FullName 'windows_release_x86_64.exe' } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
            Sort-Object -Property { (Get-Item -LiteralPath $_).LastWriteTimeUtc } -Descending)
        if ($beside.Count -gt 0) {
            $WindowsReleaseTemplate = $beside[0]
        } else {
            throw 'Pass -WindowsReleaseTemplate with the Godot windows_release_x86_64.exe template.'
        }
    }
}

# A standalone build owns the checkout for its whole lifetime: it shares the
# Godot import cache, writes build/desktop-* staging and publishes root files
# that an acceptance run may be verifying. The lock also protects the staging
# directory from a sibling Clean-Build. A build started by an already-authorized
# parent reuses the inherited token instead of deadlocking on its own lock.
$buildOwnership = Enter-BzmagBuildOwnership $repo
try {
$stage = (New-Item -ItemType Directory -Path (Join-Path $repo ('build/desktop-' + [guid]::NewGuid().ToString('N'))) -Force).FullName
$pack = Join-Path $stage 'BZ_MAP_MAG.pck'
$stageExe = Join-Path $stage 'BZ_MAP_MAG.exe'
$manifestPath = Join-Path $stage 'BZ_MAP_MAG.manifest.json'
$log = Join-Path $stage 'export.log'
# NS19 Wave A2 (F84-03): build provenance is fail-closed. The import exit
# code and diagnostic output are captured and a failed import aborts the
# build BEFORE export -- stale cached resources must never silently
# substitute for a failed import. The source fingerprint baseline is
# taken AFTER import (Review I): import legitimately writes .uid/.import
# sidecars into the V2-admitted set, so bracketing the import itself
# would brick builds on trees missing generated sidecars. The bracket
# then covers export+icon+manifest creation, where a mutation means the
# manifest would describe other bytes than the pack.
# Re-import project resources (including embedded Verdana_m1 bitmap strikes) before pack export.
$importLog = Join-Path $stage 'import.log'
$importCmd = "--headless --path `"$app`" --log-file `"$importLog`" --import"
$importProc = Start-Process -FilePath $Godot -ArgumentList $importCmd -WindowStyle Hidden -PassThru -Wait -ErrorAction Stop
if ($importProc.ExitCode -ne 0) {
    throw "Godot import failed (exit $($importProc.ExitCode)); refusing to export from a possibly stale import cache. See $importLog"
}
$sourceFingerprintBefore = Get-BzmagAppSourceDigestV2 $app
$command = "--headless --path `"$app`" --log-file `"$log`" --export-pack `"Windows Desktop`" `"$pack`""
$process = Start-Process -FilePath $Godot -ArgumentList $command -WindowStyle Hidden -PassThru -Wait
if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $pack -PathType Leaf)) {
    throw "Godot could not export the pack. See $log"
}
Copy-Item -LiteralPath $WindowsReleaseTemplate -Destination $stageExe -Force
$iconIco = Join-Path $app 'assets/icon.ico'
$iconPatcher = Join-Path $PSScriptRoot 'Set-ExeIcon.py'
if ((Test-Path -LiteralPath $iconIco -PathType Leaf) -and (Test-Path -LiteralPath $iconPatcher -PathType Leaf)) {
    $pythonCmd = @(Get-BzmagWorkingPython)
    if ($pythonCmd.Count -eq 0) { throw 'No working Python 3 interpreter found for the EXE icon tooling.' }
    $pyArgs = @(Get-BzmagPythonArgs $pythonCmd @($iconPatcher, $stageExe, $iconIco))
    & $pythonCmd[0] @pyArgs | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to embed Windows PE icon resource into $stageExe (exit $LASTEXITCODE)."
    }
}
$iconVerifier = Join-Path $PSScriptRoot 'Verify-ExeIcon.py'
if ((Test-Path -LiteralPath $iconIco -PathType Leaf) -and (Test-Path -LiteralPath $iconVerifier -PathType Leaf)) {
    $pythonCmd = @(Get-BzmagWorkingPython)
    if ($pythonCmd.Count -eq 0) { throw 'No working Python 3 interpreter found for the EXE icon verification.' }
    $verifyLog = Join-Path $stage 'icon-verify.json'
    $pyArgs = @(Get-BzmagPythonArgs $pythonCmd @($iconVerifier, $stageExe, $iconIco))
    & $pythonCmd[0] @pyArgs | Out-File -LiteralPath $verifyLog -Encoding utf8
    if ($LASTEXITCODE -ne 0) {
        throw "Packaged EXE icon does not match app/assets/icon.ico byte-for-byte. See $verifyLog"
    }
}

# Fail-closed git identity (F84-03): an unresolvable HEAD or a failed
# status query is UNKNOWN dirtiness, never "clean". -RequireClean refuses;
# a non-clean build records the unknown state in the manifest instead of
# stamping a clean-looking identity onto unidentified source.
$gitHead = ''
$gitHeadOk = $false
try {
    $gitHead = (& git -C $repo rev-parse HEAD 2>$null | Out-String).Trim()
    $gitHeadOk = ($LASTEXITCODE -eq 0) -and ($gitHead -match '^[0-9a-f]{40}$')
} catch { $gitHeadOk = $false }
$gitShort = if ($gitHeadOk) { $gitHead.Substring(0, 7) } else { 'nogit' }
$dirtyRaw = @()
$gitStatusOk = $false
try {
    $dirtyRaw = @(& git -C $repo status --porcelain 2>$null | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $gitStatusOk = ($LASTEXITCODE -eq 0)
} catch { $gitStatusOk = $false }
$gitDirty = ($dirtyRaw.Count -gt 0) -or (-not $gitHeadOk) -or (-not $gitStatusOk)
$gitIdentityUnknown = (-not $gitHeadOk) -or (-not $gitStatusOk)
if ($RequireClean -and $gitIdentityUnknown) {
    throw "Refusing clean release build: git identity is UNKNOWN (headOk=$gitHeadOk statusOk=$gitStatusOk). A failed identity discovery never satisfies -RequireClean."
}
if ($RequireClean -and $gitDirty) {
    throw "Refusing clean release build: working tree has $($dirtyRaw.Count) uncommitted change(s). Commit or stash before building with -RequireClean."
}
$dirtyFingerprint = ''
if ($gitDirty) {
    $diffText = try { (& git -C $repo diff 2>$null | Out-String) } catch { '' }
    $diffBlob = ($dirtyRaw -join "`n") + "`n---DIFF---`n" + $diffText
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $dirtyFingerprint = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($diffBlob))).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}
# Mandatory build dependencies fail explicitly (F84-03): an unreadable
# Godot binary or export template is a failed build, not a manifest with
# empty identity fields.
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Missing mandatory build dependency: Godot executable '$Godot'." }
if (-not (Test-Path -LiteralPath $WindowsReleaseTemplate -PathType Leaf)) { throw "Missing mandatory build dependency: Windows export template '$WindowsReleaseTemplate'." }
$sourceFingerprintAfterExport = Get-BzmagAppSourceDigestV2 $app
if ($sourceFingerprintAfterExport -ne $sourceFingerprintBefore) {
    throw "Source mutated during build: app source digest changed between import start ($sourceFingerprintBefore) and export completion ($sourceFingerprintAfterExport). Refusing to publish a manifest describing other bytes."
}
$godotVer = (& $Godot --version 2>$null | Out-String).Trim()
if (-not $godotVer) { throw 'Godot --version produced no output; refusing to stamp an empty build identity.' }
$godotExeHash = (Get-FileHash -LiteralPath $Godot -Algorithm SHA256).Hash.ToLowerInvariant()
if (-not $godotExeHash) { throw 'Could not hash the Godot executable; refusing to stamp an empty build identity.' }
$templateHash = try { (Get-FileHash -LiteralPath $WindowsReleaseTemplate -Algorithm SHA256).Hash.ToLowerInvariant() } catch { '' }
$srcDigest = Get-BzmagAppSourceDigest $app
if ($srcDigest -ne $sourceFingerprintBefore) {
    throw "Source mutated during build: app source digest changed between import start ($sourceFingerprintBefore) and manifest creation ($srcDigest). Refusing to publish a manifest describing other bytes."
}
$impDigest = Get-BzmagImportDigest $app
$helperProv = Get-BzmagHelperProvenance $repo
$pckHash = (Get-FileHash -LiteralPath $pack -Algorithm SHA256).Hash.ToLowerInvariant()
$exeHash = (Get-FileHash -LiteralPath $stageExe -Algorithm SHA256).Hash.ToLowerInvariant()
$artifactDigest = Get-BzmagArtifactDigest $pckHash $exeHash $helperProv.Digest
$stateTag = if ($gitDirty) { 'dirty-' + $dirtyFingerprint.Substring(0, 8) } else { 'clean' }
$buildRev = Get-BzmagPublicationRevision $gitShort $srcDigest $stateTag $artifactDigest
$builtAtUtc = [DateTime]::UtcNow.ToString('o')
$manifest = [ordered]@{
    schema = 'bzmag.build-manifest/5'
    buildRevision = $buildRev
    publicationId = $buildRev
    sourceRevision = $gitHead
    sourceDigest = $srcDigest
    artifactDigest = $artifactDigest
    importDigest = $impDigest
    helpersDigest = $helperProv.Digest
    helpers = $helperProv.Helpers
    schemas = [ordered]@{
        manifest = 'bzmag.build-manifest/5'
        releasePointer = 'bzmag.release-pointer/2'
        compatibility = 'bzmag.compatibility-result/1'
        project = 1
    }
    pckSha256 = $pckHash
    exeSha256 = $exeHash
    gitHead = $gitHead
    gitDirty = $gitDirty
    gitIdentityUnknown = $gitIdentityUnknown
    gitDirtyCount = $dirtyRaw.Count
    dirtyFingerprint = $dirtyFingerprint
    godotVersion = $godotVer
    # Source identity (sourceDigest), build environment identity (this block),
    # artifact byte identity (artifactDigest/pckSha256/exeSha256) and publication
    # identity (buildRevision) are separate facts. Godot re-imports two embedded
    # .scn resources with new node_ids, so the PCK bytes depend on the import
    # cache even for identical source; never move a pckSha256 between two builds,
    # and never treat equal source as equal artifact.
    buildEnvironment = [ordered]@{
        godotVersion = $godotVer
        godotExecutableSha256 = $godotExeHash
        exportTemplateSha256 = $templateHash
        importDigest = $impDigest
        powershellVersion = $PSVersionTable.PSVersion.ToString()
        osVersion = [Environment]::OSVersion.VersionString
    }
    buildMode = 'release'
    buildTarget = if ($ToRoot) { 'root-executable' } else { 'portable-desktop' }
    builtAtUtc = $builtAtUtc
}
[IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 5), [Text.Encoding]::UTF8)

# Validate staged binary + pack before publishing. The smoke start gets a
# private APPDATA so building never reads or rewrites the operator's live
# editor.cfg or autosaves.
$smokeLog = Join-Path $stage 'smoke.log'
$smokeProfile = Join-Path $stage 'smoke-profile'
[IO.Directory]::CreateDirectory($smokeProfile) | Out-Null
$previousAppData = $env:APPDATA
$smokeProc = $null
$smokeFinished = $false
try {
    $env:APPDATA = $smokeProfile
    $smokeProc = Start-Process -FilePath $stageExe -ArgumentList "--headless --log-file `"$smokeLog`" --quit" -WorkingDirectory $stage -WindowStyle Hidden -PassThru
    $smokeFinished = $smokeProc.WaitForExit(30000)
} finally {
    if ($null -eq $previousAppData) { Remove-Item Env:APPDATA -ErrorAction SilentlyContinue } else { $env:APPDATA = $previousAppData }
}
if (-not $smokeFinished) {
    if ($null -ne $smokeProc) { try { Stop-Process -Id $smokeProc.Id -Force -ErrorAction SilentlyContinue } catch {} }
    throw "Staged desktop build failed headless startup verification (timed out after 30000 ms). See $smokeLog"
}
if ($smokeProc.ExitCode -ne 0) {
    throw "Staged desktop build failed headless startup verification (exit $($smokeProc.ExitCode)). See $smokeLog"
}

if ($ToRoot) {
    $releasesRoot = (New-Item -ItemType Directory -Path (Join-Path $repo 'build/releases') -Force).FullName
    $immutableFiles = [ordered]@{
        'BZ_MAP_MAG.pck' = $pack
        'BZ_MAP_MAG.exe' = $stageExe
    }
    foreach ($name in $runtimeHelpers) {
        $source = Join-Path $PSScriptRoot $name
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing runtime helper $source; a release must carry the launcher tool set." }
        $immutableFiles["tools/$name"] = $source
    }
    $meshPreview = Join-Path $repo 'build/object-preview/mesh-preview.exe'
    if (Test-Path -LiteralPath $meshPreview -PathType Leaf) {
        $immutableFiles['tools/mesh-preview.exe'] = $meshPreview
    }
    $metadataFiles = @{ 'BZ_MAP_MAG.manifest.json' = $manifestPath }
    $publication = Publish-BzmagReleaseDirectory -ReleasesRoot $releasesRoot -BuildRevision $buildRev -Files $immutableFiles -MetadataFiles $metadataFiles
    if ($publication.Reused) {
        # Identical artifact payloads are reusable, but only when the immutable
        # directory's own manifest describes the same identity. builtAtUtc may
        # differ because it is provenance, not identity.
        $publishedManifest = Get-Content -LiteralPath (Join-Path $publication.ReleaseDir 'BZ_MAP_MAG.manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($field in @('buildRevision', 'sourceDigest', 'helpersDigest', 'pckSha256', 'exeSha256')) {
            if ([string]$publishedManifest.$field -ne [string]$manifest.$field) {
                throw ("IMMUTABLE_RELEASE_CONFLICT: {0} manifest $field does not match this build." -f $publication.ReleaseDir)
            }
        }
        if ($publishedManifest.PSObject.Properties.Name -contains 'artifactDigest' -and [string]$publishedManifest.artifactDigest -and
            [string]$publishedManifest.artifactDigest -ne $artifactDigest) {
            throw ("IMMUTABLE_RELEASE_CONFLICT: {0} manifest artifactDigest does not match this build." -f $publication.ReleaseDir)
        }
    }
    $releasePointerPath = Join-Path $stage 'BZ_MAP_MAG.release.json'
    $releasePointer = [ordered]@{
        schema = 'bzmag.release-pointer/2'
        buildRevision = $buildRev
        publicationId = $buildRev
        releaseDir = "build/releases/$buildRev"
        artifactDigest = $artifactDigest
        pckSha256 = $pckHash
        exeSha256 = $exeHash
        sourceRevision = $gitHead
        sourceDigest = $srcDigest
        helpersDigest = $helperProv.Digest
        manifestSha256 = (Get-BzmagSha256 $manifestPath)
        publishedAtUtc = $builtAtUtc
    }
    [IO.File]::WriteAllText($releasePointerPath, ($releasePointer | ConvertTo-Json -Depth 4), [Text.Encoding]::UTF8)

    # The pointer is published last: a live pointer never names a mixed set.
    $items = @(
        @{ Name = 'BZ_MAP_MAG.pck'; Staged = $pack; Sha256 = $pckHash },
        @{ Name = 'BZ_MAP_MAG.exe'; Staged = $stageExe; Sha256 = $exeHash },
        @{ Name = 'BZ_MAP_MAG.manifest.json'; Staged = $manifestPath; Sha256 = (Get-BzmagSha256 $manifestPath) },
        @{ Name = 'BZ_MAP_MAG.release.json'; Staged = $releasePointerPath; Sha256 = (Get-BzmagSha256 $releasePointerPath) }
    )
    $failureAt = $SimulatePublishFailureAt
    if ($SimulatePublishFailure -and $failureAt -eq 0) { $failureAt = 2 }
    $null = Publish-BzmagRootArtifact -RepoRoot $repo -Items $items -BuildRevision $buildRev -SimulateFailureAt $failureAt
    Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
    Get-Item -LiteralPath (Join-Path $repo 'BZ_MAP_MAG.exe'), (Join-Path $repo 'BZ_MAP_MAG.pck'), (Join-Path $repo 'BZ_MAP_MAG.manifest.json'), (Join-Path $repo 'BZ_MAP_MAG.release.json') | Select-Object Name,Length
    $repo
    return
}
$target = $stage
$tools = (New-Item -ItemType Directory -Path (Join-Path $target 'tools')).FullName
foreach ($name in $runtimeHelpers) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $tools
}
$meshPreview = Join-Path $repo 'build/object-preview/mesh-preview.exe'
if (Test-Path -LiteralPath $meshPreview -PathType Leaf) {
    Copy-Item -LiteralPath $meshPreview -Destination $tools
}
Get-ChildItem -LiteralPath $target -File | Select-Object Name,Length
$target
} finally {
    Exit-BzmagBuildOwnership $buildOwnership
}
