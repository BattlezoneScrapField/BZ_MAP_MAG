extends SceneTree
## T-82 Wave C oracle: the view modes that rebake per-vertex colors (Vertex Colors
## and Graph Channel preview) must not run one synchronous full-map rebuild. On a
## 2048² map that is thousands of chunks; the rebuild belongs to a per-frame budget
## and every existing chunk surface stays visible until its replacement is built.
##
## Uses the real Brave fixture because the color lanes need a parsed TER payload;
## a heights-only synthetic document cannot exercise them.
##
## Usage:
##   godot --path app --headless --script res://tests/t82_view_mode_rebuild.gd -- \
##       <brave.bzn> <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

## A full-map synchronous rebuild on this map is hundreds of milliseconds; a
## request inside this bound cannot contain it.
const CALL_FREEZE_LIMIT_MS := 50.0
const FRAME_LIMIT_MS := 150.0

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(300.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _make_heights_doc(side: int) -> Document:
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
			terrain.heights[row + x] = 100.0 + sin(fx) * cos(fz) * 26.0
	terrain.min_height = 40.0
	terrain.max_height = 170.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _drain_lod(view) -> void:
	for _i in 512:
		if view.lod_queue.is_empty():
			break
		view.step_lod_queue(64)


func _surface_active(view) -> bool:
	return view.has_method("surface_rebuild_active") and bool(view.surface_rebuild_active())


func _drain_surface(view) -> Dictionary:
	# NS19 Review II disposition: the frame limit guards the PRODUCTION
	# per-frame budget (SURFACE_REBUILD_BUDGET_USEC = 3 ms of in-engine
	# rebuild work), not wall-clock process_frame gaps -- a loaded host
	# deschedules the test coroutine itself (attempt 3 measured a
	# 566 ms gap while the budget held), which says nothing about the
	# budget. Measure in-engine work per drain step instead: each
	# _process step's own duration, which is exactly what the budget
	# bounds. Wall gaps are still recorded as a separate metric.
	var frames := 0
	var max_ms := 0.0
	var total_ms := 0.0
	var max_wall_ms := 0.0
	while _surface_active(view) and frames < 900:
		var wall_started := Time.get_ticks_usec()
		await process_frame
		var wall_dt := float(Time.get_ticks_usec() - wall_started) / 1000.0
		max_wall_ms = maxf(max_wall_ms, wall_dt)
		var started := Time.get_ticks_usec()
		view._process(0.0)
		var dt := float(Time.get_ticks_usec() - started) / 1000.0
		max_ms = maxf(max_ms, dt)
		total_ms += dt
		frames += 1
	_drain_lod(view)
	return {"frames": frames, "max_ms": max_ms, "total_ms": total_ms, "max_wall_ms": max_wall_ms}


func _top_active(top) -> bool:
	return top.has_method("surface_rebuild_active") and bool(top.surface_rebuild_active())


func _top_pending(top) -> int:
	return int(top.surface_rebuild_pending_count()) if top.has_method("surface_rebuild_pending_count") else -1


func _top_rebuilds(top) -> int:
	var value: Variant = top.get("total_tile_rebuilds")
	return int(value) if value != null else 0


func _drain_top(top) -> Dictionary:
	var frames := 0
	var max_ms := 0.0
	var total_ms := 0.0
	while _top_active(top) and frames < 900:
		var started := Time.get_ticks_usec()
		await process_frame
		var dt := float(Time.get_ticks_usec() - started) / 1000.0
		max_ms = maxf(max_ms, dt)
		total_ms += dt
		frames += 1
	return {"frames": frames, "max_ms": max_ms, "total_ms": total_ms}


func _chunk_has_visible_surface(view, start: Vector2i) -> bool:
	var solid: MeshInstance3D = view.meshes.get(start)
	if solid != null and solid.visible and solid.mesh != null:
		return true
	var wire: MeshInstance3D = view.wire_meshes.get(start)
	return wire != null and wire.visible and wire.mesh != null


func _holes(view) -> int:
	var holes := 0
	for start: Vector2i in view.meshes:
		if not _chunk_has_visible_surface(view, start):
			holes += 1
	return holes


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: usage: -- <brave.bzn> <scratch_dir>")
		quit(2)
		return
	var brave := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)

	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("t82-view-mode-rebuild.cfg")
	if FileAccess.file_exists(editor.settings_path):
		DirAccess.remove_absolute(editor.settings_path)
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	for _i in 3:
		await process_frame

	check(editor.open_map(brave), "setup: the Brave fixture opens")
	var view = editor.scene_view
	_drain_lod(view)
	var total: int = view.meshes.size()
	check(total >= 256, "setup: a large map built %d chunks" % total)
	check(not _surface_active(view), "A: no deferred rebuild is pending after open")
	check(_holes(view) == 0, "A: the opened map has no hole")

	# ---------------------------------------------------------------------
	# A. Vertex Colors: the request must return immediately, then complete
	#    through the frame budget while every chunk stays visible.
	# ---------------------------------------------------------------------
	var rebuilds_before: int = view.total_chunk_rebuilds
	var started_ms := Time.get_ticks_msec()
	view.show_vertex_colors(true)
	var call_ms := Time.get_ticks_msec() - started_ms
	check(call_ms < CALL_FREEZE_LIMIT_MS,
		"A: Vertex Colors returns without a full-map rebuild (%d ms, limit %d ms)" % [
			call_ms, int(CALL_FREEZE_LIMIT_MS)])
	check(_surface_active(view), "A: Vertex Colors queues a deferred rebuild")
	var queued_now: int = view.surface_rebuild_pending_count()
	check(queued_now > 0 and queued_now <= total,
		"A: the queue names at most every chunk once (%d of %d)" % [queued_now, total])
	check(_holes(view) == 0, "A: no chunk loses its surface while the rebuild drains")
	var stats_a: Dictionary = await _drain_surface(view)
	check(not _surface_active(view), "A: the deferred rebuild completes")
	print("METRIC vertex_colors chunks=%d call_ms=%d frames=%d max_frame_ms=%.1f total_ms=%.1f max_wall_ms=%.1f" % [
		total, call_ms, int(stats_a["frames"]), float(stats_a["max_ms"]), float(stats_a["total_ms"]), float(stats_a.get("max_wall_ms", 0.0))])
	check(float(stats_a["max_ms"]) < FRAME_LIMIT_MS,
		"A: no rebuild frame exceeds the bounded-frame limit (%.1f ms, limit %.1f ms)" % [
			float(stats_a["max_ms"]), FRAME_LIMIT_MS])
	var rebuilt_a: int = view.total_chunk_rebuilds - rebuilds_before
	check(rebuilt_a >= total and rebuilt_a <= total * 2,
		"A: every chunk is rebuilt about once (%d rebuilds for %d chunks)" % [rebuilt_a, total])
	check(_holes(view) == 0, "A: the map is complete after the mode switch")

	# ---------------------------------------------------------------------
	# B. Graph Channel preview uses the same deferred owner.
	# ---------------------------------------------------------------------
	rebuilds_before = view.total_chunk_rebuilds
	started_ms = Time.get_ticks_msec()
	view.show_graph_channel(Terrain.Layer.COLOR)
	call_ms = Time.get_ticks_msec() - started_ms
	check(call_ms < CALL_FREEZE_LIMIT_MS,
		"B: Graph Channel returns without a full-map rebuild (%d ms)" % call_ms)
	check(_surface_active(view), "B: Graph Channel queues a deferred rebuild")
	var stats_b: Dictionary = await _drain_surface(view)
	var rebuilt_b: int = view.total_chunk_rebuilds - rebuilds_before
	check(rebuilt_b >= total, "B: Graph Channel rebuilds the whole map (%d of %d)" % [rebuilt_b, total])
	check(_holes(view) == 0, "B: no holes after the Graph Channel switch")
	print("METRIC graph_channel call_ms=%d frames=%d max_frame_ms=%.1f total_ms=%.1f" % [
		call_ms, int(stats_b["frames"]), float(stats_b["max_ms"]), float(stats_b["total_ms"])])

	# ---------------------------------------------------------------------
	# C. No drift: the same channel twice is a no-op, and clearing the preview
	#    goes through the same budget without leaking queue growth.
	# ---------------------------------------------------------------------
	rebuilds_before = view.total_chunk_rebuilds
	view.show_graph_channel(Terrain.Layer.COLOR)
	check(view.total_chunk_rebuilds == rebuilds_before and not _surface_active(view),
		"C: re-selecting the active channel queues nothing")
	view.show_graph_channel(-1)
	check(_surface_active(view), "C: clearing the preview queues a deferred rebuild")
	await _drain_surface(view)
	check(not _surface_active(view) and view.surface_rebuild_pending_count() == 0,
		"C: the queue is empty after the final drain")
	check(_holes(view) == 0, "C: the map is complete at the end")

	# ---------------------------------------------------------------------
	# E. The editor wrapper must reach the same deferred owner for both views.
	# ---------------------------------------------------------------------
	rebuilds_before = view.total_chunk_rebuilds
	var top = editor.top
	var tile_cols := ceili(float(editor.document.package.terrain.dimensions.x) / 64.0)
	var tile_rows := ceili(float(editor.document.package.terrain.dimensions.y) / 64.0)
	var expected_tiles := tile_cols * tile_rows
	var tiles_before := _top_rebuilds(top)
	started_ms = Time.get_ticks_msec()
	editor.show_graph_preview(Terrain.Layer.COLOR)
	call_ms = Time.get_ticks_msec() - started_ms
	print("METRIC editor_wrapper call_ms=%d tiles=%d" % [call_ms, expected_tiles])
	check(call_ms < CALL_FREEZE_LIMIT_MS,
		"E: the editor wrapper returns without the 2D full-map repaint (%d ms, limit %d ms)" % [
			call_ms, int(CALL_FREEZE_LIMIT_MS)])
	check(int(top.preview_layer) == Terrain.Layer.COLOR,
		"E: the 2D view already reports the requested channel")
	var top_pending := _top_pending(top)
	check(_top_active(top) and top_pending > 0,
		"E: the 2D full-map repaint is queued, not synchronous (pending %d)" % top_pending)
	check(top_pending <= expected_tiles,
		"E: the 2D queue names at most every tile once (%d of %d)" % [top_pending, expected_tiles])
	check(top.tiles.size() == expected_tiles,
		"E: no 2D tile raster disappears while the repaint drains (%d of %d)" % [top.tiles.size(), expected_tiles])
	check(_surface_active(view), "E: the editor wrapper queues the deferred 3D rebuild")
	var top_stats: Dictionary = await _drain_top(top)
	print("METRIC top_view frames=%d max_frame_ms=%.1f total_ms=%.1f" % [
		int(top_stats["frames"]), float(top_stats["max_ms"]), float(top_stats["total_ms"])])
	check(not _top_active(top) and _top_pending(top) == 0,
		"E: the 2D repaint completes")
	check(_top_rebuilds(top) - tiles_before >= expected_tiles,
		"E: every 2D tile is rebuilt (%d of %d)" % [_top_rebuilds(top) - tiles_before, expected_tiles])
	check(top.tiles.size() == expected_tiles, "E: the 2D view holds every tile after the repaint")
	await _drain_surface(view)
	var rebuilt_e: int = view.total_chunk_rebuilds - rebuilds_before
	check(rebuilt_e >= total,
		"E: the editor wrapper rebuilds the map through the queue (%d of %d)" % [rebuilt_e, total])
	check(_holes(view) == 0, "E: no holes after the editor wrapper path")

	# ---------------------------------------------------------------------
	# D. Rebinding during a pending rebuild must not touch the abandoned chunks.
	# ---------------------------------------------------------------------
	view.show_vertex_colors(false)
	check(_surface_active(view), "D: a rebuild is pending before the rebind")
	var next_doc := _make_heights_doc(512)
	view.bind(next_doc)
	check(not _surface_active(view), "D: bind cancels the abandoned document's queue")
	_drain_lod(view)
	check(view.meshes.size() == 64, "D: the replacement map owns 64 chunks (got %d)" % view.meshes.size())

	editor.free()
	await process_frame
	print("T-82 view-mode rebuild verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
