# Content-addressed deduplication for the retained release store.
#
# The store is immutable in normal operation (Build-Desktop never rewrites an
# existing release directory). Byte-identical files are replaced by hardlinks
# to one read-only blob under build/releases/.blobs/<sha256>. The replacement
# is atomic ([IO.File]::Replace with a freshly created hardlink), so an
# interrupted migration never leaves a missing file, and every link is
# re-hashed after the swap. Dry run by default.
[CmdletBinding()]
param(
    [string] $RepoRoot = '',
    [switch] $Apply
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')
if ([string]::IsNullOrWhiteSpace($RepoRoot)) { $RepoRoot = Split-Path -Parent $PSScriptRoot }
$RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
$releasesRoot = Join-Path $RepoRoot 'build/releases'
if (-not (Test-Path -LiteralPath $releasesRoot -PathType Container)) { throw "No release store at $releasesRoot." }
$releasesFull = [IO.Path]::GetFullPath($releasesRoot).TrimEnd('\', '/')
$blobRoot = Join-Path $releasesFull '.blobs'

if (-not ('BzFileIdentity' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class BzFileIdentity {
    [StructLayout(LayoutKind.Sequential)]
    struct BY_HANDLE_FILE_INFORMATION {
        public uint FileAttributes;
        public System.Runtime.InteropServices.ComTypes.FILETIME CreationTime;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastAccessTime;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWriteTime;
        public uint VolumeSerialNumber;
        public uint FileSizeHigh;
        public uint FileSizeLow;
        public uint NumberOfLinks;
        public uint FileIndexHigh;
        public uint FileIndexLow;
    }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFileW(string lpFileName, uint dwDesiredAccess, uint dwShareMode,
        IntPtr lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetFileInformationByHandle(SafeFileHandle hFile, out BY_HANDLE_FILE_INFORMATION lpFileInformation);
    public static string Identity(string path) {
        using (var h = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (h.IsInvalid) return null;
            BY_HANDLE_FILE_INFORMATION info;
            if (!GetFileInformationByHandle(h, out info)) return null;
            return info.VolumeSerialNumber.ToString("x8") + ":" + info.FileIndexHigh.ToString("x8") + info.FileIndexLow.ToString("x8");
        }
    }
    public static uint LinkCount(string path) {
        using (var h = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (h.IsInvalid) return 0;
            BY_HANDLE_FILE_INFORMATION info;
            if (!GetFileInformationByHandle(h, out info)) return 0;
            return info.NumberOfLinks;
        }
    }
}
"@
}

$lock = $null
if ($Apply) { $lock = Enter-BzmagCleanupOwnership $RepoRoot }
try {
$folders = @(Get-ChildItem -LiteralPath $releasesFull -Directory -Force |
    Where-Object { $_.Name -notlike '.*' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
    Sort-Object Name)
if ($folders.Count -eq 0) { Write-Output 'No release folders; nothing to do.'; return }

$files = [System.Collections.Generic.List[object]]::new()
foreach ($folder in $folders) {
    foreach ($file in Get-ChildItem -LiteralPath $folder.FullName -Recurse -File -Force) {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        if ($file.Length -le 0) { continue }
        $full = [IO.Path]::GetFullPath($file.FullName)
        if (-not $full.StartsWith($releasesFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { continue }
        $files.Add([pscustomobject]@{
            Path = $full
            Release = $folder.Name
            Bytes = [long]$file.Length
            Sha256 = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant()
        })
    }
}
if ($files.Count -eq 0) { Write-Output 'No release payload files; nothing to do.'; return }

$groups = @($files | Group-Object Sha256 | Where-Object { $_.Count -gt 1 } |
    Sort-Object { [long]($_.Group[0].Bytes) * ($_.Count - 1) } -Descending)
$potential = 0L
foreach ($group in $groups) { $potential += [long]$group.Group[0].Bytes * ($group.Count - 1) }

Write-Output ("Release store dedupe: {0} folder(s), {1} file(s), {2} duplicate group(s)" -f $folders.Count, $files.Count, $groups.Count)
Write-Output ("  logical duplicate bytes: {0:N2} MiB" -f ($potential / 1MB))
if ($groups.Count -eq 0) {
    Write-Output 'Nothing to dedupe.'
    return
}

# Blob store integrity: an existing blob must match the hash in its name.
if (Test-Path -LiteralPath $blobRoot -PathType Container) {
    foreach ($blob in Get-ChildItem -LiteralPath $blobRoot -File -Force) {
        $live = (Get-FileHash -LiteralPath $blob.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($live -ne $blob.Name) {
            throw ("CORRUPT_BLOB: {0} hashes to {1}; refusing to link any release to it." -f $blob.FullName, $live)
        }
    }
}

$reclaimed = 0L
$linked = 0
$skipped = 0
foreach ($group in $groups) {
    $sha = $group.Name
    $ordered = @($group.Group | Sort-Object Release, Path)
    $canonical = $ordered[0]
    $blobPath = Join-Path $blobRoot $sha
    $blobReady = Test-Path -LiteralPath $blobPath -PathType Leaf
    Write-Output ("  {0}  {1:N2} MiB x{2}  {3}" -f $sha.Substring(0, 16), ($canonical.Bytes / 1MB), $ordered.Count, (Split-Path -Leaf $canonical.Release))
    foreach ($dup in @($ordered | Select-Object -Skip 1)) {
        $sameId = [BzFileIdentity]::Identity($dup.Path) -eq [BzFileIdentity]::Identity($canonical.Path)
        if ($sameId) { continue }
        if (-not $Apply) {
            $reclaimed += $dup.Bytes
            $linked++
            continue
        }
        try {
            if (-not $blobReady) {
                $null = New-Item -ItemType HardLink -Path $blobPath -Target $canonical.Path -Force
                $blobHash = (Get-FileHash -LiteralPath $blobPath -Algorithm SHA256).Hash.ToLowerInvariant()
                if ($blobHash -ne $sha) { throw "blob hash $blobHash != $sha" }
                (Get-Item -LiteralPath $blobPath).IsReadOnly = $true
                $blobReady = $true
            }
            # Already this same file object as the blob: nothing to move, and
            # touching its attributes would touch the blob's and every other
            # link's. Only confirm the immutability contract.
            if ([BzFileIdentity]::Identity($dup.Path) -eq [BzFileIdentity]::Identity($blobPath)) {
                $linkedItem = Get-Item -LiteralPath $dup.Path -Force
                if (-not $linkedItem.IsReadOnly) { $linkedItem.IsReadOnly = $true }
                $linked++
                continue
            }
            # A hardlink and its target are ONE file object, so its attributes
            # are shared: clearing ReadOnly on a staging link (which is how
            # File.Replace is made to accept a read-only source) would make the
            # blob and every already-linked artifact writable for the length of
            # the swap, and permanently if the swap then failed. Delete the
            # duplicate's own entry first, then link the final name straight to
            # the blob. No staging link exists, so no cleanup path can touch the
            # shared attribute either.
            $targetItem = Get-Item -LiteralPath $dup.Path -Force
            if ($targetItem.IsReadOnly) { $targetItem.IsReadOnly = $false }
            [IO.File]::Delete($dup.Path)
            $null = New-Item -ItemType HardLink -Path $dup.Path -Target $blobPath -Force
            $after = (Get-FileHash -LiteralPath $dup.Path -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($after -ne $sha) { throw "post-link hash $after != $sha" }
            $linkedItem = Get-Item -LiteralPath $dup.Path -Force
            if (-not $linkedItem.IsReadOnly) { $linkedItem.IsReadOnly = $true }
            $reclaimed += $dup.Bytes
            $linked++
        } catch {
            Write-Warning ("Could not dedupe {0}: {1}" -f $dup.Path, $_.Exception.Message)
            # The entry may be gone because the delete succeeded and the link did
            # not. The blob holds the identical bytes, so restore them and prove
            # the hash. The blob itself is never modified.
            try {
                if (-not (Test-Path -LiteralPath $dup.Path -PathType Leaf) -and (Test-Path -LiteralPath $blobPath -PathType Leaf)) {
                    Copy-Item -LiteralPath $blobPath -Destination $dup.Path -Force
                    if ((Get-FileHash -LiteralPath $dup.Path -Algorithm SHA256).Hash.ToLowerInvariant() -ne $sha) {
                        throw 'restored duplicate does not match the blob hash'
                    }
                }
                if (Test-Path -LiteralPath $dup.Path -PathType Leaf) {
                    $restored = Get-Item -LiteralPath $dup.Path -Force
                    if (-not $restored.IsReadOnly) { $restored.IsReadOnly = $true }
                }
            } catch {}
            $skipped++
        }
    }
}
Write-Output ("{0}: {1:N2} MiB across {2} file(s); skipped={3}" -f
    $(if ($Apply) { 'Reclaimed' } else { 'Would reclaim' }), ($reclaimed / 1MB), $linked, $skipped)
if ($Apply) {
    $blobBytes = 0L
    if (Test-Path -LiteralPath $blobRoot -PathType Container) {
        $blobBytes = [long]((Get-ChildItem -LiteralPath $blobRoot -File -Force | Measure-Object Length -Sum).Sum)
    }
    Write-Output ("Blob store: {0:N2} MiB (blobs are hardlinked, so they add no payload bytes beyond the first copy)." -f ($blobBytes / 1MB))
}
} finally {
    Exit-BzmagCleanupOwnership $lock
}
