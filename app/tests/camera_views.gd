extends SceneTree
## Focused camera/input acceptance suite (SAIHANDOFF-2 W2: R09, R10, R27, R28).
##
## Pins the observable contract that the roadmap demands: WASD owns the 3D camera in
## every profile without a Fly toggle, RTS pans on the ground plane with a normalized
## diagonal and map clamp, Back restores the exact previous camera state, Insert is a
## canonical top reset, Focus states its target, and none of these actions create a
## document Undo entry.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _make_doc() -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(512, 512)
	terrain.origin = Vector2i(-256, -256)
	terrain.heights.resize(512 * 512)
	terrain.heights.fill(100.0)
	terrain.min_height = 0.0
	terrain.max_height = 200.0
	doc.package.terrain = terrain
	doc.package.objects.append({
		"transform": Transform3D(Basis(), Vector3(40.0, 100.0, -24.0)),
		"odf": "obstacl01",
		"label": "",
	})
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _map_centre(view) -> Vector3:
	var terrain = view.document.package.terrain
	return Vector3(
		(float(terrain.origin.x) + float(terrain.dimensions.x) * 0.5) * terrain.SPACING,
		(terrain.min_height + terrain.max_height) * 0.5,
		(float(terrain.origin.y) + float(terrain.dimensions.y) * 0.5) * terrain.SPACING)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-camera-views")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("camera-test.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	# Startup settings are read-only: a missing settings file is not created and
	# an existing one (including unknown future sections) is not rewritten until
	# the user changes a persisted setting.
	var startup_cfg := scratch.path_join("startup-missing.cfg")
	if FileAccess.file_exists(startup_cfg):
		DirAccess.remove_absolute(startup_cfg)
	var startup_editor := EditorScene.instantiate()
	startup_editor.settings_path = startup_cfg
	root.add_child(startup_editor)
	for _i in 2:
		await process_frame
	check(not FileAccess.file_exists(startup_cfg),
		"editor startup does not create user settings when nothing changed")
	startup_editor.queue_free()
	await process_frame
	var seeded_cfg_path := scratch.path_join("startup-existing.cfg")
	if FileAccess.file_exists(seeded_cfg_path):
		DirAccess.remove_absolute(seeded_cfg_path)
	var seeded := ConfigFile.new()
	seeded.set_value("camera", "profile", "rts")
	seeded.set_value("camera", "speed", 1.75)
	seeded.set_value("upgrade_probe", "marker", "keep-me")
	seeded.save(seeded_cfg_path)
	var seeded_bytes := FileAccess.get_file_as_bytes(seeded_cfg_path)
	var load_editor := EditorScene.instantiate()
	load_editor.settings_path = seeded_cfg_path
	root.add_child(load_editor)
	for _i in 2:
		await process_frame
	check(load_editor.camera_profile == "rts" and is_equal_approx(load_editor.camera_speed, 1.75),
		"editor startup loads persisted camera profile and speed")
	var reloaded := ConfigFile.new()
	check(reloaded.load(seeded_cfg_path) == OK and String(reloaded.get_value("upgrade_probe", "marker", "")) == "keep-me"
		and FileAccess.get_file_as_bytes(seeded_cfg_path) == seeded_bytes,
		"editor startup preserves existing settings bytes including unknown sections")
	load_editor.queue_free()
	await process_frame

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	# Keep the autosave cadence out of this camera suite: the synthetic
	# document is dirty by construction and must never reach a recovery store
	# while _process is driven manually below.
	editor._autosave_clock.reset(Time.get_ticks_msec())
	for _i in 3:
		await process_frame

	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.object_tool.bind(doc, editor.top, editor.scene_view)
	editor.set_center_mode(editor.workspace_state.CenterMode.VIEW_3D)
	for _i in 2:
		await process_frame
	var view = editor.scene_view
	var undo_before := doc.undo_stack.size()

	# --- R10: WASD movement does not require Fly ---------------------------------
	check(not editor.fly_button.button_pressed and not view.fly,
		"WASD contract: the default profile is not Fly and real Fly motion is off")
	view.center = Vector3.ZERO
	view.yaw = 0.0
	view.pitch = 0.9
	view.update_camera()
	var start_center: Vector3 = view.center
	var start_y: float = start_center.y
	view.rts_step(1.0, 0.0, 0.5, 1.0)
	check(view.center.distance_to(start_center) > 1.0,
		"WASD contract: a forward step moves the camera without pressing Fly")
	check(is_equal_approx(view.center.y, start_y),
		"RTS pan keeps the authored focus height (Y %.2f -> %.2f)" % [start_y, view.center.y])
	check(view.center.z < start_center.z - 1.0 and absf(view.center.x - start_center.x) < 0.001,
		"RTS forward pans along the camera heading at yaw 0 (Z decreases, X stays)")

	# Diagonal must be normalized, not 1.41x faster.
	view.center = Vector3.ZERO
	view.update_camera()
	view.rts_step(1.0, 0.0, 0.5, 1.0)
	var forward_only: float = view.center.length()
	view.center = Vector3.ZERO
	view.update_camera()
	view.rts_step(1.0, 1.0, 0.5, 1.0)
	var diagonal: float = view.center.length()
	check(diagonal <= forward_only * 1.01,
		"diagonal WASD is normalized (forward %.2f m, diagonal %.2f m)" % [forward_only, diagonal])

	# RTS clamps to the map instead of escaping it.
	view.center = Vector3(1.0e9, 100.0, 1.0e9)
	view.update_camera()
	view.rts_step(1.0, 0.0, 0.5, 1.0)
	var terrain = doc.package.terrain
	check(view.center.x <= float(terrain.origin.x + terrain.dimensions.x) * terrain.SPACING + 0.001,
		"RTS pan is clamped to the map bounds (X %.1f <= %.1f)" % [view.center.x,
		float(terrain.origin.x + terrain.dimensions.x) * terrain.SPACING])

	# --- R28: exact snapshot roundtrip ------------------------------------------
	view.center = Vector3(123.0, 140.0, -77.0)
	view.yaw = 1.234
	view.pitch = 0.66
	view.distance = 555.0
	view.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	view.update_camera()
	var snapshot: Dictionary = view.view_snapshot()
	view.center = Vector3.ZERO
	view.yaw = 0.0
	view.pitch = 0.2
	view.distance = 100.0
	view.update_camera()
	view.apply_view_snapshot(snapshot)
	check(view.center.is_equal_approx(snapshot["center"])
		and is_equal_approx(view.yaw, float(snapshot["yaw"]))
		and is_equal_approx(view.pitch, float(snapshot["pitch"]))
		and is_equal_approx(view.distance, float(snapshot["distance"]))
		and view.camera.projection == int(snapshot["projection"]),
		"Back snapshot restores centre, yaw, pitch, distance and projection exactly")

	# --- R28: bounded, deduplicated Back history ---------------------------------
	editor.view_history.clear()
	editor._view_motion_active = false
	view.center = Vector3(10.0, 100.0, 10.0)
	view.yaw = 0.0
	view.pitch = 0.9
	view.distance = 300.0
	view.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	view.update_camera()
	editor.push_view_history()
	editor.push_view_history()
	check(editor.view_history.size() == 1, "identical camera states collapse into one history entry")
	view.center = Vector3(500.0, 100.0, 500.0)
	view.update_camera()
	editor.back_view()
	check(view.center.is_equal_approx(Vector3(10.0, 100.0, 10.0)),
		"Back restores the view before the last camera gesture (got %s)" % str(view.center))
	check(editor.view_history.is_empty(), "Back consumes its history entry")

	# Bounded history: the oldest entries fall off after 16.
	editor.view_history.clear()
	for index in 20:
		view.center = Vector3(float(index) * 10.0, 100.0, 0.0)
		view.update_camera()
		editor.push_view_history()
	check(editor.view_history.size() == 16, "Back history stays bounded at 16 entries (got %d)" % editor.view_history.size())

	# --- R28: Insert reset ------------------------------------------------------
	editor.view_history.clear()
	view.center = Vector3(999.0, 130.0, -999.0)
	view.yaw = 2.0
	view.pitch = 0.3
	view.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	view.update_camera()
	editor.reset_view_home()
	var centre := _map_centre(view)
	check(view.camera.projection == Camera3D.PROJECTION_ORTHOGONAL,
		"Insert resets to the canonical orthographic top view")
	check(view.center.is_equal_approx(centre), "Insert centres the view on the map")
	check(is_equal_approx(view.yaw, view.NORTH) and is_equal_approx(view.pitch, 1.54),
		"Insert restores the documented top yaw/pitch, north up")
	check(not view.fly and not editor.fly_button.button_pressed,
		"Insert leaves Fly off and never edits the document")

	# --- R27: contextual Focus --------------------------------------------------
	editor.object_tool.set_active(false)
	editor.last_cursor = Vector2(-1, -1)
	editor.update_focus_label()
	check(editor.focus_button.text == "Focus",
		"Focus falls back to the cursor label when nothing is selected (got '%s')" % editor.focus_button.text)
	var centre_target: Dictionary = editor.focus_target()
	check(String(centre_target.get("label", "")).contains("map centre"),
		"Focus explains the map-centre fallback instead of silently doing nothing")
	editor.last_cursor = Vector2(100, 120)
	editor.update_focus_label()
	var cursor_target: Dictionary = editor.focus_target()
	check(String(cursor_target.get("label", "")).contains("last terrain cursor"),
		"Focus names the last terrain cursor as its target (got '%s')" % String(cursor_target.get("label", "")))
	editor.object_tool.set_active(true)
	editor.object_tool.selected = 0
	editor.update_focus_label()
	check(editor.focus_button.text == "Focus Sel",
		"Focus label names the selected object target (got '%s')" % editor.focus_button.text)
	editor.focus_terrain()
	check(view.center.is_equal_approx(doc.object_position(0)),
		"Focus moves the camera to the selected object instead of the cursor")
	check(not editor.focus_button.tooltip_text.is_empty() and editor.focus_button.tooltip_text.contains("obstacl01"),
		"Focus tooltip exposes the exact object identity")

	# --- R09: profiles + persisted settings -------------------------------------
	editor.apply_camera_profile("rts")
	check(editor.camera_profile == "rts" and not view.fly,
		"RTS profile keeps ground panning and leaves Fly off")
	check(view.pitch >= 0.45 and view.pitch <= 1.20, "RTS profile clamps the pitch into the pan band")
	var saved := ConfigFile.new()
	check(saved.load(cfg_path) == OK and String(saved.get_value("camera", "profile", "")) == "rts",
		"camera profile persists in user settings, not map data")
	editor.apply_camera_profile("fly")
	check(view.fly and editor.fly_button.button_pressed, "Fly profile owns the free-flight flag")
	editor.apply_camera_profile("orbit")
	check(not view.fly and not editor.fly_button.button_pressed, "Orbit profile turns free flight off")

	# --- Input ownership --------------------------------------------------------
	check(editor.camera_keyboard_blocked(LineEdit.new()), "a LineEdit owns the keyboard over the camera")
	check(editor.camera_keyboard_blocked(TextEdit.new()), "a TextEdit owns the keyboard over the camera")
	check(editor.camera_keyboard_blocked(SpinBox.new()), "a SpinBox owns the keyboard over the camera")
	check(editor.camera_keyboard_blocked(GraphEdit.new()), "a GraphEdit owns the keyboard over the camera")
	check(editor.camera_keyboard_blocked(OptionButton.new()), "an OptionButton owns the keyboard over the camera")
	check(not editor.camera_keyboard_blocked(Control.new()), "a plain Control does not block camera movement")

	# --- NS21 F86-02: independent motions across an idle boundary --------------
	# Move A -> release -> idle -> Move B -> release -> Back -> Back. The idle
	# return used to bypass _end_view_motion(), so Move B joined Move A's
	# gesture and the post-A starting snapshot was never captured.
	for profile in ["orbit", "rts", "fly"]:
		editor.apply_camera_profile(profile)
		editor.view_history.clear()
		editor._view_motion_active = false
		view.center = Vector3(120.0, 120.0, 120.0)
		view.yaw = 0.4
		view.pitch = 0.8
		view.distance = 400.0
		view.update_camera()
		var start_view: Dictionary = view.view_snapshot()
		editor._begin_view_motion()
		if view.fly:
			view.fly_step(1.0, 0.0, 0.0, 1.0)
		else:
			view.rts_step(1.0, 0.0, 0.5, 1.0)
		var after_a: Dictionary = view.view_snapshot()
		check(not editor.view_snapshots_equal(after_a, start_view), "%s: move A changed the view" % profile)
		editor._process(0.016)
		check(not editor._view_motion_active, "%s: the idle boundary finalizes camera motion" % profile)
		editor._begin_view_motion()
		if view.fly:
			view.fly_step(0.0, 1.0, 0.0, 1.0)
		else:
			view.rts_step(0.0, 1.0, 0.5, 1.0)
		editor._process(0.016)
		check(not editor._view_motion_active, "%s: the second idle boundary finalizes camera motion" % profile)
		editor.back_view()
		check(editor.view_snapshots_equal(view.view_snapshot(), after_a),
			"%s: first Back restores the view after move A" % profile)
		editor.back_view()
		check(editor.view_snapshots_equal(view.view_snapshot(), start_view),
			"%s: second Back restores the view before move A" % profile)
		check(editor.view_history.is_empty(), "%s: both independent starting snapshots were consumed" % profile)

	# --- NS21 F86-03: activity-aware frame policy ------------------------------
	editor._frame_policy_focused = true
	editor._last_frame_activity_ms = 0
	check(editor._frame_policy_target(false, true) == 30,
		"focused idle keeps the 30 fps idle budget")
	check(editor._frame_policy_target(false, false) == 10,
		"unfocused idle drops to the 10 fps budget")
	editor._last_frame_activity_ms = Time.get_ticks_msec()
	check(editor._frame_policy_target(false, true) >= 60,
		"recent input holds the active cap (display refresh, never below 60)")
	editor._last_frame_activity_ms = 0
	check(editor._frame_policy_target(true, true) >= 60,
		"live camera/gesture work is never capped at idle pacing")
	editor.frame_fps_cap = 120
	check(editor._frame_policy_target(true, true) == 120,
		"the explicit frame cap bounds live work")
	editor.frame_fps_cap = 0
	editor._last_frame_activity_ms = Time.get_ticks_msec() - 700
	check(editor._frame_policy_target(false, true) >= 60,
		"activity hysteresis stays active inside 750 ms")
	editor._last_frame_activity_ms = Time.get_ticks_msec() - 900
	check(editor._frame_policy_target(false, true) == 30,
		"activity hysteresis expires after 750 ms")

	# --- NS22 F87-07: active-window monitor refresh selection ------------------
	editor._active_screen_source = func(): return 2
	editor._display_refresh_rate_source = func(screen: int): return 100.0 if screen == 2 else 50.0
	check(editor._display_refresh() == 100,
		"the monitor hosting the active window supplies the active rate (100 Hz)")
	check(editor._frame_policy_target(true, true) == 100,
		"live work follows the active monitor's 100 Hz when no explicit cap is set")
	editor._active_screen_source = func(): return 0
	check(editor._display_refresh() == 50,
		"moving the active window to another monitor selects that monitor's rate (50 Hz)")
	editor._display_refresh_rate_source = func(_screen: int): return -1.0
	check(editor._display_refresh() == editor.FRAME_FPS_ACTIVE,
		"an unavailable refresh rate falls back to the active cap")
	editor._display_refresh_rate_source = func(_screen: int): return 12.0
	check(editor._display_refresh() == editor.FRAME_FPS_IDLE,
		"a below-idle driver rate is floored at the idle cap")
	editor._display_refresh_rate_source = func(_screen: int): return 1000.0
	check(editor._display_refresh() == 240,
		"a bogus driver rate is bounded at 240 Hz")
	editor._active_screen_source = Callable()
	editor._display_refresh_rate_source = Callable()
	editor.frame_fps_cap = 100
	check(editor._frame_policy_target(true, true) == 100,
		"an explicit frame cap overrides display refresh")
	editor.frame_fps_cap = 0

	# --- NS22 F87-05: floating-panel focus keeps the application active --------
	editor._app_focus_source = func(): return true
	editor._frame_policy_focused = false
	editor._focus_serial += 1
	editor._on_child_window_focus_changed(true)
	check(editor._frame_policy_focused,
		"focus on a floating panel marks the application active")
	check(editor._frame_policy_target(false, editor._frame_policy_focused) == 30,
		"floating-panel focus uses the focused idle budget")
	editor._apply_focus_loss_cancel(-1)
	check(editor._frame_policy_focused,
		"a deferred focus check with a focused floating panel stays active")
	editor._app_focus_source = func(): return false
	editor._apply_focus_loss_cancel(-1)
	check(not editor._frame_policy_focused,
		"no focused editor window yields the unfocused policy")
	check(editor._frame_policy_target(false, editor._frame_policy_focused) == 10,
		"unfocused idle stays at 10 FPS")
	editor._app_focus_source = Callable()
	editor.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	check(editor._frame_policy_focused,
		"returning from another application restores the focused policy")

	# --- Camera actions create zero document Undo -------------------------------
	check(doc.undo_stack.size() == undo_before,
		"every camera action left the document Undo stack untouched (%d -> %d)" % [undo_before, doc.undo_stack.size()])

	print("Camera/input suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
