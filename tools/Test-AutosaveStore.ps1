[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Godot
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')
. (Join-Path $PSScriptRoot 'Publication.ps1')
$repo = Split-Path -Parent $PSScriptRoot
$app = Join-Path $repo 'app'
$brave = Join-Path $repo 'map_references/Brave Lil Toaster/braveliltoaster.bzn'
if (-not (Test-Path -LiteralPath $brave -PathType Leaf)) { throw "Missing fixture: $brave" }
$scratch = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('bzmag-autosave-' + [guid]::NewGuid().ToString('N')))).FullName
$log = Join-Path $scratch 'godot.log'
$arguments = "--headless --path `"$app`" --log-file `"$log`" --script res://tests/autosave_store.gd -- `"$brave`" `"$scratch`""
$process = Start-Process -FilePath $Godot -ArgumentList $arguments -WindowStyle Hidden -PassThru
$record = New-BzmagRunRecord $repo $scratch $process
if (-not $process.WaitForExit(240000)) {
    $process.Kill()
    if ($process.WaitForExit(10000)) { Complete-BzmagRunRecord $record $log $false }
    throw "Godot autosave test timed out. See $log"
}
Write-Output $scratch
$lines = @(Get-Content -LiteralPath $log)
$lines | Select-Object -First 60 | Write-Output
# The failure injection intentionally makes the engine print two expected
# error lines while catching them: the corrupt staged record (Parse JSON
# failed) and the unusable autosave root (Could not create directory).
# SCRIPT ERROR would mean a code defect, and FAILURES: 0 is the acceptance.
$passed = $process.ExitCode -eq 0 -and ($lines -match 'SCRIPT ERROR').Count -eq 0 -and $lines -contains 'FAILURES: 0'
Complete-BzmagRunRecord $record $log $passed
if (-not $passed) {
    throw "Autosave store failure-injection test failed. See $log"
}

# T-142: the production slot is a complete recovery artifact and therefore a
# portable bundle, not only an in-place store entry. Export and re-import it.
$validator = Join-Path $repo 'BZ_MAP_MAG.exe'
if (Test-Path -LiteralPath $validator -PathType Leaf) {
    $slot = @(Get-ChildItem -LiteralPath (Join-Path $scratch 'autosaves') -Recurse -File -Filter 'slot-*.bzmag' -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1)
    if ($slot.Count -ne 1) { throw 'The autosave oracle published no slot to bundle.' }
    $slotHash = if (Get-Command Get-FileHash -ErrorAction SilentlyContinue) { (Get-FileHash -LiteralPath $slot[0].FullName -Algorithm SHA256).Hash.ToLowerInvariant() } else { (Get-BzmagSha256 $slot[0].FullName) }
    $bundle = Join-Path $scratch 'bundle'
    $export = (& (Join-Path $PSScriptRoot 'RecoveryBundle.ps1') -Action Export -Artifact $slot[0].FullName -Destination $bundle -CanonicalValidator $validator -Json | ConvertFrom-Json)
    if ([string]$export.artifactSha256 -ne $slotHash) { throw 'The exported autosave bundle did not carry the slot digest.' }
    $restore = Join-Path $scratch 'restored'
    $null = & (Join-Path $PSScriptRoot 'RecoveryBundle.ps1') -Action Import -Bundle $bundle -Destination $restore -CanonicalValidator $validator -Json
    $restored = Join-Path $restore $slot[0].Name
    if (-not (Test-Path -LiteralPath $restored -PathType Leaf)) { throw 'The imported autosave bundle did not publish the slot.' }
    if (((if (Get-Command Get-FileHash -ErrorAction SilentlyContinue) { (Get-FileHash -LiteralPath $restored -Algorithm SHA256).Hash.ToLowerInvariant() } else { (Get-BzmagSha256 $restored) })) -ne $slotHash) {
        throw 'The imported autosave slot does not reproduce the exported bytes.'
    }
    Write-Output ('PASS: portable autosave bundle ' + $slot[0].Name)
} else {
    Write-Output 'SKIP: portable autosave bundle (BZ_MAP_MAG.exe is not built)'
}
