[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Godot,
    # Canonical acceptance passes -StageTimeoutMs through; the historical
    # 180 s default stays for standalone callers. This only prevents a loaded
    # host from timing out the test process; every assertion stays unchanged.
    [int] $TimeoutMs = 180000
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')
. (Join-Path $PSScriptRoot 'Publication.ps1')
$repo = Split-Path -Parent $PSScriptRoot
$app = Join-Path $repo 'app'
$brave = Join-Path $repo 'map_references/Brave Lil Toaster/braveliltoaster.bzn'
if (-not (Test-Path -LiteralPath $brave -PathType Leaf)) { throw "Missing fixture: $brave" }
$scratch = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('bzmag-cadence-' + [guid]::NewGuid().ToString('N')))).FullName
$log = Join-Path $scratch 'godot.log'
$arguments = "--headless --path `"$app`" --log-file `"$log`" --script res://tests/autosave_cadence.gd -- `"$brave`" `"$scratch`""
if ($TimeoutMs -le 0) { $TimeoutMs = 180000 }
$process = Start-Process -FilePath $Godot -ArgumentList $arguments -WindowStyle Hidden -PassThru
$record = New-BzmagRunRecord $repo $scratch $process
if (-not $process.WaitForExit($TimeoutMs)) {
    $process.Kill()
    if ($process.WaitForExit(10000)) { Complete-BzmagRunRecord $record $log $false }
    throw "Autosave cadence test timed out after $TimeoutMs ms. See $log"
}
Write-Output $scratch
$lines = @(Get-Content -LiteralPath $log)
$lines | Select-Object -First 80 | Write-Output
# One expected engine error line: the injected unwritable autosave root
# ("Could not create directory") is caught by the store and converted to a
# bounded retry. SCRIPT ERROR would mean a code defect; FAILURES: 0 is the
# acceptance.
$passed = $process.ExitCode -eq 0 -and ($lines -match 'SCRIPT ERROR').Count -eq 0 -and $lines -contains 'FAILURES: 0'
Complete-BzmagRunRecord $record $log $passed
if (-not $passed) {
    throw "Autosave cadence test failed. See $log"
}
