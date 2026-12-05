# Content-addressed deduplication for the retained release store.
#
# The store is immutable in normal operation (Build-Desktop never rewrites an
# existing release directory). Byte-identical files are replaced by hardlinks
# to one read-only blob under build/releases/.blobs/<sha256>. The transaction
# never removes the accepted name before a replacement exists: a verified
# staging hardlink is renamed over the duplicate with MoveFileExW
# (MOVEFILE_REPLACE_EXISTING), so a forced process termination leaves either
# the original bytes or the completed blob link, never an absent payload. An
# interrupted staging link is reclaimed on the next Apply run without touching
# the blob's shared read-only attribute. Every link is re-hashed after the
# swap. Dry run by default.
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
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool MoveFileExW(string existingFileName, string newFileName, uint flags);
    [StructLayout(LayoutKind.Sequential)]
    struct FILE_DISPOSITION_INFO_EX { public uint Flags; }
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetFileInformationByHandle(SafeFileHandle hFile, int fileInformationClass,
        ref FILE_DISPOSITION_INFO_EX lpFileInformation, uint dwBufferSize);
    // A hardlink shares its attributes with the blob, so clearing ReadOnly to
    // delete an orphan staging link would make the blob and every artifact
    // linked to it writable. FILE_DISPOSITION_FLAG_IGNORE_READONLY_ATTRIBUTE
    // deletes the link itself without mutating the shared file object.
    public static bool DeleteReadonlyLink(string path) {
        using (var h = CreateFileW(path, 0x00010000, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (h.IsInvalid) return false;
            var info = new FILE_DISPOSITION_INFO_EX();
            info.Flags = 0x1 | 0x10;
            return SetFileInformationByHandle(h, 21, ref info, (uint)Marshal.SizeOf(info));
        }
    }
    public static string Identity(string path) {
        using (var h = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (h.IsInvalid) return null;
            BY_HANDLE_FILE_INFORMATION info;
            if (!GetFileInformationByHandle(h, out info)) return null;
            return info.VolumeSerialNumber.ToString("x8") + ":" + info.FileIndexHigh.ToString("x8") + ":" + info.FileIndexLow.ToString("x8");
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

# Deterministic interruption barriers for the oracle. Nothing happens unless the
# test explicitly names a READY file; production never sets these variables.
function Wait-BzmagDedupeBarrier([string] $Name, [string] $Subject) {
    $ready = [Environment]::GetEnvironmentVariable("BZMAG_DEDUPE_TEST_${Name}_READY")
    if (-not $ready) { return }
    $target = [Environment]::GetEnvironmentVariable("BZMAG_DEDUPE_TEST_${Name}_TARGET")
    if ($target -and $Subject -notlike "*$target*") { return }
    [IO.File]::WriteAllText($ready, $Name, [Text.Encoding]::UTF8)
    $wait = [Environment]::GetEnvironmentVariable("BZMAG_DEDUPE_TEST_${Name}_WAIT")
    if (-not $wait) { return }
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    while (-not (Test-Path -LiteralPath $wait) -and [DateTime]::UtcNow -lt $deadline) {
        Start-Sleep -Milliseconds 50
    }
}

$script:StagingPattern = '^(?<base>.+)\.bzmag-dedupe-(?<id>[0-9a-f]{32})$'

# A killed run can leave its verified staging hardlink behind. It is safe to
# remove only when the file still hashes to a blob in this store and is that
# blob's own file object; anything else is foreign material and is left in
# place with a warning. The name carries no hash so a deep release path does
# not approach MAX_PATH.
function Remove-BzmagOrphanStaging([string] $ReleasesRoot, [string] $BlobRoot) {
    $removed = 0
    $folders = @(Get-ChildItem -LiteralPath $ReleasesRoot -Directory -Force |
        Where-Object { $_.Name -notlike '.*' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
    foreach ($folder in $folders) {
        foreach ($file in Get-ChildItem -LiteralPath $folder.FullName -Recurse -File -Force) {
            if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if (-not [regex]::IsMatch($file.Name, $script:StagingPattern)) { continue }
            $verified = $false
            try {
                $sha = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
                $blob = Join-Path $BlobRoot $sha
                $fileIdentity = [BzFileIdentity]::Identity($file.FullName)
                $blobIdentity = [BzFileIdentity]::Identity($blob)
                $verified = (Test-Path -LiteralPath $blob -PathType Leaf) -and
                    -not [string]::IsNullOrEmpty($fileIdentity) -and
                    -not [string]::IsNullOrEmpty($blobIdentity) -and
                    ($fileIdentity -eq $blobIdentity)
            } catch {
                $verified = $false
            }
            if (-not $verified) {
                Write-Warning ("Leaving unrecognized staging file (not a verified blob link): {0}" -f $file.FullName)
                continue
            }
            if ([BzFileIdentity]::DeleteReadonlyLink($file.FullName)) {
                $removed++
            } else {
                Write-Warning ("Could not remove interrupted dedupe staging link: {0}" -f $file.FullName)
            }
        }
    }
    return $removed
}

try {
if ($Apply) {
    $orphans = Remove-BzmagOrphanStaging $releasesFull $blobRoot
    if ($orphans -gt 0) { Write-Output ("Recovered {0} interrupted dedupe staging link(s)." -f $orphans) }
}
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
    if ($Apply -and -not $blobReady) {
        $null = New-Item -ItemType HardLink -Path $blobPath -Target $canonical.Path -Force
        $blobHash = (Get-FileHash -LiteralPath $blobPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($blobHash -ne $sha) { throw "blob hash $blobHash != $sha" }
        (Get-Item -LiteralPath $blobPath).IsReadOnly = $true
        $blobReady = $true
    }
    if ($Apply -and $blobReady) {
        # An existing blob can predate the immutability contract or have been
        # made writable by an interrupted run. Restore the contract; never make
        # a blob writable to simplify a later step.
        $blobItem = Get-Item -LiteralPath $blobPath -Force
        if (-not $blobItem.IsReadOnly) {
            $blobItem.IsReadOnly = $true
            Write-Output ("Restored read-only immutability on existing blob {0}" -f $sha.Substring(0, 16))
        }
    }
    # The blob is the single physical copy. On a real Apply every group member
    # that is not already that file object is replaced, including the sort-first
    # canonical when a blob from an earlier run predates it. A dry run models the
    # same outcome: with no blob yet the canonical would become it.
    $sourceIdentity = if ($blobReady) { [BzFileIdentity]::Identity($blobPath) } else { [BzFileIdentity]::Identity($canonical.Path) }
    if ([string]::IsNullOrEmpty($sourceIdentity)) {
        throw "could not read the dedupe source file identity: $blobPath"
    }
    foreach ($dup in $ordered) {
        $dupIdentity = [BzFileIdentity]::Identity($dup.Path)
        if (-not [string]::IsNullOrEmpty($dupIdentity) -and $dupIdentity -eq $sourceIdentity) { continue }
        if (-not $Apply) {
            $reclaimed += $dup.Bytes
            $linked++
            continue
        }
        $stagePath = $null
        try {
            # The accepted name is never removed before its replacement exists.
            # A verified hardlink to the blob is created under a staging name in
            # the same directory, then renamed over the duplicate with
            # MoveFileExW(REPLACE_EXISTING). A forced termination therefore
            # leaves either the original bytes or the completed blob link at the
            # accepted name, never an absent payload.
            $stagePath = Join-Path (Split-Path -Parent $dup.Path) ((Split-Path -Leaf $dup.Path) + '.bzmag-dedupe-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType HardLink -Path $stagePath -Target $blobPath -Force
            $stageHash = (Get-FileHash -LiteralPath $stagePath -Algorithm SHA256).Hash.ToLowerInvariant()
            $stageIdentity = [BzFileIdentity]::Identity($stagePath)
            $blobIdentity = [BzFileIdentity]::Identity($blobPath)
            if ($stageHash -ne $sha -or
                [string]::IsNullOrEmpty($stageIdentity) -or
                [string]::IsNullOrEmpty($blobIdentity) -or
                $stageIdentity -ne $blobIdentity) {
                $null = [BzFileIdentity]::DeleteReadonlyLink($stagePath)
                throw "staging link verification failed (hash $stageHash)"
            }
            Wait-BzmagDedupeBarrier 'STAGED' $dup.Path
            # Only the duplicate's own file object becomes writable for the
            # rename; the staging link stays untouched so a failed swap cannot
            # change the blob's shared attributes.
            $targetItem = Get-Item -LiteralPath $dup.Path -Force
            $restoreReadOnly = [bool]$targetItem.IsReadOnly
            if ($restoreReadOnly) { $targetItem.IsReadOnly = $false }
            Wait-BzmagDedupeBarrier 'ATTR' $dup.Path
            if (-not [BzFileIdentity]::MoveFileExW($stagePath, $dup.Path, 0x1 -bor 0x8)) {
                $code = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                if ($restoreReadOnly -and (Test-Path -LiteralPath $dup.Path -PathType Leaf)) {
                    $failed = Get-Item -LiteralPath $dup.Path -Force
                    if (-not $failed.IsReadOnly) { $failed.IsReadOnly = $true }
                }
                $null = [BzFileIdentity]::DeleteReadonlyLink($stagePath)
                throw "atomic replacement failed (Win32 error $code)"
            }
            Wait-BzmagDedupeBarrier 'REPLACED' $dup.Path
            $dupIdentity = [BzFileIdentity]::Identity($dup.Path)
            $blobIdentity = [BzFileIdentity]::Identity($blobPath)
            if ([string]::IsNullOrEmpty($dupIdentity) -or
                [string]::IsNullOrEmpty($blobIdentity) -or
                $dupIdentity -ne $blobIdentity) {
                throw 'the replaced name is not a link to the blob'
            }
            $after = (Get-FileHash -LiteralPath $dup.Path -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($after -ne $sha) { throw "post-link hash $after != $sha" }
            $linkedItem = Get-Item -LiteralPath $dup.Path -Force
            if (-not $linkedItem.IsReadOnly) { $linkedItem.IsReadOnly = $true }
            $reclaimed += $dup.Bytes
            $linked++
        } catch {
            Write-Warning ("Could not dedupe {0}: {1}" -f $dup.Path, $_.Exception.Message)
            # The staging link (if one was created) is a verified blob link and
            # can be removed without touching the blob's attributes. The accepted
            # name is only absent if an external actor removed it; the blob holds
            # the identical bytes, so restore them and prove the hash. The blob
            # itself is never modified.
            try {
                if ($stagePath -and (Test-Path -LiteralPath $stagePath -PathType Leaf)) {
                    $null = [BzFileIdentity]::DeleteReadonlyLink($stagePath)
                }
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
            } catch {
                Write-Warning ("Restoration after failed dedupe also failed for {0}: {1}" -f $dup.Path, $_.Exception.Message)
            }
            $skipped++
        }
    }
}
Write-Output ("{0}: {1:N2} MiB across {2} file(s); skipped={3}" -f
    $(if ($Apply) { 'Reclaimed' } else { 'Would reclaim' }), ($reclaimed / 1MB), $linked, $skipped)
Write-Output ("Accounting: {0:N2} MiB of replaced directory entries; physical reclamation depends on remaining hardlinks (the du measurement is hardlink-coalesced, not NTFS allocation)." -f ($reclaimed / 1MB))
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
