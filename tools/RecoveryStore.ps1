[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidateSet('Add', 'Verify', 'List', 'Retain', 'GcPlan', 'GcApply', 'Export', 'Import', 'MigratePlan', 'Migrate')] [string] $Action,
    [Parameter(Mandatory)] [string] $Store,
    [string] $Artifact,
    [string] $Source,
    [string] $Destination,
    [string] $Bundle,
    [string] $CanonicalValidator,
    [int] $CanonicalTimeoutMs = 120000,
    [int] $Keep = 3,
    [switch] $Apply,
    [switch] $Confirm,
    [switch] $Json
)

$ErrorActionPreference = 'Stop'

# A recovery artifact carries at most a 32 MiB embedded baseline; 64 MiB
# covers its JSON envelope and sidecar metadata without an unbounded read.
$MaxArtifactBytes = [int64](64 * 1024 * 1024)

# One command may validate many artifacts. The validator binary is immutable
# for the duration of that command, so hash it once per invocation; a new
# invocation starts with an empty table and re-hashes a replaced validator.
$script:ValidatorSubjectHashCache = @{}

# Isolated, content-addressed recovery store. It never migrates, prunes or
# modifies an existing user recovery folder; Migrate copies into the store and
# leaves every source byte in place. Add/Import/Migrate require the packaged
# canonical loader, so only a recovery the editor can actually open becomes a
# snapshot. Publication is append-only: verified blobs and the object publish
# before an immutable manifest. Actual destructive garbage collection and live
# migration remain separately controlled; GcPlan is a plan only. GcApply
# (NS16 T-234) is the separately controlled destructive step: it requires
# -Apply -Confirm, refuses unless enumeration is complete, deletes only
# unprotected candidate snapshots and blobs no surviving snapshot references,
# and re-verifies the store afterwards. It must never be pointed at a live
# user recovery folder by automation without explicit operator authority.

function Get-FileSha256([string] $Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-CachedValidatorHash([string] $Path, [string] $Kind) {
    $key = $Kind + '|' + $Path.ToLowerInvariant()
    if (-not $script:ValidatorSubjectHashCache.ContainsKey($key)) {
        $script:ValidatorSubjectHashCache[$key] = Get-FileSha256 $Path
    }
    return $script:ValidatorSubjectHashCache[$key]
}

function Test-Sha256([string] $Value) {
    return $Value -cmatch '^[0-9a-f]{64}$'
}

function Get-Int64OrMinusOne([object] $Value) {
    if ($null -eq $Value) { return [int64]-1 }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [int16] -or $Value -is [byte]) { return [int64]$Value }
    if ($Value -is [double] -or $Value -is [decimal]) {
        $number = [double]$Value
        if (-not [double]::IsNaN($number) -and -not [double]::IsInfinity($number) -and $number -eq [math]::Floor($number)) { return [int64]$number }
    }
    return [int64]-1
}

function Test-LeafName([string] $Name) {
    if ([string]::IsNullOrEmpty($Name) -or $Name -ne [IO.Path]::GetFileName($Name)) { return $false }
    if ($Name.Contains('..') -or $Name.Contains('/') -or $Name.Contains('\') -or $Name.Contains(':')) { return $false }
    if ($Name -ne $Name.TrimEnd('.', ' ')) { return $false }
    $stem = $Name.Split('.')[0].ToUpperInvariant()
    if ($stem -eq 'CON' -or $stem -eq 'PRN' -or $stem -eq 'AUX' -or $stem -eq 'NUL') { return $false }
    if ($stem -match '^(COM|LPT)[1-9]$') { return $false }
    return $true
}

function Test-ReparseEntry([string] $Path) {
    try { $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop } catch { return $false }
    return [bool]($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

function Get-StorePaths([string] $Root) {
    return [ordered]@{
        root = $Root
        objects = Join-Path $Root 'objects'
        blobs = Join-Path $Root 'blobs'
        snapshots = Join-Path $Root 'snapshots'
        retained = Join-Path $Root 'retained'
        staging = Join-Path $Root 'staging'
    }
}

function Test-ReservedComponentName([string] $Name) {
    if (-not (Test-LeafName $Name)) { return $false }
    if ($Name -ne $Name.TrimEnd('.', ' ')) { return $false }
    $stem = $Name.Split('.')[0].ToUpperInvariant()
    if ($stem -eq 'CON' -or $stem -eq 'PRN' -or $stem -eq 'AUX' -or $stem -eq 'NUL') { return $false }
    if ($stem -match '^(COM|LPT)[1-9]$') { return $false }
    return $true
}

# Every component and relevant ancestor must be a real directory reached
# without a reparse substitution. The store refuses an uncertain path instead
# of traversing or deleting through it.
function Assert-StoreContainment([string] $Root) {
    $full = [IO.Path]::GetFullPath($Root)
    $ancestor = Split-Path -Parent $full
    while (-not [string]::IsNullOrEmpty($ancestor)) {
        if (Test-Path -LiteralPath $ancestor) {
            if (-not (Test-Path -LiteralPath $ancestor -PathType Container)) { throw "Store ancestor is not a directory: $ancestor" }
            if (Test-ReparseEntry $ancestor) { throw "Store ancestor is a reparse point: $ancestor" }
        }
        $next = Split-Path -Parent $ancestor
        if ($next -eq $ancestor) { break }
        $ancestor = $next
    }
    $paths = Get-StorePaths $full
    $expected = @('objects', 'blobs', 'snapshots', 'retained', 'staging')
    foreach ($name in $expected) {
        $component = $paths[$name]
        if (-not (Test-Path -LiteralPath $component -PathType Container)) { throw "Store component is missing or not a directory: $name" }
        if (Test-ReparseEntry $component) { throw "Store component is a reparse point: $name" }
    }
    foreach ($entry in @(Get-ChildItem -LiteralPath $full -Force -ErrorAction Stop)) {
        if (-not (Test-ReservedComponentName $entry.Name)) { throw "Store root has an invalid entry name: $($entry.Name)" }
        if ($expected -notcontains $entry.Name) { throw "Store root has an unexpected entry: $($entry.Name)" }
        if (Test-ReparseEntry $entry.FullName) { throw "Store root entry is a reparse point: $($entry.Name)" }
    }
    foreach ($name in @('objects', 'blobs')) {
        foreach ($shard in @(Get-ChildItem -LiteralPath $paths[$name] -Directory -Force -ErrorAction Stop)) {
            if ($shard.Name -cnotmatch '^[0-9a-f]{2}$') { throw "Store $name has an unexpected directory: $($shard.Name)" }
            if (Test-ReparseEntry $shard.FullName) { throw "Store $name shard is a reparse point: $($shard.Name)" }
        }
    }
    foreach ($name in @('snapshots', 'retained', 'staging')) {
        foreach ($entry in @(Get-ChildItem -LiteralPath $paths[$name] -Force -ErrorAction Stop)) {
            if ($entry.PSIsContainer -and (Test-ReparseEntry $entry.FullName)) { throw "Store $name entry is a reparse point: $($entry.Name)" }
        }
    }
}

function Initialize-Store([string] $Root) {
    if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
        return $false
    }
    if (Test-ReparseEntry $Root) { throw 'The store root is a reparse point.' }
    $paths = Get-StorePaths $Root
    foreach ($folder in $paths.objects, $paths.blobs, $paths.snapshots, $paths.retained, $paths.staging) {
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
            $null = [IO.Directory]::CreateDirectory($folder)
        }
    }
    Assert-StoreContainment $Root
    return $true
}

function New-Store([string] $Root) {
    if (-not (Test-Path -LiteralPath $Root)) {
        $null = [IO.Directory]::CreateDirectory($Root)
    }
    if (-not (Test-Path -LiteralPath $Root -PathType Container)) { throw "Store is not a folder: $Root" }
    $null = Initialize-Store $Root
    return (Resolve-Path -LiteralPath $Root).Path
}

function Get-ObjectPath([string] $Root, [string] $Sha) {
    return Join-Path (Join-Path (Join-Path $Root 'objects') $Sha.Substring(0, 2)) $Sha
}

function Get-BlobPath([string] $Root, [string] $Sha) {
    return Join-Path (Join-Path (Join-Path $Root 'blobs') $Sha.Substring(0, 2)) $Sha
}

function Get-SnapshotPath([string] $Root, [string] $Sha) {
    return Join-Path (Join-Path $Root 'snapshots') ($Sha + '.json')
}

function Get-RetainPath([string] $Root, [string] $Sha) {
    return Join-Path (Join-Path $Root 'retained') $Sha
}

function Publish-ImmutableFile([string] $StagePath, [string] $FinalPath, [string] $ExpectedSha, [string] $What) {
    $parent = Split-Path -Parent $FinalPath
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { $null = [IO.Directory]::CreateDirectory($parent) }
    if (Test-Path -LiteralPath $FinalPath -PathType Leaf) {
        if ((Get-FileSha256 $FinalPath) -ne $ExpectedSha) { throw "$What exists with a different hash: $FinalPath" }
        Remove-Item -LiteralPath $StagePath -Force -ErrorAction SilentlyContinue
        return $false
    }
    if (Test-Path -LiteralPath $FinalPath) { throw "$What path is not a file: $FinalPath" }
    try {
        [IO.File]::Move($StagePath, $FinalPath)
    } catch {
        # A concurrent Add may have published the identical immutable bytes
        # between the existence check and this move. Reuse only a matching file.
        if (Test-Path -LiteralPath $FinalPath -PathType Leaf) {
            if ((Get-FileSha256 $FinalPath) -ne $ExpectedSha) { throw "$What exists with a different hash: $FinalPath" }
            Remove-Item -LiteralPath $StagePath -Force -ErrorAction SilentlyContinue
            return $false
        }
        throw
    }
    if ((Get-FileSha256 $FinalPath) -ne $ExpectedSha) { throw "$What publication did not reproduce its bytes: $FinalPath" }
    return $true
}

# Deterministic publication interleaving hook. Production never sets these
# variables; a witness pauses the first blob publication so an independent
# writer can adopt the published payload before this attempt continues.
function Wait-StorePublicationBarrier {
    $ready = [Environment]::GetEnvironmentVariable('BZMAG_RECOVERY_STORE_TEST_PUBLISH_READY')
    if (-not $ready) { return }
    [IO.File]::WriteAllText($ready, 'READY', [Text.Encoding]::UTF8)
    $go = [Environment]::GetEnvironmentVariable('BZMAG_RECOVERY_STORE_TEST_PUBLISH_GO')
    if (-not $go) { return }
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    while (-not (Test-Path -LiteralPath $go) -and [DateTime]::UtcNow -lt $deadline) {
        Start-Sleep -Milliseconds 25
    }
}

# The cache key is the exact validation subject, not pathname metadata: the
# artifact bytes, every sidecar payload the artifact declares, and the canonical
# validator binary itself. A same-length, timestamp-preserving rewrite therefore
# misses, and a replaced validator cannot inherit an older positive verdict.
function Get-CanonicalSubjectKey([string] $Path, [string] $Executable) {
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add((Get-FileSha256 $Path))
    try {
        $record = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($null -ne $record -and $null -ne $record.baseline -and [string]$record.baseline.storage -eq 'sidecar') {
            $blobDir = [string]$record.baseline.blobDir
            if (-not (Test-LeafName $blobDir)) {
                $parts.Add('unsafe-blob-dir')
            } else {
                $artifactDir = Split-Path -Parent $Path
                foreach ($property in @($record.baseline.members.PSObject.Properties)) {
                    $digest = [string]$property.Value.sha256
                    if (-not (Test-Sha256 $digest)) { $parts.Add('invalid-member:' + [string]$property.Name); continue }
                    $blobPath = Join-Path (Join-Path $artifactDir $blobDir) $digest
                    if (Test-Path -LiteralPath $blobPath -PathType Leaf) {
                        $parts.Add($digest + '=' + (Get-FileSha256 $blobPath))
                    } else {
                        $parts.Add($digest + '=missing')
                    }
                }
            }
        }
    } catch {
        $parts.Add('unreadable-metadata')
    }
    $parts.Add('validator=' + (Get-CachedValidatorHash $Executable 'exe'))
    $companion = [IO.Path]::ChangeExtension($Executable, '.pck')
    if (Test-Path -LiteralPath $companion -PathType Leaf) {
        $parts.Add('pck=' + (Get-CachedValidatorHash $companion 'pck'))
    } else {
        $parts.Add('pck=absent')
    }
    return [string]::Join('|', $parts)
}

function Test-CanonicalRecovery([string] $Path) {
    if (-not $CanonicalValidator) { return $null }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Length -gt $MaxArtifactBytes) { throw 'Canonical recovery artifact exceeds the bounded size.' }
    $executable = (Resolve-Path -LiteralPath $CanonicalValidator).Path
    $key = Get-CanonicalSubjectKey $Path $executable
    if ($null -eq $global:BzmagStoreCanonicalCache) { $global:BzmagStoreCanonicalCache = @{} }
    if ($global:BzmagStoreCanonicalCache.ContainsKey($key)) { return $global:BzmagStoreCanonicalCache[$key] }
    $resultPath = [IO.Path]::GetTempFileName()
    try {
        $arguments = '--headless -- --validate-recovery "{0}" "{1}"' -f $Path, $resultPath
        $process = Start-Process -FilePath $executable -ArgumentList $arguments -WindowStyle Hidden -PassThru
        if (-not $process.WaitForExit([Math]::Max(5000, $CanonicalTimeoutMs))) {
            $process.Kill()
            $process.WaitForExit()
            throw 'Canonical recovery validation timed out.'
        }
        if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf)) { throw 'Canonical recovery validation produced no result.' }
        $text = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($text)) { throw 'Canonical recovery validation produced an empty result.' }
        if ($process.ExitCode -ne 0) {
            throw ("Canonical recovery validation exited with status {0}." -f $process.ExitCode)
        }
        $value = ($text | ConvertFrom-Json)
        $global:BzmagStoreCanonicalCache[$key] = $value
        return $value
    } finally {
        Remove-Item -LiteralPath $resultPath -Force -ErrorAction SilentlyContinue
    }
}

function Get-ArtifactSnapshot([string] $ArtifactPath) {
    if (-not $CanonicalValidator) { throw 'Add/Import/Migrate require -CanonicalValidator with the packaged BZ_MAP_MAG.exe.' }
    $item = Get-Item -LiteralPath $ArtifactPath -Force
    if ($item.PSIsContainer -or -not (Test-LeafName $item.Name)) { throw 'The artifact filename is unsafe.' }
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'The artifact is a reparse point.' }
    if ($item.Length -gt $MaxArtifactBytes) { throw 'The artifact exceeds the bounded artifact size.' }
    # Reject declared paths before the validator sees them: a crafted sidecar
    # name must never become a device path inside the canonical loader.
    $record = Get-Content -LiteralPath $item.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -eq $record -or $null -eq $record.baseline) { throw 'The artifact has no baseline record.' }
    $baseline = $record.baseline
    $storage = [string]$baseline.storage
    if ($storage -ne 'embedded' -and $storage -ne 'sidecar') { throw 'The baseline storage kind is unsupported.' }
    $blobDir = ''
    if ($storage -eq 'sidecar') {
        $blobDir = [string]$baseline.blobDir
        if (-not (Test-LeafName $blobDir)) { throw 'The sidecar folder name is unsafe.' }
    }
    $canonical = Test-CanonicalRecovery $item.FullName
    if ($null -eq $canonical -or $canonical.ok -ne $true) {
        $detail = if ($null -ne $canonical -and $canonical.error) { [string]$canonical.error } else { 'the canonical loader refused the artifact' }
        throw ('The artifact is not a canonical complete recovery: ' + $detail)
    }
    $classification = [string]$canonical.classification
    if (-not $classification.StartsWith('COMPLETE')) { throw "Only a complete recovery can enter the store; artifact is '$classification'." }
    $members = @()
    $memberRecord = [ordered]@{}
    $artifactDir = Split-Path -Parent $item.FullName
    foreach ($property in @($baseline.members.PSObject.Properties)) {
        $name = [string]$property.Name
        if (-not (Test-LeafName $name)) { throw "Member name is unsafe: $name" }
        $entry = $property.Value
        $digest = [string]$entry.sha256
        $size = Get-Int64OrMinusOne $entry.size
        if (-not (Test-Sha256 $digest) -or $size -le 0) { throw "Member $name has an invalid digest or size." }
        $bytes = $null
        if ($storage -eq 'embedded') {
            $encoded = [string]$entry.base64
            if ([string]::IsNullOrEmpty($encoded)) { throw "Embedded member $name has no payload." }
            $bytes = [Convert]::FromBase64String($encoded)
            if ($bytes.Length -ne $size) { throw "Embedded member $name has the wrong size." }
        } else {
            $blobPath = Join-Path (Join-Path $artifactDir $blobDir) $digest
            if (-not (Test-Path -LiteralPath $blobPath -PathType Leaf)) { throw "Sidecar blob is missing: $digest" }
            if ((Get-Item -LiteralPath $blobPath).Length -ne $size) { throw "Sidecar blob has the wrong size: $digest" }
            $bytes = [IO.File]::ReadAllBytes($blobPath)
        }
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $actual = ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant() } finally { $sha.Dispose() }
        if ($actual -ne $digest) { throw "Member $name does not hash to its declared digest." }
        $members += [ordered]@{ name = $name; sha256 = $digest; size = $size; bytes = $bytes }
        $memberRecord[$name] = [ordered]@{ sha256 = $digest; size = $size }
    }
    if ($members.Count -eq 0) { throw 'The artifact has no baseline members.' }
    return [ordered]@{
        artifactPath = $item.FullName
        artifactName = $item.Name
        artifactSha = Get-FileSha256 $item.FullName
        source = [string]$record.source
        classification = $classification
        dependencies = @($canonical.dependencies)
        storage = $storage
        blobDir = $blobDir
        members = $members
        memberRecord = $memberRecord
    }
}

function Publish-Snapshot([string] $Root, [object] $Snapshot) {
    $created = [System.Collections.Generic.List[string]]::new()
    $barrierUsed = $false
    $stageRoot = Join-Path (Join-Path $Root 'staging') ('add-' + [guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($stageRoot)
    try {
        # Blobs first: a manifest never references an unpublished blob.
        foreach ($member in $Snapshot.members) {
            $blobStage = Join-Path $stageRoot ('blob-' + $member.sha256)
            [IO.File]::WriteAllBytes($blobStage, $member.bytes)
            $final = Get-BlobPath $Root $member.sha256
            if (Publish-ImmutableFile $blobStage $final $member.sha256 'Blob') {
                $created.Add($final)
                if (-not $barrierUsed) {
                    $barrierUsed = $true
                    Wait-StorePublicationBarrier
                }
            }
        }
        $objectStage = Join-Path $stageRoot 'object'
        Copy-Item -LiteralPath $Snapshot.artifactPath -Destination $objectStage -Force
        $objectFinal = Get-ObjectPath $Root $Snapshot.artifactSha
        if (Publish-ImmutableFile $objectStage $objectFinal $Snapshot.artifactSha 'Object') { $created.Add($objectFinal) }
        $manifestPath = Get-SnapshotPath $Root $Snapshot.artifactSha
        if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
            # A concurrent publisher's manifest can be visible by name before
            # its bytes are fully readable; a torn first read must retry
            # bounded-ly, never fail this Add (stage 4 T-266).
            $existing = $null
            $existingError = $null
            for ($readTry = 0; $readTry -lt 20 -and $null -eq $existing; $readTry++) {
                try { $existing = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json }
                catch { $existingError = $_; Start-Sleep -Milliseconds 25 }
            }
            if ($null -eq $existing) { throw ('Snapshot manifest could not be read after bounded retries: ' + $existingError.Exception.Message) }
            if ([string]$existing.artifactSha -ne $Snapshot.artifactSha) { throw 'Snapshot manifest identity disagrees with its filename.' }
            return [ordered]@{ snapshot = $manifestPath; artifactSha = $Snapshot.artifactSha; created = @(); existing = $true }
        }
        $manifest = [ordered]@{
            schema = 'bzmag.recovery-store-snapshot/1'
            artifactSha = $Snapshot.artifactSha
            artifactName = $Snapshot.artifactName
            source = $Snapshot.source
            classification = $Snapshot.classification
            dependencies = @($Snapshot.dependencies)
            storage = $Snapshot.storage
            members = $Snapshot.memberRecord
            addedUtc = [DateTime]::UtcNow.ToString('o')
        }
        if ($Snapshot.storage -eq 'sidecar') { $manifest.blobDir = $Snapshot.blobDir }
        $manifestStage = Join-Path $stageRoot 'snapshot.json'
        [IO.File]::WriteAllText($manifestStage, ($manifest | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
        # A manifest publishes last. Compare-and-fail if another writer won.
        try {
            [IO.File]::Move($manifestStage, $manifestPath)
        } catch {
            # A concurrent Add may have published the identical manifest.
            if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
                $winner = $null
                $winnerError = $null
                for ($readTry = 0; $readTry -lt 20 -and $null -eq $winner; $readTry++) {
                    try { $winner = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json }
                    catch { $winnerError = $_; Start-Sleep -Milliseconds 25 }
                }
                if ($null -eq $winner) { throw ('Concurrent snapshot manifest could not be read after bounded retries: ' + $winnerError.Exception.Message) }
                if ([string]$winner.artifactSha -ne $Snapshot.artifactSha) { throw 'A concurrent snapshot manifest disagrees with this artifact.' }
                return [ordered]@{ snapshot = $manifestPath; artifactSha = $Snapshot.artifactSha; created = @($created); existing = $true }
            }
            throw
        }
        $created.Add($manifestPath)
        return [ordered]@{ snapshot = $manifestPath; artifactSha = $Snapshot.artifactSha; created = @($created); existing = $false }
    } finally {
        # Publication is append-only. Blobs, objects and manifests are public
        # immutable payloads once they exist, and another writer may already
        # reference one this attempt created; a failed attempt must never remove
        # them. Only the private staging directory belongs to this attempt.
        # Orphans stay until the separately controlled reference-aware GC.
        if (Test-Path -LiteralPath $stageRoot) { Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Get-Snapshots([string] $Root) {
    $snapshots = @()
    foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $Root 'snapshots') -File -Force -ErrorAction SilentlyContinue | Sort-Object Name)) {
        try {
            $record = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $snapshots += [pscustomobject]@{
                path = $file.FullName
                manifestName = $file.Name
                schema = [string]$record.schema
                artifactSha = [string]$record.artifactSha
                artifactName = [string]$record.artifactName
                source = [string]$record.source
                classification = [string]$record.classification
                storage = [string]$record.storage
                blobDir = [string]$record.blobDir
                members = $record.members
                dependencies = @($record.dependencies)
                retained = (Test-Path -LiteralPath (Get-RetainPath $Root ([string]$record.artifactSha)) -PathType Leaf)
            }
        } catch {
            $snapshots += [pscustomobject]@{ path = $file.FullName; manifestName = $file.Name; schema = ''; artifactSha = ''; artifactName = $file.Name; source = ''; classification = 'UNREADABLE'; storage = ''; blobDir = ''; members = $null; dependencies = @(); retained = $false }
        }
    }
    return $snapshots
}

function Verify-Store([string] $Root) {
    $problems = [System.Collections.Generic.List[object]]::new()
    $snapshots = Get-Snapshots $Root
    foreach ($snapshot in $snapshots) {
        if ($snapshot.classification -eq 'UNREADABLE' -or -not (Test-Sha256 $snapshot.artifactSha)) {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest is unreadable or has no valid artifact digest' })
            continue
        }
        if ($snapshot.schema -cne 'bzmag.recovery-store-snapshot/1') {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "manifest schema is not the expected store schema: $($snapshot.schema)" })
        }
        if ($snapshot.manifestName -cne ($snapshot.artifactSha + '.json')) {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest filename does not match its artifact digest' })
        }
        if (-not (Test-LeafName $snapshot.artifactName)) {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'artifact name is empty or unsafe' })
        }
        if ($snapshot.classification -cnotlike 'COMPLETE*') {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "manifest classification is not a complete recovery: $($snapshot.classification)" })
        }
        if ($snapshot.storage -ne 'embedded' -and $snapshot.storage -ne 'sidecar') {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "manifest storage class is unsupported: $($snapshot.storage)" })
        } elseif ($snapshot.storage -eq 'sidecar') {
            if (-not (Test-LeafName $snapshot.blobDir)) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'sidecar blob directory is empty or unsafe' })
            }
        } elseif (-not [string]::IsNullOrEmpty($snapshot.blobDir)) {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'embedded manifest declares a sidecar blob directory' })
        }
        $actualMembers = @()
        if ($null -eq $snapshot.members) {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest has no members dictionary' })
        } else {
            $actualMembers = @($snapshot.members.PSObject.Properties)
            if ($actualMembers.Count -eq 0) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest members dictionary is empty' })
            }
        }
        $objectPath = Get-ObjectPath $Root $snapshot.artifactSha
        $objectReadable = $false
        if (-not (Test-Path -LiteralPath $objectPath -PathType Leaf)) {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'artifact object is missing' })
        } elseif ((Get-FileSha256 $objectPath) -ne $snapshot.artifactSha) {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'artifact object does not hash to its name' })
        } else {
            $objectReadable = $true
        }
        if ($null -ne $snapshot.members) {
            foreach ($property in $actualMembers) {
                $digest = [string]$property.Value.sha256
                $size = Get-Int64OrMinusOne $property.Value.size
                if (-not (Test-LeafName ([string]$property.Name))) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "member name is unsafe: $($property.Name)" })
                }
                $blobPath = Get-BlobPath $Root $digest
                if (-not (Test-Sha256 $digest) -or $size -le 0) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "member $($property.Name) has an invalid digest or size" })
                    continue
                }
                if (-not (Test-Path -LiteralPath $blobPath -PathType Leaf)) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "blob $digest is missing" })
                    continue
                }
                if ((Get-Item -LiteralPath $blobPath).Length -ne $size) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "blob $digest has the wrong size" })
                    continue
                }
                if ((Get-FileSha256 $blobPath) -ne $digest) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "blob $digest does not hash to its name" })
                }
            }
        }
        if (-not $objectReadable) { continue }
        try {
            $artifact = Get-Content -LiteralPath $objectPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $baseline = $artifact.baseline
            if ($null -eq $baseline) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'artifact object has no baseline record' })
                continue
            }
            if ([string]$baseline.storage -cne $snapshot.storage) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest storage class disagrees with the artifact object' })
            }
            if ($snapshot.storage -eq 'sidecar') {
                if ([string]$baseline.blobDir -cne $snapshot.blobDir) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest blob directory disagrees with the artifact object' })
                }
            } elseif (-not [string]::IsNullOrEmpty([string]$baseline.blobDir)) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'artifact object declares a sidecar directory for embedded storage' })
            }
            if ([string]$artifact.source -cne $snapshot.source) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest source identity disagrees with the artifact object' })
            }
            $expectedMembers = @($baseline.members.PSObject.Properties)
            if ($expectedMembers.Count -eq 0) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'artifact object declares no baseline members' })
            }
            $expectedByName = @{}
            foreach ($property in $expectedMembers) { $expectedByName[[string]$property.Name] = $property.Value }
            $actualByName = @{}
            foreach ($property in $actualMembers) { $actualByName[[string]$property.Name] = $property.Value }
            foreach ($name in $expectedByName.Keys) {
                if (-not $actualByName.ContainsKey($name)) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "manifest is missing member $name" })
                    continue
                }
                $expectedDigest = [string]$expectedByName[$name].sha256
                $actualDigest = [string]$actualByName[$name].sha256
                $expectedSize = Get-Int64OrMinusOne $expectedByName[$name].size
                $actualSize = Get-Int64OrMinusOne $actualByName[$name].size
                if ($expectedDigest -cne $actualDigest -or $expectedSize -ne $actualSize) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "manifest member $name disagrees with the artifact object" })
                }
            }
            foreach ($name in $actualByName.Keys) {
                if (-not $expectedByName.ContainsKey($name)) {
                    $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = "manifest member $name is not declared by the artifact object" })
                }
            }
            $excluded = @($baseline.excluded | ForEach-Object { [string]$_ })
            $dependencies = @($snapshot.dependencies | ForEach-Object { [string]$_ })
            $expectedDeps = @($excluded | Sort-Object)
            $actualDeps = @($dependencies | Sort-Object)
            if (($expectedDeps -join '|') -cne ($actualDeps -join '|')) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest dependency list disagrees with the artifact object' })
            }
            $expectedClass = if ($excluded.Count -eq 0) { 'COMPLETE_INDEPENDENT' } else { 'COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES' }
            if ($snapshot.classification -cne $expectedClass) {
                $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = 'manifest classification is not the exact complete class for its dependencies' })
            }
        } catch {
            $problems.Add([pscustomobject]@{ snapshot = $snapshot.artifactName; problem = ('artifact object is unreadable: ' + $_.Exception.Message) })
        }
    }
    return [ordered]@{
        schema = 'bzmag.recovery-store-verify/1'
        root = $Root
        snapshots = $snapshots.Count
        problems = $problems.ToArray()
        ok = ($problems.Count -eq 0)
    }
}

function Measure-Store([string] $Root) {
    $snapshots = Get-Snapshots $Root
    $referenced = @{}
    $logical = [int64]0
    foreach ($snapshot in $snapshots) {
        if ($null -eq $snapshot.members) { continue }
        foreach ($property in @($snapshot.members.PSObject.Properties)) {
            $digest = [string]$property.Value.sha256
            $size = Get-Int64OrMinusOne $property.Value.size
            if ($size -gt 0) { $logical += $size }
            if (Test-Sha256 $digest) { $referenced[$digest] = $true }
        }
    }
    $uniqueBlobBytes = [int64]0
    $observedBytes = [int64]0
    foreach ($file in @(Get-ChildItem -LiteralPath $Root -File -Recurse -Force -ErrorAction SilentlyContinue)) {
        $observedBytes += [int64]$file.Length
        if ($file.DirectoryName -eq (Join-Path $Root 'blobs') -or $file.DirectoryName -like (Join-Path $Root 'blobs') + '\*') {
            if ($referenced.ContainsKey($file.Name)) { $uniqueBlobBytes += [int64]$file.Length }
        }
    }
    $objectBytes = [int64]0
    foreach ($snapshot in $snapshots) {
        $object = Get-ObjectPath $Root $snapshot.artifactSha
        if (Test-Path -LiteralPath $object -PathType Leaf) { $objectBytes += [int64](Get-Item -LiteralPath $object).Length }
    }
    return [ordered]@{
        snapshots = $snapshots.Count
        logicalMemberBytes = $logical
        uniqueReferencedBlobBytes = $uniqueBlobBytes
        objectBytes = $objectBytes
        observedFileBytes = $observedBytes
    }
}

# A snapshot consumes a complete-recovery retention slot only when it is
# genuinely reconstructable: exact manifest, matching artifact object, every
# declared blob verified, and an artifact baseline that agrees with the
# manifest. Corrupt or unreadable manifests never outrank a loadable state.
function Test-SnapshotRecoverable([string] $Root, [object] $Snapshot) {
    if ($Snapshot.classification -eq 'UNREADABLE' -or -not (Test-Sha256 $Snapshot.artifactSha)) { return $false }
    if ($Snapshot.schema -cne 'bzmag.recovery-store-snapshot/1') { return $false }
    if ($Snapshot.manifestName -cne ($Snapshot.artifactSha + '.json')) { return $false }
    if (-not (Test-LeafName $Snapshot.artifactName)) { return $false }
    if ($Snapshot.classification -cnotlike 'COMPLETE*') { return $false }
    if ($Snapshot.storage -ne 'embedded' -and $Snapshot.storage -ne 'sidecar') { return $false }
    if ($Snapshot.storage -eq 'sidecar') {
        if (-not (Test-LeafName $Snapshot.blobDir)) { return $false }
    } elseif (-not [string]::IsNullOrEmpty($Snapshot.blobDir)) { return $false }
    if ($null -eq $Snapshot.members) { return $false }
    $manifestMembers = @($Snapshot.members.PSObject.Properties)
    if ($manifestMembers.Count -eq 0) { return $false }
    $objectPath = Get-ObjectPath $Root $Snapshot.artifactSha
    if (-not (Test-Path -LiteralPath $objectPath -PathType Leaf)) { return $false }
    if ((Get-FileSha256 $objectPath) -ne $Snapshot.artifactSha) { return $false }
    foreach ($property in $manifestMembers) {
        $digest = [string]$property.Value.sha256
        $size = Get-Int64OrMinusOne $property.Value.size
        if (-not (Test-Sha256 $digest) -or $size -le 0) { return $false }
        $blobPath = Get-BlobPath $Root $digest
        if (-not (Test-Path -LiteralPath $blobPath -PathType Leaf)) { return $false }
        if ((Get-Item -LiteralPath $blobPath).Length -ne $size) { return $false }
        if ((Get-FileSha256 $blobPath) -ne $digest) { return $false }
    }
    try {
        $artifact = Get-Content -LiteralPath $objectPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $baseline = $artifact.baseline
        if ($null -eq $baseline) { return $false }
        if ([string]$baseline.storage -cne $Snapshot.storage) { return $false }
        if ([string]$artifact.source -cne $Snapshot.source) { return $false }
        if ($Snapshot.storage -eq 'sidecar' -and [string]$baseline.blobDir -cne $Snapshot.blobDir) { return $false }
        $expectedMembers = @($baseline.members.PSObject.Properties)
        if ($expectedMembers.Count -ne $manifestMembers.Count) { return $false }
        $expectedByName = @{}
        foreach ($property in $expectedMembers) { $expectedByName[[string]$property.Name] = $property.Value }
        foreach ($property in $manifestMembers) {
            $name = [string]$property.Name
            if (-not $expectedByName.ContainsKey($name)) { return $false }
            if ([string]$expectedByName[$name].sha256 -cne [string]$property.Value.sha256) { return $false }
            if ((Get-Int64OrMinusOne $expectedByName[$name].size) -ne (Get-Int64OrMinusOne $property.Value.size)) { return $false }
        }
        $excluded = @($baseline.excluded | ForEach-Object { [string]$_ })
        $dependencies = @($Snapshot.dependencies | ForEach-Object { [string]$_ })
        if ((@($excluded | Sort-Object) -join '|') -cne (@($dependencies | Sort-Object) -join '|')) { return $false }
        $expectedClass = if ($excluded.Count -eq 0) { 'COMPLETE_INDEPENDENT' } else { 'COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES' }
        if ($Snapshot.classification -cne $expectedClass) { return $false }
    } catch {
        return $false
    }
    return $true
}

function Get-GcPlan([string] $Root, [int] $KeepCount) {
    $snapshots = Get-Snapshots $Root
    $complete = @{}
    foreach ($snapshot in $snapshots) {
        if (Test-SnapshotRecoverable $Root $snapshot) { $complete[$snapshot.artifactSha] = $true }
    }
    $groups = @{}
    foreach ($snapshot in $snapshots) {
        if (-not $complete.ContainsKey($snapshot.artifactSha)) { continue }
        if (-not $groups.ContainsKey($snapshot.source)) { $groups[$snapshot.source] = @() }
        $groups[$snapshot.source] += $snapshot
    }
    $protected = @{}
    foreach ($source in $groups.Keys) {
        $ordered = @($groups[$source] | Sort-Object { (Get-Item -LiteralPath $_.path).LastWriteTimeUtc } -Descending)
        for ($index = 0; $index -lt $ordered.Count; $index++) {
            if ($index -lt $KeepCount) {
                $protected[$ordered[$index].artifactSha] = $true
            }
        }
    }
    # An explicit retain decision protects even an incomplete snapshot.
    foreach ($snapshot in $snapshots) {
        if ($snapshot.retained) { $protected[$snapshot.artifactSha] = $true }
    }
    $candidateSnapshots = @($snapshots | Where-Object { -not $protected.ContainsKey($_.artifactSha) })
    $staging = @(Get-ChildItem -LiteralPath (Join-Path $Root 'staging') -Force -ErrorAction SilentlyContinue)
    $enumerationComplete = ($staging.Count -eq 0)
    foreach ($snapshot in $snapshots) {
        if (-not $complete.ContainsKey($snapshot.artifactSha)) { $enumerationComplete = $false }
    }
    $orphanBlobs = @()
    $orphanBytes = [int64]0
    if ($enumerationComplete) {
        $referenced = @{}
        foreach ($snapshot in $snapshots) {
            if ($null -eq $snapshot.members) { continue }
            foreach ($property in @($snapshot.members.PSObject.Properties)) {
                $digest = [string]$property.Value.sha256
                if (Test-Sha256 $digest) { $referenced[$digest] = $true }
            }
        }
        foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $Root 'blobs') -File -Recurse -Force -ErrorAction SilentlyContinue)) {
            if (-not $referenced.ContainsKey($file.Name)) {
                $orphanBlobs += [pscustomobject]@{ path = $file.FullName; sha256 = $file.Name; size = [int64]$file.Length }
                $orphanBytes += [int64]$file.Length
            }
        }
    }
    $note = if ($enumerationComplete) {
        'Plan only. Actual garbage collection and migration are separately controlled.'
    } else {
        'Plan only. Orphan claims are suppressed while manifest enumeration is incomplete or publications are in flight.'
    }
    return [ordered]@{
        schema = 'bzmag.recovery-store-gc-plan/1'
        root = $Root
        keep = $KeepCount
        protectedSnapshots = @($snapshots | Where-Object { $protected.ContainsKey($_.artifactSha) } | ForEach-Object { $_.artifactSha })
        candidateSnapshots = @($candidateSnapshots | ForEach-Object { [ordered]@{ artifactSha = $_.artifactSha; artifactName = $_.artifactName; source = $_.source; retained = $_.retained } })
        enumerationComplete = [bool]$enumerationComplete
        inFlightPublications = $staging.Count
        orphanBlobs = $orphanBlobs
        orphanBytes = $orphanBytes
        applied = $false
        destructive = $false
        note = $note
    }
}

# NS16 T-234: guarded GC apply. Recomputes the plan at apply time and refuses
# unless enumeration is complete (no in-flight staging, every manifest
# recoverable). Deletes only unprotected candidate snapshots (manifest +
# object), then recomputes references from survivors and deletes blobs no
# surviving snapshot references. Protected/retained snapshots and their
# blobs are never touched. Idempotent: a second apply frees 0 bytes.
function Invoke-GcApply([string] $Root, [int] $KeepCount) {
    if ($KeepCount -lt 1) { throw '-Keep must be at least 1.' }
    $plan = Get-GcPlan $Root $KeepCount
    if (-not $plan.enumerationComplete) {
        throw 'GcApply refused: GC enumeration is incomplete (in-flight publication or unrecoverable manifest); orphan/candidate claims are unsafe.'
    }
    $snapshots = Get-Snapshots $Root
    $protected = @{}
    foreach ($sha in @($plan.protectedSnapshots)) { $protected[[string]$sha] = $true }
    $deletedSnapshots = @()
    $freedBytes = [int64]0
    foreach ($candidate in @($plan.candidateSnapshots)) {
        $sha = [string]$candidate.artifactSha
        if ($protected.ContainsKey($sha)) { throw "GcApply refused: candidate $sha is protected." }
        if ($candidate.retained) { throw "GcApply refused: candidate $sha is retained." }
        $match = @($snapshots | Where-Object { $_.artifactSha -eq $sha })
        if ($match.Count -ne 1) { throw "GcApply refused: candidate $sha no longer resolves to exactly one snapshot." }
        $manifestPath = $match[0].path
        $objectPath = Get-ObjectPath $Root $sha
        if (Test-Path -LiteralPath $objectPath -PathType Leaf) { $freedBytes += [int64](Get-Item -LiteralPath $objectPath).Length }
        if (Test-Path -LiteralPath $manifestPath -PathType Leaf) { $freedBytes += [int64](Get-Item -LiteralPath $manifestPath).Length }
        Remove-Item -LiteralPath $manifestPath -Force
        if (Test-Path -LiteralPath $objectPath -PathType Leaf) { Remove-Item -LiteralPath $objectPath -Force }
        $deletedSnapshots += $sha
    }
    $survivors = Get-Snapshots $Root
    $referenced = @{}
    foreach ($snapshot in $survivors) {
        if ($null -eq $snapshot.members) { continue }
        foreach ($property in @($snapshot.members.PSObject.Properties)) {
            $referenced[[string]$property.Value.sha256] = $true
        }
    }
    $deletedBlobs = @()
    foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $Root 'blobs') -File -Recurse -Force -ErrorAction SilentlyContinue)) {
        if (-not $referenced.ContainsKey($file.Name)) {
            $freedBytes += [int64]$file.Length
            $deletedBlobs += $file.Name
            Remove-Item -LiteralPath $file.FullName -Force
        }
    }
    $verify = Verify-Store $Root
    if (-not $verify.ok) { throw 'GcApply deleted candidates but the surviving store no longer verifies.' }
    return [ordered]@{
        schema = 'bzmag.recovery-store-gc-apply/1'
        root = $Root
        keep = $KeepCount
        deletedSnapshots = $deletedSnapshots
        deletedBlobs = $deletedBlobs
        freedBytes = $freedBytes
        enumerationComplete = $true
        applied = $true
        destructive = $true
        note = 'Candidates and unreferenced blobs deleted; protected/retained snapshots untouched. Store re-verified.'
    }
}

function Export-Snapshot([string] $Root, [string] $Selector, [string] $DestinationPath) {
    if (-not $DestinationPath) { throw 'Export needs -Destination.' }
    $snapshots = Get-Snapshots $Root
    $match = @($snapshots | Where-Object { $_.artifactSha -eq $Selector -or $_.artifactSha.StartsWith($Selector) -or $_.artifactName -eq $Selector })
    if ($match.Count -ne 1) { throw "Snapshot selector matched $($match.Count) snapshots." }
    $snapshot = $match[0]
    if (-not (Test-Sha256 $snapshot.artifactSha)) { throw 'Snapshot manifest has an invalid artifact digest.' }
    if (-not (Test-LeafName $snapshot.artifactName)) { throw 'Snapshot manifest artifact name is unsafe.' }
    if ($snapshot.storage -ne 'embedded' -and $snapshot.storage -ne 'sidecar') { throw 'Snapshot manifest storage class is unsupported.' }
    if ($snapshot.storage -eq 'sidecar') {
        if (-not (Test-LeafName $snapshot.blobDir)) { throw 'Snapshot sidecar folder is unsafe.' }
        if ($null -eq $snapshot.members) { throw 'Snapshot manifest has no members dictionary.' }
    }
    $objectPath = Get-ObjectPath $Root $snapshot.artifactSha
    if (-not (Test-Path -LiteralPath $objectPath -PathType Leaf)) { throw 'Snapshot artifact object is missing.' }
    $destination = [IO.Path]::GetFullPath($DestinationPath)
    if (Test-Path -LiteralPath $destination) {
        if (-not (Test-Path -LiteralPath $destination -PathType Container)) { throw 'Destination is not a folder.' }
        if (@(Get-ChildItem -LiteralPath $destination -Force -ErrorAction SilentlyContinue).Count -gt 0) { throw 'Destination is not empty.' }
    } else {
        $null = [IO.Directory]::CreateDirectory($destination)
    }
    $stage = Join-Path $destination ('.bzmag-store-export-' + [guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
        $targetArtifact = Join-Path $stage $snapshot.artifactName
        Copy-Item -LiteralPath $objectPath -Destination $targetArtifact -Force
        if ((Get-FileSha256 $targetArtifact) -ne $snapshot.artifactSha) { throw 'Copied artifact does not reproduce its hash.' }
        $blobs = @()
        if ($snapshot.storage -eq 'sidecar') {
            $blobDir = [string]$snapshot.blobDir
            if (-not (Test-LeafName $blobDir)) { throw 'Snapshot sidecar folder is unsafe.' }
            $blobTarget = Join-Path $stage $blobDir
            $null = [IO.Directory]::CreateDirectory($blobTarget)
            foreach ($property in @($snapshot.members.PSObject.Properties)) {
                $digest = [string]$property.Value.sha256
                $size = Get-Int64OrMinusOne $property.Value.size
                if (-not (Test-Sha256 $digest) -or $size -le 0) { throw "Snapshot blob manifest entry is malformed: $($property.Name)" }
                $sourceBlob = Get-BlobPath $Root $digest
                if (-not (Test-Path -LiteralPath $sourceBlob -PathType Leaf)) { throw "Blob is missing: $digest" }
                $targetBlob = Join-Path $blobTarget $digest
                Copy-Item -LiteralPath $sourceBlob -Destination $targetBlob -Force
                if ((Get-FileSha256 $targetBlob) -ne $digest) { throw "Copied blob does not hash to its name: $digest" }
                $blobs += [ordered]@{ sha256 = $digest; size = $size }
            }
        }
        $validation = Test-CanonicalRecovery $targetArtifact
        if ($null -eq $validation -or $validation.ok -ne $true) {
            throw 'The reconstructed artifact is not canonically loadable; refusing to publish a bundle.'
        }
        $manifest = [ordered]@{
            schema = 'bzmag.recovery-bundle/2'
            artifact = $snapshot.artifactName
            artifactSha256 = $snapshot.artifactSha
            storage = $snapshot.storage
            blobs = $blobs
            classification = $snapshot.classification
            selfContained = ($snapshot.classification -eq 'COMPLETE_INDEPENDENT')
            dependencies = @($snapshot.dependencies)
        }
        if ($snapshot.storage -eq 'sidecar') { $manifest.blobDir = [string]$snapshot.blobDir }
        [IO.File]::WriteAllText((Join-Path $stage 'bundle.json'), ($manifest | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
        foreach ($entry in @(Get-ChildItem -LiteralPath $stage -Force)) {
            $target = Join-Path $destination $entry.Name
            if (Test-Path -LiteralPath $target) { throw "Destination member already exists: $($entry.Name)" }
        }
        foreach ($entry in @(Get-ChildItem -LiteralPath $stage -Force | Sort-Object Name)) {
            if ($entry.Name -eq 'bundle.json') { continue }
            if ($entry.PSIsContainer) { [IO.Directory]::Move($entry.FullName, (Join-Path $destination $entry.Name)) } else { [IO.File]::Move($entry.FullName, (Join-Path $destination $entry.Name)) }
        }
        $bundleFinal = Join-Path $destination 'bundle.json'
        if (Test-Path -LiteralPath $bundleFinal) { throw 'Destination manifest already exists.' }
        [IO.File]::Move((Join-Path $stage 'bundle.json'), $bundleFinal)
        return $manifest
    } finally {
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Import-BundleToStore([string] $Root, [string] $BundlePath) {
    if (-not $BundlePath) { throw 'Import needs -Bundle.' }
    $bundle = (Resolve-Path -LiteralPath $BundlePath).Path
    $tool = Join-Path $PSScriptRoot 'RecoveryBundle.ps1'
    $temp = Join-Path (Join-Path $Root 'staging') ('import-' + [guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($temp)
    try {
        $arguments = @{ Action = 'Import'; Bundle = $bundle; Destination = $temp; Json = $true }
        if ($CanonicalValidator) { $arguments.CanonicalValidator = $CanonicalValidator }
        $imported = & $tool @arguments | ConvertFrom-Json
        $artifactName = [string]$imported.artifact
        $artifactPath = Join-Path $temp $artifactName
        $snapshot = Get-ArtifactSnapshot $artifactPath
        return (Publish-Snapshot $Root $snapshot)
    } finally {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Get-MigrationPlan([string] $SourcePath) {
    if (-not $SourcePath) { throw 'MigratePlan/Migrate need -Source (the legacy recovery folder).' }
    if (-not $CanonicalValidator) { throw 'MigratePlan/Migrate require -CanonicalValidator with the packaged BZ_MAP_MAG.exe.' }
    $source = (Resolve-Path -LiteralPath $SourcePath).Path
    $rows = @()
    foreach ($file in @(Get-ChildItem -LiteralPath $source -File -Filter 'recovery-*.bzmag' -Force | Sort-Object Name)) {
        $row = [ordered]@{
            name = $file.Name
            path = $file.FullName
            classification = 'FAILED'
            eligible = $false
            reason = ''
            retained = (Test-Path -LiteralPath ($file.FullName + '.retain') -PathType Leaf)
            active = $false
        }
        try {
            $canonical = Test-CanonicalRecovery $file.FullName
            $row.classification = [string]$canonical.classification
            $row.eligible = ($null -ne $canonical -and $canonical.ok -eq $true -and $row.classification.StartsWith('COMPLETE'))
            if (-not $row.eligible) {
                $row.reason = if ($null -ne $canonical -and $canonical.error) { [string]$canonical.error } else { 'not a canonical complete recovery' }
            }
        } catch {
            $row.reason = $_.Exception.Message
        }
        $row.active = (Test-Path -LiteralPath (Join-Path $source ('.' + $file.Name + '.lock')))
        $rows += $row
    }
    return [ordered]@{
        schema = 'bzmag.recovery-store-migration-plan/1'
        source = $source
        artifacts = $rows
        eligible = @($rows | Where-Object { $_.eligible }).Count
        note = 'Copy-only, opt-in. The legacy source folder is never modified or deleted.'
    }
}

$root = New-Store $Store

$result = switch ($Action) {
    'Add' {
        if (-not $Artifact) { throw 'Add needs -Artifact.' }
        $snapshot = Get-ArtifactSnapshot (Resolve-Path -LiteralPath $Artifact).Path
        Publish-Snapshot $root $snapshot
    }
    'Verify' { Verify-Store $root }
    'List' {
        [ordered]@{
            schema = 'bzmag.recovery-store-list/1'
            root = $root
            snapshots = @(Get-Snapshots $root | ForEach-Object {
                [ordered]@{ artifactSha = $_.artifactSha; artifactName = $_.artifactName; source = $_.source; classification = $_.classification; retained = $_.retained }
            })
            measure = Measure-Store $root
        }
    }
    'Retain' {
        if (-not $Artifact) { throw 'Retain needs -Artifact (snapshot digest, name or .bzmag path).' }
        $selector = $Artifact
        if (Test-Path -LiteralPath $Artifact -PathType Leaf) { $selector = Get-FileSha256 (Resolve-Path -LiteralPath $Artifact).Path }
        $snapshots = Get-Snapshots $root
        $match = @($snapshots | Where-Object { $_.artifactSha -eq $selector -or $_.artifactSha.StartsWith($selector) -or $_.artifactName -eq $selector })
        if ($match.Count -ne 1) { throw "Retain selector matched $($match.Count) snapshots." }
        $retainSha = [string]$match[0].artifactSha
        if (-not (Test-Sha256 $retainSha)) { throw 'Snapshot manifest has an invalid artifact digest.' }
        $marker = Get-RetainPath $root $retainSha
        if (-not (Test-Path -LiteralPath $marker)) { [IO.File]::WriteAllText($marker, '', [Text.Encoding]::UTF8) }
        [ordered]@{ schema = 'bzmag.recovery-store-retain/1'; artifactSha = $retainSha; retained = $true }
    }
    'GcPlan' {
        if ($Keep -lt 1) { throw '-Keep must be at least 1.' }
        Get-GcPlan $root $Keep
    }
    'GcApply' {
        if (-not $Apply) { Get-GcPlan $root $Keep }
        elseif (-not $Confirm) { throw 'GcApply is destructive; rerun with -Apply -Confirm after reviewing the GcPlan.' }
        else { Invoke-GcApply $root $Keep }
    }
    'Export' {
        if (-not $Artifact) { throw 'Export needs -Artifact (snapshot digest or name).' }
        Export-Snapshot $root $Artifact $Destination
    }
    'Import' { Import-BundleToStore $root $Bundle }
    'MigratePlan' { Get-MigrationPlan $Source }
    'Migrate' {
        if (-not $Apply) { Get-MigrationPlan $Source }
        elseif (-not $Confirm) { throw 'Migrate copies into the store; rerun with -Apply -Confirm after reviewing the plan.' }
        else {
            $plan = Get-MigrationPlan $Source
            $migrated = @()
            $failed = @()
            foreach ($row in $plan.artifacts) {
                if (-not $row.eligible) { continue }
                try {
                    $snapshot = Get-ArtifactSnapshot $row.path
                    $published = Publish-Snapshot $root $snapshot
                    if ($row.retained) {
                        $marker = Get-RetainPath $root $published.artifactSha
                        if (-not (Test-Path -LiteralPath $marker)) { [IO.File]::WriteAllText($marker, '', [Text.Encoding]::UTF8) }
                    }
                    $migrated += $published.artifactSha
                } catch {
                    $failed += [ordered]@{ name = $row.name; error = $_.Exception.Message }
                }
            }
            [ordered]@{
                schema = 'bzmag.recovery-store-migration/1'
                source = $plan.source
                migrated = $migrated
                failed = $failed
                sourceModified = $false
                note = 'Copy-only. The legacy source folder was not modified or deleted.'
            }
        }
    }
}

if ($Json) { $result | ConvertTo-Json -Depth 10 -Compress } else { $result | ConvertTo-Json -Depth 10 }
