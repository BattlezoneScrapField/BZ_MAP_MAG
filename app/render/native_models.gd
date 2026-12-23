extends Node3D

## A model came, went or moved.
signal moved

const Assets := preload("res://formats/native_assets.gd")

## The game cuts the ground away under pools and buildings. Here their ground plates
## lie this much above it, or both would flicker.
const LIFT := 0.06
## The land is cut a little smaller than the plate that covers the cut.
const PIT_EDGE := 1.0
const ALPHA_IGNORE := 0
const ALPHA_CUTOUT := 1
const ALPHA_BLENDED := 2
const CUTOUT_THRESHOLD := 0.5
const ALPHA_SAMPLE_BUDGET := 4096

var materials := {}
var models := {}
var instances := {}
var specs := {}
var specs_by_odf := {}
var _selected_indices := {}
var _outline_material: StandardMaterial3D


func _ensure_outline_material(color: Color = Color("#FFE066")) -> StandardMaterial3D:
	if _outline_material == null:
		_outline_material = StandardMaterial3D.new()
		_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline_material.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline_material.grow = true
		_outline_material.grow_amount = 0.28
		_outline_material.disable_fog = true
		_outline_material.no_depth_test = false
	_outline_material.albedo_color = color
	return _outline_material


func set_selected_indices(views: Array[int], color: Color = Color("#F0D060")) -> void:
	for prev_v: int in _selected_indices:
		var prev_inst: MeshInstance3D = instances.get(prev_v)
		if prev_inst != null and is_instance_valid(prev_inst):
			prev_inst.material_overlay = null
	_selected_indices.clear()
	if views.is_empty():
		return
	var mat := _ensure_outline_material(color)
	for v: int in views:
		_selected_indices[v] = true
		var inst: MeshInstance3D = instances.get(v)
		if inst != null and is_instance_valid(inst):
			inst.material_overlay = mat


func display(assets: Dictionary) -> int:
	clear_models()
	for key: String in assets["geometry"]:
		var mesh := build_mesh(assets["geometry"][key], assets["textures"])
		if mesh:
			models[key] = mesh
	var count := 0
	for item: Dictionary in assets["instances"]:
		var key: String = item["mesh"]
		if not models.has(key):
			continue
		var model := MeshInstance3D.new()
		model.mesh = models[key]
		var world: Transform3D = item["transform"]
		model.transform = world.scaled_local(Vector3.ONE * float(item["scale"]))
		model.set_meta("native_scale", float(item["scale"]))
		model.set_meta("native_mesh", key)
		model.set_meta("native_pool", item["pool"])
		add_child(model)
		instances[item["index"]] = model
		var spec_entry := {"mesh": key, "scale": float(item["scale"]), "pool": item["pool"]}
		specs[item["index"]] = spec_entry
		var item_odf := String(item.get("odf", "")).to_lower()
		if not item_odf.is_empty():
			specs_by_odf[item_odf] = spec_entry
		if _selected_indices.has(item["index"]):
			model.material_overlay = _ensure_outline_material()
		count += 1
	moved.emit()
	return count


func clear_models() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	models.clear()
	instances.clear()
	materials.clear()
	specs.clear()
	specs_by_odf.clear()
	moved.emit()


func move_instance(index: int, position: Vector3) -> void:
	var instance: MeshInstance3D = instances.get(index)
	if instance:
		instance.position = position
		moved.emit()


func set_instance_transform(index: int, transform: Transform3D) -> void:
	var instance: MeshInstance3D = instances.get(index)
	if instance:
		instance.transform = transform.scaled_local(Vector3.ONE * float(instance.get_meta("native_scale", 1.0)))
		moved.emit()


func rebuild(document) -> void:
	# Reassign the loaded meshes to the document's current topological view.
	var pool := {}
	for child in get_children():
		var node: MeshInstance3D = child
		var key: String = node.get_meta("native_mesh", "")
		remove_child(node)
		if key.is_empty():
			node.queue_free()
			continue
		if not pool.has(key):
			pool[key] = []
		pool[key].append(node)
	instances.clear()
	for view in document.object_count():
		var ref_idx: int = document.object_pool_reference(view)
		var spec: Dictionary = specs.get(ref_idx, {}) if ref_idx >= 0 else {}
		if spec.is_empty():
			spec = specs_by_odf.get(document.object_odf(view).to_lower(), {})
		if spec.is_empty() or not models.has(spec["mesh"]):
			continue
		var candidates: Array = pool.get(String(spec["mesh"]), [])
		var model: MeshInstance3D = null
		if candidates.is_empty():
			model = MeshInstance3D.new()
			model.mesh = models[spec["mesh"]]
			model.set_meta("native_mesh", String(spec["mesh"]))
			model.set_meta("native_scale", float(spec["scale"]))
			model.set_meta("native_pool", bool(spec["pool"]))
		else:
			model = candidates.pop_back()
		model.transform = document.object_transform(view).scaled_local(Vector3.ONE * float(spec["scale"]))
		add_child(model)
		instances[view] = model
	for key in pool:
		for node: MeshInstance3D in pool[key]:
			node.queue_free()
	moved.emit()
	var prev_sel: Array[int] = []
	for k: int in _selected_indices:
		prev_sel.append(k)
	if not prev_sel.is_empty():
		set_selected_indices(prev_sel)


## A mesh of the surfaces that `formats/msh_model.gd` read.
func build_mesh(surfaces: Array, textures: Dictionary) -> ArrayMesh:
	if surfaces.is_empty():
		return null
	var mesh := ArrayMesh.new()
	for surface: Dictionary in surfaces:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, Vector3.UP * LIFT) * (surface["vertices"] as PackedVector3Array)
		arrays[Mesh.ARRAY_NORMAL] = surface["normals"]
		arrays[Mesh.ARRAY_TEX_UV] = surface["uv"]
		arrays[Mesh.ARRAY_INDEX] = surface["indices"]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material_for(surface["texture"], surface["diffuse"], textures))
	if surfaces[0].has("pit"):
		mesh.set_meta("pit", surfaces[0]["pit"])
	return mesh


## The corners (x, z) of every place where a visible model goes down into the ground.
func pits() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for instance: MeshInstance3D in instances.values():
		if instance.visible and instance.mesh.has_meta("pit"):
			var pit: Rect2 = instance.mesh.get_meta("pit").grow(-PIT_EDGE)
			var corners := PackedVector2Array()
			for corner: Vector2 in [pit.position, Vector2(pit.end.x, pit.position.y), pit.end, Vector2(pit.position.x, pit.end.y)]:
				var point := instance.transform * Vector3(corner.x, 0.0, corner.y)
				corners.append(Vector2(point.x, point.z))
			out.append(corners)
	return out


func material_for(name: String, diffuse: Color, textures: Dictionary) -> StandardMaterial3D:
	var key := name + str(diffuse)
	if materials.has(key):
		return materials[key]
	var result := StandardMaterial3D.new()
	result.cull_mode = BaseMaterial3D.CULL_DISABLED
	result.albedo_color = diffuse
	var binding := diffuse_binding(name, textures)
	var path: String = textures.get(binding, "")
	if path == "" and binding != "":
		path = textures.get(binding.get_basename() + ".dds", "")
	if path != "":
		var texture := Assets.read_image(path)
		if texture != null and not texture.is_empty():
			result.albedo_texture = ImageTexture.create_from_image(texture)
			result.albedo_color = Color.WHITE
			# A texture whose alpha was ignored was drawn against an opaque black
			# matte: every cutout leaf and grass card rendered as a black rectangle.
			apply_alpha_mode(result, texture)
	materials[key] = result
	return result


## Classifies a decoded texture so cutouts are discarded and truly translucent
## surfaces are blended; opaque textures keep the opaque path unchanged.
static func alpha_mode(image: Image) -> int:
	var detected := image.detect_alpha()
	if detected == Image.ALPHA_NONE:
		return ALPHA_IGNORE
	if detected == Image.ALPHA_BIT:
		return ALPHA_CUTOUT
	var rgba := image
	if rgba.get_format() != Image.FORMAT_RGBA8:
		rgba = image.duplicate()
	rgba.convert(Image.FORMAT_RGBA8)
	var data := rgba.get_data()
	var total := data.size() / 4
	if total <= 0:
		return ALPHA_CUTOUT
	var stride := maxi(1, total / ALPHA_SAMPLE_BUDGET)
	var partial := 0
	var samples := 0
	var index := 0
	while index < total:
		var value := data[index * 4 + 3]
		if value > 8 and value < 247:
			partial += 1
		samples += 1
		index += stride
	# A cutout sheet has hard edges, so sampled alpha is almost always 0 or 255.
	return ALPHA_BLENDED if partial * 20 > samples else ALPHA_CUTOUT


static func apply_alpha_mode(material: StandardMaterial3D, image: Image) -> void:
	match alpha_mode(image):
		ALPHA_CUTOUT:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = CUTOUT_THRESHOLD
			material.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
		ALPHA_BLENDED:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.cull_mode = BaseMaterial3D.CULL_DISABLED


func diffuse_binding(name: String, textures: Dictionary) -> String:
	if name.get_extension() != "material":
		return name
	var file := FileAccess.open(textures.get(name, ""), FileAccess.READ)
	if file == null or file.get_length() > 128 * 1024:
		return ""
	var text := file.get_buffer(file.get_length()).get_string_from_ascii()
	var inside := false
	for line in text.split("\n"):
		var trimmed := line.strip_edges().to_lower()
		if trimmed.begins_with("["):
			inside = trimmed == "[texture]"
		elif inside and trimmed.get_slice("=", 0).strip_edges() == "diffuse":
			return trimmed.get_slice("=", 1).strip_edges().trim_prefix('"').trim_suffix('"').get_file()
	return ""
