extends SceneTree
## NS22 Wave D (D1/D3) profiling harness: dirty-region scheduling and large-map
## scaling. Standalone measurement tool (not an acceptance oracle).
##
## For synthetic 256² (small), 1024² (medium) and 2048² (large) terrains this
## measures:
##  - the synchronous complete-update cost of a brush-sized dirty region and a
##    half-map preview region (the pre-NS22 behaviour: every touched chunk and
##    top tile rebuilt in the frame that emitted the change);
##  - the budgeted dirty-queue drain cost: number of frames, total time, worst
##    per-frame step (must stay near the per-frame budget + one work item) and
##    the total work parity;
##  - memory amplification: terrain height arrays, undo/state serialization
##    size, chunk geometry bytes, 2D tile texture buffers, preview buffer delta
##    and full-view static memory.
##
## Usage:
##   godot --headless --path app --script res://tests/terrain_dirty_cost.gd

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func make_doc(dim: int) -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(dim, dim)
	terrain.origin = Vector2i(-dim / 2, -dim / 2)
	terrain.heights.resize(dim * dim)
	for index in dim * dim:
		terrain.heights[index] = 100.0 + float(index % 11) * 0.25
	terrain.min_height = 80.0
	terrain.max_height = 160.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _drain_steps(view, budget_guard: int = 100000) -> Dictionary:
	var steps := 0
	var total_us := 0
	var max_us := 0
	while view.dirty_refresh_active() and steps < budget_guard:
		var start := Time.get_ticks_usec()
		view._step_dirty_refresh()
		var elapsed := Time.get_ticks_usec() - start
		total_us += elapsed
		max_us = maxi(max_us, elapsed)
		steps += 1
	return {"steps": steps, "total_ms": float(total_us) / 1000.0, "max_step_ms": float(max_us) / 1000.0}


func profile_size(dim: int, label: String) -> void:
	var mem_before := OS.get_static_memory_usage()
	var editor := EditorScene.instantiate()
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1120, 690)
	root.add_child(editor)
	var doc := make_doc(dim)
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	var view: Variant = editor.scene_view
	var top: Variant = editor.top
	var terrain: Terrain = doc.package.terrain
	var full := Rect2i(Vector2i.ZERO, terrain.dimensions)
	var center := Vector2i(dim / 2 - 8, dim / 2 - 8)
	var brush_rect: Rect2i = doc.brush_region(Vector2(center), 48.0)
	check(brush_rect.has_area(), "%s: brush region computed" % label)
	# Synchronous brush-sized update (old behaviour).
	var start := Time.get_ticks_usec()
	view.refresh(brush_rect)
	var view_brush_sync_ms := float(Time.get_ticks_usec() - start) / 1000.0
	start = Time.get_ticks_usec()
	top.refresh(brush_rect)
	var top_brush_sync_ms := float(Time.get_ticks_usec() - start) / 1000.0
	# Budgeted brush-sized update.
	var enqueue_start := Time.get_ticks_usec()
	view.enqueue_refresh(brush_rect)
	top.enqueue_refresh(brush_rect)
	var enqueue_us := Time.get_ticks_usec() - enqueue_start
	var pending_v: int = view.dirty_refresh_pending_count()
	var pending_t: int = top.dirty_refresh_pending_count()
	var v_brush: Dictionary = _drain_steps(view)
	var t_brush: Dictionary = _drain_steps(top)
	print("TERRAIN_DIRTY_COST size=%s dim=%d phase=brush_enqueue chunks=%d tiles=%d enqueue_ms=%.3f" % [label, dim, pending_v, pending_t, float(enqueue_us) / 1000.0])
	print("TERRAIN_DIRTY_COST size=%s dim=%d phase=brush_sync view_ms=%.3f top_ms=%.3f" % [label, dim, view_brush_sync_ms, top_brush_sync_ms])
	print("TERRAIN_DIRTY_COST size=%s dim=%d phase=brush_budget view_steps=%d view_total_ms=%.3f view_max_step_ms=%.3f top_steps=%d top_total_ms=%.3f top_max_step_ms=%.3f" % [label, dim, int(v_brush["steps"]), float(v_brush["total_ms"]), float(v_brush["max_step_ms"]), int(t_brush["steps"]), float(t_brush["total_ms"]), float(t_brush["max_step_ms"])])
	# Half-map preview region (aligned): the old path rebuilt every affected
	# chunk/tile in one frame; the new path drains under the per-frame budget.
	var large_rect := Rect2i(Vector2i(dim / 4, dim / 4), Vector2i(dim / 2, dim / 2))
	start = Time.get_ticks_usec()
	view.refresh(large_rect)
	var view_large_sync_ms := float(Time.get_ticks_usec() - start) / 1000.0
	start = Time.get_ticks_usec()
	top.refresh(large_rect)
	var top_large_sync_ms := float(Time.get_ticks_usec() - start) / 1000.0
	view.enqueue_refresh(large_rect)
	top.enqueue_refresh(large_rect)
	var large_chunks: int = view.dirty_refresh_pending_count()
	var large_tiles: int = top.dirty_refresh_pending_count()
	var v_large: Dictionary = _drain_steps(view)
	var t_large: Dictionary = _drain_steps(top)
	print("TERRAIN_DIRTY_COST size=%s dim=%d phase=large_region chunks=%d tiles=%d sync_view_ms=%.3f sync_top_ms=%.3f" % [label, dim, large_chunks, large_tiles, view_large_sync_ms, top_large_sync_ms])
	print("TERRAIN_DIRTY_COST size=%s dim=%d phase=large_budget view_steps=%d view_total_ms=%.3f view_max_step_ms=%.3f top_steps=%d top_total_ms=%.3f top_max_step_ms=%.3f" % [label, dim, int(v_large["steps"]), float(v_large["total_ms"]), float(v_large["max_step_ms"]), int(t_large["steps"]), float(t_large["total_ms"]), float(t_large["max_step_ms"])])
	check(int(v_large["steps"]) > 0 and int(t_large["steps"]) > 0, "%s: budgeted queues made progress" % label)
	check(not view.dirty_refresh_active() and not top.dirty_refresh_active(), "%s: budgeted queues drained completely" % label)
	# Timing-budget sanity: a step stays under budget + one worst-case item; the
	# headless build can be slower than the deadline on a loaded host, so use a
	# generous ceiling and report the real numbers above rather than hiding them.
	check(float(v_large["max_step_ms"]) < 250.0, "%s: worst 3D dirty step is bounded (%0.1f ms)" % [label, float(v_large["max_step_ms"])])
	check(float(t_large["max_step_ms"]) < 250.0, "%s: worst 2D dirty step is bounded (%0.1f ms)" % [label, float(t_large["max_step_ms"])])
	# Memory amplification measurements.
	var full_mem_start := OS.get_static_memory_usage()
	view.refresh(full)
	top.refresh(full)
	var full_mem_delta := OS.get_static_memory_usage() - full_mem_start
	var chunks: int = view.meshes.size()
	var tiles: int = top.tiles.size()
	var sample_chunk: Vector2i = (view.meshes.keys() as Array)[0]
	var arrays: Array = (view.meshes[sample_chunk] as MeshInstance3D).mesh.surface_get_arrays(0)
	var chunk_geometry_bytes := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 12 \
		+ (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() * 12 \
		+ (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size() * 16 \
		+ (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() * 4
	var tile_buffer_bytes := tiles * 32 * 32 * 3
	# Undo/state amplification: 20 strokes at distinct locations.
	for stroke in 20:
		var px := float((stroke * 37) % (dim - 32) + 16)
		var pz := float((stroke * 53) % (dim - 32) + 16)
		doc.begin_stroke()
		doc.dab(Vector2(px, pz), 24.0, 12.0)
		doc.end_stroke()
	var state_bytes := JSON.stringify(RecoveryState.state_record(doc)).to_utf8_buffer().size()
	# Preview buffer delta on the large region.
	var preview_before := OS.get_static_memory_usage()
	var accepted: bool = doc.preview_slope_shape({
		"start": Vector2.ZERO, "end": Vector2(float(dim) * 0.1, 0.0), "start_height": 100.0,
		"mode": "angle", "angle_deg": 15.0, "width_m": 32.0, "falloff_m": 8.0,
	})
	var preview_delta := OS.get_static_memory_usage() - preview_before
	if accepted:
		doc.clear_preview()
	var heights_bytes := terrain.heights.size() * 4
	var base_heights_bytes := doc.base_heights.size() * 4
	print("TERRAIN_DIRTY_COST size=%s dim=%d phase=memory heights_bytes=%d base_heights_bytes=%d original_bytes=%d chunks=%d chunk_geometry_bytes=%d chunk_geometry_est_bytes=%d tiles=%d tile_buffer_bytes=%d undo_entries=%d state_json_bytes=%d preview_accepted=%s preview_delta_bytes=%d full_views_static_delta_bytes=%d process_static_delta_bytes=%d" % [label, dim, heights_bytes, base_heights_bytes, terrain.original.size(), chunks, chunk_geometry_bytes, chunk_geometry_bytes * chunks, tiles, tile_buffer_bytes, doc.undo_stack.size(), state_bytes, str(accepted), preview_delta, full_mem_delta, OS.get_static_memory_usage() - mem_before])
	editor.free()
	await process_frame
	await process_frame


func run() -> void:
	await profile_size(256, "small")
	await profile_size(1024, "medium")
	await profile_size(2048, "large")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
