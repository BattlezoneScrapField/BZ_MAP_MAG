extends SceneTree
## Independent witness for the semantic three-way terrain merge.
##
## Each case builds a real Brave package on disk, edits the committed terrain,
## rewrites the native .TER as an external tool would, then proves the merge
## against expected values calculated from the three inputs. The cases cover
## disjoint, identical and conflicting overlap, external-only and local-only
## changes, resize refusal, stale previews, unsupported members, cancel,
## failed commit, undo/redo and native export/reimport. Layers are added to one
## case to prove the merge never flattens local deltas.

const Document := preload("res://core/map_document.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const ColorLayers := preload("res://core/color_layers.gd")

const LAYER_SIZES := [4, 3, 1, 1, 1, 1, 2, 2]

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)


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


func f32(value: float) -> float:
	var one := PackedFloat32Array()
	one.resize(1)
	one[0] = value
	return one[0]


func open_case(scratch: String, tag: String, brave: String, skip_extensions: Array = []) -> Dictionary:
	var folder := scratch.path_join(tag)
	DirAccess.make_dir_recursive_absolute(folder)
	var stem := brave.get_file().get_basename().to_lower()
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_basename() != stem:
			continue
		if skip_extensions.has(lower.get_extension()):
			continue
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			if not copy_file(source_dir.path_join(name), folder.path_join(name)):
				printerr("Could not copy fixture member " + name)
				return {}
	var map_path := folder.path_join(stem + ".bzn")
	var document := Document.new()
	if not document.open(map_path):
		printerr("Could not open " + tag + ": " + document.error)
		return {}
	return {"document": document, "map": map_path, "folder": folder, "stem": stem}


func terrain_path(map_path: String) -> String:
	return map_path.get_basename() + ".ter"


## Rewrites the native TER through the format's own encoder with absolute sample
## values, exactly what another editor produces after changing terrain.
func patch_ter(map_path: String, changes: Dictionary) -> bool:
	var path := terrain_path(map_path)
	var bytes := FileAccess.get_file_as_bytes(path)
	var terrain := Terrain.new()
	if not terrain.decode(bytes):
		printerr("Could not decode fixture TER: " + terrain.error)
		return false
	var encoded := terrain.encode(changes)
	if encoded.is_empty():
		return false
	return write_bytes(path, encoded)


func write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(bytes)
	output.close()
	return FileAccess.get_file_as_bytes(path) == bytes


func ter_sha(map_path: String) -> String:
	return FileAccess.get_sha256(terrain_path(map_path))


func heights_of(map_path: String) -> PackedFloat32Array:
	var terrain := Terrain.new()
	if not terrain.decode(FileAccess.get_file_as_bytes(terrain_path(map_path))):
		return PackedFloat32Array()
	return terrain.heights


func expected_field(baseline: PackedFloat32Array, local: Dictionary, external: Dictionary) -> PackedFloat32Array:
	var out := baseline.duplicate()
	for index: int in external:
		out[index] = external[index]
	for index: int in local:
		if external.has(index):
			continue
		out[index] = local[index]
	return out


func sample_index(x: int, z: int, dimensions: Vector2i) -> int:
	return z * dimensions.x + x


## Independent fixture reader: the block table is derived here, never from the
## merge helper under test.
func ter_layout_from_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 16 or bytes.slice(0, 4).get_string_from_ascii() != "TERR" or bytes.decode_u32(4) != 5:
		return {}
	var origin := Vector2i(bytes.decode_s16(8), bytes.decode_s16(10))
	var dimensions := Vector2i(bytes.decode_s16(12), bytes.decode_s16(14)) - origin
	if dimensions.x <= 0 or dimensions.y <= 0 or dimensions.x % 16 != 0 or dimensions.y % 16 != 0:
		return {}
	var columns := dimensions.x / 16
	var rows := dimensions.y / 16
	var spans: Array = []
	var offset := 16
	for block in columns * rows:
		if offset >= bytes.size():
			return {}
		var flags := int(bytes[offset])
		var end := offset + 1
		for layer in LAYER_SIZES.size():
			end += int(LAYER_SIZES[layer]) * (256 if flags & (1 << layer) else 1)
		if end > bytes.size():
			return {}
		spans.append({"start": offset, "end": end, "flags": flags})
		offset = end
	if offset != bytes.size():
		return {}
	return {"origin": origin, "dimensions": dimensions, "columns": columns, "rows": rows, "spans": spans}


func expand_ter_block(bytes: PackedByteArray, start: int, flags: int) -> Array:
	var layers: Array = []
	var cursor := start + 1
	for layer in LAYER_SIZES.size():
		var size: int = LAYER_SIZES[layer]
		if flags & (1 << layer):
			layers.append(bytes.slice(cursor, cursor + 256 * size))
			cursor += 256 * size
		else:
			var one := bytes.slice(cursor, cursor + size)
			var expanded := PackedByteArray()
			for sample in 256:
				expanded.append_array(one)
			layers.append(expanded)
			cursor += size
	return layers


## Canonical block writer: a layer with 256 identical samples is stored uniform
## unless `force` names it. `force` is how a case builds an alternate encoding.
## Layers 6 and 7 are always block-wide (the reviewed profile has no per-sample
## storage flag for them), so they are written as their single block word.
func encode_ter_block(layers: Array, force: Dictionary) -> PackedByteArray:
	var flags := 0
	var payload := PackedByteArray()
	for layer in LAYER_SIZES.size():
		var size: int = LAYER_SIZES[layer]
		var data: PackedByteArray = layers[layer]
		var first := data.slice(0, size)
		if layer >= 6:
			payload.append_array(first)
			continue
		var repeated := PackedByteArray()
		for sample in 256:
			repeated.append_array(first)
		if data == repeated and not force.has(layer):
			payload.append_array(first)
		else:
			flags |= 1 << layer
			payload.append_array(data)
	var out := PackedByteArray()
	out.append(flags)
	out.append_array(payload)
	return out


## Rewrites only the blocks a case touches. `heights` supplies absolute height
## values, `layer_mutations` entries carry {layer, index, value} for the six
## per-sample lanes, `block_values` carries "block:layer" -> 16-bit word for the
## block-wide tile/drawn lanes, and `force_expanded` names "block:layer" pairs to
## store in expanded form.
func mutate_ter(path: String, heights: Dictionary, layer_mutations: Array, force_expanded: Dictionary = {}, block_values: Dictionary = {}) -> bool:
	var bytes := FileAccess.get_file_as_bytes(path)
	var layout := ter_layout_from_bytes(bytes)
	if layout.is_empty():
		return false
	var dimensions: Vector2i = layout["dimensions"]
	var columns: int = layout["columns"]
	var spans: Array = layout["spans"]
	var dirty := {}
	for raw_index in heights:
		var index := int(raw_index)
		if index < 0 or index >= dimensions.x * dimensions.y:
			return false
		var point := Vector2i(index % dimensions.x, index / dimensions.x)
		var block := (point.y / 16) * columns + point.x / 16
		var layers: Array = dirty.get(block, [])
		if layers.is_empty():
			var span: Dictionary = spans[block]
			layers = expand_ter_block(bytes, int(span["start"]), int(span["flags"]))
			dirty[block] = layers
		var height_data: PackedByteArray = layers[0]
		height_data.encode_float(((point.y % 16) * 16 + point.x % 16) * 4, float(heights[raw_index]))
		layers[0] = height_data
		dirty[block] = layers
	for mutation: Dictionary in layer_mutations:
		var layer := int(mutation["layer"])
		var index := int(mutation["index"])
		if layer < 0 or layer >= 6 or index < 0 or index >= dimensions.x * dimensions.y:
			return false
		var point := Vector2i(index % dimensions.x, index / dimensions.x)
		var block := (point.y / 16) * columns + point.x / 16
		var layers: Array = dirty.get(block, [])
		if layers.is_empty():
			var span: Dictionary = spans[block]
			layers = expand_ter_block(bytes, int(span["start"]), int(span["flags"]))
			dirty[block] = layers
		var size: int = LAYER_SIZES[layer]
		var serial := (point.y % 16) * 16 + point.x % 16
		var layer_data: PackedByteArray = layers[layer]
		if mutation.has("word"):
			if layer != 1:
				return false
			var word := int(mutation["word"]) & 0xffffff
			layer_data[serial * 3] = (word >> 16) & 255
			layer_data[serial * 3 + 1] = (word >> 8) & 255
			layer_data[serial * 3 + 2] = word & 255
		else:
			layer_data[serial * size] = int(mutation["value"]) & 255
		layers[layer] = layer_data
		dirty[block] = layers
	for raw_key in block_values:
		var parts := String(raw_key).split(":")
		var block := parts[0].to_int()
		var layer := parts[1].to_int()
		if block < 0 or block >= spans.size() or layer < 6 or layer >= LAYER_SIZES.size():
			return false
		var layers: Array = dirty.get(block, [])
		if layers.is_empty():
			var span: Dictionary = spans[block]
			layers = expand_ter_block(bytes, int(span["start"]), int(span["flags"]))
		var word := int(block_values[raw_key]) & 0xffff
		var layer_data: PackedByteArray = layers[layer]
		for sample in 256:
			layer_data[sample * 2] = word & 255
			layer_data[sample * 2 + 1] = (word >> 8) & 255
		layers[layer] = layer_data
		dirty[block] = layers
	for raw_key in force_expanded:
		var parts := String(raw_key).split(":")
		var block := parts[0].to_int()
		var layer := parts[1].to_int()
		if block < 0 or block >= spans.size() or layer < 0 or layer >= 6:
			return false
		if not dirty.has(block):
			var span: Dictionary = spans[block]
			dirty[block] = expand_ter_block(bytes, int(span["start"]), int(span["flags"]))
	var out := bytes.slice(0, 16)
	for block in spans.size():
		var span: Dictionary = spans[block]
		if not dirty.has(block):
			out.append_array(bytes.slice(int(span["start"]), int(span["end"])))
			continue
		var force := {}
		for raw_key in force_expanded:
			var parts := String(raw_key).split(":")
			if parts[0].to_int() == block:
				force[parts[1].to_int()] = true
		out.append_array(encode_ter_block(dirty[block], force))
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(out)
	output.close()
	return FileAccess.get_file_as_bytes(path) == out


func ter_layer_byte(path: String, layer: int, index: int) -> int:
	var bytes := FileAccess.get_file_as_bytes(path)
	var layout := ter_layout_from_bytes(bytes)
	if layout.is_empty():
		return -1
	var dimensions: Vector2i = layout["dimensions"]
	if index < 0 or index >= dimensions.x * dimensions.y:
		return -1
	var point := Vector2i(index % dimensions.x, index / dimensions.x)
	var block := (point.y / 16) * int(layout["columns"]) + point.x / 16
	var span: Dictionary = (layout["spans"] as Array)[block]
	var layers := expand_ter_block(bytes, int(span["start"]), int(span["flags"]))
	var data: PackedByteArray = layers[layer]
	return int(data[((point.y % 16) * 16 + point.x % 16) * LAYER_SIZES[layer]])


func ter_color_word(path: String, index: int) -> int:
	var bytes := FileAccess.get_file_as_bytes(path)
	var layout := ter_layout_from_bytes(bytes)
	if layout.is_empty():
		return -1
	var dimensions: Vector2i = layout["dimensions"]
	if index < 0 or index >= dimensions.x * dimensions.y:
		return -1
	var point := Vector2i(index % dimensions.x, index / dimensions.x)
	var block := (point.y / 16) * int(layout["columns"]) + point.x / 16
	var span: Dictionary = (layout["spans"] as Array)[block]
	var layers := expand_ter_block(bytes, int(span["start"]), int(span["flags"]))
	var data: PackedByteArray = layers[1]
	var at := ((point.y % 16) * 16 + point.x % 16) * 3
	return (int(data[at]) << 16) | (int(data[at + 1]) << 8) | int(data[at + 2])


func ter_block_word(path: String, layer: int, block: int) -> int:
	var bytes := FileAccess.get_file_as_bytes(path)
	var layout := ter_layout_from_bytes(bytes)
	if layout.is_empty() or block < 0 or block >= (layout["spans"] as Array).size():
		return -1
	var span: Dictionary = (layout["spans"] as Array)[block]
	var layers := expand_ter_block(bytes, int(span["start"]), int(span["flags"]))
	var data: PackedByteArray = layers[layer]
	return int(data[0]) | (int(data[1]) << 8)


func current_observed_files(package: Object) -> Dictionary:
	var observed := {}
	var folder := String(package.source_path).get_base_dir()
	for name: String in package.files:
		var member := folder.path_join(name)
		if FileAccess.file_exists(member):
			observed[name] = FileAccess.get_sha256(member)
	return observed


func images_equal(a: Image, b: Image) -> bool:
	if a == null or b == null or a.get_size() != b.get_size() or a.get_format() != b.get_format():
		return false
	return a.get_data() == b.get_data()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass the Brave BZN fixture and an existing scratch directory.")
		quit(2)
		return
	var brave: String = args[0]
	var scratch: String = args[1].simplify_path()

	# --- Case 1: disjoint edits, layer preservation, undo/redo and export -----
	var case1 := open_case(scratch, "merge-disjoint", brave)
	if case1.is_empty():
		quit(1)
		return
	var doc: Object = case1["document"]
	var map_path: String = case1["map"]
	var dims: Vector2i = doc.package.terrain.dimensions
	var a := sample_index(1, 1, dims)
	var b := sample_index(17, 1, dims)
	var c := sample_index(33, 1, dims)
	var original: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var original_a: float = original[a]
	var original_b: float = original[b]
	var original_ter: String = String(doc.package.files[doc.package.terrain_name])
	# A local sculpt layer proves the merge leaves layer deltas untouched.
	check(doc.add_sculpt_layer() >= 0, "case1: a local sculpt layer exists before the merge")
	check(doc.sculpt_dab(Vector2(float(a % dims.x), float(a / dims.x)), 4.0, 2.0), "case1: sculpt dab commits: " + doc.error)
	check(not doc.has_preview(), "case1: the sculpt dab left no active preview")
	var layers_before: Array = doc.sculpt_layers.duplicate(true)
	var revision_before: int = int(doc.edit_revision)
	var local_a := f32(original_a + 5.0)
	doc.set_height(a, original_a + 5.0)
	check(doc.edits.has(a), "case1: the local committed edit is recorded")
	var external_b := f32(original_b + 3.0)
	check(patch_ter(map_path, {b: original_b + 3.0}), "case1: the external package changes one disjoint sample")
	var external_disk_sha: String = ter_sha(map_path)
	check(external_disk_sha != original_ter, "case1: the external TER differs from the documented baseline")

	var preview_started := Time.get_ticks_msec()
	var plan := SemanticMerge.preview(doc)
	var preview_ms := Time.get_ticks_msec() - preview_started
	print("MEASURE merge-preview %d ms for %d samples x %d x %d" % [preview_ms, int(plan.get("samples", 0)), dims.x, dims.y])
	check(bool(plan.get("ok", false)), "case1: preview succeeds: " + String(plan.get("error", "")))
	check(int(plan.get("localOnly", 0)) == 1, "case1: exactly one local-only sample")
	check(int(plan.get("externalOnly", 0)) == 1, "case1: exactly one external-only sample")
	check(int(plan.get("conflictCount", 0)) == 0, "case1: disjoint changes are not conflicts")
	check(String(plan.get("state", "")) == SemanticMerge.STATE_READY, "case1: plan is READY")
	check(doc.edit_revision == revision_before, "case1: preview does not create history")
	check(doc.package.terrain.heights[b] == original_b, "case1: preview does not mutate the document")
	check(ter_sha(map_path) == external_disk_sha, "case1: preview does not modify the external package")

	var commit_started := Time.get_ticks_msec()
	var commit := SemanticMerge.commit(doc, plan)
	var commit_ms := Time.get_ticks_msec() - commit_started
	print("MEASURE merge-commit %d ms (includes preview revalidation)" % commit_ms)
	check(bool(commit.get("ok", false)), "case1: commit succeeds: " + String(commit.get("error", "")))
	check(int(commit.get("counts", {}).get("conflicts", -1)) == 0, "case1: commit reports zero conflicts")
	check(doc.package.terrain.heights[a] == local_a, "case1: the local-only sample keeps its local height")
	check(doc.package.terrain.heights[b] == external_b, "case1: the external-only sample takes the external height")
	check(doc.base_heights[b] == external_b, "case1: the accepted external version becomes the new native baseline")
	check(not doc.edits.has(b), "case1: an external-only sample is not duplicated into local edits")
	check(doc.edits.has(a) and doc.edits[a] == local_a, "case1: the local-only sample becomes an edit over the new baseline")
	check(String(doc.package.files[doc.package.terrain_name]) == external_disk_sha, "case1: the document adopts the external member identity")
	check(doc.package.check_sources(), "case1: the merged document matches the disk identity")
	check(doc.sculpt_layers == layers_before, "case1: the sculpt layer stack is byte-identical after the merge")
	check(doc.edit_revision > revision_before, "case1: the merge is one committed edit")

	var merged_sha: String = ter_sha(map_path)
	var before_undo: int = int(doc.edit_revision)
	doc.undo()
	check(doc.package.terrain.heights[a] == local_a, "case1: undo keeps the local edit")
	check(doc.package.terrain.heights[b] == original_b, "case1: undo restores the pre-merge external sample")
	check(doc.base_heights[b] == original_b, "case1: undo restores the original baseline")
	check(String(doc.package.files[doc.package.terrain_name]) == original_ter, "case1: undo restores the documented source identity")
	check(not doc.package.check_sources(), "case1: after undo the disk conflict is honestly unresolved again")
	check(doc.edit_revision == before_undo + 1, "case1: undo is a committed history step")
	doc.redo()
	check(doc.package.terrain.heights[b] == external_b, "case1: redo restores the accepted external height")
	check(doc.package.check_sources(), "case1: redo restores the merged source identity")
	check(ter_sha(map_path) == merged_sha, "case1: undo/redo never rewrite the source package")

	# Native export composes the preserved sculpt delta over the merged field.
	var expected_export_a := f32(doc.package.terrain.heights[a] + 2.0)
	var writer := Snapshots.new()
	var export_dir := scratch.path_join("merge-disjoint-export")
	check(writer.export_native(doc, export_dir), "case1: the merged document exports natively: " + writer.error)
	var exported_map := export_dir.path_join(case1["stem"] + ".bzn")
	var reimport := Document.new()
	check(reimport.open(exported_map), "case1: the export re-imports: " + reimport.error)
	check(reimport.package.terrain.heights[b] == external_b, "case1: exported re-import keeps the merged external height")
	check(reimport.package.terrain.heights[a] == expected_export_a, "case1: exported re-import composes the preserved sculpt delta")
	check(String(reimport.package.files[String(reimport.package.bzn_name)]) == String(doc.package.files[String(doc.package.bzn_name)]), "case1: the unaffected BZN member is byte-identical in the export")
	var exported_ter := Terrain.new()
	check(exported_ter.decode(FileAccess.get_file_as_bytes(export_dir.path_join(case1["stem"] + ".ter"))), "case1: the exported TER decodes")
	check(exported_ter.dimensions == dims and exported_ter.origin == doc.package.terrain.origin, "case1: export preserves the grid and origin")

	# --- Case 2: identical overlapping edits converge -------------------------
	var case2 := open_case(scratch, "merge-identical", brave)
	if case2.is_empty():
		quit(1)
		return
	var doc2: Object = case2["document"]
	var map2: String = case2["map"]
	var base2: PackedFloat32Array = doc2.package.terrain.heights.duplicate()
	var same := f32(base2[a] + 4.0)
	doc2.set_height(a, base2[a] + 4.0)
	check(patch_ter(map2, {a: base2[a] + 4.0}), "case2: the external package makes the same edit")
	var plan2 := SemanticMerge.preview(doc2)
	check(bool(plan2.get("ok", false)), "case2: preview succeeds: " + String(plan2.get("error", "")))
	check(int(plan2.get("converged", 0)) == 1, "case2: the identical overlap is one converged sample")
	check(int(plan2.get("conflictCount", 0)) == 0, "case2: identical edits are not a conflict")
	var commit2 := SemanticMerge.commit(doc2, plan2)
	check(bool(commit2.get("ok", false)), "case2: commit succeeds")
	check(doc2.package.terrain.heights[a] == same, "case2: the converged sample holds the shared value")
	check(not doc2.edits.has(a), "case2: a converged sample needs no edit over the adopted baseline")

	# --- Case 3: conflicting overlap demands an explicit decision -------------
	var case3 := open_case(scratch, "merge-conflict", brave)
	if case3.is_empty():
		quit(1)
		return
	var doc3: Object = case3["document"]
	var map3: String = case3["map"]
	var base3: PackedFloat32Array = doc3.package.terrain.heights.duplicate()
	var local3 := f32(base3[a] + 5.0)
	var external3 := f32(base3[a] + 7.0)
	doc3.set_height(a, base3[a] + 5.0)
	check(patch_ter(map3, {a: base3[a] + 7.0}), "case3: the external package conflicts on the same sample")
	var revision3: int = int(doc3.edit_revision)
	var files3: Dictionary = doc3.package.files.duplicate()
	var plan3 := SemanticMerge.preview(doc3)
	check(bool(plan3.get("ok", false)), "case3: preview succeeds: " + String(plan3.get("error", "")))
	check(int(plan3.get("conflictCount", 0)) == 1, "case3: the overlap is one conflict")
	check(String(plan3.get("state", "")) == SemanticMerge.STATE_CONFLICT, "case3: plan is CONFLICT")
	var refused := SemanticMerge.commit(doc3, plan3)
	check(not bool(refused.get("ok", false)), "case3: unresolved conflict refuses the commit")
	check(String(refused.get("error", "")).contains("decision"), "case3: the refusal names the missing decision")
	check(doc3.package.terrain.heights[a] == local3, "case3: a refused commit leaves the local value intact")
	check(doc3.base_heights[a] == base3[a], "case3: a refused commit leaves the baseline intact")
	check(doc3.package.files == files3, "case3: a refused commit leaves the source identity intact")
	check(doc3.edit_revision == revision3, "case3: a refused commit creates no history")
	var taken_local := SemanticMerge.commit(doc3, plan3, {a: "local"})
	check(bool(taken_local.get("ok", false)), "case3: a local decision commits")
	check(doc3.package.terrain.heights[a] == local3, "case3: choosing local keeps the local height")
	check(doc3.edits.has(a) and doc3.edits[a] == local3, "case3: the local choice becomes an edit over the external baseline")

	# External choice on an identical fresh package.
	var case3b := open_case(scratch, "merge-conflict-external", brave)
	if case3b.is_empty():
		quit(1)
		return
	var doc3b: Object = case3b["document"]
	var map3b: String = case3b["map"]
	var base3b: PackedFloat32Array = doc3b.package.terrain.heights.duplicate()
	doc3b.set_height(a, base3b[a] + 5.0)
	check(patch_ter(map3b, {a: base3b[a] + 7.0}), "case3b: the external package conflicts on the same sample")
	var plan3b := SemanticMerge.preview(doc3b)
	var bogus := SemanticMerge.commit(doc3b, plan3b, {a: "external", b: "local"})
	check(not bool(bogus.get("ok", false)), "case3b: a decision for a non-conflict sample is refused")
	var taken_external := SemanticMerge.commit(doc3b, plan3b, {str(a): "external"})
	check(bool(taken_external.get("ok", false)), "case3b: an external decision commits")
	check(doc3b.package.terrain.heights[a] == f32(base3b[a] + 7.0), "case3b: choosing external takes the external height")
	check(not doc3b.edits.has(a), "case3b: the external choice needs no local edit")

	# --- Case 4: external-only and case 5/6: local-only / unchanged -----------
	var case4 := open_case(scratch, "merge-external-only", brave)
	if case4.is_empty():
		quit(1)
		return
	var doc4: Object = case4["document"]
	var map4: String = case4["map"]
	var base4: PackedFloat32Array = doc4.package.terrain.heights.duplicate()
	check(patch_ter(map4, {b: base4[b] + 2.0}), "case4: the external package changes one sample")
	var plan4 := SemanticMerge.preview(doc4)
	check(bool(plan4.get("ok", false)) and int(plan4.get("externalOnly", 0)) == 1, "case4: external-only change is detected")
	var commit4 := SemanticMerge.commit(doc4, plan4)
	check(bool(commit4.get("ok", false)), "case4: external-only merge commits")
	check(doc4.package.terrain.heights[b] == f32(base4[b] + 2.0), "case4: the external value is adopted")
	check(doc4.edits.is_empty(), "case4: no local edits are fabricated")

	var case5 := open_case(scratch, "merge-local-only", brave)
	if case5.is_empty():
		quit(1)
		return
	var doc5: Object = case5["document"]
	doc5.set_height(a, doc5.package.terrain.heights[a] + 1.0)
	var revision5: int = int(doc5.edit_revision)
	var plan5 := SemanticMerge.preview(doc5)
	check(bool(plan5.get("ok", false)), "case5: preview succeeds with no external change")
	check(String(plan5.get("state", "")) == SemanticMerge.STATE_UP_TO_DATE, "case5: local-only work reports UP_TO_DATE")
	var commit5 := SemanticMerge.commit(doc5, plan5)
	check(not bool(commit5.get("ok", false)), "case5: there is nothing external to merge")
	check(doc5.edit_revision == revision5, "case5: the refused no-op creates no merge history")

	var case6 := open_case(scratch, "merge-unchanged", brave)
	if case6.is_empty():
		quit(1)
		return
	var doc6: Object = case6["document"]
	var plan6 := SemanticMerge.preview(doc6)
	check(bool(plan6.get("ok", false)), "case6: preview succeeds on an unchanged package")
	check(String(plan6.get("state", "")) == SemanticMerge.STATE_UP_TO_DATE, "case6: unchanged versions report UP_TO_DATE")
	check(int(plan6.get("unchanged", 0)) == doc6.package.terrain.heights.size(), "case6: every sample is unchanged")

	# --- Case 7: terrain resize and external member changes refuse safely -----
	var case7 := open_case(scratch, "merge-resize", brave, ["wat"])
	if case7.is_empty():
		quit(1)
		return
	var doc7: Object = case7["document"]
	var map7: String = case7["map"]
	var revision7: int = int(doc7.edit_revision)
	var bigger := Terrain.create_flat(doc7.package.terrain.origin + Vector2i(16, 0), dims, 100.0, 0)
	check(not bigger.is_empty(), "case7: a differently sized native TER is constructed")
	check(write_bytes(terrain_path(map7), bigger), "case7: the external package moves the coordinate origin")
	var plan7 := SemanticMerge.preview(doc7)
	check(not bool(plan7.get("ok", false)), "case7: a different grid is refused")
	check(String(plan7.get("error", "")).to_lower().contains("dimension") or String(plan7.get("error", "")).to_lower().contains("grid") or String(plan7.get("error", "")).to_lower().contains("origin"), "case7: the refusal names the incompatible grid: " + String(plan7.get("error", "")))
	check(doc7.edit_revision == revision7, "case7: the grid refusal creates no history")
	var resized := Terrain.create_flat(doc7.package.terrain.origin, dims + Vector2i(16, 16), 100.0, 0)
	check(write_bytes(terrain_path(map7), resized), "case7: the external package resizes the terrain")
	var plan7b_resize := SemanticMerge.preview(doc7)
	check(not bool(plan7b_resize.get("ok", false)), "case7: a terrain resize is refused")
	check(String(plan7b_resize.get("error", "")).to_lower().contains("dimension") or String(plan7b_resize.get("error", "")).to_lower().contains("grid") or String(plan7b_resize.get("error", "")).to_lower().contains("origin"), "case7: the resize refusal names the incompatible grid: " + String(plan7b_resize.get("error", "")))

	var case7b := open_case(scratch, "merge-member", brave)
	if case7b.is_empty():
		quit(1)
		return
	var doc7b: Object = case7b["document"]
	var map7b: String = case7b["map"]
	var trn_path := map7b.get_basename() + ".trn"
	check(write_bytes(trn_path, FileAccess.get_file_as_bytes(trn_path) + "// external edit\n".to_utf8_buffer()), "case7b: an unsupported companion is changed externally")
	var plan7b := SemanticMerge.preview(doc7b)
	check(not bool(plan7b.get("ok", false)), "case7b: a non-TER external change is refused")
	check(String(plan7b.get("error", "")).contains("outside the terrain merge scope"), "case7b: the refusal names the unsupported category")

	# --- Case 8: external change after preview --------------------------------
	var case8 := open_case(scratch, "merge-stale-external", brave)
	if case8.is_empty():
		quit(1)
		return
	var doc8: Object = case8["document"]
	var map8: String = case8["map"]
	var base8: PackedFloat32Array = doc8.package.terrain.heights.duplicate()
	check(patch_ter(map8, {b: base8[b] + 2.0}), "case8: the first external version exists")
	var plan8 := SemanticMerge.preview(doc8)
	check(bool(plan8.get("ok", false)), "case8: the first preview succeeds")
	check(patch_ter(map8, {b: base8[b] + 4.0}), "case8: the external package changes again after the preview")
	var stale8 := SemanticMerge.commit(doc8, plan8)
	check(not bool(stale8.get("ok", false)), "case8: a stale external subject refuses the commit")
	check(String(stale8.get("error", "")).to_lower().contains("changed after"), "case8: the refusal names the stale preview")
	check(doc8.package.terrain.heights[b] == base8[b], "case8: the stale refusal leaves the document untouched")

	# --- Case 9: local change after preview -----------------------------------
	var case9 := open_case(scratch, "merge-stale-local", brave)
	if case9.is_empty():
		quit(1)
		return
	var doc9: Object = case9["document"]
	var map9: String = case9["map"]
	var base9: PackedFloat32Array = doc9.package.terrain.heights.duplicate()
	check(patch_ter(map9, {b: base9[b] + 2.0}), "case9: an external version exists")
	var plan9 := SemanticMerge.preview(doc9)
	check(bool(plan9.get("ok", false)), "case9: the preview succeeds")
	doc9.set_height(c, base9[c] + 1.0)
	var stale9 := SemanticMerge.commit(doc9, plan9)
	check(not bool(stale9.get("ok", false)), "case9: a newer local edit refuses the stale plan")
	check(doc9.package.terrain.heights[b] == base9[b], "case9: the stale refusal does not apply the external change")
	check(doc9.package.terrain.heights[c] == f32(base9[c] + 1.0), "case9: the newer local edit is intact")

	# --- Case 10: cancel never mutates ----------------------------------------
	var case10 := open_case(scratch, "merge-cancel", brave)
	if case10.is_empty():
		quit(1)
		return
	var doc10: Object = case10["document"]
	var map10: String = case10["map"]
	var base10: PackedFloat32Array = doc10.package.terrain.heights.duplicate()
	doc10.set_height(a, base10[a] + 5.0)
	check(patch_ter(map10, {b: base10[b] + 3.0}), "case10: an external version exists")
	var revision10: int = int(doc10.edit_revision)
	var files10: Dictionary = doc10.package.files.duplicate()
	var disk10 := ter_sha(map10)
	var plan10 := SemanticMerge.preview(doc10)
	check(bool(plan10.get("ok", false)), "case10: the preview succeeds")
	# Cancel is the absence of a commit: the preview already proved non-mutation.
	check(doc10.edit_revision == revision10, "case10: cancel leaves the edit generation unchanged")
	check(doc10.package.files == files10, "case10: cancel leaves the source identity unchanged")
	check(ter_sha(map10) == disk10, "case10: cancel leaves the disk version unchanged")

	# --- Case 11: deletion of the source refuses ------------------------------
	var case11 := open_case(scratch, "merge-missing", brave)
	if case11.is_empty():
		quit(1)
		return
	var doc11: Object = case11["document"]
	var map11: String = case11["map"]
	check(DirAccess.remove_absolute(map11) == OK, "case11: the source map is removed")
	var plan11 := SemanticMerge.preview(doc11)
	check(not bool(plan11.get("ok", false)), "case11: a missing source refuses the merge")
	check(String(plan11.get("error", "")).to_lower().contains("missing"), "case11: the refusal names the missing source")

	# --- Case 12: the opaque native material channels stay part of the contract
	# Height, colour, the four texture-index lanes and the three coverage lanes
	# now have their own semantic merges. Layer 5 (point flags) and layer 7 (the
	# block drawn-layer word) remain opaque, so a change there must refuse.
	var material_index := sample_index(100, 100, dims)
	for layer in [5, 7]:
		var case12 := open_case(scratch, "merge-protected-%d" % layer, brave)
		if case12.is_empty():
			quit(1)
			return
		var d12: Object = case12["document"]
		var map12: String = case12["map"]
		var field12: PackedFloat32Array = d12.package.terrain.heights.duplicate()
		var revision12: int = int(d12.edit_revision)
		var files12: Dictionary = d12.package.files.duplicate()
		var ter12 := terrain_path(map12)
		var columns12 := int(d12.package.terrain.dimensions.x) / 16
		var material_block := (100 / 16) * columns12 + 100 / 16
		var wrote12 := false
		if layer < 6:
			var before12 := ter_layer_byte(ter12, layer, material_index)
			check(before12 >= 0, "case12.%d: the fixture layer byte is readable" % layer)
			wrote12 = mutate_ter(ter12, {b: field12[b] + 2.0}, [{"layer": layer, "index": material_index, "value": (before12 + 1) & 255}])
		else:
			var before_word := ter_block_word(ter12, layer, material_block)
			check(before_word >= 0, "case12.%d: the block-wide layer word is readable" % layer)
			wrote12 = mutate_ter(ter12, {b: field12[b] + 2.0}, [], {}, {"%d:%d" % [material_block, layer]: (before_word + 1) & 0xffff})
		check(wrote12, "case12.%d: the external TER changes height plus opaque layer %d" % [layer, layer])
		var plan12 := SemanticMerge.preview(d12)
		var error12 := String(plan12.get("error", ""))
		check(not bool(plan12.get("ok", false)), "case12.%d: a changed opaque channel refuses the merge" % layer)
		check(error12.contains("material") or error12.contains("tile") or error12.contains("drawn") or error12.contains("point") or error12.contains("flag"), "case12.%d: the refusal names the changed channel: %s" % [layer, error12])
		check(d12.edit_revision == revision12, "case12.%d: the refusal creates no history" % layer)
		check(d12.package.files == files12, "case12.%d: the refusal keeps the documented identity" % layer)
		check(d12.package.terrain.heights[b] == field12[b], "case12.%d: the refusal keeps the local height field" % layer)
		var refused12 := SemanticMerge.commit(d12, plan12)
		check(not bool(refused12.get("ok", false)), "case12.%d: a refused merge does not apply" % layer)
		check(d12.edit_revision == revision12 and d12.package.files == files12, "case12.%d: a refused merge changes no document state" % layer)

	# --- Case 13: identical samples in another encoding are not a change ------
	var case13 := open_case(scratch, "merge-alt-encoding", brave)
	if case13.is_empty():
		quit(1)
		return
	var d13: Object = case13["document"]
	var map13: String = case13["map"]
	var field13: PackedFloat32Array = d13.package.terrain.heights.duplicate()
	var m13_ter := terrain_path(map13)
	var force13 := {}
	# Layers 6 and 7 are always block-wide in the reviewed TER profile; only the
	# six per-sample lanes have a storage-flag choice.
	for layer in range(0, 6):
		force13["%d:%d" % [layer, layer]] = true
	check(mutate_ter(m13_ter, {b: field13[b] + 3.0}, [], force13), "case13: the external TER stores identical layers expanded")
	var before_maps: Dictionary = d13.package.terrain.material_maps()
	var plan13 := SemanticMerge.preview(d13)
	check(bool(plan13.get("ok", false)), "case13: a purely encoding-level difference does not conflict: " + String(plan13.get("error", "")))
	check(int(plan13.get("externalOnly", 0)) == 1 and int(plan13.get("conflictCount", 0)) == 0, "case13: only the height sample is an external change")
	var commit13 := SemanticMerge.commit(d13, plan13)
	check(bool(commit13.get("ok", false)), "case13: the alternate encoding commits: " + String(commit13.get("error", "")))
	check(d13.package.terrain.heights[b] == f32(field13[b] + 3.0), "case13: the external height is adopted")
	var before_slots: Image = before_maps["slots"]
	var before_colors: Image = before_maps["colors"]
	var before_weights: Image = before_maps["weights"]
	var after_maps: Dictionary = d13.package.terrain.material_maps()
	check(images_equal(before_slots, after_maps["slots"]) and images_equal(before_colors, after_maps["colors"]) and images_equal(before_weights, after_maps["weights"]), "case13: material images are unchanged by a height-only merge")
	check(String(d13.package.files[d13.package.terrain_name]) == ter_sha(map13), "case13: the document adopts the external member identity")
	d13.undo()
	var undo_maps: Dictionary = d13.package.terrain.material_maps()
	var undo_slots: Image = undo_maps["slots"]
	var undo_colors: Image = undo_maps["colors"]
	var undo_weights: Image = undo_maps["weights"]
	check(d13.package.terrain.heights[b] == field13[b], "case13: undo restores the pre-merge field")
	check(images_equal(before_slots, undo_slots) and images_equal(before_colors, undo_colors) and images_equal(before_weights, undo_weights), "case13: undo material images equal the pre-merge images")
	d13.redo()
	var redo_maps: Dictionary = d13.package.terrain.material_maps()
	check(d13.package.terrain.heights[b] == f32(field13[b] + 3.0), "case13: redo restores the merged field")
	check(images_equal(before_slots, redo_maps["slots"]) and images_equal(before_colors, redo_maps["colors"]) and images_equal(before_weights, redo_maps["weights"]), "case13: redo material images stay semantically identical")

	# --- Case 14: a coverage-only external change merges semantically ---------
	var case14 := open_case(scratch, "merge-material-only", brave)
	if case14.is_empty():
		quit(1)
		return
	var d14: Object = case14["document"]
	var map14: String = case14["map"]
	var revision14: int = int(d14.edit_revision)
	var before14 := ter_layer_byte(terrain_path(map14), 3, material_index)
	var external_weight14 := (before14 + 1) & 255
	check(mutate_ter(terrain_path(map14), {}, [{"layer": 3, "index": material_index, "value": external_weight14}]), "case14: the external TER changes a blending weight only")
	var plan14 := SemanticMerge.preview(d14)
	check(bool(plan14.get("ok", false)), "case14: a coverage-only external change is mergeable: " + String(plan14.get("error", "")))
	check(String(plan14.get("state", "")) == SemanticMerge.STATE_READY, "case14: the plan is READY, not refused")
	check(int(plan14.get("weightExternalOnly", 0)) == 1, "case14: exactly one external coverage sample")
	check(int(plan14.get("weightConflictCount", 0)) == 0, "case14: the coverage change is not a conflict")
	var commit14 := SemanticMerge.commit(d14, plan14)
	check(bool(commit14.get("ok", false)), "case14: the coverage-only merge commits: " + String(commit14.get("error", "")))
	check(d14.package.terrain.material_value(3, material_index) == external_weight14, "case14: the external coverage value is adopted")
	check(not d14.package.terrain.weight_edits[3].has(material_index), "case14: the accepted external value is not duplicated into local edits")
	check(d14.package.terrain.color_edits.is_empty() and d14.package.terrain.tile_edits.is_empty(), "case14: the other material channels stay untouched")
	check(int(d14.edit_revision) > revision14, "case14: the merge is one committed edit")
	d14.undo()
	check(int(d14.package.terrain.committed_material_value(3, material_index)) == before14, "case14: undo restores the pre-merge coverage")
	d14.redo()
	check(d14.package.terrain.material_value(3, material_index) == external_weight14, "case14: redo restores the accepted coverage")

	# --- Case 15: local colour and external coverage merge independently ------
	var case15 := open_case(scratch, "merge-local-material", brave)
	if case15.is_empty():
		quit(1)
		return
	var d15: Object = case15["document"]
	var map15: String = case15["map"]
	var local_color := 0x123456
	d15.apply_materials(Terrain.Layer.COLOR, {material_index: local_color})
	check(d15.package.terrain.material_value(Terrain.Layer.COLOR, material_index) == local_color, "case15: a local colour edit is committed")
	var before15 := ter_layer_byte(terrain_path(map15), 4, material_index)
	var external_weight15 := (before15 + 1) & 255
	check(mutate_ter(terrain_path(map15), {}, [{"layer": 4, "index": material_index, "value": external_weight15}]), "case15: the external TER changes another coverage lane")
	var plan15 := SemanticMerge.preview(d15)
	check(bool(plan15.get("ok", false)), "case15: the mixed local/external material plan is mergeable: " + String(plan15.get("error", "")))
	check(int(plan15.get("colourLocalOnly", 0)) == 1, "case15: the local colour is an independent change")
	check(int(plan15.get("weightExternalOnly", 0)) == 1, "case15: the external coverage is an independent change")
	check(int(plan15.get("conflictCount", 0)) == 0 and int(plan15.get("colourConflictCount", 0)) == 0 and int(plan15.get("weightConflictCount", 0)) == 0, "case15: different channels do not conflict")
	var commit15 := SemanticMerge.commit(d15, plan15)
	check(bool(commit15.get("ok", false)), "case15: the mixed material merge commits: " + String(commit15.get("error", "")))
	check(d15.package.terrain.material_value(Terrain.Layer.COLOR, material_index) == local_color, "case15: the local colour edit survives the merge")
	check(d15.package.terrain.material_value(4, material_index) == external_weight15, "case15: the external coverage lane is adopted")

	# --- Case 15b: cross-channel dependency (local texture, external coverage)
	# Lane 1-3 selects the texture drawn by the matching coverage lane 2-4. A
	# local texture change plus an external coverage change on the same lane in
	# the same block is a composed pair neither editor authored; refuse it.
	var caseC1 := open_case(scratch, "merge-cross-local-tile", brave)
	if caseC1.is_empty():
		quit(1)
		return
	var dC1: Object = caseC1["document"]
	var mapC1: String = caseC1["map"]
	var dimsC1: Vector2i = dC1.package.terrain.dimensions
	var sampleC1 := sample_index(100, 100, dimsC1)
	var blockC1 := (100 / 16) * (dimsC1.x / 16) + 100 / 16
	var wordC1 := ter_block_word(terrain_path(mapC1), 6, blockC1)
	var lane_shiftC1 := 1 * 4
	var local_wordC1 := (wordC1 & ~(15 << lane_shiftC1)) | (((((wordC1 >> lane_shiftC1) & 15) + 1) & 15) << lane_shiftC1)
	dC1.apply_materials(Terrain.Layer.TILES, {blockC1: local_wordC1})
	var coverageC1 := ter_layer_byte(terrain_path(mapC1), 2, sampleC1)
	check(mutate_ter(terrain_path(mapC1), {}, [{"layer": 2, "index": sampleC1, "value": (coverageC1 + 1) & 255}]), "case15b: the external TER changes the matching coverage lane")
	var planC1 := SemanticMerge.preview(dC1)
	check(not bool(planC1.get("ok", false)), "case15b: a cross-channel texture/coverage pair refuses")
	check(String(planC1.get("error", "")).contains("Cross-channel material dependency"), "case15b: the refusal names the cross-channel dependency: " + String(planC1.get("error", "")))

	# --- Case 15c: cross-channel dependency (external texture, local coverage)
	var caseC2 := open_case(scratch, "merge-cross-external-tile", brave)
	if caseC2.is_empty():
		quit(1)
		return
	var dC2: Object = caseC2["document"]
	var mapC2: String = caseC2["map"]
	var sampleC2 := sample_index(120, 120, dC2.package.terrain.dimensions)
	var blockC2: int = (120 / 16) * (int(dC2.package.terrain.dimensions.x) / 16) + 120 / 16
	var wordC2 := ter_block_word(terrain_path(mapC2), 6, blockC2)
	var shiftC2 := 1 * 4
	var external_wordC2 := (wordC2 & ~(15 << shiftC2)) | (((((wordC2 >> shiftC2) & 15) + 2) & 15) << shiftC2)
	dC2.apply_materials(2, {sampleC2: (ter_layer_byte(terrain_path(mapC2), 2, sampleC2) + 1) & 255})
	check(mutate_ter(terrain_path(mapC2), {}, [], {}, {"%d:%d" % [blockC2, 6]: external_wordC2}), "case15c: the external TER changes the matching texture lane")
	var planC2 := SemanticMerge.preview(dC2)
	check(not bool(planC2.get("ok", false)), "case15c: the mirrored cross-channel pair refuses")
	check(String(planC2.get("error", "")).contains("Cross-channel material dependency"), "case15c: the mirrored refusal names the dependency")

	# --- Case 15d: different coverage lane in the same block stays independent
	var caseC3 := open_case(scratch, "merge-cross-independent-lane", brave)
	if caseC3.is_empty():
		quit(1)
		return
	var dC3: Object = caseC3["document"]
	var mapC3: String = caseC3["map"]
	var sampleC3 := sample_index(100, 100, dC3.package.terrain.dimensions)
	var blockC3: int = (100 / 16) * (int(dC3.package.terrain.dimensions.x) / 16) + 100 / 16
	var wordC3 := ter_block_word(terrain_path(mapC3), 6, blockC3)
	var shiftC3 := 1 * 4
	var local_wordC3 := (wordC3 & ~(15 << shiftC3)) | (((((wordC3 >> shiftC3) & 15) + 1) & 15) << shiftC3)
	dC3.apply_materials(Terrain.Layer.TILES, {blockC3: local_wordC3})
	var coverageC3 := ter_layer_byte(terrain_path(mapC3), 3, sampleC3)
	check(mutate_ter(terrain_path(mapC3), {}, [{"layer": 3, "index": sampleC3, "value": (coverageC3 + 1) & 255}]), "case15d: the external TER changes a different coverage lane")
	var planC3 := SemanticMerge.preview(dC3)
	check(bool(planC3.get("ok", false)), "case15d: different lanes remain independent: " + String(planC3.get("error", "")))
	check(int(planC3.get("tileLocalOnly", 0)) == 1 and int(planC3.get("weightExternalOnly", 0)) == 1, "case15d: both independent units are counted")

	# --- Case 15e: both sides choosing the same texture is safe agreement
	var caseC4 := open_case(scratch, "merge-cross-converged-tile", brave)
	if caseC4.is_empty():
		quit(1)
		return
	var dC4: Object = caseC4["document"]
	var mapC4: String = caseC4["map"]
	var sampleC4 := sample_index(100, 100, dC4.package.terrain.dimensions)
	var blockC4: int = (100 / 16) * (int(dC4.package.terrain.dimensions.x) / 16) + 100 / 16
	var wordC4 := ter_block_word(terrain_path(mapC4), 6, blockC4)
	var shiftC4 := 2 * 4
	var agreedWordC4 := (wordC4 & ~(15 << shiftC4)) | (((((wordC4 >> shiftC4) & 15) + 1) & 15) << shiftC4)
	dC4.apply_materials(Terrain.Layer.TILES, {blockC4: agreedWordC4})
	var coverageC4 := ter_layer_byte(terrain_path(mapC4), 2, sampleC4)
	check(mutate_ter(terrain_path(mapC4), {}, [{"layer": 2, "index": sampleC4, "value": (coverageC4 + 1) & 255}], {}, {"%d:%d" % [blockC4, 6]: agreedWordC4}), "case15e: both sides write the same texture and the external side changes coverage")
	var planC4 := SemanticMerge.preview(dC4)
	check(bool(planC4.get("ok", false)), "case15e: an agreed texture plus external coverage is safe: " + String(planC4.get("error", "")))
	check(int(planC4.get("tileConverged", 0)) >= 1, "case15e: the agreed texture is a convergence")

	# --- Case 16: the merged heights respect the native authoring range -------
	var case16 := open_case(scratch, "merge-bounds", brave)
	if case16.is_empty():
		quit(1)
		return
	var d16: Object = case16["document"]
	var map16: String = case16["map"]
	var m16_ter := terrain_path(map16)
	var field16: PackedFloat32Array = d16.package.terrain.heights.duplicate()
	check(mutate_ter(m16_ter, {b: 3200.0}, []), "case16: the external package writes a value at the native limit")
	var plan16 := SemanticMerge.preview(d16)
	check(bool(plan16.get("ok", false)) and int(plan16.get("externalOnly", 0)) == 1, "case16: the limit value is accepted: " + String(plan16.get("error", "")))
	var commit16 := SemanticMerge.commit(d16, plan16)
	check(bool(commit16.get("ok", false)), "case16: the limit value commits: " + String(commit16.get("error", "")))
	check(d16.package.terrain.heights[b] == f32(3200.0), "case16: the limit value is preserved exactly")
	check(mutate_ter(m16_ter, {c: 3200.5}, []), "case16: a value above the native limit exists externally")
	var plan16b := SemanticMerge.preview(d16)
	check(bool(plan16b.get("ok", false)), "case16: preview reads the above-limit change")
	var refused16b := SemanticMerge.commit(d16, plan16b)
	check(not bool(refused16b.get("ok", false)), "case16: a value above the native authoring range is refused")
	check(String(refused16b.get("error", "")).contains("authoring range"), "case16: the refusal names the native range: " + String(refused16b.get("error", "")))
	check(d16.package.terrain.heights[c] == field16[c], "case16: the refused value never reaches the document")
	var quantized := 1234.567
	check(mutate_ter(m16_ter, {c: quantized}, []), "case16: an off-grid native height exists externally")
	var plan16c := SemanticMerge.preview(d16)
	var commit16c := SemanticMerge.commit(d16, plan16c)
	check(bool(commit16c.get("ok", false)), "case16: the off-grid native value merges: " + String(commit16c.get("error", "")))
	check(d16.package.terrain.heights[c] == f32(quantized), "case16: native float32 precision is preserved without snapping")
	var writer16 := Snapshots.new()
	var export16 := scratch.path_join("merge-bounds-export-" + writer16.nonce().left(8))
	check(writer16.export_native(d16, export16), "case16: the bounded document exports natively: " + writer16.error)
	var reimport16 := Document.new()
	check(reimport16.open(export16.path_join(String(case16["stem"]) + ".bzn")), "case16: the export re-imports: " + reimport16.error)
	check(reimport16.package.terrain.heights[b] == f32(3200.0) and reimport16.package.terrain.heights[c] == f32(quantized), "case16: both boundary values survive export/reimport")

	# --- Case 17: the accepted merge survives project save and reopen ---------
	var case17 := open_case(scratch, "merge-project", brave)
	if case17.is_empty():
		quit(1)
		return
	var d17: Object = case17["document"]
	var map17: String = case17["map"]
	var field17: PackedFloat32Array = d17.package.terrain.heights.duplicate()
	d17.set_height(a, field17[a] + 5.0)
	check(patch_ter(map17, {b: field17[b] + 2.0}), "case17: an external height change exists")
	var plan17 := SemanticMerge.preview(d17)
	var commit17 := SemanticMerge.commit(d17, plan17)
	check(bool(commit17.get("ok", false)), "case17: the merge commits: " + String(commit17.get("error", "")))
	var writer17 := Snapshots.new()
	var project17 := scratch.path_join("merge-project-" + writer17.nonce().left(8) + ".bzmag")
	check(writer17.save_project(d17, project17), "case17: the merged document saves as a project: " + writer17.error)
	var reopened17 := Document.new()
	check(reopened17.open(project17), "case17: the merged project reopens: " + reopened17.error)
	check(reopened17.package.terrain.heights[b] == f32(field17[b] + 2.0), "case17: the accepted external height survives the project round-trip")
	check(reopened17.edits.has(a) and reopened17.edits[a] == f32(field17[a] + 5.0), "case17: the local edit over the adopted baseline survives")
	check(reopened17.package.check_sources(), "case17: the reopened project matches the disk identity")

	# --- Case 18: recovery captures the merged state, not the old baseline ----
	var case18 := open_case(scratch, "merge-recovery", brave)
	if case18.is_empty():
		quit(1)
		return
	var d18: Object = case18["document"]
	var map18: String = case18["map"]
	var field18: PackedFloat32Array = d18.package.terrain.heights.duplicate()
	d18.set_height(a, field18[a] + 5.0)
	check(patch_ter(map18, {b: field18[b] + 2.0}), "case18: a first external version exists")
	var plan18 := SemanticMerge.preview(d18)
	var commit18 := SemanticMerge.commit(d18, plan18)
	check(bool(commit18.get("ok", false)), "case18: the merge commits: " + String(commit18.get("error", "")))
	var merged18: PackedFloat32Array = d18.package.terrain.heights.duplicate()
	check(patch_ter(map18, {c: merged18[c] + 1.0}), "case18: a fresh external conflict exists after the merge")
	var writer18 := Snapshots.new()
	var recovery18 := scratch.path_join("recovery-" + writer18.nonce().left(8) + ".bzmag")
	check(writer18.save_recovery_snapshot(d18, recovery18, current_observed_files(d18.package)), "case18: a recovery snapshot captures the merged state: " + writer18.error)
	for name: String in d18.package.files:
		DirAccess.remove_absolute(String(d18.package.source_path).get_base_dir().path_join(name))
	var recovered18 := Document.new()
	check(recovered18.open(recovery18), "case18: the recovery reopens without its source folder: " + recovered18.error)
	check(recovered18.package.terrain.heights[b] == f32(field18[b] + 2.0), "case18: the merged external baseline survives recovery")
	check(recovered18.package.terrain.heights[a] == f32(field18[a] + 5.0), "case18: the local edit survives recovery")

	# --- Case 19: a preview is bound to the document that produced it ---------
	var case19 := open_case(scratch, "merge-document-a", brave)
	var case19b := open_case(scratch, "merge-document-b", brave)
	if case19.is_empty() or case19b.is_empty():
		quit(1)
		return
	var d19: Object = case19["document"]
	var d19b: Object = case19b["document"]
	var revision19b: int = int(d19b.edit_revision)
	var field19: PackedFloat32Array = d19.package.terrain.heights.duplicate()
	check(patch_ter(case19["map"], {b: field19[b] + 2.0}), "case19: the first copy's external package changed")
	check(patch_ter(case19b["map"], {b: field19[b] + 2.0}), "case19: the identical second copy changed identically")
	var plan19 := SemanticMerge.preview(d19)
	check(bool(plan19.get("ok", false)), "case19: the first document previews")
	var foreign19 := SemanticMerge.commit(d19b, plan19)
	check(not bool(foreign19.get("ok", false)), "case19: a plan from another document cannot authorize a merge")
	check(String(foreign19.get("error", "")).contains("another open document"), "case19: the refusal names the document binding: " + String(foreign19.get("error", "")))
	check(int(d19b.edit_revision) == revision19b, "case19: the other document has no new history")
	check(d19b.package.terrain.heights[b] == field19[b], "case19: the other document field is untouched")
	var own19 := SemanticMerge.commit(d19, plan19)
	check(bool(own19.get("ok", false)), "case19: the owning document still commits")
	check(int(own19.get("documentId", -1)) == int(d19.document_id), "case19: the result names the document that changed")

	# --- Case 20: repeated merges keep one baseline identity per generation ---
	var case20 := open_case(scratch, "merge-repeated", brave)
	if case20.is_empty():
		quit(1)
		return
	var d20: Object = case20["document"]
	var map20: String = case20["map"]
	var field20: PackedFloat32Array = d20.package.terrain.heights.duplicate()
	var start20: int = int(d20.edit_revision)
	d20.set_height(a, field20[a] + 5.0)
	check(patch_ter(map20, {b: field20[b] + 2.0}), "case20: the first external version exists")
	var first20 := SemanticMerge.commit(d20, SemanticMerge.preview(d20))
	check(bool(first20.get("ok", false)), "case20: the first merge commits: " + String(first20.get("error", "")))
	check(d20.package.check_sources(), "case20: the first accepted identity matches the disk")
	check(patch_ter(map20, {c: field20[c] + 3.0}), "case20: the second external version exists")
	var revision20_before: int = int(d20.edit_revision)
	var second20 := SemanticMerge.commit(d20, SemanticMerge.preview(d20))
	check(bool(second20.get("ok", false)), "case20: the second merge commits: " + String(second20.get("error", "")))
	check(d20.package.terrain.heights[a] == f32(field20[a] + 5.0) and d20.package.terrain.heights[b] == f32(field20[b] + 2.0), "case20: the first merged values survive the second merge")
	check(d20.package.terrain.heights[c] == f32(field20[c] + 3.0), "case20: the second external change is adopted")
	check(d20.package.check_sources(), "case20: the second accepted identity matches the disk")
	check(d20.edit_revision == revision20_before + 1, "case20: the second merge is one committed edit")
	d20.undo()
	check(d20.package.terrain.heights[c] == field20[c], "case20: undo retires only the second merge")
	check(d20.package.terrain.heights[b] == f32(field20[b] + 2.0), "case20: the first merge stays applied under undo of the second")
	d20.undo()
	check(d20.package.terrain.heights[b] == field20[b] and d20.edits.has(a), "case20: the second undo restores the pre-merge baseline and the local edit")
	d20.redo()
	d20.redo()
	check(d20.package.terrain.heights[b] == f32(field20[b] + 2.0) and d20.package.terrain.heights[c] == f32(field20[c] + 3.0), "case20: two redos restore both accepted generations")
	check(int(d20.edit_revision) > start20, "case20: the history remained bounded and ordered")

	# --- Case 21: the native RGB channel merges at sample precision -----------
	var colour_i1 := sample_index(60, 40, dims)
	var colour_i2 := sample_index(61, 40, dims)
	var case21 := open_case(scratch, "merge-colour", brave)
	if case21.is_empty():
		quit(1)
		return
	var d21: Object = case21["document"]
	var map21: String = case21["map"]
	var base_colour1: int = d21.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1)
	var external_colour1: int = (base_colour1 ^ 0x008000) & 0xffffff
	var local_colour2: int = 0x112233
	d21.apply_materials(Terrain.Layer.COLOR, {colour_i2: local_colour2})
	check(mutate_ter(terrain_path(map21), {}, [{"layer": 1, "index": colour_i1, "word": external_colour1}]), "case21: the external TER changes one colour sample")
	var plan21 := SemanticMerge.preview(d21)
	check(bool(plan21.get("ok", false)), "case21: a colour-only preview succeeds: " + String(plan21.get("error", "")))
	check(String(plan21.get("state", "")) == SemanticMerge.STATE_READY, "case21: a colour-only external change is READY, not up to date")
	check(int(plan21.get("colourExternalOnly", 0)) == 1, "case21: one external-only colour sample")
	check(int(plan21.get("colourLocalOnly", 0)) == 1, "case21: one local-only colour sample")
	check(int(plan21.get("colourConflictCount", 0)) == 0, "case21: disjoint colour changes do not conflict")
	var commit21 := SemanticMerge.commit(d21, plan21)
	check(bool(commit21.get("ok", false)), "case21: the colour merge commits: " + String(commit21.get("error", "")))
	check(d21.package.terrain.material_value(Terrain.Layer.COLOR, colour_i1) == external_colour1, "case21: the external colour is adopted")
	check(d21.package.terrain.material_value(Terrain.Layer.COLOR, colour_i2) == local_colour2, "case21: the local colour edit survives")
	check(d21.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1) == external_colour1, "case21: the accepted external colour becomes the base")
	check(not d21.package.terrain.color_edits.has(colour_i1) and d21.package.terrain.color_edits[colour_i2] == local_colour2, "case21: only the local-only colour is an edit over the new base")
	check(d21.package.check_sources(), "case21: the merged document matches the disk identity")
	d21.undo()
	check(d21.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1) == base_colour1, "case21: undo restores the pre-merge colour base")
	check(d21.package.terrain.material_value(Terrain.Layer.COLOR, colour_i2) == local_colour2, "case21: undo keeps the local colour edit")
	d21.redo()
	check(d21.package.terrain.material_value(Terrain.Layer.COLOR, colour_i1) == external_colour1, "case21: redo restores the accepted colour")
	var writer21 := Snapshots.new()
	var project21 := scratch.path_join("merge-colour-" + writer21.nonce().left(8) + ".bzmag")
	check(writer21.save_project(d21, project21), "case21: the colour merge saves as a project: " + writer21.error)
	var reopened21 := Document.new()
	check(reopened21.open(project21), "case21: the colour project reopens: " + reopened21.error)
	check(reopened21.package.terrain.material_value(Terrain.Layer.COLOR, colour_i1) == external_colour1, "case21: the accepted external colour survives save/reopen")
	check(reopened21.package.terrain.material_value(Terrain.Layer.COLOR, colour_i2) == local_colour2, "case21: the local colour edit survives save/reopen")
	check(reopened21.package.check_sources(), "case21: the reopened colour project matches the disk identity")

	# --- Case 22: conflicting colours need a colour decision key --------------
	var case22 := open_case(scratch, "merge-colour-conflict", brave)
	if case22.is_empty():
		quit(1)
		return
	var d22: Object = case22["document"]
	var map22: String = case22["map"]
	var base_colour22: int = d22.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1)
	var local_colour22: int = (base_colour22 ^ 0x010000) & 0xffffff
	var external_colour22: int = (base_colour22 ^ 0x020000) & 0xffffff
	d22.apply_materials(Terrain.Layer.COLOR, {colour_i1: local_colour22})
	check(mutate_ter(terrain_path(map22), {}, [{"layer": 1, "index": colour_i1, "word": external_colour22}]), "case22: the external colour conflicts on the same sample")
	var plan22 := SemanticMerge.preview(d22)
	check(bool(plan22.get("ok", false)), "case22: the conflicting colour preview succeeds")
	check(int(plan22.get("conflictCount", 0)) == 0 and int(plan22.get("colourConflictCount", 0)) == 1, "case22: the overlap is one colour conflict and no height conflict")
	check(String(plan22.get("state", "")) == SemanticMerge.STATE_CONFLICT, "case22: the plan is CONFLICT")
	var refused22 := SemanticMerge.commit(d22, plan22)
	check(not bool(refused22.get("ok", false)) and String(refused22.get("error", "")).contains("Colour"), "case22: an unresolved colour conflict refuses the commit")
	var int_key22 := SemanticMerge.commit(d22, plan22, {colour_i1: "local"})
	check(not bool(int_key22.get("ok", false)), "case22: an integer height key cannot decide a colour conflict")
	var bogus22 := SemanticMerge.commit(d22, plan22, {"c:%d" % colour_i2: "local"})
	check(not bool(bogus22.get("ok", false)), "case22: a decision for a non-conflict colour sample is refused")
	var local_choice22 := SemanticMerge.commit(d22, plan22, {"c:%d" % colour_i1: "local"})
	check(bool(local_choice22.get("ok", false)), "case22: a colour local decision commits: " + String(local_choice22.get("error", "")))
	check(d22.package.terrain.material_value(Terrain.Layer.COLOR, colour_i1) == local_colour22, "case22: the local colour choice is applied")
	check(d22.package.terrain.color_edits.get(colour_i1, -1) == local_colour22, "case22: the local choice becomes an edit over the external base")
	var case22b := open_case(scratch, "merge-colour-conflict-external", brave)
	if case22b.is_empty():
		quit(1)
		return
	var d22b: Object = case22b["document"]
	var map22b: String = case22b["map"]
	var base_colour22b: int = d22b.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1)
	var local_colour22b: int = (base_colour22b ^ 0x010000) & 0xffffff
	var external_colour22b: int = (base_colour22b ^ 0x020000) & 0xffffff
	d22b.apply_materials(Terrain.Layer.COLOR, {colour_i1: local_colour22b})
	check(mutate_ter(terrain_path(map22b), {}, [{"layer": 1, "index": colour_i1, "word": external_colour22b}]), "case22b: the external colour conflicts again")
	var plan22b := SemanticMerge.preview(d22b)
	var external_choice22 := SemanticMerge.commit(d22b, plan22b, {"c:%d" % colour_i1: "external"})
	check(bool(external_choice22.get("ok", false)), "case22b: a colour external decision commits")
	check(d22b.package.terrain.material_value(Terrain.Layer.COLOR, colour_i1) == external_colour22b, "case22b: the external colour choice is applied")
	check(not d22b.package.terrain.color_edits.has(colour_i1), "case22b: the external colour choice needs no edit")

	# --- Case 23: height and colour conflicts are decided independently -------
	var case23 := open_case(scratch, "merge-mixed-conflict", brave)
	if case23.is_empty():
		quit(1)
		return
	var d23: Object = case23["document"]
	var map23: String = case23["map"]
	var field23: PackedFloat32Array = d23.package.terrain.heights.duplicate()
	var base_colour23: int = d23.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1)
	var local_colour23: int = (base_colour23 ^ 0x010000) & 0xffffff
	d23.set_height(a, field23[a] + 5.0)
	d23.apply_materials(Terrain.Layer.COLOR, {colour_i1: local_colour23})
	check(mutate_ter(terrain_path(map23), {a: field23[a] + 7.0}, [{"layer": 1, "index": colour_i1, "word": (base_colour23 ^ 0x020000) & 0xffffff}]), "case23: height and colour both conflict")
	var plan23 := SemanticMerge.preview(d23)
	check(int(plan23.get("conflictCount", 0)) == 1 and int(plan23.get("colourConflictCount", 0)) == 1, "case23: one height and one colour conflict")
	var height_only23 := SemanticMerge.commit(d23, plan23, {a: "external"})
	check(not bool(height_only23.get("ok", false)) and String(height_only23.get("error", "")).contains("Colour"), "case23: the colour conflict still blocks a height-only decision")
	var combined23 := SemanticMerge.commit(d23, plan23, {a: "external", "c:%d" % colour_i1: "local"})
	check(bool(combined23.get("ok", false)), "case23: both decisions commit together: " + String(combined23.get("error", "")))
	check(d23.package.terrain.heights[a] == f32(field23[a] + 7.0), "case23: the height external decision applies")
	check(d23.package.terrain.material_value(Terrain.Layer.COLOR, colour_i1) == local_colour23, "case23: the colour local decision applies")

	# --- Case 24: procedural colour layers stay local and compose on export --
	var case24 := open_case(scratch, "merge-colour-layer", brave)
	if case24.is_empty():
		quit(1)
		return
	var d24: Object = case24["document"]
	var map24: String = case24["map"]
	var base_colour24: int = d24.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1)
	check(d24.add_color_layer() >= 0, "case24: a local colour layer exists")
	check(d24.color_dab(Vector2(60.0, 40.0), 6.0, 0xFF0000), "case24: the colour layer paints: " + d24.error)
	d24.clear_preview()
	check(not d24.has_preview(), "case24: the live colour preview is retired before merging")
	var layers_before24: Array = d24.color_layers.duplicate(true)
	check(mutate_ter(terrain_path(map24), {}, [{"layer": 1, "index": colour_i1, "word": (base_colour24 ^ 0x008000) & 0xffffff}]), "case24: the external TER changes a native colour")
	var plan24 := SemanticMerge.preview(d24)
	var commit24 := SemanticMerge.commit(d24, plan24)
	check(bool(commit24.get("ok", false)), "case24: the merge commits with a colour layer present: " + String(commit24.get("error", "")))
	check(d24.color_layers == layers_before24, "case24: the procedural colour layer stack is unchanged by the merge")
	var composed24 := ColorLayers.compose_all(d24.package.terrain, d24.color_layers, d24.package.terrain.color_edits)
	check(not composed24.is_empty(), "case24: the colour layer composes over the merged channel")
	var writer24 := Snapshots.new()
	var export24 := scratch.path_join("merge-colour-export-" + writer24.nonce().left(8))
	check(writer24.export_native(d24, export24), "case24: the merged document exports natively: " + writer24.error)
	var reimport24 := Document.new()
	check(reimport24.open(export24.path_join(String(case24["stem"]) + ".bzn")), "case24: the export re-imports: " + reimport24.error)
	var painted24: int = int((composed24.keys() as Array)[0])
	check(reimport24.package.terrain.source_material_value(Terrain.Layer.COLOR, painted24) == int(composed24[painted24]), "case24: the exported painted sample composes the colour layer over the merged native colour")

	# --- Case 25: a direct committed RGB write after preview is revalidated ----
	# A committed material write does not advance edit_revision, so the exact
	# colour arrays are the only proof that the previewed subject is still current.
	var case25 := open_case(scratch, "merge-stale-colour", brave)
	if case25.is_empty():
		quit(1)
		return
	var d25: Object = case25["document"]
	var map25: String = case25["map"]
	var base_colour25: int = d25.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1)
	var local_colour25: int = (base_colour25 ^ 0x010000) & 0xffffff
	var external_colour25: int = (base_colour25 ^ 0x020000) & 0xffffff
	var newer_colour25: int = (base_colour25 ^ 0x030000) & 0xffffff
	d25.apply_materials(Terrain.Layer.COLOR, {colour_i1: local_colour25})
	check(mutate_ter(terrain_path(map25), {}, [{"layer": 1, "index": colour_i1, "word": external_colour25}]), "case25: the colour conflict exists at preview time")
	var plan25 := SemanticMerge.preview(d25)
	check(int(plan25.get("colourConflictCount", 0)) == 1, "case25: one colour conflict at preview time")
	var revision25: int = int(d25.edit_revision)
	d25.apply_materials(Terrain.Layer.COLOR, {colour_i1: newer_colour25})
	check(int(d25.edit_revision) == revision25, "case25: the direct committed RGB write does not advance the edit generation")
	var stale25 := SemanticMerge.commit(d25, plan25, {"c:%d" % colour_i1: "external"})
	check(not bool(stale25.get("ok", false)), "case25: a stale committed colour is refused even at the same revision")
	check(String(stale25.get("error", "")).to_lower().contains("colour channel changed"), "case25: the refusal names the changed colour channel")
	check(d25.package.terrain.material_value(Terrain.Layer.COLOR, colour_i1) == newer_colour25, "case25: the refused commit leaves the newer colour intact")

	# --- Case 26: decision keys are strict canonical sample identities ---------
	var case26 := open_case(scratch, "merge-decision-grammar", brave)
	if case26.is_empty():
		quit(1)
		return
	var d26: Object = case26["document"]
	var map26: String = case26["map"]
	var dims26: Vector2i = d26.package.terrain.dimensions
	var field26: PackedFloat32Array = d26.package.terrain.heights.duplicate()
	var base_colour26: int = d26.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_i1)
	d26.set_height(a, field26[a] + 5.0)
	d26.apply_materials(Terrain.Layer.COLOR, {colour_i1: (base_colour26 ^ 0x010000) & 0xffffff})
	check(mutate_ter(terrain_path(map26), {a: field26[a] + 7.0}, [{"layer": 1, "index": colour_i1, "word": (base_colour26 ^ 0x020000) & 0xffffff}]), "case26: one height and one colour conflict exist")
	var plan26 := SemanticMerge.preview(d26)
	check(int(plan26.get("conflictCount", 0)) == 1 and int(plan26.get("colourConflictCount", 0)) == 1, "case26: the fixture has one conflict per category")
	var revision26: int = int(d26.edit_revision)
	var field_before26: PackedFloat32Array = d26.package.terrain.heights.duplicate()
	var colours_before26: Dictionary = d26.package.terrain.color_edits.duplicate()
	var valid_height26 := str(a)
	var valid_colour26 := "c:%d" % colour_i1
	for bad_key: String in ["%dabc" % a, "+%d" % a, " %d" % a, "%d.0" % a, "0%d" % a, "0x%x" % a, "-1", "", "c:", "c:abc", "c:-1", "c:0%d" % colour_i1, "C:%d" % colour_i1]:
		var refused26 := SemanticMerge.commit(d26, plan26, {bad_key: "local", valid_height26: "local", valid_colour26: "local"})
		check(not bool(refused26.get("ok", false)), "case26: decision key '%s' is refused" % bad_key)
	var float_key26 := SemanticMerge.commit(d26, plan26, {float(a): "local", valid_height26: "local", valid_colour26: "local"})
	check(not bool(float_key26.get("ok", false)) and String(float_key26.get("error", "")).contains("unsupported type"), "case26: a float key is refused as an unsupported type")
	var bool_key26 := SemanticMerge.commit(d26, plan26, {true: "local", valid_height26: "local", valid_colour26: "local"})
	check(not bool(bool_key26.get("ok", false)), "case26: a boolean key is refused")
	var negative26 := SemanticMerge.commit(d26, plan26, {-1: "local", valid_height26: "local", valid_colour26: "local"})
	check(not bool(negative26.get("ok", false)) and String(negative26.get("error", "")).contains("outside the terrain grid"), "case26: a negative index is refused")
	var out_of_range26 := SemanticMerge.commit(d26, plan26, {int(dims26.x * dims26.y): "local", valid_height26: "local", valid_colour26: "local"})
	check(not bool(out_of_range26.get("ok", false)), "case26: an out-of-range sample is refused")
	var duplicate26 := SemanticMerge.commit(d26, plan26, {a: "local", str(a): "external", valid_colour26: "local"})
	check(not bool(duplicate26.get("ok", false)) and String(duplicate26.get("error", "")).contains("more than once"), "case26: contradictory integer/string aliases are refused")
	var wrong_category26 := SemanticMerge.commit(d26, plan26, {colour_i1: "external", valid_height26: "local", valid_colour26: "local"})
	check(not bool(wrong_category26.get("ok", false)) and String(wrong_category26.get("error", "")).contains("not a height conflict"), "case26: a height key cannot decide a colour conflict")
	var wrong_side26 := SemanticMerge.commit(d26, plan26, {valid_height26: "mine", valid_colour26: "local"})
	check(not bool(wrong_side26.get("ok", false)) and String(wrong_side26.get("error", "")).contains("local or external"), "case26: an unknown decision side is refused")
	check(int(d26.edit_revision) == revision26, "case26: every rejected grammar leaves the edit generation unchanged")
	check(d26.package.terrain.heights == field_before26, "case26: every rejected grammar leaves the height field unchanged")
	check(d26.package.terrain.color_edits == colours_before26, "case26: every rejected grammar leaves the colour field unchanged")
	var alias26 := SemanticMerge.commit(d26, plan26, {valid_height26: "local", valid_colour26: "external"})
	check(bool(alias26.get("ok", false)), "case26: the canonical decimal string alias is accepted: " + String(alias26.get("error", "")))
	check(d26.package.terrain.heights[a] == f32(field26[a] + 5.0), "case26: the string-alias height decision applies")
	check(d26.package.terrain.material_value(Terrain.Layer.COLOR, colour_i1) == ((base_colour26 ^ 0x020000) & 0xffffff), "case26: the colour decision applies")

	# --- Case 27: an equivalent external representation is identity-only -------
	# The external file expands one block's uniform colour into full 256-sample
	# storage without changing a single decoded value. That is a real file change,
	# but never a silent adoption: it needs an explicit identity-only acceptance.
	var case27 := open_case(scratch, "merge-identity-only", brave)
	if case27.is_empty():
		quit(1)
		return
	var d27: Object = case27["document"]
	var map27: String = case27["map"]
	var field27: PackedFloat32Array = d27.package.terrain.heights.duplicate()
	var identity_before27 := String(d27.package.files[d27.package.terrain_name])
	d27.set_height(a, field27[a] + 2.0)
	check(mutate_ter(terrain_path(map27), {}, [], {"0:1": true}), "case27: the external TER expands one block into a value-identical encoding")
	var identity_external27 := String(FileAccess.get_sha256(terrain_path(map27)))
	check(identity_external27 != identity_before27, "case27: the external native file identity differs")
	var plan27 := SemanticMerge.preview(d27)
	check(bool(plan27.get("ok", false)), "case27: the equivalent representation previews: " + String(plan27.get("error", "")))
	check(String(plan27.get("state", "")) == SemanticMerge.STATE_IDENTITY_ONLY, "case27: the plan is IDENTITY_ONLY, not UP_TO_DATE")
	check(bool(plan27.get("identityOnly", false)), "case27: the identity-only fact is explicit")
	check(int(plan27.get("externalOnly", 0)) == 0 and int(plan27.get("colourExternalOnly", 0)) == 0, "case27: no decoded height or colour value changed")
	check(int(plan27.get("localOnly", 0)) == 1, "case27: the independent local edit is still part of the plan")
	check(not d27.package.check_sources(), "case27: the external identity is unresolved before acceptance")
	var silent27 := SemanticMerge.commit(d27, plan27)
	check(not bool(silent27.get("ok", false)) and String(silent27.get("error", "")).contains("confirm"), "case27: the identity is never adopted without an explicit acknowledgement")
	var accepted27 := SemanticMerge.commit(d27, plan27, {}, true)
	check(bool(accepted27.get("ok", false)), "case27: an explicit identity-only acceptance commits: " + String(accepted27.get("error", "")))
	check(bool(accepted27.get("identityOnly", false)), "case27: the commit reports the identity-only state")
	check(d27.package.check_sources(), "case27: the accepted document matches the exact external identity")
	check(String(d27.package.files[d27.package.terrain_name]) == identity_external27, "case27: the external member identity is adopted exactly")
	check(d27.package.terrain.heights[a] == f32(field27[a] + 2.0), "case27: the local edit survives the identity-only adoption")
	check(d27.edits.has(a), "case27: the local edit stays recorded over the new base")
	d27.undo()
	check(not d27.package.check_sources(), "case27: undo restores the previous identity and re-arms the difference")
	check(d27.package.terrain.heights[a] == f32(field27[a] + 2.0), "case27: undo keeps the local edit over the restored base")
	d27.redo()
	check(d27.package.check_sources(), "case27: redo restores the accepted external identity")
	var writer27 := Snapshots.new()
	var project27 := scratch.path_join("merge-identity-" + writer27.nonce().left(8) + ".bzmag")
	check(writer27.save_project(d27, project27), "case27: the identity-only document saves as a project: " + writer27.error)
	var reopened27 := Document.new()
	check(reopened27.open(project27), "case27: the project reopens: " + reopened27.error)
	check(reopened27.package.terrain.heights[a] == f32(field27[a] + 2.0), "case27: the identity-only save/reopen keeps the local edit")
	check(reopened27.package.check_sources(), "case27: the reopened project matches the external identity")
	var export27 := scratch.path_join("merge-identity-export-" + writer27.nonce().left(8))
	check(writer27.export_native(d27, export27), "case27: the identity-only document exports natively: " + writer27.error)
	var reimport27 := Document.new()
	check(reimport27.open(export27.path_join(String(case27["stem"]) + ".bzn")), "case27: the native export re-imports: " + reimport27.error)
	check(reimport27.package.terrain.heights[a] == f32(field27[a] + 2.0), "case27: the native re-import keeps the local edit")

	# --- Case 28: conflicts group by contiguous native 16x16 block regions ----
	var case28 := open_case(scratch, "merge-regions", brave)
	if case28.is_empty():
		quit(1)
		return
	var d28: Object = case28["document"]
	var map28: String = case28["map"]
	var dims28: Vector2i = d28.package.terrain.dimensions
	var columns28 := dims28.x / 16
	var field28: PackedFloat32Array = d28.package.terrain.heights.duplicate()
	var region_a1 := sample_index(1, 1, dims28)
	var region_a2 := sample_index(20, 1, dims28)
	var region_b := sample_index(33, 33, dims28)
	var region_c := sample_index(3, 3, dims28)
	var block_a1 := (1 / 16) * columns28 + 1 / 16
	var block_a2 := (1 / 16) * columns28 + 20 / 16
	var block_b := (33 / 16) * columns28 + 33 / 16
	check(block_a1 + 1 == block_a2, "case28: the two adjacent blocks form one horizontal region")
	d28.set_height(region_a1, field28[region_a1] + 5.0)
	d28.set_height(region_a2, field28[region_a2] + 5.0)
	d28.set_height(region_b, field28[region_b] + 5.0)
	var base_colour28: int = d28.package.terrain.source_material_value(Terrain.Layer.COLOR, region_c)
	d28.apply_materials(Terrain.Layer.COLOR, {region_c: (base_colour28 ^ 0x010000) & 0xffffff})
	check(mutate_ter(terrain_path(map28), {region_a1: field28[region_a1] + 7.0, region_a2: field28[region_a2] + 7.0, region_b: field28[region_b] + 7.0}, [{"layer": 1, "index": region_c, "word": (base_colour28 ^ 0x020000) & 0xffffff}]), "case28: three height conflicts and one colour conflict exist")
	var plan28 := SemanticMerge.preview(d28)
	check(bool(plan28.get("ok", false)), "case28: the region preview succeeds: " + String(plan28.get("error", "")))
	check(int(plan28.get("conflictCount", 0)) == 3 and int(plan28.get("colourConflictCount", 0)) == 1, "case28: the fixture has three height and one colour conflict")
	check(int(plan28.get("heightRegionCount", 0)) == 2, "case28: the height conflicts form two regions")
	check(int(plan28.get("colourRegionCount", 0)) == 1, "case28: the colour conflict forms one region")
	var height_regions28: Array = plan28.get("heightRegions", [])
	var colour_regions28: Array = plan28.get("colourRegions", [])
	check(height_regions28.size() == 2, "case28: two height region records")
	check((height_regions28[0] as Dictionary).get("blocks", []) == [block_a1, block_a2], "case28: the adjacent blocks are one region with sorted membership")
	check(int((height_regions28[0] as Dictionary).get("conflicts", 0)) == 2, "case28: the first region holds the two adjacent conflicts")
	check((height_regions28[1] as Dictionary).get("blocks", []) == [block_b], "case28: the isolated block is its own region")
	check(int((height_regions28[1] as Dictionary).get("conflicts", 0)) == 1, "case28: the isolated region holds one conflict")
	check(colour_regions28.size() == 1 and (colour_regions28[0] as Dictionary).get("blocks", []) == [(3 / 16) * columns28 + 3 / 16], "case28: the colour conflict is its own single-block region")
	var assignment28: PackedInt32Array = plan28.get("heightConflictRegion", PackedInt32Array())
	check(assignment28.size() == 3, "case28: the region mapping is parallel to the conflict list")
	check(assignment28[0] == 0 and assignment28[1] == 0 and assignment28[2] == 1, "case28: the mapping assigns both adjacent samples to the first region")
	var colour_assignment28: PackedInt32Array = plan28.get("colourConflictRegion", PackedInt32Array())
	check(colour_assignment28.size() == 1 and colour_assignment28[0] == 0, "case28: the colour mapping assigns the single sample to region zero")
	var plan28b := SemanticMerge.preview(d28)
	var height_regions28b: Array = plan28b.get("heightRegions", [])
	check(height_regions28b.size() == 2 \
		and (height_regions28b[0] as Dictionary).get("blocks", []) == [block_a1, block_a2] \
		and (height_regions28b[1] as Dictionary).get("blocks", []) == [block_b] \
		and plan28b.get("heightConflictRegion") == plan28.get("heightConflictRegion"), "case28: a repeated preview produces the same deterministic regions and mapping")

	# --- Case 29: independent texture-index lanes merge as native units -------
	# A block stores four four-bit texture ids. Local edits lane 0, the external
	# editor edits lane 1 of the same block: both survive because each nibble is a
	# separate native authoring unit, while the opaque drawn word is untouched.
	var case29 := open_case(scratch, "merge-tile-lanes", brave)
	if case29.is_empty():
		quit(1)
		return
	var d29: Object = case29["document"]
	var map29: String = case29["map"]
	var ter29 := terrain_path(map29)
	var columns29 := int(d29.package.terrain.dimensions.x) / 16
	var block29 := (5 / 16) * columns29 + 5 / 16
	var base_word29: int = d29.package.terrain.tile_word(block29)
	var drawn_before29: int = d29.package.terrain.drawn_word(block29)
	var local_word29 := (base_word29 & ~15) | (((base_word29 & 15) + 1) & 15)
	d29.apply_materials(Terrain.Layer.TILES, {block29: local_word29})
	check(d29.package.terrain.tile_word(block29) == local_word29, "case29: the local lane-0 tile edit is committed")
	var external_word29 := (base_word29 & ~0xf0) | ((((base_word29 >> 4) & 15) + 2) & 15) << 4
	check(mutate_ter(ter29, {}, [], {}, {"%d:6" % block29: external_word29}), "case29: the external TER changes lane 1 of the same block")
	var plan29 := SemanticMerge.preview(d29)
	check(bool(plan29.get("ok", false)), "case29: independent tile lanes merge: " + String(plan29.get("error", "")))
	check(String(plan29.get("state", "")) == SemanticMerge.STATE_READY, "case29: the tile-lane plan is READY")
	check(int(plan29.get("tileLocalOnly", 0)) == 1 and int(plan29.get("tileExternalOnly", 0)) == 1, "case29: one local and one external tile lane")
	check(int(plan29.get("tileConflictCount", 0)) == 0, "case29: separate lanes of one block are not a conflict")
	var commit29 := SemanticMerge.commit(d29, plan29)
	check(bool(commit29.get("ok", false)), "case29: the tile-lane merge commits: " + String(commit29.get("error", "")))
	var merged_word29: int = d29.package.terrain.material_value(Terrain.Layer.TILES, block29)
	check((merged_word29 & 15) == (local_word29 & 15), "case29: the local lane-0 id survives")
	check(((merged_word29 >> 4) & 15) == ((external_word29 >> 4) & 15), "case29: the external lane-1 id is adopted")
	check(d29.package.terrain.drawn_word(block29) == drawn_before29, "case29: the opaque drawn word is preserved exactly")
	d29.undo()
	check(d29.package.terrain.tile_word(block29) == local_word29, "case29: undo restores the local lane and the old baseline")
	d29.redo()
	check(d29.package.terrain.material_value(Terrain.Layer.TILES, block29) == merged_word29, "case29: redo restores the merged tile word")
	var export29 := scratch.path_join("merge-tile-lanes-export")
	var writer29 := Snapshots.new()
	check(writer29.export_native(d29, export29), "case29: the merged tile word exports natively: " + writer29.error)
	var reimport29 := Document.new()
	check(reimport29.open(export29.path_join(String(case29["stem"]) + ".bzn")), "case29: the native export re-imports: " + reimport29.error)
	check(reimport29.package.terrain.material_value(Terrain.Layer.TILES, block29) == merged_word29, "case29: the exported re-import keeps both merged tile lanes")
	check(reimport29.package.terrain.drawn_word(block29) == drawn_before29, "case29: the exported re-import keeps the drawn word")

	# --- Case 30: a conflicting tile lane needs an explicit decision ----------
	var case30 := open_case(scratch, "merge-tile-conflict", brave)
	if case30.is_empty():
		quit(1)
		return
	var d30: Object = case30["document"]
	var map30: String = case30["map"]
	var ter30 := terrain_path(map30)
	var columns30 := int(d30.package.terrain.dimensions.x) / 16
	var block30 := (33 / 16) * columns30 + 33 / 16
	var base_word30: int = d30.package.terrain.tile_word(block30)
	var local_word30 := (base_word30 & ~(15 << 8)) | ((((base_word30 >> 8) & 15) + 1) & 15) << 8
	d30.apply_materials(Terrain.Layer.TILES, {block30: local_word30})
	var external_word30 := (base_word30 & ~(15 << 8)) | ((((base_word30 >> 8) & 15) + 2) & 15) << 8
	check(mutate_ter(ter30, {}, [], {}, {"%d:6" % block30: external_word30}), "case30: the external TER changes the same lane differently")
	var plan30 := SemanticMerge.preview(d30)
	check(bool(plan30.get("ok", false)), "case30: the tile conflict preview succeeds: " + String(plan30.get("error", "")))
	check(int(plan30.get("tileConflictCount", 0)) == 1, "case30: one tile-lane conflict")
	var tile_key30 := "t2:%d" % block30
	check((plan30.get("tileConflicts", []) as Array).has(tile_key30), "case30: the conflict key is the exact lane and block identity")
	var missing30 := SemanticMerge.commit(d30, plan30)
	check(not bool(missing30.get("ok", false)), "case30: a tile conflict without a decision does not commit")
	check(String(missing30.get("error", "")).contains(tile_key30), "case30: the refusal names the undecided tile conflict")
	var wrong30 := SemanticMerge.commit(d30, plan30, {"t0:%d" % block30: "local"})
	check(not bool(wrong30.get("ok", false)), "case30: a decision for a non-conflicting lane is refused")
	var decided30 := SemanticMerge.commit(d30, plan30, {tile_key30: "external"})
	check(bool(decided30.get("ok", false)), "case30: an explicit external tile decision commits: " + String(decided30.get("error", "")))
	check(((d30.package.terrain.material_value(Terrain.Layer.TILES, block30) >> 8) & 15) == ((external_word30 >> 8) & 15), "case30: the external tile id is adopted")

	# --- Case 31: coverage authoring, conflict decision and native round-trip -
	var case31 := open_case(scratch, "merge-coverage", brave)
	if case31.is_empty():
		quit(1)
		return
	var d31: Object = case31["document"]
	var map31: String = case31["map"]
	var ter31 := terrain_path(map31)
	var i31a := sample_index(4, 4, dims)
	var i31b := sample_index(5, 4, dims)
	var base31a := ter_layer_byte(ter31, 2, i31a)
	var base31b := ter_layer_byte(ter31, 2, i31b)
	var local31 := (base31a + 10) & 255
	d31.apply_materials(2, {i31a: local31})
	check(d31.package.terrain.material_value(2, i31a) == local31, "case31: the local coverage edit is committed")
	var external31a := (base31a + 20) & 255
	var external31b := (base31b + 30) & 255
	check(mutate_ter(ter31, {}, [{"layer": 2, "index": i31a, "value": external31a}, {"layer": 2, "index": i31b, "value": external31b}]), "case31: the external TER changes two coverage samples")
	var plan31 := SemanticMerge.preview(d31)
	check(bool(plan31.get("ok", false)), "case31: the coverage conflict preview succeeds: " + String(plan31.get("error", "")))
	check(int(plan31.get("weightConflictCount", 0)) == 1, "case31: one coverage conflict")
	check(int(plan31.get("weightExternalOnly", 0)) == 1, "case31: one independent external coverage sample")
	var coverage_key31 := "a1:%d" % i31a
	check((plan31.get("weightConflicts", []) as Array).has(coverage_key31), "case31: the coverage key is the exact lane and sample identity")
	var missing31 := SemanticMerge.commit(d31, plan31)
	check(not bool(missing31.get("ok", false)), "case31: a coverage conflict without a decision does not commit")
	var commit31 := SemanticMerge.commit(d31, plan31, {coverage_key31: "local"})
	check(bool(commit31.get("ok", false)), "case31: the mixed coverage merge commits: " + String(commit31.get("error", "")))
	check(d31.package.terrain.material_value(2, i31a) == local31, "case31: the local coverage choice survives")
	check(d31.package.terrain.material_value(2, i31b) == external31b, "case31: the independent external coverage is adopted")
	var maps31: Dictionary = d31.package.terrain.material_maps()
	var weights31: Image = maps31["weights"]
	check(int(round(weights31.get_pixel(i31a % dims.x, i31a / dims.x).r * 255.0)) == local31, "case31: the composed weight image carries the local coverage")
	check(int(round(weights31.get_pixel(i31b % dims.x, i31b / dims.x).r * 255.0)) == external31b, "case31: the composed weight image carries the external coverage")
	d31.undo()
	check(d31.package.terrain.material_value(2, i31a) == local31, "case31: undo keeps the local coverage edit")
	check(int(d31.package.terrain.committed_material_value(2, i31b)) == base31b, "case31: undo restores the original coverage baseline")
	d31.redo()
	check(d31.package.terrain.material_value(2, i31b) == external31b, "case31: redo restores the accepted external coverage")
	var project31 := scratch.path_join("merge-coverage.bzmag")
	check(writer29.save_project(d31, project31), "case31: the merged coverage state saves as a project: " + writer29.error)
	var reopened31 := Document.new()
	check(reopened31.open(project31), "case31: the project reopens: " + reopened31.error)
	check(reopened31.package.terrain.material_value(2, i31a) == local31, "case31: the local coverage survives save/reopen")
	check(reopened31.package.terrain.material_value(2, i31b) == external31b, "case31: the accepted external coverage survives save/reopen")
	var export31 := scratch.path_join("merge-coverage-export")
	check(writer29.export_native(d31, export31), "case31: the merged coverage exports natively: " + writer29.error)
	var reimport31 := Document.new()
	check(reimport31.open(export31.path_join(String(case31["stem"]) + ".bzn")), "case31: the coverage export re-imports: " + reimport31.error)
	check(reimport31.package.terrain.material_value(2, i31a) == local31, "case31: the exported re-import keeps the local coverage")
	check(reimport31.package.terrain.material_value(2, i31b) == external31b, "case31: the exported re-import keeps the external coverage")

	# --- Case 32: a uniform coverage block stays uniform-compressed -----------
	var case32 := open_case(scratch, "merge-coverage-uniform", brave)
	if case32.is_empty():
		quit(1)
		return
	var d32: Object = case32["document"]
	var map32: String = case32["map"]
	var terrain32: Object = d32.package.terrain
	var block32 := (7 / 16) * int(terrain32.dimensions.x / 16) + 7 / 16
	var origin32: Vector2i = terrain32.block_origin(block32)
	var uniform32 := {}
	for z in 16:
		for x in 16:
			uniform32[(origin32.y + z) * terrain32.dimensions.x + origin32.x + x] = 87
	d32.apply_materials(3, uniform32)
	var encoded32: PackedByteArray = terrain32.encode({})
	check(not encoded32.is_empty(), "case32: the uniform coverage edit encodes")
	var decoded32 := Terrain.new()
	check(decoded32.decode(encoded32), "case32: the encoded coverage TER decodes: " + decoded32.error)
	var uniform_ok := true
	for z in 16:
		for x in 16:
			var sample := (origin32.y + z) * decoded32.dimensions.x + origin32.x + x
			if decoded32.committed_material_value(3, sample) != 87:
				uniform_ok = false
	check(uniform_ok, "case32: every sample of the uniform coverage block decodes to the authored value")
	check((int(decoded32.original[decoded32.block_offsets[block32]]) & (1 << 3)) == 0, "case32: the uniform block clears the coverage layer flag")
	var color_count_before := decoded32.color_edits.size()
	decoded32.set_material(5, 0, 7)
	decoded32.set_material(7, block32, 0x0101)
	check(decoded32.color_edits.size() == color_count_before and decoded32.tile_edits.is_empty(), "case32: an unsupported opaque layer write cannot alias the colour or tile map")
	check(decoded32.source_material_value(5, 0) >= 0, "case32: the point-flag lane is readable through the material accessor")

	# --- Case 33: the production coverage stroke owns history and invalidation -
	var case33 := open_case(scratch, "merge-weight-stroke", brave)
	if case33.is_empty():
		quit(1)
		return
	var d33: Object = case33["document"]
	var stroke_index33 := sample_index(10, 10, dims)
	var before33: int = d33.package.terrain.material_value(2, stroke_index33)
	var seen33 := {"layers": []}
	d33.materials_changed.connect(func(_region: Rect2i, layer: int) -> void: (seen33["layers"] as Array).append(layer))
	check(d33.begin_stroke(2), "case33: a coverage stroke starts")
	d33.dab_material(Vector2(float(stroke_index33 % dims.x), float(stroke_index33 / dims.x)), 8.0, 200, Document.BrushShape.CIRCLE, 1.0, 1, false)
	d33.end_stroke()
	check(d33.package.terrain.material_value(2, stroke_index33) == 200, "case33: the center sample reaches the requested coverage")
	check(d33.package.terrain.weight_edits[2].has(stroke_index33), "case33: the stroke commits a native coverage edit")
	check((seen33["layers"] as Array).has(2), "case33: materials_changed names the edited coverage layer")
	d33.undo()
	check(d33.package.terrain.material_value(2, stroke_index33) == before33, "case33: undo restores the pre-stroke coverage")
	d33.redo()
	check(d33.package.terrain.material_value(2, stroke_index33) == 200, "case33: redo restores the coverage stroke")

	# --- Case 34: recovery captures committed coverage edits -------------------
	var case34 := open_case(scratch, "merge-weight-recovery", brave)
	if case34.is_empty():
		quit(1)
		return
	var d34: Object = case34["document"]
	var recovery_index34 := sample_index(12, 12, dims)
	var recovery_value34 := 61
	d34.apply_materials(2, {recovery_index34: recovery_value34})
	check(d34.package.terrain.material_value(2, recovery_index34) == recovery_value34, "case34: the coverage edit is committed")
	check(mutate_ter(terrain_path(case34["map"]), {}, [{"layer": 2, "index": sample_index(20, 20, dims), "value": 99}]), "case34: the source folder changes externally")
	var writer34 := Snapshots.new()
	var recovery34 := scratch.path_join("recovery-" + writer34.nonce().left(8) + ".bzmag")
	check(writer34.save_recovery_snapshot(d34, recovery34, current_observed_files(d34.package)), "case34: a recovery snapshot captures the coverage edit: " + writer34.error)
	for name: String in d34.package.files:
		DirAccess.remove_absolute(String(d34.package.source_path).get_base_dir().path_join(name))
	var recovered34 := Document.new()
	check(recovered34.open(recovery34), "case34: the recovery reopens without its source folder: " + recovered34.error)
	check(recovered34.package.terrain.material_value(2, recovery_index34) == recovery_value34, "case34: the committed coverage edit survives recovery")

	# --- Case 35: material conflicts form deterministic native-block regions ---
	var case35 := open_case(scratch, "merge-material-regions", brave)
	if case35.is_empty():
		quit(1)
		return
	var d35: Object = case35["document"]
	var map35: String = case35["map"]
	var ter35 := terrain_path(map35)
	var columns35 := int(d35.package.terrain.dimensions.x) / 16
	var isolated35 := 2 * columns35 + 2
	var adjacent35a := 5 * columns35 + 5
	var adjacent35b := adjacent35a + 1
	var base35_isolated: int = d35.package.terrain.tile_word(isolated35)
	var base35_a: int = d35.package.terrain.tile_word(adjacent35a)
	var base35_b: int = d35.package.terrain.tile_word(adjacent35b)
	d35.apply_materials(Terrain.Layer.TILES, {
		isolated35: (base35_isolated & ~15) | (((base35_isolated & 15) + 1) & 15),
		adjacent35a: (base35_a & ~15) | (((base35_a & 15) + 1) & 15),
		adjacent35b: (base35_b & ~15) | (((base35_b & 15) + 1) & 15),
	})
	check(mutate_ter(ter35, {}, [], {}, {
		"%d:6" % isolated35: (base35_isolated & ~15) | (((base35_isolated & 15) + 2) & 15),
		"%d:6" % adjacent35a: (base35_a & ~15) | (((base35_a & 15) + 2) & 15),
		"%d:6" % adjacent35b: (base35_b & ~15) | (((base35_b & 15) + 2) & 15),
	}), "case35: the external TER conflicts on three tile lanes")
	var coverage35_block := 9 * columns35 + 9
	var coverage35_sample := sample_index(9 * 16 + 4, 9 * 16 + 4, dims)
	var coverage35_local := (int(d35.package.terrain.material_value(2, coverage35_sample)) + 7) & 255
	d35.apply_materials(2, {coverage35_sample: coverage35_local})
	check(mutate_ter(ter35, {}, [{"layer": 2, "index": coverage35_sample, "value": (coverage35_local + 9) & 255}]),
		"case35: the external TER conflicts on one coverage sample")
	var plan35 := SemanticMerge.preview(d35)
	check(bool(plan35.get("ok", false)), "case35: the material-region preview succeeds: " + String(plan35.get("error", "")))
	check(int(plan35.get("tileConflictCount", 0)) == 3 and int(plan35.get("weightConflictCount", 0)) == 1,
		"case35: three tile-lane and one coverage conflict")
	check(int(plan35.get("tileRegionCount", 0)) == 2, "case35: adjacent tile conflict blocks form one region and the isolated block another")
	check(int(plan35.get("coverageRegionCount", 0)) == 1, "case35: the coverage conflict forms one native-block region")
	var tile_regions35: Array = plan35.get("tileRegions", [])
	check(tile_regions35.size() == 2 and Array((tile_regions35[1] as Dictionary).get("blocks", [])) == [adjacent35a, adjacent35b],
		"case35: region membership is the sorted adjacent native blocks")
	var tile_conflicts35: Array = plan35.get("tileConflicts", [])
	var tile_assignment35: PackedInt32Array = plan35.get("tileConflictRegion", PackedInt32Array())
	check(tile_assignment35.size() == tile_conflicts35.size(), "case35: every tile conflict carries a region assignment")
	var isolated_key35 := "t0:%d" % isolated35
	var adjacent_key35 := "t0:%d" % adjacent35b
	var isolated_at35 := tile_conflicts35.find(isolated_key35)
	var adjacent_at35 := tile_conflicts35.find(adjacent_key35)
	check(isolated_at35 >= 0 and adjacent_at35 >= 0 and int(tile_assignment35[isolated_at35]) == 0 \
		and int(tile_assignment35[adjacent_at35]) == 1,
		"case35: canonical tile keys map to their deterministic region ids")
	var coverage_assignment35: PackedInt32Array = plan35.get("coverageConflictRegion", PackedInt32Array())
	check(coverage_assignment35.size() == 1 and int(coverage_assignment35[0]) == 0,
		"case35: the canonical coverage key maps to its region")
	var again35 := SemanticMerge.preview(d35)
	check(again35.get("tileRegions") == plan35.get("tileRegions") \
		and again35.get("coverageRegions") == plan35.get("coverageRegions") \
		and again35.get("coverageConflictRegion") == coverage_assignment35,
		"case35: region identity and membership are deterministic across previews")
	check(coverage35_block >= 0 and coverage35_sample < int(d35.package.terrain.heights.size()),
		"case35: the coverage fixture lies inside the map")

	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
