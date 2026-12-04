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


func stage_case(tag: String) -> String:
	var folder := scratch.path_join(tag)
	DirAccess.make_dir_recursive_absolute(folder)
	var stem := brave.get_file().get_basename().to_lower()
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_basename() != stem:
			continue
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky", "dds", "des", "tga"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	return folder.path_join(stem + ".bzn")


func patch_ter(map_path: String, changes: Dictionary) -> bool:
	var path := map_path.get_basename() + ".ter"
	var terrain := Terrain.new()
	if not terrain.decode(FileAccess.get_file_as_bytes(path)):
		printerr("Could not decode staged TER: " + terrain.error)
		return false
	var encoded := terrain.encode(changes)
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
	editor.open_merge_dialog()
	await _settle(2)
	var dialog = editor.merge_dialog
	check(dialog.visible, "preview: File > Merge External Changes opens the merge dialog")
	check(String(dialog.plan.get("state", "")) == SemanticMerge.STATE_READY, "preview: the disjoint plan is READY")
	check(String(dialog.counts.text).contains("1 local-only") and String(dialog.counts.text).contains("1 external-only"), "preview: the dialog reports local and external independent counts")
	check(not dialog.get_ok_button().disabled, "preview: Apply is enabled with no conflicts")
	dialog.confirmed.emit()
	await _settle(2)
	check(not dialog.visible, "apply: a successful merge closes the dialog")
	check(dialog.plan.is_empty() and dialog.document == null, "apply: the plan and its document reference are released")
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
	editor._on_merge_region_select_requested()
	check(editor.merge_region_select_tool, "selection: the dialog enters Top View region-selection mode")
	var top_view = editor.top
	var view_rect: Rect2 = top_view.view_rect()
	var dims9: Vector2i = doc.package.terrain.dimensions
	var scale9: Vector2 = view_rect.size / Vector2(dims9)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = view_rect.position + Vector2(0.5, 0.5) * scale9
	editor.view_input(press, top_view)
	var motion := InputEventMouseMotion.new()
	motion.position = view_rect.position + Vector2(63.5, 63.5) * scale9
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
	dialog._selection_decide("local", false)
	check(dialog.decisions.size() == count9,
		"selection: Keep Local in Selection decides every selected conflict")
	dialog._selection_reset()
	check(dialog.decisions.is_empty() and dialog.get_ok_button().disabled,
		"selection: Clear Selection clears the selected decisions")
	var decisions_started := Time.get_ticks_msec()
	for step9 in count9:
		dialog._decide("local")
	var decisions_ms := Time.get_ticks_msec() - decisions_started
	check(dialog.decisions.size() == count9 and not dialog.get_ok_button().disabled, "bounded-scale: every decision completes and enables Apply")
	check(decisions_ms < 20000, "bounded-scale: %d decisions stay bounded (%d ms)" % [count9, decisions_ms])
	dialog._reset_all_decisions()
	check(dialog.decisions.is_empty() and dialog.get_ok_button().disabled, "bounded-scale: reset retires the bounded decisions")
	dialog.canceled.emit()
	dialog.hide()
	await _settle(1)
	check(editor.top.merge_plan.is_empty(), "selection: closing the dialog retires the Top View heatmap")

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
