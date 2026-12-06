[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Directory,
    [switch] $Json,
    [switch] $Apply,
    [switch] $Confirm
)

$ErrorActionPreference = 'Stop'

# Conservative recovery-storage inventory. Reads the artifacts' own baseline
# manifests, verifies every declared sidecar blob by size and SHA-256, measures
# logical/unique/duplicate bytes, and reports blobs no artifact references.
# Without -Apply this only reports. -Apply -Confirm removes only unreferenced
# blobs inside a sidecar folder whose owning artifact parsed cleanly; it never
# removes an artifact, a manual project, a referenced blob, an unreadable
# folder or an uncertain entry.

$root = (Resolve-Path -LiteralPath $Directory).Path
if (-not (Test-Path -LiteralPath $root -PathType Container)) {
    throw "Recovery storage directory not found: $Directory"
}

function Test-Sha256([string] $Value) {
    return $Value -match '^[0-9a-fA-F]{64}$'
}

$artifacts = @(Get-ChildItem -LiteralPath $root -File -Filter '*.bzmag' | Sort-Object Name)
$rows = [System.Collections.Generic.List[object]]::new()
$folders = @{}
$referenced = @{}
$hashCache = @{}

foreach ($artifact in $artifacts) {
    $row = [ordered]@{
        name = $artifact.Name
        kind = 'manual'
        classification = 'NOT_RECOVERY'
        storage = ''
        sidecar = $false
        members = 0
        logicalBytes = 0
        problems = @()
        modifiedUtc = $artifact.LastWriteTimeUtc.ToString('o')
    }
    if ($artifact.Name -notlike 'recovery-*.bzmag') {
        $rows.Add([pscustomobject]$row)
        continue
    }
    $row.kind = 'recovery'
    try {
        if ($artifact.Length -gt 256MB) { throw 'Artifact exceeds the 256 MiB inventory bound.' }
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
        $logical = 0L
        $declared = @{}
        if ($null -ne $members) {
            foreach ($prop in $members.PSObject.Properties) {
                $member = $prop.Value
                $digest = [string]$member.sha256
                $size = 0
                try { $size = [int64]$member.size } catch { $size = -1 }
                if (-not (Test-Sha256 $digest) -or $size -lt 0) {
                    $row.problems += "Member $($prop.Name) has an invalid digest or size."
                    continue
                }
                $memberCount += 1
                $logical += $size
                $declared[$digest.ToLowerInvariant()] = $size
                $referenced[$digest.ToLowerInvariant()] = $true
            }
        }
        $row.members = $memberCount
        $row.logicalBytes = $logical
        if ($row.storage -eq 'sidecar') {
            $row.sidecar = $true
            $blobDir = [string]$baseline.blobDir
            if (-not $blobDir -or $blobDir -ne [IO.Path]::GetFileName($blobDir) -or $blobDir -in '.', '..') {
                $row.problems += 'Sidecar baseline has an unsafe blob folder name.'
            } else {
                $folder = Join-Path $artifact.DirectoryName $blobDir
                $known = @{}
                if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
                    $row.problems += 'Sidecar blob folder is missing.'
                } else {
                    foreach ($digest in $declared.Keys) {
                        $expectedSize = [int64]$declared[$digest]
                        $file = Join-Path $folder $digest
                        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
                            $row.problems += "Sidecar blob $digest is missing."
                            continue
                        }
                        $item = Get-Item -LiteralPath $file
                        if ($item.Length -ne $expectedSize) {
                            $row.problems += "Sidecar blob $digest has the wrong size."
                            continue
                        }
                        if (-not $hashCache.ContainsKey($digest)) {
                            $hashCache[$digest] = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
                        }
                        if ($hashCache[$digest] -ne $digest) {
                            $row.problems += "Sidecar blob $digest does not hash to its name."
                            continue
                        }
                        $known[$digest] = $true
                    }
                    $folders[$folder] = @{
                        owner = $artifact.Name
                        known = $known
                        safe = ($row.problems.Count -eq 0 -and $row.classification -like 'COMPLETE*')
                    }
                }
            }
        }
    } catch {
        $row.problems += $_.Exception.Message
    }
    $rows.Add([pscustomobject]$row)
}

# A sidecar folder with no parsed owning artifact is still physical storage, but
# it has no trustworthy manifest. Report its blobs as protected, never removable.
foreach ($sidecarDir in @(Get-ChildItem -LiteralPath $root -Directory -Filter '*.bzmag.blobs' -ErrorAction SilentlyContinue)) {
    if (-not $folders.ContainsKey($sidecarDir.FullName)) {
        $folders[$sidecarDir.FullName] = @{ owner = ''; known = @{}; safe = $false }
    }
}

$orphans = [System.Collections.Generic.List[object]]::new()
$uniqueBlobs = 0L
$uniqueSeen = @{}
$duplicateBlobs = 0L
foreach ($folder in $folders.Keys) {
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
    if (@(Get-ChildItem -LiteralPath $folder -Directory -ErrorAction SilentlyContinue).Count -gt 0) { continue }
    $info = $folders[$folder]
    foreach ($file in @(Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue)) {
        $digest = $file.BaseName.ToLowerInvariant()
        if (-not (Test-Sha256 $digest) -or $file.Name -ne $digest) {
            $orphans.Add([pscustomobject]@{ folder = $folder; name = $file.Name; bytes = $file.Length; reason = 'not a content-addressed blob name'; removable = $false })
            continue
        }
        if (-not $uniqueSeen.ContainsKey($digest)) {
            $uniqueSeen[$digest] = $true
            $uniqueBlobs += $file.Length
        } else {
            $duplicateBlobs += $file.Length
        }
        if (-not $referenced.ContainsKey($digest)) {
            $orphans.Add([pscustomobject]@{ folder = $folder; name = $file.Name; bytes = $file.Length; reason = 'unreferenced by every parsed artifact'; removable = [bool]$info.safe })
        }
    }
}

$logicalTotal = 0L
foreach ($row in $rows) { $logicalTotal += [int64]$row.logicalBytes }
$removable = @($orphans | Where-Object { $_.removable })
$removableBytes = 0L
foreach ($o in $removable) { $removableBytes += [int64]$o.bytes }

if ($Apply) {
    if (-not $Confirm) {
        throw 'Recovery orphan cleanup is destructive; rerun with -Apply -Confirm after reviewing the inventory.'
    }
    $removed = 0
    $removedBytes = 0L
    foreach ($o in $removable) {
        $path = Join-Path $o.folder $o.name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $item = Get-Item -LiteralPath $path
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        Remove-Item -LiteralPath $path -Force
        $removed += 1
        $removedBytes += [int64]$o.bytes
    }
    $summary = [ordered]@{
        schema = 'bzmag.recovery-storage-inventory/1'
        root = $root
        applied = $true
        artifacts = $rows
        logicalBytes = $logicalTotal
        uniqueBlobBytes = $uniqueBlobs
        duplicateBlobBytes = $duplicateBlobs
        orphans = $orphans
        removed = $removed
        removedBytes = $removedBytes
    }
} else {
    $summary = [ordered]@{
        schema = 'bzmag.recovery-storage-inventory/1'
        root = $root
        applied = $false
        artifacts = $rows
        logicalBytes = $logicalTotal
        uniqueBlobBytes = $uniqueBlobs
        duplicateBlobBytes = $duplicateBlobs
        orphans = $orphans
        removableBytes = $removableBytes
    }
}

if ($Json) {
    $summary | ConvertTo-Json -Depth 6 -Compress
} else {
    "Recovery storage: $root"
    "Artifacts: $($rows.Count)  logical=$($logicalTotal) B  uniqueBlobs=$($uniqueBlobs) B  duplicates=$($duplicateBlobs) B"
    "Orphans: $($orphans.Count)  removable=$($removable.Count) ($($removableBytes) B)"
    foreach ($row in $rows) {
        $state = if ($row.problems.Count -gt 0) { 'ISSUES' } else { $row.classification }
        "  $($row.name)  $state  members=$($row.members) logical=$($row.logicalBytes)"
        foreach ($problem in $row.problems) { "    ! $problem" }
    }
    foreach ($o in $orphans) {
        $flag = if ($o.removable) { 'orphan' } else { 'protected' }
        "  $flag $($o.name) $($o.bytes) B  $($o.reason)"
    }
    if (-not $Apply -and $removable.Count -gt 0) {
        "Dry run. Review, then rerun with -Apply -Confirm to remove unreferenced blobs."
    }
}
