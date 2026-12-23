extends RefCounted
## Non-destructive three-way merge of the native terrain height field, the
## committed RGB colour channel, the block texture-index lanes and the per-sample
## texture blending coverage.
##
## The three inputs are the documented native baseline (the package identity the
## document opened with), the committed local state and the external package
## that is on disk now. Each semantic unit follows the standard rule:
##   local == original    -> take external
##   external == original -> keep local
##   local == external    -> converge
##   otherwise            -> explicit conflict
##
## Merge units follow native authoring units, not raw bytes: the four texture
## index nibbles of a block are independent texture layers (the native
## SetTile(layer, id) writes one nibble), the coverage lanes are per-sample
## alpha bytes, and a uniform native block is semantically identical to its
## expanded form. The block's drawn-layer word (layer 7) and the point flag
## byte (layer 5) are still opaque native data, so a change there refuses the
## merge rather than guessing. The sculpt, shape, shader and procedural colour
## layers remain local deltas composed after the merge, so nothing is flattened.
## A preview never mutates the document or the source package; the commit
## revalidates the exact subject it previewed.

const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Document := preload("res://core/map_document.gd")
const PathCodec := preload("res://formats/bzn_paths.gd")
const BznText := preload("res://formats/bzn_text.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")

const STATE_UNSUPPORTED := "UNSUPPORTED"
const STATE_UP_TO_DATE := "UP_TO_DATE"
## The decoded height, colour, tile, coverage and protected material values are
## all equivalent but the external native bytes differ (a uniform block expanded
## into its full representation, for example). Applying is a safe identity-only
## adoption.
const STATE_IDENTITY_ONLY := "IDENTITY_ONLY"
const STATE_READY := "READY"
const STATE_CONFLICT := "CONFLICT"


static func _fresh_plan() -> Dictionary:
	return {
		"ok": false,
		"state": STATE_UNSUPPORTED,
		"identityOnly": false,
		"error": "",
		"samples": 0,
		"unchanged": 0,
		"localOnly": 0,
		"externalOnly": 0,
		"converged": 0,
		"conflicts": [],
		"conflictCount": 0,
		"colourSamples": 0,
		"colourUnchanged": 0,
		"colourLocalOnly": 0,
		"colourExternalOnly": 0,
		"colourConverged": 0,
		"colourConflicts": [],
		"colourConflictCount": 0,
		"baselineColors": PackedInt32Array(),
		"localColors": PackedInt32Array(),
		"externalColors": PackedInt32Array(),
		"mergedColors": PackedInt32Array(),
		"blockCount": 0,
		"tileUnchanged": 0,
		"tileLocalOnly": 0,
		"tileExternalOnly": 0,
		"tileConverged": 0,
		"tileConflicts": [],
		"tileConflictCount": 0,
		"tileBaseline": PackedInt32Array(),
		"tileLocal": PackedInt32Array(),
		"tileExternal": PackedInt32Array(),
		"tileMerged": PackedInt32Array(),
		"weightUnchanged": 0,
		"weightLocalOnly": 0,
		"weightExternalOnly": 0,
		"weightConverged": 0,
		"weightConflicts": [],
		"weightConflictCount": 0,
		"weightBaseline": [],
		"weightLocal": [],
		"weightExternal": [],
		"weightMerged": [],
		"baselineFiles": {},
		"externalFiles": {},
		"baselineIdentity": "",
		"externalIdentity": "",
		"documentId": -1,
		"localRevision": -1,
		"terrainName": "",
		"terrainDimensions": Vector2i.ZERO,
		"baselineHeights": PackedFloat32Array(),
		"localHeights": PackedFloat32Array(),
		"externalHeights": PackedFloat32Array(),
		"merged": PackedFloat32Array(),
		"externalBytes": PackedByteArray(),
		"externalOffsets": PackedInt32Array(),
		"heightRegions": [],
		"colourRegions": [],
		"tileRegions": [],
		"coverageRegions": [],
		"heightConflictRegion": PackedInt32Array(),
		"colourConflictRegion": PackedInt32Array(),
		"tileConflictRegion": PackedInt32Array(),
		"coverageConflictRegion": PackedInt32Array(),
		"heightRegionCount": 0,
		"colourRegionCount": 0,
		"tileRegionCount": 0,
		"coverageRegionCount": 0,
		"objectUnchanged": 0,
		"objectLocalOnly": 0,
		"objectExternalOnly": 0,
		"objectConverged": 0,
		"objectConflicts": [],
		"objectConflictCount": 0,
		"objectBaseline": {},
		"objectLocal": {},
		"objectExternal": {},
		"objectMerged": {},
		"objectLocalDeleted": {},
		"objectExternalDeleted": {},
		"objectMergedDeleted": {},
		"objectBaseIndex": {},
		"objectOdf": {},
		"objectLabelLocal": {},
		"objectOdfLocal": {},
		"objectAdditionTemplates": {},
		"objectFieldMerged": 0,
		"objectExternalFieldMerged": 0,
		"pathUnchanged": 0,
		"pathLocalOnly": 0,
		"pathExternalOnly": 0,
		"pathConverged": 0,
		"pathConflicts": [],
		"pathConflictCount": 0,
		"pathBaseline": {},
		"pathLocal": {},
		"pathExternal": {},
		"pathMerged": {},
		"pathBaseIndex": {},
		"pathNames": {},
		"objectExternalTable": [],
		"pathExternalTable": [],
		"objectExternalIndex": {},
		"pathExternalIndex": {},
		"externalBznBytes": PackedByteArray(),
		"baselineBznBytes": PackedByteArray(),
		"terrainOrigin": Vector2i.ZERO,
	}


static func _identity(files: Dictionary) -> String:
	var names := files.keys()
	names.sort()
	var text := ""
	for name in names:
		text += String(name) + "=" + String(files[name]) + "\n"
	return text.sha256_text()


## A stable value comparison at native precision comes from the typed storage:
## `Terrain.heights` is a PackedFloat32Array, so an editor value that does not
## survive the native representation is the same height as far as a merge is
## concerned. Payload generation and undo state rely on that same array.


## Human-readable name of a protected material channel. Height, colour, the four
## texture-index nibbles and the three coverage lanes are merged semantically;
## layer 5 (point flags) and layer 7 (the drawn-layer word) are opaque native
## data whose exact semantics are not established, so they must stay equal.
static func _layer_label(layer: int) -> String:
	if layer == Terrain.Layer.COLOR:
		return "the colour channel"
	if layer >= 2 and layer <= 4:
		return "material blending weight lane %d" % layer
	if layer == 5:
		return "the point flag lane"
	if layer == Terrain.Layer.TILES:
		return "the tile index"
	if layer == 7:
		return "the drawn material metadata"
	return "material layer %d" % layer


## Byte span of one layer inside one block. `full` records the storage encoding;
## a layer stores either 256 samples or one sample repeated across the block.
static func _layer_span(terrain: Object, block: int, layer: int) -> Dictionary:
	var offsets: PackedInt32Array = terrain.block_offsets
	var original: PackedByteArray = terrain.original
	if block < 0 or block + 1 >= offsets.size():
		return {}
	var at := int(offsets[block])
	if at < 0 or at + 1 > original.size():
		return {}
	var flags := int(original[at])
	var size: int = int(Terrain.SIZES[layer])
	var cursor := at + 1
	for current in layer:
		cursor += int(Terrain.SIZES[current]) * (256 if (flags & (1 << current)) != 0 else 1)
	var full := (flags & (1 << layer)) != 0
	var length := size * (256 if full else 1)
	if cursor < 0 or cursor + length > original.size():
		return {}
	return {"offset": cursor, "size": size, "full": full, "length": length}


static func _same_bytes(a: PackedByteArray, a_offset: int, b: PackedByteArray, b_offset: int, length: int) -> bool:
	if length <= 0 or a_offset < 0 or b_offset < 0:
		return false
	if a_offset + length > a.size() or b_offset + length > b.size():
		return false
	return a.slice(a_offset, a_offset + length) == b.slice(b_offset, b_offset + length)


## Semantic equality of one layer. Encoding is not content: a uniform block
## stands for 256 identical samples, so identical expanded data must compare
## equal to the uniform form and vice versa. A height write can legitimately
## promote the whole block's flags, which must not look like a material change.
static func _layer_equal(base_terrain: Object, external_terrain: Object, block: int, layer: int) -> bool:
	var left := _layer_span(base_terrain, block, layer)
	var right := _layer_span(external_terrain, block, layer)
	if left.is_empty() or right.is_empty():
		return false
	var a_bytes: PackedByteArray = base_terrain.original
	var b_bytes: PackedByteArray = external_terrain.original
	var size: int = int(left["size"])
	if bool(left["full"]) == bool(right["full"]):
		return _same_bytes(a_bytes, int(left["offset"]), b_bytes, int(right["offset"]), int(left["length"]))
	var expanded_bytes: PackedByteArray = a_bytes if bool(left["full"]) else b_bytes
	var expanded_at := int(left["offset"]) if bool(left["full"]) else int(right["offset"])
	var uniform_bytes: PackedByteArray = b_bytes if bool(left["full"]) else a_bytes
	var uniform_at := int(right["offset"]) if bool(left["full"]) else int(left["offset"])
	for sample in 256:
		if not _same_bytes(expanded_bytes, expanded_at + sample * size, uniform_bytes, uniform_at, size):
			return false
	return true


## Returns the label of the first protected channel that differs, or "" when the
## block's non-mergeable data is semantically identical. Colour, tile indices and
## coverage have their own three-way merges and are deliberately not part of this
## refusal check; layer 5 and layer 7 stay opaque.
static func _layer_range_equal(base_terrain: Object, external_terrain: Object, layer: int, block_count: int) -> bool:
	for block in block_count:
		if not _layer_equal(base_terrain, external_terrain, block, layer):
			return false
	return true


static func _changed_material_layer(base_terrain: Object, external_terrain: Object, block: int) -> String:
	for layer in [5, 7]:
		if not _layer_equal(base_terrain, external_terrain, block, layer):
			return _layer_label(layer)
	return ""


## Groups conflicting samples into contiguous regions of native 16x16 blocks.
## Regions follow the actual terrain storage unit, so a region is a spatial area
## a map editor can navigate, not a synthetic sample window. Ordering is
## deterministic: blocks are sorted and regions numbered by their first block in
## ascending order; `assignment` is parallel to the conflict list so the dialog
## can bucket keys without rescanning sample coordinates.
static func _conflict_regions(conflicts: Array, dimensions: Vector2i) -> Dictionary:
	var columns: int = maxi(dimensions.x / Terrain.BLOCK, 1)
	var rows: int = maxi(dimensions.y / Terrain.BLOCK, 1)
	var dirty := {}
	for raw_index in conflicts:
		var index := int(raw_index)
		var x := index % dimensions.x
		var z := index / dimensions.x
		dirty[(z / Terrain.BLOCK) * columns + x / Terrain.BLOCK] = true
	var ordered := dirty.keys()
	ordered.sort()
	var seen := {}
	var block_region := {}
	var regions: Array = []
	for raw_start in ordered:
		var start := int(raw_start)
		if seen.has(start):
			continue
		var queue: Array = [start]
		seen[start] = true
		var members: Array = []
		var cursor := 0
		while cursor < queue.size():
			var block := int(queue[cursor])
			cursor += 1
			members.append(block)
			var column := block % columns
			var row := block / columns
			if column > 0:
				_region_neighbor(block - 1, dirty, seen, queue)
			if column + 1 < columns:
				_region_neighbor(block + 1, dirty, seen, queue)
			if row > 0:
				_region_neighbor(block - columns, dirty, seen, queue)
			if row + 1 < rows:
				_region_neighbor(block + columns, dirty, seen, queue)
		members.sort()
		var region_id := regions.size()
		regions.append({"id": region_id, "blocks": members, "conflicts": 0})
		for block: int in members:
			block_region[block] = region_id
	var assignment := PackedInt32Array()
	assignment.resize(conflicts.size())
	for offset in conflicts.size():
		var index := int(conflicts[offset])
		var x := index % dimensions.x
		var z := index / dimensions.x
		var block := (z / Terrain.BLOCK) * columns + x / Terrain.BLOCK
		var region_id := int(block_region[block])
		assignment[offset] = region_id
		regions[region_id]["conflicts"] = int(regions[region_id]["conflicts"]) + 1
	return {"regions": regions, "assignment": assignment}


static func _region_neighbor(block: int, dirty: Dictionary, seen: Dictionary, queue: Array) -> void:
	if dirty.has(block) and not seen.has(block):
		seen[block] = true
		queue.append(block)


## Tile and coverage conflicts are already keyed by their native unit, so the
## region grouping converts each key to the sample that anchors its native
## block. Tile keys are `t<lane>:<block>`; coverage keys are `a<lane>:<index>`.
static func _tile_conflict_samples(keys: Array, dimensions: Vector2i) -> Array:
	var columns: int = maxi(dimensions.x / Terrain.BLOCK, 1)
	var samples: Array = []
	for raw_key in keys:
		var text := String(raw_key)
		var colon := text.find(":")
		if colon < 0:
			continue
		var block_text := text.substr(colon + 1)
		if not block_text.is_valid_int():
			continue
		var block := block_text.to_int()
		var column := block % columns
		var row := block / columns
		samples.append((row * Terrain.BLOCK) * dimensions.x + column * Terrain.BLOCK)
	return samples


static func _coverage_conflict_samples(keys: Array) -> Array:
	var samples: Array = []
	for raw_key in keys:
		var text := String(raw_key)
		var colon := text.find(":")
		if colon < 0:
			continue
		var index_text := text.substr(colon + 1)
		if index_text.is_valid_int():
			samples.append(index_text.to_int())
	return samples


## Stable native object identity is the kind=8 pointer id. A missing or
## duplicated id is ambiguous and refuses the merge instead of falling back to
## the mutable array position.
static func _object_identity(entries: Array) -> Dictionary:
	var by_pid := {}
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var pid := int(entry.get("flag8", 0))
		if pid <= 0:
			return {"ok": false, "error": "Native object %d has no pointer identity." % index}
		if by_pid.has(pid):
			return {"ok": false, "error": "Native object pointer id %d is duplicated; object identity is ambiguous." % pid}
		by_pid[pid] = {"index": index, "entry": entry}
	return {"ok": true, "byPid": by_pid}


static func _path_identity(paths: Array) -> Dictionary:
	var by_id := {}
	for index in paths.size():
		var entry: Dictionary = paths[index]
		var id := int(entry.get("id", 0))
		if id <= 0:
			return {"ok": false, "error": "Native path %d has no table identity." % index}
		if by_id.has(id):
			return {"ok": false, "error": "Native path id %d is duplicated; path identity is ambiguous." % id}
		by_id[id] = {"index": index, "entry": entry}
	return {"ok": true, "byId": by_id}


## The writer authors exactly twelve float32 values inside the 64-byte placement
## matrix: the three 12-byte basis rows and the 12-byte origin. The remaining 16
## bytes (each row's last word and the matrix tail) are not authored by any
## supported transform API. Comparing the record with only the authored 48 bytes
## zeroed proves those protected words, plus class, label, team, pointer
## references and unknown tail bytes, are unchanged by the external edit.
const TRANSFORM_AUTHORED_SPANS := [[0, 12], [16, 28], [32, 44], [48, 60]]


static func _object_record_outside_transform(entry: Dictionary, source: PackedByteArray) -> PackedByteArray:
	var start := int(entry.get("start", -1))
	var end := int(entry.get("end", -1))
	var matrix := int(entry.get("matrix_offset", -1))
	if start < 0 or end <= start or matrix < start or matrix + 64 > end or source.size() < end:
		return PackedByteArray()
	var record := source.slice(start, end)
	var offset := matrix - start
	for span: Array in TRANSFORM_AUTHORED_SPANS:
		for byte in range(int(span[0]), int(span[1])):
			record[offset + byte] = 0
	return record


## Native components are float32. Comparing at that precision keeps a local
## editor value that does not survive the native representation equal to the
## baseline, so quantization can never fabricate a conflict.
static func _f32(value: float) -> float:
	var packed := PackedFloat32Array()
	packed.append(value)
	return packed[0]


static func _origin_equal(left: Vector3, right: Vector3) -> bool:
	return _f32(left.x) == _f32(right.x) and _f32(left.y) == _f32(right.y) and _f32(left.z) == _f32(right.z)


static func _basis_equal(left: Basis, right: Basis) -> bool:
	return _origin_equal(left.x, right.x) and _origin_equal(left.y, right.y) and _origin_equal(left.z, right.z)


static func _transform_equal(left: Transform3D, right: Transform3D) -> bool:
	return _origin_equal(left.origin, right.origin) and _basis_equal(left.basis, right.basis)


## The supported object semantic units are origin and basis. The basis is one
## opaque unit: rotation and scale are never decomposed, so nonuniform scale is
## preserved and an unusual (sheared) basis merges as a whole value instead of
## being rebuilt from arbitrary components.
static func _merge_origin(original: Vector3, local: Vector3, external: Vector3) -> Dictionary:
	if _origin_equal(local, original) and _origin_equal(external, original):
		return {"value": original, "conflict": false}
	if _origin_equal(local, original):
		return {"value": external, "conflict": false}
	if _origin_equal(external, original):
		return {"value": local, "conflict": false}
	if _origin_equal(local, external):
		return {"value": local, "conflict": false}
	return {"value": local, "conflict": true}


static func _merge_basis(original: Basis, local: Basis, external: Basis) -> Dictionary:
	if _basis_equal(local, original) and _basis_equal(external, original):
		return {"value": original, "conflict": false}
	if _basis_equal(local, original):
		return {"value": external, "conflict": false}
	if _basis_equal(external, original):
		return {"value": local, "conflict": false}
	if _basis_equal(local, external):
		return {"value": local, "conflict": false}
	return {"value": local, "conflict": true}


static func _sha256_bytes(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	if bytes.is_empty() or context.start(HashingContext.HASH_SHA256) != OK or context.update(bytes) != OK:
		return ""
	return context.finish().hex_encode()


## Byte stream outside the object records and the path table. A supported object
## deletion legitimately shifts the following bytes and changes the object count
## word, so those are masked; everything else (header, mission section,
## environment records and unknown framing) must stay byte-identical.
static func _bzn_remainder(bytes: PackedByteArray, entries: Array, table_start: int, table_end: int, count_offset: int) -> PackedByteArray:
	var spans: Array = []
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		var start := int(entry.get("start", -1))
		var end := int(entry.get("end", -1))
		if start >= 0 and end > start and end <= bytes.size():
			spans.append(Vector2i(start, end))
	if table_start >= 0 and table_end > table_start and table_end <= bytes.size():
		spans.append(Vector2i(table_start, table_end))
	if count_offset >= 0 and count_offset + 4 <= bytes.size():
		spans.append(Vector2i(count_offset, count_offset + 4))
	spans.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	var out := PackedByteArray()
	var cursor := 0
	for raw_span in spans:
		var span: Vector2i = raw_span
		var start := clampi(span.x, 0, bytes.size())
		var end := clampi(span.y, 0, bytes.size())
		if start > cursor:
			out.append_array(bytes.slice(cursor, start))
		cursor = maxi(cursor, end)
	if cursor < bytes.size():
		out.append_array(bytes.slice(cursor))
	return out


## Path records carry PackedVector2Array natively; the merge normalizes every
## side to that type so comparisons and exported entries never mix a plain
## Array with a packed array.
static func _packed_points(points: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not points is Array and not points is PackedVector2Array:
		return out
	for point in points:
		if point is Vector2:
			out.append(point)
	return out



static func _points_equal(left: Array, right: Array) -> bool:
	if left.size() != right.size():
		return false
	for index in left.size():
		if not (left[index] is Vector2) or not (right[index] is Vector2):
			return false
		if left[index] != right[index]:
			return false
	return true


## Narrow object/path three-way scope. Only object position/orientation and
## whole path point sequences are merged; object insertion, path membership and
## every other object/path field refuse instead of being silently adopted.
static func _object_path_merge_scope(document: Object, package: Object, external: Object) -> Dictionary:
	var result := {"ok": true, "error": ""}
	if package.bzn_name.is_empty() or String(package.bzn_name) != String(external.bzn_name):
		return {"ok": false, "error": "The baseline and external packages name different BZN members."}
	var baseline_bytes: PackedByteArray = (package.original_members as Dictionary).get(String(package.bzn_name), PackedByteArray())
	var expected_baseline := String((package.files as Dictionary).get(String(package.bzn_name), ""))
	if baseline_bytes.is_empty():
		# A package opened without captured members still has its parsed object
		# table. The live member is only a valid fallback when its digest is the
		# exact subject the table was parsed from; comparing the external file
		# with itself would otherwise prove nothing.
		var live_baseline: PackedByteArray = package.member_bytes(String(package.bzn_name))
		if live_baseline.is_empty() or expected_baseline.is_empty() or _sha256_bytes(live_baseline) != expected_baseline:
			return {"ok": false, "error": "The documented baseline BZN for object/path identity is unavailable and the live member is not the parsed subject; refusing to treat the external file as its own baseline."}
		baseline_bytes = live_baseline
	elif expected_baseline.is_empty() or _sha256_bytes(baseline_bytes) != expected_baseline:
		return {"ok": false, "error": "The captured baseline BZN does not match the package identity it was parsed from."}
	var external_bytes: PackedByteArray = external.member_bytes(String(external.bzn_name))
	if external_bytes.is_empty():
		return {"ok": false, "error": "The external BZN member cannot be read for object/path identity."}
	var expected_external := String((external.files as Dictionary).get(String(external.bzn_name), ""))
	if expected_external.is_empty() or _sha256_bytes(external_bytes) != expected_external:
		return {"ok": false, "error": "The external BZN changed while the merge preview was reading it; preview the merge again."}
	# The resolved baseline is the immutable subject the history entry must keep,
	# including a verified live fallback. Commit embeds it so undo never depends on
	# a folder that may have changed after the preview.
	result["baselineBznBytes"] = baseline_bytes.duplicate()
	if baseline_bytes == external_bytes:
		# No object/path subject: keep terrain-only previews on the terrain cost
		# path instead of rebuilding identity maps for an unchanged BZN member.
		return result
	var baseline_ids := _object_identity(package.objects)
	if not bool(baseline_ids.get("ok", false)):
		return baseline_ids
	var external_ids := _object_identity(external.objects)
	if not bool(external_ids.get("ok", false)):
		return external_ids
	var baseline_paths := _path_identity(package.path_codec.paths)
	if not bool(baseline_paths.get("ok", false)):
		return baseline_paths
	var external_paths := _path_identity(external.path_codec.paths)
	if not bool(external_paths.get("ok", false)):
		return external_paths
	var baseline_by: Dictionary = baseline_ids["byPid"]
	var external_by: Dictionary = external_ids["byPid"]
	var path_base_by: Dictionary = baseline_paths["byId"]
	var path_ext_by: Dictionary = external_paths["byId"]
	if path_ext_by.size() != path_base_by.size():
		return {"ok": false, "error": "The external package changed the native path table membership; path insertion/removal is outside the supported merge scope."}
	for raw_id in path_ext_by:
		if not path_base_by.has(raw_id):
			return {"ok": false, "error": "The external package inserted native path id %d; path insertion is outside the supported merge scope." % int(raw_id)}
	for raw_index in document.path_edits:
		var pending_edit: Variant = document.path_edits[raw_index]
		if pending_edit is Dictionary and (pending_edit as Dictionary).is_empty():
			return {"ok": false, "error": "A local native path removal is outside the supported merge scope; path table membership is unchanged by this merge."}
	# Every byte outside the recognized object records and the path table is
	# outside this merge's authority too. A supported object deletion shifts the
	# following bytes and rewrites the object count word, so only those facts are
	# masked; header, mission, environment and unknown framing must stay equal.
	var base_remainder := _bzn_remainder(baseline_bytes, package.objects, package.path_codec.table_start, package.path_codec.table_end, package.object_count_offset)
	var external_remainder := _bzn_remainder(external_bytes, external.objects, external.path_codec.table_start, external.path_codec.table_end, external.object_count_offset)
	if base_remainder != external_remainder:
		return {"ok": false, "error": "The external BZN changed native bytes outside the supported object records and path table; that data is outside the merge scope."}

	var base_index_to_pid := {}
	for base in package.objects.size():
		base_index_to_pid[base] = int((package.objects[base] as Dictionary).get("flag8", 0))
	# Deletions are checked against the adopted external subject: that is the
	# table a local removal will finally be applied to.
	var adopted_refs: Dictionary = external.path_codec.pointer_counts(external_bytes)
	var local_transforms := {}
	var local_deleted := {}
	var local_label := {}
	var local_odf := {}
	var local_addition_templates := {}
	for base in package.objects.size():
		var base_entry: Dictionary = package.objects[base]
		var pid := int(base_entry.get("flag8", 0))
		local_transforms[pid] = base_entry["transform"]
		if document.object_edits.has(base):
			var edit: Dictionary = document.object_edits[base]
			local_transforms[pid] = Transform3D(edit["basis"], edit["position"])
		if document.object_removals.has(base):
			local_deleted[pid] = true
		if document.object_label_edits.has(base):
			local_label[pid] = String(document.object_label_edits[base])
		if document.object_odf_edits.has(base):
			local_odf[pid] = String(document.object_odf_edits[base])
	for slot in document.object_additions.size():
		var addition: Dictionary = document.object_additions[slot]
		if bool(addition.get("native_class", false)):
			continue
		var template := int(addition.get("template", -1))
		if template < 0 or not base_index_to_pid.has(template):
			return {"ok": false, "error": "Local object insertion %d has no baseline template identity; it cannot be re-bound to the external object table." % slot}
		var template_pid := int(base_index_to_pid[template])
		if not local_addition_templates.has(template_pid):
			local_addition_templates[template_pid] = []
		local_addition_templates[template_pid].append(slot)
	for raw_pid in external_by:
		if not baseline_by.has(raw_pid):
			return {"ok": false, "error": "The external package inserted native object pointer %d; object insertion is outside the supported merge scope." % int(raw_pid)}

	var object_conflicts: Array = []
	var object_unchanged := 0
	var object_local_only := 0
	var object_external_only := 0
	var object_converged := 0
	var object_field_merged := 0
	var object_external_field_merged := 0
	var object_baseline := {}
	var object_local := {}
	var object_external := {}
	var object_merged := {}
	var object_baseline_identity := {}
	var object_local_identity := {}
	var object_external_identity := {}
	var object_local_deleted := {}
	var object_external_deleted := {}
	var object_merged_deleted := {}
	var object_base_index := {}
	var object_odf := {}
	var pids: Array = baseline_by.keys()
	pids.sort()
	for raw_pid in pids:
		var pid := int(raw_pid)
		var base_info: Dictionary = baseline_by[pid]
		var base_entry: Dictionary = base_info["entry"]
		var base_transform: Transform3D = base_entry["transform"]
		var base_record := _object_record_outside_transform(base_entry, baseline_bytes)
		if base_record.is_empty():
			return {"ok": false, "error": "Native object %d has no readable record boundary." % pid}
		var local_transform: Transform3D = local_transforms.get(pid, base_transform)
		var local_removed := local_deleted.has(pid)
		var local_changed := not _transform_equal(local_transform, base_transform) \
				or local_label.has(pid) or local_odf.has(pid) or local_addition_templates.has(pid)
		var has_external := external_by.has(pid)
		var external_transform := base_transform
		var external_removed := not has_external
		var external_protected_changed := false
		object_baseline[pid] = base_transform
		object_baseline_identity[pid] = _sha256_bytes(base_record)
		object_base_index[pid] = int(base_info["index"])
		object_odf[pid] = String(base_entry.get("odf", ""))
		if local_removed:
			object_local_deleted[pid] = true
		else:
			object_local[pid] = local_transform
			object_local_identity[pid] = _sha256_bytes(base_record)
		if has_external:
			var external_info: Dictionary = external_by[pid]
			var external_entry: Dictionary = external_info["entry"]
			external_transform = external_entry["transform"]
			object_external[pid] = external_transform
			var external_record := _object_record_outside_transform(external_entry, external_bytes)
			if external_record.is_empty():
				return {"ok": false, "error": "External native object %d has no readable record boundary." % pid}
			object_external_identity[pid] = _sha256_bytes(external_record)
			external_protected_changed = external_record != base_record
			if external_protected_changed and not local_removed:
				return {"ok": false, "error": "External object %d (%s) changed a field outside the supported position/orientation fields; that native field is outside the merge scope." % [pid, String(base_entry.get("odf", ""))]}
		else:
			object_external_deleted[pid] = true
		# A kept object contributes its own kind=8 record to the count; an object
		# the external table already deleted does not, so any remaining count is a
		# reference to a missing identity.
		var reference_dependency := int(adopted_refs.get(pid, 0)) > (1 if has_external else 0)
		if (local_removed or external_removed) and local_addition_templates.has(pid):
			return {"ok": false, "error": "Native object %d is the template of a local insertion and is deleted by a merge side; re-binding that insertion to another native record is outside the supported merge scope." % pid}
		if local_removed and external_removed:
			if reference_dependency:
				return {"ok": false, "error": "Native object %d is still referenced by another native record; deleting it would dangle a native reference, so this combination is outside the supported merge scope." % pid}
			object_merged_deleted[pid] = true
			object_converged += 1
		elif local_removed:
			# A local deletion versus any external change is a whole-object deletion
			# conflict: either the object disappears or the external record survives.
			# A referenced object is also a conflict: keeping it is safe, removing it
			# must be refused explicitly at commit instead of dangling the reference.
			var local_delete_conflict := not _transform_equal(external_transform, base_transform) or external_protected_changed or reference_dependency
			if local_delete_conflict:
				object_conflicts.append("o%d:delete" % pid)
			else:
				object_local_only += 1
			object_merged_deleted[pid] = true
		elif external_removed:
			if reference_dependency:
				return {"ok": false, "error": "The external package deletes native object %d, which is referenced by another native record; adopting that dangling reference is outside the supported merge scope." % pid}
			# The external package deletes the object. Any local authoring state --
			# transform, label, ODF or a local insertion using this record as its
			# template -- must surface as a deletion conflict, never be discarded
			# because the transform happened to stay unchanged.
			if local_changed:
				object_conflicts.append("o%d:delete" % pid)
				object_merged_deleted[pid] = true
			else:
				object_merged_deleted[pid] = true
				object_external_only += 1
		else:
			var origin_merge := _merge_origin(base_transform.origin, local_transform.origin, external_transform.origin)
			var basis_merge := _merge_basis(base_transform.basis, local_transform.basis, external_transform.basis)
			if bool(origin_merge["conflict"]):
				object_conflicts.append("o%d:position" % pid)
			if bool(basis_merge["conflict"]):
				object_conflicts.append("o%d:orientation" % pid)
			var merged := Transform3D(basis_merge["value"], origin_merge["value"])
			object_merged[pid] = merged
			if not _origin_equal(external_transform.origin, base_transform.origin) \
					or not _basis_equal(external_transform.basis, base_transform.basis):
				object_external_field_merged += 1
			var local_same := _transform_equal(local_transform, base_transform)
			var external_same := _transform_equal(external_transform, base_transform)
			if local_same and external_same:
				object_unchanged += 1
			elif local_same:
				object_external_only += 1
			elif external_same:
				object_local_only += 1
			elif _transform_equal(local_transform, external_transform):
				object_converged += 1
			elif not bool(origin_merge["conflict"]) and not bool(basis_merge["conflict"]):
				object_field_merged += 1

	var path_conflicts: Array = []
	var path_unchanged := 0
	var path_local_only := 0
	var path_external_only := 0
	var path_converged := 0
	var path_baseline := {}
	var path_local := {}
	var path_external := {}
	var path_merged := {}
	var path_base_index := {}
	var path_names := {}
	var ids: Array = path_base_by.keys()
	ids.sort()
	for raw_id in ids:
		var id := int(raw_id)
		var base_info: Dictionary = path_base_by[id]
		var base_entry: Dictionary = base_info["entry"]
		var base_points: PackedVector2Array = _packed_points(base_entry.get("points", []))
		var base_name := String(base_entry.get("name", ""))
		var base_type := int(base_entry.get("type", 0))
		var external_entry: Dictionary = (path_ext_by[id] as Dictionary)["entry"]
		var external_points: PackedVector2Array = _packed_points(external_entry.get("points", []))
		if String(external_entry.get("name", "")) != base_name or int(external_entry.get("type", 0)) != base_type:
			return {"ok": false, "error": "External path %d (%s) changed its name or type; reference identity is outside the supported merge scope." % [id, base_name]}
		var index := int(base_info["index"])
		var local_points := base_points
		if document.path_edits.has(index):
			var path_edit: Dictionary = document.path_edits[index]
			local_points = _packed_points(path_edit.get("points", base_points))
		path_baseline[id] = base_points
		path_local[id] = local_points
		path_external[id] = external_points
		path_base_index[id] = index
		path_names[id] = base_name
		var merged_points: PackedVector2Array = base_points
		if _points_equal(local_points, base_points) and _points_equal(external_points, base_points):
			path_unchanged += 1
		elif _points_equal(local_points, base_points):
			path_external_only += 1
			merged_points = external_points
		elif _points_equal(external_points, base_points):
			path_local_only += 1
			merged_points = local_points
		elif _points_equal(local_points, external_points):
			path_converged += 1
			merged_points = local_points
		else:
			path_conflicts.append("p%d:points" % id)
			merged_points = local_points
		path_merged[id] = merged_points

	result["objectUnchanged"] = object_unchanged
	result["objectLocalOnly"] = object_local_only
	result["objectExternalOnly"] = object_external_only
	result["objectConverged"] = object_converged
	result["objectConflicts"] = object_conflicts
	result["objectConflictCount"] = object_conflicts.size()
	result["objectBaseline"] = object_baseline
	result["objectLocal"] = object_local
	result["objectExternal"] = object_external
	result["objectMerged"] = object_merged
	result["objectBaselineIdentity"] = object_baseline_identity
	result["objectLocalIdentity"] = object_local_identity
	result["objectExternalIdentity"] = object_external_identity
	result["objectLocalDeleted"] = object_local_deleted
	result["objectExternalDeleted"] = object_external_deleted
	result["objectMergedDeleted"] = object_merged_deleted
	result["objectBaseIndex"] = object_base_index
	result["objectOdf"] = object_odf
	result["objectLabelLocal"] = local_label
	result["objectOdfLocal"] = local_odf
	result["objectAdditionTemplates"] = local_addition_templates
	result["objectFieldMerged"] = object_field_merged
	result["objectExternalFieldMerged"] = object_external_field_merged
	result["pathUnchanged"] = path_unchanged
	result["pathLocalOnly"] = path_local_only
	result["pathExternalOnly"] = path_external_only
	result["pathConverged"] = path_converged
	result["pathConflicts"] = path_conflicts
	result["pathConflictCount"] = path_conflicts.size()
	result["pathBaseline"] = path_baseline
	result["pathLocal"] = path_local
	result["pathExternal"] = path_external
	result["pathMerged"] = path_merged
	result["pathBaseIndex"] = path_base_index
	result["pathNames"] = path_names
	var external_object_index := {}
	for raw_pid in external_by:
		external_object_index[int(raw_pid)] = int((external_by[raw_pid] as Dictionary)["index"])
	var external_path_index := {}
	for raw_id in path_ext_by:
		external_path_index[int(raw_id)] = int((path_ext_by[raw_id] as Dictionary)["index"])
	result["objectExternalTable"] = external.objects.duplicate(true)
	result["pathExternalTable"] = external.path_codec.paths.duplicate(true)
	result["objectExternalIndex"] = external_object_index
	result["pathExternalIndex"] = external_path_index
	result["externalBznBytes"] = external_bytes
	return result


## Fills the packed samples of one layer from the terrain bytes. One block read
## per block instead of one accessor call per sample: the per-sample accessors
## are convenient but cost several function calls each on a million samples.
static func _fill_layer_samples(terrain: Object, layer: int, target: PackedInt32Array, dimensions: Vector2i, block_count: int, columns: int) -> void:
	var original: PackedByteArray = terrain.original
	var size: int = int(Terrain.SIZES[layer])
	for block in block_count:
		var span := _layer_span(terrain, block, layer)
		if span.is_empty():
			continue
		var at := int(span["offset"])
		var full := bool(span["full"])
		var one := 0
		if not full:
			for byte in size:
				one = (one << 8) | int(original[at + byte])
		var row := block / columns
		var column := block % columns
		for z in 16:
			var dst_row := (row * 16 + z) * dimensions.x + column * 16
			if full:
				for x in 16:
					var src := at + (z * 16 + x) * size
					var value := 0
					for byte in size:
						value = (value << 8) | int(original[src + byte])
					target[dst_row + x] = value
			else:
				for x in 16:
					target[dst_row + x] = one


## Reads the block-wide texture-index words from the native bytes. One accessor
## per block, never per sample: the word is stored once per 16x16 block.
static func _block_words(terrain: Object) -> PackedInt32Array:
	var block_count: int = maxi(terrain.block_offsets.size() - 1, 0)
	var words := PackedInt32Array()
	words.resize(block_count)
	for block in block_count:
		words[block] = int(terrain.source_material_value(Terrain.Layer.TILES, block)) & 0xffff
	return words


## Expands one native coverage lane (terrain layer 2-4) to one byte per sample.
## A uniform native block repeats its single value exactly like the decoder.
static func _fill_weight_lane(terrain: Object, layer: int) -> PackedByteArray:
	var count: int = terrain.heights.size()
	var out := PackedByteArray()
	out.resize(count)
	var block_count: int = maxi(terrain.block_offsets.size() - 1, 0)
	var dimensions: Vector2i = terrain.dimensions
	var columns: int = maxi(dimensions.x / Terrain.BLOCK, 1)
	for block in block_count:
		var span := _layer_span(terrain, block, layer)
		if span.is_empty():
			continue
		var at := int(span["offset"])
		var full := bool(span["full"])
		var one := int(terrain.original[at])
		var row := block / columns
		var column := block % columns
		for z in 16:
			var dst_row: int = (row * 16 + z) * dimensions.x + column * 16
			if full:
				for x in 16:
					out[dst_row + x] = int(terrain.original[at + z * 16 + x])
			else:
				for x in 16:
					out[dst_row + x] = one
	return out


static func _unsupported(plan: Dictionary, message: String) -> Dictionary:
	plan["ok"] = false
	plan["state"] = STATE_UNSUPPORTED
	plan["error"] = message
	return plan


## Computes the merge subject without touching the document or the disk. The
## returned plan carries the exact identities a later commit has to revalidate.
static func preview(document: Object) -> Dictionary:
	var plan := _fresh_plan()
	if document == null or document.package == null:
		return _unsupported(plan, "Open a map before merging external changes.")
	var package: Object = document.package
	if package.is_baseline_mode():
		return _unsupported(plan, "This document was loaded from a recovery baseline, not a live source folder; there is no external package to merge.")
	if document.has_active_edit_gesture():
		return _unsupported(plan, "Finish the active edit gesture before merging external changes.")
	if document.has_active_preview_context():
		return _unsupported(plan, "Apply or cancel the current preview before merging external changes.")
	var source := String(package.source_path)
	if not source.is_absolute_path() or not FileAccess.file_exists(source):
		return _unsupported(plan, "The source map file is missing; restore it before merging.")
	var external := Package.new()
	if not external.open(source):
		return _unsupported(plan, "The external package is not a verified native map: " + external.error)
	var baseline_files: Dictionary = package.files.duplicate()
	var external_files: Dictionary = external.files.duplicate()
	if external_files.size() != baseline_files.size():
		return _unsupported(plan, "The external package membership changed: only a terrain height/colour merge is supported.")
	for name: String in baseline_files:
		if not external_files.has(name):
			return _unsupported(plan, "The external package removed %s; membership changes are outside the terrain merge scope." % name)
	for name: String in external_files:
		if not baseline_files.has(name):
			return _unsupported(plan, "The external package added %s; membership changes are outside the terrain merge scope." % name)
	var terrain_name := String(package.terrain_name)
	if terrain_name.is_empty() or not baseline_files.has(terrain_name) or not external_files.has(terrain_name):
		return _unsupported(plan, "The package terrain member is not identified.")
	var bzn_name := String(package.bzn_name)
	for name: String in baseline_files:
		if name == terrain_name or name == bzn_name:
			continue
		if String(external_files[name]) != String(baseline_files[name]):
			return _unsupported(plan, "External change to %s is outside the terrain merge scope. Only the .TER height/colour/tile/coverage layers and the BZN object-transform/path-point fields can be merged." % name)
	var object_scope := _object_path_merge_scope(document, package, external)
	if not bool(object_scope.get("ok", false)):
		return _unsupported(plan, String(object_scope.get("error", "The external object/path change is outside the supported merge scope.")))
	if external.layout_id != package.layout_id or external.bzn_version != package.bzn_version:
		return _unsupported(plan, "The external package uses a different native layout (%s on BZN %d)." % [external.layout_id, external.bzn_version])
	if not is_equal_approx(float(external.granularity), float(package.granularity)):
		return _unsupported(plan, "The external package uses a different height granularity (%.6f m)." % external.granularity)
	var base_terrain: Object = package.terrain
	var external_terrain: Object = external.terrain
	if base_terrain.dimensions != external_terrain.dimensions or base_terrain.origin != external_terrain.origin:
		return _unsupported(plan, "The external terrain changed dimensions or coordinate origin; a different grid cannot be merged by sample index.")
	var sample_count: int = base_terrain.heights.size()
	if sample_count <= 0 or external_terrain.heights.size() != sample_count:
		return _unsupported(plan, "The external terrain sample count differs from the documented baseline.")
	var block_count: int = base_terrain.block_offsets.size() - 1
	if block_count <= 0 or external_terrain.block_offsets.size() != base_terrain.block_offsets.size():
		return _unsupported(plan, "The external terrain block layout differs from the documented baseline.")
	for block in block_count:
		var changed_layer := _changed_material_layer(base_terrain, external_terrain, block)
		if not changed_layer.is_empty():
			return _unsupported(plan, "External terrain changed %s (block %d); only the .TER height, colour, tile-index and coverage layers are inside the supported merge scope." % [changed_layer, block])

	# --- Block texture-index lanes -------------------------------------------
	# The native block stores four four-bit texture ids in one word, and the
	# production authoring operation writes one lane at a time. Each nibble is
	# therefore its own semantic unit; the opaque drawn-layer word is checked
	# above and never rewritten here.
	var baseline_tiles := _block_words(base_terrain)
	var local_tiles := baseline_tiles.duplicate()
	for raw_block in base_terrain.tile_edits:
		var edit_block := int(raw_block)
		if edit_block >= 0 and edit_block < block_count:
			local_tiles[edit_block] = int(base_terrain.tile_edits[raw_block]) & 0xffff
	var external_tiles := _block_words(external_terrain)
	var material_tiles: bool = not (base_terrain.tile_edits as Dictionary).is_empty() or external_tiles != baseline_tiles
	var tile_conflicts: Array = []
	var tile_unchanged := 0
	var tile_local_only := 0
	var tile_external_only := 0
	var tile_converged := 0
	# One-sided texture edits tracked by lane/block so a coverage edit on the
	# matching alpha lane in the same block can be recognized as a dependency
	# conflict instead of being composed independently.
	var tile_local_lanes := {}
	var tile_external_lanes := {}
	var merged_tiles := external_tiles.duplicate()
	if material_tiles:
		for block in block_count:
			var original_word := int(baseline_tiles[block])
			var local_word := int(local_tiles[block])
			var external_word := int(external_tiles[block])
			var merged_word := original_word
			for lane in 4:
				var shift := lane * 4
				var original_nibble := (original_word >> shift) & 15
				var local_nibble := (local_word >> shift) & 15
				var external_nibble := (external_word >> shift) & 15
				var merged_nibble := original_nibble
				if local_nibble == original_nibble and external_nibble == original_nibble:
					tile_unchanged += 1
				elif local_nibble == original_nibble:
					tile_external_only += 1
					merged_nibble = external_nibble
					if lane >= 1:
						tile_external_lanes["%d:%d" % [lane, block]] = true
				elif external_nibble == original_nibble:
					tile_local_only += 1
					merged_nibble = local_nibble
					if lane >= 1:
						tile_local_lanes["%d:%d" % [lane, block]] = true
				elif local_nibble == external_nibble:
					tile_converged += 1
					merged_nibble = local_nibble
				else:
					tile_conflicts.append("t%d:%d" % [lane, block])
					merged_nibble = local_nibble
				merged_word = (merged_word & ~(15 << shift)) | (merged_nibble << shift)
			merged_tiles[block] = merged_word & 0xffff
	else:
		merged_tiles.clear()

	# --- Per-sample texture blending coverage --------------------------------
	var weight_baseline: Array = []
	var weight_local: Array = []
	var weight_external: Array = []
	var weight_merged: Array = []
	var weight_conflicts: Array = []
	var weight_unchanged := 0
	var weight_local_only := 0
	var weight_external_only := 0
	var weight_converged := 0
	var coverage_columns: int = maxi(int(base_terrain.dimensions.x) / Terrain.BLOCK, 1)
	var coverage_local_blocks := {}
	var coverage_external_blocks := {}
	for lane in 3:
		var layer := lane + 2
		var lane_edits: Dictionary = base_terrain.weight_edits[layer]
		# Unedited lanes whose external storage is semantically identical skip the
		# full per-sample expansion entirely. The comparison is the same native
		# unit comparison used for protected channels, including uniform-vs-expanded
		# equivalence, so this is a cost fast path, never a weaker check.
		if lane_edits.is_empty() and _layer_range_equal(base_terrain, external_terrain, layer, block_count):
			weight_baseline.append(PackedByteArray())
			weight_local.append(PackedByteArray())
			weight_external.append(PackedByteArray())
			weight_merged.append(PackedByteArray())
			continue
		var baseline_bytes := _fill_weight_lane(base_terrain, layer)
		var external_bytes := _fill_weight_lane(external_terrain, layer)
		if lane_edits.is_empty() and external_bytes == baseline_bytes:
			weight_baseline.append(PackedByteArray())
			weight_local.append(PackedByteArray())
			weight_external.append(PackedByteArray())
			weight_merged.append(PackedByteArray())
			continue
		var local_bytes := baseline_bytes.duplicate()
		for raw_index in lane_edits:
			var edit_index := int(raw_index)
			if edit_index >= 0 and edit_index < local_bytes.size():
				local_bytes[edit_index] = int(lane_edits[raw_index]) & 255
		var merged_bytes := external_bytes.duplicate()
		for index in baseline_bytes.size():
			var original_value := int(baseline_bytes[index])
			var local_value := int(local_bytes[index])
			var external_value := int(external_bytes[index])
			var merged_value := original_value
			if local_value == original_value and external_value == original_value:
				weight_unchanged += 1
			elif local_value == original_value:
				weight_external_only += 1
				merged_value = external_value
				if layer >= 2:
					var external_block: int = (index / int(base_terrain.dimensions.x) / Terrain.BLOCK) * coverage_columns + (index % int(base_terrain.dimensions.x)) / Terrain.BLOCK
					coverage_external_blocks["%d:%d" % [lane + 1, external_block]] = true
			elif external_value == original_value:
				weight_local_only += 1
				merged_value = local_value
				if layer >= 2:
					var local_block: int = (index / int(base_terrain.dimensions.x) / Terrain.BLOCK) * coverage_columns + (index % int(base_terrain.dimensions.x)) / Terrain.BLOCK
					coverage_local_blocks["%d:%d" % [lane + 1, local_block]] = true
			elif local_value == external_value:
				weight_converged += 1
				merged_value = local_value
			else:
				weight_conflicts.append("a%d:%d" % [lane + 1, index])
				merged_value = local_value
			merged_bytes[index] = merged_value
		weight_baseline.append(baseline_bytes)
		weight_local.append(local_bytes)
		weight_external.append(external_bytes)
		weight_merged.append(merged_bytes)

	# Cross-channel dependency: a texture nibble on lane 1-3 selects the texture
	# drawn by the matching coverage lane (2-4). If one editor changes the
	# texture and the other changes that lane's coverage in the same block, the
	# composed pair was authored by neither side. Independent fields are safe
	# only when the same editor changed both, or the texture agreed, or the
	# changes are on different lanes/blocks.
	for raw_key in tile_local_lanes:
		if coverage_external_blocks.has(raw_key):
			var parts := String(raw_key).split(":")
			return _unsupported(plan, "Cross-channel material dependency: the local texture lane %s and the external coverage lane %s in block %s form a composed pair neither editor authored. Resolve that block manually before merging." % [parts[0], parts[0], parts[1]])
	for raw_key in tile_external_lanes:
		if coverage_local_blocks.has(raw_key):
			var parts2 := String(raw_key).split(":")
			return _unsupported(plan, "Cross-channel material dependency: the external texture lane %s and the local coverage lane %s in block %s form a composed pair neither editor authored. Resolve that block manually before merging." % [parts2[0], parts2[0], parts2[1]])

	var baseline_heights: PackedFloat32Array = document.base_heights
	if baseline_heights.size() != sample_count:
		return _unsupported(plan, "The documented native baseline and the open terrain disagree on the sample count.")
	var local_heights := PackedFloat32Array()
	local_heights.resize(sample_count)
	for index in sample_count:
		local_heights[index] = float(base_terrain.heights[index])
	var external_heights: PackedFloat32Array = external_terrain.heights
	var merged := PackedFloat32Array()
	merged.resize(sample_count)
	var conflicts: Array = []
	var unchanged := 0
	var local_only := 0
	var external_only := 0
	var converged := 0
	for index in sample_count:
		var original := baseline_heights[index]
		var local := local_heights[index]
		var foreign := external_heights[index]
		if local == original and foreign == original:
			unchanged += 1
			merged[index] = original
		elif local == original:
			external_only += 1
			merged[index] = foreign
		elif foreign == original:
			local_only += 1
			merged[index] = local
		elif local == foreign:
			converged += 1
			merged[index] = local
		else:
			conflicts.append(index)
			# Placeholder until the caller supplies an explicit decision.
			merged[index] = local
	# The native RGB channel follows the same three-way rule at sample precision.
	# Only committed direct colour edits take part; procedural colour layers stay
	# untouched local state and compose over the merged channel.
	var colour_columns: int = base_terrain.dimensions.x / Terrain.BLOCK
	var baseline_colors := PackedInt32Array()
	baseline_colors.resize(sample_count)
	_fill_layer_samples(base_terrain, Terrain.Layer.COLOR, baseline_colors, base_terrain.dimensions, block_count, colour_columns)
	var local_colors: PackedInt32Array = baseline_colors.duplicate()
	for raw_index in base_terrain.color_edits:
		var edit_index := int(raw_index)
		if edit_index >= 0 and edit_index < sample_count:
			local_colors[edit_index] = int(base_terrain.color_edits[raw_index]) & 0xffffff
	var external_colors := PackedInt32Array()
	external_colors.resize(sample_count)
	_fill_layer_samples(external_terrain, Terrain.Layer.COLOR, external_colors, external_terrain.dimensions, block_count, colour_columns)
	var merged_colors := PackedInt32Array()
	merged_colors.resize(sample_count)
	var colour_conflicts: Array = []
	var colour_unchanged := 0
	var colour_local_only := 0
	var colour_external_only := 0
	var colour_converged := 0
	for index in sample_count:
		var original_color := baseline_colors[index]
		var local_color := local_colors[index]
		var external_color := external_colors[index]
		if local_color == original_color and external_color == original_color:
			colour_unchanged += 1
			merged_colors[index] = original_color
		elif local_color == original_color:
			colour_external_only += 1
			merged_colors[index] = external_color
		elif external_color == original_color:
			colour_local_only += 1
			merged_colors[index] = local_color
		elif local_color == external_color:
			colour_converged += 1
			merged_colors[index] = local_color
		else:
			colour_conflicts.append(index)
			merged_colors[index] = local_color
	var height_regions := _conflict_regions(conflicts, base_terrain.dimensions)
	var colour_regions := _conflict_regions(colour_conflicts, base_terrain.dimensions)
	# Material conflicts follow the same native-block region model: a tile-ID
	# conflict belongs to its own block, a coverage conflict to its containing
	# block, and each lane remains a separate canonical key inside the region.
	var tile_regions := _conflict_regions(_tile_conflict_samples(tile_conflicts, base_terrain.dimensions), base_terrain.dimensions)
	var coverage_regions := _conflict_regions(_coverage_conflict_samples(weight_conflicts), base_terrain.dimensions)
	plan["ok"] = true
	plan["error"] = ""
	plan["samples"] = sample_count
	plan["unchanged"] = unchanged
	plan["localOnly"] = local_only
	plan["externalOnly"] = external_only
	plan["converged"] = converged
	plan["conflicts"] = conflicts
	plan["conflictCount"] = conflicts.size()
	plan["colourSamples"] = sample_count
	plan["colourUnchanged"] = colour_unchanged
	plan["colourLocalOnly"] = colour_local_only
	plan["colourExternalOnly"] = colour_external_only
	plan["colourConverged"] = colour_converged
	plan["colourConflicts"] = colour_conflicts
	plan["colourConflictCount"] = colour_conflicts.size()
	plan["heightRegions"] = height_regions["regions"]
	plan["heightConflictRegion"] = height_regions["assignment"]
	plan["heightRegionCount"] = int((height_regions["regions"] as Array).size())
	plan["colourRegions"] = colour_regions["regions"]
	plan["colourConflictRegion"] = colour_regions["assignment"]
	plan["colourRegionCount"] = int((colour_regions["regions"] as Array).size())
	plan["tileRegions"] = tile_regions["regions"]
	plan["tileConflictRegion"] = tile_regions["assignment"]
	plan["tileRegionCount"] = int((tile_regions["regions"] as Array).size())
	plan["coverageRegions"] = coverage_regions["regions"]
	plan["coverageConflictRegion"] = coverage_regions["assignment"]
	plan["coverageRegionCount"] = int((coverage_regions["regions"] as Array).size())
	plan["baselineColors"] = baseline_colors
	plan["localColors"] = local_colors
	plan["externalColors"] = external_colors
	plan["mergedColors"] = merged_colors
	plan["blockCount"] = block_count
	plan["tileUnchanged"] = tile_unchanged
	plan["tileLocalOnly"] = tile_local_only
	plan["tileExternalOnly"] = tile_external_only
	plan["tileConverged"] = tile_converged
	plan["tileConflicts"] = tile_conflicts
	plan["tileConflictCount"] = tile_conflicts.size()
	plan["tileBaseline"] = baseline_tiles
	plan["tileLocal"] = local_tiles
	plan["tileExternal"] = external_tiles
	plan["tileMerged"] = merged_tiles
	plan["weightUnchanged"] = weight_unchanged
	plan["weightLocalOnly"] = weight_local_only
	plan["weightExternalOnly"] = weight_external_only
	plan["weightConverged"] = weight_converged
	plan["weightConflicts"] = weight_conflicts
	plan["weightConflictCount"] = weight_conflicts.size()
	plan["weightBaseline"] = weight_baseline
	plan["weightLocal"] = weight_local
	plan["weightExternal"] = weight_external
	plan["weightMerged"] = weight_merged
	plan["baselineFiles"] = baseline_files
	plan["externalFiles"] = external_files
	plan["baselineIdentity"] = _identity(baseline_files)
	plan["externalIdentity"] = _identity(external_files)
	plan["documentId"] = int(document.document_id)
	plan["localRevision"] = int(document.edit_revision)
	plan["terrainName"] = terrain_name
	plan["terrainDimensions"] = base_terrain.dimensions
	plan["baselineHeights"] = baseline_heights.duplicate()
	plan["localHeights"] = local_heights
	plan["externalHeights"] = external_heights.duplicate()
	plan["merged"] = merged
	plan["externalBytes"] = external_terrain.original
	plan["externalOffsets"] = external_terrain.block_offsets
	for key in object_scope:
		if key == "ok" or key == "error":
			continue
		plan[key] = object_scope[key]
	plan["terrainOrigin"] = base_terrain.origin
	if conflicts.size() > 0 or colour_conflicts.size() > 0 or tile_conflicts.size() > 0 or weight_conflicts.size() > 0 \
			or int(plan.get("objectConflictCount", 0)) > 0 or int(plan.get("pathConflictCount", 0)) > 0:
		plan["state"] = STATE_CONFLICT
	elif external_only == 0 and converged == 0 and colour_external_only == 0 and colour_converged == 0 \
			and tile_external_only == 0 and tile_converged == 0 \
			and weight_external_only == 0 and weight_converged == 0 \
			and int(plan.get("objectExternalOnly", 0)) == 0 and int(plan.get("objectConverged", 0)) == 0 \
			and int(plan.get("objectExternalFieldMerged", 0)) == 0 \
			and int(plan.get("pathExternalOnly", 0)) == 0 and int(plan.get("pathConverged", 0)) == 0:
		# Local-only work is already its own merged result: there is no external
		# version to accept. The same holds for a completely unchanged package.
		# A changed file identity with equal decoded values is a distinct,
		# explicitly acceptable fact, never a silent adoption.
		if String(plan["externalIdentity"]) != String(plan["baselineIdentity"]):
			plan["identityOnly"] = true
			plan["state"] = STATE_IDENTITY_ONLY
		else:
			plan["state"] = STATE_UP_TO_DATE
	else:
		plan["state"] = STATE_READY
	return plan


static func _failure(result: Dictionary, message: String) -> Dictionary:
	result["ok"] = false
	result["error"] = message
	result["applied"] = false
	return result


## Strict canonical decision identity. A height decision is a non-negative sample
## index; a colour decision is exactly "c:<index>", a texture-lane decision is
## "t<0-3>:<block>", a coverage decision is "a<1-3>:<index>". Coerced forms
## ("12abc", "007", "+3", "C:4", floats, booleans, negative or out-of-range
## values) are refused so an ambiguous key can never authorize a different unit.
static func _decision_identity(raw: Variant, sample_count: int, block_count: int) -> Dictionary:
	if raw is int:
		var value := int(raw)
		if value < 0 or value >= sample_count:
			return {"ok": false, "error": "Merge decision sample %d is outside the terrain grid." % value}
		return {"ok": true, "kind": "height", "index": value, "key": value}
	if raw is String:
		var text := String(raw)
		if text.begins_with("c:"):
			var colour_index := _canonical_sample(text.substr(2), sample_count)
			if colour_index < 0:
				return {"ok": false, "error": "Merge decision colour identity '%s' is not a canonical c:<index> sample." % text}
			return {"ok": true, "kind": "colour", "index": colour_index, "key": "c:%d" % colour_index}
		if text.begins_with("t"):
			var t_colon := text.find(":")
			if t_colon <= 1:
				return {"ok": false, "error": "Merge decision tile identity '%s' is not a canonical t<lane>:<block> key." % text}
			var lane_text := text.substr(1, t_colon - 1)
			if lane_text.length() != 1 or lane_text.unicode_at(0) < 48 or lane_text.unicode_at(0) > 51:
				return {"ok": false, "error": "Merge decision tile lane '%s' is outside 0-3." % lane_text}
			var tile_block := _canonical_sample(text.substr(t_colon + 1), block_count)
			if tile_block < 0:
				return {"ok": false, "error": "Merge decision tile identity '%s' does not address an existing native block." % text}
			var lane := lane_text.to_int()
			return {"ok": true, "kind": "tile", "lane": lane, "index": tile_block, "key": "t%d:%d" % [lane, tile_block]}
		if text.begins_with("a"):
			var a_colon := text.find(":")
			if a_colon <= 1:
				return {"ok": false, "error": "Merge decision coverage identity '%s' is not a canonical a<lane>:<index> key." % text}
			var weight_lane_text := text.substr(1, a_colon - 1)
			if weight_lane_text.length() != 1 or weight_lane_text.unicode_at(0) < 49 or weight_lane_text.unicode_at(0) > 51:
				return {"ok": false, "error": "Merge decision coverage lane '%s' is outside 1-3." % weight_lane_text}
			var weight_index := _canonical_sample(text.substr(a_colon + 1), sample_count)
			if weight_index < 0:
				return {"ok": false, "error": "Merge decision coverage identity '%s' does not address an existing terrain sample." % text}
			var weight_lane := weight_lane_text.to_int()
			return {"ok": true, "kind": "weight", "lane": weight_lane, "index": weight_index, "key": "a%d:%d" % [weight_lane, weight_index]}
		var height_index := _canonical_sample(text, sample_count)
		if height_index < 0:
			return {"ok": false, "error": "Merge decision key '%s' is not a canonical sample index." % text}
		return {"ok": true, "kind": "height", "index": height_index, "key": height_index}
	return {"ok": false, "error": "Merge decision key has an unsupported type (%d)." % typeof(raw)}


## Canonical digits only: no sign, whitespace, padding, radix or suffix, and the
## value must address an existing sample.
static func _canonical_sample(text: String, sample_count: int) -> int:
	if text.is_empty() or text.length() > 10:
		return -1
	if text.length() > 1 and text.begins_with("0"):
		return -1
	for offset in text.length():
		var code := text.unicode_at(offset)
		if code < 48 or code > 57:
			return -1
	var value := text.to_int()
	if value < 0 or value >= sample_count:
		return -1
	return value


static func _canonical_text(key: Variant) -> String:
	if key is String:
		return "'%s'" % String(key)
	return str(int(key))


## Coverage plans are three per-lane byte arrays, one entry per native alpha
## lane. A skipped lane is an empty array on both sides; the comparison is exact
## so a covered or uncovered lane can never pass a stale revalidation.
static func _weight_plan_equal(a: Dictionary, b: Dictionary) -> bool:
	for key in ["weightBaseline", "weightLocal", "weightExternal"]:
		var left: Array = a.get(key, [])
		var right: Array = b.get(key, [])
		if left.size() != right.size():
			return false
		for lane in left.size():
			if (left[lane] as PackedByteArray) != (right[lane] as PackedByteArray):
				return false
	return true


## The candidate state is only committable when its captured BZN re-reads into
## exactly the path ids and object pointer ids the plan will install. This is a
## read-only check: the live document codec is untouched until the state passes.
static func _deleted_reference_problem(captured: Dictionary, bzn_name: String, deleted: Dictionary, final_table: Array) -> String:
	var bytes: PackedByteArray = BznText.binary(captured.get(bzn_name, PackedByteArray()))
	if bytes.is_empty() or deleted.is_empty():
		return ""
	var present := {}
	for raw_entry in final_table:
		present[int((raw_entry as Dictionary).get("flag8", 0))] = true
	var counts: Dictionary = PathCodec.new().pointer_counts(bytes)
	for raw_pid in deleted:
		var pid := int(raw_pid)
		var own_record := 1 if present.has(pid) else 0
		if int(counts.get(pid, 0)) > own_record:
			return "Cannot delete native object %d: another native record still references its pointer id." % pid
	return ""


static func _candidate_native_problem(captured: Dictionary, bzn_name: String, version: int, path_table: Array, object_table: Array) -> String:
	var bytes: PackedByteArray = captured.get(bzn_name, PackedByteArray())
	if bytes.is_empty():
		return "The merge candidate has no captured native BZN baseline."
	var codec := PathCodec.new()
	if not codec.read(bytes, version):
		return "The merge candidate's native path table does not parse."
	if codec.paths.size() != path_table.size():
		return "The merge candidate's path table does not match the planned path table."
	for index in codec.paths.size():
		if int((codec.paths[index] as Dictionary).get("id", 0)) != int((path_table[index] as Dictionary).get("id", 0)):
			return "The merge candidate's path identity differs from the planned path table."
	var reader := BznObjects.new()
	if not reader.read(bytes, version, codec.table_start):
		return "The merge candidate's native object table does not parse."
	if reader.objects.size() != object_table.size():
		return "The merge candidate's object table does not match the planned object table."
	for index in reader.objects.size():
		if int((reader.objects[index] as Dictionary).get("flag8", 0)) != int((object_table[index] as Dictionary).get("flag8", 0)):
			return "The merge candidate's object pointer identity differs from the planned table."
	return ""



## Composed render arrays for the editor-only comparison preview. The plan's
## one-sided merges are copied and the explicit decisions replace only their own
## conflict units; the document, its edit journal and its native bytes are never
## touched. Object/path decisions are not rasterized here (the Top View draws
## native markers separately); this covers Height, RGB, tile and coverage.
## One side of the four-way comparison. The document and its native bytes are
## never touched; these are the exact plan arrays for Original, Local or
## External, with that side's deleted objects removed.
## NS17 D2 (T-242): a composed preview is consumed read-only by the views
## (Top View and Terrain View duplicate it shallowly on apply and never
## write through it), so the side arrays can alias the plan without copying
## whole terrains per decision burst. The only mutation below is the
## deletion erase, which needs an owned objects dictionary: shallow-copy
## that map (values are immutable Transform3D/point arrays) and leave the
## large packed arrays and weights untouched.
static func _compose_side(plan: Dictionary, mode: String) -> Dictionary:
	var heights := PackedFloat32Array()
	var colours := PackedInt32Array()
	var tiles: Array = []
	var weights: Array = []
	var objects: Dictionary = {}
	var paths: Dictionary = {}
	var deleted: Array = []
	match mode:
		"original":
			heights = plan.get("baselineHeights", PackedFloat32Array())
			colours = plan.get("baselineColors", PackedInt32Array())
			tiles = plan.get("tileBaseline", [])
			weights = plan.get("weightBaseline", [])
			objects = (plan.get("objectBaseline", {}) as Dictionary).duplicate()
			paths = plan.get("pathBaseline", {})
		"local":
			heights = plan.get("localHeights", PackedFloat32Array())
			colours = plan.get("localColors", PackedInt32Array())
			tiles = plan.get("tileLocal", [])
			weights = plan.get("weightLocal", [])
			objects = (plan.get("objectLocal", {}) as Dictionary).duplicate()
			paths = plan.get("pathLocal", {})
		"external":
			heights = plan.get("externalHeights", PackedFloat32Array())
			colours = plan.get("externalColors", PackedInt32Array())
			tiles = plan.get("tileExternal", [])
			weights = plan.get("weightExternal", [])
			objects = (plan.get("objectExternal", {}) as Dictionary).duplicate()
			paths = plan.get("pathExternal", {})
		_:
			return {}
	if mode != "original":
		var deleted_map: Dictionary = plan.get("objectLocalDeleted" if mode == "local" else "objectExternalDeleted", {})
		for raw_pid in deleted_map.keys():
			var pid := int(raw_pid)
			objects.erase(pid)
			deleted.append(pid)
	var material_changed := false
	if mode != "original":
		var baseline_tiles: Array = plan.get("tileBaseline", [])
		if not tiles.is_empty() and tiles != baseline_tiles:
			material_changed = true
		var baseline_colors: PackedInt32Array = plan.get("baselineColors", PackedInt32Array())
		if colours != baseline_colors:
			material_changed = true
		var baseline_weights: Array = plan.get("weightBaseline", [])
		for lane in weights.size():
			var lane_bytes: PackedByteArray = weights[lane]
			if lane_bytes.is_empty():
				continue
			if lane < baseline_weights.size() and lane_bytes != (baseline_weights[lane] as PackedByteArray):
				material_changed = true
	return {
		"active": true,
		"heights": heights,
		"colors": colours,
		"tiles": tiles,
		"weights": weights,
		"objects": objects,
		"paths": paths,
		"deleted": deleted,
		"viewMode": mode,
		"materialChanged": material_changed,
	}


static func compose_visual(plan: Dictionary, decisions: Dictionary, view_mode: String = "composed") -> Dictionary:
	if plan.is_empty() or not bool(plan.get("ok", false)):
		return {}
	var mode := String(view_mode).to_lower()
	if mode == "original" or mode == "local" or mode == "external":
		return _compose_side(plan, mode)
	# NS17 D2 (T-242): sparse copy-on-write. The composed arrays alias the
	# plan until the first external decision actually writes a lane; a burst
	# of local decisions (the common case) then copies nothing. Views treat
	# the returned arrays as read-only (see _compose_side note).
	var heights: PackedFloat32Array = plan.get("merged", PackedFloat32Array())
	var heights_copied := false
	var external_heights: PackedFloat32Array = plan.get("externalHeights", PackedFloat32Array())
	for raw_key in plan.get("conflicts", []):
		var index := int(raw_key)
		if String(decisions.get(index, "")) == "external" and index >= 0 and index < external_heights.size():
			if not heights_copied:
				heights = heights.duplicate()
				heights_copied = true
			heights[index] = external_heights[index]
	var colours: PackedInt32Array = plan.get("mergedColors", PackedInt32Array())
	var colours_copied := false
	var external_colours: PackedInt32Array = plan.get("externalColors", PackedInt32Array())
	for raw_key in plan.get("colourConflicts", []):
		var index := int(raw_key)
		if String(decisions.get("c:%d" % index, "")) == "external" and index >= 0 and index < external_colours.size():
			if not colours_copied:
				colours = colours.duplicate()
				colours_copied = true
			colours[index] = external_colours[index]
	var tiles: Array = plan.get("tileMerged", [])
	var tiles_copied := false
	var external_tiles: Array = plan.get("tileExternal", [])
	for raw_key in plan.get("tileConflicts", []):
		var text := String(raw_key)
		var colon := text.find(":")
		var lane := int(text.substr(1, colon - 1))
		var block := int(text.substr(colon + 1))
		if String(decisions.get(raw_key, "")) == "external" and block >= 0 and block < external_tiles.size() and block < tiles.size():
			if not tiles_copied:
				tiles = tiles.duplicate()
				tiles_copied = true
			var shift := lane * 4
			var external_nibble := (int(external_tiles[block]) >> shift) & 15
			tiles[block] = (int(tiles[block]) & ~(15 << shift)) | (external_nibble << shift)
	var weights: Array = (plan.get("weightMerged", []) as Array).duplicate()
	var external_weights: Array = plan.get("weightExternal", [])
	for raw_key in plan.get("weightConflicts", []):
		var text := String(raw_key)
		var colon := text.find(":")
		var lane := int(text.substr(1, colon - 1))
		var index := int(text.substr(colon + 1))
		var lane_index := lane - 1
		if String(decisions.get(raw_key, "")) == "external" and lane_index >= 0 and lane_index < external_weights.size() and lane_index < weights.size():
			var external_bytes: PackedByteArray = external_weights[lane_index]
			var merged_bytes: PackedByteArray = (weights[lane_index] as PackedByteArray).duplicate()
			if index >= 0 and index < external_bytes.size() and index < merged_bytes.size():
				merged_bytes[index] = external_bytes[index]
				weights[lane_index] = merged_bytes
	# Native object transforms and path sequences: the merged tables already
	# compose one-sided changes; an explicit external field decision replaces
	# only that field. Deletion conflicts are not rasterized here.
	var objects := {}
	var object_merged: Dictionary = plan.get("objectMerged", {})
	for raw_pid in object_merged.keys():
		objects[int(raw_pid)] = object_merged[raw_pid]
	var object_external: Dictionary = plan.get("objectExternal", {})
	for raw_key in plan.get("objectConflicts", []):
		var text := String(raw_key)
		var colon := text.find(":")
		if colon < 0:
			continue
		var pid := int(text.substr(1, colon - 1))
		var field := text.substr(colon + 1)
		if String(decisions.get(raw_key, "")) != "external":
			continue
		var foreign_value: Variant = object_external.get(pid, null)
		if not foreign_value is Transform3D:
			continue
		var foreign := foreign_value as Transform3D
		var current := objects.get(pid, foreign) as Transform3D
		if field == "position":
			current.origin = foreign.origin
		elif field == "orientation":
			current.basis = foreign.basis
		else:
			continue
		objects[pid] = current
	var deleted: Array = []
	var local_deleted: Dictionary = plan.get("objectLocalDeleted", {})
	var external_deleted: Dictionary = plan.get("objectExternalDeleted", {})
	var object_local: Dictionary = plan.get("objectLocal", {})
	for raw_key in plan.get("objectConflicts", []):
		var text := String(raw_key)
		if not text.ends_with(":delete"):
			continue
		var pid := int(text.substr(1, text.length() - 8))
		var decision := String(decisions.get(raw_key, ""))
		if decision != "local" and decision != "external":
			continue
		var chosen_deleted: bool = local_deleted.has(pid) if decision == "local" else external_deleted.has(pid)
		if chosen_deleted:
			objects.erase(pid)
			deleted.append(pid)
		else:
			var keep: Variant = object_external.get(pid, object_local.get(pid, null))
			if keep is Transform3D:
				objects[pid] = keep
	var paths := {}
	var path_merged: Dictionary = plan.get("pathMerged", {})
	for raw_id in path_merged.keys():
		paths[int(raw_id)] = path_merged[raw_id]
	var path_external: Dictionary = plan.get("pathExternal", {})
	for raw_key in plan.get("pathConflicts", []):
		var text := String(raw_key)
		var colon := text.find(":")
		if colon < 0:
			continue
		var path_id := int(text.substr(1, colon - 1))
		if String(decisions.get(raw_key, "")) != "external":
			continue
		var foreign_points: Variant = path_external.get(path_id, null)
		if foreign_points is Array or foreign_points is PackedVector2Array:
			paths[path_id] = foreign_points
	var material_changed := false
	var baseline_tiles: Array = plan.get("tileBaseline", [])
	if not tiles.is_empty() and tiles != baseline_tiles:
		material_changed = true
	var baseline_colors: PackedInt32Array = plan.get("baselineColors", PackedInt32Array())
	if colours != baseline_colors:
		material_changed = true
	var baseline_weights: Array = plan.get("weightBaseline", [])
	for lane in weights.size():
		var lane_bytes: PackedByteArray = weights[lane]
		if lane_bytes.is_empty():
			continue
		if lane < baseline_weights.size() and lane_bytes != (baseline_weights[lane] as PackedByteArray):
			material_changed = true
	return {"active": true, "heights": heights, "colors": colours, "tiles": tiles, "weights": weights, "objects": objects, "paths": paths, "deleted": deleted, "viewMode": "composed", "materialChanged": material_changed}


## Applies a previously previewed merge as one undoable document transaction.
## Every conflict must carry an explicit "local" or "external" decision. An
## identity-only plan (equal decoded values, different native bytes) requires the
## explicit `accept_identity` acknowledgement. The commit revalidates baseline
## identity, local edit generation, both exact merged fields and the external
## subject; a stale preview or a failed precondition leaves the document intact.
static func commit(document: Object, plan: Dictionary, decisions: Dictionary = {}, accept_identity: bool = false) -> Dictionary:
	var result := {"ok": false, "error": "", "applied": false, "state": "", "identityOnly": false, "counts": {}}
	if document == null or plan.is_empty():
		return _failure(result, "Preview the merge before applying it.")
	var fresh := preview(document)
	if not bool(fresh.get("ok", false)):
		return _failure(result, String(fresh.get("error", "The external package cannot be merged.")))
	var fresh_state := String(fresh.get("state", ""))
	if fresh_state == STATE_UP_TO_DATE:
		return _failure(result, "The external package has no terrain or material change to merge.")
	if fresh_state == STATE_IDENTITY_ONLY and not accept_identity:
		return _failure(result, "The external package changed only its native file representation; confirm accepting the external identity explicitly.")
	if int(fresh.get("documentId", -1)) != int(plan.get("documentId", -2)):
		return _failure(result, "The merge preview belongs to another open document; preview the merge again in this document.")
	if String(fresh.get("baselineIdentity", "")) != String(plan.get("baselineIdentity", "")) \
			or String(fresh.get("externalIdentity", "")) != String(plan.get("externalIdentity", "")) \
			or int(fresh.get("localRevision", -1)) != int(plan.get("localRevision", -2)):
		return _failure(result, "The map or the document changed after the merge preview; preview the merge again.")
	# An exact field comparison catches a direct height mutation that did not
	# create a history entry; the revision alone is only a cheap first gate.
	if (fresh.get("localHeights", PackedFloat32Array()) as PackedFloat32Array) != (plan.get("localHeights", PackedFloat32Array()) as PackedFloat32Array):
		return _failure(result, "The local height field changed after the merge preview; preview the merge again.")
	if (fresh.get("baselineHeights", PackedFloat32Array()) as PackedFloat32Array) != (plan.get("baselineHeights", PackedFloat32Array()) as PackedFloat32Array):
		return _failure(result, "The documented baseline changed after the merge preview; preview the merge again.")
	# The colour channel needs the same exact revalidation as the height field:
	# a direct committed RGB write does not necessarily advance edit_revision.
	if (fresh.get("baselineColors", PackedInt32Array()) as PackedInt32Array) != (plan.get("baselineColors", PackedInt32Array()) as PackedInt32Array):
		return _failure(result, "The documented baseline colour channel changed after the merge preview; preview the merge again.")
	if (fresh.get("localColors", PackedInt32Array()) as PackedInt32Array) != (plan.get("localColors", PackedInt32Array()) as PackedInt32Array):
		return _failure(result, "The committed colour channel changed after the merge preview; preview the merge again.")
	# Tile-index and coverage edits are sparse committed state too: a direct
	# material write does not necessarily advance edit_revision, so the exact
	# decoded lanes are compared rather than trusted through the revision gate.
	if (fresh.get("tileBaseline", PackedInt32Array()) as PackedInt32Array) != (plan.get("tileBaseline", PackedInt32Array()) as PackedInt32Array) \
			or (fresh.get("tileLocal", PackedInt32Array()) as PackedInt32Array) != (plan.get("tileLocal", PackedInt32Array()) as PackedInt32Array) \
			or (fresh.get("tileExternal", PackedInt32Array()) as PackedInt32Array) != (plan.get("tileExternal", PackedInt32Array()) as PackedInt32Array):
		return _failure(result, "The tile-index channel changed after the merge preview; preview the merge again.")
	if not _weight_plan_equal(fresh, plan):
		return _failure(result, "The blending coverage changed after the merge preview; preview the merge again.")
	for field in ["objectBaseline", "objectLocal", "objectExternal", "objectMerged",
			"objectLocalDeleted", "objectExternalDeleted", "objectMergedDeleted",
			"objectBaseIndex", "objectOdf", "objectLabelLocal", "objectOdfLocal",
			"objectAdditionTemplates", "objectFieldMerged", "objectExternalFieldMerged",
			"baselineBznBytes",
			"pathBaseline", "pathLocal", "pathExternal", "pathMerged", "pathBaseIndex", "pathNames"]:
		if fresh.get(field) != plan.get(field):
			return _failure(result, "The object/path merge subject changed after the preview; preview the merge again.")
	if Array(fresh.get("objectConflicts", [])) != Array(plan.get("objectConflicts", [])) \
			or Array(fresh.get("pathConflicts", [])) != Array(plan.get("pathConflicts", [])):
		return _failure(result, "The object/path conflict set changed after the preview; preview the merge again.")
	var conflicts: Array = fresh.get("conflicts", [])
	var conflict_set := {}
	for index: int in conflicts:
		conflict_set[index] = true
	var colour_conflicts: Array = fresh.get("colourConflicts", [])
	var colour_conflict_set := {}
	for index: int in colour_conflicts:
		colour_conflict_set[index] = true
	var tile_conflicts: Array = fresh.get("tileConflicts", [])
	var tile_conflict_set := {}
	for key: String in tile_conflicts:
		tile_conflict_set[key] = true
	var weight_conflicts: Array = fresh.get("weightConflicts", [])
	var weight_conflict_set := {}
	for key: String in weight_conflicts:
		weight_conflict_set[key] = true
	var object_conflict_set := {}
	for key: String in fresh.get("objectConflicts", []):
		object_conflict_set[key] = true
	var path_conflict_set := {}
	for key: String in fresh.get("pathConflicts", []):
		path_conflict_set[key] = true
	var sample_count := int(fresh.get("samples", 0))
	var block_count := int(fresh.get("blockCount", 0))
	var normalized := {}
	for raw_key in decisions:
		if raw_key is String and (String(raw_key).begins_with("o") or String(raw_key).begins_with("p")):
			var native_key := String(raw_key)
			var native_ok := false
			if native_key.begins_with("o") and object_conflict_set.has(native_key):
				var pid_text := native_key.substr(1)
				var suffix := ""
				for candidate in [":delete", ":position", ":orientation"]:
					if pid_text.ends_with(candidate):
						suffix = candidate
						break
				if not suffix.is_empty():
					pid_text = pid_text.substr(0, pid_text.length() - suffix.length())
				native_ok = pid_text.is_valid_int()
			elif native_key.begins_with("p") and path_conflict_set.has(native_key) and native_key.ends_with(":points"):
				native_ok = native_key.substr(1, native_key.length() - 8).is_valid_int()
			var native_decision := String(decisions[raw_key])
			if not native_ok:
				return _failure(result, "A decision was supplied for '%s', which is not an object/path conflict." % native_key)
			if native_decision != "local" and native_decision != "external":
				return _failure(result, "A merge decision must be local or external.")
			normalized[native_key] = native_decision
			continue
		var identity := _decision_identity(raw_key, sample_count, block_count)
		if not bool(identity.get("ok", false)):
			return _failure(result, String(identity.get("error", "Invalid merge decision.")))
		var canonical: Variant = identity["key"]
		if normalized.has(canonical):
			return _failure(result, "Merge decision %s is supplied more than once; use one canonical identity." % _canonical_text(canonical))
		var decision := String(decisions[raw_key])
		if decision != "local" and decision != "external":
			return _failure(result, "A merge decision must be local or external.")
		var decision_index := int(identity["index"])
		var kind := String(identity["kind"])
		if kind == "height":
			if not conflict_set.has(decision_index):
				return _failure(result, "A decision was supplied for sample %d, which is not a height conflict." % decision_index)
		elif kind == "colour":
			if not colour_conflict_set.has(decision_index):
				return _failure(result, "A colour decision was supplied for sample %d, which is not in conflict." % decision_index)
		elif kind == "tile":
			if not tile_conflict_set.has(canonical):
				return _failure(result, "A tile decision was supplied for texture lane %d block %d, which is not in conflict." % [int(identity["lane"]), decision_index])
		elif not weight_conflict_set.has(canonical):
			return _failure(result, "A coverage decision was supplied for lane %d sample %d, which is not in conflict." % [int(identity["lane"]), decision_index])
		normalized[canonical] = decision
	var merged: PackedFloat32Array = fresh.get("merged", PackedFloat32Array())
	var local_heights: PackedFloat32Array = fresh.get("localHeights", PackedFloat32Array())
	var external_heights: PackedFloat32Array = fresh.get("externalHeights", PackedFloat32Array())
	for index: int in conflicts:
		var decision := String(normalized.get(index, ""))
		if decision != "local" and decision != "external":
			return _failure(result, "Sample %d still needs a local or external decision." % index)
		merged[index] = local_heights[index] if decision == "local" else external_heights[index]
	var local_colors: PackedInt32Array = fresh.get("localColors", PackedInt32Array())
	var external_colors: PackedInt32Array = fresh.get("externalColors", PackedInt32Array())
	var merged_colors: PackedInt32Array = fresh.get("mergedColors", PackedInt32Array())
	for index: int in colour_conflicts:
		var colour_decision := String(normalized.get("c:%d" % index, ""))
		if colour_decision != "local" and colour_decision != "external":
			return _failure(result, "Colour sample %d still needs a local or external decision." % index)
		merged_colors[index] = local_colors[index] if colour_decision == "local" else external_colors[index]
	var local_tiles: PackedInt32Array = fresh.get("tileLocal", PackedInt32Array())
	var external_tiles: PackedInt32Array = fresh.get("tileExternal", PackedInt32Array())
	var merged_tiles: PackedInt32Array = fresh.get("tileMerged", PackedInt32Array())
	for key: String in tile_conflicts:
		var tile_decision := String(normalized.get(key, ""))
		if tile_decision != "local" and tile_decision != "external":
			return _failure(result, "Texture lane %s still needs a local or external decision." % key)
		var tile_identity := _decision_identity(key, sample_count, block_count)
		var tile_lane := int(tile_identity["lane"])
		var tile_block := int(tile_identity["index"])
		var shift := tile_lane * 4
		var source_word := local_tiles[tile_block] if tile_decision == "local" else external_tiles[tile_block]
		merged_tiles[tile_block] = (merged_tiles[tile_block] & ~(15 << shift)) | (((int(source_word) >> shift) & 15) << shift)
	var local_weights: Array = fresh.get("weightLocal", [])
	var external_weights: Array = fresh.get("weightExternal", [])
	var merged_weights: Array = fresh.get("weightMerged", [])
	for key: String in weight_conflicts:
		var weight_decision := String(normalized.get(key, ""))
		if weight_decision != "local" and weight_decision != "external":
			return _failure(result, "Coverage sample %s still needs a local or external decision." % key)
		var weight_identity := _decision_identity(key, sample_count, block_count)
		var weight_lane := int(weight_identity["lane"]) - 1
		var weight_index := int(weight_identity["index"])
		var source_lane: PackedByteArray = local_weights[weight_lane] if weight_decision == "local" else external_weights[weight_lane]
		var merged_lane: PackedByteArray = merged_weights[weight_lane]
		merged_lane[weight_index] = source_lane[weight_index]
		merged_weights[weight_lane] = merged_lane
	var object_merged_final: Dictionary = (fresh.get("objectMerged", {}) as Dictionary).duplicate(true)
	var object_deleted_final: Dictionary = (fresh.get("objectMergedDeleted", {}) as Dictionary).duplicate(true)
	for raw_key: String in fresh.get("objectConflicts", []):
		var object_decision := String(normalized.get(raw_key, ""))
		if object_decision != "local" and object_decision != "external":
			return _failure(result, "Object conflict %s still needs a local or external decision." % raw_key)
		var pid_text := raw_key.substr(1)
		var field := ""
		for candidate in [":delete", ":position", ":orientation"]:
			if pid_text.ends_with(candidate):
				field = candidate
				pid_text = pid_text.substr(0, pid_text.length() - candidate.length())
				break
		var pid := int(pid_text)
		var baseline_map: Dictionary = fresh.get("objectBaseline", {})
		var local_map: Dictionary = fresh.get("objectLocal", {})
		var external_map: Dictionary = fresh.get("objectExternal", {})
		if field == ":delete":
			var local_gone: bool = (fresh.get("objectLocalDeleted", {}) as Dictionary).has(pid)
			var external_gone: bool = (fresh.get("objectExternalDeleted", {}) as Dictionary).has(pid)
			var chosen_deleted: bool = local_gone if object_decision == "local" else external_gone
			if chosen_deleted:
				object_deleted_final[pid] = true
				object_merged_final.erase(pid)
			else:
				# Keeping an object the external table deleted would have to insert a
				# new native record and re-bind its pointer identity; that is outside
				# this merge's supported scope, so refuse instead of silently dropping.
				if not external_map.has(pid):
					return _failure(result, "Keeping native object %d against an external deletion would re-insert its native pointer identity; that combination is outside the supported merge scope." % pid)
				object_deleted_final.erase(pid)
				object_merged_final[pid] = external_map[pid]
		elif field == ":position" or field == ":orientation":
			# The decision covers exactly one semantic unit; the independently
			# merged other field stays as preview computed it.
			var current: Transform3D = object_merged_final.get(pid, baseline_map.get(pid, Transform3D()))
			var picked_map: Dictionary = local_map if object_decision == "local" else external_map
			var picked: Transform3D = picked_map.get(pid, baseline_map.get(pid, Transform3D()))
			object_merged_final[pid] = Transform3D(current.basis, picked.origin) if field == ":position" else Transform3D(picked.basis, current.origin)
		else:
			var picked_map: Dictionary = local_map if object_decision == "local" else external_map
			object_merged_final[pid] = picked_map.get(pid, baseline_map.get(pid, Transform3D()))
	var path_merged_final: Dictionary = (fresh.get("pathMerged", {}) as Dictionary).duplicate(true)
	for raw_key: String in fresh.get("pathConflicts", []):
		var path_decision := String(normalized.get(raw_key, ""))
		if path_decision != "local" and path_decision != "external":
			return _failure(result, "Path conflict %s still needs a local or external decision." % raw_key)
		var path_id := int(raw_key.substr(1, raw_key.length() - 8))
		var picked_points: Array = (fresh.get("pathLocal", {}) as Dictionary).get(path_id, []) if path_decision == "local" else (fresh.get("pathExternal", {}) as Dictionary).get(path_id, [])
		path_merged_final[path_id] = picked_points
	# The merge must not widen the writable height range: the production setters
	# and the VRV reference editor both bound authored heights by the map's
	# granularity (32000 steps) and by the editor's absolute safety cap. Only a
	# value this merge would newly introduce is checked, so an existing native
	# sample above the authoring range is not rejected for an unrelated merge.
	var limit := minf(float(Document.MAX_EDITOR_ABS_HEIGHT), float(document.package.granularity) * 32000.0)
	var edits_after := {}
	for index in external_heights.size():
		var value := merged[index]
		if not is_finite(value):
			return _failure(result, "The merged height at sample %d is not finite." % index)
		if value != local_heights[index] and absf(value) > limit:
			return _failure(result, "The merged height at sample %d exceeds the native authoring range of %.2f m." % [index, limit])
		if value != external_heights[index]:
			edits_after[index] = value
	var terrain_name := String(fresh.get("terrainName", ""))
	var package: Object = document.package
	var color_edits_after := {}
	for index in merged_colors.size():
		var colour := merged_colors[index]
		if colour != external_colors[index]:
			color_edits_after[index] = colour
	var tile_edits_after := {}
	for block in merged_tiles.size():
		var merged_word := int(merged_tiles[block]) & 0xffff
		if merged_word != int(external_tiles[block]):
			tile_edits_after[block] = merged_word
	var weight_edits_after := {2: {}, 3: {}, 4: {}}
	for lane in 3:
		var merged_lane: PackedByteArray = merged_weights[lane] if lane < merged_weights.size() else PackedByteArray()
		var external_lane: PackedByteArray = external_weights[lane] if lane < external_weights.size() else PackedByteArray()
		for index in merged_lane.size():
			if merged_lane[index] != external_lane[index]:
				weight_edits_after[lane + 2][index] = merged_lane[index]
	var captured_after: Dictionary = package.original_members.duplicate()
	var captured_before: Dictionary = package.original_members.duplicate()
	if captured_after.has(terrain_name):
		captured_after[terrain_name] = fresh.get("externalBytes", PackedByteArray())
	var native_changed: bool = fresh.has("externalBznBytes") and not (fresh.get("externalBznBytes", PackedByteArray()) as PackedByteArray).is_empty()
	var baseline_bzn: PackedByteArray = fresh.get("baselineBznBytes", PackedByteArray())
	if not baseline_bzn.is_empty() and not captured_before.has(String(package.bzn_name)):
		# A verified live fallback is the immutable baseline for this transaction;
		# keep it so Undo can re-read the table it previewed against.
		captured_before[String(package.bzn_name)] = baseline_bzn
	if native_changed:
		# The adopted external member is the candidate baseline even when the
		# original capture omitted the BZN for budget or legacy reasons.
		captured_after[String(package.bzn_name)] = fresh.get("externalBznBytes", PackedByteArray())
	var object_edits_after := {}
	var object_removals_after := {}
	var object_label_edits_after: Dictionary = document.object_label_edits.duplicate(true)
	var object_odf_edits_after: Dictionary = document.object_odf_edits.duplicate(true)
	var object_additions_after: Array = document.object_additions.duplicate(true)
	var path_edits_after: Dictionary = document.path_edits.duplicate(true)
	var object_table_after: Array = package.objects.duplicate(true)
	var path_table_after: Array = package.path_codec.paths.duplicate(true)
	if not native_changed:
		object_edits_after = document.object_edits.duplicate(true)
		object_removals_after = document.object_removals.duplicate(true)
	else:
		var external_object_index: Dictionary = fresh.get("objectExternalIndex", {})
		var external_object_transforms: Dictionary = fresh.get("objectExternal", {})
		for raw_pid in object_merged_final:
			var merged_pid := int(raw_pid)
			var merged_base := int(external_object_index.get(merged_pid, -1))
			if merged_base < 0:
				continue
			var merged_transform: Transform3D = object_merged_final[raw_pid]
			var adopted_transform: Transform3D = external_object_transforms.get(merged_pid, Transform3D())
			if not _transform_equal(merged_transform, adopted_transform):
				object_edits_after[merged_base] = {"basis": merged_transform.basis, "position": merged_transform.origin}
		for raw_pid in external_object_index:
			var removed_pid := int(raw_pid)
			if object_deleted_final.has(removed_pid):
				object_removals_after[int(external_object_index[raw_pid])] = true
		# Re-express local label/ODF edits against the adopted external indices by
		# stable pointer id instead of the baseline array position. A deleted object
		# drops its edits with the object; nothing is silently rebound.
		object_label_edits_after = {}
		object_odf_edits_after = {}
		var external_table: Array = fresh.get("objectExternalTable", [])
		for raw_pid in fresh.get("objectLabelLocal", {}):
			var label_pid := int(raw_pid)
			var label_index := int(external_object_index.get(label_pid, -1))
			if label_index < 0 or object_deleted_final.has(label_pid) or label_index >= external_table.size():
				continue
			var label := String((fresh.get("objectLabelLocal", {}) as Dictionary)[raw_pid])
			if label != String((external_table[label_index] as Dictionary).get("label", "")):
				object_label_edits_after[label_index] = label
		for raw_pid in fresh.get("objectOdfLocal", {}):
			var odf_pid := int(raw_pid)
			var odf_index := int(external_object_index.get(odf_pid, -1))
			if odf_index < 0 or object_deleted_final.has(odf_pid) or odf_index >= external_table.size():
				continue
			var odf := String((fresh.get("objectOdfLocal", {}) as Dictionary)[raw_pid])
			if odf != String((external_table[odf_index] as Dictionary).get("odf", "")):
				object_odf_edits_after[odf_index] = odf
		# Local insertions keep their template record by pointer identity even when
		# the external package reordered or deleted other records.
		var baseline_index_to_pid := {}
		var object_base_index: Dictionary = fresh.get("objectBaseIndex", {})
		for raw_pid in object_base_index:
			baseline_index_to_pid[int(object_base_index[raw_pid])] = int(raw_pid)
		for slot in object_additions_after.size():
			var addition: Dictionary = object_additions_after[slot]
			if bool(addition.get("native_class", false)):
				continue
			var template_index := int(addition.get("template", -1))
			var template_pid := int(baseline_index_to_pid.get(template_index, -1))
			var adopted_template := int(external_object_index.get(template_pid, -1))
			if template_pid <= 0 or adopted_template < 0:
				return _failure(result, "Local object insertion %d refers to a baseline template that the external object table does not contain." % slot)
			addition["template"] = adopted_template
		# Rebuild every path edit from immutable local state and the stable path id.
		# Nothing is erased from and re-adopted into the same mutable dictionary, so
		# a two-way index exchange can never delete an edit transferred for another id.
		path_edits_after = {}
		var baseline_path_index_map: Dictionary = fresh.get("pathBaseIndex", {})
		var external_path_index_map: Dictionary = fresh.get("pathExternalIndex", {})
		var external_path_points: Dictionary = fresh.get("pathExternal", {})
		var external_path_table: Array = fresh.get("pathExternalTable", [])
		for raw_id in path_merged_final:
			var merged_path_id := int(raw_id)
			var baseline_path_index := int(baseline_path_index_map.get(merged_path_id, -1))
			var adopted_path_index := int(external_path_index_map.get(merged_path_id, -1))
			if adopted_path_index < 0 or adopted_path_index >= external_path_table.size():
				return _failure(result, "Merged native path id %d has no adopted external table slot." % merged_path_id)
			var adopted_points: PackedVector2Array = _packed_points(external_path_points.get(merged_path_id, []))
			var merged_points: PackedVector2Array = _packed_points(path_merged_final[raw_id])
			var adopted_path_entry: Dictionary = external_path_table[adopted_path_index]
			var current_path_edit: Dictionary = document.path_edits.get(baseline_path_index, {})
			var edit_name := String(current_path_edit.get("name", adopted_path_entry.get("name", "")))
			var edit_type := int(current_path_edit.get("type", adopted_path_entry.get("type", 0)))
			if _points_equal(merged_points, adopted_points) \
					and edit_name == String(adopted_path_entry.get("name", "")) \
					and edit_type == int(adopted_path_entry.get("type", 0)):
				continue
			path_edits_after[adopted_path_index] = {"id": merged_path_id, "name": edit_name, "points": merged_points, "type": edit_type}
		for raw_index in document.path_edits:
			var addition_index := int(raw_index)
			var addition_entry: Dictionary = document.path_edits[raw_index]
			var addition_id := int(addition_entry.get("id", -1))
			if addition_id <= 0:
				return _failure(result, "Local path edit %d does not name a stable native path id." % addition_index)
			if baseline_path_index_map.has(addition_id):
				continue
			if addition_index < external_path_table.size():
				return _failure(result, "Local path edit %d names no baseline path and collides with the adopted table." % addition_index)
			path_edits_after[addition_index] = addition_entry.duplicate(true)
		object_table_after = (fresh.get("objectExternalTable", []) as Array).duplicate(true)
		path_table_after = (fresh.get("pathExternalTable", []) as Array).duplicate(true)
	var change := {"merge_state": {
		"terrain": terrain_name,
		"base_before": document.base_heights.duplicate(),
		"base_after": external_heights.duplicate(),
		"edits_before": document.edits.duplicate(),
		"edits_after": edits_after,
		"color_edits_before": package.terrain.color_edits.duplicate(),
		"color_edits_after": color_edits_after,
		"tile_edits_before": package.terrain.tile_edits.duplicate(),
		"tile_edits_after": tile_edits_after,
		"weight_edits_before": package.terrain.weight_edits.duplicate(true),
		"weight_edits_after": weight_edits_after,
		"object_edits_before": document.object_edits.duplicate(true),
		"object_edits_after": object_edits_after,
		"object_removals_before": document.object_removals.duplicate(true),
		"object_removals_after": object_removals_after,
		"object_table_before": package.objects.duplicate(true),
		"object_table_after": object_table_after,
		"object_label_edits_before": document.object_label_edits.duplicate(true),
		"object_label_edits_after": object_label_edits_after,
		"object_odf_edits_before": document.object_odf_edits.duplicate(true),
		"object_odf_edits_after": object_odf_edits_after,
		"object_additions_before": document.object_additions.duplicate(true),
		"object_additions_after": object_additions_after,
		"path_edits_before": document.path_edits.duplicate(true),
		"path_edits_after": path_edits_after,
		"path_table_before": package.path_codec.paths.duplicate(true),
		"path_table_after": path_table_after,
		"original_before": package.terrain.original,
		"original_after": fresh.get("externalBytes", PackedByteArray()),
		"offsets_before": package.terrain.block_offsets.duplicate(),
		"offsets_after": fresh.get("externalOffsets", PackedInt32Array()),
		"files_before": package.files.duplicate(),
		"files_after": (fresh.get("externalFiles", {}) as Dictionary).duplicate(),
		"captured_before": captured_before,
		"captured_after": captured_after,
	}}
	# Verify the complete candidate native codec before history or document
	# mutation. A candidate that cannot re-read its own tables never becomes
	# undoable state, so a parse failure cannot leave stale offsets behind.
	if native_changed:
		var deletion_problem := _deleted_reference_problem(captured_after, String(package.bzn_name), object_deleted_final, object_table_after)
		if not deletion_problem.is_empty():
			return _failure(result, deletion_problem)
		var candidate_problem := _candidate_native_problem(captured_after, String(package.bzn_name), int(package.bzn_version), path_table_after, object_table_after)
		if not candidate_problem.is_empty():
			return _failure(result, candidate_problem)
	# The candidate is complete before mutation: push_history then applies the
	# whole state atomically, and Undo restores the pre-merge baseline identity.
	document.push_history(change)
	document.apply_merge_state(change["merge_state"], "after")
	result["ok"] = true
	result["applied"] = true
	result["state"] = fresh_state
	result["identityOnly"] = fresh_state == STATE_IDENTITY_ONLY
	result["documentId"] = int(document.document_id)
	result["counts"] = {
		"unchanged": int(fresh.get("unchanged", 0)),
		"localOnly": int(fresh.get("localOnly", 0)),
		"externalOnly": int(fresh.get("externalOnly", 0)),
		"converged": int(fresh.get("converged", 0)),
		"conflicts": int(fresh.get("conflictCount", 0)),
		"colourLocalOnly": int(fresh.get("colourLocalOnly", 0)),
		"colourExternalOnly": int(fresh.get("colourExternalOnly", 0)),
		"colourConverged": int(fresh.get("colourConverged", 0)),
		"colourConflicts": int(fresh.get("colourConflictCount", 0)),
		"tileLocalOnly": int(fresh.get("tileLocalOnly", 0)),
		"tileExternalOnly": int(fresh.get("tileExternalOnly", 0)),
		"tileConverged": int(fresh.get("tileConverged", 0)),
		"tileConflicts": int(fresh.get("tileConflictCount", 0)),
		"weightLocalOnly": int(fresh.get("weightLocalOnly", 0)),
		"weightExternalOnly": int(fresh.get("weightExternalOnly", 0)),
		"weightConverged": int(fresh.get("weightConverged", 0)),
		"weightConflicts": int(fresh.get("weightConflictCount", 0)),
	}
	return result
