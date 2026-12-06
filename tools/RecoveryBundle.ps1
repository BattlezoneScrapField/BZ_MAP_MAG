[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidateSet('Export', 'Prune')] [string] $Action,
    [string] $Artifact,
    [string] $Destination,
    [string] $Directory,
    [int] $Keep = 3,
    [switch] $Apply,
    [switch] $Confirm,
    [switch] $Json
)

$ErrorActionPreference = 'Stop'

function Get-Sha256([string] $Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Test-Sha256([string] $Value) {
    return $Value -match '^[0-9a-fA-F]{64}$'
}

function Read-RecoveryRecord([string] $Path) {
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $record = $raw | ConvertFrom-Json
    if ($null -eq $record -or $null -eq $record.baseline) { throw "Not a recovery artifact: $Path" }
    return $record
}

function Get-DeclaredBlobs([object] $Record) {
    $result = @{}
    if ($null -eq $Record.baseline.members) { return $result }
    foreach ($prop in $Record.baseline.members.PSObject.Properties) {
        $digest = [string]$prop.Value.sha256
        if (-not (Test-Sha256 $digest)) { throw "Artifact member $($prop.Name) has an invalid digest." }
        $result[$digest.ToLowerInvariant()] = [int64]$prop.Value.size
    }
    return $result
}

function Export-Bundle {
    if (-not $Artifact -or -not $Destination) { throw 'Export needs -Artifact and -Destination.' }
    $artifactPath = (Resolve-Path -LiteralPath $Artifact).Path
    if (Test-Path -LiteralPath $Destination) {
        if (@(Get-ChildItem -LiteralPath $Destination -Force -ErrorAction SilentlyContinue).Count -gt 0) {
            throw "Destination is not empty: $Destination"
        }
    } else {
        $null = [IO.Directory]::CreateDirectory($Destination)
    }
    $record = Read-RecoveryRecord $artifactPath
    $classification = [string]$record.recoveryClassification
    if (-not $classification.StartsWith('COMPLETE')) {
        throw "Only a COMPLETE recovery can be bundled; artifact is '$classification'."
    }
    if ([string]$record.baseline.storage -ne 'sidecar') {
        # An embedded baseline is already one portable artifact.
        $targetArtifact = Join-Path $Destination (Split-Path -Leaf $artifactPath)
        Copy-Item -LiteralPath $artifactPath -Destination $targetArtifact
        $manifest = [ordered]@{
            schema = 'bzmag.recovery-bundle/1'
            artifact = Split-Path -Leaf $artifactPath
            artifactSha256 = Get-Sha256 $artifactPath
            storage = 'embedded'
            blobs = @()
        }
        [IO.File]::WriteAllText((Join-Path $Destination 'bundle.json'), ($manifest | ConvertTo-Json -Depth 6), [Text.Encoding]::UTF8)
        return $manifest
    }
    $blobDirName = [string]$record.baseline.blobDir
    if (-not $blobDirName -or $blobDirName -ne [IO.Path]::GetFileName($blobDirName) -or $blobDirName -in '.', '..') {
        throw 'The artifact has an unsafe sidecar folder name.'
    }
    $sourceBlobDir = Join-Path (Split-Path -Parent $artifactPath) $blobDirName
    if (-not (Test-Path -LiteralPath $sourceBlobDir -PathType Container)) {
        throw "Sidecar blob folder is missing: $sourceBlobDir"
    }
    $declared = Get-DeclaredBlobs $record
    $blobs = @()
    foreach ($digest in $declared.Keys) {
        $blob = Join-Path $sourceBlobDir $digest
        if (-not (Test-Path -LiteralPath $blob -PathType Leaf)) { throw "Declared blob is missing: $digest" }
        if ((Get-Item -LiteralPath $blob).Length -ne $declared[$digest]) { throw "Declared blob has the wrong size: $digest" }
        if ((Get-Sha256 $blob) -ne $digest) { throw "Declared blob does not hash to its name: $digest" }
        $blobs += [ordered]@{ sha256 = $digest; size = $declared[$digest] }
    }
    $targetArtifact = Join-Path $Destination (Split-Path -Leaf $artifactPath)
    $targetBlobDir = Join-Path $Destination $blobDirName
    $null = [IO.Directory]::CreateDirectory($targetBlobDir)
    Copy-Item -LiteralPath $artifactPath -Destination $targetArtifact
    foreach ($blob in $blobs) {
        Copy-Item -LiteralPath (Join-Path $sourceBlobDir $blob.sha256) -Destination (Join-Path $targetBlobDir $blob.sha256)
    }
    $manifest = [ordered]@{
        schema = 'bzmag.recovery-bundle/1'
        artifact = Split-Path -Leaf $artifactPath
        artifactSha256 = Get-Sha256 $targetArtifact
        storage = 'sidecar'
        blobDir = $blobDirName
        blobs = $blobs
    }
    [IO.File]::WriteAllText((Join-Path $Destination 'bundle.json'), ($manifest | ConvertTo-Json -Depth 6), [Text.Encoding]::UTF8)
    return $manifest
}

function Prune-Artifacts {
    if (-not $Directory) { throw 'Prune needs -Directory.' }
    if ($Keep -lt 1) { throw '-Keep must be at least 1; the latest recovery is never pruned.' }
    $root = (Resolve-Path -LiteralPath $Directory).Path
    $artifacts = @(Get-ChildItem -LiteralPath $root -File -Filter 'recovery-*.bzmag' | Sort-Object LastWriteTimeUtc -Descending)
    $rows = @()
    $grouped = @{}
    foreach ($artifact in $artifacts) {
        $row = [ordered]@{ name = $artifact.Name; source = ''; classification = 'FAILED'; protected = $false; reason = ''; path = $artifact.FullName }
        try {
            $record = Read-RecoveryRecord $artifact.FullName
            $row.source = [string]$record.source
            $row.classification = [string]$record.recoveryClassification
            if (-not $row.classification) { $row.classification = if ($record.baseline.complete -eq $true) { 'COMPLETE' } else { 'PARTIAL' } }
        } catch {
            $row.reason = 'Unreadable artifact is preserved.'
        }
        if (Test-Path -LiteralPath ($artifact.FullName + '.retain')) {
            $row.protected = $true
            $row.reason = 'Explicitly retained by a .retain marker.'
        } elseif (-not $row.classification.StartsWith('COMPLETE')) {
            $row.protected = $true
            $row.reason = 'Not a complete recovery; preserve for inspection.'
        }
        if (-not $grouped.ContainsKey($row.source)) { $grouped[$row.source] = @() }
        $grouped[$row.source] += $row
        $rows += $row
    }
    foreach ($source in $grouped.Keys) {
        $ordered = @($grouped[$source] | Sort-Object { (Get-Item -LiteralPath $_.path).LastWriteTimeUtc } -Descending)
        for ($i = 0; $i -lt $ordered.Count; $i++) {
            if ($i -lt $Keep) {
                if (-not $ordered[$i].protected) { $ordered[$i].protected = $true; $ordered[$i].reason = "Newest $Keep complete recovery for this source." }
            }
        }
    }
    $candidates = @($rows | Where-Object { -not $_.protected })
    $removed = @()
    if ($Apply) {
        if (-not $Confirm) { throw 'Prune is destructive; rerun with -Apply -Confirm after reviewing the plan.' }
        foreach ($candidate in $candidates) {
            $blobDir = $candidate.path + '.blobs'
            Remove-Item -LiteralPath $candidate.path -Force
            if (Test-Path -LiteralPath $blobDir -PathType Container) {
                # Remove only blobs no remaining artifact declares. The inventory
                # tool owns unreferenced-blob cleanup; here we leave the folder
                # unless it is empty, so a surviving artifact never loses bytes.
                if (@(Get-ChildItem -LiteralPath $blobDir -Force -ErrorAction SilentlyContinue).Count -eq 0) {
                    Remove-Item -LiteralPath $blobDir -Force
                }
            }
            $removed += $candidate.name
        }
    }
    return [ordered]@{
        schema = 'bzmag.recovery-retention/1'
        root = $root
        keep = $Keep
        applied = [bool]$Apply
        artifacts = $rows
        candidates = $candidates
        removed = $removed
    }
}

$result = if ($Action -eq 'Export') { Export-Bundle } else { Prune-Artifacts }
if ($Json) { $result | ConvertTo-Json -Depth 8 -Compress } else { $result | ConvertTo-Json -Depth 8 }
