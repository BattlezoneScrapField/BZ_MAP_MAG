extends SceneTree
## T-82 Wave C benchmark: cold and warm static-Wire activation on a real GPU.
##
## SRC-036 asks for measured request latency, time to first visible chunk, total
## completion, P50/P95/P99/max frame time, CPU and GPU memory, and memory after
## disable, release and document switch on 512², 1024² and 2048² terrain.
## Steady-state scenarios use 24 warmup + 240 measured frames; construction is
## measured frame by frame because it is a bounded multi-frame job.
##
## Usage (real GPU, VSync off, 1280x720):
##   godot --path app --resolution 1280x720 --script res://tests/t82_wire_bench.gd
##
## Targets are reported separately from the structural assertions: a host that
## misses a target prints MISS, so the number stays visible instead of being
## silently folded into PASS.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

const SIDES := [512, 1024, 2048]
const PITCH_STEP := 1  # static 2 m
const WARMUP_FRAMES := 24
const MEASURED_FRAMES := 240
const TARGET_REQUEST_MS := 50.0
const TARGET_FIRST_VISIBLE_MS := 100.0
const TARGET_P95_MS := 33.3
const TARGET_MAX_MS := 100.0
const GUARD_MAX_FRAME_MS := 150.0

var failures := 0
var metrics: Array[String] = []


func _initialize() -> void:
	call_deferred("run")
	create_timer(900.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _make_doc(side: int) -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(side, side)
	terrain.origin = Vector2i(-side / 2, -side / 2)
	terrain.heights.resize(side * side)
	for z in side:
		var fz := float(z) * 0.013
		var row := z * side
		for x in side:
			var fx := float(x) * 0.017
			terrain.heights[row + x] = 100.0 + sin(fx) * cos(fz) * 26.0 + sin(fx * 3.7 + fz * 2.1) * 9.0 + cos(fz * 0.6) * 18.0
	terrain.min_height = 40.0
	terrain.max_height = 170.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _drain_lod(view) -> void:
	for _i in 512:
		if view.lod_queue.is_empty():
			break
		view.step_lod_queue(128)


func _wire_active(view) -> bool:
	return view.has_method("wire_build_active") and bool(view.wire_build_active())


func _visible_wire_count(view) -> int:
	var count := 0
	for start: Vector2i in view.wire_meshes:
		var inst: MeshInstance3D = view.wire_meshes[start]
		if inst.mesh != null and inst.visible:
			count += 1
	return count


func _drain_wire(view) -> Dictionary:
	var times: Array[float] = []
	var first_visible_ms := -1.0
	var total_ms := 0.0
	while _wire_active(view) and times.size() < 900:
		var started := Time.get_ticks_usec()
		await process_frame
		var dt := float(Time.get_ticks_usec() - started) / 1000.0
		times.append(dt)
		total_ms += dt
		if first_visible_ms < 0.0 and _visible_wire_count(view) > 0:
			first_visible_ms = total_ms
	_drain_lod(view)
	return {"times": times, "first_visible_ms": first_visible_ms, "total_ms": total_ms}


func _measure_steady(frames: int) -> Dictionary:
	var times: Array[float] = []
	for _i in WARMUP_FRAMES:
		await process_frame
	for _i in frames:
		var started := Time.get_ticks_usec()
		await process_frame
		times.append(float(Time.get_ticks_usec() - started) / 1000.0)
	return _stats(times)


func _stats(times: Array[float]) -> Dictionary:
	if times.is_empty():
		return {"p50": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0, "avg": 0.0}
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in sorted:
		total += t
	var last := sorted.size() - 1
	return {
		"p50": sorted[int(round(float(last) * 0.50))],
		"p95": sorted[int(round(float(last) * 0.95))],
		"p99": sorted[int(round(float(last) * 0.99))],
		"max": sorted[last],
		"avg": total / float(sorted.size()),
	}


func _static_mem_mb() -> float:
	return float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)


func _video_mem_mb() -> float:
	var info := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	return float(info) / (1024.0 * 1024.0)


func _target(label: String, value: float, limit: float, unit: String = "ms") -> void:
	var state := "HIT" if value <= limit else "MISS"
	metrics.append("TARGET %s %s value=%.2f%s limit=%.1f%s" % [label, state, value, unit, limit, unit])


func _bench_pipeline(editor) -> void:
	# The first Wire activation in a process pays the one-time material/pipeline
	# compile and the first mesh upload. That cost belongs to the engine, not to a
	# map size, so it is measured once and reported separately instead of being
	# hidden inside the 512² cold figure.
	var view = editor.scene_view
	var doc := _make_doc(256)
	view.document = doc
	view.bind(doc)
	_drain_lod(view)
	editor.set_wire_grid_step(PITCH_STEP, false)
	var started := Time.get_ticks_usec()
	editor.show_wire(true)
	var request_ms := float(Time.get_ticks_usec() - started) / 1000.0
	var stats: Dictionary = await _drain_wire(view)
	var times: Array[float] = stats["times"]
	check(request_ms < GUARD_MAX_FRAME_MS, "pipeline: first request returns without a synchronous build (%.1f ms)" % request_ms)
	check(_visible_wire_count(view) > 0, "pipeline: the warmup activation produced visible wire")
	metrics.append("METRIC pipeline_first_activation chunks=%d request_ms=%.2f frames=%d first_visible_ms=%.1f total_ms=%.1f max_frame_ms=%.2f" % [
		int(view.meshes.size()), request_ms, times.size(), float(stats["first_visible_ms"]),
		float(stats["total_ms"]), float(_stats(times)["max"])])
	_target("pipeline_first_activation_max", float(_stats(times)["max"]), TARGET_MAX_MS)
	editor.show_wire(false)
	if view.has_method("release_wire_cache"):
		view.release_wire_cache()
	view.document = null
	view.bind(null)
	doc = null
	await process_frame


func _bench_side(editor, side: int) -> void:
	var view = editor.scene_view
	var doc := _make_doc(side)
	view.document = doc
	view.bind(doc)
	_drain_lod(view)
	var chunks: int = view.meshes.size()

	editor.set_wire_grid_step(PITCH_STEP, false)
	var static_mem_before := _static_mem_mb()
	var video_mem_before := _video_mem_mb()

	# Cold activation: nothing cached for this document.
	var started := Time.get_ticks_usec()
	editor.show_wire(true)
	var request_ms := float(Time.get_ticks_usec() - started) / 1000.0
	var cold: Dictionary = await _drain_wire(view)
	var cold_times: Array[float] = cold["times"]
	var cold_stats := _stats(cold_times)
	var built_count := _visible_wire_count(view)

	check(request_ms < GUARD_MAX_FRAME_MS,
		"%d: cold Wire request returns without a synchronous full build (%.1f ms)" % [side, request_ms])
	check(chunks > 0 and built_count == chunks,
		"%d: cold build covers every chunk (%d of %d)" % [side, built_count, chunks])
	check(cold_times.size() > 1,
		"%d: cold build is spread over multiple frames (%d)" % [side, cold_times.size()])
	check(float(cold_stats["max"]) < GUARD_MAX_FRAME_MS,
		"%d: cold build worst frame stays under the coarse guard (%.1f ms)" % [side, float(cold_stats["max"])])
	check(int(cold["first_visible_ms"] >= 0.0 and float(cold["first_visible_ms"]) < TARGET_FIRST_VISIBLE_MS),
		"%d: cold first visible chunk under the proposed target (%.1f ms)" % [side, float(cold["first_visible_ms"])])

	var video_mem_built := _video_mem_mb()
	var steady_wire_on := await _measure_steady(MEASURED_FRAMES)

	editor.show_wire(false)
	var visible_after_disable := _visible_wire_count(view)
	check(visible_after_disable == 0, "%d: disabling hides every wire mesh (%d visible)" % [side, visible_after_disable])
	var video_mem_disabled := _video_mem_mb()
	var static_mem_disabled := _static_mem_mb()
	var steady_wire_off := await _measure_steady(MEASURED_FRAMES)

	# Warm activation: the document-scoped cache is still populated.
	started = Time.get_ticks_usec()
	editor.show_wire(true)
	var warm_request_ms := float(Time.get_ticks_usec() - started) / 1000.0
	var warm: Dictionary = await _drain_wire(view)
	var warm_stats := _stats(warm["times"])
	check(chunks == int(view.wire_meshes.size()),
		"%d: repeated enable keeps the cache bounded to one mesh per chunk (%d)" % [side, int(view.wire_meshes.size())])
	check(warm_request_ms < GUARD_MAX_FRAME_MS,
		"%d: warm Wire request returns without a full rebuild (%.1f ms)" % [side, warm_request_ms])

	# Cache release and document switch.
	editor.show_wire(false)
	if view.has_method("release_wire_cache"):
		view.release_wire_cache()
	var released := int(view.wire_meshes.size()) == 0
	check(released, "%d: release_wire_cache frees the retained wire meshes" % side)
	var static_mem_released := _static_mem_mb()
	var video_mem_released := _video_mem_mb()
	view.document = null
	view.bind(null)
	doc = null
	await process_frame
	_drain_lod(view)
	var static_mem_switched := _static_mem_mb()

	metrics.append("METRIC side=%d chunks=%d cold_request_ms=%.2f cold_frames=%d cold_first_visible_ms=%.1f cold_total_ms=%.1f cold_p50=%.2f cold_p95=%.2f cold_p99=%.2f cold_max=%.2f" % [
		side, chunks, request_ms, cold_times.size(), float(cold["first_visible_ms"]),
		float(cold["total_ms"]), float(cold_stats["p50"]), float(cold_stats["p95"]),
		float(cold_stats["p99"]), float(cold_stats["max"])])
	metrics.append("METRIC side=%d warm_request_ms=%.2f warm_frames=%d warm_first_visible_ms=%.1f warm_total_ms=%.1f warm_p50=%.2f warm_p95=%.2f warm_p99=%.2f warm_max=%.2f" % [
		side, warm_request_ms, (warm["times"] as Array).size(), float(warm["first_visible_ms"]),
		float(warm["total_ms"]), float(warm_stats["p50"]), float(warm_stats["p95"]),
		float(warm_stats["p99"]), float(warm_stats["max"])])
	metrics.append("METRIC side=%d steady_wire_on p50=%.2f p95=%.2f p99=%.2f max=%.2f avg=%.2f" % [
		side, float(steady_wire_on["p50"]), float(steady_wire_on["p95"]),
		float(steady_wire_on["p99"]), float(steady_wire_on["max"]), float(steady_wire_on["avg"])])
	metrics.append("METRIC side=%d steady_wire_off p50=%.2f p95=%.2f p99=%.2f max=%.2f avg=%.2f" % [
		side, float(steady_wire_off["p50"]), float(steady_wire_off["p95"]),
		float(steady_wire_off["p99"]), float(steady_wire_off["max"]), float(steady_wire_off["avg"])])
	metrics.append("METRIC side=%d mem_cpu_mb before=%.1f disabled=%.1f released=%.1f switched=%.1f" % [
		side, static_mem_before, static_mem_disabled, static_mem_released, static_mem_switched])
	metrics.append("METRIC side=%d mem_video_mb before=%.1f built=%.1f disabled=%.1f released=%.1f" % [
		side, video_mem_before, video_mem_built, video_mem_disabled, video_mem_released])
	_target("%d_cold_request" % side, request_ms, TARGET_REQUEST_MS)
	_target("%d_cold_first_visible" % side, float(cold["first_visible_ms"]), TARGET_FIRST_VISIBLE_MS)
	_target("%d_cold_p95" % side, float(cold_stats["p95"]), TARGET_P95_MS)
	_target("%d_steady_on_p95" % side, float(steady_wire_on["p95"]), TARGET_P95_MS)
	_target("%d_cold_max" % side, float(cold_stats["max"]), TARGET_MAX_MS)


func run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var editor := EditorScene.instantiate()
	editor.settings_path = "user://t82-wire-bench.cfg"
	if FileAccess.file_exists(editor.settings_path):
		DirAccess.remove_absolute(editor.settings_path)
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	for _i in 3:
		await process_frame

	metrics.append("METRIC host renderer=%s vsync=off window=1280x720 warmup=%d measured=%d" % [
		RenderingServer.get_video_adapter_name(), WARMUP_FRAMES, MEASURED_FRAMES])
	await _bench_pipeline(editor)
	for side: int in SIDES:
		await _bench_side(editor, side)

	for line in metrics:
		print(line)
	var misses := 0
	for line in metrics:
		if line.begins_with("TARGET ") and " MISS " in line:
			misses += 1
	check(misses == 0, "every proposed performance target is met (%d missed; see TARGET lines)" % misses)
	editor.free()
	await process_frame
	print("T-82 static Wire cold/warm benchmark complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
