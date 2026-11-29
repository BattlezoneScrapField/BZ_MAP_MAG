# One acceptance run owns a checkout at a time (T-84, T-85).
#
# Two agent sessions sharing one repository used to run this suite at the same
# time: the later run deleted the earlier run's staged scratch via
# `Clean-Build -Keep 0` and both fought over the single battlezone2.exe slot, so
# the result was FAIL and BLOCKED rows that were not product defects. The lock
# makes the second invocation refuse before it creates a run root or touches
# build/, and a record left by a dead or recycled process is reclaimed instead
# of wedging every later run.
#
# The lock is scoped to its checkout, because that is the resource a run owns:
# two different checkouts share no build/ directory. The machine-wide resource
# is the single BZCC game slot, so a game-capable level takes a second lock.
#
# The holder keeps its stream open, so every reader here opens with an explicit
# ReadWrite/Delete share: .NET's ReadAllText asks for FileShare.Read, which a
# ReadWrite holder refuses, and that made the holder record unreadable.

# Which processes hold an open handle on this file. Restart Manager is the only
# supported API for that; without it a live holder that has not written its
# record yet could only be refused anonymously, which is the gap T-85 closes.
# FinalPath resolves junctions, symbolic links and 8.3 spellings to the same
# bytes, so two aliases of one checkout cannot key different lock files.
if (-not ('BzLockOwner' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class BzLockOwner {
    [StructLayout(LayoutKind.Sequential)]
    struct RM_UNIQUE_PROCESS { public int dwProcessId; public System.Runtime.InteropServices.ComTypes.FILETIME ProcessStartTime; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct RM_PROCESS_INFO {
        public RM_UNIQUE_PROCESS Process;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string strAppName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string strServiceShortName;
        public int ApplicationType;
        public uint AppStatus;
        public uint TSSessionId;
        [MarshalAs(UnmanagedType.Bool)] public bool bRestartable;
    }
    [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
    static extern int RmStartSession(out uint pSessionHandle, int dwSessionFlags, string strSessionKey);
    [DllImport("rstrtmgr.dll")]
    static extern int RmEndSession(uint pSessionHandle);
    [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
    static extern int RmRegisterResources(uint pSessionHandle, uint nFiles, string[] rgsFilenames,
        uint nApplications, [In] RM_UNIQUE_PROCESS[] rgApplications, uint nServices, string[] rgsServiceNames);
    [DllImport("rstrtmgr.dll")]
    static extern int RmGetList(uint dwSessionHandle, out uint pnProcInfoNeeded, ref uint pnProcInfo,
        [In, Out] RM_PROCESS_INFO[] rgAffectedApps, ref uint lpdwRebootReasons);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateFileW(string lpFileName, uint dwDesiredAccess, uint dwShareMode,
        IntPtr lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern uint GetFinalPathNameByHandleW(IntPtr hFile, StringBuilder lpszFilePath, uint cchFilePath, uint dwFlags);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool CloseHandle(IntPtr hObject);
    public static int[] Owners(string path) {
        uint handle;
        if (RmStartSession(out handle, 0, Guid.NewGuid().ToString()) != 0) return new int[0];
        try {
            if (RmRegisterResources(handle, 1, new string[] { path }, 0, null, 0, null) != 0) return new int[0];
            uint needed = 0, count = 0, reasons = 0;
            int rc = RmGetList(handle, out needed, ref count, null, ref reasons);
            if (rc != 234) return new int[0];
            count = needed;
            var apps = new RM_PROCESS_INFO[count];
            rc = RmGetList(handle, out needed, ref count, apps, ref reasons);
            if (rc != 0) return new int[0];
            var ids = new int[count];
            for (int i = 0; i < count; i++) ids[i] = apps[i].Process.dwProcessId;
            return ids;
        } finally { RmEndSession(handle); }
    }
    public static string FinalPath(string path) {
        string trimmed = path.TrimEnd('\\', '/');
        if (trimmed.Length == 0) trimmed = path;
        IntPtr h = CreateFileW(trimmed, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero);
        if (h == new IntPtr(-1)) return null;
        try {
            var sb = new StringBuilder(1024);
            uint n = GetFinalPathNameByHandleW(h, sb, (uint)sb.Capacity, 0);
            if (n == 0 || n >= sb.Capacity) return null;
            string s = sb.ToString();
            if (s.StartsWith(@"\\?\UNC\")) return @"\\" + s.Substring(8);
            if (s.StartsWith(@"\\?\")) return s.Substring(4);
            return s;
        } finally { CloseHandle(h); }
    }
}
"@
}

function Get-CheckoutKey([string] $RepoRoot) {
    if (-not $RepoRoot) { return 'default' }
    $canonical = $null
    try { $canonical = [BzLockOwner]::FinalPath($RepoRoot) } catch { $canonical = $null }
    if (-not $canonical) { $canonical = $RepoRoot }
    $normalized = ($canonical.TrimEnd('\', '/').ToLowerInvariant()).Replace('/', '\')
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($normalized))
        return ([BitConverter]::ToString($bytes, 0, 8)).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}

# Both locks must mean the same thing to every Windows account working in this
# checkout: `[IO.Path]::GetTempPath()` is per-account, so two agents under
# different accounts used to take two different "machine-wide" slots. The shared
# root lives under ProgramData and grants BUILTIN\Users Modify so any supported
# account can create, read and reclaim the record. A hostile local user could
# still wedge the slot; that is the cost of a genuinely shared claim, and the
# record names who holds it. If ProgramData is not writable here, the fallback
# is the per-account temp path, and the warning states the reduced scope.
function Get-BzmagSharedLockRoot {
    $root = ''
    try { $root = [Environment]::GetFolderPath('CommonApplicationData') } catch { $root = '' }
    if (-not $root) { $root = $env:ProgramData }
    if (-not $root) { return '' }
    return (Join-Path $root 'BZ_MAP_MAG')
}

$script:BzmagSharedLockRootReady = $null

function Initialize-BzmagSharedLockRoot {
    if ($script:BzmagSharedLockRootReady -ne $null) { return $script:BzmagSharedLockRootReady }
    $script:BzmagSharedLockRootReady = $false
    $root = Get-BzmagSharedLockRoot
    if (-not $root) { return $false }
    try {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $root -Force -ErrorAction Stop
        }
        $acl = Get-Acl -LiteralPath $root
        $usersModify = @($acl.Access | Where-Object {
            $_.IdentityReference -match '^BUILTIN\\Users$|^NT AUTHORITY\\Users$' -and
            ($_.FileSystemRights -band [Security.AccessControl.FileSystemRights]::Modify) -eq [Security.AccessControl.FileSystemRights]::Modify
        }).Count -gt 0
        if (-not $usersModify) {
            $rule = New-Object Security.AccessControl.FileSystemAccessRule(
                'BUILTIN\Users', 'Modify', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
            $acl.SetAccessRule($rule)
            Set-Acl -LiteralPath $root -AclObject $acl
        }
        # Prove the ACL took effect for a new file, which is what the lock is.
        $probe = Join-Path $root ('acl-probe-' + [guid]::NewGuid().ToString('N') + '.tmp')
        [IO.File]::WriteAllText($probe, 'probe')
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        $script:BzmagSharedLockRootReady = $true
    } catch {
        Write-Warning "Shared lock root $root is not usable ($($_.Exception.Message)); falling back to the per-account temp path, so locks no longer coordinate across Windows accounts."
        $script:BzmagSharedLockRootReady = $false
    }
    return $script:BzmagSharedLockRootReady
}

function Get-BzmagSharedLockPath([string] $Leaf) {
    if (Initialize-BzmagSharedLockRoot) {
        return (Join-Path (Get-BzmagSharedLockRoot) $Leaf)
    }
    return (Join-Path ([IO.Path]::GetTempPath()) $Leaf)
}

function Get-AcceptanceLockPath([string] $RepoRoot = '') {
    return (Get-BzmagSharedLockPath ('bzmag-acceptance-' + (Get-CheckoutKey $RepoRoot) + '.lock'))
}

# The machine-wide game slot: one battlezone2.exe at a time, whichever checkout
# or account launches it.
function Get-AcceptanceSlotLockPath {
    return (Get-BzmagSharedLockPath 'bzmag-acceptance-game-slot.lock')
}

function Get-AcceptanceLockOwnerPids([string] $Path) {
    try {
        return @([BzLockOwner]::Owners([IO.Path]::GetFullPath($Path)))
    } catch {
        return @()
    }
}

function Read-AcceptanceLockRecord([string] $Path) {
    $stream = $null
    try {
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
        $reader = New-Object IO.StreamReader($stream)
        $text = $reader.ReadToEnd()
        $reader.Close()
        if (-not $text.Trim()) { return $null }
        return ($text | ConvertFrom-Json)
    } catch {
        return $null
    } finally {
        if ($stream -ne $null) { $stream.Dispose() }
    }
}

# A holder between CreateNew and its first record write is not anonymous: wait a
# short bounded interval for the record so a refusal can name a PID.
function Wait-AcceptanceLockRecord([string] $Path, [int] $Tries = 20) {
    for ($i = 0; $i -lt $Tries; $i++) {
        $record = Read-AcceptanceLockRecord $Path
        if ($null -ne $record -and $record.pid) { return $record }
        Start-Sleep -Milliseconds 50
    }
    return $null
}

function Write-AcceptanceLockRecord($Stream, $Record) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Record | ConvertTo-Json -Compress))
    $Stream.SetLength(0)
    $Stream.Position = 0
    $Stream.Write($bytes, 0, $bytes.Length)
    $Stream.Flush()
}

# 'live', 'dead' or 'unknown' for a recorded PID and its start time. An
# unreadable process is never proof of death: the holder may belong to another
# Windows account or run elevated, and reclaiming on that guess would start a
# second run on top of a live one. Start-time mismatch still proves recycling.
function Get-BzmagProcessState([int] $ProcessId, [string] $ExpectedStartUtc) {
    if ($ProcessId -le 0) { return 'dead' }
    try { $proc = [Diagnostics.Process]::GetProcessById($ProcessId) }
    catch [ArgumentException] { return 'dead' }
    catch { return 'unknown' }
    try {
        if ($proc.HasExited) { return 'dead' }
        if ($ExpectedStartUtc) {
            try {
                $expected = [DateTime]::Parse($ExpectedStartUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
            } catch { return 'unknown' }
            if ([Math]::Abs(($proc.StartTime.ToUniversalTime() - $expected).TotalSeconds) -ge 2) { return 'dead' }
        }
        return 'live'
    } catch { return 'unknown' }
    finally { $proc.Dispose() }
}

# The game a launcher left behind counts as a holder for as long as it runs.
function Get-AcceptanceLockHolderState($Record) {
    if ($null -eq $Record) { return 'unknown' }
    $gamePid = if ($Record.PSObject.Properties.Name -contains 'game_pid' -and $Record.game_pid) { [int]$Record.game_pid } else { 0 }
    $gameStarted = if ($Record.PSObject.Properties.Name -contains 'game_started') { [string]$Record.game_started } else { '' }
    $gameState = if ($gamePid -gt 0) { Get-BzmagProcessState $gamePid $gameStarted } else { 'dead' }
    if ($gameState -eq 'live') { return 'live' }
    $ownerPid = if ($Record.PSObject.Properties.Name -contains 'pid' -and $Record.pid) { [int]$Record.pid } else { 0 }
    $ownerStarted = if ($Record.PSObject.Properties.Name -contains 'processStartedUtc') { [string]$Record.processStartedUtc } else { '' }
    $ownerState = Get-BzmagProcessState $ownerPid $ownerStarted
    if ($ownerState -eq 'live') { return 'live' }
    if ($ownerState -eq 'unknown' -or $gameState -eq 'unknown') { return 'unknown' }
    return 'dead'
}

function Enter-AcceptanceLock([string] $Path, [string] $RepoRoot = '', [string] $Scope = 'this checkout', [string] $Purpose = 'checkout') {
    for ($attempt = 0; $attempt -lt 3; $attempt++) {
        $stream = $null
        try {
            # The holder shares reads and writes but deliberately NOT delete: a
            # contender that decided "stale" from an older read then cannot remove
            # the file after this holder re-created it. Without that, the
            # read-check-delete reclaim could delete a live run's lock.
            $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite)
        } catch {
            $stream = $null
        }
        if ($stream -ne $null) {
            # Diagnostics directly, not Get-Process: a caller may shadow the
            # cmdlet (Test-PlaytestAssets does), and lock identity must not depend
            # on the caller's function table.
            $self = [Diagnostics.Process]::GetCurrentProcess()
            try { $startedIso = $self.StartTime.ToUniversalTime().ToString('o') } finally { $self.Dispose() }
            $token = [guid]::NewGuid().ToString('N')
            $record = [ordered]@{
                schema = 2
                token = $token
                pid = $PID
                processStartedUtc = $startedIso
                purpose = $Purpose
                head = ''
                acquiredUtc = [DateTime]::UtcNow.ToString('o')
                game_pid = 0
                game_started = ''
            }
            # The record names the holder before any subprocess runs: `git rev-parse`
            # costs tens of milliseconds and a contender inside that window would
            # otherwise be refused anonymously (T-85). HEAD is enriched afterwards.
            Write-AcceptanceLockRecord $stream $record
            $head = ''
            if ($RepoRoot) {
                $saved = $ErrorActionPreference
                $ErrorActionPreference = 'Continue'
                try { $head = (& git -C $RepoRoot rev-parse --short HEAD 2>$null | Out-String).Trim() } catch { $head = '' }
                finally { $ErrorActionPreference = $saved }
            }
            if ($head) {
                $record.head = $head
                Write-AcceptanceLockRecord $stream $record
            }
            return @{ Stream = $stream; Record = $record; Path = $Path; Token = $token; Purpose = $Purpose }
        }
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { continue }
        $holder = Read-AcceptanceLockRecord $Path
        if ($holder -eq $null -or -not $holder.pid) {
            # A record that cannot be read is never deleted blind: that would let a
            # second run start on top of a live holder that merely could not share.
            # An empty or truncated file left by a killed run is different -- nobody
            # holds it, so probe exclusive access and reclaim instead of wedging
            # every later run on a file no process owns.
            $free = $false
            try {
                $probe = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
                $probe.Dispose()
                $free = $true
            } catch {
                $free = $false
            }
            if (-not $free) {
                # The holder may be between CreateNew and writing its record.
                # Wait briefly for that record so the refusal names a PID, then
                # fall back to the handle-owner list for a truly unreadable file.
                $late = Wait-AcceptanceLockRecord $Path
                if ($null -ne $late) { continue }
                $owners = Get-AcceptanceLockOwnerPids $Path
                $who = if ($owners.Count -gt 0) { 'PID ' + (($owners | Sort-Object -Unique) -join ', ') } else { 'an unnamed process' }
                throw ("CONCURRENT_RUN: lock {0} is held by {1} for {2} and its holder record is unreadable. Wait for that run to finish; no build/ directory was touched." -f $Path, $who, $Scope)
            }
            Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $Path -PathType Leaf) { continue }
            continue
        }
        $state = Get-AcceptanceLockHolderState $holder
        if ($state -ne 'dead') {
            $game = if ($holder.PSObject.Properties.Name -contains 'game_pid' -and [int]$holder.game_pid -gt 0) { ' (game PID {0})' -f $holder.game_pid } else { '' }
            $why = if ($state -eq 'unknown') { 'and its owner cannot be inspected, so it is treated as live' } else { "for $Scope" }
            throw ("CONCURRENT_RUN: acceptance run PID {0}{1} owns {2} {3} (HEAD {4}, acquired {5}). Wait for it to finish; no build/ directory was touched." -f $holder.pid, $game, $Scope, $why, $holder.head, $holder.acquiredUtc)
        }
        $removed = $false
        try { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop; $removed = $true } catch { $removed = $false }
        if (-not $removed) {
            # The file was re-created and is held between our read and this delete.
            # Re-read instead of guessing: name the new holder if it has a record,
            # otherwise fail closed with the raw fact.
            $rival = Wait-AcceptanceLockRecord $Path
            if ($null -ne $rival -and $rival.pid -and (Get-AcceptanceLockHolderState $rival) -ne 'dead') {
                throw ("CONCURRENT_RUN: acceptance run PID {0} owns {1} (HEAD {2}, acquired {3}) and was re-created during stale reclamation. Wait for it to finish; no build/ directory was touched." -f $rival.pid, $Scope, $rival.head, $rival.acquiredUtc)
            }
            if ($null -ne $rival -and $rival.pid) { continue }
            $owners = Get-AcceptanceLockOwnerPids $Path
            if ($owners.Count -gt 0) {
                $who = (($owners | Sort-Object -Unique) -join ', ')
                throw "CONCURRENT_RUN: lock $Path was re-created during stale reclamation and is held by PID $who without a readable record. Wait for it to finish; no build/ directory was touched."
            }
            throw "CONCURRENT_RUN: lock $Path could not be reclaimed; another process holds it without a readable record."
        }
    }
    throw "CONCURRENT_RUN: could not acquire $Path after reclaiming a stale lock."
}

function Exit-AcceptanceLock($Lock) {
    if ($null -eq $Lock) { return }
    $token = [string]$Lock.Token
    try { $Lock.Stream.Dispose() } catch {}
    $current = Read-AcceptanceLockRecord $Lock.Path
    if ($null -eq $current) { return }
    $currentToken = if ($current.PSObject.Properties.Name -contains 'token') { [string]$current.token } else { '' }
    # Unique ownership identity, not PID alone: a recycled PID or a replaced file
    # must not let this process delete somebody else's live lock.
    if ($token -and $currentToken -eq $token) {
        Remove-Item -LiteralPath $Lock.Path -Force -ErrorAction SilentlyContinue
    }
}

$script:BzmagGameSlotEnvName = 'BZMAG_GAME_SLOT_OWNER'

# Publish the just-launched game into the slot record. A delegated launcher
# (Start-Playtest under an acceptance run) writes into the ancestor's file, so a
# parent crash still leaves the live game protecting the slot.
function Set-BzmagGameSlotGame($Slot, [int] $GamePid, [string] $GameStartedUtc) {
    if ($null -eq $Slot -or $GamePid -le 0) { return }
    $stream = $null
    try {
        $stream = [IO.File]::Open($Slot.Path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite)
        $sr = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8, $true, 1024, $true)
        $text = $sr.ReadToEnd()
        $sr.Dispose()
        if (-not $text.Trim()) { return }
        $record = $text | ConvertFrom-Json
        if ([string]$record.token -ne [string]$Slot.Token) { return }
        $record | Add-Member -NotePropertyName game_pid -NotePropertyValue $GamePid -Force
        $record | Add-Member -NotePropertyName game_started -NotePropertyValue ([string]$GameStartedUtc) -Force
        $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
        $stream.SetLength(0)
        $stream.Position = 0
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush()
    } catch {
        Write-Warning "Could not record the launched game in the BZCC slot: $($_.Exception.Message)"
    } finally {
        if ($stream) { $stream.Dispose() }
    }
}

# One game at a time machine-wide, whichever route launches it (acceptance,
# standalone Playtest, TileTexture witness). A nested launcher inherits the
# ancestor's delegation through the environment; the delegation is trusted only
# while the named lock record still exists, carries the same token and belongs
# to a live process, so a stale variable in an orphaned shell cannot launch a
# second game (T-88).
function Enter-BzmagGameSlot([string] $RepoRoot = '', [string] $Purpose = 'game', [string] $PathOverride = '') {
    $path = if ($PathOverride) { $PathOverride } else { Get-AcceptanceSlotLockPath }
    $raw = [Environment]::GetEnvironmentVariable($script:BzmagGameSlotEnvName)
    if ($raw) {
        $delegation = $null
        try { $delegation = $raw | ConvertFrom-Json -ErrorAction Stop } catch { $delegation = $null }
        if ($null -eq $delegation -or -not $delegation.pid -or -not $delegation.token) {
            throw 'CONCURRENT_RUN: the inherited game-slot delegation is unreadable; refusing to launch a second Battlezone (fail-closed).'
        }
        if ([string]$delegation.path -ne $path) {
            throw "CONCURRENT_RUN: the inherited game-slot delegation names $($delegation.path), not $path; refusing to launch."
        }
        $record = Read-AcceptanceLockRecord $path
        $backed = $null -ne $record -and
            ($record.PSObject.Properties.Name -contains 'pid') -and [int]$record.pid -eq [int]$delegation.pid -and
            ($record.PSObject.Properties.Name -contains 'token') -and [string]$record.token -eq [string]$delegation.token -and
            (Get-BzmagProcessState ([int]$record.pid) ([string]$record.processStartedUtc)) -eq 'live'
        if (-not $backed) {
            throw "CONCURRENT_RUN: the inherited game-slot delegation (PID $($delegation.pid)) is not backed by a live lock record; refusing to launch a second Battlezone (fail-closed)."
        }
        return @{ Delegated = $true; Path = $path; Token = [string]$record.token; Lock = $null }
    }
    $lock = Enter-AcceptanceLock $path $RepoRoot 'the BZCC game slot' $Purpose
    $payload = [ordered]@{
        path = $path
        pid = [int]$lock.Record.pid
        processStartedUtc = [string]$lock.Record.processStartedUtc
        token = [string]$lock.Token
    }
    [Environment]::SetEnvironmentVariable($script:BzmagGameSlotEnvName, ($payload | ConvertTo-Json -Compress))
    return @{ Delegated = $false; Path = $path; Token = [string]$lock.Token; Lock = $lock }
}

# KeepGameRecord is the launcher-exits-first case: the handle is dropped but the
# record stays on disk naming the live game, so a contender is refused by name
# and reclaims only after that game exits.
function Exit-BzmagGameSlot($Slot, [switch] $KeepGameRecord) {
    if ($null -eq $Slot) { return }
    if ($Slot.Delegated) {
        # The inherited variable belongs to the ancestor and to any later nested
        # launch in this same process; a delegated child never clears it (T-88).
        return
    }
    [Environment]::SetEnvironmentVariable($script:BzmagGameSlotEnvName, $null)
    if ($KeepGameRecord) {
        try { $Slot.Lock.Stream.Dispose() } catch {}
        $Slot.Lock.Stream = $null
        return
    }
    Exit-AcceptanceLock $Slot.Lock
}

# The pair the runner needs: the checkout lock always, the game slot only for a
# game-capable level. A slot refusal must not leave the checkout lock behind with
# nobody owning the failed attempt, so that half is released here (T-86).
function Enter-AcceptanceLocks([string] $Repo, [bool] $WithGameSlot, [string] $CheckoutPath = '', [string] $SlotPath = '') {
    if (-not $CheckoutPath) { $CheckoutPath = Get-AcceptanceLockPath $Repo }
    $checkout = Enter-AcceptanceLock $CheckoutPath $Repo
    # Destructive tools run by this run pass through this token and may proceed;
    # a sibling session's Clean-Build sees a live owner without the token and
    # refuses (T-88).
    [Environment]::SetEnvironmentVariable('BZMAG_CHECKOUT_LOCK_TOKEN', [string]$checkout.Token)
    if (-not $WithGameSlot) { return @{ Checkout = $checkout; Slot = $null } }
    try {
        $slot = Enter-BzmagGameSlot $Repo 'acceptance' $SlotPath
    } catch {
        [Environment]::SetEnvironmentVariable('BZMAG_CHECKOUT_LOCK_TOKEN', $null)
        Exit-AcceptanceLock $checkout
        throw
    }
    return @{ Checkout = $checkout; Slot = $slot }
}

function Exit-AcceptanceLocks($Locks) {
    if ($Locks -eq $null) { return }
    Exit-BzmagGameSlot $Locks.Slot
    Exit-AcceptanceLock $Locks.Checkout
    [Environment]::SetEnvironmentVariable('BZMAG_CHECKOUT_LOCK_TOKEN', $null)
}

# Tokens an owning run hands to its own child tools. A destructive command from
# a sibling session has no matching token and must refuse.
function Get-BzmagInheritedLockTokens {
    $tokens = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $checkoutToken = [Environment]::GetEnvironmentVariable('BZMAG_CHECKOUT_LOCK_TOKEN')
    if ($checkoutToken) { [void]$tokens.Add($checkoutToken) }
    $slotRaw = [Environment]::GetEnvironmentVariable($script:BzmagGameSlotEnvName)
    if ($slotRaw) {
        try {
            $slot = $slotRaw | ConvertFrom-Json -ErrorAction Stop
            if ($slot.token) { [void]$tokens.Add([string]$slot.token) }
        } catch {}
    }
    return ,$tokens
}

# Every destructive generated-artifact operation calls this before deleting: a
# live acceptance run or game slot owned by somebody else (another session,
# another account) means the artifacts may be in use (T-88).
function Assert-BzmagNoForeignOwner([string] $RepoRoot) {
    $tokens = Get-BzmagInheritedLockTokens
    $probes = @(
        @{ Path = (Get-AcceptanceLockPath $RepoRoot); Kind = 'acceptance run' },
        @{ Path = (Get-AcceptanceSlotLockPath); Kind = 'BZCC game slot' }
    )
    foreach ($probe in $probes) {
        $record = Read-AcceptanceLockRecord $probe.Path
        if ($null -eq $record -or -not $record.pid) { continue }
        $token = if ($record.PSObject.Properties.Name -contains 'token') { [string]$record.token } else { '' }
        if ($token -and $tokens.Contains($token)) { continue }
        if ((Get-AcceptanceLockHolderState $record) -eq 'dead') { continue }
        throw ("CONCURRENT_RUN: {0} PID {1} owns {2}; refusing to clean generated artifacts. Wait for that run to finish." -f $probe.Kind, $record.pid, $probe.Path)
    }
}
