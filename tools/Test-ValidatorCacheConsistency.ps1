[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Game,
    [Parameter(Mandatory)] [string] $Godot,
    [Parameter(Mandatory)] [string] $VrvSource
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$launcher = Join-Path $PSScriptRoot 'Start-Playtest.ps1'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-cache-consistency-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($fixture)
$braveDir = Join-Path $repo 'map_references/Brave Lil Toaster'
$brave = Join-Path $braveDir 'braveliltoaster.bzn'
$checks = 0

function Assert-Cache([bool] $Condition, [string] $Message) {
    $script:checks += 1
    if (-not $Condition) { throw $Message }
}

function New-MissionCopy([string] $Name) {
    $folder = Join-Path $fixture $Name
    $null = [IO.Directory]::CreateDirectory($folder)
    foreach ($file in @(Get-ChildItem -LiteralPath $braveDir -File | Where-Object {
                $_.BaseName -ieq 'braveliltoaster' -and $_.Extension.ToLowerInvariant() -in '.bzn', '.trn', '.inf', '.ter', '.wat', '.sky' })) {
        Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $folder $file.Name) -Force
    }
    return (Join-Path $folder 'braveliltoaster.bzn')
}

function Start-LauncherProcess([string] $Mission, [string] $Cache, [string] $OutPath) {
    $arguments = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $launcher,
        '-Game', $Game, '-Godot', $Godot, '-VrvSource', $VrvSource,
        '-Mission', $Mission, '-ValidatorCache', $Cache, '-ValidateOnly',
        '-AllowBoundedWorkshopForTest', '-SharedDependencyIdentity'
    )
    return Start-Process -FilePath 'powershell' -ArgumentList $arguments -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $OutPath -RedirectStandardError ($OutPath + '.err')
}

function Invoke-Launcher([string] $Mission, [string] $Cache) {
    return & $launcher -Game $Game -Godot $Godot -VrvSource $VrvSource -Mission $Mission `
        -ValidatorCache $Cache -ValidateOnly -AllowBoundedWorkshopForTest -SharedDependencyIdentity
}

function Get-CacheEntries([string] $Cache) {
    return @(Get-ChildItem -LiteralPath $Cache -File -Filter '*.json' -ErrorAction SilentlyContinue)
}

try {
    # --- A. A dependency that changes during validation is never published ---
    $missionA = New-MissionCopy 'coherence'
    $cacheA = Join-Path $fixture 'cache-coherence'
    $null = [IO.Directory]::CreateDirectory($cacheA)
    $ready = Join-Path $fixture 'publish-ready.txt'
    $go = Join-Path $fixture 'publish-go.txt'
    $outA = Join-Path $fixture 'coherence-out.txt'
    $env:BZMAG_VALIDATOR_TEST_BEFORE_PUBLISH_READY = $ready
    $env:BZMAG_VALIDATOR_TEST_BEFORE_PUBLISH_GO = $go
    try {
        $processA = Start-LauncherProcess $missionA $cacheA $outA
        $deadline = [DateTime]::UtcNow.AddSeconds(120)
        while (-not (Test-Path -LiteralPath $ready) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 50 }
        Assert-Cache (Test-Path -LiteralPath $ready) 'The validation never reached the pre-publication barrier.'
        $trn = Join-Path (Split-Path -Parent $missionA) 'braveliltoaster.TRN'
        [IO.File]::AppendAllText($trn, "`n")
        [IO.File]::WriteAllText($go, 'GO', [Text.Encoding]::UTF8)
        $exitedA = $processA.WaitForExit(180000)
        if (-not $exitedA) { $processA.Kill(); $processA.WaitForExit() }
        $outText = if (Test-Path -LiteralPath $outA -PathType Leaf) { Get-Content -LiteralPath $outA -Raw } else { '' }
        $errA = if (Test-Path -LiteralPath ($outA + '.err') -PathType Leaf) { Get-Content -LiteralPath ($outA + '.err') -Raw } else { '' }
        Assert-Cache ($exitedA -and $outText -match 'Compatibility') ("A changed-during-validation subject produced no result: exited=$exitedA err=$errA")
    } finally {
        Remove-Item Env:BZMAG_VALIDATOR_TEST_BEFORE_PUBLISH_READY -ErrorAction SilentlyContinue
        Remove-Item Env:BZMAG_VALIDATOR_TEST_BEFORE_PUBLISH_GO -ErrorAction SilentlyContinue
    }
    Assert-Cache ((Get-CacheEntries $cacheA).Count -eq 0) 'A subject that changed during validation published an authoritative entry.'
    $coherent = Invoke-Launcher $missionA $cacheA
    Assert-Cache ($null -ne $coherent) 'The revalidated subject produced no result.'
    $entriesA = Get-CacheEntries $cacheA
    Assert-Cache ($entriesA.Count -eq 1) 'The coherent revalidation did not publish exactly one entry.'
    $stampA = $entriesA[0].LastWriteTimeUtc
    $null = Invoke-Launcher $missionA $cacheA
    Assert-Cache ((Get-CacheEntries $cacheA)[0].LastWriteTimeUtc -eq $stampA) 'The coherent entry was not reused as a cache hit.'

    # --- B. Concurrent first-time key creation keeps one usable key ----------
    $fakeLocal = Join-Path $fixture 'localappdata'
    $null = [IO.Directory]::CreateDirectory($fakeLocal)
    $oldLocal = $env:LOCALAPPDATA
    $env:LOCALAPPDATA = $fakeLocal
    $env:BZMAG_VALIDATOR_TEST_KEY_CREATE_DELAY_MS = '500'
    try {
        $missionB = New-MissionCopy 'key-race'
        $cacheB = Join-Path $fixture 'cache-key-race'
        $null = [IO.Directory]::CreateDirectory($cacheB)
        $outB1 = Join-Path $fixture 'key-race-1.txt'
        $outB2 = Join-Path $fixture 'key-race-2.txt'
        $processB1 = Start-LauncherProcess $missionB $cacheB $outB1
        $processB2 = Start-LauncherProcess $missionB $cacheB $outB2
        $null = $processB1.WaitForExit(180000)
        $null = $processB2.WaitForExit(180000)
        $outB1Text = if (Test-Path -LiteralPath $outB1 -PathType Leaf) { Get-Content -LiteralPath $outB1 -Raw } else { '' }
        $outB2Text = if (Test-Path -LiteralPath $outB2 -PathType Leaf) { Get-Content -LiteralPath $outB2 -Raw } else { '' }
        Assert-Cache (($outB1Text -match 'Compatibility') -and ($outB2Text -match 'Compatibility')) 'A concurrent first-key validation produced no result.'
        $keyPath = Join-Path $fakeLocal 'BZ_MAP_MAG/validator-cache.hmac.key'
        Assert-Cache (Test-Path -LiteralPath $keyPath -PathType Leaf) 'Concurrent first-time creation left no key file.'
        $entriesB = Get-CacheEntries $cacheB
        Assert-Cache ($entriesB.Count -eq 1) 'Concurrent first-key validations published a malformed cache set.'
        $stampB = $entriesB[0].LastWriteTimeUtc
        $null = Invoke-Launcher $missionB $cacheB
        Assert-Cache ((Get-CacheEntries $cacheB)[0].LastWriteTimeUtc -eq $stampB) 'The entry was not a cache hit under the surviving key.'
    } finally {
        Remove-Item Env:BZMAG_VALIDATOR_TEST_KEY_CREATE_DELAY_MS -ErrorAction SilentlyContinue
        if ($null -ne $oldLocal) { $env:LOCALAPPDATA = $oldLocal } else { Remove-Item Env:LOCALAPPDATA -ErrorAction SilentlyContinue }
    }

    # --- C. Replacing or deleting the key turns old entries into misses ------
    $env:LOCALAPPDATA = $fakeLocal
    try {
        $keyPath = Join-Path $fakeLocal 'BZ_MAP_MAG/validator-cache.hmac.key'
        Remove-Item -LiteralPath $keyPath -Force
        $beforeC = (Get-CacheEntries $cacheB)[0]
        $beforeStamp = $beforeC.LastWriteTimeUtc
        $null = Invoke-Launcher $missionB $cacheB
        Assert-Cache (Test-Path -LiteralPath $keyPath -PathType Leaf) 'A missing key was not recreated.'
        $afterC = (Get-CacheEntries $cacheB)[0]
        Assert-Cache ($afterC.LastWriteTimeUtc -ne $beforeStamp) 'An entry from a replaced key was reused instead of revalidated.'
    } finally {
        if ($null -ne $oldLocal) { $env:LOCALAPPDATA = $oldLocal } else { Remove-Item Env:LOCALAPPDATA -ErrorAction SilentlyContinue }
    }

    Write-Output ('PASS: {0} validator cache consistency checks ({1})' -f $checks, $fixture)
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue }
}
