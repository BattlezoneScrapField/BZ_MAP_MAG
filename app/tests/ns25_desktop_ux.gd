extends SceneTree
## NS25 desktop UX oracle: floating dock geometry persistence, dialog fit,
## crash-recovery discoverability, guarded undo/redo, tool-switch gesture
## settlement and multi-monitor clamping.
## Usage: godot [--resolution 1280x720] --path app --script res://tests/ns25_desktop_ux.gd -- <brave.bzn> <scratch>

const EditorScene := preload("res://editor.tscn")
const DockLayout := preload("res://ui/dock_layout.gd")
const AutoSaveStore := preload("res://core/autosave_store.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(180.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func _new_editor(cfg: String, size: Vector2i = Vector2i(1280, 720)) -> Control:
	root.size = size
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg
	root.add_child(editor)
	editor.size = Vector2(size)
	return editor


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch>")
		quit(2)
		return
	var brave := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg := scratch.path_join("ns25-desktop-ux.cfg")
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)

	# 1. Floating panel geometry persists automatically after move/resize and on quit.
	var editor := _new_editor(cfg)
	await _settle(4)
	check(editor.open_map(brave), "fixture opens")
	await _settle(3)
	check(editor.float_dock_panel("attributes"), "attributes panel floats")
	await _settle(2)
	var win1: Window = editor.dock_layout.floating_windows.get("attributes", null)
	check(win1 != null and win1.visible, "floating attributes window exists")
	if win1 != null:
		win1.position = Vector2i(320, 180)
		win1.size = Vector2i(520, 420)
	# Wait past the 250 ms sampler + 350 ms save debounce using real time.
	for _tick in 4:
		await create_timer(0.22).timeout
		editor._idle_housekeeping()
	var saved_rect: Array = editor.dock_layout.serialize().get("floating_rects", {}).get("attributes", [])
	check(saved_rect == [320, 180, 520, 420], "moved/resized floating rect is auto-saved (%s)" % str(saved_rect))
	var quits: Array[int] = []
	editor.quit_override = func(code: int): quits.append(code)
	if win1 != null:
		win1.position = Vector2i(300, 160)
		win1.size = Vector2i(500, 400)
	editor._terminate(0)
	check(not quits.is_empty(), "terminate reaches quit override")
	var cfg_read := ConfigFile.new()
	cfg_read.load(cfg)
	var state_raw := String(cfg_read.get_value("dock_tree", "state_json", ""))
	check(state_raw.contains("\"attributes\":[300,160,500,400]"), "terminate saves latest floating geometry before exit")
	editor.queue_free()
	await _settle(3)
	var editor2 := _new_editor(cfg)
	await _settle(4)
	var restored: Window = editor2.dock_layout.floating_windows.get("attributes", null)
	check(restored != null and restored.position == Vector2i(300, 160) and restored.size == Vector2i(500, 400),
		"restarted editor restores geometry without any manual save (pos=%s size=%s)" % [
			str(restored.position) if restored != null else "none", str(restored.size) if restored != null else "none"])
	editor2.queue_free()
	await _settle(2)

	# 2. Dialogs fit long text / large fonts within the editor viewport.
	var editor3 := _new_editor(cfg.path_join("d3.cfg") if false else scratch.path_join("ns25-desktop-ux-3.cfg"), Vector2i(1120, 690))
	await _settle(4)
	check(editor3.open_map(brave), "fixture opens in dialog editor")
	await _settle(3)
	var doc = editor3.document
	doc.begin_stroke()
	doc.dab(Vector2(120, 120), 24.0, 3.0)
	doc.end_stroke()
	editor3.sync_actions()
	editor3.ui_font_size = 24
	editor3.set_wintage_theme(editor3.theme_slug, false, false)
	editor3.request_quit()
	await _settle(2)
	check(editor3.close_confirm_dialog.visible, "unsaved close dialog opens")
	check(editor3.close_confirm_dialog.dialog_autowrap, "close dialog has autowrap enabled")
	check(editor3.close_confirm_dialog.size.x <= 1100 and editor3.close_confirm_dialog.size.y <= 680,
		"close dialog fits the 1120x690 viewport at font 24 (%dx%d)" % [editor3.close_confirm_dialog.size.x, editor3.close_confirm_dialog.size.y])
	editor3.close_confirm_dialog.hide()
	editor3.request_open(brave)
	await _settle(2)
	check(editor3.confirmation.visible and editor3.confirmation.dialog_autowrap, "open confirmation has autowrap")
	check(editor3.confirmation.size.x <= 1100 and editor3.confirmation.size.y <= 680,
		"open confirmation fits the viewport at font 24 (%dx%d)" % [editor3.confirmation.size.x, editor3.confirmation.size.y])
	editor3.confirmation.hide()
	editor3.ui_font_size = 12
	editor3.set_wintage_theme(editor3.theme_slug, false, false)

	# 3. Guarded Undo/Redo refuse active gestures, but still work through shortcuts.
	editor3._ui_undo()
	check(not editor3.has_unsaved_changes(), "guarded Undo clears committed edit")
	editor3._ui_redo()
	check(editor3.has_unsaved_changes(), "guarded Redo restores committed edit")
	editor3.document.begin_stroke()
	editor3.document.dab(Vector2(140, 140), 16.0, 2.0)
	var undo_size_before: int = editor3.document.undo_stack.size()
	editor3._ui_undo()
	check(editor3.document.stroke_active and editor3.document.undo_stack.size() == undo_size_before,
		"Undo refuses to run under an active edit gesture")
	editor3.document.cancel_stroke()
	editor3.paint_view = null
	var key := InputEventKey.new()
	key.keycode = KEY_Z
	key.ctrl_pressed = true
	key.pressed = true
	editor3._shortcut_input(key)
	check(not editor3.has_unsaved_changes(), "Ctrl+Z shortcut routes through guarded Undo")
	editor3._ui_redo()
	check(editor3.has_unsaved_changes(), "Redo restores committed edit after shortcut Undo")

	# 4. Switching tools settles an owned native brush stroke into one Undo entry.
	editor3.document.begin_stroke()
	editor3.document.dab(Vector2(160, 160), 16.0, 2.0)
	editor3.paint_view = editor3.top
	var undo_before_switch: int = editor3.document.undo_stack.size()
	editor3.activate_terrain_brush()
	check(not editor3.document.stroke_active and editor3.document.undo_stack.size() == undo_before_switch + 1,
		"tool switch commits the owned native stroke as one Undo entry")
	editor3._ui_undo()

	# 4b. Switching tools during a live water stroke finalizes the water transaction.
	editor3.document.clear_preview()
	check(editor3.document.begin_water_stroke(), "water stroke begins for tool-switch test")
	editor3.document.water_dab(Vector2(64, 64), 48.0, 2, true)
	editor3.paint_view = editor3.top
	editor3.painting_water = true
	var water_undo_before: int = editor3.document.undo_stack.size()
	editor3.activate_terrain_brush()
	check(not editor3.document.water_stroke_active and not editor3.document.has_active_edit_gesture(),
		"tool switch finishes a live water stroke without leaking an active gesture")
	check(editor3.document.undo_stack.size() == water_undo_before + 1,
		"tool switch records the water stroke as one Undo entry")

	# 5. Recovery slot labels are human-readable and the first-run affordance counts slots.
	editor3.document.begin_stroke()
	editor3.document.dab(Vector2(180, 180), 24.0, 3.0)
	editor3.document.end_stroke()
	var autosave_dir := scratch.path_join("ns25-autosaves")
	check(editor3.autosave_now(autosave_dir), "synchronous autosave publishes a slot")
	var project_dir := AutoSaveStore.project_dir(autosave_dir, editor3.document.package.source_path)
	var slot := AutoSaveStore.latest(project_dir)
	check(not slot.is_empty(), "autosave slot exists")
	var label: String = editor3._autosave_human_label(project_dir, slot)
	check(label.contains("UTC") and label.contains("slot 1") and not label.contains("slot-0000000001"), "autosave label is human readable: " + label)
	editor3.autosave_custom_root = autosave_dir
	editor3.recover_autosaves()
	await _settle(1)
	check(editor3.recover_list.item_count >= 1 and editor3.recover_list.get_item_text(0).contains("slot 1"),
		"recovery dialog lists a human-readable slot")
	editor3.recover_dialog.hide()
	var editor4 := _new_editor(scratch.path_join("ns25-desktop-ux-4.cfg"))
	editor4.autosave_custom_root = autosave_dir
	await _settle(3)
	editor4._sync_first_run_panel()
	check(editor4.first_run_recover_btn.text.contains("Recover Autosave (1)"), "first-run recovery button advertises the available slot: " + editor4.first_run_recover_btn.text)
	editor4.queue_free()
	editor3.queue_free()
	await _settle(2)

	# 6. Multi-monitor clamping keeps floating windows reachable on each screen.
	var screens: Array[Rect2i] = [Rect2i(0, 9, 1920, 1080), Rect2i(1920, 0, 1920, 1080), Rect2i(3840, 0, 1920, 1080)]
	var second := DockLayout.clamp_floating_rect(Rect2i(2300, 200, 600, 400), screens)
	check(second.position.x >= 1920 and second.end.x <= 3840 and second.size == Vector2i(600, 400), "floating rect stays on secondary monitor")
	var third := DockLayout.clamp_floating_rect(Rect2i(4100, 150, 520, 380), screens)
	check(third.position.x >= 3840 and third.end.x <= 5760, "floating rect stays on third monitor")
	var lost := DockLayout.clamp_floating_rect(Rect2i(9000, 9000, 500, 400), screens)
	check(lost.end.x <= 1920 and lost.position.y >= 0, "disconnected-monitor rect parks back on a live screen")
	if DisplayServer.get_name() != "headless":
		check(DisplayServer.get_screen_count() >= 1, "real display server reports at least one screen")

	if failures == 0:
		print("NS25_DESKTOP_UX: PASS")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
