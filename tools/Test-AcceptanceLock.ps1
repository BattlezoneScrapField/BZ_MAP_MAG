# T-84 focused oracle: the acceptance run lock refuses a concurrent run, names the
# holder, reclaims a record left by a dead or recycled process, and releases on
# exit. Runs entirely in a private temp directory; it never touches build/.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')

$failures = 0
function Check([bool] $Cond, [string] $Label) {
    if (-not $Cond) { $script:failures++; Write-Output ("FAIL: " + $Label) }
}

$dir = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-lock-test-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $dir -Force
$lockPath = Join-Path $dir 'acceptance.lock'

# 1. First acquisition succeeds and writes a readable holder record.
$held = Enter-AcceptanceLock $lockPath
Check ($held -ne $null -and $held.Stream -ne $null) 'the first run acquires the lock'
$record = Read-AcceptanceLockRecord $lockPath
Check ([int]$record.pid -eq $PID) 'the holder record names this process'
Check ([string]$record.processStartedUtc -ne '') 'the holder record carries the process start time'

# 2. A concurrent run is refused with the holder named, and the holder's file survives.
$refusal = ''
try { $null = Enter-AcceptanceLock $lockPath } catch { $refusal = $_.Exception.Message }
Check ($refusal -like 'CONCURRENT_RUN:*') 'a concurrent run refuses with CONCURRENT_RUN'
Check ($refusal -like ("*PID " + $PID + "*")) 'the refusal names the holding PID'
Check ($refusal -like '*no build/ directory was touched*') 'the refusal states that nothing was modified'
Check (Test-Path -LiteralPath $lockPath -PathType Leaf) 'the refusal leaves the holder record in place'

# 3. Releasing removes exactly this process's record.
Exit-AcceptanceLock $held
Check (-not (Test-Path -LiteralPath $lockPath -PathType Leaf)) 'release removes the lock file'

# 4. A record from a dead PID is reclaimed.
$dead = @{ pid = 2147483000; processStartedUtc = [DateTime]::UtcNow.AddHours(-2).ToString('o'); head = 'dead'; acquiredUtc = [DateTime]::UtcNow.AddHours(-2).ToString('o') } | ConvertTo-Json -Compress
[IO.File]::WriteAllText($lockPath, $dead, [Text.Encoding]::UTF8)
$reclaimed = Enter-AcceptanceLock $lockPath
Check ($reclaimed -ne $null) 'a record left by a dead process is reclaimed'
$record2 = Read-AcceptanceLockRecord $lockPath
Check ([int]$record2.pid -eq $PID) 'the reclaimed lock now names this process'
Exit-AcceptanceLock $reclaimed

# 5. A recycled PID with a different start time is treated as stale, not alive.
$recycled = @{ pid = $PID; processStartedUtc = [DateTime]::UtcNow.AddHours(-3).ToString('o'); head = 'recycled'; acquiredUtc = [DateTime]::UtcNow.AddHours(-3).ToString('o') } | ConvertTo-Json -Compress
[IO.File]::WriteAllText($lockPath, $recycled, [Text.Encoding]::UTF8)
$recycledLock = Enter-AcceptanceLock $lockPath
Check ($recycledLock -ne $null) 'a recycled PID with a mismatched start time is reclaimed'
Exit-AcceptanceLock $recycledLock

# 6. An empty record left by a killed run is reclaimed: nobody holds the file, so
# refusing would wedge every later run on a file no process owns.
[IO.File]::WriteAllText($lockPath, '', [Text.Encoding]::UTF8)
$emptyLock = Enter-AcceptanceLock $lockPath
Check ($emptyLock -ne $null) 'an empty record with no holder is reclaimed'
Exit-AcceptanceLock $emptyLock

# 7. A garbage record IS preserved while some process genuinely holds the file.
$otherHolder = [IO.File]::Open($lockPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
$otherHolder.Write([Text.Encoding]::UTF8.GetBytes('{not json'), 0, 9)
$otherHolder.Flush()
$garbageRefusal = ''
try { $null = Enter-AcceptanceLock $lockPath } catch { $garbageRefusal = $_.Exception.Message }
Check ($garbageRefusal -like 'CONCURRENT_RUN:*') 'a garbage record held by another process refuses instead of deleting'
Check (Test-Path -LiteralPath $lockPath -PathType Leaf) 'the garbage record is preserved for inspection'
$otherHolder.Dispose()
Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue

# 8. A live holder whose record is not yet written is still refused by PID: the
# create-to-write window must not degrade into an anonymous refusal (T-85).
$unnamed = [IO.File]::Open($lockPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
$unnamedRefusal = ''
try { $null = Enter-AcceptanceLock $lockPath } catch { $unnamedRefusal = $_.Exception.Message }
Check ($unnamedRefusal -like 'CONCURRENT_RUN:*') 'a live holder with no record still refuses'
Check ($unnamedRefusal -match 'PID \d+') 'the unnamed-holder refusal names the holding PID'
Check ($unnamedRefusal -like '*no build/ directory was touched*') 'the unnamed-holder refusal states that nothing was modified'
Check (Test-Path -LiteralPath $lockPath -PathType Leaf) 'the unnamed holder keeps its lock file'
$unnamed.Dispose()
Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue

# 9. The lock is scoped to its checkout; the game slot is the machine-wide lock.
Check ((Get-AcceptanceLockPath 'V:/one/checkout') -ne (Get-AcceptanceLockPath 'V:/other/checkout')) 'two checkouts use different lock files'
Check ((Get-AcceptanceLockPath 'V:/one/checkout') -eq (Get-AcceptanceLockPath 'v:\one\checkout\')) 'the checkout key ignores case and trailing separators'
Check ((Get-AcceptanceSlotLockPath) -ne (Get-AcceptanceLockPath 'V:/one/checkout')) 'the game slot has its own machine-wide lock'

# 10. Behaviour, not just names: another checkout runs alongside, the game slot does not.
$lockA = Join-Path $dir 'checkout-a.lock'
$lockB = Join-Path $dir 'checkout-b.lock'
$heldA = Enter-AcceptanceLock $lockA 'V:/one/checkout'
$heldB = $null
$crossRefusal = ''
try { $heldB = Enter-AcceptanceLock $lockB 'V:/other/checkout' } catch { $crossRefusal = $_.Exception.Message }
Check ($heldB -ne $null -and -not $crossRefusal) 'a run in another checkout is not refused by this checkout'
Exit-AcceptanceLock $heldB
Exit-AcceptanceLock $heldA

$slotPath = Join-Path $dir 'game-slot.lock'
$slot = Enter-AcceptanceLock $slotPath '' 'the BZCC game slot'
$slotRefusal = ''
try { $null = Enter-AcceptanceLock $slotPath '' 'the BZCC game slot' } catch { $slotRefusal = $_.Exception.Message }
Check ($slotRefusal -like '*the BZCC game slot*') 'the machine-wide game slot stays serialized'
Check ($slotRefusal -match 'PID \d+') 'the slot refusal names the holding PID'
Exit-AcceptanceLock $slot

# 11. A FOREIGN process holds a recordless lock: the refusal names THAT process,
# which only the Restart Manager lookup can do (T-86).
$foreignPath = Join-Path $dir 'foreign.lock'
$holderScript = Join-Path $dir 'hold.ps1'
@'
param([string] $Path)
$s = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
Start-Sleep -Seconds 40
$s.Dispose()
'@ | Set-Content -LiteralPath $holderScript -Encoding UTF8
$child = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $holderScript, $foreignPath)
try {
    $waited = 0
    while (-not (Test-Path -LiteralPath $foreignPath -PathType Leaf) -and $waited -lt 100) {
        Start-Sleep -Milliseconds 100
        $waited++
    }
    $foreignRefusal = ''
    try { $null = Enter-AcceptanceLock $foreignPath } catch { $foreignRefusal = $_.Exception.Message }
    Check ($foreignRefusal -like 'CONCURRENT_RUN:*') 'a lock held by a foreign process refuses'
    Check ($foreignRefusal -match ('PID \d+')) "the refusal names some PID"
    Check ($foreignRefusal -match ("PID " + $child.Id + "(,| |$)")) 'the refusal names the FOREIGN holder PID'
    Check (Test-Path -LiteralPath $foreignPath -PathType Leaf) 'the foreign holder keeps its lock file'
} finally {
    if (-not $child.HasExited) { Stop-Process -Id $child.Id -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $foreignPath -Force -ErrorAction SilentlyContinue
}

# 12. A slot refusal releases the checkout half: no orphan checkout lock is left
# behind by the failed attempt (T-86).
$pairCheckout = Join-Path $dir 'pair-checkout.lock'
$pairSlot = Join-Path $dir 'pair-slot.lock'
$slotHolder = Enter-AcceptanceLock $pairSlot '' 'the BZCC game slot'
$pairRefusal = ''
try { $null = Enter-AcceptanceLocks 'V:/one/checkout' $true $pairCheckout $pairSlot } catch { $pairRefusal = $_.Exception.Message }
Check ($pairRefusal -like '*the BZCC game slot*') 'the paired acquisition refuses on a held slot'
Check (-not (Test-Path -LiteralPath $pairCheckout -PathType Leaf)) 'a slot refusal leaves no checkout lock behind'
Exit-AcceptanceLock $slotHolder

Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue

Write-Output ("FAILURES: " + $failures)
if ($failures -eq 0) { Write-Output 'PASS: acceptance lock refuses concurrent runs, reclaims stale records, and releases cleanly' }
exit ($(if ($failures -eq 0) { 0 } else { 1 }))
