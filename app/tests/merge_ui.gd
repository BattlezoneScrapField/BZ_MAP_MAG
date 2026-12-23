extends SceneTree
## Production-workflow witness for the semantic terrain merge.
##
## Drives the real editor scene and the real docked Merge dialog headlessly:
## local edit + external native rewrite + File > Merge External Changes preview,
## Apply, watcher re-binding, Undo conflict re-arm, per-conflict local decision,
## Cancel and the up-to-date refusal. No standalone script path is used.

const EditorScene := preload("res://editor.tscn")
const Terrain := preload("res://formats/terrain_v5.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Package := preload("res://formats/map_package.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const WorkspaceState := preload("res://ui/workspace_state.gd")
const DockLayout := preload("res://ui/dock_layout.gd")

var failures := 0
var editor = null
var doc = null
var scratch := ""
var brave := ""


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _settle(frames: int = 2) -> void:
	for _i in frames:
		await process_frame


func f32(value: float) -> float:
	var one := PackedFloat32Array()
	one.resize(1)
	one[0] = value
	return one[0]


func dict_sum(source: Dictionary) -> int:
	var total := 0
	for key: Variant in source:
		total += int(source[key])
	return total


func copy_file(from_path: String, to_path: String) -> bool:
	var input := FileAccess.open(from_path, FileAccess.READ)
	if input == null:
		return false
	var output := FileAccess.open(to_path, FileAccess.WRITE)
	if output == null:
		input.close()
		return false
	output.store_buffer(input.get_buffer(input.get_length()))
	output.close()
	input.close()
	return true


func patch_bzn(map_path: String, transforms: Dictionary, removals: Array, path_edits: Dictionary) -> bool:
	var package := Package.new()
	if not package.open(map_path):
		return false
	var bytes := package.member_bytes(package.bzn_name)
	var patched := BznObjects.patch_objects(bytes, package.objects, transforms, removals, [], package.object_count_offset, package.object_insert_offset, {}, {})
	if patched.is_empty():
		return false
	bytes = patched["bytes"]
	var paths := BznPaths.new()
	if not paths.read(bytes, package.bzn_version):
		return false
	if not path_edits.is_empty():
		bytes = paths.patch(bytes, path_edits)
		if bytes.is_empty():
			return false
	var handle := FileAccess.open(map_path, FileAccess.WRITE)
	if handle == null:
		return false
	handle.store_buffer(bytes)
	handle.close()
	return true


func _points_equal(left: Array, right: Array) -> bool:
	if left.size() != right.size():
		return false
	for index in left.size():
		if not (left[index] is Vector2) or not (right[index] is Vector2):
			return false
		if left[index] != right[index]:
			return false
	return true



func stage_case(tag: String) -> String:
	var folder := scratch.path_join(tag)
	DirAccess.make_dir_recursive_absolute(folder)
	var stem := brave.get_file().get_basename().to_lower()
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_basename() != stem:
			continue
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	return folder.path_join(stem + ".bzn")


func patch_ter(map_path: String, changes: Dictionary, colours: Dictionary = {}) -> bool:
	var path := map_path.get_basename() + ".ter"
	var terrain := Terrain.new()
	if not terrain.decode(FileAccess.get_file_as_bytes(path)):
		printerr("Could not decode staged TER: " + terrain.error)
		return false
	var encoded := terrain.encode(changes, colours if not colours.is_empty() else null)
	if encoded.is_empty():
		return false
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(encoded)
	output.close()
	return FileAccess.get_file_as_bytes(path) == encoded


## Rewrites one native coverage sample exactly as another editor would. The
## production encoder rebuilds that lane's block and preserves every other layer.
func patch_weight_byte(map_path: String, layer: int, index: int, value: int) -> bool:
	var path := map_path.get_basename() + ".ter"
	var terrain := Terrain.new()
	if not terrain.decode(FileAccess.get_file_as_bytes(path)):
		printerr("Could not decode staged TER: " + terrain.error)
		return false
	var override := {2: {}, 3: {}, 4: {}}
	override[layer] = {index: value}
	var encoded := terrain.encode({}, null, null, override)
	if encoded.is_empty():
		return false
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(encoded)
	output.close()
	return FileAccess.get_file_as_bytes(path) == encoded


## Rewrites one native RGB sample exactly as another editor would, expanding only
## the containing block's colour layer.
func patch_colour_word(map_path: String, index: int, word: int) -> bool:
	var path := map_path.get_basename() + ".ter"
	var bytes := FileAccess.get_file_as_bytes(path)
	var terrain := Terrain.new()
	if not terrain.decode(bytes):
		printerr("Could not decode staged TER: " + terrain.error)
		return false
	var point := terrain.sample_at(index)
	var block := terrain.block_at(point)
	var start := int(terrain.block_offsets[block])
	var end := int(terrain.block_offsets[block + 1])
	var flags := int(bytes[start])
	var colour_at: int = start + 1 + int(Terrain.SIZES[0]) * (256 if flags & 1 else 1)
	var colour := PackedByteArray()
	if flags & 2:
		colour = bytes.slice(colour_at, colour_at + 256 * 3)
	else:
		var one := bytes.slice(colour_at, colour_at + 3)
		for sample in 256:
			colour.append_array(one)
	var serial := (point.y % 16) * 16 + point.x % 16
	colour[serial * 3] = (word >> 16) & 255
	colour[serial * 3 + 1] = (word >> 8) & 255
	colour[serial * 3 + 2] = word & 255
	var new_flags := flags | 2
	var payload := PackedByteArray()
	payload.append(new_flags)
	var cursor := start + 1
	for layer in Terrain.SIZES.size():
		var size: int = Terrain.SIZES[layer]
		var length := size * (256 if flags & (1 << layer) else 1)
		if layer == 1:
			payload.append_array(colour)
		else:
			payload.append_array(bytes.slice(cursor, cursor + length))
		cursor += length
	var out := bytes.slice(0, start)
	out.append_array(payload)
	out.append_array(bytes.slice(end, bytes.size()))
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(out)
	output.close()
	return FileAccess.get_file_as_bytes(path) == out


func terrain_heights() -> PackedFloat32Array:
	return doc.package.terrain.heights.duplicate()


## Rewrites one block into the expanded equivalent representation: the uniform
## colour sample is repeated across all 256 slots and the storage flag is
## promoted. Decoded values are identical; only the native file identity changes.
func expand_colour_representation(map_path: String) -> bool:
	var path := map_path.get_basename() + ".ter"
	var bytes := FileAccess.get_file_as_bytes(path)
	var terrain := Terrain.new()
	if not terrain.decode(bytes):
		printerr("Could not decode staged TER: " + terrain.error)
		return false
	for block in terrain.block_offsets.size() - 1:
		var start := int(terrain.block_offsets[block])
		var end := int(terrain.block_offsets[block + 1])
		var flags := int(bytes[start])
		if flags & 2:
			continue
		var cursor := start + 1 + int(Terrain.SIZES[0]) * (256 if flags & 1 else 1)
		var one := bytes.slice(cursor, cursor + 3)
		var colour := PackedByteArray()
		for sample in 256:
			colour.append_array(one)
		var new_flags := flags | 2
		var payload := PackedByteArray()
		payload.append(new_flags)
		var at := start + 1
		for layer in Terrain.SIZES.size():
			var size: int = Terrain.SIZES[layer]
			var length := size * (256 if flags & (1 << layer) else 1)
			if layer == 1:
				payload.append_array(colour)
			else:
				payload.append_array(bytes.slice(at, at + length))
			at += length
		var out := bytes.slice(0, start)
		out.append_array(payload)
		out.append_array(bytes.slice(end, bytes.size()))
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null:
			return false
		output.store_buffer(out)
		output.close()
		return FileAccess.get_file_as_bytes(path) == out
	return false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	brave = String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("merge-ui.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	root.size = Vector2i(1280, 720)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)

	# --- Production ready-merge flow through the docked Merge dialog ---------
	var map1 := stage_case("ui-ready")
	check(editor.open_map(map1), "setup: the staged map opens in the editor")
	await _settle(3)
	doc = editor.document
	var dimensions: Vector2i = doc.package.terrain.dimensions
	var a := 1 + 1 * dimensions.x
	var b := 17 + 1 * dimensions.x
	var original: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var local_a := f32(original[a] + 5.0)
	doc.set_height(a, original[a] + 5.0)
	check(patch_ter(map1, {b: original[b] + 3.0}), "setup: the external native TER changed")
	editor.set_2d_dock_placement(DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES)
	await _settle(2)
	check(editor.top_dock_box.get_parent() == editor.right_bottom_host and not editor.merge_dialog.visible,
		"preview: closed Merge leaves 2D directly docked without a phantom tab")
	editor.open_merge_dialog()
	await _settle(2)
	var dialog = editor.merge_dialog
	check(dialog.visible, "preview: File > Merge External Changes opens the merge dialog")
	check(editor.dock_layout.panel_zone("merge") == "right_bottom", "preview: the merge surface is docked in the right-bottom workspace zone")
	var merge_tabs := dialog.get_parent() as TabContainer
	check(merge_tabs != null and merge_tabs.get_tab_count() == 2,
		"preview: Merge joins the right-bottom tab stack with 2D")
	if merge_tabs != null:
		check(merge_tabs.current_tab == merge_tabs.get_tab_idx_from_control(dialog),
			"preview: the newly opened Merge tab is active")
		var human_titles := true
		var tab_titles: Array[String] = []
		for tab_i in merge_tabs.get_tab_count():
			var tab_title := merge_tabs.get_tab_title(tab_i)
			tab_titles.append(tab_title)
			if tab_title.begins_with("@"):
				human_titles = false
		check(human_titles and ("Merge" in tab_titles) and ("2D Top View" in tab_titles),
			"preview: dock tabs use human panel titles: " + str(tab_titles))
		var top_tab := merge_tabs.get_tab_idx_from_control(editor.top_dock_box)
		merge_tabs.current_tab = top_tab
		await _settle(2)
		check(String(dialog.plan.get("state", "")) == SemanticMerge.STATE_READY,
			"preview: switching to the 2D tab preserves the merge preview")
		merge_tabs.current_tab = merge_tabs.get_tab_idx_from_control(dialog)
		await _settle(2)
		check(dialog.visible and String(dialog.plan.get("state", "")) == SemanticMerge.STATE_READY,
			"preview: returning to the Merge tab restores the active preview")
	check(String(dialog.plan.get("state", "")) == SemanticMerge.STATE_READY, "preview: the disjoint plan is READY")
	check(String(dialog.counts.text).contains("1 local-only") and String(dialog.counts.text).contains("1 external-only"), "preview: the dialog reports local and external independent counts")
	check(not dialog.get_ok_button().disabled, "preview: Apply is enabled with no conflicts")
	dialog.confirmed.emit()
	await _settle(2)
	check(not dialog.visible, "apply: a successful merge closes the dialog")
	check(dialog.plan.is_empty() and dialog.document == null, "apply: the plan and its document reference are released")
	check(editor.top_dock_box.get_parent() == editor.right_bottom_host and editor.top.is_visible_in_tree(),
		"apply: closing Merge returns the 2D view as the sole right-bottom panel")
	check(editor.right_bottom_host.get_node_or_null("DockTabStack_right_bottom") == null,
		"apply: closing Merge dissolves the empty tab stack")
	editor.set_2d_dock_placement(DockLayout.PLACEMENT_2D_CENTER_RIGHT)
	await _settle(2)
	check(doc.package.terrain.heights[a] == local_a, "apply: the local-only sample survives")
	check(doc.package.terrain.heights[b] == f32(original[b] + 3.0), "apply: the external-only sample is taken")
	check(editor.conflict_badge.text == "", "apply: the conflict badge clears after the accepted merge")
	check(editor.has_unsaved_changes(), "apply: the merge is tracked as unsaved document state")
	var autosave_root := scratch.path_join("autosaves")
	check(editor.autosave_now(autosave_root), "apply: the merged state autosaves")
	var autosave_doc := Document.new()
	check(autosave_doc.open(editor.last_autosave), "apply: the autosave reopens: " + autosave_doc.error)
	check(autosave_doc.package.terrain.heights[b] == f32(original[b] + 3.0), "apply: the autosave keeps the accepted external height")
	check(autosave_doc.edits.has(a), "apply: the autosave keeps the local edit over the adopted baseline")

	# Undo returns to the conflict state and the real watcher notices again.
	doc.undo()
	await _settle(2)
	check(doc.package.terrain.heights[b] == original[b], "undo: the pre-merge field is restored")
	editor.map_watch.verify_now()
	editor._update_conflict_badge()
	check(editor.conflict_badge.text == "[EXTERNAL CONFLICT]", "undo: the real watcher re-arms the external conflict")
	doc.redo()
	await _settle(2)
	check(doc.package.terrain.heights[b] == f32(original[b] + 3.0), "redo: the accepted merge returns")

	# --- Conflict decisions are made in the dialog ---------------------------
	var map2 := stage_case("ui-conflict")
	check(editor.open_map(map2), "setup: the conflicting map opens")
	await _settle(3)
	doc = editor.document
	var original2: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var local2 := f32(original2[a] + 5.0)
	doc.set_height(a, original2[a] + 5.0)
	check(patch_ter(map2, {a: original2[a] + 7.0}), "setup: the external TER conflicts on the same sample")
	editor.open_merge_dialog()
	await _settle(2)
	check(int(dialog.plan.get("conflictCount", 0)) == 1, "conflict: the dialog previews exactly one conflict")
	dialog._step(1)
	await _settle(1)
	check(editor.scene_view.center.is_finite(), "conflict: navigating a conflict focuses a finite camera target")
	check(dialog.get_ok_button().disabled, "conflict: Apply is disabled until the conflict is decided")
	check(String(dialog.summary.text).contains("conflict"), "conflict: the dialog summary names the conflict count")
	dialog._decide("local")
	check(not dialog.get_ok_button().disabled, "conflict: a local decision enables Apply")
	check(dialog.focus_sample.get_connections().size() > 0, "conflict: the dialog is wired to focus the viewport")
	dialog._reset_all_decisions()
	check(dialog.decisions.is_empty() and dialog.get_ok_button().disabled, "conflict: reset retires every decision and disables Apply")
	dialog._decide_all("external")
	check(dialog.decisions.size() == 1 and not dialog.get_ok_button().disabled, "conflict: a bulk external decision enables Apply")
	dialog._reset_all_decisions()
	dialog._decide_all("local")
	check(dialog.decisions.size() == 1 and not dialog.get_ok_button().disabled, "conflict: a bulk local decision enables Apply")

	# --- T-138: Original / Local / External / Composed comparison surfaces ---
	var compare_plan: Dictionary = dialog.plan
	var original_view := SemanticMerge.compose_visual(compare_plan, {}, "original")
	var local_view := SemanticMerge.compose_visual(compare_plan, {}, "local")
	var external_view := SemanticMerge.compose_visual(compare_plan, {}, "external")
	var composed_view := SemanticMerge.compose_visual(compare_plan, {}, "composed")
	check(String(original_view.get("viewMode", "")) == "original", "comparison: the original surface is labelled")
	check(original_view.get("heights") == compare_plan.get("baselineHeights"), "comparison: original heights are the exact baseline samples")
	check(local_view.get("heights") == compare_plan.get("localHeights"), "comparison: local heights are the exact local samples")
	check(external_view.get("heights") == compare_plan.get("externalHeights"), "comparison: external heights are the exact external samples")
	check(String(composed_view.get("viewMode", "")) == "composed", "comparison: the composed surface is labelled")
	check(dialog.comparison_option.item_count == 4, "comparison: the selector exposes all four surfaces")
	dialog.comparison_option.select(2)
	dialog.comparison_option.item_selected.emit(2)
	check(String(dialog.comparison_mode) == "local", "comparison: selecting Local changes the preview mode")
	dialog.comparison_option.select(0)
	dialog.comparison_option.item_selected.emit(0)
	check(String(dialog.comparison_mode) == "composed", "comparison: selecting Composed restores the merged surface")

	# --- Recheck keeps exactly the decisions whose conflict is unchanged ------
	var recheck_new := 3 + 3 * dimensions.x
	var recheck_new_original := original2[recheck_new]
	dialog.refresh()
	await _settle(1)
	check(String(dialog.decisions.get(a, "")) == "local", "recheck: an unchanged conflict keeps its decision")
	check(not dialog.get_ok_button().disabled, "recheck: preserved decisions keep Apply enabled")
	doc.set_height(a, original2[a] + 4.0)
	dialog.refresh()
	await _settle(1)
	check(not dialog.decisions.has(a), "recheck: a changed local value invalidates the stale decision")
	check(dialog.get_ok_button().disabled, "recheck: an invalidated decision disables Apply")
	dialog._decide_all("external")
	check(String(dialog.decisions.get(a, "")) == "external", "recheck: the conflict can be re-decided after invalidation")
	doc.set_height(recheck_new, recheck_new_original + 2.0)
	check(patch_ter(map2, {recheck_new: recheck_new_original + 9.0}), "recheck: a second conflict is added elsewhere")
	dialog.refresh()
	await _settle(1)
	check(String(dialog.decisions.get(a, "")) == "external", "recheck: a new conflict elsewhere preserves the unchanged decision")
	check(not dialog.decisions.has(recheck_new), "recheck: the new conflict starts undecided")
	dialog._apply_decision(recheck_new, "local")
	check(dialog.decisions.size() == 2, "recheck: both conflicts are decided before the removal witness")
	doc.set_height(recheck_new, recheck_new_original)
	check(patch_ter(map2, {recheck_new: recheck_new_original}), "recheck: the second conflict is removed")
	dialog.refresh()
	await _settle(1)
	check(not dialog.decisions.has(recheck_new), "recheck: a removed conflict retires its decision")
	check(String(dialog.decisions.get(a, "")) == "external", "recheck: removing one conflict preserves the other")
	doc.set_height(a, local2)
	dialog.refresh()
	await _settle(1)
	check(not dialog.decisions.has(a), "recheck: restoring the value still invalidates the decision made for the changed value")
	dialog._decide_all("local")
	check(not dialog.get_ok_button().disabled, "recheck: the final decision enables Apply")

	# --- T-139: exact signature identity --------------------------------------
	# Adjacent float32 values must not collapse through display formatting.
	var adjacent := 1.0 + 1.1920928955078125e-07
	var sig_plan := {
		"ok": true, "documentId": 7, "terrainName": "synthetic",
		"terrainDimensions": Vector2i(8, 8), "terrainOrigin": Vector2i.ZERO,
		"baselineHeights": [1.0], "localHeights": [adjacent], "externalHeights": [1.0],
	}
	var sig_a: String = dialog._decision_signature(sig_plan, 0)
	sig_plan["localHeights"] = [1.0 + 2.384185791015625e-07]
	var sig_b: String = dialog._decision_signature(sig_plan, 0)
	check(sig_a != sig_b, "signature: adjacent float32 heights have distinct identities")

	# A reused pointer id with a changed native record is not the same object.
	var obj_plan := {
		"ok": true, "documentId": 7, "terrainName": "synthetic",
		"terrainDimensions": Vector2i(8, 8), "terrainOrigin": Vector2i.ZERO,
		"objectBaseline": {7: Transform3D.IDENTITY},
		"objectLocal": {7: Transform3D.IDENTITY},
		"objectExternal": {7: Transform3D.IDENTITY},
		"objectBaselineIdentity": {7: "aa"},
		"objectLocalIdentity": {7: "aa"},
		"objectExternalIdentity": {7: "aa"},
	}
	var obj_a: String = dialog._decision_signature(obj_plan, "o7:position")
	obj_plan["objectBaselineIdentity"] = {7: "bb"}
	var obj_b: String = dialog._decision_signature(obj_plan, "o7:position")
	check(obj_a != obj_b, "signature: changed object record identity with an unchanged transform is distinct")
	obj_plan["objectBaselineIdentity"] = {7: "aa"}
	var obj_c: String = dialog._decision_signature(obj_plan, "o8:position")
	check(obj_a != obj_c, "signature: a different native pointer id is a distinct conflict identity")

	# Path names are path metadata; the same points under another name are not
	# the same decision.
	var path_plan := {
		"ok": true, "documentId": 7, "terrainName": "synthetic",
		"terrainDimensions": Vector2i(8, 8), "terrainOrigin": Vector2i.ZERO,
		"pathBaseline": {3: PackedVector2Array([Vector2(0, 0), Vector2(1, 1)])},
		"pathLocal": {3: PackedVector2Array([Vector2(0, 0), Vector2(1, 2)])},
		"pathExternal": {3: PackedVector2Array([Vector2(0, 0), Vector2(1, 3)])},
		"pathNames": {3: "road"},
	}
	var path_a: String = dialog._decision_signature(path_plan, "p3:points")
	path_plan["pathNames"] = {3: "rail"}
	var path_b: String = dialog._decision_signature(path_plan, "p3:points")
	check(path_a != path_b, "signature: path metadata changes invalidate a points decision")

	# The same lane nibble under changed cross-lane material context is not the
	# same conflict.
	var tile_plan := {
		"ok": true, "documentId": 7, "terrainName": "synthetic",
		"terrainDimensions": Vector2i(8, 8), "terrainOrigin": Vector2i.ZERO,
		"tileBaseline": [0x11111111], "tileLocal": [0x11111112], "tileExternal": [0x11111113],
	}
	var tile_a: String = dialog._decision_signature(tile_plan, "t0:0")
	tile_plan["tileBaseline"] = [0x11111211]
	var tile_b: String = dialog._decision_signature(tile_plan, "t0:0")
	check(tile_a != tile_b, "signature: cross-lane material context is part of a tile identity")

	var weight_plan := {
		"ok": true, "documentId": 7, "terrainName": "synthetic",
		"terrainDimensions": Vector2i(8, 8), "terrainOrigin": Vector2i.ZERO,
		"weightBaseline": [PackedByteArray([1, 2]), PackedByteArray([3, 4]), PackedByteArray([5, 6]), PackedByteArray([7, 8])],
		"weightLocal": [PackedByteArray([1, 2]), PackedByteArray([3, 5]), PackedByteArray([5, 6]), PackedByteArray([7, 8])],
		"weightExternal": [PackedByteArray([1, 2]), PackedByteArray([3, 6]), PackedByteArray([5, 6]), PackedByteArray([7, 8])],
	}
	var weight_a: String = dialog._decision_signature(weight_plan, "a1:0")
	weight_plan["weightBaseline"] = [PackedByteArray([1, 2]), PackedByteArray([3, 4]), PackedByteArray([5, 6]), PackedByteArray([9, 8])]
	var weight_b: String = dialog._decision_signature(weight_plan, "a1:0")
	check(weight_a != weight_b, "signature: another coverage lane at the same sample is relevant context")

	var replay_started := Time.get_ticks_msec()
	var replay_sink := ""
	for replay_index in 2000:
		replay_sink = dialog._decision_signature(tile_plan, "t0:0")
	var replay_elapsed := Time.get_ticks_msec() - replay_started
	check(replay_elapsed < 2000, "signature: 2000 dense replays stay bounded (%.0f ms)" % replay_elapsed)
	check(not replay_sink.is_empty(), "signature: dense replay produced an identity")
	dialog.confirmed.emit()
	await _settle(2)
	check(doc.package.terrain.heights[a] == local2, "conflict: the local decision is applied")

	# --- Resolve Remaining preserves manual choices; Replace All overwrites ----
	var map2b := stage_case("ui-conflict-bulk")
	check(editor.open_map(map2b), "setup: the two-conflict map opens")
	await _settle(3)
	doc = editor.document
	var original2b: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var dims2b: Vector2i = doc.package.terrain.dimensions
	var conflict_a2b := 1 + 1 * dims2b.x
	var conflict_b2b := 2 + 2 * dims2b.x
	doc.set_height(conflict_a2b, original2b[conflict_a2b] + 5.0)
	doc.set_height(conflict_b2b, original2b[conflict_b2b] + 5.0)
	check(patch_ter(map2b, {conflict_a2b: original2b[conflict_a2b] + 7.0, conflict_b2b: original2b[conflict_b2b] + 7.0}), "setup: two height conflicts exist")
	editor.open_merge_dialog()
	await _settle(2)
	check(int(dialog.plan.get("conflictCount", 0)) == 2, "bulk: the dialog previews two conflicts")
	check(String(dialog.remaining_local_button.text).contains("Remaining") and String(dialog.bulk_local_button.text).contains("Replace All"), "bulk: remaining and replace-all are separate explicit actions")
	check(String(dialog.remaining_local_button.tooltip_text).contains("preserved") and String(dialog.bulk_local_button.tooltip_text).contains("Overwrite"), "bulk: the tooltips state the difference")
	var manual_key2b: Variant = dialog.conflict_keys[dialog.cursor]
	dialog._decide("local")
	check(String(dialog.decisions.get(manual_key2b, "")) == "local", "bulk: the manual decision is recorded")
	dialog._decide_remaining("external")
	check(dialog.decisions.size() == 2, "bulk: resolving remaining decides the undecided conflict")
	check(String(dialog.decisions.get(manual_key2b, "")) == "local", "bulk: resolving remaining preserves the earlier manual choice")
	var undecided_key2b: Variant = dialog.conflict_keys[0] if dialog.conflict_keys[0] != manual_key2b else dialog.conflict_keys[1]
	check(String(dialog.decisions.get(undecided_key2b, "")) == "external", "bulk: resolving remaining applies the requested side to the undecided conflict")
	dialog._decide_all("local")
	var all_local2b := true
	for key: Variant in dialog.conflict_keys:
		all_local2b = all_local2b and String(dialog.decisions.get(key, "")) == "local"
	check(all_local2b, "bulk: replace-all explicitly overwrites every decision")
	dialog._reset_all_decisions()
	check(dialog.decisions.is_empty() and dialog.get_ok_button().disabled, "bulk: reset clears every decision and disables Apply")
	dialog.canceled.emit()
	dialog.hide()
	await _settle(1)

	# --- Spatial regions, category filter and region-scoped decisions ---------
	var map2c := stage_case("ui-regions")
	check(editor.open_map(map2c), "setup: the region map opens")
	await _settle(3)
	doc = editor.document
	var dims2c: Vector2i = doc.package.terrain.dimensions
	var field2c: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var region_a2c := 1 + 1 * dims2c.x
	var region_b2c := 33 + 33 * dims2c.x
	var region_colour2c := 3 + 3 * dims2c.x
	doc.set_height(region_a2c, field2c[region_a2c] + 5.0)
	doc.set_height(region_b2c, field2c[region_b2c] + 5.0)
	var base_colour2c: int = doc.package.terrain.source_material_value(Terrain.Layer.COLOR, region_colour2c)
	var local_colour2c: int = (base_colour2c ^ 0x010000) & 0xffffff
	doc.apply_materials(Terrain.Layer.COLOR, {region_colour2c: local_colour2c})
	check(patch_ter(map2c, {region_a2c: field2c[region_a2c] + 7.0, region_b2c: field2c[region_b2c] + 7.0}), "setup: two isolated height conflicts exist")
	check(patch_colour_word(map2c, region_colour2c, (base_colour2c ^ 0x020000) & 0xffffff), "setup: one colour conflict exists")
	editor.open_merge_dialog()
	await _settle(2)
	check(int(dialog.plan.get("heightRegionCount", 0)) == 2, "regions: the plan reports two height regions")
	check(int(dialog.plan.get("colourRegionCount", 0)) == 1, "regions: the plan reports one colour region")
	check(String(dialog.counts.text).contains("Regions: 2 height · 1 colour"), "regions: the dialog counts regions")
	check(dialog.active_regions.size() == 3, "regions: both categories expose two height and one colour region")
	check(dialog.conflict_keys.size() == 3, "regions: both categories expose all three conflicts")
	# The heatmap keeps a derived block palette. One plan publishes it once; an
	# individual decision updates only the affected block, and a category change
	# re-derives membership instead of rebuilding per draw.
	check(editor.top._merge_cell_blocks.size() == 2, "heatmap cache: the published plan derives the two conflict blocks")
	var cached_sorted: Array = editor.top._merge_cell_blocks.duplicate()
	cached_sorted.sort()
	check(editor.top._merge_cell_blocks == cached_sorted, "heatmap cache: block membership stays deterministically sorted")
	var cache_rebuilds_before: int = int(editor.top._merge_cell_rebuilds)
	var cache_updates_before: int = int(editor.top._merge_cell_updates)
	dialog._apply_decision(region_a2c, "local")
	dialog._flush_overlay_deltas()
	check(int(editor.top._merge_cell_rebuilds) == cache_rebuilds_before, "heatmap cache: one decision does not re-derive the whole palette")
	check(int(editor.top._merge_cell_updates) == cache_updates_before + 1, "heatmap cache: one decision updates exactly its affected block")
	dialog._erase_decision(region_a2c)
	dialog._flush_overlay_deltas()
	check(int(editor.top._merge_cell_rebuilds) == cache_rebuilds_before, "heatmap cache: removing a decision still updates incrementally")
	dialog._on_category_filter(1)
	check(int(editor.top._merge_cell_rebuilds) == cache_rebuilds_before + 1, "heatmap cache: a category change re-derives membership once")
	check(editor.top._merge_cell_blocks.size() == 2, "heatmap cache: the height category keeps both height conflict blocks")
	dialog._on_category_filter(0)
	check(editor.top._merge_cell_blocks.size() == 2, "heatmap cache: restoring all categories restores every conflict block")
	dialog._on_category_filter(2)
	check(editor.top._merge_cell_blocks.size() == 1, "heatmap cache: the colour category keeps only the colour conflict block")
	dialog._on_category_filter(0)
	check(editor.top._merge_cell_blocks.size() == 2, "heatmap cache: all categories restore the union of conflict blocks")
	dialog._on_category_filter(1)
	check(dialog.active_keys.size() == 2, "filter: the height category exposes only the two height conflicts")
	check(String(dialog.region_label.text).contains("Height region 1 of 2"), "regions: the initial current region is labelled deterministically")
	dialog._region_step(1)
	check(dialog.region_cursor == 1, "regions: next region moves to the second height region")
	check(String(dialog.region_label.text).contains("Height region 2 of 2"), "regions: the second region is labelled")
	dialog._region_decide("local", false)
	check(String(dialog.decisions.get(region_b2c, "")) == "local", "regions: a region decision applies inside the selected region")
	check(not dialog.decisions.has(region_a2c), "regions: a region decision preserves conflicts outside the region")
	dialog._region_reset()
	check(not dialog.decisions.has(region_b2c), "regions: reset clears only the selected region")
	dialog._region_step(-1)
	check(dialog.region_cursor == 0, "regions: previous region returns to the first region")
	dialog._region_decide("external", false)
	check(String(dialog.decisions.get(region_a2c, "")) == "external", "regions: the first region decision applies")
	check(dialog.decisions.size() == 1, "regions: only the first region is decided")
	dialog._on_category_filter(2)
	check(dialog.active_keys.size() == 1 and dialog.active_keys[0] is String, "filter: the colour category exposes only the colour conflict")
	check(String(dialog.region_label.text).contains("Colour region 1 of 1"), "regions: the colour region is separate from the height regions")
	dialog._region_decide("local", false)
	check(String(dialog.decisions.get("c:%d" % region_colour2c, "")) == "local", "regions: the colour region decision applies to the colour key")
	dialog._on_category_filter(0)
	check(dialog.get_ok_button().disabled, "regions: the undecided second height conflict still blocks Apply")
	dialog._on_category_filter(1)
	dialog._region_step(1)
	check(dialog.region_cursor == 1, "regions: navigation skips the decided first region")
	dialog._region_decide("local", true)
	check(String(dialog.decisions.get(region_b2c, "")) == "local", "regions: remaining-in-region decides only the undecided region")
	check(not dialog.get_ok_button().disabled, "regions: every conflict is now decided")
	dialog.confirmed.emit()
	await _settle(2)
	check(doc.package.terrain.heights[region_a2c] == f32(field2c[region_a2c] + 7.0), "regions: the first region external choice is applied")
	check(doc.package.terrain.heights[region_b2c] == f32(field2c[region_b2c] + 5.0), "regions: the second region local choice is applied")
	check(doc.package.terrain.material_value(Terrain.Layer.COLOR, region_colour2c) == local_colour2c, "regions: the colour region local choice is applied")

	# --- Spatial selection modes, category scope and preserved decisions ------
	var map2d := stage_case("ui-selection-scope")
	check(editor.open_map(map2d), "setup: the selection-scope map opens")
	await _settle(3)
	doc = editor.document
	var dims2d: Vector2i = doc.package.terrain.dimensions
	var field2d: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var sel_h1 := 1 + 1 * dims2d.x
	var sel_h2 := 40 + 40 * dims2d.x
	var sel_c1 := 3 + 3 * dims2d.x
	doc.set_height(sel_h1, field2d[sel_h1] + 5.0)
	doc.set_height(sel_h2, field2d[sel_h2] + 5.0)
	var base_sel_colour: int = doc.package.terrain.source_material_value(Terrain.Layer.COLOR, sel_c1)
	var local_sel_colour: int = (base_sel_colour ^ 0x010000) & 0xffffff
	doc.apply_materials(Terrain.Layer.COLOR, {sel_c1: local_sel_colour})
	check(patch_ter(map2d, {sel_h1: field2d[sel_h1] + 7.0, sel_h2: field2d[sel_h2] + 7.0}, {sel_c1: (base_sel_colour ^ 0x020000) & 0xffffff}),
		"setup: two height conflicts and one colour conflict exist")
	editor.open_merge_dialog()
	await _settle(2)
	check(int(dialog.plan.get("conflictCount", 0)) == 2 and int(dialog.plan.get("colourConflictCount", 0)) == 1,
		"selection-scope: the plan exposes the mixed conflict set")
	var block_rect2d := Rect2i(0, 0, 16, 16)
	var both_summary: Dictionary = dialog.select_regions_in_rect(block_rect2d, 0, "regions")
	check(int(both_summary.get("conflicts", 0)) == 2 and dialog.selection_total == 2,
		"selection-scope: one block selects the local height and colour conflicts, not the far region")
	check(String(dialog.selection_label.text).contains("2 conflict"),
		"selection-scope: the label reports affected conflicts separately from regions")
	var selected_height_key: Variant = sel_h1
	var selected_colour_key: Variant = "c:%d" % sel_c1
	dialog._set_decision(selected_height_key, "local")
	dialog._selection_decide("external", true)
	check(String(dialog.decisions.get(selected_height_key, "")) == "local",
		"selection-scope: Remaining in Selection preserves an earlier manual choice")
	check(String(dialog.decisions.get(selected_colour_key, "")) == "external",
		"selection-scope: Remaining in Selection decides the undecided selected conflict")
	check(dict_sum(editor.top.merge_overlay_external.get("colour", {})) == 1,
		"selection-scope: the colour external decision reaches the heatmap")
	check(not dialog.decisions.has(sel_h2),
		"selection-scope: conflicts outside the selection stay undecided")
	dialog._selection_decide("local", false)
	check(String(dialog.decisions.get(selected_colour_key, "")) == "local",
		"selection-scope: Replace Selected explicitly overwrites the selected decision")
	check(dict_sum(editor.top.merge_overlay_local.get("colour", {})) == 1 and dict_sum(editor.top.merge_overlay_external.get("colour", {})) == 0,
		"selection-scope: replacing the decision moves the heatmap side")
	check(not dialog.decisions.has(sel_h2),
		"selection-scope: Replace Selected never touches conflicts outside the scope")
	dialog._selection_reset()
	check(dialog.decisions.is_empty() and dialog._has_selection(),
		"selection-scope: Reset Selected clears decisions but keeps the selection")
	check(dict_sum(editor.top.merge_overlay_local.get("colour", {})) == 0,
		"selection-scope: reset removes the heatmap resolution")
	dialog._selection_deselect()
	check(not dialog._has_selection(), "selection-scope: Deselect clears only the scope")
	var height_only: Dictionary = dialog.select_regions_in_rect(block_rect2d, 1, "regions")
	check(int(height_only.get("conflicts", 0)) == 1 and dialog.selection_colour_regions.is_empty(),
		"selection-scope: height-only capture selects no colour region")
	var colour_only: Dictionary = dialog.select_regions_in_rect(block_rect2d, 2, "regions")
	check(int(colour_only.get("conflicts", 0)) == 1 and dialog.selection_height_regions.is_empty(),
		"selection-scope: colour-only capture selects no height region")
	dialog.select_regions_in_rect(block_rect2d, 0, "regions")
	dialog._on_category_filter(1)
	check(dialog.selection_total == 1,
		"selection-scope: the height filter narrows the selection count without losing membership")
	dialog._on_category_filter(2)
	check(dialog.selection_total == 1,
		"selection-scope: the colour filter counts only selected colour conflicts")
	dialog._on_category_filter(0)
	check(dialog.selection_total == 2,
		"selection-scope: restoring the both-category filter restores the full selection")
	# A valid selection has already reached the Top View; an empty rectangle must
	# publish the cleared state so no stale outline survives, without discarding
	# the conflict decision the user already made.
	var preserved_key2d: Variant = dialog.conflict_keys[0]
	dialog._apply_decision(preserved_key2d, "local")
	check(int(editor.top.merge_selection.get("total", 0)) == 2,
		"selection-scope: the active rectangle is published to the Top View")
	var empty_summary: Dictionary = dialog.select_regions_in_rect(Rect2i(0, 0, 0, 0), 0, "regions")
	check(int(empty_summary.get("conflicts", 0)) == 0 and not dialog._has_selection(),
		"selection-scope: an empty rectangle clears the selection")
	check(dialog.selection_keys.is_empty() and dialog.selection_key_set.is_empty(),
		"selection-scope: an empty rectangle clears every active selection key")
	check(int(editor.top.merge_selection.get("total", -1)) == 0,
		"selection-scope: an empty rectangle publishes an empty overlay selection, not a stale outline")
	check(String(dialog.decisions.get(preserved_key2d, "")) == "local",
		"selection-scope: clearing the selection keeps the earlier conflict decision")
	dialog.select_regions_in_rect(block_rect2d, 0, "regions")
	check(int(editor.top.merge_selection.get("total", 0)) == 2,
		"selection-scope: a new valid rectangle republishes the selection")
	var off_summary: Dictionary = dialog.select_regions_in_rect(Rect2i(dims2d.x + 10, 0, 8, 8), 0, "regions")
	check(int(off_summary.get("conflicts", 0)) == 0 and not dialog._has_selection(),
		"selection-scope: a fully off-map rectangle selects nothing instead of clamping")
	check(int(editor.top.merge_selection.get("total", -1)) == 0,
		"selection-scope: an off-map rectangle publishes an empty overlay selection")
	dialog.select_regions_in_rect(Rect2i(0, 0, 4, 4), 0, "samples")
	check(dialog.selection_total == 2,
		"selection-scope: exact-sample mode includes only conflicts inside the rectangle")
	dialog._on_selection_mode_changed(1)
	check(dialog.selection_total == 2 and dialog.selection_height_blocks.size() == 1,
		"selection-scope: switching to native blocks re-scopes the last rectangle")
	dialog._on_selection_mode_changed(0)
	check(dialog.selection_total == 2 and dialog.selection_height_regions.size() == 1,
		"selection-scope: switching back to connected regions re-scopes the last rectangle")
	dialog.canceled.emit()
	dialog.hide()
	await _settle(1)
	check(not dialog._has_selection() and dialog.selection_total == 0,
		"selection-scope: closing the dialog releases the selection cache")

	# --- Cancel leaves everything untouched ----------------------------------
	var map3 := stage_case("ui-cancel")
	check(editor.open_map(map3), "setup: the cancel map opens")
	await _settle(3)
	doc = editor.document
	var original3: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	doc.set_height(a, original3[a] + 2.0)
	check(patch_ter(map3, {b: original3[b] + 4.0}), "setup: an external version exists")
	editor.open_merge_dialog()
	await _settle(2)
	var revision3: int = int(doc.edit_revision)
	var field3: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	dialog.canceled.emit()
	dialog.hide()
	await _settle(1)
	check(int(doc.edit_revision) == revision3, "cancel: no history is created")
	check(doc.package.terrain.heights == field3, "cancel: the document field is untouched")
	check(dialog.plan.is_empty() and dialog.document == null, "cancel: the preview is released")

	# --- Up-to-date packages expose no apply --------------------------------
	var map4 := stage_case("ui-uptodate")
	check(editor.open_map(map4), "setup: the unchanged map opens")
	await _settle(3)
	doc = editor.document
	editor.open_merge_dialog()
	await _settle(2)
	check(String(editor.merge_dialog.plan.get("state", "")) == SemanticMerge.STATE_UP_TO_DATE, "up-to-date: the dialog reports no external change")
	check(not bool(editor.merge_dialog.plan.get("identityOnly", false)), "up-to-date: an unchanged file identity is not identity-only")
	check(editor.merge_dialog.get_ok_button().disabled, "up-to-date: Apply is disabled")
	editor.merge_dialog.canceled.emit()
	editor.merge_dialog.hide()

	# --- A value-identical external representation is an identity-only update --
	var map8 := stage_case("ui-identity-only")
	check(editor.open_map(map8), "setup: the identity-only map opens")
	await _settle(3)
	doc = editor.document
	var dims8: Vector2i = doc.package.terrain.dimensions
	var sample8 := 1 + 1 * dims8.x
	var field8: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var local8 := f32(field8[sample8] + 4.0)
	doc.set_height(sample8, field8[sample8] + 4.0)
	check(expand_colour_representation(map8), "setup: the external TER rewrites one block as an equivalent expanded encoding")
	editor.map_watch.verify_now()
	editor._update_conflict_badge()
	check(editor.conflict_badge.text == "[EXTERNAL CONFLICT]", "identity-only: the watcher reports the different native bytes")
	editor.open_merge_dialog()
	await _settle(2)
	var identity_dialog = editor.merge_dialog
	check(String(identity_dialog.plan.get("state", "")) == SemanticMerge.STATE_IDENTITY_ONLY, "identity-only: the dialog reports a representation-only change, not up to date")
	check(bool(identity_dialog.plan.get("identityOnly", false)), "identity-only: the plan marks the identity-only fact")
	check(String(identity_dialog.summary.text).contains("identity"), "identity-only: the summary describes the explicit identity acceptance")
	check(not identity_dialog.get_ok_button().disabled, "identity-only: Apply is available for the explicit acceptance")
	check(String(identity_dialog.get_ok_button().text).contains("Identity"), "identity-only: the Apply action is named as an identity acceptance")
	identity_dialog.confirmed.emit()
	await _settle(2)
	check(not identity_dialog.visible and identity_dialog.plan.is_empty(), "identity-only: a successful acceptance closes and releases the dialog")
	check(editor.conflict_badge.text == "", "identity-only: the acceptance clears the watcher conflict")
	check(not editor.map_watch.has_unresolved_conflict(), "identity-only: the watcher holds no unresolved fact")
	check(doc.package.check_sources(), "identity-only: the document matches the exact external identity")
	check(doc.package.terrain.heights[sample8] == local8, "identity-only: the local edit survives")
	var project8 := scratch.path_join("ui-identity-" + str(Time.get_ticks_usec()) + ".bzmag")
	editor.save_project(project8)
	check(FileAccess.file_exists(project8), "identity-only: Save Project writes after the acceptance")
	var reopened8 := Document.new()
	check(reopened8.open(project8), "identity-only: the saved project reopens: " + reopened8.error)
	check(reopened8.package.terrain.heights[sample8] == local8, "identity-only: the saved project keeps the local edit")
	var writer8 := Snapshots.new()
	var export8 := scratch.path_join("ui-identity-export-" + writer8.nonce().left(8))
	check(writer8.export_native(doc, export8), "identity-only: the accepted document exports natively: " + writer8.error)
	var reimport8 := Document.new()
	check(reimport8.open(export8.path_join(map8.get_file().get_basename() + ".bzn")), "identity-only: the native export re-imports: " + reimport8.error)
	check(reimport8.package.terrain.heights[sample8] == local8, "identity-only: the native re-import keeps the local edit")

	# --- Colour conflicts use their own decision key in the dialog -----------
	var map7 := stage_case("ui-colour-conflict")
	check(editor.open_map(map7), "setup: the colour-conflict map opens")
	await _settle(3)
	doc = editor.document
	var dims7: Vector2i = doc.package.terrain.dimensions
	var colour_index := 60 + 40 * dims7.x
	var base_word: int = doc.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_index)
	var local_word: int = base_word ^ 0x010000
	var external_word: int = base_word ^ 0x020000
	doc.apply_materials(Terrain.Layer.COLOR, {colour_index: local_word})
	check(patch_colour_word(map7, colour_index, external_word), "setup: the external TER conflicts on one colour sample")
	editor.open_merge_dialog()
	await _settle(2)
	var colour_dialog = editor.merge_dialog
	check(int(colour_dialog.plan.get("colourConflictCount", 0)) == 1, "colour: the dialog previews one colour conflict (state=%s error=%s)" % [String(colour_dialog.plan.get("state", "")), String(colour_dialog.plan.get("error", ""))])
	check(String(colour_dialog.summary.text).contains("colour conflict"), "colour: the summary names the colour conflict")
	check(colour_dialog.get_ok_button().disabled, "colour: Apply is disabled until the colour conflict is decided")
	check(String(colour_dialog.detail.text).contains("Colour conflict"), "colour: the detail describes the colour sample")
	colour_dialog._decide("external")
	check(not colour_dialog.get_ok_button().disabled, "colour: a colour decision enables Apply")
	colour_dialog.confirmed.emit()
	await _settle(2)
	check(doc.package.terrain.material_value(Terrain.Layer.COLOR, colour_index) == external_word, "colour: the dialog applies the colour decision")

	# --- Bounded deterministic regression in the normal FAST profile ----------
	# The standalone scaling oracle is the detailed performance profile; this
	# bounded case keeps the O(N^2) per-decision regression out of the routine
	# suite. The old scanning implementation measured ~31 s for 10,000 decisions
	# before the production viewport focus, so the generous 20 s cap still fails
	# it by a wide margin while the indexed path (including a focus per decision)
	# finishes in a few seconds.
	var map9 := stage_case("ui-bounded-scale")
	check(editor.open_map(map9), "setup: the bounded-scale map opens")
	await _settle(3)
	doc = editor.document
	var count9 := 10000
	var field9: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var external9 := {}
	for index9 in count9:
		doc.set_height(index9, field9[index9] + 5.0)
		external9[index9] = field9[index9] + 7.0
	check(patch_ter(map9, external9), "setup: the bounded-scale external package exists")
	editor.open_merge_dialog()
	await _settle(2)
	check(int(dialog.plan.get("conflictCount", 0)) == count9, "bounded-scale: the dialog previews %d conflicts" % count9)
	check(editor.top.merge_plan.get("ok", false) and int(editor.top.merge_plan.get("conflictCount", 0)) == count9,
		"bounded-scale: the Top View received the conflict heatmap plan")
	check(not editor.top.merge_overlay.is_empty() and dict_sum(editor.top.merge_overlay.get("height", {})) == count9,
		"heatmap: the Top View receives the complete block conflict totals")
	check(dict_sum(editor.top.merge_overlay_local.get("height", {})) == 0,
		"heatmap: no conflict starts resolved")
	var heatmap_field: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	dialog._decide("local")
	check(dict_sum(editor.top.merge_overlay_local.get("height", {})) == 1,
		"heatmap: one individual decision reaches the Top View as a delta")
	check(doc.package.terrain.heights == heatmap_field,
		"heatmap: the overlay never mutates the document")
	dialog._reset_all_decisions()
	check(dict_sum(editor.top.merge_overlay_local.get("height", {})) == 0,
		"heatmap: reset retires the resolved state")
	editor._on_merge_region_select_requested()
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	editor._shortcut_input(escape)
	check(not editor.merge_region_select_tool, "selection: Escape cancels the viewport selection tool")
	editor._on_merge_region_select_requested()
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	rmb.position = Vector2.ZERO
	editor.view_input(rmb, editor.top)
	check(not editor.merge_region_select_tool, "selection: RMB cancels the viewport selection tool")
	var top_view = editor.top
	var view_rect: Rect2 = top_view.view_rect()
	var dims9: Vector2i = doc.package.terrain.dimensions
	var scale9: Vector2 = view_rect.size / Vector2(dims9)
	editor._on_merge_region_select_requested()
	var recheck_press := InputEventMouseButton.new()
	recheck_press.button_index = MOUSE_BUTTON_LEFT
	recheck_press.pressed = true
	recheck_press.position = top_view.turned() * (view_rect.position + Vector2(0.5, 0.5) * scale9)
	editor.view_input(recheck_press, top_view)
	var recheck_motion := InputEventMouseMotion.new()
	recheck_motion.position = top_view.turned() * (view_rect.position + Vector2(20.0, 20.0) * scale9)
	editor.view_input(recheck_motion, top_view)
	check(editor.merge_region_selecting, "selection: a drag is active before Recheck")
	dialog.refresh()
	check(not editor.merge_region_select_tool and not editor.merge_region_selecting and not top_view.merge_region_rect.has_area(),
		"selection: Recheck retires the in-flight rectangle")
	editor._on_merge_region_select_requested()
	editor.set_mask_select_tool(true)
	check(not editor.merge_region_select_tool, "selection: a competing mask selection cancels the merge tool")
	editor.set_mask_select_tool(false)
	editor._on_merge_region_select_requested()
	editor.set_center_mode(WorkspaceState.CenterMode.VIEW_2D)
	check(not editor.merge_region_select_tool, "selection: a view mode switch cancels the merge tool")
	editor.set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	await _settle(2)
	editor._on_merge_region_select_requested()
	editor.workspace_state.set_tool(WorkspaceState.Tool.OBJECT_MOVE)
	check(not editor.merge_region_select_tool, "selection: a tool switch cancels the merge tool")
	editor.workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)
	await _settle(1)
	editor._on_merge_region_select_requested()
	check(editor.merge_region_select_tool, "selection: the dialog re-enters Top View region-selection mode")
	var probe_press := InputEventMouseButton.new()
	probe_press.button_index = MOUSE_BUTTON_LEFT
	probe_press.pressed = true
	probe_press.position = top_view.turned() * (view_rect.position + Vector2(0.5, 0.5) * scale9)
	editor.view_input(probe_press, top_view)
	check(editor.merge_region_selecting, "selection: the press binds the drag to the Top View")
	var anchor9: Vector2 = editor.merge_region_anchor
	var foreign_motion := InputEventMouseMotion.new()
	foreign_motion.position = top_view.turned() * (view_rect.position + Vector2(20.0, 20.0) * scale9)
	editor.view_input(foreign_motion, editor.scene_view)
	check(editor.merge_region_end == anchor9, "selection: motion in the 3D viewport cannot change the Top View rectangle")
	var foreign_release := InputEventMouseButton.new()
	foreign_release.button_index = MOUSE_BUTTON_LEFT
	foreign_release.pressed = false
	foreign_release.position = foreign_motion.position
	editor.view_input(foreign_release, editor.scene_view)
	check(not editor.merge_region_select_tool and not editor.merge_region_selecting,
		"selection: a release outside the owning viewport cancels instead of committing")
	editor._on_merge_region_select_requested()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = top_view.turned() * (view_rect.position + Vector2(0.5, 0.5) * scale9)
	editor.view_input(press, top_view)
	var motion := InputEventMouseMotion.new()
	motion.position = top_view.turned() * (view_rect.position + Vector2(63.5, 63.5) * scale9)
	editor.view_input(motion, top_view)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = motion.position
	editor.view_input(release, top_view)
	check(not editor.merge_region_select_tool and not top_view.merge_region_rect.has_area(),
		"selection: releasing the drag retires the viewport rectangle")
	check(dialog.selection_height_regions.size() >= 1,
		"selection: the dragged rectangle selected the intersecting height region(s)")
	check(String(dialog.selection_label.text).contains("selected"),
		"selection: the dialog reports the viewport selection")
	check(dialog.selection_total == count9,
		"selection: region mode reports the precise affected conflict count")
	check(int(editor.top.merge_selection.get("total", 0)) == count9,
		"selection: the Top View receives the selected conflict scope")
	var rebuilds_before: int = dialog.selection_rebuilds
	var scans_before: int = dialog.selection_key_scans
	for _probe in 500:
		dialog._update_controls()
	check(dialog.selection_rebuilds == rebuilds_before and dialog.selection_key_scans == scans_before,
		"selection: control refreshes never rebuild or rescan the selection")
	dialog._selection_decide("local", false)
	check(dialog.decisions.size() == count9,
		"selection: Replace Selected with Local decides every selected conflict")
	check(dict_sum(editor.top.merge_overlay_local.get("height", {})) == count9,
		"heatmap: a selection-wide local decision updates every block state")
	dialog._selection_reset()
	check(dialog.decisions.is_empty() and dialog.get_ok_button().disabled,
		"selection: Reset Selected Decisions clears the selected decisions")
	check(dict_sum(editor.top.merge_overlay_local.get("height", {})) == 0,
		"heatmap: Reset Selected restores the unresolved block state")
	var block_rect9 := Rect2i(Vector2i.ZERO, Vector2i(64, 16))
	var block_summary: Dictionary = dialog.select_regions_in_rect(block_rect9, 0, "blocks")
	var block_expected := 0
	for probe_b in count9:
		if block_rect9.has_point(Vector2i(probe_b % dims9.x, probe_b / dims9.x)):
			block_expected += 1
	check(int(block_summary.get("conflicts", 0)) == block_expected and block_expected < count9,
		"selection: block mode selects only conflicts inside the intersected native blocks (%d of %d)" % [block_expected, count9])
	dialog._selection_decide("external", true)
	check(dialog.decisions.size() == block_expected,
		"selection: block-scoped remaining decisions touch only the selection")
	check(dialog.decisions.size() < count9,
		"selection: conflicts outside the small block rectangle stay undecided")
	dialog._selection_reset()
	dialog._selection_deselect()
	check(dialog.decisions.is_empty() and not dialog._has_selection(),
		"selection: Deselect clears the scope without touching decisions")
	var sample_rect9 := Rect2i(Vector2i.ZERO, Vector2i(64, 5))
	var sample_summary: Dictionary = dialog.select_regions_in_rect(sample_rect9, 0, "samples")
	var sample_expected := 0
	for probe_s in count9:
		if sample_rect9.has_point(Vector2i(probe_s % dims9.x, probe_s / dims9.x)):
			sample_expected += 1
	check(int(sample_summary.get("conflicts", 0)) == sample_expected and sample_expected < count9,
		"selection: exact-sample mode honours the rectangle (%d)" % sample_expected)
	dialog._selection_deselect()
	dialog.select_regions_in_rect(Rect2i(Vector2i.ZERO, dims9), 0, "regions")
	check(dialog.selection_total == count9,
		"selection: a whole-map region rectangle selects every conflict again")
	dialog._on_overlay_visibility(false)
	check(not editor.top.merge_heatmap_visible, "heatmap: the visibility toggle reaches the Top View")
	dialog._on_overlay_visibility(true)
	dialog._on_overlay_opacity(0.7)
	check(absf(editor.top.merge_heatmap_opacity - 0.7) < 0.001, "heatmap: the opacity control reaches the Top View")
	dialog._on_category_filter(1)
	check(editor.top.merge_heatmap_category == 1 and dialog.selection_total == count9,
		"heatmap: the category filter reaches the overlay without losing the height selection")
	dialog._on_category_filter(0)
	var palette_started := Time.get_ticks_usec()
	for _palette in 10:
		editor.top._rebuild_merge_cells()
	var palette_us := (Time.get_ticks_usec() - palette_started) / 10
	print("MEASURE heatmap-palette blocks=%d rebuild_us=%d" % [editor.top._merge_cell_blocks.size(), palette_us])
	var cache_rebuilds9: int = int(editor.top._merge_cell_rebuilds)
	var cache_updates9: int = int(editor.top._merge_cell_updates)
	var rebuilds_final: int = dialog.selection_rebuilds
	var scans_final: int = dialog.selection_key_scans
	var decisions_started := Time.get_ticks_msec()
	for step9 in count9:
		dialog._decide("local")
	var decisions_ms := Time.get_ticks_msec() - decisions_started
	check(dialog.selection_rebuilds == rebuilds_final and dialog.selection_key_scans == scans_final,
		"bounded-scale: individual decisions with an active selection never rebuild it")
	check(int(editor.top._merge_cell_rebuilds) == cache_rebuilds9,
		"bounded-scale: %d individual decisions never re-derive the heatmap palette" % count9)
	check(int(editor.top._merge_cell_updates) == cache_updates9 + count9,
		"bounded-scale: each decision updates exactly one cached block state")
	check(dialog.decisions.size() == count9 and not dialog.get_ok_button().disabled, "bounded-scale: every decision completes and enables Apply")
	check(decisions_ms < 20000, "bounded-scale: %d decisions stay bounded (%d ms)" % [count9, decisions_ms])
	dialog._reset_all_decisions()
	check(dialog.decisions.is_empty() and dialog.get_ok_button().disabled, "bounded-scale: reset retires the bounded decisions")
	editor._on_merge_region_select_requested()
	editor.merge_region_selecting = true
	editor._process(0.0)
	check(not editor.merge_region_select_tool and not editor.merge_region_selecting,
		"selection: a lost mouse release cancels the merge tool")
	editor._on_merge_region_select_requested()
	var previous_preset: int = editor.workspace_state.active_preset
	editor.workspace_state.apply_preset(WorkspaceState.LayoutPreset.SCULPTING)
	check(not editor.merge_region_select_tool, "selection: a workspace layout switch cancels the merge tool")
	editor.workspace_state.apply_preset(previous_preset)
	await _settle(2)
	editor._on_merge_region_select_requested()
	editor._start_brush_stroke(editor.top, Vector2(-50, -50), MOUSE_BUTTON_LEFT, false)
	check(not editor.merge_region_select_tool, "selection: a brush start cancels the merge tool")
	await _settle(1)
	dialog.canceled.emit()
	dialog.hide()
	await _settle(1)
	check(editor.top.merge_plan.is_empty(), "selection: closing the dialog retires the Top View heatmap")
	check(editor.top.merge_overlay.is_empty() and editor.top.merge_selection.is_empty(),
		"heatmap: closing the dialog retires the overlay and selection state")

	# --- Material conflicts reach the production category and decision UI -----
	var map4m := stage_case("ui-material")
	check(editor.open_map(map4m), "setup: the material map opens")
	await _settle(3)
	doc = editor.document
	var dims4m: Vector2i = doc.package.terrain.dimensions
	var m4a := 6 + 6 * dims4m.x
	var m4b := 7 + 6 * dims4m.x
	var base4m: int = doc.package.terrain.source_material_value(2, m4a)
	var local4m := (base4m + 11) & 255
	doc.apply_materials(2, {m4a: local4m})
	check(patch_weight_byte(map4m, 2, m4a, (base4m + 33) & 255), "setup: the external TER conflicts on the coverage sample")
	check(patch_weight_byte(map4m, 2, m4b, 222), "setup: the external TER changes an independent coverage sample")
	doc.add_procedural_layer()
	var procedural_layers_before: String = JSON.stringify(doc.layers)
	var procedural_uids_before: Array[int] = doc.layer_uids.duplicate()
	editor.open_merge_dialog()
	await _settle(2)
	check(bool(dialog.plan.get("ok", false)) and int(dialog.plan.get("weightConflictCount", 0)) == 1, "material: the dialog preview reports one coverage conflict")
	check(dialog.category_option.item_count == 5, "material: the category control exposes the material category")
	check(dialog.conflict_keys.has("a1:%d" % m4a), "material: the conflict key is the exact coverage identity")
	dialog._on_category_filter(3)
	check(dialog.active_keys.size() == 1 and dialog.active_keys[0] == "a1:%d" % m4a, "material: the material category exposes only the coverage conflict")
	check(dialog.active_regions.size() == 1 and String((dialog.active_regions[0] as Dictionary).get("kind", "")) == "coverage",
		"material: the coverage conflict forms one native-block region in the material category")
	check(dialog._region_keys(0).size() == 1 and dialog._region_keys(0)[0] == "a1:%d" % m4a,
		"material: the coverage region exposes the exact canonical key")
	# The material channel must reach the Top View palette without being drawn as
	# a height or colour conflict, and its decisions travel as block deltas.
	check(editor.top.merge_overlay.has("material") and (editor.top.merge_overlay.get("material", {}) as Dictionary).has(0),
		"heatmap: the material conflict reaches the Top View overlay")
	editor.top.apply_merge_settings({"category": 3, "visible": true, "opacity": 0.45})
	check(editor.top._merge_cells.has(0), "heatmap: the material category draws the conflict block")
	var material_cells: int = editor.top._merge_cells.size()
	editor.top.apply_merge_settings({"category": 1, "visible": true, "opacity": 0.45})
	check(not editor.top._merge_cells.has(0), "heatmap: the height category does not draw a pure material block")
	editor.top.apply_merge_settings({"category": 3, "visible": true, "opacity": 0.45})
	var spatial_samples: Dictionary = dialog.select_regions_in_rect(Rect2i(0, 0, 16, 16), 3, "samples")
	check(int(spatial_samples.get("conflicts", 0)) == 1 and dialog.selection_key_set.has("a1:%d" % m4a),
		"material: an exact-sample rectangle selects the coverage conflict")
	check(dialog.selection_total == 1 and int(spatial_samples.get("materialRegions", 0)) == 0,
		"material: exact-sample selection keeps sample precision instead of a whole region")
	var spatial_regions: Dictionary = dialog.select_regions_in_rect(Rect2i(0, 0, 16, 16), 3, "regions")
	check(int(spatial_regions.get("materialRegions", 0)) == 1 and dialog.selection_total == 1,
		"material: connected-region selection selects the native-block region")
	var spatial_blocks: Dictionary = dialog.select_regions_in_rect(Rect2i(0, 0, 16, 16), 3, "blocks")
	check(int(spatial_blocks.get("materialBlocks", 0)) == 1 and dialog.selection_total == 1,
		"material: native-block selection selects the containing block")
	dialog._clear_selection()
	dialog._rebuild_selection_membership()
	dialog.cursor = 0
	dialog._update_detail()
	check(String(dialog.detail.text).contains("Coverage conflict"), "material: the detail names the coverage conflict")
	check(dialog.get_ok_button().disabled, "material: Apply waits for the coverage decision")
	dialog._decide("local")
	check(String(dialog.decisions.get("a1:%d" % m4a, "")) == "local" and not dialog.get_ok_button().disabled, "material: a local coverage decision enables Apply")
	check(int(dialog.material_block_local.get(0, 0)) == 1 and int(dialog.material_block_totals.get(0, 0)) == 1,
		"material: the coverage decision updates the material block delta")
	# The 3D material texture must follow the same composed coverage, not the
	# document's committed value. The fixture has no native texture slots, so
	# provide the same texture contract with empty images; the composition code
	# under test is identical.
	var scene = editor.scene_view
	if scene.tile_material == null:
		var material := ShaderMaterial.new()
		material.shader = load("res://render/terrain_surface.gdshader") as Shader
		var tile_dims: Vector2i = doc.package.terrain.dimensions
		var block_dims := Vector2i(maxi(tile_dims.x / Terrain.BLOCK, 1), maxi(tile_dims.y / Terrain.BLOCK, 1))
		var slots_image := Image.create(block_dims.x, block_dims.y, false, Image.FORMAT_RGBA8)
		var weights_image_init := Image.create(tile_dims.x, tile_dims.y, false, Image.FORMAT_RGB8)
		var tints_image := Image.create(tile_dims.x, tile_dims.y, false, Image.FORMAT_RGB8)
		material.set_shader_parameter("tile_slots", ImageTexture.create_from_image(slots_image))
		material.set_shader_parameter("weights", ImageTexture.create_from_image(weights_image_init))
		material.set_shader_parameter("tints", ImageTexture.create_from_image(tints_image))
		scene.tile_material = material
		scene.tile_maps = {"slots": slots_image, "colors": tints_image, "weights": weights_image_init}
	var material_preview := SemanticMerge.compose_visual(dialog.plan, dialog.decisions)
	editor.scene_view.apply_merge_preview({})
	editor.scene_view.apply_merge_preview(material_preview)
	var material_dims: Vector2i = doc.package.terrain.dimensions
	var material_x: int = m4a % material_dims.x
	var material_y: int = int(m4a / material_dims.x)
	var weights_image: Image = editor.scene_view.tile_maps["weights"]
	var preview_lane: PackedByteArray = material_preview["weights"][0]
	check(is_equal_approx(weights_image.get_pixel(material_x, material_y).r, float(preview_lane[m4a]) / 255.0),
		"material: the 3D coverage texture follows the composed decision")
	editor.scene_view.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, dialog.decisions, "local"))
	var local_lane: PackedByteArray = dialog.plan["weightLocal"][0]
	check(is_equal_approx(weights_image.get_pixel(material_x, material_y).r, float(local_lane[m4a]) / 255.0),
		"material: the Local comparison shows the local coverage in 3D")
	editor.scene_view.apply_merge_preview({})
	check(is_equal_approx(weights_image.get_pixel(material_x, material_y).r, float(doc.package.terrain.material_value(2, m4a)) / 255.0),
		"material: clearing the preview restores the committed 3D coverage")
	dialog.confirmed.emit()
	await _settle(2)
	check(doc.package.terrain.material_value(2, m4a) == local4m, "material: the local coverage choice is applied")
	check(doc.package.terrain.material_value(2, m4b) == 222, "material: the independent external coverage is applied")
	# Preview/commit parity for the channels this plan composed.
	var parity_heights: PackedFloat32Array = material_preview["heights"]
	check(doc.package.terrain.heights == parity_heights, "parity: committed heights equal the composed preview")
	var parity_weights: Array = material_preview["weights"]
	var parity_lane: PackedByteArray = parity_weights[0]
	var committed_lane := SemanticMerge._fill_weight_lane(doc.package.terrain, 2)
	var coverage_edits: Dictionary = doc.package.terrain.material_changes(2)
	for raw_index in coverage_edits:
		var edit_index := int(raw_index)
		if edit_index >= 0 and edit_index < committed_lane.size():
			committed_lane[edit_index] = int(coverage_edits[raw_index]) & 255
	check(committed_lane == parity_lane, "parity: committed coverage equals the composed preview")
	var parity_colors: PackedInt32Array = material_preview["colors"]
	var committed_colors := PackedInt32Array()
	committed_colors.resize(doc.package.terrain.heights.size())
	SemanticMerge._fill_layer_samples(doc.package.terrain, Terrain.Layer.COLOR, committed_colors,
		doc.package.terrain.dimensions, doc.package.terrain.block_offsets.size() - 1,
		maxi(doc.package.terrain.dimensions.x / Terrain.BLOCK, 1))
	check(committed_colors == parity_colors, "parity: committed RGB equals the composed preview")
	var parity_tiles: Array = material_preview["tiles"]
	var committed_tiles := SemanticMerge._block_words(doc.package.terrain)
	var tile_parity := true
	if not parity_tiles.is_empty():
		if committed_tiles.size() != parity_tiles.size():
			tile_parity = false
		else:
			for block in committed_tiles.size():
				if committed_tiles[block] != int(parity_tiles[block]):
					tile_parity = false
					break
	check(tile_parity, "parity: committed texture IDs equal the composed preview")
	check(JSON.stringify(doc.layers) == procedural_layers_before,
		"parity: procedural layers stay local deltas and are not flattened by the merge")
	check(doc.layer_uids == procedural_uids_before,
		"parity: procedural layer UIDs survive the merge")


	# --- Object/path conflicts reach the production category and viewport ------
	var map4o := stage_case("ui-object-path")
	check(editor.open_map(map4o), "setup: the object/path map opens")
	await _settle(3)
	doc = editor.document
	check(doc.package.objects.size() >= 2 and doc.package.path_codec.paths.size() >= 1, "setup: the object/path fixture has native records")
	var pid0 := int(doc.package.objects[0]["flag8"])
	var base0: Transform3D = doc.package.objects[0]["transform"]
	var base1: Transform3D = doc.package.objects[1]["transform"]
	doc.set_object_edit(0, Transform3D(base0.basis, base0.origin + Vector3(2.0, 0.0, 0.0)))
	doc.set_object_edit(1, Transform3D(base1.basis, base1.origin + Vector3(2.0, 0.0, 0.0)))
	var path0: Dictionary = doc.package.path_codec.paths[0]
	var local_path_points: Array = (path0["points"] as Array).duplicate()
	local_path_points[0] = (local_path_points[0] as Vector2) + Vector2(4.0, 0.0)
	doc.path_edits[0] = {"id": int(path0["id"]), "name": String(path0["name"]), "points": local_path_points, "type": int(path0["type"])}
	var external_path_points: Array = (path0["points"] as Array).duplicate()
	external_path_points[0] = (external_path_points[0] as Vector2) + Vector2(8.0, 0.0)
	check(patch_bzn(map4o, {
		0: Transform3D(base0.basis, base0.origin + Vector3(4.0, 0.0, 0.0)),
	}, [], {
		0: {"id": int(path0["id"]), "name": String(path0["name"]), "points": external_path_points, "type": int(path0["type"])},
	}), "setup: the external BZN changes one object and one path")
	editor.open_merge_dialog()
	await _settle(2)
	check(bool(dialog.plan.get("ok", false)), "object merge: the dialog preview succeeds: " + String(dialog.plan.get("error", "")))
	check(dialog.category_option.item_count == 5, "object merge: the category control exposes the object/path category")
	check(dialog.conflict_keys.has("o%d:position" % pid0) and dialog.conflict_keys.has("p%d:points" % int(path0["id"])), "object merge: both canonical conflict keys are listed")
	dialog._on_category_filter(4)
	check(dialog.active_keys.size() == 2 and dialog.active_regions.is_empty(), "object merge: the category lists object/path conflicts without synthetic regions")
	check(dialog.select_region_button.disabled and dialog.selection_mode_option.disabled, "object merge: the spatial rectangle control is unavailable for point identities")
	dialog.cursor = dialog.active_keys.find("o%d:position" % pid0)
	dialog._update_detail()
	check(String(dialog.detail.text).contains("Object position conflict"), "object merge: the detail names the object position conflict")
	check(dialog.get_ok_button().disabled, "object merge: Apply waits for both decisions")
	dialog._decide("local")
	dialog.cursor = dialog.active_keys.find("p%d:points" % int(path0["id"]))
	dialog._update_detail()
	check(String(dialog.detail.text).contains("Path "), "object merge: the detail names the path sequence conflict")
	dialog._decide("external")
	check(not dialog.get_ok_button().disabled, "object merge: both decisions enable Apply")
	# Native identities survive Recheck only with identical values.
	dialog.refresh()
	await _settle(1)
	check(String(dialog.decisions.get("o%d:position" % pid0, "")) == "local", "object recheck: an unchanged object conflict keeps its decision")
	check(String(dialog.decisions.get("p%d:points" % int(path0["id"]), "")) == "external", "object recheck: an unchanged path conflict keeps its decision")
	var changed_external_path: Array = external_path_points.duplicate(true)
	changed_external_path[0] = (changed_external_path[0] as Vector2) + Vector2(2.0, 0.0)
	check(patch_bzn(map4o, {
		0: Transform3D(base0.basis, base0.origin + Vector3(4.0, 0.0, 0.0)),
	}, [], {
		0: {"id": int(path0["id"]), "name": String(path0["name"]), "points": changed_external_path, "type": int(path0["type"])},
	}), "setup: the external path changes again")
	dialog.refresh()
	await _settle(1)
	check(String(dialog.decisions.get("o%d:position" % pid0, "")) == "local", "object recheck: a changed path conflict does not clear the object decision")
	check(not dialog.decisions.has("p%d:points" % int(path0["id"])), "object recheck: a changed path value invalidates the path decision")
	check(patch_bzn(map4o, {
		0: Transform3D(base0.basis, base0.origin + Vector3(4.0, 0.0, 0.0)),
	}, [], {
		0: {"id": int(path0["id"]), "name": String(path0["name"]), "points": external_path_points, "type": int(path0["type"])},
	}), "setup: the external path conflict is restored")
	dialog.refresh()
	await _settle(1)
	check(String(dialog.decisions.get("o%d:position" % pid0, "")) == "local", "object recheck: the object decision survives the path re-check")
	dialog.cursor = dialog.active_keys.find("p%d:points" % int(path0["id"]))
	dialog._decide("external")
	check(not dialog.get_ok_button().disabled, "object recheck: the restored path decision enables Apply")
	dialog.confirmed.emit()
	await _settle(2)
	var view0: int = doc.view_for_base(0)
	check(view0 >= 0 and doc.object_transform(view0).origin.distance_to(base0.origin + Vector3(2.0, 0.0, 0.0)) < 0.001, "object merge: the local object decision is applied")
	check(_points_equal(doc.path_at(0).get("points", []), external_path_points), "object merge: the external path decision is applied")

	# --- A document switch retires a pending merge preview -------------------
	var map5 := stage_case("ui-switch-a")
	var map6 := stage_case("ui-switch-b")
	check(editor.open_map(map5), "setup: the first switch map opens")
	await _settle(3)
	doc = editor.document
	var revision5: int = int(doc.edit_revision)
	var field5: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	check(patch_ter(map5, {b: field5[b] + 2.0}), "setup: the first switch map has an external change")
	editor.open_merge_dialog()
	await _settle(2)
	check(dialog.visible and bool(dialog.plan.get("ok", false)), "switch: a merge preview is open")
	check(editor.open_map(map6), "switch: another map opens while the preview is pending")
	await _settle(3)
	check(not dialog.visible and dialog.plan.is_empty() and dialog.document == null, "switch: the old document's preview is retired")
	check(int(doc.edit_revision) == revision5 and doc.package.terrain.heights[b] == field5[b], "switch: the outgoing document is untouched")

	print("FAILURES: %d" % failures)
	root.remove_child(editor)
	editor.free()
	await _settle(2)
	quit(0 if failures == 0 else 1)
