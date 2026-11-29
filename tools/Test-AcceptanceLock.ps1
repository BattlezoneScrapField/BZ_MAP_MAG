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

# 9b. The machine-wide lock is shared by every supported Windows account. The
# per-account temp path cannot do that, so the slot lives under ProgramData with
# an explicit BUILTIN\Users Modify ACE that inherited files receive.
$sharedRoot = Get-BzmagSharedLockRoot
Check ([IO.Path]::GetFullPath((Split-Path -Parent (Get-AcceptanceSlotLockPath))) -eq [IO.Path]::GetFullPath($sharedRoot)) 'the game slot lives in the shared ProgramData root'
Check ([IO.Path]::GetFullPath((Split-Path -Parent (Get-AcceptanceLockPath 'V:/one/checkout'))) -eq [IO.Path]::GetFullPath($sharedRoot)) 'the checkout lock lives in the shared ProgramData root'
Check ([IO.Path]::GetFullPath($sharedRoot) -ne [IO.Path]::GetFullPath([IO.Path]::GetTempPath())) 'the shared root is not the per-account temp path'
$sharedAcl = Get-Acl -LiteralPath (Split-Path -Parent (Get-AcceptanceSlotLockPath))
$usersModify = @($sharedAcl.Access | Where-Object {
    $_.IdentityReference -match '^BUILTIN\\Users$|^NT AUTHORITY\\Users$' -and
    ($_.FileSystemRights -band [Security.AccessControl.FileSystemRights]::Modify) -eq [Security.AccessControl.FileSystemRights]::Modify
}).Count -gt 0
Check $usersModify 'the shared lock root grants BUILTIN\Users Modify for cross-account ownership'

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
    Check ($foreignRefusal -match ('\b' + $child.Id.ToString() + '\b')) 'the refusal names the FOREIGN holder PID'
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

# 13. A live holder's file cannot be deleted by a contender. The reclaim path
# used to read a stale record and then delete the path, so a holder that had
# re-created the file in between lost its lock. The holder now shares reads and
# writes but not delete, which turns that race into a failed delete (T-88).
$livePath = Join-Path $dir 'live.lock'
$live = Enter-AcceptanceLock $livePath
$deleteBlocked = $false
try { [IO.File]::Delete($livePath) } catch { $deleteBlocked = $true }
Check $deleteBlocked 'a live holder denies deletion of its lock file'
Check (Test-Path -LiteralPath $livePath -PathType Leaf) 'the live lock survives a contender delete attempt'
Exit-AcceptanceLock $live

# 14. Uncertainty is not death: a live PID whose start time cannot be parsed is
# refused, because an unreadable owner may be another account or an elevated
# process, and reclaiming on that guess would start a second owner.
$uncertain = @{ schema = 2; token = 'uncertain'; pid = $PID; processStartedUtc = 'not-a-timestamp'; head = 'unknown'; acquiredUtc = [DateTime]::UtcNow.ToString('o') } | ConvertTo-Json -Compress
[IO.File]::WriteAllText($lockPath, $uncertain, [Text.Encoding]::UTF8)
$uncertainRefusal = ''
try { $null = Enter-AcceptanceLock $lockPath } catch { $uncertainRefusal = $_.Exception.Message }
Check ($uncertainRefusal -like 'CONCURRENT_RUN:*') 'an unreadable live owner is refused instead of reclaimed'
Check ($uncertainRefusal -like ("*PID " + $PID + "*")) 'the fail-closed refusal names the owner PID'
Check (Test-Path -LiteralPath $lockPath -PathType Leaf) 'the uncertain owner keeps its lock file'
Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue

# 15. Release uses unique ownership identity: a token replaced between acquire
# and exit is somebody else's lock, so this process must not delete it.
$tokenPath = Join-Path $dir 'token.lock'
$tokenHeld = Enter-AcceptanceLock $tokenPath
$tokenRecord = Read-AcceptanceLockRecord $tokenPath
$tokenRecord.token = 'replacement-owner'
$writer = [IO.File]::Open($tokenPath, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite)
try { Write-AcceptanceLockRecord $writer $tokenRecord } finally { $writer.Dispose() }
Exit-AcceptanceLock $tokenHeld
Check (Test-Path -LiteralPath $tokenPath -PathType Leaf) 'release does not delete a lock whose token changed'
Remove-Item -LiteralPath $tokenPath -Force -ErrorAction SilentlyContinue

# 16. Junction aliases of one checkout share one lock key, so two spellings of
# the same build/ directory cannot both run acceptance.
$realDir = Join-Path $dir 'real-checkout'
$aliasDir = Join-Path $dir 'alias-checkout'
$null = New-Item -ItemType Directory -Path $realDir -Force
$null = New-Item -ItemType Junction -Path $aliasDir -Target $realDir -Force
Check ((Get-AcceptanceLockPath $realDir) -eq (Get-AcceptanceLockPath $aliasDir)) 'a junction alias resolves to the same checkout lock key'

# 17. Independent OS processes race for one lock, and race to reclaim a stale
# record. Exactly one may win, every loser must name the winner, and no loser
# may delete the winner's live file (T-88 concurrency matrix at process level).
$attemptScript = Join-Path $dir 'attempt.ps1'
@'
param([string] $LockScript, [string] $Path, [string] $StartFlag, [string] $Out, [int] $HoldMs)
$ErrorActionPreference = 'Stop'
. $LockScript
while (-not (Test-Path -LiteralPath $StartFlag)) { Start-Sleep -Milliseconds 20 }
$result = 'WON'
$held = $null
try { $held = Enter-AcceptanceLock $Path '' 'the shared test checkout' } catch { $result = 'REFUSED: ' + $_.Exception.Message }
[IO.File]::WriteAllText($Out, $result)
if ($result -eq 'WON') {
    Start-Sleep -Milliseconds $HoldMs
    Exit-AcceptanceLock $held
}
'@ | Set-Content -LiteralPath $attemptScript -Encoding UTF8
foreach ($scenario in @('stale-record', 'existing-live')) {
    $racePath = Join-Path $dir ("race-$scenario.lock")
    if ($scenario -eq 'stale-record') {
        $stale = @{ schema = 2; token = 'stale'; pid = 2147483000; processStartedUtc = [DateTime]::UtcNow.AddHours(-2).ToString('o'); head = 'dead'; acquiredUtc = [DateTime]::UtcNow.AddHours(-2).ToString('o') } | ConvertTo-Json -Compress
        [IO.File]::WriteAllText($racePath, $stale, [Text.Encoding]::UTF8)
    }
    $startFlag = Join-Path $dir ("race-$scenario.start")
    $outs = @()
    $procs = @()
    for ($i = 0; $i -lt 5; $i++) {
        $out = Join-Path $dir ("race-$scenario-$i.txt")
        $outs += $out
        $procs += Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $attemptScript, (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1'), $racePath, $startFlag, $out, '5000')
    }
    Start-Sleep -Milliseconds 300
    [IO.File]::WriteAllText($startFlag, 'go')
    $allExited = $true
    foreach ($proc in $procs) { if (-not $proc.WaitForExit(60000)) { $allExited = $false } }
    Check $allExited "all contenders in the $scenario race finish"
    $results = @($outs | ForEach-Object { if (Test-Path -LiteralPath $_) { (Get-Content -LiteralPath $_ -Raw).Trim() } else { 'MISSING' } })
    $winners = @($results | Where-Object { $_ -eq 'WON' })
    Check ($winners.Count -eq 1) "exactly one contender wins the $scenario race (got $($winners.Count))"
    $winnerPid = 0
    for ($i = 0; $i -lt $procs.Count; $i++) { if ($results[$i] -eq 'WON') { $winnerPid = $procs[$i].Id } }
    foreach ($refusal in @($results | Where-Object { $_ -ne 'WON' })) {
        Check ($refusal -like 'REFUSED: CONCURRENT_RUN:*') "a $scenario loser refuses with CONCURRENT_RUN"
        Check ($winnerPid -gt 0 -and $refusal -match ('\b' + $winnerPid.ToString() + '\b')) "a $scenario loser names the winning PID"
    }
    Check (-not (Test-Path -LiteralPath $racePath -PathType Leaf)) "the $scenario winner releases its lock after the race"
    Remove-Item -LiteralPath $startFlag -Force -ErrorAction SilentlyContinue
}

# 18. The launcher may exit while its game lives: the slot record names the game
# PID and refuses a newcomer until that game is gone, then a dead owner plus a
# dead game is reclaimable. The owner must be a separate process, because this
# oracle is itself alive; otherwise the record would still name a live owner.
$orphanScript = Join-Path $dir 'orphan-launcher.ps1'
@'
param([string] $LockScript, [string] $Out)
$ErrorActionPreference = 'Stop'
. $LockScript
$slot = Enter-BzmagGameSlot '' 'oracle-orphan-launcher'
$sleeper = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 120')
$sleeperStart = ''
try { $sleeperStart = (Get-Process -Id $sleeper.Id).StartTime.ToUniversalTime().ToString('o') } catch {}
Set-BzmagGameSlotGame $slot $sleeper.Id $sleeperStart
[IO.File]::WriteAllText($Out, ($sleeper.Id.ToString() + '|' + $slot.Path))
Exit-BzmagGameSlot $slot -KeepGameRecord
'@ | Set-Content -LiteralPath $orphanScript -Encoding UTF8
$orphanOut = Join-Path $dir 'orphan.txt'
$orphanLauncher = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $orphanScript, (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1'), $orphanOut)
Check ($orphanLauncher.WaitForExit(60000)) 'the orphan launcher exits while its game lives'
$orphanParts = if (Test-Path -LiteralPath $orphanOut) { (Get-Content -LiteralPath $orphanOut -Raw).Trim() -split '\|' } else { @() }
$sleeperPid = if ($orphanParts.Count -eq 2) { [int]$orphanParts[0] } else { 0 }
Check ($sleeperPid -gt 0) 'the orphan launcher recorded the live game PID'
$orphanRefusal = ''
$orphanProbe = $null
try { $orphanProbe = Enter-BzmagGameSlot '' 'oracle-newcomer' } catch { $orphanRefusal = $_.Exception.Message }
if ($orphanProbe) { Exit-BzmagGameSlot $orphanProbe }
Check ($orphanRefusal -like 'CONCURRENT_RUN:*') 'a slot record naming a live game refuses a newcomer after launcher exit'
Check ($sleeperPid -gt 0 -and $orphanRefusal -match ('\b' + $sleeperPid.ToString() + '\b')) 'the orphan refusal names the live game PID'
$sleeperProcess = Get-Process -Id $sleeperPid -ErrorAction SilentlyContinue
if ($sleeperProcess -and -not $sleeperProcess.HasExited) { Stop-Process -Id $sleeperPid -Force -ErrorAction SilentlyContinue }
if ($sleeperProcess) { [void]$sleeperProcess.WaitForExit(10000) }
$reclaimedSlot = Enter-BzmagGameSlot '' 'oracle-reclaim'
Check ($reclaimedSlot -ne $null -and -not $reclaimedSlot.Delegated) 'a dead owner and a dead game are reclaimed'
Exit-BzmagGameSlot $reclaimedSlot

# 19. Delegated ownership: a nested launcher reuses the ancestor's slot, and a
# process that dropped the inherited variable is refused with the owner named.
$slotOwner = Enter-BzmagGameSlot '' 'oracle-parent'
$delegationScript = Join-Path $dir 'delegation.ps1'
@'
param([string] $LockScript, [string] $Mode, [string] $Out)
$ErrorActionPreference = 'Stop'
. $LockScript
if ($Mode -eq 'drop') { [Environment]::SetEnvironmentVariable('BZMAG_GAME_SLOT_OWNER', $null) }
$text = ''
try {
    $first = Enter-BzmagGameSlot '' 'oracle-child-1'
    $text = 'FIRST=' + $first.Delegated
    Exit-BzmagGameSlot $first
    # A delegated child must not clear the ancestor's variable: a second nested
    # launch in the same process (TileTexture runs four) stays delegated.
    $second = Enter-BzmagGameSlot '' 'oracle-child-2'
    $text += ' SECOND=' + $second.Delegated
    Exit-BzmagGameSlot $second
} catch { $text = 'REFUSED: ' + $_.Exception.Message }
[IO.File]::WriteAllText($Out, $text)
'@ | Set-Content -LiteralPath $delegationScript -Encoding UTF8
$inheritedOut = Join-Path $dir 'delegation-inherited.txt'
$inherited = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $delegationScript, (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1'), 'keep', $inheritedOut)
Check ($inherited.WaitForExit(60000)) 'the delegated child finishes'
$inheritedText = if (Test-Path -LiteralPath $inheritedOut) { (Get-Content -LiteralPath $inheritedOut -Raw).Trim() } else { '' }
Check ($inheritedText -eq 'FIRST=True SECOND=True') 'a nested launcher inherits the ancestor game slot across repeated launches'
$droppedOut = Join-Path $dir 'delegation-dropped.txt'
$dropped = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $delegationScript, (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1'), 'drop', $droppedOut)
Check ($dropped.WaitForExit(60000)) 'the undelegated child finishes'
$droppedText = if (Test-Path -LiteralPath $droppedOut) { (Get-Content -LiteralPath $droppedOut -Raw).Trim() } else { '' }
Check ($droppedText -like 'REFUSED: CONCURRENT_RUN:*') 'a process without delegation is refused by the held slot'
Check ($droppedText -match ('\b' + $PID.ToString() + '\b')) 'the undelegated refusal names the holding PID'
Exit-BzmagGameSlot $slotOwner

# 20. Destructive cleanup respects live run ownership: a live checkout lock in
# another process makes Clean-Build refuse, while the owning run's inherited
# token lets its own calls proceed (T-88). Everything runs in a throwaway repo
# layout so the real build/ directory is never touched.
$fakeRepo = Join-Path $dir 'fake-repo'
$fakeTools = Join-Path $fakeRepo 'tools'
$null = New-Item -ItemType Directory -Path $fakeTools -Force
$null = New-Item -ItemType Directory -Path (Join-Path $fakeRepo 'build') -Force
foreach ($module in 'Clean-Build.ps1', 'Run-Ownership.ps1', 'Acceptance-Lock.ps1') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $module) -Destination $fakeTools -Force
}
$cleanupScript = Join-Path $fakeTools 'Clean-Build.ps1'
$probeName = 'test-' + [guid]::NewGuid().ToString('N')
$probeDir = Join-Path $fakeRepo ('build/' + $probeName)
$null = New-Item -ItemType Directory -Path $probeDir -Force
$folderScript = Join-Path $dir 'hold-checkout.ps1'
@'
param([string] $LockScript, [string] $Repo, [string] $Ready, [int] $HoldMs)
$ErrorActionPreference = 'Stop'
. $LockScript
$held = Enter-AcceptanceLock (Get-AcceptanceLockPath $Repo) $Repo
[IO.File]::WriteAllText($Ready, 'ready')
Start-Sleep -Milliseconds $HoldMs
Exit-AcceptanceLock $held
'@ | Set-Content -LiteralPath $folderScript -Encoding UTF8
$readyFile = Join-Path $dir 'checkout-ready.txt'
$checkoutHolder = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $folderScript, (Join-Path $fakeTools 'Acceptance-Lock.ps1'), $fakeRepo, $readyFile, '12000')
$waited = 0
while (-not (Test-Path -LiteralPath $readyFile) -and $waited -lt 200) { Start-Sleep -Milliseconds 100; $waited++ }
$cleanRefusal = ''
try { & $cleanupScript -Keep 0 -Apply 2>&1 | Out-Null } catch { $cleanRefusal = $_.Exception.Message }
Check ($cleanRefusal -like 'CONCURRENT_RUN:*') 'Clean-Build refuses while another process owns the checkout'
Check (Test-Path -LiteralPath $probeDir -PathType Container) 'a refused cleanup leaves the generated folder intact'
Check ($checkoutHolder.WaitForExit(60000)) 'the foreign checkout holder exits'
$null = & $cleanupScript -Keep 0 -Apply 2>&1
Check (-not (Test-Path -LiteralPath $probeDir -PathType Container)) 'Clean-Build removes the folder once the owner is gone'
$probeName2 = 'test-' + [guid]::NewGuid().ToString('N')
$probeDir2 = Join-Path $fakeRepo ('build/' + $probeName2)
$null = New-Item -ItemType Directory -Path $probeDir2 -Force
$ownLocks = Enter-AcceptanceLocks $fakeRepo $false
Check ([bool][Environment]::GetEnvironmentVariable('BZMAG_CHECKOUT_LOCK_TOKEN')) 'the owning run publishes its checkout token to child tools'
$null = & $cleanupScript -Keep 0 -Apply 2>&1
Check (-not (Test-Path -LiteralPath $probeDir2 -PathType Container)) 'the owning run may clean its own generated folders'
Exit-AcceptanceLocks $ownLocks

# 21. Cleanup reserves ownership for the whole operation: once a cleanup holds
# the checkout, a newcomer cannot acquire it mid-deletion (T-91 check-to-use).
$reserveScript = Join-Path $dir 'reserve-cleanup.ps1'
@'
param([string] $LockScript, [string] $Repo, [string] $Ready, [int] $HoldMs)
$ErrorActionPreference = 'Stop'
. $LockScript
$handle = Enter-BzmagCleanupOwnership $Repo
[IO.File]::WriteAllText($Ready, 'ready')
Start-Sleep -Milliseconds $HoldMs
Exit-BzmagCleanupOwnership $handle
'@ | Set-Content -LiteralPath $reserveScript -Encoding UTF8
$reserveRepo = Join-Path $dir 'reserve-repo'
$null = New-Item -ItemType Directory -Path (Join-Path $reserveRepo 'build') -Force
$reserveReady = Join-Path $dir 'reserve-ready.txt'
$reserver = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $reserveScript, (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1'), $reserveRepo, $reserveReady, '12000')
$waited = 0
while (-not (Test-Path -LiteralPath $reserveReady) -and $waited -lt 200) { Start-Sleep -Milliseconds 100; $waited++ }
$reserveRefusal = ''
try { $null = Enter-AcceptanceLock (Get-AcceptanceLockPath $reserveRepo) $reserveRepo } catch { $reserveRefusal = $_.Exception.Message }
Check ($reserveRefusal -like 'CONCURRENT_RUN:*') 'a cleanup reservation refuses a new acceptance run'
Check ($reserver.WaitForExit(60000)) 'the cleanup reservation holder exits'
$afterReserve = Enter-AcceptanceLock (Get-AcceptanceLockPath $reserveRepo) $reserveRepo
Check ($afterReserve -ne $null) 'the checkout is acquireable after the cleanup releases it'
Exit-AcceptanceLock $afterReserve

# 22. An unreadable record held by a live foreign process fails closed; an
# empty record that nobody holds is stale and reclaimable (T-91).
$garbageRepo = Join-Path $dir 'garbage-repo'
$garbageTools = Join-Path $garbageRepo 'tools'
$null = New-Item -ItemType Directory -Path $garbageTools -Force
$null = New-Item -ItemType Directory -Path (Join-Path $garbageRepo 'build') -Force
foreach ($module in 'Clean-Build.ps1', 'Run-Ownership.ps1', 'Acceptance-Lock.ps1') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $module) -Destination $garbageTools -Force
}
$garbageProbe = Join-Path $garbageRepo ('build/test-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $garbageProbe -Force
$garbageLockPath = Get-AcceptanceLockPath $garbageRepo
$garbageHolder = [IO.File]::Open($garbageLockPath, [IO.FileMode]::Create, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
try {
    $garbageHolder.Write([Text.Encoding]::UTF8.GetBytes('{not json'), 0, 9)
    $garbageHolder.Flush()
    $garbageRefusal = ''
    try { & (Join-Path $garbageTools 'Clean-Build.ps1') -Keep 0 -Apply 2>&1 | Out-Null } catch { $garbageRefusal = $_.Exception.Message }
    Check ($garbageRefusal -like 'CONCURRENT_RUN:*') 'cleanup refuses a live but unreadable owner record'
    Check (Test-Path -LiteralPath $garbageProbe -PathType Container) 'an unreadable-owner refusal leaves the generated folder intact'
} finally { $garbageHolder.Dispose() }
[IO.File]::WriteAllText($garbageLockPath, '', [Text.Encoding]::UTF8)
$null = & (Join-Path $garbageTools 'Clean-Build.ps1') -Keep 0 -Apply 2>&1
Check (-not (Test-Path -LiteralPath $garbageProbe -PathType Container)) 'an empty lock file with no holder is reclaimed and cleanup proceeds'

# 23. An unavailable shared lock root is a hard failure for a game-capable
# operation, while the checkout lock may still use its documented scoped
# fallback (T-91).
$sharedProbe = Join-Path $dir 'shared-probe.ps1'
@'
param([string] $LockScript, [string] $Out)
$ErrorActionPreference = 'Stop'
. $LockScript
$text = ''
try { $null = Get-AcceptanceSlotLockPath; $text = 'SLOT_ALLOWED' } catch { $text = 'SLOT_REFUSED: ' + $_.Exception.Message }
$checkout = Get-AcceptanceLockPath 'V:/fallback/checkout'
$text += ' CHECKOUT=' + $checkout
[IO.File]::WriteAllText($Out, $text)
'@ | Set-Content -LiteralPath $sharedProbe -Encoding UTF8
$notADirectory = Join-Path $dir 'shared-root-is-a-file'
[IO.File]::WriteAllText($notADirectory, 'x', [Text.Encoding]::UTF8)
$sharedOut = Join-Path $dir 'shared-probe.txt'
$previousOverride = [Environment]::GetEnvironmentVariable('BZMAG_SHARED_LOCK_ROOT')
[Environment]::SetEnvironmentVariable('BZMAG_SHARED_LOCK_ROOT', $notADirectory)
$sharedChild = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $sharedProbe, (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1'), $sharedOut)
Check ($sharedChild.WaitForExit(60000)) 'the unavailable-shared-root probe finishes'
$sharedText = if (Test-Path -LiteralPath $sharedOut) { (Get-Content -LiteralPath $sharedOut -Raw).Trim() } else { '' }
Check ($sharedText -like 'SLOT_REFUSED: SHARED_LOCK_UNAVAILABLE:*') 'an unavailable shared root refuses a game slot instead of falling back'
Check ($sharedText -match 'CHECKOUT=.*bzmag-acceptance-') 'the checkout lock still resolves its documented scoped fallback'
[Environment]::SetEnvironmentVariable('BZMAG_SHARED_LOCK_ROOT', $previousOverride)

# 24. Two delegated siblings inheriting one slot cannot both enter the launch
# gate; exactly one records a game (T-91).
$slotRaceOwner = Enter-BzmagGameSlot '' 'oracle-slot-race-parent'
$siblingScript = Join-Path $dir 'delegated-sibling.ps1'
@'
param([string] $LockScript, [string] $StartFlag, [string] $Out)
$ErrorActionPreference = 'Stop'
. $LockScript
while (-not (Test-Path -LiteralPath $StartFlag)) { Start-Sleep -Milliseconds 20 }
$text = ''
$sleeper = $null
try {
    $slot = Enter-BzmagGameSlot '' 'oracle-sibling'
    $null = Enter-BzmagGameLaunchGate $slot
    $sleeper = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 60')
    $started = (Get-Process -Id $sleeper.Id).StartTime.ToUniversalTime().ToString('o')
    if (Set-BzmagGameSlotGame $slot $sleeper.Id $started) { $text = 'RECORDED ' + $sleeper.Id } else { $text = 'REFUSED: could not record' }
} catch { $text = 'REFUSED: ' + $_.Exception.Message }
[IO.File]::WriteAllText($Out, $text)
'@ | Set-Content -LiteralPath $siblingScript -Encoding UTF8
$raceStart = Join-Path $dir 'delegated-race.start'
$raceOuts = @()
$raceProcs = @()
for ($i = 0; $i -lt 2; $i++) {
    $out = Join-Path $dir ("delegated-race-$i.txt")
    $raceOuts += $out
    $raceProcs += Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $siblingScript, (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1'), $raceStart, $out)
}
Start-Sleep -Milliseconds 300
[IO.File]::WriteAllText($raceStart, 'go')
foreach ($proc in $raceProcs) { $null = $proc.WaitForExit(60000) }
$raceResults = @($raceOuts | ForEach-Object { if (Test-Path -LiteralPath $_) { (Get-Content -LiteralPath $_ -Raw).Trim() } else { 'MISSING' } })
$recorded = @($raceResults | Where-Object { $_ -like 'RECORDED*' })
Check ($recorded.Count -eq 1) "exactly one delegated sibling enters the launch gate (got $($recorded.Count): $($raceResults -join ' | '))"
foreach ($refusal in @($raceResults | Where-Object { $_ -like 'REFUSED:*' })) {
    Check ($refusal -like 'REFUSED: CONCURRENT_RUN:*') 'a delegated sibling loser refuses with CONCURRENT_RUN'
}
$raceRecord = Read-AcceptanceLockRecord $slotRaceOwner.Path
$recordedPid = if ($recorded.Count -eq 1) { [int](($recorded[0] -split ' ')[1]) } else { 0 }
Check ($recordedPid -gt 0 -and [int]$raceRecord.game_pid -eq $recordedPid) 'the slot record names exactly the winning game PID'
$sleeperAfter = Get-Process -Id $recordedPid -ErrorAction SilentlyContinue
if ($sleeperAfter -and -not $sleeperAfter.HasExited) { Stop-Process -Id $recordedPid -Force -ErrorAction SilentlyContinue }
if ($sleeperAfter) { [void]$sleeperAfter.WaitForExit(10000) }
Exit-BzmagGameSlot $slotRaceOwner
Remove-Item -LiteralPath $raceStart -Force -ErrorAction SilentlyContinue

# 25. A live different game PID in the slot is never overwritten.
$overwriteOwner = Enter-BzmagGameSlot '' 'oracle-overwrite-parent'
$sleeper = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Hidden -ArgumentList @('-NoProfile', '-Command', 'Start-Sleep -Seconds 60')
$sleeperStart = (Get-Process -Id $sleeper.Id).StartTime.ToUniversalTime().ToString('o')
$null = Set-BzmagGameSlotGame $overwriteOwner $sleeper.Id $sleeperStart
$overwriteRecordBefore = Read-AcceptanceLockRecord $overwriteOwner.Path
$overwrite = Set-BzmagGameSlotGame $overwriteOwner 999999 'not-a-real-process'
$overwriteRecordAfter = Read-AcceptanceLockRecord $overwriteOwner.Path
Check (-not $overwrite) 'recording a second live game PID is refused'
Check ([int]$overwriteRecordAfter.game_pid -eq [int]$sleeper.Id) 'the refused overwrite leaves the original game PID intact'
Stop-Process -Id $sleeper.Id -Force -ErrorAction SilentlyContinue
Exit-BzmagGameSlot $overwriteOwner

Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue

Write-Output ("FAILURES: " + $failures)
if ($failures -eq 0) { Write-Output 'PASS: acceptance lock refuses concurrent runs, reclaims stale records, and releases cleanly' }
exit ($(if ($failures -eq 0) { 0 } else { 1 }))
