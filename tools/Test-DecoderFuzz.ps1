[CmdletBinding()]
param(
    [string] $Godot = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe',
    [int] $Seed = 20261212,
    [int] $MutantsPerTarget = 300
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')
$repo = Split-Path -Parent $PSScriptRoot
$app = Join-Path $repo 'app'
$fixture = Join-Path $repo 'map_references/Brave Lil Toaster'
foreach ($member in @('braveliltoaster.bzn', 'braveliltoaster.TER', 'braveliltoaster.WAT', 'braveliltoaster.SKY')) {
    if (-not (Test-Path -LiteralPath (Join-Path $fixture $member) -PathType Leaf)) {
        throw "Decoder fuzz fixture member missing: $member"
    }
}
$scratch = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('bzmag-decoder-fuzz-' + [guid]::NewGuid().ToString('N')))).FullName
$log = Join-Path $scratch 'godot.log'
$arguments = "--headless --path `"$app`" --log-file `"$log`" --script res://tests/decoder_fuzz.gd -- `"$fixture`" $Seed $MutantsPerTarget"
$process = Start-Process -FilePath $Godot -ArgumentList $arguments -WindowStyle Hidden -PassThru
$record = New-BzmagRunRecord $repo $scratch $process
if (-not $process.WaitForExit(600000)) {
    $process.Kill()
    if ($process.WaitForExit(10000)) { Complete-BzmagRunRecord $record $log $false }
    throw "Decoder fuzz timed out. See $log"
}
Write-Output $scratch
$lines = @(Get-Content -LiteralPath $log)
$lines | Select-Object -First 100 | Write-Output
# Canonical acceptance predicate (NS14 E3): exit 0, the FUZZ COMPLETE and
# FAILURES: 0 sentinels, and zero SCRIPT ERROR / engine ERROR lines. A mutant
# that crashes a decoder fails here even if the script printed FAILURES: 0.
$passed = $process.ExitCode -eq 0 -and ($lines -match 'SCRIPT ERROR|^ERROR:').Count -eq 0 -and $lines -contains 'FAILURES: 0' -and (@($lines -match '^FUZZ COMPLETE seed=').Count -ge 1)
Complete-BzmagRunRecord $record $log $passed
if (-not $passed) {
    throw "Decoder fuzz failed. See $log"
}
Write-Output "DECODER_FUZZ PASS seed=$Seed mutants_per_target=$MutantsPerTarget"
