extends SceneTree
## Performance witness: GPU/frame resources, renderer memory, the first
## visually changed frame after a composed merge preview, both a height-smooth
## and a coverage Blend dab, main-thread/render timings, and a 512/1024/2048
## synthetic composition matrix. Measurements only; no production behavior
## changes. The scale matrix measures composition, not GPU rendering, and says
## so explicitly.

const EditorScene := preload("res://editor.tscn")
const Terrain := preload("res://formats/terrain_v5.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const BrushPanel := preload("res://tools/brush_panel.gd")

var failures := 0
var editor = null


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func copy_file(from_path: String, to_path: String) -> bool:
	var input := FileAccess.open(from_path, FileAccess.READ)
	if input == null:
		return false
	var output := FileAccess.open(to_path, FileAccess.WRITE)
	if output == null:
		input.close()
		return false
	output.store_buffer(input.get_buffer(input.get_length()))
	output.close()
	input.close()
	return true


## Exact rendered-state digest for the first-changed-frame proof.
func _image_digest() -> String:
	var texture := root.get_texture()
	if texture == null:
		return ""
	var image := texture.get_image()
	if image == null:
		return ""
	var data := image.get_data()
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if context.update(data) != OK:
		return ""
	return context.finish().hex_encode()


## Synthetic plan for the scale matrix: pure arrays, no document or disk.
func _synthetic_plan(samples: int, conflict_count: int) -> Dictionary:
	var side := int(sqrt(float(samples)))
	var dims := Vector2i(side, side)
	var baseline := PackedFloat32Array()
	baseline.resize(samples)
	var local := baseline.duplicate()
	local.fill(1.0)
	var external := baseline.duplicate()
	external.fill(2.0)
	var colours := PackedInt32Array()
	colours.resize(samples)
	colours.fill(0x101010)
	var blocks := maxi((dims.x / Terrain.BLOCK) * (dims.y / Terrain.BLOCK), 1)
	var tiles: Array = []
	tiles.resize(blocks)
	tiles.fill(0x11111111)
	var weights: Array = [PackedByteArray(), PackedByteArray(), PackedByteArray()]
	for lane in 3:
		weights[lane].resize(samples)
		weights[lane].fill(10)
	var local_weights: Array = weights.duplicate(true)
	local_weights[0].fill(20)
	var external_weights: Array = weights.duplicate(true)
	external_weights[0].fill(30)
	var conflicts: Array = []
	if conflict_count > 0:
		var stride := maxi(samples / conflict_count, 1)
		for index in conflict_count:
			conflicts.append((index * stride) % samples)
	return {
		"ok": true,
		"documentId": 1,
		"terrainName": "scale-matrix",
		"terrainDimensions": dims,
		"terrainOrigin": Vector2i.ZERO,
		"merged": baseline.duplicate(),
		"mergedColors": colours.duplicate(),
		"tileMerged": tiles.duplicate(),
		"weightMerged": weights.duplicate(true),
		"baselineHeights": baseline,
		"localHeights": local,
		"externalHeights": external,
		"baselineColors": colours,
		"localColors": colours.duplicate(),
		"externalColors": colours.duplicate(),
		"tileBaseline": tiles,
		"tileLocal": tiles.duplicate(),
		"tileExternal": tiles.duplicate(),
		"weightBaseline": weights,
		"weightLocal": local_weights,
		"weightExternal": external_weights,
		"conflicts": conflicts,
		"colourConflicts": [],
		"tileConflicts": [],
		"weightConflicts": [],
		"objectBaseline": {},
		"objectLocal": {},
		"objectExternal": {},
		"objectLocalDeleted": {},
		"objectExternalDeleted": {},
		"pathBaseline": {},
		"pathLocal": {},
		"pathExternal": {},
		"pathNames": {},
	}


func _scale_case(samples: int, conflict_count: int, label: String, budget_ms: float) -> void:
	var plan := _synthetic_plan(samples, conflict_count)
	var decisions := {}
	for raw_index in plan["conflicts"]:
		decisions[int(raw_index)] = "external"
	var started := Time.get_ticks_usec()
	var view := SemanticMerge.compose_visual(plan, decisions, "composed")
	var elapsed_ms := (Time.get_ticks_usec() - started) / 1000.0
	var view_heights: PackedFloat32Array = view.get("heights", PackedFloat32Array())
	check(bool(view.get("active", false)) and view_heights.size() == samples,
		"scale " + label + ": composed preview has the full sample grid")
	check(elapsed_ms < budget_ms, "scale %s composition bounded: %.1f ms < %.1f ms" % [label, elapsed_ms, budget_ms])
	print("MEASURE scale %s samples=%d conflicts=%d compose_ms=%.1f static_mib=%.1f" % [
		label, samples, conflict_count, elapsed_ms, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])


func run_scale_matrix() -> void:
	# Composition cost only; GPU rendering is measured on the fixture above.
	_scale_case(512 * 512, 64, "512", 500.0)
	_scale_case(1024 * 1024, 128, "1024", 1000.0)
	_scale_case(2048 * 2048, 256, "2048", 2000.0)
	_scale_case(512 * 512, 512, "512-dense", 500.0)
	var repeat_plan := _synthetic_plan(512 * 512, 64)
	var repeat_decisions := {}
	for raw_index in repeat_plan["conflicts"]:
		repeat_decisions[int(raw_index)] = "external"
	var max_repeat_ms := 0.0
	for _iteration in 20:
		var started := Time.get_ticks_usec()
		var _view := SemanticMerge.compose_visual(repeat_plan, repeat_decisions, "composed")
		max_repeat_ms = maxf(max_repeat_ms, (Time.get_ticks_usec() - started) / 1000.0)
	check(max_repeat_ms < 500.0, "scale repeat: 20 compositions bounded: %.1f ms" % max_repeat_ms)
	print("MEASURE scale repeat iterations=20 max_compose_ms=%.1f" % max_repeat_ms)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	var brave := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var folder := scratch.path_join("map")
	DirAccess.make_dir_recursive_absolute(folder)
	var stem := brave.get_file().get_basename().to_lower()
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_basename() != stem:
			continue
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	var map_path := folder.path_join(brave.get_file())
	root.size = Vector2i(1280, 720)
	var cfg := scratch.path_join("metrics.cfg")
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	check(editor.open_map(map_path), "setup: the metrics map opens")
	await _settle(3)
	var document = editor.document
	var dims: Vector2i = document.package.terrain.dimensions
	var row := dims.x
	var centre := (dims.y / 2) * row + dims.x / 2
	var a := centre
	var b := centre + 1
	var original: PackedFloat32Array = document.package.terrain.heights.duplicate()
	document.set_height(a, original[a] + 5.0)
	var base_colour: int = document.package.terrain.source_material_value(Terrain.Layer.COLOR, b)
	document.apply_materials(Terrain.Layer.COLOR, {b: (base_colour ^ 0x010000) & 0xffffff})
	var ter_path := map_path.get_basename() + ".ter"
	var external_ter := Terrain.new()
	if external_ter.decode(FileAccess.get_file_as_bytes(ter_path)):
		var encoded := external_ter.encode({a: float(external_ter.heights[a]) + 7.0}, {b: (base_colour ^ 0x020000) & 0xffffff})
		if not encoded.is_empty():
			var handle := FileAccess.open(ter_path, FileAccess.WRITE)
			handle.store_buffer(encoded)
			handle.close()
	var plan := SemanticMerge.preview(document)
	check(bool(plan.get("ok", false)), "setup: the metrics merge plan is available")
	await RenderingServer.frame_post_draw
	var digest_before := _image_digest()
	var apply_started := Time.get_ticks_usec()
	editor.scene_view.apply_merge_preview(SemanticMerge.compose_visual(plan, {}))
	var main_thread_ms := (Time.get_ticks_usec() - apply_started) / 1000.0
	var first_changed_ms := -1.0
	for _frame in 4:
		await RenderingServer.frame_post_draw
		if _image_digest() != digest_before:
			first_changed_ms = (Time.get_ticks_usec() - apply_started) / 1000.0
			break
	check(main_thread_ms >= 0.0 and main_thread_ms < 500.0, "preview main-thread processing bounded: %.1f ms" % main_thread_ms)
	check(first_changed_ms >= 0.0 and first_changed_ms < 500.0,
		"first changed rendered frame bounded: %.1f ms" % first_changed_ms)

	# Main-thread stalls over 60 frames while the preview is active.
	var max_delta_ms := 0.0
	var frame_total_ms := 0.0
	var previous := Time.get_ticks_usec()
	for _i in 60:
		await process_frame
		var now := Time.get_ticks_usec()
		var delta_ms := (now - previous) / 1000.0
		frame_total_ms += delta_ms
		max_delta_ms = maxf(max_delta_ms, delta_ms)
		previous = now
	var average_frame_ms := frame_total_ms / 60.0
	check(max_delta_ms > 0.0 and max_delta_ms < 500.0, "main-thread frame stalls bounded: %.1f ms" % max_delta_ms)

	# Height-smooth Blend dab: an active stroke plus upload to the next frame.
	var height_before: float = document.package.terrain.heights[centre]
	var blend_before := Time.get_ticks_usec()
	editor.brush_panel.surface.selected = 0
	editor.brush_panel.mode = BrushPanel.Mode.BLEND
	editor.brush_panel.radius_m = 32.0
	var height_started: bool = document.begin_stroke(Terrain.Layer.HEIGHT)
	editor.brush_panel.apply_dab(document, Vector2(float(dims.x) * 0.5, float(dims.y) * 0.5))
	document.end_stroke()
	await RenderingServer.frame_post_draw
	var blend_frame_ms := (Time.get_ticks_usec() - blend_before) / 1000.0
	check(height_started and document.package.terrain.heights[centre] != height_before,
		"smooth height dab changes the selected height")
	check(blend_frame_ms > 0.0 and blend_frame_ms < 500.0, "smooth height dab upload-to-frame bounded: %.1f ms" % blend_frame_ms)

	# Coverage Blend dab: select the coverage tab/lane and prove the selected
	# coverage values change on the committed terrain.
	var terrain: Terrain = document.package.terrain
	var coverage_centre := (dims.y / 2 + 2) * row + dims.x / 2 + 1
	var coverage_before: int = terrain.source_material_value(2, coverage_centre)
	var edits_before: int = terrain.weight_edits[2].size()
	editor.brush_panel.surface.selected = 3
	editor.brush_panel.alpha_lane.value = 1
	editor.brush_panel.alpha_value.value = 222
	editor.brush_panel.mode = BrushPanel.Mode.BLEND
	editor.brush_panel.radius_m = 32.0
	var coverage_started := Time.get_ticks_usec()
	var coverage_stroke: bool = document.begin_stroke(2)
	editor.brush_panel.apply_dab(document, Vector2(float(dims.x) * 0.5, float(dims.y) * 0.5))
	document.end_stroke()
	await RenderingServer.frame_post_draw
	var coverage_frame_ms := (Time.get_ticks_usec() - coverage_started) / 1000.0
	var coverage_changed := false
	for raw_index in terrain.weight_edits[2]:
		var index := int(raw_index)
		if int(terrain.weight_edits[2][raw_index]) != terrain.source_material_value(2, index):
			coverage_changed = true
			break
	check(coverage_stroke and terrain.weight_edits[2].size() > edits_before and coverage_changed,
		"coverage Blend dab changes the selected coverage values (source %d)" % coverage_before)
	check(coverage_frame_ms > 0.0 and coverage_frame_ms < 500.0,
		"coverage dab upload-to-frame bounded: %.1f ms" % coverage_frame_ms)

	var draw_calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var objects := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var static_mib := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var video_mib := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var texture_mib := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	var buffer_mib := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0
	# TIME_FPS follows window focus and OS throttling, not scene cost; report it
	# as indicative and cite the measured frame time as the reproducible basis.
	var fps_indicative := Performance.get_monitor(Performance.TIME_FPS)
	check(draw_calls >= 0 and primitives >= 0 and objects >= 0 and static_mib > 0.0, "GPU/frame monitors are available")
	check(video_mib >= 0.0 and texture_mib >= 0.0 and buffer_mib >= 0.0, "renderer video/texture/buffer memory monitors are available")
	print("MEASURE gpu draw_calls=%d primitives=%d objects=%d static_mib=%.1f video_mib=%.1f texture_mib=%.1f buffer_mib=%.1f fps_indicative=%.1f avg_frame_ms=%.1f preview_main_ms=%.1f first_changed_frame_ms=%.1f height_blend_ms=%.1f coverage_blend_ms=%.1f max_frame_stall_ms=%.1f" % [
		int(draw_calls), int(primitives), int(objects), static_mib, video_mib, texture_mib, buffer_mib,
		fps_indicative, average_frame_ms, main_thread_ms, first_changed_ms, blend_frame_ms, coverage_frame_ms, max_delta_ms])
	run_scale_matrix()
	check((document.package.objects[0]["transform"] as Transform3D).origin.is_finite(), "document state remains valid")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
