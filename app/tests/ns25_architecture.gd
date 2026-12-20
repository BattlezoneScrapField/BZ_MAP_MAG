extends SceneTree
## NS25 architecture & format-preservation oracle.
## Usage: godot --headless --path app --script res://tests/ns25_architecture.gd -- <brave.bzn> <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const DocumentCheckpoint := preload("res://core/document_checkpoint.gd")
const HistoryClassifier := preload("res://core/history_classifier.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Water := preload("res://formats/water_v5.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(2)
		return
	var brave_bzn := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg := scratch.path_join("ns25-architecture.cfg")
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)

	# 1. DocumentCheckpoint: weight/blend lanes are part of dirty state.
	var doc := Document.new()
	check(doc.open(brave_bzn), "fixture opens: " + doc.error)
	var idx := 200 * doc.package.terrain.dimensions.x + 200
	var baseline := DocumentCheckpoint.capture(doc)
	check(not DocumentCheckpoint.has_changes(doc, baseline), "fresh checkpoint has no changes")
	doc.package.terrain.weight_edits[2][idx] = 123
	check(DocumentCheckpoint.has_changes(doc, baseline), "weight lane edit is detected by DocumentCheckpoint")
	var terrain: Terrain = doc.package.terrain
	check(terrain.material_value(2, idx) == 123, "weight lane is readable through material_value")

	# 2. Editor dirty/clean cycle with weight-only edits.
	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	check(editor.open_map(brave_bzn), "editor opens fixture")
	await _settle(3)
	var edoc: Document = editor.document
	var ed_idx := 220 * edoc.package.terrain.dimensions.x + 220
	check(not editor.has_unsaved_changes(), "editor starts clean")
	edoc.package.terrain.weight_edits[3][ed_idx] = 77
	check(editor.has_unsaved_changes(), "weight-only edit marks editor dirty")
	editor.remember_saved_changes()
	check(not editor.has_unsaved_changes(), "saving baseline clears weight-only dirty")
	edoc.package.terrain.weight_edits[3][ed_idx] = 78
	check(editor.has_unsaved_changes(), "second weight-only edit marks editor dirty again")

	# 3. History classifier maps every payload and rejects unknown transactions.
	check(HistoryClassifier.domain({"material": 2, "before": {}, "after": {}}) == "terrain_material", "material classified as terrain_material")
	check(HistoryClassifier.domain({"object_remove": 3}) == "object", "object_remove classified as object")
	check(HistoryClassifier.domain({"shader_layers_before": [], "shader_layers_after": []}) == "shader_layer", "shader bake payload classified as shader_layer")
	check(HistoryClassifier.domain({"target_profile": true, "before": {}, "after": {}}) == "target_profile", "target_profile classified")
	check(HistoryClassifier.domain({"before": {0: 1.0}, "after": {0: 2.0}}) == "terrain_height", "plain height payload stays terrain_height")
	check(not HistoryClassifier.is_known({}), "empty history payload is unknown")
	var rev_before: int = doc.edit_revision
	doc.apply_history({}, "after")
	check(doc.edit_revision == rev_before and not doc.error.is_empty(), "unknown history transaction refused without revision bump")

	# 4. Direct MapDocument re-open resets session state (shader layers, undo, preview, selection, gesture).
	var stale_shader_uid: int = doc.add_shader_layer("NS25 stale", ShaderGraph.make_default_graph())
	check(stale_shader_uid > 0 and doc.shader_layers.size() == 1, "shader layer added before reopen")
	check(doc.set_mask_selection(Rect2i(0, 0, 8, 8), true), "mask selection can be armed")
	check(doc.begin_stroke(), "native stroke can start")
	doc.dab(Vector2(64, 64), 16.0, 2.0)
	doc.end_stroke()
	check(not doc.undo_stack.is_empty() and doc.mask_selection_enabled, "session state populated before reopen")
	check(doc.open(brave_bzn), "same MapDocument reopens fixture: " + doc.error)
	check(doc.undo_stack.is_empty() and doc.redo_stack.is_empty() and doc.history_journal.is_empty(), "reopen clears undo/redo/history")
	check(doc.shader_layers.is_empty() and doc.next_shader_uid == 1, "reopen clears stale shader layers on a reused document")
	check(not doc.has_preview() and not doc.has_active_edit_gesture(), "reopen clears preview and active gesture state")
	check(not doc.mask_selection_enabled and doc.mask_selection_rect == Rect2i(), "reopen clears mask selection")

	# 4b. Reopening a document must discard stale height and path edits from the previous package.
	var stale_height_idx := 10 * int(doc.package.terrain.dimensions.x) + 10
	doc.set_height(stale_height_idx, float(doc.base_heights[stale_height_idx]) + 1.5)
	check(doc.edits.has(stale_height_idx), "height edit staged before reopen")
	var stale_path_slot := -1
	for candidate in doc.path_indices():
		if not doc.path_at(candidate).is_empty():
			stale_path_slot = candidate
			break
	if stale_path_slot < 0:
		stale_path_slot = doc.create_path("ns25_stale_path", PackedVector2Array([Vector2(0, 0), Vector2(10, 10)]), 0)
		check(stale_path_slot >= 0, "path created for stale edit reset test")
	else:
		var stale_path: Dictionary = doc.path_at(stale_path_slot).duplicate(true)
		var moved_points := PackedVector2Array()
		for point in stale_path["points"]:
			moved_points.append(point + Vector2(1, 1))
		stale_path["points"] = moved_points
		doc.set_path_edit(stale_path_slot, stale_path)
	check(not doc.path_edits.is_empty(), "path edit staged before reopen")
	check(doc.open(brave_bzn), "same MapDocument reopens fixture after edits: " + doc.error)
	check(doc.edits.is_empty(), "reopen clears stale height edits from the previous package")
	check(doc.path_edits.is_empty(), "reopen clears stale path edits from the previous package")

	# 4c. A failed open records its error, and the next successful open clears it.
	var retry_doc := Document.new()
	check(not retry_doc.open(brave_bzn + ".missing"), "missing map fixture is refused")
	check(not retry_doc.error.is_empty(), "failed open records an error")
	check(retry_doc.open(brave_bzn), "successful open after a failed attempt succeeds")
	check(retry_doc.error.is_empty(), "successful open clears the previous error message")

	# 4d. Malformed project tile-texture overrides are refused, never silently dropped.
	var tt_base := scratch.path_join("tile-tex-valid.bzmag")
	var tt_writer := Snapshots.new()
	check(tt_writer.save_project(doc, tt_base), "project fixture saves for tile override validation: " + tt_writer.error)
	var tt_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(tt_base))
	check(tt_data is Dictionary, "saved project parses for tile override validation")
	var tt_variants := [
		{"tileTextureEdits": {"16": "slot16.dds"}},
		{"tileTextureEdits": {"-1": "negative.dds"}},
		{"tileTextureEdits": {"x": "non-numeric.dds"}},
		{"tileTextureEdits": []},
	]
	for tt_i in tt_variants.size():
		var tt_copy: Dictionary = (tt_data as Dictionary).duplicate(true)
		var tt_mutation: Dictionary = tt_variants[tt_i]
		for tt_key: String in tt_mutation:
			tt_copy[tt_key] = tt_mutation[tt_key]
		var tt_bad_path := scratch.path_join("tile-tex-bad-%d.bzmag" % tt_i)
		var tt_out := FileAccess.open(tt_bad_path, FileAccess.WRITE)
		tt_out.store_string(JSON.stringify(tt_copy))
		tt_out.close()
		var tt_probe := Document.new()
		var tt_opened := tt_probe.open(tt_bad_path)
		check(not tt_opened and not tt_probe.error.is_empty(),
			"malformed tile texture overrides refused (%s): %s" % [tt_mutation.keys(), tt_probe.error])
	var tt_dep_copy: Dictionary = (tt_data as Dictionary).duplicate(true)
	tt_dep_copy["dependencies"] = "malformed"
	var tt_dep_path := scratch.path_join("dependencies-bad.bzmag")
	var tt_dep_out := FileAccess.open(tt_dep_path, FileAccess.WRITE)
	tt_dep_out.store_string(JSON.stringify(tt_dep_copy))
	tt_dep_out.close()
	var tt_dep_probe := Document.new()
	check(not tt_dep_probe.open(tt_dep_path) and not tt_dep_probe.error.is_empty(),
		"malformed project dependencies metadata refused: " + tt_dep_probe.error)
	# An empty package member must be refused without an engine HashingContext error.
	var empty_bzn := scratch.path_join("empty-member.bzn")
	var empty_touch := FileAccess.open(empty_bzn, FileAccess.WRITE)
	empty_touch.close()
	var empty_probe := Document.new()
	check(not empty_probe.open(empty_bzn) and not empty_probe.error.is_empty(),
		"empty BZN fixture refused cleanly: " + empty_probe.error)

	# 4e. Active layer-selection fields stay validated even without their stack key.
	var active_bad_specs := [
		{"erase": "sculptLayers", "key": "activeSculptUid"},
		{"erase": "colorLayers", "key": "activeColorUid"},
	]
	for spec_i in active_bad_specs.size():
		var spec: Dictionary = active_bad_specs[spec_i]
		var active_copy: Dictionary = (tt_data as Dictionary).duplicate(true)
		active_copy.erase(String(spec["erase"]))
		active_copy[String(spec["key"])] = "bad"
		var active_bad_path := scratch.path_join("active-bad-%d.bzmag" % spec_i)
		var active_out := FileAccess.open(active_bad_path, FileAccess.WRITE)
		active_out.store_string(JSON.stringify(active_copy))
		active_out.close()
		var active_probe := Document.new()
		check(not active_probe.open(active_bad_path) and active_probe.error.contains("active"),
			"malformed %s without stack key refused: %s" % [String(spec["key"]), active_probe.error])
	var sentinel_copy: Dictionary = (tt_data as Dictionary).duplicate(true)
	sentinel_copy["activeSculptUid"] = -1
	sentinel_copy["activeColorUid"] = -1
	var sentinel_path := scratch.path_join("active-sentinel.bzmag")
	var sentinel_out := FileAccess.open(sentinel_path, FileAccess.WRITE)
	sentinel_out.store_string(JSON.stringify(sentinel_copy))
	sentinel_out.close()
	check(Document.new().open(sentinel_path), "explicit -1 active-layer sentinels still open")

	# 5. WAT invalid height dictionary is refused instead of dropping valid edits.
	check(Water.height_layers({2: 10.0, 3: 20.0}) == [2, 3], "valid WAT height layers sort normally")
	check(Water.height_layers({2: 10.0, 99: 20.0}).is_empty(), "invalid WAT height key makes the whole request invalid")
	var wat_bytes := FileAccess.get_file_as_bytes(brave_bzn.get_basename() + ".WAT")
	check(Water.encode(wat_bytes, {}, {2: 10.0, 99: 20.0}).is_empty(), "WAT encode refuses mixed valid/invalid height keys")
	check(not Water.encode(wat_bytes, {}, {2: 10.0}).is_empty(), "WAT encode still patches valid height keys")

	# 6. TRN texture rewrite is surgical: only the target line changes; CRLF/comments/unknown lines stay byte-exact.
	var crlf := "\r\n"
	var trn_text := "[Size]" + crlf + "; keep this comment untouched" + crlf + "MapSize = 1024" + crlf \
		+ "[Texture]" + crlf + "TileTexture0 = \"old.dds\"" + crlf + "  TileTexture1 = \"keep.dds\"" + crlf \
		+ "WeirdKey = strange spacing" + crlf + "[UnknownSection]" + crlf + "z = 9" + crlf
	var rewritten: String = Snapshots._rewrite_trn_textures(trn_text, {0: "new.dds"})
	var old_lines := trn_text.split("\r\n", true)
	var new_lines := rewritten.split("\r\n", true)
	check(new_lines.size() == old_lines.size(), "TRN rewrite preserves line count")
	var changed_lines := 0
	for i in old_lines.size():
		if old_lines[i] != new_lines[i]:
			changed_lines += 1
			check(old_lines[i].contains("TileTexture0") and new_lines[i] == "TileTexture0 = \"new.dds\"", "TRN rewrite changes only the edited TileTexture line")
	check(changed_lines == 1, "TRN rewrite changes exactly one line (got %d)" % changed_lines)
	check(rewritten.contains("; keep this comment untouched") and rewritten.contains("WeirdKey = strange spacing"), "TRN rewrite preserves comments and unknown keys")
	check(rewritten.ends_with(crlf), "TRN rewrite preserves CRLF terminator")

	editor.queue_free()
	await _settle(2)
	if failures == 0:
		print("NS25_ARCHITECTURE: PASS")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
