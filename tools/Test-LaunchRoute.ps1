[CmdletBinding()]
param()

# NS21 Wave G (F86-06) fixture oracle for tools/Get-LaunchRoute.ps1.
# Proves the seven states the handoff names: an uncertified candidate beside a
# valid certificate, a failed candidate acceptance (the certificate does not
# move), an interrupted candidate build, successful certification, rollback,
# a corrupt candidate, and a missing certified artifact. Every case runs the
# real resolver against a throwaway repo.

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
$routeScript = Join-Path $PSScriptRoot 'Get-LaunchRoute.ps1'
$scratch = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('bzmag-launch-route-' + [guid]::NewGuid().ToString('N')))).FullName
$script:assertions = 0
$script:failures = @()
function Assert-Route([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Output "FAIL: $Message" }
}
function Write-TextFile([string] $Path, [string] $Text) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}
function Get-FixtureSha([string] $Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function New-Fixture([string] $Name) {
    $dir = Join-Path $scratch $Name
    $null = New-Item -ItemType Directory -Path (Join-Path $dir 'docs') -Force
    return $dir
}
function Add-Artifact([string] $RepoDir, [string] $BuildRevision, [string] $ExeText, [string] $PckText) {
    $dir = Join-Path $RepoDir ('build/releases/' + $BuildRevision)
    Write-TextFile (Join-Path $dir 'BZ_MAP_MAG.exe') $ExeText
    Write-TextFile (Join-Path $dir 'BZ_MAP_MAG.pck') $PckText
    return @{
        exe = (Get-FixtureSha (Join-Path $dir 'BZ_MAP_MAG.exe'))
        pck = (Get-FixtureSha (Join-Path $dir 'BZ_MAP_MAG.pck'))
    }
}
function Set-RootArtifact([string] $RepoDir, [string] $ExeText, [string] $PckText) {
    Write-TextFile (Join-Path $RepoDir 'BZ_MAP_MAG.exe') $ExeText
    Write-TextFile (Join-Path $RepoDir 'BZ_MAP_MAG.pck') $PckText
    return @{
        exe = (Get-FixtureSha (Join-Path $RepoDir 'BZ_MAP_MAG.exe'))
        pck = (Get-FixtureSha (Join-Path $RepoDir 'BZ_MAP_MAG.pck'))
    }
}
function Set-Pointer([string] $RepoDir, [string] $BuildRevision, $Hashes, [string] $SourceRevision) {
    $pointer = [ordered]@{
        schema = 'bzmag.release-pointer/2'
        buildRevision = $BuildRevision
        publicationId = $BuildRevision
        releaseDir = ('build/releases/' + $BuildRevision)
        artifactDigest = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'
        exeSha256 = $Hashes.exe
        pckSha256 = $Hashes.pck
        sourceRevision = $SourceRevision
    }
    Write-TextFile (Join-Path $RepoDir 'BZ_MAP_MAG.release.json') ($pointer | ConvertTo-Json -Depth 5)
}
function Set-Summary([string] $RepoDir, [string] $SubjectRevision, [string] $BuildRevision, $Hashes, [string] $Verdict) {
    $summary = [ordered]@{
        schema = 'bzmag.acceptance-summary/1'
        verdict = $Verdict
        level = 'RELEASE'
        subjectRevision = $SubjectRevision
        artifact = [ordered]@{
            present = $true
            buildRevision = $BuildRevision
            pckSha256 = $Hashes.pck
            exeSha256 = $Hashes.exe
        }
    }
    Write-TextFile (Join-Path $RepoDir 'docs/acceptance-summary.json') ($summary | ConvertTo-Json -Depth 5)
}
function Invoke-Route([string] $RepoDir) {
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $routeScript -Repo $RepoDir -Json
    if ($LASTEXITCODE -ne 0) { throw "resolver failed on $RepoDir : $out" }
    return ($out | ConvertFrom-Json)
}

$revA = 'aaaaaaa-111111111111-clean-aaaaaaaaaaaa'
$revB = 'bbbbbbb-222222222222-dirty-bbbbbbbbbbbb'

# 1. Valid previous certificate A, a published but uncertified candidate B.
$one = New-Fixture 'valid-prev-uncertified-candidate'
$artA = Add-Artifact $one $revA 'certified-exe-A' 'certified-pck-A'
$rootB = Set-RootArtifact $one 'candidate-exe-B' 'candidate-pck-B'
Set-Pointer $one $revB $rootB 'bbbbbbb2222222222222222222222222222222222'
Set-Summary $one 'aaaaaaa1111111111111111111111111111111111' $revA $artA 'READY_FOR_RELEASE'
$route = Invoke-Route $one
Assert-Route ($route.certified.status -eq 'CERTIFIED' -and $route.certified.buildRevision -eq $revA) 'case 1: the certificate still names A'
Assert-Route ($route.candidate.status -eq 'AVAILABLE_UNCERTIFIED' -and $route.candidate.buildRevision -eq $revB) 'case 1: the candidate is available but uncertified'
Assert-Route (-not $route.sameBuild) 'case 1: candidate and certificate are distinct implementations'
Assert-Route ($route.certifiedLaunch -like '*build*releases*' -and $route.defaultLaunch -like '*BZ_MAP_MAG.exe') 'case 1: two unambiguous launch routes'

# 2. Failed candidate acceptance: the summary was not replaced, so the
# previous certificate A remains the certified route (same observable state).
$two = New-Fixture 'failed-candidate-acceptance'
$artA2 = Add-Artifact $two $revA 'certified-exe-A' 'certified-pck-A'
$rootB2 = Set-RootArtifact $two 'candidate-exe-B' 'candidate-pck-B'
Set-Pointer $two $revB $rootB2 'bbbbbbb2222222222222222222222222222222222'
Set-Summary $two 'aaaaaaa1111111111111111111111111111111111' $revA $artA2 'READY_FOR_RELEASE'
$route = Invoke-Route $two
Assert-Route ($route.certified.status -eq 'CERTIFIED' -and $route.certified.buildRevision -eq $revA) 'case 2: a failed candidate run does not displace the certificate'
Assert-Route ($route.candidate.status -eq 'AVAILABLE_UNCERTIFIED') 'case 2: the failed candidate stays uncertified'

# 3. Interrupted candidate build: the root artifact is incomplete/missing but
# the certified store artifact is untouched.
$three = New-Fixture 'interrupted-candidate-build'
$artA3 = Add-Artifact $three $revA 'certified-exe-A' 'certified-pck-A'
Set-Pointer $three $revB @{ exe = 'missing-exe-hash'; pck = 'missing-pck-hash' } 'bbbbbbb2222222222222222222222222222222222'
Set-Summary $three 'aaaaaaa1111111111111111111111111111111111' $revA $artA3 'READY_FOR_RELEASE'
$route = Invoke-Route $three
Assert-Route ($route.candidate.status -eq 'MISSING') 'case 3: an interrupted build leaves no launchable candidate'
Assert-Route ($route.certified.status -eq 'CERTIFIED') 'case 3: the certified artifact still launches'
Assert-Route ($route.defaultLaunch -eq '') 'case 3: the default route refuses the incomplete candidate'

# 4. Successful candidate certification: summary and pointer agree on B.
$four = New-Fixture 'successful-certification'
$artB4 = Add-Artifact $four $revB 'certified-exe-B' 'certified-pck-B'
$rootB4 = Set-RootArtifact $four 'certified-exe-B' 'certified-pck-B'
Set-Pointer $four $revB $rootB4 'bbbbbbb2222222222222222222222222222222222'
Set-Summary $four 'bbbbbbb2222222222222222222222222222222222' $revB $artB4 'READY_FOR_RELEASE'
$route = Invoke-Route $four
Assert-Route ($route.certified.status -eq 'CERTIFIED' -and $route.certified.buildRevision -eq $revB) 'case 4: certification names B'
Assert-Route ($route.candidate.status -eq 'AVAILABLE_CERTIFIED' -and $route.sameBuild) 'case 4: the published candidate is the certified implementation'

# 5. Rollback to the last certified artifact.
$five = New-Fixture 'candidate-rollback'
$artA5 = Add-Artifact $five $revA 'certified-exe-A' 'certified-pck-A'
$rootA5 = Set-RootArtifact $five 'certified-exe-A' 'certified-pck-A'
Set-Pointer $five $revA $rootA5 'aaaaaaa1111111111111111111111111111111111'
Set-Summary $five 'aaaaaaa1111111111111111111111111111111111' $revA $artA5 'READY_FOR_RELEASE'
$route = Invoke-Route $five
Assert-Route ($route.sameBuild -and $route.certified.buildRevision -eq $revA) 'case 5: rollback restores the certified A on both routes'

# 6. Corrupt candidate: root bytes do not match the pointer identity.
$six = New-Fixture 'corrupt-candidate'
$artA6 = Add-Artifact $six $revA 'certified-exe-A' 'certified-pck-A'
$rootB6 = Set-RootArtifact $six 'candidate-exe-B' 'candidate-pck-B'
Set-Pointer $six $revB $rootB6 'bbbbbbb2222222222222222222222222222222222'
Set-Summary $six 'aaaaaaa1111111111111111111111111111111111' $revA $artA6 'READY_FOR_RELEASE'
Write-TextFile (Join-Path $six 'BZ_MAP_MAG.pck') 'tampered-after-publication'
$route = Invoke-Route $six
Assert-Route ($route.candidate.status -eq 'CORRUPT') 'case 6: a tampered candidate refuses to launch'
Assert-Route ($route.certified.status -eq 'CERTIFIED') 'case 6: the certified route is unaffected by candidate corruption'

# 7. Missing certified artifact: the certificate exists but its stored bytes
# do not, so the certified route refuses while the candidate remains available.
$seven = New-Fixture 'missing-certified-artifact'
$rootB7 = Set-RootArtifact $seven 'candidate-exe-B' 'candidate-pck-B'
Set-Pointer $seven $revB $rootB7 'bbbbbbb2222222222222222222222222222222222'
Set-Summary $seven 'aaaaaaa1111111111111111111111111111111111' $revA @{ exe = 'e'; pck = 'p' } 'READY_FOR_RELEASE'
$route = Invoke-Route $seven
Assert-Route ($route.certified.status -eq 'ARTIFACT_MISSING') 'case 7: a missing certified artifact refuses the certified route'
Assert-Route ($route.certifiedLaunch -eq '') 'case 7: no certified launch path is offered'
Assert-Route ($route.candidate.status -eq 'AVAILABLE_UNCERTIFIED') 'case 7: the candidate route stays available'

# 8. No certificate at all: a published candidate is launchable but must be
# visible as uncertified.
$eight = New-Fixture 'no-certificate'
$rootB8 = Set-RootArtifact $eight 'candidate-exe-B' 'candidate-pck-B'
Set-Pointer $eight $revB $rootB8 'bbbbbbb2222222222222222222222222222222222'
$route = Invoke-Route $eight
Assert-Route ($route.certified.status -eq 'NO_CERTIFICATE') 'case 8: absence of a summary is NO_CERTIFICATE'
Assert-Route ($route.candidate.status -eq 'AVAILABLE_UNCERTIFIED' -and $route.defaultLaunch -ne '') 'case 8: the uncertified candidate remains launchable'

Write-Output ("launch-route assertions: $script:assertions")
if ($script:failures.Count -gt 0) {
    Write-Output ("FAILURES: " + $script:failures.Count)
    exit 1
}
Write-Output 'FAILURES: 0'
