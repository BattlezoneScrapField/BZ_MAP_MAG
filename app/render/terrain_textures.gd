extends RefCounted

const Assets := preload("res://formats/native_assets.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const TILE_PIXELS := 128
const SHADER := preload("res://render/terrain_surface.gdshader")
## Bounded decoded-thumbnail cache: reopening maps or editing one tile slot
## must not re-decode/resize the other 15 identical 128px slot images (TGA
## decode + Lanczos resize measured ~1 s per map open; DDS also spawns the
## preview adapter once per slot). Key = path + mtime + size + adapter.
const IMAGE_CACHE_MAX := 64
static var _slot_image_cache: Dictionary = {}
static var _slot_image_cache_order: Array[String] = []
static var slot_image_cache_hits := 0
static var slot_image_cache_misses := 0


static func clear_slot_image_cache() -> void:
	_slot_image_cache.clear()
	_slot_image_cache_order.clear()
	slot_image_cache_hits = 0
	slot_image_cache_misses = 0


static func slot_image_cache_stats() -> Dictionary:
	return {"size": _slot_image_cache.size(), "hits": slot_image_cache_hits, "misses": slot_image_cache_misses}


static func _slot_image_cache_key(path: String, adapter: String) -> String:
	if path.is_empty():
		return ""
	var modified := FileAccess.get_modified_time(path)
	var length := -1
	if FileAccess.file_exists(path):
		var handle := FileAccess.open(path, FileAccess.READ)
		if handle != null:
			length = handle.get_length()
			handle.close()
	return "%s|%d|%d|%s" % [path.to_lower(), modified, length, adapter.to_lower()]


func load_native(game: String, map_folder: String, adapter: String, terrain: Terrain, settings: Dictionary, extra_roots: Array = [], mod_profile: String = "stock") -> Dictionary:
	var assets := Assets.new()
	assets.index_game(game, map_folder, extra_roots, mod_profile)
	return layers(terrain, settings, assets.index, adapter)


## Decodes only the 16 slot images, without the per-map material images. The
## texture panel uses this so real tile thumbnails appear on document open at a
## fraction of the cost of building the full terrain material.
func load_slot_images(game: String, map_folder: String, adapter: String, settings: Dictionary, extra_roots: Array = [], mod_profile: String = "stock") -> Array[Image]:
	var assets := Assets.new()
	assets.index_game(game, map_folder, extra_roots, mod_profile)
	return slot_images(settings, assets.index, adapter)


func slot_images(settings: Dictionary, index: Dictionary, adapter: String) -> Array[Image]:
	var textures: Array[Image] = []
	for slot in 16:
		var name: String = settings.get("tiletexture%d" % slot, "").strip_edges().trim_prefix('"').trim_suffix('"').get_file().to_lower()
		var path: String = index.get(name.get_basename() + ".dds", index.get(name, ""))
		var cache_key := _slot_image_cache_key(path, adapter)
		if not cache_key.is_empty() and _slot_image_cache.has(cache_key):
			slot_image_cache_hits += 1
			var cached: Image = _slot_image_cache[cache_key]
			var copy := Image.new()
			copy.copy_from(cached)
			textures.append(copy)
			continue
		var image := Assets.read_image(adapter, path) if path != "" else null
		if image:
			image.convert(Image.FORMAT_RGBA8)
			image.resize(TILE_PIXELS, TILE_PIXELS, Image.INTERPOLATE_LANCZOS)
		else:
			image = Image.create_empty(TILE_PIXELS, TILE_PIXELS, false, Image.FORMAT_RGBA8)
			image.fill(Color(1, 1, 1, 0))
		if not cache_key.is_empty():
			slot_image_cache_misses += 1
			if _slot_image_cache_order.size() >= IMAGE_CACHE_MAX:
				var evict := String(_slot_image_cache_order.pop_front())
				_slot_image_cache.erase(evict)
			_slot_image_cache[cache_key] = image
			_slot_image_cache_order.append(cache_key)
			# Return an independent copy so callers (mipmap generation, panel
			# borders) can never mutate the cached master.
			var stored_copy := Image.new()
			stored_copy.copy_from(image)
			image = stored_copy
		textures.append(image)
	return textures


func layers(terrain: Terrain, settings: Dictionary, index: Dictionary, adapter: String) -> Dictionary:
	var textures: Array[Image] = slot_images(settings, index, adapter)
	var loaded := 0
	for image in textures:
		if image.get_pixel(0, 0).a > 0.01:
			loaded += 1
		image.generate_mipmaps()
	var available: Array[String] = []
	for k: String in index:
		var ext := k.get_extension().to_lower()
		if ext == "dds" or ext == "tga":
			available.append(k)
	available.sort()
	if loaded == 0:
		return {"available_textures": available, "loaded": 0, "textures": textures}
	var maps := terrain.material_maps(false)
	maps["textures"] = textures
	maps["loaded"] = loaded
	maps["available_textures"] = available
	return maps


func material(data: Dictionary, terrain: Terrain) -> ShaderMaterial:
	var array := Texture2DArray.new()
	if array.create_from_images(data["textures"]) != OK:
		return null
	var colors: Image = data["colors"]
	for index: int in terrain.displayed_material_changes(Terrain.Layer.COLOR):
		var sample := terrain.sample_at(index)
		colors.set_pixelv(sample, terrain.color_at(sample.x, sample.y))
	var slots: Image = data["slots"]
	for block: int in terrain.displayed_material_changes(Terrain.Layer.TILES):
		slots.set_pixelv(terrain.block_origin(block) / Terrain.BLOCK, terrain.slot_color(block))
	var result := ShaderMaterial.new()
	result.shader = SHADER
	result.set_shader_parameter("tiles", array)
	result.set_shader_parameter("tile_slots", ImageTexture.create_from_image(data["slots"]))
	result.set_shader_parameter("weights", ImageTexture.create_from_image(data["weights"]))
	result.set_shader_parameter("tints", ImageTexture.create_from_image(data["colors"]))
	result.set_shader_parameter("world_minimum", Vector2(terrain.origin) * terrain.SPACING)
	result.set_shader_parameter("world_size", Vector2(terrain.dimensions) * terrain.SPACING)
	return result
