extends SceneTree
## Performance witness: GPU/frame resources, the first visually updated frame
## after a composed merge preview, an actual Blend brush upload-to-frame, and
## main-thread frame stalls. Measurements only; no production behavior changes.

const EditorScene := preload("res://editor.tscn")
const Terrain := preload("res://formats/terrain_v5.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const BrushPanel := preload("res://tools/brush_panel.gd")

var failures := 0
var editor = null


func _initialize() -> void:
	call_deferred("run")
	create_timer(180.0).timeout.connect(func():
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
	var a := 1 + 1 * row
	var b := 40 + 1 * row
	var original: PackedFloat32Array = document.package.terrain.heights.duplicate()
	document.set_height(a, original[a] + 3.0)
	var base_colour: int = document.package.terrain.source_material_value(Terrain.Layer.COLOR, b)
	document.apply_materials(Terrain.Layer.COLOR, {b: (base_colour ^ 0x010000) & 0xffffff})
	var ter_path := map_path.get_basename() + ".ter"
	var external_ter := Terrain.new()
	if external_ter.decode(FileAccess.get_file_as_bytes(ter_path)):
		var encoded := external_ter.encode({a: float(external_ter.heights[a]) + 5.0}, {b: (base_colour ^ 0x020000) & 0xffffff})
		if not encoded.is_empty():
			var handle := FileAccess.open(ter_path, FileAccess.WRITE)
			handle.store_buffer(encoded)
			handle.close()
	var plan := SemanticMerge.preview(document)
	check(bool(plan.get("ok", false)), "setup: the metrics merge plan is available")
	await RenderingServer.frame_post_draw
	var before := Time.get_ticks_usec()
	editor.scene_view.apply_merge_preview(SemanticMerge.compose_visual(plan, {}))
	await RenderingServer.frame_post_draw
	var first_frame_ms := (Time.get_ticks_usec() - before) / 1000.0
	check(first_frame_ms > 0.0 and first_frame_ms < 5000.0, "first visually updated frame after the preview is bounded: %.1f ms" % first_frame_ms)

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
	check(max_delta_ms > 0.0 and max_delta_ms < 5000.0, "main-thread frame stalls are bounded: %.1f ms" % max_delta_ms)

	# Actual Blend brush path: a smooth dab uploads the changed surface to the
	# next rendered frame.
	var blend_before := Time.get_ticks_usec()
	editor.brush_panel.mode = BrushPanel.Mode.BLEND
	editor.brush_panel.radius_m = 32.0
	editor.brush_panel.apply_dab(document, Vector2(float(dims.x) * 0.5, float(dims.y) * 0.5))
	await RenderingServer.frame_post_draw
	var blend_frame_ms := (Time.get_ticks_usec() - blend_before) / 1000.0
	check(blend_frame_ms > 0.0 and blend_frame_ms < 5000.0, "Blend brush upload-to-frame is bounded: %.1f ms" % blend_frame_ms)

	var draw_calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var objects := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var static_mib := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	# TIME_FPS follows window focus and OS throttling, not scene cost; report it
	# as indicative and cite the measured frame time as the reproducible basis.
	var fps_indicative := Performance.get_monitor(Performance.TIME_FPS)
	check(draw_calls >= 0 and primitives >= 0 and objects >= 0 and static_mib > 0.0, "GPU/frame monitors are available")
	print("MEASURE gpu draw_calls=%d primitives=%d objects=%d static_mib=%.1f fps_indicative=%.1f avg_frame_ms=%.1f first_preview_frame_ms=%.1f blend_upload_frame_ms=%.1f max_frame_stall_ms=%.1f" % [
		int(draw_calls), int(primitives), int(objects), static_mib, fps_indicative, average_frame_ms, first_frame_ms, blend_frame_ms, max_delta_ms])
	check((document.package.objects[0]["transform"] as Transform3D).origin.is_finite(), "document state remains valid")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
