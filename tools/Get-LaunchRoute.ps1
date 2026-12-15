[CmdletBinding()]
param(
    [string] $Repo = '',
    [string] $Field = '',
    [switch] $Json,
    [switch] $Plan,
    [ValidateSet('default', 'certified')]
    [string] $Route = 'default'
)

# NS22 Wave A (F87-01..03): one authoritative launch decision, consumed by the
# production launcher (BZ_MAP_MAG.cmd) once per launch.
#
# The release pointer (BZ_MAP_MAG.release.json) names the CURRENT PUBLISHED
# artifact, which may be an uncertified candidate. The certificate of record
# (docs/acceptance-summary.json) names the LAST ACCEPTED implementation, and
# its bytes live in the single immutable store build/releases/<buildRevision>.
#
# Every mandatory field of the current schemas is required: an absent or empty
# hash is never treated as valid integrity. The authoritative helpers in
# Publication.ps1 (sha256, artifact digest, safe leaf, contained path,
# publication graph) and the canonical helper inventory are reused rather than
# reimplemented here. Historical metadata with an older schema stays historical
# evidence and never certifies or launches as a current artifact.
#
# Status values are closed:
#   candidate: AVAILABLE_CERTIFIED | AVAILABLE_UNCERTIFIED | MISSING | CORRUPT
#   certified: CERTIFIED | NO_CERTIFICATE | ARTIFACT_MISSING | ARTIFACT_CORRUPT

$ErrorActionPreference = 'Stop'
if (-not $Repo) {
    $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
}
$Repo = (Resolve-Path -LiteralPath $Repo).Path

# Authoritative identity helpers; do not duplicate their algorithms here.
. (Join-Path $PSScriptRoot 'Publication.ps1')
. (Join-Path $PSScriptRoot 'Playtest-Assets.ps1')

$script:LaunchPointerSchema = 'bzmag.release-pointer/2'
$script:LaunchManifestSchema = 'bzmag.build-manifest/5'
$script:LaunchSummarySchema = 'bzmag.acceptance-summary/1'
# Canonical helper inventory order used by Get-BzmagHelperProvenance
# (Playtest-Assets.ps1). The seven runtime helpers are mandatory; the optional
# mesh preview binary is included by the same provenance when present.
$script:LaunchHelperOrder = @(
    'tools/Start-Playtest.ps1',
    'tools/Playtest-Assets.ps1',
    'tools/Run-Ownership.ps1',
    'tools/Acceptance-Lock.ps1',
    'tools/Publication.ps1',
    'tools/Find-Bzcc.ps1',
    'tools/New-FlatTerrainSnapshot.ps1',
    'mesh-preview.exe'
)
$script:LaunchRequiredHelpers = @(
    'tools/Start-Playtest.ps1',
    'tools/Playtest-Assets.ps1',
    'tools/Run-Ownership.ps1',
    'tools/Acceptance-Lock.ps1',
    'tools/Publication.ps1',
    'tools/Find-Bzcc.ps1',
    'tools/New-FlatTerrainSnapshot.ps1'
)

function Get-LaunchProp($Object, [string] $Name) {
    if ($null -eq $Object) { return $null }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}

function Test-LaunchNonEmptyString($Value) {
    return ($Value -is [string]) -and (-not [string]::IsNullOrWhiteSpace($Value))
}

function Test-LaunchSha256($Value) {
    return ($Value -is [string]) -and ($Value -match '^[0-9a-f]{64}$')
}

function Test-LaunchRevision($Value) {
    return ($Value -is [string]) -and ($Value -match '^[0-9a-f]{40}$')
}

function Limit-LaunchDiagnostic([string] $Text, [int] $Max = 220) {
    if ($null -eq $Text) { return '' }
    $oneLine = ($Text -replace '\s+', ' ').Trim()
    if ($oneLine.Length -le $Max) { return $oneLine }
    return $oneLine.Substring(0, $Max - 3) + '...'
}

function Add-LaunchProblem($Problems, [string] $Message) {
    if ($Problems.Count -lt 24) { $Problems.Add((Limit-LaunchDiagnostic $Message 260)) }
}

function Read-LaunchJsonObject([string] $Path, [string] $Label, $Problems) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Add-LaunchProblem $Problems "$Label is missing: $Path"
        return $null
    }
    try {
        $text = [IO.File]::ReadAllText($Path, (New-Object Text.UTF8Encoding($false)))
    } catch {
        Add-LaunchProblem $Problems "$Label could not be read: $($_.Exception.Message)"
        return $null
    }
    if ([string]::IsNullOrWhiteSpace($text)) {
        Add-LaunchProblem $Problems "$Label is empty"
        return $null
    }
    try {
        $parsed = $text | ConvertFrom-Json
    } catch {
        Add-LaunchProblem $Problems "$Label is not valid JSON: $($_.Exception.Message)"
        return $null
    }
    if ($null -eq $parsed -or -not ($parsed -is [System.Management.Automation.PSCustomObject])) {
        Add-LaunchProblem $Problems "$Label is not a JSON object"
        return $null
    }
    return $parsed
}

$script:LaunchHashCache = @{}
function Get-LaunchSha([string] $Path) {
    $key = $Path.ToLowerInvariant()
    if (-not $script:LaunchHashCache.ContainsKey($key)) {
        $script:LaunchHashCache[$key] = Get-BzmagSha256 $Path
    }
    return $script:LaunchHashCache[$key]
}

function Get-LaunchHelperPath([string] $ReleaseDir, [string] $Key) {
    $leaf = $Key
    if ($Key -like 'tools/*') { $leaf = Split-Path -Leaf $Key }
    return Join-Path (Join-Path $ReleaseDir 'tools') $leaf
}

# Verify the current build-manifest/5 identity contract and every companion
# file in one immutable release directory. $Expect, when supplied, maps
# manifest field names to the identity values the caller already trusts.
function Test-LaunchReleaseManifest {
    param(
        [string] $ReleaseDir,
        [string] $ManifestPath,
        [string] $Label,
        $Expect,
        $Problems,
        [switch] $VerifyHelperFiles
    )
    $manifest = Read-LaunchJsonObject $ManifestPath "$Label manifest" $Problems
    if ($null -eq $manifest) { return $null }
    $schema = [string](Get-LaunchProp $manifest 'schema')
    if ($schema -ne $script:LaunchManifestSchema) {
        Add-LaunchProblem $Problems "$Label manifest schema '$schema' is not $($script:LaunchManifestSchema); historical manifests cannot certify or launch a current artifact"
        return $null
    }
    $required = @('buildRevision', 'publicationId', 'sourceRevision', 'sourceDigest', 'artifactDigest', 'helpersDigest', 'pckSha256', 'exeSha256')
    $requiredOk = $true
    foreach ($name in $required) {
        $value = Get-LaunchProp $manifest $name
        if (-not (Test-LaunchNonEmptyString $value)) {
            $requiredOk = $false
            Add-LaunchProblem $Problems "$Label manifest is missing mandatory field $name"
        }
    }
    if (-not $requiredOk) { return $manifest }
    if ([string](Get-LaunchProp $manifest 'publicationId') -ne [string](Get-LaunchProp $manifest 'buildRevision')) {
        Add-LaunchProblem $Problems "$Label manifest publicationId does not match buildRevision"
    }
    foreach ($name in @('sourceDigest', 'artifactDigest', 'helpersDigest', 'pckSha256', 'exeSha256')) {
        if (-not (Test-LaunchSha256 (Get-LaunchProp $manifest $name))) {
            Add-LaunchProblem $Problems "$Label manifest field $name is not a lowercase SHA-256"
        }
    }
    if (-not (Test-LaunchRevision (Get-LaunchProp $manifest 'sourceRevision'))) {
        Add-LaunchProblem $Problems "$Label manifest sourceRevision is not a 40-hex commit"
    }
    if (-not (Test-BzmagSafeLeaf ([string](Get-LaunchProp $manifest 'buildRevision')))) {
        Add-LaunchProblem $Problems "$Label manifest buildRevision is not a safe release leaf"
    }

    $helpers = Get-LaunchProp $manifest 'helpers'
    if ($null -eq $helpers -or -not ($helpers -is [System.Management.Automation.PSCustomObject])) {
        Add-LaunchProblem $Problems "$Label manifest is missing the mandatory helpers map"
    } else {
        $parts = [System.Collections.Generic.List[string]]::new()
        $present = @{}
        foreach ($entry in @($helpers.PSObject.Properties)) {
            $present[[string]$entry.Name] = $true
            if (-not (Test-LaunchSha256 $entry.Value)) {
                Add-LaunchProblem $Problems "$Label manifest helper $($entry.Name) is not a lowercase SHA-256"
                continue
            }
            if ($script:LaunchHelperOrder -notcontains [string]$entry.Name) {
                Add-LaunchProblem $Problems "$Label manifest names an unknown helper $($entry.Name)"
                continue
            }
            if ($VerifyHelperFiles) {
                $path = Get-LaunchHelperPath $ReleaseDir ([string]$entry.Name)
                if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
                    Add-LaunchProblem $Problems "$Label release helper file is missing: $($entry.Name)"
                    continue
                }
                $actual = Get-LaunchSha $path
                if ($actual -ne ([string]$entry.Value).ToLowerInvariant()) {
                    Add-LaunchProblem $Problems "$Label release helper hash mismatch: $($entry.Name)"
                }
            }
        }
        foreach ($name in $script:LaunchRequiredHelpers) {
            if (-not $present.ContainsKey($name)) {
                Add-LaunchProblem $Problems "$Label manifest is missing the mandatory helper $name"
            }
        }
        foreach ($name in $script:LaunchHelperOrder) {
            if ($present.ContainsKey($name)) {
                $parts.Add(("${name}:" + ([string](Get-LaunchProp $helpers $name)).ToLowerInvariant()))
            }
        }
        $computedHelpersDigest = if ($parts.Count -gt 0) { Get-StringSha256 ($parts -join "`n") } else { '' }
        if ($computedHelpersDigest -ne ([string](Get-LaunchProp $manifest 'helpersDigest')).ToLowerInvariant()) {
            Add-LaunchProblem $Problems "$Label manifest helpersDigest does not match its helper hashes"
        }
    }

    $computedArtifact = Get-BzmagArtifactDigest ([string](Get-LaunchProp $manifest 'pckSha256')) ([string](Get-LaunchProp $manifest 'exeSha256')) ([string](Get-LaunchProp $manifest 'helpersDigest'))
    if ($computedArtifact -ne ([string](Get-LaunchProp $manifest 'artifactDigest')).ToLowerInvariant()) {
        Add-LaunchProblem $Problems "$Label manifest artifactDigest does not match its pck/exe/helpers hashes"
    }

    if ($null -ne $Expect) {
        foreach ($key in $Expect.Keys) {
            $expectedValue = [string]$Expect[$key]
            $actualValue = [string](Get-LaunchProp $manifest $key)
            if ($actualValue -ne $expectedValue) {
                Add-LaunchProblem $Problems "$Label manifest $key '$actualValue' does not match expected '$expectedValue'"
            }
        }
    }

    foreach ($name in @('BZ_MAP_MAG.exe', 'BZ_MAP_MAG.pck')) {
        $path = Join-Path $ReleaseDir $name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Add-LaunchProblem $Problems "$Label artifact file is missing: $name"
        }
    }
    $exePath = Join-Path $ReleaseDir 'BZ_MAP_MAG.exe'
    $pckPath = Join-Path $ReleaseDir 'BZ_MAP_MAG.pck'
    if ((Test-Path -LiteralPath $exePath -PathType Leaf) -and (Test-LaunchSha256 (Get-LaunchProp $manifest 'exeSha256'))) {
        $liveExe = Get-LaunchSha $exePath
        if ($liveExe -ne ([string](Get-LaunchProp $manifest 'exeSha256')).ToLowerInvariant()) {
            Add-LaunchProblem $Problems "$Label EXE hash $liveExe != manifest $($manifest.exeSha256)"
        }
    }
    if ((Test-Path -LiteralPath $pckPath -PathType Leaf) -and (Test-LaunchSha256 (Get-LaunchProp $manifest 'pckSha256'))) {
        $livePck = Get-LaunchSha $pckPath
        if ($livePck -ne ([string](Get-LaunchProp $manifest 'pckSha256')).ToLowerInvariant()) {
            Add-LaunchProblem $Problems "$Label PCK hash $livePck != manifest $($manifest.pckSha256)"
        }
    }
    return $manifest
}

function Get-LaunchRouteResult([string] $RepoPath) {
    $pointerPath = Join-Path $RepoPath 'BZ_MAP_MAG.release.json'
    $summaryPath = Join-Path $RepoPath 'docs/acceptance-summary.json'
    $rootExe = Join-Path $RepoPath 'BZ_MAP_MAG.exe'
    $rootPck = Join-Path $RepoPath 'BZ_MAP_MAG.pck'
    $rootManifestPath = Join-Path $RepoPath 'BZ_MAP_MAG.manifest.json'
    $storeRoot = Join-Path $RepoPath 'build/releases'

    # ---------------- certified route ----------------
    $certProblems = [System.Collections.Generic.List[string]]::new()
    $certified = [ordered]@{
        status = 'NO_CERTIFICATE'
        buildRevision = ''
        sourceRevision = ''
        sourceDigest = ''
        artifactDigest = ''
        helpersDigest = ''
        exePath = ''
        pckPath = ''
        exeSha256 = ''
        pckSha256 = ''
        problems = @()
    }
    $summary = $null
    if (-not (Test-Path -LiteralPath $summaryPath -PathType Leaf)) {
        Add-LaunchProblem $certProblems 'certificate (docs/acceptance-summary.json) is missing'
    } else {
        $summary = Read-LaunchJsonObject $summaryPath 'certificate (docs/acceptance-summary.json)' $certProblems
    }
    if ($null -ne $summary) {
        $summarySchema = [string](Get-LaunchProp $summary 'schema')
        if ($summarySchema -ne $script:LaunchSummarySchema) {
            Add-LaunchProblem $certProblems "certificate schema '$summarySchema' is not $($script:LaunchSummarySchema); historical certificates are evidence only and never certify a current artifact"
        }
        $verdict = [string](Get-LaunchProp $summary 'verdict')
        if ($verdict -ne 'READY_FOR_RELEASE') {
            Add-LaunchProblem $certProblems "certificate verdict is '$verdict', not READY_FOR_RELEASE"
        }
        $subjectRevision = Get-LaunchProp $summary 'subjectRevision'
        if (-not (Test-LaunchRevision $subjectRevision)) {
            Add-LaunchProblem $certProblems 'certificate subjectRevision is missing or not a 40-hex commit'
        }
        $summarySourceDigest = Get-LaunchProp $summary 'sourceDigest'
        if (-not (Test-LaunchSha256 $summarySourceDigest)) {
            Add-LaunchProblem $certProblems 'certificate sourceDigest is missing or not a lowercase SHA-256'
        }
        $summaryHelpersDigest = Get-LaunchProp $summary 'helpersDigest'
        if (-not (Test-LaunchSha256 $summaryHelpersDigest)) {
            Add-LaunchProblem $certProblems 'certificate helpersDigest is missing or not a lowercase SHA-256'
        }
        $artifact = Get-LaunchProp $summary 'artifact'
        if ($null -eq $artifact -or -not ($artifact -is [System.Management.Automation.PSCustomObject])) {
            Add-LaunchProblem $certProblems 'certificate artifact block is missing'
        } else {
            $artifactSchema = [string](Get-LaunchProp $artifact 'schema')
            if ($artifactSchema -ne $script:LaunchManifestSchema) {
                Add-LaunchProblem $certProblems "certificate artifact schema '$artifactSchema' is not $($script:LaunchManifestSchema); historical artifacts are evidence only"
            }
            if ((Get-LaunchProp $artifact 'present') -ne $true) {
                Add-LaunchProblem $certProblems 'certificate artifact.present is not true'
            }
            if ((Get-LaunchProp $artifact 'verified') -ne $true) {
                Add-LaunchProblem $certProblems 'certificate artifact.verified is not true'
            }
            foreach ($name in @('buildRevision', 'sourceRevision', 'sourceDigest', 'artifactDigest', 'pckSha256', 'exeSha256', 'helpersDigest')) {
                if (-not (Test-LaunchNonEmptyString (Get-LaunchProp $artifact $name))) {
                    Add-LaunchProblem $certProblems "certificate artifact is missing mandatory field $name"
                }
            }
            if ($certProblems.Count -eq 0) {
                foreach ($name in @('sourceDigest', 'artifactDigest', 'pckSha256', 'exeSha256', 'helpersDigest')) {
                    if (-not (Test-LaunchSha256 (Get-LaunchProp $artifact $name))) {
                        Add-LaunchProblem $certProblems "certificate artifact field $name is not a lowercase SHA-256"
                    }
                }
                if (-not (Test-LaunchRevision (Get-LaunchProp $artifact 'sourceRevision'))) {
                    Add-LaunchProblem $certProblems 'certificate artifact sourceRevision is not a 40-hex commit'
                }
                if (-not (Test-BzmagSafeLeaf ([string](Get-LaunchProp $artifact 'buildRevision')))) {
                    Add-LaunchProblem $certProblems 'certificate artifact buildRevision is not a safe release leaf'
                }
                if ([string](Get-LaunchProp $artifact 'sourceRevision') -ne [string]$subjectRevision) {
                    Add-LaunchProblem $certProblems 'certificate artifact sourceRevision does not match subjectRevision'
                }
                if ([string](Get-LaunchProp $artifact 'sourceDigest') -ne [string]$summarySourceDigest) {
                    Add-LaunchProblem $certProblems 'certificate artifact sourceDigest does not match the certificate sourceDigest'
                }
                if ([string](Get-LaunchProp $artifact 'helpersDigest') -ne [string]$summaryHelpersDigest) {
                    Add-LaunchProblem $certProblems 'certificate artifact helpersDigest does not match the certificate helpersDigest'
                }
                $computed = Get-BzmagArtifactDigest ([string](Get-LaunchProp $artifact 'pckSha256')) ([string](Get-LaunchProp $artifact 'exeSha256')) ([string](Get-LaunchProp $artifact 'helpersDigest'))
                if ($computed -ne ([string](Get-LaunchProp $artifact 'artifactDigest')).ToLowerInvariant()) {
                    Add-LaunchProblem $certProblems 'certificate artifactDigest does not match its pck/exe/helpers hashes'
                }
            }
        }
    }
    if ($certProblems.Count -eq 0 -and $null -ne $summary) {
        $artifact = Get-LaunchProp $summary 'artifact'
        $certBuild = [string](Get-LaunchProp $artifact 'buildRevision')
        $certDir = $null
        try {
            $certDir = Resolve-BzmagContainedPath $storeRoot $certBuild
        } catch {
            Add-LaunchProblem $certProblems "certified artifact path refused: $($_.Exception.Message)"
        }
        if ($null -ne $certDir -and $certProblems.Count -eq 0) {
            $certExe = Join-Path $certDir 'BZ_MAP_MAG.exe'
            $certPck = Join-Path $certDir 'BZ_MAP_MAG.pck'
            $certManifestPath = Join-Path $certDir 'BZ_MAP_MAG.manifest.json'
            $certified.buildRevision = $certBuild
            $certified.sourceRevision = [string](Get-LaunchProp $artifact 'sourceRevision')
            $certified.sourceDigest = [string](Get-LaunchProp $artifact 'sourceDigest')
            $certified.artifactDigest = [string](Get-LaunchProp $artifact 'artifactDigest')
            $certified.helpersDigest = [string](Get-LaunchProp $artifact 'helpersDigest')
            $certified.exePath = $certExe
            $certified.pckPath = $certPck
            if (-not (Test-Path -LiteralPath $certExe -PathType Leaf) -or -not (Test-Path -LiteralPath $certPck -PathType Leaf) -or -not (Test-Path -LiteralPath $certManifestPath -PathType Leaf)) {
                $certified.status = 'ARTIFACT_MISSING'
                foreach ($missing in @($certExe, $certPck, $certManifestPath)) {
                    if (-not (Test-Path -LiteralPath $missing -PathType Leaf)) { Add-LaunchProblem $certProblems "certified artifact file is missing: $missing" }
                }
            } else {
                $certified.exeSha256 = Get-LaunchSha $certExe
                $certified.pckSha256 = Get-LaunchSha $certPck
                $expect = @{
                    buildRevision = $certBuild
                    sourceRevision = $certified.sourceRevision
                    sourceDigest = $certified.sourceDigest
                    artifactDigest = ([string](Get-LaunchProp $artifact 'artifactDigest')).ToLowerInvariant()
                    helpersDigest = $certified.helpersDigest.ToLowerInvariant()
                    pckSha256 = ([string](Get-LaunchProp $artifact 'pckSha256')).ToLowerInvariant()
                    exeSha256 = ([string](Get-LaunchProp $artifact 'exeSha256')).ToLowerInvariant()
                }
                $null = Test-LaunchReleaseManifest -ReleaseDir $certDir -ManifestPath $certManifestPath -Label 'certified' -Expect $expect -Problems $certProblems -VerifyHelperFiles
                if ($certified.exeSha256 -ne $expect.exeSha256) {
                    Add-LaunchProblem $certProblems "certified EXE hash $($certified.exeSha256) does not match certificate $($expect.exeSha256)"
                }
                if ($certified.pckSha256 -ne $expect.pckSha256) {
                    Add-LaunchProblem $certProblems "certified PCK hash $($certified.pckSha256) does not match certificate $($expect.pckSha256)"
                }
                $certified.status = if ($certProblems.Count -eq 0) { 'CERTIFIED' } else { 'ARTIFACT_CORRUPT' }
            }
        }
    }
    if ($certified.status -ne 'CERTIFIED' -and $certProblems.Count -eq 0) {
        Add-LaunchProblem $certProblems 'no valid certified artifact is available'
    }
    $certified.problems = @($certProblems | Select-Object -First 12)

    # ---------------- candidate route ----------------
    $candProblems = [System.Collections.Generic.List[string]]::new()
    $candidate = [ordered]@{
        status = 'MISSING'
        buildRevision = ''
        sourceRevision = ''
        sourceDigest = ''
        artifactDigest = ''
        helpersDigest = ''
        manifestSha256 = ''
        exePath = $rootExe
        pckPath = $rootPck
        exeSha256 = ''
        pckSha256 = ''
        problems = @()
    }
    $pointer = $null
    if (-not (Test-Path -LiteralPath $pointerPath -PathType Leaf)) {
        Add-LaunchProblem $candProblems 'release pointer (BZ_MAP_MAG.release.json) is missing'
    } else {
        $pointer = Read-LaunchJsonObject $pointerPath 'release pointer (BZ_MAP_MAG.release.json)' $candProblems
    }
    if ($null -ne $pointer) {
        $pointerSchema = [string](Get-LaunchProp $pointer 'schema')
        if ($pointerSchema -ne $script:LaunchPointerSchema) {
            Add-LaunchProblem $candProblems "release pointer schema '$pointerSchema' is not $($script:LaunchPointerSchema); historical pointers are evidence only and cannot launch a current candidate"
        }
        $pointerRequired = @('buildRevision', 'publicationId', 'releaseDir', 'artifactDigest', 'pckSha256', 'exeSha256', 'sourceRevision', 'sourceDigest', 'helpersDigest', 'manifestSha256')
        foreach ($name in $pointerRequired) {
            if (-not (Test-LaunchNonEmptyString (Get-LaunchProp $pointer $name))) {
                Add-LaunchProblem $candProblems "release pointer is missing mandatory field $name"
            }
        }
        if ($candProblems.Count -eq 0) {
            foreach ($name in @('artifactDigest', 'pckSha256', 'exeSha256', 'sourceDigest', 'helpersDigest', 'manifestSha256')) {
                if (-not (Test-LaunchSha256 (Get-LaunchProp $pointer $name))) {
                    Add-LaunchProblem $candProblems "release pointer field $name is not a lowercase SHA-256"
                }
            }
            if (-not (Test-LaunchRevision (Get-LaunchProp $pointer 'sourceRevision'))) {
                Add-LaunchProblem $candProblems 'release pointer sourceRevision is not a 40-hex commit'
            }
            $pointerBuild = [string](Get-LaunchProp $pointer 'buildRevision')
            if (-not (Test-BzmagSafeLeaf $pointerBuild)) {
                Add-LaunchProblem $candProblems 'release pointer buildRevision is not a safe release leaf'
            }
            if ([string](Get-LaunchProp $pointer 'publicationId') -ne $pointerBuild) {
                Add-LaunchProblem $candProblems 'release pointer publicationId does not match buildRevision'
            }
            $pointerReleaseDir = ([string](Get-LaunchProp $pointer 'releaseDir')).Replace('\', '/')
            if ($pointerReleaseDir -ne "build/releases/$pointerBuild") {
                Add-LaunchProblem $candProblems "release pointer releaseDir '$pointerReleaseDir' does not name build/releases/$pointerBuild"
            }
            $computedArtifact = Get-BzmagArtifactDigest ([string](Get-LaunchProp $pointer 'pckSha256')) ([string](Get-LaunchProp $pointer 'exeSha256')) ([string](Get-LaunchProp $pointer 'helpersDigest'))
            if ($computedArtifact -ne ([string](Get-LaunchProp $pointer 'artifactDigest')).ToLowerInvariant()) {
                Add-LaunchProblem $candProblems 'release pointer artifactDigest does not match its pck/exe/helpers hashes'
            }
        }
    }
    if ($candProblems.Count -eq 0 -and $null -ne $pointer) {
        $pointerBuild = [string](Get-LaunchProp $pointer 'buildRevision')
        $candidate.buildRevision = $pointerBuild
        $candidate.sourceRevision = [string](Get-LaunchProp $pointer 'sourceRevision')
        $candidate.sourceDigest = [string](Get-LaunchProp $pointer 'sourceDigest')
        $candidate.artifactDigest = [string](Get-LaunchProp $pointer 'artifactDigest')
        $candidate.helpersDigest = [string](Get-LaunchProp $pointer 'helpersDigest')
        $candidate.manifestSha256 = [string](Get-LaunchProp $pointer 'manifestSha256')
        $missingCore = $false
        if (-not (Test-Path -LiteralPath $rootExe -PathType Leaf)) {
            $missingCore = $true
            Add-LaunchProblem $candProblems "candidate executable is missing: $rootExe"
        }
        if (-not (Test-Path -LiteralPath $rootPck -PathType Leaf)) {
            $missingCore = $true
            Add-LaunchProblem $candProblems "candidate pack is missing: $rootPck"
        }
        if ($missingCore) {
            $candidate.status = 'MISSING'
        } else {
            if (-not (Test-Path -LiteralPath $rootManifestPath -PathType Leaf)) {
                Add-LaunchProblem $candProblems "required companion manifest is missing: $rootManifestPath"
            }
            if (-not (Test-Path -LiteralPath $rootManifestPath -PathType Leaf)) {
                $candidate.status = 'CORRUPT'
            } else {
                $candidate.exeSha256 = Get-LaunchSha $rootExe
                $candidate.pckSha256 = Get-LaunchSha $rootPck
                if ($candidate.exeSha256 -ne ([string](Get-LaunchProp $pointer 'exeSha256')).ToLowerInvariant()) {
                    Add-LaunchProblem $candProblems "candidate EXE hash $($candidate.exeSha256) does not match pointer $($pointer.exeSha256)"
                }
                if ($candidate.pckSha256 -ne ([string](Get-LaunchProp $pointer 'pckSha256')).ToLowerInvariant()) {
                    Add-LaunchProblem $candProblems "candidate PCK hash $($candidate.pckSha256) does not match pointer $($pointer.pckSha256)"
                }
                $liveManifestSha = Get-LaunchSha $rootManifestPath
                if ($liveManifestSha -ne ([string](Get-LaunchProp $pointer 'manifestSha256')).ToLowerInvariant()) {
                    Add-LaunchProblem $candProblems "candidate manifest hash $liveManifestSha does not match pointer $($pointer.manifestSha256)"
                }
                $expect = @{
                    buildRevision = $pointerBuild
                    sourceRevision = $candidate.sourceRevision
                    sourceDigest = $candidate.sourceDigest
                    artifactDigest = $candidate.artifactDigest.ToLowerInvariant()
                    helpersDigest = $candidate.helpersDigest.ToLowerInvariant()
                    pckSha256 = ([string](Get-LaunchProp $pointer 'pckSha256')).ToLowerInvariant()
                    exeSha256 = ([string](Get-LaunchProp $pointer 'exeSha256')).ToLowerInvariant()
                }
                $null = Test-LaunchReleaseManifest -ReleaseDir $RepoPath -ManifestPath $rootManifestPath -Label 'candidate root' -Expect $expect -Problems $candProblems
                # The referenced immutable release directory is the companion set
                # named by the publication graph: manifest, exe, pck and helpers.
                $releaseDir = $null
                try {
                    $releaseDir = Resolve-BzmagContainedPath $storeRoot $pointerBuild
                } catch {
                    Add-LaunchProblem $candProblems "candidate release directory refused: $($_.Exception.Message)"
                }
                if ($null -ne $releaseDir) {
                    if (-not (Test-Path -LiteralPath $releaseDir -PathType Container)) {
                        Add-LaunchProblem $candProblems "candidate release directory is missing: $releaseDir"
                    } else {
                        $null = Test-LaunchReleaseManifest -ReleaseDir $releaseDir -ManifestPath (Join-Path $releaseDir 'BZ_MAP_MAG.manifest.json') -Label 'candidate release' -Expect $expect -Problems $candProblems -VerifyHelperFiles
                    }
                }
                $candidate.status = if ($candProblems.Count -eq 0) { 'AVAILABLE_UNCERTIFIED' } else { 'CORRUPT' }
            }
        }
    } elseif ($candProblems.Count -gt 0) {
        # A pointer that exists but is malformed/incomplete is corrupt metadata;
        # an absent pointer is a missing candidate.
        if ($null -ne $pointer -or (Test-Path -LiteralPath $pointerPath -PathType Leaf)) {
            $candidate.status = 'CORRUPT'
        } else {
            $candidate.status = 'MISSING'
        }
    }
    $candidate.problems = @($candProblems | Select-Object -First 12)

    # ---------------- exact artifact equivalence (F87-03) ----------------
    # A matching build label is not proof of byte equivalence: every mandatory
    # identity field and the actual EXE/PCK bytes must agree, and both sides
    # must already be individually verified.
    $equivalenceProblems = [System.Collections.Generic.List[string]]::new()
    $sameArtifact = $false
    if ($certified.status -eq 'CERTIFIED' -and $candidate.status -in @('AVAILABLE_CERTIFIED', 'AVAILABLE_UNCERTIFIED')) {
        foreach ($name in @('buildRevision', 'sourceRevision', 'sourceDigest', 'artifactDigest', 'helpersDigest', 'exeSha256', 'pckSha256')) {
            if ([string]$certified[$name] -ne [string]$candidate[$name]) {
                Add-LaunchProblem $equivalenceProblems "identity field $name differs between certificate and candidate"
            }
        }
        if ($certified.exeSha256 -ne $candidate.exeSha256) { Add-LaunchProblem $equivalenceProblems 'actual EXE bytes differ from the certified artifact' }
        if ($certified.pckSha256 -ne $candidate.pckSha256) { Add-LaunchProblem $equivalenceProblems 'actual PCK bytes differ from the certified artifact' }
        if ($equivalenceProblems.Count -eq 0) {
            $sameArtifact = $true
            $candidate.status = 'AVAILABLE_CERTIFIED'
        } else {
            $candidate.status = 'AVAILABLE_UNCERTIFIED'
        }
    }
    if ($candidate.status -eq 'AVAILABLE_CERTIFIED' -and -not $sameArtifact) { $candidate.status = 'AVAILABLE_UNCERTIFIED' }

    $result = [ordered]@{
        schema = 'bzmag.launch-route/2'
        repo = $RepoPath
        candidate = $candidate
        certified = $certified
        sameBuild = $sameArtifact
        sameArtifact = $sameArtifact
        equivalenceProblems = @($equivalenceProblems | Select-Object -First 8)
        defaultLaunch = if ($candidate.status -like 'AVAILABLE_*') { $rootExe } else { '' }
        certifiedLaunch = if ($certified.status -eq 'CERTIFIED') { $certified.exePath } else { '' }
    }
    return $result
}

$result = Get-LaunchRouteResult $Repo

# ---------------- single-call launch plan for BZ_MAP_MAG.cmd ----------------
if ($Plan) {
    $problems = [System.Collections.Generic.List[string]]::new()
    $exitCode = 0
    $message = ''
    $exe = ''
    $workDir = ''
    $status = ''
    if ($Route -eq 'certified') {
        $status = [string]$result.certified.status
        if ($result.certifiedLaunch) {
            $exe = [string]$result.certifiedLaunch
            $workDir = Split-Path -Parent $exe
            $message = "certified artifact $($result.certified.buildRevision)"
        } else {
            $exitCode = if ($status -eq 'ARTIFACT_CORRUPT') { 4 } else { 3 }
            foreach ($p in @($result.certified.problems)) { $problems.Add([string]$p) }
            $message = "certified route unavailable ($status): " + ($problems -join '; ')
        }
    } else {
        $status = [string]$result.candidate.status
        if ($result.defaultLaunch) {
            $exe = [string]$result.defaultLaunch
            $workDir = $Repo
            if ($status -eq 'AVAILABLE_CERTIFIED') {
                $message = "certified candidate $($result.candidate.buildRevision)"
            } else {
                $message = "UNCERTIFIED candidate $($result.candidate.buildRevision) (use --certified for the last accepted artifact)"
            }
        } else {
            $exitCode = if ($status -eq 'CORRUPT') { 4 } else { 3 }
            foreach ($p in @($result.candidate.problems)) { $problems.Add([string]$p) }
            $message = "candidate route unavailable ($status): " + ($problems -join '; ')
        }
    }
    $cleanMessage = (. { param($t) if ($null -eq $t) { '' } else { ($t -replace '[\r\n]+', ' ').Trim() } } $message)
    Write-Output ("exit=$exitCode")
    Write-Output ("status=$status")
    Write-Output ("exe=$exe")
    Write-Output ("workdir=$workDir")
    Write-Output ("message=$cleanMessage")
    exit 0
}

if ($Json) {
    Write-Output ($result | ConvertTo-Json -Depth 8 -Compress)
    exit 0
}

if ($Field) {
    $value = switch ($Field) {
        'candidateStatus' { $result.candidate.status }
        'certifiedStatus' { $result.certified.status }
        'candidateExe' { $result.defaultLaunch }
        'candidateWorkDir' { if ($result.defaultLaunch) { $Repo } else { '' } }
        'certifiedExe' { $result.certifiedLaunch }
        'certifiedWorkDir' { if ($result.certifiedLaunch) { Split-Path -Parent $result.certifiedLaunch } else { '' } }
        'certifiedRevision' { $result.certified.buildRevision }
        'candidateRevision' { $result.candidate.buildRevision }
        'sameBuild' { if ($result.sameBuild) { 'true' } else { 'false' } }
        'sameArtifact' { if ($result.sameArtifact) { 'true' } else { 'false' } }
        default { throw "Unknown field: $Field" }
    }
    Write-Output $value
    exit 0
}

Write-Output ('candidate: {0} revision={1} exe={2}' -f $result.candidate.status, $result.candidate.buildRevision, $result.candidate.exePath)
if (@($result.candidate.problems).Count -gt 0) {
    foreach ($p in @($result.candidate.problems)) { Write-Output ('  candidate problem: {0}' -f $p) }
}
Write-Output ('certified: {0} revision={1} exe={2}' -f $result.certified.status, $result.certified.buildRevision, $result.certified.exePath)
if (@($result.certified.problems).Count -gt 0) {
    foreach ($p in @($result.certified.problems)) { Write-Output ('  certified problem: {0}' -f $p) }
}
Write-Output ('same implementation: {0}' -f $result.sameBuild)
if (@($result.equivalenceProblems).Count -gt 0) {
    foreach ($p in @($result.equivalenceProblems)) { Write-Output ('  equivalence problem: {0}' -f $p) }
}
if ($result.defaultLaunch) { Write-Output ('default launch (current published artifact): {0}' -f $result.defaultLaunch) }
else { Write-Output 'default launch: unavailable' }
if ($result.certifiedLaunch) { Write-Output ('certified launch: {0}' -f $result.certifiedLaunch) }
else { Write-Output 'certified launch: unavailable' }
