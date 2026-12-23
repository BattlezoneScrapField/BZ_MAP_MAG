extends SceneTree
## Focused favorites suite (SAIHANDOFF-2 W4: R14).
##
## Pins the safe contract: favorites are app-owned, persisted, deduplicated and
## bounded; Remove edits the list only and never calls a filesystem delete; missing
## folders stay removable with an explanation; the open picker is the embedded
## FileDialog the app controls, not an OS shell list.

const EditorScene := preload("res://editor.tscn")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-favorites")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("favorites.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	var linuxish := scratch.replace("\\", "/")

	var first_dir := scratch.path_join("My Favoriten")
	var long_dir := scratch.path_join("Долгая папка — 路径测试 — a rather long favorite folder name")
	DirAccess.make_dir_recursive_absolute(first_dir)
	DirAccess.make_dir_recursive_absolute(long_dir)
	var marker := first_dir.path_join("keep-me.txt")
	var marker_file := FileAccess.open(marker, FileAccess.WRITE)
	marker_file.store_string("the favorite list must never delete this file")
	marker_file.close()

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	for _i in 3:
		await process_frame

	# --- Add, dedupe and persist app-owned folders -----------------------------
	check(editor.add_favorite(first_dir), "a folder can be added to the app favorite list")
	check(not editor.add_favorite(first_dir), "adding the same folder twice is refused")
	check(editor.add_favorite(long_dir), "a long Unicode folder path can be favorited")
	var favorites: Array[String] = editor.get_favorites()
	check(favorites.size() == 2, "the list holds both folders (%d)" % favorites.size())
	editor.refresh_favorites_ui()
	check(editor.favorites_option.item_count == 2 and not editor.favorites_option.disabled,
		"the app favorites selector lists the persisted folders")
	check(not editor.favorites_open_button.disabled and not editor.favorites_remove_button.disabled,
		"Open/Remove are enabled while a favorite exists")
	var store := ConfigFile.new()
	check(store.load(cfg_path) == OK, "the settings file is readable")
	var stored: Variant = store.get_value("favorites", "paths", [])
	var stored_size := 0
	if stored is PackedStringArray:
		var packed: PackedStringArray = stored
		stored_size = packed.size()
	elif stored is Array:
		var plain: Array = stored
		stored_size = plain.size()
	check(stored_size == 2, "both favorites are written under favorites/paths (got %d)" % stored_size)

	# --- The open picker is the app's embedded FileDialog ----------------------
	check(not editor.open_dialog.use_native_dialog,
		"the map open picker is the embedded FileDialog whose list the app controls")
	check(editor.game_picker.use_native_dialog,
		"OS-native pickers remain separate entries the app does not pretend to own")

	# --- Remove edits the list only, never the filesystem ----------------------
	check(editor.remove_favorite(first_dir.replace("\\", "/")) or editor.remove_favorite(first_dir),
		"Remove finds and removes the favorite")
	check(DirAccess.dir_exists_absolute(first_dir), "Remove never deletes the favorite folder")
	check(FileAccess.file_exists(marker), "Remove never deletes a file inside the folder")
	check(editor.get_favorites().size() == 1, "the list shrinks by exactly one entry")
	check(not editor.remove_favorite(first_dir) and not editor.remove_favorite(first_dir.replace("\\", "/")),
		"removing an absent favorite is a safe no-op")

	# --- Missing folders stay visible and removable with an explanation --------
	var missing := scratch.path_join("missing-folder")
	check(not DirAccess.dir_exists_absolute(missing), "the missing favorite fixture does not exist")
	check(editor.add_favorite(missing), "a missing folder can still be remembered")
	editor.refresh_favorites_ui()
	var missing_norm := missing.replace("\\", "/")
	var found := -1
	for i in editor.favorites_option.item_count:
		var item_text := String(editor.favorites_option.get_item_metadata(i))
		if item_text == missing or item_text == missing_norm:
			found = i
	check(found >= 0, "the missing folder appears in the app list")
	if found >= 0:
		editor.favorites_option.select(found)
	editor.open_selected_favorite()
	check(editor.status.text.contains("no longer exists"),
		"opening a missing favorite explains it instead of crashing (got '%s')" % editor.status.text)
	check(editor.remove_favorite(missing) or editor.remove_favorite(missing_norm),
		"the missing favorite can still be removed")

	# --- The list is bounded ----------------------------------------------------
	for i in 20:
		editor.add_favorite(linuxish + "/bound-%02d" % i)
	check(editor.get_favorites().size() == editor.FAVORITES_MAX,
		"favorites stay bounded at %d entries (got %d)" % [editor.FAVORITES_MAX, editor.get_favorites().size()])
	check(editor.get_favorites().back() == linuxish + "/bound-19", "the newest favorite is kept")

	# --- Empty list disables the controls --------------------------------------
	for path: String in editor.get_favorites():
		editor.remove_favorite(path)
	editor.refresh_favorites_ui()
	check(editor.favorites_option.item_count == 0 and editor.favorites_option.disabled,
		"an empty list disables the selector")
	check(editor.favorites_open_button.disabled and editor.favorites_remove_button.disabled,
		"an empty list disables Open and Remove")

	# --- A hand-edited list with non-textual entries is skipped ---------------
	var corrupt := FileAccess.open(cfg_path, FileAccess.WRITE)
	corrupt.store_string("[favorites]\npaths = [null, 5, {\"x\": 1}, \"%s\", \"%s\"]\n" % [linuxish + "/valid-a", linuxish + "/valid-b"])
	corrupt.close()
	var rescued: Array[String] = editor.get_favorites()
	check(rescued.size() == 2 and rescued.has(linuxish + "/valid-a") and rescued.has(linuxish + "/valid-b"),
		"a favorites list with non-textual entries keeps only its text paths (%d)" % rescued.size())

	print("Favorites suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
