[CmdletBinding()]
param(
    [string] $Godot = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe'
)

# NS24 mutation witnesses: deliberately reintroduce the historical defects in a
# disposable copy of app/ and require the corresponding oracle to fail (non-zero
# exit or FAIL / missing FAILURES: 0). The live tree is never modified.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$template = Join-Path $repo 'app'
$brave = Join-Path $repo 'map_references/Brave Lil Toaster/braveliltoaster.bzn'
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Missing Godot: $Godot" }
if (-not (Test-Path -LiteralPath $brave -PathType Leaf)) { throw "Missing fixture: $brave" }
$tempBase = if (Test-Path -LiteralPath 'V:/_TEMP_' -PathType Container) { 'V:/_TEMP_' } else { [IO.Path]::GetTempPath() }
$base = (New-Item -ItemType Directory -Path (Join-Path $tempBase ('bzmag-ns24-mutation-' + [guid]::NewGuid().ToString('N'))) -Force).FullName
$failures = 0

function Invoke-Mutant {
    param(
        [string] $Name,
        [string] $RelativeFile,
        [string] $Old,
        [string] $New,
        [string] $OracleScript,
        [string] $ScratchName
    )
    $copy = Join-Path $base ($Name + '-app')
    Copy-Item -LiteralPath $template -Destination $copy -Recurse -Force
    $target = Join-Path $copy $RelativeFile
    $original = [IO.File]::ReadAllText($target)
    if (-not $original.Contains($Old)) { throw "Mutation ${Name}: target text not found in $RelativeFile" }
    $mutated = $original.Replace($Old, $New)
    [IO.File]::WriteAllText($target, $mutated, (New-Object System.Text.UTF8Encoding($false)))
    $scratch = Join-Path $base $ScratchName
    New-Item -ItemType Directory -Path $scratch -Force | Out-Null
    $log = Join-Path $scratch 'godot.log'
    $args = "--headless --path `"$copy`" --log-file `"$log`" --script $OracleScript -- `"$brave`" `"$scratch`""
    $proc = Start-Process -FilePath $Godot -ArgumentList $args -WindowStyle Hidden -PassThru
    if (-not $proc.WaitForExit(300000)) {
        try { $proc.Kill() } catch {}
        throw "Mutation ${Name} timed out"
    }
    $lines = if (Test-Path -LiteralPath $log -PathType Leaf) { @(Get-Content -LiteralPath $log) } else { @() }
    $exit = $proc.ExitCode
    $failLines = @($lines | Where-Object { $_ -match '^FAIL:' }).Count
    $zeroFail = ($lines -contains 'FAILURES: 0')
    $killed = ($exit -ne 0) -or ($failLines -gt 0) -or (-not $zeroFail)
    if ($killed) {
        Write-Output "PASS: mutant '$Name' killed by $OracleScript (exit=$exit, FAIL lines=$failLines, FAILURES:0=$zeroFail)"
    } else {
        $script:failures++
        Write-Output "FAIL: mutant '$Name' survived $OracleScript (exit=$exit, FAIL lines=$failLines)"
    }
    [IO.File]::WriteAllText($target, $original, (New-Object System.Text.UTF8Encoding($false)))
}

try {
    # F91-01: reintroduce the old empty/non-dictionary graph silent v1 fallback.
    Invoke-Mutant -Name 'malformed-v2-silent-v1-fallback' -RelativeFile 'nodes/height_graph.gd' `
        -Old 'static func is_v2_layer(value: Variant) -> bool:
	if not (value is Dictionary):
		return false
	return (value as Dictionary).has("graph") and (value as Dictionary).get("graph") != null' `
        -New 'static func is_v2_layer(value: Variant) -> bool:
	if not (value is Dictionary):
		return false
	var raw_graph: Variant = (value as Dictionary).get("graph", null)
	return raw_graph is Dictionary and not (raw_graph as Dictionary).is_empty()' `
        -OracleScript 'res://tests/ns24_node_graph_v2.gd' -ScratchName 'mutant-v2-fallback'

    # F89-01: remove Shader Graph dirty-state integration from has_unsaved_changes.
    Invoke-Mutant -Name 'shader-dirty-state-omitted' -RelativeFile 'editor.gd' `
        -Old '		or (studio.document == document and studio.has_uncommitted_draft())
		or (shader_studio.document == document and shader_studio.has_uncommitted_draft())
' `
        -New '		or (studio.document == document and studio.has_uncommitted_draft())
' `
        -OracleScript 'res://tests/ns24_shader_draft_safety.gd' -ScratchName 'mutant-shader-dirty'

    # F89-02: remove per-layer draft stashing across switches.
    Invoke-Mutant -Name 'shader-draft-switch-loses-draft' -RelativeFile 'nodes/shader_graph_studio.gd' `
        -Old '	_draft_slots[_active_draft_key] = _stash_snapshot()' `
        -New '	_draft_slots.erase(_active_draft_key)' `
        -OracleScript 'res://tests/ns24_shader_draft_safety.gd' -ScratchName 'mutant-shader-switch'

    # F89-04: remove stale-base conflict refusal from the commit path.
    Invoke-Mutant -Name 'shader-stale-base-overwrite' -RelativeFile 'nodes/shader_graph_studio.gd' `
        -Old '	var conflict_reason := _commit_conflict_reason()
	if force_override and' `
        -New '	var conflict_reason := ""
	if force_override and' `
        -OracleScript 'res://tests/ns24_shader_draft_safety.gd' -ScratchName 'mutant-shader-stale'

    # F91-04: restart transactional restoration defect (erase before apply).
    Invoke-Mutant -Name 'shader-draft-restore-erases-before-apply' -RelativeFile 'nodes/shader_graph_studio.gd' `
        -Old '	if _draft_slots.has(key):
		if _restore_draft_slot(key):
			return true
' `
        -New '	if _draft_slots.has(key):
		_draft_slots.erase(key)
		if _restore_draft_slot(key):
			return true
' `
        -OracleScript 'res://tests/ns24_shader_draft_safety.gd' -ScratchName 'mutant-shader-restore'
} finally {
    if (Test-Path -LiteralPath $base -PathType Container) {
        Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failures -gt 0) {
    Write-Output "FAILURES: $failures"
    exit 1
}
Write-Output "FAILURES: 0"
