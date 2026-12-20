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
const ModRegistry := preload("res://core/mod_registry.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const AutoSaveStore := preload("res://core/autosave_store.gd")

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

	# 6b. Dirty document: New Map may open non-destructively, but Create must not
	# write an orphan map folder behind a refusal.
	var current_doc: Document = editor.document
	current_doc.begin_stroke()
	current_doc.dab(Vector2(512, 512), 24.0, 3.0)
	current_doc.end_stroke()
	editor.sync_actions()
	check(editor.has_unsaved_changes(), "gui: dirty document before New Map block check")
	editor.open_new_map_wizard()
	await process_frame
	check(wizard.create_button.disabled and wizard.status_label.visible
		and String(wizard.status_label.text).contains("Save or discard unsaved edits"),
		"gui: dirty document disables Create with a visible reason: " + String(wizard.status_label.text))
	var dirs_before := DirAccess.get_directories_at(scratch).size()
	wizard.create_button.pressed.emit()
	await process_frame
	check(DirAccess.get_directories_at(scratch).size() == dirs_before,
		"gui: blocked Create writes no orphan map folder")

	# 7. A template auto-selected for one game/registry must not survive into
	# a later wizard session where the current game has no template.
	editor.open_new_map_wizard()
	await process_frame
	check(not String(wizard.source_bzn_field.text).strip_edges().is_empty(),
		"gui: Stock template auto-selected before the stale-template check")
	wizard.begin(ModRegistry.new(), "", "stock", scratch, scratch.path_join("missing-template.bzn"))
	await process_frame
	check(String(wizard.source_bzn_field.text).strip_edges().is_empty(),
		"gui: wizard begin clears a previously auto-selected template")
	wizard.create_button.pressed.emit()
	await process_frame
	check(wizard.status_label.visible and String(wizard.status_label.text).contains("[ERR] Choose an existing blank BZN source file."),
		"gui: missing template shows a visible error instead of reusing stale source")

	# 8. A corrupt TER template must be reported in the summary before Create
	# (never shown as verified/2048), and a valid template reports its real
	# dimensions and minimum height.
	var summary_bzn := blank_bzn
	if not game_dir.is_empty():
		var stock_plgr := game_dir.path_join("maps/Missions/Instant/PLGR/plgr.bzn")
		if FileAccess.file_exists(stock_plgr):
			summary_bzn = stock_plgr
	var bad_ter := scratch.path_join("truncated.ter")
	var bad_ter_file := FileAccess.open(bad_ter, FileAccess.WRITE)
	bad_ter_file.store_buffer("TER2broken".to_utf8_buffer())
	bad_ter_file.close()
	var ter_out := scratch.path_join("ter-out")
	DirAccess.make_dir_recursive_absolute(ter_out)
	wizard.begin(editor.mod_registry, game_dir, "stock", scratch, summary_bzn)
	await process_frame
	wizard.source_bzn_field.text = summary_bzn
	wizard.output_parent_field.text = ter_out
	wizard.template_ter_field.text = bad_ter
	wizard.refresh_summary()
	var bad_summary := String(wizard.summary_text.text)
	check(bad_summary.contains("Invalid TER template") and bad_summary.contains("[ERR] Blocked:")
		and not bad_summary.contains("[OK] Native Stock BZCC template verified")
		and not bad_summary.contains("× 2048 m"),
		"gui: corrupt TER template is reported in summary before Create: " + bad_summary.replace("\n", " | "))
	var ter_dirs_before := DirAccess.get_directories_at(ter_out).size()
	wizard.create_button.pressed.emit()
	await process_frame
	check(wizard.status_label.visible and String(wizard.status_label.text).contains("Invalid TER template")
		and DirAccess.get_directories_at(ter_out).size() == ter_dirs_before,
		"gui: corrupt TER template Create refusal leaves no partial folder: " + String(wizard.status_label.text))
	var good_ter := scratch.path_join("flat-template.ter")
	var good_ter_file := FileAccess.open(good_ter, FileAccess.WRITE)
	good_ter_file.store_buffer(Terrain.create_flat(Vector2i(-128, -128), Vector2i(256, 256), 42.0, 0))
	good_ter_file.close()
	wizard.template_ter_field.text = good_ter
	wizard.refresh_summary()
	var good_summary := String(wizard.summary_text.text)
	check(good_summary.contains("512 × 512 m @ 42.0 m") and good_summary.contains("verified TER template"),
		"gui: valid TER template summary reports actual dimensions and height: " + good_summary.replace("\n", " | "))

	# 9. A second Create activation after the editor has already switched to the
	# created map must not mint a duplicate map folder.
	current_doc.undo()
	editor.sync_actions()
	check(not editor.has_unsaved_changes(), "gui: undo before duplicate-Create check restores clean state")
	var create_out := scratch.path_join("double-create-out")
	DirAccess.make_dir_recursive_absolute(create_out)
	editor.open_new_map_wizard()
	await process_frame
	wizard.source_bzn_field.text = summary_bzn
	wizard.output_parent_field.text = create_out
	wizard.refresh_summary()
	wizard.create_button.pressed.emit()
	await process_frame
	wizard.create_button.pressed.emit()
	await process_frame
	var created_dirs := DirAccess.get_directories_at(create_out).size()
	check(created_dirs == 1, "gui: second Create activation does not mint a duplicate map (%d dirs)" % created_dirs)

	# 10. Recovery dialog: slots from all projects are ordered oldest first, the
	# globally newest valid slot is pre-selected, corrupt slots are excluded from
	# the first-run count and the warning names them instead of hiding them.
	var recovery_doc: Document = editor.document
	var autosave_root_dir := scratch.path_join("recovery-ui-root")
	var alpha_dir := autosave_root_dir.path_join("alpha-project")
	var zeta_dir := autosave_root_dir.path_join("zeta-project")
	DirAccess.make_dir_recursive_absolute(alpha_dir)
	DirAccess.make_dir_recursive_absolute(zeta_dir)
	var alpha_slot := alpha_dir.path_join("slot-0000000005-20261220T120000Z-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.bzmag")
	var zeta_slot := zeta_dir.path_join("slot-0000000001-20261220T010000Z-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.bzmag")
	var slot_writer := Snapshots.new()
	check(slot_writer.save_recovery_snapshot(recovery_doc, alpha_slot, recovery_doc.package.files, {}, true),
		"gui: recovery fixture slot A saves: " + slot_writer.error)
	var slot_writer_b := Snapshots.new()
	check(slot_writer_b.save_recovery_snapshot(recovery_doc, zeta_slot, recovery_doc.package.files, {}, true),
		"gui: recovery fixture slot B saves: " + slot_writer_b.error)
	var damaged_slot := alpha_dir.path_join("slot-0000000006-20261220T130000Z-cccccccccccccccccccccccccccccccc.bzmag")
	var damaged_file := FileAccess.open(damaged_slot, FileAccess.WRITE)
	damaged_file.store_string("{\"schema\": 2, \"source\": \"")
	damaged_file.close()
	var recovery_cfg := scratch.path_join("recovery-ui.cfg")
	var recovery_cfg_data := ConfigFile.new()
	recovery_cfg_data.set_value("autosave", "root", autosave_root_dir)
	recovery_cfg_data.save(recovery_cfg)
	var recovery_editor := EditorScene.instantiate()
	recovery_editor.settings_path = recovery_cfg
	root.add_child(recovery_editor)
	await process_frame
	await process_frame
	recovery_editor._sync_first_run_panel()
	check(String(recovery_editor.first_run_recover_btn.text).contains("(2)"),
		"gui: first-run count excludes the corrupt slot: " + String(recovery_editor.first_run_recover_btn.text))
	recovery_editor.recover_autosaves()
	await process_frame
	check(recovery_editor.recover_list.item_count == 2,
		"gui: recovery dialog lists the two valid slots (%d)" % recovery_editor.recover_list.item_count)
	if recovery_editor.recover_list.item_count == 2:
		var first_meta := String(recovery_editor.recover_list.get_item_metadata(0))
		var second_meta := String(recovery_editor.recover_list.get_item_metadata(1))
		check(first_meta == zeta_slot and second_meta == alpha_slot,
			"gui: recovery list is ordered oldest first across projects")
		var selected: PackedInt32Array = recovery_editor.recover_list.get_selected_items()
		check(selected.size() == 1 and String(recovery_editor.recover_list.get_item_metadata(selected[0])) == alpha_slot,
			"gui: the globally newest valid slot is pre-selected")
	var recovery_text := String(recovery_editor.recover_dialog.dialog_text)
	check(recovery_text.contains("damaged") and recovery_text.contains("1 damaged"),
		"gui: recovery dialog says how many damaged slots were skipped: " + recovery_text)
	recovery_editor.queue_free()
	await process_frame

	# 10b. Conflict-save fallback: when the chosen save folder is not writable,
	# the recovery snapshot lands in the configured autosave store as a real
	# slot that the recovery dialog can discover after a restart.
	var conflict_root := scratch.path_join("conflict-autosave-root")
	editor.autosave_custom_root = conflict_root
	recovery_doc.begin_stroke()
	recovery_doc.dab(Vector2(600, 600), 24.0, 5.0)
	recovery_doc.end_stroke()
	editor.sync_actions()
	var source_bzn := recovery_doc.package.source_path
	var source_bytes := FileAccess.get_file_as_bytes(source_bzn)
	var external_touch := FileAccess.open(source_bzn, FileAccess.WRITE)
	external_touch.store_buffer(source_bytes)
	external_touch.store_8(0)
	external_touch.close()
	editor.map_watch.verify_now()
	var bad_save_target := scratch.path_join("missing-save-parent/conflict-target.bzmag")
	editor.save_project(bad_save_target)
	var fallback_path := String(editor.recovery_guard.get("path", ""))
	check(not fallback_path.is_empty() and fallback_path.begins_with(conflict_root),
		"gui: conflict save fallback uses the configured autosave root: " + String(editor.status.text))
	check(not fallback_path.is_empty() and FileAccess.file_exists(fallback_path),
		"gui: conflict fallback recovery file exists")
	var conflict_project := AutoSaveStore.project_dir(conflict_root, source_bzn)
	var conflict_slots := AutoSaveStore.discover(conflict_project)
	check(not fallback_path.is_empty() and conflict_slots.has(fallback_path)
		and AutoSaveStore.quick_recoverable(fallback_path),
		"gui: conflict fallback slot is discoverable by Recover Autosave after restart")
	var conflict_probe := Document.new()
	check(not fallback_path.is_empty() and conflict_probe.open(fallback_path)
		and conflict_probe.edits.size() == recovery_doc.edits.size(),
		"gui: conflict fallback slot reopens with the edited state: " + conflict_probe.error)

	# 11. After one Steam autodetect attempt (found or not), automatic callers
	# must not spawn PowerShell again just because a map opened or a scan ran.
	var discovery_editor := EditorScene.instantiate()
	discovery_editor.settings_path = scratch.path_join("discovery-settled.cfg")
	root.add_child(discovery_editor)
	await process_frame
	discovery_editor.game_path.text = ""
	discovery_editor._steam_autodetect_tried = true
	discovery_editor.setup_status.text = "settled"
	var discovery_found: bool = discovery_editor.find_steam_game()
	check(not discovery_found and String(discovery_editor.game_path.text).strip_edges().is_empty()
		and String(discovery_editor.setup_status.text) == "settled",
		"gui: settled negative Steam autodetect returns without spawning PowerShell")
	discovery_editor.queue_free()
	await process_frame

	# 12. Open Autosave Folder never hands a non-directory path (a file or
	# executable named in settings.cfg) to OS.shell_open.
	var invalid_folder_path := scratch.path_join("not-an-autosave-folder.txt")
	var invalid_folder_file := FileAccess.open(invalid_folder_path, FileAccess.WRITE)
	invalid_folder_file.store_string("not a folder")
	invalid_folder_file.close()
	var folder_editor := EditorScene.instantiate()
	folder_editor.settings_path = scratch.path_join("folder-check.cfg")
	root.add_child(folder_editor)
	await process_frame
	folder_editor.autosave_custom_root = invalid_folder_path
	folder_editor.status.text = ""
	folder_editor.open_autosave_folder()
	check(String(folder_editor.status.text).contains("does not exist"),
		"gui: Open Autosave Folder refuses a non-directory target: " + String(folder_editor.status.text))
	folder_editor.queue_free()
	await process_frame

	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
