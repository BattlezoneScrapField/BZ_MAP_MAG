extends SceneTree
## Wireframe rendering probe (SAIHANDOFF-45 R01).
##
## Renders the real editor 3D viewport with Wire enabled from several camera poses and
## writes true framebuffer PNGs, so the wire defects are diagnosed from pixels instead
## of guesses. Prints one SHOT= line per capture and one STATS= line per pose.
##
## Usage (GPU, not headless):
##   godot --path app --resolution 1120x690 --script res://tests/wire_render_probe.gd -- <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

const SIDE := 1024


func _initialize() -> void:
	call_deferred("run")


func _make_doc() -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(SIDE, SIDE)
	terrain.origin = Vector2i(-SIDE / 2, -SIDE / 2)
	terrain.heights.resize(SIDE * SIDE)
	for z in SIDE:
		for x in SIDE:
			var fx := float(x) * 0.017
			var fz := float(z) * 0.013
			var value := sin(fx) * cos(fz) * 26.0 + sin(fx * 3.7 + fz * 2.1) * 9.0 + cos(fz * 0.6) * 18.0
			terrain.heights[z * SIDE + x] = 100.0 + value
	terrain.min_height = 40.0
	terrain.max_height = 170.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _mesh_stats(view) -> String:
	var surfaces := 0
	var vertices := 0
	var solid_visible := 0
	var wire_visible := 0
	var wire_lines := 0
	for instance: MeshInstance3D in view.meshes.values():
		if instance.visible:
			solid_visible += 1
		if instance.mesh == null:
			continue
		for surface in instance.mesh.get_surface_count():
			surfaces += 1
			vertices += instance.mesh.surface_get_array_len(surface)
	for instance: MeshInstance3D in view.wire_meshes.values():
		if not instance.visible:
			continue
		wire_visible += 1
		if instance.mesh != null and instance.mesh.get_surface_count() == 1:
			wire_lines += instance.mesh.surface_get_array_len(0)
	return "chunks=%d wire=%d/%d lines=%d solid_visible=%d surfaces=%d vertices=%d decim=%d" % [
		view.meshes.size(), wire_visible, view.wire_meshes.size(), wire_lines, solid_visible,
		surfaces, vertices, view.wire_decimation(int(view.chunk_steps.get(Vector2i(0, 0), 1)))]


func _center_chunk(_view) -> Vector2i:
	var start := (Vector2i(SIDE, SIDE) / 2 / 64) * 64
	return start


func _drain_lod(view) -> void:
	for _i in 64:
		if view.lod_queue.is_empty():
			break
		view.step_lod_queue(64)


func _wire_histogram(view) -> String:
	var buckets := {}
	for start: Vector2i in view.chunk_steps:
		var step := int(view.chunk_steps[start])
		var key := "step%d" % step
		var entry: Array = buckets.get(key, [0, 0])
		entry[0] = int(entry[0]) + 1
		entry[1] = view.wire_decimation(step)
		buckets[key] = entry
	var parts: Array[String] = []
	for key in buckets:
		parts.append("%s x%d stride=%d" % [key, int(buckets[key][0]), int(buckets[key][1])])
	parts.sort()
	return "per_pixel=%.3f | %s" % [view.samples_per_pixel(), ", ".join(parts)]


func _shot(name: String, view, scratch: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = view.viewport.get_texture().get_image()
	if image == null or image.is_empty():
		printerr("FAIL: viewport texture unavailable for " + name)
		return
	image.save_png(scratch.path_join(name))
	print("SHOT=%s (%dx%d)" % [name, image.get_width(), image.get_height()])
	print("STATS %s | %s" % [name, _mesh_stats(view)])
	print("WIRE %s | %s" % [name, _wire_histogram(view)])


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass scratch_dir")
		quit(1)
		return
	var scratch := String(args[0])
	DirAccess.make_dir_recursive_absolute(scratch)

	var editor := EditorScene.instantiate()
	root.add_child(editor)
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1120, 690)
	root.size = Vector2i(1120, 690)
	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	doc.terrain_changed.connect(editor.mark_refresh)
	editor.scene_view.bind(doc)
	_drain_lod(editor.scene_view)
	editor.scene_view.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	editor.scene_view.center = editor.scene_view.point_world(Vector2(SIDE * 0.5, SIDE * 0.5))
	editor.show_wire(true)
	await process_frame
	await process_frame

	# Near / low grazing angle
	editor.scene_view.set_view(false)
	editor.scene_view.distance = 90.0
	editor.scene_view.pitch = 0.18
	editor.scene_view.yaw = 0.55
	editor.scene_view.update_camera()
	_drain_lod(editor.scene_view)
	editor.show_wire(false)
	editor.show_wire(true)
	_drain_lod(editor.scene_view)
	await _shot("wire-near-low.png", editor.scene_view, scratch)

	# Far / high orbit
	editor.scene_view.distance = 1200.0
	editor.scene_view.pitch = 0.62
	editor.scene_view.yaw = 2.1
	editor.scene_view.update_camera()
	_drain_lod(editor.scene_view)
	editor.show_wire(false)
	editor.show_wire(true)
	await _shot("wire-far-high.png", editor.scene_view, scratch)

	# Orbit to the opposite heading at medium distance
	editor.scene_view.distance = 420.0
	editor.scene_view.pitch = 0.42
	editor.scene_view.yaw = 4.0
	editor.scene_view.update_camera()
	_drain_lod(editor.scene_view)
	editor.show_wire(false)
	editor.show_wire(true)
	await _shot("wire-orbit-opposite.png", editor.scene_view, scratch)

	# Orthographic top view
	editor.scene_view.distance = 700.0
	editor.scene_view.pitch = 1.54
	editor.scene_view.yaw = 0.0
	editor.scene_view.update_camera()
	_drain_lod(editor.scene_view)
	editor.show_wire(false)
	editor.show_wire(true)
	await _shot("wire-top.png", editor.scene_view, scratch)

	# Diagnostic: colour the line material red and the solid terrain material blue.
	# Whatever stays tan in this frame belongs to neither pass.
	editor.scene_view.wire_material.albedo_color = Color(1.0, 0.0, 0.0)
	editor.scene_view.terrain_material.albedo_color = Color(0.0, 0.0, 1.0)
	var visible_nodes := 0
	for child in editor.scene_view.world.get_children():
		if child is MeshInstance3D and child.visible:
			var mi: MeshInstance3D = child
			visible_nodes += 1
			if visible_nodes <= 6:
				var prim := -1
				if mi.mesh != null and mi.mesh.get_surface_count() > 0:
					prim = mi.mesh.surface_get_primitive_type(0)
				print("VISIBLE mesh=%s prim=%d surfaces=%d aabb=%s" % [
					mi.name, prim, mi.mesh.get_surface_count() if mi.mesh != null else -1,
					str(mi.mesh.get_aabb()) if mi.mesh != null else "-"])
	print("VISIBLE mesh instances in world = %d" % visible_nodes)
	await _shot("wire-top-red.png", editor.scene_view, scratch)
	var center_chunk := _center_chunk(editor.scene_view)
	for start: Vector2i in editor.scene_view.wire_meshes:
		var instance: MeshInstance3D = editor.scene_view.wire_meshes[start]
		if not instance.visible:
			continue
		var index_count := 0
		if instance.mesh != null and instance.mesh.get_surface_count() == 1:
			index_count = instance.mesh.surface_get_array_index_len(0)
		if start == center_chunk:
			var center_mesh: Mesh = instance.mesh
			print("DIAG center chunk %s step=%d stride=%d indices=%d verts=%d prim=%d format=%d" % [str(start),
				int(editor.scene_view.chunk_steps.get(start, 0)),
				editor.scene_view.wire_decimation(int(editor.scene_view.chunk_steps.get(start, 0))),
				center_mesh.surface_get_array_index_len(0),
				center_mesh.surface_get_array_len(0),
				center_mesh.surface_get_primitive_type(0),
				center_mesh.surface_get_format(0)])
			var wire_arrays: Array = center_mesh.surface_get_arrays(0)
			var wire_points: PackedVector3Array = wire_arrays[Mesh.ARRAY_VERTEX]
			var wire_indices: PackedInt32Array = wire_arrays[Mesh.ARRAY_INDEX]
			var bad_indices := 0
			var bad_points := 0
			var min_index := 1 << 30
			var max_index := -1
			for value: int in wire_indices:
				min_index = mini(min_index, value)
				max_index = maxi(max_index, value)
				if value < 0 or value >= wire_points.size():
					bad_indices += 1
			for point: Vector3 in wire_points:
				if not point.is_finite():
					bad_points += 1
			print("DIAG center wire indices %d..%d bad=%d nonfinite_points=%d" % [min_index, max_index, bad_indices, bad_points])
	# Only the centre chunk's wire stays visible: if the filled square survives, it is
	# that chunk's line surface; if it vanishes, something else draws it.
	for start: Vector2i in editor.scene_view.wire_meshes:
		if start != center_chunk:
			(editor.scene_view.wire_meshes[start] as MeshInstance3D).hide()
	await _shot("wire-center-only.png", editor.scene_view, scratch)
	print("DIAG marker visible=%s cursor_surfaces=%d square=%s radius_m=%.1f" % [
		str(editor.scene_view.marker.visible),
		editor.scene_view._cursor_mesh.get_surface_count(),
		str(editor.scene_view.square_brush),
		float(editor.scene_view.radius_m)])
	var center_instance: MeshInstance3D = editor.scene_view.wire_meshes[center_chunk]
	center_instance.mesh = null
	await _shot("wire-center-nomesh.png", editor.scene_view, scratch)
	# Rebuild the same chunk as a full-density grid (stride 1) to separate mesh-data
	# construction from the renderer.
	var full_points: PackedVector3Array = editor.scene_view._chunk_buffers.get(Vector2i(65, 65), [[]])[0]
	var full_lines := PackedInt32Array()
	for j in 65:
		for i in 64:
			full_lines.append(j * 65 + i)
			full_lines.append(j * 65 + i + 1)
	for j in 64:
		for i in 65:
			full_lines.append(j * 65 + i)
			full_lines.append((j + 1) * 65 + i)
	var full_arrays := []
	full_arrays.resize(Mesh.ARRAY_MAX)
	full_arrays[Mesh.ARRAY_VERTEX] = full_points
	full_arrays[Mesh.ARRAY_INDEX] = full_lines
	var full_mesh := ArrayMesh.new()
	full_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, full_arrays)
	full_mesh.surface_set_material(0, editor.scene_view.wire_material)
	center_instance.mesh = full_mesh
	await _shot("wire-center-fullstride.png", editor.scene_view, scratch)
	print("DIAG full grid verts=%d indices=%d aabb=%s" % [full_points.size(), full_lines.size(),
		str(full_mesh.get_aabb())])
	# Synthetic reference: the same line construction in the same world, away from the
	# terrain, tells whether the fill comes from the mesh data or the renderer.
	var synthetic := MeshInstance3D.new()
	var points := PackedVector3Array()
	for j in 9:
		for i in 9:
			points.append(Vector3(float(i) * 16.0, 400.0, float(j) * 16.0))
	var lines := PackedInt32Array()
	for j in 9:
		for i in 8:
			lines.append(j * 9 + i)
			lines.append(j * 9 + i + 1)
	for j in 8:
		for i in 9:
			lines.append(j * 9 + i)
			lines.append((j + 1) * 9 + i)
	var synthetic_arrays := []
	synthetic_arrays.resize(Mesh.ARRAY_MAX)
	synthetic_arrays[Mesh.ARRAY_VERTEX] = points
	synthetic_arrays[Mesh.ARRAY_INDEX] = lines
	var synthetic_mesh := ArrayMesh.new()
	synthetic_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, synthetic_arrays)
	synthetic_mesh.surface_set_material(0, editor.scene_view.wire_material)
	synthetic.mesh = synthetic_mesh
	var center_world: Vector3 = editor.scene_view.point_world(Vector2(SIDE * 0.5, SIDE * 0.5))
	synthetic.position = center_world + Vector3(-64, 300, -64)
	editor.scene_view.world.add_child(synthetic)
	await _shot("wire-synthetic.png", editor.scene_view, scratch)
	synthetic.queue_free()
	# No wire at all: any remaining geometry is not the line pass.
	for start: Vector2i in editor.scene_view.wire_meshes:
		(editor.scene_view.wire_meshes[start] as MeshInstance3D).hide()
	await _shot("wire-hidden.png", editor.scene_view, scratch)
	editor.scene_view.wire_material.albedo_color = editor.scene_view.palette.get("borderHighlight", Color.WHITE)

	# Solid reference frame from the same near pose
	editor.show_wire(false)
	editor.scene_view.distance = 90.0
	editor.scene_view.pitch = 0.18
	editor.scene_view.yaw = 0.55
	editor.scene_view.update_camera()
	await _shot("solid-near-low.png", editor.scene_view, scratch)

	quit(0)
