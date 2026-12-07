extends SceneTree
## T-107 witness: merge memory and wall cost on representative map sizes.
##
## Creates a native flat map at 512x512, 1024x1024 and 2048x2048 samples,
## applies one local and one external height edit, previews, commits, undoes and
## redoes, and reports engine static peak plus the process peak working set at
## each size. This is measurement, not a pass/fail optimization gate: it makes
## the peak-memory objective visible instead of implied.

const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass the Brave BZN fixture and an existing scratch directory.")
		quit(2)
		return
	var brave := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	# A single size per process gives the exact peak for that grid; the no-arg
	# form is a cumulative upper bound and is kept for quick sweeps.
	if args.size() >= 3 and String(args[2]) == "dense":
		run_dense_case(brave, scratch, 512)
	else:
		var sizes: Array = [1024, 2048, 4096]
		if args.size() >= 3 and String(args[2]).is_valid_int():
			sizes = [int(args[2])]
		for size_m in sizes:
			run_case(brave, scratch, size_m)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


## Dense mixed Height/RGB/tile/coverage conflicts, repeated merges, undo-history
## growth and memory after the document is released. The earlier one-edit grid
## cases did not establish a dense or material-rich peak.
func run_dense_case(brave: String, scratch: String, size_m: int) -> void:
	var samples := size_m / int(Terrain.SPACING)
	var folder := scratch.path_join("dense-%d" % size_m)
	if DirAccess.dir_exists_absolute(folder):
		remove_folder(folder)
	var writer := Snapshots.new()
	check(writer.create_native_flat_map(brave, folder, size_m, 100.0), "the dense %d m flat map is created: %s" % [size_m, writer.error])
	if not DirAccess.dir_exists_absolute(folder):
		return
	var map_path := folder.path_join(brave.get_file())
	var document := Document.new()
	check(document.open(map_path), "the dense %d m map opens: %s" % [size_m, document.error])
	if document.package == null:
		return
	var terrain: Object = document.package.terrain
	var dims: Vector2i = terrain.dimensions
	var heights := {}
	var colours := {}
	var tiles := {}
	var weights := {}
	for index in range(0, dims.x * dims.y, 97):
		var base: float = terrain.heights[index]
		document.set_height(index, base + 2.0)
		heights[index] = base + 5.0
	for index in range(0, dims.x * dims.y, 131):
		var base_colour: int = terrain.source_material_value(Terrain.Layer.COLOR, index)
		document.apply_materials(Terrain.Layer.COLOR, {index: (base_colour ^ 0x010000) & 0xffffff})
		colours[index] = (base_colour ^ 0x020000) & 0xffffff
	var block_count: int = terrain.block_offsets.size() - 1
	for block in range(0, block_count, 5):
		var base_word: int = terrain.source_material_value(Terrain.Layer.TILES, block)
		var local_word := (base_word & ~15) | (((base_word & 15) ^ 1) & 15)
		var external_word := (base_word & ~15) | (((base_word & 15) ^ 2) & 15)
		document.apply_materials(Terrain.Layer.TILES, {block: local_word})
		tiles[block] = external_word
	# Coverage uses weight layer 3 (texture lane 2); the tile conflict above uses
	# lane 1, so the cross-channel dependency guard is not triggered.
	for index in range(0, dims.x * dims.y, 149):
		var base_weight: int = terrain.source_material_value(3, index)
		document.apply_materials(3, {index: mini(base_weight + 7, 255)})
		weights[index] = mini(base_weight + 13, 255)
	var ter_path := map_path.get_basename() + ".ter"
	var external_ter := Terrain.new()
	check(external_ter.decode(FileAccess.get_file_as_bytes(ter_path)), "the dense external TER decodes")
	var encoded := external_ter.encode(heights, colours, tiles, {3: weights})
	check(not encoded.is_empty(), "the dense external TER encodes")
	var handle := FileAccess.open(ter_path, FileAccess.WRITE)
	handle.store_buffer(encoded)
	handle.close()
	var t0 := Time.get_ticks_msec()
	var plan := SemanticMerge.preview(document)
	var t1 := Time.get_ticks_msec()
	check(bool(plan.get("ok", false)), "the dense merge preview succeeds: " + String(plan.get("error", "")))
	var height_conflicts: Array = plan.get("conflicts", [])
	var colour_conflicts: Array = plan.get("colourConflicts", [])
	var tile_conflicts: Array = plan.get("tileConflicts", [])
	var weight_conflicts: Array = plan.get("weightConflicts", [])
	check(height_conflicts.size() > 100 and colour_conflicts.size() > 100 and tile_conflicts.size() > 10 and weight_conflicts.size() > 10,
		"the dense fixture has height, colour, tile and coverage conflicts")
	var decisions := {}
	for key in height_conflicts:
		decisions[int(key)] = "local"
	for key in colour_conflicts:
		decisions["c:%d" % int(key)] = "local"
	for key in tile_conflicts:
		decisions[String(key)] = "local"
	for key in weight_conflicts:
		decisions[String(key)] = "local"
	var committed := SemanticMerge.commit(document, plan, decisions)
	var t2 := Time.get_ticks_msec()
	check(bool(committed.get("ok", false)), "the dense merge commits: " + String(committed.get("error", "")))
	var static_peak := Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0
	print("MEASURE dense size_m=%d samples=%d height_conflicts=%d colour_conflicts=%d tile_conflicts=%d weight_conflicts=%d static_peak_mib=%.1f peak_rss_mib=%.1f preview_ms=%d commit_ms=%d" % [
		size_m, dims.x * dims.y, height_conflicts.size(), colour_conflicts.size(), tile_conflicts.size(), weight_conflicts.size(),
		static_peak, peak_working_set_mib(), t1 - t0, t2 - t1])
	for cycle in [1, 2, 3]:
		document.undo()
		var cycle_plan := SemanticMerge.preview(document)
		if not bool(cycle_plan.get("ok", false)):
			check(false, "dense repeat %d preview succeeds: %s" % [cycle, String(cycle_plan.get("error", ""))])
			break
		var cycle_commit := SemanticMerge.commit(document, cycle_plan, decisions)
		check(bool(cycle_commit.get("ok", false)), "dense repeat %d commits: %s" % [cycle, String(cycle_commit.get("error", ""))])
		print("MEASURE repeat cycle=%d peak_rss_mib=%.1f static_peak_mib=%.1f" % [cycle, peak_working_set_mib(), Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0])
	# Undo-history growth: 500 height edits, then undo them all.
	var undo_before := current_rss_mib()
	for index in 500:
		document.set_height(index, document.package.terrain.heights[index] + 0.5)
	var undo_after_edits := current_rss_mib()
	for index in 500:
		document.undo()
	var undo_after_undo := current_rss_mib()
	print("MEASURE undo edits=500 rss_before_mib=%.1f rss_after_edits_mib=%.1f rss_after_undo_mib=%.1f" % [undo_before, undo_after_edits, undo_after_undo])
	# Closure: the document is released when the helper returns; report the RSS
	# after release. The allocator may retain peak pages, so this is a measurement
	# of the process state, not a promise that RSS returns to baseline.
	var closure_before := current_rss_mib()
	open_and_drop(brave)
	var closure_after := current_rss_mib()
	print("MEASURE closure rss_before_mib=%.1f rss_after_mib=%.1f" % [closure_before, closure_after])
	document = null


func open_and_drop(brave: String) -> void:
	var document := Document.new()
	document.open(brave)
	document = null


func current_rss_mib() -> float:
	var output: Array = []
	var status := OS.execute("powershell.exe", [
		"-NoProfile", "-Command",
		"(Get-Process -Id %d).WorkingSet64" % OS.get_process_id()
	], output, true)
	if status != 0 or output.is_empty():
		return -1.0
	var text := String(output[0]).strip_edges()
	if not text.is_valid_int():
		return -1.0
	return float(text.to_int()) / 1048576.0


func run_case(brave: String, scratch: String, size_m: int) -> void:
	var samples := size_m / int(Terrain.SPACING)
	var folder := scratch.path_join("flat-%d" % size_m)
	if DirAccess.dir_exists_absolute(folder):
		remove_folder(folder)
	var writer := Snapshots.new()
	check(writer.create_native_flat_map(brave, folder, size_m, 100.0), "the %d m flat map is created: %s" % [size_m, writer.error])
	if not DirAccess.dir_exists_absolute(folder):
		return
	var map_path := folder.path_join(brave.get_file())
	var document := Document.new()
	check(document.open(map_path), "the %d m map opens: %s" % [size_m, document.error])
	if document.package == null:
		return
	var terrain: Object = document.package.terrain
	var dims: Vector2i = terrain.dimensions
	check(dims == Vector2i(samples, samples), "the %d m map has %dx%d samples" % [size_m, samples, samples])
	if dims != Vector2i(samples, samples):
		return
	var center := (dims.x * dims.y) / 2 + dims.x / 2
	var external_index := center + 1
	var base_height: float = terrain.heights[center]
	document.set_height(center, base_height + 2.0)
	var ter_path := map_path.get_basename() + ".ter"
	var external_ter := Terrain.new()
	check(external_ter.decode(FileAccess.get_file_as_bytes(ter_path)), "the %d m external TER decodes" % size_m)
	var encoded := external_ter.encode({external_index: float(external_ter.heights[external_index]) + 3.0})
	check(not encoded.is_empty(), "the %d m external TER encodes" % size_m)
	var handle := FileAccess.open(ter_path, FileAccess.WRITE)
	handle.store_buffer(encoded)
	handle.close()
	var t0 := Time.get_ticks_msec()
	var plan := SemanticMerge.preview(document)
	var t1 := Time.get_ticks_msec()
	check(bool(plan.get("ok", false)), "the %d m merge preview succeeds: %s" % [size_m, String(plan.get("error", ""))])
	var committed := SemanticMerge.commit(document, plan)
	var t2 := Time.get_ticks_msec()
	check(bool(committed.get("ok", false)), "the %d m merge commits: %s" % [size_m, String(committed.get("error", ""))])
	document.undo()
	var t3 := Time.get_ticks_msec()
	document.redo()
	var t4 := Time.get_ticks_msec()
	var static_peak := Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0
	print("MEASURE size_m=%d samples=%d static_peak_mib=%.1f peak_rss_mib=%.1f preview_ms=%d commit_ms=%d undo_ms=%d redo_ms=%d" % [
		size_m, samples, static_peak, peak_working_set_mib(), t1 - t0, t2 - t1, t3 - t2, t4 - t3])


func peak_working_set_mib() -> float:
	var output: Array = []
	var status := OS.execute("powershell.exe", [
		"-NoProfile", "-Command",
		"(Get-Process -Id %d).PeakWorkingSet64" % OS.get_process_id()
	], output, true)
	if status != 0 or output.is_empty():
		return -1.0
	var text := String(output[0]).strip_edges()
	if not text.is_valid_int():
		return -1.0
	return float(text.to_int()) / 1048576.0


func remove_folder(path: String) -> void:
	for name in DirAccess.get_directories_at(path):
		remove_folder(path.path_join(name))
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)
