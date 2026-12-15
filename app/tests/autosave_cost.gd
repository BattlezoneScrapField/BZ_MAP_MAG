extends SceneTree
## NS22 Wave B (F87-06): full autosave transaction cost profiler.
##
## Standalone measurement harness (not an acceptance oracle): it publishes a
## real recovery snapshot of a large 1024x1024 map three times per condition
## and prints the measured cost of every phase of the transaction:
## precheck, source identity verification, dirty-state snapshot (terrain
## heights, terrain materials, objects, paths, water, layers), Node draft
## preservation, content fingerprinting, baseline encode/classify/identity,
## JSON serialization (no compression is used), staging write + read-back,
## sidecar blob write/publish, artifact publication, reopen verification,
## manifest, retention (prune), lock acquisition/release, and the total
## main-thread blocking time of publish().
##
## Usage:
##   godot --headless --path app --script res://tests/autosave_cost.gd -- <brave_bzn> <scratch>

const Document := preload("res://core/map_document.gd")
const Store := preload("res://core/autosave_store.gd")
const Graph := preload("res://nodes/height_graph.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")

var failures := 0
var brave_path := ""
var scratch := ""


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> bool:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)
	return condition


func copy_package(source: String, target: String) -> String:
	DirAccess.make_dir_recursive_absolute(target)
	var stem := source.get_file().get_basename().to_lower()
	for name in DirAccess.get_files_at(source.get_base_dir()):
		if name.to_lower().get_basename() != stem and name.to_lower() != stem + "_load.dds":
			continue
		var copied := FileAccess.open(target.path_join(name), FileAccess.WRITE)
		copied.store_buffer(FileAccess.get_file_as_bytes(source.get_base_dir().path_join(name)))
		copied.close()
	return target


func record_members(folder: String) -> Dictionary:
	var bytes := {}
	for name in DirAccess.get_files_at(folder):
		bytes[name] = FileAccess.get_file_as_bytes(folder.path_join(name))
	return bytes


func _median(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	if sorted.is_empty():
		return 0.0
	return float(sorted[sorted.size() / 2])


func build_draft(layer_count: int) -> Dictionary:
	var working := []
	var uids := []
	var base := Graph.layer()
	for index in layer_count:
		var layer: Dictionary = base.duplicate(true)
		layer["seed"] = 42.0 + float(index)
		layer["scale"] = 20.0 + float(index)
		working.append(layer)
		uids.append(index + 1)
	return {
		"revision": 7,
		"working": working,
		"workingUids": uids,
		"baseLayers": [base.duplicate(true)],
		"baseUids": [1],
		"baseLayerRevision": 1,
		"selected": 0,
	}


func build_edits(doc: Document, scenario: String) -> void:
	var terrain: Variant = doc.package.terrain
	var count: int = terrain.dimensions.x * terrain.dimensions.y
	if scenario == "light":
		doc.begin_stroke()
		doc.dab(Vector2(float(terrain.dimensions.x) * 0.5, float(terrain.dimensions.y) * 0.5), 48.0, 24.0)
		doc.end_stroke()
		doc.begin_stroke()
		doc.dab(Vector2(float(terrain.dimensions.x) * 0.6, float(terrain.dimensions.y) * 0.4), 24.0, 12.0)
		doc.end_stroke()
		for index in 256:
			var lane: int = index % count
			terrain.color_edits[lane] = (terrain.source_material_value(Terrain.Layer.COLOR, lane) ^ 0x1537b3) & 0xffffff
		for block in 32:
			terrain.tile_edits[block] = (terrain.source_material_value(Terrain.Layer.TILES, block) ^ 0x0001) & 0xffff
		for index in 128:
			var lane: int = index % count
			terrain.weight_edits[2][lane] = (terrain.source_material_value(2, lane) + 1) % 256
		doc.add_sculpt_layer()
		doc.add_color_layer()
		if doc.object_count() > 0:
			var moved: Transform3D = doc.object_transform(0)
			doc.set_object_transform(0, Transform3D(moved.basis, moved.origin + Vector3(1.0, 0.0, 0.0)))
	elif scenario == "heavy":
		var height_count: int = mini(count, 262144)
		for index in height_count:
			doc.set_height(index, 100.0 + float(index % 7) * 0.1)
		var color_count: int = mini(count, 65536)
		for index in color_count:
			var source_color: int = terrain.source_material_value(Terrain.Layer.COLOR, index)
			terrain.color_edits[index] = (source_color ^ 0x5a5a5a) & 0xffffff
		var tile_count: int = mini(terrain.block_offsets.size() - 1, 4096)
		for index in tile_count:
			var source_tile: int = terrain.source_material_value(Terrain.Layer.TILES, index)
			terrain.tile_edits[index] = (source_tile ^ 0x0001) & 0xffff
		for index in 65536:
			var lane: int = index % count
			terrain.weight_edits[2][lane] = (terrain.source_material_value(2, lane) + 1) % 256
		for index in 32768:
			var lane: int = index % count
			terrain.weight_edits[3][lane] = (terrain.source_material_value(3, lane) + 1) % 256
		for index in 16384:
			var lane: int = index % count
			terrain.weight_edits[4][lane] = (terrain.source_material_value(4, lane) + 1) % 256
		var points := PackedVector2Array()
		for point in 48:
			points.push_back(Vector2(float(point) * 4.0, float(point) * 3.0))
		doc.path_edits[0] = {"name": "autosave-cost-path", "type": 0, "points": points, "id": 4242}
		var object_total: int = doc.object_count()
		for view in mini(object_total, 64):
			var transform: Transform3D = doc.object_transform(view)
			doc.set_object_transform(view, Transform3D(transform.basis, transform.origin + Vector3(0.0, 1.0, 0.0)))
		for layer in 4:
			doc.add_sculpt_layer()
			doc.add_color_layer()
		if not doc.water_heights.has(0):
			doc.water_heights[0] = 5.0
		for block in 64:
			if not doc.water_edits.has(0):
				doc.water_edits[0] = {}
			doc.water_edits[0][block] = true


func run_scenario(family_file: String, scenario: String, draft_layers: int, draft_source: Dictionary) -> void:
	var doc := Document.new()
	if not check(doc.open(family_file), "open fixture for scenario " + scenario):
		return
	build_edits(doc, scenario)
	var draft := {}
	var draft_build_ms := 0.0
	if draft_layers > 0:
		var draft_start := Time.get_ticks_usec()
		draft = draft_source.duplicate(true)
		draft_build_ms = float(Time.get_ticks_usec() - draft_start) / 1000.0
	var root := scratch.path_join("store-" + scenario)
	var source_before := record_members(family_file.get_base_dir())
	var phases := {}
	var samples := {}
	var wall_samples := []
	var slot_paths := []
	for rep in 3:
		var profile := {}
		var start := Time.get_ticks_usec()
		var store := Store.new()
		var slot: String = store.publish(doc, root, 3, draft, 240, profile)
		var wall_ms := float(Time.get_ticks_usec() - start) / 1000.0
		check(not slot.is_empty(), "scenario %s rep %d publishes a slot: %s" % [scenario, rep, store.error])
		if slot.is_empty():
			return
		slot_paths.append(slot)
		wall_samples.append(wall_ms)
		profile["wall_publish_ms_x1000"] = int(wall_ms * 1000.0)
		if rep > 0:
			for key: String in profile:
				if not samples.has(key):
					samples[key] = []
				(samples[key] as Array).append(float(profile[key]))
		for key: String in profile:
			phases[key] = profile[key]
		var probe := Document.new()
		var reopened: bool = probe.open(slot)
		check(reopened and probe.edits.size() == doc.edits.size(),
			"scenario %s rep %d slot reopens with the exact edit count" % [scenario, rep])
		print("AUTOSAVE_COST raw scenario=%s rep=%d phase=publish_wall_ms value=%.3f" % [scenario, rep, wall_ms])
		for key: String in profile:
			if key == "publish_total":
				continue
			print("AUTOSAVE_COST raw scenario=%s rep=%d phase=%s value=%.3f" % [scenario, rep, key, float(profile[key]) / 1000.0])
		check(int(profile.get("publish_total", 0)) > 0, "profile records total publish time")
	# NS22 F87-06: the production editor path prepares an immutable snapshot on
	# the UI thread and publishes it on a background worker. Measure the UI
	# blocking part separately and prove save/recovery parity against the
	# synchronous path (identical recovered state).
	var prep_store := Store.new()
	var prep_start := Time.get_ticks_usec()
	var prepared: Dictionary = prep_store.prepare(doc, scratch.path_join("store-async-" + scenario), 3, draft)
	var prepare_ms := float(Time.get_ticks_usec() - prep_start) / 1000.0
	check(not prepared.is_empty(), "scenario %s prepares an immutable snapshot: %s" % [scenario, prep_store.error])
	var bg_start := Time.get_ticks_usec()
	var async_slot: String = prep_store.publish_prepared(prepared, 240)
	var background_ms := float(Time.get_ticks_usec() - bg_start) / 1000.0
	check(not async_slot.is_empty(), "scenario %s background-prepared snapshot publishes: %s" % [scenario, prep_store.error])
	var sync_probe := Document.new()
	var async_probe := Document.new()
	check(sync_probe.open(slot_paths[2]) and async_probe.open(async_slot), "scenario %s both paths reopen" % scenario)
	var sync_fp: String = RecoveryState.fingerprint(RecoveryState.state_record(sync_probe))
	var async_fp: String = RecoveryState.fingerprint(RecoveryState.state_record(async_probe))
	check(sync_fp == async_fp and sync_probe.edits.size() == async_probe.edits.size(),
		"scenario %s async and sync publications recover identical state" % scenario)
	print("AUTOSAVE_COST summary scenario=%s phase=prepare_main_thread_ms median_ms=%.3f" % [scenario, prepare_ms])
	print("AUTOSAVE_COST summary scenario=%s phase=background_publish_ms median_ms=%.3f" % [scenario, background_ms])
	# Source bytes never change through any autosave transaction.
	var source_after := record_members(family_file.get_base_dir())
	check(source_after == source_before, "scenario %s leaves source package bytes identical" % scenario)
	check(slot_paths.size() == 3, "scenario %s published three measured slots" % scenario)
	print("AUTOSAVE_COST summary scenario=%s draft_build_ms=%.3f slots=%d" % [scenario, draft_build_ms, slot_paths.size()])
	for key: String in samples:
		var values: Array = samples[key]
		var mn: float = values.min()
		var mx: float = values.max()
		var med := _median(values)
		var scale := 1.0 if key == "wall_publish_ms_x1000" else 1000.0
		var label := "publish_wall_ms" if key == "wall_publish_ms_x1000" else key
		if key == "wall_publish_ms_x1000":
			var wall_min: float = float(wall_samples.min())
			var wall_max: float = float(wall_samples.max())
			print("AUTOSAVE_COST summary scenario=%s phase=%s median_ms=%.3f min_ms=%.3f max_ms=%.3f n=%d" % [scenario, label, wall_samples[1], wall_min, wall_max, wall_samples.size()])
		else:
			print("AUTOSAVE_COST summary scenario=%s phase=%s median_ms=%.3f min_ms=%.3f max_ms=%.3f n=%d" % [scenario, label, med / scale, mn / scale, mx / scale, values.size()])


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass the Brave BZN fixture and a scratch directory.")
		quit(2)
		return
	brave_path = args[0]
	scratch = args[1]
	DirAccess.make_dir_recursive_absolute(scratch)
	var family := copy_package(brave_path, scratch.path_join("proj"))
	var family_file := family.path_join(brave_path.get_file())
	print("AUTOSAVE_COST fixture=%s" % brave_path.get_file())
	run_scenario(family_file, "clean", 0, {})
	run_scenario(family_file, "light", 0, {})
	var heavy_draft := build_draft(8)
	run_scenario(family_file, "heavy", 8, heavy_draft)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
