# T-91 focused oracle: artifact inventory, hardlink deduplication, blob
# integrity, and cleanup safety for the release store. Runs in a private temp
# tree; it never touches the real build/releases.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
if (-not ('BzFileIdentityTest' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class BzFileIdentityTest {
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
    static extern bool GetFileInformationByHandle(SafeFileHandle hFile, out BY_HANDLE_FILE_INFORMATION info);
    public static string Id(string path) {
        using (var h = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (h.IsInvalid) return null;
            BY_HANDLE_FILE_INFORMATION i;
            if (!GetFileInformationByHandle(h, out i)) return null;
            return i.VolumeSerialNumber.ToString("x8") + ":" + i.FileIndexHigh.ToString("x8") + i.FileIndexLow.ToString("x8");
        }
    }
}
"@
}
$failures = 0
function Check([bool] $Cond, [string] $Label) {
    if (-not $Cond) { $script:failures++; Write-Output ("FAIL: " + $Label) }
}
function New-FileContent([string] $Path, [string] $Text) {
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) { $null = New-Item -ItemType Directory -Path $parent -Force }
    [IO.File]::WriteAllText($Path, $Text, [Text.Encoding]::UTF8)
}
function Get-Sha([string] $Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }

$dir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-store-test-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $dir 'repo'
$releases = Join-Path $repo 'build/releases'
$relA = Join-Path $releases 'rel-a'
$relB = Join-Path $releases 'rel-b'
foreach ($rel in $relA, $relB) {
    $null = New-Item -ItemType Directory -Path (Join-Path $rel 'tools') -Force
    New-FileContent (Join-Path $rel 'BZ_MAP_MAG.exe') 'shared-exe-bytes'
    New-FileContent (Join-Path $rel 'tools/Start-Playtest.ps1') 'shared-tool-bytes'
    New-FileContent (Join-Path $rel 'BZ_MAP_MAG.pck') ('pck-for-' + (Split-Path -Leaf $rel))
    $manifest = [ordered]@{
        schema = 'bzmag.build-manifest/5'
        buildRevision = (Split-Path -Leaf $rel)
        sourceDigest = (Split-Path -Leaf $rel)
        helpersDigest = 'helpers'
        pckSha256 = (Get-Sha (Join-Path $rel 'BZ_MAP_MAG.pck'))
        exeSha256 = (Get-Sha (Join-Path $rel 'BZ_MAP_MAG.exe'))
        gitHead = 'deadbeef'
        gitDirty = $true
    }
    New-FileContent (Join-Path $rel 'BZ_MAP_MAG.manifest.json') ($manifest | ConvertTo-Json -Depth 5)
}
$exeA = Join-Path $relA 'BZ_MAP_MAG.exe'
$exeB = Join-Path $relB 'BZ_MAP_MAG.exe'
$toolA = Join-Path $relA 'tools/Start-Playtest.ps1'
$toolB = Join-Path $relB 'tools/Start-Playtest.ps1'
$pckA = Join-Path $relA 'BZ_MAP_MAG.pck'
$exeSha = Get-Sha $exeA
$toolSha = Get-Sha $toolA
$pckSha = Get-Sha $pckA

# 1. Inventory reports logical, unique and duplicate bytes.
$inventoryPath = Join-Path $dir 'inventory.json'
$inventoryOutput = & (Join-Path $PSScriptRoot 'Get-ArtifactInventory.ps1') -RepoRoot $repo -JsonPath $inventoryPath 2>&1
$inventory = Get-Content -LiteralPath $inventoryPath -Raw | ConvertFrom-Json
Check ($inventory.releaseCount -eq 2) 'inventory sees both retained releases'
Check ($inventory.totalBytes -eq $inventory.uniqueBlobBytes + $inventory.duplicateOverheadBytes) 'inventory totals add up'
Check ($inventory.duplicateOverheadBytes -gt 0) 'inventory reports duplicate overhead'
Check (@($inventory.duplicateGroups | Where-Object { $_.Sha256 -eq $exeSha }).Count -eq 1) 'inventory groups the identical executable bytes'
Check (@($inventory.duplicateGroups | Where-Object { $_.Sha256 -eq $toolSha }).Count -eq 1) 'inventory groups the identical helper bytes'
Check (@($inventory.duplicateGroups | Where-Object { $_.Sha256 -eq $pckSha }).Count -eq 0) 'inventory does not group different PCK bytes'
Check ($inventory.releases[0].Reconstructable -eq $false) 'a dirty manifest is not marked reconstructable'

# 2. Dry run changes nothing.
$beforeExeId = [BzFileIdentityTest]::Id($exeA)
& (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo 2>&1 | Out-Null
Check (-not (Test-Path -LiteralPath (Join-Path $releases '.blobs') -PathType Container)) 'a dry run creates no blob store'
Check ((Get-Sha $exeA) -eq $exeSha) 'a dry run leaves the executable bytes intact'

# 3. Apply deduplicates byte-identical files and keeps hashes.
$applyOutput = (& (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo -Apply 2>&1) -join "`n"
Check ($applyOutput -like '*Reclaimed:*') 'apply reports reclaimed bytes'
$blobExe = Join-Path $releases ('.blobs/' + $exeSha)
$blobTool = Join-Path $releases ('.blobs/' + $toolSha)
Check (Test-Path -LiteralPath $blobExe -PathType Leaf) 'the identical executable is stored as one blob'
Check (Test-Path -LiteralPath $blobTool -PathType Leaf) 'the identical helper is stored as one blob'
Check ((Get-Sha $exeA) -eq $exeSha -and (Get-Sha $exeB) -eq $exeSha) 'both executable links keep the exact bytes'
Check ((Get-Sha $toolA) -eq $toolSha -and (Get-Sha $toolB) -eq $toolSha) 'both helper links keep the exact bytes'
Check ((Get-Item -LiteralPath $blobExe).IsReadOnly) 'the deduplicated blob is read-only'
Check ([BzFileIdentityTest]::Id($exeA) -eq [BzFileIdentityTest]::Id($exeB)) 'both executable names share one file identity'
Check ([BzFileIdentityTest]::Id($exeA) -eq [BzFileIdentityTest]::Id($blobExe)) 'the executable names are links to the blob'
# Mutation through any linked name must be refused by the shared file object, not
# merely by the name that happens to be inspected.
$mutationRefused = $false
try { [IO.File]::WriteAllText($exeB, 'mutated-through-link') } catch { $mutationRefused = $true }
Check $mutationRefused 'a write through a linked release name is refused'
Check ((Get-Sha $blobExe) -eq $exeSha -and (Get-Sha $exeA) -eq $exeSha) 'a refused write leaves the blob and its links byte-identical'

# 4. A repeated run is a no-op.
$repeatOutput = (& (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo -Apply 2>&1) -join "`n"
Check ($repeatOutput -like '*Reclaimed: 0*MiB across 0 file(s)*' -or $repeatOutput -like '*Nothing to dedupe*') 'a repeated dedupe reclaims nothing'

# 5. A corrupt blob is refused before any link is made.
(Get-Item -LiteralPath $blobExe).IsReadOnly = $false
[IO.File]::WriteAllText($blobExe, 'corrupt', [Text.Encoding]::UTF8)
$corruptRefusal = ''
try { & (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo -Apply 2>&1 | Out-Null } catch { $corruptRefusal = $_.Exception.Message }
Check ($corruptRefusal -like 'CORRUPT_BLOB:*') 'a corrupt blob is refused'
[IO.File]::WriteAllText($blobExe, 'shared-exe-bytes', [Text.Encoding]::UTF8)
Check ((Get-Sha $blobExe) -eq $exeSha) 'the corrupt blob fixture is restored'
# Restore the immutability contract of the fixture as well: leaving it writable
# here would mask the very property the later failed-swap assertions prove.
(Get-Item -LiteralPath $blobExe).IsReadOnly = $true

# 6. A reparse point is ignored and cannot redirect the store.
$outside = Join-Path $dir 'outside'
$null = New-Item -ItemType Directory -Path $outside -Force
New-FileContent (Join-Path $outside 'BZ_MAP_MAG.exe') 'shared-exe-bytes'
$junction = Join-Path $releases 'rel-link'
$null = New-Item -ItemType Junction -Path $junction -Target $outside -Force
$junctionOutput = (& (Join-Path $PSScriptRoot 'Get-ArtifactInventory.ps1') -RepoRoot $repo 2>&1) -join "`n"
Check ($junctionOutput -notlike '*rel-link*') 'inventory ignores a reparse-point release folder'
Check ((Get-Sha (Join-Path $outside 'BZ_MAP_MAG.exe')) -eq $exeSha) 'the junction target is not modified'
[IO.Directory]::Delete($junction, $false)

# 6b. A duplicate file that is open without delete sharing (an active
# executable) is skipped, not corrupted or half-replaced.
$relC = Join-Path $releases 'rel-c'
$null = New-Item -ItemType Directory -Path $relC -Force
New-FileContent (Join-Path $relC 'BZ_MAP_MAG.exe') 'shared-exe-bytes'
$activeHandle = [IO.File]::Open((Join-Path $relC 'BZ_MAP_MAG.exe'), [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
try {
    $activeOutput = (& (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo -Apply 2>&1) -join "`n"
    Check ($activeOutput -like '*skipped=1*') 'an active executable is skipped by dedupe'
} finally { $activeHandle.Dispose() }
Check ((Get-Sha (Join-Path $relC 'BZ_MAP_MAG.exe')) -eq $exeSha) 'the active executable keeps its exact bytes'
# A failed swap must never leave accepted history writable. The replacement temp
# link is the SAME file object as the blob, so clearing its ReadOnly attribute -
# the pre-fix behaviour - would make the blob and every artifact already linked
# to it writable, permanently, because the error path only restored the
# duplicate's own object.
Check ((Get-Item -LiteralPath $blobExe).IsReadOnly) 'a failed dedupe leaves the blob read-only'
Check ((Get-Item -LiteralPath $exeA).IsReadOnly -and (Get-Item -LiteralPath $exeB).IsReadOnly) 'a failed dedupe leaves every existing link read-only'
Check ((Get-Item -LiteralPath (Join-Path $relC 'BZ_MAP_MAG.exe')).IsReadOnly) 'a skipped duplicate is left read-only'

# 7. Cleanup keeps the blob store and only deletes release folders.
$cleanOutput = ''
try { $cleanOutput = (& (Join-Path $PSScriptRoot 'Clean-Releases.ps1') -RepoRoot $repo -Keep 0 -Apply 2>&1) -join "`n" } catch { $cleanOutput = 'ERROR: ' + $_.Exception.Message }
Check ($cleanOutput -notlike 'ERROR:*') ('Clean-Releases fails on the fixture: ' + $cleanOutput)
Check (Test-Path -LiteralPath $blobExe -PathType Leaf) 'Clean-Releases keeps the blob store'
Check (-not (Test-Path -LiteralPath $relA -PathType Container) -and -not (Test-Path -LiteralPath $relB -PathType Container)) 'Clean-Releases removes unreferenced release folders'

Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
Write-Output ("FAILURES: " + $failures)
if ($failures -eq 0) { Write-Output 'PASS: artifact inventory, hardlink dedupe, blob integrity, and release cleanup' }
exit ($(if ($failures -eq 0) { 0 } else { 1 }))
