extends SceneTree
## C3 rendered matrix: the merge heatmap is actually drawn and removed in a
## viewport, filtered by category, changed by opacity, scoped by a selection,
## and rendered under the Golden Default Wintage and a second theme at two DPI
## scales.

const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const MergeDialog := preload("res://ui/merge_dialog.gd")
const TopView := preload("res://render/top_view.gd")
const Wintage := preload("res://themes/wintage.gd")

var failures := 0
var scratch := ""
var brave := ""
var top = null
var latest_overlay := {}
var latest_plan := {}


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


func stage_map() -> String:
	var folder := scratch.path_join("matrix")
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


func _on_overlay_reset(status: Dictionary) -> void:
	latest_overlay = status
	if top != null:
		top.apply_merge_overlay(status)


func _on_overlay_settings(settings: Dictionary) -> void:
	if top != null:
		top.apply_merge_settings(settings)


func _on_plan_changed(plan: Dictionary) -> void:
	latest_plan = plan
	if top != null:
		top.merge_plan = plan


func make_top(viewport: SubViewport, size: Vector2i, palette: Dictionary):
	var view = TopView.new()
	view.size = Vector2(size)
	view.palette = palette
	viewport.add_child(view)
	return view


func sample_point(image: Image, view, sample: Vector2) -> Color:
	var dims: Vector2i = view.document.package.terrain.dimensions
	var rect: Rect2 = view.view_rect()
	var pixel: Vector2 = view.turned() * (rect.position + sample * rect.size / Vector2(dims))
	var x := clampi(int(round(pixel.x)), 0, image.get_width() - 1)
	var y := clampi(int(round(pixel.y)), 0, image.get_height() - 1)
	return image.get_pixel(x, y)


func sample_pixel(image: Image, view, block: Vector2i) -> Color:
	return sample_point(image, view, Vector2(float(block.x * 16 + 8), float(block.y * 16 + 8)))


func colours_differ(left: Color, right: Color) -> bool:
	return absf(left.r - right.r) > 0.01 or absf(left.g - right.g) > 0.01 or absf(left.b - right.b) > 0.01


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	brave = String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var map_path := stage_map()
	var document := Document.new()
	check(document.open(map_path), "setup: the matrix fixture opens")
	if document.package == null:
		quit(1)
		return
	var row := document.package.terrain.dimensions.x
	var height_sample := 1 + 1 * row
	var colour_sample := 40 + 1 * row
	var base_height: float = document.package.terrain.heights[height_sample]
	var base_colour: int = document.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_sample)
	document.set_height(height_sample, base_height + 2.0)
	document.apply_materials(Terrain.Layer.COLOR, {colour_sample: (base_colour ^ 0x010000) & 0xffffff})
	var ter_path := map_path.get_basename() + ".ter"
	var external_ter := Terrain.new()
	check(external_ter.decode(FileAccess.get_file_as_bytes(ter_path)), "setup: the matrix TER decodes")
	var encoded := external_ter.encode({height_sample: base_height + 7.0}, {colour_sample: (base_colour ^ 0x020000) & 0xffffff})
	check(not encoded.is_empty(), "setup: the external TER encodes the two conflicts")
	var handle := FileAccess.open(ter_path, FileAccess.WRITE)
	handle.store_buffer(encoded)
	handle.close()

	var golden: Dictionary = Wintage.palette(Wintage.DEFAULT_THEME)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(800, 600)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	top = make_top(viewport, Vector2i(800, 600), golden)
	top.bind(document)
	var dialog = MergeDialog.new()
	dialog.overlay_reset.connect(_on_overlay_reset)
	dialog.overlay_settings.connect(_on_overlay_settings)
	dialog.plan_changed.connect(_on_plan_changed)
	root.add_child(dialog)
	dialog.begin(document)
	await _settle(4)
	check(not latest_overlay.is_empty(), "matrix: the dialog published an overlay")
	var height_block := Vector2i(0, 0)
	var colour_block := Vector2i(2, 0)

	# Plain terrain (overlay removed).
	top.apply_merge_settings({"visible": false})
	top.queue_redraw()
	await _settle(3)
	var plain_image: Image = viewport.get_texture().get_image()
	var plain_height := sample_pixel(plain_image, top, height_block)
	var plain_colour := sample_pixel(plain_image, top, colour_block)

	# Heatmap visible at full opacity: both blocks change.
	top.apply_merge_settings({"visible": true, "opacity": 1.0, "category": 0})
	top.queue_redraw()
	await _settle(3)
	var heat_image: Image = viewport.get_texture().get_image()
	check(colours_differ(sample_pixel(heat_image, top, height_block), plain_height), "matrix: the height conflict block is painted")
	check(colours_differ(sample_pixel(heat_image, top, colour_block), plain_colour), "matrix: the colour conflict block is painted")

	# Category filtering excludes the other category's block.
	top.apply_merge_settings({"visible": true, "opacity": 1.0, "category": 1})
	top.queue_redraw()
	await _settle(3)
	var height_only: Image = viewport.get_texture().get_image()
	check(colours_differ(sample_pixel(height_only, top, height_block), plain_height), "matrix: height category keeps the height block")
	check(not colours_differ(sample_pixel(height_only, top, colour_block), plain_colour), "matrix: height category removes the colour block")
	top.apply_merge_settings({"visible": true, "opacity": 1.0, "category": 2})
	top.queue_redraw()
	await _settle(3)
	var colour_only: Image = viewport.get_texture().get_image()
	check(not colours_differ(sample_pixel(colour_only, top, height_block), plain_height), "matrix: colour category removes the height block")
	check(colours_differ(sample_pixel(colour_only, top, colour_block), plain_colour), "matrix: colour category keeps the colour block")

	# Opacity changes the blended pixel.
	top.apply_merge_settings({"visible": true, "opacity": 0.1, "category": 0})
	top.queue_redraw()
	await _settle(3)
	var faint_image: Image = viewport.get_texture().get_image()
	check(colours_differ(sample_pixel(faint_image, top, height_block), sample_pixel(heat_image, top, height_block)), "matrix: opacity changes the heatmap pixel")
	top.apply_merge_settings({"visible": false})
	top.queue_redraw()
	await _settle(3)
	var removed_image: Image = viewport.get_texture().get_image()
	check(not colours_differ(sample_pixel(removed_image, top, height_block), plain_height), "matrix: hiding the overlay removes both blocks")

	# Selection boundary is drawn and removed.
	var plain_boundary := sample_point(removed_image, top, Vector2(2.0, 2.0))
	top.apply_merge_selection({"mode": "samples", "rect": Rect2i(2, 2, 12, 12)})
	top.queue_redraw()
	await _settle(3)
	var selection_image: Image = viewport.get_texture().get_image()
	check(colours_differ(sample_point(selection_image, top, Vector2(2.0, 2.0)), plain_boundary), "matrix: the selection boundary is rendered")
	top.apply_merge_selection({})
	top.queue_redraw()
	await _settle(3)

	# A second theme renders the same overlay with its own palette.
	var slugs: Array = Wintage.theme_slugs()
	var other_slug := String(slugs[0])
	for slug in slugs:
		if String(slug) != Wintage.DEFAULT_THEME:
			other_slug = String(slug)
			break
	var other_palette: Dictionary = Wintage.palette(other_slug)
	var viewport2 := SubViewport.new()
	viewport2.size = Vector2i(800, 600)
	viewport2.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport2)
	var top2 = make_top(viewport2, Vector2i(800, 600), other_palette)
	top2.merge_plan = latest_plan
	top2.bind(document)
	top2.apply_merge_overlay(latest_overlay)
	top2.apply_merge_settings({"visible": true, "opacity": 1.0, "category": 0})
	top2.queue_redraw()
	await _settle(4)
	var other_image: Image = viewport2.get_texture().get_image()
	check(colours_differ(sample_pixel(other_image, top2, height_block), sample_pixel(heat_image, top, height_block)), "matrix: a second Wintage theme renders its own heatmap")

	# DPI: the same overlay at a 2x control size still paints the block.
	var viewport3 := SubViewport.new()
	viewport3.size = Vector2i(1600, 1200)
	viewport3.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport3)
	var top3 = make_top(viewport3, Vector2i(1600, 1200), golden)
	top3.merge_plan = latest_plan
	top3.bind(document)
	top3.apply_merge_overlay(latest_overlay)
	top3.apply_merge_settings({"visible": false})
	top3.queue_redraw()
	await _settle(4)
	var dpi_plain: Image = viewport3.get_texture().get_image()
	var dpi_plain_height := sample_pixel(dpi_plain, top3, height_block)
	top3.apply_merge_settings({"visible": true, "opacity": 1.0, "category": 0})
	top3.queue_redraw()
	await _settle(3)
	var dpi_heat: Image = viewport3.get_texture().get_image()
	check(colours_differ(sample_pixel(dpi_heat, top3, height_block), dpi_plain_height), "matrix: a 2x DPI scale still paints the heatmap")
	check(Wintage.DEFAULT_THEME == "goldendefault", "matrix: the Golden Default theme remains the default")

	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
