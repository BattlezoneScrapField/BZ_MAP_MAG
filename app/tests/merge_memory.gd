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
	var sizes: Array = [1024, 2048, 4096]
	if args.size() >= 3 and String(args[2]).is_valid_int():
		sizes = [int(args[2])]
	for size_m in sizes:
		run_case(brave, scratch, size_m)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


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
