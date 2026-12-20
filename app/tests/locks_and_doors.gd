extends SceneTree
## Stage 6 (Locks and doors): path, lock, untrusted-project and bounded-decode
## regressions. Usage:
##   godot --headless --path app --script res://tests/locks_and_doors.gd -- <scratch_dir> <brave_bzn>
##
## The test owns only the scratch tree given on the command line. It never
## deletes user data or repository files.

const Snapshots := preload("res://bridge/snapshots.gd")
const AutoSaveStore := preload("res://core/autosave_store.gd")
const NativeAssets := preload("res://formats/native_assets.gd")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const CompatibilityEngine := preload("res://core/compatibility_engine.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const MaskPresets := preload("res://core/mask_presets.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _write_text(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


func _make_lock_dir(dir_path: String, owner_text: String, extra_keep: bool) -> bool:
	if DirAccess.make_dir_recursive_absolute(dir_path) != OK:
		return false
	if not _write_text(dir_path.path_join("owner"), owner_text):
		return false
	if extra_keep and not _write_text(dir_path.path_join("keep.txt"), "user data"):
		return false
	return true


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Usage: locks_and_doors.gd -- <scratch_dir> <brave_bzn>")
		quit(2)
		return
	var scratch := String(args[0])
	var fixture_bzn := String(args[1])
	if DirAccess.make_dir_recursive_absolute(scratch) != OK:
		printerr("Could not create scratch dir")
		quit(2)
		return

	# 1a. A foreign directory that merely has our target-lock name and an
	# `owner` file plus extra content must never be recursively deleted by a
	# failed lock acquisition.
	var target := scratch.path_join("victim.bzmag")
	var foreign_lock := scratch.path_join(".victim.bzmag.lock")
	check(_make_lock_dir(foreign_lock, "{\"schema\":1,\"pid\":999999,\"token\":\"foreign\"}", true),
		"lock fixture: foreign target lock created")
	var snap := Snapshots.new()
	var acquired := snap._acquire_target_lock(target)
	if not acquired.is_empty():
		snap._release_target_lock(acquired)
	check(acquired.is_empty() and FileAccess.file_exists(foreign_lock.path_join("owner"))
		and FileAccess.file_exists(foreign_lock.path_join("keep.txt")),
		"foreign target lock directory is refused and its files survive acquisition")

	# 1b. Sweeping must reclaim a matching valid released lock (owner only),
	# but never a foreign lock directory with extra files or an invalid owner.
	var own_lock := scratch.path_join(".released.bzmag.lock")
	check(_make_lock_dir(own_lock, "{\"schema\":1,\"pid\":999999,\"token\":\"old\"}", false),
		"lock fixture: released lock created")
	var foreign_sweep := scratch.path_join(".precious.bzmag.lock")
	check(_make_lock_dir(foreign_sweep, "{\"schema\":1,\"pid\":999999,\"token\":\"foreign\"}", true),
		"lock fixture: foreign sweep lock created")
	var invalid_owner := scratch.path_join(".notours.bzmag.lock")
	check(_make_lock_dir(invalid_owner, "this is not a lock record", false),
		"lock fixture: invalid owner lock created")
	Snapshots.new().sweep_abandoned_stages(scratch)
	check(not DirAccess.dir_exists_absolute(own_lock),
		"released valid target lock is reclaimed by sweep")
	check(DirAccess.dir_exists_absolute(foreign_sweep) and FileAccess.file_exists(foreign_sweep.path_join("keep.txt"))
		and FileAccess.file_exists(foreign_sweep.path_join("owner")),
		"sweep preserves a foreign named .bzmag.lock tree with extra data")
	check(DirAccess.dir_exists_absolute(invalid_owner) and FileAccess.file_exists(invalid_owner.path_join("owner")),
		"sweep preserves a .bzmag.lock directory whose owner is not our record")

	# 1c. AutoSaveStore publish lock: a foreign `.publish-lock` with extra files
	# is not ours and must survive; a valid released owner-only lock is reclaimed.
	var pub_root := scratch.path_join("pub-foreign")
	DirAccess.make_dir_recursive_absolute(pub_root)
	var pub_lock := pub_root.path_join(".publish-lock")
	check(_make_lock_dir(pub_lock, "{\"pid\":999999,\"token\":\"foreign\"}", true),
		"lock fixture: foreign publish lock created")
	var pub_store := AutoSaveStore.new()
	var pub_got := pub_store._acquire_publish_lock(pub_root, 1)
	if pub_got:
		pub_store._release_publish_lock()
	check(not pub_got and FileAccess.file_exists(pub_lock.path_join("keep.txt"))
		and FileAccess.file_exists(pub_lock.path_join("owner")),
		"foreign .publish-lock tree with extra data is refused and preserved")
	var pub_clean_root := scratch.path_join("pub-clean")
	DirAccess.make_dir_recursive_absolute(pub_clean_root)
	var pub_clean_lock := pub_clean_root.path_join(".publish-lock")
	check(_make_lock_dir(pub_clean_lock, "{\"pid\":999999,\"token\":\"released\"}", false),
		"lock fixture: released publish lock created")
	var pub_store2 := AutoSaveStore.new()
	var pub_got2 := pub_store2._acquire_publish_lock(pub_clean_root, 5)
	if pub_got2:
		pub_store2._release_publish_lock()
	check(pub_got2, "valid released .publish-lock is reclaimed by the next acquisition")

	# 1d. Mask preset library lock: wrong purpose/root or extra files are foreign.
	var preset_root := scratch.path_join("preset-foreign")
	DirAccess.make_dir_recursive_absolute(preset_root)
	var presets := MaskPresets.new()
	presets.root = preset_root
	var preset_lock := preset_root.path_join(MaskPresets.LOCK_DIR_NAME)
	DirAccess.make_dir_recursive_absolute(preset_lock)
	_write_text(preset_lock.path_join("owner.json"),
		"{\"pid\":999999,\"created_unix\":1,\"purpose\":\"other\",\"root\":\"elsewhere\"}")
	_write_text(preset_lock.path_join("keep.txt"), "user data")
	check(not presets._break_stale_lock(preset_lock)
		and FileAccess.file_exists(preset_lock.path_join("owner.json"))
		and FileAccess.file_exists(preset_lock.path_join("keep.txt")),
		"foreign preset-library lock with a mismatched purpose and extra data is preserved")
	var preset_clean_root := scratch.path_join("preset-clean")
	DirAccess.make_dir_recursive_absolute(preset_clean_root)
	var presets_clean := MaskPresets.new()
	presets_clean.root = preset_clean_root
	var preset_clean_lock := preset_clean_root.path_join(MaskPresets.LOCK_DIR_NAME)
	DirAccess.make_dir_recursive_absolute(preset_clean_lock)
	_write_text(preset_clean_lock.path_join("owner.json"),
		JSON.stringify({"pid": 999999, "created_unix": 1, "purpose": "preset-library", "root": preset_clean_root}))
	check(presets_clean._break_stale_lock(preset_clean_lock) and not DirAccess.dir_exists_absolute(preset_clean_lock),
		"our own stale preset-library lock is still reclaimed")

	# 1e. Windows device and illegal characters in recovery member names.
	check(not RecoveryState.safe_package_name("CON.tar.bzn")
		and not RecoveryState.safe_package_name("NUL.any.bzn")
		and not RecoveryState.safe_package_name("bad?.bzn")
		and not RecoveryState.safe_package_name("bad*.bzn")
		and not RecoveryState.safe_package_name("bad\nname.bzn")
		and RecoveryState.safe_package_name("braveliltoaster.bzn"),
		"recovery member names reject Windows device aliases and illegal characters")

	# 2. Image decode gate: a tiny valid PNG whose header declares more than
	# 4096 pixels in one dimension must be refused before Godot materializes it.
	var ok_png := scratch.path_join("ok.png")
	var ok_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	ok_img.fill(Color(0.2, 0.4, 0.6, 1.0))
	check(ok_img.save_png(ok_png) == OK, "image fixture: normal PNG saved")
	check(NativeAssets.read_image("", ok_png) != null, "normal 128px PNG still decodes")
	var big_png := scratch.path_join("big.png")
	var big_img := Image.create(4097, 2, false, Image.FORMAT_RGBA8)
	big_img.fill(Color(0.2, 0.4, 0.6, 1.0))
	check(big_img.save_png(big_png) == OK, "image fixture: oversized PNG saved")
	check(NativeAssets.read_image("", big_png) == null,
		"PNG wider than the 4096px decode bound is refused by header before decode")

	# 3. Untrusted project files: tile texture overrides and base object labels
	# loaded from JSON get the same validation as their live editor setters.
	var map_dir := scratch.path_join("map")
	DirAccess.make_dir_recursive_absolute(map_dir)
	var fixture_dir := fixture_bzn.get_base_dir()
	var fixture_name := fixture_bzn.get_file()
	for fname in DirAccess.get_files_at(fixture_dir):
		if fname.to_lower().get_basename() != fixture_name.to_lower().get_basename() \
				and fname.to_lower() != fixture_name.to_lower().get_basename() + "_load.dds":
			continue
		DirAccess.copy_absolute(fixture_dir.path_join(fname), map_dir.path_join(fname))
	var copied_bzn := map_dir.path_join(fixture_name)
	var doc := Document.new()
	check(doc.open(copied_bzn), "project fixture: map opens: " + doc.error)
	if doc.package != null and doc.package.objects.size() > 0:
		var base_project := scratch.path_join("base.bzmag")
		check(Snapshots.new().save_project(doc, base_project), "project fixture: base project saved")
		var base_text := FileAccess.get_file_as_string(base_project)
		var parsed: Variant = JSON.parse_string(base_text)
		check(parsed is Dictionary, "project fixture: base project JSON parses")
		if parsed is Dictionary:
			var recorded_source := String((parsed as Dictionary).get("source", ""))
			var bad_tex := (parsed as Dictionary).duplicate(true)
			bad_tex["tileTextureEdits"] = {"0": "bad\"\n[Texture]\nTileTexture1 = \"x.dds\""}
			var bad_tex_path := scratch.path_join("bad-tile.bzmag")
			_write_text(bad_tex_path, JSON.stringify(bad_tex))
			var opened_bad_tex := Document.new()
			check(not opened_bad_tex.open(bad_tex_path),
				"malicious tileTextureEdits with quotes/newlines is refused on project load")
			var good_tex := (parsed as Dictionary).duplicate(true)
			good_tex["tileTextureEdits"] = {"0": "custom_tile.dds"}
			# Keep the source relative to the new project file's folder.
			good_tex["source"] = map_dir.path_join(fixture_name)
			var good_tex_path := scratch.path_join("good-tile.bzmag")
			_write_text(good_tex_path, JSON.stringify(good_tex))
			var opened_good_tex := Document.new()
			check(opened_good_tex.open(good_tex_path) and opened_good_tex.effective_tile_texture(0) == "custom_tile.dds",
				"valid custom tile texture override still loads")
			var bad_label := (parsed as Dictionary).duplicate(true)
			bad_label["source"] = map_dir.path_join(fixture_name)
			bad_label["objectLabelEdits"] = {"0": "bad\nlabel"}
			var bad_label_path := scratch.path_join("bad-label.bzmag")
			_write_text(bad_label_path, JSON.stringify(bad_label))
			var opened_bad_label := Document.new()
			check(not opened_bad_label.open(bad_label_path),
				"non-ASCII/control object label edit is refused on project load")
			check(not recorded_source.is_empty(), "project fixture: source recorded")

		# 4. A malicious BZN mission DLL name is a path traversal candidate in
		# compatibility/export joins; same-length replacement keeps the binary
		# record framing intact while changing only the name bytes.
		var dll_name := String(doc.package.mission_dll).strip_edges()
		if dll_name.length() >= 11:
			var bad_dll := "..\\evil.dll" if dll_name.length() == 11 else ("..\\" + "x".repeat(dll_name.length() - 12) + "\\evil.dll")
			if bad_dll.length() == dll_name.length():
				var evil_dir := scratch.path_join("evil-map")
				DirAccess.make_dir_recursive_absolute(evil_dir)
				for fname in DirAccess.get_files_at(fixture_dir):
					if fname.to_lower().get_basename() != fixture_name.to_lower().get_basename() \
							and fname.to_lower() != fixture_name.to_lower().get_basename() + "_load.dds":
						continue
					DirAccess.copy_absolute(fixture_dir.path_join(fname), evil_dir.path_join(fname))
				var evil_bzn_path := evil_dir.path_join(fixture_name)
				var source_bytes := FileAccess.get_file_as_bytes(evil_bzn_path)
				var needle := dll_name.to_ascii_buffer()
				var replacement := bad_dll.to_ascii_buffer()
				var mutated := PackedByteArray()
				var cursor := 0
				var hits := 0
				for i in range(0, source_bytes.size() - needle.size() + 1):
					if source_bytes.slice(i, i + needle.size()) != needle:
						continue
					mutated.append_array(source_bytes.slice(cursor, i))
					mutated.append_array(replacement)
					cursor = i + needle.size()
					hits += 1
					break
				if hits > 0:
					mutated.append_array(source_bytes.slice(cursor))
					var writer_file := FileAccess.open(evil_bzn_path, FileAccess.WRITE)
					writer_file.store_buffer(mutated)
					writer_file.close()
					var evil_pkg := Package.new()
					check(not evil_pkg.open(evil_bzn_path) and evil_pkg.error.contains("mission DLL"),
						"malicious BZN mission DLL traversal is refused by package open: " + evil_pkg.error)
					var evil_doc := Document.new()
					check(not evil_doc.open(evil_bzn_path) and evil_doc.error.contains("mission DLL"),
						"malicious BZN mission DLL traversal is refused by document open: " + evil_doc.error)
					var evil_compat := CompatibilityEngine.evaluate_bzn_path(evil_bzn_path, ModRegistry.new(), "stock", "blank")
					check(not bool(evil_compat.get("valid", true)) and String(evil_compat.get("error", "")).contains("mission DLL"),
						"malicious BZN mission DLL traversal is refused by compatibility preflight: " + String(evil_compat.get("error", "")))


	print("Lock and door boundary checks complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
