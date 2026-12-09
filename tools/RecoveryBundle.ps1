[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidateSet('Export', 'Import', 'Prune')] [string] $Action,
    [string] $Artifact,
    [string] $Destination,
    [string] $Bundle,
    # The packaged application's canonical recovery validator. Retention and
    # bundle operations refuse to certify a complete recovery without it,
    # because the editor's state-fingerprint and declaration checks live there.
    [string] $CanonicalValidator,
    [int] $CanonicalTimeoutMs = 120000,
    [string] $Directory,
    [int] $Keep = 3,
    [switch] $Apply,
    [switch] $Confirm,
    [switch] $Json
)

$ErrorActionPreference = 'Stop'

# One command may validate many artifacts. The validator binary is immutable
# for the duration of that command, so hash it once per invocation; a new
# invocation starts with an empty table and re-hashes a replaced validator.
$script:ValidatorSubjectHashCache = @{}
$MaxBundleArtifactBytes = [int64](256 * 1024 * 1024)

# Mirror of app/formats/recovery_state.gd. Retention and bundle eligibility are
# decided by the same validation the loader performs: an artifact is complete
# only when its declared payload, its exact baseline identity and its original
# manifest all verify. A classification string in the artifact is never trusted
# on its own, and an artifact whose bytes cannot be re-verified is preserved.
$EditMemberExtensions = @('bzn', 'ter', 'trn', 'inf', 'wat', 'sky')
$MaxEmbeddedBaselineBytes = [int64](32 * 1024 * 1024)
$MaxSidecarBaselineBytes = [int64](256 * 1024 * 1024)
$EmbeddedSchema = 'bzmag.recovery-baseline/1'
$SidecarSchema = 'bzmag.recovery-baseline/2'

function Get-TextSha256([string] $Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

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

# The canonical digest rule is lowercase hexadecimal, matching _is_sha256().
function Test-Sha256([string] $Value) {
    return $Value -cmatch '^[0-9a-f]{64}$'
}

function Get-Int64OrMinusOne([object] $Value) {
    if ($null -eq $Value) { return [int64]-1 }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [int32] -or $Value -is [int64] -or
        $Value -is [int16] -or $Value -is [byte] -or $Value -is [uint32] -or $Value -is [uint64]) {
        return [int64]$Value
    }
    if ($Value -is [double] -or $Value -is [single] -or $Value -is [decimal]) {
        $number = [double]$Value
        if (-not [double]::IsNaN($number) -and -not [double]::IsInfinity($number) -and
            $number -eq [math]::Floor($number) -and
            $number -ge [double][int64]::MinValue -and $number -le [double][int64]::MaxValue) {
            return [int64]$number
        }
    }
    return [int64]-1
}

function Test-LeafName([string] $Name) {
    if ([string]::IsNullOrEmpty($Name)) { return $false }
    if ($Name -ne [IO.Path]::GetFileName($Name)) { return $false }
    if ($Name.Contains('..') -or $Name.Contains('/') -or $Name.Contains('\') -or $Name.Contains(':')) { return $false }
    if ($Name -ne $Name.TrimEnd('.', ' ')) { return $false }
    $stem = $Name.Split('.')[0].ToUpperInvariant()
    if ($stem -eq 'CON' -or $stem -eq 'PRN' -or $stem -eq 'AUX' -or $stem -eq 'NUL') { return $false }
    if ($stem -match '^(COM|LPT)[1-9]$') { return $false }
    return $true
}

function Test-EditMemberName([string] $Name) {
    if (-not (Test-LeafName $Name)) { return $false }
    $extension = [IO.Path]::GetExtension($Name).TrimStart('.').ToLowerInvariant()
    return $EditMemberExtensions -contains $extension
}

function Test-SafePackageName([string] $Name) {
    if (-not (Test-LeafName $Name)) { return $false }
    return -not [string]::IsNullOrEmpty([IO.Path]::GetExtension($Name).TrimStart('.'))
}

function Test-BlobDirName([string] $Name) {
    if ([string]::IsNullOrEmpty($Name) -or $Name.Length -gt 96 -or $Name -eq '.' -or $Name -eq '..') { return $false }
    return (Test-LeafName $Name)
}

function Test-ReparseEntry([string] $Path) {
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    } catch {
        return $false
    }
    return [bool]($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

# The GDScript writer leaves a ".name.lock" folder with an "owner" record behind
# after release; the next acquisition reclaims it. Mere existence therefore is
# not ownership. A live owner handle refuses an exclusive open; an ownerless
# folder is busy only during the acquisition grace window.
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

# The standalone tools do not reimplement the editor's state-fingerprint and
# declaration checks. A supplied packaged validator opens the artifact through
# the canonical loader, which is the authority for complete recoverability.
# Without one, complete artifacts are preserved rather than guessed eligible.
function Test-CanonicalRecovery([string] $Path) {
    if (-not $CanonicalValidator) { return $null }
    $executable = (Resolve-Path -LiteralPath $CanonicalValidator).Path
    $cacheKey = Get-CanonicalSubjectKey $Path $executable
    if ($null -eq $global:BzmagCanonicalRecoveryCache) { $global:BzmagCanonicalRecoveryCache = @{} }
    if ($global:BzmagCanonicalRecoveryCache.ContainsKey($cacheKey)) {
        return $global:BzmagCanonicalRecoveryCache[$cacheKey]
    }
    $resultPath = [IO.Path]::GetTempFileName()
    try {
        $argumentLine = '--headless -- --validate-recovery "{0}" "{1}"' -f $Path, $resultPath
        $process = Start-Process -FilePath $executable -ArgumentList $argumentLine -WindowStyle Hidden -PassThru
        if (-not $process.WaitForExit([Math]::Max(5000, $CanonicalTimeoutMs))) {
            $process.Kill()
            $process.WaitForExit()
            throw 'Canonical recovery validation timed out.'
        }
        if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf)) {
            throw 'Canonical recovery validation produced no result.'
        }
        $text = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($text)) {
            throw 'Canonical recovery validation produced an empty result.'
        }
        if ($process.ExitCode -ne 0) {
            throw ("Canonical recovery validation exited with status {0}." -f $process.ExitCode)
        }
        $value = ($text | ConvertFrom-Json)
        $global:BzmagCanonicalRecoveryCache[$cacheKey] = $value
        return $value
    } finally {
        Remove-Item -LiteralPath $resultPath -Force -ErrorAction SilentlyContinue
    }
}

function Add-JsonEscapedString([Text.StringBuilder] $Builder, [string] $Value) {
    [void]$Builder.Append('"')
    foreach ($character in $Value.ToCharArray()) {
        $code = [int][char]$character
        if ($character -eq '"') { [void]$Builder.Append('\"') }
        elseif ($character -eq '\') { [void]$Builder.Append('\\') }
        elseif ($character -eq "`b") { [void]$Builder.Append('\b') }
        elseif ($character -eq "`f") { [void]$Builder.Append('\f') }
        elseif ($character -eq "`n") { [void]$Builder.Append('\n') }
        elseif ($character -eq "`r") { [void]$Builder.Append('\r') }
        elseif ($character -eq "`t") { [void]$Builder.Append('\t') }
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

# Byte-for-byte equivalent of RecoveryState.baseline_identity(): the identity
# object is compact JSON with recursively sorted keys, and the digest covers its
# UTF-8 bytes. Retention must recompute this, because the loader refuses an
# artifact whose declared identity disagrees with its own manifest.
function Get-BaselineIdentity([hashtable] $OriginalFiles, [hashtable] $MemberEntries, [string[]] $Excluded) {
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

function Get-RecoveryValidation([string] $Path) {
    $result = @{
        classification = 'FAILED'
        reason = ''
        dependencies = @()
        source = ''
        record = $null
        eligible = $false
        memberDigests = @{}
        blobDir = ''
    }
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if ($item.Length -gt $MaxBundleArtifactBytes) {
            $result.reason = 'Artifact exceeds the 256 MiB bound.'
            return $result
        }
        $record = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($record -isnot [System.Management.Automation.PSCustomObject]) {
            $result.reason = 'Artifact is not a JSON object.'
            return $result
        }
        $result.record = $record
        $recoveryProperty = $record.PSObject.Properties['recovery']
        if ($null -eq $recoveryProperty -or $recoveryProperty.Value -ne $true) {
            $result.classification = 'NOT_RECOVERY'
            $result.reason = 'Not a recovery artifact.'
            return $result
        }
        $result.source = [string]$record.source
        $baselineProperty = $record.PSObject.Properties['baseline']
        if ($null -eq $baselineProperty -or $null -eq $baselineProperty.Value) {
            $result.classification = 'PARTIAL'
            $result.reason = 'Recovery baseline is missing.'
            return $result
        }
        $baseline = $baselineProperty.Value
        if ($baseline -isnot [System.Management.Automation.PSCustomObject]) {
            $result.reason = 'Recovery baseline is malformed.'
            return $result
        }
        $completeProperty = $baseline.PSObject.Properties['complete']
        if ($null -eq $completeProperty -or $completeProperty.Value -isnot [bool]) {
            $result.reason = 'Recovery baseline complete flag is malformed.'
            return $result
        }
        if (-not [bool]$completeProperty.Value) {
            $result.classification = 'PARTIAL'
            $reasonProperty = $baseline.PSObject.Properties['reason']
            $result.reason = if ($null -ne $reasonProperty -and $null -ne $reasonProperty.Value) {
                [string]$reasonProperty.Value
            } else {
                'Recovery baseline is partial.'
            }
            return $result
        }
        $schema = [string]$baseline.schema
        if ($schema -ne $EmbeddedSchema -and $schema -ne $SidecarSchema) {
            $result.reason = 'Recovery baseline schema is unsupported.'
            return $result
        }
        $sidecar = $schema -eq $SidecarSchema
        $cap = if ($sidecar) { $MaxSidecarBaselineBytes } else { $MaxEmbeddedBaselineBytes }
        $limit = $cap
        $limitProperty = $baseline.PSObject.Properties['limitBytes']
        if ($null -ne $limitProperty) {
            $declaredLimit = Get-Int64OrMinusOne $limitProperty.Value
            if ($declaredLimit -le 0) {
                $result.reason = 'Recovery baseline limit is malformed.'
                return $result
            }
            $limit = [math]::Min([int64]$declaredLimit, [int64]$cap)
        }
        $declaredTotal = Get-Int64OrMinusOne $baseline.totalBytes
        if ($declaredTotal -le 0 -or $declaredTotal -gt $limit) {
            $result.reason = 'Recovery baseline declared total is invalid.'
            return $result
        }
        $missingProperty = $baseline.PSObject.Properties['missing']
        if ($null -ne $missingProperty -and $null -ne $missingProperty.Value) {
            if ($missingProperty.Value -isnot [System.Array] -or @($missingProperty.Value).Count -gt 0) {
                $result.reason = 'A complete recovery baseline declares missing members.'
                return $result
            }
        }
        $excludedProperty = $baseline.PSObject.Properties['excluded']
        if ($null -eq $excludedProperty -or $null -eq $excludedProperty.Value -or
            $excludedProperty.Value -isnot [System.Array]) {
            $result.reason = 'Recovery baseline has no dependency manifest.'
            return $result
        }
        $excluded = @($excludedProperty.Value)
        foreach ($name in $excluded) {
            if ($name -isnot [string] -or [string]::IsNullOrEmpty([string]$name)) {
                $result.reason = 'Recovery baseline excluded list is malformed.'
                return $result
            }
        }
        $blobFolder = ''
        if ($sidecar) {
            $blobDir = [string]$baseline.blobDir
            if (-not (Test-BlobDirName $blobDir)) {
                $result.reason = 'Recovery baseline sidecar folder is unsafe or missing.'
                return $result
            }
            $result.blobDir = $blobDir
            $blobFolder = Join-Path (Split-Path -Parent $item.FullName) $blobDir
        }
        $membersProperty = $baseline.PSObject.Properties['members']
        if ($null -eq $membersProperty -or $null -eq $membersProperty.Value -or
            $membersProperty.Value -isnot [System.Management.Automation.PSCustomObject] -or
            @($membersProperty.Value.PSObject.Properties).Count -eq 0) {
            $result.reason = 'A complete recovery baseline has no members.'
            return $result
        }
        $total = [int64]0
        $seenLower = @{}
        $missingBlobs = @()
        $memberDigests = @{}
        $memberEntries = @{}
        foreach ($property in @($membersProperty.Value.PSObject.Properties)) {
            $name = [string]$property.Name
            if (-not (Test-EditMemberName $name)) {
                $result.reason = 'Recovery baseline member name is unsafe or unsupported: ' + $name
                return $result
            }
            $lower = $name.ToLowerInvariant()
            if ($seenLower.ContainsKey($lower)) {
                $result.reason = 'Recovery baseline has case-colliding members: ' + $name
                return $result
            }
            $seenLower[$lower] = $true
            $entry = $property.Value
            if ($entry -isnot [System.Management.Automation.PSCustomObject]) {
                $result.reason = 'Recovery baseline member is malformed: ' + $name
                return $result
            }
            $size = Get-Int64OrMinusOne $entry.size
            if ($size -le 0 -or $size -gt $cap) {
                $result.reason = 'Recovery baseline member size is invalid: ' + $name
                return $result
            }
            $total += $size
            if ($total -gt $limit) {
                $result.reason = 'Recovery baseline total exceeds its limit.'
                return $result
            }
            $digest = [string]$entry.sha256
            if (-not (Test-Sha256 $digest)) {
                $result.reason = 'Recovery baseline member digest is malformed: ' + $name
                return $result
            }
            $memberDigests[$name] = $digest
            $memberEntries[$name] = @{ sha256 = $digest; size = $size }
            if ($sidecar) {
                $blobPath = Join-Path $blobFolder $digest
                if (-not (Test-Path -LiteralPath $blobPath -PathType Leaf)) {
                    $missingBlobs += $name
                    continue
                }
                $blobItem = Get-Item -LiteralPath $blobPath -Force
                if ($blobItem.Length -ne $size) {
                    $result.reason = 'Recovery baseline member size disagrees: ' + $name
                    return $result
                }
                if ((Get-FileSha256 $blobPath) -ne $digest) {
                    $result.reason = 'Recovery baseline member is corrupt: ' + $name
                    return $result
                }
            } else {
                $encoded = [string]$entry.base64
                $maxEncoded = [int64]((($MaxEmbeddedBaselineBytes + 2) / 3) * 4 + 4)
                if ([string]::IsNullOrEmpty($encoded) -or ($encoded.Length % 4) -ne 0 -or $encoded.Length -gt $maxEncoded) {
                    $result.reason = 'Recovery baseline member payload is malformed: ' + $name
                    return $result
                }
                try {
                    $bytes = [Convert]::FromBase64String($encoded)
                } catch {
                    $result.reason = 'Recovery baseline member payload is malformed: ' + $name
                    return $result
                }
                if ($bytes.Length -ne $size) {
                    $result.reason = 'Recovery baseline member size disagrees: ' + $name
                    return $result
                }
                $sha = [Security.Cryptography.SHA256]::Create()
                try {
                    $actual = ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
                } finally {
                    $sha.Dispose()
                }
                if ($actual -ne $digest) {
                    $result.reason = 'Recovery baseline member is corrupt: ' + $name
                    return $result
                }
            }
        }
        if ($missingBlobs.Count -gt 0) {
            $result.classification = 'PARTIAL'
            $result.reason = 'Recovery baseline blob is missing: ' + ($missingBlobs -join ', ')
            return $result
        }
        if ($total -ne $declaredTotal) {
            $result.reason = 'Recovery baseline declared total disagrees with its members.'
            return $result
        }

        # Identity and original-manifest agreement. The current writer always
        # emits both; an artifact omitting them cannot claim complete authority.
        $declaredIdentity = [string]$record.baselineIdentity
        if (-not (Test-Sha256 $declaredIdentity)) {
            $result.reason = 'A complete recovery artifact must carry its baseline identity.'
            return $result
        }
        $originalProperty = $record.PSObject.Properties['originalFiles']
        if ($null -eq $originalProperty -or $null -eq $originalProperty.Value -or
            $originalProperty.Value -isnot [System.Management.Automation.PSCustomObject] -or
            @($originalProperty.Value.PSObject.Properties).Count -eq 0) {
            $result.reason = 'Recovery original member identities are missing or empty.'
            return $result
        }
        $original = @{}
        $originalLower = @{}
        foreach ($property in @($originalProperty.Value.PSObject.Properties)) {
            $name = [string]$property.Name
            if (-not (Test-SafePackageName $name)) {
                $result.reason = 'Recovery original member name is unsafe or unsupported: ' + $name
                return $result
            }
            $digest = [string]$property.Value
            if (-not (Test-Sha256 $digest)) {
                $result.reason = 'Recovery original member digest is malformed: ' + $name
                return $result
            }
            $lower = $name.ToLowerInvariant()
            if ($originalLower.ContainsKey($lower) -and $originalLower[$lower] -cne $name) {
                $result.reason = 'Recovery original members collide by case: ' + $name
                return $result
            }
            $originalLower[$lower] = $name
            $original[$name] = $digest
        }
        $accounted = @{}
        foreach ($name in $memberDigests.Keys) {
            if (-not $original.ContainsKey($name)) {
                $result.reason = 'A baseline member is absent from the original identities: ' + $name
                return $result
            }
            if ($original[$name] -cne $memberDigests[$name]) {
                $result.reason = 'A baseline member disagrees with the original identity: ' + $name
                return $result
            }
            $accounted[$name] = $true
        }
        foreach ($name in $excluded) {
            $name = [string]$name
            if (-not (Test-SafePackageName $name)) {
                $result.reason = 'Recovery baseline external dependency name is unsafe: ' + $name
                return $result
            }
            $extension = [IO.Path]::GetExtension($name).TrimStart('.').ToLowerInvariant()
            if ($EditMemberExtensions -contains $extension) {
                $result.reason = 'An editable member cannot be declared as an external dependency: ' + $name
                return $result
            }
            if ($accounted.ContainsKey($name)) {
                $result.reason = 'A package member is both embedded and external: ' + $name
                return $result
            }
            if (-not $original.ContainsKey($name)) {
                $result.reason = 'An external dependency is absent from the original identities: ' + $name
                return $result
            }
            $accounted[$name] = $true
        }
        foreach ($name in $original.Keys) {
            if (-not $accounted.ContainsKey($name)) {
                $result.reason = 'An original member is accounted nowhere in the baseline manifest: ' + $name
                return $result
            }
        }
        $computedIdentity = Get-BaselineIdentity $original $memberEntries $excluded
        if ($computedIdentity -cne $declaredIdentity) {
            $result.reason = 'Recovery baseline identity does not match its contents.'
            return $result
        }
        $declaredClass = [string]$record.recoveryClassification
        $expectedClass = if ($excluded.Count -eq 0) { 'COMPLETE_INDEPENDENT' } else { 'COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES' }
        if (-not [string]::IsNullOrEmpty($declaredClass) -and $declaredClass -cne $expectedClass) {
            $result.reason = 'Recovery snapshot classification disagrees with its baseline.'
            return $result
        }
        $computedClass = if ($excluded.Count -eq 0) {
            'COMPLETE_INDEPENDENT'
        } else {
            'COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES'
        }
        $result.classification = $computedClass
        $result.dependencies = @($excluded | ForEach-Object { [string]$_ })
        $result.memberDigests = $memberDigests
        if ($CanonicalValidator) {
            try {
                $canonical = Test-CanonicalRecovery $Path
            } catch {
                $result.classification = 'FAILED'
                $result.reason = $_.Exception.Message
                return $result
            }
            if ($null -eq $canonical -or $canonical.ok -ne $true) {
                $detail = if ($null -ne $canonical -and $canonical.error) { [string]$canonical.error } else { 'the canonical loader refused the artifact' }
                $result.classification = 'FAILED'
                $result.reason = 'Canonical recovery validation refused the artifact: ' + $detail
                return $result
            }
            $canonicalClass = [string]$canonical.classification
            if ($canonicalClass -cne $computedClass) {
                $result.classification = 'FAILED'
                $result.reason = "Canonical recovery classification '$canonicalClass' disagrees with the baseline '$computedClass'."
                return $result
            }
        } else {
            # Fail closed: without the canonical loader the state fingerprint and
            # the loader's own declaration checks cannot be verified here.
            $result.reason = 'Canonical recovery validation is required; complete artifacts are preserved until a packaged validator is supplied.'
            return $result
        }
        $result.eligible = $true
        return $result
    } catch {
        $result.classification = 'FAILED'
        $result.reason = $_.Exception.Message
        $result.eligible = $false
        return $result
    }
}

# A source identity must be an absolute native path. Missing, relative or
# unparsable identities fail closed: such an artifact is preserved because the
# tool cannot prove which document it belongs to.
function Get-SourceKey([string] $Source) {
    $value = ([string]$Source).Trim()
    if ($value -eq '') { return '' }
    try {
        if (-not [IO.Path]::IsPathRooted($value)) { return '' }
        $normalized = $value.Replace('/', [IO.Path]::DirectorySeparatorChar).Replace('\', [IO.Path]::DirectorySeparatorChar)
        return [IO.Path]::GetFullPath($normalized).ToLowerInvariant()
    } catch {
        return ''
    }
}

function Get-RetentionPlan([string] $Root, [int] $Keep) {
    $root = (Resolve-Path -LiteralPath $Root).Path
    $artifacts = @(Get-ChildItem -LiteralPath $root -File -Filter 'recovery-*.bzmag' -Force |
        Sort-Object LastWriteTimeUtc -Descending)
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($artifact in $artifacts) {
        $validation = Get-RecoveryValidation $artifact.FullName
        $row = [pscustomobject]@{
            name = $artifact.Name
            path = $artifact.FullName
            source = $validation.source
            sourceKey = ''
            classification = $validation.classification
            eligible = [bool]$validation.eligible
            protected = $false
            reason = ''
            length = [int64]$artifact.Length
            sha256 = Get-FileSha256 $artifact.FullName
            modifiedUtc = $artifact.LastWriteTimeUtc.ToString('o')
            sortUtc = $artifact.LastWriteTimeUtc
            blobDir = $validation.blobDir
        }
        if ($validation.eligible) {
            $row.reason = 'Verified complete recovery.'
        } else {
            $row.protected = $true
            $row.reason = switch ($validation.classification) {
                'NOT_RECOVERY' { 'Not a recovery artifact; preserved.' }
                'PARTIAL' { 'Partial recovery; preserved for inspection. ' + $validation.reason }
                default { 'Failed recovery; preserved for inspection. ' + $validation.reason }
            }
            if ([string]::IsNullOrEmpty($validation.reason)) { $row.reason = 'Not independently recoverable; preserved.' }
        }
        $retainPath = $artifact.FullName + '.retain'
        if (Test-Path -LiteralPath $retainPath) {
            $row.protected = $true
            $row.reason = 'Explicitly retained by a .retain marker.'
        }
        if (Test-ActiveWriterLock $artifact.FullName) {
            $row.protected = $true
            $row.reason = 'Active recovery writer ownership; preserved.'
        }
        if ($validation.eligible -and -not $row.protected) {
            $row.sourceKey = Get-SourceKey $validation.source
            if ($row.sourceKey -eq '') {
                $row.protected = $true
                $row.reason = 'Source identity is missing or ambiguous; preserved.'
            }
        }
        $rows.Add($row)
    }
    $groups = @{}
    foreach ($row in $rows) {
        if (-not $row.eligible -or $row.protected) { continue }
        if (-not $groups.ContainsKey($row.sourceKey)) { $groups[$row.sourceKey] = New-Object System.Collections.Generic.List[object] }
        $groups[$row.sourceKey].Add($row)
    }
    foreach ($key in $groups.Keys) {
        $ordered = @($groups[$key] | Sort-Object sortUtc -Descending)
        for ($index = 0; $index -lt $ordered.Count; $index++) {
            if ($index -lt $Keep) {
                $ordered[$index].protected = $true
                $ordered[$index].reason = if ($index -eq 0) {
                    'Latest verified complete recovery for this source.'
                } else {
                    "Newest $Keep verified complete recoveries for this source."
                }
            }
        }
    }
    $candidates = @($rows | Where-Object { -not $_.protected })
    return [pscustomobject]@{
        root = $root
        keep = $Keep
        artifacts = $rows.ToArray()
        candidates = @($candidates)
    }
}

function Prune-Artifacts {
    if (-not $Directory) { throw 'Prune needs -Directory.' }
    if ($Keep -lt 1) { throw '-Keep must be at least 1; the latest complete recovery is never pruned.' }
    $plan = Get-RetentionPlan $Directory $Keep
    $root = $plan.root
    $removed = New-Object System.Collections.Generic.List[string]
    $skipped = New-Object System.Collections.Generic.List[string]
    $errors = New-Object System.Collections.Generic.List[string]
    if ($Apply) {
        if (-not $Confirm) { throw 'Prune is destructive; rerun with -Apply -Confirm after reviewing the plan.' }
        if (Test-ReparseEntry $root) { throw 'The recovery directory is a reparse point; refusing destructive pruning.' }
        # Deterministic test hook: production never sets these variables. It
        # suspends between the reviewed plan and the first deletion so a witness
        # can replace or retain an artifact in that exact window.
        $barrierReady = [Environment]::GetEnvironmentVariable('BZMAG_RECOVERY_TEST_PRUNE_PLAN_READY')
        if ($barrierReady) {
            [IO.File]::WriteAllText($barrierReady, 'PLAN', [Text.Encoding]::UTF8)
            $barrierGo = [Environment]::GetEnvironmentVariable('BZMAG_RECOVERY_TEST_PRUNE_PLAN_GO')
            if ($barrierGo) {
                $deadline = [DateTime]::UtcNow.AddSeconds(30)
                while (-not (Test-Path -LiteralPath $barrierGo) -and [DateTime]::UtcNow -lt $deadline) {
                    Start-Sleep -Milliseconds 25
                }
            }
        }
        foreach ($candidate in $plan.candidates) {
            if (-not (Test-Path -LiteralPath $candidate.path -PathType Leaf)) {
                $skipped.Add($candidate.name + ': already absent')
                continue
            }
            # Revalidate immediately before deletion. A fresh plan proves the
            # artifact is still beyond the newest Keep verified completes for its
            # source; the byte/time identity proves the file observed is the file
            # being removed.
            $fresh = Get-RetentionPlan $root $Keep
            $freshRow = @($fresh.artifacts | Where-Object { $_.path -eq $candidate.path })
            if ($freshRow.Count -eq 0) {
                $skipped.Add($candidate.name + ': no longer present')
                continue
            }
            $freshRow = $freshRow[0]
            if ($freshRow.protected) {
                $skipped.Add($candidate.name + ': now protected (' + $freshRow.reason + ')')
                continue
            }
            if ($freshRow.length -ne $candidate.length -or $freshRow.modifiedUtc -cne $candidate.modifiedUtc) {
                $skipped.Add($candidate.name + ': artifact changed after planning')
                continue
            }
            # Deterministic test hook: production never sets these variables. It
            # suspends after the fresh review and before the final identity check
            # so a witness can replace or retain the artifact in that window.
            $deleteReady = [Environment]::GetEnvironmentVariable('BZMAG_RECOVERY_TEST_PRUNE_DELETE_READY')
            if ($deleteReady) {
                [IO.File]::WriteAllText($deleteReady, 'READY', [Text.Encoding]::UTF8)
                $deleteGo = [Environment]::GetEnvironmentVariable('BZMAG_RECOVERY_TEST_PRUNE_DELETE_GO')
                if ($deleteGo) {
                    $deleteDeadline = [DateTime]::UtcNow.AddSeconds(30)
                    while (-not (Test-Path -LiteralPath $deleteGo) -and [DateTime]::UtcNow -lt $deleteDeadline) {
                        Start-Sleep -Milliseconds 25
                    }
                }
            }
            $currentSha = Get-FileSha256 $candidate.path
            if ($currentSha -cne $candidate.sha256 -or $currentSha -cne $freshRow.sha256) {
                $skipped.Add($candidate.name + ': artifact content changed after planning')
                continue
            }
            if (Test-Path -LiteralPath ($candidate.path + '.retain')) {
                $skipped.Add($candidate.name + ': retained after planning')
                continue
            }
            if (Test-ActiveWriterLock $candidate.path) {
                $skipped.Add($candidate.name + ': active writer after planning')
                continue
            }
            $item = Get-Item -LiteralPath $candidate.path -Force
            if (Test-ReparseEntry $item.FullName) {
                $skipped.Add($candidate.name + ': reparse point refused')
                continue
            }
            if ((Split-Path -Parent $item.FullName) -ne $root) {
                $skipped.Add($candidate.name + ': outside the recovery root')
                continue
            }
            try {
                Remove-Item -LiteralPath $candidate.path -Force -ErrorAction Stop
                $removed.Add($candidate.name)
            } catch {
                $errors.Add($candidate.name + ': ' + $_.Exception.Message)
                continue
            }
            $blobDir = [string]$candidate.blobDir
            if ($blobDir -ne '' -and (Test-BlobDirName $blobDir)) {
                $blobFolder = Join-Path $root $blobDir
                if ($blobDir -eq $candidate.name + '.blobs' -and
                    (Test-Path -LiteralPath $blobFolder -PathType Container) -and
                    -not (Test-ReparseEntry $blobFolder)) {
                    $freshAfter = Get-RetentionPlan $root $Keep
                    $claimed = @($freshAfter.artifacts | Where-Object { $_.blobDir -eq $blobDir }).Count -gt 0
                    if (-not $claimed) {
                        $children = @(Get-ChildItem -LiteralPath $blobFolder -Force -ErrorAction SilentlyContinue)
                        if ($children.Count -eq 0) {
                            try { Remove-Item -LiteralPath $blobFolder -Force -ErrorAction Stop }
                            catch { $errors.Add($blobDir + ': ' + $_.Exception.Message) }
                        }
                    }
                }
            }
        }
    }
    return [ordered]@{
        schema = 'bzmag.recovery-retention/2'
        root = $root
        keep = $Keep
        applied = [bool]$Apply
        artifacts = $plan.artifacts
        candidates = $plan.candidates
        removed = $removed.ToArray()
        skipped = $skipped.ToArray()
        errors = $errors.ToArray()
    }
}

function Get-ArtifactPath([string] $Path) {
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    Land-ReparseCheck $resolved
    return $resolved
}

function Land-ReparseCheck([string] $Path) {
    if (Test-ReparseEntry $Path) { throw "Path is a reparse point: $Path" }
}

function Test-ContainsPath([string] $Outer, [string] $Inner) {
    $outerFull = [IO.Path]::GetFullPath($Outer).TrimEnd('\')
    $innerFull = [IO.Path]::GetFullPath($Inner).TrimEnd('\')
    if ($outerFull -eq '' -or $innerFull -eq '') { return $false }
    return $innerFull.Equals($outerFull, [StringComparison]::OrdinalIgnoreCase) -or
        $innerFull.StartsWith($outerFull + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Export-Bundle {
    if (-not $Artifact -or -not $Destination) { throw 'Export needs -Artifact and -Destination.' }
    $artifactPath = Get-ArtifactPath $Artifact
    $artifactItem = Get-Item -LiteralPath $artifactPath -Force
    if ($artifactItem.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'The source artifact is a reparse point.'
    }
    $validation = Get-RecoveryValidation $artifactPath
    if (-not $validation.eligible) {
        throw "Only a verified COMPLETE recovery can be bundled; artifact is '$($validation.classification)': $($validation.reason)"
    }
    $classification = $validation.classification
    $dependencies = @($validation.dependencies)
    $selfContained = $classification -eq 'COMPLETE_INDEPENDENT'
    $artifactHash = Get-FileSha256 $artifactPath
    $artifactDir = [IO.Path]::GetFullPath((Split-Path -Parent $artifactPath))
    $destinationPath = [IO.Path]::GetFullPath($Destination)
    if (Test-ContainsPath $destinationPath $artifactPath) { throw 'Destination must not contain the source recovery store.' }
    if (Test-ContainsPath $artifactDir $destinationPath) { throw 'Destination must not be inside the source recovery store.' }
    if (Test-Path -LiteralPath $destinationPath) {
        if (-not (Test-Path -LiteralPath $destinationPath -PathType Container)) { throw "Destination is not a folder: $Destination" }
        if (Test-ReparseEntry $destinationPath) { throw 'Destination is a reparse point.' }
        if (@(Get-ChildItem -LiteralPath $destinationPath -Force -ErrorAction SilentlyContinue).Count -gt 0) {
            throw "Destination is not empty: $Destination"
        }
        $createdDestination = $false
    } else {
        $null = [IO.Directory]::CreateDirectory($destinationPath)
        $createdDestination = $true
    }
    $stage = Join-Path $destinationPath ('.bzmag-bundle-stage-' + [guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($stage)
    $publishedArtifact = $null
    $publishedBlobDir = $null
    $artifactPublished = $false
    $blobDirPublished = $false
    try {
        $artifactLeaf = Split-Path -Leaf $artifactPath
        $stageArtifact = Join-Path $stage $artifactLeaf
        Copy-Item -LiteralPath $artifactPath -Destination $stageArtifact -Force
        if ((Get-FileSha256 $stageArtifact) -ne $artifactHash) { throw 'Copied artifact does not reproduce its source bytes.' }
        $storage = 'embedded'
        $blobDir = ''
        $blobs = @()
        if ($validation.blobDir -ne '') {
            $storage = 'sidecar'
            $blobDir = [string]$validation.blobDir
            $sourceBlobFolder = Join-Path $artifactDir $blobDir
            $stageBlobFolder = Join-Path $stage $blobDir
            $null = [IO.Directory]::CreateDirectory($stageBlobFolder)
            $seen = @{}
            foreach ($name in $validation.memberDigests.Keys) {
                $digest = [string]$validation.memberDigests[$name]
                if ($seen.ContainsKey($digest)) { continue }
                $seen[$digest] = $true
                $sourceBlob = Join-Path $sourceBlobFolder $digest
                $stageBlob = Join-Path $stageBlobFolder $digest
                $sourceItem = Get-Item -LiteralPath $sourceBlob -Force
                Copy-Item -LiteralPath $sourceBlob -Destination $stageBlob -Force
                if ((Get-Item -LiteralPath $stageBlob).Length -ne $sourceItem.Length) { throw "Copied blob has the wrong size: $digest" }
                if ((Get-FileSha256 $stageBlob) -ne $digest) { throw "Copied blob does not hash to its name: $digest" }
                $blobs += [ordered]@{ sha256 = $digest; size = [int64]$sourceItem.Length }
            }
        }
        $publishedArtifact = Join-Path $destinationPath $artifactLeaf
        if (Test-Path -LiteralPath $publishedArtifact) { throw "Destination artifact already exists: $artifactLeaf" }
        [IO.File]::Move($stageArtifact, $publishedArtifact)
        $artifactPublished = $true
        if ($storage -eq 'sidecar') {
            $publishedBlobDir = Join-Path $destinationPath $blobDir
            if (Test-Path -LiteralPath $publishedBlobDir) { throw "Destination blob folder already exists: $blobDir" }
            [IO.Directory]::Move((Join-Path $stage $blobDir), $publishedBlobDir)
            $blobDirPublished = $true
        }
        if ((Get-FileSha256 $publishedArtifact) -ne $artifactHash) {
            throw 'Published artifact does not reproduce its source bytes.'
        }
        $manifest = [ordered]@{
            schema = 'bzmag.recovery-bundle/2'
            artifact = $artifactLeaf
            artifactSha256 = $artifactHash
            storage = $storage
            blobs = $blobs
            classification = $classification
            selfContained = $selfContained
            dependencies = $dependencies
        }
        if ($storage -eq 'sidecar') { $manifest.blobDir = $blobDir }
        $temporaryManifest = Join-Path $destinationPath 'bundle.json.tmp'
        [IO.File]::WriteAllText($temporaryManifest, ($manifest | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
        $finalManifest = Join-Path $destinationPath 'bundle.json'
        if (Test-Path -LiteralPath $finalManifest) { throw 'Destination manifest already exists.' }
        [IO.File]::Move($temporaryManifest, $finalManifest)
        return $manifest
    } catch {
        foreach ($temporary in @(
            (Join-Path $destinationPath 'bundle.json.tmp'),
            (Join-Path $destinationPath 'bundle.json')
        )) {
            if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
        }
        if ($artifactPublished -and (Test-Path -LiteralPath $publishedArtifact -PathType Leaf)) {
            if ((Get-FileSha256 $publishedArtifact) -eq $artifactHash) {
                Remove-Item -LiteralPath $publishedArtifact -Force -ErrorAction SilentlyContinue
            }
        }
        if ($blobDirPublished -and (Test-Path -LiteralPath $publishedBlobDir -PathType Container)) {
            $expected = @($blobs | ForEach-Object { [string]$_.sha256 })
            $foreign = $false
            foreach ($entry in @(Get-ChildItem -LiteralPath $publishedBlobDir -Force -ErrorAction SilentlyContinue)) {
                if ($entry.PSIsContainer -or $expected -notcontains $entry.Name) { $foreign = $true }
            }
            if (-not $foreign) { Remove-Item -LiteralPath $publishedBlobDir -Recurse -Force -ErrorAction SilentlyContinue }
        }
        if ($createdDestination -and (Test-Path -LiteralPath $destinationPath)) {
            $left = @(Get-ChildItem -LiteralPath $destinationPath -Force -ErrorAction SilentlyContinue)
            if ($left.Count -eq 0) { Remove-Item -LiteralPath $destinationPath -Force -ErrorAction SilentlyContinue }
        }
        throw
    } finally {
        if (Test-Path -LiteralPath $stage) {
            Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Import-Bundle {
    if (-not $Bundle -or -not $Destination) { throw 'Import needs -Bundle and -Destination.' }
    $bundleDir = (Resolve-Path -LiteralPath $Bundle).Path
    Land-ReparseCheck $bundleDir
    $manifestPath = Join-Path $bundleDir 'bundle.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'Bundle manifest is missing.' }
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($manifest -isnot [System.Management.Automation.PSCustomObject]) { throw 'Bundle manifest is not a JSON object.' }
    if ($manifest.schema -ne 'bzmag.recovery-bundle/1' -and $manifest.schema -ne 'bzmag.recovery-bundle/2') {
        throw 'Bundle manifest schema is unsupported.'
    }
    $artifactName = [string]$manifest.artifact
    if (-not (Test-LeafName $artifactName)) { throw 'Bundle artifact name is unsafe.' }
    $artifactPath = Join-Path $bundleDir $artifactName
    if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) { throw 'Bundle artifact is missing.' }
    if (Test-ReparseEntry $artifactPath) { throw 'Bundle artifact is a reparse point.' }
    $artifactItem = Get-Item -LiteralPath $artifactPath -Force
    if ($artifactItem.Length -gt $MaxBundleArtifactBytes) { throw 'Bundle artifact exceeds the 256 MiB bound.' }
    $artifactHash = [string]$manifest.artifactSha256
    if (-not (Test-Sha256 $artifactHash)) { throw 'Bundle manifest artifact digest is malformed.' }
    if ((Get-FileSha256 $artifactPath) -ne $artifactHash) {
        throw 'Bundle artifact hash disagrees with its manifest.'
    }
    $storage = [string]$manifest.storage
    $allowed = @('bundle.json', $artifactName)
    $manifestBlobs = @{}
    $blobDir = ''
    if ($storage -eq 'sidecar') {
        $blobDir = [string]$manifest.blobDir
        if (-not (Test-BlobDirName $blobDir)) { throw 'Bundle sidecar folder name is unsafe.' }
        $blobFolder = Join-Path $bundleDir $blobDir
        if (-not (Test-Path -LiteralPath $blobFolder -PathType Container)) { throw 'Bundle sidecar folder is missing.' }
        if (Test-ReparseEntry $blobFolder) { throw 'Bundle sidecar folder is a reparse point.' }
        $allowed += $blobDir
        foreach ($entry in @(Get-ChildItem -LiteralPath $bundleDir -Force)) {
            if ($allowed -notcontains $entry.Name) { throw "Unexpected bundle member: $($entry.Name)" }
        }
        foreach ($blob in @($manifest.blobs)) {
            $digest = [string]$blob.sha256
            $size = Get-Int64OrMinusOne $blob.size
            if (-not (Test-Sha256 $digest) -or $size -le 0) { throw 'Bundle manifest blob entry is malformed.' }
            $blobPath = Join-Path $blobFolder $digest
            if (-not (Test-Path -LiteralPath $blobPath -PathType Leaf)) { throw "Bundle blob is missing: $digest" }
            $blobItem = Get-Item -LiteralPath $blobPath -Force
            if ($blobItem.Length -ne $size) { throw "Bundle blob has the wrong size: $digest" }
            if ($blobItem.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Bundle blob is a reparse point: $digest" }
            if ((Get-FileSha256 $blobPath) -ne $digest) { throw "Bundle blob does not hash to its name: $digest" }
            $manifestBlobs[$digest] = $size
        }
        foreach ($entry in @(Get-ChildItem -LiteralPath $blobFolder -Force)) {
            if ($entry.PSIsContainer) { throw "Unexpected bundle blob folder member: $($entry.Name)" }
            if (-not $manifestBlobs.ContainsKey($entry.Name)) { throw "Unexpected bundle blob member: $($entry.Name)" }
        }
    } elseif ($storage -eq 'embedded') {
        foreach ($entry in @(Get-ChildItem -LiteralPath $bundleDir -Force)) {
            if ($allowed -notcontains $entry.Name) { throw "Unexpected bundle member: $($entry.Name)" }
        }
    } else {
        throw 'Bundle storage kind is unsupported.'
    }
    $validation = Get-RecoveryValidation $artifactPath
    if (-not $validation.eligible) {
        throw "Bundle artifact is not a verified COMPLETE recovery: '$($validation.classification)': $($validation.reason)"
    }
    if ($storage -eq 'sidecar') {
        $artifactDigests = @($validation.memberDigests.Values | ForEach-Object { [string]$_ } | Sort-Object -Unique)
        $bundleDigests = @($manifestBlobs.Keys | Sort-Object -Unique)
        if (($artifactDigests -join ',') -cne ($bundleDigests -join ',')) {
            throw 'Bundle blob list disagrees with the artifact manifest.'
        }
    }
    $manifestSelfContained = $manifest.PSObject.Properties['selfContained']
    $expectedSelfContained = $validation.classification -eq 'COMPLETE_INDEPENDENT'
    if ($null -ne $manifestSelfContained -and [bool]$manifestSelfContained.Value -ne $expectedSelfContained) {
        throw 'Bundle self-containment claim disagrees with the artifact dependencies.'
    }
    $destinationPath = [IO.Path]::GetFullPath($Destination)
    if (Test-ContainsPath $bundleDir $destinationPath) { throw 'Destination must not be inside the bundle.' }
    if (Test-ContainsPath $destinationPath $bundleDir) { throw 'Destination must not contain the bundle.' }
    if (Test-Path -LiteralPath $destinationPath) {
        if (-not (Test-Path -LiteralPath $destinationPath -PathType Container)) { throw "Destination is not a folder: $Destination" }
        if (Test-ReparseEntry $destinationPath) { throw 'Destination is a reparse point.' }
        if (@(Get-ChildItem -LiteralPath $destinationPath -Force -ErrorAction SilentlyContinue).Count -gt 0) {
            throw "Destination is not empty; import never overwrites: $Destination"
        }
        $createdDestination = $false
    } else {
        $null = [IO.Directory]::CreateDirectory($destinationPath)
        $createdDestination = $true
    }
    $stage = Join-Path $destinationPath ('.bzmag-import-stage-' + [guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($stage)
    $publishedArtifact = $null
    $publishedBlobDir = $null
    $artifactPublished = $false
    $blobDirPublished = $false
    try {
        $stageArtifact = Join-Path $stage $artifactName
        Copy-Item -LiteralPath $artifactPath -Destination $stageArtifact -Force
        if ((Get-FileSha256 $stageArtifact) -ne $artifactHash) { throw 'Copied artifact does not reproduce the bundle bytes.' }
        if ($storage -eq 'sidecar') {
            $sourceBlobFolder = Join-Path $bundleDir $blobDir
            $stageBlobFolder = Join-Path $stage $blobDir
            $null = [IO.Directory]::CreateDirectory($stageBlobFolder)
            foreach ($digest in $manifestBlobs.Keys) {
                $sourceBlob = Join-Path $sourceBlobFolder $digest
                $stageBlob = Join-Path $stageBlobFolder $digest
                Copy-Item -LiteralPath $sourceBlob -Destination $stageBlob -Force
                if ((Get-FileSha256 $stageBlob) -ne $digest) { throw "Copied blob does not hash to its name: $digest" }
            }
        }
        $publishedArtifact = Join-Path $destinationPath $artifactName
        if (Test-Path -LiteralPath $publishedArtifact) { throw "Destination artifact already exists: $artifactName" }
        [IO.File]::Move($stageArtifact, $publishedArtifact)
        $artifactPublished = $true
        if ($storage -eq 'sidecar') {
            $publishedBlobDir = Join-Path $destinationPath $blobDir
            if (Test-Path -LiteralPath $publishedBlobDir) { throw "Destination blob folder already exists: $blobDir" }
            [IO.Directory]::Move((Join-Path $stage $blobDir), $publishedBlobDir)
            $blobDirPublished = $true
        }
        $imported = Get-RecoveryValidation $publishedArtifact
        if (-not $imported.eligible) {
            throw 'Imported artifact did not re-verify as a complete recovery.'
        }
        return [ordered]@{
            schema = 'bzmag.recovery-import/1'
            artifact = $artifactName
            classification = $imported.classification
            selfContained = $imported.classification -eq 'COMPLETE_INDEPENDENT'
            dependencies = @($imported.dependencies)
            destination = $destinationPath
        }
    } catch {
        if ($artifactPublished -and (Test-Path -LiteralPath $publishedArtifact -PathType Leaf)) {
            if ((Get-FileSha256 $publishedArtifact) -eq $artifactHash) {
                Remove-Item -LiteralPath $publishedArtifact -Force -ErrorAction SilentlyContinue
            }
        }
        if ($blobDirPublished -and (Test-Path -LiteralPath $publishedBlobDir -PathType Container)) {
            $expected = @($manifestBlobs.Keys | ForEach-Object { [string]$_ })
            $foreign = $false
            foreach ($entry in @(Get-ChildItem -LiteralPath $publishedBlobDir -Force -ErrorAction SilentlyContinue)) {
                if ($entry.PSIsContainer -or $expected -notcontains $entry.Name) { $foreign = $true }
            }
            if (-not $foreign) { Remove-Item -LiteralPath $publishedBlobDir -Recurse -Force -ErrorAction SilentlyContinue }
        }
        if ($createdDestination -and (Test-Path -LiteralPath $destinationPath)) {
            $left = @(Get-ChildItem -LiteralPath $destinationPath -Force -ErrorAction SilentlyContinue)
            if ($left.Count -eq 0) { Remove-Item -LiteralPath $destinationPath -Force -ErrorAction SilentlyContinue }
        }
        throw
    } finally {
        if (Test-Path -LiteralPath $stage) {
            Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

$result = switch ($Action) {
    'Export' { Export-Bundle }
    'Import' { Import-Bundle }
    default { Prune-Artifacts }
}
if ($Json) { $result | ConvertTo-Json -Depth 8 -Compress } else { $result | ConvertTo-Json -Depth 8 }
