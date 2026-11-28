extends SceneTree
## T-81 P1 behavioral oracle: enabling dense static Wire on a large map must not
## freeze the main thread. The build is budgeted per frame, starts nearest-first,
## keeps the solid surface visible until a chunk's wire exists, and every finished
## chunk still carries exactly the requested pitch.
##
## Usage (deterministic synthetic terrain, no fixtures):
##   godot --path app --headless --script res://tests/t81_wire_progressive.gd

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

## Pre-T-81 measured 941-1174 ms for this exact 2048² / 2 m case. A request that
## returns within this bound cannot contain the full build.
const REQUEST_FREEZE_LIMIT_MS := 100
const FRAME_LIMIT_MS := 150.0

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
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
	for _i in 256:
		if view.lod_queue.is_empty():
			break
		view.step_lod_queue(64)


func _wire_active(view) -> bool:
	# Pre-T-81 source has no queue and builds synchronously.
	return view.has_method("wire_build_active") and bool(view.wire_build_active())


func _drain_wire(view) -> Dictionary:
	var frames := 0
	var max_ms := 0.0
	var total_ms := 0.0
	var first_visible_ms := -1.0
	while _wire_active(view) and frames < 900:
		var started := Time.get_ticks_usec()
		await process_frame
		var dt := float(Time.get_ticks_usec() - started) / 1000.0
		max_ms = maxf(max_ms, dt)
		total_ms += dt
		frames += 1
		if first_visible_ms < 0.0 and _visible_wire_count(view) > 0:
			first_visible_ms = total_ms
	_drain_lod(view)
	return {"frames": frames, "max_ms": max_ms, "total_ms": total_ms, "first_visible_ms": first_visible_ms}


func _visible_wire_count(view) -> int:
	var count := 0
	for start: Vector2i in view.wire_meshes:
		var inst: MeshInstance3D = view.wire_meshes[start]
		if inst.mesh != null and inst.visible:
			count += 1
	return count


func _wrong_pitch_visible(view, expected: int) -> int:
	var wrong := 0
	for start: Vector2i in view.wire_meshes:
		var inst: MeshInstance3D = view.wire_meshes[start]
		if not inst.visible or inst.mesh == null:
			continue
		if int(view._wire_pitch_by_chunk.get(start, -1)) != expected:
			wrong += 1
	return wrong


func _pitch_mismatch(view, expected: int) -> int:
	var wrong := 0
	for start: Vector2i in view.meshes:
		if int(view._wire_pitch_by_chunk.get(start, -1)) != expected:
			wrong += 1
		elif view.wire_meshes.get(start) == null or (view.wire_meshes[start] as MeshInstance3D).mesh == null:
			wrong += 1
	return wrong


func _chunk_wire_ready(view, start: Vector2i) -> bool:
	if not view.wire_meshes.has(start):
		return false
	var instance := view.wire_meshes[start] as MeshInstance3D
	return instance != null and instance.mesh != null and instance.visible


func _hidden_without_wire(view) -> int:
	var count := 0
	for start: Vector2i in view.meshes:
		if view.wire_meshes.get(start) == null or (view.wire_meshes[start] as MeshInstance3D).mesh == null:
			if not (view.meshes[start] as MeshInstance3D).visible:
				count += 1
	return count


func _solid_visible_count(view) -> int:
	var count := 0
	for start: Vector2i in view.meshes:
		if (view.meshes[start] as MeshInstance3D).visible:
			count += 1
	return count


func run() -> void:
	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = "user://t81-wire-progressive.cfg"
	if FileAccess.file_exists(editor.settings_path):
		DirAccess.remove_absolute(editor.settings_path)
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	for _i in 3:
		await process_frame

	var doc := _make_doc(2048)
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	_drain_lod(editor.scene_view)
	var view = editor.scene_view
	var total: int = view.meshes.size()
	check(total == 1024, "2048² map has the expected %d chunks (got %d)" % [1024, total])

	# ---------------------------------------------------------------------
	# A. First activation at static 2 m: request returns fast, build progresses.
	# ---------------------------------------------------------------------
	editor.set_wire_grid_step(1, false)
	var started_ms := Time.get_ticks_msec()
	editor.show_wire(true)
	var request_ms := Time.get_ticks_msec() - started_ms
	check(request_ms < REQUEST_FREEZE_LIMIT_MS,
		"A: enabling dense Wire returns without a main-thread freeze (%d ms, limit %d ms)" % [
			request_ms, REQUEST_FREEZE_LIMIT_MS])
	var built_in_request := _visible_wire_count(view)
	check(built_in_request < total,
		"A: the build starts progressively instead of completing inside the request (%d of %d chunks)" % [
			built_in_request, total])
	check(_wire_active(view), "A: a multi-frame build queue is active after the request")
	var solids_visible := 0
	for start: Vector2i in view.meshes:
		if (view.meshes[start] as MeshInstance3D).visible:
			solids_visible += 1
	check(solids_visible > 0, "A: chunks without wire yet keep their solid surface visible (no hole)")

	var stats: Dictionary = await _drain_wire(view)
	print("METRIC 2048 static2m request_ms=%d frames=%d first_visible_ms=%.1f max_frame_ms=%.1f total_ms=%.1f" % [
		request_ms, int(stats["frames"]), float(stats["first_visible_ms"]), float(stats["max_ms"]), float(stats["total_ms"])])
	check(int(stats["frames"]) > 1, "A: the build is spread over multiple frames (got %d)" % int(stats["frames"]))
	check(int(stats["frames"]) < 900, "A: the progressive build completes before the watchdog bound")
	check(float(stats["first_visible_ms"]) >= 0.0 and float(stats["first_visible_ms"]) < 100.0,
		"A: the first wire chunk becomes visible within the next frames (%.1f ms)" % float(stats["first_visible_ms"]))
	check(float(stats["max_ms"]) < FRAME_LIMIT_MS,
		"A: the worst build frame stays bounded (%.1f ms, limit %.0f ms)" % [
			float(stats["max_ms"]), FRAME_LIMIT_MS])
	check(view.wire_meshes.size() == total, "A: every chunk has a wire mesh after completion")
	check(_pitch_mismatch(view, 1) == 0, "A: every chunk carries exactly the requested 2 m pitch")
	check(_visible_wire_count(view) == total, "A: every completed chunk shows its wire")
	var solids_after := 0
	for start: Vector2i in view.meshes:
		if (view.meshes[start] as MeshInstance3D).visible:
			solids_after += 1
	check(solids_after == 0, "A: solid chunks are replaced only once their wire exists")

	# ---------------------------------------------------------------------
	# B. Pitch change while enabled: no stale density on screen, budgeted rebuild.
	# ---------------------------------------------------------------------
	started_ms = Time.get_ticks_msec()
	editor.set_wire_grid_step(2, false)
	var change_ms := Time.get_ticks_msec() - started_ms
	check(change_ms < REQUEST_FREEZE_LIMIT_MS,
		"B: a pitch change returns without a freeze (%d ms, limit %d ms)" % [change_ms, REQUEST_FREEZE_LIMIT_MS])
	check(_wrong_pitch_visible(view, 2) == 0, "B: no old-density wire stays visible during the rebuild")
	check(_wire_active(view), "B: the rebuilt pitch is queued progressively")
	var stats_b: Dictionary = await _drain_wire(view)
	check(int(stats_b["frames"]) > 1, "B: the pitch rebuild is spread over frames (got %d)" % int(stats_b["frames"]))
	check(int(stats_b["frames"]) < 900, "B: the pitch rebuild completes before the watchdog bound")
	check(float(stats_b["max_ms"]) < FRAME_LIMIT_MS,
		"B: the worst rebuild frame stays bounded (%.1f ms)" % float(stats_b["max_ms"]))
	check(_pitch_mismatch(view, 2) == 0, "B: every chunk carries exactly the requested 4 m pitch")

	# ---------------------------------------------------------------------
	# C. Disable: solids return, the document-scoped cache is kept and bounded.
	# ---------------------------------------------------------------------
	editor.show_wire(false)
	check(not _wire_active(view), "C: disabling Wire cancels any queued build")
	check(_visible_wire_count(view) == 0, "C: no wire mesh stays visible after disabling")
	var solids_restored := 0
	for start: Vector2i in view.meshes:
		if (view.meshes[start] as MeshInstance3D).visible:
			solids_restored += 1
	check(solids_restored == total, "C: the solid surface is restored for every chunk")
	check(view.wire_meshes.size() == total,
		"C: the disabled-wire cache stays document-scoped and bounded to one mesh per chunk (%d)" % view.wire_meshes.size())
	if view.has_method("release_wire_cache"):
		view.release_wire_cache()
		check(view.wire_meshes.is_empty() and view._wire_pitch_by_chunk.is_empty(),
			"C: release_wire_cache frees the retained wire meshes and pitch metadata")
	started_ms = Time.get_ticks_msec()
	editor.show_wire(true)
	var reenable_ms := Time.get_ticks_msec() - started_ms
	check(reenable_ms < REQUEST_FREEZE_LIMIT_MS,
		"C: re-enabling Wire returns without a freeze (%d ms)" % reenable_ms)
	check(_wire_active(view), "C: a released cache rebuilds progressively instead of blocking")
	await _drain_wire(view)
	check(_pitch_mismatch(view, 2) == 0, "C: the re-enabled wire matches the configured pitch")

	# ---------------------------------------------------------------------
	# D. A document switch releases the old cache and queues a fresh budgeted
	#    build for the new document instead of a synchronous rebuild.
	# ---------------------------------------------------------------------
	var doc2 := _make_doc(512)
	view.document = doc2
	view.bind(doc2)
	check(view.wire_meshes.is_empty(), "D: binding another document releases the wire mesh cache")
	check(view._wire_pitch_by_chunk.is_empty(), "D: the per-chunk pitch cache is released with the meshes")
	check(_wire_active(view), "D: a fresh progressive wire build is queued for the new document")
	check(int(view.meshes.size()) == 64, "D: the 512² document has the expected 64 chunks")
	await _drain_wire(view)
	check(_pitch_mismatch(view, 2) == 0, "D: the switched document finishes at the configured pitch")

	# A refresh during progressive construction must not let queue completion hide
	# the solid fallback for a chunk whose wire has not been generated yet.
	editor.set_wire_grid_step(4, false)
	await _drain_wire(view)
	editor.set_wire_grid_step(8, false)
	check(_wire_active(view), "E: the pitch change starts a progressive rebuild")
	view.refresh(Rect2i(Vector2i.ZERO, Vector2i(64, 64)))
	view.meshes[Vector2i(64, 0)].visible = true
	await _drain_wire(view)
	var stranded := 0
	for start: Vector2i in view.meshes:
		if view.wire_meshes.get(start) == null or (view.wire_meshes[start] as MeshInstance3D).mesh == null:
			if not (view.meshes[start] as MeshInstance3D).visible:
				stranded += 1
	check(stranded == 0, "E: a refresh during construction never leaves a hidden chunk without wire")
	check(_pitch_mismatch(view, 8) == 0, "E: every refreshed and queued chunk finishes at the requested pitch")
	# A later synchronous solid rebuild (camera/LOD path) must retain a visible
	# fallback while the progressive wire queue owns that chunk.
	editor.set_wire_grid_step(16, false)
	view.build_chunk(Vector2i(64, 0))
	check((view.meshes[Vector2i(64, 0)] as MeshInstance3D).visible,
		"E: a synchronous solid rebuild keeps the chunk visible until its wire exists")
	await _drain_wire(view)
	check(_pitch_mismatch(view, 16) == 0, "E: the queued wire repairs the synchronously rebuilt chunk")

	# Disabling mid-build cancels immediately and restores every solid surface.
	editor.set_wire_grid_step(32, false)
	check(_wire_active(view), "E: another active build exists before cancellation")
	editor.show_wire(false)
	check(not _wire_active(view), "E: disabling during construction cancels the queue")
	check(_visible_wire_count(view) == 0, "E: no wire remains visible after mid-build cancellation")
	var solids_cancelled := 0
	for start: Vector2i in view.meshes:
		if (view.meshes[start] as MeshInstance3D).visible:
			solids_cancelled += 1
	check(solids_cancelled == int(view.meshes.size()), "E: every solid surface returns after mid-build cancellation")

	# ---------------------------------------------------------------------
	# F. Auto density on a 2048² map: a zoom that changes the world pitch must
	#    rebuild through the budgeted queue, never a synchronous full-map loop,
	#    and never leave a stale-density wire on screen.
	# ---------------------------------------------------------------------
	editor.set_wire_grid_step(0, false)
	view.bind(doc)
	editor.show_wire(true)
	_drain_lod(view)
	check(int(view.meshes.size()) == 1024, "F: the 2048² document is bound for the auto-pitch case")
	view.distance = 80.0
	view.update_camera()
	await _drain_wire(view)
	var close_pitch: int = view.wire_world_pitch()
	check(close_pitch > 0, "F: close-range auto density resolves a world pitch")
	var auto_started := Time.get_ticks_usec()
	view.distance = 9000.0
	view.update_camera()
	var auto_ms := float(Time.get_ticks_usec() - auto_started) / 1000.0
	var auto_pitch: int = view.wire_world_pitch()
	check(auto_pitch > close_pitch, "F: zooming out raises the auto pitch (%d -> %d)" % [close_pitch, auto_pitch])
	check(auto_ms < REQUEST_FREEZE_LIMIT_MS,
		"F: an auto-pitch zoom returns without a full-map freeze (%.1f ms, limit %d ms)" % [auto_ms, REQUEST_FREEZE_LIMIT_MS])
	check(_wire_active(view), "F: the auto-pitch rebuild is queued progressively")
	check(_visible_wire_count(view) == 0,
		"F: no stale-density wire stays visible during the auto rebuild")
	check(_solid_visible_count(view) == int(view.meshes.size()),
		"F: solids cover every chunk while the auto wire is rebuilt")
	var stats_f: Dictionary = await _drain_wire(view)
	print("METRIC 2048 auto request_ms=%.1f frames=%d first_visible_ms=%.1f max_frame_ms=%.1f total_ms=%.1f" % [
		auto_ms, int(stats_f["frames"]), float(stats_f["first_visible_ms"]), float(stats_f["max_ms"]), float(stats_f["total_ms"])])
	check(_visible_wire_count(view) == int(view.meshes.size()),
		"F: every chunk finishes the auto rebuild with a visible wire")
	check(_hidden_without_wire(view) == 0, "F: no chunk stays hidden without wire after the auto rebuild")

	# ---------------------------------------------------------------------
	# G. Sculpting a chunk that the queue has not reached yet: its solid stays
	#    visible, the rebuild keeps its place and the final pitch is exact.
	# ---------------------------------------------------------------------
	editor.set_wire_grid_step(8, false)
	await _drain_wire(view)
	editor.set_wire_grid_step(16, false)
	check(_wire_active(view), "G: a static pitch rebuild is active before the sculpt")
	var pending_start := Vector2i(0, 0)
	check(not _chunk_wire_ready(view, pending_start), "G: the sculpt target chunk is still pending")
	doc.begin_stroke()
	doc.dab(Vector2(32, 32), 16.0, 40.0)
	doc.end_stroke()
	view.refresh(Rect2i(Vector2i.ZERO, Vector2i(64, 64)))
	check((view.meshes[pending_start] as MeshInstance3D).visible,
		"G: a sculpted pending chunk keeps its solid fallback visible")
	await _drain_wire(view)
	check(_pitch_mismatch(view, 16) == 0, "G: the sculpted pending chunk finishes at the requested pitch")
	check(_hidden_without_wire(view) == 0, "G: the pending-chunk sculpt leaves no hidden hole")
	doc.undo()
	view.refresh(Rect2i(Vector2i.ZERO, Vector2i(64, 64)))
	check((view.meshes[pending_start] as MeshInstance3D).visible == false and view.wire_meshes.has(pending_start),
		"G: undo rebuilds the completed chunk's wire instead of leaving the solid hidden")

	# ---------------------------------------------------------------------
	# H. Sculpting an already built chunk rewrites both the solid mesh and its
	#    wire, and Undo/Redo keep the wire consistent at the configured pitch.
	# ---------------------------------------------------------------------
	var built_start := Vector2i(512, 512)
	check(_chunk_wire_ready(view, built_start), "H: the centre chunk has completed wire before the sculpt")
	var built_mesh_before: Mesh = view.meshes[built_start].mesh
	var height_index := 544 * 2048 + 544
	var height_before: float = view.document.package.terrain.heights[height_index]
	doc.begin_stroke()
	doc.dab(Vector2(544, 544), 24.0, 30.0)
	doc.end_stroke()
	view.refresh(Rect2i(Vector2i(512, 512), Vector2i(64, 64)))
	check(view.meshes[built_start].mesh != built_mesh_before, "H: the sculpted built chunk gets a new solid mesh")
	check(float(view.document.package.terrain.heights[height_index]) > height_before, "H: the sculpt changed the canonical sample")
	check(_chunk_wire_ready(view, built_start), "H: the rebuilt chunk keeps a rendered wire")
	check(int(view._wire_pitch_by_chunk.get(built_start, -1)) == 16,
		"H: the rebuilt wire carries the configured static pitch")
	doc.undo()
	view.refresh(Rect2i(Vector2i(512, 512), Vector2i(64, 64)))
	check(is_equal_approx(float(view.document.package.terrain.heights[height_index]), height_before),
		"H: Undo restores the canonical height")
	check(_pitch_mismatch(view, 16) == 0, "H: Undo rebuilds every chunk's wire at the same pitch")
	doc.redo()
	view.refresh(Rect2i(Vector2i(512, 512), Vector2i(64, 64)))
	check(float(view.document.package.terrain.heights[height_index]) > height_before,
		"H: Redo restores the edited height")
	check(_hidden_without_wire(view) == 0, "H: Redo leaves no chunk hidden without wire")

	# ---------------------------------------------------------------------
	# I. LOD changes under a fixed static pitch: the queue may replace solid
	#    geometry, but no wire may change pitch, disappear or double up.
	# ---------------------------------------------------------------------
	var wire_mesh_count_before: int = view.wire_meshes.size()
	view.distance = 200.0
	view.update_camera()
	view.distance = 8000.0
	view.update_camera()
	var lod_frames := 0
	while not view.lod_queue.is_empty() and lod_frames < 900:
		view.step_lod_queue(16)
		await process_frame
		lod_frames += 1
	_drain_lod(view)
	await _drain_wire(view)
	check(lod_frames < 900, "I: the LOD queue drains within the watchdog bound")
	check(_pitch_mismatch(view, 16) == 0, "I: an LOD change never changes the static wire pitch")
	check(view.wire_meshes.size() == wire_mesh_count_before,
		"I: an LOD change keeps exactly one wire mesh per chunk (%d)" % view.wire_meshes.size())
	check(_hidden_without_wire(view) == 0, "I: an LOD change leaves no hidden chunk without wire")
	check(_visible_wire_count(view) == int(view.meshes.size()),
		"I: every chunk shows its wire after the LOD change")

	# ---------------------------------------------------------------------
	# J. View-mode switches keep the completed wire intact and cancel nothing.
	# ---------------------------------------------------------------------
	var modes = editor.workspace_state.CenterMode
	editor.set_center_mode(modes.VIEW_2D)
	await process_frame
	editor.set_center_mode(modes.SPLIT_3D_2D)
	await process_frame
	check(not _wire_active(view), "J: a view-mode switch never leaves a wire queue running")
	check(_visible_wire_count(view) == int(view.meshes.size()),
		"J: switching to 2D and back keeps every completed wire")
	check(_pitch_mismatch(view, 16) == 0, "J: a view-mode switch preserves the configured pitch")

	# ---------------------------------------------------------------------
	# K. Closing the document during an active build cancels all abandoned
	#    work and releases the cache; a later bind builds fresh.
	# ---------------------------------------------------------------------
	editor.set_wire_grid_step(32, false)
	check(_wire_active(view), "K: a build is active before the document closes")
	view.bind(null)
	check(not _wire_active(view), "K: closing the document cancels the queued wire build")
	check(view.wire_meshes.is_empty() and view.meshes.is_empty(),
		"K: closing the document releases every chunk and wire mesh")
	check(view.lod_queue.is_empty(), "K: closing the document releases the LOD queue")
	check(not view.is_processing(), "K: closing the document stops per-frame work")
	view.bind(doc)
	editor.show_wire(true)
	_drain_lod(view)
	await _drain_wire(view)
	check(_pitch_mismatch(view, 32) == 0, "K: a reopened document finishes at the configured pitch")

	# ---------------------------------------------------------------------
	# L. Repeated pitch changes interrupt cleanly with a bounded cache.
	# ---------------------------------------------------------------------
	for pitch: int in [1, 2, 4, 8, 16, 32, 16, 8, 4, 2]:
		editor.set_wire_grid_step(pitch, false)
		if pitch % 4 == 0:
			await process_frame
	await _drain_wire(view)
	check(_pitch_mismatch(view, 2) == 0, "L: ten interrupted pitch changes finish at the last pitch")
	check(view.wire_meshes.size() == int(view.meshes.size()),
		"L: repeated pitch changes keep one wire mesh per chunk (%d)" % view.wire_meshes.size())
	check(view._wire_pitch_by_chunk.size() <= int(view.meshes.size()),
		"L: the pitch metadata cache stays bounded across repeated changes")
	check(_hidden_without_wire(view) == 0, "L: repeated pitch changes leave no hidden hole")

	editor.free()
	await process_frame

	# ---------------------------------------------------------------------
	# M. Close and reopen the editor: a fresh instance owns a fresh cache.
	# ---------------------------------------------------------------------
	var editor2 := EditorScene.instantiate()
	editor2.settings_path = "user://t81-wire-progressive.cfg"
	root.add_child(editor2)
	editor2.size = Vector2(1280, 720)
	for _i in 3:
		await process_frame
	var doc3 := _make_doc(1024)
	editor2.scene_view.document = doc3
	editor2.scene_view.bind(doc3)
	editor2.set_wire_grid_step(4, false)
	editor2.show_wire(true)
	var view2 = editor2.scene_view
	_drain_lod(view2)
	var stats_m: Dictionary = await _drain_wire(view2)
	print("METRIC 1024 static4m request_ms=0 frames=%d first_visible_ms=%.1f max_frame_ms=%.1f total_ms=%.1f" % [
		int(stats_m["frames"]), float(stats_m["first_visible_ms"]), float(stats_m["max_ms"]), float(stats_m["total_ms"])])
	check(int(view2.meshes.size()) == 256, "M: the reopened editor loads the expected 256 chunks")
	check(_pitch_mismatch(view2, 4) == 0, "M: the reopened editor builds every wire at the configured pitch")
	check(_visible_wire_count(view2) == int(view2.meshes.size()),
		"M: the reopened editor shows every wire chunk")
	editor2.free()
	await process_frame
	print("T-81 progressive static wire verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
