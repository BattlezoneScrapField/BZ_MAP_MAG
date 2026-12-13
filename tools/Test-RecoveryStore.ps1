[CmdletBinding()]
param(
    [string] $Godot = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe'
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$storeTool = Join-Path $PSScriptRoot 'RecoveryStore.ps1'
$canonicalValidator = Join-Path $repo 'BZ_MAP_MAG.exe'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-recovery-store-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($fixture)
$brave = Join-Path $repo 'map_references/Brave Lil Toaster/braveliltoaster.bzn'
$checks = 0

function Assert-Store([bool] $Condition, [string] $Message) {
    $script:checks += 1
    if (-not $Condition) { throw $Message }
}

function Get-Sha256Hex([byte[]] $Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}

function Get-TextSha256([string] $Text) { return Get-Sha256Hex ([Text.Encoding]::UTF8.GetBytes($Text)) }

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

function Invoke-Store([hashtable] $Arguments) {
    $text = & $storeTool @Arguments
    return ($text | ConvertFrom-Json)
}

function New-SidecarVariant([string] $TemplatePath, [string] $TargetPath) {
    Copy-Item -LiteralPath $TemplatePath -Destination $TargetPath -Force
    $record = Get-Content -LiteralPath $TargetPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $blobDir = (Split-Path -Leaf $TargetPath) + '.blobs'
    $blobFolder = Join-Path (Split-Path -Parent $TargetPath) $blobDir
    $null = [IO.Directory]::CreateDirectory($blobFolder)
    $original = @{}
    foreach ($property in @($record.originalFiles.PSObject.Properties)) { $original[[string]$property.Name] = [string]$property.Value }
    $memberEntries = @{}
    $memberRecord = [ordered]@{}
    foreach ($property in @($record.baseline.members.PSObject.Properties)) {
        $name = [string]$property.Name
        $bytes = [Convert]::FromBase64String([string]$property.Value.base64)
        $digest = Get-Sha256Hex $bytes
        [IO.File]::WriteAllBytes((Join-Path $blobFolder $digest), $bytes)
        $memberEntries[$name] = @{ sha256 = $digest; size = [int64]$bytes.Length }
        $memberRecord[$name] = [ordered]@{ sha256 = $digest; size = [int64]$bytes.Length }
    }
    $record.baseline.members = [pscustomobject]$memberRecord
    $record.baseline.schema = 'bzmag.recovery-baseline/2'
    $record.baseline.storage = 'sidecar'
    if ($null -ne $record.baseline.PSObject.Properties['blobDir']) { $record.baseline.blobDir = $blobDir }
    else { $record.baseline | Add-Member -NotePropertyName blobDir -NotePropertyValue $blobDir }
    $record.baseline.limitBytes = [int64](256 * 1024 * 1024)
    $excluded = @($record.baseline.excluded)
    $record.baselineIdentity = Get-TestIdentity $original $memberEntries $excluded
    [IO.File]::WriteAllText($TargetPath, ($record | ConvertTo-Json -Depth 20), [Text.Encoding]::UTF8)
    return $TargetPath
}

try {
    if (-not (Test-Path -LiteralPath $canonicalValidator -PathType Leaf)) { throw 'Build BZ_MAP_MAG.exe first (tools/Build-Desktop.ps1 -ToRoot).' }
    $templateScratch = Join-Path $fixture 'template'
    $null = [IO.Directory]::CreateDirectory($templateScratch)
    $templateLog = Join-Path $fixture 'template.log'
    $null = & $Godot --headless --path (Join-Path $repo 'app') --script res://tests/recovery_validation.gd -- $brave $templateScratch 2>&1 | Tee-Object -FilePath $templateLog
    # NS14 E3 false-green guard: canonical acceptance predicate (exit 0,
    # FAILURES: 0 sentinel, zero SCRIPT ERROR). T-193 shape failures must not
    # pass silently through this secondary entrypoint either.
    $templateLines = @(Get-Content -LiteralPath $templateLog)
    if ($LASTEXITCODE -ne 0 -or ($templateLines -match 'SCRIPT ERROR').Count -gt 0 -or -not ($templateLines -contains 'FAILURES: 0')) {
        throw "Template oracle failed the canonical predicate (exit=$LASTEXITCODE, scriptErrors=$(@($templateLines -match 'SCRIPT ERROR').Count)). Log: $templateLog"
    }
    $template = Join-Path $templateScratch 'recovery-t116.bzmag'
    Assert-Store (Test-Path -LiteralPath $template -PathType Leaf) 'The template oracle produced no recovery artifact.'
    $artifacts = Join-Path $fixture 'artifacts'
    $null = [IO.Directory]::CreateDirectory($artifacts)
    $embeddedA = Join-Path $artifacts 'a.bzmag'
    Copy-Item -LiteralPath $template -Destination $embeddedA -Force
    $embeddedB = Join-Path $artifacts 'b.bzmag'
    Copy-Item -LiteralPath $template -Destination $embeddedB -Force
    [IO.File]::AppendAllText($embeddedB, ' ')
    $sidecar = New-SidecarVariant $template (Join-Path $artifacts 'side.bzmag')

    # T-155: a declared sidecar folder named like a Windows device must be
    # refused before the canonical validator or any path operation sees it.
    $reserved = Join-Path $artifacts 'reserved.bzmag'
    Copy-Item -LiteralPath $sidecar -Destination $reserved -Force
    $reservedRecord = Get-Content -LiteralPath $reserved -Raw -Encoding UTF8 | ConvertFrom-Json
    $reservedRecord.baseline.blobDir = 'CON'
    [IO.File]::WriteAllText($reserved, ($reservedRecord | ConvertTo-Json -Depth 20), [Text.Encoding]::UTF8)
    $storeReserved = Join-Path $fixture 'store-reserved'
    $reservedRefused = $false
    try { $null = & $storeTool -Action Add -Store $storeReserved -Artifact $reserved -CanonicalValidator $canonicalValidator -Json } catch { $reservedRefused = $true }
    Assert-Store $reservedRefused 'A reserved sidecar folder name was not refused.'
    $reservedList = Invoke-Store @{ Action = 'List'; Store = $storeReserved; Json = $true }
    Assert-Store (@($reservedList.snapshots).Count -eq 0) 'A reserved-name artifact left a snapshot.'

    # T-157: an oversized artifact is refused before any JSON read.
    $huge = Join-Path $artifacts 'huge.bzmag'
    $hugeStream = [IO.File]::Open($huge, [IO.FileMode]::Create)
    try { $hugeStream.SetLength(70MB) } finally { $hugeStream.Close() }
    $hugeRefused = $false
    try { $null = & $storeTool -Action Add -Store $storeReserved -Artifact $huge -CanonicalValidator $canonicalValidator -Json } catch { $hugeRefused = $true }
    Assert-Store $hugeRefused 'An oversized artifact was not refused before parsing.'
    Remove-Item -LiteralPath $huge -Force

    $storeA = Join-Path $fixture 'store-a'
    $addA = Invoke-Store @{ Action = 'Add'; Store = $storeA; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ([string]$addA.artifactSha -match '^[0-9a-f]{64}$') 'Add did not return the artifact digest.'
    $addRepeat = Invoke-Store @{ Action = 'Add'; Store = $storeA; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ($addRepeat.existing -eq $true) 'Re-adding the same artifact was not idempotent.'
    Start-Sleep -Milliseconds 50
    $addB = Invoke-Store @{ Action = 'Add'; Store = $storeA; Artifact = $embeddedB; CanonicalValidator = $canonicalValidator; Json = $true }
    Start-Sleep -Milliseconds 50
    $addSide = Invoke-Store @{ Action = 'Add'; Store = $storeA; Artifact = $sidecar; CanonicalValidator = $canonicalValidator; Json = $true }
    $verifyA = Invoke-Store @{ Action = 'Verify'; Store = $storeA; Json = $true }
    Assert-Store ($verifyA.ok -eq $true -and @($verifyA.problems).Count -eq 0) 'The store did not verify cleanly after Add.'
    $listA = Invoke-Store @{ Action = 'List'; Store = $storeA; Json = $true }
    Assert-Store (@($listA.snapshots).Count -eq 3) 'The store did not record three distinct snapshots.'
    Assert-Store ([int64]$listA.measure.logicalMemberBytes -gt 0 -and [int64]$listA.measure.uniqueReferencedBlobBytes -gt 0) 'The store did not measure logical and unique blob bytes.'

    $gcBefore = Invoke-Store @{ Action = 'GcPlan'; Store = $storeA; Keep = 1; Json = $true }
    Assert-Store (@($gcBefore.candidateSnapshots).Count -eq 2) 'GcPlan did not mark the two older snapshots as candidates.'
    $retain = Invoke-Store @{ Action = 'Retain'; Store = $storeA; Artifact = [string]$addA.artifactSha; Json = $true }
    Assert-Store ($retain.retained -eq $true) 'Retain did not mark the snapshot.'
    $gcAfter = Invoke-Store @{ Action = 'GcPlan'; Store = $storeA; Keep = 1; Json = $true }
    Assert-Store (@($gcAfter.candidateSnapshots | Where-Object { $_.artifactSha -eq [string]$addA.artifactSha }).Count -eq 0) 'A retained snapshot remained a GC candidate.'
    Assert-Store ($gcAfter.destructive -eq $false -and $gcAfter.applied -eq $false) 'GcPlan claimed a destructive effect.'
    $objectPath = Join-Path (Join-Path (Join-Path $storeA 'objects') ([string]$addA.artifactSha).Substring(0, 2)) ([string]$addA.artifactSha)
    Assert-Store (Test-Path -LiteralPath $objectPath -PathType Leaf) 'The store did not publish the artifact object.'

    # Export the sidecar snapshot and import it into a second store.
    $bundleDir = Join-Path $fixture 'bundle'
    $exported = Invoke-Store @{ Action = 'Export'; Store = $storeA; Artifact = [string]$addSide.artifactSha; Destination = $bundleDir; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ($exported.schema -eq 'bzmag.recovery-bundle/2') 'Store export produced no bundle manifest.'
    Assert-Store (Test-Path -LiteralPath (Join-Path $bundleDir 'bundle.json') -PathType Leaf) 'Store export published no bundle.json.'
    $storeB = Join-Path $fixture 'store-b'
    $imported = Invoke-Store @{ Action = 'Import'; Store = $storeB; Bundle = $bundleDir; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ($imported.existing -eq $false) 'Import did not publish a new snapshot.'
    $verifyB = Invoke-Store @{ Action = 'Verify'; Store = $storeB; Json = $true }
    Assert-Store ($verifyB.ok -eq $true) 'The imported store did not verify.'

    # Copy-only migration from a legacy folder.
    $legacy = Join-Path $fixture 'legacy'
    $null = [IO.Directory]::CreateDirectory($legacy)
    $legacyArtifact = Join-Path $legacy 'recovery-migrate.bzmag'
    Copy-Item -LiteralPath $template -Destination $legacyArtifact -Force
    [IO.File]::WriteAllText(($legacyArtifact + '.retain'), 'retain')
    $migrationPlan = Invoke-Store @{ Action = 'MigratePlan'; Store = $storeA; Source = $legacy; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ([int]$migrationPlan.eligible -eq 1) 'MigratePlan did not find the complete legacy artifact.'
    $migrateNoConfirm = $false
    try { $null = & $storeTool -Action Migrate -Store $storeA -Source $legacy -Apply -CanonicalValidator $canonicalValidator -Json } catch { $migrateNoConfirm = $true }
    Assert-Store $migrateNoConfirm 'Migrate -Apply without -Confirm did not refuse.'
    $migrated = Invoke-Store @{ Action = 'Migrate'; Store = $storeA; Source = $legacy; Apply = $true; Confirm = $true; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store (@($migrated.migrated).Count -eq 1) 'Migrate did not copy the eligible artifact.'
    Assert-Store (Test-Path -LiteralPath $legacyArtifact -PathType Leaf) 'Migrate deleted or moved the legacy source.'
    $migratedSha = [string](@($migrated.migrated)[0])
    Assert-Store (Test-Path -LiteralPath (Join-Path $storeA ('retained/' + $migratedSha)) -PathType Leaf) 'Migrate did not carry the retain marker.'

    # Two concurrent Adds of one artifact must produce one valid snapshot.
    $storeC = Join-Path $fixture 'store-c'
    $out1 = Join-Path $fixture 'add-1.json'
    $out2 = Join-Path $fixture 'add-2.json'
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $storeTool, '-Action', 'Add', '-Store', $storeC, '-Artifact', $embeddedA, '-CanonicalValidator', $canonicalValidator, '-Json')
    $p1 = Start-Process -FilePath 'powershell' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput $out1 -RedirectStandardError ($out1 + '.err')
    $p2 = Start-Process -FilePath 'powershell' -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput $out2 -RedirectStandardError ($out2 + '.err')
    $null = $p1.WaitForExit(180000)
    $null = $p2.WaitForExit(180000)
    $text1 = if (Test-Path -LiteralPath $out1) { Get-Content -LiteralPath $out1 -Raw } else { '' }
    $text2 = if (Test-Path -LiteralPath $out2) { Get-Content -LiteralPath $out2 -Raw } else { '' }
    Assert-Store (($text1 -match 'artifactSha') -and ($text2 -match 'artifactSha')) 'A concurrent Add failed.'
    $verifyC = Invoke-Store @{ Action = 'Verify'; Store = $storeC; Json = $true }
    $listC = Invoke-Store @{ Action = 'List'; Store = $storeC; Json = $true }
    Assert-Store ($verifyC.ok -eq $true -and @($listC.snapshots).Count -eq 1) 'Concurrent Adds produced a malformed store.'

    # A loader-rejected artifact is refused without leaving a manifest.
    $badArtifact = Join-Path $artifacts 'bad.bzmag'
    [IO.File]::WriteAllText($badArtifact, '{"schema":2,"recovery":true,', [Text.Encoding]::UTF8)
    $badRefused = $false
    try { $null = & $storeTool -Action Add -Store $storeC -Artifact $badArtifact -CanonicalValidator $canonicalValidator -Json } catch { $badRefused = $true }
    Assert-Store $badRefused 'Add accepted a non-canonical artifact.'
    $listC2 = Invoke-Store @{ Action = 'List'; Store = $storeC; Json = $true }
    Assert-Store (@($listC2.snapshots).Count -eq 1) 'A failed Add left a snapshot manifest.'

    # P0: a failed writer must never roll back a blob another writer adopted.
    # Writer A publishes the first shared blob, then pauses. Writer B adopts that
    # blob in a complete snapshot. Writer A resumes and fails on a blocked object
    # path; B must stay independently recoverable.
    $storeD = Join-Path $fixture 'store-rollback-blob'
    $ready = Join-Path $fixture 'publish-ready'
    $go = Join-Path $fixture 'publish-go'
    $outA = Join-Path $fixture 'rollback-a.json'
    $outB = Join-Path $fixture 'rollback-b.json'
    $shaA = Get-Sha256Hex ([IO.File]::ReadAllBytes($embeddedA))
    $blockedObject = Join-Path (Join-Path (Join-Path $storeD 'objects') $shaA.Substring(0, 2)) $shaA
    $null = [IO.Directory]::CreateDirectory($blockedObject)
    $cmdA = Join-Path $fixture 'run-writer-a.cmd'
    [IO.File]::WriteAllLines($cmdA, @(
        '@echo off',
        ('set "BZMAG_RECOVERY_STORE_TEST_PUBLISH_READY=' + $ready + '"'),
        ('set "BZMAG_RECOVERY_STORE_TEST_PUBLISH_GO=' + $go + '"'),
        ('powershell -NoProfile -ExecutionPolicy Bypass -File "' + $storeTool + '" -Action Add -Store "' + $storeD + '" -Artifact "' + $embeddedA + '" -CanonicalValidator "' + $canonicalValidator + '" -Json > "' + $outA + '" 2> "' + $outA + '.err"')
    ), [Text.Encoding]::ASCII)
    $writerA = Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', $cmdA -WindowStyle Hidden -PassThru
    $barrierDeadline = [DateTime]::UtcNow.AddSeconds(180)
    while (-not (Test-Path -LiteralPath $ready -PathType Leaf) -and [DateTime]::UtcNow -lt $barrierDeadline -and -not $writerA.HasExited) {
        Start-Sleep -Milliseconds 50
    }
    Assert-Store (Test-Path -LiteralPath $ready -PathType Leaf) 'Writer A never reached the publication barrier.'
    $writerB = Start-Process -FilePath 'powershell' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $storeTool, '-Action', 'Add', '-Store', $storeD, '-Artifact', $embeddedB, '-CanonicalValidator', $canonicalValidator, '-Json') -WindowStyle Hidden -PassThru -RedirectStandardOutput $outB -RedirectStandardError ($outB + '.err')
    $null = $writerB.WaitForExit(180000)
    $textB = if (Test-Path -LiteralPath $outB) { Get-Content -LiteralPath $outB -Raw } else { '' }
    Assert-Store ($textB -match 'artifactSha') 'Writer B could not publish a snapshot referencing the shared blob.'
    $shaB = [string](($textB | ConvertFrom-Json).artifactSha)
    [IO.File]::WriteAllText($go, 'GO', [Text.Encoding]::UTF8)
    $null = $writerA.WaitForExit(180000)
    Assert-Store ($writerA.ExitCode -ne 0) 'Writer A did not fail after the induced publication fault.'
    $verifyD = Invoke-Store @{ Action = 'Verify'; Store = $storeD; Json = $true }
    Assert-Store ($verifyD.ok -eq $true) 'Writer A rollback removed a concurrently adopted immutable blob.'
    $bundleD = Join-Path $fixture 'bundle-rollback'
    $exportD = Invoke-Store @{ Action = 'Export'; Store = $storeD; Artifact = $shaB; Destination = $bundleD; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ($exportD.schema -eq 'bzmag.recovery-bundle/2') 'Writer B could not export after writer A rollback.'
    $storeE = Join-Path $fixture 'store-rollback-import'
    $importD = Invoke-Store @{ Action = 'Import'; Store = $storeE; Bundle = $bundleD; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ($importD.existing -eq $false) 'Writer B bundle import did not publish a snapshot.'
    $verifyE = Invoke-Store @{ Action = 'Verify'; Store = $storeE; Json = $true }
    Assert-Store ($verifyE.ok -eq $true) 'Writer B bundle did not survive independent reconstruction.'

    # P0: a failed writer must not remove the artifact object (or its blobs) it
    # published. The manifest path is blocked, so writer A fails after object
    # publication; the retained payload must let writer B retry and verify.
    $storeF = Join-Path $fixture 'store-rollback-object'
    $blockedManifest = Join-Path (Join-Path $storeF 'snapshots') ($shaA + '.json')
    $null = [IO.Directory]::CreateDirectory((Join-Path $storeF 'snapshots'))
    [IO.File]::WriteAllText($blockedManifest, ('{"artifactSha":"' + ('0' * 64) + '"}'), [Text.Encoding]::UTF8)
    $objectRefused = $false
    try { $null = & $storeTool -Action Add -Store $storeF -Artifact $embeddedA -CanonicalValidator $canonicalValidator -Json } catch { $objectRefused = $true }
    Assert-Store $objectRefused 'Writer A did not fail at the blocked manifest path.'
    $objectPathF = Join-Path (Join-Path (Join-Path $storeF 'objects') $shaA.Substring(0, 2)) $shaA
    Assert-Store (Test-Path -LiteralPath $objectPathF -PathType Leaf) 'A failed writer removed its published artifact object.'
    $blobsF = @(Get-ChildItem -LiteralPath (Join-Path $storeF 'blobs') -File -Recurse -Force -ErrorAction SilentlyContinue)
    Assert-Store ($blobsF.Count -gt 0) 'A failed writer removed its published blobs.'
    Remove-Item -LiteralPath $blockedManifest -Force
    $retryF = Invoke-Store @{ Action = 'Add'; Store = $storeF; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ($retryF.existing -eq $false) 'Writer B retry reused no retained payload.'
    $verifyF = Invoke-Store @{ Action = 'Verify'; Store = $storeF; Json = $true }
    Assert-Store ($verifyF.ok -eq $true) 'Retained payloads did not produce an independently verifiable snapshot.'

    # T-134: every component and relevant ancestor is physical. A junction,
    # foreign root entry or shard reparse refuses the store and never damages
    # the external target.
    $storeG = Join-Path $fixture 'store-foreign'
    $null = Invoke-Store @{ Action = 'Add'; Store = $storeG; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    [IO.File]::WriteAllText((Join-Path $storeG 'foreign.txt'), 'foreign', [Text.Encoding]::UTF8)
    $foreignRefused = $false
    try { $null = Invoke-Store @{ Action = 'List'; Store = $storeG; Json = $true } } catch { $foreignRefused = $true }
    Assert-Store $foreignRefused 'A foreign store-root entry was not refused.'

    $sentinel = Join-Path $fixture 'sentinel'
    $null = [IO.Directory]::CreateDirectory($sentinel)
    $sentinelFile = Join-Path $sentinel 'keep.txt'
    [IO.File]::WriteAllText($sentinelFile, 'sentinel', [Text.Encoding]::UTF8)

    $storeH = Join-Path $fixture 'store-junction-blobs'
    $null = Invoke-Store @{ Action = 'Add'; Store = $storeH; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    Remove-Item -LiteralPath (Join-Path $storeH 'blobs') -Recurse -Force
    $null = New-Item -ItemType Junction -Path (Join-Path $storeH 'blobs') -Target $sentinel
    $junctionRefused = $false
    try { $null = Invoke-Store @{ Action = 'List'; Store = $storeH; Json = $true } } catch { $junctionRefused = $true }
    Assert-Store $junctionRefused 'A junctioned blobs component was not refused.'
    Assert-Store (Test-Path -LiteralPath $sentinelFile) 'Refusing a junctioned component removed the external sentinel.'

    $realParent = Join-Path $fixture 'real-parent'
    $null = [IO.Directory]::CreateDirectory($realParent)
    $null = Invoke-Store @{ Action = 'Add'; Store = (Join-Path $realParent 'store'); Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    $linkedParent = Join-Path $fixture 'linked-parent'
    $null = New-Item -ItemType Junction -Path $linkedParent -Target $realParent
    $ancestorRefused = $false
    try { $null = Invoke-Store @{ Action = 'List'; Store = (Join-Path $linkedParent 'store'); Json = $true } } catch { $ancestorRefused = $true }
    Assert-Store $ancestorRefused 'A store reached through a junctioned ancestor was not refused.'

    $storeI = Join-Path $fixture 'store-junction-shard'
    $null = Invoke-Store @{ Action = 'Add'; Store = $storeI; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    $shard = @(Get-ChildItem -LiteralPath (Join-Path $storeI 'blobs') -Directory -Force)[0]
    $shardName = $shard.Name
    $shardTarget = Join-Path $fixture ('shard-target-' + $shardName)
    $null = [IO.Directory]::CreateDirectory($shardTarget)
    $shardSentinel = Join-Path $shardTarget 'keep.txt'
    [IO.File]::WriteAllText($shardSentinel, 'sentinel', [Text.Encoding]::UTF8)
    Remove-Item -LiteralPath $shard.FullName -Recurse -Force
    $null = New-Item -ItemType Junction -Path $shard.FullName -Target $shardTarget
    $shardRefused = $false
    try { $null = Invoke-Store @{ Action = 'List'; Store = $storeI; Json = $true } } catch { $shardRefused = $true }
    Assert-Store $shardRefused 'A junctioned blob shard was not refused.'
    Assert-Store (Test-Path -LiteralPath $shardSentinel) 'Refusing a junctioned shard removed the external sentinel.'

    # T-135: Verify-Store must prove full manifest correspondence, not only the
    # hashes of the members a damaged manifest still lists.
    $storeT = Join-Path $fixture 'store-tamper-no-members'
    Copy-Item -LiteralPath $storeA -Destination $storeT -Recurse -Force
    $manifestT = Join-Path (Join-Path $storeT 'snapshots') ($shaA + '.json')
    $recordT = Get-Content -LiteralPath $manifestT -Raw -Encoding UTF8 | ConvertFrom-Json
    $recordT.PSObject.Properties.Remove('members')
    [IO.File]::WriteAllText($manifestT, ($recordT | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    $verifyT = Invoke-Store @{ Action = 'Verify'; Store = $storeT; Json = $true }
    Assert-Store ($verifyT.ok -eq $false) 'A manifest with no members dictionary verified ok.'
    Assert-Store (@($verifyT.problems | Where-Object { $_.problem -like '*no members dictionary*' }).Count -ge 1) 'The missing members dictionary was not reported.'

    $storeT = Join-Path $fixture 'store-tamper-source'
    Copy-Item -LiteralPath $storeA -Destination $storeT -Recurse -Force
    $manifestT = Join-Path (Join-Path $storeT 'snapshots') ($shaA + '.json')
    $recordT = Get-Content -LiteralPath $manifestT -Raw -Encoding UTF8 | ConvertFrom-Json
    $recordT.source = 'C:\not-the-source\map.bzn'
    [IO.File]::WriteAllText($manifestT, ($recordT | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    $verifyT = Invoke-Store @{ Action = 'Verify'; Store = $storeT; Json = $true }
    Assert-Store ($verifyT.ok -eq $false) 'An altered manifest source verified ok.'
    Assert-Store (@($verifyT.problems | Where-Object { $_.problem -like '*source identity*' }).Count -ge 1) 'The altered source was not reported.'

    $storeT = Join-Path $fixture 'store-tamper-class'
    Copy-Item -LiteralPath $storeA -Destination $storeT -Recurse -Force
    $manifestT = Join-Path (Join-Path $storeT 'snapshots') ($shaA + '.json')
    $recordT = Get-Content -LiteralPath $manifestT -Raw -Encoding UTF8 | ConvertFrom-Json
    $recordT.classification = 'PARTIAL'
    [IO.File]::WriteAllText($manifestT, ($recordT | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    $verifyT = Invoke-Store @{ Action = 'Verify'; Store = $storeT; Json = $true }
    Assert-Store ($verifyT.ok -eq $false) 'An altered manifest classification verified ok.'

    $storeT = Join-Path $fixture 'store-tamper-filename'
    Copy-Item -LiteralPath $storeA -Destination $storeT -Recurse -Force
    $manifestT = Join-Path (Join-Path $storeT 'snapshots') ($shaA + '.json')
    Rename-Item -LiteralPath $manifestT -NewName ('wrong-' + $shaA + '.json')
    $verifyT = Invoke-Store @{ Action = 'Verify'; Store = $storeT; Json = $true }
    Assert-Store ($verifyT.ok -eq $false) 'A manifest with the wrong filename verified ok.'
    Assert-Store (@($verifyT.problems | Where-Object { $_.problem -like '*filename*' }).Count -ge 1) 'The wrong manifest filename was not reported.'

    $storeT = Join-Path $fixture 'store-tamper-member-digest'
    Copy-Item -LiteralPath $storeA -Destination $storeT -Recurse -Force
    $manifestT = Join-Path (Join-Path $storeT 'snapshots') ($shaA + '.json')
    $recordT = Get-Content -LiteralPath $manifestT -Raw -Encoding UTF8 | ConvertFrom-Json
    $firstMember = @($recordT.members.PSObject.Properties)[0]
    $firstMember.Value.sha256 = ('0' * 64)
    [IO.File]::WriteAllText($manifestT, ($recordT | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    $verifyT = Invoke-Store @{ Action = 'Verify'; Store = $storeT; Json = $true }
    Assert-Store ($verifyT.ok -eq $false) 'A manifest member digest contradicting the artifact verified ok.'
    Assert-Store (@($verifyT.problems | Where-Object { $_.problem -like '*disagrees with the artifact object*' }).Count -ge 1) 'The contradictory member digest was not reported.'

    # The untouched store still verifies cleanly.
    $verifyA2 = Invoke-Store @{ Action = 'Verify'; Store = $storeA; Json = $true }
    Assert-Store ($verifyA2.ok -eq $true) 'Manifest tampering in copied stores affected the source store.'

    # T-136: only genuinely recoverable snapshots consume complete-recovery
    # retention slots, and orphan claims require complete enumeration.
    $storeGc = Join-Path $fixture 'store-gc-complete'
    Copy-Item -LiteralPath $storeA -Destination $storeGc -Recurse -Force
    $orphanDigest = ('f' * 64)
    $orphanFolder = Join-Path (Join-Path $storeGc 'blobs') 'ff'
    $null = [IO.Directory]::CreateDirectory($orphanFolder)
    [IO.File]::WriteAllText((Join-Path $orphanFolder $orphanDigest), 'orphan', [Text.Encoding]::UTF8)
    $gcClean = Invoke-Store @{ Action = 'GcPlan'; Store = $storeGc; Keep = 1; Json = $true }
    Assert-Store ($gcClean.enumerationComplete -eq $true) 'A clean store reported incomplete GC enumeration.'
    Assert-Store (@($gcClean.orphanBlobs | Where-Object { $_.sha256 -eq $orphanDigest }).Count -eq 1) 'A clean store did not identify the unreferenced blob.'

    $sideSha = [string]$addSide.artifactSha
    $sideManifest = Join-Path (Join-Path $storeGc 'snapshots') ($sideSha + '.json')
    $sideRecord = Get-Content -LiteralPath $sideManifest -Raw -Encoding UTF8 | ConvertFrom-Json
    $sideRecord.PSObject.Properties.Remove('members')
    [IO.File]::WriteAllText($sideManifest, ($sideRecord | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    $gcCorrupt = Invoke-Store @{ Action = 'GcPlan'; Store = $storeGc; Keep = 1; Json = $true }
    Assert-Store ($gcCorrupt.enumerationComplete -eq $false) 'A corrupt manifest did not make GC enumeration incomplete.'
    Assert-Store (@($gcCorrupt.orphanBlobs).Count -eq 0) 'An incomplete enumeration still claimed orphan blobs.'
    $protected = @($gcCorrupt.protectedSnapshots)
    Assert-Store ($protected -notcontains $sideSha) 'A corrupt manifest consumed a complete-recovery retention slot.'
    Assert-Store ($protected -contains [string]$addB.artifactSha) 'The newest genuinely recoverable complete recovery was not protected.'
    Assert-Store (@($gcCorrupt.candidateSnapshots | Where-Object { $_.artifactSha -eq $sideSha }).Count -eq 1) 'The corrupt snapshot was not a GC candidate.'
    [IO.File]::WriteAllText((Join-Path (Join-Path $storeGc 'retained') $sideSha), 'retain', [Text.Encoding]::UTF8)
    $gcRetained = Invoke-Store @{ Action = 'GcPlan'; Store = $storeGc; Keep = 1; Json = $true }
    Assert-Store (@($gcRetained.candidateSnapshots | Where-Object { $_.artifactSha -eq $sideSha }).Count -eq 0) 'An explicitly retained corrupt snapshot stayed a GC candidate.'
    Assert-Store (@($gcRetained.protectedSnapshots) -contains $sideSha) 'An explicitly retained corrupt snapshot was not protected.'

    $storeFlight = Join-Path $fixture 'store-gc-inflight'
    Copy-Item -LiteralPath $storeA -Destination $storeFlight -Recurse -Force
    $inflight = Join-Path (Join-Path $storeFlight 'staging') 'add-inflight'
    $null = [IO.Directory]::CreateDirectory($inflight)
    [IO.File]::WriteAllText((Join-Path $inflight 'partial'), 'partial', [Text.Encoding]::UTF8)
    $gcFlight = Invoke-Store @{ Action = 'GcPlan'; Store = $storeFlight; Keep = 1; Json = $true }
    Assert-Store ($gcFlight.inFlightPublications -ge 1) 'An in-flight staging publication was not reported.'
    Assert-Store ($gcFlight.enumerationComplete -eq $false) 'An in-flight publication left GC enumeration complete.'
    Assert-Store (@($gcFlight.orphanBlobs).Count -eq 0) 'An in-flight publication still produced a collectible orphan claim.'

    # Corrupt one blob: Verify must report it and GcPlan must not call it removable.
    $blobFile = @(Get-ChildItem -LiteralPath (Join-Path $storeA 'blobs') -File -Recurse | Select-Object -First 1)
    Assert-Store ($blobFile.Count -eq 1) 'The store has no blobs to corrupt.'
    $bytes = [IO.File]::ReadAllBytes($blobFile[0].FullName)
    $bytes[0] = $bytes[0] -bxor 0x5a
    [IO.File]::WriteAllBytes($blobFile[0].FullName, $bytes)
    $verifyBad = Invoke-Store @{ Action = 'Verify'; Store = $storeA; Json = $true }
    Assert-Store ($verifyBad.ok -eq $false -and @($verifyBad.problems).Count -ge 1) 'Verify did not report a corrupted blob.'

    # NS16 G (T-231): recovery after source deletion. The exported bundle is
    # self-contained: deleting the store it came from must not affect an
    # independent import, and the imported snapshot must verify.
    $storeSrc = Join-Path $fixture 'store-srcdel'
    $addSrc = Invoke-Store @{ Action = 'Add'; Store = $storeSrc; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    $bundleSrc = Join-Path $fixture 'bundle-srcdel'
    $null = Invoke-Store @{ Action = 'Export'; Store = $storeSrc; Artifact = [string]$addSrc.artifactSha; Destination = $bundleSrc; CanonicalValidator = $canonicalValidator; Json = $true }
    Remove-Item -LiteralPath $storeSrc -Recurse -Force
    $storeAfterDel = Join-Path $fixture 'store-afterdel'
    $importAfterDel = Invoke-Store @{ Action = 'Import'; Store = $storeAfterDel; Bundle = $bundleSrc; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ($importAfterDel.existing -eq $false) 'NS16 G: import after source-store deletion did not publish.'
    $verifyAfterDel = Invoke-Store @{ Action = 'Verify'; Store = $storeAfterDel; Json = $true }
    Assert-Store ($verifyAfterDel.ok -eq $true) 'NS16 G: snapshot recovered after source deletion did not verify.'

    # NS16 G (T-231): disk exhaustion shape - a read-only staging tree makes
    # Add fail before any manifest exists, and the store stays verifiable.
    $storeFull = Join-Path $fixture 'store-full'
    $null = Invoke-Store @{ Action = 'Add'; Store = $storeFull; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    $verifyFullBefore = Invoke-Store @{ Action = 'Verify'; Store = $storeFull; Json = $true }
    Assert-Store ($verifyFullBefore.ok -eq $true) 'NS16 G: exhaustion fixture store did not verify before the fault.'
    $stagingFull = Join-Path $storeFull 'staging'
    # Exhaustion shape: the staging path itself is blocked by a file, so no
    # publication can stage. (A read-only directory attribute does not stop
    # Windows directory creation and would be a false witness.)
    Remove-Item -LiteralPath $stagingFull -Recurse -Force
    [IO.File]::WriteAllText($stagingFull, 'blocked', [Text.Encoding]::UTF8)
    $fullRefused = $false
    try { $null = & $storeTool -Action Add -Store $storeFull -Artifact $embeddedB -CanonicalValidator $canonicalValidator -Json } catch { $fullRefused = $true }
    Assert-Store $fullRefused 'NS16 G: Add with blocked staging did not fail.'
    Remove-Item -LiteralPath $stagingFull -Force
    $listFull = Invoke-Store @{ Action = 'List'; Store = $storeFull; Json = $true }
    Assert-Store (@($listFull.snapshots).Count -eq 1) 'NS16 G: the failed exhaustion Add left a snapshot manifest.'
    $verifyFullAfter = Invoke-Store @{ Action = 'Verify'; Store = $storeFull; Json = $true }
    Assert-Store ($verifyFullAfter.ok -eq $true) 'NS16 G: store did not verify after the exhaustion fault.'

    # NS16 T-234: guarded GC apply on a disposable store. Without -Confirm it
    # refuses; with -Apply -Confirm it deletes only unprotected candidates
    # and unreferenced blobs, protected snapshots survive, store verifies,
    # and a second apply is a no-op. Live recovery folders are never used.
    $storeApply = Join-Path $fixture 'store-gc-apply'
    $null = Invoke-Store @{ Action = 'Add'; Store = $storeApply; Artifact = $embeddedA; CanonicalValidator = $canonicalValidator; Json = $true }
    Start-Sleep -Milliseconds 60
    $addApplyB = Invoke-Store @{ Action = 'Add'; Store = $storeApply; Artifact = $embeddedB; CanonicalValidator = $canonicalValidator; Json = $true }
    Start-Sleep -Milliseconds 60
    $addApplySide = Invoke-Store @{ Action = 'Add'; Store = $storeApply; Artifact = $sidecar; CanonicalValidator = $canonicalValidator; Json = $true }
    $null = Invoke-Store @{ Action = 'Retain'; Store = $storeApply; Artifact = [string]$addApplySide.artifactSha; Json = $true }
    $applyNoConfirm = $false
    try { $null = & $storeTool -Action GcApply -Store $storeApply -Keep 1 -Apply -CanonicalValidator $canonicalValidator -Json } catch { $applyNoConfirm = $true }
    Assert-Store $applyNoConfirm 'NS16 T-234: GcApply -Apply without -Confirm did not refuse.'
    $applyPlanOnly = Invoke-Store @{ Action = 'GcApply'; Store = $storeApply; Keep = 1; Json = $true }
    Assert-Store ($applyPlanOnly.applied -eq $false -and $applyPlanOnly.destructive -eq $false) 'NS16 T-234: GcApply without -Apply was not plan-only.'
    $applied = Invoke-Store @{ Action = 'GcApply'; Store = $storeApply; Keep = 1; Apply = $true; Confirm = $true; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ($applied.applied -eq $true -and $applied.destructive -eq $true) 'NS16 T-234: GcApply did not report applied/destructive.'
    Assert-Store ((@($applied.deletedSnapshots) | Where-Object { $_ -eq [string]$addApplySide.artifactSha }).Count -eq 0) 'NS16 T-234: GcApply deleted the retained snapshot.'
    Assert-Store ([int64]$applied.freedBytes -gt 0) 'NS16 T-234: GcApply freed no bytes on a store with candidates.'
    $verifyApply = Invoke-Store @{ Action = 'Verify'; Store = $storeApply; Json = $true }
    Assert-Store ($verifyApply.ok -eq $true) 'NS16 T-234: store did not verify after GcApply.'
    $listApply = Invoke-Store @{ Action = 'List'; Store = $storeApply; Json = $true }
    Assert-Store (@($listApply.snapshots | Where-Object { $_.artifactSha -eq [string]$addApplySide.artifactSha }).Count -eq 1) 'NS16 T-234: retained snapshot missing after GcApply.'
    $appliedAgain = Invoke-Store @{ Action = 'GcApply'; Store = $storeApply; Keep = 1; Apply = $true; Confirm = $true; CanonicalValidator = $canonicalValidator; Json = $true }
    Assert-Store ([int64]$appliedAgain.freedBytes -eq 0 -and @($appliedAgain.deletedSnapshots).Count -eq 0) 'NS16 T-234: second GcApply was not idempotent.'

    # NS17 Wave H (T-246): storage + recovery-latency measurement on the final
    # implementation. Logical bytes count every snapshot member reference;
    # unique referenced blob bytes count each shared blob once, so shared
    # baselines must make unique <= logical. Verify latency is measured, not
    # gated (host load varies), but reported as evidence.
    $listMeasure = Invoke-Store @{ Action = 'List'; Store = $storeApply; Json = $true }
    $measure = $listMeasure.measure
    Assert-Store ($null -ne $measure) 'NS17 H: List did not return a measure block.'
    Assert-Store ([int64]$measure.logicalMemberBytes -ge [int64]$measure.uniqueReferencedBlobBytes) 'NS17 H: unique blob bytes exceed logical member bytes (dedupe accounting broken).'
    Assert-Store ([int64]$measure.observedFileBytes -gt 0) 'NS17 H: observed file bytes must be positive on a populated store.'
    Assert-Store (@($listMeasure.snapshots).Count -ge 1) 'NS17 H: List reports no snapshots on a populated store.'
    $latencyWatch = [Diagnostics.Stopwatch]::StartNew()
    $verifyLat = Invoke-Store @{ Action = 'Verify'; Store = $storeApply; Json = $true }
    $latencyWatch.Stop()
    Assert-Store ($verifyLat.ok -eq $true) 'NS17 H: timed Verify did not pass.'
    Write-Output ('MEASURE: snapshots={0} logical={1} uniqueBlobs={2} objectBytes={3} observed={4} verifyMs={5}' -f $measure.snapshots, $measure.logicalMemberBytes, $measure.uniqueReferencedBlobBytes, $measure.objectBytes, $measure.observedFileBytes, $latencyWatch.ElapsedMilliseconds)

    Write-Output ('PASS: {0} recovery store checks ({1})' -f $checks, $fixture)
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue }
}
