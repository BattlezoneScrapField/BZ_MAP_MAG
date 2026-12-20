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
# Finish the previously skipped duplicate now that its handle is closed, so the
# interruption fixtures below are the only remaining dedupe work in the store.
$finishOutput = (& (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo -Apply 2>&1) -join "`n"
Check ($finishOutput -like '*skipped=0*') 'the closed active duplicate completes on the next run'
Check ([BzFileIdentityTest]::Id((Join-Path $relC 'BZ_MAP_MAG.exe')) -eq [BzFileIdentityTest]::Id($blobExe)) 'the previously skipped duplicate becomes a blob link'
Check ((Get-Sha (Join-Path $relC 'BZ_MAP_MAG.exe')) -eq $exeSha) 'the completed duplicate keeps the exact bytes'

# 6c. Forced termination at the two deterministic transaction barriers. Before
# the fix the duplicate's directory entry was removed first and the hardlink was
# created afterwards, so a kill in that window left a retained release folder
# missing a payload file with no record of its name. The transaction now stages
# a verified blob link and renames it over the accepted name atomically; a kill
# must leave either the original bytes or the completed link, never an absence.
function Start-DedupeBarrierChild([string] $Barrier, [string] $ReadyPath, [string] $WaitPath, [string] $Target) {
    $psi = New-Object Diagnostics.ProcessStartInfo
    # Use the current host executable: a Windows PowerShell 5.1 child launched
    # from pwsh 7 inherits PS7's PSModulePath, fails to load
    # Microsoft.PowerShell.Security (Get-Acl) and cannot acquire the cleanup
    # lock, so the barrier would never be reached.
    $psi.FileName = (Get-Process -Id $PID).Path
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1')`" -RepoRoot `"$repo`" -Apply"
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $psi.EnvironmentVariables["BZMAG_DEDUPE_TEST_${Barrier}_READY"] = $ReadyPath
    $psi.EnvironmentVariables["BZMAG_DEDUPE_TEST_${Barrier}_WAIT"] = $WaitPath
    $psi.EnvironmentVariables["BZMAG_DEDUPE_TEST_${Barrier}_TARGET"] = $Target
    $process = [Diagnostics.Process]::Start($psi)
    $deadline = [DateTime]::UtcNow.AddSeconds(60)
    while (-not (Test-Path -LiteralPath $ReadyPath) -and [DateTime]::UtcNow -lt $deadline -and -not $process.HasExited) {
        Start-Sleep -Milliseconds 50
    }
    return $process
}
$optimizerSource = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -Raw
Check ($optimizerSource -notmatch '(?s)\[IO\.File\]::Delete\(\s*\$dup\.Path\s*\)') 'the dedupe transaction never deletes the accepted name before its replacement exists'

$killStaged = Join-Path $releases 'rel-kill-staged'
$killStagedDup = Join-Path $releases 'rel-kill-staged-dup'
foreach ($rel in $killStaged, $killStagedDup) {
    $null = New-Item -ItemType Directory -Path $rel -Force
    New-FileContent (Join-Path $rel 'payload.bin') 'staged-kill-payload-bytes'
}
$stagedDupPath = Join-Path $killStagedDup 'payload.bin'
$stagedSha = Get-Sha $stagedDupPath
$stagedReady = Join-Path $dir 'staged.ready'
$stagedWait = Join-Path $dir 'staged.wait'
$stagedChild = $null
try {
    $stagedChild = Start-DedupeBarrierChild 'STAGED' $stagedReady $stagedWait $killStagedDup
    Check (Test-Path -LiteralPath $stagedReady -PathType Leaf) 'the staged transaction barrier was reached'
    if (-not $stagedChild.HasExited) { $stagedChild.Kill() }
    $stagedChild.WaitForExit()
} finally {
    if ($stagedChild -and -not $stagedChild.HasExited) { $stagedChild.Kill(); $stagedChild.WaitForExit() }
    if ($stagedChild) { $stagedChild.Dispose() }
}
Check (Test-Path -LiteralPath $stagedDupPath -PathType Leaf) 'a kill before the atomic swap leaves the duplicate name present'
Check ((Get-Sha $stagedDupPath) -eq $stagedSha) 'a kill before the atomic swap leaves the duplicate bytes exact'
$stagedOrphans = @(Get-ChildItem -LiteralPath $killStagedDup -File | Where-Object { $_.Name -like '*.bzmag-dedupe-*' })
Check ($stagedOrphans.Count -eq 1) 'the interrupted staging link is on disk at the barrier'
$stagedRecovery = (& (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo -Apply 2>&1) -join "`n"
Check ($stagedRecovery -like '*Recovered 1 interrupted dedupe staging link*') 'the next apply run reports the interrupted staging link'
Check (-not (Test-Path -LiteralPath $stagedOrphans[0].FullName -PathType Leaf)) 'the next apply run removes the interrupted staging link'
$stagedBlob = Join-Path $releases ('.blobs/' + $stagedSha)
Check (Test-Path -LiteralPath $stagedBlob -PathType Leaf) 'the staged transaction produced the blob'
Check ((Get-Sha $stagedDupPath) -eq $stagedSha) 'recovery leaves the duplicate bytes exact'
Check ([BzFileIdentityTest]::Id($stagedDupPath) -eq [BzFileIdentityTest]::Id($stagedBlob)) 'recovery completes the duplicate as a blob link'
Check ((Get-Item -LiteralPath $stagedDupPath).IsReadOnly) 'recovery leaves the completed duplicate read-only'

$killReplaced = Join-Path $releases 'rel-kill-replaced'
$killReplacedDup = Join-Path $releases 'rel-kill-replaced-dup'
foreach ($rel in $killReplaced, $killReplacedDup) {
    $null = New-Item -ItemType Directory -Path $rel -Force
    New-FileContent (Join-Path $rel 'payload.bin') 'replaced-kill-payload-bytes'
}
$replacedDupPath = Join-Path $killReplacedDup 'payload.bin'
$replacedSha = Get-Sha $replacedDupPath
$replacedReady = Join-Path $dir 'replaced.ready'
$replacedWait = Join-Path $dir 'replaced.wait'
$replacedChild = $null
try {
    $replacedChild = Start-DedupeBarrierChild 'REPLACED' $replacedReady $replacedWait $killReplacedDup
    Check (Test-Path -LiteralPath $replacedReady -PathType Leaf) 'the replaced transaction barrier was reached'
    if (-not $replacedChild.HasExited) { $replacedChild.Kill() }
    $replacedChild.WaitForExit()
} finally {
    if ($replacedChild -and -not $replacedChild.HasExited) { $replacedChild.Kill(); $replacedChild.WaitForExit() }
    if ($replacedChild) { $replacedChild.Dispose() }
}
$replacedBlob = Join-Path $releases ('.blobs/' + $replacedSha)
Check (Test-Path -LiteralPath $replacedDupPath -PathType Leaf) 'a kill after the atomic swap leaves the name present'
Check ((Get-Sha $replacedDupPath) -eq $replacedSha) 'a kill after the atomic swap leaves the bytes exact'
Check ([BzFileIdentityTest]::Id($replacedDupPath) -eq [BzFileIdentityTest]::Id($replacedBlob)) 'a kill after the atomic swap leaves the completed blob link'
Check ((Get-Item -LiteralPath $replacedDupPath).IsReadOnly) 'a kill after the atomic swap leaves the link read-only'
$replacedRecovery = (& (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo -Apply 2>&1) -join "`n"
Check ($replacedRecovery -notlike '*Recovered*staging*') 'a completed transaction leaves no staging link to recover'
Check ((Get-Sha $replacedDupPath) -eq $replacedSha) 'the repeated run keeps the completed bytes exact'

# 6b. A kill inside the destination writable-attribute window: the duplicate
# bytes must survive, the staging link must be reclaimable, and the next Apply
# must complete the read-only blob link.
$killAttr = Join-Path $releases 'rel-kill-attr'
$killAttrDup = Join-Path $releases 'rel-kill-attr-dup'
foreach ($rel in $killAttr, $killAttrDup) {
    $null = New-Item -ItemType Directory -Path $rel -Force
    New-FileContent (Join-Path $rel 'payload.bin') 'attr-kill-payload-bytes'
}
$attrDupPath = Join-Path $killAttrDup 'payload.bin'
$attrSha = Get-Sha $attrDupPath
$attrReady = Join-Path $dir 'attr.ready'
$attrWait = Join-Path $dir 'attr.wait'
$attrChild = $null
try {
    $attrChild = Start-DedupeBarrierChild 'ATTR' $attrReady $attrWait $killAttrDup
    Check (Test-Path -LiteralPath $attrReady -PathType Leaf) 'the destination attribute barrier was reached'
    if (-not $attrChild.HasExited) { $attrChild.Kill() }
    $attrChild.WaitForExit()
} finally {
    if ($attrChild -and -not $attrChild.HasExited) { $attrChild.Kill(); $attrChild.WaitForExit() }
    if ($attrChild) { $attrChild.Dispose() }
}
Check (Test-Path -LiteralPath $attrDupPath -PathType Leaf) 'a kill in the attribute window leaves the duplicate name present'
Check ((Get-Sha $attrDupPath) -eq $attrSha) 'a kill in the attribute window leaves the duplicate bytes exact'
$attrOrphans = @(Get-ChildItem -LiteralPath $killAttrDup -File | Where-Object { $_.Name -like '*.bzmag-dedupe-*' })
Check ($attrOrphans.Count -eq 1) 'the interrupted staging link is on disk at the attribute barrier'
$attrRecovery = (& (Join-Path $PSScriptRoot 'Optimize-ReleaseStore.ps1') -RepoRoot $repo -Apply 2>&1) -join "`n"
Check ($attrRecovery -like '*Recovered 1 interrupted dedupe staging link*') 'the next apply reclaims the attribute-window staging link'
$attrBlob = Join-Path $releases ('.blobs/' + $attrSha)
Check (Test-Path -LiteralPath $attrBlob -PathType Leaf) 'the attribute-window transaction produced the blob'
Check ((Get-Sha $attrDupPath) -eq $attrSha) 'recovery leaves the attribute-window duplicate bytes exact'
Check ([BzFileIdentityTest]::Id($attrDupPath) -eq [BzFileIdentityTest]::Id($attrBlob)) 'recovery completes the attribute-window duplicate as a blob link'
Check ((Get-Item -LiteralPath $attrDupPath).IsReadOnly) 'recovery restores the read-only contract after the attribute window'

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
