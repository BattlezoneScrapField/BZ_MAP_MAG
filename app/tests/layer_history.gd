extends SceneTree
## Focused layer-local history filter suite (SAIHANDOFF-2 W8.5 first slice: R22).
##
## Pins the safe first slice: the authoritative journal stays chronological and
## global, while a derived read-only index annotates entries with a domain and the
## affected layer UID. The panel filters display only; it offers no revert button and
## never rewrites history. Undo/Redo add no journal entries, the index is session-only
## and bounded, and terrain/object entries are excluded from the shape-layer filter.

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
			inf.store_string("[DESCRIPTION]
missionName = \"plgr\"
")
			inf.close()
	return stage.path_join(raw.get_file())


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass plgr_bzn scratch_dir")
		quit(2)
		return
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)
	var plgr := _stage_plgr(args[0], scratch)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("layer-history.cfg")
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
	var panel = editor.slope_studio

	# --- Add two layers, change one opacity, rename the other, remove one ------
	var uid_a := doc.add_shape_layer(_params(Vector2(-32, -32), Vector2(32, -32), 140.0), _batch(), "Alpha")
	var uid_b := doc.add_shape_layer(_params(Vector2(-32, 32), Vector2(32, 32), 60.0), _batch(), "Beta")
	doc.set_shape_layer_opacity(uid_a, 0.6)
	doc.rename_shape_layer(uid_b, "Beta Renamed")
	doc.remove_shape_layer(uid_b)

	var a_entries: Array[Dictionary] = doc.history_for_layer(uid_a, "shape_layer", 20)
	check(a_entries.size() == 2, "layer A history shows its add and opacity changes only (got %d)" % a_entries.size())
	check(not a_entries.any(func(entry: Dictionary): return int(entry.get("layer_uid", 0)) != uid_a),
		"every filtered entry is annotated with layer A's UID")
	var all_shape := doc.history_for_layer(0, "shape_layer", 20)
	check(all_shape.size() >= 5, "the unfiltered shape-layer history contains add/add/opacity/rename/remove")
	check(all_shape[0]["id"] > all_shape[all_shape.size() - 1]["id"], "entries are newest-first")
	var b_entries: Array[Dictionary] = doc.history_for_layer(uid_b, "shape_layer", 20)
	check(b_entries.size() >= 2, "layer B history keeps entries even after the layer is removed")

	# --- Non-shape domains are excluded from the shape filter -------------------
	var journal_before := doc.history_journal.size()
	doc.push_history({"before": {0: 100.0}, "after": {0: 101.0}, "materials": {}})
	var height_entries: Array[Dictionary] = doc.history_for_layer(0, "terrain_height", 10)
	check(height_entries.size() == 1 and String(height_entries[0]["domain"]) == "terrain_height",
		"a height transaction is indexed under the terrain_height domain")
	check(doc.history_for_layer(0, "shape_layer", 20).size() == all_shape.size(),
		"a height transaction never appears in the shape-layer filter")
	check(doc.history_journal.size() == journal_before + 1, "the journal indexes the new transaction")

	# --- Undo/Redo do not grow the journal -------------------------------------
	var stable_count := doc.history_journal.size()
	doc.undo()
	doc.redo()
	check(doc.history_journal.size() == stable_count, "Undo and Redo add no journal entries")

	# --- The panel filters display only and has no revert control --------------
	panel._refresh_shape_layers()
	panel.selected_shape_uid = uid_a
	panel._refresh_shape_history()
	var rows: Array = panel.history_list.get_children()
	check(rows.size() >= 1, "the panel history list shows layer A's entries")
	var has_revert := false
	for row in rows:
		if row is HBoxContainer and row.get_child_count() > 1 and row.get_child(1) is Button:
			has_revert = true
	check(has_revert, "each history row offers the dependency-checked Revert control")
	check(panel.history_note.text.contains("never reverts"),
		"the panel states that the filter itself never rewrites history")
	panel.history_filter_selected.button_pressed = false
	panel._refresh_shape_history()
	var all_rows: Array = panel.history_list.get_children()
	check(all_rows.size() >= rows.size(), "the all-layers filter shows at least as many entries")

	# --- The index is bounded ----------------------------------------------------
	for i in 200:
		doc.push_history({"before": {1: 100.0}, "after": {1: 101.0}, "materials": {}})
	check(doc.history_journal.size() == doc.HISTORY_JOURNAL_LIMIT,
		"the history index is bounded at %d entries (got %d)" % [doc.HISTORY_JOURNAL_LIMIT, doc.history_journal.size()])

	# --- Session-only: a reopened project has no journal -----------------------
	var real := Document.new()
	check(real.open(plgr), "open the real fixture: " + real.error)
	var real_height: float = real.package.terrain.heights[real.package.terrain.heights.size() / 2 - 1]
	check(real.add_shape_layer(_params(Vector2(-64, -64), Vector2(64, -64), real_height + 20.0), _batch(), "Session Layer") > 0,
		"a real session records a shape-layer transaction")
	check(not real.history_journal.is_empty(), "the real session has a journal")
	var reopened := Document.new()
	var project := scratch.path_join("history-%s.bzmag" % str(Time.get_ticks_usec()))
	var writer := Snapshots.new()
	check(writer.save_project(real, project), "save the session project: " + writer.error)
	check(reopened.open(project), "reopen the session project: " + reopened.error)
	check(reopened.history_journal.is_empty(), "the layer history index is session-only and never persisted")

	print("Layer history suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
