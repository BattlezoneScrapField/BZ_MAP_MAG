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
## NS22 Wave D: brush/preview dirty regions coalesce per tile and update under a
## bounded per-frame budget, mirroring the 3D chunk queue.
const DIRTY_REFRESH_BUDGET_USEC := 2500

var document: Document:
	set(value):
		if document != null:
			if document.objects_changed.is_connected(_invalidate_markers):
				document.objects_changed.disconnect(_invalidate_markers)
			if document.object_moved.is_connected(_on_object_moved):
				document.object_moved.disconnect(_on_object_moved)
		document = value
		merge_preview = {}
		_markers_valid = false
		if document != null:
			document.objects_changed.connect(_invalidate_markers)
			document.object_moved.connect(_on_object_moved)
var tiles := {}
var _tile_images := {}
var _surface_queue: Array[Vector2i] = []
var _surface_cursor := 0
var _dirty_tile_queue: Array[Vector2i] = []
var _dirty_tile_queued: Dictionary = {}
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
## Resolution-state overlay: block totals and the incremental local/external
## counts published by the merge dialog. Selection scope is drawn separately.
var merge_overlay := {}
var merge_overlay_local := {}
var merge_overlay_external := {}
var merge_selection := {}
## Composed comparison preview: the merge dialog publishes render arrays here.
## They are never written back to the document, its edit journal or its bytes.
var merge_preview := {}
var merge_heatmap_visible := true
var merge_heatmap_opacity := 0.45
var merge_heatmap_category := 0
## Derived block colours for the conflict heatmap. Rebuilt once per plan or
## category change; a decision delta updates only the blocks it names, so cursor
## movement, a redraw or an individual decision never re-derives the whole map.
var _merge_cells := {}
var _merge_cell_blocks: Array = []
var _merge_cell_rebuilds := 0
var _merge_cell_updates := 0


func _ready() -> void:
	if _cursor_overlay == null:
		_cursor_overlay = TopCursor.new()
		add_child(_cursor_overlay)
		_cursor_overlay.host = self


func apply_merge_overlay(status: Dictionary) -> void:
	if status.is_empty():
		merge_overlay = {}
		merge_overlay_local = {}
		merge_overlay_external = {}
		merge_selection = {}
		_merge_cells.clear()
		_merge_cell_blocks.clear()
	else:
		merge_overlay = {
			"height": status.get("height", {}),
			"colour": status.get("colour", {}),
			"material": status.get("material", {}),
		}
		var local: Dictionary = status.get("local", {})
		var external: Dictionary = status.get("external", {})
		merge_overlay_local = {
			"height": local.get("height", {}),
			"colour": local.get("colour", {}),
			"material": local.get("material", {}),
		}
		merge_overlay_external = {
			"height": external.get("height", {}),
			"colour": external.get("colour", {}),
			"material": external.get("material", {}),
		}
		merge_selection = status.get("selection", {})
		merge_heatmap_visible = bool(status.get("visible", true))
		merge_heatmap_opacity = clampf(float(status.get("opacity", 0.45)), 0.05, 1.0)
		merge_heatmap_category = int(status.get("category", 0))
		_rebuild_merge_cells()
	queue_redraw()


## Composed preview from the merge dialog. Passing an empty dictionary restores
## the committed document rendering. A preview never mutates the document.
func apply_merge_preview(preview: Dictionary) -> void:
	# NS17 D2 (T-242): shallow copy; preview arrays are read-only here and
	# the producer copy-on-writes edited lanes (see terrain_view twin).
	merge_preview = preview.duplicate() if not preview.is_empty() else {}
	_markers_valid = false
	queue_redraw()
	if document != null:
		_request_surface_rebuild()


## The heatmap's derived block palette. Membership and colours depend only on
## the published totals, resolution counts, category and opacity, so this runs
## once per plan/category change rather than once per draw.
func _rebuild_merge_cells() -> void:
	_merge_cells.clear()
	_merge_cell_blocks.clear()
	if merge_overlay.is_empty():
		return
	var height_totals: Dictionary = merge_overlay.get("height", {})
	var colour_totals: Dictionary = merge_overlay.get("colour", {})
	var material_totals: Dictionary = merge_overlay.get("material", {})
	var blocks := {}
	if merge_heatmap_category != 2 and merge_heatmap_category != 3:
		for block_v in height_totals:
			blocks[int(block_v)] = true
	if merge_heatmap_category != 1 and merge_heatmap_category != 3:
		for block_v in colour_totals:
			blocks[int(block_v)] = true
	if merge_heatmap_category != 1 and merge_heatmap_category != 2:
		for block_v in material_totals:
			blocks[int(block_v)] = true
	for block_v in blocks:
		var block := int(block_v)
		var color := _merge_cell_color(block)
		if color.a > 0.0:
			_merge_cells[block] = color
	_merge_cell_blocks = _merge_cells.keys()
	_merge_cell_blocks.sort()
	_merge_cell_rebuilds += 1


func _merge_cell_color(block: int) -> Color:
	var height_totals: Dictionary = merge_overlay.get("height", {})
	var colour_totals: Dictionary = merge_overlay.get("colour", {})
	var material_totals: Dictionary = merge_overlay.get("material", {})
	var h_total: int = int(height_totals.get(block, 0)) if merge_heatmap_category in [0, 1] else 0
	var c_total: int = int(colour_totals.get(block, 0)) if merge_heatmap_category in [0, 2] else 0
	var m_total: int = int(material_totals.get(block, 0)) if merge_heatmap_category in [0, 3] else 0
	if h_total <= 0 and c_total <= 0 and m_total <= 0:
		return Color(0, 0, 0, 0)
	var height_local: Dictionary = merge_overlay_local.get("height", {})
	var height_external: Dictionary = merge_overlay_external.get("height", {})
	var colour_local: Dictionary = merge_overlay_local.get("colour", {})
	var colour_external: Dictionary = merge_overlay_external.get("colour", {})
	var material_local: Dictionary = merge_overlay_local.get("material", {})
	var material_external: Dictionary = merge_overlay_external.get("material", {})
	var h_local: int = int(height_local.get(block, 0)) if h_total > 0 else 0
	var h_external: int = int(height_external.get(block, 0)) if h_total > 0 else 0
	var c_local: int = int(colour_local.get(block, 0)) if c_total > 0 else 0
	var c_external: int = int(colour_external.get(block, 0)) if c_total > 0 else 0
	var m_local: int = int(material_local.get(block, 0)) if m_total > 0 else 0
	var m_external: int = int(material_external.get(block, 0)) if m_total > 0 else 0
	return _merge_block_color(h_total, h_local, h_external, c_total, c_local, c_external, m_total, m_local, m_external)


## One decision action publishes one compact delta; nothing here scans the full
## conflict or selection set. The derived palette is updated only for the blocks
## the delta names, so a deep decision history never re-derives every block.
func apply_merge_overlay_delta(delta: Dictionary) -> void:
	var affected := {}
	for kind in ["height", "colour", "material"]:
		var entries: Dictionary = delta.get(kind, {})
		if entries.is_empty():
			continue
		var local_map: Dictionary = merge_overlay_local.get(kind, {})
		var external_map: Dictionary = merge_overlay_external.get(kind, {})
		for block_v in entries:
			var block := int(block_v)
			var pair: Array = entries[block_v]
			local_map[block] = maxi(int(local_map.get(block, 0)) + int(pair[0]), 0)
			external_map[block] = maxi(int(external_map.get(block, 0)) + int(pair[1]), 0)
			affected[block] = true
		merge_overlay_local[kind] = local_map
		merge_overlay_external[kind] = external_map
	var repair := false
	for block_v in affected:
		var block := int(block_v)
		var color := _merge_cell_color(block)
		if color.a > 0.0:
			if not _merge_cells.has(block):
				repair = true
			_merge_cells[block] = color
		else:
			# Totals do not change in a delta, so this is a defensive path; keep
			# the sorted membership array consistent with the cell map anyway.
			_merge_cells.erase(block)
			repair = true
		_merge_cell_updates += 1
	if repair:
		_merge_cell_blocks = _merge_cells.keys()
		_merge_cell_blocks.sort()
	queue_redraw()


func apply_merge_selection(selection: Dictionary) -> void:
	merge_selection = selection
	queue_redraw()


func apply_merge_settings(settings: Dictionary) -> void:
	if settings.is_empty():
		return
	var category_changed := int(settings.get("category", merge_heatmap_category)) != merge_heatmap_category
	var opacity_changed := absf(clampf(float(settings.get("opacity", merge_heatmap_opacity)), 0.05, 1.0) - merge_heatmap_opacity) > 0.0001
	merge_heatmap_visible = bool(settings.get("visible", merge_heatmap_visible))
	merge_heatmap_opacity = clampf(float(settings.get("opacity", merge_heatmap_opacity)), 0.05, 1.0)
	merge_heatmap_category = int(settings.get("category", merge_heatmap_category))
	if category_changed or opacity_changed:
		_rebuild_merge_cells()
	queue_redraw()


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
	if not merge_preview.is_empty() and bool(merge_preview.get("active", false)):
		var preview_objects: Variant = merge_preview.get("objects", null)
		var preview_deleted: Variant = merge_preview.get("deleted", null)
		if preview_objects is Dictionary or preview_deleted is Array:
			var merged_objects: Dictionary = preview_objects if preview_objects is Dictionary else {}
			var view_of_pid := {}
			for base in document.package.objects.size():
				var pid := int(document.package.objects[base].get("flag8", 0))
				view_of_pid[pid] = document.view_for_base(base)
			for raw_pid in merged_objects.keys():
				var view := int(view_of_pid.get(int(raw_pid), -1))
				if view >= 0 and view < _marker_world.size():
					var transform := merged_objects[raw_pid] as Transform3D
					_marker_world[view] = transform.origin
			if preview_deleted is Array:
				for raw_pid in preview_deleted:
					var view := int(view_of_pid.get(int(raw_pid), -1))
					if view >= 0 and view < _marker_world.size():
						_marker_world[view] = Vector3.INF
	_markers_valid = true


func bind(value: Document) -> void:
	document = value
	_cancel_surface_rebuild()
	_dirty_tile_queue.clear()
	_dirty_tile_queued.clear()
	_refresh_process()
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
	_refresh_process()


func _cancel_surface_rebuild() -> void:
	_surface_queue.clear()
	_surface_cursor = 0
	_refresh_process()


func _refresh_process() -> void:
	set_process(dirty_refresh_active() or surface_rebuild_active())


func surface_rebuild_active() -> bool:
	return _surface_cursor < _surface_queue.size()


func surface_rebuild_pending_count() -> int:
	return maxi(0, _surface_queue.size() - _surface_cursor)


func _process(_delta: float) -> void:
	_step_dirty_refresh()
	_step_surface_rebuild()


func _step_surface_rebuild() -> void:
	if not surface_rebuild_active():
		_refresh_process()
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
	_refresh_process()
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
			var key := Vector2i(x, z)
			_dirty_tile_queued.erase(key)
			update_tile(key)
	_prune_dirty_queue()
	_refresh_process()
	queue_redraw()


func dirty_refresh_active() -> bool:
	return not _dirty_tile_queue.is_empty()


func dirty_refresh_pending_count() -> int:
	return _dirty_tile_queue.size()


func enqueue_refresh(region: Rect2i) -> void:
	if document == null:
		return
	var start := (region.position / TILE) * TILE
	for z in range(start.y, region.end.y, TILE):
		for x in range(start.x, region.end.x, TILE):
			var key := Vector2i(x, z)
			if _dirty_tile_queued.has(key):
				continue
			_dirty_tile_queued[key] = true
			_dirty_tile_queue.append(key)
	_refresh_process()


func _prune_dirty_queue() -> void:
	if _dirty_tile_queue.is_empty():
		return
	var kept: Array[Vector2i] = []
	for key: Vector2i in _dirty_tile_queue:
		if _dirty_tile_queued.has(key):
			kept.append(key)
	_dirty_tile_queue = kept


func _step_dirty_refresh() -> void:
	if _dirty_tile_queue.is_empty():
		return
	var deadline := Time.get_ticks_usec() + DIRTY_REFRESH_BUDGET_USEC
	while not _dirty_tile_queue.is_empty():
		var key: Vector2i = _dirty_tile_queue.pop_front()
		_dirty_tile_queued.erase(key)
		if document != null:
			update_tile(key)
		if Time.get_ticks_usec() >= deadline:
			break
	queue_redraw()
	_refresh_process()


## Deterministic completion path for tests and one-shot tooling.
func drain_dirty_refresh() -> void:
	var guard := 0
	while not _dirty_tile_queue.is_empty() and guard < 100000:
		_step_dirty_refresh()
		guard += 1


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
	var preview_active := not merge_preview.is_empty() and bool(merge_preview.get("active", false))
	var colors_override := PackedInt32Array()
	var tiles_override := []
	var weight_overrides := []
	var coverage_bytes := PackedByteArray()
	var has_colors := false
	var has_tiles := false
	if preview_active:
		var preview_heights: Variant = merge_preview.get("heights", null)
		if preview_heights is PackedFloat32Array and (preview_heights as PackedFloat32Array).size() == heights.size():
			heights = preview_heights
		var preview_colors: Variant = merge_preview.get("colors", null)
		if preview_colors is PackedInt32Array:
			colors_override = preview_colors
			has_colors = colors_override.size() == heights.size()
		var preview_tiles: Variant = merge_preview.get("tiles", null)
		if preview_tiles is Array:
			tiles_override = preview_tiles
			has_tiles = true
		var preview_weights: Variant = merge_preview.get("weights", null)
		if preview_weights is Array:
			weight_overrides = preview_weights
			if preview_layer >= 2 and preview_layer <= 4:
				var lane_index := preview_layer - 2
				if lane_index < weight_overrides.size():
					var lane_value: Variant = weight_overrides[lane_index]
					if lane_value is PackedByteArray:
						coverage_bytes = lane_value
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
				var colour := terrain.color_at(x, z)
				if has_colors and (z0 + x) < colors_override.size():
					colour = Terrain.word_color(int(colors_override[z0 + x]))
				image.set_pixel(i, j, colour)
				continue
			if preview_layer == Terrain.Layer.TILES:
				var block := terrain.block_at(Vector2i(x, z))
				var word: int = terrain.material_value(Terrain.Layer.TILES, block)
				if has_tiles and block < tiles_override.size():
					word = int(tiles_override[block])
				var slot := (word >> (preview_tile_lane * 4)) & 15
				image.set_pixel(i, j, surf_col.lerp(hi_col, slot / 15.0))
				continue
			if preview_layer >= 2 and preview_layer <= 4:
				var coverage_value: int = terrain.material_value(preview_layer, z0 + x)
				if not coverage_bytes.is_empty() and (z0 + x) < coverage_bytes.size():
					coverage_value = int(coverage_bytes[z0 + x])
				var coverage := coverage_value / 255.0
				image.set_pixel(i, j, bg_col.lerp(hi_col, coverage))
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


## North is up, as on the map in the game: rows of the terrain go from the south to
## the north, so the picture is drawn upside down.
func turned() -> Transform2D:
	return Transform2D(Vector2.RIGHT, Vector2.UP, Vector2(0, size.y))


func sample_at(pixel: Vector2) -> Vector2:
	pixel = turned() * pixel
	var rect := view_rect()
	if not rect.has_point(pixel):
		return Vector2(-1, -1)
	return ((pixel - rect.position) / rect.size * Vector2(document.package.terrain.dimensions)).clamp(Vector2.ZERO, Vector2(document.package.terrain.dimensions - Vector2i.ONE))


func path_point_pixel(point: Vector2) -> Vector2:
	return turned() * _drawn_at(point)


func _drawn_at(point: Vector2) -> Vector2:
	var terrain := document.package.terrain
	var rect := view_rect()
	return rect.position + (point / terrain.SPACING - Vector2(terrain.origin)) * rect.size / Vector2(terrain.dimensions)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), palette.get("compareBack", Color.BLACK))
	if document == null:
		return
	draw_set_transform_matrix(turned())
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
		_draw_merge_selection(rect, pixel_scale)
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
			if not world.is_finite():
				continue
			var pixel := _drawn_at(Vector2(world.x, world.z))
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
			var px := _drawn_at(pt)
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
			var pixel := _drawn_at(point)
			var selected := points.size() == selected_path_point
			points.append(pixel)
			draw_circle(pixel, 5.0 if selected else 3.0, palette["accentTeal"] if selected else palette["borderHighlight"])
		if points.size() > 1:
			if path_overlay["type"] == 2:
				points.append(points[0])
			draw_polyline(points, palette["borderHighlight"], 1.0)
	if not merge_preview.is_empty() and bool(merge_preview.get("active", false)):
		var preview_objects: Variant = merge_preview.get("objects", null)
		if preview_objects is Dictionary:
			for raw_pid in (preview_objects as Dictionary).keys():
				var transform := (preview_objects as Dictionary)[raw_pid] as Transform3D
				var marker := _drawn_at(Vector2(transform.origin.x, transform.origin.z))
				if rect.has_point(marker):
					draw_circle(marker, 5.0, palette["accentTeal"], false, 2.0)
					draw_circle(marker, 2.0, palette["accentTeal"])
		var preview_paths: Variant = merge_preview.get("paths", null)
		if preview_paths is Dictionary:
			for raw_id in (preview_paths as Dictionary).keys():
				var points := PackedVector2Array()
				for point: Vector2 in (preview_paths as Dictionary)[raw_id]:
					points.append(_drawn_at(point))
				if points.size() > 1:
					draw_polyline(points, palette["accentTeal"], 2.0)
	# The brush footprint lives in the cursor overlay (see top_cursor.gd) so pointer
	# motion never repaints the tiles or the object markers.


## The heatmap is editor-only: it draws the native conflict blocks from the
## published plan, colored by the current resolution state. Warm = unresolved
## height, cool = unresolved colour, green = local, dark teal = external.
## Partially resolved blocks keep the unresolved colour but fainter. Adjacent
## blocks in the same state coalesce into one row-run draw call.
func _draw_merge_heatmap(rect: Rect2, pixel_scale: Vector2) -> void:
	if not merge_heatmap_visible or merge_overlay.is_empty() or _merge_cells.is_empty():
		return
	# Material conflicts (category 3) are listed in the dialog but have no
	# block-level heatmap encoding yet; drawing height/colour blocks then would
	# misrepresent the active category.
	if merge_heatmap_category == 3:
		return
	var dimensions: Vector2i = merge_plan.get("terrainDimensions", Vector2i.ZERO)
	if dimensions.x <= 0 or dimensions.y <= 0:
		return
	var block: int = maxi(Terrain.BLOCK, 1)
	var columns: int = maxi(dimensions.x / block, 1)
	_draw_merge_cells(_merge_cells, _merge_cell_blocks, columns, block, rect, pixel_scale)


func _merge_block_color(h_total: int, h_local: int, h_external: int, c_total: int, c_local: int, c_external: int, m_total: int = 0, m_local: int = 0, m_external: int = 0) -> Color:
	var h_unresolved := maxi(h_total - h_local - h_external, 0)
	var c_unresolved := maxi(c_total - c_local - c_external, 0)
	var m_unresolved := maxi(m_total - m_local - m_external, 0)
	var unresolved := h_unresolved + c_unresolved + m_unresolved
	var total := h_total + c_total + m_total
	if total <= 0:
		return Color(0, 0, 0, 0)
	if unresolved > 0:
		var warm := Color(palette.get("borderHighlight", Color("#F0D060")))
		var cool := Color(palette.get("accentTeal", Color("#008080")))
		var violet := Color(palette.get("accentViolet", Color("#9B59B6")))
		var weight := float(unresolved)
		var base := warm * (float(h_unresolved) / weight) + cool * (float(c_unresolved) / weight) + violet * (float(m_unresolved) / weight)
		base.a = merge_heatmap_opacity * (0.45 + 0.55 * float(unresolved) / float(total))
		return base
	var local_color := Color(palette.get("success", Color("#4A7A20")))
	local_color.a = merge_heatmap_opacity
	var external_color := Color(palette.get("accentTealDeep", Color("#004C4C")))
	external_color.a = merge_heatmap_opacity
	var local_total := h_local + c_local + m_local
	var external_total := h_external + c_external + m_external
	if local_total == 0:
		return external_color
	if external_total == 0:
		return local_color
	return local_color.lerp(external_color, float(external_total) / float(local_total + external_total))


func _draw_merge_cells(cells: Dictionary, keys: Array, columns: int, block: int, rect: Rect2, pixel_scale: Vector2) -> void:
	if keys.is_empty():
		return
	var run_start := -1
	var run_end := -1
	var run_color := Color(0, 0, 0, 0)
	for block_v in keys:
		var index := int(block_v)
		var color: Color = cells[block_v]
		var column := index % columns
		if run_start >= 0 and index == run_end + 1 and column != 0 and color == run_color:
			run_end = index
			continue
		if run_start >= 0:
			_draw_merge_run(run_start, run_end, columns, block, rect, pixel_scale, run_color, false)
		run_start = index
		run_end = index
		run_color = color
	if run_start >= 0:
		_draw_merge_run(run_start, run_end, columns, block, rect, pixel_scale, run_color, false)


func _draw_merge_selection(rect: Rect2, pixel_scale: Vector2) -> void:
	if merge_selection.is_empty() or merge_plan.is_empty():
		return
	var dimensions: Vector2i = merge_plan.get("terrainDimensions", Vector2i.ZERO)
	if dimensions.x <= 0 or dimensions.y <= 0:
		return
	var block: int = maxi(Terrain.BLOCK, 1)
	var columns: int = maxi(dimensions.x / block, 1)
	var outline := Color(palette.get("textPrimary", Color.WHITE))
	outline.a = 0.85
	var height_regions := {}
	for region_v in merge_selection.get("heightRegions", []):
		height_regions[int(region_v)] = true
	var colour_regions := {}
	for region_v in merge_selection.get("colourRegions", []):
		colour_regions[int(region_v)] = true
	if not height_regions.is_empty():
		for region_v in merge_plan.get("heightRegions", []):
			var height_region_entry: Dictionary = region_v
			if height_regions.has(int(height_region_entry.get("id", -1))):
				_draw_merge_block_runs(height_region_entry.get("blocks", []), columns, block, rect, pixel_scale, outline)
	if not colour_regions.is_empty():
		for region_v in merge_plan.get("colourRegions", []):
			var colour_region_entry: Dictionary = region_v
			if colour_regions.has(int(colour_region_entry.get("id", -1))):
				_draw_merge_block_runs(colour_region_entry.get("blocks", []), columns, block, rect, pixel_scale, outline)
	var tile_regions := {}
	for region_v in merge_selection.get("tileRegions", []):
		tile_regions[int(region_v)] = true
	var coverage_regions := {}
	for region_v in merge_selection.get("coverageRegions", []):
		coverage_regions[int(region_v)] = true
	if not tile_regions.is_empty():
		for region_v in merge_plan.get("tileRegions", []):
			var tile_region_entry: Dictionary = region_v
			if tile_regions.has(int(tile_region_entry.get("id", -1))):
				_draw_merge_block_runs(tile_region_entry.get("blocks", []), columns, block, rect, pixel_scale, outline)
	if not coverage_regions.is_empty():
		for region_v in merge_plan.get("coverageRegions", []):
			var coverage_region_entry: Dictionary = region_v
			if coverage_regions.has(int(coverage_region_entry.get("id", -1))):
				_draw_merge_block_runs(coverage_region_entry.get("blocks", []), columns, block, rect, pixel_scale, outline)
	var height_blocks: Array = merge_selection.get("heightBlocks", [])
	if not height_blocks.is_empty():
		_draw_merge_block_runs(height_blocks, columns, block, rect, pixel_scale, outline)
	var colour_blocks: Array = merge_selection.get("colourBlocks", [])
	if not colour_blocks.is_empty():
		_draw_merge_block_runs(colour_blocks, columns, block, rect, pixel_scale, outline)
	var material_blocks: Array = merge_selection.get("materialBlocks", [])
	if not material_blocks.is_empty():
		_draw_merge_block_runs(material_blocks, columns, block, rect, pixel_scale, outline)
	var sample_rect: Rect2i = merge_selection.get("rect", Rect2i())
	if String(merge_selection.get("mode", "")) == "samples" and sample_rect.has_area():
		var origin := rect.position + Vector2(sample_rect.position) * pixel_scale
		var extent := Vector2(sample_rect.size) * pixel_scale
		draw_rect(Rect2(origin, extent), outline, false, 2.0)


func _draw_merge_block_runs(block_list: Array, columns: int, block: int, rect: Rect2, pixel_scale: Vector2, color: Color) -> void:
	if block_list.is_empty():
		return
	var sorted: Array = block_list.duplicate()
	sorted.sort()
	var run_start := -1
	var run_end := -1
	for block_v in sorted:
		var index := int(block_v)
		var column := index % columns
		if run_start >= 0 and index == run_end + 1 and column != 0:
			run_end = index
			continue
		if run_start >= 0:
			_draw_merge_run(run_start, run_end, columns, block, rect, pixel_scale, color, true)
		run_start = index
		run_end = index
	if run_start >= 0:
		_draw_merge_run(run_start, run_end, columns, block, rect, pixel_scale, color, true)


func _draw_merge_run(run_start: int, run_end: int, columns: int, block: int, rect: Rect2, pixel_scale: Vector2, color: Color, outline: bool) -> void:
	var first_column := run_start % columns
	var row := run_start / columns
	var count := run_end - run_start + 1
	var origin := rect.position + Vector2(first_column * block, row * block) * pixel_scale
	var extent := Vector2(count * block, block) * pixel_scale
	if outline:
		draw_rect(Rect2(origin, extent), color, false, 1.5)
	else:
		draw_rect(Rect2(origin, extent), color)
