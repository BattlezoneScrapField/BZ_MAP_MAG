[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$inventoryTool = Join-Path $PSScriptRoot 'Get-RecoveryStorageInventory.ps1'
$bundleTool = Join-Path $PSScriptRoot 'RecoveryBundle.ps1'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-recovery-storage-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($fixture)
$checks = 0

function Assert-Storage([bool] $Condition, [string] $Message) {
    $script:checks += 1
    if (-not $Condition) { throw $Message }
}

function Get-Sha256Hex([byte[]] $Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}

function Get-TextSha256([string] $Text) {
    return Get-Sha256Hex ([Text.Encoding]::UTF8.GetBytes($Text))
}

function Add-JsonEscapedString([Text.StringBuilder] $Builder, [string] $Value) {
    [void]$Builder.Append('"')
    foreach ($character in $Value.ToCharArray()) {
        $code = [int][char]$character
        if ($character -eq '"') { [void]$Builder.Append('\"') }
        elseif ($character -eq '\') { [void]$Builder.Append('\\') }
        elseif ($code -lt 0x20) { [void]$Builder.Append('\u' + $code.ToString('x4')) }
        else { [void]$Builder.Append($character) }
    }
    [void]$Builder.Append('"')
}

function Get-OrdinalSorted([string[]] $Values) {
    $copy = @($Values)
    [Array]::Sort($copy, [System.StringComparer]::Ordinal)
    return $copy
}

function Get-TestIdentity([hashtable] $OriginalFiles, [hashtable] $MemberEntries, [string[]] $Excluded) {
    $builder = New-Object System.Text.StringBuilder
    [void]$builder.Append('{"excluded":[')
    $excludedNames = Get-OrdinalSorted $Excluded
    for ($index = 0; $index -lt $excludedNames.Count; $index++) {
        if ($index -gt 0) { [void]$builder.Append(',') }
        Add-JsonEscapedString $builder ([string]$excludedNames[$index])
    }
    [void]$builder.Append('],"members":{')
    $memberNames = Get-OrdinalSorted @($MemberEntries.Keys)
    for ($index = 0; $index -lt $memberNames.Count; $index++) {
        if ($index -gt 0) { [void]$builder.Append(',') }
        $name = [string]$memberNames[$index]
        Add-JsonEscapedString $builder $name
        $entry = $MemberEntries[$name]
        [void]$builder.Append(':{"sha256":')
        Add-JsonEscapedString $builder ([string]$entry.sha256)
        [void]$builder.Append(',"size":')
        [void]$builder.Append(([int64]$entry.size).ToString())
        [void]$builder.Append('}')
    }
    [void]$builder.Append('},"originalFiles":{')
    $originalNames = Get-OrdinalSorted @($OriginalFiles.Keys)
    for ($index = 0; $index -lt $originalNames.Count; $index++) {
        if ($index -gt 0) { [void]$builder.Append(',') }
        $name = [string]$originalNames[$index]
        Add-JsonEscapedString $builder $name
        [void]$builder.Append(':')
        Add-JsonEscapedString $builder ([string]$OriginalFiles[$name])
    }
    [void]$builder.Append('}}')
    return Get-TextSha256 $builder.ToString()
}

function Write-Blob([string] $Folder, [byte[]] $Bytes) {
    $digest = Get-Sha256Hex $Bytes
    [IO.File]::WriteAllBytes((Join-Path $Folder $digest), $Bytes)
    return $digest
}

function New-SidecarArtifact {
    param(
        [Parameter(Mandatory)] [string] $Directory,
        [Parameter(Mandatory)] [string] $Name,
        [hashtable] $MemberBytes = @{},
        [string[]] $External = @(),
        [string] $Source = 'C:/maps/example/a.bzn'
    )
    if ($MemberBytes.Count -eq 0) {
        $MemberBytes = [ordered]@{
            'a.ter' = [Text.Encoding]::UTF8.GetBytes('storage-member-terrain-bytes')
            'b.bzn' = [Text.Encoding]::UTF8.GetBytes('storage-member-mission-bytes')
        }
    }
    $blobDir = $Name + '.blobs'
    $folder = Join-Path $Directory $blobDir
    $null = [IO.Directory]::CreateDirectory($folder)
    $members = @{}
    $original = @{}
    $memberRecord = [ordered]@{}
    $total = [int64]0
    foreach ($memberName in $MemberBytes.Keys) {
        $bytes = $MemberBytes[$memberName]
        $digest = Write-Blob $folder $bytes
        $members[$memberName] = @{ sha256 = $digest; size = [int64]$bytes.Length }
        $original[$memberName] = $digest
        $memberRecord[$memberName] = [ordered]@{ sha256 = $digest; size = [int64]$bytes.Length }
        $total += $bytes.Length
    }
    foreach ($externalName in $External) { $original[$externalName] = ('8' * 64) }
    $identity = Get-TestIdentity $original $members $External
    $classification = if ($External.Count -eq 0) { 'COMPLETE_INDEPENDENT' } else { 'COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES' }
    $record = [ordered]@{
        schema = 2
        recovery = $true
        source = $Source
        originalFiles = $original
        baselineIdentity = $identity
        recoveryClassification = $classification
        baseline = [ordered]@{
            schema = 'bzmag.recovery-baseline/2'
            storage = 'sidecar'
            complete = $true
            limitBytes = [int64](256 * 1024 * 1024)
            totalBytes = $total
            members = $memberRecord
            missing = @()
            excluded = @($External)
            blobDir = $blobDir
        }
    }
    $artifactPath = Join-Path $Directory $Name
    [IO.File]::WriteAllText($artifactPath, ($record | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    return $artifactPath
}

function Invoke-InventoryJson {
    param([string[]] $Arguments)
    $parameters = @{}
    for ($index = 0; $index -lt $Arguments.Count; $index++) {
        $token = $Arguments[$index]
        if ($token -notlike '-*') { throw "Unexpected positional argument: $token" }
        $name = $token.Substring(1)
        if ($index + 1 -lt $Arguments.Count -and $Arguments[$index + 1] -notlike '-*') {
            $parameters[$name] = $Arguments[$index + 1]
            $index++
        } else {
            $parameters[$name] = $true
        }
    }
    $text = & $inventoryTool @parameters
    return ($text | ConvertFrom-Json)
}

function Invoke-InventoryExpectFailure {
    param([string[]] $Arguments, [string] $Label)
    $parameters = @{}
    for ($index = 0; $index -lt $Arguments.Count; $index++) {
        $token = $Arguments[$index]
        $name = $token.Substring(1)
        if ($index + 1 -lt $Arguments.Count -and $Arguments[$index + 1] -notlike '-*') {
            $parameters[$name] = $Arguments[$index + 1]
            $index++
        } else {
            $parameters[$name] = $true
        }
    }
    $failed = $false
    try { $null = & $inventoryTool @parameters 2>&1 } catch { $failed = $true }
    Assert-Storage $failed ($Label + ' did not refuse')
}

try {
    # --- Baseline inventory: clean owner, manual file, unsafe owner ----------
    $root = Join-Path $fixture 'basic'
    $null = [IO.Directory]::CreateDirectory($root)
    $a = New-SidecarArtifact -Directory $root -Name 'recovery-a.bzmag'
    $extraBytes = [Text.Encoding]::UTF8.GetBytes('unreferenced-orphan-bytes')
    $extraDigest = Write-Blob (Join-Path $root 'recovery-a.bzmag.blobs') $extraBytes
    [IO.File]::WriteAllText((Join-Path $root 'manual-project.bzmag'), '{"schema":1,"notRecovery":true}', [Text.Encoding]::UTF8)
    $badFolder = Join-Path $root 'recovery-bad.bzmag.blobs'
    $null = [IO.Directory]::CreateDirectory($badFolder)
    $protectedOrphan = Write-Blob $badFolder ([Text.Encoding]::UTF8.GetBytes('protected-orphan-bytes'))
    [IO.File]::WriteAllText((Join-Path $root 'recovery-bad.bzmag'), '{"schema":2,"recovery":true,"baseline":', [Text.Encoding]::UTF8)
    # A foreign folder with no manifest at all is always protected.
    $foreignFolder = Join-Path $root 'recovery-foreign.bzmag.blobs'
    $null = [IO.Directory]::CreateDirectory($foreignFolder)
    $foreignBlob = Write-Blob $foreignFolder ([Text.Encoding]::UTF8.GetBytes('foreign-folder-bytes'))

    $dry = Invoke-InventoryJson -Arguments @('-Directory', $root, '-Json')
    Assert-Storage ($dry.schema -eq 'bzmag.recovery-storage-inventory/1') 'Inventory schema is wrong.'
    Assert-Storage (@($dry.artifacts).Count -eq 3) 'Inventory did not see all three artifacts.'
    $manual = @($dry.artifacts | Where-Object { $_.name -eq 'manual-project.bzmag' })[0]
    Assert-Storage ($manual.classification -eq 'NOT_RECOVERY') 'A manual project was classified as recovery.'
    Assert-Storage ([int64]$dry.logicalBytes -eq 56) 'Declared logical member bytes are wrong.'
    Assert-Storage (@($dry.orphans | Where-Object { $_.removable }).Count -eq 1) 'Only the clean owner folder orphan is removable.'
    Assert-Storage (@($dry.orphans | Where-Object { $_.name -eq $extraDigest -and $_.removable }).Count -eq 1) 'The clean unreferenced blob was not removable.'
    Assert-Storage (Test-Path -LiteralPath (Join-Path $root 'recovery-a.bzmag.blobs' | Join-Path -ChildPath $extraDigest)) 'Dry run removed a blob.'
    Assert-Storage ([int64]$dry.observedBytes -ge [int64]$dry.artifactBytes) 'Observed file bytes are not a real file-length total.'

    Invoke-InventoryExpectFailure -Arguments @('-Directory', $root, '-Apply') 'Inventory -Apply without -Confirm'
    Assert-Storage (Test-Path -LiteralPath (Join-Path $root 'recovery-a.bzmag.blobs' | Join-Path -ChildPath $extraDigest)) '-Apply without -Confirm removed a blob.'

    $applied = Invoke-InventoryJson -Arguments @('-Directory', $root, '-Apply', '-Confirm', '-Json')
    Assert-Storage ([int]$applied.removed -eq 1) 'The clean unreferenced blob was not the only removal.'
    Assert-Storage (-not (Test-Path -LiteralPath (Join-Path $root 'recovery-a.bzmag.blobs' | Join-Path -ChildPath $extraDigest))) 'The clean unreferenced blob was not removed.'
    Assert-Storage ((Test-Path -LiteralPath $a) -and (Test-Path -LiteralPath (Join-Path $root 'manual-project.bzmag'))) 'Inventory removed an artifact or manual file.'
    Assert-Storage (Test-Path -LiteralPath (Join-Path $badFolder $protectedOrphan)) 'An orphan in an unsafe owner folder was removed.'
    Assert-Storage (Test-Path -LiteralPath (Join-Path $foreignFolder $foreignBlob)) 'A blob in a manifest-less folder was removed.'

    # --- An oversized artifact is refused by length, never read on Apply -----
    # Its padded JSON would parse (trailing whitespace is legal) and its members
    # would protect the blob if the destructive reference sweep read it whole.
    $boundRoot = Join-Path $fixture 'bound'
    $null = [IO.Directory]::CreateDirectory($boundRoot)
    $boundOwner = New-SidecarArtifact -Directory $boundRoot -Name 'recovery-owner.bzmag'
    $boundBlobs = Join-Path $boundRoot 'recovery-owner.bzmag.blobs'
    $boundDigest = Write-Blob $boundBlobs ([Text.Encoding]::UTF8.GetBytes('oversized-reference-target'))
    $hugePath = Join-Path $boundRoot 'recovery-huge.bzmag'
    $hugeHead = '{"recovery":true,"baseline":{"members":{"x":{"sha256":"' + $boundDigest + '","size":1}}}}'
    $hugeStream = [IO.File]::Create($hugePath)
    try {
        $hugeHeadBytes = [Text.Encoding]::UTF8.GetBytes($hugeHead)
        $hugeStream.Write($hugeHeadBytes, 0, $hugeHeadBytes.Length)
        $spaceChunk = New-Object byte[] (1024 * 1024)
        for ($i = 0; $i -lt $spaceChunk.Length; $i++) { $spaceChunk[$i] = 32 }
        for ($i = 0; $i -lt 257; $i++) { $hugeStream.Write($spaceChunk, 0, $spaceChunk.Length) }
    } finally { $hugeStream.Dispose() }
    Assert-Storage ((Get-Item -LiteralPath $hugePath).Length -gt 256MB) 'The oversized artifact fixture is not over the bound.'
    $boundApplied = Invoke-InventoryJson -Arguments @('-Directory', $boundRoot, '-Apply', '-Confirm', '-Json')
    Assert-Storage (-not (Test-Path -LiteralPath (Join-Path $boundBlobs $boundDigest))) 'An oversized artifact protected an unreferenced blob (its bytes were read).'
    Assert-Storage ([int]$boundApplied.removed -eq 1) 'The oversized-artifact case removed an unexpected number of blobs.'

    # --- A4: same digest name, same length, only one correct payload ---------
    $crossRoot = Join-Path $fixture 'cross-file'
    $null = [IO.Directory]::CreateDirectory($crossRoot)
    $payload = [Text.Encoding]::UTF8.GetBytes('shared-digest-payload-bytes')
    $digest = Get-Sha256Hex $payload
    foreach ($name in @('recovery-one.bzmag', 'recovery-two.bzmag')) {
        $folder = Join-Path $crossRoot ($name + '.blobs')
        $null = [IO.Directory]::CreateDirectory($folder)
        $memberRecord = [ordered]@{ 'a.ter' = [ordered]@{ sha256 = $digest; size = [int64]$payload.Length } }
        $original = @{ 'a.ter' = $digest }
        $identity = Get-TestIdentity $original @{ 'a.ter' = @{ sha256 = $digest; size = [int64]$payload.Length } } @()
        $record = [ordered]@{
            schema = 2; recovery = $true; source = 'C:/maps/example/a.bzn'; originalFiles = $original
            baselineIdentity = $identity; recoveryClassification = 'COMPLETE_INDEPENDENT'
            baseline = [ordered]@{
                schema = 'bzmag.recovery-baseline/2'; storage = 'sidecar'; complete = $true
                limitBytes = [int64](256 * 1024 * 1024); totalBytes = [int64]$payload.Length
                members = $memberRecord; missing = @(); excluded = @(); blobDir = $name + '.blobs'
            }
        }
        [IO.File]::WriteAllText((Join-Path $crossRoot $name), ($record | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    }
    [IO.File]::WriteAllBytes((Join-Path (Join-Path $crossRoot 'recovery-one.bzmag.blobs') $digest), $payload)
    $corrupt = [byte[]]$payload.Clone()
    $corrupt[0] = $corrupt[0] -bxor 0x41
    [IO.File]::WriteAllBytes((Join-Path (Join-Path $crossRoot 'recovery-two.bzmag.blobs') $digest), $corrupt)
    $cross = Invoke-InventoryJson -Arguments @('-Directory', $crossRoot, '-Json')
    $corruptRow = @($cross.artifacts | Where-Object { $_.name -eq 'recovery-two.bzmag' })[0]
    Assert-Storage (@($corruptRow.problems).Count -ge 1) 'A second physical file with the same digest name reused the first file hash.'
    Assert-Storage (@($corruptRow.problems | Where-Object { $_ -like '*does not hash*' }).Count -eq 1) 'The corrupt duplicate was not identified independently.'
    Assert-Storage ([int64]$cross.unverifiedBytes -ge [int64]$payload.Length) 'Unverified material was not measured.'
    Assert-Storage ([int64]$cross.uniqueBlobBytes -eq [int64]$payload.Length) 'Verified unique content was counted incorrectly.'

    # --- Ownership: a manifest cannot claim another artifact's folder --------
    $ownerRoot = Join-Path $fixture 'ownership'
    $null = [IO.Directory]::CreateDirectory($ownerRoot)
    $owned = New-SidecarArtifact -Directory $ownerRoot -Name 'recovery-owned.bzmag'
    $ownedFolder = Join-Path $ownerRoot 'recovery-owned.bzmag.blobs'
    $ownedOrphan = Write-Blob $ownedFolder ([Text.Encoding]::UTF8.GetBytes('owned-orphan-bytes'))
    $record = Get-Content -LiteralPath $owned -Raw | ConvertFrom-Json
    $record.baseline.blobDir = 'recovery-owned.bzmag.blobs'
    $trespasser = Join-Path $ownerRoot 'recovery-trespasser.bzmag'
    $record | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $trespasser -Encoding UTF8
    # The trespasser has a different name but claims the owned folder.
    $ownerPlan = Invoke-InventoryJson -Arguments @('-Directory', $ownerRoot, '-Json')
    $trespasserRow = @($ownerPlan.artifacts | Where-Object { $_.name -eq 'recovery-trespasser.bzmag' })[0]
    Assert-Storage (@($trespasserRow.problems | Where-Object { $_ -like '*does not match the owning artifact*' }).Count -eq 1) 'A non-canonical sidecar folder claim was accepted.'
    $ownedOrphanRow = @($ownerPlan.orphans | Where-Object { $_.name -eq $ownedOrphan })[0]
    Assert-Storage (-not $ownedOrphanRow.removable) 'A folder claimed by multiple manifests stayed removable.'

    # --- Junction substitution in a sidecar folder ---------------------------
    $junctionRoot = Join-Path $fixture 'junction'
    $null = [IO.Directory]::CreateDirectory($junctionRoot)
    $junctionArtifact = New-SidecarArtifact -Directory $junctionRoot -Name 'recovery-j.bzmag'
    $junctionPath = Join-Path $junctionRoot 'recovery-j.bzmag.blobs'
    $realFolder = Join-Path $fixture 'foreign-target'
    $null = [IO.Directory]::CreateDirectory($realFolder)
    $foreignBytes = [Text.Encoding]::UTF8.GetBytes('foreign-junction-target-bytes')
    $foreignDigest = Write-Blob $realFolder $foreignBytes
    Remove-Item -LiteralPath $junctionPath -Recurse -Force
    $junctionCreated = $true
    try { New-Item -ItemType Junction -Path $junctionPath -Target $realFolder -ErrorAction Stop | Out-Null } catch { $junctionCreated = $false }
    if ($junctionCreated) {
        $junctionPlan = Invoke-InventoryJson -Arguments @('-Directory', $junctionRoot, '-Json')
        $junctionRow = @($junctionPlan.artifacts | Where-Object { $_.name -eq 'recovery-j.bzmag' })[0]
        Assert-Storage (@($junctionRow.problems | Where-Object { $_ -like '*reparse*' }).Count -ge 1) 'A junctioned sidecar folder was not refused.'
        $junctionOrphan = @($junctionPlan.orphans | Where-Object { $_.name -eq $foreignDigest })
        Assert-Storage ($junctionOrphan.Count -eq 0 -or -not $junctionOrphan[0].removable) 'An orphan behind a junction was removable.'
        $junctionApplied = Invoke-InventoryJson -Arguments @('-Directory', $junctionRoot, '-Apply', '-Confirm', '-Json')
        Assert-Storage ([int]$junctionApplied.removed -eq 0) 'Apply deleted through a junctioned sidecar folder.'
        Assert-Storage (Test-Path -LiteralPath (Join-Path $realFolder $foreignDigest)) 'Apply removed a foreign file through a junction.'
    }

    # --- Manifest replacement after planning ---------------------------------
    $manifestRoot = Join-Path $fixture 'manifest-replacement'
    $null = [IO.Directory]::CreateDirectory($manifestRoot)
    $manifestArtifact = New-SidecarArtifact -Directory $manifestRoot -Name 'recovery-m.bzmag'
    $manifestFolder = Join-Path $manifestRoot 'recovery-m.bzmag.blobs'
    $newBlobBytes = [Text.Encoding]::UTF8.GetBytes('later-referenced-blob-bytes')
    $newDigest = Write-Blob $manifestFolder $newBlobBytes
    $initial = Invoke-InventoryJson -Arguments @('-Directory', $manifestRoot, '-Json')
    Assert-Storage (@($initial.orphans | Where-Object { $_.name -eq $newDigest -and $_.removable }).Count -eq 1) 'The future-referenced blob was not planned as removable.'
    $record = Get-Content -LiteralPath $manifestArtifact -Raw | ConvertFrom-Json
    $record.baseline.members | Add-Member -NotePropertyName 'c.trn' -NotePropertyValue ([pscustomobject]@{ sha256 = $newDigest; size = [int64]$newBlobBytes.Length })
    $record.baseline.totalBytes = [int64]$record.baseline.totalBytes + [int64]$newBlobBytes.Length
    $record.originalFiles | Add-Member -NotePropertyName 'c.trn' -NotePropertyValue $newDigest
    $record | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestArtifact -Encoding UTF8
    $after = Invoke-InventoryJson -Arguments @('-Directory', $manifestRoot, '-Apply', '-Confirm', '-Json')
    Assert-Storage (Test-Path -LiteralPath (Join-Path $manifestFolder $newDigest)) 'Apply removed a blob that a replaced manifest now references.'

    # --- Live writer ownership protects that artifact's folder --------------
    $liveRoot = Join-Path $fixture 'live-writer'
    $null = [IO.Directory]::CreateDirectory($liveRoot)
    $liveArtifact = New-SidecarArtifact -Directory $liveRoot -Name 'recovery-live.bzmag'
    $liveFolder = Join-Path $liveRoot 'recovery-live.bzmag.blobs'
    $liveOrphan = Write-Blob $liveFolder ([Text.Encoding]::UTF8.GetBytes('live-writer-orphan-bytes'))
    $lockDir = Join-Path $liveRoot '.recovery-live.bzmag.lock'
    $null = [IO.Directory]::CreateDirectory($lockDir)
    $ownerPath = Join-Path $lockDir 'owner'
    [IO.File]::WriteAllText($ownerPath, '{"schema":1,"pid":1,"token":"live"}')
    $ownerHandle = [IO.File]::Open($ownerPath, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        $livePlan = Invoke-InventoryJson -Arguments @('-Directory', $liveRoot, '-Json')
        $liveOrphanRow = @($livePlan.orphans | Where-Object { $_.name -eq $liveOrphan })[0]
        Assert-Storage (-not $liveOrphanRow.removable) 'A blob owned by a live writer was removable.'
    } finally {
        $ownerHandle.Close()
    }
    $released = Invoke-InventoryJson -Arguments @('-Directory', $liveRoot, '-Json')
    $liveOrphanRow = @($released.orphans | Where-Object { $_.name -eq $liveOrphan })[0]
    Assert-Storage ($liveOrphanRow.removable) 'A stale lock folder still blocked cleanup.'

    # --- Blob replacement between the fresh inventory and apply --------------
    $barrierRoot = Join-Path $fixture 'blob-replaced'
    $null = [IO.Directory]::CreateDirectory($barrierRoot)
    $barrierArtifact = New-SidecarArtifact -Directory $barrierRoot -Name 'recovery-barrier.bzmag'
    $barrierFolder = Join-Path $barrierRoot 'recovery-barrier.bzmag.blobs'
    $barrierOrphan = Write-Blob $barrierFolder ([Text.Encoding]::UTF8.GetBytes('barrier-orphan-bytes'))
    $readyPath = Join-Path $fixture 'storage-ready.txt'
    $goPath = Join-Path $fixture 'storage-go.txt'
    $outPath = Join-Path $fixture 'storage-out.json'
    $errPath = Join-Path $fixture 'storage-err.txt'
    $env:BZMAG_RECOVERY_TEST_STORAGE_PLAN_READY = $readyPath
    $env:BZMAG_RECOVERY_TEST_STORAGE_PLAN_GO = $goPath
    try {
        $process = Start-Process -FilePath 'powershell' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $inventoryTool,
            '-Directory', $barrierRoot, '-Apply', '-Confirm', '-Json'
        ) -PassThru -WindowStyle Hidden -RedirectStandardOutput $outPath -RedirectStandardError $errPath
        $deadline = [DateTime]::UtcNow.AddSeconds(30)
        while (-not (Test-Path -LiteralPath $readyPath) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 25 }
        Assert-Storage (Test-Path -LiteralPath $readyPath) 'The storage cleanup never reached the plan barrier.'
        (Get-Item -LiteralPath (Join-Path $barrierFolder $barrierOrphan)).LastWriteTimeUtc = [DateTime]::UtcNow.AddMinutes(-5)
        [IO.File]::WriteAllText($goPath, 'GO', [Text.Encoding]::UTF8)
        $null = $process.WaitForExit(60000)
    } finally {
        Remove-Item Env:BZMAG_RECOVERY_TEST_STORAGE_PLAN_READY -ErrorAction SilentlyContinue
        Remove-Item Env:BZMAG_RECOVERY_TEST_STORAGE_PLAN_GO -ErrorAction SilentlyContinue
    }
    $barrierApplied = Get-Content -LiteralPath $outPath -Raw | ConvertFrom-Json
    Assert-Storage (Test-Path -LiteralPath (Join-Path $barrierFolder $barrierOrphan)) 'A blob replaced after the fresh inventory was deleted.'
    Assert-Storage (@($barrierApplied.errors | Where-Object { $_ -like '*changed after inventory*' }).Count -eq 1) 'The in-flight blob replacement was not reported.'

    # --- Failed deletion is reported and retry converges --------------------
    $failedRoot = Join-Path $fixture 'failed-delete'
    $null = [IO.Directory]::CreateDirectory($failedRoot)
    $failedArtifact = New-SidecarArtifact -Directory $failedRoot -Name 'recovery-f.bzmag'
    $failedFolder = Join-Path $failedRoot 'recovery-f.bzmag.blobs'
    $failedBlob = Write-Blob $failedFolder ([Text.Encoding]::UTF8.GetBytes('failed-delete-orphan'))
    $held = [IO.File]::Open((Join-Path $failedFolder $failedBlob), [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try {
        $failedApply = Invoke-InventoryJson -Arguments @('-Directory', $failedRoot, '-Apply', '-Confirm', '-Json')
    } finally {
        $held.Close()
    }
    Assert-Storage (Test-Path -LiteralPath (Join-Path $failedFolder $failedBlob)) 'A locked orphan was deleted despite the failure.'
    Assert-Storage (@($failedApply.errors).Count -ge 1) 'The failed deletion was not reported.'
    $retried = Invoke-InventoryJson -Arguments @('-Directory', $failedRoot, '-Apply', '-Confirm', '-Json')
    Assert-Storage (-not (Test-Path -LiteralPath (Join-Path $failedFolder $failedBlob))) 'A retried cleanup did not remove the now-deletable orphan.'

    # --- Junction root is refused for destructive cleanup -------------------
    $realRoot = Join-Path $fixture 'root-real'
    $null = [IO.Directory]::CreateDirectory($realRoot)
    New-SidecarArtifact -Directory $realRoot -Name 'recovery-r.bzmag' | Out-Null
    $rootLink = Join-Path $fixture 'root-link'
    $rootLinkCreated = $true
    try { New-Item -ItemType Junction -Path $rootLink -Target $realRoot -ErrorAction Stop | Out-Null } catch { $rootLinkCreated = $false }
    if ($rootLinkCreated) {
        Invoke-InventoryExpectFailure -Arguments @('-Directory', $rootLink, '-Apply', '-Confirm', '-Json') 'Cleanup through a junction root'
    }

    Write-Output ('PASS: {0} recovery storage inventory checks ({1})' -f $checks, $fixture)
} finally {
    if (Test-Path -LiteralPath $fixture) {
        # Delete junctions without recursing into their targets first.
        foreach ($dir in @(Get-ChildItem -LiteralPath $fixture -Directory -Recurse -Force -ErrorAction SilentlyContinue)) {
            if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                [IO.Directory]::Delete($dir.FullName, $false)
            }
        }
        Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue
    }
}
