extends Control

const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const TopCursor := preload("res://render/top_cursor.gd")
const TILE := 64
const STRIDE := 2
## A full-map mode switch must never rebuild every raster inside the caller. On a
## 2048^2 map that is 1024 tiles / ~1M set_pixel calls (769-868 ms measured); the
## repaint runs through this per-frame budget instead, and the previous tile
## content stays on screen until its replacement is written.
const SURFACE_BUDGET_USEC := 6000

var document: Document:
	set(value):
		if document != null:
			if document.objects_changed.is_connected(_invalidate_markers):
				document.objects_changed.disconnect(_invalidate_markers)
			if document.object_moved.is_connected(_on_object_moved):
				document.object_moved.disconnect(_on_object_moved)
		document = value
		_markers_valid = false
		if document != null:
			document.objects_changed.connect(_invalidate_markers)
			document.object_moved.connect(_on_object_moved)
var tiles := {}
var _tile_images := {}
var _surface_queue: Array[Vector2i] = []
var _surface_cursor := 0
var total_tile_rebuilds := 0
# Pointer motion repaints only the overlay: rebuilding the raster and the object
# marker pass for every mouse event was the dominant 3D+2D frame cost.
var cursor: Vector2 = Vector2(-1, -1):
	set(value):
		if cursor == value:
			return
		cursor = value
		if _cursor_overlay != null:
			_cursor_overlay.queue_redraw()
var radius_m: float = 32.0:
	set(value):
		if radius_m == value:
			return
		radius_m = value
		if _cursor_overlay != null:
			_cursor_overlay.queue_redraw()
var square_brush: bool = false:
	set(value):
		if square_brush == value:
			return
		square_brush = value
		if _cursor_overlay != null:
			_cursor_overlay.queue_redraw()
var _cursor_overlay: Control
var _marker_world := PackedVector3Array()
var _marker_pool_ref := PackedInt32Array()
var _marker_pool_hint := PackedByteArray()
var _markers_valid := false
var palette: Dictionary
var path_overlay := {}
var extra_paths: Array[Dictionary] = []
var selected_path_point := -1
var water_visible := false
var object_marks: Array = []
var objects_visible := false
var move_objects := false
var selected_object := -1
var selected_objects: Array[int] = []
var object_preview := Vector3.INF
var preview_layer := Terrain.Layer.HEIGHT
var preview_tile_lane := 0
var mask_selection := Rect2i()
## Merge preview overlay: the dialog publishes its plan here and the draw pass
## marks every native 16x16 block that holds a height or colour conflict. The
## editor also uses the same rect for viewport-scoped region selection.
var merge_plan: Dictionary = {}
var merge_region_rect := Rect2i()


func _ready() -> void:
	if _cursor_overlay == null:
		_cursor_overlay = TopCursor.new()
		add_child(_cursor_overlay)
		_cursor_overlay.host = self


func _on_object_moved(_view: int) -> void:
	_markers_valid = false
	queue_redraw()


func _invalidate_markers() -> void:
	_markers_valid = false
	queue_redraw()


## Object world positions and marker classes are resolved once per document change,
## never per pointer event; the draw pass only maps them to screen pixels.
func _resolve_markers() -> void:
	if _markers_valid and _marker_world.size() == document.object_count():
		return
	_marker_world.clear()
	_marker_pool_ref.clear()
	_marker_pool_hint.clear()
	var count := document.object_count()
	_marker_world.resize(count)
	_marker_pool_ref.resize(count)
	_marker_pool_hint.resize(count)
	for index in count:
		_marker_world[index] = document.object_position(index)
		_marker_pool_ref[index] = document.object_pool_reference(index)
		_marker_pool_hint[index] = 1 if "pool" in document.object_odf(index).to_lower() else 0
	_markers_valid = true


func bind(value: Document) -> void:
	document = value
	_cancel_surface_rebuild()
	tiles.clear()
	_tile_images.clear()
	var size := document.package.terrain.dimensions
	for z in range(0, size.y, TILE):
		for x in range(0, size.x, TILE):
			update_tile(Vector2i(x, z))
	queue_redraw()


## A full-map mode change is queued; the caller returns immediately and the
## per-frame budget replaces the rasters while the old tiles stay visible.
func _request_surface_rebuild() -> void:
	if document == null:
		return
	_surface_queue.clear()
	var size := document.package.terrain.dimensions
	for z in range(0, size.y, TILE):
		for x in range(0, size.x, TILE):
			_surface_queue.append(Vector2i(x, z))
	_surface_cursor = 0
	set_process(not _surface_queue.is_empty())


func _cancel_surface_rebuild() -> void:
	_surface_queue.clear()
	_surface_cursor = 0
	set_process(false)


func surface_rebuild_active() -> bool:
	return _surface_cursor < _surface_queue.size()


func surface_rebuild_pending_count() -> int:
	return maxi(0, _surface_queue.size() - _surface_cursor)


func _process(_delta: float) -> void:
	_step_surface_rebuild()


func _step_surface_rebuild() -> void:
	if not surface_rebuild_active():
		set_process(false)
		return
	var deadline := Time.get_ticks_usec() + SURFACE_BUDGET_USEC
	while surface_rebuild_active():
		var start: Vector2i = _surface_queue[_surface_cursor]
		_surface_cursor += 1
		if document != null:
			update_tile(start)
		if Time.get_ticks_usec() >= deadline:
			break
	if not surface_rebuild_active():
		_surface_queue.clear()
		_surface_cursor = 0
		set_process(false)
	queue_redraw()


## Deterministic completion path for tests and one-shot tooling. Production drains
## the same queue across frames through _process under the per-frame budget.
func drain_surface_rebuild() -> void:
	var guard := 0
	while surface_rebuild_active() and guard < 100000:
		_step_surface_rebuild()
		guard += 1


func refresh(region: Rect2i) -> void:
	var start := (region.position / TILE) * TILE
	for z in range(start.y, region.end.y, TILE):
		for x in range(start.x, region.end.x, TILE):
			update_tile(Vector2i(x, z))
	queue_redraw()


func show_material(layer: int, lane: int) -> void:
	if preview_layer == layer and (layer != Terrain.Layer.TILES or preview_tile_lane == lane):
		return
	preview_layer = layer
	preview_tile_lane = lane
	if document != null:
		_request_surface_rebuild()


func update_tile(start: Vector2i) -> void:
	var terrain := document.package.terrain
	var heights := terrain.heights
	var row := terrain.dimensions.x
	var span := (terrain.dimensions - start).min(Vector2i(TILE, TILE))
	var size := span / STRIDE
	var image: Image = _tile_images.get(start, null)
	if image == null or image.get_width() != size.x or image.get_height() != size.y:
		image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8)
		_tile_images[start] = image
	# Gray View is a temporary visualization override: it must reach the 2D viewport
	# whatever material mode the user selected, and must not modify that mode.
	var gray_active := terrain.grayscale_active and terrain.grayscale_overlay.size() == heights.size()
	var amplitude := maxf(0.1, terrain.max_height - terrain.min_height)
	var inv_amp_4 := 0.25 / amplitude
	var min_h := terrain.min_height
	var bg_col: Color = palette["background"]
	var surf_col: Color = palette["surface"]
	var hi_col: Color = palette["textPrimary"]
	var bg_r := bg_col.r
	var bg_g := bg_col.g
	var bg_b := bg_col.b
	var d_bg_r := hi_col.r - bg_r
	var d_bg_g := hi_col.g - bg_g
	var d_bg_b := hi_col.b - bg_b
	for j in size.y:
		var z := start.y + j * STRIDE
		var z0 := z * row
		var z1 := (z + 1) * row
		for i in size.x:
			var x := start.x + i * STRIDE
			if gray_active:
				var value := int(terrain.grayscale_overlay[z0 + x])
				image.set_pixel(i, j, Color8(value, value, value))
				continue
			if preview_layer == Terrain.Layer.COLOR:
				image.set_pixel(i, j, terrain.color_at(x, z))
				continue
			if preview_layer == Terrain.Layer.TILES:
				var block := terrain.block_at(Vector2i(x, z))
				var slot := (terrain.material_value(Terrain.Layer.TILES, block) >> (preview_tile_lane * 4)) & 15
				image.set_pixel(i, j, surf_col.lerp(hi_col, slot / 15.0))
				continue
			var sum := heights[z0 + x] + heights[z0 + x + 1] + heights[z1 + x] + heights[z1 + x + 1]
			var t := clampf(0.10 + (sum * inv_amp_4 - min_h / amplitude) * 0.83, 0.0, 1.0)
			image.set_pixel(i, j, Color(bg_r + d_bg_r * t, bg_g + d_bg_g * t, bg_b + d_bg_b * t))
	if tiles.has(start):
		tiles[start].update(image)
	else:
		tiles[start] = ImageTexture.create_from_image(image)
	total_tile_rebuilds += 1


func view_rect() -> Rect2:
	if document == null:
		return Rect2()
	var dimensions := Vector2(document.package.terrain.dimensions)
	var available := (size - Vector2(12, 12)).max(Vector2.ONE)
	var scale_factor := minf(available.x / dimensions.x, available.y / dimensions.y)
	var extent := dimensions * scale_factor
	return Rect2((size - extent) * 0.5, extent)


func sample_at(pixel: Vector2) -> Vector2:
	var rect := view_rect()
	if not rect.has_point(pixel):
		return Vector2(-1, -1)
	return ((pixel - rect.position) / rect.size * Vector2(document.package.terrain.dimensions)).clamp(Vector2.ZERO, Vector2(document.package.terrain.dimensions - Vector2i.ONE))


func path_point_pixel(point: Vector2) -> Vector2:
	var terrain := document.package.terrain
	var rect := view_rect()
	return rect.position + (point / terrain.SPACING - Vector2(terrain.origin)) * rect.size / Vector2(terrain.dimensions)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), palette.get("compareBack", Color.BLACK))
	if document == null:
		return
	var rect := view_rect()
	var dimensions := Vector2(document.package.terrain.dimensions)
	var pixel_scale := rect.size / dimensions
	for start: Vector2i in tiles:
		var texture: ImageTexture = tiles[start]
		draw_texture_rect(texture, Rect2(rect.position + Vector2(start) * pixel_scale, texture.get_size() * STRIDE * pixel_scale), false)
	draw_rect(rect.grow(1), palette["bevelLight"], false, 1.0)
	if mask_selection.has_area():
		var sel_origin := rect.position + Vector2(mask_selection.position) * pixel_scale
		var sel_size := Vector2(mask_selection.size) * pixel_scale
		draw_rect(Rect2(sel_origin, sel_size), palette["borderHighlight"], false, 2.0)
	if not merge_plan.is_empty():
		_draw_merge_heatmap(rect, pixel_scale)
	if merge_region_rect.has_area():
		var merge_origin := rect.position + Vector2(merge_region_rect.position) * pixel_scale
		var merge_size := Vector2(merge_region_rect.size) * pixel_scale
		draw_rect(Rect2(merge_origin, merge_size), palette["accentTeal"], false, 2.0)
	if water_visible and document.package.water:
		var water := document.package.water
		var tile_size := rect.size / Vector2(water.width, water.depth)
		for layer: Dictionary in document.water_layers_effective():
			for tile: Vector2 in layer["tiles"]:
				draw_rect(Rect2(rect.position + tile * tile_size, tile_size), palette["accentTeal"])
	if objects_visible or move_objects:
		var pools := {}
		for marker: Dictionary in object_marks:
			if marker["pool"]:
				pools[marker["index"]] = true
		var sel_set := {}
		if move_objects:
			if selected_object >= 0:
				sel_set[selected_object] = true
			for sv in selected_objects:
				sel_set[sv] = true
		var group_delta := Vector3.ZERO
		if move_objects and selected_object >= 0 and object_preview.is_finite():
			group_delta = object_preview - document.object_position(selected_object)
		_resolve_markers()
		for index in _marker_world.size():
			var selected: bool = sel_set.has(index)
			var world := (_marker_world[index] + group_delta) if (selected and object_preview.is_finite()) else _marker_world[index]
			var pixel := path_point_pixel(Vector2(world.x, world.z))
			if rect.has_point(pixel):
				var pool := pools.has(_marker_pool_ref[index]) or _marker_pool_hint[index] == 1
				if selected:
					# Crisp double-ring selection outline + heading indicator in 2D view
					draw_circle(pixel, 7.5, palette["borderHighlight"], false, 2.0)
					draw_circle(pixel, 4.5, palette["accentTeal"], false, 1.5)
					var front := document.object_transform(index).basis.z
					var f2 := Vector2(front.x, front.z)
					if f2.length_squared() > 0.0001:
						f2 = f2.normalized()
						draw_line(pixel, pixel + f2 * 12.0, palette["borderHighlight"], 2.0)
				else:
					var radius := 4.0 if pool else 1.5
					draw_circle(pixel, radius, palette["borderHighlight"], not pool)
	for secondary: Dictionary in extra_paths:
		var spts := PackedVector2Array()
		for pt: Vector2 in secondary["points"]:
			var px := path_point_pixel(pt)
			spts.append(px)
			draw_circle(px, 2.5, palette["accentTeal"])
		if spts.size() > 1:
			if int(secondary["type"]) == 2:
				spts.append(spts[0])
			draw_polyline(spts, palette["accentTeal"], 1.0)
	if not path_overlay.is_empty():
		var terrain := document.package.terrain
		var points := PackedVector2Array()
		for point: Vector2 in path_overlay["points"]:
			var pixel := path_point_pixel(point)
			var selected := points.size() == selected_path_point
			points.append(pixel)
			draw_circle(pixel, 5.0 if selected else 3.0, palette["accentTeal"] if selected else palette["borderHighlight"])
		if points.size() > 1:
			if path_overlay["type"] == 2:
				points.append(points[0])
			draw_polyline(points, palette["borderHighlight"], 1.0)
	# The brush footprint lives in the cursor overlay (see top_cursor.gd) so pointer
	# motion never repaints the tiles or the object markers.


## Height conflicts are warm and colour conflicts cool; overlapping kinds blend.
## Blocks are contiguous sorted indices, so each row run is one draw call.
func _draw_merge_heatmap(rect: Rect2, pixel_scale: Vector2) -> void:
	var dimensions: Vector2i = merge_plan.get("terrainDimensions", Vector2i.ZERO)
	if dimensions.x <= 0 or dimensions.y <= 0:
		return
	var block: int = maxi(Terrain.BLOCK, 1)
	var columns: int = maxi(dimensions.x / block, 1)
	var height_color := Color(palette["borderHighlight"])
	height_color.a = 0.30
	var colour_color := Color(palette["accentTeal"])
	colour_color.a = 0.30
	_draw_merge_regions(merge_plan.get("heightRegions", []), columns, block, rect, pixel_scale, height_color)
	_draw_merge_regions(merge_plan.get("colourRegions", []), columns, block, rect, pixel_scale, colour_color)


func _draw_merge_regions(regions: Array, columns: int, block: int, rect: Rect2, pixel_scale: Vector2, color: Color) -> void:
	for region_v in regions:
		var region: Dictionary = region_v
		var run_start := -1
		var run_end := -1
		for block_v in region.get("blocks", []):
			var index := int(block_v)
			var column := index % columns
			if run_start >= 0 and index == run_end + 1 and column != 0:
				run_end = index
				continue
			if run_start >= 0:
				_draw_merge_run(run_start, run_end, columns, block, rect, pixel_scale, color)
			run_start = index
			run_end = index
		if run_start >= 0:
			_draw_merge_run(run_start, run_end, columns, block, rect, pixel_scale, color)


func _draw_merge_run(run_start: int, run_end: int, columns: int, block: int, rect: Rect2, pixel_scale: Vector2, color: Color) -> void:
	var first_column := run_start % columns
	var row := run_start / columns
	var count := run_end - run_start + 1
	var origin := rect.position + Vector2(first_column * block, row * block) * pixel_scale
	var extent := Vector2(count * block, block) * pixel_scale
	draw_rect(Rect2(origin, extent), color)
