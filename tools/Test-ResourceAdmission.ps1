[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $PSScriptRoot 'Resource-Admission.ps1'
$lockModule = Join-Path $PSScriptRoot 'Acceptance-Lock.ps1'
. $tool
$fixture = Join-Path 'V:\_TEMP_' ('bzmag-resource-admission-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($fixture)
$checks = 0
$holder = $null
$sentinel = $null

function Check([bool] $Condition, [string] $Message) {
    $script:checks += 1
    if (-not $Condition) { throw $Message }
}

function New-Measurement([hashtable] $Overrides = @{}) {
    $values = [ordered]@{
        freeRamMb = [int64]8192
        commitHeadroomMb = [int64]8192
        cpuPercent = [int]10
        freeStorageMb = [int64]102400
        gpuAdapters = @('fixture-gpu')
        checkoutOwner = 'absent'
        gameSlotOwner = 'absent'
        publicationState = 'clear'
    }
    foreach ($key in $Overrides.Keys) { $values[$key] = $Overrides[$key] }
    return [pscustomobject]$values
}

function Get-Reasons([object] $Decision) {
    return @($Decision.reasons)
}

function Invoke-Probe([string] $RepoRoot, [string] $Mode) {
    $job = Start-Job -ScriptBlock {
        param($ToolPath, $Root, $AdmissionMode)
        . $ToolPath
        $measurement = Get-BzmagResourceMeasurement -RepoRoot $Root
        $decision = Get-BzmagResourceAdmission -Measurement $measurement -Mode $AdmissionMode -Policy @{
            MinFreeRamMb = [int64]0
            MinCommitHeadroomMb = [int64]0
            MaxCpuPercent = [int]100
            MinFreeStorageMb = [int64]0
        }
        [pscustomobject]@{ admitted = $decision.admitted; reasons = @($decision.reasons) }
    } -ArgumentList $tool, $RepoRoot, $Mode
    $null = Wait-Job -Job $job -Timeout 120
    $result = @(Receive-Job -Job $job | Where-Object { $_ -is [pscustomobject] -and $_.PSObject.Properties['admitted'] }) | Select-Object -Last 1
    Remove-Job -Job $job -Force
    return $result
}

try {
    $healthy = New-Measurement
    $writeOk = Get-BzmagResourceAdmission -Measurement $healthy -Mode Write
    Check ($writeOk.admitted -eq $true) 'A healthy write measurement was refused.'
    $readOk = Get-BzmagResourceAdmission -Measurement $healthy -Mode ReadOnly
    Check ($readOk.admitted -eq $true) 'A healthy read-only measurement was refused.'

    $gates = @(
        @{ Field = 'freeRamMb'; Value = [int64]64; Code = 'RAM_LOW' },
        @{ Field = 'commitHeadroomMb'; Value = [int64]64; Code = 'COMMIT_LOW' },
        @{ Field = 'cpuPercent'; Value = [int]99; Code = 'CPU_BUSY' },
        @{ Field = 'freeStorageMb'; Value = [int64]64; Code = 'STORAGE_LOW' }
    )
    foreach ($gate in $gates) {
        $override = @{}
        $override[$gate.Field] = $gate.Value
        $decision = Get-BzmagResourceAdmission -Measurement (New-Measurement $override) -Mode Write
        Check ($decision.admitted -eq $false) ("The " + $gate.Code + ' gate admitted a deficient measurement.')
        Check ((Get-Reasons $decision) -contains $gate.Code) ("The " + $gate.Code + ' reason was not reported.')
    }
    $gpuDecision = Get-BzmagResourceAdmission -Measurement (New-Measurement @{ gpuAdapters = @() }) -Mode ReadOnly -Policy @{ RequireGpu = $true }
    Check ((-not $gpuDecision.admitted) -and ((Get-Reasons $gpuDecision) -contains 'GPU_MISSING')) 'A required GPU was not gated.'

    $foreignCheckout = New-Measurement @{ checkoutOwner = 'foreign' }
    Check ((Get-BzmagResourceAdmission -Measurement $foreignCheckout -Mode Write).admitted -eq $false) 'A foreign checkout owner did not refuse a write.'
    Check ((Get-BzmagResourceAdmission -Measurement $foreignCheckout -Mode ReadOnly).admitted -eq $true) 'A foreign checkout owner blocked independent read-only work.'
    $foreignSlot = New-Measurement @{ gameSlotOwner = 'foreign' }
    Check ((Get-BzmagResourceAdmission -Measurement $foreignSlot -Mode Write).admitted -eq $false) 'A foreign game slot did not refuse a write.'
    Check ((Get-BzmagResourceAdmission -Measurement $foreignSlot -Mode ReadOnly).admitted -eq $true) 'A foreign game slot blocked independent read-only work.'
    $unknownOwner = New-Measurement @{ checkoutOwner = 'unavailable' }
    Check ((Get-BzmagResourceAdmission -Measurement $unknownOwner -Mode Write).admitted -eq $false) 'Unknown checkout ownership did not refuse a write.'
    $pendingPublication = New-Measurement @{ publicationState = 'pending' }
    Check ((Get-BzmagResourceAdmission -Measurement $pendingPublication -Mode Write).admitted -eq $false) 'An interrupted publication did not refuse a write.'
    foreach ($state in 'stale', 'own') {
        Check ((Get-BzmagResourceAdmission -Measurement (New-Measurement @{ checkoutOwner = $state }) -Mode Write).admitted -eq $true) ("A '" + $state + "' checkout owner blocked a write.")
    }

    $toolText = Get-Content -LiteralPath $tool -Raw
    Check ($toolText -notmatch 'Stop-Process|taskkill|\.Kill\(') 'The admission tool contains a process-termination path.'

    # Two independent read-only probes run concurrently; a sentinel process that
    # nobody owns proves admission never stops unrelated work.
    $sentinel = Start-Process -FilePath 'powershell' -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 90') -WindowStyle Hidden -PassThru
    $jobA = Start-Job -ScriptBlock {
        param($ToolPath, $Root)
        . $ToolPath
        $m = Get-BzmagResourceMeasurement -RepoRoot $Root
        (Get-BzmagResourceAdmission -Measurement $m -Mode ReadOnly -Policy @{ MinFreeRamMb = [int64]0; MinCommitHeadroomMb = [int64]0; MaxCpuPercent = [int]100; MinFreeStorageMb = [int64]0 }).admitted
    } -ArgumentList $tool, $repo
    $jobB = Start-Job -ScriptBlock {
        param($ToolPath, $Root)
        . $ToolPath
        $m = Get-BzmagResourceMeasurement -RepoRoot $Root
        (Get-BzmagResourceAdmission -Measurement $m -Mode ReadOnly -Policy @{ MinFreeRamMb = [int64]0; MinCommitHeadroomMb = [int64]0; MaxCpuPercent = [int]100; MinFreeStorageMb = [int64]0 }).admitted
    } -ArgumentList $tool, $repo
    $null = Wait-Job -Job @($jobA, $jobB) -Timeout 180
    $readA = @(Receive-Job -Job $jobA | Where-Object { $_ -is [bool] }) | Select-Object -Last 1
    $readB = @(Receive-Job -Job $jobB | Where-Object { $_ -is [bool] }) | Select-Object -Last 1
    Remove-Job -Job @($jobA, $jobB) -Force
    Check ($readA -eq $true -and $readB -eq $true) 'Independent read-only probes did not run concurrently within budget.'
    Check (-not $sentinel.HasExited) 'Admission stopped an unrelated sentinel process.'

    # A genuinely exclusive checkout owner serializes write consumers.
    $fixtureRepo = Join-Path $fixture 'repo'
    $null = [IO.Directory]::CreateDirectory($fixtureRepo)
    $holderScript = Join-Path $fixture 'hold-lock.ps1'
    [IO.File]::WriteAllText($holderScript, @'
param([string] $Repo, [string] $LockModule)
. $LockModule
$null = Enter-AcceptanceLock (Get-AcceptanceLockPath $Repo) $Repo 'fixture checkout' 'test-holder'
Start-Sleep -Seconds 120
'@, [Text.Encoding]::UTF8)
    $holder = Start-Process -FilePath 'powershell' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $holderScript, $fixtureRepo, $lockModule) -WindowStyle Hidden -PassThru
    $deadline = [DateTime]::UtcNow.AddSeconds(60)
    while ((Get-BzmagLockForeignState (Get-AcceptanceLockPath $fixtureRepo)) -ne 'foreign' -and [DateTime]::UtcNow -lt $deadline) {
        Start-Sleep -Milliseconds 100
    }
    Check ((Get-BzmagLockForeignState (Get-AcceptanceLockPath $fixtureRepo)) -eq 'foreign') 'The fixture checkout lock never became foreign.'
    $writeProbe = Invoke-Probe $fixtureRepo 'Write'
    Check ($writeProbe.admitted -eq $false) 'A write probe was admitted while another process owned the checkout.'
    Check ((@($writeProbe.reasons) -contains 'CHECKOUT_BUSY')) 'The foreign checkout reason was not reported.'
    $readProbe = Invoke-Probe $fixtureRepo 'ReadOnly'
    Check ($readProbe.admitted -eq $true) 'A read-only probe was refused while another process owned the checkout.'
    if ($holder -and -not $holder.HasExited) {
        $holder.Kill()
        $null = $holder.WaitForExit(10000)
    }
    $holder = $null
    $releaseDeadline = [DateTime]::UtcNow.AddSeconds(30)
    while ((Get-BzmagLockForeignState (Get-AcceptanceLockPath $fixtureRepo)) -eq 'foreign' -and [DateTime]::UtcNow -lt $releaseDeadline) {
        Start-Sleep -Milliseconds 100
    }
    $releasedProbe = Invoke-Probe $fixtureRepo 'Write'
    Check ($releasedProbe.admitted -eq $true) 'A write probe was refused after the checkout owner released the lock.'

    Write-Output ('PASS: {0} resource admission checks ({1})' -f $checks, $fixture)
} finally {
    if ($holder -and -not $holder.HasExited) { $holder.Kill(); $null = $holder.WaitForExit(10000) }
    if ($sentinel -and -not $sentinel.HasExited) { $sentinel.Kill(); $null = $sentinel.WaitForExit(10000) }
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue }
}
