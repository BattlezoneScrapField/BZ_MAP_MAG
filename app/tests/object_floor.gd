extends SceneTree
## Focused Place-to-Floor suite (SAIHANDOFF-2 W5: R25).
##
## Pins the capability-aware inspector slice: canonical bilinear terrain sampling,
## an explicit floor offset, one atomic Undo for single and group placement, an
## explicit Free Y refusal for airborne/bridge objects, and a truthful read-only note
## for Pitch/Roll/Scale that the verified native writer does not store.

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
	# One raised sample under the world origin: exact at (0,0), bilinear around it.
	terrain.heights[256 * 512 + 256] = 120.0
	terrain.min_height = 0.0
	terrain.max_height = 200.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	doc.package.objects.append({
		"transform": Transform3D(Basis(), Vector3(0.0, 150.0, 0.0)),
		"odf": "obstacl01",
		"label": "",
	})
	doc.package.objects.append({
		"transform": Transform3D(Basis(), Vector3(4.0, 160.0, 0.0)),
		"odf": "obstacl02",
		"label": "",
	})
	return doc


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-object-floor")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("object-floor.cfg")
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
	editor.object_tool.bind(doc, editor.top, editor.scene_view)
	editor.set_center_mode(editor.workspace_state.CenterMode.SPLIT_3D_2D)
	for _i in 2:
		await process_frame
	var panel = editor.object_attributes

	# --- Canonical bilinear sampling -------------------------------------------
	panel.refresh(doc, 0)
	check(is_equal_approx(panel.terrain_height_at(0.0, 0.0), 120.0),
		"the exact raised sample is read at the world origin (%.1f)" % panel.terrain_height_at(0.0, 0.0))
	check(is_equal_approx(panel.terrain_height_at(4.0, 0.0), 100.0),
		"the neighbouring flat sample is read exactly (%.1f)" % panel.terrain_height_at(4.0, 0.0))
	check(is_equal_approx(panel.terrain_height_at(1.0, 0.0), 110.0),
		"a position between samples interpolates bilinearly (%.1f)" % panel.terrain_height_at(1.0, 0.0))
	check(panel.meta_label.text.contains("Scale read-only") and panel.meta_label.text.contains("full 3x3 basis"),
		"the inspector states that the unsupported transform field is read-only, not silently fake")

	# --- Single object: offset, one Undo ---------------------------------------
	var undo_before := doc.undo_stack.size()
	panel.floor_offset.value = 2.5
	panel.place_to_floor()
	check(is_equal_approx(doc.object_position(0).y, 122.5),
		"Place to Floor snaps to the terrain height plus the explicit offset (%.1f)" % doc.object_position(0).y)
	check(doc.undo_stack.size() == undo_before + 1,
		"Place to Floor commits exactly one Undo entry")
	doc.undo()
	check(is_equal_approx(doc.object_position(0).y, 150.0), "Undo restores the original object height")

	# --- Group: per-object floor heights, still one atomic Undo ----------------
	var pair: Array[int] = [0, 1]
	panel.refresh_selection(doc, pair)
	check(panel.selected_views.size() == 2, "the inspector holds the two-object selection")
	var group_undo := doc.undo_stack.size()
	panel.place_to_floor()
	check(is_equal_approx(doc.object_position(0).y, 122.5) and is_equal_approx(doc.object_position(1).y, 102.5),
		"group placement uses each object's own terrain height (%.1f / %.1f)" % [
			doc.object_position(0).y, doc.object_position(1).y])
	check(doc.undo_stack.size() == group_undo + 1,
		"group Place to Floor is one atomic Undo entry")
	doc.undo()
	check(is_equal_approx(doc.object_position(0).y, 150.0) and is_equal_approx(doc.object_position(1).y, 160.0),
		"one Undo restores every group member's original height")

	# --- Free Y refuses instead of burying airborne objects --------------------
	panel.refresh(doc, 0)
	panel.free_y.button_pressed = true
	var free_undo := doc.undo_stack.size()
	panel.place_to_floor()
	check(panel.status_label.text.contains("Free Y"),
		"Free Y explains the refusal instead of snapping an airborne object (got '%s')" % panel.status_label.text)
	check(is_equal_approx(doc.object_position(0).y, 150.0), "Free Y leaves the object height untouched")
	check(doc.undo_stack.size() == free_undo, "a Free Y refusal creates no Undo entry")
	panel.free_y.button_pressed = false

	# --- No selection disables the controls ------------------------------------
	panel.refresh(doc, -1)
	check(panel.floor_btn.disabled and panel.free_y.disabled,
		"Place to Floor and Free Y are disabled without a selection")

	print("Place-to-Floor suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
