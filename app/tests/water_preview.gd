extends SceneTree
## Focused water preview suite (SAIHANDOFF-2 W3: R17).
##
## Pins the editor-visible water slice: the 3D surface is a lit, world-anchored
## procedural material (not a flat unshaded accent tile), height changes rebuild the
## live surface, the 2D view agrees on coverage, the panel labels the preview as an
## approximation, and building the preview never writes native WAT bytes or Undo.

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


func _make_doc() -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(512, 512)
	terrain.origin = Vector2i(-256, -256)
	terrain.heights.resize(512 * 512)
	terrain.heights.fill(60.0)
	terrain.min_height = 0.0
	terrain.max_height = 200.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	var water := Water.new()
	water.width = 8
	water.depth = 8
	water.first_height = 90.0
	var tiles := PackedVector2Array([Vector2(3, 4), Vector2(4, 4)])
	water.first_tiles = tiles
	water.layers = [{"index": 0, "height": 90.0, "tiles": tiles}]
	doc.package.water = water
	doc.water_heights[0] = 90.0
	return doc


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-water-preview")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("water-test.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	for _i in 3:
		await process_frame
	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	doc.water_changed.connect(editor.refresh_water)
	for _i in 2:
		await process_frame
	var view = editor.scene_view
	var undo_before := doc.undo_stack.size()
	var native_before := doc.package.water_bytes.duplicate()

	# --- 3D surface is a real material, not a flat unshaded tile ----------------
	editor.water_button.set_pressed_no_signal(true)
	editor.toggle_water()
	check(view.water_mesh.visible, "the Water toggle shows the 3D surface")
	check(view.water_material is ShaderMaterial and view.water_material.shader != null,
		"water uses a shader material rather than the old flat accent material")
	check(String(view.water_material.shader.code).contains("world_pos"),
		"the water shader is world-anchored so adjacent WAT blocks share one wave field")
	check(view.water_material.get_shader_parameter("shallow_color") != null,
		"the shallow water colour is initialised for the real surface")
	check(view.water_mesh.mesh != null and view.water_mesh.mesh.get_surface_count() == 1,
		"the decoded WAT coverage produces one triangle surface")
	var block_span: float = 2.0 * float(doc.package.terrain.BLOCK) * doc.package.terrain.SPACING
	check(is_equal_approx(view.water_mesh_bounds.size.x, block_span),
		"two adjacent water blocks span two block widths (%.1f m)" % view.water_mesh_bounds.size.x)
	check(view.water_mesh.mesh.surface_get_material(0) is ShaderMaterial,
		"the generated surface carries the shared water material")

	# --- Height changes rebuild the live surface --------------------------------
	check(is_equal_approx(view.water_mesh_bounds.position.y, 90.0),
		"the surface sits at the WAT layer height (%.1f m)" % view.water_mesh_bounds.position.y)
	check(is_zero_approx(view.water_mesh_bounds.size.y),
		"the decoded water plane is flat at the authored elevation")
	check(doc.set_water_height(0, 123.0), "the WAT layer height is editable")
	check(view.water_mesh.mesh != null, "the water_changed signal rebuilt the surface")
	check(is_equal_approx(view.water_mesh_bounds.position.y, 123.0),
		"the rebuilt surface follows the new height (%.1f m)" % view.water_mesh_bounds.position.y)

	# --- 2D and 3D agree on coverage -------------------------------------------
	check(editor.top.water_visible and doc.water_cover_count(0) == 2,
		"the 2D view shows the same two covered water blocks")

	# --- The panel labels the preview honestly ---------------------------------
	check(editor.water_tools.preview_note.text.contains("Approximate"),
		"the Water panel labels the 3D surface as an approximate editor preview (got '%s')" % editor.water_tools.preview_note.text)
	check(editor.water_tools.preview_note.text.contains("coverage and height"),
		"the panel states what the native export actually writes")

	# --- Preview never mutates native bytes or Undo ----------------------------
	var rebuild_undo := doc.undo_stack.size()
	view.rebuild_water()
	view.show_water(false)
	view.show_water(true)
	check(doc.package.water_bytes == native_before,
		"building or toggling the preview never rewrites native WAT bytes")
	check(doc.undo_stack.size() == rebuild_undo,
		"building or toggling the preview creates no document Undo")

	# --- R17: Water texture presets, coverage outline, below-terrain diagnostic & empty-WAT paint --
	editor.water_tools.begin(doc)
	check(editor.water_tools.surface_option.item_count >= 5,
		"R17: Water panel exposes procedural surface presets (got %d)" % editor.water_tools.surface_option.item_count)
	editor.water_tools.surface_option.select(3) # Molten Lava
	editor.water_tools._on_surface_selected()
	var lava_col: Color = view.water_material.get_shader_parameter("shallow_color")
	check(lava_col.r > 0.8 and lava_col.b < 0.3,
		"R17: selecting a water surface preset updates the live 3D shader material")
	check(view.water_outline_mesh.mesh != null and view.water_outline_mesh.visible,
		"R17: 3D water coverage outline renders above terrain so painted blocks are always visible")
	# Below-terrain elevation produces explicit warning & Raise Above Terrain fixes it
	doc.set_water_height(0, 10.0)
	editor.water_tools.refresh_layers()
	check(editor.water_tools.visibility_note.text.contains("below terrain"),
		"R17: water below terrain reports explicit occlusion diagnostic (got '%s')" % editor.water_tools.visibility_note.text)
	editor.water_tools.raise_above_terrain()
	check(doc.water_layer_height(0) > 60.0 and editor.water_tools.visibility_note.text.contains("visible"),
		"R17: Raise Above Terrain brings buried water above terrain (%.1f m)" % doc.water_layer_height(0))
	# Empty initial WAT layers + freshly painted blocks MUST display in 3D when toggled!
	doc.package.water.layers.clear()
	doc.water_edits.clear()
	doc.begin_water_stroke()
	doc.water_dab(Vector2(256.0, 256.0), 32.0, 0, true)
	doc.end_water_stroke(0)
	view.show_water(false)
	view.show_water(true)
	check(view.water_mesh.mesh != null and view.water_mesh.visible,
		"R17: freshly painted water on a map with initially empty WAT layers displays in 3D")

	# --- Missing water is an explicit empty state ------------------------------
	doc.package.water = null
	view.show_water(true)
	check(view.water_mesh.mesh == null, "a map without WAT data shows no phantom water surface")
	editor.water_tools.begin(doc)
	check(editor.water_tools.message.text.contains("does not contain a native .WAT"),
		"the panel explains a map without WAT data instead of showing empty controls")

	print("Water preview suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
