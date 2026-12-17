extends SceneTree
## NS23 Wave B (F88-04/F88-05) + B3 measurement harness.
##
## Measures, on a synthetic 1024x1024 map with 8 dense water layers, five
## long mission paths and active terrain material maps:
##  - the OLD synchronous cost of the post-chunk work (full water outline,
##    full path overlay, whole-map material map updates) as a single-frame
##    spike;
##  - the NEW budgeted cost of the same work (steps, worst step, total) where
##    every queue shares one frame deadline;
##  - the combined frame drain (geometry + 2D tiles + materials + water +
##    paths), plus brush mutation, synthetic input and editor housekeeping
##    time for the B3 frame budget inventory.
##
## Headless/synthetic only. GPU submission, OS input latency and physical
## desktop frame pacing are NOT measured here and are never claimed.
##
## Usage:
##   godot --headless --path app --script res://tests/terrain_frame_budget.gd

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Water := preload("res://formats/water_v5.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _any_active(views: Array) -> bool:
	for v: Variant in views:
		if v.dirty_refresh_active():
			return true
	return false


func _step_stats(views: Array, max_steps: int = 200000) -> Dictionary:
	var steps := 0
	var total_us := 0
	var max_us := 0
	var slices := 0
	while _any_active(views) and steps < max_steps:
		var t0 := Time.get_ticks_usec()
		for v: Variant in views:
			if v.dirty_refresh_active():
				v._step_dirty_refresh()
		var elapsed := Time.get_ticks_usec() - t0
		total_us += elapsed
		max_us = maxi(max_us, elapsed)
		steps += 1
		if views.size() == 1 and (views[0] as Variant).dirty_refresh_active():
			slices += 1
	return {"steps": steps, "total_ms": float(total_us) / 1000.0, "max_ms": float(max_us) / 1000.0, "slices": slices}


func run() -> void:
	var dim := 1024
	var editor := EditorScene.instantiate()
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1120, 690)
	root.add_child(editor)
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	check(terrain.decode(Terrain.create_flat(Vector2i(-dim / 2, -dim / 2), Vector2i(dim, dim), 100.0, 0)),
		"NS23 profiler: synthetic flat TER decodes")
	for i in dim * dim:
		terrain.heights[i] = 100.0 + float(i % 13) * 0.5
	terrain.min_height = 80.0
	terrain.max_height = 160.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	var blocks := dim / Terrain.BLOCK
	var water := Water.new()
	water.width = blocks
	water.depth = blocks
	var water_layers: Array[Dictionary] = []
	for layer_index in 8:
		var tiles := PackedVector2Array()
		for by in blocks:
			for bx in blocks:
				tiles.append(Vector2(bx, by))
		water_layers.append({"index": layer_index, "tiles": tiles})
		doc.water_heights[layer_index] = 95.0 + float(layer_index) * 10.0
	water.layers = water_layers
	doc.package.water = water
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	await process_frame
	var view: Variant = editor.scene_view
	var top: Variant = editor.top
	var full := Rect2i(Vector2i.ZERO, terrain.dimensions)
	view.show_water(true)

	# --- Baseline synchronous work (what one old frame had to pay) ------------
	var t0 := Time.get_ticks_usec()
	view._build_water_outline_from_current()
	var sync_outline_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	# Displayed path set: one 2000-point serpentine plus four 800-point extras.
	var origin_v := Vector2(terrain.origin)
	var primary_pts := PackedVector2Array()
	for i in 2000:
		var sx := 64.0 + float(i % 200)
		var sy := 64.0 + float(((i / 200) * 2) % 24)
		primary_pts.append((Vector2(sx, sy) + origin_v) * Terrain.SPACING)
	var extras: Array[Dictionary] = []
	for k in 4:
		var pts := PackedVector2Array()
		for i in 800:
			var ex := 600.0 + float(i % 200)
			var ey := 500.0 + float(((i / 200) * 3) % 60)
			pts.append((Vector2(ex, ey) + origin_v) * Terrain.SPACING)
		extras.append({"name": "extra_%d" % k, "type": 2 if k % 2 == 0 else 1, "points": pts})
	view.extra_paths = extras
	view.selected_path_point = 3
	var primary := {"name": "long_path", "type": 1, "points": primary_pts}
	t0 = Time.get_ticks_usec()
	view.show_path(primary)
	var sync_path_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	# NS24 Wave F (F89-06): interactive editor route show_path(path, true) must
	# not synchronously drain the full overlay; remaining units drain through the
	# shared frame scheduler. This measures main-thread slices only (no hard 4 ms
	# frame claim, no background-thread claim).
	view.extra_paths = extras
	view.selected_path_point = 3
	view.show_path({}, true)
	var inter_call_t0 := Time.get_ticks_usec()
	view.show_path(primary, true)
	var inter_call_ms := float(Time.get_ticks_usec() - inter_call_t0) / 1000.0
	var inter_left_after_call: bool = view._path_build_active
	var inter_t0 := Time.get_ticks_usec()
	var inter_stats := _step_stats([view])
	var inter_wall_ms := float(Time.get_ticks_usec() - inter_t0) / 1000.0
	check(inter_left_after_call, "NS24 profiler: interactive show_path leaves remaining units queued")
	check(not view.dirty_refresh_active(), "NS24 profiler: interactive path queue drains")
	check(inter_call_ms + float(inter_stats["total_ms"]) + inter_wall_ms > 0.0,
		"NS24 profiler: interactive path measurement captured")
	print("NS23_FRAME_BUDGET phase=interactive_show_path call_ms=%.2f steps=%d slices=%d max_step_ms=%.2f total_ms=%.2f wall_ms=%.2f sync_path_ms=%.2f left_after_call=%s claim=cooperative_main_thread_slice_only" % [
		inter_call_ms, int(inter_stats["steps"]), int(inter_stats["slices"]), float(inter_stats["max_ms"]), float(inter_stats["total_ms"]), inter_wall_ms, sync_path_ms, str(inter_left_after_call)])
	view.show_path({}, true)
	view.extra_paths = extras
	view.selected_path_point = 3
	view.show_path(primary)
	# Material maps for the three channel classes.
	var mat := ShaderMaterial.new()
	mat.shader = load("res://render/terrain_surface.gdshader") as Shader
	var slots_image := Image.create_empty(blocks, blocks, false, Image.FORMAT_RGBA8)
	var colors_image := Image.create_empty(dim, dim, false, Image.FORMAT_RGB8)
	var weights_image := Image.create_empty(dim, dim, false, Image.FORMAT_RGB8)
	mat.set_shader_parameter("tile_slots", ImageTexture.create_from_image(slots_image))
	mat.set_shader_parameter("weights", ImageTexture.create_from_image(weights_image))
	mat.set_shader_parameter("tints", ImageTexture.create_from_image(colors_image))
	view.tile_material = mat
	view.tile_maps = {"slots": slots_image, "colors": colors_image, "weights": weights_image}
	t0 = Time.get_ticks_usec()
	view.refresh_material(full, Terrain.Layer.COLOR)
	var sync_color_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	view.refresh_material(full, 2)
	var sync_weight_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	view.refresh_material(full, Terrain.Layer.TILES)
	var sync_tiles_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	top.preview_layer = Terrain.Layer.COLOR
	top.refresh(full)
	var sync_top_ms := float(Time.get_ticks_usec() - t0) / 1000.0

	# --- Budgeted water outline (height edit over dense water) ----------------
	t0 = Time.get_ticks_usec()
	view.enqueue_refresh(Rect2i(Vector2i(96, 96), Vector2i(8, 8)))
	var water_stats := _step_stats([view])
	var water_symbol_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	# --- Budgeted mission path rebuild (edit under displayed points) ----------
	# The water phase is finished; detach water so the path measurement is not
	# dominated by the dense outline rebuild queued by the same dirty region.
	doc.package.water = null
	view.show_path(primary)
	var before_path: Mesh = view.path_mesh.mesh
	t0 = Time.get_ticks_usec()
	view.enqueue_refresh(Rect2i(Vector2i(100, 64), Vector2i(8, 8)))
	var path := _step_stats([view])
	var path_total_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	check(view.path_mesh.mesh != before_path, "NS23 profiler: path overlay rebuilt")
	doc.package.water = water
	# --- Budgeted material channels (whole-map regions) ------------------------
	view.enqueue_material_refresh(full, Terrain.Layer.COLOR)
	var color := _step_stats([view])
	view.enqueue_material_refresh(full, 2)
	var weight := _step_stats([view])
	view.enqueue_material_refresh(full, Terrain.Layer.TILES)
	var tiles := _step_stats([view])
	top.preview_layer = Terrain.Layer.COLOR
	top.enqueue_refresh(full)
	var top_color := _step_stats([top])

	# --- Combined frame: one brush edit plus material + tile + water + paths --
	top.enqueue_refresh(Rect2i(Vector2i(100, 64), Vector2i(64, 64)))
	view.enqueue_refresh(Rect2i(Vector2i(100, 64), Vector2i(64, 64)))
	view.enqueue_material_refresh(Rect2i(Vector2i(100, 64), Vector2i(256, 256)), Terrain.Layer.COLOR)
	top.enqueue_refresh(Rect2i(Vector2i(100, 64), Vector2i(256, 256)))
	t0 = Time.get_ticks_usec()
	doc.begin_stroke()
	doc.dab(Vector2(512.0, 512.0), 32.0, 16.0)
	doc.end_stroke()
	var brush_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(100, 100)
	t0 = Time.get_ticks_usec()
	editor._input(ev)
	var input_us := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	editor._idle_housekeeping()
	var housekeeping_us := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	var combined := _step_stats([view, top])
	var combined_wall_ms := float(Time.get_ticks_usec() - t0) / 1000.0

	print("NS23_FRAME_BUDGET phase=sync_full outline_ms=%.2f path_ms=%.2f color_ms=%.2f weight_ms=%.2f tiles_ms=%.2f top2d_ms=%.2f" % [
		sync_outline_ms, sync_path_ms, sync_color_ms, sync_weight_ms, sync_tiles_ms, sync_top_ms])
	print("NS23_FRAME_BUDGET phase=budget_water steps=%d slices=%d max_step_ms=%.2f total_ms=%.2f wall_ms=%.2f sync_avoided_ms=%.2f" % [
		int(water_stats["steps"]), int(water_stats["slices"]), float(water_stats["max_ms"]), float(water_stats["total_ms"]), water_symbol_ms, sync_outline_ms])
	print("NS23_FRAME_BUDGET phase=budget_path steps=%d slices=%d max_step_ms=%.2f total_ms=%.2f wall_ms=%.2f sync_avoided_ms=%.2f" % [
		int(path["steps"]), int(path["slices"]), float(path["max_ms"]), float(path["total_ms"]), path_total_ms, sync_path_ms])
	print("NS23_FRAME_BUDGET phase=budget_material_color steps=%d slices=%d max_step_ms=%.2f total_ms=%.2f sync_ms=%.2f" % [
		int(color["steps"]), int(color["slices"]), float(color["max_ms"]), float(color["total_ms"]), sync_color_ms])
	print("NS23_FRAME_BUDGET phase=budget_material_weight steps=%d slices=%d max_step_ms=%.2f total_ms=%.2f sync_ms=%.2f" % [
		int(weight["steps"]), int(weight["slices"]), float(weight["max_ms"]), float(weight["total_ms"]), sync_weight_ms])
	print("NS23_FRAME_BUDGET phase=budget_material_tiles steps=%d slices=%d max_step_ms=%.2f total_ms=%.2f sync_ms=%.2f" % [
		int(tiles["steps"]), int(tiles["slices"]), float(tiles["max_ms"]), float(tiles["total_ms"]), sync_tiles_ms])
	print("NS23_FRAME_BUDGET phase=budget_top2d_color steps=%d slices=%d max_step_ms=%.2f total_ms=%.2f sync_ms=%.2f" % [
		int(top_color["steps"]), int(top_color["slices"]), float(top_color["max_ms"]), float(top_color["total_ms"]), sync_top_ms])
	print("NS23_FRAME_BUDGET phase=combined steps=%d max_step_ms=%.2f total_ms=%.2f wall_ms=%.2f brush_ms=%.2f input_us=%d housekeeping_us=%d" % [
		int(combined["steps"]), float(combined["max_ms"]), float(combined["total_ms"]), combined_wall_ms, brush_ms, input_us, housekeeping_us])
	print("NS23_FRAME_BUDGET physical_desktop=NOT_RUN gpu_submission=NOT_MEASURED os_input_latency=NOT_MEASURED foreground_ui_paint=NOT_MEASURED")
	check(not _any_active([view, top]), "NS23 profiler: every combined queue drained")
	check(float(combined["max_ms"]) < 120.0, "NS23 profiler: combined worst step bounded")
	editor.free()
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
