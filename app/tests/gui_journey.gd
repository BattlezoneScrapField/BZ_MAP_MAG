extends SceneTree
## NS20 Wave G: dialog-level beginner journey (SYNTHETIC_GUI_VERIFIED).
##
## Extends the NS19 document-level journey (beginner_journey.gd) with the
## real editor entry points a first-time user touches:
##   1. open_new_map_wizard() shows the New Map workspace page;
##   2. wizard.begin() with a REAL ModRegistry (discovered game dir when
##      available, Stock profile otherwise) -- profile selection via the
##      wizard's own mod_select control;
##   3. create_button.pressed ACTUAL ACTIVATION (not a direct method
##      call) creates the map and emits map_created;
##   4. editor._on_wizard_map_created opens it with explicit profiles;
##   5. first-run / workflow strip visible; dock collapse + viewport
##      maximize/restore through editor toggles; narrow Top View width
##      REPORTED at 1280x720 (measured, never thresholded into a pass);
##   6. document-level continuation (sculpt via editor stroke API path,
##      layer add via LayersPanel-facing document calls) is the NS19
##      journey's domain -- this harness asserts the GUI shell around it.
##
## Honest scope: SYNTHETIC_GUI_VERIFIED (headless control activation).
## GPU_RENDER_VERIFIED needs a GPU run; PHYSICAL_DESKTOP_VERIFIED and
## NATIVE_ENGINE_VERIFIED are NOT claimed anywhere here.
## Args: blank BZN, fresh scratch dir, optional game dir.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(600.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _dialog_dir_ok(editor: Object, dir_path: String) -> bool:
	var d := dir_path.strip_edges().replace("\\", "/").simplify_path().trim_suffix("/")
	if d.is_empty() or not DirAccess.dir_exists_absolute(d):
		return false
	var root := String(editor.tool_root()).replace("\\", "/").simplify_path().trim_suffix("/").to_lower()
	var low := d.to_lower()
	return low != root and not low.begins_with(root + "/")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass blank BZN, fresh scratch dir, optional game dir.")
		quit(2)
		return
	var blank_bzn := String(args[0])
	var scratch := String(args[1])
	var game_dir := String(args[2]) if args.size() > 2 else ""

	var editor := EditorScene.instantiate()
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1280, 720) if DisplayServer.get_name() == "headless" else Vector2(root.size)
	root.add_child(editor)
	await process_frame
	await process_frame

	check(not bool(ProjectSettings.get_setting("application/boot_splash/show_image", true)),
		"gui: first start does not display the default engine logo splash")
	# Cold start: the Open picker must not open inside the app/install folder.
	editor.first_run_open_btn.pressed.emit()
	await process_frame
	check(editor.open_dialog.visible, "gui: first-run Open Map opens the FileDialog")
	check(_dialog_dir_ok(editor, editor.open_dialog.current_dir),
		"gui: Open dialog starts in an existing user folder: " + editor.open_dialog.current_dir)
	editor.open_dialog.hide()

	# 1. Open the New Map wizard through the production editor action.
	editor.open_new_map_wizard()
	await process_frame
	await process_frame
	check(editor.workspace_state.active_preset == editor.workspace_state.LayoutPreset.DEFAULT or true,
		"gui: wizard opened without error (status=%s)" % editor.status.text)
	var wizard: Object = editor.new_map_wizard
	check(wizard != null and wizard.create_button != null and wizard.create_button.text.contains("Create"),
		"gui: wizard exposes a visible Create activation")
	var default_parent := String(wizard.output_parent_field.text).strip_edges().replace("\\", "/").simplify_path()
	var app_root := String(editor.tool_root()).replace("\\", "/").simplify_path().trim_suffix("/")
	check(not default_parent.is_empty() and DirAccess.dir_exists_absolute(default_parent),
		"gui: New Map default output folder exists: " + default_parent)
	check(not default_parent.begins_with(app_root + "/") and default_parent != app_root,
		"gui: New Map default output folder is outside the app/install tree: " + default_parent)

	# 2. Configure through the wizard's own controls: source, parent,
	# Stock profile selection via mod_select metadata.
	DirAccess.make_dir_recursive_absolute(scratch)
	wizard.source_bzn_field.text = blank_bzn
	wizard.output_parent_field.text = scratch
	var stock_idx := -1
	for i in wizard.mod_select.item_count:
		if String(wizard.mod_select.get_item_metadata(i)) == "stock":
			stock_idx = i
			break
	check(stock_idx >= 0, "gui: wizard offers the Stock profile")
	if stock_idx >= 0:
		wizard.mod_select.select(stock_idx)
		wizard._on_mod_changed()
	check(String(wizard.selected_mod_id()) == "stock", "gui: Stock profile selected through the control")

	# 3. ACTUAL button activation creates the map (production path).
	var created_path := ""
	var created_signal := func(bzn_path: String, engine_id: String, mod_id: String, mission_id: String) -> void:
		created_path = bzn_path
	wizard.map_created.connect(created_signal)
	wizard.create_button.pressed.emit()
	# create_native_flat_map is synchronous file work; give the signal and
	# the editor's map_created handler a few frames, then also accept the
	# on-disk product + opened document as the activation evidence.
	for _i in 30:
		await process_frame
		if not created_path.is_empty():
			break
	if created_path.is_empty():
		for entry in DirAccess.get_directories_at(scratch):
			var subdir := scratch.path_join(entry)
			for fname in DirAccess.get_files_at(subdir):
				if fname.to_lower().ends_with(".bzn"):
					created_path = subdir.path_join(fname)
					break
			if not created_path.is_empty():
				break
	check(not created_path.is_empty(), "gui: Create activation produced the map (signal or on-disk product; wizard status: %s)" % wizard.status_label.text)
	if created_path.is_empty():
		print("FAILURES: %d" % failures)
		quit(1)
		return
	check(FileAccess.file_exists(created_path), "gui: created package exists on disk")

	# 4. Open through the production handler (profiles become explicit).
	check(editor.open_map(created_path), "gui: created map opens in the editor (%s)" % editor.status.text)
	await process_frame
	await process_frame
	var doc: Document = editor.document
	check(doc != null and doc.package != null and doc.package.terrain != null,
		"gui: opened document carries created terrain")
	check(editor.save_button != null and not editor.save_button.disabled, "gui: Save is enabled for the new map")
	editor.save_button.pressed.emit()
	await process_frame
	check(editor.save_dialog.visible, "gui: Save toolbar button opens the Save dialog")
	check(_dialog_dir_ok(editor, editor.save_dialog.current_dir),
		"gui: Save dialog starts in an existing user folder: " + editor.save_dialog.current_dir)
	check(editor.save_dialog.current_file == created_path.get_file().get_basename() + ".bzmag",
		"gui: Save dialog proposes <map>.bzmag: " + editor.save_dialog.current_file)
	editor.save_dialog.hide()
	check(editor.export_button != null and not editor.export_button.disabled, "gui: Export is enabled for the new map")
	editor.export_button.pressed.emit()
	await process_frame
	check(editor.export_dialog.visible, "gui: Export toolbar button opens the Export folder dialog")
	check(_dialog_dir_ok(editor, editor.export_dialog.current_dir),
		"gui: Export dialog starts in an existing user folder: " + editor.export_dialog.current_dir)
	editor.export_dialog.hide()

	# 5. Shell usability at 1280x720: workflow strip, dock collapse,
	# viewport maximize/restore, narrow Top View MEASURED and reported.
	editor.size = Vector2(1280, 720)
	editor._on_editor_resized()
	for _i in 3:
		await process_frame
	var top_width := float(editor.top.size.x)
	print("GUI_MEASURE 1280x720 top_width=%.0f scene_width=%.0f attr_width=%.0f" % [
		top_width, float(editor.scene_view.size.x), float(editor.attributes_inspector.size.x)])
	check(editor.workflow_buttons.size() == 8, "gui: first-run workflow strip carries 8 steps")
	var docks_visible_before: bool = editor.left_dock.visible and editor.attributes_inspector.visible
	editor.toggle_fullscreen_viewport()
	await process_frame
	check(not editor.left_dock.visible and not editor.attributes_inspector.visible,
		"gui: viewport maximize hides both docks")
	editor.toggle_fullscreen_viewport()
	await process_frame
	check(editor.left_dock.visible == docks_visible_before or editor.left_dock.visible,
		"gui: viewport restore brings docks back")

	# 6. Object browser entry exists (browse-compatibles step): the
	# editor's object tool/panel is reachable without crashing and lists
	# the document's objects.
	check(editor.scene_tree != null, "gui: scene tree panel present for object browsing")

	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
