[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Godot
)

# NS21 F86-05 cross-process witness: three independent Godot processes publish
# into one autosave project dir (distinct sequences, every slot survives), and
# an owner process killed while holding the .publish-lock is reclaimed by the
# next publisher. Every child is this run's own PID; nothing else is stopped.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')
$repo = Split-Path -Parent $PSScriptRoot
$app = Join-Path $repo 'app'
$brave = Join-Path $repo 'map_references/Brave Lil Toaster/braveliltoaster.bzn'
if (-not (Test-Path -LiteralPath $brave -PathType Leaf)) { throw "Missing fixture: $brave" }
$scratch = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('bzmag-cross-process-' + [guid]::NewGuid().ToString('N')))).FullName
$record = New-BzmagRunRecord $repo $scratch $null
$resultLog = Join-Path $scratch 'result.log'
$proj = Join-Path $scratch 'proj-a'
$null = New-Item -ItemType Directory -Path $proj -Force
$stem = [IO.Path]::GetFileNameWithoutExtension($brave).ToLowerInvariant()
foreach ($file in Get-ChildItem -LiteralPath (Split-Path -Parent $brave) -File) {
    $lower = $file.Name.ToLowerInvariant()
    $base = [IO.Path]::GetFileNameWithoutExtension($lower)
    if ($base -ne $stem -and $lower -ne ($stem + '_load.dds')) { continue }
    Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $proj $file.Name)
}
$fixture = Join-Path $proj (Split-Path -Leaf $brave)
$rootDir = Join-Path $scratch 'autosaves'
$null = New-Item -ItemType Directory -Path $rootDir -Force

function Start-PublishChild([string] $Mode, [string[]] $Tail) {
    $parts = @('--headless', '--path', ('"{0}"' -f $app), '--script', 'res://tests/autosave_publish_child.gd', '--', $Mode, ('"{0}"' -f $fixture), ('"{0}"' -f $rootDir)) + $Tail
    return Start-Process -FilePath $Godot -ArgumentList ($parts -join ' ') -WindowStyle Hidden -PassThru
}

function Wait-Owned([Diagnostics.Process] $Child, [int] $TimeoutMs, [string] $Label) {
    if (-not $Child.WaitForExit($TimeoutMs)) {
        $Child.Kill()
        $null = $Child.WaitForExit(10000)
        throw "$Label timed out after $TimeoutMs ms"
    }
    if ($Child.ExitCode -ne 0) { throw "$Label exited with $($Child.ExitCode)" }
}

try {
    # 1. Three independent processes, one project dir: the lock must serialize
    # every publisher and every returned slot must own a distinct sequence.
    $children = @()
    foreach ($name in @('a', 'b', 'c')) {
        $out = Join-Path $scratch ("out-$name.json")
        $children += [pscustomobject]@{ Proc = (Start-PublishChild 'publish' @(('"{0}"' -f $out))); Out = $out }
    }
    foreach ($child in $children) { Wait-Owned $child.Proc 120000 'concurrent publisher' }
    $slots = @()
    foreach ($child in $children) {
        if (-not (Test-Path -LiteralPath $child.Out -PathType Leaf)) { throw "publisher wrote no result file: $($child.Out)" }
        $data = Get-Content -LiteralPath $child.Out -Raw | ConvertFrom-Json
        $slot = [string]$data.slot
        if (-not $slot) { throw "publisher returned no slot: $($data.error)" }
        if (-not (Test-Path -LiteralPath $slot -PathType Leaf)) { throw "returned slot missing on disk: $slot" }
        $slots += $slot
    }
    $sequences = @($slots | ForEach-Object { [IO.Path]::GetFileName($_).Substring(5, 10) } | Sort-Object -Unique)
    if ($sequences.Count -ne 3) { throw "cross-process sequences are not distinct: $($sequences -join ',')" }
    Write-Output ('PASS: three processes allocated distinct sequences ' + ($sequences -join ','))

    # 2. A hard-killed owner must be reclaimable: the OS closes its handle, the
    # owner record becomes deletable, and the next publisher completes.
    $marker = Join-Path $scratch 'hold-marker.txt'
    $hold = Start-PublishChild 'hold' @(('"{0}"' -f $marker), '30000')
    $deadline = (Get-Date).AddSeconds(20)
    while (-not (Test-Path -LiteralPath $marker -PathType Leaf) -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 100
    }
    if (-not (Test-Path -LiteralPath $marker -PathType Leaf)) {
        $hold.Kill()
        $null = $hold.WaitForExit(10000)
        throw 'hold child never acquired the publish lock'
    }
    $held = Get-Content -LiteralPath $marker -Raw
    if ($held -notmatch 'held=true') {
        $hold.Kill()
        $null = $hold.WaitForExit(10000)
        throw "hold child did not acquire the lock ($held)"
    }
    $hold.Kill()
    $null = $hold.WaitForExit(10000)
    $outKill = Join-Path $scratch 'out-kill.json'
    $after = Start-PublishChild 'publish' @(('"{0}"' -f $outKill))
    Wait-Owned $after 120000 'publisher after owner kill'
    if (-not (Test-Path -LiteralPath $outKill -PathType Leaf)) { throw 'publisher after owner kill wrote no result' }
    $afterData = Get-Content -LiteralPath $outKill -Raw | ConvertFrom-Json
    if (-not [string]$afterData.slot) { throw "publisher after owner kill failed: $($afterData.error)" }
    if (-not (Test-Path -LiteralPath ([string]$afterData.slot) -PathType Leaf)) { throw 'slot after owner kill missing' }
    Write-Output 'PASS: a hard-killed owner process is reclaimed by the next publisher'

    'PASS: cross-process autosave contention and owner-kill recovery' | Set-Content -LiteralPath $resultLog -Encoding UTF8
    'FAILURES: 0' | Add-Content -LiteralPath $resultLog -Encoding UTF8
    Write-Output 'FAILURES: 0'
    Complete-BzmagRunRecord $record $resultLog $true
} catch {
    if (Test-Path -LiteralPath $resultLog) { Remove-Item -LiteralPath $resultLog -Force }
    'FAIL: ' + $_.Exception.Message | Set-Content -LiteralPath $resultLog -Encoding UTF8
    Complete-BzmagRunRecord $record $resultLog $false
    throw
}
