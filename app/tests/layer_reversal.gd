extends SceneTree
## Focused dependency-safe local reversal suite (SAIHANDOFF-2 W8.5: R22).
##
## Pins the safe second slice: a local revert is a *new compensating transaction* at
## the current head, never history surgery. It is refused when a later shape-layer
## transaction depends on the target layer or a stack-wide change exists; the global
## Undo stack can undo the compensation itself. The UI exposes the action per row.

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


func _has_uid(list: Array, uid: int) -> bool:
	for item in list:
		if item is Dictionary and int((item as Dictionary).get("uid", 0)) == uid:
			return true
	return false


func _entry_id_for(doc: Document, uid: int, predicate: Callable) -> int:
	var entries: Array[Dictionary] = doc.history_for_layer(uid, "shape_layer", 40)
	for entry: Dictionary in entries:
		if bool(predicate.call(entry)):
			return int(entry.get("id", -1))
	return -1


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-layer-reversal")
	DirAccess.make_dir_recursive_absolute(scratch)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("reversal.cfg")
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

	var uid_a := doc.add_shape_layer(_params(Vector2(-32, -32), Vector2(32, -32), 140.0), _batch(), "Alpha")
	var uid_b := doc.add_shape_layer(_params(Vector2(-32, 32), Vector2(32, 32), 60.0), _batch(), "Beta")
	doc.set_shape_layer_opacity(uid_a, 0.5)
	doc.rename_shape_layer(uid_b, "Beta Renamed")
	doc.remove_shape_layer(uid_b)

	var add_a := _entry_id_for(doc, uid_a, func(entry: Dictionary) -> bool:
		var before: Array = entry.get("before", [])
		var after: Array = entry.get("after", [])
		return not _has_uid(before, uid_a) and _has_uid(after, uid_a))
	var opacity_a := _entry_id_for(doc, uid_a, func(entry: Dictionary) -> bool:
		var before: Array = entry.get("before", [])
		var after: Array = entry.get("after", [])
		if before.is_empty() or after.is_empty():
			return false
		var before_record: Dictionary = before[0]
		var after_record: Dictionary = after[0]
		return float(before_record.get("opacity", 1.0)) != float(after_record.get("opacity", 1.0)))
	var remove_b := _entry_id_for(doc, uid_b, func(entry: Dictionary) -> bool:
		var before: Array = entry.get("before", [])
		var after: Array = entry.get("after", [])
		return _has_uid(before, uid_b) and not _has_uid(after, uid_b))
	check(add_a > 0 and opacity_a > 0 and remove_b > 0,
		"the journal identifies the add, opacity and remove transactions (add=%d opacity=%d remove=%d)" % [add_a, opacity_a, remove_b])

	# --- A later same-layer change blocks the older revert --------------------
	var blocked := doc.can_revert_shape_history(add_a)
	check(not bool(blocked.get("ok", false)) and String(blocked.get("reason", "")).contains("depends"),
		"reverting the add is refused because a later opacity change depends on it")
	check(doc.shape_layers.size() == 1, "the refused revert changes nothing")

	# --- Revert the newest same-layer change as a compensating transaction ---
	var undo_before := doc.undo_stack.size()
	var journal_before := doc.history_journal.size()
	check(doc.revert_shape_history(opacity_a), "the newest independent shape change is reverted")
	check(is_equal_approx(float(doc.shape_layer_by_uid(uid_a).get("opacity", 0.0)), 1.0),
		"the layer opacity returns to the pre-transaction value")
	check(doc.undo_stack.size() == undo_before + 1 and doc.history_journal.size() == journal_before + 1,
		"the revert is one new global history entry and one journal entry")
	var original_entry := {}
	for entry: Dictionary in doc.history_journal:
		if int(entry.get("id", -1)) == opacity_a:
			original_entry = entry.duplicate(true)
	check(not original_entry.is_empty() and float(original_entry["after"][0]["opacity"]) == 0.5,
		"the original transaction payload is preserved, not rewritten")
	doc.undo()
	check(is_equal_approx(float(doc.shape_layer_by_uid(uid_a).get("opacity", 0.0)), 0.5),
		"global Undo undoes the compensating revert")
	doc.redo()
	check(is_equal_approx(float(doc.shape_layer_by_uid(uid_a).get("opacity", 0.0)), 1.0),
		"global Redo re-applies the revert")

	# --- Reverting a removal restores the exact record at its old position ---
	check(doc.revert_shape_history(remove_b), "the removed layer can be restored")
	var restored_b := doc.shape_layer_by_uid(uid_b)
	check(not restored_b.is_empty() and String(restored_b.get("name", "")) == "Beta Renamed",
		"the restored layer keeps its exact record, including the renamed name")
	check(doc.shape_layers.size() == 2, "the restored layer returns to the stack")

	# --- Stack-wide changes need global Undo ---------------------------------
	doc.reorder_shape_layer(uid_b, -1)
	var stack_wide := _entry_id_for(doc, 0, func(entry: Dictionary) -> bool:
		return int(entry.get("layer_uid", 0)) == 0)
	check(stack_wide > 0, "the reorder transaction is indexed as stack-wide")
	var wide := doc.can_revert_shape_history(stack_wide)
	check(not bool(wide.get("ok", false)) and String(wide.get("reason", "")).contains("stack-wide"),
		"a stack-wide transaction is refused with a global-Undo hint")

	# --- The panel row performs the same guarded revert ----------------------
	doc.set_shape_layer_opacity(uid_a, 0.25)
	editor.slope_studio._refresh_shape_layers()
	editor.slope_studio._refresh_shape_history()
	var rows: Array = editor.slope_studio.history_list.get_children()
	var pressed := false
	for row in rows:
		if row is HBoxContainer and row.get_child_count() > 1 and row.get_child(1) is Button:
			(row.get_child(1) as Button).pressed.emit()
			pressed = true
			break
	check(pressed, "the history row exposes a Revert button")
	check(is_equal_approx(float(doc.shape_layer_by_uid(uid_a).get("opacity", 0.0)), 1.0),
		"the row revert restores the opacity through a compensating change")
	check(editor.slope_studio.message.text.contains("compensating"),
		"the panel explains that the revert is a new change, not history surgery")

	print("Layer reversal suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
