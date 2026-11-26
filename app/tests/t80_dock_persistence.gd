extends SceneTree
## T-80 P1 behavioral oracle: floating dock arrangements must survive an application
## restart and a named workspace preset reload, with off-screen/corrupt rectangles
## clamped to a live screen and no duplicated SubViewport.
##
## Usage: godot --path app --headless --script res://tests/t80_dock_persistence.gd

const EditorScene := preload("res://editor.tscn")
const DockLayout := preload("res://ui/dock_layout.gd")

var failures := 0
var scratch := ""


func _initialize() -> void:
	call_deferred("run")
	# Watchdog: a broken oracle must fail loudly instead of leaving headless Godot alive.
	create_timer(180.0).timeout.connect(func():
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


## Calls load_workspace with the owner/theme/viewport arguments when the running
## DockLayout supports them. The behavioral oracle below is identical either way, so the
## same test can witness the pre-fix tree failing by assertion instead of by script abort.
func _load_workspace(editor, name: String) -> Dictionary:
	var call_args: Array = [name]
	for m in editor.dock_layout.get_method_list():
		if String(m.get("name", "")) == "load_workspace":
			if (m.get("args", []) as Array).size() >= 3:
				call_args = [name, editor, editor.theme, Vector2(1280, 720)]
			break
	var result: Variant = editor.dock_layout.callv("load_workspace", call_args)
	return result if result is Dictionary else {}


func _pending_float_ids(editor) -> Array:
	if not editor.dock_layout.has_method("pending_float_ids"):
		return []
	return editor.dock_layout.pending_float_ids()


func _restore_pending_floats(editor) -> int:
	if not editor.dock_layout.has_method("restore_pending_floats"):
		return 0
	return int(editor.dock_layout.restore_pending_floats(editor, editor.theme, Vector2(1280, 720)))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	scratch = String(args[0]) if not args.is_empty() else ""
	if scratch.is_empty():
		scratch = OS.get_user_data_dir().path_join("t80-dock-persistence")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("t80-dock-persistence.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	# ---------------------------------------------------------------------
	# First session: float four panels including both viewports, move one.
	# ---------------------------------------------------------------------
	var editor: Variant = _new_editor(cfg_path)
	await _settle()
	var vp_count_clean := DockLayout.count_subviewports(editor)
	var float_ids := ["textures", "attributes", "viewport2d", "diagnostics"]
	for pid: String in float_ids:
		check(editor.float_dock_panel(pid), "restart: panel '%s' floats into a Window" % pid)
		await process_frame
		check(DockLayout.count_subviewports(editor) == vp_count_clean,
			"restart: floating '%s' duplicates no SubViewport (%d == %d)" % [pid, DockLayout.count_subviewports(editor), vp_count_clean])
	var tex_win: Window = editor.dock_layout.floating_windows.get("textures")
	check(tex_win != null, "restart: Textures floating Window exists")
	if tex_win != null:
		tex_win.position = Vector2i(300, 180)
		tex_win.size = Vector2i(520, 400)
	editor.dock_layout._refresh_zone_host_visibility()
	editor._save_workspace_layout()
	var saved: Dictionary = editor.dock_layout.serialize()
	var saved_zones: Dictionary = saved.get("panel_zones", {})
	var saved_rects: Dictionary = saved.get("floating_rects", {})
	for pid: String in float_ids:
		check(String(saved_zones.get(pid, "")) == DockLayout.ZONE_FLOATING,
			"restart: serialized layout records '%s' as floating" % pid)
	check(saved_rects.has("textures"), "restart: serialized layout stores the Textures window rectangle")
	var saved_rect: Rect2i = Rect2i()
	if saved_rects.has("textures"):
		var arr: Array = saved_rects["textures"]
		saved_rect = Rect2i(int(arr[0]), int(arr[1]), int(arr[2]), int(arr[3]))
	check(saved_rect.position == Vector2i(300, 180) and saved_rect.size == Vector2i(520, 400),
		"restart: moved/resized Textures rectangle is serialized (%s)" % str(saved_rect))
	var saved_before_restart: Dictionary = saved.duplicate(true)
	editor.free()
	await process_frame

	# ---------------------------------------------------------------------
	# Second session (real restart): every floating window comes back.
	# ---------------------------------------------------------------------
	var editor2: Variant = _new_editor(cfg_path)
	await _settle()
	check(_pending_float_ids(editor2).is_empty(),
		"restart: pending float queue consumed by startup restore")
	check(DockLayout.count_subviewports(editor2) == vp_count_clean,
		"restart: restored floating panels duplicate no SubViewport (%d == %d)" % [DockLayout.count_subviewports(editor2), vp_count_clean])
	for pid: String in float_ids:
		check(editor2.dock_layout.is_panel_floating(pid),
			"restart: '%s' is floating again after application restart" % pid)
		check(editor2.dock_layout.panel_zone(pid) == DockLayout.ZONE_FLOATING,
			"restart: '%s' reports zone floating after restart" % pid)
	var tex2: Window = editor2.dock_layout.floating_windows.get("textures")
	check(tex2 != null, "restart: Textures floating Window was recreated")
	if tex2 != null:
		check(tex2.size == Vector2i(520, 400),
			"restart: Textures window keeps its saved size (%s)" % str(tex2.size))
		check(tex2.position == Vector2i(300, 180),
			"restart: Textures window keeps its saved position (%s)" % str(tex2.position))

	# ---------------------------------------------------------------------
	# Named workspace preset: save -> reset -> load -> exact arrangement returns.
	# ---------------------------------------------------------------------
	check(editor2.dock_layout.save_workspace("Night Shift", {"note": "t80"}),
		"preset: save_workspace stores the floating arrangement")
	editor2.dock_layout.reset_to_default()
	await process_frame
	for pid: String in float_ids:
		check(not editor2.dock_layout.is_panel_floating(pid),
			"preset: reset_to_default re-docks '%s'" % pid)
	check(editor2.dock_layout.floating_windows.is_empty(), "preset: reset closes every floating Window")
	var extra: Dictionary = _load_workspace(editor2, "Night Shift")
	await process_frame
	check(String(extra.get("note", "")) == "t80", "preset: load_workspace returns the stored extra state")
	for pid: String in float_ids:
		check(editor2.dock_layout.is_panel_floating(pid),
			"preset: '%s' floats again after loading the saved workspace" % pid)
	check(DockLayout.count_subviewports(editor2) == vp_count_clean,
		"preset: preset restore duplicates no SubViewport (%d == %d)" % [DockLayout.count_subviewports(editor2), vp_count_clean])

	# ---------------------------------------------------------------------
	# Off-screen and corrupt rectangles are clamped, never lost.
	# ---------------------------------------------------------------------
	var offscreen: Dictionary = saved_before_restart.duplicate(true)
	var off_rects: Dictionary = offscreen.get("floating_rects", {})
	off_rects["textures"] = [-9000, -9000, 100, 100]
	offscreen["floating_rects"] = off_rects
	check(editor2.dock_layout.deserialize(offscreen), "clamp: an off-screen layout still deserializes")
	var restored: int = _restore_pending_floats(editor2)
	check(restored >= 1, "clamp: the off-screen preset restores its windows (%d)" % restored)
	var clamped: Window = editor2.dock_layout.floating_windows.get("textures")
	check(clamped != null, "clamp: off-screen Textures window is restored, not dropped")
	if clamped != null:
		check(clamped.size.x >= 240 and clamped.size.y >= 180,
			"clamp: off-screen window size is raised to the usable minimum (%s)" % str(clamped.size))
		check(clamped.position.x >= -clamped.size.x + 96 and clamped.position.y >= 0,
			"clamp: off-screen window position is pulled onto the live screen (%s)" % str(clamped.position))
		check(clamped.position.x < 1280 and clamped.position.y < 720,
			"clamp: off-screen window keeps a visible strip inside the screen (%s)" % str(clamped.position))

	# Corrupt schema falls back to Golden Default and never restores garbage.
	var bad: Dictionary = saved_before_restart.duplicate(true)
	bad["schema"] = 999
	check(not editor2.dock_layout.deserialize(bad), "corrupt: unknown schema is refused")
	check(editor2.dock_layout.floating_windows.is_empty() and _pending_float_ids(editor2).is_empty(),
		"corrupt: refusal re-docks panels and leaves no pending floats")
	check(editor2.dock_layout.placement_2d == DockLayout.PLACEMENT_2D_CENTER_RIGHT,
		"corrupt: refusal restores the Golden Default 2D placement")

	editor2.free()
	await process_frame
	print("T-80 floating dock persistence verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
