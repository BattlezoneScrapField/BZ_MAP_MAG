[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Directory,
    [switch] $Json,
    [switch] $Apply,
    [switch] $Confirm
)

$ErrorActionPreference = 'Stop'

# Conservative recovery-storage inventory. Reads the artifacts' own baseline
# manifests and verifies every declared sidecar blob by size and SHA-256. Two
# physically distinct files that claim one digest name are hashed independently:
# a digest name is never accepted as proof of content. The report distinguishes
# declared logical bytes, unique verified content, duplicate verified payloads,
# observed file lengths and material that could not be verified; the last value
# is not an exact allocated-storage measurement.
# Without -Apply this only reports. -Apply -Confirm removes only verified
# unreferenced blobs inside a canonical sidecar folder whose owning artifact
# parsed cleanly; it revalidates ownership, references and physical identity
# immediately before each deletion and never removes artifacts or manual files.

function Test-Sha256([string] $Value) {
    return $Value -cmatch '^[0-9a-f]{64}$'
}

function Get-FileSha256([string] $Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Test-ReparseEntry([string] $Path) {
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    } catch {
        return $false
    }
    return [bool]($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

function Test-BlobDirName([string] $Name) {
    if ([string]::IsNullOrEmpty($Name) -or $Name.Length -gt 96 -or $Name -eq '.' -or $Name -eq '..') { return $false }
    if ($Name -ne [IO.Path]::GetFileName($Name)) { return $false }
    if ($Name.Contains('..') -or $Name.Contains('/') -or $Name.Contains('\') -or $Name.Contains(':')) { return $false }
    return $true
}

# A live owner handle refuses an exclusive open; a released lock folder with a
# readable owner record (or an old ownerless folder) is stale. Mirrors the
# GDScript writer's acquisition probe without deleting anything.
function Test-ActiveWriterLock([string] $ArtifactPath) {
    $lockDir = Join-Path (Split-Path -Parent $ArtifactPath) ('.' + (Split-Path -Leaf $ArtifactPath) + '.lock')
    if (-not (Test-Path -LiteralPath $lockDir)) { return $false }
    if (Test-ReparseEntry $lockDir) { return $true }
    if (-not (Test-Path -LiteralPath $lockDir -PathType Container)) { return $true }
    $ownerPath = Join-Path $lockDir 'owner'
    if (Test-Path -LiteralPath $ownerPath -PathType Leaf) {
        try {
            $stream = [IO.File]::Open($ownerPath, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
            $stream.Close()
            return $false
        } catch {
            return $true
        }
    }
    try {
        $age = ([DateTime]::UtcNow - (Get-Item -LiteralPath $lockDir -Force).LastWriteTimeUtc).TotalSeconds
    } catch {
        return $true
    }
    return $age -lt 5
}

function Get-Int64([object] $Value) {
    if ($null -eq $Value) { return [int64]-1 }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [int16] -or $Value -is [byte]) { return [int64]$Value }
    if ($Value -is [double] -or $Value -is [decimal]) {
        $number = [double]$Value
        if (-not [double]::IsNaN($number) -and -not [double]::IsInfinity($number) -and $number -eq [math]::Floor($number)) {
            return [int64]$number
        }
    }
    return [int64]-1
}

function Test-ContainsPath([string] $Outer, [string] $Inner) {
    $outerFull = [IO.Path]::GetFullPath($Outer).TrimEnd('\')
    $innerFull = [IO.Path]::GetFullPath($Inner).TrimEnd('\')
    if ($outerFull -eq '' -or $innerFull -eq '') { return $false }
    return $innerFull.Equals($outerFull, [StringComparison]::OrdinalIgnoreCase) -or
        $innerFull.StartsWith($outerFull + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Get-Inventory([string] $Root) {
    $root = (Resolve-Path -LiteralPath $Root).Path
    $rootIsReparse = Test-ReparseEntry $root
    $artifacts = @(Get-ChildItem -LiteralPath $root -File -Filter '*.bzmag' -Force | Sort-Object Name)
    $rows = New-Object System.Collections.Generic.List[object]
    $rowsByName = @{}
    $folders = @{}
    $claims = @{}
    $referenced = @{}
    $hashCache = @{}
    $artifactBytes = [int64]0
    $observedBytes = [int64]0
    $unverifiedBytes = [int64]0
    foreach ($file in @(Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction SilentlyContinue)) {
        $observedBytes += [int64]$file.Length
    }

    function Get-ObservedHash([string] $Path, [int64] $Length, [datetime] $Modified) {
        $key = $Path.ToLowerInvariant() + '|' + $Length + '|' + $Modified.Ticks
        if (-not $hashCache.ContainsKey($key)) {
            $hashCache[$key] = Get-FileSha256 $Path
        }
        return $hashCache[$key]
    }

    foreach ($artifact in $artifacts) {
        $artifactBytes += [int64]$artifact.Length
        $row = [ordered]@{
            name = $artifact.Name
            path = $artifact.FullName
            kind = 'manual'
            classification = 'NOT_RECOVERY'
            storage = ''
            sidecar = $false
            members = 0
            logicalBytes = [int64]0
            problems = New-Object System.Collections.Generic.List[string]
            modifiedUtc = $artifact.LastWriteTimeUtc.ToString('o')
            length = [int64]$artifact.Length
        }
        if ($artifact.Name -notlike 'recovery-*.bzmag') {
            $artifactRow = [pscustomobject]$row
            $rows.Add($artifactRow)
            $rowsByName[$artifact.Name] = $artifactRow
            continue
        }
        $row.kind = 'recovery'
        $declared = @{}
        $folder = $null
        try {
            if ($artifact.Length -gt 256MB) { throw 'Artifact exceeds the 256 MiB inventory bound.' }
            if (Test-ReparseEntry $artifact.FullName) { throw 'Artifact is a reparse point.' }
            $record = Get-Content -LiteralPath $artifact.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $baseline = $record.baseline
            if ($null -eq $baseline -or $null -eq $baseline.PSObject.Properties['schema']) {
                throw 'Recovery artifact has no baseline record.'
            }
            $row.classification = [string]$record.recoveryClassification
            if (-not $row.classification) {
                $row.classification = if ($baseline.complete -eq $true) { 'COMPLETE' } else { 'PARTIAL' }
            }
            $row.storage = [string]$baseline.storage
            $members = $baseline.members
            $memberCount = 0
            $logical = [int64]0
            if ($null -ne $members -and $members -is [System.Management.Automation.PSCustomObject]) {
                foreach ($property in @($members.PSObject.Properties)) {
                    $member = $property.Value
                    $digest = [string]$member.sha256
                    $size = Get-Int64 $member.size
                    if (-not (Test-Sha256 $digest) -or $size -lt 0) {
                        $row.problems += "Member $($property.Name) has an invalid digest or size."
                        continue
                    }
                    $memberCount += 1
                    $logical += $size
                    $declared[$digest] = $size
                    $referenced[$digest] = $true
                }
            }
            $row.members = $memberCount
            $row.logicalBytes = $logical
            if ($row.storage -eq 'sidecar') {
                $row.sidecar = $true
                $blobDir = [string]$baseline.blobDir
                if (-not (Test-BlobDirName $blobDir)) {
                    $row.problems += 'Sidecar baseline has an unsafe blob folder name.'
                } else {
                    if ($blobDir -ne $artifact.Name + '.blobs') {
                        $row.problems += 'Sidecar folder does not match the owning artifact name.'
                    }
                    $folder = Join-Path $artifact.DirectoryName $blobDir
                    if (-not (Test-ContainsPath $root $folder) -or (Split-Path -Parent $folder) -ne $artifact.DirectoryName) {
                        $row.problems += 'Sidecar folder escapes the recovery root.'
                        $folder = $null
                    }
                }
                if ($null -ne $folder) {
                    if ($claims.ContainsKey($folder)) {
                        $claims[$folder].Add($artifact.Name)
                    } else {
                        $claims[$folder] = New-Object System.Collections.Generic.List[string]
                        $claims[$folder].Add($artifact.Name)
                    }
                    $known = @{}
                    if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
                        $row.problems += 'Sidecar blob folder is missing.'
                    } elseif (Test-ReparseEntry $folder) {
                        $row.problems += 'Sidecar blob folder is a reparse point.'
                        $folders[$folder] = @{ owner = $artifact.Name; known = $known; safe = $false; row = $artifact }
                    } else {
                        foreach ($digest in $declared.Keys) {
                            $expectedSize = [int64]$declared[$digest]
                            $blobPath = Join-Path $folder $digest
                            if (-not (Test-Path -LiteralPath $blobPath -PathType Leaf)) {
                                $row.problems += "Sidecar blob $digest is missing."
                                continue
                            }
                            $blobItem = Get-Item -LiteralPath $blobPath -Force
                            if ($blobItem.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                                $row.problems += "Sidecar blob $digest is a reparse point."
                                $unverifiedBytes += [int64]$blobItem.Length
                                continue
                            }
                            if ($blobItem.Length -ne $expectedSize) {
                                $row.problems += "Sidecar blob $digest has the wrong size."
                                $unverifiedBytes += [int64]$blobItem.Length
                                continue
                            }
                            $actual = Get-ObservedHash $blobPath $blobItem.Length $blobItem.LastWriteTimeUtc
                            if ($actual -ne $digest) {
                                $row.problems += "Sidecar blob $digest does not hash to its name."
                                $unverifiedBytes += [int64]$blobItem.Length
                                continue
                            }
                            $known[$digest] = $true
                        }
                        $safe = ($row.problems.Count -eq 0 -and $row.classification -like 'COMPLETE*' -and $baseline.complete -eq $true -and -not (Test-ActiveWriterLock $artifact.FullName))
                        $folders[$folder] = @{ owner = $artifact.Name; known = $known; safe = $safe; row = $artifact }
                    }
                }
            }
        } catch {
            $row.problems += $_.Exception.Message
        }
        $artifactRow = [pscustomobject]$row
        $rows.Add($artifactRow)
        $rowsByName[$artifact.Name] = $artifactRow
    }

    # One folder, one canonical owner. A second manifest claiming the same
    # folder (or a junction substituted at the canonical path) makes every
    # unreferenced blob there protected.
    foreach ($folder in @($claims.Keys)) {
        if ($claims[$folder].Count -gt 1) {
            if ($folders.ContainsKey($folder)) { $folders[$folder].safe = $false }
            foreach ($ownerName in $claims[$folder]) {
                if ($rowsByName.ContainsKey($ownerName)) {
                    $rowsByName[$ownerName].problems += 'Multiple artifacts claim this sidecar folder.'
                }
            }
        }
    }
    foreach ($sidecarDir in @(Get-ChildItem -LiteralPath $root -Directory -Filter '*.bzmag.blobs' -Force -ErrorAction SilentlyContinue)) {
        if (-not $folders.ContainsKey($sidecarDir.FullName)) {
            $folders[$sidecarDir.FullName] = @{ owner = ''; known = @{}; safe = $false }
        }
    }

    $orphans = New-Object System.Collections.Generic.List[object]
    $uniqueBlobs = [int64]0
    $duplicateBlobs = [int64]0
    $uniqueSeen = @{}
    foreach ($folder in $folders.Keys) {
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
        if (@(Get-ChildItem -LiteralPath $folder -Directory -Force -ErrorAction SilentlyContinue).Count -gt 0) { continue }
        $info = $folders[$folder]
        foreach ($file in @(Get-ChildItem -LiteralPath $folder -File -Force -ErrorAction SilentlyContinue)) {
            $digest = $file.BaseName.ToLowerInvariant()
            $verified = $false
            if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                $orphans.Add([pscustomobject]@{ folder = $folder; name = $file.Name; bytes = [int64]$file.Length; length = [int64]$file.Length; modifiedUtc = $file.LastWriteTimeUtc.ToString('o'); verified = $false; reason = 'reparse point'; removable = $false })
                $unverifiedBytes += [int64]$file.Length
                continue
            }
            if (-not (Test-Sha256 $digest) -or $file.Name -cne $digest) {
                $orphans.Add([pscustomobject]@{ folder = $folder; name = $file.Name; bytes = [int64]$file.Length; length = [int64]$file.Length; modifiedUtc = $file.LastWriteTimeUtc.ToString('o'); verified = $false; reason = 'not a content-addressed blob name'; removable = $false })
                $unverifiedBytes += [int64]$file.Length
                continue
            }
            $actual = Get-ObservedHash $file.FullName $file.Length $file.LastWriteTimeUtc
            if ($actual -ne $digest) {
                $orphans.Add([pscustomobject]@{ folder = $folder; name = $file.Name; bytes = [int64]$file.Length; length = [int64]$file.Length; modifiedUtc = $file.LastWriteTimeUtc.ToString('o'); verified = $false; reason = 'content does not hash to its name'; removable = $false })
                $unverifiedBytes += [int64]$file.Length
                continue
            }
            $verified = $true
            if (-not $uniqueSeen.ContainsKey($digest)) {
                $uniqueSeen[$digest] = $true
                $uniqueBlobs += [int64]$file.Length
            } else {
                $duplicateBlobs += [int64]$file.Length
            }
            if (-not $referenced.ContainsKey($digest)) {
                $orphans.Add([pscustomobject]@{ folder = $folder; name = $file.Name; bytes = [int64]$file.Length; length = [int64]$file.Length; modifiedUtc = $file.LastWriteTimeUtc.ToString('o'); verified = $true; reason = 'unreferenced by every parsed artifact'; removable = [bool]$info.safe })
            }
        }
    }

    $logicalTotal = [int64]0
    foreach ($row in $rows) { $logicalTotal += [int64]$row.logicalBytes }
    return [pscustomobject]@{
        root = $root
        rootReparse = $rootIsReparse
        artifacts = $rows.ToArray()
        folders = $folders
        orphans = $orphans.ToArray()
        logicalBytes = $logicalTotal
        artifactBytes = $artifactBytes
        observedBytes = $observedBytes
        uniqueBlobBytes = $uniqueBlobs
        duplicateBlobBytes = $duplicateBlobs
        unverifiedBytes = $unverifiedBytes
    }
}

function Get-ReferencedDigests([string] $Root) {
    $referenced = @{}
    foreach ($artifact in @(Get-ChildItem -LiteralPath $Root -File -Filter 'recovery-*.bzmag' -Force -ErrorAction SilentlyContinue)) {
        try {
            # The destructive path must not materialize or follow an artifact it
            # would refuse elsewhere: bound the file and refuse reparse entries
            # before reading, exactly like the inventory's first pass.
            if ($artifact.Length -gt 256MB) { continue }
            if (Test-ReparseEntry $artifact.FullName) { continue }
            $record = Get-Content -LiteralPath $artifact.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $members = $record.baseline.members
            if ($null -eq $members -or $members -isnot [System.Management.Automation.PSCustomObject]) { continue }
            foreach ($property in @($members.PSObject.Properties)) {
                $digest = [string]$property.Value.sha256
                if (Test-Sha256 $digest) { $referenced[$digest] = $true }
            }
        } catch {
            continue
        }
    }
    return $referenced
}

$root = (Resolve-Path -LiteralPath $Directory).Path
if (-not (Test-Path -LiteralPath $root -PathType Container)) {
    throw "Recovery storage directory not found: $Directory"
}

$inventory = Get-Inventory $root
$errors = New-Object System.Collections.Generic.List[string]
$removed = 0
$removedBytes = [int64]0
if ($Apply) {
    if (-not $Confirm) {
        throw 'Recovery orphan cleanup is destructive; rerun with -Apply -Confirm after reviewing the inventory.'
    }
    if ($inventory.rootReparse) {
        throw 'The recovery storage root is a reparse point; refusing destructive cleanup.'
    }
    # Revalidate everything from scratch: a manifest may have been replaced and
    # may now reference a blob the earlier plan considered unreferenced.
    $fresh = Get-Inventory $root
    # Deterministic test hook: production never sets these variables. It
    # suspends between the fresh inventory and the first deletion so a witness
    # can replace an observed blob in that exact window.
    $barrierReady = [Environment]::GetEnvironmentVariable('BZMAG_RECOVERY_TEST_STORAGE_PLAN_READY')
    if ($barrierReady) {
        [IO.File]::WriteAllText($barrierReady, 'PLAN', [Text.Encoding]::UTF8)
        $barrierGo = [Environment]::GetEnvironmentVariable('BZMAG_RECOVERY_TEST_STORAGE_PLAN_GO')
        if ($barrierGo) {
            $deadline = [DateTime]::UtcNow.AddSeconds(30)
            while (-not (Test-Path -LiteralPath $barrierGo) -and [DateTime]::UtcNow -lt $deadline) {
                Start-Sleep -Milliseconds 25
            }
        }
    }
    $removable = @($fresh.orphans | Where-Object { $_.removable })
    foreach ($orphan in $removable) {
        $path = Join-Path $orphan.folder $orphan.name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $item = Get-Item -LiteralPath $path -Force
        if (Test-ReparseEntry $item.FullName) {
            $errors.Add($orphan.name + ': reparse point refused')
            continue
        }
        if ($item.Length -ne $orphan.length -or $item.LastWriteTimeUtc.ToString('o') -cne $orphan.modifiedUtc) {
            $errors.Add($orphan.name + ': changed after inventory')
            continue
        }
        if (-not (Test-ContainsPath $fresh.root $item.FullName)) {
            $errors.Add($orphan.name + ': outside the recovery root')
            continue
        }
        $currentlyReferenced = Get-ReferencedDigests $root
        if ($currentlyReferenced.ContainsKey($item.BaseName.ToLowerInvariant())) {
            $errors.Add($orphan.name + ': now referenced by a manifest')
            continue
        }
        $again = Get-FileSha256 $item.FullName
        if ($again -ne $item.BaseName.ToLowerInvariant()) {
            $errors.Add($orphan.name + ': content no longer matches its name')
            continue
        }
        try {
            Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
            $removed += 1
            $removedBytes += [int64]$item.Length
        } catch {
            $errors.Add($orphan.name + ': ' + $_.Exception.Message)
        }
    }
    $summary = [ordered]@{
        schema = 'bzmag.recovery-storage-inventory/1'
        root = $fresh.root
        applied = $true
        artifacts = $fresh.artifacts
        logicalBytes = $fresh.logicalBytes
        artifactBytes = $fresh.artifactBytes
        observedBytes = $fresh.observedBytes
        uniqueBlobBytes = $fresh.uniqueBlobBytes
        duplicateBlobBytes = $fresh.duplicateBlobBytes
        unverifiedBytes = $fresh.unverifiedBytes
        orphans = $fresh.orphans
        removed = $removed
        removedBytes = $removedBytes
        errors = $errors.ToArray()
    }
} else {
    $removableBytes = [int64]0
    foreach ($orphan in @($inventory.orphans | Where-Object { $_.removable })) { $removableBytes += [int64]$orphan.bytes }
    $summary = [ordered]@{
        schema = 'bzmag.recovery-storage-inventory/1'
        root = $inventory.root
        applied = $false
        artifacts = $inventory.artifacts
        logicalBytes = $inventory.logicalBytes
        artifactBytes = $inventory.artifactBytes
        observedBytes = $inventory.observedBytes
        uniqueBlobBytes = $inventory.uniqueBlobBytes
        duplicateBlobBytes = $inventory.duplicateBlobBytes
        unverifiedBytes = $inventory.unverifiedBytes
        orphans = $inventory.orphans
        removableBytes = $removableBytes
    }
}

if ($Json) {
    $summary | ConvertTo-Json -Depth 6 -Compress
} else {
    "Recovery storage: $($summary.root)"
    "Artifacts: $($summary.artifacts.Count)  declared=$($summary.logicalBytes) B  artifactFiles=$($summary.artifactBytes) B  observedFiles=$($summary.observedBytes) B"
    "Verified blobs: unique=$($summary.uniqueBlobBytes) B  duplicates=$($summary.duplicateBlobBytes) B  unverified=$($summary.unverifiedBytes) B"
    "Orphans: $(@($summary.orphans).Count)"
    foreach ($row in $summary.artifacts) {
        $state = if ($row.problems.Count -gt 0) { 'ISSUES' } else { $row.classification }
        "  $($row.name)  $state  members=$($row.members) logical=$($row.logicalBytes)"
        foreach ($problem in $row.problems) { "    ! $problem" }
    }
    foreach ($orphan in $summary.orphans) {
        $flag = if ($orphan.removable) { 'orphan' } else { 'protected' }
        "  $flag $($orphan.name) $($orphan.bytes) B  $($orphan.reason)"
    }
    if ($Apply) {
        "Removed: $removed ($removedBytes B)"
        foreach ($errorLine in $summary.errors) { "    ! $errorLine" }
    } elseif (@($summary.orphans | Where-Object { $_.removable }).Count -gt 0) {
        "Dry run. Review, then rerun with -Apply -Confirm to remove unreferenced blobs."
    }
}
