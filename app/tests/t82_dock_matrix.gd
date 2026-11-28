extends SceneTree
## T-82 acceptance oracle for the generalized magnetic docking matrix (SRC-036
## Wave E): the production drop-overlay path (panel drag signals -> editor
## handlers -> DockLayout) must dock to every zone, combine as tabs, reorder,
## undock, return by drag, survive resize/restart/preset, recover off-screen
## geometry, survive DPI and viewport changes, and restore a closed window.
##
## Usage: godot --path app --script res://tests/t82_dock_matrix.gd -- <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const DockLayout := preload("res://ui/dock_layout.gd")
const DockPanelBar := preload("res://ui/dock_panel_bar.gd")

var failures := 0
var scratch := ""


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _new_editor(cfg_path: String, view_size: Vector2i = Vector2i(1280, 720)):
	root.size = view_size
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	editor.size = Vector2(view_size)
	return editor


func _settle() -> void:
	for _i in 4:
		await process_frame


func _zone_center(editor, zone: String) -> Vector2:
	for target: Dictionary in editor._build_magnetic_drop_targets():
		if String(target["zone"]) == zone:
			return editor.global_position + (target["rect"] as Rect2).get_center()
	return Vector2(-1, -1)


## Drives the real production path a mouse drag takes: the panel bar emits
## drag_started/moved/ended with global positions, and the editor resolves the
## magnetic target and docks the panel.
func _drag_panel(editor, panel_id: String, title: String, to_global: Vector2,
		move_samples := 3) -> void:
	editor._on_panel_drag_started(panel_id, title, to_global + Vector2(-160, -60))
	for i in move_samples:
		editor._on_panel_drag_moved(panel_id,
			to_global + Vector2(-120, -40).lerp(Vector2.ZERO, float(i + 1) / float(move_samples)))
	editor._on_panel_drag_ended(panel_id, to_global)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	scratch = String(args[0]) if not args.is_empty() else ""
	if scratch.is_empty():
		scratch = OS.get_user_data_dir().path_join("t82-dock-matrix")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("t82-dock-matrix.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	var editor: Variant = _new_editor(cfg_path)
	await _settle()
	var vp_count := DockLayout.count_subviewports(editor)

	# ---------------------------------------------------------------------
	# A. Every zone accepts a real magnetic drop.
	# ---------------------------------------------------------------------
	for zone: String in [DockLayout.ZONE_LEFT_TOP, DockLayout.ZONE_LEFT_BOTTOM,
			DockLayout.ZONE_RIGHT_TOP, DockLayout.ZONE_RIGHT_BOTTOM,
			DockLayout.ZONE_CENTER_PRIMARY, DockLayout.ZONE_CENTER_SECONDARY,
			DockLayout.ZONE_BOTTOM]:
		var drop := _zone_center(editor, zone)
		check(drop.x >= 0.0, "A: a magnetic target exists for %s" % zone)
		_drag_panel(editor, "textures", "Textures", drop)
		await process_frame
		check(editor.dock_layout.panel_zone("textures") == zone,
			"A: drag to %s docks Textures there (got '%s')" % [zone, editor.dock_layout.panel_zone("textures")])
		check(not editor.dock_drop_overlay.active,
			"A: the drop overlay closes after the drop into %s" % zone)
		check(DockLayout.count_subviewports(editor) == vp_count,
			"A: docking into %s never duplicates a SubViewport" % zone)

	# ---------------------------------------------------------------------
	# B. A second panel combines into an occupied group as a tab.
	# ---------------------------------------------------------------------
	var group_before := (editor.dock_layout.panels_in_zone(DockLayout.ZONE_LEFT_TOP) as Array).size()
	_drag_panel(editor, "textures", "Textures", _zone_center(editor, DockLayout.ZONE_LEFT_TOP))
	await process_frame
	_drag_panel(editor, "diagnostics", "Diagnostics", _zone_center(editor, DockLayout.ZONE_LEFT_TOP))
	await process_frame
	check(editor.dock_layout.panel_zone("diagnostics") == DockLayout.ZONE_LEFT_TOP,
		"B: a second panel docks inside the occupied Left Top group")
	check((editor.dock_layout.panels_in_zone(DockLayout.ZONE_LEFT_TOP) as Array).size() == group_before + 2,
		"B: both dragged panels join the existing Left Top group (%d -> %d)"
			% [group_before, (editor.dock_layout.panels_in_zone(DockLayout.ZONE_LEFT_TOP) as Array).size()])

	# ---------------------------------------------------------------------
	# C. Re-docking inside the same group reorders the active tab.
	# ---------------------------------------------------------------------
	var left_host: Variant = editor.dock_layout.zone_host(DockLayout.ZONE_LEFT_TOP)
	var order_before: Array = editor.dock_layout.panels_in_zone(DockLayout.ZONE_LEFT_TOP)
	check(editor.dock_layout.move_panel_to_zone("textures", DockLayout.ZONE_LEFT_TOP),
		"C: re-docking a panel inside its group is accepted")
	await process_frame
	var order_after: Array = editor.dock_layout.panels_in_zone(DockLayout.ZONE_LEFT_TOP)
	check(order_after != order_before or (left_host is TabContainer
		and (left_host as TabContainer).current_tab == (editor.dock_layout.panels["textures"]["control"] as Control).get_index()),
		"C: the re-dock changes the group tab order or activates the moved panel")

	# ---------------------------------------------------------------------
	# D. Undock floats a real Window without duplicating a SubViewport.
	# ---------------------------------------------------------------------
	check(editor.float_dock_panel("textures"), "D: Undock floats the Textures panel")
	await process_frame
	check(editor.dock_layout.is_panel_floating("textures"), "D: the panel reports floating")
	check(DockLayout.count_subviewports(editor) == vp_count,
		"D: floating duplicates no SubViewport")
	var win: Window = editor.dock_layout.floating_windows.get("textures")
	check(win != null, "D: a floating Window exists")

	# ---------------------------------------------------------------------
	# E. Dragging the floating panel back docks it again.
	# ---------------------------------------------------------------------
	_drag_panel(editor, "textures", "Textures", _zone_center(editor, DockLayout.ZONE_BOTTOM))
	await process_frame
	check(not editor.dock_layout.is_panel_floating("textures"),
		"E: a magnetic drop re-docks the floating panel")
	check(editor.dock_layout.panel_zone("textures") == DockLayout.ZONE_BOTTOM,
		"E: the returned panel lands in the drop zone (got '%s')" % editor.dock_layout.panel_zone("textures"))

	# ---------------------------------------------------------------------
	# F. A press without movement is a cancel: no dock change, no overlay.
	# ---------------------------------------------------------------------
	var bar := DockPanelBar.new("measure", "Measure")
	editor.add_child(bar)
	await process_frame
	var drag_signals := [0]
	bar.drag_started.connect(func(_pid, _title, _pos): drag_signals[0] += 1)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	bar._gui_input(press)
	var nudge := InputEventMouseMotion.new()
	nudge.position = Vector2(2, 0)
	bar._gui_input(nudge)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	bar._gui_input(release)
	check(drag_signals[0] == 0, "F: a 2 px press/release never starts a dock drag")
	var zone_before_cancel: String = String(editor.dock_layout.panel_zone("textures"))
	editor._on_panel_drag_ended("textures", Vector2(5, 5))
	check(editor.dock_layout.panel_zone("textures") == zone_before_cancel,
		"F: a drop with no active overlay changes nothing")
	bar.queue_free()

	# ---------------------------------------------------------------------
	# G. Resize keeps the floating rectangle and survives a real restart.
	# ---------------------------------------------------------------------
	check(editor.float_dock_panel("textures"), "G: Textures floats again for the resize check")
	await process_frame
	var win2: Window = editor.dock_layout.floating_windows.get("textures")
	check(win2 != null, "G: the second floating Window exists")
	if win2 != null:
		win2.position = Vector2i(240, 160)
		win2.size = Vector2i(480, 360)
	editor._save_workspace_layout()
	var saved_zone_text := String(editor.dock_layout.panel_zone("diagnostics"))
	var saved: Dictionary = editor.dock_layout.serialize()
	var rects: Dictionary = saved.get("floating_rects", {})
	var has_rect := rects.has("textures")
	check(has_rect, "G: the resized floating rectangle is serialized")
	if has_rect:
		var arr: Array = rects["textures"]
		check(int(arr[2]) == 480 and int(arr[3]) == 360,
			"G: the resized window size is what was saved (%s)" % str(arr))
	editor.free()
	await process_frame

	var editor2: Variant = _new_editor(cfg_path)
	await _settle()
	check(editor2.dock_layout.is_panel_floating("textures"),
		"G: the floating Textures panel returns after a real restart")
	check(editor2.dock_layout.panel_zone("diagnostics") == saved_zone_text,
		"G: the docked Diagnostics group returns after a real restart")

	# ---------------------------------------------------------------------
	# H. A saved workspace preset restores the arrangement exactly.
	# ---------------------------------------------------------------------
	check(editor2.dock_layout.save_workspace("Night Shift T82", {"note": "t82"}),
		"H: save_workspace stores the arrangement")
	editor2.dock_layout.reset_to_default()
	await process_frame
	check(not editor2.dock_layout.is_panel_floating("textures"),
		"H: reset_to_default re-docks the floating panel")
	var loaded: Dictionary = editor2.dock_layout.load_workspace("Night Shift T82", editor2,
		editor2.theme, Vector2(1280, 720))
	await process_frame
	check(String(loaded.get("note", "")) == "t82", "H: the saved workspace keeps its extra state")
	check(editor2.dock_layout.is_panel_floating("textures"),
		"H: loading the workspace floats Textures again")

	# ---------------------------------------------------------------------
	# I. Invalid and off-screen geometry is recovered, never lost.
	# ---------------------------------------------------------------------
	var offscreen: Dictionary = editor2.dock_layout.serialize()
	var off_rects: Dictionary = offscreen.get("floating_rects", {})
	off_rects["textures"] = [-9000, -9000, 80, 60]
	offscreen["floating_rects"] = off_rects
	var bad_zones: Dictionary = offscreen.get("panel_zones", {})
	bad_zones["textures"] = "NOT_A_ZONE"
	offscreen["panel_zones"] = bad_zones
	check(not editor2.dock_layout.deserialize(offscreen) or
		(editor2.dock_layout.floating_windows.get("textures") == null
			or _inside_screen(editor2.dock_layout.floating_windows["textures"])),
		"I: an off-screen/invalid preset never restores an unreachable window")
	var clamp_input := Rect2i(-9000, -9000, 80, 60)
	var clamped: Rect2i = DockLayout.clamp_floating_rect(clamp_input, [Rect2i(0, 0, 1280, 720)])
	check(clamped.size.x >= 240 and clamped.size.y >= 180,
		"I: clamp raises an unusably small rectangle to the minimum (%s)" % str(clamped.size))
	check(clamped.position.x >= -clamped.size.x + 96 and clamped.position.y >= 0
		and clamped.position.x < 1280 and clamped.position.y < 720,
		"I: clamp pulls an off-screen rectangle onto the live screen (%s)" % str(clamped.position))

	editor2.dock_layout.reset_to_default()
	await process_frame

	# ---------------------------------------------------------------------
	# J. DPI and monitor/viewport changes leave every dock inside the window.
	# ---------------------------------------------------------------------
	for scale: float in [1.0, 1.5, 1.0]:
		root.content_scale_factor = scale
		await process_frame
		check(_docks_inside(editor2, 1280.0, 720.0),
			"J: docking stays inside the window at content scale %.1f" % scale)
	for size: Vector2i in [Vector2i(1120, 690), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1280, 720)]:
		editor2.size = Vector2(size)
		editor2._on_editor_resized()
		await process_frame
		check(_docks_inside(editor2, float(size.x), float(size.y)),
			"J: docking stays inside a %dx%d viewport" % [size.x, size.y])
		check(_no_zero_size_docks(editor2), "J: no dock collapses at %dx%d" % [size.x, size.y])

	# ---------------------------------------------------------------------
	# K. Closing a floating panel docks it back and it can float again.
	# ---------------------------------------------------------------------
	check(editor2.float_dock_panel("diagnostics"), "K: Diagnostics floats for the close check")
	await process_frame
	var diag_win: Window = editor2.dock_layout.floating_windows.get("diagnostics")
	check(diag_win != null, "K: the Diagnostics window exists")
	if diag_win != null:
		diag_win.close_requested.emit()
		await process_frame
	check(not editor2.dock_layout.is_panel_floating("diagnostics"),
		"K: closing the floating window docks the panel back")
	check(editor2.dock_layout.panel_zone("diagnostics") != DockLayout.ZONE_FLOATING,
		"K: the closed panel keeps a docked zone (got '%s')" % editor2.dock_layout.panel_zone("diagnostics"))
	check(editor2.float_dock_panel("diagnostics"), "K: the panel floats again after being closed")
	await process_frame
	check(editor2.dock_layout.floating_windows.has("diagnostics"),
		"K: the second float recreates the window")

	editor2.free()
	await process_frame
	print("T-82 dock matrix verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _inside_screen(win: Window) -> bool:
	return win.position.x > -win.size.x + 96 and win.position.y >= 0 \
		and win.position.x < 1280 and win.position.y < 720


func _docks_inside(editor, width: float, height: float) -> bool:
	for panel_id: String in editor.dock_layout.panels:
		var rec: Dictionary = editor.dock_layout.panels[panel_id]
		var ctrl: Variant = rec.get("control", null)
		if not (ctrl is Control) or not (ctrl as Control).is_visible_in_tree():
			continue
		var rect := (ctrl as Control).get_global_rect()
		if rect.position.x < -1.0 or rect.position.y < -1.0:
			return false
		if rect.end.x > width + 1.0 or rect.end.y > height + 1.0:
			return false
	return true


func _no_zero_size_docks(editor) -> bool:
	for panel_id: String in editor.dock_layout.panels:
		var rec: Dictionary = editor.dock_layout.panels[panel_id]
		var ctrl: Variant = rec.get("control", null)
		if not (ctrl is Control) or not (ctrl as Control).is_visible_in_tree():
			continue
		var rect := (ctrl as Control).get_global_rect()
		if rect.size.x < 1.0 or rect.size.y < 1.0:
			return false
	return true
