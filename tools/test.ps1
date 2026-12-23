# Runs the tests of tools\tests.txt. See tools\test.cmd.
param([string]$Groups = 'any', [string]$Only = '*', [string]$App = "$PSScriptRoot\..\app", [int]$AtOnce = 4)
$ErrorActionPreference = 'Stop'
$app = (Resolve-Path $App).Path.Replace('\', '/')
$work = Join-Path ([IO.Path]::GetTempPath()) "bzmag-tests-$PID"
$game = $env:BZCC_FOLDER
if (!$game) { $game = 'C:/Program Files (x86)/Steam/steamapps/common/BZ2R' }
$maps = @{
    '{brave}' = "$app/tests/maps/brave/braveliltoaster.bzn"; '{brave-folder}' = "$app/tests/maps/brave"
    '{hard}' = "$app/tests/maps/hard/vsrhard.bzn"; '{blank}' = "$app/tests/maps/blank/duel_map_27_autosave_01.bzn"
    '{game}' = $game.Replace('\', '/'); '{stock}' = $game.Replace('\', '/') + '/maps/Missions/Instant/PLGR/plgr.bzn'
    '{terrace}' = "$app/../map_references/vsr_1197/vsrterrace2.bzn"; '{volcano}' = "$app/../map_references/vsr_1197/admemvolcvsr.bzn"
    '{bolt}' = "$app/../map_references/stbolt_1200_text/STBolt.bzn"
}
$tests = Get-Content "$PSScriptRoot\tests.txt" | Where-Object { $_ -and !$_.StartsWith('#') } | ForEach-Object {
    $group, $name, $rest = -split $_
    if ($group -in $Groups.Split(',') -and $name -like $Only) { [pscustomobject]@{ Name = $name; Group = $group; Arguments = @($rest | Where-Object { $_ }) } }
}
if (!$tests) { throw "No test of '$Groups' is named '$Only'" }
$failed = $tests | ForEach-Object -ThrottleLimit $AtOnce -Parallel {
    $folder = Join-Path $using:work $_.Name
    $out = New-Item -ItemType Directory -Force "$folder\out"
    $maps = $using:maps
    $start = [Diagnostics.ProcessStartInfo]::new($env:GODOT_EXE)
    if ($_.Group -ne 'window') { $start.ArgumentList.Add('--headless') }
    foreach ($word in '--path', $using:app, '--script', "res://tests/$($_.Name).gd", '--') { $start.ArgumentList.Add($word) }
    foreach ($word in $_.Arguments) { $start.ArgumentList.Add($(if ($word -eq '{out}') { $out.FullName.Replace('\', '/') } else { $maps[$word] })) }
    # Every test has settings of its own.
    $start.Environment['APPDATA'] = $folder
    $start.RedirectStandardOutput = $start.RedirectStandardError = $true
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $run = [Diagnostics.Process]::Start($start)
    $said = $run.StandardOutput.ReadToEndAsync(), $run.StandardError.ReadToEndAsync()
    if (!$run.WaitForExit(600000)) { $run.Kill($true); $run.WaitForExit() }
    $said.Result | Out-File -Encoding utf8 "$folder\log.txt"
    $code = $run.ExitCode
    $broken = Select-String -Quiet 'SCRIPT ERROR' "$folder\log.txt"
    $good = $code -eq 0 -and !$broken
    Write-Host ('{0} {1,-26} {2,4:n0} s' -f $(if ($good) { 'ok  ' } else { 'FAIL' }), $_.Name, $watch.Elapsed.TotalSeconds)
    if (!$good) {
        Select-String 'FAIL|SCRIPT ERROR|Pass |Usage' "$folder\log.txt" | Select-Object -First 12 | ForEach-Object { Write-Host "       $($_.Line)" }
        $_.Name
    } else { Remove-Item -Recurse -Force $folder -ErrorAction SilentlyContinue }
}
if ($failed) { Write-Host "$(@($failed).Count) of $(@($tests).Count) failed. Logs: $work"; exit 1 }
Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
Write-Host "All $(@($tests).Count) are good."
