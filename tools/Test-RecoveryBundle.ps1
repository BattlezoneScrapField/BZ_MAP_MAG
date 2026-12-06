[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$tool = Join-Path $PSScriptRoot 'RecoveryBundle.ps1'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-recovery-bundle-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($fixture)

function Assert-Bundle([bool] $Condition, [string] $Message) {
    if (-not $Condition) { throw $Message }
}

function Write-RecoveryArtifact([string] $Directory, [string] $Name, [string] $Source, [string] $Classification, [datetime] $Time) {
    $artifact = Join-Path $Directory $Name
    $record = [ordered]@{
        schema = 2
        recovery = $true
        source = $Source
        recoveryClassification = $Classification
        baseline = [ordered]@{ schema = 'bzmag.recovery-baseline/2'; storage = 'embedded'; complete = ($Classification -like 'COMPLETE*'); totalBytes = 1; members = [ordered]@{ 'a.ter' = [ordered]@{ sha256 = ('a' * 64); size = 1; base64 = 'AA==' } }; missing = @(); excluded = @() }
    }
    [IO.File]::WriteAllText($artifact, ($record | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
    (Get-Item -LiteralPath $artifact).LastWriteTimeUtc = $Time
}

try {
    # --- Export a complete sidecar artifact into a self-contained bundle -------
    $a = [Text.Encoding]::UTF8.GetBytes('bundle-member-a')
    $b = [Text.Encoding]::UTF8.GetBytes('bundle-member-b')
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $shaA = ([BitConverter]::ToString($sha.ComputeHash($a))).Replace('-', '').ToLowerInvariant()
        $shaB = ([BitConverter]::ToString($sha.ComputeHash($b))).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
    $artDir = Join-Path $fixture 'artifacts'
    $null = [IO.Directory]::CreateDirectory($artDir)
    $blobDir = Join-Path $artDir 'recovery-complete.bzmag.blobs'
    $null = [IO.Directory]::CreateDirectory($blobDir)
    [IO.File]::WriteAllBytes((Join-Path $blobDir $shaA), $a)
    [IO.File]::WriteAllBytes((Join-Path $blobDir $shaB), $b)
    $record = [ordered]@{
        schema = 2; recovery = $true; source = 'C:/maps/a.bzn'; recoveryClassification = 'COMPLETE_INDEPENDENT'
        baseline = [ordered]@{ schema = 'bzmag.recovery-baseline/2'; storage = 'sidecar'; complete = $true; blobDir = 'recovery-complete.bzmag.blobs'; totalBytes = ($a.Length + $b.Length); members = [ordered]@{ 'a.ter' = [ordered]@{ sha256 = $shaA; size = $a.Length }; 'b.bzn' = [ordered]@{ sha256 = $shaB; size = $b.Length } }; missing = @(); excluded = @() }
    }
    $complete = Join-Path $artDir 'recovery-complete.bzmag'
    [IO.File]::WriteAllText($complete, ($record | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)

    $bundleDir = Join-Path $fixture 'bundle'
    $manifest = & $tool -Action Export -Artifact $complete -Destination $bundleDir -Json | ConvertFrom-Json
    Assert-Bundle ($manifest.schema -eq 'bzmag.recovery-bundle/1') 'Bundle manifest schema is wrong.'
    Assert-Bundle (Test-Path -LiteralPath (Join-Path $bundleDir 'recovery-complete.bzmag')) 'Bundle artifact is missing.'
    Assert-Bundle (Test-Path -LiteralPath (Join-Path $bundleDir 'recovery-complete.bzmag.blobs' | Join-Path -ChildPath $shaA)) 'Bundle blob A is missing.'
    Assert-Bundle (@($manifest.blobs).Count -eq 2) 'Bundle did not record both blobs.'
    Assert-Bundle ((Get-FileHash -LiteralPath (Join-Path $bundleDir 'recovery-complete.bzmag') -Algorithm SHA256).Hash.ToLowerInvariant() -eq [string]$manifest.artifactSha256) 'Bundle artifact hash disagrees with the manifest.'
    $nonEmpty = Join-Path $fixture 'nonempty'
    $null = [IO.Directory]::CreateDirectory($nonEmpty)
    [IO.File]::WriteAllText((Join-Path $nonEmpty 'x'), 'x')
    $refused = $false
    try { $null = & $tool -Action Export -Artifact $complete -Destination $nonEmpty 2>&1 } catch { $refused = $true }
    Assert-Bundle $refused 'Export into a non-empty destination did not refuse.'

    # --- Retention protects latest, retained, partial and manual material ----
    $pruneDir = Join-Path $fixture 'prune'
    $null = [IO.Directory]::CreateDirectory($pruneDir)
    $base = [DateTime]::UtcNow
    Write-RecoveryArtifact $pruneDir 'recovery-newest.bzmag' 'C:/maps/a.bzn' 'COMPLETE_INDEPENDENT' $base
    Start-Sleep -Milliseconds 20
    Write-RecoveryArtifact $pruneDir 'recovery-middle.bzmag' 'C:/maps/a.bzn' 'COMPLETE_INDEPENDENT' $base.AddMinutes(-10)
    Write-RecoveryArtifact $pruneDir 'recovery-old.bzmag' 'C:/maps/a.bzn' 'COMPLETE_INDEPENDENT' $base.AddMinutes(-20)
    Write-RecoveryArtifact $pruneDir 'recovery-partial.bzmag' 'C:/maps/a.bzn' 'PARTIAL' $base.AddMinutes(-30)
    [IO.File]::WriteAllText((Join-Path $pruneDir 'recovery-old.bzmag.retain'), 'retain')
    [IO.File]::WriteAllText((Join-Path $pruneDir 'manual.bzmag'), '{"schema":1}', [Text.Encoding]::UTF8)
    $plan = & $tool -Action Prune -Directory $pruneDir -Keep 1 -Json | ConvertFrom-Json
    Assert-Bundle (@($plan.candidates | Where-Object { $_.name -eq 'recovery-newest.bzmag' }).Count -eq 0) 'The newest recovery was a prune candidate.'
    Assert-Bundle (@($plan.candidates | Where-Object { $_.name -eq 'recovery-partial.bzmag' }).Count -eq 0) 'A partial recovery was a prune candidate.'
    Assert-Bundle (@($plan.candidates | Where-Object { $_.name -eq 'recovery-middle.bzmag' }).Count -eq 1) 'The unprotected middle complete recovery was not a candidate.'
    Assert-Bundle (@($plan.candidates | Where-Object { $_.name -eq 'recovery-old.bzmag' }).Count -eq 0) 'An explicitly retained recovery was a prune candidate.'
    Assert-Bundle (Test-Path -LiteralPath (Join-Path $pruneDir 'recovery-middle.bzmag')) 'The dry run deleted an artifact.'
    $applyRefused = $false
    try { $null = & $tool -Action Prune -Directory $pruneDir -Keep 1 -Apply 2>&1 } catch { $applyRefused = $true }
    Assert-Bundle $applyRefused 'Prune without -Confirm did not refuse.'
    $applied = & $tool -Action Prune -Directory $pruneDir -Keep 1 -Apply -Confirm -Json | ConvertFrom-Json
    Assert-Bundle (@($applied.removed).Count -eq 1 -and $applied.removed[0] -eq 'recovery-middle.bzmag') 'Prune did not remove exactly the unprotected middle recovery.'
    Assert-Bundle (-not (Test-Path -LiteralPath (Join-Path $pruneDir 'recovery-middle.bzmag'))) 'The middle recovery survived an applied prune.'
    Assert-Bundle ((Test-Path -LiteralPath (Join-Path $pruneDir 'recovery-newest.bzmag')) -and (Test-Path -LiteralPath (Join-Path $pruneDir 'recovery-old.bzmag')) -and (Test-Path -LiteralPath (Join-Path $pruneDir 'recovery-partial.bzmag'))) 'Prune removed protected material.'
    Assert-Bundle (Test-Path -LiteralPath (Join-Path $pruneDir 'manual.bzmag')) 'Prune removed a manual project.'

    "PASS: portable recovery bundle export and protected retention prune ($fixture)"
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue }
}
