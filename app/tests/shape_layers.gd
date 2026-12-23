extends SceneTree
## Focused non-destructive shape-layer suite (SAIHANDOFF-2 W8.3 first slice: R02/R22).
##
## Pins the first complete vertical slice: a Slope/Shape layer stores parameters with
## a stable UID and composes deltas over the committed terrain without changing the
## committed document; Live recomputation never compounds a displayed preview; A→B→A
## is deterministic; enable/opacity/order/duplicate/delete/rename each commit one
## Undo; Bake consumes the layers in one transaction; BZMAG round-trips them; native
## export stages the composed heights while every non-TER member stays byte-identical.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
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


func _params(start: Vector2, end: Vector2, target: float) -> Dictionary:
	return {
		"start": start,
		"end": end,
		"start_height": 100.0,
		"mode": "elevation",
		"target_height": target,
		"angle_deg": 0.0,
		"width_m": 32.0,
		"falloff_m": 8.0,
		"profile": "flat",
		"amplitude_m": 10.0,
		"terrace_levels": 4,
	}


func _batch() -> Dictionary:
	return {"mode": "single", "count": 1, "spacing_m": 64.0, "mirror_x": false, "mirror_z": false}


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass plgr_bzn scratch_dir")
		quit(2)
		return
	var plgr_raw := args[0]
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)
	var plgr := _stage_plgr(plgr_raw, scratch)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("shape-layers-editor.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame
	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.slope_studio.begin(doc, Vector2(0, 0))
	for _i in 2:
		await process_frame
	var committed := doc.package.terrain.heights.duplicate()

	# --- Add as a layer: no committed mutation ---------------------------------
	var undo_add := doc.undo_stack.size()
	var uid_a := doc.add_shape_layer(_params(Vector2(-32, -32), Vector2(32, -32), 140.0), _batch(), "Alpha")
	check(uid_a > 0 and doc.shape_layers.size() == 1, "Add creates a shape layer with a stable UID")
	check(doc.undo_stack.size() == undo_add + 1, "Adding a shape layer is one Undo entry")
	check(doc.edits.is_empty() and doc.package.terrain.heights == committed,
		"adding a layer does not commit height edits")
	check(doc.preview_shape_layers() and doc.preview_owner == "shape_layer",
		"the layer stack previews through the shared preview pipeline")
	check(not doc.preview_after.is_empty(), "the composed preview contributes samples")
	check(doc.edits.is_empty(), "the preview still leaves committed edits empty")
	doc.clear_preview()
	check(doc.package.terrain.heights == committed, "clearing the preview restores the committed heights exactly")

	# --- A -> B -> A determinism ------------------------------------------------
	doc.preview_shape_layers()
	var a_after: Dictionary = doc.preview_after.duplicate()
	check(doc.set_shape_layer_params(uid_a, _params(Vector2(-32, -32), Vector2(32, -32), 170.0), _batch()),
		"layer parameters can be updated")
	doc.clear_preview()
	doc.preview_shape_layers()
	check(doc.preview_after != a_after, "B parameters change the composed result")
	check(doc.set_shape_layer_params(uid_a, _params(Vector2(-32, -32), Vector2(32, -32), 140.0), _batch()),
		"layer parameters can be restored")
	doc.clear_preview()
	doc.preview_shape_layers()
	check(doc.preview_after == a_after, "A -> B -> A returns the exact first composition")

	# --- Two layers, enable/opacity, order-independent addition ----------------
	var uid_b := doc.add_shape_layer(_params(Vector2(-32, 32), Vector2(32, 32), 60.0), _batch(), "Beta")
	check(uid_b > uid_a, "the second layer gets the next UID")
	doc.preview_shape_layers()
	var both := doc.preview_after.duplicate()
	check(doc.object_groups.is_empty() and both.size() >= a_after.size(),
		"two layers compose a wider affected set")
	var b_only := {}
	for index: int in both:
		if not a_after.has(index):
			b_only[index] = both[index]
	check(not b_only.is_empty(), "the second layer contributes its own region")
	check(doc.set_shape_layer_enabled(uid_b, false), "a layer can be muted")
	doc.preview_shape_layers()
	var muted := doc.preview_after.duplicate()
	check(muted == a_after, "muting the second layer returns exactly the first layer's composition")
	check(doc.set_shape_layer_enabled(uid_b, true), "a layer can be re-enabled")
	check(doc.set_shape_layer_opacity(uid_b, 0.5), "layer opacity is editable")
	doc.preview_shape_layers()
	var half := doc.preview_after.duplicate()
	var first_index: int = b_only.keys()[0]
	var base_value: float = doc.shape_baseline()[first_index]
	var full_delta: float = float(both[first_index]) - base_value
	var half_delta: float = float(half[first_index]) - base_value
	check(absf(half_delta - full_delta * 0.5) < 0.06,
		"opacity 0.5 halves the layer delta (%.2f -> %.2f)" % [full_delta, half_delta])
	check(doc.set_shape_layer_opacity(uid_b, 1.0), "opacity restores")
	var order_undo := doc.undo_stack.size()
	check(doc.reorder_shape_layer(uid_b, -1), "layers can be reordered")
	check(int(doc.shape_layers[0]["uid"]) == uid_b and doc.undo_stack.size() == order_undo + 1,
		"reorder updates the stable order in one Undo")
	doc.preview_shape_layers()
	check(doc.preview_after == both, "additive composition is order-independent today")

	# --- Panel rows act on their own layer UID ---------------------------------
	editor.slope_studio.begin(doc, Vector2.ZERO)
	for _i in 2:
		await process_frame
	var rows: Array = editor.slope_studio.shape_list.get_children()
	check(rows.size() == 2, "the Shape Layers panel lists both layers")
	if rows.size() == 2:
		var second_check: CheckBox = rows[1].get_child(0)
		second_check.button_pressed = false
		check(not bool(doc.shape_layers[1]["enabled"]) and bool(doc.shape_layers[0]["enabled"]),
			"the second row's checkbox toggles only the second layer")
		rows = editor.slope_studio.shape_list.get_children()
		var second_again: CheckBox = rows[1].get_child(0)
		second_again.button_pressed = true

	# --- Ownership: a foreign slope preview is refused while layers own it ------
	check(not doc.preview_slope_shape(_params(Vector2(0, 0), Vector2(32, 0), 130.0), _batch()),
		"a live slope parameter preview is refused while the shape-layer preview owns the document")
	check(doc.preview_owner == "shape_layer", "the shape-layer preview keeps ownership")

	# --- Rename / duplicate, refusal cases -------------------------------------
	check(doc.rename_shape_layer(uid_a, "Alpha Renamed"), "layers can be renamed")
	check(not doc.rename_shape_layer(uid_a, "Ä"), "non-ASCII layer names are refused")
	var dup := doc.duplicate_shape_layer(uid_a)
	check(dup > uid_b and doc.shape_layers.size() == 3, "duplicate creates a new UID and record")
	check(doc.remove_shape_layer(dup), "duplicate can be removed")

	# --- Bake consumes the layers in one transaction ---------------------------
	doc.preview_shape_layers()
	var composed_before_bake: Dictionary = doc.preview_after.duplicate()
	var bake_undo := doc.undo_stack.size()
	check(doc.bake_shape_layers(), "bake commits the composed shape layers")
	check(doc.shape_layers.is_empty() and doc.next_shape_uid == 1, "bake consumes the layer records")
	check(doc.undo_stack.size() == bake_undo + 1, "bake is exactly one Undo entry")
	check(not doc.has_preview(), "bake clears the preview")
	check(doc.edits.size() > 0, "bake writes authoring height edits")
	for index: int in composed_before_bake:
		check(absf(doc.package.terrain.heights[index] - float(composed_before_bake[index])) < 0.0005,
			"baked sample %d equals the composed preview" % index)
		break
	doc.undo()
	check(doc.package.terrain.heights == committed and doc.shape_layers.size() == 2,
		"one Undo restores both the committed heights and the consumed layers")
	doc.redo()
	check(doc.edits.size() > 0 and doc.shape_layers.is_empty(), "Redo re-applies the bake")

	# --- BZMAG persistence and strict validation -------------------------------
	var real := Document.new()
	check(real.open(plgr), "open the real fixture: " + real.error)
	var span := Vector2(real.package.terrain.dimensions) * 0.2
	var center := Vector2.ZERO
	var layer_uid := real.add_shape_layer(_params(center - span, center + span, real.package.terrain.heights[0] + 25.0), _batch(), "Persisted Shape")
	check(layer_uid > 0, "add a shape layer on the real fixture")
	check(real.set_shape_layer_opacity(layer_uid, 0.7) and real.set_shape_layer_enabled(layer_uid, false),
		"persist opacity and enabled state")
	var nonce := str(Time.get_ticks_usec())
	var project := scratch.path_join("shape-layers-%s.bzmag" % nonce)
	var writer := Snapshots.new()
	check(writer.save_project(real, project), "save the project with shape layers: " + writer.error)
	var reopened := Document.new()
	check(reopened.open(project), "reopen the saved project: " + reopened.error)
	check(reopened.shape_layers.size() == 1, "reopen restores the shape layer")
	var restored: Dictionary = reopened.shape_layers[0]
	check(int(restored["uid"]) == layer_uid and String(restored["name"]) == "Persisted Shape"
		and is_equal_approx(float(restored["opacity"]), 0.7) and bool(restored["enabled"]) == false,
		"reopen restores UID, name, opacity and enabled state")
	check((restored["params"] as Dictionary) == (real.shape_layers[0]["params"] as Dictionary),
		"reopen restores the exact parameters")
	check(reopened.next_shape_uid == real.next_shape_uid, "reopen preserves the next layer UID")

	var text := FileAccess.get_file_as_string(project)
	var data: Dictionary = JSON.parse_string(text)
	var bad_data: Dictionary = data.duplicate(true)
	var bad_layers: Array = bad_data["shapeLayers"]
	bad_layers[0]["params"]["width_m"] = -5.0
	var bad_path := scratch.path_join("shape-layers-bad-%s.bzmag" % nonce)
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE)
	bad_file.store_string(JSON.stringify(bad_data, "", true, true))
	bad_file.close()
	var bad := Document.new()
	check(not bad.open(bad_path) and bad.error.contains("shape layer"),
		"an invalid saved shape-layer profile is rejected before normalization")

	# --- Native export stages composed heights and keeps other bytes ----------
	var plain := Document.new()
	check(plain.open(plgr), "open a plain fixture for export")
	var layered := Document.new()
	check(layered.open(plgr), "open a second fixture for the layered export")
	var terrain := layered.package.terrain
	var export_params := _params(Vector2(0, 0), Vector2(64, 0), terrain.heights[terrain.heights.size() / 2 + 256] + 20.0)
	var export_uid := layered.add_shape_layer(export_params, _batch(), "Export Shape")
	check(export_uid > 0, "add the export shape layer")
	var expected_edits := layered.export_heights()
	check(layered.shape_export_error().is_empty(), "the shape composition exports without error")
	check(not expected_edits.is_empty(), "the export height set includes the shape contribution")
	var plain_dir := scratch.path_join("export-plain-%s" % nonce)
	var layered_dir := scratch.path_join("export-layered-%s" % nonce)
	check(writer.export_native(plain, plain_dir), "export the plain fixture: " + writer.error)
	check(writer.export_native(layered, layered_dir), "export the layered fixture: " + writer.error)
	for member: String in plain.package.files.keys():
		if member == plain.package.terrain_name:
			continue
		var a := FileAccess.get_file_as_bytes(plain_dir.path_join(member))
		var b := FileAccess.get_file_as_bytes(layered_dir.path_join(member))
		check(a == b, "non-TER member '%s' stays byte-identical with shape layers" % member)
	var reimported := Package.new()
	check(reimported.open(layered_dir.path_join(layered.package.source_path.get_file())), "reimport the layered export")
	check(reimported.error == "", "the layered export reimports cleanly: " + reimported.error)
	var mismatches := 0
	for index: int in expected_edits:
		if absf(reimported.terrain.heights[index] - float(expected_edits[index])) > 0.11:
			mismatches += 1
	check(mismatches == 0, "every composed shape sample reimports from the staged TER (mismatches=%d)" % mismatches)
	check(reimported.terrain.heights != plain.package.terrain.heights,
		"the layered TER actually differs where the shape contributes")

	# --- A composition error refuses the export instead of writing partial data --
	var over := _params(Vector2(0, 0), Vector2(64, 0), 5000.0)
	check(layered.set_shape_layer_params(export_uid, over, _batch()), "an extreme target passes layer admission")
	layered.export_heights()
	check(not layered.shape_export_error().is_empty(), "an over-range composition reports an export error")
	var refused_dir := scratch.path_join("export-refused-%s" % nonce)
	check(not writer.export_native(layered, refused_dir), "native export refuses an over-range shape composition")
	check(not FileAccess.file_exists(refused_dir.path_join(layered.package.bzn_name)),
		"a refused export leaves no staged native map")

	print("Shape layer suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
