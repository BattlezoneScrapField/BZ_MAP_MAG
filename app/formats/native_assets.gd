extends RefCounted

const MshModel := preload("res://formats/msh_model.gd")
const VSR_STREAMS := ["VSR", "3532748119", "1329659846", "2785557433", "2785542655", "2814914461", "2049956570", "3493379153", "2467249743"]
const ASSET_EXTENSIONS := ["odf", "msh", "material", "dds", "png", "tga"]
const MAX_INDEXED_FILES := 250_000
## Preview images come from asset roots, not from a verified package: refuse a
## stray huge candidate BY FILE LENGTH before any decoder materializes it.
const MAX_IMAGE_FILE_BYTES := 128 * 1024 * 1024
## Header dimensions are checked before any decoder allocates pixel memory.
## 4096 is the largest texture dimension in the installed BZCC assets; a map or
## mod asset above it would be rejected after a tiny compressed header had
## already expanded into gigabytes of RGBA memory.
const MAX_IMAGE_DIMENSION := 4096
const MAX_PREVIEW_DIMENSION := 512
## Pixel layouts of a DDS that Godot knows only without the mark for sRGB.
const DXGI_BGRA := 87
const DXGI_BGRA_SRGB := 91
const DXGI_BGRX_SRGB := 93
const MAX_MODEL_FILE_BYTES := 64 * 1024 * 1024

var index := {}
var indexed_roots: Array[String] = []


func index_game(game: String, map_folder: String, extra_roots: Array = [], mod_profile: String = "stock") -> void:
	index.clear()
	indexed_roots.clear()
	var roots: Array[String] = []
	if not map_folder.is_empty():
		roots.append(map_folder)
	for r_v in extra_roots:
		var r := String(r_v).strip_edges()
		if not r.is_empty() and not (r in roots):
			roots.append(r)
	# Never unconditionally mount VRV/Core or VRV/deps for Stock maps!
	if mod_profile != "stock" and extra_roots.is_empty() and not game.is_empty():
		if mod_profile == "vrv":
			roots.append(game.path_join("VRV/Core"))
		if mod_profile in ["vsr", "vrv"]:
			for name: String in VSR_STREAMS:
				roots.append(game.path_join("VRV/deps").path_join(name))
	if not game.is_empty():
		var res_dir := game.path_join("bz2r_res")
		if not (res_dir in roots):
			roots.append(res_dir)
	for root: String in roots:
		indexed_roots.append(root)
		add_root(root)


func load_objects(game: String, map_folder: String, objects: Array, extra_roots: Array = [], mod_profile: String = "stock") -> Dictionary:
	index_game(game, map_folder, extra_roots, mod_profile)
	var geometry := {}
	var definitions := {}
	var instances := []
	var missing := {}
	var pools := 0
	for index_in_map in objects.size():
		var record: Dictionary = objects[index_in_map]
		var odf := normalize(record["odf"], "odf")
		if not definitions.has(odf):
			definitions[odf] = find_definition(odf)
		var entry: Dictionary = definitions[odf]
		var mesh_path: String = entry.get("mesh", "")
		var pool: bool = entry.get("pool", false)
		if pool:
			pools += 1
		if mesh_path != "" and not geometry.has(mesh_path):
			geometry[mesh_path] = read_model(mesh_path)
		if mesh_path.is_empty() or geometry[mesh_path].is_empty():
			missing[odf] = true
		else:
			instances.append({"index": index_in_map, "odf": String(record.get("odf", "")), "mesh": mesh_path, "transform": record["transform"], "scale": entry["scale"], "pool": pool})
	return {"geometry": geometry, "instances": instances, "missing": missing, "pools": pools, "textures": index}


func add_root(root: String) -> void:
	var pending := PackedStringArray([root])
	while not pending.is_empty() and index.size() < MAX_INDEXED_FILES:
		var path := pending[-1]
		pending.remove_at(pending.size() - 1)
		var directory := DirAccess.open(path)
		if directory == null:
			continue
		for name in directory.get_files():
			var key := name.to_lower()
			if key.get_extension() in ASSET_EXTENSIONS and not index.has(key):
				index[key] = path.path_join(name)
		var children := directory.get_directories()
		children.reverse()
		for name in children:
			if not directory.is_link(name):
				pending.append(path.path_join(name))


func normalize(name: String, extension: String) -> String:
	var key := name.get_file().to_lower()
	return key if key.ends_with("." + extension) else key + "." + extension


func find_definition(odf: String, depth := 0) -> Dictionary:
	if depth >= 16:
		return {}
	var source: String = index.get(odf, "")
	if source.is_empty():
		return {}
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null or file.get_length() > 256 * 1024:
		return {}
	var text := file.get_buffer(file.get_length()).get_string_from_ascii()
	var section := RegEx.new()
	section.compile("(?im)^\\s*\\[GameObjectClass\\]\\s*\\r?\\n([^\\[]*)")
	var main := section.search(text)
	if main == null:
		return {}
	var properties := {}
	for line in main.get_string(1).split("\n"):
		var clean := line.get_slice("//", 0).strip_edges()
		if clean.contains("="):
			properties[clean.get_slice("=", 0).strip_edges().to_lower()] = clean.substr(clean.find("=") + 1).strip_edges().trim_prefix('"').trim_suffix('"')
	var name: String = properties.get("geometryname", "")
	var stem := name.get_file().get_basename().to_lower()
	var label := String(properties.get("classlabel", "")).to_lower()
	var parent := normalize(label, "odf")
	var inherited := find_definition(parent, depth + 1) if parent != odf and index.has(parent) else {}
	var mesh: String = index.get(stem + ".msh", "") if stem != "" else inherited.get("mesh", "")
	var scale := String(properties.get("geometryscale", str(inherited.get("scale", 1.0)))).to_float()
	if not is_finite(scale) or scale <= 0 or scale > 100:
		scale = 1.0
	return {"mesh": mesh, "scale": scale, "pool": "pool" in label or inherited.get("pool", false)}


static func read_model(source: String) -> Array[Dictionary]:
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null or file.get_length() > MAX_MODEL_FILE_BYTES:
		return []
	return MshModel.read(file.get_buffer(file.get_length()))


static func read_image(source: String) -> Image:
	var extension := source.get_extension().to_lower()
	if extension not in ["dds", "tga", "png"]:
		return null
	if extension == "tga":
		var tga_buffer := _read_bounded_image_file(source)
		if tga_buffer.is_empty() or not _tga_dimensions_bounded(tga_buffer):
			return null
		var image := Image.new()
		return image if image.load_tga_from_buffer(tga_buffer) == OK else null
	if extension == "png":
		var png_buffer := _read_bounded_image_file(source)
		if png_buffer.is_empty() or not _png_dimensions_bounded(png_buffer):
			return null
		var png_image := Image.new()
		return png_image if png_image.load_png_from_buffer(png_buffer) == OK else null
	var dds := _read_bounded_image_file(source)
	return _dds_image(dds) if _dds_dimensions_bounded(dds) else null


## The first level of a DDS that is small enough for a preview, as plain pixels.
static func _dds_image(buffer: PackedByteArray) -> Image:
	var kind := buffer.decode_u32(128) if buffer.size() > 148 and buffer.slice(84, 88).get_string_from_ascii() == "DX10" else 0
	if kind in [DXGI_BGRA_SRGB, DXGI_BGRX_SRGB]:
		buffer.encode_u32(128, DXGI_BGRA)
	elif buffer.slice(84, 87).get_string_from_ascii() == "BC5":
		return null # A normal map: nothing to see, and Godot would complain in the log.
	var image := Image.new()
	if image.load_dds_from_buffer(buffer) != OK or image.is_empty():
		return null
	if kind == DXGI_BGRX_SRGB:
		image.convert(Image.FORMAT_RGB8)
	var level := 0
	var levels := image.get_mipmap_count() + 1
	while maxi(image.get_width() >> level, image.get_height() >> level) > MAX_PREVIEW_DIMENSION and level + 1 < levels:
		level += 1
	if levels > 1:
		var from := image.get_mipmap_offset(level)
		var data := image.get_data()
		var end := image.get_mipmap_offset(level + 1) if level + 1 < levels else data.size()
		image = Image.create_from_data(maxi(image.get_width() >> level, 1), maxi(image.get_height() >> level, 1),
			false, image.get_format(), data.slice(from, end))
	if image == null or image.is_empty() or (image.is_compressed() and image.decompress() != OK):
		return null
	image.convert(Image.FORMAT_RGBA8)
	var largest := maxi(image.get_width(), image.get_height())
	if largest > MAX_PREVIEW_DIMENSION:
		image.resize(maxi(image.get_width() * MAX_PREVIEW_DIMENSION / largest, 1),
			maxi(image.get_height() * MAX_PREVIEW_DIMENSION / largest, 1), Image.INTERPOLATE_BILINEAR)
	return image


static func _dds_dimensions_bounded(buffer: PackedByteArray) -> bool:
	if buffer.size() < 128 or buffer.slice(0, 4).get_string_from_ascii() != "DDS " or buffer.decode_u32(4) != 124:
		return false
	var height := buffer.decode_u32(12)
	var width := buffer.decode_u32(16)
	return width > 0 and height > 0 and width <= MAX_IMAGE_DIMENSION and height <= MAX_IMAGE_DIMENSION


static func _tga_dimensions_bounded(buffer: PackedByteArray) -> bool:
	if buffer.size() < 18:
		return false
	var width := int(buffer[12]) | (int(buffer[13]) << 8)
	var height := int(buffer[14]) | (int(buffer[15]) << 8)
	# TGA encodes 65536 as zero; both zero and >4096 are refused here.
	if width <= 0 or height <= 0:
		return false
	return width <= MAX_IMAGE_DIMENSION and height <= MAX_IMAGE_DIMENSION


static func _png_dimensions_bounded(buffer: PackedByteArray) -> bool:
	if buffer.size() < 24:
		return false
	var signature := PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])
	if buffer.slice(0, 8) != signature or buffer.slice(12, 16).get_string_from_ascii() != "IHDR":
		return false
	var width := (int(buffer[16]) << 24) | (int(buffer[17]) << 16) | (int(buffer[18]) << 8) | int(buffer[19])
	var height := (int(buffer[20]) << 24) | (int(buffer[21]) << 16) | (int(buffer[22]) << 8) | int(buffer[23])
	if width <= 0 or height <= 0:
		return false
	return width <= MAX_IMAGE_DIMENSION and height <= MAX_IMAGE_DIMENSION


static func _read_bounded_image_file(source: String) -> PackedByteArray:
	var handle := FileAccess.open(source, FileAccess.READ)
	if handle == null:
		return PackedByteArray()
	var length := handle.get_length()
	if length <= 0 or length > MAX_IMAGE_FILE_BYTES:
		handle.close()
		return PackedByteArray()
	var bytes := handle.get_buffer(length)
	handle.close()
	return bytes if bytes.size() == length else PackedByteArray()
