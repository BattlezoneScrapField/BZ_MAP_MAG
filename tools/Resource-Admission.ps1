[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')

# Read-only resource measurement for admission. It never starts, stops, lowers
# or raises another process; ownership probes only read the existing lock
# records. Google: a gate that terminates unrelated work is not admission.
function Get-BzmagResourceMeasurement {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $RepoRoot,
        [switch] $IncludeGpu
    )
    $root = (Resolve-Path -LiteralPath $RepoRoot).Path
    $freeRamMb = [int64]-1
    $totalRamMb = [int64]-1
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $freeRamMb = [int64]([int64]$os.FreePhysicalMemory / 1024)
        $totalRamMb = [int64]([int64]$os.TotalVisibleMemorySize / 1024)
    } catch {}
    $committedBytes = [int64]-1
    $commitLimitBytes = [int64]-1
    try {
        $memory = Get-CimInstance Win32_PerfRawData_PerfOS_Memory -ErrorAction Stop
        $committedBytes = [int64]$memory.CommittedBytes
        $commitLimitBytes = [int64]$memory.CommitLimit
    } catch {}
    $commitHeadroomMb = [int64]-1
    if ($committedBytes -ge 0 -and $commitLimitBytes -ge 0) {
        $commitHeadroomMb = [int64](($commitLimitBytes - $committedBytes) / 1MB)
    }
    $cpuPercent = [int]-1
    try {
        $cpu = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop
        $cpuPercent = [int]$cpu.PercentProcessorTime
    } catch {}
    $freeStorageMb = [int64]-1
    try {
        $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root))
        $freeStorageMb = [int64]($drive.AvailableFreeSpace / 1MB)
    } catch {}
    $gpuAdapters = @()
    if ($IncludeGpu) {
        try {
            $gpuAdapters = @(Get-CimInstance Win32_VideoController -ErrorAction Stop |
                Where-Object { $_.Status -eq 'OK' } |
                ForEach-Object { [string]$_.Name })
        } catch {}
    }
    $checkoutOwner = 'unavailable'
    try { $checkoutOwner = Get-BzmagLockForeignState (Get-AcceptanceLockPath $root) } catch {}
    $gameSlotOwner = 'unavailable'
    try { $gameSlotOwner = Get-BzmagLockForeignState (Get-AcceptanceSlotLockPath) } catch {}
    $publicationJournal = Join-Path $root '.bzmag-publish.json'
    return [pscustomobject][ordered]@{
        schema = 'bzmag.resource-measurement/1'
        repoRoot = $root
        probedUtc = [DateTime]::UtcNow.ToString('o')
        freeRamMb = $freeRamMb
        totalRamMb = $totalRamMb
        committedBytes = $committedBytes
        commitLimitBytes = $commitLimitBytes
        commitHeadroomMb = $commitHeadroomMb
        cpuPercent = $cpuPercent
        freeStorageMb = $freeStorageMb
        gpuAdapters = $gpuAdapters
        checkoutOwner = $checkoutOwner
        gameSlotOwner = $gameSlotOwner
        godotImportOwner = $checkoutOwner
        publicationState = $(if (Test-Path -LiteralPath $publicationJournal) { 'pending' } else { 'clear' })
    }
}

# A measured policy decision, not a fixed global worker cap. Read-only work may
# run concurrently; a write consumer also needs exclusive checkout, game-slot
# and publication ownership because those resources are genuinely exclusive.
function Get-BzmagResourceAdmission {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [object] $Measurement,
        [ValidateSet('ReadOnly', 'Write')] [string] $Mode = 'Write',
        [hashtable] $Policy = @{}
    )
    $defaults = @{
        MinFreeRamMb = [int64]1024
        MinCommitHeadroomMb = [int64]1024
        MaxCpuPercent = [int]90
        MinFreeStorageMb = [int64]2048
        RequireGpu = $false
    }
    $effective = @{}
    foreach ($key in $defaults.Keys) {
        if ($Policy.ContainsKey($key)) { $effective[$key] = $Policy[$key] } else { $effective[$key] = $defaults[$key] }
    }
    $reasons = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $Measurement.freeRamMb -and [int64]$Measurement.freeRamMb -ge 0 -and
        [int64]$Measurement.freeRamMb -lt [int64]$effective.MinFreeRamMb) {
        $reasons.Add('RAM_LOW')
    }
    if ($null -ne $Measurement.commitHeadroomMb -and [int64]$Measurement.commitHeadroomMb -ge 0 -and
        [int64]$Measurement.commitHeadroomMb -lt [int64]$effective.MinCommitHeadroomMb) {
        $reasons.Add('COMMIT_LOW')
    }
    if ($null -ne $Measurement.cpuPercent -and [int]$Measurement.cpuPercent -ge 0 -and
        [int]$Measurement.cpuPercent -gt [int]$effective.MaxCpuPercent) {
        $reasons.Add('CPU_BUSY')
    }
    if ($null -ne $Measurement.freeStorageMb -and [int64]$Measurement.freeStorageMb -ge 0 -and
        [int64]$Measurement.freeStorageMb -lt [int64]$effective.MinFreeStorageMb) {
        $reasons.Add('STORAGE_LOW')
    }
    if ([bool]$effective.RequireGpu -and @($Measurement.gpuAdapters).Count -eq 0) {
        $reasons.Add('GPU_MISSING')
    }
    if ($Mode -eq 'Write') {
        $checkout = [string]$Measurement.checkoutOwner
        if ($checkout -eq 'foreign') { $reasons.Add('CHECKOUT_BUSY') }
        elseif ($checkout -eq 'unavailable') { $reasons.Add('CHECKOUT_OWNERSHIP_UNKNOWN') }
        $slot = [string]$Measurement.gameSlotOwner
        if ($slot -eq 'foreign') { $reasons.Add('GAME_SLOT_BUSY') }
        elseif ($slot -eq 'unavailable') { $reasons.Add('GAME_SLOT_OWNERSHIP_UNKNOWN') }
        if ([string]$Measurement.publicationState -eq 'pending') { $reasons.Add('PUBLICATION_PENDING') }
    }
    return [pscustomobject][ordered]@{
        schema = 'bzmag.resource-admission/1'
        admitted = ($reasons.Count -eq 0)
        mode = $Mode
        reasons = $reasons.ToArray()
        policy = $effective
        measurement = $Measurement
    }
}

function Assert-BzmagResourceAdmission {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [object] $Measurement,
        [ValidateSet('ReadOnly', 'Write')] [string] $Mode = 'Write',
        [hashtable] $Policy = @{}
    )
    $decision = Get-BzmagResourceAdmission -Measurement $Measurement -Mode $Mode -Policy $Policy
    if (-not $decision.admitted) {
        throw ('RESOURCE_ADMISSION: ' + ($decision.reasons -join ','))
    }
    return $decision
}
