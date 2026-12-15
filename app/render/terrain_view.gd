extends SubViewportContainer

const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const NativeModels := preload("res://render/native_models.gd")
const CHUNK := 64
const STEP := 4
const MIN_STEP := 1
const MAX_STEP := 4
const LOD_NEAR_SAMPLES := 160.0
const LOD_MID_SAMPLES := 384.0
const LOD_BUDGET_PER_MOVE := 4
const LOD_BUDGET_PER_FRAME := 4
## Static wire has to generate every chunk on a large map (2048² at 2 m is 4.3M
## vertices). Building that in one call froze the editor for almost a second, so
## the build is queued and drained with this per-frame main-thread budget.
const WIRE_BUILD_BUDGET_USEC := 6000

signal wire_build_started(total: int)
signal wire_build_finished()
# Editor-only approximation of a water surface. It is deliberately world-anchored so
# adjacent WAT blocks share one continuous wave field, and it never claims native
# texture parity: export still writes only admitted WAT coverage and height.
const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.32, 0.62, 0.66, 0.78);
uniform vec4 deep_color : source_color = vec4(0.05, 0.18, 0.24, 0.90);
uniform float wave_scale = 0.045;
uniform float wave_speed = 0.35;
uniform float uv_scale = 0.03125;
uniform float opacity_mul = 1.0;
uniform bool use_texture = false;
uniform sampler2D surface_tex : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * wave_scale;
	float a = sin(uv.x * 2.3 + TIME * wave_speed);
	float b = cos(uv.y * 3.1 - TIME * wave_speed * 0.8);
	float waves = clamp(a * 0.5 + b * 0.5 + 0.5, 0.0, 1.0);
	vec3 base_col = mix(deep_color.rgb, shallow_color.rgb, waves * 0.65 + 0.15);
	float base_alpha = mix(deep_color.a, shallow_color.a, 0.4);
	if (use_texture) {
		vec2 tuv = world_pos.xz * uv_scale + vec2(TIME * wave_speed * 0.06, -TIME * wave_speed * 0.045);
		vec4 tex = texture(surface_tex, tuv);
		vec4 tex2 = texture(surface_tex, tuv * 0.63 + vec2(-TIME * wave_speed * 0.035, TIME * wave_speed * 0.04));
		vec3 blended_tex = mix(tex.rgb, tex2.rgb, 0.35);
		base_col = mix(base_col, blended_tex * mix(vec3(1.0), shallow_color.rgb * 1.45, 0.35), 0.78);
		base_alpha = clamp(base_alpha * mix(0.85, 1.0, tex.a), 0.15, 0.98);
	}
	ALBEDO = base_col;
	ALPHA = clamp(base_alpha * opacity_mul, 0.05, 0.98);
	ROUGHNESS = 0.16;
	METALLIC = 0.0;
	SPECULAR = 0.45;
	vec3 n = normalize(vec3(sin(uv.x * 4.0 + TIME * 0.5) * 0.10, 1.0,
		cos(uv.y * 3.4 - TIME * 0.4) * 0.10));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
"""

var document: Document
var palette: Dictionary
var viewport := SubViewport.new()
var world := Node3D.new()
var camera := Camera3D.new()
var world_env := WorldEnvironment.new()
var sun_light := DirectionalLight3D.new()
var env_preview_enabled := false
var _last_valid_fog := {}
var marker := MeshInstance3D.new()
var path_mesh := MeshInstance3D.new()
var merge_path_mesh := MeshInstance3D.new()
var object_models := NativeModels.new()
var object_cursor := MeshInstance3D.new()
var object_selection_outline := MeshInstance3D.new()
var _selection_outline_mesh := ImmediateMesh.new()
var _selection_outline_material := StandardMaterial3D.new()
var object_anchors := MeshInstance3D.new()
var anchor_material := StandardMaterial3D.new()
var placement_ghost := MeshInstance3D.new()
var placement_material := StandardMaterial3D.new()
var water_mesh := MeshInstance3D.new()
var water_outline_mesh := MeshInstance3D.new()
var water_outline_material := StandardMaterial3D.new()
var water_show_outline := true
var water_material: ShaderMaterial
## World bounds of the last built water surface (debug/oracle metadata; the panel can
## use it to state the visible coverage extent).
var water_mesh_bounds := AABB()
var _last_wire_pitch := -1
## Deferred per-chunk rebuild owner for view modes that change the baked vertex colors.
var _surface_rebuild_queue: Array[Vector2i] = []
var _surface_rebuild_cursor := 0
const SURFACE_REBUILD_BUDGET_USEC := 3000
## NS22 Wave D: brush/preview dirty regions coalesce per chunk and rebuild under
## a bounded per-frame budget instead of rebuilding every touched chunk in the
## frame that emitted the change. One chunk always finishes so every frame makes
## progress; large regions spill across frames with their latest heights.
const DIRTY_REFRESH_BUDGET_USEC := 4000
var _dirty_chunk_queue: Array[Vector2i] = []
var _dirty_chunk_queued: Dictionary = {}
var _water_outline_dirty := false
var use_vertex_colors := false
var graph_preview_layer := -1
var path_overlay := {}
var extra_paths: Array[Dictionary] = []
var selected_path_point := -1
var terrain_material := StandardMaterial3D.new()
var tile_material: ShaderMaterial
var tile_maps := {}
var textures_visible := false
var meshes := {}
# Terrain wire is an explicit line pass. The engine debug wireframe drew chunks that
# were rebuilt after bind as filled surfaces, which is the fragmented wire the user saw.
var wire_enabled := false
## Static wireframe grid density in terrain samples (spacing = 2 m/sample):
## 0 = Auto (zoom-adaptive LOD), 1 = 2 m, 2 = 4 m, 4 = 8 m (default static),
## 8 = 16 m, 16 = 32 m, 32 = 64 m.
var wire_grid_step := 4
var wire_meshes := {}
## Per-chunk static pitch used to build the cached wire mesh, so camera moves and LOD
## rebuilds never regenerate an unchanged static grid.
var _wire_pitch_by_chunk := {}
## Progressive wire build: chunks in near-to-far order, drained per frame under
## WIRE_BUILD_BUDGET_USEC. Solid surface stays visible for chunks whose wire is
## not generated yet, so incomplete state is honest instead of a wrong density.
var _wire_build_queue: Array[Vector2i] = []
var _wire_build_cursor := 0
var wire_build_total := 0
var wire_build_done := 0
var wire_material := StandardMaterial3D.new()
var chunk_steps := {}
var brush_focus := Vector2(-1, -1)
var lod_rebuilds_last := 0
var lod_queue: Array[Vector2i] = []
var lod_revision := 0
var lod_pending_count := 0
var total_chunk_rebuilds := 0
var _last_lod_cam_sample := Vector2(INF, INF)
var _last_lod_brush := Vector2(INF, INF)
var _last_lod_distance := 0.0
var _index_cache := {}
var _chunk_buffers := {}
var _cursor_mesh := ImmediateMesh.new()
var _cursor_material := StandardMaterial3D.new()
var _last_cursor_point := Vector2(-999999.0, -999999.0)
var _last_cursor_radius := -1.0
var _last_cursor_square := false
var center := Vector3.ZERO
var yaw := 0.55
var pitch := 0.78
var distance := 1000.0
var radius_m := 32.0
var square_brush := false
var fly := false
var mask_selection := Rect2i()
var _mask_selection_mesh := ImmediateMesh.new()
var _mask_selection_material := StandardMaterial3D.new()
var mask_selection_marker := MeshInstance3D.new()


func _ready() -> void:
	stretch = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	viewport.add_child(world)
	world.add_child(camera)
	camera.current = true
	camera.far = 30000
	world_env.environment = Environment.new()
	world_env.environment.background_mode = Environment.BG_COLOR
	world_env.environment.background_color = palette["compareBack"]
	world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.environment.ambient_light_color = palette["textPrimary"]
	world_env.environment.ambient_light_energy = 0.52
	world.add_child(world_env)
	sun_light.rotation_degrees = Vector3(-57, -33, 0)
	sun_light.light_energy = 0.85
	world.add_child(sun_light)
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain_material.roughness = 1
	wire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wire_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	wire_material.disable_fog = true
	wire_material.albedo_color = palette.get("borderHighlight", Color.WHITE)
	world.add_child(marker)
	_mask_selection_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mask_selection_material.albedo_color = palette["borderHighlight"]
	mask_selection_marker.mesh = _mask_selection_mesh
	mask_selection_marker.hide()
	world.add_child(mask_selection_marker)
	world.add_child(path_mesh)
	world.add_child(merge_path_mesh)
	merge_path_mesh.hide()
	world.add_child(object_models)
	world.add_child(object_cursor)
	_selection_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_selection_outline_material.albedo_color = palette.get("borderHighlight", Color("#F0D060"))
	_selection_outline_material.disable_fog = true
	object_selection_outline.mesh = _selection_outline_mesh
	object_selection_outline.hide()
	world.add_child(object_selection_outline)
	world.add_child(object_anchors)
	world.add_child(water_mesh)
	water_mesh.hide()
	water_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water_outline_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_outline_material.disable_fog = true
	water_outline_material.albedo_color = palette.get("accentTeal", Color(0.25, 0.85, 0.92))
	world.add_child(water_outline_mesh)
	water_outline_mesh.hide()
	path_mesh.hide()
	marker.hide()
	_ensure_water_material()
	_cursor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cursor_material.albedo_color = palette["borderHighlight"]
	marker.mesh = _cursor_mesh
	object_cursor.hide()
	anchor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	anchor_material.albedo_color = palette["borderHighlight"]
	anchor_material.use_point_size = true
	anchor_material.point_size = 6.0
	var outline := BoxMesh.new()
	outline.size = Vector3(3, 3, 3)
	var accent := StandardMaterial3D.new()
	accent.albedo_color = palette["accentTeal"]
	accent.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.material = accent
	object_cursor.mesh = outline
	# Placement ghost: a translucent box at the hovered terrain sample so the user
	# sees exactly where the pending object will stand before clicking.
	var ghost_box := BoxMesh.new()
	ghost_box.size = Vector3(4, 4, 4)
	placement_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	placement_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	placement_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	placement_material.albedo_color = Color(palette["accentTeal"], 0.35)
	ghost_box.material = placement_material
	placement_ghost.mesh = ghost_box
	placement_ghost.hide()
	world.add_child(placement_ghost)
	set_process(false)


## Shows the pending-placement ghost at a world sample; an invalid target hides it
## rather than drawing a misleading marker.
func show_placement_ghost(position: Vector3, valid: bool) -> void:
	if not position.is_finite():
		placement_ghost.hide()
		return
	placement_ghost.position = position + Vector3.UP * 2.0
	var tint: Color = palette.get("accentTeal", Color.WHITE)
	placement_material.albedo_color = Color(tint, 0.35) if valid else Color(1.0, 0.35, 0.25, 0.6)
	placement_ghost.show()


func hide_placement_ghost() -> void:
	placement_ghost.hide()


func _process(_delta: float) -> void:
	if not lod_queue.is_empty():
		step_lod_queue(LOD_BUDGET_PER_FRAME)
	_step_wire_build()
	_step_dirty_refresh()
	_step_surface_rebuild()
	_refresh_process()


## One process-state owner for every deferred system; any queue keeps frames coming.
func _refresh_process() -> void:
	set_process(not lod_queue.is_empty() or wire_build_active() or surface_rebuild_active() or dirty_refresh_active())


## Vertex-color and graph-channel view modes bake per-vertex colors into each chunk
## mesh, so they need a rebuild. It must not run as one full-map loop: on 2048² that
## is thousands of chunks in a single frame. The queue rebuilds a bounded number per
## frame and leaves every existing surface visible until its replacement exists.
func surface_rebuild_active() -> bool:
	return _surface_rebuild_cursor < _surface_rebuild_queue.size()


func surface_rebuild_pending_count() -> int:
	return maxi(0, _surface_rebuild_queue.size() - _surface_rebuild_cursor)


func _request_surface_rebuild() -> void:
	_surface_rebuild_queue.clear()
	_surface_rebuild_cursor = 0
	for start: Vector2i in meshes:
		_surface_rebuild_queue.append(start)
	_refresh_process()


func _request_surface_rebuild_chunks(chunks: Dictionary) -> void:
	_surface_rebuild_queue.clear()
	_surface_rebuild_cursor = 0
	for start in meshes.keys():
		if chunks.has(start):
			_surface_rebuild_queue.append(start as Vector2i)
	_refresh_process()


func _cancel_surface_rebuild() -> void:
	_surface_rebuild_queue.clear()
	_surface_rebuild_cursor = 0
	_refresh_process()


func _step_surface_rebuild() -> void:
	if not surface_rebuild_active():
		return
	var deadline := Time.get_ticks_usec() + SURFACE_REBUILD_BUDGET_USEC
	while surface_rebuild_active():
		var start: Vector2i = _surface_rebuild_queue[_surface_rebuild_cursor]
		_surface_rebuild_cursor += 1
		if meshes.has(start):
			build_chunk(start)
		if Time.get_ticks_usec() >= deadline:
			break
	if not surface_rebuild_active():
		_surface_rebuild_queue.clear()
		_surface_rebuild_cursor = 0
	_refresh_process()


## Deterministic completion path for tests and one-shot tooling.
func drain_surface_rebuild() -> void:
	var guard := 0
	while surface_rebuild_active() and guard < 100000:
		_step_surface_rebuild()
		guard += 1


func dirty_refresh_active() -> bool:
	return not _dirty_chunk_queue.is_empty()


func dirty_refresh_pending_count() -> int:
	return _dirty_chunk_queue.size()


## Coalesces a dirty rectangle into unique chunk starts (with the same MAX_STEP+1
## neighbour halo the synchronous refresh uses for normals/seams) and schedules
## them for the budgeted drain.
func enqueue_refresh(region: Rect2i) -> void:
	if document == null or document.package == null or document.package.terrain == null:
		return
	var bounds := Rect2i(Vector2i.ZERO, document.package.terrain.dimensions - Vector2i.ONE)
	var affected := region.grow(MAX_STEP + 1).intersection(bounds)
	if not affected.has_area():
		return
	var start := (affected.position / CHUNK) * CHUNK
	for z in range(start.y, affected.end.y, CHUNK):
		for x in range(start.x, affected.end.x, CHUNK):
			var key := Vector2i(x, z)
			if _dirty_chunk_queued.has(key):
				continue
			_dirty_chunk_queued[key] = true
			_dirty_chunk_queue.append(key)
	if _region_touches_water(affected):
		_water_outline_dirty = true
	_refresh_process()


## Water coverage tiles draw a guide outline sampled from the terrain height at
## each block centre: a height edit over water must refresh that intersection.
func _region_touches_water(region: Rect2i) -> bool:
	if document == null or document.package == null or document.package.water == null:
		return false
	var layers: Array = document.water_layers_effective()
	if layers.is_empty():
		return false
	var block := Terrain.BLOCK
	for layer: Dictionary in layers:
		for tile: Vector2 in layer.get("tiles", []):
			var cell := Rect2i(int(tile.x) * block, int(tile.y) * block, block, block)
			if cell.intersects(region):
				return true
	return false


func _prune_dirty_queue() -> void:
	if _dirty_chunk_queue.is_empty():
		return
	var kept: Array[Vector2i] = []
	for key: Vector2i in _dirty_chunk_queue:
		if _dirty_chunk_queued.has(key):
			kept.append(key)
	_dirty_chunk_queue = kept


func _step_dirty_refresh() -> void:
	if _dirty_chunk_queue.is_empty():
		return
	var deadline := Time.get_ticks_usec() + DIRTY_REFRESH_BUDGET_USEC
	while not _dirty_chunk_queue.is_empty():
		var key: Vector2i = _dirty_chunk_queue.pop_front()
		_dirty_chunk_queued.erase(key)
		_wire_pitch_by_chunk.erase(key)
		build_chunk(key)
		if Time.get_ticks_usec() >= deadline:
			break
	if _dirty_chunk_queue.is_empty() and _water_outline_dirty:
		_water_outline_dirty = false
		build_water_mesh()
	if not path_overlay.is_empty() or not extra_paths.is_empty():
		show_path(path_overlay)
	_refresh_process()


## Deterministic completion path for tests and one-shot tooling.
func drain_dirty_refresh() -> void:
	var guard := 0
	while not _dirty_chunk_queue.is_empty() and guard < 100000:
		_step_dirty_refresh()
		guard += 1


## Composed merge preview for the 3D surface. Height and (in the colour preview
## mode) RGB overrides are read at mesh-build time; the document is untouched.
var merge_preview := {}
var _material_preview_active := false
var _preview_object_views := {}
var _preview_models_was_visible := true
var _preview_models_changed := false


## Rectangle actually changed between two preview emissions. Packed-array
## equality is a fast native comparison, so a height-only decision burst does
## no material work at all.
func _merge_preview_material_dirty(previous: Dictionary, current: Dictionary) -> Dictionary:
	var dims := document.package.terrain.dimensions
	var full := Rect2i(Vector2i.ZERO, dims)
	var full_result := {"samples": full, "samples_dirty": true, "blocks": full, "blocks_dirty": true}
	if previous.is_empty() or current.is_empty():
		return full_result
	if String(previous.get("viewMode", "")) != String(current.get("viewMode", "")):
		return full_result
	var min_x := dims.x
	var min_y := dims.y
	var max_x := -1
	var max_y := -1
	var samples_dirty := false
	var old_colors: PackedInt32Array = previous.get("colors", PackedInt32Array())
	var new_colors: PackedInt32Array = current.get("colors", PackedInt32Array())
	if old_colors.size() != new_colors.size():
		return full_result
	if old_colors != new_colors:
		samples_dirty = true
		for index in new_colors.size():
			if old_colors[index] != new_colors[index]:
				var x := index % dims.x
				var y := int(index / dims.x)
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
				min_y = mini(min_y, y)
				max_y = maxi(max_y, y)
	var old_weights: Array = previous.get("weights", [])
	var new_weights: Array = current.get("weights", [])
	if old_weights.size() != new_weights.size():
		return full_result
	for lane in old_weights.size():
		var old_lane: PackedByteArray = old_weights[lane]
		var new_lane: PackedByteArray = new_weights[lane]
		if old_lane.size() != new_lane.size():
			return full_result
		if old_lane == new_lane:
			continue
		samples_dirty = true
		for index in new_lane.size():
			if old_lane[index] != new_lane[index]:
				var x := index % dims.x
				var y := int(index / dims.x)
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
				min_y = mini(min_y, y)
				max_y = maxi(max_y, y)
	var block_min_x := dims.x
	var block_min_y := dims.y
	var block_max_x := -1
	var block_max_y := -1
	var blocks_dirty := false
	var old_tiles: Array = previous.get("tiles", [])
	var new_tiles: Array = current.get("tiles", [])
	if old_tiles.size() != new_tiles.size():
		return full_result
	if old_tiles != new_tiles:
		blocks_dirty = true
		var columns := maxi(dims.x / Terrain.BLOCK, 1)
		for block in new_tiles.size():
			if int(old_tiles[block]) != int(new_tiles[block]):
				var bx := block % columns
				var by := int(block / columns)
				block_min_x = mini(block_min_x, bx * Terrain.BLOCK)
				block_max_x = maxi(block_max_x, bx * Terrain.BLOCK + Terrain.BLOCK - 1)
				block_min_y = mini(block_min_y, by * Terrain.BLOCK)
				block_max_y = maxi(block_max_y, by * Terrain.BLOCK + Terrain.BLOCK - 1)
	var samples := full if not samples_dirty else Rect2i(Vector2i(min_x, min_y), Vector2i(max_x - min_x + 1, max_y - min_y + 1))
	var blocks := full if not blocks_dirty else Rect2i(Vector2i(block_min_x, block_min_y), Vector2i(block_max_x - block_min_x + 1, block_max_y - block_min_y + 1))
	return {"samples": samples, "samples_dirty": samples_dirty, "blocks": blocks, "blocks_dirty": blocks_dirty}


## Chunk starts whose composed height or RGB actually changed. A decision that
## only touches one conflict sample rebuilds one chunk instead of the whole map;
## object/path-only previews rebuild no surface at all.
func _merge_preview_surface_chunks(previous: Dictionary, current: Dictionary) -> Dictionary:
	if previous.is_empty() or current.is_empty():
		return {"full": true, "chunks": {}}
	if String(previous.get("viewMode", "")) != String(current.get("viewMode", "")):
		return {"full": true, "chunks": {}}
	var dims := document.package.terrain.dimensions
	var old_heights: PackedFloat32Array = previous.get("heights", PackedFloat32Array())
	var new_heights: PackedFloat32Array = current.get("heights", PackedFloat32Array())
	var old_colors: PackedInt32Array = previous.get("colors", PackedInt32Array())
	var new_colors: PackedInt32Array = current.get("colors", PackedInt32Array())
	if old_heights.size() != new_heights.size() or old_colors.size() != new_colors.size():
		return {"full": true, "chunks": {}}
	var chunks := {}
	if old_heights != new_heights:
		for index in new_heights.size():
			if old_heights[index] != new_heights[index]:
				var x := index % dims.x
				var y := int(index / dims.x)
				chunks[Vector2i((x / CHUNK) * CHUNK, (y / CHUNK) * CHUNK)] = true
	if old_colors != new_colors:
		for index in new_colors.size():
			if old_colors[index] != new_colors[index]:
				var x := index % dims.x
				var y := int(index / dims.x)
				chunks[Vector2i((x / CHUNK) * CHUNK, (y / CHUNK) * CHUNK)] = true
	return {"full": false, "chunks": chunks}


func apply_merge_preview(preview: Dictionary) -> void:
	var previous_preview := merge_preview
	# NS17 D2 (T-242): shallow copy. The preview arrays are read-only here;
	# the composed producer (semantic_merge) already copy-on-writes the
	# lanes it edits, so a deep copy per decision burst would only re-copy
	# whole terrains the producer just avoided copying.
	merge_preview = preview.duplicate() if not preview.is_empty() else {}
	_apply_preview_instances()
	_apply_preview_paths()
	var surface := _merge_preview_surface_chunks(previous_preview, merge_preview)
	if bool(surface["full"]):
		_request_surface_rebuild()
	elif not (surface["chunks"] as Dictionary).is_empty():
		_request_surface_rebuild_chunks(surface["chunks"])
	# The 3D material reads tile IDs and coverage from its own textures; they
	# must follow the same composed/original/local/external arrays as the
	# surface and Top View. Refresh only the rectangle that actually changed so
	# a decision burst does not re-upload the whole map.
	if document != null and not tile_maps.is_empty():
		if bool(merge_preview.get("materialChanged", false)):
			var dirty := _merge_preview_material_dirty(previous_preview, merge_preview)
			if bool(dirty["samples_dirty"]):
				refresh_material(dirty["samples"], Terrain.Layer.COLOR)
				for material_layer in [2, 3, 4]:
					refresh_material(dirty["samples"], material_layer)
			if bool(dirty["blocks_dirty"]):
				refresh_material(dirty["blocks"], Terrain.Layer.TILES)
			_material_preview_active = true
		elif _material_preview_active:
			# The new preview carries the document's material; restore every
			# texture once and stop paying for material work on later edits.
			var full := Rect2i(Vector2i.ZERO, document.package.terrain.dimensions)
			refresh_material(full, Terrain.Layer.TILES)
			refresh_material(full, Terrain.Layer.COLOR)
			for material_layer in [2, 3, 4]:
				refresh_material(full, material_layer)
			_material_preview_active = false


func _restore_preview_instances() -> void:
	for view in _preview_object_views.keys():
		if object_models.instances.has(view):
			var instance: MeshInstance3D = object_models.instances[view]
			if is_instance_valid(instance):
				instance.visible = true
				object_models.set_instance_transform(int(view), document.object_transform(int(view)))
	_preview_object_views.clear()
	if _preview_models_changed:
		object_models.visible = _preview_models_was_visible
		_preview_models_changed = false


## Native model instances follow the composed object decisions. The document and
## its transforms are untouched; clearing restores the committed instances.
func _apply_preview_instances() -> void:
	_restore_preview_instances()
	if merge_preview.is_empty() or not bool(merge_preview.get("active", false)):
		return
	var preview_objects: Variant = merge_preview.get("objects", null)
	var preview_deleted: Variant = merge_preview.get("deleted", null)
	if not preview_objects is Dictionary and not preview_deleted is Array:
		return
	if object_models.instances.is_empty():
		return
	_preview_models_was_visible = object_models.visible
	_preview_models_changed = true
	object_models.visible = true
	var view_of_pid := {}
	for base in document.package.objects.size():
		var pid := int(document.package.objects[base].get("flag8", 0))
		view_of_pid[pid] = document.view_for_base(base)
	if preview_objects is Dictionary:
		for raw_pid in (preview_objects as Dictionary).keys():
			var view := int(view_of_pid.get(int(raw_pid), -1))
			if view >= 0 and object_models.instances.has(view):
				object_models.set_instance_transform(view, (preview_objects as Dictionary)[raw_pid] as Transform3D)
				_preview_object_views[view] = true
	if preview_deleted is Array:
		for raw_pid in preview_deleted:
			var view := int(view_of_pid.get(int(raw_pid), -1))
			if view >= 0 and object_models.instances.has(view):
				var instance: MeshInstance3D = object_models.instances[view]
				if is_instance_valid(instance):
					instance.visible = false
					_preview_object_views[view] = true


func wire_build_active() -> bool:
	return _wire_build_cursor < _wire_build_queue.size()


func wire_build_pending_count() -> int:
	return maxi(0, _wire_build_queue.size() - _wire_build_cursor)


func wire_build_progress() -> Vector2i:
	return Vector2i(wire_build_done, wire_build_total)


## Deterministic completion path for tests and one-shot tooling. Production drains
## the same queue across frames through _process under the per-frame budget.
func drain_wire_build() -> void:
	var guard := 0
	while wire_build_active() and guard < 100000:
		_step_wire_build()
		guard += 1


func _cancel_wire_build() -> void:
	_wire_build_queue.clear()
	_wire_build_cursor = 0
	wire_build_done = 0
	wire_build_total = 0


## Explicit VRAM release path. set_wireframe(false) keeps the document-scoped cache
## for instant re-enable; this frees those meshes and the pitch cache. If wire is
## still enabled the surface is restored and a fresh budgeted build is queued.
func release_wire_cache() -> void:
	_cancel_wire_build()
	for mesh: MeshInstance3D in wire_meshes.values():
		mesh.hide()
		mesh.queue_free()
	wire_meshes.clear()
	_wire_pitch_by_chunk.clear()
	if wire_enabled and not meshes.is_empty():
		for start: Vector2i in meshes:
			meshes[start].visible = true
		_request_wire_build()
	_refresh_process()


## Queue every chunk nearest-first for a budgeted wire build. The requested pitch is
## applied per completed chunk; nothing is ever shown at a stale density.
func _request_wire_build() -> void:
	_cancel_wire_build()
	if document == null or meshes.is_empty():
		_refresh_process()
		return
	var cam_sample := Vector2.ZERO
	var terrain: Terrain = document.package.terrain if document.package != null else null
	if terrain != null:
		cam_sample = Vector2(center.x, center.z) / terrain.SPACING - Vector2(terrain.origin)
	var ordered: Array[Vector2i] = []
	for start: Vector2i in meshes:
		ordered.append(start)
	ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ca := Vector2(a) + Vector2(CHUNK, CHUNK) * 0.5
		var cb := Vector2(b) + Vector2(CHUNK, CHUNK) * 0.5
		return ca.distance_squared_to(cam_sample) < cb.distance_squared_to(cam_sample)
	)
	_wire_build_queue = ordered
	_wire_build_cursor = 0
	wire_build_total = ordered.size()
	if wire_build_total > 0:
		wire_build_started.emit(wire_build_total)
	_refresh_process()


func _chunk_wire_ready(start: Vector2i) -> bool:
	if not wire_meshes.has(start):
		return false
	var instance := wire_meshes[start] as MeshInstance3D
	return instance != null and instance.mesh != null and instance.visible


func _step_wire_build() -> void:
	if not wire_build_active():
		return
	var deadline := Time.get_ticks_usec() + WIRE_BUILD_BUDGET_USEC
	while wire_build_active():
		var start: Vector2i = _wire_build_queue[_wire_build_cursor]
		_wire_build_cursor += 1
		if not meshes.has(start):
			continue
		_build_wire_only(start)
		meshes[start].visible = false
		wire_build_done += 1
		if Time.get_ticks_usec() >= deadline:
			break
	if wire_build_active():
		return
	_wire_build_queue.clear()
	_wire_build_cursor = 0
	for start: Vector2i in meshes:
		meshes[start].visible = not _chunk_wire_ready(start)
	wire_build_finished.emit()
	_refresh_process()


## Applies the approximate environment preview. Fog is enabled only for a finite
## Start < End pair; an invalid range keeps the last valid fog range visible instead
## of silently switching fog off, and the returned status says why. Authored values
## are never reordered here.
func apply_environment_preview(env_fields: Dictionary, enabled: bool) -> Dictionary:
	var result := {"fog": false, "error": "", "applied": false}
	if world_env.environment == null:
		return result
	var env := world_env.environment
	if not enabled or env_fields.is_empty():
		env_preview_enabled = false
		_last_valid_fog.clear()
		env.background_color = palette["compareBack"]
		env.ambient_light_color = palette["textPrimary"]
		env.ambient_light_energy = 0.52
		env.fog_enabled = false
		sun_light.light_color = Color.WHITE
		sun_light.light_energy = 0.85
		sun_light.rotation_degrees = Vector3(-57, -33, 0)
		result["applied"] = true
		return result
	env_preview_enabled = true
	var fc: Array = env_fields.get("fogColor", [0.43, 0.39, 0.31, 1.0])
	var fog_col := Color(float(fc[0]), float(fc[1]), float(fc[2]), 1.0)
	env.background_color = fog_col
	var fog_start := float(env_fields.get("fogStart", 300.0))
	var fog_end := float(env_fields.get("fogEnd", 600.0))
	if is_finite(fog_start) and is_finite(fog_end) and fog_start < fog_end:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = fog_col
		env.fog_depth_begin = maxf(0.0, fog_start)
		env.fog_depth_end = fog_end
		_last_valid_fog = {"start": maxf(0.0, fog_start), "end": fog_end, "color": fog_col}
		result["fog"] = true
	else:
		result["error"] = "Fog Start must be below Fog End (%.0f m vs %.0f m)." % [fog_start, fog_end]
		if not _last_valid_fog.is_empty():
			# Keep the last admitted preview instead of a silent black-out.
			env.fog_enabled = true
			env.fog_mode = Environment.FOG_MODE_DEPTH
			env.fog_light_color = _last_valid_fog["color"]
			env.fog_depth_begin = _last_valid_fog["start"]
			env.fog_depth_end = _last_valid_fog["end"]
			result["fog"] = true
			result["error"] += " The preview keeps the last valid range."
		else:
			env.fog_enabled = false
	var ac: Array = env_fields.get("ambientColor", [0.5, 0.5, 0.5, 1.0])
	env.ambient_light_color = Color(float(ac[0]), float(ac[1]), float(ac[2]), 1.0)
	env.ambient_light_energy = 0.65
	var sc: Array = env_fields.get("sunColor", [1.0, 1.0, 1.0, 1.0])
	sun_light.light_color = Color(float(sc[0]), float(sc[1]), float(sc[2]), 1.0)
	sun_light.light_energy = 0.95
	var period_h := maxf(0.1, float(env_fields.get("sunPeriod", 24.0)))
	var angle_h := float(env_fields.get("sunAngle", 9.0))
	var day_phase := fposmod(angle_h / period_h, 1.0)
	# Verified BZCC 2.0.185 semantics: phase 0.25 = sunrise, 0.50 = noon, 0.75 = sunset.
	var sun_elev := sin(clampf((day_phase - 0.25) * 2.0, 0.0, 1.0) * PI)
	var pitch_deg := clampf(-10.0 - sun_elev * 75.0, -85.0, -10.0)
	sun_light.rotation_degrees = Vector3(pitch_deg, -33.0, 0.0)
	result["applied"] = true
	return result


func bind(value: Document) -> void:
	# A queued rebuild belongs to the document being replaced; cancel it before any
	# chunk is freed so no step can touch an abandoned mesh.
	_cancel_surface_rebuild()
	_dirty_chunk_queue.clear()
	_dirty_chunk_queued.clear()
	_water_outline_dirty = false
	document = value
	object_models.clear_models()
	object_cursor.hide()
	object_anchors.mesh = null
	textures_visible = false
	graph_preview_layer = -1
	tile_material = null
	tile_maps.clear()
	water_mesh.hide()
	water_mesh.mesh = null
	water_mesh_bounds = AABB()
	apply_environment_preview({}, false)
	for mesh: MeshInstance3D in meshes.values():
		mesh.hide()
		mesh.queue_free()
	meshes.clear()
	for mesh: MeshInstance3D in wire_meshes.values():
		mesh.hide()
		mesh.queue_free()
	wire_meshes.clear()
	_cancel_wire_build()
	_wire_pitch_by_chunk.clear()
	chunk_steps.clear()
	lod_queue.clear()
	lod_pending_count = 0
	lod_revision += 1
	_last_lod_cam_sample = Vector2(INF, INF)
	_last_lod_brush = Vector2(INF, INF)
	_last_lod_distance = 0.0
	brush_focus = Vector2(-1, -1)
	_refresh_process()
	if document == null or document.package == null or document.package.terrain == null:
		return
	var terrain := document.package.terrain
	var size := terrain.dimensions - Vector2i.ONE
	center = point_world(Vector2(size) * 0.5)
	distance = maxf(size.x, size.y) * terrain.SPACING * 1.10
	for z in range(0, size.y, CHUNK):
		for x in range(0, size.x, CHUNK):
			var start := Vector2i(x, z)
			chunk_steps[start] = desired_lod_step(start)
	# Build the new document's solid surface first; wire follows through the same
	# budgeted queue, so a map switch never re-freezes on a full wire rebuild.
	var wire_was_enabled := wire_enabled
	wire_enabled = false
	for z in range(0, size.y, CHUNK):
		for x in range(0, size.x, CHUNK):
			build_chunk(Vector2i(x, z))
	wire_enabled = wire_was_enabled
	update_camera()
	if wire_enabled and not meshes.is_empty():
		for start: Vector2i in meshes:
			meshes[start].visible = true
		_request_wire_build()


func desired_lod_step(start: Vector2i) -> int:
	if document == null or document.package == null or document.package.terrain == null:
		return MAX_STEP
	var terrain := document.package.terrain
	var chunk_center := Vector2(start) + Vector2(CHUNK, CHUNK) * 0.5
	var cam_sample := Vector2(center.x, center.z) / terrain.SPACING - Vector2(terrain.origin)
	var dist := chunk_center.distance_to(cam_sample)
	if brush_focus.x >= 0.0:
		dist = minf(dist, chunk_center.distance_to(brush_focus))
	if dist <= LOD_NEAR_SAMPLES:
		return MIN_STEP
	if dist <= LOD_MID_SAMPLES:
		return 2
	return MAX_STEP


func effective_chunk_step(start: Vector2i) -> int:
	if chunk_steps.has(start):
		return int(chunk_steps[start])
	return desired_lod_step(start)


func _sample_height(heights: PackedFloat32Array, row: int, max_x: int, max_z: int, x: int, z: int) -> float:
	return heights[clampi(z, 0, max_z) * row + clampi(x, 0, max_x)]


func seam_snapped_height(x: int, z: int, start: Vector2i, end: Vector2i, my_step: int,
		left_step: int, right_step: int, top_step: int, bottom_step: int,
		heights: PackedFloat32Array, row: int) -> float:
	var h := heights[z * row + x]
	if x == start.x and left_step > my_step:
		var z0 := start.y + ((z - start.y) / left_step) * left_step
		var z1 := mini(z0 + left_step, end.y)
		h = heights[z0 * row + x] if z0 == z1 else lerpf(heights[z0 * row + x], heights[z1 * row + x], float(z - z0) / float(z1 - z0))
	elif x == end.x and right_step > my_step:
		var z0 := start.y + ((z - start.y) / right_step) * right_step
		var z1 := mini(z0 + right_step, end.y)
		h = heights[z0 * row + x] if z0 == z1 else lerpf(heights[z0 * row + x], heights[z1 * row + x], float(z - z0) / float(z1 - z0))
	if z == start.y and top_step > my_step:
		var x0 := start.x + ((x - start.x) / top_step) * top_step
		var x1 := mini(x0 + top_step, end.x)
		h = heights[z * row + x0] if x0 == x1 else lerpf(heights[z * row + x0], heights[z * row + x1], float(x - x0) / float(x1 - x0))
	elif z == end.y and bottom_step > my_step:
		var x0 := start.x + ((x - start.x) / bottom_step) * bottom_step
		var x1 := mini(x0 + bottom_step, end.x)
		h = heights[z * row + x0] if x0 == x1 else lerpf(heights[z * row + x0], heights[z * row + x1], float(x - x0) / float(x1 - x0))
	return h


func exact_sample_info(sample: Vector2) -> Dictionary:
	if document == null or sample.x < 0.0:
		return {}
	var terrain := document.package.terrain
	var clamped := sample.clamp(Vector2.ZERO, Vector2(terrain.dimensions - Vector2i.ONE))
	var ix := clampi(int(round(clamped.x)), 0, terrain.dimensions.x - 1)
	var iz := clampi(int(round(clamped.y)), 0, terrain.dimensions.y - 1)
	var chunk := (Vector2i(ix, iz).min(terrain.dimensions - Vector2i(2, 2)) / CHUNK) * CHUNK
	var step := effective_chunk_step(chunk)
	return {
		"sample": Vector2i(ix, iz),
		"height": terrain.heights[iz * terrain.dimensions.x + ix],
		"step": step,
		"resolution_m": step * int(terrain.SPACING),
	}


func schedule_lod(force := false) -> int:
	if document == null or meshes.is_empty():
		lod_queue.clear()
		lod_pending_count = 0
		_refresh_process()
		return 0
	var terrain := document.package.terrain
	var cam_sample := Vector2(center.x, center.z) / terrain.SPACING - Vector2(terrain.origin)
	var zoomed := _last_lod_distance > 0.0 and absf(log(distance / _last_lod_distance)) >= 0.18
	if not force and _last_lod_cam_sample.is_finite():
		var cam_moved := cam_sample.distance_squared_to(_last_lod_cam_sample) >= float(CHUNK * CHUNK) * 0.0625
		var brush_moved := (brush_focus.x >= 0.0) != (_last_lod_brush.x >= 0.0) or (brush_focus.x >= 0.0 and brush_focus.distance_squared_to(_last_lod_brush) >= float(CHUNK * CHUNK) * 0.0625)
		if not cam_moved and not brush_moved and not zoomed:
			return lod_queue.size()
	_last_lod_cam_sample = cam_sample
	_last_lod_distance = distance
	_last_lod_brush = brush_focus
	lod_revision += 1
	var queued: Array[Vector2i] = []
	for start: Vector2i in meshes:
		var wanted := desired_lod_step(start)
		if int(chunk_steps.get(start, -1)) != wanted:
			queued.append(start)
	# Wire density follows camera distance only in Auto mode (wire_grid_step == 0).
	if zoomed and wire_enabled and wire_grid_step == 0 and queued.is_empty():
		for start: Vector2i in meshes:
			queued.append(start)
	if queued.is_empty():
		lod_queue.clear()
		lod_pending_count = 0
		_refresh_process()
		return 0
	queued.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ca := Vector2(a) + Vector2(CHUNK, CHUNK) * 0.5
		var cb := Vector2(b) + Vector2(CHUNK, CHUNK) * 0.5
		var da := ca.distance_squared_to(cam_sample)
		var db := cb.distance_squared_to(cam_sample)
		if brush_focus.x >= 0.0:
			da = minf(da, ca.distance_squared_to(brush_focus))
			db = minf(db, cb.distance_squared_to(brush_focus))
		return da < db
	)
	lod_queue = queued
	lod_pending_count = lod_queue.size()
	_refresh_process()
	return lod_pending_count


func step_lod_queue(budget: int = LOD_BUDGET_PER_FRAME) -> int:
	if document == null or meshes.is_empty() or lod_queue.is_empty():
		lod_queue.clear()
		lod_pending_count = 0
		lod_rebuilds_last = 0
		_refresh_process()
		return 0
	var limit := budget if budget > 0 else 1000000
	var dirty_neighbors := {}
	var processed := 0
	var cursor := 0
	while cursor < lod_queue.size() and (processed == 0 or dirty_neighbors.size() < limit):
		var start: Vector2i = lod_queue[cursor]
		cursor += 1
		if not meshes.has(start):
			continue
		var old_step := int(chunk_steps.get(start, -1))
		var wanted := desired_lod_step(start)
		if old_step == wanted:
			continue
		chunk_steps[start] = wanted
		dirty_neighbors[start] = true
		var max_step := maxi(old_step if old_step > 0 else wanted, wanted)
		for offset: Vector2i in [Vector2i(-CHUNK, 0), Vector2i(CHUNK, 0), Vector2i(0, -CHUNK), Vector2i(0, CHUNK)]:
			var nb := start + offset
			if meshes.has(nb):
				var nb_step := int(chunk_steps.get(nb, MAX_STEP))
				# Only finer neighbors can have their seam-snapped boundary vertices affected.
				if nb_step < max_step:
					dirty_neighbors[nb] = true
		processed += 1
	if cursor >= lod_queue.size():
		lod_queue.clear()
	else:
		lod_queue = lod_queue.slice(cursor)
	lod_pending_count = lod_queue.size()
	_refresh_process()
	for start: Vector2i in dirty_neighbors:
		build_chunk(start)
	lod_rebuilds_last = dirty_neighbors.size()
	return lod_rebuilds_last


func update_lod(budget: int = LOD_BUDGET_PER_MOVE) -> int:
	if document == null or meshes.is_empty():
		return 0
	schedule_lod(true)
	return step_lod_queue(budget)


func _cached_indices(nx: int, nz: int) -> PackedInt32Array:
	var key := Vector2i(nx, nz)
	if _index_cache.has(key):
		return _index_cache[key]
	var indices := PackedInt32Array()
	indices.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			indices[k] = a
			indices[k + 1] = a + 1
			indices[k + 2] = a + nx
			indices[k + 3] = a + 1
			indices[k + 4] = a + nx + 1
			indices[k + 5] = a + nx
			k += 6
	_index_cache[key] = indices
	return indices


func point_world(point: Vector2) -> Vector3:
	var terrain := document.package.terrain
	var heights := terrain.heights
	var preview_active := not merge_preview.is_empty() and bool(merge_preview.get("active", false))
	if preview_active:
		var preview_heights: Variant = merge_preview.get("heights", null)
		if preview_heights is PackedFloat32Array and (preview_heights as PackedFloat32Array).size() == heights.size():
			heights = preview_heights
	var sample := point.clamp(Vector2.ZERO, Vector2(terrain.dimensions - Vector2i.ONE))
	var lo := Vector2i(sample)
	var hi := (lo + Vector2i.ONE).min(terrain.dimensions - Vector2i.ONE)
	var row := terrain.dimensions.x
	var top := lerpf(heights[lo.y * row + lo.x], heights[lo.y * row + hi.x], sample.x - lo.x)
	var bottom := lerpf(heights[hi.y * row + lo.x], heights[hi.y * row + hi.x], sample.x - lo.x)
	return Vector3((point.x + terrain.origin.x) * terrain.SPACING, lerpf(top, bottom, sample.y - lo.y), (point.y + terrain.origin.y) * terrain.SPACING)


## Composed native path sequences as 3D polylines, independent of the document.
func _apply_preview_paths() -> void:
	merge_path_mesh.mesh = null
	merge_path_mesh.hide()
	if merge_preview.is_empty() or not bool(merge_preview.get("active", false)):
		return
	var preview_paths: Variant = merge_preview.get("paths", null)
	if not preview_paths is Dictionary or (preview_paths as Dictionary).is_empty():
		return
	var mesh := ImmediateMesh.new()
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = palette.get("accentTeal", Color(0.4, 0.8, 0.85))
	for raw_id in (preview_paths as Dictionary).keys():
		var points: Variant = (preview_paths as Dictionary)[raw_id]
		if not (points is Array or points is PackedVector2Array) or points.size() < 2:
			continue
		var world_points := PackedVector3Array()
		for point in points:
			world_points.append(path_point_world(point))
		mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, ink)
		for point in world_points:
			mesh.surface_add_vertex(point)
		mesh.surface_end()
	merge_path_mesh.mesh = mesh
	merge_path_mesh.show()


func build_chunk(start: Vector2i, step_override: int = 0) -> void:
	var terrain := document.package.terrain
	var heights := terrain.heights
	var preview_active := not merge_preview.is_empty() and bool(merge_preview.get("active", false))
	var preview_colors: Variant = null
	var preview_rgb := false
	if preview_active:
		var preview_heights: Variant = merge_preview.get("heights", null)
		if preview_heights is PackedFloat32Array and (preview_heights as PackedFloat32Array).size() == heights.size():
			heights = preview_heights
		preview_colors = merge_preview.get("colors", null)
		preview_rgb = preview_colors is PackedInt32Array and (preview_colors as PackedInt32Array).size() == heights.size()
	var row := terrain.dimensions.x
	var max_coord := terrain.dimensions - Vector2i.ONE
	var max_x := max_coord.x
	var max_z := max_coord.y
	var spacing := terrain.SPACING
	var ox := terrain.origin.x
	var oz := terrain.origin.y
	var end := (start + Vector2i(CHUNK, CHUNK)).min(max_coord)
	var step := step_override if step_override > 0 else desired_lod_step(start)
	chunk_steps[start] = step
	var left_step := effective_chunk_step(start + Vector2i(-CHUNK, 0)) if start.x > 0 else step
	var right_step := effective_chunk_step(start + Vector2i(CHUNK, 0)) if end.x < max_x else step
	var top_step := effective_chunk_step(start + Vector2i(0, -CHUNK)) if start.y > 0 else step
	var bottom_step := effective_chunk_step(start + Vector2i(0, CHUNK)) if end.y < max_z else step
	var nx := ceili(float(end.x - start.x) / step) + 1
	var nz := ceili(float(end.y - start.y) / step) + 1
	var buf_key := Vector2i(nx, nz)
	var points: PackedVector3Array
	var normals: PackedVector3Array
	var colors: PackedColorArray
	if _chunk_buffers.has(buf_key):
		var cached_buf: Array = _chunk_buffers[buf_key]
		points = cached_buf[0]
		normals = cached_buf[1]
		colors = cached_buf[2]
	else:
		points = PackedVector3Array()
		normals = PackedVector3Array()
		colors = PackedColorArray()
		points.resize(nx * nz)
		normals.resize(nx * nz)
		colors.resize(nx * nz)
		_chunk_buffers[buf_key] = [points, normals, colors]
	var amplitude := maxf(0.1, terrain.max_height - terrain.min_height)
	var inv_amplitude := 1.0 / amplitude
	var need_seam := (left_step > step) or (right_step > step) or (top_step > step) or (bottom_step > step)
	var color_preview := graph_preview_layer == Terrain.Layer.COLOR or (graph_preview_layer < 0 and use_vertex_colors) or preview_rgb
	var tile_preview := graph_preview_layer == Terrain.Layer.TILES
	var base_col: Color = palette["surface"]
	var hi_col: Color = palette["textPrimary"]
	var br := base_col.r
	var bg := base_col.g
	var bb := base_col.b
	var dr := hi_col.r - br
	var dg := hi_col.g - bg
	var db := hi_col.b - bb
	var min_h := terrain.min_height
	var last_i := nx - 1
	var last_j := nz - 1
	var two_step_spacing := float(step * 2) * spacing
	for j in nz:
		var z := mini(start.y + j * step, end.y)
		var z_lo := maxi(z - step, 0)
		var z_hi := mini(z + step, max_z)
		var dz_world := float(z_hi - z_lo) * spacing
		var z_world := float(z + oz) * spacing
		var z_row := z * row
		var z_lo_row := z_lo * row
		var z_hi_row := z_hi * row
		var on_z_edge := (j == 0 or j == last_j)
		var z_interior := (z_hi - z_lo == step * 2)
		var row_base := j * nx
		for i in nx:
			var x := mini(start.x + i * step, end.x)
			var x_lo := maxi(x - step, 0)
			var x_hi := mini(x + step, max_x)
			var py := seam_snapped_height(x, z, start, end, step, left_step, right_step, top_step, bottom_step, heights, row) if (need_seam and (on_z_edge or i == 0 or i == last_i)) else heights[z_row + x]
			var index := row_base + i
			points[index] = Vector3(float(x + ox) * spacing, py, z_world)
			var dhy := heights[z_row + x_hi] - heights[z_row + x_lo]
			var dhz := heights[z_hi_row + x] - heights[z_lo_row + x]
			if z_interior and (x_hi - x_lo == step * 2):
				normals[index] = Vector3(-dhy, two_step_spacing, -dhz).normalized()
			else:
				var dx_world := float(x_hi - x_lo) * spacing
				normals[index] = Vector3(-dhy * dz_world, dx_world * dz_world, -dhz * dx_world).normalized()
			if tile_preview:
				var slot := terrain.material_value(Terrain.Layer.TILES, terrain.block_at(Vector2i(x, z))) & 15
				var tt := slot / 15.0
				colors[index] = Color(br + dr * tt, bg + dg * tt, bb + db * tt)
			elif color_preview:
				var colour := terrain.color_at(x, z)
				if preview_colors is PackedInt32Array and (z * row + x) < (preview_colors as PackedInt32Array).size():
					colour = Terrain.word_color(int((preview_colors as PackedInt32Array)[z * row + x]))
				colors[index] = colour
			else:
				var ct := 0.25 + 0.69 * clampf((py - min_h) * inv_amplitude, 0.0, 1.0)
				colors[index] = Color(br + dr * ct, bg + dg * ct, bb + db * ct)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _cached_indices(nx, nz)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, active_terrain_material())
	if not meshes.has(start):
		var instance := MeshInstance3D.new()
		world.add_child(instance)
		meshes[start] = instance
	meshes[start].mesh = mesh
	meshes[start].visible = not wire_enabled or not _chunk_wire_ready(start)
	if wire_enabled:
		_update_chunk_wire(start, step, points, nx, nz)
	total_chunk_rebuilds += 1


func refresh(region: Rect2i) -> void:
	var bounds := Rect2i(Vector2i.ZERO, document.package.terrain.dimensions - Vector2i.ONE)
	var affected := region.grow(MAX_STEP + 1).intersection(bounds)
	if not affected.has_area():
		return
	var start := (affected.position / CHUNK) * CHUNK
	for z in range(start.y, affected.end.y, CHUNK):
		for x in range(start.x, affected.end.x, CHUNK):
			var key := Vector2i(x, z)
			_wire_pitch_by_chunk.erase(key)
			_dirty_chunk_queued.erase(key)
			build_chunk(key)
	_prune_dirty_queue()
	if _region_touches_water(affected):
		_water_outline_dirty = false
		build_water_mesh()
	if not path_overlay.is_empty() or not extra_paths.is_empty():
		show_path(path_overlay)
	_refresh_process()


func update_camera() -> void:
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = center + offset * distance
	camera.look_at(center)
	schedule_lod()
	if wire_enabled and document != null:
		var next_pitch := wire_world_pitch()
		if next_pitch != _last_wire_pitch:
			# Auto density follows the camera. Rebuild through the budgeted queue:
			# a synchronous full-map loop here would freeze the frame on every zoom
			# step, and the solids must cover the chunks whose wire is still stale.
			_last_wire_pitch = next_pitch
			_cancel_wire_build()
			lod_queue.clear()
			lod_pending_count = 0
			for mesh: MeshInstance3D in wire_meshes.values():
				mesh.hide()
			for start: Vector2i in meshes:
				meshes[start].visible = true
			_request_wire_build()


func orbit(relative: Vector2) -> void:
	yaw -= relative.x * 0.01
	pitch = clampf(pitch + relative.y * 0.01, 0.13, 1.54)
	update_camera()


func zoom(factor: float) -> void:
	distance = clampf(distance * factor, 20, 14000)
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		camera.size = clampf(camera.size * factor, 20, 14000)
	update_camera()


func set_view(overhead: bool) -> void:
	if overhead:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = maxf(document.package.terrain.dimensions.x, document.package.terrain.dimensions.y) * 2.2
		pitch = 1.54
		yaw = 0.0
		fly = false
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		pitch = 0.78
		yaw = 0.55
	update_camera()


func set_fly(enabled: bool) -> void:
	fly = enabled
	if fly and camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		set_view(false)


func fly_step(forward: float, side: float, rise: float, delta: float) -> void:
	if not fly or document == null or delta <= 0.0:
		return
	var terrain := document.package.terrain
	var speed := distance * 0.6 * delta
	var heading := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	center += heading * (forward * speed) + right * (side * speed) + Vector3.UP * (rise * speed * 0.5)
	clamp_center_to_map()
	center.y = clampf(center.y, terrain.min_height - 500.0, terrain.max_height + 3000.0)
	update_camera()


## RTS profile: pan on the horizontal plane along the camera yaw, keep the authored
## focus height and stay inside the map. The editor normalizes a diagonal and applies
## the user speed before calling.
func rts_step(forward: float, side: float, delta: float, speed_scale: float = 1.0) -> void:
	if document == null or delta <= 0.0:
		return
	var speed := maxf(1.0, distance) * 0.6 * delta * maxf(0.05, speed_scale)
	var heading := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var move := heading * forward + right * side
	if move.length_squared() > 1.0:
		move = move.normalized()
	center += move * speed
	clamp_center_to_map()
	update_camera()


func clamp_center_to_map() -> void:
	if document == null:
		return
	var terrain := document.package.terrain
	var x0 := float(terrain.origin.x) * terrain.SPACING
	var x1 := float(terrain.origin.x + terrain.dimensions.x) * terrain.SPACING
	var z0 := float(terrain.origin.y) * terrain.SPACING
	var z1 := float(terrain.origin.y + terrain.dimensions.y) * terrain.SPACING
	center.x = clampf(center.x, x0, x1)
	center.z = clampf(center.z, z0, z1)


## Exact camera state for the editor's Back history and profile switches.
func view_snapshot() -> Dictionary:
	return {
		"center": center,
		"yaw": yaw,
		"pitch": pitch,
		"distance": distance,
		"projection": camera.projection,
		"camera_size": camera.size,
		"fly": fly,
	}


func apply_view_snapshot(snapshot: Dictionary) -> void:
	center = snapshot.get("center", center)
	yaw = float(snapshot.get("yaw", yaw))
	pitch = float(snapshot.get("pitch", pitch))
	distance = float(snapshot.get("distance", distance))
	fly = bool(snapshot.get("fly", fly))
	camera.projection = int(snapshot.get("projection", camera.projection))
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		camera.size = float(snapshot.get("camera_size", camera.size))
	update_camera()


## Insert/Reset: canonical orthographic top view centred on the map, independent of
## the previous orbit pose. It is a camera action only; it never touches the document.
func reset_top_view() -> void:
	if document == null:
		return
	var terrain := document.package.terrain
	center = Vector3(
		(float(terrain.origin.x) + float(terrain.dimensions.x) * 0.5) * terrain.SPACING,
		(terrain.min_height + terrain.max_height) * 0.5,
		(float(terrain.origin.y) + float(terrain.dimensions.y) * 0.5) * terrain.SPACING)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(terrain.dimensions.x, terrain.dimensions.y) * 2.2
	pitch = 1.54
	yaw = 0.0
	fly = false
	update_camera()


func set_wireframe(enabled: bool) -> void:
	if wire_enabled == enabled:
		return
	wire_enabled = enabled
	wire_material.albedo_color = palette.get("borderHighlight", Color.WHITE)
	if enabled:
		# Wire is generated from the same chunk/LOD grid as the solid surface. The
		# build is budgeted per frame; chunks without wire yet keep their solid
		# surface visible so the editor never shows a wrong-density or missing map.
		for start: Vector2i in meshes:
			meshes[start].visible = true
		for mesh: MeshInstance3D in wire_meshes.values():
			mesh.hide()
		_request_wire_build()
	else:
		_cancel_wire_build()
		for mesh: MeshInstance3D in wire_meshes.values():
			mesh.hide()
		for start: Vector2i in meshes:
			meshes[start].visible = true
		_refresh_process()


## Terrain samples per screen pixel at the focus plane; the wire uses it to keep its
## lines readable instead of collapsing into a solid sheet or a pixel-noise field.
func samples_per_pixel() -> float:
	if document == null or viewport.size.y <= 0.0:
		return 1.0
	var world_span := 0.0
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		world_span = camera.size
	else:
		world_span = 2.0 * distance * tan(deg_to_rad(camera.fov) * 0.5)
	if not is_finite(world_span) or world_span <= 0.0:
		return 1.0
	return (world_span / maxf(0.01, document.package.terrain.SPACING)) / float(viewport.size.y)


func set_wire_grid_step(step: int) -> void:
	var valid := step if step in [0, 1, 2, 4, 8, 16, 32] else 4
	if wire_grid_step == valid:
		return
	wire_grid_step = valid
	_last_wire_pitch = -1
	if wire_enabled and document != null:
		# A pitch change invalidates every cached mesh. Never leave the previous
		# density on screen while the new one is built: hide the old wire, show the
		# solid surface, then rebuild progressively at exactly the requested pitch.
		_cancel_wire_build()
		for mesh: MeshInstance3D in wire_meshes.values():
			mesh.hide()
		for start: Vector2i in meshes:
			meshes[start].visible = true
		_request_wire_build()


func wire_world_pitch() -> int:
	if wire_grid_step > 0:
		return wire_grid_step
	var per_pixel := samples_per_pixel()
	if not is_finite(per_pixel) or per_pixel <= 0.0:
		return MAX_STEP
	var target_samples := 4.0 * per_pixel
	# Align to MAX_STEP whenever zoomed out past close-up detail so LOD 1, 2 and 4
	# chunks share one uniform world-grid spacing with zero dense center patch.
	if target_samples >= 1.5:
		return clampi(int(ceil(target_samples / float(MAX_STEP))) * MAX_STEP, MAX_STEP, 64)
	if target_samples >= 0.75:
		return 2
	return 1


func wire_decimation(step: int) -> int:
	if step <= 0:
		return 1
	return clampi(maxi(1, wire_world_pitch() / step), 1, 64)


func _update_chunk_wire(start: Vector2i, step: int, points: PackedVector3Array, nx: int, nz: int) -> void:
	var instance: MeshInstance3D = wire_meshes.get(start)
	if instance == null:
		instance = MeshInstance3D.new()
		world.add_child(instance)
		wire_meshes[start] = instance
	if wire_grid_step > 0:
		_update_chunk_wire_static(start, instance)
		return
	_wire_pitch_by_chunk.erase(start)
	if nx < 2 or nz < 2:
		instance.hide()
		return
	var target_pitch := wire_world_pitch()
	_last_wire_pitch = target_pitch
	var wire_points := points
	var wnx := nx
	var wnz := nz
	var stride := wire_decimation(step)
	var rows: Array[int] = []
	var r := 0
	while r < wnz - 1:
		rows.append(r)
		r = mini(r + stride, wnz - 1)
	rows.append(wnz - 1)
	var columns: Array[int] = []
	var c := 0
	while c < wnx - 1:
		columns.append(c)
		c = mini(c + stride, wnx - 1)
	columns.append(wnx - 1)
	instance.mesh = _grid_line_mesh(wire_points, wnx, wnz, rows, columns)
	instance.show()


## Static contract: the requested pitch is generated from the terrain heights on every
## chunk, independent of camera distance and geometry LOD. The mesh is cached per chunk
## for the active pitch, so orbit/pan/zoom and LOD rebuilds never touch unchanged wire.
func _update_chunk_wire_static(start: Vector2i, instance: MeshInstance3D) -> void:
	var pitch := wire_grid_step
	_last_wire_pitch = pitch
	if int(_wire_pitch_by_chunk.get(start, -1)) == pitch and instance.mesh != null:
		instance.show()
		return
	var terrain: Terrain = document.package.terrain if document != null and document.package != null else null
	if terrain == null:
		instance.hide()
		return
	var max_coord := terrain.dimensions - Vector2i.ONE
	var end := (start + Vector2i(CHUNK, CHUNK)).min(max_coord)
	if end.x <= start.x or end.y <= start.y:
		instance.hide()
		return
	var wnx := ceili(float(end.x - start.x) / pitch) + 1
	var wnz := ceili(float(end.y - start.y) / pitch) + 1
	var wire_points := PackedVector3Array()
	wire_points.resize(wnx * wnz)
	var heights := terrain.heights
	var row := terrain.dimensions.x
	var spacing := terrain.SPACING
	var ox := terrain.origin.x
	var oz := terrain.origin.y
	for j in wnz:
		var z := mini(start.y + j * pitch, end.y)
		var z_row := z * row
		var zw := float(z + oz) * spacing
		for i in wnx:
			var x := mini(start.x + i * pitch, end.x)
			wire_points[j * wnx + i] = Vector3(float(x + ox) * spacing, heights[z_row + x] + 0.04, zw)
	instance.mesh = _grid_line_mesh(wire_points, wnx, wnz)
	_wire_pitch_by_chunk[start] = pitch
	instance.show()


## Rebuilds only one chunk's wire (no solid geometry work) when a static pitch is active.
func _build_wire_only(start: Vector2i) -> void:
	if wire_grid_step <= 0:
		build_chunk(start)
		return
	var instance: MeshInstance3D = wire_meshes.get(start)
	if instance == null:
		instance = MeshInstance3D.new()
		world.add_child(instance)
		wire_meshes[start] = instance
	_update_chunk_wire_static(start, instance)


func _grid_line_mesh(wire_points: PackedVector3Array, wnx: int, wnz: int,
		rows: Array = [], columns: Array = []) -> ArrayMesh:
	if rows.is_empty():
		for r in wnz:
			rows.append(r)
	if columns.is_empty():
		for c in wnx:
			columns.append(c)
	var lines := PackedInt32Array()
	# Horizontal grid lines hug each vertex along the row so the grid stays clean,
	# uniform across LOD boundaries and follows terrain hills.
	for row_j: int in rows:
		var row := row_j * wnx
		for i in range(wnx - 1):
			lines.append(row + i)
			lines.append(row + i + 1)
	# Vertical grid lines hug each vertex along the column.
	for col_i: int in columns:
		for j in range(wnz - 1):
			lines.append(j * wnx + col_i)
			lines.append((j + 1) * wnx + col_i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = wire_points
	arrays[Mesh.ARRAY_INDEX] = lines
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	mesh.surface_set_material(0, wire_material)
	return mesh


func show_vertex_colors(enabled: bool) -> void:
	use_vertex_colors = enabled
	_request_surface_rebuild()


func show_graph_channel(layer: int) -> void:
	if graph_preview_layer == layer:
		return
	graph_preview_layer = layer
	_request_surface_rebuild()


func active_terrain_material() -> Material:
	return tile_material if textures_visible and graph_preview_layer < 0 else terrain_material


func show_textures(enabled: bool) -> void:
	textures_visible = enabled and tile_material != null
	for instance: MeshInstance3D in meshes.values():
		instance.mesh.surface_set_material(0, active_terrain_material())


func show_object_anchors(points: PackedVector3Array) -> void:
	if points.is_empty():
		object_anchors.mesh = null
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_POINTS, anchor_material)
	for point in points:
		mesh.surface_add_vertex(point)
	mesh.surface_end()
	object_anchors.mesh = mesh


## Renders a crisp golden 3D silhouette outline (inverted-hull material_overlay on
## loaded meshes) plus a 3D wireframe bounding box and forward heading arrow on every
## selected object so selection is unmistakable at any camera angle.
func set_object_selection_outline(views: Array[int], drag_delta: Vector3 = Vector3.ZERO) -> void:
	var hi: Color = palette.get("borderHighlight", Color("#F0D060"))
	object_models.set_selected_indices(views, hi)
	_selection_outline_mesh.clear_surfaces()
	if document == null or views.is_empty():
		object_selection_outline.hide()
		return
	_selection_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_selection_outline_material.disable_fog = true
	_selection_outline_material.no_depth_test = true
	_selection_outline_material.render_priority = 12
	_selection_outline_material.albedo_color = hi
	_selection_outline_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _selection_outline_material)
	var drew := false
	for v: int in views:
		if not document.valid_view_object(v):
			continue
		var xf := document.object_transform(v)
		xf.origin += drag_delta
		var box_xf := xf
		var lo := Vector3(-2.0, 0.0, -2.0)
		var hi_v := Vector3(2.0, 4.0, 2.0)
		var inst: MeshInstance3D = object_models.instances.get(v)
		if inst != null and is_instance_valid(inst) and inst.is_visible_in_tree():
			var aabb := inst.get_aabb().grow(0.18)
			if aabb.size.length_squared() > 0.01:
				box_xf = inst.transform
				lo = aabb.position
				hi_v = aabb.end
		var corners: Array[Vector3] = [
			box_xf * Vector3(lo.x, lo.y, lo.z),
			box_xf * Vector3(hi_v.x, lo.y, lo.z),
			box_xf * Vector3(hi_v.x, lo.y, hi_v.z),
			box_xf * Vector3(lo.x, lo.y, hi_v.z),
			box_xf * Vector3(lo.x, hi_v.y, lo.z),
			box_xf * Vector3(hi_v.x, hi_v.y, lo.z),
			box_xf * Vector3(hi_v.x, hi_v.y, hi_v.z),
			box_xf * Vector3(lo.x, hi_v.y, hi_v.z),
		]
		for edge in [
			[0, 1], [1, 2], [2, 3], [3, 0],
			[4, 5], [5, 6], [6, 7], [7, 4],
			[0, 4], [1, 5], [2, 6], [3, 7],
		]:
			_selection_outline_mesh.surface_add_vertex(corners[edge[0]])
			_selection_outline_mesh.surface_add_vertex(corners[edge[1]])
		# Forward heading arrow (+Z in object basis) so Ctrl+drag rotation is immediately readable
		var base_c := (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25 + Vector3.UP * 0.35
		var fwd := xf.basis.z
		fwd.y = 0.0
		if fwd.length_squared() < 0.0001:
			fwd = Vector3.BACK
		fwd = fwd.normalized()
		var right_v := Vector3(-fwd.z, 0.0, fwd.x)
		var arrow_len := maxf(4.0, (hi_v - lo).length() * 0.65)
		var tip := base_c + fwd * arrow_len
		_selection_outline_mesh.surface_add_vertex(base_c)
		_selection_outline_mesh.surface_add_vertex(tip)
		_selection_outline_mesh.surface_add_vertex(tip)
		_selection_outline_mesh.surface_add_vertex(tip - fwd * 1.1 + right_v * 0.7)
		_selection_outline_mesh.surface_add_vertex(tip)
		_selection_outline_mesh.surface_add_vertex(tip - fwd * 1.1 - right_v * 0.7)
		drew = true
	_selection_outline_mesh.surface_end()
	object_selection_outline.mesh = _selection_outline_mesh
	object_selection_outline.visible = drew


func _preview_slot_color(terrain, block: int, word: int) -> Color:
	var native: Color = terrain.slot_color(block)
	var composed := Color8(word & 15, (word >> 4) & 15, (word >> 8) & 15, (word >> 12) & 15)
	# The native drawn-layer word marks unused lanes as 255; keep that mask so
	# a composed nibble never invents a lane the map does not draw.
	if native.g8 == 255: composed.g8 = 255
	if native.b8 == 255: composed.b8 = 255
	if native.a8 == 255: composed.a8 = 255
	return composed


func refresh_material(region: Rect2i, layer: int) -> void:
	if layer == graph_preview_layer or (layer == Terrain.Layer.COLOR and use_vertex_colors):
		refresh(region)
	if tile_material == null or tile_maps.is_empty():
		return
	var terrain := document.package.terrain
	var preview_active := not merge_preview.is_empty() and bool(merge_preview.get("active", false))
	if layer == Terrain.Layer.TILES:
		var slots: Image = tile_maps["slots"]
		var preview_tiles: Variant = merge_preview.get("tiles", null) if preview_active else null
		var start := region.position / Terrain.BLOCK
		var last := (region.end - Vector2i.ONE) / Terrain.BLOCK
		for y in range(start.y, last.y + 1):
			for x in range(start.x, last.x + 1):
				var block := y * slots.get_width() + x
				var color: Color
				if preview_tiles is Array and block < (preview_tiles as Array).size():
					color = _preview_slot_color(terrain, block, int((preview_tiles as Array)[block]))
				else:
					color = terrain.slot_color(block)
				slots.set_pixel(x, y, color)
		var texture: ImageTexture = tile_material.get_shader_parameter("tile_slots")
		texture.update(slots)
	elif layer >= 2 and layer <= 4:
		var weights: Image = tile_maps["weights"]
		var channel := layer - 2
		var lane := layer - 2
		var preview_weights: Variant = merge_preview.get("weights", null) if preview_active else null
		var preview_lane := PackedByteArray()
		var use_preview := false
		if preview_weights is Array and lane < (preview_weights as Array).size():
			var candidate: Variant = (preview_weights as Array)[lane]
			if candidate is PackedByteArray:
				preview_lane = candidate
				use_preview = true
		for y in range(region.position.y, region.end.y):
			for x in range(region.position.x, region.end.x):
				var index := y * terrain.dimensions.x + x
				var value := float(terrain.material_value(layer, index))
				if use_preview and index < preview_lane.size():
					value = float(preview_lane[index])
				var pixel := weights.get_pixel(x, y)
				pixel[channel] = value / 255.0
				weights.set_pixel(x, y, pixel)
		var weight_texture: ImageTexture = tile_material.get_shader_parameter("weights")
		weight_texture.update(weights)
	else:
		var colors: Image = tile_maps["colors"]
		var preview_colors: Variant = merge_preview.get("colors", null) if preview_active else null
		for y in range(region.position.y, region.end.y):
			for x in range(region.position.x, region.end.x):
				var index := y * terrain.dimensions.x + x
				if preview_colors is PackedInt32Array and index < (preview_colors as PackedInt32Array).size():
					colors.set_pixel(x, y, Terrain.word_color(int((preview_colors as PackedInt32Array)[index])))
				else:
					colors.set_pixel(x, y, terrain.color_at(x, y))
		var texture: ImageTexture = tile_material.get_shader_parameter("tints")
		texture.update(colors)


func show_water(enabled: bool) -> void:
	water_mesh.visible = enabled
	water_outline_mesh.visible = enabled and water_show_outline
	if not enabled:
		return
	if document == null or document.package == null or document.package.water == null:
		water_mesh.mesh = null
		water_outline_mesh.mesh = null
		water_mesh_bounds = AABB()
		return
	if water_mesh.mesh:
		return
	if document.water_layers_effective().is_empty():
		return
	build_water_mesh()


func rebuild_water() -> void:
	water_mesh.mesh = null
	water_outline_mesh.mesh = null
	if water_mesh.visible:
		build_water_mesh()


func apply_water_appearance(settings: Dictionary) -> void:
	var material := _ensure_water_material()
	if settings.has("shallow"):
		material.set_shader_parameter("shallow_color", settings["shallow"])
	if settings.has("deep"):
		material.set_shader_parameter("deep_color", settings["deep"])
	if settings.has("uv_scale"):
		material.set_shader_parameter("uv_scale", float(settings["uv_scale"]))
	if settings.has("opacity"):
		material.set_shader_parameter("opacity_mul", float(settings["opacity"]))
	if settings.has("wave_speed"):
		material.set_shader_parameter("wave_speed", float(settings["wave_speed"]))
	var tex: Variant = settings.get("texture", null)
	if tex is Texture2D:
		material.set_shader_parameter("surface_tex", tex)
		material.set_shader_parameter("use_texture", true)
	else:
		material.set_shader_parameter("use_texture", false)
	water_show_outline = bool(settings.get("show_outline", true))
	water_outline_mesh.visible = water_mesh.visible and water_show_outline
	if settings.has("shallow"):
		var s: Color = settings["shallow"]
		water_outline_material.albedo_color = Color(clampf(s.r + 0.2, 0.0, 1.0), clampf(s.g + 0.2, 0.0, 1.0), clampf(s.b + 0.2, 0.0, 1.0), 1.0)


func build_water_mesh() -> void:
	var water := document.package.water
	var effective := document.water_layers_effective() if water != null else []
	if not water or effective.is_empty():
		water_mesh_bounds = AABB()
		water_mesh.mesh = null
		water_outline_mesh.mesh = null
		return
	var material := _ensure_water_material()
	var terrain := document.package.terrain
	var size := terrain.BLOCK * terrain.SPACING
	var base := Vector2(terrain.origin) * terrain.SPACING
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	mesh.surface_set_normal(Vector3.UP)
	var outline := ImmediateMesh.new()
	outline.surface_begin(Mesh.PRIMITIVE_LINES, water_outline_material)
	var bounds := AABB()
	var first_point := true
	var row := terrain.dimensions.x
	for layer: Dictionary in effective:
		var layer_h := float(layer["height"])
		for tile: Vector2 in layer["tiles"]:
			var origin := base + tile * size
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				var point := origin + corner * size
				var world_pt := Vector3(point.x, layer_h, point.y)
				mesh.surface_add_vertex(world_pt)
				if first_point:
					bounds = AABB(world_pt, Vector3.ZERO)
					first_point = false
				else:
					bounds = bounds.expand(world_pt)
			# Draw a raised coverage outline above terrain so painted water blocks stay
			# visible even when their WAT elevation sits below high terrain.
			var sx := clampi(int(tile.x) * terrain.BLOCK + terrain.BLOCK / 2, 0, terrain.dimensions.x - 1)
			var sz := clampi(int(tile.y) * terrain.BLOCK + terrain.BLOCK / 2, 0, terrain.dimensions.y - 1)
			var guide_y := maxf(layer_h + 0.2, terrain.heights[sz * row + sx] + 0.65)
			var c0 := Vector3(origin.x, guide_y, origin.y)
			var c1 := Vector3(origin.x + size, guide_y, origin.y)
			var c2 := Vector3(origin.x + size, guide_y, origin.y + size)
			var c3 := Vector3(origin.x, guide_y, origin.y + size)
			for seg: Vector3 in [c0, c1, c1, c2, c2, c3, c3, c0]:
				outline.surface_add_vertex(seg)
	mesh.surface_end()
	outline.surface_end()
	water_mesh_bounds = bounds
	water_mesh.mesh = mesh
	water_outline_mesh.mesh = outline
	water_outline_mesh.visible = water_mesh.visible and water_show_outline


func _ensure_water_material() -> ShaderMaterial:
	if water_material == null:
		var shader := Shader.new()
		shader.code = WATER_SHADER
		water_material = ShaderMaterial.new()
		water_material.shader = shader
		water_material.set_shader_parameter("shallow_color", Color(palette.get("accentTeal", Color(0.32, 0.62, 0.66)), 0.78))
		water_material.set_shader_parameter("deep_color", Color(0.05, 0.18, 0.24, 0.90))
	return water_material


func pan(relative: Vector2) -> void:
	var scale_factor := distance / maxf(size.y, 1.0)
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var backwards := Vector3(sin(yaw), 0, cos(yaw))
	center += (-right * relative.x - backwards * relative.y) * scale_factor
	update_camera()


func sample_at(pixel: Vector2) -> Vector2:
	if document == null or not Rect2(Vector2.ZERO, size).has_point(pixel):
		return Vector2(-1, -1)
	var terrain := document.package.terrain
	var first := Vector2(terrain.origin) * terrain.SPACING
	var last := Vector2(terrain.origin + terrain.dimensions - Vector2i.ONE) * terrain.SPACING
	var from := camera.project_ray_origin(pixel)
	var ray := camera.project_ray_normal(pixel)
	var near := 0.0
	var far := camera.far
	for axis in [0, 2]:
		var ix: int = 0 if axis == 0 else 1
		if absf(ray[axis]) < 0.000001:
			if from[axis] < first[ix] or from[axis] > last[ix]:
				return Vector2(-1, -1)
			continue
		var a: float = (first[ix] - from[axis]) / ray[axis]
		var b: float = (last[ix] - from[axis]) / ray[axis]
		near = maxf(near, minf(a, b))
		far = minf(far, maxf(a, b))
	if near > far:
		return Vector2(-1, -1)
	var length := terrain.SPACING * 0.75 / maxf(0.01, Vector2(ray.x, ray.z).length())
	var t := near
	var previous := near
	while true:
		var p := from + ray * t
		var sample := Vector2(p.x, p.z) / terrain.SPACING - Vector2(terrain.origin)
		if p.y <= point_world(sample).y:
			var lower := previous
			var upper := t
			for iteration in 9:
				var mid := (lower + upper) * 0.5
				var hit := from + ray * mid
				var grid := Vector2(hit.x, hit.z) / terrain.SPACING - Vector2(terrain.origin)
				if hit.y > point_world(grid).y:
					lower = mid
				else:
					upper = mid
			p = from + ray * upper
			return (Vector2(p.x, p.z) / terrain.SPACING - Vector2(terrain.origin)).clamp(Vector2.ZERO, Vector2(terrain.dimensions - Vector2i.ONE))
		if t >= far:
			break
		previous = t
		t = minf(far, t + length)
	return Vector2(-1, -1)


func show_cursor(point: Vector2) -> void:
	# Passive pointer hover must NOT churn terrain LOD chunk rebuilds (which caused
	# 100-345 ms frame stalls on pointer sweep). LOD stays camera-centered during hover;
	# active brush strokes still refine modified regions immediately via refresh(region).
	marker.visible = point.x >= 0.0
	if not marker.visible:
		_last_cursor_point = Vector2(-999999.0, -999999.0)
		return
	if _last_cursor_point.distance_squared_to(point) < 0.0001 and is_equal_approx(_last_cursor_radius, radius_m) and _last_cursor_square == square_brush:
		return
	_last_cursor_point = point
	_last_cursor_radius = radius_m
	_last_cursor_square = square_brush
	_cursor_material.albedo_color = palette["borderHighlight"]
	_cursor_mesh.clear_surfaces()
	_cursor_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, _cursor_material)
	var r_samples := radius_m / document.package.terrain.SPACING
	for i in 49:
		var ang := TAU * i / 48.0
		var offset := Vector2.from_angle(ang) * r_samples
		if square_brush:
			offset /= maxf(absf(cos(ang)), absf(sin(ang)))
		var p := point_world(point + offset)
		p.y += 1.5
		_cursor_mesh.surface_add_vertex(p)
	_cursor_mesh.surface_end()
	marker.mesh = _cursor_mesh


func set_mask_selection(rect: Rect2i) -> void:
	mask_selection = rect
	_mask_selection_mesh.clear_surfaces()
	mask_selection_marker.hide()
	if document == null or not rect.has_area():
		return
	var low := Vector2(rect.position)
	var high := Vector2(rect.end) - Vector2.ONE
	var corners := [Vector2(low.x, low.y), Vector2(high.x, low.y),
		Vector2(high.x, high.y), Vector2(low.x, high.y), Vector2(low.x, low.y)]
	_mask_selection_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, _mask_selection_material)
	for corner in corners:
		var world_point := point_world(corner)
		world_point.y += 2.0
		_mask_selection_mesh.surface_add_vertex(world_point)
	_mask_selection_mesh.surface_end()
	mask_selection_marker.mesh = _mask_selection_mesh
	mask_selection_marker.show()


func show_path(path: Dictionary) -> void:
	path_overlay = path
	path_mesh.visible = not path.is_empty() or not extra_paths.is_empty()
	if not path_mesh.visible:
		return
	var mesh := ImmediateMesh.new()
	var sec_ink := StandardMaterial3D.new()
	sec_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sec_ink.albedo_color = palette["accentTeal"]
	for secondary: Dictionary in extra_paths:
		var spts := PackedVector3Array()
		for pt: Vector2 in secondary["points"]:
			spts.append(path_point_world(pt))
		if spts.size() > 1:
			mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, sec_ink)
			for pt in spts:
				mesh.surface_add_vertex(pt)
			if int(secondary["type"]) == 2:
				mesh.surface_add_vertex(spts[0])
			mesh.surface_end()
	if not path.is_empty():
		var points := PackedVector3Array()
		for point: Vector2 in path["points"]:
			points.append(path_point_world(point))
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.albedo_color = palette["borderHighlight"]
		if points.size() > 1:
			mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, ink)
			for point in points:
				mesh.surface_add_vertex(point)
			if path["type"] == 2:
				mesh.surface_add_vertex(points[0])
			mesh.surface_end()
		mesh.surface_begin(Mesh.PRIMITIVE_LINES, ink)
		for i in points.size():
			var point := points[i]
			for axis in [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP]:
				var radius := 14.0 if i == selected_path_point else 8.0
				mesh.surface_add_vertex(point - axis * radius)
				mesh.surface_add_vertex(point + axis * radius)
		mesh.surface_end()
	path_mesh.mesh = mesh


func path_point_world(point: Vector2) -> Vector3:
	var terrain := document.package.terrain
	return point_world(point / terrain.SPACING - Vector2(terrain.origin)) + Vector3.UP * 4


func path_point_pixel(point: Vector2) -> Vector2:
	var world_point := path_point_world(point)
	return Vector2(-INF, -INF) if camera.is_position_behind(world_point) else camera.unproject_position(world_point)
