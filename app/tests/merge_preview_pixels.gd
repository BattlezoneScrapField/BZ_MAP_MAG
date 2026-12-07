extends SceneTree
## C2/C3 witness: the composed merge preview is actually rendered in the Top
## View, follows explicit local/external decisions per category, restores the
## committed document when cleared, and never mutates the document or its
## authoring state.

const EditorScene := preload("res://editor.tscn")
const Terrain := preload("res://formats/terrain_v5.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")

var failures := 0
var editor = null
var doc = null
var scratch := ""
var brave := ""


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


func color_close(left: Color, right: Color) -> bool:
	return absf(left.r - right.r) <= (1.5 / 255.0) and absf(left.g - right.g) <= (1.5 / 255.0) and absf(left.b - right.b) <= (1.5 / 255.0)


func _settle(frames: int = 2) -> void:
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


func stage_map() -> String:
	var folder := scratch.path_join("pixels")
	DirAccess.make_dir_recursive_absolute(folder)
	var stem := brave.get_file().get_basename().to_lower()
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_basename() != stem:
			continue
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	return folder.path_join(stem + ".bzn")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	brave = String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg := scratch.path_join("pixels.cfg")
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)
	root.size = Vector2i(1280, 720)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	var map_path := stage_map()
	check(editor.open_map(map_path), "setup: the pixel fixture opens")
	await _settle(3)
	doc = editor.document
	var terrain: Object = doc.package.terrain
	var dims: Vector2i = terrain.dimensions
	var row := dims.x
	var height_index := 4 + 4 * row
	var colour_index := 2 + 2 * row
	var coverage_index := 6 + 6 * row
	var base_height: float = terrain.heights[height_index]
	var base_colour: int = terrain.source_material_value(Terrain.Layer.COLOR, colour_index)
	var base_tile: int = terrain.source_material_value(Terrain.Layer.TILES, 0)
	var base_weight: int = terrain.source_material_value(3, coverage_index)
	var local_height := base_height + 2.0
	var external_height := base_height + 7.0
	var local_colour := (base_colour ^ 0x010000) & 0xffffff
	var external_colour := (base_colour ^ 0x020000) & 0xffffff
	var local_tile := (base_tile & ~(15 << 4)) | ((((base_tile >> 4) & 15) ^ 1) << 4)
	var external_tile := (base_tile & ~(15 << 4)) | ((((base_tile >> 4) & 15) ^ 2) << 4)
	var local_weight := mini(base_weight + 7, 255)
	var external_weight := mini(base_weight + 13, 255)
	doc.set_height(height_index, local_height)
	doc.apply_materials(Terrain.Layer.COLOR, {colour_index: local_colour})
	doc.apply_materials(Terrain.Layer.TILES, {0: local_tile})
	doc.apply_materials(3, {coverage_index: local_weight})
	var ter_path := map_path.get_basename() + ".ter"
	var external_ter := Terrain.new()
	check(external_ter.decode(FileAccess.get_file_as_bytes(ter_path)), "setup: the pixel TER decodes")
	var encoded := external_ter.encode({height_index: external_height}, {colour_index: external_colour}, {0: external_tile}, {3: {coverage_index: external_weight}})
	check(not encoded.is_empty(), "setup: the external TER encodes four conflicts")
	var handle := FileAccess.open(ter_path, FileAccess.WRITE)
	handle.store_buffer(encoded)
	handle.close()
	var revision_before := int(doc.edit_revision)
	editor.open_merge_dialog()
	await _settle(3)
	var dialog = editor.merge_dialog
	check(dialog != null and bool(dialog.plan.get("ok", false)), "preview: the merge plan is available")
	check(Array(dialog.plan.get("conflicts", [])).has(height_index), "preview: the height conflict exists")
	check(Array(dialog.plan.get("colourConflicts", [])).has(colour_index), "preview: the colour conflict exists")
	check(Array(dialog.plan.get("tileConflicts", [])).has("t1:0"), "preview: the tile conflict exists")
	check(Array(dialog.plan.get("weightConflicts", [])).has("a2:%d" % coverage_index), "preview: the coverage conflict exists")
	var top = editor.top
	var palette: Dictionary = top.palette
	check(not palette.is_empty(), "preview: the Top View palette is available")

	# Height: the composed preview uses the decision and the shading formula.
	top.preview_layer = Terrain.Layer.HEIGHT
	top.preview_tile_lane = 0
	top.apply_merge_preview({})
	top.update_tile(Vector2i.ZERO)
	var committed_height_pixel: Color = top._tile_images[Vector2i.ZERO].get_pixel(2, 2)
	var height_decisions := {height_index: "external"}
	var height_preview := SemanticMerge.compose_visual(dialog.plan, height_decisions)
	top.apply_merge_preview(height_preview)
	top.update_tile(Vector2i.ZERO)
	var external_height_pixel: Color = top._tile_images[Vector2i.ZERO].get_pixel(2, 2)
	var height_decisions_local := {height_index: "local"}
	top.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, height_decisions_local))
	top.update_tile(Vector2i.ZERO)
	var local_height_pixel: Color = top._tile_images[Vector2i.ZERO].get_pixel(2, 2)
	check(committed_height_pixel.is_equal_approx(local_height_pixel), "height preview: clearing matches the committed local state")
	check(not external_height_pixel.is_equal_approx(local_height_pixel), "height preview: an external decision changes the rendered pixel")
	# The 3D surface mesh consumes the same composed heights.
	var terrain_view = editor.scene_view
	var columns := int(terrain_view.CHUNK) + 1
	var vertex_index := 4 * columns + 4
	terrain_view.apply_merge_preview(height_preview)
	terrain_view.build_chunk(Vector2i.ZERO, 1)
	var external_vertices: PackedVector3Array = (terrain_view.meshes[Vector2i.ZERO].mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(external_vertices.size() > vertex_index, "3D height preview: the vertex exists")
	check(absf(external_vertices[vertex_index].y - external_height) < 0.001, "3D height preview: external vertex height is exact")
	terrain_view.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, height_decisions_local))
	terrain_view.build_chunk(Vector2i.ZERO, 1)
	var local_vertices: PackedVector3Array = (terrain_view.meshes[Vector2i.ZERO].mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(absf(local_vertices[vertex_index].y - local_height) < 0.001, "3D height preview: local vertex height is exact")
	terrain_view.apply_merge_preview({})
	terrain_view.build_chunk(Vector2i.ZERO, 1)
	var committed_vertices: PackedVector3Array = (terrain_view.meshes[Vector2i.ZERO].mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(absf(committed_vertices[vertex_index].y - local_height) < 0.001, "3D height preview: clearing restores the committed vertex")

	# Colour: exact RGB pixel per decision.
	top.preview_layer = Terrain.Layer.COLOR
	var colour_key := "c:%d" % colour_index
	top.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, {colour_key: "external"}))
	top.update_tile(Vector2i.ZERO)
	var external_colour_pixel: Color = top._tile_images[Vector2i.ZERO].get_pixel(1, 1)
	top.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, {colour_key: "local"}))
	top.update_tile(Vector2i.ZERO)
	var local_colour_pixel: Color = top._tile_images[Vector2i.ZERO].get_pixel(1, 1)
	check(external_colour_pixel.is_equal_approx(Terrain.word_color(external_colour)), "colour preview: external pixel is exact")
	check(local_colour_pixel.is_equal_approx(Terrain.word_color(local_colour)), "colour preview: local pixel is exact")
	# The 3D surface uses the composed vertex colours while the preview is active.
	var colour_vertex := 2 * columns + 2
	terrain_view.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, {colour_key: "external"}))
	terrain_view.build_chunk(Vector2i.ZERO, 1)
	var external_mesh_colors: PackedColorArray = (terrain_view.meshes[Vector2i.ZERO].mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	check(external_mesh_colors.size() > colour_vertex and external_mesh_colors[colour_vertex].is_equal_approx(Terrain.word_color(external_colour)), "3D colour preview: external vertex colour is exact")
	terrain_view.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, {colour_key: "local"}))
	terrain_view.build_chunk(Vector2i.ZERO, 1)
	var local_mesh_colors: PackedColorArray = (terrain_view.meshes[Vector2i.ZERO].mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	check(local_mesh_colors[colour_vertex].is_equal_approx(Terrain.word_color(local_colour)), "3D colour preview: local vertex colour is exact")
	terrain_view.apply_merge_preview({})

	# Tile lane: exact palette lerp for the decided nibble.
	top.preview_layer = Terrain.Layer.TILES
	top.preview_tile_lane = 1
	var tile_key := "t1:0"
	top.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, {tile_key: "external"}))
	top.update_tile(Vector2i.ZERO)
	var external_tile_pixel: Color = top._tile_images[Vector2i.ZERO].get_pixel(0, 0)
	var external_tiles_preview := SemanticMerge.compose_visual(dialog.plan, {tile_key: "external"})
	var external_slot := (int((external_tiles_preview["tiles"] as Array)[0]) >> 4) & 15
	var expected_tile: Color = (palette["surface"] as Color).lerp(palette["textPrimary"] as Color, external_slot / 15.0)
	check(color_close(external_tile_pixel, expected_tile), "tile preview: external pixel is exact")

	# Coverage: exact palette lerp for the decided sample.
	top.preview_layer = 3
	var weight_key := "a2:%d" % coverage_index
	top.apply_merge_preview(SemanticMerge.compose_visual(dialog.plan, {weight_key: "external"}))
	top.update_tile(Vector2i.ZERO)
	var external_weight_pixel: Color = top._tile_images[Vector2i.ZERO].get_pixel(3, 3)
	var expected_weight: Color = (palette["background"] as Color).lerp(palette["textPrimary"] as Color, external_weight / 255.0)
	check(color_close(external_weight_pixel, expected_weight), "coverage preview: external pixel is exact")

	# Clearing restores the committed rendering and the document is untouched.
	top.apply_merge_preview({})
	top.preview_layer = Terrain.Layer.COLOR
	top.update_tile(Vector2i.ZERO)
	var cleared_pixel: Color = top._tile_images[Vector2i.ZERO].get_pixel(1, 1)
	check(cleared_pixel.is_equal_approx(Terrain.word_color(local_colour)), "preview: clearing restores the committed colour")
	check(doc.package.terrain.heights[height_index] == local_height, "preview: the committed height is unchanged")
	check(doc.package.terrain.material_value(Terrain.Layer.COLOR, colour_index) == local_colour, "preview: the committed colour is unchanged")
	check(doc.package.terrain.material_value(Terrain.Layer.TILES, 0) == local_tile, "preview: the committed tile is unchanged")
	check(doc.package.terrain.material_value(3, coverage_index) == local_weight, "preview: the committed coverage is unchanged")
	check(int(doc.edit_revision) == revision_before, "preview: no edit revision was created")
	dialog.canceled.emit()
	await _settle(1)
	check(top.merge_preview.is_empty(), "preview: closing the merge clears the Top View preview")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
