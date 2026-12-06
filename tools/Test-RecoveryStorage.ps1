[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$inventory = Join-Path $PSScriptRoot 'Get-RecoveryStorageInventory.ps1'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-recovery-storage-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($fixture)

function Assert-Storage([bool] $Condition, [string] $Message) {
    if (-not $Condition) { throw $Message }
}

function Write-Blob([string] $Folder, [byte[]] $Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $digest = ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-', '').ToLowerInvariant() } finally { $sha.Dispose() }
    [IO.File]::WriteAllBytes((Join-Path $Folder $digest), $Bytes)
    return $digest
}

try {
    $a = [Text.Encoding]::UTF8.GetBytes('member-a-bytes')
    $b = [Text.Encoding]::UTF8.GetBytes('member-b-bytes-are-longer')
    $orphan = [Text.Encoding]::UTF8.GetBytes('unreferenced-orphan')
    $blobDirName = 'recovery-a.bzmag.blobs'
    $blobDir = Join-Path $fixture $blobDirName
    $null = [IO.Directory]::CreateDirectory($blobDir)
    $shaA = Write-Blob $blobDir $a
    $shaB = Write-Blob $blobDir $b
    $shaOrphan = Write-Blob $blobDir $orphan
    $record = [ordered]@{
        schema = 2
        recovery = $true
        source = 'C:/maps/example.bzn'
        recoveryClassification = 'COMPLETE_INDEPENDENT'
        baseline = [ordered]@{
            schema = 'bzmag.recovery-baseline/2'
            storage = 'sidecar'
            complete = $true
            blobDir = $blobDirName
            totalBytes = ($a.Length + $b.Length)
            members = [ordered]@{
                'a.ter' = [ordered]@{ sha256 = $shaA; size = $a.Length }
                'b.bzn' = [ordered]@{ sha256 = $shaB; size = $b.Length }
            }
            missing = @()
            excluded = @()
        }
    }
    [IO.File]::WriteAllText((Join-Path $fixture 'recovery-a.bzmag'), ($record | ConvertTo-Json -Depth 8), [Text.Encoding]::UTF8)
    [IO.File]::WriteAllText((Join-Path $fixture 'manual-project.bzmag'), '{"schema":1,"notRecovery":true}', [Text.Encoding]::UTF8)

    # A corrupt artifact owns a sidecar folder: its orphan must stay protected.
    $corruptDir = Join-Path $fixture 'recovery-bad.bzmag.blobs'
    $null = [IO.Directory]::CreateDirectory($corruptDir)
    $shaProtected = Write-Blob $corruptDir ([Text.Encoding]::UTF8.GetBytes('protected-orphan'))
    [IO.File]::WriteAllText((Join-Path $fixture 'recovery-bad.bzmag'), '{"schema":2,"recovery":true,"baseline":', [Text.Encoding]::UTF8)

    $dry = & $inventory -Directory $fixture -Json | ConvertFrom-Json
    Assert-Storage ($dry.schema -eq 'bzmag.recovery-storage-inventory/1') 'Inventory schema is wrong.'
    Assert-Storage (@($dry.artifacts).Count -eq 3) 'Inventory did not see all three artifacts.'
    $manual = @($dry.artifacts | Where-Object { $_.name -eq 'manual-project.bzmag' })[0]
    Assert-Storage ($manual.classification -eq 'NOT_RECOVERY') 'A manual project was classified as recovery.'
    Assert-Storage ([int64]$dry.logicalBytes -eq ($a.Length + $b.Length)) 'Logical member bytes are wrong.'
    Assert-Storage (@($dry.orphans).Count -ge 2) 'Orphan detection missed a blob.'
    Assert-Storage (@($dry.orphans | Where-Object { $_.removable }).Count -eq 1) 'Only the clean owner folder orphan is removable.'
    Assert-Storage (Test-Path -LiteralPath (Join-Path $blobDir $shaOrphan)) 'Dry run removed a blob.'

    $applyWithoutConfirmFailed = $false
    try { $null = & $inventory -Directory $fixture -Apply 2>&1 } catch { $applyWithoutConfirmFailed = $true }
    Assert-Storage $applyWithoutConfirmFailed '-Apply without -Confirm did not refuse.'
    Assert-Storage (Test-Path -LiteralPath (Join-Path $blobDir $shaOrphan)) '-Apply without -Confirm removed a blob.'

    $applied = & $inventory -Directory $fixture -Apply -Confirm -Json | ConvertFrom-Json
    Assert-Storage ([int]$applied.removed -eq 1) 'The clean unreferenced blob was not the only removal.'
    Assert-Storage (-not (Test-Path -LiteralPath (Join-Path $blobDir $shaOrphan))) 'The clean unreferenced blob was not removed.'
    Assert-Storage ((Test-Path -LiteralPath (Join-Path $blobDir $shaA)) -and (Test-Path -LiteralPath (Join-Path $blobDir $shaB))) 'A referenced blob was removed.'
    Assert-Storage (Test-Path -LiteralPath (Join-Path $corruptDir $shaProtected)) 'An orphan in an unsafe owner folder was removed.'
    Assert-Storage ((Test-Path -LiteralPath (Join-Path $fixture 'recovery-a.bzmag')) -and (Test-Path -LiteralPath (Join-Path $fixture 'manual-project.bzmag'))) 'An artifact was removed.'

    "PASS: recovery storage inventory, logical/unique bytes, protected orphans, and confirmed-only cleanup ($fixture)"
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue }
}
