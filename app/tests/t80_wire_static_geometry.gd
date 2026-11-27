extends SceneTree
## T-80 P0/P1 behavioral oracle: the static wire grid must measure the requested
## world-space pitch in the ACTUAL generated line geometry, on every chunk and every
## geometry LOD, not only in the UI parameter (`wire_world_pitch()`).
##
## Usage (no fixtures required, deterministic synthetic terrain):
##   godot --path app --headless --script res://tests/t80_wire_static_geometry.gd
##   godot --path app --script res://tests/t80_wire_static_geometry.gd -- <scratch_dir>  (GPU shots)

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

const EPS := 0.001

var failures := 0
var scratch := ""


func _initialize() -> void:
	call_deferred("run")
	# Watchdog: a broken oracle must fail loudly instead of leaving headless Godot alive.
	create_timer(300.0).timeout.connect(func():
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
	var base := 100.0
	for z in side:
		var fz := float(z) * 0.013
		var row := z * side
		for x in side:
			var fx := float(x) * 0.017
			terrain.heights[row + x] = base + sin(fx) * cos(fz) * 26.0 + sin(fx * 3.7 + fz * 2.1) * 9.0 + cos(fz * 0.6) * 18.0
	terrain.min_height = 40.0
	terrain.max_height = 170.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _drain_lod(view) -> void:
	for _i in 256:
		if view.lod_queue.is_empty():
			break
		view.step_lod_queue(64)


## The static wire build is budgeted per frame; geometry assertions may only run
## after the queue drained. Falls back to the immediate (pre-T-81) contract.
func _await_wire(view) -> int:
	var frames := 0
	while frames < 900:
		var active := false
		if view.has_method("wire_build_active"):
			active = bool(view.wire_build_active())
		if not active:
			break
		await process_frame
		frames += 1
	_drain_lod(view)
	return frames


## Reads the actual generated line mesh of one chunk and measures the spacing between
## parallel rendered grid lines (in terrain samples) along X and Z. It follows the
## index buffer and the vertex grid pitch, because neither the raw vertex density nor a
## single segment length alone proves the rendered line spacing.
func _measure_chunk_pitch(view, start: Vector2i) -> Dictionary:
	var instance: MeshInstance3D = view.wire_meshes.get(start)
	if instance == null or instance.mesh == null or instance.mesh.get_surface_count() != 1:
		return {}
	var arrays: Array = instance.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if points.size() < 4 or indices.is_empty():
		return {}
	var spacing: float = float(view.document.package.terrain.SPACING)
	# Vertex layout is row-major; the first row ends when z changes.
	var wnx := 1
	while wnx < points.size() and is_equal_approx(points[wnx].z, points[0].z):
		wnx += 1
	if wnx < 2:
		return {}
	var vertex_pitch := roundi((points[1].x - points[0].x) / spacing)
	if vertex_pitch < 1:
		return {}
	var row_set := {}
	var col_set := {}
	var segment_count := 0
	var nonfinite := 0
	var bad_indices := 0
	var diagonal := 0
	for p: Vector3 in points:
		if not p.is_finite():
			nonfinite += 1
	for k in range(0, indices.size() - 1, 2):
		var a: int = indices[k]
		var b: int = indices[k + 1]
		if a < 0 or b < 0 or a >= points.size() or b >= points.size():
			bad_indices += 1
			continue
		var dx := absf(points[b].x - points[a].x) / spacing
		var dz := absf(points[b].z - points[a].z) / spacing
		segment_count += 1
		if dz <= 0.001 and dx > 0.001:
			row_set[a / wnx] = true
		elif dx <= 0.001 and dz > 0.001:
			col_set[a % wnx] = true
		else:
			diagonal += 1
	var row_diffs := _sorted_diffs(row_set)
	var col_diffs := _sorted_diffs(col_set)
	var row_spacing: Array[int] = []
	var col_spacing: Array[int] = []
	for d: int in row_diffs:
		row_spacing.append(d * vertex_pitch)
	for d: int in col_diffs:
		col_spacing.append(d * vertex_pitch)
	return {
		"vertices": points.size(),
		"indices": indices.size(),
		"vertex_pitch": vertex_pitch,
		"row_lines": row_set.size(),
		"col_lines": col_set.size(),
		"row_modal": _modal_int(row_spacing),
		"row_min": _min_int(row_spacing),
		"row_max": _max_int(row_spacing),
		"col_modal": _modal_int(col_spacing),
		"col_min": _min_int(col_spacing),
		"col_max": _max_int(col_spacing),
		"segments": segment_count,
		"diagonal": diagonal,
		"nonfinite": nonfinite,
		"bad_indices": bad_indices,
		"step": int(view.chunk_steps.get(start, -1)),
	}


func _sorted_diffs(keys: Dictionary) -> Array[int]:
	var sorted_keys: Array[int] = []
	for k in keys:
		sorted_keys.append(int(k))
	sorted_keys.sort()
	var out: Array[int] = []
	for i in range(1, sorted_keys.size()):
		out.append(sorted_keys[i] - sorted_keys[i - 1])
	return out


func _modal_int(values: Array[int]) -> int:
	var counts := {}
	var best := 0
	var best_count := 0
	for v in values:
		var c: int = int(counts.get(v, 0)) + 1
		counts[v] = c
		if c > best_count:
			best_count = c
			best = v
	return best


func _percentile(sorted_values: Array[float], q: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var idx := clampi(int(floor(q * float(sorted_values.size() - 1))), 0, sorted_values.size() - 1)
	return sorted_values[idx]


func _min_int(values: Array[int]) -> int:
	var out := 1 << 30
	for v in values:
		out = mini(out, v)
	return out


func _max_int(values: Array[int]) -> int:
	var out := -1
	for v in values:
		out = maxi(out, v)
	return out


func _assert_chunk_pitch(view, start: Vector2i, expected_pitch: int, label: String) -> Dictionary:
	var measured := _measure_chunk_pitch(view, start)
	if measured.is_empty():
		check(false, "%s: chunk %s has no measurable generated wire geometry" % [label, str(start)])
		return measured
	var row_ok := int(measured["row_modal"]) == expected_pitch and int(measured["row_max"]) <= expected_pitch
	var col_ok := int(measured["col_modal"]) == expected_pitch and int(measured["col_max"]) <= expected_pitch
	check(row_ok and col_ok,
		"%s: chunk %s rendered pitch row modal=%d [%d..%d] col modal=%d [%d..%d] samples != configured %d (LOD step %d)" % [
			label, str(start), int(measured["row_modal"]), int(measured["row_min"]), int(measured["row_max"]),
			int(measured["col_modal"]), int(measured["col_min"]), int(measured["col_max"]), expected_pitch,
			int(measured["step"])])
	check(int(measured["diagonal"]) == 0 and int(measured["nonfinite"]) == 0 and int(measured["bad_indices"]) == 0,
		"%s: chunk %s wire mesh is an axis-aligned finite line grid (%d diagonal, %d nonfinite, %d bad indices)" % [
			label, str(start), int(measured["diagonal"]), int(measured["nonfinite"]), int(measured["bad_indices"])])
	return measured


func _setup_view(editor, side: int) -> Document:
	var doc := _make_doc(side)
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	_drain_lod(editor.scene_view)
	return doc


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		scratch = String(args[0])
		DirAccess.make_dir_recursive_absolute(scratch)

	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	for _i in 3:
		await process_frame
	editor.scene_view.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	# ---------------------------------------------------------------------
	# 2048², static 2 m (pitch 1): the historical distance guard changed real
	# spacing beyond 512 samples from the camera. Assert every LOD band.
	# ---------------------------------------------------------------------
	var doc := _setup_view(editor, 2048)
	editor.set_wire_grid_step(1, false) # 2 m static
	var t0 := Time.get_ticks_msec()
	editor.show_wire(true)
	var build_ms := Time.get_ticks_msec() - t0
	var build_frames := await _await_wire(editor.scene_view)
	var total_verts := 0
	var total_indices := 0
	for start: Vector2i in editor.scene_view.wire_meshes:
		var inst: MeshInstance3D = editor.scene_view.wire_meshes[start]
		if inst.mesh != null and inst.mesh.get_surface_count() == 1:
			total_verts += inst.mesh.surface_get_array_len(0)
			total_indices += inst.mesh.surface_get_array_index_len(0)
	print("METRIC 2048 static2m queue_ms=%d build_frames=%d chunks=%d wire_verts=%d wire_indices=%d" % [
		build_ms, build_frames, editor.scene_view.wire_meshes.size(), total_verts, total_indices])

	var near := Vector2i(1024, 1024) # centred under the bind camera -> LOD 1
	var mid := Vector2i(1024 + 192, 1024) # ~> LOD 2 band
	var far := Vector2i(0, 0) # corner, far outside the old 512-sample guard
	var far2 := Vector2i(1984, 1984)
	for pair in [[near, "near"], [mid, "mid"], [far, "far"], [far2, "far-corner"]]:
		var measured := _assert_chunk_pitch(editor.scene_view, pair[0], 1, "2048 static2m %s" % String(pair[1]))
		if not measured.is_empty():
			print("MEASURE %s step=%d row modal=%d [%d..%d] col modal=%d [%d..%d]" % [
				String(pair[1]), int(measured["step"]), int(measured["row_modal"]), int(measured["row_min"]),
				int(measured["row_max"]), int(measured["col_modal"]), int(measured["col_min"]), int(measured["col_max"])])

	# Real GPU cost of the worst-case static grid (2048² at 2 m): 1024 chunks and
	# 4.3M wire vertices. Frame pacing is measured with vsync disabled, wire on vs off.
	if DisplayServer.get_name() != "headless" and not scratch.is_empty():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		editor.scene_view.distance = 1600.0
		editor.scene_view.update_camera()
		_drain_lod(editor.scene_view)
		for _i in 24:
			await process_frame
		var on_frames: Array[float] = []
		var last := Time.get_ticks_usec()
		for _i in 120:
			await process_frame
			var now := Time.get_ticks_usec()
			on_frames.append(float(now - last) / 1000.0)
			last = now
		var vmem := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
		await RenderingServer.frame_post_draw
		var image: Image = editor.scene_view.viewport.get_texture().get_image()
		if image != null and not image.is_empty():
			image.save_png(scratch.path_join("t80-wire-static-2048-gpu.png"))
			print("SHOT t80-wire-static-2048-gpu.png (%dx%d)" % [image.get_width(), image.get_height()])
		editor.show_wire(false)
		for _i in 24:
			await process_frame
		var vmem_off := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
		var cached_wire_meshes: int = editor.scene_view.wire_meshes.size()
		var off_frames: Array[float] = []
		last = Time.get_ticks_usec()
		for _i in 60:
			await process_frame
			var now2 := Time.get_ticks_usec()
			off_frames.append(float(now2 - last) / 1000.0)
			last = now2
		on_frames.sort()
		off_frames.sort()
		print("PERF wire_on n=%d p50=%.2fms p95=%.2fms max=%.2fms | wire_off n=%d p50=%.2fms | video_mem_on=%.1fMB video_mem_after_disable=%.1fMB cached_wire_meshes=%d" % [
			on_frames.size(), _percentile(on_frames, 0.50), _percentile(on_frames, 0.95),
			on_frames[on_frames.size() - 1], off_frames.size(), _percentile(off_frames, 0.50),
			vmem, vmem_off, cached_wire_meshes])
		editor.show_wire(true)
		await _await_wire(editor.scene_view)
		_drain_lod(editor.scene_view)

	# Camera zoom / pan / orbit must not change the configured static pitch anywhere.
	editor.scene_view.zoom(0.35)
	editor.scene_view.update_camera()
	_drain_lod(editor.scene_view)
	editor.scene_view.orbit(Vector2(120.0, -40.0))
	editor.scene_view.update_camera()
	_drain_lod(editor.scene_view)
	editor.scene_view.center = editor.scene_view.point_world(Vector2(200.0, 200.0))
	editor.scene_view.update_camera()
	_drain_lod(editor.scene_view)
	for pair in [[near, "near"], [far, "far"], [far2, "far-corner"]]:
		_assert_chunk_pitch(editor.scene_view, pair[0], 1, "2048 static2m after camera %s" % String(pair[1]))

	# Document reload / rebind keeps the same measured spacing.
	doc = _setup_view(editor, 2048)
	editor.set_wire_grid_step(1, false)
	editor.show_wire(true)
	await _await_wire(editor.scene_view)
	_drain_lod(editor.scene_view)
	for pair in [[near, "near"], [far, "far"], [far2, "far-corner"]]:
		_assert_chunk_pitch(editor.scene_view, pair[0], 1, "2048 static2m after rebind %s" % String(pair[1]))
	editor.show_wire(false)

	# 2048² static 4 m (pitch 2) is the other historical guard break: far LOD-4
	# chunks rendered at 8 m before the fix.
	doc = _setup_view(editor, 2048)
	editor.set_wire_grid_step(2, false)
	editor.show_wire(true)
	await _await_wire(editor.scene_view)
	_drain_lod(editor.scene_view)
	for pair in [[far, "far"], [far2, "far-corner"]]:
		_assert_chunk_pitch(editor.scene_view, pair[0], 2, "2048 static4m %s" % String(pair[1]))
	editor.show_wire(false)

	# ---------------------------------------------------------------------
	# Every static pitch on 1024² must agree with the rendered geometry too.
	# ---------------------------------------------------------------------
	var small := _setup_view(editor, 1024)
	for pitch: int in [1, 2, 4, 8, 16, 32]:
		editor.set_wire_grid_step(pitch, false)
		editor.show_wire(true)
		await _await_wire(editor.scene_view)
		_drain_lod(editor.scene_view)
		var expected: int = pitch
		for start in [Vector2i(0, 0), Vector2i(512, 512), Vector2i(960, 960)]:
			_assert_chunk_pitch(editor.scene_view, start, expected, "1024 static pitch %d" % pitch)
		editor.show_wire(false)
	editor.show_wire(true)
	editor.set_wire_grid_step(4, false)
	await _await_wire(editor.scene_view)
	editor.show_wire(false)

	# ---------------------------------------------------------------------
	# 512² must also honour the static contract at its own LOD bands.
	# ---------------------------------------------------------------------
	var tiny := _setup_view(editor, 512)
	editor.set_wire_grid_step(1, false)
	editor.show_wire(true)
	await _await_wire(editor.scene_view)
	_drain_lod(editor.scene_view)
	_assert_chunk_pitch(editor.scene_view, Vector2i(0, 0), 1, "512 static2m")
	_assert_chunk_pitch(editor.scene_view, Vector2i(448, 448), 1, "512 static2m far")
	editor.show_wire(false)

	# ---------------------------------------------------------------------
	# Auto mode still adapts with zoom (optional behaviour preserved).
	# ---------------------------------------------------------------------
	editor.set_wire_grid_step(0, false)
	editor.scene_view.distance = 60.0
	editor.scene_view.update_camera()
	var auto_close: int = editor.scene_view.wire_world_pitch()
	editor.scene_view.distance = 6000.0
	editor.scene_view.update_camera()
	var auto_far: int = editor.scene_view.wire_world_pitch()
	check(auto_far > auto_close, "auto mode pitch still adapts with zoom (%d -> %d)" % [auto_close, auto_far])

	if DisplayServer.get_name() != "headless" and not scratch.is_empty():
		editor.show_wire(true)
		editor.set_wire_grid_step(4, false)
		await _await_wire(editor.scene_view)
		editor.scene_view.distance = 1600.0
		editor.scene_view.update_camera()
		_drain_lod(editor.scene_view)
		await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = editor.scene_view.viewport.get_texture().get_image()
		if image != null and not image.is_empty():
			image.save_png(scratch.path_join("t80-wire-static-2048.png"))
			print("SHOT t80-wire-static-2048.png")

	editor.free()
	print("T-80 static wire geometry verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
