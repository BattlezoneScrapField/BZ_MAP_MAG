extends RefCounted
## Non-destructive three-way merge of the native terrain height field and the
## committed RGB colour channel.
##
## The three inputs are the documented native baseline (the package identity the
## document opened with), the committed local state and the external package
## that is on disk now. Each sample follows the standard rule:
##   local == original    -> take external
##   external == original -> keep local
##   local == external    -> converge
##   otherwise            -> explicit conflict
##
## Scope is deliberately bounded. The committed height field and the committed
## direct colour edits are merged; the sculpt, shape, shader and procedural
## colour layers remain local deltas composed after the merge, so nothing is
## flattened. Every other package member and every remaining TER channel
## (blending weights, reserved lane, tile index and drawn material metadata)
## must keep its documented identity, otherwise the merge refuses instead of
## guessing. A preview never mutates the document or the source package; the
## commit revalidates the exact subject it previewed.

const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Document := preload("res://core/map_document.gd")

const STATE_UNSUPPORTED := "UNSUPPORTED"
const STATE_UP_TO_DATE := "UP_TO_DATE"
## The decoded height, colour and protected material values are all equivalent
## but the external native bytes differ (a uniform block expanded into its full
## representation, for example). Applying is a safe identity-only adoption.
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
		"heightConflictRegion": PackedInt32Array(),
		"colourConflictRegion": PackedInt32Array(),
		"heightRegionCount": 0,
		"colourRegionCount": 0,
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


## Human-readable name of a protected material channel. Only the height layer is
## merged; layer 1 is the RGB colour, layers 2-4 are material blending weights,
## layer 5 is reserved native data and layer 7 is the drawn material metadata, so
## all of them must stay equal.
static func _layer_label(layer: int) -> String:
	if layer == Terrain.Layer.COLOR:
		return "the colour channel"
	if layer >= 2 and layer <= 4:
		return "material blending weight lane %d" % layer
	if layer == 5:
		return "the reserved material lane"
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
## block's non-mergeable data is semantically identical. Layer 1 (colour) has its
## own three-way merge and is deliberately not part of this refusal check.
static func _changed_material_layer(base_terrain: Object, external_terrain: Object, block: int) -> String:
	for layer in range(2, Terrain.SIZES.size()):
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
	for name: String in baseline_files:
		if name == terrain_name:
			continue
		if String(external_files[name]) != String(baseline_files[name]):
			return _unsupported(plan, "External change to %s is outside the terrain merge scope. Only the .TER height and colour layers can be merged." % name)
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
			return _unsupported(plan, "External terrain changed %s (block %d); only the .TER height and colour layers are inside the supported merge scope." % [changed_layer, block])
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
	plan["baselineColors"] = baseline_colors
	plan["localColors"] = local_colors
	plan["externalColors"] = external_colors
	plan["mergedColors"] = merged_colors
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
	if conflicts.size() > 0 or colour_conflicts.size() > 0:
		plan["state"] = STATE_CONFLICT
	elif external_only == 0 and converged == 0 and colour_external_only == 0 and colour_converged == 0:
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
## index; its canonical decimal string is accepted only as an exact alias. A
## colour decision must be exactly "c:<index>". Coerced forms ("12abc", "007",
## "+3", "C:4", floats, booleans, negative or out-of-range values) are refused so
## an ambiguous key can never authorize a different sample.
static func _decision_identity(raw: Variant, sample_count: int) -> Dictionary:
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
		return _failure(result, "The external package has no terrain or colour change to merge.")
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
	var conflicts: Array = fresh.get("conflicts", [])
	var conflict_set := {}
	for index: int in conflicts:
		conflict_set[index] = true
	var colour_conflicts: Array = fresh.get("colourConflicts", [])
	var colour_conflict_set := {}
	for index: int in colour_conflicts:
		colour_conflict_set[index] = true
	var sample_count := int(fresh.get("samples", 0))
	var normalized := {}
	for raw_key in decisions:
		var identity := _decision_identity(raw_key, sample_count)
		if not bool(identity.get("ok", false)):
			return _failure(result, String(identity.get("error", "Invalid merge decision.")))
		var canonical: Variant = identity["key"]
		if normalized.has(canonical):
			return _failure(result, "Merge decision %s is supplied more than once; use one canonical identity." % _canonical_text(canonical))
		var decision := String(decisions[raw_key])
		if decision != "local" and decision != "external":
			return _failure(result, "A merge decision must be local or external.")
		var decision_index := int(identity["index"])
		if String(identity["kind"]) == "height":
			if not conflict_set.has(decision_index):
				return _failure(result, "A decision was supplied for sample %d, which is not a height conflict." % decision_index)
		elif not colour_conflict_set.has(decision_index):
			return _failure(result, "A colour decision was supplied for sample %d, which is not in conflict." % decision_index)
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
	var captured_after: Dictionary = package.original_members.duplicate()
	if captured_after.has(terrain_name):
		captured_after[terrain_name] = fresh.get("externalBytes", PackedByteArray())
	var change := {"merge_state": {
		"terrain": terrain_name,
		"base_before": document.base_heights.duplicate(),
		"base_after": external_heights.duplicate(),
		"edits_before": document.edits.duplicate(),
		"edits_after": edits_after,
		"color_edits_before": package.terrain.color_edits.duplicate(),
		"color_edits_after": color_edits_after,
		"original_before": package.terrain.original,
		"original_after": fresh.get("externalBytes", PackedByteArray()),
		"offsets_before": package.terrain.block_offsets.duplicate(),
		"offsets_after": fresh.get("externalOffsets", PackedInt32Array()),
		"files_before": package.files.duplicate(),
		"files_after": (fresh.get("externalFiles", {}) as Dictionary).duplicate(),
		"captured_before": package.original_members.duplicate(),
		"captured_after": captured_after,
	}}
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
	}
	return result
