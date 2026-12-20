extends Node
## Bounded offscreen 3D thumbnail renderer & LRU cache for the Object Browser Tiles mode (R05).
##
## Renders real native BZCC meshes via NativeAssets + NativeModels into a single reusable
## offscreen SubViewport, budgeted to at most 1–2 renders per frame so 1000+ asset catalogs
## never stall scrolling or page changes. Supports explicit fallback preview badges when
## a mesh is missing, packed-unverified, or running without a GPU renderer.

const NativeAssets := preload("res://formats/native_assets.gd")
const NativeModels := preload("res://render/native_models.gd")
const AssetIndex := preload("res://core/asset_index.gd")

signal thumbnail_ready(cache_key: String, texture: Texture2D, state: String)

const THUMB_SIZE := 72
const MAX_MEMORY_ENTRIES := 256
const CACHE_SCHEMA_VER := "v1"
const STATE_RENDERED := "RENDERED"
const STATE_CACHED_DISK := "CACHED_DISK"
const STATE_NO_MESH := "NO_MESH"
const STATE_DECODE_FAILED := "DECODE_FAILED"
const STATE_PREVIEW_FAILED := "PREVIEW_FAILED"
const STATE_NO_ADAPTER := "NO_ADAPTER"
const STATE_HEADLESS_FALLBACK := "HEADLESS_FALLBACK"
const STATE_PENDING := "PENDING"

var disk_cache_dir := "user://thumb_cache"
var disk_cache_enabled := true
var max_per_frame := 1

var _viewport: SubViewport
var _world: Node3D
var _camera: Camera3D
var _key_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _pivot: Node3D
var _model_holder: MeshInstance3D
var _models_decoder := NativeModels.new()
var _assets_helper := NativeAssets.new()

var _mem_cache: Dictionary = {} # cache_key -> {"tex": Texture2D, "state": String}
var _lru_order: Array[String] = []
var _fallback_cache: Dictionary = {} # fallback_tag -> Texture2D
var _queue: Array[Dictionary] = []
var _queued_keys: Dictionary = {}
var _active_job: Dictionary = {}
var _wait_frames := 0
var _generation := 0
var _indexed_env_key := ""

var stats_rendered := 0
var stats_disk_hits := 0
var stats_mem_hits := 0
var stats_fallbacks := 0


func _ready() -> void:
	_setup_stage()
	set_process(false)


func _setup_stage() -> void:
	if _viewport != null:
		return
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(THUMB_SIZE, THUMB_SIZE)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	_world = Node3D.new()
	_viewport.add_child(_world)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.11, 0.11, 0.09, 1.0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.72, 0.62, 1.0)
	env.environment.ambient_light_energy = 0.65
	_world.add_child(env)

	_key_light = DirectionalLight3D.new()
	_key_light.rotation_degrees = Vector3(-40.0, -35.0, 0.0)
	_key_light.light_energy = 1.15
	_world.add_child(_key_light)

	_fill_light = DirectionalLight3D.new()
	_fill_light.rotation_degrees = Vector3(-20.0, 145.0, 0.0)
	_fill_light.light_energy = 0.45
	_fill_light.light_color = Color(0.72, 0.85, 0.92)
	_world.add_child(_fill_light)

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.near = 0.05
	_camera.far = 2000.0
	_camera.current = true
	_world.add_child(_camera)

	_pivot = Node3D.new()
	_world.add_child(_pivot)
	_model_holder = MeshInstance3D.new()
	_pivot.add_child(_model_holder)


static func make_cache_key(odf: String, mod_profile: String, stamp: String) -> String:
	return "%s|%s|%s|%s" % [odf.strip_edges().to_lower(), mod_profile.strip_edges().to_lower(), stamp.left(16), CACHE_SCHEMA_VER]


static func _disk_file_for_key(cache_dir: String, cache_key: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(cache_key.to_utf8_buffer())
	return cache_dir.path_join(ctx.finish().hex_encode().left(24) + ".png")


func cancel_pending() -> void:
	_generation += 1
	_queue.clear()
	_queued_keys.clear()
	_active_job.clear()
	_wait_frames = 0
	if _model_holder != null:
		_model_holder.mesh = null
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)


func clear_memory_cache() -> void:
	cancel_pending()
	_mem_cache.clear()
	_lru_order.clear()
	_indexed_env_key = ""


func get_cached(cache_key: String) -> Dictionary:
	if _mem_cache.has(cache_key):
		_touch_lru(cache_key)
		stats_mem_hits += 1
		return _mem_cache[cache_key]
	if disk_cache_enabled and not disk_cache_dir.is_empty():
		var png_path := _disk_file_for_key(disk_cache_dir, cache_key)
		if FileAccess.file_exists(png_path):
			var img := NativeAssets.read_image("", png_path)
			if img != null and not img.is_empty() and img.get_width() == THUMB_SIZE and img.get_height() == THUMB_SIZE:
				var tex := ImageTexture.create_from_image(img)
				var rec := {"tex": tex, "state": STATE_CACHED_DISK}
				_store_mem(cache_key, rec)
				stats_disk_hits += 1
				return rec
	return {}


## Enqueues a lazy thumbnail job for one visible tile. Returns immediately with either a
## cached Texture2D or a clean category placeholder while the real mesh renders on budget.
func request_thumbnail(spec: Dictionary) -> Dictionary:
	var cache_key := String(spec.get("cache_key", ""))
	if cache_key.is_empty():
		return {"tex": fallback_icon("Prop", STATE_NO_MESH), "state": STATE_NO_MESH}
	var hit := get_cached(cache_key)
	if not hit.is_empty():
		return hit
	if not _queued_keys.has(cache_key):
		var job := spec.duplicate(true)
		job["generation"] = _generation
		_queue.append(job)
		_queued_keys[cache_key] = true
		set_process(true)
	return {"tex": fallback_icon(String(spec.get("category", "Prop")), STATE_PENDING), "state": STATE_PENDING}


func pending_count() -> int:
	return _queue.size() + (1 if not _active_job.is_empty() else 0)


func memory_count() -> int:
	return _mem_cache.size()


func _process(_delta: float) -> void:
	if _viewport == null:
		_setup_stage()
	if not _active_job.is_empty():
		if int(_active_job.get("generation", -1)) != _generation:
			_active_job.clear()
			_wait_frames = 0
			return
		_wait_frames -= 1
		if _wait_frames > 0:
			return
		_finish_active_job()
		if _queue.is_empty():
			set_process(false)
		return
	if _queue.is_empty():
		set_process(false)
		return
	var processed := 0
	while processed < maxi(1, max_per_frame) and not _queue.is_empty():
		var job: Dictionary = _queue.pop_front()
		var cache_key := String(job.get("cache_key", ""))
		_queued_keys.erase(cache_key)
		if int(job.get("generation", -1)) != _generation:
			continue
		if _mem_cache.has(cache_key):
			var rec: Dictionary = _mem_cache[cache_key]
			thumbnail_ready.emit(cache_key, rec["tex"], String(rec["state"]))
			continue
		if _start_job(job):
			# GPU viewport needs 2 frames to render & flush
			return
		processed += 1
	if _queue.is_empty() and _active_job.is_empty():
		set_process(false)


## Processes one queued thumbnail synchronously (used by tests or immediate capture).
func process_one_sync() -> bool:
	if _queue.is_empty():
		return false
	var job: Dictionary = _queue.pop_front()
	var cache_key := String(job.get("cache_key", ""))
	_queued_keys.erase(cache_key)
	var started := _start_job(job)
	if started:
		_finish_active_job()
	return true


func _ensure_assets_indexed(game_dir: String, map_folder: String, extra_roots: Array, mod_profile: String) -> void:
	var key := "%s|%s|%s|%d" % [game_dir.to_lower(), map_folder.to_lower(), mod_profile.to_lower(), extra_roots.size()]
	if key == _indexed_env_key and not _assets_helper.index.is_empty():
		return
	_indexed_env_key = key
	_assets_helper.index_game(game_dir, map_folder, extra_roots, mod_profile)


func _start_job(job: Dictionary) -> bool:
	var cache_key := String(job.get("cache_key", ""))
	var category := String(job.get("category", "Prop"))
	var adapter := String(job.get("adapter", ""))
	var game_dir := String(job.get("game_dir", ""))
	var map_folder := String(job.get("map_folder", ""))
	var mod_profile := String(job.get("mod_profile", "stock"))
	var extra_roots: Array = job.get("extra_roots", [])
	var odf := String(job.get("odf", ""))

	if adapter.is_empty() or not FileAccess.file_exists(adapter):
		_commit_fallback(cache_key, category, STATE_NO_ADAPTER)
		return false

	_ensure_assets_indexed(game_dir, map_folder, extra_roots, mod_profile)
	var odf_key := _assets_helper.normalize(odf, "odf")
	var def := _assets_helper.find_definition(odf_key)
	var mesh_path := String(def.get("mesh", ""))
	if mesh_path.is_empty():
		_commit_fallback(cache_key, category, STATE_NO_MESH)
		return false

	# Under headless dummy display driver, SubViewport textures cannot read back GPU pixels,
	# so decode the mesh cleanly and synthesize an honest wireframe-card thumbnail from its
	# real 3D geometry bounds (zero black boxes, deterministic CPU projection!).
	var mesh_bytes := _assets_helper.convert_mesh(adapter, mesh_path)
	if mesh_bytes.is_empty():
		_commit_fallback(cache_key, category, STATE_NO_MESH)
		return false
	_models_decoder.adapter = adapter
	_models_decoder.materials.clear()
	var mesh := _models_decoder.read_mesh(mesh_bytes, _assets_helper.index)
	if mesh == null or mesh.get_surface_count() == 0:
		_commit_fallback(cache_key, category, STATE_DECODE_FAILED)
		return false

	if DisplayServer.get_name() == "headless":
		var img := _render_cpu_projection(mesh, category)
		var tex := ImageTexture.create_from_image(img)
		var rec := {"tex": tex, "state": STATE_HEADLESS_FALLBACK}
		_store_mem(cache_key, rec)
		stats_rendered += 1
		thumbnail_ready.emit(cache_key, tex, STATE_HEADLESS_FALLBACK)
		return false

	_model_holder.mesh = mesh
	var aabb := mesh.get_aabb()
	var center := aabb.get_center()
	var radius := maxf(aabb.size.length() * 0.5, 0.5)
	_model_holder.position = -center
	var dist := radius * 2.45
	_camera.position = Vector3(dist * 0.68, dist * 0.52, dist * 0.68)
	_camera.look_at(Vector3.ZERO, Vector3.UP)
	_camera.near = maxf(0.02, dist * 0.02)
	_camera.far = maxf(200.0, dist * 6.0)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_active_job = job
	_wait_frames = 2
	return true


func _finish_active_job() -> void:
	var job := _active_job
	_active_job = {}
	var cache_key := String(job.get("cache_key", ""))
	var category := String(job.get("category", "Prop"))
	var vp_tex := _viewport.get_texture()
	var img: Image = vp_tex.get_image() if vp_tex != null else null
	_model_holder.mesh = null
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if img == null or img.is_empty():
		_commit_fallback(cache_key, category, STATE_PREVIEW_FAILED)
		return
	var tex := ImageTexture.create_from_image(img)
	var rec := {"tex": tex, "state": STATE_RENDERED}
	_store_mem(cache_key, rec)
	stats_rendered += 1
	if disk_cache_enabled and not disk_cache_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(disk_cache_dir)
		img.save_png(_disk_file_for_key(disk_cache_dir, cache_key))
	thumbnail_ready.emit(cache_key, tex, STATE_RENDERED)


func _commit_fallback(cache_key: String, category: String, state: String) -> void:
	var tex := fallback_icon(category, state)
	var rec := {"tex": tex, "state": state}
	_store_mem(cache_key, rec)
	stats_fallbacks += 1
	thumbnail_ready.emit(cache_key, tex, state)


func _store_mem(cache_key: String, rec: Dictionary) -> void:
	_mem_cache[cache_key] = rec
	_touch_lru(cache_key)
	while _lru_order.size() > MAX_MEMORY_ENTRIES:
		var evict: String = _lru_order.pop_front()
		_mem_cache.erase(evict)


func _touch_lru(cache_key: String) -> void:
	var idx := _lru_order.find(cache_key)
	if idx >= 0:
		_lru_order.remove_at(idx)
	_lru_order.append(cache_key)


## Deterministic isometric silhouette projection for headless verification when a real
## mesh decoded cleanly but no GPU framebuffer exists.
func _render_cpu_projection(mesh: ArrayMesh, category: String) -> Image:
	var img := Image.create(THUMB_SIZE, THUMB_SIZE, false, Image.FORMAT_RGBA8)
	var bg := _category_bg(category)
	var fg := _category_accent(category)
	img.fill(bg)
	_draw_frame(img, Color(0.55, 0.50, 0.34, 1.0))
	var aabb := mesh.get_aabb()
	var center := aabb.get_center()
	var scale := (float(THUMB_SIZE) * 0.36) / maxf(0.1, aabb.size.length() * 0.5)
	var half := float(THUMB_SIZE) * 0.5
	for surf in mini(mesh.get_surface_count(), 6):
		var arrays := mesh.surface_get_arrays(surf)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var step := maxi(1, verts.size() / 400)
		var i := 0
		while i < verts.size():
			var p := verts[i] - center
			var sx := int(round(half + (p.x - p.z) * 0.707 * scale))
			var sy := int(round(half - (p.y * 0.85 - (p.x + p.z) * 0.35) * scale))
			if sx >= 2 and sx < THUMB_SIZE - 2 and sy >= 2 and sy < THUMB_SIZE - 2:
				img.set_pixel(sx, sy, fg)
				img.set_pixel(sx + 1, sy, fg.darkened(0.18))
			i += step
	return img


func fallback_icon(category: String, state: String) -> Texture2D:
	var tag := "%s|%s" % [category, state]
	if _fallback_cache.has(tag):
		return _fallback_cache[tag]
	var img := Image.create(THUMB_SIZE, THUMB_SIZE, false, Image.FORMAT_RGBA8)
	var bg := _category_bg(category)
	var accent := _category_accent(category)
	if state == STATE_NO_MESH or state == STATE_NO_ADAPTER or state == STATE_DECODE_FAILED or state == STATE_PREVIEW_FAILED:
		bg = Color(0.16, 0.13, 0.12, 1.0)
		accent = Color(0.62, 0.44, 0.30, 1.0)
	img.fill(bg)
	_draw_frame(img, Color(0.52, 0.48, 0.34, 1.0))
	# Draw crisp isometric diamond emblem in center so fallback tiles are immediately legible
	var cx := THUMB_SIZE / 2
	var cy := THUMB_SIZE / 2
	var r := THUMB_SIZE / 4
	for y in range(cy - r, cy + r + 1):
		var span := r - absi(y - cy)
		for x in range(cx - span, cx + span + 1):
			var edge := (absi(x - cx) >= span - 1) or (absi(y - cy) >= r - 1)
			img.set_pixel(x, y, accent if edge else accent.darkened(0.45))
	var tex := ImageTexture.create_from_image(img)
	_fallback_cache[tag] = tex
	return tex


static func _draw_frame(img: Image, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for x in w:
		img.set_pixel(x, 0, col)
		img.set_pixel(x, h - 1, col.darkened(0.35))
	for y in h:
		img.set_pixel(0, y, col)
		img.set_pixel(w - 1, y, col.darkened(0.35))


static func _category_bg(category: String) -> Color:
	match category:
		"Resource":
			return Color(0.10, 0.17, 0.18, 1.0)
		"Building":
			return Color(0.15, 0.15, 0.12, 1.0)
		"Craft":
			return Color(0.13, 0.16, 0.12, 1.0)
		"Mission":
			return Color(0.18, 0.14, 0.10, 1.0)
		_:
			return Color(0.13, 0.13, 0.11, 1.0)


static func _category_accent(category: String) -> Color:
	match category:
		"Resource":
			return Color(0.30, 0.80, 0.85, 1.0)
		"Building":
			return Color(0.88, 0.76, 0.40, 1.0)
		"Craft":
			return Color(0.55, 0.82, 0.45, 1.0)
		"Mission":
			return Color(0.95, 0.65, 0.28, 1.0)
		_:
			return Color(0.75, 0.72, 0.58, 1.0)
