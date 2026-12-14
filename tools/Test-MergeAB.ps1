[CmdletBinding()]
param(
    [string] $Repo = '',
    [string] $Godot = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe',
    [int] $Reps = 3,
    [string] $Dims = '256x256'
)

# NS19 Wave C3 (F84-06): alternating same-host A/B driver for the committed
# merge_ab_bench harness. Variants alternate ABAB per invocation; host CPU
# load is sampled immediately before each variant run and recorded with
# the rep timings; parity is asserted on FULL lane digests from the bench
# (heights bits/colours/tiles/weights/objects), never a heights sum.
# Timing deltas are reported with the observed within-variant envelope --
# a delta inside the envelope is variance, never an attributed saving.

$ErrorActionPreference = 'Stop'
if (-not $Repo) { $Repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path }
$script:assertions = 0
$script:failures = @()
function Assert-Id([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $script:failures += $Message; Write-Host "FAIL: $Message" }
}
function Get-HostLoadPct {
    try {
        $samples = @(Get-Counter '\Processor(_Total)\% Processor Time' -SampleInterval 1 -MaxSamples 1 -ErrorAction Stop)
        return [Math]::Round([double]$samples[0].CounterSamples[0].CookedValue, 1)
    } catch { return -1.0 }
}

$runRoot = Join-Path ([IO.Path]::GetTempPath()) ('bzmag-mergeab-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($runRoot) | Out-Null
$app = Join-Path $Repo 'app'

$variantRuns = @{}
$variantDigests = @{}
$variantLoads = @{}
try {
    foreach ($variant in @('a', 'b')) { $variantRuns[$variant] = @(); $variantDigests[$variant] = @{}; $variantLoads[$variant] = @() }
    # Alternating ABAB: Reps pairs (a,b) back to back.
    $order = [System.Collections.Generic.List[string]]::new()
    for ($r = 0; $r -lt $Reps; $r++) { $order.Add('a'); $order.Add('b') }
    $invocation = 0
    foreach ($variant in $order) {
        $invocation++
        $load = Get-HostLoadPct
        $variantLoads[$variant] += $load
        $log = Join-Path $runRoot ("bench-{0}-{1}.log" -f $variant, $invocation)
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $out = & $Godot --headless --path $app --log-file $log --script res://tests/merge_ab_bench.gd -- "--variant=$variant" "--reps=2" "--dims=$Dims" 2>&1 | Out-String
        $code = $LASTEXITCODE
        $ErrorActionPreference = $prevPref
        Assert-Id ($code -eq 0) "Bench variant $variant invocation $invocation must exit 0 (got $code)."
        Assert-Id (-not $out.Contains('SCRIPT ERROR')) "Bench variant $variant logged a script error."
        foreach ($line in ($out -split "`n")) {
            if ($line -match 'AB_REP mix=(\S+) rep=(\d+) ms=([\d.]+) digest=(\S+)') {
                $mix = $Matches[1]; $ms = [double]$Matches[3]; $digest = $Matches[4]
                $variantRuns[$variant] += [pscustomobject]@{ Mix = $mix; Ms = $ms; Load = $load }
                if ($variantDigests[$variant].ContainsKey($mix)) {
                    Assert-Id ($variantDigests[$variant][$mix] -eq $digest) "Variant $variant mix $mix digest drifted between reps."
                } else { $variantDigests[$variant][$mix] = $digest }
            }
        }
    }
    # Cross-variant parity: every mix digest identical A vs B.
    foreach ($mix in $variantDigests['a'].Keys) {
        Assert-Id ($variantDigests['b'].ContainsKey($mix)) "Variant b missing mix $mix."
        if ($variantDigests['b'].ContainsKey($mix)) {
            Assert-Id ($variantDigests['a'][$mix] -eq $variantDigests['b'][$mix]) "Cross-variant digest mismatch on mix $mix (parity failure)."
        }
    }
    Assert-Id ($variantDigests['a'].Count -ge 6) "Bench must cover at least 6 mixes (got $($variantDigests['a'].Count))."

    # Per-mix timing table with the honest envelope verdict.
    foreach ($mix in @($variantDigests['a'].Keys | Sort-Object)) {
        $aMs = @($variantRuns['a'] | Where-Object Mix -eq $mix | ForEach-Object Ms)
        $bMs = @($variantRuns['b'] | Where-Object Mix -eq $mix | ForEach-Object Ms)
        $aMean = ($aMs | Measure-Object -Average).Average
        $bMean = ($bMs | Measure-Object -Average).Average
        $aSpread = ($aMs | Measure-Object -Maximum).Maximum - ($aMs | Measure-Object -Minimum).Minimum
        $bSpread = ($bMs | Measure-Object -Maximum).Maximum - ($bMs | Measure-Object -Minimum).Minimum
        $deltaPct = if ($aMean -gt 0) { 100.0 * ($bMean - $aMean) / $aMean } else { 0.0 }
        $envelopePct = if ($aMean -gt 0) { 100.0 * [Math]::Max($aSpread, $bSpread) / $aMean } else { 0.0 }
        $verdict = if ([Math]::Abs($deltaPct) -le $envelopePct) { 'VARIANCE' } else { 'OUTSIDE-ENVELOPE' }
        $inv = [System.Globalization.CultureInfo]::InvariantCulture
        Write-Host ("AB_MIX mix={0} a_mean_ms={1} b_mean_ms={2} delta_pct={3} envelope_pct={4} verdict={5}" -f $mix, $aMean.ToString('F3', $inv), $bMean.ToString('F3', $inv), $deltaPct.ToString('F2', $inv), $envelopePct.ToString('F3', $inv), $verdict)
    }
    $allLoads = @($variantLoads['a'] + $variantLoads['b'])
    $loadMin = ($allLoads | Measure-Object -Minimum).Minimum
    $loadMax = ($allLoads | Measure-Object -Maximum).Maximum
    Write-Host "AB_HOST load_pct_min=$loadMin load_pct_max=$loadMax dims=$Dims reps=$Reps"
    Write-Host "AB_RECEIPT dir=$runRoot"
} finally {
    if ($script:failures.Count -eq 0) {
        # Raw logs are transient evidence; the durable record is the
        # AB_REP/AB_MIX lines harvested into docs/PERFORMANCE_METRICS.md.
        Remove-Item -LiteralPath $runRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($script:failures.Count -gt 0) {
    Write-Output ("FAIL: merge A/B contract ($($script:assertions) assertions, $($script:failures.Count) failed)")
    Write-Output 'FAILURES: 1'
    exit 1
}
Write-Output "PASS: merge A/B contract ($($script:assertions) assertions: cross-variant full-lane digest parity over sparse/dense x local/external/mixed, alternating host-load-stamped reps)"
Write-Output 'FAILURES: 0'
exit 0
