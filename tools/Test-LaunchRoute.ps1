[CmdletBinding()]
param()

# NS22 Wave A (F87-01..03) fixture oracle for tools/Get-LaunchRoute.ps1 and the
# production BZ_MAP_MAG.cmd entrypoint.
#
# Every fixture builds complete current-schema metadata: release directory with
# manifest + helpers, root artifact, release pointer and acceptance certificate.
# The resolver must consume all of it: mandatory identity fields, exact artifact
# equivalence (actual EXE/PCK bytes plus every identity field), companion files,
# bounded diagnostics, and no silent launch or development fallback. The CMD
# entrypoint is exercised in dry-run and in safe isolated launch fixtures with a
# compiled benign stub executable that only records its working directory and
# arguments.

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
. (Join-Path $PSScriptRoot 'Publication.ps1')
. (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')
$routeScript = Join-Path $PSScriptRoot 'Get-LaunchRoute.ps1'
$launcherScript = Join-Path $repo 'BZ_MAP_MAG.cmd'
$scratch = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('bzmag-launch-route-' + [guid]::NewGuid().ToString('N')))).FullName
$script:assertions = 0
$script:failures = @()
$script:helperNames = @(
    'tools/Start-Playtest.ps1',
    'tools/Playtest-Assets.ps1',
    'tools/Run-Ownership.ps1',
    'tools/Acceptance-Lock.ps1',
    'tools/Publication.ps1',
    'tools/Find-Bzcc.ps1',
    'tools/New-FlatTerrainSnapshot.ps1',
    'mesh-preview.exe'
)

function Assert-Route([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Output "FAIL: $Message" }
}
function Write-TextFile([string] $Path, [string] $Text) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}
function Write-BytesFile([string] $Path, [byte[]] $Bytes) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null
    [IO.File]::WriteAllBytes($Path, $Bytes)
}
function Write-JsonFile([string] $Path, $Object) {
    Write-TextFile $Path ($Object | ConvertTo-Json -Depth 10)
}
function Get-Sha([string] $Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Get-Utf8([string] $Text) { return (New-Object Text.UTF8Encoding($false)).GetBytes($Text) }
function Copy-ResolverTools([string] $FixtureDir) {
    $tools = Join-Path $FixtureDir 'tools'
    [IO.Directory]::CreateDirectory($tools) | Out-Null
    foreach ($name in 'Get-LaunchRoute.ps1', 'Publication.ps1', 'Playtest-Assets.ps1') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination (Join-Path $tools $name)
    }
    Copy-Item -LiteralPath $launcherScript -Destination (Join-Path $FixtureDir 'BZ_MAP_MAG.cmd')
}
function New-Fixture([string] $Name) {
    $dir = Join-Path $scratch $Name
    $null = New-Item -ItemType Directory -Path (Join-Path $dir 'docs') -Force
    Copy-ResolverTools $dir
    return $dir
}
function Get-CanonicalHelpersDigest($Helpers) {
    $parts = @()
    foreach ($name in $script:helperNames) {
        if ($Helpers.Contains($name)) { $parts += ("${name}:" + $Helpers[$name].ToLowerInvariant()) }
    }
    return Get-StringSha256 ($parts -join "`n")
}

# Builds one complete immutable release directory plus (optionally) the root
# deployment, pointer and certificate. Returns the identity the caller uses for
# the other half (candidate B beside certificate A).
function New-ReleaseSet {
    param(
        [string] $RepoDir,
        [string] $BuildRevision,
        [byte[]] $ExeBytes,
        [byte[]] $PckBytes,
        [string] $SourceRevision,
        [string] $SourceDigest,
        [switch] $MakeRoot,
        [switch] $MakePointer
    )
    $dir = Join-Path $RepoDir ('build/releases/' + $BuildRevision)
    $toolsDir = Join-Path $dir 'tools'
    [IO.Directory]::CreateDirectory($toolsDir) | Out-Null
    Write-BytesFile (Join-Path $dir 'BZ_MAP_MAG.exe') $ExeBytes
    Write-BytesFile (Join-Path $dir 'BZ_MAP_MAG.pck') $PckBytes
    $helpers = [ordered]@{}
    foreach ($name in $script:helperNames) {
        $leaf = $name
        if ($name -like 'tools/*') { $leaf = Split-Path -Leaf $name }
        $path = Join-Path $toolsDir $leaf
        Write-TextFile $path ("fixture helper $name for $BuildRevision")
        $helpers[$name] = Get-Sha $path
    }
    $exeSha = Get-Sha (Join-Path $dir 'BZ_MAP_MAG.exe')
    $pckSha = Get-Sha (Join-Path $dir 'BZ_MAP_MAG.pck')
    $helpersDigest = Get-CanonicalHelpersDigest $helpers
    $artifactDigest = Get-BzmagArtifactDigest $pckSha $exeSha $helpersDigest
    $importDigest = ('c' * 64)
    $manifest = [ordered]@{
        schema = 'bzmag.build-manifest/5'
        buildRevision = $BuildRevision
        publicationId = $BuildRevision
        sourceRevision = $SourceRevision
        sourceDigest = $SourceDigest
        artifactDigest = $artifactDigest
        importDigest = $importDigest
        helpersDigest = $helpersDigest
        helpers = $helpers
        schemas = [ordered]@{
            manifest = 'bzmag.build-manifest/5'
            releasePointer = 'bzmag.release-pointer/2'
            compatibility = 'bzmag.compatibility-result/1'
            project = 1
        }
        pckSha256 = $pckSha
        exeSha256 = $exeSha
        gitHead = $SourceRevision
        gitDirty = $false
        gitIdentityUnknown = $false
        gitDirtyCount = 0
        dirtyFingerprint = ''
        godotVersion = '4.7.2.stable.fixture'
        buildEnvironment = [ordered]@{
            godotVersion = '4.7.2.stable.fixture'
            godotExecutableSha256 = ('a' * 64)
            exportTemplateSha256 = ('b' * 64)
            importDigest = $importDigest
            powershellVersion = '5.1.fixture'
            osVersion = 'fixture'
        }
        buildMode = 'release'
        buildTarget = 'root-executable'
        builtAtUtc = '2026-12-15T00:00:00.0000000Z'
    }
    $manifestPath = Join-Path $dir 'BZ_MAP_MAG.manifest.json'
    Write-JsonFile $manifestPath $manifest
    $manifestSha = Get-Sha $manifestPath
    $set = [pscustomobject]@{
        repo = $RepoDir
        dir = $dir
        buildRevision = $BuildRevision
        sourceRevision = $SourceRevision
        sourceDigest = $SourceDigest
        exeSha256 = $exeSha
        pckSha256 = $pckSha
        helpersDigest = $helpersDigest
        artifactDigest = $artifactDigest
        manifestSha256 = $manifestSha
        manifest = $manifest
    }
    if ($MakeRoot) {
        Write-BytesFile (Join-Path $RepoDir 'BZ_MAP_MAG.exe') $ExeBytes
        Write-BytesFile (Join-Path $RepoDir 'BZ_MAP_MAG.pck') $PckBytes
        Copy-Item -LiteralPath $manifestPath -Destination (Join-Path $RepoDir 'BZ_MAP_MAG.manifest.json') -Force
    }
    if ($MakePointer) {
        $pointer = [ordered]@{
            schema = 'bzmag.release-pointer/2'
            buildRevision = $BuildRevision
            publicationId = $BuildRevision
            releaseDir = ('build/releases/' + $BuildRevision)
            artifactDigest = $artifactDigest
            pckSha256 = $pckSha
            exeSha256 = $exeSha
            sourceRevision = $SourceRevision
            sourceDigest = $SourceDigest
            helpersDigest = $helpersDigest
            manifestSha256 = $manifestSha
            publishedAtUtc = '2026-12-15T00:00:00.0000000Z'
        }
        Write-JsonFile (Join-Path $RepoDir 'BZ_MAP_MAG.release.json') $pointer
    }
    return $set
}

function Set-Certificate([string] $RepoDir, $Artifact, [string] $Verdict = 'READY_FOR_RELEASE') {
    $summary = [ordered]@{
        schema = 'bzmag.acceptance-summary/1'
        wave = 'NS22'
        subjectRevision = $Artifact.sourceRevision
        gitDirty = $false
        verdict = $Verdict
        exitCode = 0
        level = 'RELEASE'
        invocation = 'tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000'
        stageTimeoutMs = 480000
        sourceDigest = $Artifact.sourceDigest
        helpersDigest = $Artifact.helpersDigest
        counts = [ordered]@{ pass = 42; fail = 0; timeout = 0; blocked = 0; skipped = 2 }
        artifact = [ordered]@{
            present = $true
            schema = 'bzmag.build-manifest/5'
            buildRevision = $Artifact.buildRevision
            sourceRevision = $Artifact.sourceRevision
            sourceDigest = $Artifact.sourceDigest
            artifactDigest = $Artifact.artifactDigest
            pckSha256 = $Artifact.pckSha256
            exeSha256 = $Artifact.exeSha256
            helpersDigest = $Artifact.helpersDigest
            verified = $true
        }
        pointer = [ordered]@{
            schema = 'bzmag.release-pointer/2'
            buildRevision = $Artifact.buildRevision
            publicationId = $Artifact.buildRevision
            artifactDigest = $Artifact.artifactDigest
            pckSha256 = $Artifact.pckSha256
            exeSha256 = $Artifact.exeSha256
            sourceRevision = $Artifact.sourceRevision
            sourceDigest = $Artifact.sourceDigest
            helpersDigest = $Artifact.helpersDigest
            manifestSha256 = $Artifact.manifestSha256
        }
    }
    Write-JsonFile (Join-Path $RepoDir 'docs/acceptance-summary.json') $summary
}

function Invoke-Route([string] $RepoDir) {
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $routeScript -Repo $RepoDir -Json
    if ($LASTEXITCODE -ne 0) { throw "resolver failed on $RepoDir : $out" }
    return ($out | ConvertFrom-Json)
}
function Invoke-Cmd([string] $FixtureDir, [string] $ArgumentLine, [hashtable] $Environment = @{}) {
    $cmdPath = Join-Path $FixtureDir 'BZ_MAP_MAG.cmd'
    $saved = @{}
    foreach ($key in $Environment.Keys) {
        $saved[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, [string]$Environment[$key])
    }
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = @(& cmd.exe /d /c "`"$cmdPath`" $ArgumentLine" 2>&1 | ForEach-Object { [string]$_ })
        $code = $LASTEXITCODE
        return [pscustomobject]@{ ExitCode = $code; Output = $output; Text = ($output -join "`n") }
    } finally {
        $ErrorActionPreference = $previousErrorAction
        foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key]) }
    }
}
function Wait-Marker([string] $Path, [int] $TimeoutMs = 8000) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.ElapsedMilliseconds -lt $TimeoutMs) {
        if (Test-Path -LiteralPath $Path -PathType Leaf) { return $true }
        Start-Sleep -Milliseconds 50
    }
    return $false
}
function Remove-Path([string] $Path) {
    if (Test-Path -LiteralPath $Path -PathType Leaf) { Remove-Item -LiteralPath $Path -Force }
    elseif (Test-Path -LiteralPath $Path -PathType Container) { Remove-Item -LiteralPath $Path -Recurse -Force }
}

# Compiled benign stub used only as an isolated launch target: it records its
# working directory and arguments into BZMAG_LAUNCH_MARKER and exits 0.
$stubSource = Join-Path $scratch 'launch-stub.cs'
$stubExe = Join-Path $scratch 'launch-stub.exe'
Write-TextFile $stubSource @'
using System;
using System.IO;
public static class LaunchStub {
    public static int Main(string[] args) {
        string marker = Environment.GetEnvironmentVariable("BZMAG_LAUNCH_MARKER");
        if (!string.IsNullOrEmpty(marker)) {
            File.WriteAllText(marker, Environment.CurrentDirectory + "\n" + string.Join("|", args));
        }
        return 0;
    }
}
'@
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (Test-Path -LiteralPath $csc -PathType Leaf) {
    & $csc /nologo /target:winexe ("/out:" + $stubExe) $stubSource | Out-Null
}
Assert-Route ((Test-Path -LiteralPath $stubExe -PathType Leaf)) 'isolated launch stub could not be compiled'
$stubBytes = if (Test-Path -LiteralPath $stubExe -PathType Leaf) { [IO.File]::ReadAllBytes($stubExe) } else { Get-Utf8 'stub' }
$fakeGodot = Join-Path $scratch 'fake-godot.exe'
Write-TextFile $fakeGodot 'fixture godot placeholder'

$revA = 'aaaaaaa-111111111111-clean-aaaaaaaaaaaa'
$revB = 'bbbbbbb-222222222222-clean-bbbbbbbbbbbb'
$revX = 'ccccccc-333333333333-clean-cccccccccccc'
$srcA = ('a' * 40)
$srcB = ('b' * 40)
$digA = ('1' * 64)
$digB = ('2' * 64)

# 1. Valid certified artifact: both routes point at the same verified bytes.
$one = New-Fixture 'valid-certified-artifact'
$artA1 = New-ReleaseSet -RepoDir $one -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA -MakeRoot -MakePointer
Set-Certificate $one $artA1
$route = Invoke-Route $one
Assert-Route ($route.certified.status -eq 'CERTIFIED' -and $route.certified.buildRevision -eq $revA) 'case 1: certified artifact verifies'
Assert-Route ($route.candidate.status -eq 'AVAILABLE_CERTIFIED' -and $route.sameArtifact -and $route.sameBuild) 'case 1: exact identical candidate is AVAILABLE_CERTIFIED'
Assert-Route ($route.certifiedLaunch -like '*build*releases*' -and $route.defaultLaunch -like '*BZ_MAP_MAG.exe') 'case 1: two unambiguous launch routes'
$cmdDefault = Invoke-Cmd $one '--dry-run'
Assert-Route ($cmdDefault.ExitCode -eq 0 -and $cmdDefault.Text.Contains((Join-Path $one 'BZ_MAP_MAG.exe'))) 'case 1: CMD default dry-run selects the published candidate'
$cmdCert = Invoke-Cmd $one '--certified --dry-run'
Assert-Route ($cmdCert.ExitCode -eq 0 -and $cmdCert.Text.Contains($artA1.dir)) 'case 1: CMD --certified dry-run selects the immutable artifact'

# 2. Valid uncertified candidate B beside certified artifact A.
$two = New-Fixture 'valid-uncertified-candidate'
$artA2 = New-ReleaseSet -RepoDir $two -BuildRevision $revA -ExeBytes $stubBytes -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $two $artA2
$artB2 = New-ReleaseSet -RepoDir $two -BuildRevision $revB -ExeBytes $stubBytes -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
$route = Invoke-Route $two
Assert-Route ($route.certified.status -eq 'CERTIFIED' -and $route.certified.buildRevision -eq $revA) 'case 2: the certificate still names A'
Assert-Route ($route.candidate.status -eq 'AVAILABLE_UNCERTIFIED' -and $route.candidate.buildRevision -eq $revB -and -not $route.sameArtifact) 'case 2: the candidate is available but uncertified'
Assert-Route ($route.certifiedLaunch -like '*build*releases*' -and $route.defaultLaunch -like '*BZ_MAP_MAG.exe') 'case 2: two unambiguous launch routes'
$cmdDefault = Invoke-Cmd $two '--dry-run'
Assert-Route ($cmdDefault.ExitCode -eq 0 -and $cmdDefault.Text.Contains((Join-Path $two 'BZ_MAP_MAG.exe')) -and $cmdDefault.Text.Contains('UNCERTIFIED')) 'case 2: CMD default dry-run launches the candidate with an explicit uncertified notice'
$cmdMapDry = Invoke-Cmd $two '--dry-run "safe map.bzn"'
Assert-Route ($cmdMapDry.ExitCode -eq 0 -and $cmdMapDry.Text.Contains('-- "safe map.bzn"')) 'case 2: CMD dry-run forwards the -- separator before the map argument'
$cmdCert = Invoke-Cmd $two '--certified --dry-run'
Assert-Route ($cmdCert.ExitCode -eq 0 -and $cmdCert.Text.Contains($artA2.dir)) 'case 2: CMD --certified dry-run selects certified A'
# Safe isolated launch fixtures: the stub records cwd + args, nothing else runs.
$marker = Join-Path $two 'launch-default.marker'
Remove-Path $marker
$cmdLaunch = Invoke-Cmd $two '"safe map.bzn"' @{ BZMAG_LAUNCH_MARKER = $marker; BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmdLaunch.ExitCode -eq 0 -and (Wait-Marker $marker)) 'case 2: CMD default launch starts the isolated stub'
if (Test-Path -LiteralPath $marker) {
    $record = [IO.File]::ReadAllText($marker) -split "`n"
    Assert-Route ([IO.Path]::GetFullPath($record[0]).TrimEnd('\') -ieq [IO.Path]::GetFullPath($two).TrimEnd('\')) 'case 2: candidate launch uses the repository working directory'
    Assert-Route ($record[1] -eq '--|safe map.bzn') 'case 2: candidate launch passes the -- separator and map argument'
}
$markerCert = Join-Path $two 'launch-certified.marker'
Remove-Path $markerCert
$cmdLaunch = Invoke-Cmd $two '--certified' @{ BZMAG_LAUNCH_MARKER = $markerCert; BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmdLaunch.ExitCode -eq 0 -and (Wait-Marker $markerCert)) 'case 2: CMD --certified launch starts the certified stub'
if (Test-Path -LiteralPath $markerCert) {
    $record = [IO.File]::ReadAllText($markerCert) -split "`n"
    Assert-Route ([IO.Path]::GetFullPath($record[0]).TrimEnd('\') -ieq [IO.Path]::GetFullPath($artA2.dir).TrimEnd('\')) 'case 2: certified launch uses the immutable artifact working directory'
}

# 3. Missing candidate (interrupted build): root pack absent, certified intact.
$three = New-Fixture 'missing-candidate'
$artA3 = New-ReleaseSet -RepoDir $three -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $three $artA3
$artB3 = New-ReleaseSet -RepoDir $three -BuildRevision $revB -ExeBytes $stubBytes -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
Remove-Path (Join-Path $three 'BZ_MAP_MAG.pck')
$route = Invoke-Route $three
Assert-Route ($route.candidate.status -eq 'MISSING') 'case 3: a missing candidate pack is MISSING'
Assert-Route ($route.certified.status -eq 'CERTIFIED' -and $route.certifiedLaunch -ne '') 'case 3: the certified artifact still launches'
Assert-Route ($route.defaultLaunch -eq '') 'case 3: the default route refuses the incomplete candidate'
$marker = Join-Path $three 'no-start.marker'
$cmd = Invoke-Cmd $three '' @{ BZMAG_LAUNCH_MARKER = $marker; BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmd.ExitCode -eq 3 -and $cmd.Text.Contains('MISSING')) 'case 3: CMD refuses a missing candidate with exit 3 and diagnostics'
Start-Sleep -Milliseconds 400
Assert-Route (-not (Test-Path -LiteralPath $marker)) 'case 3: refused candidate starts no process'
$cmdCert = Invoke-Cmd $three '--certified --dry-run'
Assert-Route ($cmdCert.ExitCode -eq 0 -and $cmdCert.Text.Contains($artA3.dir)) 'case 3: certified dry-run still works'
# Missing exe only (interrupted publication) is also MISSING.
$threeB = New-Fixture 'missing-candidate-exe'
$artA3B = New-ReleaseSet -RepoDir $threeB -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $threeB $artA3B
$null = New-ReleaseSet -RepoDir $threeB -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
Remove-Path (Join-Path $threeB 'BZ_MAP_MAG.exe')
$route = Invoke-Route $threeB
Assert-Route ($route.candidate.status -eq 'MISSING' -and $route.defaultLaunch -eq '') 'case 3b: a missing candidate exe is MISSING'

# 4. Corrupt candidate (tampered pack) still leaves the certified route intact.
$four = New-Fixture 'corrupt-candidate'
$artA4 = New-ReleaseSet -RepoDir $four -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $four $artA4
$null = New-ReleaseSet -RepoDir $four -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
Write-TextFile (Join-Path $four 'BZ_MAP_MAG.pck') 'tampered-after-publication'
$route = Invoke-Route $four
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 4: a tampered candidate refuses to launch'
Assert-Route (@($route.candidate.problems).Count -gt 0) 'case 4: corrupt candidate reports bounded diagnostics'
Assert-Route ($route.certified.status -eq 'CERTIFIED') 'case 4: the certified route is unaffected by candidate corruption'
$marker = Join-Path $four 'no-start.marker'
$cmd = Invoke-Cmd $four '' @{ BZMAG_LAUNCH_MARKER = $marker; BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmd.ExitCode -eq 4 -and $cmd.Text.Contains('CORRUPT') -and $cmd.Text.Contains('hash')) 'case 4: CMD refuses a corrupt candidate with exit 4 and hash diagnostics'
Start-Sleep -Milliseconds 400
Assert-Route (-not (Test-Path -LiteralPath $marker)) 'case 4: a corrupt candidate never starts a process'

# 5. Missing mandatory hash fields: absence is never valid integrity.
$five = New-Fixture 'missing-mandatory-hash'
$artA5 = New-ReleaseSet -RepoDir $five -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $five $artA5
$null = New-ReleaseSet -RepoDir $five -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
$pointerPath = Join-Path $five 'BZ_MAP_MAG.release.json'
$pointer = [IO.File]::ReadAllText($pointerPath) | ConvertFrom-Json
$pointer.PSObject.Properties.Remove('exeSha256')
Write-JsonFile $pointerPath $pointer
$route = Invoke-Route $five
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 5a: a pointer without exeSha256 is CORRUPT (not silently valid)'
Assert-Route (@($route.candidate.problems | Where-Object { [string]$_ -like '*exeSha256*' }).Count -gt 0) 'case 5a: the missing pointer field is named in diagnostics'
$fiveB = New-Fixture 'missing-certificate-hash'
$artA5B = New-ReleaseSet -RepoDir $fiveB -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $fiveB $artA5B
$summaryPath = Join-Path $fiveB 'docs/acceptance-summary.json'
$summary = [IO.File]::ReadAllText($summaryPath) | ConvertFrom-Json
$summary.artifact.PSObject.Properties.Remove('pckSha256')
Write-JsonFile $summaryPath $summary
$route = Invoke-Route $fiveB
Assert-Route ($route.certified.status -eq 'NO_CERTIFICATE') 'case 5b: a certificate without pckSha256 does not certify'
Assert-Route (@($route.certified.problems | Where-Object { [string]$_ -like '*pckSha256*' }).Count -gt 0) 'case 5b: the missing certificate field is named'

# 6. Malformed certificate or pointer, and historical schemas that must not certify.
$six = New-Fixture 'malformed-pointer'
$artA6 = New-ReleaseSet -RepoDir $six -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $six $artA6
Write-TextFile (Join-Path $six 'BZ_MAP_MAG.release.json') '{ not json'
$route = Invoke-Route $six
Assert-Route ($route.candidate.status -eq 'CORRUPT' -and $route.defaultLaunch -eq '') 'case 6a: malformed pointer JSON is CORRUPT'
Assert-Route ($route.certified.status -eq 'CERTIFIED') 'case 6a: certified route still works beside malformed pointer'
$cmd = Invoke-Cmd $six '' @{ BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmd.ExitCode -eq 4 -and $cmd.Text.Contains('not valid JSON')) 'case 6a: CMD explains malformed metadata and refuses'
$sixB = New-Fixture 'malformed-certificate'
$artA6B = New-ReleaseSet -RepoDir $sixB -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Write-TextFile (Join-Path $sixB 'docs/acceptance-summary.json') '[1,2,3]'
$artB6B = New-ReleaseSet -RepoDir $sixB -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
$route = Invoke-Route $sixB
Assert-Route ($route.certified.status -eq 'NO_CERTIFICATE') 'case 6b: non-object certificate is NO_CERTIFICATE'
Assert-Route ($route.candidate.status -eq 'AVAILABLE_UNCERTIFIED') 'case 6b: candidate stays launchable as uncertified'
$cmdCert = Invoke-Cmd $sixB '--certified' @{ BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmdCert.ExitCode -eq 3 -and $cmdCert.Text.Contains('NO_CERTIFICATE')) 'case 6b: --certified refuses with exit 3'
# Historical summary schema (artifact manifest v4) is evidence, not a certificate.
$sixC = New-Fixture 'historical-certificate'
$artA6C = New-ReleaseSet -RepoDir $sixC -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $sixC $artA6C
$summaryPath = Join-Path $sixC 'docs/acceptance-summary.json'
$summary = [IO.File]::ReadAllText($summaryPath) | ConvertFrom-Json
$summary.artifact.schema = 'bzmag.build-manifest/4'
Write-JsonFile $summaryPath $summary
$route = Invoke-Route $sixC
Assert-Route ($route.certified.status -eq 'NO_CERTIFICATE') 'case 6c: historical artifact schema never certifies a current artifact'
# Historical pointer schema is evidence, not a launchable candidate.
$sixD = New-Fixture 'historical-pointer'
$artA6D = New-ReleaseSet -RepoDir $sixD -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $sixD $artA6D
$null = New-ReleaseSet -RepoDir $sixD -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
$pointerPath = Join-Path $sixD 'BZ_MAP_MAG.release.json'
$pointer = [IO.File]::ReadAllText($pointerPath) | ConvertFrom-Json
$pointer.schema = 'bzmag.release-pointer/1'
Write-JsonFile $pointerPath $pointer
$route = Invoke-Route $sixD
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 6d: historical pointer schema cannot launch a current candidate'

# 7. Inconsistent artifact identities (pointer and certificate digests).
$seven = New-Fixture 'inconsistent-identities'
$artA7 = New-ReleaseSet -RepoDir $seven -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $seven $artA7
$null = New-ReleaseSet -RepoDir $seven -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
$pointerPath = Join-Path $seven 'BZ_MAP_MAG.release.json'
$pointer = [IO.File]::ReadAllText($pointerPath) | ConvertFrom-Json
$pointer.artifactDigest = ('f' * 64)
Write-JsonFile $pointerPath $pointer
$route = Invoke-Route $seven
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 7a: pointer artifactDigest inconsistent with its hashes is CORRUPT'
$sevenB = New-Fixture 'inconsistent-certificate'
$artA7B = New-ReleaseSet -RepoDir $sevenB -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $sevenB $artA7B
$summaryPath = Join-Path $sevenB 'docs/acceptance-summary.json'
$summary = [IO.File]::ReadAllText($summaryPath) | ConvertFrom-Json
$summary.artifact.artifactDigest = ('e' * 64)
Write-JsonFile $summaryPath $summary
$route = Invoke-Route $sevenB
Assert-Route ($route.certified.status -eq 'NO_CERTIFICATE') 'case 7b: certificate artifactDigest inconsistent with its hashes does not certify'

# 8. Equal build labels with different artifact bytes: a label is not byte proof.
$eight = New-Fixture 'equal-label-different-bytes'
$artA8 = New-ReleaseSet -RepoDir $eight -BuildRevision $revX -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA -MakeRoot -MakePointer
Set-Certificate $eight $artA8
# Keep the same build label but publish candidate B bytes at the root. The
# immutable store directory revX still holds the A manifest/bytes.
$replacement = [ordered]@{
    schema = 'bzmag.build-manifest/5'
    buildRevision = $revX
    publicationId = $revX
    sourceRevision = $srcB
    sourceDigest = $digB
    artifactDigest = ('0' * 64)
    helpersDigest = $artA8.helpersDigest
    helpers = $artA8.manifest.helpers
    schemas = $artA8.manifest.schemas
}
Write-BytesFile (Join-Path $eight 'BZ_MAP_MAG.exe') (Get-Utf8 'candidate-exe-B')
Write-BytesFile (Join-Path $eight 'BZ_MAP_MAG.pck') (Get-Utf8 'candidate-pck-B')
$bExeSha = Get-Sha (Join-Path $eight 'BZ_MAP_MAG.exe')
$bPckSha = Get-Sha (Join-Path $eight 'BZ_MAP_MAG.pck')
$bArtifact = Get-BzmagArtifactDigest $bPckSha $bExeSha $artA8.helpersDigest
$replacement.artifactDigest = $bArtifact
Write-JsonFile (Join-Path $eight 'BZ_MAP_MAG.manifest.json') $replacement
$bManifestSha = Get-Sha (Join-Path $eight 'BZ_MAP_MAG.manifest.json')
$pointer = [ordered]@{
    schema = 'bzmag.release-pointer/2'
    buildRevision = $revX
    publicationId = $revX
    releaseDir = ('build/releases/' + $revX)
    artifactDigest = $bArtifact
    pckSha256 = $bPckSha
    exeSha256 = $bExeSha
    sourceRevision = $srcB
    sourceDigest = $digB
    helpersDigest = $artA8.helpersDigest
    manifestSha256 = $bManifestSha
}
Write-JsonFile (Join-Path $eight 'BZ_MAP_MAG.release.json') $pointer
$route = Invoke-Route $eight
Assert-Route (-not $route.sameArtifact -and -not $route.sameBuild) 'case 8: equal build labels with different bytes are never exact-equivalent'
Assert-Route ($route.candidate.status -ne 'AVAILABLE_CERTIFIED') 'case 8: candidate is never promoted to certified by a matching label'
Assert-Route ($route.certified.status -eq 'CERTIFIED' -and $route.certified.buildRevision -eq $revX) 'case 8: the certified directory remains its own verified identity'
Assert-Route ($route.candidate.exeSha256 -ne $route.certified.exeSha256) 'case 8: the two sides expose different actual EXE hashes'

# 9. Missing required companion files.
$nine = New-Fixture 'missing-companion-files'
$artA9 = New-ReleaseSet -RepoDir $nine -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $nine $artA9
$artB9 = New-ReleaseSet -RepoDir $nine -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
Remove-Path (Join-Path $artB9.dir 'tools/Playtest-Assets.ps1')
$route = Invoke-Route $nine
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 9a: missing release helper refuses the candidate'
Assert-Route (@($route.candidate.problems | Where-Object { [string]$_ -like '*Playtest-Assets*' }).Count -gt 0) 'case 9a: the missing helper file is named'
Assert-Route ($route.certified.status -eq 'CERTIFIED') 'case 9a: certified artifact stays valid'
$nineB = New-Fixture 'missing-certified-companion'
$artA9B = New-ReleaseSet -RepoDir $nineB -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Remove-Path (Join-Path $artA9B.dir 'tools/mesh-preview.exe')
Set-Certificate $nineB $artA9B
$route = Invoke-Route $nineB
Assert-Route ($route.certified.status -eq 'ARTIFACT_CORRUPT' -and $route.certifiedLaunch -eq '') 'case 9b: a certified directory missing a helper is ARTIFACT_CORRUPT'
$nineC = New-Fixture 'missing-root-manifest'
$artA9C = New-ReleaseSet -RepoDir $nineC -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $nineC $artA9C
$null = New-ReleaseSet -RepoDir $nineC -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
Remove-Path (Join-Path $nineC 'BZ_MAP_MAG.manifest.json')
$route = Invoke-Route $nineC
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 9c: a missing root companion manifest is CORRUPT'

# 10. Interrupted publication: root files present but the immutable release
# directory is incomplete/missing, and a dangling release pointer.
$ten = New-Fixture 'interrupted-release-directory'
$artA10 = New-ReleaseSet -RepoDir $ten -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $ten $artA10
$artB10 = New-ReleaseSet -RepoDir $ten -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
Remove-Path (Join-Path $artB10.dir 'BZ_MAP_MAG.manifest.json')
$route = Invoke-Route $ten
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 10a: an interrupted release directory without manifest refuses launch'
$tenB = New-Fixture 'dangling-release-pointer'
$artA10B = New-ReleaseSet -RepoDir $tenB -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $tenB $artA10B
$artB10B = New-ReleaseSet -RepoDir $tenB -BuildRevision $revB -ExeBytes (Get-Utf8 'candidate-exe-B') -PckBytes (Get-Utf8 'candidate-pck-B') -SourceRevision $srcB -SourceDigest $digB -MakeRoot -MakePointer
Remove-Path $artB10B.dir
$route = Invoke-Route $tenB
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 10b: pointer to a missing release directory is CORRUPT'

# 11. Explicit development launch route and flag conflicts.
$eleven = New-Fixture 'explicit-development-launch'
$artA11 = New-ReleaseSet -RepoDir $eleven -BuildRevision $revA -ExeBytes (Get-Utf8 'certified-exe-A') -PckBytes (Get-Utf8 'certified-pck-A') -SourceRevision $srcA -SourceDigest $digA
Set-Certificate $eleven $artA11
Write-TextFile (Join-Path $eleven 'BZ_MAP_MAG.release.json') 'broken'
$cmdDev = Invoke-Cmd $eleven '--dev --dry-run map.bzn' @{ BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmdDev.ExitCode -eq 0 -and $cmdDev.Text.Contains($fakeGodot) -and $cmdDev.Text.Contains('map.bzn')) 'case 11: --dev is an explicit development route even when the candidate is corrupt'
$cmdConflict = Invoke-Cmd $eleven '--certified --dev --dry-run' @{ BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmdConflict.ExitCode -eq 2 -and $cmdConflict.Text.Contains('mutually exclusive')) 'case 11: conflicting route flags are refused'
$cmdBroken = Invoke-Cmd $eleven '' @{ BZ_MAP_MAG_GODOT = $fakeGodot }
Assert-Route ($cmdBroken.ExitCode -eq 4 -and $cmdBroken.Text.Contains('refused')) 'case 11: corrupt metadata never silently falls back to the development route'

# 12. Startup overhead: one Plan call per launch versus the legacy pair of
# Field calls the old entrypoint used for the certified route.
$perfFixture = $two
$single = @()
for ($i = 0; $i -lt 5; $i++) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $null = & powershell -NoProfile -ExecutionPolicy Bypass -File $routeScript -Plan -Repo $perfFixture -Route default
    $clock.Stop()
    $single += $clock.ElapsedMilliseconds
}
$pair = @()
for ($i = 0; $i -lt 5; $i++) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $null = & powershell -NoProfile -ExecutionPolicy Bypass -File $routeScript -Repo $perfFixture -Field certifiedExe
    $null = & powershell -NoProfile -ExecutionPolicy Bypass -File $routeScript -Repo $perfFixture -Field certifiedWorkDir
    $clock.Stop()
    $pair += $clock.ElapsedMilliseconds
}
$singleSorted = @($single | Sort-Object)
$pairSorted = @($pair | Sort-Object)
$singleMedian = $singleSorted[[int]($singleSorted.Count / 2)]
$pairMedian = $pairSorted[[int]($pairSorted.Count / 2)]
Write-Output ("launch resolver single-call Plan median ms: {0} (samples {1})" -f $singleMedian, ($single -join ','))
Write-Output ("legacy two-call Field median ms: {0} (samples {1})" -f $pairMedian, ($pair -join ','))
Assert-Route ($singleMedian -gt 0 -and $singleMedian -lt 5000) 'startup overhead measurement completed'

Remove-Path $scratch
Write-Output ("launch-route assertions: $script:assertions")
if ($script:failures.Count -gt 0) {
    Write-Output ("FAILURES: " + $script:failures.Count)
    exit 1
}
Write-Output 'FAILURES: 0'
