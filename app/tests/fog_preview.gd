extends SceneTree
## Focused fog preview suite (SAIHANDOFF-2 W3: R18).
##
## Pins the user-visible contract: a valid Start < End pair enables real depth fog,
## an invalid pair never silently disables fog (the last valid range stays visible and
## the panel states why), authored values are never reordered by the preview, and the
## explicit Swap action repairs the pair.

const EditorScene := preload("res://editor.tscn")
const EnvironmentStudio := preload("res://tools/environment_studio.gd")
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
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _fields(start: float, end: float) -> Dictionary:
	return {
		"fogColor": [0.2, 0.25, 0.3, 1.0],
		"fogStart": start,
		"fogEnd": end,
		"visibilityRange": 900.0,
		"sunPeriod": 24.0,
		"sunAngle": 12.0,
		"sunColor": [1.0, 0.95, 0.9, 1.0],
		"ambientColor": [0.4, 0.42, 0.45, 1.0],
	}


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-fog-preview")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("fog-test.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	for _i in 3:
		await process_frame
	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	for _i in 2:
		await process_frame
	var view = editor.scene_view
	var env: Environment = view.world_env.environment

	# --- Valid pair enables real depth fog ---------------------------------------
	var status: Dictionary = view.apply_environment_preview(_fields(100.0, 700.0), true)
	check(bool(status.get("applied", false)) and bool(status.get("fog", false)),
		"a valid fog range reports an applied preview")
	check(String(status.get("error", "")).is_empty(), "a valid fog range reports no error")
	check(env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH,
		"a valid range enables depth fog on the real environment")
	check(is_equal_approx(env.fog_depth_begin, 100.0) and is_equal_approx(env.fog_depth_end, 700.0),
		"the near/far distances match the authored values (%.0f/%.0f)" % [env.fog_depth_begin, env.fog_depth_end])

	# --- Invalid pair keeps the last valid preview alive -------------------------
	status = view.apply_environment_preview(_fields(1265.0, 865.0), true)
	check(bool(status.get("fog", false)), "an invalid range still reports the retained fog")
	check(env.fog_enabled, "an invalid Start>=End pair never silently disables fog when a valid preview exists")
	check(is_equal_approx(env.fog_depth_begin, 100.0) and is_equal_approx(env.fog_depth_end, 700.0),
		"the retained preview keeps the last valid near/far range (%.0f/%.0f)" % [env.fog_depth_begin, env.fog_depth_end])
	check(String(status.get("error", "")).contains("Fog Start must be below Fog End"),
		"the refusal names the exact rule (got '%s')" % String(status.get("error", "")))
	check(String(status.get("error", "")).contains("last valid"),
		"the refusal states that the last valid preview is kept")

	# --- No prior valid range: explicit disabled state with an explanation -------
	view.apply_environment_preview({}, false)
	check(not env.fog_enabled, "disabling the preview clears fog")
	status = view.apply_environment_preview(_fields(45.0, 45.0), true)
	check(not bool(status.get("fog", false)) and not env.fog_enabled,
		"an equal Start/End pair with no prior preview is an explicit disabled state")
	check(not String(status.get("error", "")).is_empty(), "the disabled state carries an explanation")

	# --- No silent reorder ------------------------------------------------------
	var authored := _fields(1265.0, 865.0)
	status = view.apply_environment_preview(authored, true)
	check(is_equal_approx(float(authored["fogStart"]), 1265.0) and is_equal_approx(float(authored["fogEnd"]), 865.0),
		"the preview never rewrites the authored Start/End values")

	# --- Non-finite input is refused, not rendered -------------------------------
	view.apply_environment_preview({}, false)
	status = view.apply_environment_preview(_fields(INF, 700.0), true)
	check(not bool(status.get("fog", false)) and not String(status.get("error", "")).is_empty(),
		"a non-finite fog distance is refused with an explanation")
	check(not env.fog_enabled, "a non-finite fog distance never enables a broken fog range")

	# --- Studio inline validation and explicit Swap ------------------------------
	var studio: EnvironmentStudio = EnvironmentStudio.new()
	root.add_child(studio)
	for _i in 2:
		await process_frame
	studio.fog_start_field.value = 1265.0
	studio.fog_end_field.value = 865.0
	check(not studio.fog_range_error().is_empty(),
		"the panel reports Start >= End inline before Apply")
	check(studio.status_label.text.contains("Fog Start must be below Fog End"),
		"the panel status carries the exact refusal")
	check(not studio.swap_button.disabled, "Swap Start/End is offered as the explicit repair")
	var before_swap := studio.preview_environment()
	check(is_equal_approx(float(before_swap["fogStart"]), 1265.0),
		"the authored value is visible in the form before the repair")
	studio.swap_fog_range()
	check(is_equal_approx(studio.fog_start_field.value, 865.0) and is_equal_approx(studio.fog_end_field.value, 1265.0),
		"Swap exchanges the authored values exactly once")
	check(studio.fog_range_error().is_empty(), "Swap repairs the range and clears the error")
	check(studio.swap_button.disabled, "Swap is disabled again once the pair is valid")

	# --- Debounced live preview --------------------------------------------------
	var previews := [0]
	studio.preview_changed.connect(func(): previews[0] = int(previews[0]) + 1)
	studio.preview_check.set_pressed_no_signal(true)
	studio.fog_start_field.value = 200.0
	studio.fog_end_field.value = 900.0
	studio.flush_preview()
	check(int(previews[0]) == 1, "one debounced live-preview request reaches the editor")
	var live := studio.preview_environment()
	status = view.apply_environment_preview(live, true)
	check(bool(status.get("fog", false)) and is_equal_approx(env.fog_depth_begin, 200.0),
		"the live control values drive the real fog distances (%.0f)" % env.fog_depth_begin)

	print("Fog preview suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
