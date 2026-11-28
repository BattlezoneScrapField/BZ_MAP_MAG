# One acceptance run owns a checkout at a time (T-84).
#
# Two agent sessions sharing one repository used to run this suite at the same
# time: the later run deleted the earlier run's staged scratch via
# `Clean-Build -Keep 0` and both fought over the single battlezone2.exe slot, so
# the result was FAIL and BLOCKED rows that were not product defects. The lock
# makes the second invocation refuse before it creates a run root or touches
# build/, and a record left by a dead or recycled process is reclaimed instead
# of wedging every later run.
#
# The holder keeps its stream open, so every reader here opens with an explicit
# ReadWrite/Delete share: .NET's ReadAllText asks for FileShare.Read, which a
# ReadWrite holder refuses, and that made the holder record unreadable.

function Get-AcceptanceLockPath {
    return (Join-Path ([IO.Path]::GetTempPath()) 'bzmag-acceptance.lock')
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

function Enter-AcceptanceLock([string] $Path, [string] $RepoRoot = '') {
    for ($attempt = 0; $attempt -lt 2; $attempt++) {
        $stream = $null
        try {
            $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
        } catch {
            $stream = $null
        }
        if ($stream -ne $null) {
            $self = Get-Process -Id $PID
            $head = ''
            if ($RepoRoot) { $head = (& git -C $RepoRoot rev-parse --short HEAD 2>$null | Out-String).Trim() }
            $record = [ordered]@{
                pid = $PID
                processStartedUtc = $self.StartTime.ToUniversalTime().ToString('o')
                head = $head
                acquiredUtc = [DateTime]::UtcNow.ToString('o')
            }
            $bytes = [Text.Encoding]::UTF8.GetBytes(($record | ConvertTo-Json -Compress))
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush()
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
                throw "CONCURRENT_RUN: lock $Path is held by another process and its holder record is unreadable. Wait for that run to finish."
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
            throw ("CONCURRENT_RUN: acceptance run PID {0} owns this checkout (HEAD {1}, acquired {2}). Wait for it to finish; no build/ directory was touched." -f $holder.pid, $holder.head, $holder.acquiredUtc)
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
