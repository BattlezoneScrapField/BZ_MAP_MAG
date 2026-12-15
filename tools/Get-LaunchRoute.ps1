[CmdletBinding()]
param(
    [string] $Repo = '',
    [string] $Field = '',
    [switch] $Json
)

# NS21 Wave G (F86-06): candidate vs certified launch authority in one place.
#
# The release pointer (BZ_MAP_MAG.release.json) names the CURRENT published
# artifact, which may be an uncertified candidate. The certificate of record
# (docs/acceptance-summary.json + docs/ROADMAP_BZMAG_CHECKPOINT.md + EVIDENCE)
# names the LAST ACCEPTED implementation, and its bytes live in the single
# immutable store build/releases/<buildRevision>. A successful build never
# becomes certified by publication alone; this resolver never promotes one.
#
# Status values are closed:
#   candidate: AVAILABLE_CERTIFIED | AVAILABLE_UNCERTIFIED | MISSING | CORRUPT
#   certified: CERTIFIED | NO_CERTIFICATE | ARTIFACT_MISSING | ARTIFACT_CORRUPT

$ErrorActionPreference = 'Stop'
if (-not $Repo) {
    $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
}
$Repo = (Resolve-Path -LiteralPath $Repo).Path

function Read-JsonFile([string] $Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $text = [IO.File]::ReadAllText($Path, (New-Object Text.UTF8Encoding($false)))
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    return $text | ConvertFrom-Json
}
function Get-Sha256([string] $Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$pointerPath = Join-Path $Repo 'BZ_MAP_MAG.release.json'
$summaryPath = Join-Path $Repo 'docs/acceptance-summary.json'
$rootExe = Join-Path $Repo 'BZ_MAP_MAG.exe'
$rootPck = Join-Path $Repo 'BZ_MAP_MAG.pck'
$storeRoot = Join-Path $Repo 'build/releases'

$summary = Read-JsonFile $summaryPath
$pointer = Read-JsonFile $pointerPath

$certified = [ordered]@{
    status = 'NO_CERTIFICATE'
    buildRevision = ''
    sourceRevision = ''
    exePath = ''
    pckPath = ''
    exeSha256 = ''
    pckSha256 = ''
}
if ($null -ne $summary -and [string]$summary.verdict -eq 'READY_FOR_RELEASE' -and $null -ne $summary.artifact) {
    $certBuild = [string]$summary.artifact.buildRevision
    if ($certBuild) {
        $certDir = Join-Path $storeRoot $certBuild
        $certExe = Join-Path $certDir 'BZ_MAP_MAG.exe'
        $certPck = Join-Path $certDir 'BZ_MAP_MAG.pck'
        $certified.buildRevision = $certBuild
        $certified.sourceRevision = [string]$summary.subjectRevision
        $certified.exePath = $certExe
        $certified.pckPath = $certPck
        if (-not (Test-Path -LiteralPath $certExe -PathType Leaf) -or -not (Test-Path -LiteralPath $certPck -PathType Leaf)) {
            $certified.status = 'ARTIFACT_MISSING'
        } else {
            $certified.exeSha256 = Get-Sha256 $certExe
            $certified.pckSha256 = Get-Sha256 $certPck
            $exeOk = (-not [string]$summary.artifact.exeSha256) -or ($certified.exeSha256 -eq ([string]$summary.artifact.exeSha256).ToLowerInvariant())
            $pckOk = (-not [string]$summary.artifact.pckSha256) -or ($certified.pckSha256 -eq ([string]$summary.artifact.pckSha256).ToLowerInvariant())
            $certified.status = if ($exeOk -and $pckOk) { 'CERTIFIED' } else { 'ARTIFACT_CORRUPT' }
        }
    }
}

$candidate = [ordered]@{
    status = 'MISSING'
    buildRevision = ''
    sourceRevision = ''
    exePath = $rootExe
    pckPath = $rootPck
    exeSha256 = ''
    pckSha256 = ''
}
if ($null -ne $pointer) {
    $candidate.buildRevision = [string]$pointer.buildRevision
    $candidate.sourceRevision = [string]$pointer.sourceRevision
    if ((Test-Path -LiteralPath $rootExe -PathType Leaf) -and (Test-Path -LiteralPath $rootPck -PathType Leaf)) {
        $candidate.exeSha256 = Get-Sha256 $rootExe
        $candidate.pckSha256 = Get-Sha256 $rootPck
        $exeOk = (-not [string]$pointer.exeSha256) -or ($candidate.exeSha256 -eq ([string]$pointer.exeSha256).ToLowerInvariant())
        $pckOk = (-not [string]$pointer.pckSha256) -or ($candidate.pckSha256 -eq ([string]$pointer.pckSha256).ToLowerInvariant())
        if ($exeOk -and $pckOk) {
            $candidate.status = if ($certified.status -eq 'CERTIFIED' -and $candidate.buildRevision -eq $certified.buildRevision) {
                'AVAILABLE_CERTIFIED'
            } else {
                'AVAILABLE_UNCERTIFIED'
            }
        } else {
            $candidate.status = 'CORRUPT'
        }
    }
}

$sameBuild = ($certified.status -eq 'CERTIFIED') -and ($candidate.status -eq 'AVAILABLE_CERTIFIED') -and ($candidate.buildRevision -eq $certified.buildRevision)
$result = [ordered]@{
    schema = 'bzmag.launch-route/1'
    repo = $Repo
    candidate = $candidate
    certified = $certified
    sameBuild = $sameBuild
    defaultLaunch = if ($candidate.status -like 'AVAILABLE_*') { $rootExe } else { '' }
    certifiedLaunch = if ($certified.status -eq 'CERTIFIED') { $certified.exePath } else { '' }
}

if ($Json) {
    Write-Output ($result | ConvertTo-Json -Depth 8 -Compress)
    exit 0
}

if ($Field) {
    $value = switch ($Field) {
        'candidateStatus' { $candidate.status }
        'certifiedStatus' { $certified.status }
        'candidateExe' { $result.defaultLaunch }
        'certifiedExe' { $result.certifiedLaunch }
        'certifiedWorkDir' { if ($result.certifiedLaunch) { Split-Path -Parent $result.certifiedLaunch } else { '' } }
        'certifiedRevision' { $certified.buildRevision }
        'candidateRevision' { $candidate.buildRevision }
        'sameBuild' { if ($sameBuild) { 'true' } else { 'false' } }
        default { throw "Unknown field: $Field" }
    }
    Write-Output $value
    exit 0
}

Write-Output ('candidate: {0} revision={1} exe={2}' -f $candidate.status, $candidate.buildRevision, $candidate.exePath)
Write-Output ('certified: {0} revision={1} exe={2}' -f $certified.status, $certified.buildRevision, $certified.exePath)
Write-Output ('same implementation: {0}' -f $sameBuild)
if ($result.defaultLaunch) { Write-Output ('default launch (current published artifact): {0}' -f $result.defaultLaunch) }
else { Write-Output 'default launch: unavailable' }
if ($result.certifiedLaunch) { Write-Output ('certified launch: {0}' -f $result.certifiedLaunch) }
else { Write-Output 'certified launch: unavailable' }
