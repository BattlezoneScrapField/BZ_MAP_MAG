#Requires -Version 5.1
<#
.SYNOPSIS
    Prune accumulated exact-source release folders under build/releases.

.DESCRIPTION
    Build-Desktop.ps1 -ToRoot stages one immutable folder per build under
    build/releases/ and never removes the old ones (87 folders, ~9.4 GB on
    2026-11-28). Each folder is reproducible from its commit, so the history is
    generated output rather than evidence.

    Deletion is allowed only when the folder is not:
      - the newest -Keep folders (0-5, same contract as Clean-Build.ps1),
      - the release named by BZ_MAP_MAG.release.json,
      - a folder named anywhere in docs/EVIDENCE.md (recorded evidence),
      - a .stage-* folder or a directory that is currently in use.

    Dry run by default; -Apply performs the deletion. A repeated run is a no-op.

.PARAMETER Keep
    Newest folders to retain per invocation (default 2, maximum 5).

.PARAMETER Apply
    Delete instead of printing the plan.

.PARAMETER RepoRoot
    Repository root; defaults to the parent of this script.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/Clean-Releases.ps1
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/Clean-Releases.ps1 -Keep 2 -Apply
#>
[CmdletBinding()]
param(
    [ValidateRange(0, 5)] [int] $Keep = 2,
    [switch] $Apply,
    [string] $RepoRoot = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')

if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    $RepoRoot = Split-Path -Parent $PSScriptRoot
}
$RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
$releasesRoot = Join-Path $RepoRoot 'build/releases'
$evidencePath = Join-Path $RepoRoot 'docs/EVIDENCE.md'
$pointerPath = Join-Path $RepoRoot 'BZ_MAP_MAG.release.json'

# A live acceptance run or game slot in another session means a packaged binary
# or staged export under this tree may currently be executing. The cleanup
# reserves both locks for the whole destructive operation instead of probing
# once; the owning run passes its own token (T-88, T-91).
$cleanupOwnership = $null
if ($Apply) { $cleanupOwnership = Enter-BzmagCleanupOwnership $RepoRoot }
try {
if (-not (Test-Path -LiteralPath $releasesRoot -PathType Container)) {
    Write-Output "No build/releases directory at $releasesRoot; nothing to do."
    return
}

$resolvedReleases = (Resolve-Path -LiteralPath $releasesRoot).Path
if (-not $resolvedReleases.StartsWith($RepoRoot, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to prune '$resolvedReleases': it is outside the repository root '$RepoRoot'."
}
if ($resolvedReleases -eq $RepoRoot) {
    throw 'Refusing to prune the repository root itself.'
}

# Recorded evidence: any release folder name cited in the evidence ledger is kept.
$protectedNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
if (Test-Path -LiteralPath $evidencePath -PathType Leaf) {
    $evidenceText = Get-Content -LiteralPath $evidencePath -Raw
    foreach ($candidate in Get-ChildItem -LiteralPath $resolvedReleases -Directory -ErrorAction SilentlyContinue) {
        if ($evidenceText.IndexOf($candidate.Name, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $null = $protectedNames.Add($candidate.Name)
        }
    }
}
if (Test-Path -LiteralPath $pointerPath -PathType Leaf) {
    $pointer = Get-Content -LiteralPath $pointerPath -Raw | ConvertFrom-Json
    $pointerDir = [string]$pointer.releaseDir
    if ($pointerDir) {
        $null = $protectedNames.Add((Split-Path -Leaf $pointerDir))
    }
}

$candidates = @(Get-ChildItem -LiteralPath $resolvedReleases -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notlike '.*' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
    Sort-Object -Property LastWriteTimeUtc -Descending)

$kept = @()
$removable = @()
for ($i = 0; $i -lt $candidates.Count; $i++) {
    $folder = $candidates[$i]
    if ($i -lt $Keep) {
        $kept += [pscustomobject]@{ Name = $folder.Name; Reason = "newest $Keep"; SizeMb = 0.0 }
    } elseif ($protectedNames.Contains($folder.Name)) {
        $kept += [pscustomobject]@{ Name = $folder.Name; Reason = 'recorded evidence / current release'; SizeMb = 0.0 }
    } else {
        $removable += $folder
    }
}

function Get-FolderSizeMb([string] $Path) {
    $sum = (Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue |
        Measure-Object -Property Length -Sum).Sum
    if ($null -eq $sum) { return 0.0 }
    return [Math]::Round($sum / 1MB, 1)
}

$totalMb = 0.0
$livePaths = @()
$liveTools = @()
if ($Apply) {
    $livePaths = @(Get-Process -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Path } catch {} } | Where-Object { $_ })
    $liveTools = @(Get-CimInstance Win32_Process -Filter "Name LIKE 'Godot%' OR Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
        ForEach-Object CommandLine | Where-Object { $_ })
}
Write-Output ("build/releases: {0} folder(s), keep>={1}, apply={2}" -f $candidates.Count, $Keep, [bool]$Apply)
foreach ($entry in $kept) {
    Write-Output ("  KEEP   {0}  ({1})" -f $entry.Name, $entry.Reason)
}

$failures = 0
foreach ($folder in $removable) {
    $prefix = $folder.FullName + [IO.Path]::DirectorySeparatorChar
    if (@($livePaths | Where-Object { $_.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) }).Count -or
        @($liveTools | Where-Object { $_.IndexOf($prefix, [StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count) {
        Write-Output ("  IN USE {0}" -f $folder.Name)
        continue
    }
    $sizeMb = Get-FolderSizeMb $folder.FullName
    $totalMb += $sizeMb
    if (-not $Apply) {
        Write-Output ("  DELETE {0}  ({1} MB)" -f $folder.Name, $sizeMb)
        continue
    }
    try {
        Remove-Item -LiteralPath $folder.FullName -Recurse -Force -ErrorAction Stop
        Write-Output ("  DELETED {0}  ({1} MB)" -f $folder.Name, $sizeMb)
    } catch {
        $failures += 1
        Write-Output ("  FAILED  {0}  ({1}): {2}" -f $folder.Name, $sizeMb, $_.Exception.Message)
    }
}

Write-Output ("Total {0}: {1} MB across {2} folder(s); failures={3}." -f
    $(if ($Apply) { 'removed' } else { 'planned' }), $totalMb, $removable.Count, $failures)
if ($Apply -and $failures -gt 0) { throw ("Clean-Releases removed no folder for $failures item(s); see the FAILED lines above.") }
} finally {
    Exit-BzmagCleanupOwnership $cleanupOwnership
}
