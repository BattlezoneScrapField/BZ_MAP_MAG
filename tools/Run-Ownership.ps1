function Write-BzmagJsonFile([string] $Path, $Value) {
    $destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $temporary = $destination + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($temporary, (ConvertTo-Json -InputObject $Value -Depth 5 -Compress))
        for ($attempt = 0; $attempt -lt 5; $attempt++) {
            try {
                if ([IO.File]::Exists($destination)) {
                    [IO.File]::Replace($temporary, $destination, [NullString]::Value)
                } else {
                    [IO.File]::Move($temporary, $destination)
                }
                return
            } catch [IO.IOException] {
                if ($attempt -eq 4) { throw }
                Start-Sleep -Milliseconds 15
            }
        }
    } finally {
        if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
    }
}

function Write-BzmagRunRecord($Record) {
    Write-BzmagJsonFile (Join-Path $Record.run '.bzmag-run.json') $Record
}

function Get-BzmagFileSha256([string] $Path) {
    $stream = [IO.File]::OpenRead($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path))
    $digest = [Security.Cryptography.SHA256]::Create()
    try {
        return [BitConverter]::ToString($digest.ComputeHash($stream)).Replace('-', '')
    } finally {
        $digest.Dispose()
        $stream.Dispose()
    }
}

function New-BzmagRunRecord([string] $Workspace, [string] $Run, $Process) {
    $record = [pscustomobject]@{
        schema = 1
        workspace = (Resolve-Path -LiteralPath $Workspace).Path
        run = (Resolve-Path -LiteralPath $Run).Path
        token = Split-Path -Leaf $Run
        process_id = 0
        started = ''
        executable = ''
        verdict = 'UNKNOWN'
        log_sha256 = ''
    }
    try {
        if ($Process -is [Diagnostics.Process] -and -not $Process.HasExited) {
            $record.started = $Process.StartTime.ToFileTimeUtc().ToString()
            $record.executable = $Process.Path
            $record.process_id = $Process.Id
        }
    } catch [InvalidOperationException] {
        # A fast child may exit before its identity is read.
    }
    Write-BzmagRunRecord $record
    return $record
}

function Complete-BzmagRunRecord($Record, [string] $Log, [bool] $Ok) {
    $Record.verdict = if ($Ok) { 'PASS' } else { 'FAIL' }
    if (-not [string]::IsNullOrWhiteSpace($Log) -and (Test-Path -LiteralPath $Log -PathType Leaf)) {
        $Record.log_sha256 = Get-BzmagFileSha256 $Log
    }
    Write-BzmagRunRecord $Record
}

function Read-BzmagRunRecord([IO.DirectoryInfo] $Directory, [string] $Workspace) {
    if ($Directory.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
    $marker = Get-Item -LiteralPath (Join-Path $Directory.FullName '.bzmag-run.json') -Force -ErrorAction SilentlyContinue
    if (-not $marker -or $marker.PSIsContainer -or $marker.Length -gt 8192 -or
        ($marker.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return }
    try {
        $record = Get-Content -LiteralPath $marker.FullName -Raw | ConvertFrom-Json -ErrorAction Stop
    } catch { return }
    if ($record -is [pscustomobject] -and $record.schema -eq 1 -and $record.workspace -eq $Workspace -and
        $record.run -eq $Directory.FullName -and $record.token -eq $Directory.Name) {
        return $record
    }
}

# A structured evidence receipt is first-party proof written by the tool that
# produced the run. It is bound in two directions: `ownership.record_sha256` must
# equal the bytes of the `.bzmag-run.json` that proves ownership, and
# `retained_evidence['godot.log']` must equal the actual log SHA-256 and the hash
# stored in that record. A receipt copied into another folder, edited by hand or
# left behind after its log changed therefore never authorizes a deletion, and a
# receipt is never inferred from a directory name.
$script:BzmagEvidenceReceiptName = 'bzmag.evidence-receipt.json'
$script:BzmagEvidenceResults = @('PASS', 'PASS_PARTIAL', 'NOT_READY', 'BLOCKED', 'FAIL')

function Write-BzmagEvidenceReceipt([string] $Workspace, $Record, [string] $Log, [string] $Result = '') {
    if (-not $Record -or -not $Log -or -not $Workspace) { return $null }
    $result = if ($Result) { $Result } else { [string]$Record.verdict }
    if ($result -notin $script:BzmagEvidenceResults) { return $null }
    if (-not ([string]$Record.workspace -eq $Workspace)) { return $null }
    $directory = Get-Item -LiteralPath ([string]$Record.run) -Force -ErrorAction SilentlyContinue
    if (-not $directory -or -not $directory.PSIsContainer -or
        ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $null }
    if (-not ([string]$Record.run -eq $directory.FullName) -or $directory.Name -ne [string]$Record.token) { return $null }
    if (-not (Test-Path -LiteralPath $Log -PathType Leaf)) { return $null }
    $logHash = Get-BzmagFileSha256 $Log
    if ($logHash -ne [string]$Record.log_sha256) { return $null }
    $marker = Join-Path $directory.FullName '.bzmag-run.json'
    if (-not (Test-Path -LiteralPath $marker -PathType Leaf)) { return $null }
    $receipt = [ordered]@{
        schema = 'bzmag.evidence-receipt/1'
        workspace = [string]$Record.workspace
        run = $directory.FullName
        token = $directory.Name
        created_utc = [DateTime]::UtcNow.ToString('o')
        ownership = [ordered]@{
            record = 'bzmag-run-record/1'
            record_sha256 = (Get-BzmagFileSha256 $marker).ToLowerInvariant()
            token = $directory.Name
            verdict = [string]$Record.verdict
        }
        result = $result
        retained_evidence = [ordered]@{ 'godot.log' = $logHash.ToLowerInvariant() }
    }
    Write-BzmagJsonFile (Join-Path $directory.FullName $script:BzmagEvidenceReceiptName) $receipt
    return $receipt
}

# 'absent', 'invalid' or 'valid'. `invalid` is a refusal, never a fall back to
# Markdown: a receipt that is present but does not match this exact folder, its
# ownership record and its log is treated as tampering and the run is kept.
function Get-BzmagEvidenceReceiptState([IO.DirectoryInfo] $Directory, $Record, [string] $Workspace, [string] $ActualLogHash) {
    $invalid = @{ State = 'invalid'; Reason = 'the receipt does not match this run' }
    $marker = Get-Item -LiteralPath (Join-Path $Directory.FullName $script:BzmagEvidenceReceiptName) -Force -ErrorAction SilentlyContinue
    if (-not $marker) { return @{ State = 'absent'; Reason = 'no receipt' } }
    if ($marker.PSIsContainer -or $marker.Length -gt 16384 -or
        ($marker.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $invalid }
    try { $receipt = Get-Content -LiteralPath $marker.FullName -Raw | ConvertFrom-Json -ErrorAction Stop } catch { return $invalid }
    if (-not ($receipt -is [pscustomobject])) { return $invalid }
    if ([string]$receipt.schema -ne 'bzmag.evidence-receipt/1') { return $invalid }
    if (-not ([string]$receipt.workspace -eq $Workspace)) { return $invalid }
    if (-not ([string]$receipt.run -eq $Directory.FullName)) { return $invalid }
    if (-not ([string]$receipt.token -eq $Directory.Name)) { return $invalid }
    if ([string]$receipt.ownership.record -ne 'bzmag-run-record/1') { return $invalid }
    if (-not ([string]$receipt.ownership.token -eq $Directory.Name)) { return $invalid }
    if ([string]$receipt.ownership.verdict -ne [string]$Record.verdict) { return $invalid }
    if ([string]$receipt.result -notin $script:BzmagEvidenceResults) { return $invalid }
    $recordHash = Get-BzmagFileSha256 (Join-Path $Directory.FullName '.bzmag-run.json')
    if (-not ([string]$receipt.ownership.record_sha256 -eq $recordHash)) { return $invalid }
    $retained = $null
    if ($receipt.retained_evidence) { $retained = $receipt.retained_evidence.PSObject.Properties['godot.log'] }
    if (-not $retained) { return $invalid }
    $claimed = [string]$retained.Value
    if ($claimed -notmatch '(?i)^[0-9a-f]{64}$') { return $invalid }
    if (-not ($claimed -eq $ActualLogHash) -or -not ($claimed -eq [string]$Record.log_sha256)) { return $invalid }
    return @{ State = 'valid'; Reason = 'the receipt matches the run record and godot.log' }
}

function Test-BzmagPathReference([string] $Value, [string] $Run) {
    if (-not $Value) { return $false }
    $path = [regex]::Escape($Run.Replace('/', '\').TrimEnd('\'))
    return $Value.Replace('/', '\') -match "(?i)$path(?:\\|""|'|\s|$)"
}

function Test-BzmagProcessAlive([int] $ProcessId, [string] $ExpectedStartFileTimeUtc = '') {
    if ($ProcessId -le 0) { return $false }
    try {
        $proc = [Diagnostics.Process]::GetProcessById($ProcessId)
    } catch [ArgumentException] {
        return $false
    } catch {
        # Inability to inspect a process (e.g. cross-user/elevation) is NEVER proof that it is dead.
        return $true
    }
    try {
        if ($proc.HasExited) { return $false }
        if ($ExpectedStartFileTimeUtc) {
            $actualStart = $proc.StartTime.ToFileTimeUtc().ToString()
            return ($actualStart -eq $ExpectedStartFileTimeUtc)
        }
        return $true
    } catch {
        return $true
    } finally {
        $proc.Dispose()
    }
}

function Acquire-BzmagPlaytestLock([string] $ProfileDir, [string] $ProfileName, [string] $Workspace, [string] $RunDir) {
    $null = [IO.Directory]::CreateDirectory($ProfileDir)
    $lockPath = Join-Path $ProfileDir '.bzmag-playtest.lock'
    $stream = $null
    try {
        $stream = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Read)
    } catch [IO.IOException] {
        $ownerDetail = ''
        try {
            $raw = [IO.File]::ReadAllText($lockPath, [Text.Encoding]::UTF8)
            if ($raw) {
                $info = $raw | ConvertFrom-Json -ErrorAction Stop
                $ownerDetail = " (launcher PID=$($info.launcher_pid), game PID=$($info.game_pid), run=$($info.token))"
            }
        } catch {}
        throw "Another BZ_MAP_MAG Playtest session is already active on shared profile '$ProfileName'$ownerDetail. Close it before launching another Playtest."
    }
    try {
        $sr = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8, $true, 1024, $true)
        $existingText = $sr.ReadToEnd()
        $sr.Dispose()
        if (-not [string]::IsNullOrWhiteSpace($existingText)) {
            $prev = $null
            try { $prev = $existingText | ConvertFrom-Json -ErrorAction Stop } catch {}
            if ($prev -is [pscustomobject]) {
                $prevGamePid = if ($prev.PSObject.Properties.Name -contains 'game_pid') { [int]$prev.game_pid } else { 0 }
                $prevGameStart = if ($prev.PSObject.Properties.Name -contains 'game_started') { [string]$prev.game_started } else { '' }
                if ($prevGamePid -gt 0 -and (Test-BzmagProcessAlive $prevGamePid $prevGameStart)) {
                    $stream.Dispose()
                    throw "Another BZ_MAP_MAG Playtest session is already active on shared profile '$ProfileName' (game PID=$prevGamePid, run=$($prev.token)). Close it before launching another Playtest."
                }
            }
        }
        $payload = [ordered]@{
            schema = 1
            profile = $ProfileName
            workspace = $Workspace
            run = $RunDir
            token = Split-Path -Leaf $RunDir
            launcher_pid = $PID
            game_pid = 0
            game_started = ''
            acquired_utc = [DateTime]::UtcNow.ToString('o')
        }
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $payload -Compress))
        $stream.SetLength(0)
        $stream.Position = 0
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush()
        return [pscustomobject]@{
            Stream = $stream
            Path = $lockPath
            ProfileName = $ProfileName
            Workspace = $Workspace
            RunDir = $RunDir
        }
    } catch {
        if ($stream) { $stream.Dispose() }
        throw
    }
}

function Update-BzmagPlaytestLock($LockHandle, [int] $GamePid, [string] $GameStartedUtc) {
    if (-not $LockHandle -or -not $LockHandle.Stream) { return }
    $payload = [ordered]@{
        schema = 1
        profile = $LockHandle.ProfileName
        workspace = $LockHandle.Workspace
        run = $LockHandle.RunDir
        token = Split-Path -Leaf $LockHandle.RunDir
        launcher_pid = $PID
        game_pid = $GamePid
        game_started = $GameStartedUtc
        acquired_utc = [DateTime]::UtcNow.ToString('o')
    }
    $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $payload -Compress))
    $LockHandle.Stream.SetLength(0)
    $LockHandle.Stream.Position = 0
    $LockHandle.Stream.Write($bytes, 0, $bytes.Length)
    $LockHandle.Stream.Flush()
}

function Release-BzmagPlaytestLock($LockHandle, [bool] $ClearFile = $true) {
    if (-not $LockHandle) { return }
    if ($LockHandle.Stream) {
        try {
            if ($ClearFile) {
                $LockHandle.Stream.SetLength(0)
                $LockHandle.Stream.Flush()
            }
        } catch {}
        try { $LockHandle.Stream.Dispose() } catch {}
        $LockHandle.Stream = $null
    }
    if ($ClearFile -and $LockHandle.Path -and (Test-Path -LiteralPath $LockHandle.Path -PathType Leaf)) {
        try { [IO.File]::Delete($LockHandle.Path) } catch {}
    }
}

function Remove-BzmagOwnedPlaytestRun([string] $RunDir, [string] $Workspace) {
    if (-not $RunDir -or -not $Workspace) { return }
    $dir = Get-Item -LiteralPath $RunDir -Force -ErrorAction SilentlyContinue
    if (-not $dir -or -not $dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return }
    if ($dir.Name -notmatch '^BZMAG-[a-f0-9]{32}$') { return }
    $resolvedWs = (Resolve-Path -LiteralPath $Workspace).Path
    $record = Read-BzmagRunRecord $dir $resolvedWs
    if (-not $record) {
        Write-Warning "Skipping $($dir.Name): missing or mismatched .bzmag-run.json ownership record."
        return
    }
    if ($record.process_id -gt 0 -and (Test-BzmagProcessAlive ([int]$record.process_id) ([string]$record.started))) {
        return
    }
    $disposableFiles = @('playtest.json', '.bzmag-run.json')
    $disposableDirs = @('game', 'migration')
    foreach ($subName in $disposableDirs) {
        $subPath = Join-Path $dir.FullName $subName
        $subItem = Get-Item -LiteralPath $subPath -Force -ErrorAction SilentlyContinue
        if (-not $subItem -or -not $subItem.PSIsContainer -or ($subItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        $stack = [System.Collections.Generic.Stack[string]]::new()
        $stack.Push($subItem.FullName)
        $links = [System.Collections.Generic.List[IO.FileSystemInfo]]::new()
        while ($stack.Count -gt 0) {
            foreach ($entry in Get-ChildItem -LiteralPath $stack.Pop() -Force -ErrorAction SilentlyContinue) {
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                    $links.Add($entry)
                } elseif ($entry.PSIsContainer) {
                    $stack.Push($entry.FullName)
                }
            }
        }
        foreach ($link in $links) {
            if ($link.PSIsContainer) { [IO.Directory]::Delete($link.FullName, $false) }
            else { [IO.File]::Delete($link.FullName) }
        }
        $verify = [System.Collections.Generic.Stack[string]]::new()
        $verify.Push($subItem.FullName)
        $hasRemainingLink = $false
        while ($verify.Count -gt 0 -and -not $hasRemainingLink) {
            foreach ($entry in Get-ChildItem -LiteralPath $verify.Pop() -Force -ErrorAction SilentlyContinue) {
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { $hasRemainingLink = $true; break }
                if ($entry.PSIsContainer) { $verify.Push($entry.FullName) }
            }
        }
        if (-not $hasRemainingLink) {
            Remove-Item -LiteralPath $subItem.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    $unknownCount = 0
    foreach ($entry in Get-ChildItem -LiteralPath $dir.FullName -Force -ErrorAction SilentlyContinue) {
        if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            $unknownCount++
            continue
        }
        if (-not $entry.PSIsContainer -and ($entry.Name.ToLowerInvariant() -in $disposableFiles)) {
            [IO.File]::Delete($entry.FullName)
        } else {
            $unknownCount++
        }
    }
    if ($unknownCount -eq 0 -and @(Get-ChildItem -LiteralPath $dir.FullName -Force -ErrorAction SilentlyContinue).Count -eq 0) {
        [IO.Directory]::Delete($dir.FullName, $false)
    } else {
        Write-Warning "Preserved $($dir.Name): contains $unknownCount unknown or non-disposable item(s)."
    }
}

function Clear-BzmagStalePlaytestRuns([string] $RepoRoot, [switch] $IgnoreLiveGameCheck) {
    $buildDir = Join-Path $RepoRoot 'build'
    if (-not (Test-Path -LiteralPath $buildDir -PathType Container)) { return }
    if (-not $IgnoreLiveGameCheck -and (Get-Process -Name 'battlezone2' -ErrorAction SilentlyContinue)) { return }
    $resolvedRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
    $stale = @(Get-ChildItem -LiteralPath $buildDir -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object {
            -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
            $_.Name -match '^BZMAG-[a-f0-9]{32}$'
        })
    if ($stale.Count -eq 0) { return }
    $allProcs = @(Microsoft.PowerShell.Management\Get-Process -ErrorAction SilentlyContinue)
    $livePaths = [System.Collections.Generic.List[string]]::new()
    foreach ($p in $allProcs) {
        try { if ($p.Path) { $livePaths.Add($p.Path) } } catch {}
    }
    foreach ($folder in $stale) {
        $record = Read-BzmagRunRecord $folder $resolvedRoot
        if (-not $record) { continue }
        if ($record.process_id -gt 0 -and (Test-BzmagProcessAlive ([int]$record.process_id) ([string]$record.started))) {
            continue
        }
        $prefix = $folder.FullName + [IO.Path]::DirectorySeparatorChar
        if (@($livePaths | Where-Object { $_.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) {
            continue
        }
        Remove-BzmagOwnedPlaytestRun $folder.FullName $resolvedRoot
    }
}
