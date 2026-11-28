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

function Get-CheckoutKey([string] $RepoRoot) {
    if (-not $RepoRoot) { return 'default' }
    $normalized = ($RepoRoot.TrimEnd('\', '/').ToLowerInvariant()).Replace('/', '\')
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($normalized))
        return ([BitConverter]::ToString($bytes, 0, 8)).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Get-AcceptanceLockPath([string] $RepoRoot = '') {
    return (Join-Path ([IO.Path]::GetTempPath()) ('bzmag-acceptance-' + (Get-CheckoutKey $RepoRoot) + '.lock'))
}

# The machine-wide game slot: one battlezone2.exe at a time, whichever checkout
# launches it.
function Get-AcceptanceSlotLockPath {
    return (Join-Path ([IO.Path]::GetTempPath()) 'bzmag-acceptance-game-slot.lock')
}

# Which processes hold an open handle on this file. Restart Manager is the only
# supported API for that; without it a live holder that has not written its
# record yet could only be refused anonymously, which is the gap T-85 closes.
if (-not ('BzLockOwner' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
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
}
"@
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

function Write-AcceptanceLockRecord($Stream, $Record) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Record | ConvertTo-Json -Compress))
    $Stream.SetLength(0)
    $Stream.Position = 0
    $Stream.Write($bytes, 0, $bytes.Length)
    $Stream.Flush()
}

function Enter-AcceptanceLock([string] $Path, [string] $RepoRoot = '', [string] $Scope = 'this checkout') {
    for ($attempt = 0; $attempt -lt 2; $attempt++) {
        $stream = $null
        try {
            $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
        } catch {
            $stream = $null
        }
        if ($stream -ne $null) {
            $self = Get-Process -Id $PID
            $record = [ordered]@{
                pid = $PID
                processStartedUtc = $self.StartTime.ToUniversalTime().ToString('o')
                head = ''
                acquiredUtc = [DateTime]::UtcNow.ToString('o')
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
            return @{ Stream = $stream; Record = $record; Path = $Path }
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
                $owners = Get-AcceptanceLockOwnerPids $Path
                $who = if ($owners.Count -gt 0) { 'PID ' + (($owners | Sort-Object -Unique) -join ', ') } else { 'an unnamed process' }
                throw ("CONCURRENT_RUN: lock {0} is held by {1} for {2} and its holder record is unreadable. Wait for that run to finish; no build/ directory was touched." -f $Path, $who, $Scope)
            }
            Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $Path -PathType Leaf) {
                throw "CONCURRENT_RUN: lock $Path could not be reclaimed; another process still holds it."
            }
            continue
        }
        $holderAlive = $false
        try {
            $proc = Get-Process -Id ([int]$holder.pid) -ErrorAction Stop
            $started = [DateTime]::Parse([string]$holder.processStartedUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
            $holderAlive = [Math]::Abs(($proc.StartTime.ToUniversalTime() - $started).TotalSeconds) -lt 2
        } catch {
            $holderAlive = $false
        }
        if ($holderAlive) {
            throw ("CONCURRENT_RUN: acceptance run PID {0} owns {1} (HEAD {2}, acquired {3}). Wait for it to finish; no build/ directory was touched." -f $holder.pid, $Scope, $holder.head, $holder.acquiredUtc)
        }
        $removed = $false
        try { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop; $removed = $true } catch { $removed = $false }
        if (-not $removed) {
            throw "CONCURRENT_RUN: lock $Path could not be reclaimed; another process still holds it."
        }
    }
    throw "CONCURRENT_RUN: could not acquire $Path after reclaiming a stale lock."
}

function Exit-AcceptanceLock($Lock) {
    if ($Lock -eq $null) { return }
    try { $Lock.Stream.Dispose() } catch {}
    $current = Read-AcceptanceLockRecord $Lock.Path
    if ($current -ne $null -and [int]$current.pid -eq $PID) {
        Remove-Item -LiteralPath $Lock.Path -Force -ErrorAction SilentlyContinue
    }
}

# The pair the runner needs: the checkout lock always, the game slot only for a
# game-capable level. A slot refusal must not leave the checkout lock behind with
# nobody owning the failed attempt, so that half is released here (T-86).
function Enter-AcceptanceLocks([string] $Repo, [bool] $WithGameSlot, [string] $CheckoutPath = '', [string] $SlotPath = '') {
    if (-not $CheckoutPath) { $CheckoutPath = Get-AcceptanceLockPath $Repo }
    if (-not $SlotPath) { $SlotPath = Get-AcceptanceSlotLockPath }
    $checkout = Enter-AcceptanceLock $CheckoutPath $Repo
    if (-not $WithGameSlot) { return @{ Checkout = $checkout; Slot = $null } }
    try {
        $slot = Enter-AcceptanceLock $SlotPath $Repo 'the BZCC game slot'
    } catch {
        Exit-AcceptanceLock $checkout
        throw
    }
    return @{ Checkout = $checkout; Slot = $slot }
}

function Exit-AcceptanceLocks($Locks) {
    if ($Locks -eq $null) { return }
    Exit-AcceptanceLock $Locks.Slot
    Exit-AcceptanceLock $Locks.Checkout
}
