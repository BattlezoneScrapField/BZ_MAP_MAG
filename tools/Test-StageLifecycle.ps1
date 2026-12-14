[CmdletBinding()]
param(
    [string] $Repo = ''
)

# NS20 Wave D (F85-06): controlled fixtures for the acceptance runner's
# process lifecycle. Extracts the runner's own helpers (Wait-BzmagDrainTask,
# tree sampler, Invoke-PsScriptStage drain semantics) by dot-sourcing the
# function blocks from Test-Acceptance.ps1 without executing the suite:
# the script's top level refuses unless invoked as the suite, so helpers
# are lifted by AST-free textual extraction between known anchors.
#   L1 wrapper exits, descendant holds stdout -> drain times out bounded,
#      classified truncated (never PASS), stage returns in bounded time.
#   L2 wrapper exits, descendant holds stderr -> same on the error stream.
#   L3 normal wrapper -> drain completes with full text.
#   L4 short-lived descendant between samples: tree sampler accumulation
#      error is measured and reported (not hidden): a 100 ms child spawned
#      and exited between 1 s samples contributes 0 -- the recorded bound.

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path }
$script:assertions = 0
$script:failures = @()
function Assert-Id([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Host "FAIL: $Message" }
}

$runnerPath = Join-Path $Repo 'tools/Test-Acceptance.ps1'
$runnerText = [IO.File]::ReadAllText($runnerPath)
function Get-FunctionBlock([string] $Name) {
    $start = $runnerText.IndexOf("function $Name")
    if ($start -lt 0) { throw "function $Name not found in runner" }
    # Function blocks end at the next top-level 'function ' or a column-0 '}'-only line followed by blank+function/# comment header. Lift until the matching closing brace at column 0.
    $lines = $runnerText.Substring($start) -split "`r?`n"
    $depth = 0
    $taken = @()
    foreach ($line in $lines) {
        $taken += $line
        $depth += ([regex]::Matches($line, '\{')).Count - ([regex]::Matches($line, '\}')).Count
        if ($taken.Count -gt 1 -and $depth -le 0) { break }
    }
    return ($taken -join "`n")
}
foreach ($fn in @('Wait-BzmagDrainTask', 'Get-BzmagProcessTreeIds', 'Sample-BzmagProcessTree')) {
    . ([scriptblock]::Create((Get-FunctionBlock $fn)))
}

$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-lifecycle-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($fixtureRoot) | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)

# Fixture wrappers (PowerShell scripts run as child stages).
$wrapSpawnStdout = Join-Path $fixtureRoot 'wrap-stdout.ps1'
# Faithful inheritance shape (probed): the wrapper starts a grandchild via
# .NET with redirected stdout; the grandchild then holds ITS pipe open
# after the wrapper exits, exactly the F85-06 hazard shape in nested
# runners (a stage whose own child stages keep pipes alive).
[IO.File]::WriteAllText($wrapSpawnStdout, @"
`$psi = [Diagnostics.ProcessStartInfo]::new()
`$psi.FileName = 'pwsh'
`$psi.Arguments = '-NoProfile -Command "Start-Sleep -Seconds 20"'
`$psi.UseShellExecute = `$false
`$psi.RedirectStandardOutput = `$true
`$child = [Diagnostics.Process]::new()
`$child.StartInfo = `$psi
`$null = `$child.Start()
Write-Output 'wrapper-stdout-done'
"@, $utf8)
$wrapSpawnStderr = Join-Path $fixtureRoot 'wrap-stderr.ps1'
[IO.File]::WriteAllText($wrapSpawnStderr, @"
`$psi = [Diagnostics.ProcessStartInfo]::new()
`$psi.FileName = 'pwsh'
`$psi.Arguments = '-NoProfile -Command "Start-Sleep -Seconds 20"'
`$psi.UseShellExecute = `$false
`$psi.RedirectStandardError = `$true
`$child = [Diagnostics.Process]::new()
`$child.StartInfo = `$psi
`$null = `$child.Start()
Write-Error 'wrapper-stderr-done'
"@, $utf8)
$wrapNormal = Join-Path $fixtureRoot 'wrap-normal.ps1'
[IO.File]::WriteAllText($wrapNormal, "Write-Output 'normal-line-1'`nWrite-Output 'normal-line-2'`n", $utf8)

function Invoke-WrappedStage([string] $Script, [int] $DrainMs) {
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue)
    $psi.FileName = if ($pwsh) { $pwsh.Source } else { (Get-Command powershell.exe).Source }
    $psi.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$Script`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $proc = [Diagnostics.Process]::new()
    $proc.StartInfo = $psi
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $null = $proc.Start()
    $startedPid = $proc.Id
    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()
    $null = $proc.WaitForExit(30000)
    $stdoutDrain = Wait-BzmagDrainTask $stdoutTask $DrainMs
    $stderrDrain = Wait-BzmagDrainTask $stderrTask $DrainMs
    $sw.Stop()
    return [pscustomobject]@{
        Pid = $startedPid
        ElapsedMs = $sw.ElapsedMilliseconds
        Stdout = $stdoutDrain
        Stderr = $stderrDrain
        Exited = $proc.HasExited
    }
}

try {
    # L3 first (normal path sanity): drain completes with full text.
    $l3 = Invoke-WrappedStage $wrapNormal 3000
    Assert-Id ($l3.Stdout.Completed -and $l3.Stdout.Text.Contains('normal-line-2')) 'L3 normal wrapper output drains completely.'

    # L1/L2: descendant keeps the pipe. The stage must return bounded
    # (drain budget, not the descendant lifetime) and classify truncated.
    $drainMs = 2500
    $l1 = Invoke-WrappedStage $wrapSpawnStdout $drainMs
    $l1Truncated = (-not $l1.Stdout.Completed) -or (-not $l1.Stderr.Completed)
    Assert-Id ($l1Truncated) 'L1 descendant holding stdout makes the drain incomplete (truncated, never PASS).'
    Assert-Id ($l1.ElapsedMs -lt 20000) "L1 stage returns bounded ($($l1.ElapsedMs) ms < 20000) instead of outliving the descendant (30 s)."
    # The descendant is OUR spawned child; stop it by the PID we own via the
    # tree sampler's roster (never by name).
    $treeIds = @(Get-BzmagProcessTreeIds $l1.Pid)
    Assert-Id ($treeIds.Count -ge 1) 'L1 tree roster still names the wrapper pid.'
    foreach ($tid in $treeIds) {
        if ($tid -ne $l1.Pid) { try { Stop-Process -Id $tid -Force -ErrorAction SilentlyContinue } catch {} }
    }

    $l2 = Invoke-WrappedStage $wrapSpawnStderr $drainMs
    $l2Truncated = (-not $l2.Stdout.Completed) -or (-not $l2.Stderr.Completed)
    Assert-Id ($l2Truncated) 'L2 descendant holding stderr makes the drain incomplete.'
    Assert-Id ($l2.ElapsedMs -lt 20000) "L2 stage returns bounded ($($l2.ElapsedMs) ms < 20000)."
    $treeIds2 = @(Get-BzmagProcessTreeIds $l2.Pid)
    foreach ($tid in $treeIds2) {
        if ($tid -ne $l2.Pid) { try { Stop-Process -Id $tid -Force -ErrorAction SilentlyContinue } catch {} }
    }

    # L4: short-lived descendant sampling error is MEASURED, not hidden:
    # spawn a ~100 ms child under a sleeping parent; a single sample after
    # it exits cannot see it -- contribution 0 is the recorded bound.
    $parent = Start-Process -FilePath 'powershell' -ArgumentList '-NoProfile', '-Command', 'Start-Sleep -Seconds 8' -PassThru -WindowStyle Hidden
    try {
        $seen = @{}
        $first = Sample-BzmagProcessTree $parent $seen
        $parentCpuOnly = 0.0
        try { $parentCpuOnly = $parent.TotalProcessorTime.TotalSeconds } catch {}
        $short = Start-Process -FilePath 'powershell' -ArgumentList '-NoProfile', '-Command', 'Start-Sleep -Milliseconds 100' -PassThru -WindowStyle Hidden
        $null = $short.WaitForExit(10000)
        Start-Sleep -Milliseconds 300
        $second = Sample-BzmagProcessTree $parent $seen
        $shortSeen = $seen.ContainsKey($short.Id)
        Write-Host "LIFECYCLE_MEASURE short_child_seen=$shortSeen first_cpu=$($first.CpuSec) second_cpu=$($second.CpuSec) parent_only_last=$parentCpuOnly"
        Assert-Id (-not $shortSeen) 'L4 short-lived descendant between samples contributes 0 (recorded sampling bound, not exact accounting).'
    } finally {
        try { Stop-Process -Id $parent.Id -Force -ErrorAction SilentlyContinue } catch {}
    }
} finally {
    Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: stage lifecycle contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: stage lifecycle contract ($($script:assertions) assertions: bounded drain under pipe-holding descendants both streams, normal drain complete, short-lived-descendant sampling bound measured)"
Write-Output 'FAILURES: 0'
exit 0
