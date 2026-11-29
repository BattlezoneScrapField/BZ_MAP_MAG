# Local artifact-store inventory: what each retained release costs, which bytes
# are duplicated, whether the folder is reconstructable, cited as evidence, the
# current pointer target, or currently executing. Read-only.
[CmdletBinding()]
param(
    [string] $RepoRoot = '',
    [string] $JsonPath = ''
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($RepoRoot)) { $RepoRoot = Split-Path -Parent $PSScriptRoot }
$RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
$releasesRoot = Join-Path $RepoRoot 'build/releases'
if (-not (Test-Path -LiteralPath $releasesRoot -PathType Container)) { throw "No release store at $releasesRoot." }
$evidencePath = Join-Path $RepoRoot 'docs/EVIDENCE.md'
$evidenceText = if (Test-Path -LiteralPath $evidencePath -PathType Leaf) { Get-Content -LiteralPath $evidencePath -Raw } else { '' }
$pointerName = ''
$pointerPath = Join-Path $RepoRoot 'BZ_MAP_MAG.release.json'
if (Test-Path -LiteralPath $pointerPath -PathType Leaf) {
    try { $pointerName = Split-Path -Leaf ([string](Get-Content -LiteralPath $pointerPath -Raw | ConvertFrom-Json).releaseDir) } catch { $pointerName = '' }
}

$livePaths = [System.Collections.Generic.List[string]]::new()
foreach ($process in Get-Process -ErrorAction SilentlyContinue) {
    try { $p = $process.Path; if ($p) { $livePaths.Add($p) } } catch {}
}
foreach ($proc in Get-CimInstance Win32_Process -ErrorAction SilentlyContinue) {
    if ($proc.ExecutablePath) { $livePaths.Add([string]$proc.ExecutablePath) }
    if ($proc.CommandLine) { $livePaths.Add([string]$proc.CommandLine) }
}

function Get-Sha256OrEmpty([string] $Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$releases = [System.Collections.Generic.List[object]]::new()
$byHash = @{}
$totalBytes = 0L
$fileCount = 0
foreach ($folder in Get-ChildItem -LiteralPath $releasesRoot -Directory -Force | Sort-Object Name) {
    if ($folder.Name -in '.blobs') { continue }
    if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
    $manifest = $null
    $manifestPath = Join-Path $folder.FullName 'BZ_MAP_MAG.manifest.json'
    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
        try { $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $manifest = $null }
    }
    $reconstructable = $false
    if ($manifest -and $manifest.gitHead -and -not [bool]$manifest.gitDirty) {
        $exists = $false
        try { $null = & git -C $RepoRoot cat-file -e ([string]$manifest.gitHead + '^{commit}') 2>$null; $exists = ($LASTEXITCODE -eq 0) } catch { $exists = $false }
        $reconstructable = $exists
    }
    $activeTools = @()
    foreach ($entry in $livePaths) {
        if ($entry.IndexOf($folder.FullName, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $activeTools += $entry }
    }
    $files = [System.Collections.Generic.List[object]]::new()
    $folderBytes = 0L
    foreach ($file in Get-ChildItem -LiteralPath $folder.FullName -Recurse -File -Force) {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        $bytes = [long]$file.Length
        $rel = $file.FullName.Substring($folder.FullName.Length + 1).Replace('\', '/')
        $sha = if ($bytes -gt 0) { Get-Sha256OrEmpty $file.FullName } else { '' }
        $folderBytes += $bytes
        $fileCount++
        $totalBytes += $bytes
        $files.Add([pscustomobject]@{ Path = $rel; Bytes = $bytes; Sha256 = $sha })
        if ($sha) {
            if (-not $byHash.ContainsKey($sha)) {
                $byHash[$sha] = [pscustomobject]@{ Bytes = $bytes; Paths = [System.Collections.Generic.List[string]]::new() }
            }
            $byHash[$sha].Paths.Add($folder.Name + '/' + $rel)
        }
    }
    $releases.Add([pscustomobject]@{
        Name = $folder.Name
        Bytes = $folderBytes
        FileCount = $files.Count
        CurrentPointer = ($folder.Name -eq $pointerName)
        EvidenceCited = [bool]($evidenceText -and $evidenceText.IndexOf($folder.Name, [StringComparison]::OrdinalIgnoreCase) -ge 0)
        ActiveReference = [bool]($activeTools.Count -gt 0)
        ActiveReferenceDetail = $activeTools
        Reconstructable = $reconstructable
        BuildRevision = if ($manifest) { [string]$manifest.buildRevision } else { '' }
        SourceDigest = if ($manifest) { [string]$manifest.sourceDigest } else { '' }
        ArtifactDigest = if ($manifest -and $manifest.PSObject.Properties.Name -contains 'artifactDigest') { [string]$manifest.artifactDigest } else { '' }
        PckSha256 = if ($manifest) { [string]$manifest.pckSha256 } else { '' }
        ExeSha256 = if ($manifest) { [string]$manifest.exeSha256 } else { '' }
        HelpersDigest = if ($manifest) { [string]$manifest.helpersDigest } else { '' }
        GitHead = if ($manifest) { [string]$manifest.gitHead } else { '' }
        GitDirty = if ($manifest) { [bool]$manifest.gitDirty } else { $false }
        Files = $files
    })
}

$duplicateGroups = @()
$uniqueBytes = 0L
foreach ($sha in $byHash.Keys) {
    $group = $byHash[$sha]
    $uniqueBytes += [long]$group.Bytes
    if ($group.Paths.Count -gt 1) {
        $duplicateGroups += [pscustomobject]@{
            Sha256 = $sha
            Bytes = [long]$group.Bytes
            Count = $group.Paths.Count
            OverheadBytes = [long]$group.Bytes * ($group.Paths.Count - 1)
            Paths = @($group.Paths)
        }
    }
}
$duplicateGroups = @($duplicateGroups | Sort-Object OverheadBytes -Descending)
$overhead = [long]($totalBytes - $uniqueBytes)
$blobStoreBytes = 0L
$blobRoot = Join-Path $releasesRoot '.blobs'
if (Test-Path -LiteralPath $blobRoot -PathType Container) {
    $blobStoreBytes = [long]((Get-ChildItem -LiteralPath $blobRoot -File -Force | Measure-Object Length -Sum).Sum)
}

$inventory = [ordered]@{
    schema = 'bzmag.artifact-inventory/1'
    generatedUtc = [DateTime]::UtcNow.ToString('o')
    releasesRoot = $releasesRoot
    releaseCount = $releases.Count
    fileCount = $fileCount
    totalBytes = $totalBytes
    uniqueBlobBytes = $uniqueBytes
    duplicateOverheadBytes = $overhead
    blobStoreBytes = $blobStoreBytes
    pointerTarget = $pointerName
    duplicateGroupCount = $duplicateGroups.Count
    duplicateGroups = $duplicateGroups
    releases = $releases
}
if ($JsonPath) {
    $parent = Split-Path -Parent $JsonPath
    if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) { $null = New-Item -ItemType Directory -Path $parent -Force }
    [IO.File]::WriteAllText($JsonPath, ($inventory | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
}
Write-Output ("Artifact inventory: {0} release folder(s), {1} file(s)" -f $releases.Count, $fileCount)
Write-Output ("  logical bytes   : {0:N2} MiB" -f ($totalBytes / 1MB))
Write-Output ("  unique blob     : {0:N2} MiB" -f ($uniqueBytes / 1MB))
Write-Output ("  duplicate       : {0:N2} MiB across {1} group(s)" -f ($overhead / 1MB), $duplicateGroups.Count)
foreach ($release in $releases) {
    $tags = @()
    if ($release.CurrentPointer) { $tags += 'current' }
    if ($release.ActiveReference) { $tags += 'active' }
    if ($release.EvidenceCited) { $tags += 'cited' }
    if ($release.Reconstructable) { $tags += 'rebuildable' } else { $tags += 'not-rebuildable' }
    Write-Output ("  {0,-42} {1,9:N2} MiB  {2}" -f $release.Name, ($release.Bytes / 1MB), ($tags -join ','))
}
Write-Output 'Largest duplicate groups:'
foreach ($group in @($duplicateGroups | Select-Object -First 10)) {
    Write-Output ("  {0:N2} MiB x{1} {2}" -f ($group.OverheadBytes / 1MB), $group.Count, $group.Sha256.Substring(0, 16))
}
$inventory
