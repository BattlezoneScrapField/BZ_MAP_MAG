[CmdletBinding()]
param(
    [string] $Godot = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe'
)

$ErrorActionPreference = 'Stop'
$tool = Join-Path $PSScriptRoot 'RecoveryBundle.ps1'
$repo = Split-Path -Parent $PSScriptRoot
# Complete-recovery certification uses the canonical packaged loader. Build the
# distribution first (tools/Build-Desktop.ps1 -ToRoot) so this oracle exercises
# the same state-fingerprint and declaration checks a user relies on.
$canonicalValidator = Join-Path $repo 'BZ_MAP_MAG.exe'
if (-not (Test-Path -LiteralPath $canonicalValidator -PathType Leaf)) {
    throw 'Missing BZ_MAP_MAG.exe; build the distribution first with tools/Build-Desktop.ps1 -ToRoot.'
}
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-recovery-bundle-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($fixture)
$checks = 0

# Complete fixtures must pass the canonical loader, which parses the embedded
# native map. Derive every complete fixture from one real writer artifact rather
# than inventing bytes the loader would reject.
$brave = Join-Path $repo 'map_references/Brave Lil Toaster/braveliltoaster.bzn'
$templateScratch = Join-Path $fixture 'template'
$null = [IO.Directory]::CreateDirectory($templateScratch)
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Godot executable not found: $Godot" }
if (-not (Test-Path -LiteralPath $brave -PathType Leaf)) { throw "Brave fixture not found: $brave" }
$templateLog = Join-Path $fixture 'template.log'
$null = & $Godot --headless --path (Join-Path $repo 'app') --script res://tests/recovery_validation.gd -- $brave $templateScratch 2>&1 | Tee-Object -FilePath $templateLog
# NS14 E3 false-green guard: the canonical acceptance predicate. The template
# oracle must exit 0, print FAILURES: 0 and emit zero SCRIPT ERROR lines; a
# SCRIPT ERROR with FAILURES: 0 (T-193 shape) must fail this runner too.
$templateLines = @(Get-Content -LiteralPath $templateLog)
if ($LASTEXITCODE -ne 0 -or ($templateLines -match 'SCRIPT ERROR').Count -gt 0 -or -not ($templateLines -contains 'FAILURES: 0')) {
    throw "Template oracle failed the canonical predicate (exit=$LASTEXITCODE, scriptErrors=$(@($templateLines -match 'SCRIPT ERROR').Count)). Log: $templateLog"
}
$script:templateArtifact = Join-Path $templateScratch 'recovery-t116.bzmag'
if (-not (Test-Path -LiteralPath $script:templateArtifact -PathType Leaf)) {
    throw "The template oracle produced no recovery artifact. Log: $templateLog"
}
$script:templateSource = $brave

function Assert-Bundle([bool] $Condition, [string] $Message) {
    $script:checks += 1
    if (-not $Condition) { throw $Message }
}

# The validation mode is also a process contract: an invalid artifact must not
# leave a zero exit status that a caller could read as success.
$invalidArtifact = Join-Path $fixture 'invalid-recovery.art'
[IO.File]::WriteAllText($invalidArtifact, 'not-a-recovery-artifact', [Text.Encoding]::UTF8)
$invalidResult = Join-Path $fixture 'invalid-recovery.json'
$invalidProcess = Start-Process -FilePath $canonicalValidator -ArgumentList ('--headless -- --validate-recovery "{0}" "{1}"' -f $invalidArtifact, $invalidResult) -WindowStyle Hidden -PassThru
if (-not $invalidProcess.WaitForExit(60000)) {
    $invalidProcess.Kill()
    $invalidProcess.WaitForExit()
    throw 'Invalid recovery validation timed out.'
}
Assert-Bundle ($invalidProcess.ExitCode -ne 0) 'Invalid recovery validation exited 0.'
$invalidValue = Get-Content -LiteralPath $invalidResult -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-Bundle (-not [bool]$invalidValue.ok) 'Invalid recovery validation reported ok.'

function Get-FileSha256Test([string] $Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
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

# Writes an artifact that mirrors the production writer: embedded or sidecar
# baseline, originalFiles, a correctly recomputed baselineIdentity, and a
# classification that the bytes actually support.
function New-RecoveryArtifact {
    param(
        [Parameter(Mandatory)] [string] $Directory,
        [Parameter(Mandatory)] [string] $Name,
        [string] $Source = '',
        [string] $Kind = 'embedded',
        [string[]] $External = @(),
        [datetime] $Time = [DateTime]::UtcNow
    )
    $keepExternals = $External.Count -gt 0
    if ($keepExternals) {
        # Keep the writer template exactly as saved: its real source and
        # dependency list are the subject of the dependency-report witnesses.
        $Source = $script:templateSource
    } elseif (-not $PSBoundParameters.ContainsKey('Source')) {
        $Source = Join-Path $Directory 'source/braveliltoaster.bzn'
    }
    $artifactPath = Join-Path $Directory $Name
    Copy-Item -LiteralPath $script:templateArtifact -Destination $artifactPath -Force
    $record = Get-Content -LiteralPath $artifactPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $keepExternals) {
        $excluded = @($record.baseline.excluded)
        $original = @{}
        foreach ($property in @($record.originalFiles.PSObject.Properties)) {
            if ($excluded -notcontains [string]$property.Name) { $original[[string]$property.Name] = [string]$property.Value }
        }
        $memberEntries = @{}
        $memberRecord = [ordered]@{}
        foreach ($property in @($record.baseline.members.PSObject.Properties)) {
            $memberName = [string]$property.Name
            $entry = $property.Value
            $memberEntries[$memberName] = @{ sha256 = [string]$entry.sha256; size = [int64]$entry.size }
            $memberRecord[$memberName] = [ordered]@{ sha256 = [string]$entry.sha256; size = [int64]$entry.size }
            $memberRecord[$memberName].base64 = [string]$entry.base64
        }
        $blobDir = ''
        if ($Kind -eq 'sidecar') {
            $blobDir = $Name + '.blobs'
            $blobFolder = Join-Path $Directory $blobDir
            $null = [IO.Directory]::CreateDirectory($blobFolder)
            foreach ($memberName in $memberRecord.Keys) {
                $encoded = [string]$memberRecord[$memberName].base64
                if ([string]::IsNullOrEmpty($encoded)) { continue }
                $bytes = [Convert]::FromBase64String($encoded)
                [IO.File]::WriteAllBytes((Join-Path $blobFolder ([string]$memberRecord[$memberName].sha256)), $bytes)
                $memberRecord[$memberName].Remove('base64')
            }
        }
        $record.originalFiles = [pscustomobject]$original
        $record.files = [pscustomobject]$original
        $record.baseline.members = [pscustomobject]$memberRecord
        $record.baseline.excluded = @()
        $record.baseline.complete = $true
        if ($Kind -eq 'sidecar') {
            $record.baseline.schema = 'bzmag.recovery-baseline/2'
            $record.baseline.storage = 'sidecar'
            if ($null -ne $record.baseline.PSObject.Properties['blobDir']) {
                $record.baseline.blobDir = $blobDir
            } else {
                $record.baseline | Add-Member -NotePropertyName blobDir -NotePropertyValue $blobDir
            }
            $record.baseline.limitBytes = [int64](256 * 1024 * 1024)
        } else {
            $record.baseline.schema = 'bzmag.recovery-baseline/1'
            $record.baseline.storage = 'embedded'
        }
        $record.recoveryClassification = 'COMPLETE_INDEPENDENT'
        $record.source = $Source
        $record.baselineIdentity = Get-TestIdentity $original $memberEntries @()
    }
    [IO.File]::WriteAllText($artifactPath, ($record | ConvertTo-Json -Depth 20), [Text.Encoding]::UTF8)
    (Get-Item -LiteralPath $artifactPath).LastWriteTimeUtc = $Time
    return $artifactPath
}

function New-PartialArtifact {
    param([string] $Directory, [string] $Name, [datetime] $Time = [DateTime]::UtcNow, [string] $CompleteValue = 'false')
    $record = [ordered]@{
        schema = 2; recovery = $true; source = 'C:/maps/example/a.bzn'; files = [ordered]@{}; edits = [ordered]@{}; recoveryClassification = 'PARTIAL'
        baseline = [ordered]@{
            schema = 'bzmag.recovery-baseline/1'; storage = 'embedded'; complete = $false
            limitBytes = [int64](8 * 1024 * 1024); totalBytes = [int64]3; members = [ordered]@{}
            missing = @('a.ter'); excluded = @(); reason = 'The editable baseline is incomplete.'
        }
    }
    if ($CompleteValue -ne 'false') { $record.baseline.complete = $CompleteValue }
    $path = Join-Path $Directory $Name
    [IO.File]::WriteAllText($path, ($record | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
    (Get-Item -LiteralPath $path).LastWriteTimeUtc = $Time
    return $path
}

function Convert-ArgumentListToParameters([string[]] $Arguments) {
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
    $parameters['CanonicalValidator'] = $script:canonicalValidator
    return $parameters
}

function Invoke-ToolJson {
    param([string[]] $Arguments)
    $parameters = Convert-ArgumentListToParameters $Arguments
    $text = & $tool @parameters
    return ($text | ConvertFrom-Json)
}

function Invoke-ToolExpectFailure {
    param([string[]] $Arguments, [string] $Label)
    $parameters = Convert-ArgumentListToParameters $Arguments
    $failed = $false
    try { $null = & $tool @parameters 2>&1 } catch { $failed = $true }
    Assert-Bundle $failed ($Label + ' did not refuse')
}

function New-CopyOfBundle([string] $SourceBundle, [string] $NewName) {
    $copy = Join-Path $fixture $NewName
    $null = [IO.Directory]::CreateDirectory($copy)
    foreach ($entry in @(Get-ChildItem -LiteralPath $SourceBundle -Force)) {
        Copy-Item -LiteralPath $entry.FullName -Destination $copy -Recurse -Force
    }
    return $copy
}

try {
    # ---------------- P0 retention: incomplete artifacts never consume Keep --
    $prune = Join-Path $fixture 'prune-defect'
    $null = [IO.Directory]::CreateDirectory($prune)
    $base = [DateTime]::UtcNow
    $null = New-PartialArtifact $prune 'recovery-newest.bzmag' $base
    $failedPath = Join-Path $prune 'recovery-middle.bzmag'
    [IO.File]::WriteAllText($failedPath, '{"schema":2,"recovery":true,"baseline":', [Text.Encoding]::UTF8)
    (Get-Item -LiteralPath $failedPath).LastWriteTimeUtc = $base.AddMinutes(-10)
    $soleComplete = New-RecoveryArtifact -Directory $prune -Name 'recovery-oldest-complete.bzmag' -Time $base.AddMinutes(-20)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune, '-Keep', '1', '-Json')
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'Keep=1 with newer partial/failed made the sole complete recovery a candidate.'
    $applied = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune, '-Keep', '1', '-Apply', '-Confirm', '-Json')
    Assert-Bundle (@($applied.removed).Count -eq 0) 'Apply removed material when only one complete recovery existed.'
    Assert-Bundle (Test-Path -LiteralPath $soleComplete) 'Apply removed the only complete recovery.'

    $prune2 = Join-Path $fixture 'prune-defect-2'
    $null = [IO.Directory]::CreateDirectory($prune2)
    $null = New-PartialArtifact $prune2 'recovery-newest.bzmag' $base
    $null = New-PartialArtifact $prune2 'recovery-second.bzmag' $base.AddMinutes(-5)
    $only = New-RecoveryArtifact -Directory $prune2 -Name 'recovery-only-complete.bzmag' -Time $base.AddMinutes(-10)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune2, '-Keep', '2', '-Json')
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'Keep=2 with two newer incomplete artifacts made the sole complete a candidate.'
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune2, '-Keep', '3', '-Json')
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'Keep=3 with two incomplete artifacts made the sole complete a candidate.'

    $prune3 = Join-Path $fixture 'prune-defect-3'
    $null = [IO.Directory]::CreateDirectory($prune3)
    $null = New-PartialArtifact $prune3 'recovery-i1.bzmag' $base
    $null = New-PartialArtifact $prune3 'recovery-i2.bzmag' $base.AddMinutes(-5)
    $null = New-PartialArtifact $prune3 'recovery-i3.bzmag' $base.AddMinutes(-10)
    $only3 = New-RecoveryArtifact -Directory $prune3 -Name 'recovery-only3.bzmag' -Time $base.AddMinutes(-15)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune3, '-Keep', '3', '-Json')
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'Three newer incomplete artifacts consumed all three Keep slots.'
    Assert-Bundle (Test-Path -LiteralPath $only3) 'Dry run altered the sole complete recovery.'

    # A newer artifact that merely claims COMPLETE is not complete.
    $prune4 = Join-Path $fixture 'prune-claims'
    $null = [IO.Directory]::CreateDirectory($prune4)
    $missingBlob = New-RecoveryArtifact -Directory $prune4 -Name 'recovery-claims-missing.bzmag' -Kind 'sidecar' -Time $base
    Remove-Item -LiteralPath (Get-ChildItem -LiteralPath (Join-Path $prune4 'recovery-claims-missing.bzmag.blobs') -File | Select-Object -First 1).FullName -Force
    $olderReal = New-RecoveryArtifact -Directory $prune4 -Name 'recovery-real-complete.bzmag' -Time $base.AddMinutes(-10)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune4, '-Keep', '1', '-Json')
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'A missing-blob COMPLETE claim displaced the real complete recovery.'
    $claims = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-claims-missing.bzmag' })[0]
    Assert-Bundle (-not $claims.eligible) 'An artifact with a missing declared blob stayed eligible.'

    $prune5 = Join-Path $fixture 'prune-corrupt-claim'
    $null = [IO.Directory]::CreateDirectory($prune5)
    $corruptArtifact = New-RecoveryArtifact -Directory $prune5 -Name 'recovery-corrupt-claim.bzmag' -Kind 'sidecar' -Time $base
    $blobFolder = Join-Path $prune5 'recovery-corrupt-claim.bzmag.blobs'
    $victim = @(Get-ChildItem -LiteralPath $blobFolder -File)[0]
    $bytes = [IO.File]::ReadAllBytes($victim.FullName)
    $bytes[0] = $bytes[0] -bxor 0x5a
    [IO.File]::WriteAllBytes($victim.FullName, $bytes)
    $olderReal = New-RecoveryArtifact -Directory $prune5 -Name 'recovery-real.bzmag' -Time $base.AddMinutes(-10)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune5, '-Keep', '1', '-Json')
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'A corrupt COMPLETE claim displaced the real complete recovery.'

    # The canonical loader is the authority: a newer artifact whose state
    # fingerprint or declared classification does not match must never consume
    # the protection of the loadable complete recovery.
    $pruneFingerprint = Join-Path $fixture 'prune-fingerprint'
    $null = [IO.Directory]::CreateDirectory($pruneFingerprint)
    $fpNew = New-RecoveryArtifact -Directory $pruneFingerprint -Name 'recovery-fp-new.bzmag' -Time $base
    $fpRecord = Get-Content -LiteralPath $fpNew -Raw -Encoding UTF8 | ConvertFrom-Json
    $fpRecord.stateFingerprint = ('0' * 64)
    [IO.File]::WriteAllText($fpNew, ($fpRecord | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    (Get-Item -LiteralPath $fpNew).LastWriteTimeUtc = $base
    $fpOld = New-RecoveryArtifact -Directory $pruneFingerprint -Name 'recovery-fp-old.bzmag' -Time $base.AddMinutes(-10)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $pruneFingerprint, '-Keep', '1', '-Json')
    $fpRow = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-fp-new.bzmag' })[0]
    Assert-Bundle (-not $fpRow.eligible) 'A tampered state fingerprint stayed eligible for retention.'
    Assert-Bundle (([string]$fpRow.reason).Contains('Canonical')) 'The canonical refusal reason was not reported.'
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'A loader-rejected newer artifact displaced the loadable complete recovery.'
    $applied = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $pruneFingerprint, '-Keep', '1', '-Apply', '-Confirm', '-Json')
    Assert-Bundle (Test-Path -LiteralPath $fpOld) 'Apply removed the loadable complete recovery in favour of a rejected artifact.'

    # T-133: canonical authority must follow exact content and the actual
    # validator subject. Each pair of plans below runs in this same process, so
    # the loader cache is live across the rewrite / replacement.
    $sameSize = Join-Path $fixture 'prune-fingerprint-same-size'
    $null = [IO.Directory]::CreateDirectory($sameSize)
    $sameNew = New-RecoveryArtifact -Directory $sameSize -Name 'recovery-same-new.bzmag' -Time $base
    $sameOld = New-RecoveryArtifact -Directory $sameSize -Name 'recovery-same-old.bzmag' -Time $base.AddMinutes(-10)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $sameSize, '-Keep', '1', '-Json')
    Assert-Bundle (@($plan.artifacts | Where-Object { $_.name -eq 'recovery-same-new.bzmag' -and $_.eligible }).Count -eq 1) 'The baseline complete artifact was not eligible before the same-size tamper.'
    $sameItem = Get-Item -LiteralPath $sameNew -Force
    $sameLength = [int64]$sameItem.Length
    $sameStamp = $sameItem.LastWriteTimeUtc
    $latin1 = [Text.Encoding]::GetEncoding(28591)
    $sameText = $latin1.GetString([IO.File]::ReadAllBytes($sameNew))
    $fingerprint = [regex]::Match($sameText, '(?i)"stateFingerprint"\s*:\s*"([0-9a-f]{64})"')
    Assert-Bundle ($fingerprint.Success) 'The recovery artifact has no stateFingerprint to tamper.'
    $originalFingerprint = $fingerprint.Groups[1].Value
    $changedFingerprint = $(if ($originalFingerprint[0] -eq '0') { '1' } else { '0' }) + $originalFingerprint.Substring(1)
    $sameTampered = $sameText.Substring(0, $fingerprint.Groups[1].Index) + $changedFingerprint + $sameText.Substring($fingerprint.Groups[1].Index + 64)
    [IO.File]::WriteAllBytes($sameNew, $latin1.GetBytes($sameTampered))
    (Get-Item -LiteralPath $sameNew -Force).LastWriteTimeUtc = $sameStamp
    Assert-Bundle ([int64](Get-Item -LiteralPath $sameNew).Length -eq $sameLength) 'The tamper changed the artifact length.'
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $sameSize, '-Keep', '1', '-Json')
    $sameRow = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-same-new.bzmag' })[0]
    Assert-Bundle (-not $sameRow.eligible) 'A same-length timestamp-preserving tamper reused the positive canonical verdict.'
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'A stale positive verdict displaced the last loadable recovery.'
    $null = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $sameSize, '-Keep', '1', '-Apply', '-Confirm', '-Json')
    Assert-Bundle (Test-Path -LiteralPath $sameOld) 'Apply removed the last genuinely loadable recovery after a same-size tamper.'

    $sideSize = Join-Path $fixture 'prune-sidecar-same-size'
    $null = [IO.Directory]::CreateDirectory($sideSize)
    $sideNew = New-RecoveryArtifact -Directory $sideSize -Name 'recovery-side-new.bzmag' -Kind 'sidecar' -Time $base
    $sideOld = New-RecoveryArtifact -Directory $sideSize -Name 'recovery-side-old.bzmag' -Kind 'sidecar' -Time $base.AddMinutes(-10)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $sideSize, '-Keep', '1', '-Json')
    Assert-Bundle (@($plan.artifacts | Where-Object { $_.name -eq 'recovery-side-new.bzmag' -and $_.eligible }).Count -eq 1) 'The baseline sidecar artifact was not eligible before the blob replacement.'
    $sideBlob = @(Get-ChildItem -LiteralPath (Join-Path $sideSize 'recovery-side-new.bzmag.blobs') -File)[0]
    $sideStamp = (Get-Item -LiteralPath $sideBlob.FullName -Force).LastWriteTimeUtc
    $sideBytes = [IO.File]::ReadAllBytes($sideBlob.FullName)
    $sideBytes[0] = $sideBytes[0] -bxor 0x5a
    [IO.File]::WriteAllBytes($sideBlob.FullName, $sideBytes)
    (Get-Item -LiteralPath $sideBlob.FullName -Force).LastWriteTimeUtc = $sideStamp
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $sideSize, '-Keep', '1', '-Json')
    $sideRow = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-side-new.bzmag' })[0]
    Assert-Bundle (-not $sideRow.eligible) 'A sidecar blob replacement reused the positive canonical verdict.'
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'A stale sidecar verdict displaced the last loadable recovery.'

    $valDir = Join-Path $fixture 'prune-validator-replaced'
    $null = [IO.Directory]::CreateDirectory($valDir)
    $valNew = New-RecoveryArtifact -Directory $valDir -Name 'recovery-val-new.bzmag' -Time $base
    $valOld = New-RecoveryArtifact -Directory $valDir -Name 'recovery-val-old.bzmag' -Time $base.AddMinutes(-10)
    $validatorCopy = Join-Path $fixture 'canonical-validator-copy.exe'
    Copy-Item -LiteralPath $canonicalValidator -Destination $validatorCopy -Force
    Copy-Item -LiteralPath ([IO.Path]::ChangeExtension($canonicalValidator, '.pck')) -Destination ([IO.Path]::ChangeExtension($validatorCopy, '.pck')) -Force
    $validatorItem = Get-Item -LiteralPath $validatorCopy -Force
    $validatorStamp = $validatorItem.LastWriteTimeUtc
    $plan = (& $tool -Action Prune -Directory $valDir -Keep 1 -CanonicalValidator $validatorCopy -Json | ConvertFrom-Json)
    Assert-Bundle (@($plan.artifacts | Where-Object { $_.name -eq 'recovery-val-new.bzmag' -and $_.eligible }).Count -eq 1) 'The baseline validator copy did not certify the artifact.'
    $openDeadline = [DateTime]::UtcNow.AddSeconds(30)
    while ($true) {
        try {
            $stream = [IO.File]::Open($validatorCopy, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
            break
        } catch {
            if ([DateTime]::UtcNow -ge $openDeadline) { throw }
            Start-Sleep -Milliseconds 200
        }
    }
    try {
        $headerBytes = New-Object byte[] 4
        $null = $stream.Seek(0x3c, [IO.SeekOrigin]::Begin)
        if ($stream.Read($headerBytes, 0, 4) -ne 4) { throw 'The validator copy has no PE offset.' }
        $peOffset = [BitConverter]::ToInt32($headerBytes, 0)
        if ($peOffset -le 0 -or $peOffset -ge ([int64]$validatorItem.Length - 4)) { throw 'The validator copy PE offset is invalid.' }
        $null = $stream.Seek([int64]$peOffset, [IO.SeekOrigin]::Begin)
        $stream.Write([byte[]](0, 0, 0, 0), 0, 4)
    } finally { $stream.Close() }
    (Get-Item -LiteralPath $validatorCopy -Force).LastWriteTimeUtc = $validatorStamp
    $plan = (& $tool -Action Prune -Directory $valDir -Keep 1 -CanonicalValidator $validatorCopy -Json | ConvertFrom-Json)
    $valRow = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-val-new.bzmag' })[0]
    Assert-Bundle (-not $valRow.eligible) 'A same-path validator replacement reused the positive canonical verdict.'
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'A stale validator verdict displaced the last loadable recovery.'

    # A positive JSON answer paired with a non-zero validator status is not a
    # verdict the retention path may trust.
    $fakeValidator = Join-Path $fixture 'fake-canonical-validator.cmd'
    [IO.File]::WriteAllLines($fakeValidator, @(
        '@echo off',
        '> "%~5" echo {"ok":true,"classification":"COMPLETE_INDEPENDENT","dependencies":[]}',
        'exit /b 1'
    ), [Text.Encoding]::ASCII)
    $fakeDir = Join-Path $fixture 'prune-fake-validator'
    $null = [IO.Directory]::CreateDirectory($fakeDir)
    $fakeArtifact = New-RecoveryArtifact -Directory $fakeDir -Name 'recovery-fake-validated.bzmag' -Time $base
    $plan = (& $tool -Action Prune -Directory $fakeDir -Keep 1 -CanonicalValidator $fakeValidator -Json | ConvertFrom-Json)
    $fakeRow = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-fake-validated.bzmag' })[0]
    Assert-Bundle (-not $fakeRow.eligible) 'A positive JSON answer with a non-zero validator exit was trusted.'
    Assert-Bundle (([string]$fakeRow.reason).Contains('status 1')) 'The non-zero validator status was not reported.'
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'The fake-validator artifact became a retention candidate.'

    $pruneClass = Join-Path $fixture 'prune-declared-class'
    $null = [IO.Directory]::CreateDirectory($pruneClass)
    $classBad = New-RecoveryArtifact -Directory $pruneClass -Name 'recovery-class-bad.bzmag' -Time $base
    $classRecord = Get-Content -LiteralPath $classBad -Raw -Encoding UTF8 | ConvertFrom-Json
    $classRecord.recoveryClassification = 'PARTIAL'
    [IO.File]::WriteAllText($classBad, ($classRecord | ConvertTo-Json -Depth 10), [Text.Encoding]::UTF8)
    (Get-Item -LiteralPath $classBad).LastWriteTimeUtc = $base
    $classGood = New-RecoveryArtifact -Directory $pruneClass -Name 'recovery-class-good.bzmag' -Time $base.AddMinutes(-10)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $pruneClass, '-Keep', '1', '-Json')
    $classRow = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-class-bad.bzmag' })[0]
    Assert-Bundle (-not $classRow.eligible) 'A declared classification that disagrees with its baseline stayed eligible.'
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'A declaration-mismatched artifact displaced the loadable complete recovery.'

    # Without the canonical loader, complete artifacts fail closed and are kept.
    $directInvocation = & $tool -Action Prune -Directory $pruneClass -Keep 1 -Json | ConvertFrom-Json
    $directRow = @($directInvocation.artifacts | Where-Object { $_.name -eq 'recovery-class-good.bzmag' })[0]
    Assert-Bundle (-not $directRow.eligible) 'A complete artifact was eligible without canonical recovery validation.'
    Assert-Bundle (([string]$directRow.reason).Contains('Canonical recovery validation is required')) 'The fail-closed reason was not reported.'
    Assert-Bundle (@($directInvocation.candidates).Count -eq 0) 'A no-validator plan produced a complete-recovery candidate.'

    # Manual projects with recovery-like names and missing source identities.
    $prune6 = Join-Path $fixture 'prune-manual'
    $null = [IO.Directory]::CreateDirectory($prune6)
    $manual = Join-Path $prune6 'recovery-manual-project.bzmag'
    [IO.File]::WriteAllText($manual, '{"schema":1,"notRecovery":true}', [Text.Encoding]::UTF8)
    $noSource = New-RecoveryArtifact -Directory $prune6 -Name 'recovery-no-source.bzmag' -Source ''
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune6, '-Keep', '1', '-Json')
    Assert-Bundle (@($plan.candidates).Count -eq 0) 'A manual or source-less artifact became a prune candidate.'
    $applied = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune6, '-Keep', '1', '-Apply', '-Confirm', '-Json')
    Assert-Bundle ((Test-Path -LiteralPath $manual) -and (Test-Path -LiteralPath $noSource)) 'Manual or source-less material was removed.'

    # Multiple document identities get one complete allowance each.
    $prune7 = Join-Path $fixture 'prune-identities'
    $null = [IO.Directory]::CreateDirectory($prune7)
    $aNew = New-RecoveryArtifact -Directory $prune7 -Name 'recovery-a-new.bzmag' -Source (Join-Path $prune7 'a/braveliltoaster.bzn') -Time $base
    $aOld = New-RecoveryArtifact -Directory $prune7 -Name 'recovery-a-old.bzmag' -Source (Join-Path $prune7 'a/braveliltoaster.bzn') -Time $base.AddMinutes(-10)
    $bNew = New-RecoveryArtifact -Directory $prune7 -Name 'recovery-b-new.bzmag' -Source (Join-Path $prune7 'b/braveliltoaster.bzn') -Time $base.AddMinutes(-1)
    $bOld = New-RecoveryArtifact -Directory $prune7 -Name 'recovery-b-old.bzmag' -Source (Join-Path $prune7 'b/braveliltoaster.bzn') -Time $base.AddMinutes(-11)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune7, '-Keep', '1', '-Json')
    $candidateNames = @($plan.candidates | ForEach-Object { $_.name }) | Sort-Object
    Assert-Bundle (($candidateNames -join ',') -eq 'recovery-a-old.bzmag,recovery-b-old.bzmag') 'Per-document retention did not keep exactly the newest complete recovery for each source.'
    $applied = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune7, '-Keep', '1', '-Apply', '-Confirm', '-Json')
    Assert-Bundle ((Test-Path $aNew) -and (Test-Path $bNew)) 'Apply removed a newest complete recovery.'
    Assert-Bundle (-not (Test-Path $aOld) -and -not (Test-Path $bOld)) 'Apply did not remove the older complete recoveries.'

    # Retain marker added after planning wins over a stale plan.
    $prune8 = Join-Path $fixture 'prune-retain'
    $null = [IO.Directory]::CreateDirectory($prune8)
    $rNew = New-RecoveryArtifact -Directory $prune8 -Name 'recovery-r-new.bzmag' -Time $base
    $rMid = New-RecoveryArtifact -Directory $prune8 -Name 'recovery-r-mid.bzmag' -Time $base.AddMinutes(-10)
    $rOld = New-RecoveryArtifact -Directory $prune8 -Name 'recovery-r-old.bzmag' -Time $base.AddMinutes(-20)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune8, '-Keep', '1', '-Json')
    Assert-Bundle (@($plan.candidates).Count -eq 2) 'The stale plan did not contain both older complete recoveries.'
    [IO.File]::WriteAllText($rMid + '.retain', 'retain')
    $applied = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune8, '-Keep', '1', '-Apply', '-Confirm', '-Json')
    Assert-Bundle (Test-Path -LiteralPath $rMid) 'A retain marker added after planning was ignored.'
    Assert-Bundle (-not (Test-Path -LiteralPath $rOld)) 'The unprotected older recovery survived.'
    Assert-Bundle (Test-Path -LiteralPath $rNew) 'The newest recovery was removed.'

    # Active writer ownership is probed, not inferred from a stale lock folder.
    $prune9 = Join-Path $fixture 'prune-active-writer'
    $null = [IO.Directory]::CreateDirectory($prune9)
    $wNew = New-RecoveryArtifact -Directory $prune9 -Name 'recovery-w-new.bzmag' -Time $base
    $wOld = New-RecoveryArtifact -Directory $prune9 -Name 'recovery-w-old.bzmag' -Time $base.AddMinutes(-10)
    $lockDir = Join-Path $prune9 '.recovery-w-new.bzmag.lock'
    $null = [IO.Directory]::CreateDirectory($lockDir)
    $ownerPath = Join-Path $lockDir 'owner'
    [IO.File]::WriteAllText($ownerPath, '{"schema":1,"pid":1,"token":"active"}')
    $ownerHandle = [IO.File]::Open($ownerPath, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune9, '-Keep', '1', '-Json')
        $row = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-w-new.bzmag' })[0]
        Assert-Bundle ($row.protected) 'An artifact with a live owner handle was not protected.'
        Assert-Bundle (@($plan.candidates).Count -eq 0) 'A live writer artifact let the other complete recovery become a candidate.'
    } finally {
        $ownerHandle.Close()
    }
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune9, '-Keep', '1', '-Json')
    $row = @($plan.artifacts | Where-Object { $_.name -eq 'recovery-w-new.bzmag' })[0]
    Assert-Bundle ($row.reason -notlike 'Active recovery writer ownership*') 'A released lock folder was still treated as active ownership.'
    Assert-Bundle (@($plan.candidates | Where-Object { $_.name -eq 'recovery-w-old.bzmag' }).Count -eq 1) 'The older complete recovery was not a candidate after the lock released.'

    # Artifact replacement between the reviewed plan and apply is refused. The
    # prune runs in a child process so the witness can mutate the file in the
    # exact window the barrier opens.
    $prune10 = Join-Path $fixture 'prune-replaced'
    $null = [IO.Directory]::CreateDirectory($prune10)
    $pNew = New-RecoveryArtifact -Directory $prune10 -Name 'recovery-p-new.bzmag' -Time $base
    $pOld = New-RecoveryArtifact -Directory $prune10 -Name 'recovery-p-old.bzmag' -Time $base.AddMinutes(-10)
    $plan = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune10, '-Keep', '1', '-Json')
    Assert-Bundle (@($plan.candidates | Where-Object { $_.name -eq 'recovery-p-old.bzmag' }).Count -eq 1) 'The older recovery was not planned as a candidate.'
    $readyPath = Join-Path $fixture 'prune10-ready.txt'
    $goPath = Join-Path $fixture 'prune10-go.txt'
    $outPath = Join-Path $fixture 'prune10-out.json'
    $errPath = Join-Path $fixture 'prune10-err.txt'
    $env:BZMAG_RECOVERY_TEST_PRUNE_PLAN_READY = $readyPath
    $env:BZMAG_RECOVERY_TEST_PRUNE_PLAN_GO = $goPath
    try {
        $process = Start-Process -FilePath 'powershell' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $tool,
            '-Action', 'Prune', '-Directory', $prune10, '-Keep', '1', '-Apply', '-Confirm', '-Json',
            '-CanonicalValidator', $script:canonicalValidator
        ) -PassThru -WindowStyle Hidden -RedirectStandardOutput $outPath -RedirectStandardError $errPath
        $deadline = [DateTime]::UtcNow.AddSeconds(30)
        while (-not (Test-Path -LiteralPath $readyPath) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 25 }
        Assert-Bundle (Test-Path -LiteralPath $readyPath) 'The prune never reached the plan barrier.'
        [IO.File]::AppendAllText($pOld, ' ')
        [IO.File]::WriteAllText($goPath, 'GO', [Text.Encoding]::UTF8)
        $null = $process.WaitForExit(60000)
    } finally {
        Remove-Item Env:BZMAG_RECOVERY_TEST_PRUNE_PLAN_READY -ErrorAction SilentlyContinue
        Remove-Item Env:BZMAG_RECOVERY_TEST_PRUNE_PLAN_GO -ErrorAction SilentlyContinue
    }
    $applied = Get-Content -LiteralPath $outPath -Raw | ConvertFrom-Json
    Assert-Bundle (Test-Path -LiteralPath $pOld) 'An artifact replaced after planning was deleted under the stale plan.'
    Assert-Bundle (@($applied.skipped | Where-Object { $_ -like 'recovery-p-old.bzmag*' }).Count -ge 1) ('The replacement was not reported as skipped: ' + (@($applied.skipped) -join ' | '))

    # A same-size, timestamp-preserving replacement after the fresh review must
    # not be deleted: length and mtime alone are not content identity.
    $prune12 = Join-Path $fixture 'prune-delete-identity'
    $null = [IO.Directory]::CreateDirectory($prune12)
    $iNew = New-RecoveryArtifact -Directory $prune12 -Name 'recovery-i-new.bzmag' -Time $base
    $iOld = New-RecoveryArtifact -Directory $prune12 -Name 'recovery-i-old.bzmag' -Time $base.AddMinutes(-10)
    $iReady = Join-Path $fixture 'prune12-ready.txt'
    $iGo = Join-Path $fixture 'prune12-go.txt'
    $iOut = Join-Path $fixture 'prune12-out.json'
    $env:BZMAG_RECOVERY_TEST_PRUNE_DELETE_READY = $iReady
    $env:BZMAG_RECOVERY_TEST_PRUNE_DELETE_GO = $iGo
    try {
        $process = Start-Process -FilePath 'powershell' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $tool,
            '-Action', 'Prune', '-Directory', $prune12, '-Keep', '1', '-Apply', '-Confirm', '-Json',
            '-CanonicalValidator', $script:canonicalValidator
        ) -PassThru -WindowStyle Hidden -RedirectStandardOutput $iOut -RedirectStandardError ($iOut + '.err')
        $deadline = [DateTime]::UtcNow.AddSeconds(90)
        while (-not (Test-Path -LiteralPath $iReady) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 25 }
        Assert-Bundle (Test-Path -LiteralPath $iReady) 'The prune never reached the delete barrier.'
        $iItem = Get-Item -LiteralPath $iOld -Force
        $iLength = [int64]$iItem.Length
        $iStamp = $iItem.LastWriteTimeUtc
        $iBytes = [IO.File]::ReadAllBytes($iOld)
        $iBytes[0] = $iBytes[0] -bxor 0x5a
        [IO.File]::WriteAllBytes($iOld, $iBytes)
        (Get-Item -LiteralPath $iOld -Force).LastWriteTimeUtc = $iStamp
        Assert-Bundle ([int64](Get-Item -LiteralPath $iOld).Length -eq $iLength) 'The replacement changed the artifact length.'
        [IO.File]::WriteAllText($iGo, 'GO', [Text.Encoding]::UTF8)
        $null = $process.WaitForExit(120000)
    } finally {
        Remove-Item Env:BZMAG_RECOVERY_TEST_PRUNE_DELETE_READY -ErrorAction SilentlyContinue
        Remove-Item Env:BZMAG_RECOVERY_TEST_PRUNE_DELETE_GO -ErrorAction SilentlyContinue
    }
    $iApplied = Get-Content -LiteralPath $iOut -Raw | ConvertFrom-Json
    Assert-Bundle (Test-Path -LiteralPath $iOld) 'A same-size same-timestamp replacement was deleted after the fresh review.'
    Assert-Bundle (@($iApplied.skipped | Where-Object { $_ -like 'recovery-i-old.bzmag: artifact content changed*' }).Count -eq 1) 'The content replacement was not reported as skipped.'

    # A retain marker added after the fresh review must also win.
    $prune13 = Join-Path $fixture 'prune-delete-retain'
    $null = [IO.Directory]::CreateDirectory($prune13)
    $jNew = New-RecoveryArtifact -Directory $prune13 -Name 'recovery-j-new.bzmag' -Time $base
    $jOld = New-RecoveryArtifact -Directory $prune13 -Name 'recovery-j-old.bzmag' -Time $base.AddMinutes(-10)
    $jReady = Join-Path $fixture 'prune13-ready.txt'
    $jGo = Join-Path $fixture 'prune13-go.txt'
    $jOut = Join-Path $fixture 'prune13-out.json'
    $env:BZMAG_RECOVERY_TEST_PRUNE_DELETE_READY = $jReady
    $env:BZMAG_RECOVERY_TEST_PRUNE_DELETE_GO = $jGo
    try {
        $process = Start-Process -FilePath 'powershell' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $tool,
            '-Action', 'Prune', '-Directory', $prune13, '-Keep', '1', '-Apply', '-Confirm', '-Json',
            '-CanonicalValidator', $script:canonicalValidator
        ) -PassThru -WindowStyle Hidden -RedirectStandardOutput $jOut -RedirectStandardError ($jOut + '.err')
        $deadline = [DateTime]::UtcNow.AddSeconds(90)
        while (-not (Test-Path -LiteralPath $jReady) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 25 }
        Assert-Bundle (Test-Path -LiteralPath $jReady) 'The prune never reached the delete barrier for the retain witness.'
        [IO.File]::WriteAllText(($jOld + '.retain'), 'retain', [Text.Encoding]::UTF8)
        [IO.File]::WriteAllText($jGo, 'GO', [Text.Encoding]::UTF8)
        $null = $process.WaitForExit(120000)
    } finally {
        Remove-Item Env:BZMAG_RECOVERY_TEST_PRUNE_DELETE_READY -ErrorAction SilentlyContinue
        Remove-Item Env:BZMAG_RECOVERY_TEST_PRUNE_DELETE_GO -ErrorAction SilentlyContinue
    }
    $jApplied = Get-Content -LiteralPath $jOut -Raw | ConvertFrom-Json
    Assert-Bundle (Test-Path -LiteralPath $jOld) 'A retain marker added after the fresh review was ignored.'
    Assert-Bundle (@($jApplied.skipped | Where-Object { $_ -like 'recovery-j-old.bzmag: retained after planning*' }).Count -eq 1) 'The late retain marker was not reported as skipped.'

    # A failed deletion is reported and never endangers the newest recovery.
    $prune11 = Join-Path $fixture 'prune-failed-delete'
    $null = [IO.Directory]::CreateDirectory($prune11)
    $fNew = New-RecoveryArtifact -Directory $prune11 -Name 'recovery-f-new.bzmag' -Time $base
    $fMid = New-RecoveryArtifact -Directory $prune11 -Name 'recovery-f-mid.bzmag' -Time $base.AddMinutes(-10)
    $fOld = New-RecoveryArtifact -Directory $prune11 -Name 'recovery-f-old.bzmag' -Time $base.AddMinutes(-20)
    $held = [IO.File]::Open($fMid, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try {
        $applied = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune11, '-Keep', '1', '-Apply', '-Confirm', '-Json')
    } finally {
        $held.Close()
    }
    Assert-Bundle (Test-Path -LiteralPath $fMid) 'A locked candidate was deleted or lost despite the failed deletion.'
    Assert-Bundle (Test-Path -LiteralPath $fNew) 'The newest recovery did not survive a partially failed prune.'
    Assert-Bundle (-not (Test-Path -LiteralPath $fOld)) 'Pruning stopped before the other removable candidate.'
    Assert-Bundle (@($applied.errors).Count -ge 1) 'The failed deletion was not reported.'
    $applied = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $prune11, '-Keep', '1', '-Apply', '-Confirm', '-Json')
    Assert-Bundle (-not (Test-Path -LiteralPath $fMid)) 'A retried prune did not converge on the now-deletable artifact.'

    # Apply refuses a reparse-point root (junction substitution).
    $realRoot = Join-Path $fixture 'junction-real'
    $null = [IO.Directory]::CreateDirectory($realRoot)
    New-RecoveryArtifact -Directory $realRoot -Name 'recovery-j-new.bzmag' -Time $base | Out-Null
    New-RecoveryArtifact -Directory $realRoot -Name 'recovery-j-old.bzmag' -Time $base.AddMinutes(-10) | Out-Null
    $junction = Join-Path $fixture 'junction-link'
    $junctionCreated = $true
    try { New-Item -ItemType Junction -Path $junction -Target $realRoot -ErrorAction Stop | Out-Null } catch { $junctionCreated = $false }
    if ($junctionCreated) {
        Invoke-ToolExpectFailure -Arguments @('-Action', 'Prune', '-Directory', $junction, '-Keep', '1', '-Apply', '-Confirm', '-Json') 'Apply through a junction root'
        Assert-Bundle ((Test-Path (Join-Path $realRoot 'recovery-j-old.bzmag')) -and (Test-Path (Join-Path $realRoot 'recovery-j-new.bzmag'))) 'Junction-root pruning removed files.'
    }

    # ---------------- A6/A7: verified export and import ---------------------
    $exportFixture = Join-Path $fixture 'export'
    $null = [IO.Directory]::CreateDirectory($exportFixture)
    $embedded = New-RecoveryArtifact -Directory $exportFixture -Name 'recovery-embedded.bzmag' -Time $base
    $bundleDir = Join-Path $fixture 'bundle-embedded'
    $manifest = Invoke-ToolJson -Arguments @('-Action', 'Export', '-Artifact', $embedded, '-Destination', $bundleDir, '-Json')
    Assert-Bundle ($manifest.schema -eq 'bzmag.recovery-bundle/2') 'Export manifest schema is wrong.'
    Assert-Bundle ($manifest.selfContained -eq $true) 'An independent recovery was not marked self-contained.'
    Assert-Bundle (@($manifest.dependencies).Count -eq 0) 'An independent recovery recorded dependencies.'
    Assert-Bundle (Test-Path -LiteralPath (Join-Path $bundleDir 'recovery-embedded.bzmag')) 'Bundle artifact is missing.'
    Assert-Bundle ((Get-FileSha256Test (Join-Path $bundleDir 'recovery-embedded.bzmag')) -eq [string]$manifest.artifactSha256) 'Bundle artifact hash disagrees with the manifest.'

    $sidecar = New-RecoveryArtifact -Directory $exportFixture -Name 'recovery-sidecar.bzmag' -Kind 'sidecar' -Time $base
    $sidecarBundle = Join-Path $fixture 'bundle-sidecar'
    $manifest = Invoke-ToolJson -Arguments @('-Action', 'Export', '-Artifact', $sidecar, '-Destination', $sidecarBundle, '-Json')
    Assert-Bundle ($manifest.storage -eq 'sidecar') 'Sidecar bundle recorded the wrong storage kind.'
    Assert-Bundle (@($manifest.blobs).Count -ge 1) 'Sidecar bundle recorded no blobs.'
    foreach ($blob in @($manifest.blobs)) {
        $blobPath = Join-Path (Join-Path $sidecarBundle $manifest.blobDir) ([string]$blob.sha256)
        Assert-Bundle (Test-Path -LiteralPath $blobPath) ('Bundle blob is missing: ' + $blob.sha256)
        Assert-Bundle ((Get-Item -LiteralPath $blobPath).Length -eq [int64]$blob.size) ('Bundle blob has the wrong size: ' + $blob.sha256)
        Assert-Bundle ((Get-FileSha256Test $blobPath) -eq [string]$blob.sha256) ('Bundle blob does not hash to its name: ' + $blob.sha256)
    }

    $external = New-RecoveryArtifact -Directory $exportFixture -Name 'recovery-external.bzmag' -External @('image.dds') -Time $base
    $externalBundle = Join-Path $fixture 'bundle-external'
    $manifest = Invoke-ToolJson -Arguments @('-Action', 'Export', '-Artifact', $external, '-Destination', $externalBundle, '-Json')
    Assert-Bundle ($manifest.selfContained -eq $false) 'An edit-state recovery with external dependencies claimed self-containment.'
    Assert-Bundle (@($manifest.dependencies).Count -ge 1) 'The export did not record its external dependencies.'

    Invoke-ToolExpectFailure -Arguments @('-Action', 'Export', '-Artifact', (New-PartialArtifact (Join-Path $fixture 'export') 'recovery-partial.bzmag'), '-Destination', (Join-Path $fixture 'bundle-partial'), '-Json') 'Export of a partial recovery'
    $nonEmpty = Join-Path $fixture 'nonempty-dest'
    $null = [IO.Directory]::CreateDirectory($nonEmpty)
    [IO.File]::WriteAllText((Join-Path $nonEmpty 'occupied.txt'), 'x')
    Invoke-ToolExpectFailure -Arguments @('-Action', 'Export', '-Artifact', $embedded, '-Destination', $nonEmpty, '-Json') 'Export into a non-empty destination'

    # A failed copy leaves no manifest and no half-bundle.
    $failedBundle = Join-Path $fixture 'bundle-failed-copy'
    $blobFolderName = 'recovery-sidecar.bzmag.blobs'
    $firstBlob = @(Get-ChildItem -LiteralPath (Join-Path $exportFixture $blobFolderName) -File)[0]
    $blobHandle = [IO.File]::Open($firstBlob.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
    try {
        Invoke-ToolExpectFailure -Arguments @('-Action', 'Export', '-Artifact', $sidecar, '-Destination', $failedBundle, '-Json') 'Export while a source blob is unreadable'
    } finally {
        $blobHandle.Close()
    }
    Assert-Bundle (-not (Test-Path -LiteralPath (Join-Path $failedBundle 'bundle.json'))) 'A failed export published a bundle manifest.'
    Assert-Bundle (-not (Test-Path -LiteralPath (Join-Path $failedBundle 'recovery-sidecar.bzmag'))) 'A failed export left a complete-looking artifact behind.'

    # Import round-trips, and independent recovery never consults the source.
    $importDir = Join-Path $fixture 'import-embedded'
    $import = Invoke-ToolJson -Arguments @('-Action', 'Import', '-Bundle', $bundleDir, '-Destination', $importDir, '-Json')
    Assert-Bundle ($import.schema -eq 'bzmag.recovery-import/1') 'Import result schema is wrong.'
    Assert-Bundle (Test-Path -LiteralPath (Join-Path $importDir 'recovery-embedded.bzmag')) 'Imported artifact is missing.'
    $importValidation = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $importDir, '-Keep', '1', '-Json')
    $importRow = @($importValidation.artifacts | Where-Object { $_.name -eq 'recovery-embedded.bzmag' })[0]
    Assert-Bundle ($importRow.eligible) 'The imported artifact did not re-verify as a complete recovery.'

    $importSidecarDir = Join-Path $fixture 'import-sidecar'
    $import = Invoke-ToolJson -Arguments @('-Action', 'Import', '-Bundle', $sidecarBundle, '-Destination', $importSidecarDir, '-Json')
    Assert-Bundle (Test-Path -LiteralPath (Join-Path $importSidecarDir 'recovery-sidecar.bzmag.blobs')) 'Imported sidecar folder is missing.'
    $importValidation = Invoke-ToolJson -Arguments @('-Action', 'Prune', '-Directory', $importSidecarDir, '-Keep', '1', '-Json')
    $importRow = @($importValidation.artifacts | Where-Object { $_.name -eq 'recovery-sidecar.bzmag' })[0]
    Assert-Bundle ($importRow.eligible) 'The imported sidecar artifact did not re-verify.'

    # An export interrupted before the manifest was published is refused.
    $interruptedBundle = New-CopyOfBundle $bundleDir 'bundle-interrupted'
    Remove-Item -LiteralPath (Join-Path $interruptedBundle 'bundle.json') -Force
    Invoke-ToolExpectFailure -Arguments @('-Action', 'Import', '-Bundle', $interruptedBundle, '-Destination', (Join-Path $fixture 'import-interrupted'), '-Json') 'Import of a bundle without a published manifest'

    # Dependency report survives import.
    $importExternalDir = Join-Path $fixture 'import-external'
    $import = Invoke-ToolJson -Arguments @('-Action', 'Import', '-Bundle', $externalBundle, '-Destination', $importExternalDir, '-Json')
    Assert-Bundle ($import.selfContained -eq $false) 'Imported edit-state recovery claimed self-containment.'
    Assert-Bundle (@($import.dependencies).Count -ge 1) 'Imported dependency report lost the external dependencies.'

    # Tampered manifest.
    $tampered = New-CopyOfBundle $bundleDir 'bundle-tampered'
    $manifestPath = Join-Path $tampered 'bundle.json'
    $data = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $data.artifactSha256 = ('0' * 64)
    [IO.File]::WriteAllText($manifestPath, ($data | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
    Invoke-ToolExpectFailure -Arguments @('-Action', 'Import', '-Bundle', $tampered, '-Destination', (Join-Path $fixture 'import-tampered'), '-Json') 'Import of a tampered manifest'

    # Corrupted and missing blobs.
    $corruptBundle = New-CopyOfBundle $sidecarBundle 'bundle-corrupt'
    $corruptBlob = @(Get-ChildItem -LiteralPath (Join-Path $corruptBundle 'recovery-sidecar.bzmag.blobs') -File)[0]
    $corruptBytes = [IO.File]::ReadAllBytes($corruptBlob.FullName)
    $corruptBytes[1] = $corruptBytes[1] -bxor 0x33
    [IO.File]::WriteAllBytes($corruptBlob.FullName, $corruptBytes)
    Invoke-ToolExpectFailure -Arguments @('-Action', 'Import', '-Bundle', $corruptBundle, '-Destination', (Join-Path $fixture 'import-corrupt'), '-Json') 'Import of a corrupted blob'

    $missingBundle = New-CopyOfBundle $sidecarBundle 'bundle-missing'
    $missingBlob = @(Get-ChildItem -LiteralPath (Join-Path $missingBundle 'recovery-sidecar.bzmag.blobs') -File)[0]
    Remove-Item -LiteralPath $missingBlob.FullName -Force
    Invoke-ToolExpectFailure -Arguments @('-Action', 'Import', '-Bundle', $missingBundle, '-Destination', (Join-Path $fixture 'import-missing'), '-Json') 'Import of a missing blob'

    # Unexpected members.
    $unexpectedBundle = New-CopyOfBundle $sidecarBundle 'bundle-unexpected'
    [IO.File]::WriteAllText((Join-Path $unexpectedBundle 'stray.bin'), 'stray')
    Invoke-ToolExpectFailure -Arguments @('-Action', 'Import', '-Bundle', $unexpectedBundle, '-Destination', (Join-Path $fixture 'import-unexpected'), '-Json') 'Import with an unexpected member'

    # Destination collisions are never overwritten.
    $collisionDir = Join-Path $fixture 'import-collision'
    $null = [IO.Directory]::CreateDirectory($collisionDir)
    [IO.File]::WriteAllText((Join-Path $collisionDir 'keep.txt'), 'keep')
    Invoke-ToolExpectFailure -Arguments @('-Action', 'Import', '-Bundle', $bundleDir, '-Destination', $collisionDir, '-Json') 'Import into a non-empty destination'
    Assert-Bundle ((Get-Content -LiteralPath (Join-Path $collisionDir 'keep.txt') -Raw) -eq 'keep') 'A refused import altered the destination.'

    # A failed import copy leaves no partial recovery.
    $failedImportDir = Join-Path $fixture 'import-failed-copy'
    $importBlob = @(Get-ChildItem -LiteralPath (Join-Path $sidecarBundle 'recovery-sidecar.bzmag.blobs') -File)[0]
    $importHandle = [IO.File]::Open($importBlob.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
    try {
        Invoke-ToolExpectFailure -Arguments @('-Action', 'Import', '-Bundle', $sidecarBundle, '-Destination', $failedImportDir, '-Json') 'Import while a bundle blob is unreadable'
    } finally {
        $importHandle.Close()
    }
    Assert-Bundle (-not (Test-Path -LiteralPath (Join-Path $failedImportDir 'recovery-sidecar.bzmag'))) 'A failed import left an artifact in the destination.'
    Assert-Bundle (-not (Test-Path -LiteralPath (Join-Path $failedImportDir 'recovery-sidecar.bzmag.blobs'))) 'A failed import left blobs in the destination.'

    # T-161: an oversized bundle artifact is refused before it is hashed.
    $hugeBundle = Join-Path $fixture 'bundle-huge-artifact'
    $null = [IO.Directory]::CreateDirectory($hugeBundle)
    $hugeArtifact = Join-Path $hugeBundle 'recovery-huge.bzmag'
    $hugeStream = [IO.File]::Open($hugeArtifact, [IO.FileMode]::Create)
    try { $hugeStream.SetLength(300MB) } finally { $hugeStream.Close() }
    $hugeManifest = [ordered]@{
        schema = 'bzmag.recovery-bundle/2'
        artifact = 'recovery-huge.bzmag'
        artifactSha256 = ('a' * 64)
        storage = 'embedded'
        blobs = @()
        classification = 'COMPLETE_INDEPENDENT'
        selfContained = $true
        dependencies = @()
    }
    [IO.File]::WriteAllText((Join-Path $hugeBundle 'bundle.json'), ($hugeManifest | ConvertTo-Json -Depth 6), [Text.Encoding]::UTF8)
    $hugeRefused = $false
    $hugeMessage = ''
    try { $null = & $tool -Action Import -Bundle $hugeBundle -Destination (Join-Path $fixture 'import-huge') -Json } catch { $hugeRefused = $true; $hugeMessage = $_.Exception.Message }
    Assert-Bundle $hugeRefused 'An oversized bundle artifact was not refused.'
    Assert-Bundle ($hugeMessage -like '*bound*') ('The oversized bundle artifact was not refused by its bound: ' + $hugeMessage)
    Remove-Item -LiteralPath $hugeArtifact -Force

    # T-155: a reserved device stem in a bundle artifact name is refused before
    # any path is joined or opened.
    $reservedBundle = Join-Path $fixture 'bundle-reserved-name'
    $null = [IO.Directory]::CreateDirectory($reservedBundle)
    $reservedManifest = [ordered]@{
        schema = 'bzmag.recovery-bundle/2'
        artifact = 'CON.bzmag'
        artifactSha256 = ('a' * 64)
        storage = 'embedded'
        blobs = @()
        classification = 'COMPLETE_INDEPENDENT'
        selfContained = $true
        dependencies = @()
    }
    [IO.File]::WriteAllText((Join-Path $reservedBundle 'bundle.json'), ($reservedManifest | ConvertTo-Json -Depth 6), [Text.Encoding]::UTF8)
    Invoke-ToolExpectFailure -Arguments @('-Action', 'Import', '-Bundle', $reservedBundle, '-Destination', (Join-Path $fixture 'import-reserved'), '-Json') 'A reserved bundle artifact name'

    Write-Output ('PASS: {0} recovery bundle, retention and import checks ({1})' -f $checks, $fixture)
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue }
}
