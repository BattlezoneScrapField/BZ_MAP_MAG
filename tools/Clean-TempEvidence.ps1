[CmdletBinding()]
param(
    [string] $TempRoot = [IO.Path]::GetTempPath(),
    [ValidateRange(0, 5)] [int] $Keep = 1,
    [switch] $Apply,
    [switch] $SelfTest
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Run-Ownership.ps1')
. (Join-Path $PSScriptRoot 'Acceptance-Lock.ps1')
$toolRoot = $PSScriptRoot
$workspace = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path

# --- Evidence recognition -------------------------------------------------
#
# A run may be pruned only when something records the run name together with the
# exact SHA-256 of its godot.log. Two sources count:
#
#   1. a `bzmag.evidence-receipt/1` receipt inside the run folder, bound to the
#      ownership record by its hash (see Run-Ownership.ps1), or
#   2. a citation in docs/EVIDENCE.md.
#
# The citation is parsed into evidence RECORDS instead of physical lines, because
# real entries wrap: a paragraph, one list item together with its nested
# sub-items and continuation lines, one table row, or one heading. Inside one
# record the hash must belong to this run name: the forward scan stops at the next
# run-name token, so `run-A ... hash-of-run-B` never credits run A even when both
# logs happen to be byte-identical. Nothing is credited across records, so a
# duplicate mention of the same name in another entry cannot vouch for this one.

$script:BzmagRunTokenPattern = '(?i)(?:bzmag-(?:terrain|layout|autosave|compat|objects|env|perf|accept)-[0-9a-f]{32}|bzm-[0-9a-f]{32}|[a-z0-9][a-z0-9_.-]*-probe\b)'

function Add-BzmagEvidenceRecord($State) {
    if ($State.Buffer.Count -gt 0) {
        $State.Entries.Add(($State.Buffer -join "`n"))
        $State.Buffer.Clear()
    }
    $State.BaseIndent = 0
    $State.IsList = $false
}

function Get-BzmagEvidenceEntries([string[]] $Lines) {
    $state = @{
        Entries = New-Object 'System.Collections.Generic.List[string]'
        Buffer = New-Object 'System.Collections.Generic.List[string]'
        BaseIndent = 0
        IsList = $false
        Fence = $null
    }
    if (-not $Lines) { return $state.Entries.ToArray() }
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        $line = ([string]$Lines[$index]).Replace("`t", '    ')
        while ($line -match '^\s{0,3}>') { $line = ($line -replace '^\s{0,3}>\s?', '') }
        if ($state.Fence) {
            if ($line -match ('^\s*' + [regex]::Escape($state.Fence) + '\s*$')) { $state.Fence = $null; continue }
            if ([string]::IsNullOrWhiteSpace($line)) { Add-BzmagEvidenceRecord $state; continue }
            # One line of a fenced block is one record: a code listing never
            # binds a name to a hash that belongs to a sibling line.
            $state.Buffer.Add($line.TrimEnd())
            Add-BzmagEvidenceRecord $state
            continue
        }
        if ($line -match '^\s{0,3}(?<fence>```+|~~~+)') {
            Add-BzmagEvidenceRecord $state
            $state.Fence = $Matches.fence
            continue
        }
        if ([string]::IsNullOrWhiteSpace($line)) {
            if ($state.IsList) {
                $nextText = $null
                $nextIndent = -1
                for ($next = $index + 1; $next -lt $Lines.Count; $next++) {
                    $candidate = ([string]$Lines[$next]).Replace("`t", '    ')
                    while ($candidate -match '^\s{0,3}>') { $candidate = ($candidate -replace '^\s{0,3}>\s?', '') }
                    if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
                    $nextText = $candidate
                    $nextIndent = if ($candidate -match '^(\s*)') { $Matches[1].Length } else { 0 }
                    break
                }
                # A loose list item continues after a blank line when its body is
                # still indented deeper than the item marker.
                if ($null -ne $nextText -and $nextIndent -gt $state.BaseIndent -and
                    $nextText -notmatch '^\s*#{1,6}(\s|$)' -and $nextText -notmatch '^\s*\|') {
                    continue
                }
            }
            Add-BzmagEvidenceRecord $state
            continue
        }
        if ($line -match '^\s*#{1,6}(\s|$)') {
            Add-BzmagEvidenceRecord $state
            $state.Buffer.Add($line.TrimEnd())
            Add-BzmagEvidenceRecord $state
            continue
        }
        if ($line -match '^\s{0,3}(?:(?:-\s*){3,}|(?:\*\s*){3,}|(?:_\s*){3,}|(?:=\s*){3,})$') {
            Add-BzmagEvidenceRecord $state
            continue
        }
        if ($line -match '^\s*\|') {
            Add-BzmagEvidenceRecord $state
            $state.Buffer.Add($line.TrimEnd())
            Add-BzmagEvidenceRecord $state
            continue
        }
        if ($line -match '^(?<indent>\s*)(?:[-*+]|\d{1,9}[.)])\s+\S') {
            $indent = $Matches.indent.Length
            if (-not ($state.IsList -and $indent -gt $state.BaseIndent)) {
                Add-BzmagEvidenceRecord $state
                $state.IsList = $true
                $state.BaseIndent = $indent
            }
            $state.Buffer.Add($line.TrimEnd())
            continue
        }
        $state.Buffer.Add($line.TrimEnd())
    }
    Add-BzmagEvidenceRecord $state
    return $state.Entries.ToArray()
}

function Test-BzmagEvidenceCites([string[]] $Entries, [string] $Name, [string] $Hash) {
    if (-not $Entries -or -not $Name -or $Hash -notmatch '(?i)^[0-9a-f]{64}$') { return $false }
    $namePattern = '(?i)(?<![0-9a-z])' + [regex]::Escape($Name) + '(?![0-9a-z])'
    $hashPattern = '(?i)(?<![0-9a-f])' + [regex]::Escape($Hash.ToLowerInvariant()) + '(?![0-9a-f])'
    foreach ($entry in $Entries) {
        foreach ($mention in [regex]::Matches($entry, $namePattern)) {
            # Forward: the hash must appear before the next run-name token. A hash
            # written for another run therefore never credits this one.
            $tail = $entry.Substring($mention.Index + $mention.Length)
            $boundary = [regex]::Match($tail, $script:BzmagRunTokenPattern)
            $window = if ($boundary.Success) { $tail.Substring(0, $boundary.Index) } else { $tail }
            if ($window -match $hashPattern) { return $true }
            # Backward, same physical line only (e.g. a `hash | name` table row):
            # stop at the previous run-name token on that line.
            $lineStart = 0
            if ($mention.Index -gt 0) {
                $previousBreak = $entry.LastIndexOf("`n", $mention.Index - 1)
                if ($previousBreak -ge 0) { $lineStart = $previousBreak + 1 }
            }
            $head = $entry.Substring($lineStart, $mention.Index - $lineStart)
            $headMentions = [regex]::Matches($head, $script:BzmagRunTokenPattern)
            if ($headMentions.Count -gt 0) {
                $last = $headMentions[$headMentions.Count - 1]
                $head = $head.Substring($last.Index + $last.Length)
            }
            if ($head -match $hashPattern) { return $true }
        }
    }
    return $false
}

# 'recorded', 'unrecorded', 'invalidreceipt' or 'incomplete'. Every branch keeps
# the existing rules: a completed PASS/FAIL ownership record, a regular local
# godot.log whose bytes hash to the recorded value, and evidence that binds this
# run name to that exact hash.
function Get-BzmagRecordedLogState($Entry, [string[]] $Entries, [string] $Workspace, [IO.FileInfo] $Log) {
    $hash = [string]$Entry.Record.log_sha256
    if ($hash -notmatch '(?i)^[0-9a-f]{64}$' -or $Entry.Record.verdict -notin 'PASS', 'FAIL') { return 'incomplete' }
    if (-not $Log -or $Log.PSIsContainer -or ($Log.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return 'incomplete' }
    $actual = Get-BzmagFileSha256 $Log.FullName
    if (-not ($actual -eq $hash)) { return 'incomplete' }
    $receipt = Get-BzmagEvidenceReceiptState $Entry.Folder $Entry.Record $Workspace $actual
    if ($receipt.State -eq 'invalid') { return 'invalidreceipt' }
    if ($receipt.State -eq 'valid') { return 'recorded' }
    if (Test-BzmagEvidenceCites $Entries $Entry.Folder.Name $hash) { return 'recorded' }
    return 'unrecorded'
}

# --- Self-test ------------------------------------------------------------

function Assert-BzmagSelfTest([string] $Name, [bool] $Ok, [string] $Detail, $Results) {
    $Results.Total++
    if ($Ok) {
        Write-Host "SELFTEST PASS $Name"
    } else {
        Write-Host "SELFTEST FAIL $Name -- $Detail"
        [void]$Results.Failures.Add($Name)
    }
}

function Get-BzmagSelfTestVerdict([string[]] $Output, [string] $Name) {
    if (@($Output | Where-Object { $_ -like "REMOVE $Name *" }).Count -gt 0) { return 'REMOVE' }
    if (@($Output | Where-Object { $_ -eq "REMOVED $Name" }).Count -gt 0) { return 'REMOVED' }
    $kept = @($Output | Where-Object { $_ -like "KEEP $Name (*" })
    if ($kept.Count -gt 0) { return 'KEEP' }
    return 'ABSENT'
}

function Invoke-BzmagSelfTestCleanup([string] $Tool, [string] $TempRoot, [switch] $Apply) {
    # Hashtable splatting binds by parameter name; an array would pass
    # '-TempRoot' as the first positional value instead.
    $arguments = @{ TempRoot = $TempRoot; Keep = 0 }
    if ($Apply) { $arguments['Apply'] = $true }
    return @(& $Tool @arguments 6>&1 | ForEach-Object { [string]$_ })
}

function Invoke-BzmagCleanTempSelfTest {
    $results = @{ Total = 0; Failures = (New-Object 'System.Collections.Generic.List[string]') }
    $failures = $results.Failures
    $root = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-clean-temp-selftest-' + [guid]::NewGuid().ToString('N'))
    try {
        $ws = [IO.Directory]::CreateDirectory((Join-Path $root 'ws')).FullName
        $tools = [IO.Directory]::CreateDirectory((Join-Path $ws 'tools')).FullName
        $docs = [IO.Directory]::CreateDirectory((Join-Path $ws 'docs')).FullName
        $stateDir = [IO.Directory]::CreateDirectory((Join-Path $ws '.saipen')).FullName
        foreach ($script in 'Clean-TempEvidence.ps1', 'Run-Ownership.ps1', 'Acceptance-Lock.ps1') {
            Copy-Item -LiteralPath (Join-Path $toolRoot $script) -Destination $tools
        }
        $tool = Join-Path $tools 'Clean-TempEvidence.ps1'
        $evidencePath = Join-Path $docs 'EVIDENCE.md'
        $statePath = Join-Path $stateDir 'STATE.md'

        $newRun = {
            param([string] $TempDir, [string] $Group, [int] $AgeMinutes, [switch] $Unmarked)
            $path = [IO.Directory]::CreateDirectory((Join-Path $TempDir ($Group + '-' + [guid]::NewGuid().ToString('N')))).FullName
            $log = Join-Path $path 'godot.log'
            [IO.File]::WriteAllText($log, ("selftest godot log for " + $path + "`n"))
            $run = [pscustomobject]@{ Name = (Split-Path -Leaf $path); Path = $path; Log = $log; Record = $null
                Hash = (Get-BzmagFileSha256 $log) }
            if (-not $Unmarked) {
                $run.Record = New-BzmagRunRecord $ws $path $null
                Complete-BzmagRunRecord $run.Record $log $true
            }
            [IO.Directory]::SetLastWriteTimeUtc($path, [DateTime]::UtcNow.AddMinutes(-$AgeMinutes))
            return $run
        }
        $setAge = {
            param([string] $Path, [int] $AgeMinutes)
            [IO.Directory]::SetLastWriteTimeUtc($Path, [DateTime]::UtcNow.AddMinutes(-$AgeMinutes))
        }

        # --- Markdown evidence: single-line, multiline and every refusal ------
        $tempA = [IO.Directory]::CreateDirectory((Join-Path $root 'evidence-temp')).FullName
        $guard = & $newRun $tempA 'bzmag-terrain' 1
        $single = & $newRun $tempA 'bzmag-terrain' 10
        $multi = & $newRun $tempA 'bzmag-terrain' 11
        $wrong = & $newRun $tempA 'bzmag-terrain' 12
        $missing = & $newRun $tempA 'bzmag-terrain' 13
        $cross = & $newRun $tempA 'bzmag-terrain' 14
        $foreignHash = & $newRun $tempA 'bzmag-terrain' 15
        $dup = & $newRun $tempA 'bzmag-terrain' 16
        $live = & $newRun $tempA 'bzmag-terrain' 17
        $unmarked = & $newRun $tempA 'bzmag-terrain' 18 -Unmarked
        $foreignRecord = & $newRun $tempA 'bzmag-terrain' 19 -Unmarked
        $foreignRecord.Hash = Get-BzmagFileSha256 $foreignRecord.Log
        Write-BzmagJsonFile (Join-Path $foreignRecord.Path '.bzmag-run.json') ([ordered]@{
            schema = 1; workspace = (Join-Path $root 'another-workspace'); run = $foreignRecord.Path
            token = $foreignRecord.Name; process_id = 0; started = ''; executable = ''
            verdict = 'PASS'; log_sha256 = $foreignRecord.Hash
        })
        $dupMentions = @(
            '- `' + $dup.Name + '` was first cited with `' + $guard.Hash + '`.'
            ''
            '- Later the same run `' + $dup.Name + '` `' + $dup.Hash + '` was cited correctly.'
        )
        $lines = @(
            '# Synthetic evidence for the Clean-TempEvidence self-test'
            ''
            '- Same physical line: `' + $single.Name + '` `' + $single.Hash + '`'
            ''
            '- Multiline entry for `' + $multi.Name + '`:'
            '  `godot.log` SHA-256 `' + $multi.Hash + '`'
            ''
            '- Nested sub-bullet for `' + $multi.Name + '`:' # second mention, hash in the child item
            '  - `' + $multi.Name + '`'
            '    `' + $multi.Hash + '`'
            ''
            '- Wrong hash for `' + $wrong.Name + '`: `' + $single.Hash + '`'
            ''
            '- No hash at all is recorded for `' + $missing.Name + '` in this entry.'
            ''
            '- Cross-entry name `' + $cross.Name + '` was recorded with `' + $guard.Hash + '`.'
            ''
            '`' + $cross.Hash + '` is the exact log hash that appears in a different entry.'
            ''
            '- Hash owned by another run: `' + $foreignHash.Name + '` `' + $guard.Hash + '`'
            ''
            ($dupMentions -join "`r`n")
            ''
            '- The live reference is `' + $live.Name + '` `' + $live.Hash + '`'
            ''
            '- Unmarked folder with a real hash: `' + $unmarked.Name + '` `' + $unmarked.Hash + '`'
            ''
            '- Retention guard `' + $guard.Name + '` `' + $guard.Hash + '`'
        )
        [IO.File]::WriteAllText($evidencePath, ($lines -join "`r`n"), (New-Object Text.UTF8Encoding($false)))
        [IO.File]::WriteAllText($statePath, ("# state`nrun in use: " + $live.Name + "`n"), (New-Object Text.UTF8Encoding($false)))
        # Keep the guard newest after all fixture writes.
        & $setAge $guard.Path 1

        $output = Invoke-BzmagSelfTestCleanup $tool $tempA
        Assert-BzmagSelfTest 'single-line evidence reclaimable' ((Get-BzmagSelfTestVerdict $output $single.Name) -eq 'REMOVE') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'multiline parent-entry evidence reclaimable' ((Get-BzmagSelfTestVerdict $output $multi.Name) -eq 'REMOVE') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'duplicate name with one correct binding reclaimable' ((Get-BzmagSelfTestVerdict $output $dup.Name) -eq 'REMOVE') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'wrong hash refused' ((Get-BzmagSelfTestVerdict $output $wrong.Name) -eq 'KEEP') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'missing hash refused' ((Get-BzmagSelfTestVerdict $output $missing.Name) -eq 'KEEP') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'duplicate name not cross-credited across entries' ((Get-BzmagSelfTestVerdict $output $cross.Name) -eq 'KEEP') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'hash belonging to another run refused' ((Get-BzmagSelfTestVerdict $output $foreignHash.Name) -eq 'KEEP') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'unmarked folder preserved' ((Get-BzmagSelfTestVerdict $output $unmarked.Name) -eq 'KEEP') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'foreign workspace record preserved' ((Get-BzmagSelfTestVerdict $output $foreignRecord.Name) -eq 'KEEP') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'marked-but-live folder preserved' ((Get-BzmagSelfTestVerdict $output $live.Name) -eq 'KEEP') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'retention guard preserved' ((Get-BzmagSelfTestVerdict $output $guard.Name) -eq 'KEEP') (($output -join ' | ')) $results
        Assert-BzmagSelfTest 'dry run deletes nothing' ((Test-Path -LiteralPath $single.Path -PathType Container) -and
            (Test-Path -LiteralPath $multi.Path -PathType Container) -and (Test-Path -LiteralPath $unmarked.Path -PathType Container)) 'a fixture folder disappeared' $results

        # --- Receipts: sufficient evidence, and a tampered receipt is a refusal -
        $tempB = [IO.Directory]::CreateDirectory((Join-Path $root 'receipt-temp')).FullName
        $receiptRuns = @()
        $receiptResults = @('PASS_PARTIAL', 'NOT_READY', 'BLOCKED', 'FAIL')
        $groups = @('bzmag-terrain', 'bzmag-layout', 'bzmag-autosave', 'bzmag-compat')
        for ($index = 0; $index -lt $receiptResults.Count; $index++) {
            $null = & $newRun $tempB $groups[$index] 1
            $candidate = & $newRun $tempB $groups[$index] (10 + $index)
            $null = Write-BzmagEvidenceReceipt $ws $candidate.Record $candidate.Log $receiptResults[$index]
            & $setAge $candidate.Path (10 + $index)
            $receiptRuns += [pscustomobject]@{ Run = $candidate; Result = $receiptResults[$index] }
        }
        # A receipt whose hash was replaced by another run's hash must refuse even
        # when EVIDENCE.md cites this run correctly (no Markdown fallback).
        $envGuard = & $newRun $tempB 'bzmag-env' 1
        $tampered = & $newRun $tempB 'bzmag-env' 8
        $null = Write-BzmagEvidenceReceipt $ws $tampered.Record $tampered.Log 'PASS'
        $receiptText = Get-Content -LiteralPath (Join-Path $tampered.Path 'bzmag.evidence-receipt.json') -Raw
        $receiptJson = $receiptText | ConvertFrom-Json
        $receiptJson.retained_evidence.'godot.log' = $envGuard.Hash.ToLowerInvariant()
        [IO.File]::WriteAllText((Join-Path $tampered.Path 'bzmag.evidence-receipt.json'), (ConvertTo-Json -InputObject $receiptJson -Depth 5 -Compress), (New-Object Text.UTF8Encoding($false)))
        & $setAge $tampered.Path 8
        $perfGuard = & $newRun $tempB 'bzmag-perf' 1
        $copied = & $newRun $tempB 'bzmag-perf' 7
        $copySource = & $newRun $tempB 'bzmag-perf' 30
        $null = Write-BzmagEvidenceReceipt $ws $copySource.Record $copySource.Log 'PASS'
        Copy-Item -LiteralPath (Join-Path $copySource.Path 'bzmag.evidence-receipt.json') -Destination (Join-Path $copied.Path 'bzmag.evidence-receipt.json')
        & $setAge $copied.Path 7
        $receiptLines = @($lines)
        $receiptLines += @('', '- Tampered receipt run `' + $tampered.Name + '` `' + $tampered.Hash + '`')
        [IO.File]::WriteAllText($evidencePath, ($receiptLines -join "`r`n"), (New-Object Text.UTF8Encoding($false)))
        $outputB = Invoke-BzmagSelfTestCleanup $tool $tempB
        foreach ($entry in $receiptRuns) {
            Assert-BzmagSelfTest ("$($entry.Result) receipt reclaimable when ownership is proven") ((Get-BzmagSelfTestVerdict $outputB $entry.Run.Name) -eq 'REMOVE') (($outputB -join ' | ')) $results
        }
        Assert-BzmagSelfTest 'tampered receipt refused without Markdown fallback' ((Get-BzmagSelfTestVerdict $outputB $tampered.Name) -eq 'KEEP') (($outputB -join ' | ')) $results
        Assert-BzmagSelfTest 'receipt copied from another run refused' ((Get-BzmagSelfTestVerdict $outputB $copied.Name) -eq 'KEEP') (($outputB -join ' | ')) $results
        Assert-BzmagSelfTest 'receipt run with a correct record survives the dry run' (Test-Path -LiteralPath $receiptRuns[0].Run.Path -PathType Container) 'a receipt folder was deleted by a dry run' $results

        # --- -Apply is the only deletion mode and is idempotent ---------------
        $tempC = [IO.Directory]::CreateDirectory((Join-Path $root 'apply-temp')).FullName
        $applyGuard = & $newRun $tempC 'bzmag-accept' 1
        $applyRun = & $newRun $tempC 'bzmag-accept' 20
        $null = Write-BzmagEvidenceReceipt $ws $applyRun.Record $applyRun.Log 'NOT_READY'
        & $setAge $applyRun.Path 20
        $dryC = Invoke-BzmagSelfTestCleanup $tool $tempC
        Assert-BzmagSelfTest 'apply fixture is removable in a dry run' ((Get-BzmagSelfTestVerdict $dryC $applyRun.Name) -eq 'REMOVE') (($dryC -join ' | ')) $results
        Assert-BzmagSelfTest 'apply fixture survives the dry run' (Test-Path -LiteralPath $applyRun.Path -PathType Container) 'dry run deleted the apply fixture' $results
        $applyC = Invoke-BzmagSelfTestCleanup $tool $tempC -Apply
        Assert-BzmagSelfTest '-Apply removes exactly the receipt fixture' (((Get-BzmagSelfTestVerdict $applyC $applyRun.Name) -eq 'REMOVED') -and
            -not (Test-Path -LiteralPath $applyRun.Path)) (($applyC -join ' | ')) $results
        Assert-BzmagSelfTest '-Apply preserves the retention guard' ((Get-BzmagSelfTestVerdict $applyC $applyGuard.Name) -eq 'KEEP') (($applyC -join ' | ')) $results
        $repeatC = Invoke-BzmagSelfTestCleanup $tool $tempC -Apply
        Assert-BzmagSelfTest '-Apply is idempotent' (@($repeatC | Where-Object { $_ -cmatch '^REMOVED\s' }).Count -eq 0) (($repeatC -join ' | ')) $results
        Assert-BzmagSelfTest 'repeat -Apply leaves the guard intact' (Test-Path -LiteralPath $applyGuard.Path -PathType Container) 'the retention guard was deleted' $results
    } finally {
        if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }
    $total = 26
    if ($failures.Count -gt 0) {
        Write-Host ("SELFTEST FAILED: {0} of {1} case(s): {2}" -f $failures.Count, $total, ($failures -join ', '))
        throw ("Clean-TempEvidence self-test failed: {0} case(s) ({1}). Fixtures were under {2} and have been removed." -f $failures.Count, ($failures -join ', '), $root)
    }
    Write-Host ("SELFTEST PASS all {0} cases; fixtures under {1} were removed." -f $total, $root)
}

if ($SelfTest) {
    Invoke-BzmagCleanTempSelfTest
    return
}

$cleanupOwnership = $null
if ($Apply) { $cleanupOwnership = Enter-BzmagCleanupOwnership $workspace }
try {
$parent = Get-Item -LiteralPath $TempRoot -Force -ErrorAction SilentlyContinue
if (-not $parent -or -not $parent.PSIsContainer) { return }
if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Temp evidence root must be a local directory.' }
function Normalize-BzmagDirPath([string] $Path) {
    $trimmed = $Path.TrimEnd('\', '/')
    if ($trimmed -match '^[A-Za-z]:$') { return $trimmed + '\' }
    return $trimmed
}

$root = Normalize-BzmagDirPath $parent.FullName
$suite = '^(bzmag-terrain|bzmag-layout|bzmag-autosave|bzmag-compat|bzmag-objects|bzmag-env|bzmag-perf|bzmag-accept)-[a-f0-9]{32}$'
$probe = '-probe|^water-[a-f0-9-]+$|^bzm-[a-f0-9]{32}$'
$evidence = @(Get-Content -LiteralPath (Join-Path $workspace 'docs/EVIDENCE.md') -ErrorAction SilentlyContinue)
$evidenceEntries = @(Get-BzmagEvidenceEntries $evidence)
$state = Get-Content -LiteralPath (Join-Path $workspace '.saipen/STATE.md') -Raw -ErrorAction SilentlyContinue

function Test-BzmagRunInUse([string] $Run) {
    if ($state -and $state.Contains((Split-Path -Leaf $Run))) { return $true }
    foreach ($process in Get-CimInstance Win32_Process -ErrorAction Stop) {
        if ((Test-BzmagPathReference $process.ExecutablePath $Run) -or
            (Test-BzmagPathReference $process.CommandLine $Run)) { return $true }
    }
    return $false
}

function Get-BzmagPlainTreeSize([string] $Path) {
    $pending = [Collections.Generic.Stack[string]]::new()
    $pending.Push($Path)
    $size = 0L
    while ($pending.Count) {
        foreach ($entry in Get-ChildItem -LiteralPath $pending.Pop() -Force) {
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { return -1L }
            if ($entry.PSIsContainer) { $pending.Push($entry.FullName) }
            else { $size += $entry.Length }
        }
    }
    return $size
}

$owned = foreach ($folder in Get-ChildItem -LiteralPath $root -Directory -Force) {
    $group = if ($folder.Name -match $suite) { $Matches[1] } elseif ($folder.Name -match $probe) { 'probe' }
    if (-not $group) { continue }
    $record = Read-BzmagRunRecord $folder $workspace
    if (-not $record) {
        Write-Host "KEEP $($folder.Name) (unverified ownership)"
        continue
    }
    [pscustomobject]@{ Folder = $folder; Record = $record; Group = $group }
}

$removed = 0
$bytes = 0L
foreach ($group in $owned | Group-Object Group) {
    $ordered = @($group.Group | Sort-Object { $_.Folder.LastWriteTimeUtc } -Descending)
    $protected = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($group.Name -ne 'probe') {
        foreach ($verdict in 'PASS','FAIL') {
            $newest = $ordered | Where-Object { $_.Record.verdict -eq $verdict } | Select-Object -First 1
            if ($newest) { [void]$protected.Add($newest.Folder.Name) }
        }
        if ($Keep -gt 0) {
            foreach ($extra in $ordered | Where-Object { -not $protected.Contains($_.Folder.Name) } | Select-Object -First $Keep) {
                [void]$protected.Add($extra.Folder.Name)
            }
        }
    }
    foreach ($entry in $ordered) {
        $name = $entry.Folder.Name
        if ($protected.Contains($name) -or ($group.Name -eq 'probe' -and $entry.Folder.LastWriteTimeUtc -gt [DateTime]::UtcNow.AddHours(-1))) {
            Write-Host "KEEP $name (retention)"
            continue
        }
        $log = Get-Item -LiteralPath (Join-Path $entry.Folder.FullName 'godot.log') -Force -ErrorAction SilentlyContinue
        $evidenceState = Get-BzmagRecordedLogState $entry $evidenceEntries $workspace $log
        if ($evidenceState -ne 'recorded') {
            if ($evidenceState -eq 'invalidreceipt') { Write-Host "KEEP $name (invalid evidence receipt)" }
            else { Write-Host "KEEP $name (incomplete or unrecorded evidence)" }
            continue
        }
        $path = $entry.Folder.FullName
        if (Test-BzmagRunInUse $path) {
            Write-Host "KEEP $name (live reference)"
            continue
        }
        $confirm = Get-Item -LiteralPath $path -Force
        $current = Read-BzmagRunRecord $confirm $workspace
        if ((Normalize-BzmagDirPath $confirm.Parent.FullName) -ne $root -or -not $current -or
            $current.log_sha256 -ne $entry.Record.log_sha256 -or $current.verdict -ne $entry.Record.verdict) {
            throw "Could not reverify ownership of $path."
        }
        $size = Get-BzmagPlainTreeSize $path
        if ($size -lt 0) {
            Write-Host "KEEP $name (contains a link)"
            continue
        }
        if ($Apply) {
            Remove-Item -LiteralPath $confirm.FullName -Recurse -Force
            $removed++
            $bytes += $size
            Write-Host "REMOVED $name"
        } else {
            Write-Host "REMOVE $name (dry run)"
        }
    }
}
if ($Apply) { Write-Host ("Removed {0} folder(s), freed {1:N2} MiB." -f $removed, ($bytes / 1MB)) }
} finally {
    Exit-BzmagCleanupOwnership $cleanupOwnership
}
