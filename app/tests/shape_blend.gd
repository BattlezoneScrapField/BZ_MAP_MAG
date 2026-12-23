extends SceneTree
## Focused shape-layer blend/ordering suite (SAIHANDOFF-2 W8.2/8.4: R02/R22).
##
## Pins explicit, ordered composition math: add accumulates deltas, max/min clamp the
## running result against the layer's shaped absolute value, replace overwrites. Order
## is meaningful for clamped modes and deterministic for pure add layers. Blend modes
## persist through BZMAG and the Slope Studio row exposes the choice.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const ShapeLayers := preload("res://core/shape_layers.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _stage_plgr(raw: String, scratch: String) -> String:
	var stage := scratch.path_join("plgr-stage")
	DirAccess.make_dir_recursive_absolute(stage)
	var source_dir := raw.get_base_dir()
	var dir := DirAccess.open(source_dir)
	if dir != null:
		for file_name: String in dir.get_files():
			if file_name.to_lower().begins_with(raw.get_file().get_basename().to_lower() + "."):
				var bytes := FileAccess.get_file_as_bytes(source_dir.path_join(file_name))
				var output := FileAccess.open(stage.path_join(file_name), FileAccess.WRITE)
				if output != null:
					output.store_buffer(bytes)
					output.close()
	var inf_path := stage.path_join(raw.get_file().get_basename() + ".inf")
	if not FileAccess.file_exists(inf_path):
		var inf := FileAccess.open(inf_path, FileAccess.WRITE)
		if inf != null:
			inf.store_string("[DESCRIPTION]\r\nmissionName = \"plgr\"\r\n")
			inf.close()
	return stage.path_join(raw.get_file())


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
	doc.package.granularity = 0.1
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _layer(uid: int, target: float, blend: String, opacity: float = 1.0) -> Dictionary:
	return ShapeLayers.normalize({
		"uid": uid,
		"name": "Layer %d" % uid,
		"enabled": true,
		"opacity": opacity,
		"blend": blend,
		"params": {
			"start": Vector2(-32, -32),
			"end": Vector2(32, -32),
			"start_height": 100.0,
			"mode": "elevation",
			"target_height": target,
			"angle_deg": 0.0,
			"width_m": 32.0,
			"falloff_m": 8.0,
			"profile": "flat",
			"amplitude_m": 10.0,
			"terrace_levels": 4,
		},
		"batch": {"mode": "single", "count": 1, "spacing_m": 64.0, "mirror_x": false, "mirror_z": false},
	})


func _compose_value(layers: Array, baseline: PackedFloat32Array, index: int) -> float:
	var composed := ShapeLayers.compose(layers, Vector2i(512, 512), Vector2i(-256, -256), baseline, 3200.0)
	check(String(composed.get("error", "")).is_empty(), "compose reports no error")
	return float(composed["values"].get(index, baseline[index]))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass plgr_bzn scratch_dir")
		quit(2)
		return
	var plgr := _stage_plgr(args[0], args[1])
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)

	var baseline := PackedFloat32Array()
	baseline.resize(512 * 512)
	baseline.fill(100.0)
	var index := 240 * 512 + 256  # centre of the shared shape region (world 0,-32)
	var a := _layer(1, 140.0, "add")
	var b_max := _layer(2, 120.0, "max")
	var a_delta := float(ShapeLayers.evaluate_layer(a, Vector2i(512, 512), Vector2i(-256, -256), baseline, 3200.0)["values"].get(index, 0.0))
	var b_delta := float(ShapeLayers.evaluate_layer(b_max, Vector2i(512, 512), Vector2i(-256, -256), baseline, 3200.0)["values"].get(index, 0.0))
	var a_abs := 100.0 + a_delta
	var b_abs := 100.0 + b_delta
	check(a_delta > 0.0 and b_delta > 0.0 and not is_equal_approx(a_delta, b_delta),
		"both layers produce distinct positive deltas inside the shared region")

	# --- Order matters for clamped modes ---------------------------------------
	var add_then_max := _compose_value([a, b_max], baseline, index)
	var max_then_add := _compose_value([b_max, a], baseline, index)
	check(is_equal_approx(add_then_max, maxf(a_abs, b_abs)),
		"add then max clamps the running result (%.2f)" % add_then_max)
	check(is_equal_approx(max_then_add, b_abs + a_delta),
		"max then add accumulates the later delta over the clamped result (%.2f)" % max_then_add)
	check(add_then_max != max_then_add, "the documented order is meaningful for clamped modes")

	# --- min and replace ---------------------------------------------------------
	var b_min := _layer(3, 120.0, "min")
	check(is_equal_approx(_compose_value([a, b_min], baseline, index), minf(a_abs, b_abs)),
		"min clamps the running result downward")
	var b_replace := _layer(4, 120.0, "replace")
	check(is_equal_approx(_compose_value([a, b_replace], baseline, index), b_abs),
		"replace overwrites the running result")

	# --- Opacity scales the candidate before clamping ---------------------------
	var b_half := _layer(5, 120.0, "max", 0.5)
	var half_candidate := 100.0 + b_delta * 0.5
	check(is_equal_approx(_compose_value([b_half], baseline, index), half_candidate),
		"opacity 0.5 halves the max candidate (%.2f)" % half_candidate)
	check(is_equal_approx(_compose_value([a, b_half], baseline, index), maxf(a_abs, half_candidate)),
		"max keeps the larger running value after opacity scaling")

	# --- Pure add layers stay additive in any order ----------------------------
	var c_add := _layer(6, 130.0, "add")
	var c_delta := float(ShapeLayers.evaluate_layer(c_add, Vector2i(512, 512), Vector2i(-256, -256), baseline, 3200.0)["values"].get(index, 0.0))
	var first := _compose_value([a, c_add], baseline, index)
	var second := _compose_value([c_add, a], baseline, index)
	check(is_equal_approx(first, second),
		"two add layers are order-independent (%.2f / %.2f)" % [first, second])
	check(is_equal_approx(first, 100.0 + a_delta + c_delta),
		"two add layers sum their deltas (%.2f)" % first)

	# --- Document API: blend validation, persistence, UI -----------------------
	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("blend.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame
	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.slope_studio.begin(doc, Vector2.ZERO)
	for _i in 2:
		await process_frame
	var uid := doc.add_shape_layer(a["params"], a["batch"], "Blend Layer")
	check(uid > 0 and String(doc.shape_layer_by_uid(uid).get("blend", "")) == "add",
		"new layers default to the add blend")
	var blend_undo := doc.undo_stack.size()
	check(not doc.set_shape_layer_blend(uid, "bogus"), "an unknown blend is refused")
	check(doc.undo_stack.size() == blend_undo, "a refused blend records no history")
	check(doc.set_shape_layer_blend(uid, "max"), "a valid blend is stored")
	check(String(doc.shape_layers[0]["blend"]) == "max" and doc.undo_stack.size() == blend_undo + 1,
		"the blend change is one Undo entry")

	editor.slope_studio._refresh_shape_layers()
	var rows: Array = editor.slope_studio.shape_list.get_children()
	var blend_pick: OptionButton = null
	if not rows.is_empty():
		for child in rows[0].get_children():
			if child is OptionButton:
				blend_pick = child
	check(blend_pick != null, "the layer row exposes a blend selector")
	if blend_pick != null:
		check(blend_pick.selected == 1, "the selector shows the stored max mode")
		blend_pick.select(3)
		blend_pick.item_selected.emit(3)
		check(String(doc.shape_layer_by_uid(uid).get("blend", "")) == "replace",
			"choosing a mode updates the layer through the document API")

	var real := Document.new()
	check(real.open(plgr), "open the real fixture: " + real.error)
	var real_height: float = real.package.terrain.heights[real.package.terrain.heights.size() / 2 - 1]
	var seeded := _layer(1, real_height + 20.0, "min")
	var real_uid := real.add_shape_layer(seeded["params"], seeded["batch"], "Persisted Blend")
	check(real_uid > 0 and real.set_shape_layer_blend(real_uid, "min"), "set min on the real fixture")
	check(String(real.shape_layers[0]["blend"]) == "min", "the real fixture stores min")
	var nonce := str(Time.get_ticks_usec())
	var project := scratch.path_join("blend-%s.bzmag" % nonce)
	var writer := Snapshots.new()
	check(writer.save_project(real, project), "save the blend project: " + writer.error)
	var reopened := Document.new()
	check(reopened.open(project), "reopen the blend project: " + reopened.error)
	check(String(reopened.shape_layers[0].get("blend", "")) == "min", "reopen restores the blend mode")

	var text := FileAccess.get_file_as_string(project)
	var data: Dictionary = JSON.parse_string(text)
	var bad: Dictionary = data.duplicate(true)
	var bad_layers: Array = bad["shapeLayers"]
	bad_layers[0]["blend"] = "bogus"
	var bad_path := scratch.path_join("blend-bad-%s.bzmag" % nonce)
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE)
	bad_file.store_string(JSON.stringify(bad, "", true, true))
	bad_file.close()
	var rejected := Document.new()
	check(not rejected.open(bad_path) and rejected.error.contains("blend"),
		"an invalid saved blend is rejected before normalization")

	print("Shape blend suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
