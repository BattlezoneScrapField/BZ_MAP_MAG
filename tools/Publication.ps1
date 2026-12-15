# Immutable release publication and transactional root deployment.
#
# Separate identity facts:
#   source revision      git HEAD + dirty fingerprint (what was checked out)
#   source digest        hash over app/ source files
#   build environment    Godot/template/PS/OS + import digest
#   artifact byte id     hash over the exact PCK, EXE and helper bytes
#   publication id       buildRevision = source tag + artifact tag; the
#                        directory name under build/releases/<id> is immutable
#
# Godot's import cache can change PCK bytes for identical source, so a source
# based name is not a valid artifact identity. The artifact tag below makes a
# different payload land in a different directory; an existing directory is
# reused only after its bytes are re-verified against the manifest.

function Get-BzmagSha256([string] $Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    # Hosts may resolve a PowerShell 5.1 compatibility session without the
    # Get-FileHash cmdlet (Microsoft.PowerShell.Utility module not autoloaded);
    # fall back to the .NET SHA256 stream so identity checks never abort.
    if (Get-Command Get-FileHash -ErrorAction SilentlyContinue) {
        return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $stream = [IO.File]::OpenRead($Path)
        try {
            return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant()
        } finally { $stream.Dispose() }
    } finally { $sha.Dispose() }
}

function Get-BzmagArtifactDigest([string] $PckSha256, [string] $ExeSha256, [string] $HelpersDigest) {
    $text = "bzmag-artifact/1`npck:$PckSha256`nexe:$ExeSha256`nhelpers:$HelpersDigest"
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)))).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Get-BzmagPublicationRevision([string] $GitShort, [string] $SourceDigest, [string] $StateTag, [string] $ArtifactDigest) {
    if (-not $SourceDigest -or -not $ArtifactDigest) { throw 'A publication revision needs both a source digest and an artifact digest.' }
    return ('{0}-{1}-{2}-{3}' -f $GitShort, $SourceDigest.Substring(0, 12).ToLowerInvariant(), $StateTag, $ArtifactDigest.Substring(0, 12).ToLowerInvariant())
}

function Test-BzmagSafeLeaf([string] $Name) {
    return [bool]($Name -and $Name -match '^[A-Za-z0-9][A-Za-z0-9._-]*$' -and $Name -notmatch '\.\.')
}

# Physical path containment.
#
# GetFullPath only normalizes spelling; it does not follow a junction or a
# symbolic link. A lexical prefix check alone therefore accepts a link inside
# the root whose target lives outside it. Every existing component below the
# root is resolved through its own file handle and must stay under the physical
# root. The root is resolved first: a store root that is itself a junction is
# the caller's choice and defines the physical boundary.
if (-not ('BzmagPhysicalPath' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class BzmagPhysicalPath {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFileW(string lpFileName, uint dwDesiredAccess, uint dwShareMode,
        IntPtr lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern uint GetFinalPathNameByHandleW(SafeFileHandle hFile, StringBuilder lpszFilePath, uint cchFilePath, uint dwFlags);
    public static string FinalPath(string path) {
        using (SafeFileHandle h = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (h.IsInvalid) return null;
            StringBuilder sb = new StringBuilder(512);
            uint n = GetFinalPathNameByHandleW(h, sb, (uint)sb.Capacity, 0);
            if (n == 0) return null;
            if (n >= sb.Capacity) {
                sb = new StringBuilder((int)n + 2);
                n = GetFinalPathNameByHandleW(h, sb, (uint)sb.Capacity, 0);
                if (n == 0 || n >= sb.Capacity) return null;
            }
            return sb.ToString();
        }
    }
}
"@
}

function ConvertFrom-BzmagDevicePath([string] $Path) {
    if ($Path.StartsWith('\\?\UNC\', [StringComparison]::OrdinalIgnoreCase)) { return '\\' + $Path.Substring(8) }
    if ($Path.StartsWith('\\?\', [StringComparison]::Ordinal)) { return $Path.Substring(4) }
    return $Path
}

# The final physical path of an existing path (junction- and symlink-resolved),
# or $null when no handle can be opened.
function Get-BzmagPhysicalPathOrNull([string] $Path) {
    $final = [BzmagPhysicalPath]::FinalPath($Path)
    if (-not $final) { return $null }
    return (ConvertFrom-BzmagDevicePath $final)
}

function Resolve-BzmagPhysicalExistingPath([string] $Path) {
    if (-not $Path) { return $null }
    $physical = Get-BzmagPhysicalPathOrNull ([IO.Path]::GetFullPath($Path))
    if (-not $physical) { return $null }
    return $physical.TrimEnd('\', '/')
}

function Test-BzmagPathWithin([string] $Path, [string] $Root) {
    if (-not $Path -or -not $Root) { return $false }
    $p = $Path.TrimEnd('\', '/')
    $r = $Root.TrimEnd('\', '/')
    if (-not $r) { return $false }
    if ($p.Equals($r, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    return $p.StartsWith($r + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
}

# Resolves $Relative under $Root and rejects any path whose existing components
# do not physically stay under the root. Nonexistent leaf components are
# allowed only when every existing ancestor is contained.
function Resolve-BzmagContainedPath([string] $Root, [string] $Relative) {
    if (-not $Root) { throw 'A containment root is required.' }
    if ($null -eq $Relative) { $Relative = '' }
    if ([IO.Path]::IsPathRooted($Relative)) { throw "Refusing path '$Relative': a contained path must be relative to '$Root'." }
    $rootFull = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    if (-not $rootFull) { throw "A containment root is required (got '$Root')." }
    $rootPhysical = Get-BzmagPhysicalPathOrNull $rootFull
    if (-not $rootPhysical) { $rootPhysical = $rootFull }
    $rootPhysical = $rootPhysical.TrimEnd('\', '/')
    # [IO.Path]::Combine keeps a drive root ('C:') from turning the child into a
    # drive-relative path.
    $rootJoin = if ($rootFull -match '^[A-Za-z]:$') { $rootFull + '\' } else { $rootFull }
    $combined = [IO.Path]::GetFullPath([IO.Path]::Combine($rootJoin, $Relative))
    if (-not (Test-BzmagPathWithin $combined $rootFull)) {
        throw "Refusing path '$Relative': it escapes '$rootFull'."
    }
    $suffix = ''
    if ($combined.Length -gt $rootFull.Length) { $suffix = $combined.Substring($rootFull.Length).TrimStart('\', '/') }
    $current = $rootPhysical
    if ($suffix) {
        $parts = @($suffix -split '[\\/]' | Where-Object { $_ })
        for ($index = 0; $index -lt $parts.Count; $index++) {
            $part = $parts[$index]
            $candidate = Join-Path $current $part
            $physical = Get-BzmagPhysicalPathOrNull $candidate
            if ($physical) {
                $physical = $physical.TrimEnd('\', '/')
                if (-not (Test-BzmagPathWithin $physical $rootPhysical)) {
                    throw "Refusing path '$Relative': '$candidate' resolves to '$physical', outside '$rootPhysical'."
                }
                $current = $physical
                continue
            }
            $exists = $false
            try { $exists = ([IO.File]::Exists($candidate) -or [IO.Directory]::Exists($candidate)) } catch { $exists = $false }
            if (-not $exists) {
                # Every remaining component is new as well: keep the whole
                # requested tail instead of truncating it at the first gap.
                $rest = ($parts[$index..($parts.Count - 1)] -join [IO.Path]::DirectorySeparatorChar)
                return (Join-Path $current $rest)
            }
            # Exists but no handle could be opened (locked or access denied).
            # A normal component cannot redirect; a reparse point might, so it
            # fails closed instead of being trusted.
            $attrs = [IO.File]::GetAttributes($candidate)
            if ($attrs -band [IO.FileAttributes]::ReparsePoint) {
                throw "Refusing path '$Relative': reparse point '$candidate' could not be resolved safely."
            }
            $current = $candidate
        }
    }
    $finalPhysical = Get-BzmagPhysicalPathOrNull $current
    if ($finalPhysical) {
        $finalPhysical = $finalPhysical.TrimEnd('\', '/')
        if (-not (Test-BzmagPathWithin $finalPhysical $rootPhysical)) {
            throw "Refusing path '$Relative': final target '$finalPhysical' is outside '$rootPhysical'."
        }
        return $finalPhysical
    }
    return $current
}

# Recursive tree walks that never traverse a reparse point. Windows PowerShell
# 5.1 Remove-Item -Recurse follows junctions, so a release folder that contains
# one could read or delete bytes outside the release store.
function Get-BzmagTreeLeafFilesNoFollow([string] $Path) {
    $attrs = [IO.File]::GetAttributes($Path)
    if ($attrs -band [IO.FileAttributes]::ReparsePoint) { return }
    if ($attrs -band [IO.FileAttributes]::Directory) {
        foreach ($child in [IO.Directory]::GetFileSystemEntries($Path)) { Get-BzmagTreeLeafFilesNoFollow $child }
        return
    }
    $item = New-Object -TypeName IO.FileInfo -ArgumentList $Path
    $item
}

function Get-BzmagTreeFileBytesNoFollow([string] $Path) {
    $attrs = [IO.File]::GetAttributes($Path)
    if ($attrs -band [IO.FileAttributes]::ReparsePoint) { return 0L }
    if ($attrs -band [IO.FileAttributes]::Directory) {
        $sum = 0L
        foreach ($child in [IO.Directory]::GetFileSystemEntries($Path)) { $sum += Get-BzmagTreeFileBytesNoFollow $child }
        return $sum
    }
    $item = New-Object -TypeName IO.FileInfo -ArgumentList $Path
    return [long]$item.Length
}

function Remove-BzmagTreeNoFollow([string] $Path) {
    $attrs = [IO.File]::GetAttributes($Path)
    $isDirectory = [bool]($attrs -band [IO.FileAttributes]::Directory)
    if ($attrs -band [IO.FileAttributes]::ReparsePoint) {
        # Unlink the reparse point itself; its target is never entered.
        if ($isDirectory) { [IO.Directory]::Delete($Path, $false) } else { [IO.File]::Delete($Path) }
        return
    }
    if (-not $isDirectory) {
        if ($attrs -band [IO.FileAttributes]::ReadOnly) { [IO.File]::SetAttributes($Path, ($attrs -bxor [IO.FileAttributes]::ReadOnly)) }
        [IO.File]::Delete($Path)
        return
    }
    foreach ($child in [IO.Directory]::GetFileSystemEntries($Path)) { Remove-BzmagTreeNoFollow $child }
    [IO.Directory]::Delete($Path, $false)
}

function Test-BzmagReleaseDirectory([string] $Directory, [hashtable] $Expected) {
    $problems = [System.Collections.Generic.List[string]]::new()
    if (-not (Test-Path -LiteralPath $Directory -PathType Container)) {
        $problems.Add("missing release directory $Directory")
        return [pscustomobject]@{ Ok = $false; Problems = $problems }
    }
    foreach ($name in $Expected.Keys) {
        $path = Join-Path $Directory $name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            $problems.Add("missing $name")
            continue
        }
        $live = Get-BzmagSha256 $path
        if ($live -ne $Expected[$name]) {
            $problems.Add("$name hash $live != expected $($Expected[$name])")
        }
    }
    return [pscustomobject]@{ Ok = ($problems.Count -eq 0); Problems = $problems }
}

# Files is a map: destination relative path -> staged source path. Every
# destination is verified against its exact hash before the directory becomes
# visible under its immutable name.
function Publish-BzmagReleaseDirectory {
    param(
        [Parameter(Mandatory)] [string] $ReleasesRoot,
        [Parameter(Mandatory)] [string] $BuildRevision,
        [Parameter(Mandatory)] $Files,
        # Provenance metadata: copied when the directory is created, but not
        # part of the immutable byte identity (builtAtUtc changes per run).
        # On reuse the caller verifies its identity fields.
        [hashtable] $MetadataFiles = @{},
        [switch] $WhatIfOnly
    )
    if (-not (Test-BzmagSafeLeaf $BuildRevision)) { throw "Unsafe release identity '$BuildRevision'." }
    $null = New-Item -ItemType Directory -Path $ReleasesRoot -Force
    $releasesFull = [IO.Path]::GetFullPath($ReleasesRoot).TrimEnd('\', '/')
    # The store root is the caller's choice, including when it is a junction;
    # resolve it once so staging and the immutable directory share one physical
    # location and every later check uses the physical boundary.
    $releasesPhysical = Resolve-BzmagPhysicalExistingPath $releasesFull
    if ($releasesPhysical) { $releasesFull = $releasesPhysical }
    $releaseDir = Resolve-BzmagContainedPath $releasesFull $BuildRevision
    $expected = @{}
    foreach ($dest in $Files.Keys) {
        if (-not $dest -or [IO.Path]::IsPathRooted($dest) -or $dest -match '(^|[\\/])\.\.([\\/]|$)') {
            throw "Unsafe release file path '$dest'."
        }
        $source = [string]$Files[$dest]
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing staged file for '$dest': $source" }
        $null = Resolve-BzmagContainedPath $releasesFull $dest
        $expected[$dest] = Get-BzmagSha256 $source
    }
    foreach ($meta in $MetadataFiles.Keys) {
        if (-not $meta -or [IO.Path]::IsPathRooted($meta) -or $meta -match '(^|[\\/])\.\.([\\/]|$)') {
            throw "Unsafe release metadata path '$meta'."
        }
        $metaSource = [string]$MetadataFiles[$meta]
        if (-not (Test-Path -LiteralPath $metaSource -PathType Leaf)) { throw "Missing staged metadata for '$meta': $metaSource" }
        $null = Resolve-BzmagContainedPath $releasesFull $meta
    }
    if (Test-Path -LiteralPath $releaseDir -PathType Container) {
        $check = Test-BzmagReleaseDirectory $releaseDir $expected
        if (-not $check.Ok) {
            throw ("IMMUTABLE_RELEASE_CONFLICT: {0} already exists with different bytes ({1}). Refusing to reuse an incompatible publication identity." -f $releaseDir, ($check.Problems -join '; '))
        }
        foreach ($meta in $MetadataFiles.Keys) {
            if (-not (Test-Path -LiteralPath (Join-Path $releaseDir $meta) -PathType Leaf)) {
                throw ("IMMUTABLE_RELEASE_CONFLICT: {0} is missing metadata file {1}." -f $releaseDir, $meta)
            }
        }
        return [pscustomobject]@{ ReleaseDir = $releaseDir; BuildRevision = $BuildRevision; Reused = $true; Hashes = $expected }
    }
    if ($WhatIfOnly) {
        return [pscustomobject]@{ ReleaseDir = $releaseDir; BuildRevision = $BuildRevision; Reused = $false; Hashes = $expected }
    }
    $temp = Join-Path $releasesFull ('.stage-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $temp -Force
    try {
        foreach ($dest in $Files.Keys) {
            $target = Join-Path $temp $dest
            $parent = Split-Path -Parent $target
            if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
                $null = New-Item -ItemType Directory -Path $parent -Force
            }
            Copy-Item -LiteralPath ([string]$Files[$dest]) -Destination $target -Force
            if ((Get-BzmagSha256 $target) -ne $expected[$dest]) {
                throw "Staged release copy hash mismatch for $dest."
            }
        }
        foreach ($meta in $MetadataFiles.Keys) {
            $target = Join-Path $temp $meta
            $parent = Split-Path -Parent $target
            if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
                $null = New-Item -ItemType Directory -Path $parent -Force
            }
            Copy-Item -LiteralPath ([string]$MetadataFiles[$meta]) -Destination $target -Force
        }
        Move-Item -LiteralPath $temp -Destination $releaseDir
    } catch {
        Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
        throw
    }
    $final = Test-BzmagReleaseDirectory $releaseDir $expected
    if (-not $final.Ok) {
        throw "Published release directory failed verification: $($final.Problems -join '; ')"
    }
    return [pscustomobject]@{ ReleaseDir = $releaseDir; BuildRevision = $BuildRevision; Reused = $false; Hashes = $expected }
}

function Get-BzmagRootPublicationJournalPath([string] $RepoRoot) {
    return (Join-Path $RepoRoot '.bzmag-publish.json')
}

function Get-BzmagRootPublicationState($RepoRoot, $Journal) {
    $items = @()
    foreach ($it in @($Journal.items)) {
        # A journal is an on-disk record; never let a crafted or corrupt item
        # name address anything but a direct child of the repository root.
        $name = [string]$it.name
        if (-not (Test-BzmagSafeLeaf $name)) {
            throw "PUBLICATION_RECOVERY_REQUIRED: journal item name '$name' is not a safe root file name."
        }
        $livePath = Join-Path $RepoRoot $name
        $liveHash = Get-BzmagSha256 $livePath
        $isNew = [bool]($liveHash -and ($liveHash -eq [string]$it.sha256))
        $bakPath = Join-Path $RepoRoot ($name + '.bak')
        $bakHash = Get-BzmagSha256 $bakPath
        $isOld = if ([bool]$it.existed) {
            [bool]($liveHash -and ($liveHash -eq [string]$it.priorSha256))
        } else {
            [bool](-not $liveHash)
        }
        $bakMatches = [bool]([bool]$it.existed -and $bakHash -and ($bakHash -eq [string]$it.priorSha256))
        $items += [pscustomobject]@{ Name = [string]$it.name; LiveHash = $liveHash; IsNew = $isNew; IsOld = $isOld; BakPath = $bakPath; BakMatches = $bakMatches; Existed = [bool]$it.existed }
    }
    return $items
}

function Remove-BzmagPublicationScratch($RepoRoot, $States) {
    foreach ($state in $States) {
        foreach ($suffix in '.new', '.bak') {
            $path = Join-Path $RepoRoot ($state.Name + $suffix)
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
        }
    }
}

# Recovery rule: the recovered state is the previous valid release or the
# complete new one. A journal describing a partially swapped set is rolled
# back; a fully new set is completed. Anything else fails closed instead of
# accepting a mixed publication.
function Repair-BzmagRootPublication([string] $RepoRoot) {
    $RepoRoot = [IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
    $journalPath = Get-BzmagRootPublicationJournalPath $RepoRoot
    if (-not (Test-Path -LiteralPath $journalPath -PathType Leaf)) { return [pscustomobject]@{ Recovered = $false; Action = 'none' } }
    $journal = Get-Content -LiteralPath $journalPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($journal.schema -ne 'bzmag.publication-journal/1') {
        throw "PUBLICATION_RECOVERY_REQUIRED: unreadable publication journal $journalPath (schema $($journal.schema))."
    }
    $states = @(Get-BzmagRootPublicationState $RepoRoot $journal)
    $allNew = @($states | Where-Object { -not $_.IsNew }).Count -eq 0
    $allOld = @($states | Where-Object { -not $_.IsOld }).Count -eq 0
    if ($allNew) {
        Remove-BzmagPublicationScratch $RepoRoot $states
        Remove-Item -LiteralPath $journalPath -Force -ErrorAction SilentlyContinue
        return [pscustomobject]@{ Recovered = $true; Action = 'completed-new' }
    }
    if ($allOld) {
        Remove-BzmagPublicationScratch $RepoRoot $states
        Remove-Item -LiteralPath $journalPath -Force -ErrorAction SilentlyContinue
        return [pscustomobject]@{ Recovered = $true; Action = 'rolled-back-old' }
    }
    # Mixed: restore every item to its pre-publication state. A missing backup
    # for a file that existed before is fatal -- guessing would accept a wrong
    # artifact.
    $restoreErrors = [System.Collections.Generic.List[string]]::new()
    foreach ($state in $states) {
        if (-not $state.Existed) {
            if ($state.LiveHash -and $state.IsNew) {
                try { Remove-Item -LiteralPath (Join-Path $RepoRoot $state.Name) -Force -ErrorAction Stop }
                catch { $restoreErrors.Add("could not remove first-ever $($state.Name): $($_.Exception.Message)") }
            }
            continue
        }
        if ($state.IsOld) { continue }
        if (-not $state.BakMatches) {
            $restoreErrors.Add("$($state.Name) is neither the previous nor the new artifact and has no verified backup")
            continue
        }
        $livePath = Join-Path $RepoRoot $state.Name
        try {
            if (Test-Path -LiteralPath $livePath -PathType Leaf) {
                [IO.File]::Replace($state.BakPath, $livePath, [NullString]::Value)
            } else {
                [IO.File]::Move($state.BakPath, $livePath)
            }
        } catch {
            $restoreErrors.Add("could not restore $($state.Name): $($_.Exception.Message)")
        }
    }
    if ($restoreErrors.Count -gt 0) {
        throw ("PUBLICATION_RECOVERY_REQUIRED: " + ($restoreErrors -join '; '))
    }
    $remaining = @(Get-BzmagRootPublicationState $RepoRoot $journal | Where-Object { -not $_.IsOld })
    if ($remaining.Count -gt 0) {
        throw ("PUBLICATION_RECOVERY_REQUIRED: rollback left {0} item(s) in an unexpected state." -f $remaining.Count)
    }
    Remove-BzmagPublicationScratch $RepoRoot $states
    Remove-Item -LiteralPath $journalPath -Force -ErrorAction SilentlyContinue
    return [pscustomobject]@{ Recovered = $true; Action = 'rolled-back-mixed' }
}

function Assert-BzmagNoStalePublicationScratch([string] $RepoRoot) {
    $journal = Get-BzmagRootPublicationJournalPath $RepoRoot
    if (Test-Path -LiteralPath $journal -PathType Leaf) {
        $null = Repair-BzmagRootPublication $RepoRoot
    }
    $leftover = @(Get-ChildItem -LiteralPath $RepoRoot -File -Force |
        Where-Object { $_.Name -match '^BZ_MAP_MAG\.(exe|pck|manifest\.json|release\.json)\.(new|bak)$' })
    if ($leftover.Count -gt 0) {
        throw ("INCOMPLETE_PUBLICATION: stale publication scratch {0} exists without a journal; refusing to publish over an unknown state." -f (($leftover | ForEach-Object Name) -join ', '))
    }
}

# Publishes the root artifact set as a transaction. The release pointer must be
# the last item, so a live pointer never names a mixed set. On any failure the
# previous set is restored, including the first-ever publication where no
# previous file existed (the partially written new file is removed).
function Publish-BzmagRootArtifact {
    param(
        [Parameter(Mandatory)] [string] $RepoRoot,
        [Parameter(Mandatory)] $Items,
        [Parameter(Mandatory)] [string] $BuildRevision,
        [int] $SimulateFailureAt = 0,
        [int] $SimulateProcessKillAt = 0,
        [switch] $SimulateFailureBeforeFirstSwap
    )
    Assert-BzmagNoStalePublicationScratch $RepoRoot
    $RepoRoot = [IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
    $journalPath = Get-BzmagRootPublicationJournalPath $RepoRoot
    $names = @($Items | ForEach-Object { [string]$_.Name })
    if (@($names | Sort-Object -Unique).Count -ne $names.Count) { throw 'Duplicate publication item names.' }
    foreach ($it in $Items) {
        if (-not (Test-BzmagSafeLeaf $it.Name)) { throw "Unsafe root publication name '$($it.Name)'." }
        if (-not (Test-Path -LiteralPath $it.Staged -PathType Leaf)) { throw "Missing staged root artifact for '$($it.Name)'." }
        $stagedHash = Get-BzmagSha256 $it.Staged
        if ($stagedHash -ne [string]$it.Sha256) { throw "Staged root artifact '$($it.Name)' does not match its declared hash." }
    }
    $prior = @{}
    $changed = $false
    foreach ($it in $Items) {
        $liveHash = Get-BzmagSha256 (Join-Path $RepoRoot $it.Name)
        $existed = [bool]$liveHash
        $prior[$it.Name] = [pscustomobject]@{ Existed = $existed; Hash = $liveHash }
        if (-not $existed -or $liveHash -ne [string]$it.Sha256) { $changed = $true }
    }
    if (-not $changed) {
        return [pscustomobject]@{ Published = $false; BuildRevision = $BuildRevision; Reason = 'root artifacts already exact' }
    }
    $journal = [ordered]@{
        schema = 'bzmag.publication-journal/1'
        buildRevision = $BuildRevision
        pid = $PID
        startedUtc = [DateTime]::UtcNow.ToString('o')
        items = @($Items | ForEach-Object {
            [ordered]@{
                name = [string]$_.Name
                sha256 = [string]$_.Sha256
                existed = [bool]$prior[$_.Name].Existed
                priorSha256 = [string]$prior[$_.Name].Hash
            }
        })
    }
    $journalTemp = $journalPath + '.tmp'
    [IO.File]::WriteAllText($journalTemp, ($journal | ConvertTo-Json -Depth 6), [Text.Encoding]::UTF8)
    Move-Item -LiteralPath $journalTemp -Destination $journalPath -Force
    $swapped = 0
    try {
        foreach ($it in $Items) {
            if ($prior[$it.Name].Existed) {
                $bakPath = Join-Path $RepoRoot ($it.Name + '.bak')
                if (Test-Path -LiteralPath $bakPath) { Remove-Item -LiteralPath $bakPath -Force }
                Copy-Item -LiteralPath (Join-Path $RepoRoot $it.Name) -Destination $bakPath -Force
                if ((Get-BzmagSha256 $bakPath) -ne $prior[$it.Name].Hash) { throw "Backup hash mismatch for $($it.Name)." }
            }
            $newPath = Join-Path $RepoRoot ($it.Name + '.new')
            Copy-Item -LiteralPath $it.Staged -Destination $newPath -Force
            if ((Get-BzmagSha256 $newPath) -ne [string]$it.Sha256) { throw "Staged root copy hash mismatch for $($it.Name)." }
        }
        if ($SimulateFailureBeforeFirstSwap) { throw 'Simulated root deployment interruption before the first file swap.' }
        foreach ($it in $Items) {
            $livePath = Join-Path $RepoRoot $it.Name
            $newPath = Join-Path $RepoRoot ($it.Name + '.new')
            if (Test-Path -LiteralPath $livePath -PathType Leaf) {
                [IO.File]::Replace($newPath, $livePath, [NullString]::Value)
            } else {
                [IO.File]::Move($newPath, $livePath)
            }
            $swapped++
            if ($SimulateProcessKillAt -gt 0 -and $swapped -eq $SimulateProcessKillAt) {
                # Hard kill: no catch, no finally, no rollback. Recovery must be
                # able to repair the journal on the next publish.
                [Environment]::Exit(97)
            }
            if ($SimulateFailureAt -gt 0 -and $swapped -eq $SimulateFailureAt) {
                throw "Simulated root deployment interruption after $swapped file swap(s)."
            }
        }
        foreach ($it in $Items) {
            $livePath = Join-Path $RepoRoot $it.Name
            if ((Get-BzmagSha256 $livePath) -ne [string]$it.Sha256) {
                throw "Post-publish verification failed for $($it.Name)."
            }
        }
    } catch {
        $publishErr = $_
        foreach ($it in $Items) {
            $livePath = Join-Path $RepoRoot $it.Name
            $bakPath = Join-Path $RepoRoot ($it.Name + '.bak')
            try {
                $liveHash = Get-BzmagSha256 $livePath
                if ($prior[$it.Name].Existed) {
                    if ($liveHash -ne $prior[$it.Name].Hash -and (Test-Path -LiteralPath $bakPath -PathType Leaf)) {
                        [IO.File]::Replace($bakPath, $livePath, [NullString]::Value)
                    }
                } elseif ($liveHash -and $liveHash -eq [string]$it.Sha256) {
                    Remove-Item -LiteralPath $livePath -Force -ErrorAction SilentlyContinue
                }
            } catch {
                Write-Warning ("Rollback could not restore {0}: {1}. Journal kept for Repair-BzmagRootPublication." -f $it.Name, $_.Exception.Message)
            }
        }
        if (-not (Test-Path -LiteralPath $journalPath -PathType Leaf)) { throw $publishErr }
        $states = @(Get-BzmagRootPublicationState $RepoRoot ($journal | ConvertTo-Json -Depth 6 | ConvertFrom-Json))
        $remaining = @($states | Where-Object { -not $_.IsOld })
        if ($remaining.Count -eq 0) {
            Remove-BzmagPublicationScratch $RepoRoot $states
            Remove-Item -LiteralPath $journalPath -Force -ErrorAction SilentlyContinue
        } else {
            Write-Warning 'Publication did not fully roll back; leaving the journal so Repair-BzmagRootPublication can finish or fail closed.'
        }
        throw $publishErr
    }
    Remove-BzmagPublicationScratch $RepoRoot @($Items | ForEach-Object { [pscustomobject]@{ Name = [string]$_.Name } })
    Remove-Item -LiteralPath $journalPath -Force -ErrorAction SilentlyContinue
    return [pscustomobject]@{ Published = $true; BuildRevision = $BuildRevision; Reason = 'published' }
}

# Complete publication-graph verification for an already published tree.
# Returns a list of problems; empty means the root manifest, pointer, referenced
# release directory, its manifest and every referenced byte agree.
function Test-BzmagPublicationGraph([string] $RepoRoot) {
    $problems = [System.Collections.Generic.List[string]]::new()
    $repo = [IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
    $rootMan = Join-Path $repo 'BZ_MAP_MAG.manifest.json'
    $rootRel = Join-Path $repo 'BZ_MAP_MAG.release.json'
    foreach ($required in @('BZ_MAP_MAG.pck', 'BZ_MAP_MAG.exe', 'BZ_MAP_MAG.manifest.json', 'BZ_MAP_MAG.release.json')) {
        if (-not (Test-Path -LiteralPath (Join-Path $repo $required) -PathType Leaf)) { $problems.Add("missing root $required") }
    }
    if ($problems.Count -gt 0) { return $problems }
    try { $man = Get-Content -LiteralPath $rootMan -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { $problems.Add("root manifest is not readable JSON: $($_.Exception.Message)"); return $problems }
    try { $rel = Get-Content -LiteralPath $rootRel -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { $problems.Add("root release pointer is not readable JSON: $($_.Exception.Message)"); return $problems }
    if ($man.schema -notin @('bzmag.build-manifest/3', 'bzmag.build-manifest/4', 'bzmag.build-manifest/5')) { $problems.Add("unexpected manifest schema $($man.schema)") }
    if ($rel.schema -notin @('bzmag.release-pointer/1', 'bzmag.release-pointer/2')) { $problems.Add("unexpected release pointer schema $($rel.schema)") }
    # Mandatory identity fields. Current schemas are held to their full contract:
    # an absent or empty field is a problem, never a silently skipped comparison.
    # Older schemas keep only the narrow set they actually wrote, and that rule is
    # defined here rather than by weakening the current validation.
    $manSchema = [string]$man.schema
    $relSchema = [string]$rel.schema
    $hashFields = @('sourceDigest', 'artifactDigest', 'helpersDigest', 'pckSha256', 'exeSha256')
    $manifestRequired = switch ($manSchema) {
        'bzmag.build-manifest/5' { @('buildRevision', 'publicationId', 'sourceRevision', 'sourceDigest', 'artifactDigest', 'helpersDigest', 'pckSha256', 'exeSha256') }
        'bzmag.build-manifest/4' { @('buildRevision', 'sourceDigest', 'helpersDigest', 'pckSha256', 'exeSha256') }
        default { @('buildRevision', 'sourceDigest', 'pckSha256', 'exeSha256') }
    }
    foreach ($field in $manifestRequired) {
        $prop = $man.PSObject.Properties[$field]
        if (-not $prop) { $problems.Add("manifest is missing the mandatory field $field for schema $manSchema"); continue }
        if (-not ($prop.Value -is [string]) -or [string]::IsNullOrWhiteSpace([string]$prop.Value)) {
            $problems.Add("manifest field $field must be a non-empty string")
            continue
        }
        if ($field -in $hashFields -and [string]$prop.Value -notmatch '^[0-9a-f]{64}$') {
            $problems.Add("manifest field $field is not a lowercase SHA-256")
        }
    }
    if ($manSchema -eq 'bzmag.build-manifest/5') {
        $helpersProp = $man.PSObject.Properties['helpers']
        if (-not $helpersProp -or -not $helpersProp.Value) {
            $problems.Add('manifest is missing the mandatory helpers map')
        } else {
            $helperProps = @($helpersProp.Value.PSObject.Properties)
            if ($helperProps.Count -eq 0) { $problems.Add('manifest helpers map is empty') }
            foreach ($helper in $helperProps) {
                if ([string]$helper.Value -notmatch '^[0-9a-f]{64}$') { $problems.Add("manifest helper $($helper.Name) is not a lowercase SHA-256") }
            }
        }
        $envProp = $man.PSObject.Properties['buildEnvironment']
        if (-not $envProp -or -not $envProp.Value) {
            $problems.Add('manifest is missing the mandatory buildEnvironment identity')
        } else {
            foreach ($envField in @('godotVersion', 'godotExecutableSha256', 'exportTemplateSha256', 'importDigest', 'powershellVersion', 'osVersion')) {
                $envValue = $envProp.Value.PSObject.Properties[$envField]
                if (-not $envValue -or [string]::IsNullOrWhiteSpace([string]$envValue.Value)) {
                    $problems.Add("manifest buildEnvironment is missing $envField")
                }
            }
        }
        if ([string]$man.publicationId -ne [string]$man.buildRevision) {
            $problems.Add('manifest publicationId does not match buildRevision')
        }
    }
    $pointerRequired = if ($relSchema -eq 'bzmag.release-pointer/2') {
        @('buildRevision', 'publicationId', 'releaseDir', 'artifactDigest', 'pckSha256', 'exeSha256', 'sourceRevision', 'sourceDigest', 'helpersDigest', 'manifestSha256')
    } else {
        @('buildRevision', 'releaseDir', 'pckSha256', 'exeSha256')
    }
    foreach ($field in $pointerRequired) {
        $prop = $rel.PSObject.Properties[$field]
        if (-not $prop) { $problems.Add("release pointer is missing the mandatory field $field for schema $relSchema"); continue }
        if (-not ($prop.Value -is [string]) -or [string]::IsNullOrWhiteSpace([string]$prop.Value)) {
            $problems.Add("release pointer field $field must be a non-empty string")
            continue
        }
        if ($field -in ($hashFields + @('manifestSha256')) -and [string]$prop.Value -notmatch '^[0-9a-f]{64}$') {
            $problems.Add("release pointer field $field is not a lowercase SHA-256")
        }
    }
    if ([string]$rel.buildRevision -ne [string]$man.buildRevision) { $problems.Add('release pointer buildRevision does not match the root manifest') }
    # Shared identity fields are compared unconditionally for the current pointer
    # schema; the mandatory-field pass above already failed a missing one.
    foreach ($field in @('pckSha256', 'exeSha256', 'sourceDigest', 'helpersDigest')) {
        if ($relSchema -eq 'bzmag.release-pointer/2' -or $rel.PSObject.Properties.Name -contains $field) {
            if ([string]$rel.$field -ne [string]$man.$field) {
                $problems.Add("release pointer $field does not match the root manifest")
            }
        }
    }
    if ($relSchema -eq 'bzmag.release-pointer/2') {
        if ([string]$rel.publicationId -ne [string]$man.publicationId) {
            $problems.Add('release pointer publicationId does not match the root manifest')
        }
        if ([string]$rel.sourceRevision -ne [string]$man.sourceRevision) {
            $problems.Add('release pointer sourceRevision does not match the root manifest')
        }
    }
    $livePck = Get-BzmagSha256 (Join-Path $repo 'BZ_MAP_MAG.pck')
    $liveExe = Get-BzmagSha256 (Join-Path $repo 'BZ_MAP_MAG.exe')
    if ([string]$man.pckSha256 -ne $livePck) { $problems.Add("root PCK hash $livePck != manifest $($man.pckSha256)") }
    if ([string]$man.exeSha256 -ne $liveExe) { $problems.Add("root EXE hash $liveExe != manifest $($man.exeSha256)") }
    if ($man.PSObject.Properties.Name -contains 'artifactDigest' -and $man.artifactDigest) {
        $computed = Get-BzmagArtifactDigest ([string]$man.pckSha256) ([string]$man.exeSha256) ([string]$man.helpersDigest)
        if ([string]$man.artifactDigest -ne $computed) { $problems.Add('manifest artifactDigest does not match its pck/exe/helpers hashes') }
        if ([string]$rel.artifactDigest -ne [string]$man.artifactDigest) {
            $problems.Add('release pointer artifactDigest does not match the root manifest')
        }
    }
    $releaseDirRel = ([string]$rel.releaseDir).Replace('/', '\')
    if (-not $releaseDirRel) {
        $problems.Add('release pointer has no releaseDir')
    } elseif ($releaseDirRel -notmatch '^build\\releases\\[^\\]+$') {
        $problems.Add("release pointer releaseDir '$($rel.releaseDir)' is not a direct child of build/releases")
    } else {
        try {
            $releaseDir = Resolve-BzmagContainedPath (Join-Path $repo 'build/releases') (Split-Path -Leaf $releaseDirRel)
            if (-not (Test-Path -LiteralPath $releaseDir -PathType Container)) {
                $problems.Add("referenced release directory is missing: $($rel.releaseDir)")
            } else {
                $relMan = Join-Path $releaseDir 'BZ_MAP_MAG.manifest.json'
                if (-not (Test-Path -LiteralPath $relMan -PathType Leaf)) {
                    $problems.Add('referenced release directory has no manifest')
                } else {
                    $rm = Get-Content -LiteralPath $relMan -Raw -Encoding UTF8 | ConvertFrom-Json
                    # The packaged release manifest carries the same current-schema
                    # contract as the root one: every shared identity field must be
                    # present and equal, not merely equal when both happen to exist.
                    # A historical root manifest is held only to the fields that
                    # schema actually wrote.
                    $releaseFields = if ($manSchema -eq 'bzmag.build-manifest/5') {
                        @('buildRevision', 'sourceDigest', 'helpersDigest', 'pckSha256', 'exeSha256')
                    } else {
                        @('buildRevision', 'sourceDigest', 'pckSha256', 'exeSha256')
                    }
                    foreach ($field in $releaseFields) {
                        $rmProp = $rm.PSObject.Properties[$field]
                        if (-not $rmProp -or [string]::IsNullOrWhiteSpace([string]$rmProp.Value)) {
                            $problems.Add("release manifest is missing the mandatory field $field")
                        } elseif ([string]$rm.$field -ne [string]$man.$field) {
                            $problems.Add("release manifest $field does not match the root manifest")
                        }
                    }
                    $rmArtifact = $rm.PSObject.Properties['artifactDigest']
                    if (-not $rmArtifact -or [string]::IsNullOrWhiteSpace([string]$rmArtifact.Value)) {
                        if ($manSchema -eq 'bzmag.build-manifest/5') { $problems.Add('release manifest is missing the mandatory field artifactDigest') }
                    } elseif ([string]$rm.artifactDigest -ne [string]$man.artifactDigest) {
                        $problems.Add('release manifest artifactDigest does not match the root manifest')
                    }
                }
                $relPck = Get-BzmagSha256 (Join-Path $releaseDir 'BZ_MAP_MAG.pck')
                $relExe = Get-BzmagSha256 (Join-Path $releaseDir 'BZ_MAP_MAG.exe')
                if ($relPck -ne [string]$man.pckSha256) { $problems.Add("release PCK hash $relPck != manifest $($man.pckSha256)") }
                if ($relExe -ne [string]$man.exeSha256) { $problems.Add("release EXE hash $relExe != manifest $($man.exeSha256)") }
                if ($man.PSObject.Properties['helpers'] -and $man.helpers) {
                    foreach ($tool in @($man.helpers.PSObject.Properties)) {
                        if (-not $tool.Name.StartsWith('tools/')) { continue }
                        $leaf = Split-Path -Leaf $tool.Name
                        $toolPath = Join-Path (Join-Path $releaseDir 'tools') $leaf
                        if (-not (Test-Path -LiteralPath $toolPath -PathType Leaf)) {
                            $problems.Add("release helper missing: $leaf")
                        } elseif ((Get-BzmagSha256 $toolPath) -ne [string]$tool.Value) {
                            $problems.Add("release helper hash mismatch: $leaf")
                        }
                    }
                }
            }
        } catch {
            $problems.Add("release pointer path invalid: $($_.Exception.Message)")
        }
    }
    return $problems
}
