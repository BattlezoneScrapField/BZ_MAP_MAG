extends SceneTree
## Playtest Scratch Cleanup Ownership & Safety Oracle (SAIHANDOFF-46 Wave F, Section 8).
##
## Verifies that Editor._cleanup_playtest_run_dir() and _sweep_stale_playtest_runs():
##   1. Remove ONLY verified whitelisted generated files in owned completed runs.
##   2. Strictly preserve unrelated user files and diagnostic files (and preserve the folder).
##   3. Never delete files from folders with missing, malformed, or mismatched .bzmag-run.json markers.
##   4. Never delete files from runs whose recorded owned process is still running.
##   5. Never remove runs that still have a staged game/ directory or nested user subdirectories.
##   6. Are completely idempotent on repeated sweeps.
##
## Usage:
##   godot --headless --path app --script res://tests/playtest_cleanup_safety.gd -- <scratch_dir>

const EditorScene := preload("res://editor.tscn")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _make_valid_marker(workspace: String, run_dir: String, token: String, pid: int, verdict: String = "PASS") -> String:
	return JSON.stringify({
		"schema": 1,
		"workspace": workspace,
		"run": run_dir,
		"token": token,
		"process_id": pid,
		"started": "",
		"executable": "",
		"verdict": verdict,
		"log_sha256": "",
	})


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1:
		printerr("Pass <scratch_dir>")
		quit(2)
		return
	var scratch := String(args[0]).replace("\\", "/")
	var root_dir := scratch.path_join("cleanup-root")
	DirAccess.make_dir_recursive_absolute(root_dir)

	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("cleanup.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame

	var workspace: String = editor.tool_root()

	# 1. Owned completed run with ONLY whitelisted generated files -> cleanly removed
	var tok_clean := "BZMAG-11111111111111111111111111111111"
	var dir_clean := root_dir.path_join(tok_clean)
	DirAccess.make_dir_recursive_absolute(dir_clean)
	_write_text(dir_clean.path_join("playtest.json"), "{\"ExitCode\":0}")
	_write_text(dir_clean.path_join(".bzmag-run.json"), _make_valid_marker(workspace, dir_clean, tok_clean, 0, "PASS"))

	# 2. Owned completed run WITH unrelated user file + diagnostic file -> ONLY whitelisted files removed, user files + folder preserved!
	var tok_mixed := "BZMAG-22222222222222222222222222222222"
	var dir_mixed := root_dir.path_join(tok_mixed)
	DirAccess.make_dir_recursive_absolute(dir_mixed)
	_write_text(dir_mixed.path_join("playtest.json"), "{\"ExitCode\":0}")
	_write_text(dir_mixed.path_join(".bzmag-run.json"), _make_valid_marker(workspace, dir_mixed, tok_mixed, 0, "PASS"))
	_write_text(dir_mixed.path_join("user_notes.txt"), "important user data")
	_write_text(dir_mixed.path_join("diagnostic.dmp"), "crash dump")

	# 3. Missing marker (GUID name only!) -> completely untouched!
	var tok_nomark := "BZMAG-33333333333333333333333333333333"
	var dir_nomark := root_dir.path_join(tok_nomark)
	DirAccess.make_dir_recursive_absolute(dir_nomark)
	_write_text(dir_nomark.path_join("playtest.json"), "{\"ExitCode\":0}")
	_write_text(dir_nomark.path_join("unknown.sav"), "must preserve")

	# 4. Malformed marker -> completely untouched!
	var tok_mal := "BZMAG-44444444444444444444444444444444"
	var dir_mal := root_dir.path_join(tok_mal)
	DirAccess.make_dir_recursive_absolute(dir_mal)
	_write_text(dir_mal.path_join(".bzmag-run.json"), "{corrupt json")
	_write_text(dir_mal.path_join("playtest.json"), "{\"ExitCode\":0}")
	_write_text(dir_mal.path_join("keep.txt"), "keep me")

	# 5. Mismatched workspace/token marker -> completely untouched!
	var tok_mis := "BZMAG-55555555555555555555555555555555"
	var dir_mis := root_dir.path_join(tok_mis)
	DirAccess.make_dir_recursive_absolute(dir_mis)
	_write_text(dir_mis.path_join(".bzmag-run.json"), _make_valid_marker("C:/OtherRepo", dir_mis, tok_mis, 0, "PASS"))
	_write_text(dir_mis.path_join("playtest.json"), "{\"ExitCode\":0}")
	_write_text(dir_mis.path_join("foreign.txt"), "foreign repo file")

	# 6. Active owned process (current PID is running!) -> completely untouched!
	var tok_live := "BZMAG-66666666666666666666666666666666"
	var dir_live := root_dir.path_join(tok_live)
	DirAccess.make_dir_recursive_absolute(dir_live)
	_write_text(dir_live.path_join(".bzmag-run.json"), _make_valid_marker(workspace, dir_live, tok_live, OS.get_process_id(), "UNKNOWN"))
	_write_text(dir_live.path_join("playtest.json"), "{\"ProcessId\":%d}" % OS.get_process_id())

	# 7. Run still containing staged game/ directory -> completely untouched!
	var tok_game := "BZMAG-77777777777777777777777777777777"
	var dir_game := root_dir.path_join(tok_game)
	DirAccess.make_dir_recursive_absolute(dir_game.path_join("game"))
	_write_text(dir_game.path_join(".bzmag-run.json"), _make_valid_marker(workspace, dir_game, tok_game, 0, "PASS"))
	_write_text(dir_game.path_join("playtest.json"), "{\"ExitCode\":0}")

	# 8. Marker with null process/verdict fields: the reader refuses it, and
	# int(null)/String(null) must not abort the deletion-safety path.
	var tok_null := "BZMAG-88888888888888888888888888888888"
	var dir_null := root_dir.path_join(tok_null)
	DirAccess.make_dir_recursive_absolute(dir_null)
	var null_rec: Dictionary = JSON.parse_string(_make_valid_marker(workspace, dir_null, tok_null, 0, "PASS"))
	null_rec["process_id"] = null
	null_rec["verdict"] = null
	_write_text(dir_null.path_join(".bzmag-run.json"), JSON.stringify(null_rec))
	_write_text(dir_null.path_join("keep.txt"), "keep me")
	check(editor._read_verified_playtest_marker(dir_null).is_empty(),
		"A marker with null process/verdict fields is not accepted")

	# 9. A huge marker is refused by its FILE length before any read.
	var tok_huge := "BZMAG-99999999999999999999999999999999"
	var dir_huge := root_dir.path_join(tok_huge)
	DirAccess.make_dir_recursive_absolute(dir_huge)
	var huge := FileAccess.open(dir_huge.path_join(".bzmag-run.json"), FileAccess.WRITE)
	huge.seek(512 * 1024 * 1024)
	huge.store_8(0)
	huge.close()
	var peak_before := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	check(editor._read_verified_playtest_marker(dir_huge).is_empty(), "An oversized marker is refused")
	var peak_after := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	var huge_grew := (peak_after - peak_before) / 1048576.0
	check(huge_grew < 256.0, "An oversized marker is refused without being read (peak grew %.1f MiB)" % huge_grew)
	_write_text(dir_huge.path_join("keep.txt"), "keep me")

	# Run sweep
	editor._sweep_stale_playtest_runs(root_dir)

	# Assertions
	check(not DirAccess.dir_exists_absolute(dir_clean),
		"Cleanup removes verified owned completed run containing only whitelisted files")

	check(DirAccess.dir_exists_absolute(dir_mixed),
		"Cleanup preserves owned run folder when unknown user/diagnostic files remain")
	check(FileAccess.file_exists(dir_mixed.path_join("user_notes.txt")),
		"Cleanup preserves unrelated user_notes.txt inside owned run folder")
	check(FileAccess.file_exists(dir_mixed.path_join("diagnostic.dmp")),
		"Cleanup preserves diagnostic.dmp inside owned run folder")
	check(not FileAccess.file_exists(dir_mixed.path_join("playtest.json")),
		"Cleanup removes whitelisted playtest.json from completed owned run")

	check(DirAccess.dir_exists_absolute(dir_nomark) and FileAccess.file_exists(dir_nomark.path_join("playtest.json")) and FileAccess.file_exists(dir_nomark.path_join("unknown.sav")),
		"Cleanup leaves GUID-named folder with MISSING .bzmag-run.json completely untouched")

	check(DirAccess.dir_exists_absolute(dir_mal) and FileAccess.file_exists(dir_mal.path_join("playtest.json")) and FileAccess.file_exists(dir_mal.path_join("keep.txt")),
		"Cleanup leaves folder with MALFORMED .bzmag-run.json completely untouched")

	check(DirAccess.dir_exists_absolute(dir_mis) and FileAccess.file_exists(dir_mis.path_join("playtest.json")) and FileAccess.file_exists(dir_mis.path_join("foreign.txt")),
		"Cleanup leaves folder with MISMATCHED workspace .bzmag-run.json completely untouched")

	check(DirAccess.dir_exists_absolute(dir_live) and FileAccess.file_exists(dir_live.path_join("playtest.json")),
		"Cleanup leaves folder with ACTIVE owned process completely untouched")

	check(DirAccess.dir_exists_absolute(dir_game) and FileAccess.file_exists(dir_game.path_join("playtest.json")),
		"Cleanup leaves folder with staged game/ directory completely untouched")

	check(DirAccess.dir_exists_absolute(dir_null) and FileAccess.file_exists(dir_null.path_join("keep.txt")),
		"Cleanup leaves a folder whose marker has null fields untouched")
	check(DirAccess.dir_exists_absolute(dir_huge) and FileAccess.file_exists(dir_huge.path_join("keep.txt")),
		"Cleanup leaves a folder with an oversized marker untouched")

	# Repeated cleanup is idempotent and preserves all surviving user/unverified data
	editor._sweep_stale_playtest_runs(root_dir)
	check(FileAccess.file_exists(dir_mixed.path_join("user_notes.txt")) and FileAccess.file_exists(dir_nomark.path_join("unknown.sav")),
		"Repeated cleanup is idempotent and preserves unknown files")

	print("Playtest Cleanup Safety suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
