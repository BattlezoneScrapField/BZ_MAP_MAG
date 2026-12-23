extends RefCounted

## Reads the baked models (`.msh`, "DOCB") of Battlezone II and Combat Commander:
## the shapes of their parts, each at its place in the model, by surface. Bones and
## movements are passed over. Nothing is read outside of the file, whatever it says.

const MATERIAL := 0x9709513E
const MATERIAL_END := 0x9709513F
const TEXTURE := 0x7951FC0B
## Simpler shapes for the distance, in the files of Battlezone II.
const DISTANCE := 0xF18F2BDE
const CHILD := 0xF74C51EE
const SIBLING := 0xB8990880
const NODE_END := 0xA93EB864
## The mark of what the game itself does not draw: shapes for collisions, helpers,
## the ground pads of buildings.
const HIDDEN := 0x400
## The points of the game run the other way round a triangle: its front would be the
## back for Godot, lit from the wrong side.
const FRONT: Array[int] = [0, 1, -1]
const PIT_DEPTH := 0.5
const MAX_DEPTH := 64
const MAX_PARTS := 4096
const MAX_CORNERS := 600_000
## Drawn by the game only at times or as light: without that they are blocks.
const NOT_DRAWN: Array[String] = ["flame", "glow", "muzzle", "shadow", "lod", "activationtext"]

var data: PackedByteArray
var at := 0
var ok := true
var parts := 0
var corners := 0
var surfaces: Array[Dictionary] = []
## The ground plate that the game cuts out of the land under this model.
var pad := Rect2()


## Every surface: `texture` (name of a texture or of a `.material`), `diffuse`,
## `vertices`, `normals`, `uv`, `indices`. Empty for a file that is no such model.
## The first one has `pit` too, when the model goes down into the ground: the place
## (x, z) where the game cuts the land away.
static func read(bytes: PackedByteArray) -> Array[Dictionary]:
	return new()._read(bytes)


## Whether the file can be read to its end. A shape for collisions alone is whole
## too, though there is nothing of it to see.
static func is_whole(bytes: PackedByteArray) -> bool:
	var reader := new()
	reader._read(bytes)
	return reader.ok and reader.parts > 0


func _read(bytes: PackedByteArray) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if bytes.size() < 56 or bytes.slice(0, 4).get_string_from_ascii() != "DOCB":
		return none
	if bytes.decode_u32(4) != 1 or bytes.decode_u32(8) != 1:
		return none
	data = bytes
	at = 52
	_text()
	_skip(4 + 64 + 12 + 28)
	# The shape of the whole model in one piece: points, normals, places on the
	# texture, colours, triangles.
	var points := _floats_of_list(12)
	var normals := _floats_of_list(12)
	var uvs := _floats_of_list(8)
	_skip_list(4)
	var faces := _bytes_of_list(20)
	var materials: Array[Dictionary] = []
	for i in _count(16):
		_skip(12)
		materials.append(_material())
		if not ok:
			return none
	var bones := 0
	for i in _count(4):
		var held := _count(6)
		bones = maxi(bones, held)
		_skip(held * 6)
		if not ok:
			return none
	# The same shape as the graphics card wants it.
	for i in _count(20):
		_skip(16)
		_material()
		if not ok:
			return none
	_skip_list(2)
	_skip_list(16)
	_skip_list(64)
	_skip_list(36)
	for i in _count(12):
		_text()
		_skip(12)
		_skip_list(36)
		for track in _count(12):
			_skip(8)
			_skip_list(36)
			if not ok:
				return none
		if not ok:
			return none
	if _next_is(DISTANCE):
		var far_points := _u32()
		_skip(12)
		_skip(far_points * 24 + _u32() * 16)
	if ok:
		_parts(Transform3D.IDENTITY, false, 0)
	if not ok:
		return none
	if surfaces.is_empty() or bones > 1:
		var whole := _whole(points, normals, uvs, faces, materials)
		if not whole.is_empty():
			return whole
	if pad.has_area() and not surfaces.is_empty():
		for surface in surfaces:
			for point: Vector3 in surface["vertices"]:
				if point.y < -PIT_DEPTH and pad.has_point(Vector2(point.x, point.z)):
					surfaces[0]["pit"] = pad
					return surfaces
	return surfaces


func _parts(parent: Transform3D, parent_hidden: bool, depth: int) -> void:
	while ok:
		parts += 1
		if depth > MAX_DEPTH or parts > MAX_PARTS:
			ok = false
			return
		var name := _text().to_lower()
		_skip(8)
		var flags := _u32()
		var place := parent * _transform()
		_skip_list(4)
		_skip_list(16)
		var vertices := _floats_of_list(32)
		var records: Array[Dictionary] = []
		for i in _count(20):
			_skip(4)
			var record := {"vertices": _u32(), "corners": _u32()}
			_skip(4)
			record["material"] = _material()
			if not ok:
				return
			records.append(record)
		var indices := _bytes_of_list(2)
		if not ok:
			return
		var hidden := parent_hidden or _named_as_not_drawn(name)
		# The mark hides the part alone, a name all that hangs on it as well.
		if not hidden and (flags & HIDDEN) == 0:
			_add_part(place, vertices, records, indices)
		elif depth == 0 and name.contains("terrain") and not pad.has_area():
			for i in range(0, vertices.size() - 7, 8):
				var point := place * Vector3(vertices[i], vertices[i + 1], vertices[i + 2])
				var flat := Vector2(point.x, point.z)
				if flat.is_finite():
					pad = Rect2(flat, Vector2.ZERO) if i == 0 else pad.expand(flat)
		if _next_is(CHILD):
			_parts(place, hidden, depth + 1)
		_next_is(NODE_END)
		if not _next_is(SIBLING):
			return


static func _named_as_not_drawn(name: String) -> bool:
	for word in NOT_DRAWN:
		if name.contains(word):
			return true
	return false


## Each surface counts its points and corners from its own beginning.
func _add_part(place: Transform3D, vertices: PackedFloat32Array, records: Array[Dictionary], indices: PackedByteArray) -> void:
	var first_vertex := 0
	var first_corner := 0
	var total := indices.size() / 2
	var normal_basis := place.basis.inverse().transposed() if absf(place.basis.determinant()) > 1e-9 else place.basis
	for record in records:
		var vertex_count := mini(record["vertices"], vertices.size() / 8 - first_vertex)
		var corner_count := mini(record["corners"], total - first_corner)
		corner_count -= corner_count % 3
		var material: Dictionary = record["material"]
		# A hologram glows through itself in the game; solid, it is a block.
		if vertex_count > 0 and corner_count > 0 and not String(material["material"]).contains("holo"):
			corners += corner_count
			if corners > MAX_CORNERS:
				ok = false
				return
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			var uv := PackedVector2Array()
			points.resize(vertex_count)
			normals.resize(vertex_count)
			uv.resize(vertex_count)
			for i in vertex_count:
				var v := (first_vertex + i) * 8
				points[i] = place * Vector3(vertices[v], vertices[v + 1], vertices[v + 2])
				normals[i] = (normal_basis * Vector3(vertices[v + 3], vertices[v + 4], vertices[v + 5])).normalized()
				uv[i] = Vector2(vertices[v + 6], vertices[v + 7])
				if not points[i].is_finite() or not normals[i].is_finite() or not uv[i].is_finite():
					ok = false
					return
			var list := PackedInt32Array()
			list.resize(corner_count)
			for i in corner_count:
				var index := indices.decode_u16((first_corner + i) * 2)
				if index >= vertex_count:
					ok = false
					return
				list[i + FRONT[i % 3]] = index
			surfaces.append(_surface(material, points, normals, uv, list))
		first_vertex += maxi(vertex_count, 0)
		first_corner += int(record["corners"])


## For models that bend: their parts hold only pieces, the whole shape stands aside.
func _whole(points: PackedFloat32Array, normals: PackedFloat32Array, uvs: PackedFloat32Array, faces: PackedByteArray, materials: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var by_material := {}
	var point_count := points.size() / 3
	var normal_count := normals.size() / 3
	var uv_count := uvs.size() / 2
	# With lists of one length a point has one normal and one place on the texture.
	var one_list := normal_count == point_count and uv_count == point_count
	if faces.size() / 20 * 3 > MAX_CORNERS:
		return out
	for face in faces.size() / 20:
		var base := face * 20
		var number := faces.decode_u16(base)
		if number >= materials.size():
			continue
		if not by_material.has(number):
			by_material[number] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
		var lists: Array = by_material[number]
		var good := true
		for k in 3:
			good = good and faces.decode_u16(base + 2 + k * 2) < point_count
		if not good:
			continue
		for k: int in [0, 2, 1]:
			var p := faces.decode_u16(base + 2 + k * 2)
			var n := p if one_list else faces.decode_u16(base + 8 + k * 2)
			var t := p if one_list else faces.decode_u16(base + 14 + k * 2)
			var point := Vector3(points[p * 3], points[p * 3 + 1], points[p * 3 + 2])
			var normal := Vector3(normals[n * 3], normals[n * 3 + 1], normals[n * 3 + 2]) if n < normal_count else Vector3.UP
			var uv := Vector2(uvs[t * 2], uvs[t * 2 + 1]) if t < uv_count else Vector2.ZERO
			if not point.is_finite() or not normal.is_finite() or not uv.is_finite():
				return []
			(lists[3] as PackedInt32Array).append((lists[0] as PackedVector3Array).size())
			(lists[0] as PackedVector3Array).append(point)
			(lists[1] as PackedVector3Array).append(normal.normalized())
			(lists[2] as PackedVector2Array).append(uv)
	for number: int in by_material:
		var lists: Array = by_material[number]
		if not (lists[3] as PackedInt32Array).is_empty():
			out.append(_surface(materials[number], lists[0], lists[1], lists[2], lists[3]))
	return out


static func _surface(material: Dictionary, points: PackedVector3Array, normals: PackedVector3Array, uv: PackedVector2Array, indices: PackedInt32Array) -> Dictionary:
	var texture: String = material["texture"] if material["texture"] != "" else material["material"]
	return {"texture": texture.get_file().to_lower(), "diffuse": material["diffuse"], "vertices": points, "normals": normals, "uv": uv, "indices": indices}


func _material() -> Dictionary:
	if not _next_is(MATERIAL):
		ok = false
		return {}
	var out := {"material": _text().to_lower(), "texture": "", "diffuse": Color(0.6, 0.6, 0.6)}
	var from := at
	if not _skip(68):
		return {}
	var diffuse := Vector3(data.decode_float(from), data.decode_float(from + 4), data.decode_float(from + 8))
	if diffuse.is_finite():
		out["diffuse"] = Color(diffuse.x, diffuse.y, diffuse.z)
	if _next_is(TEXTURE):
		out["texture"] = _text().to_lower()
		_skip(8)
	_next_is(MATERIAL_END)
	return out


func _transform() -> Transform3D:
	var from := at
	if not _skip(64):
		return Transform3D.IDENTITY
	var f := data.slice(from, from + 64).to_float32_array()
	return Transform3D(Vector3(f[0], f[1], f[2]), Vector3(f[4], f[5], f[6]), Vector3(f[8], f[9], f[10]), Vector3(f[12], f[13], f[14]))


func _next_is(tag: int) -> bool:
	if not ok or at + 4 > data.size() or data.decode_u32(at) != tag:
		return false
	at += 4
	return true


func _skip(bytes: int) -> bool:
	if not ok or bytes < 0 or bytes > data.size() - at:
		ok = false
		return false
	at += bytes
	return true


func _u32() -> int:
	return data.decode_u32(at - 4) if _skip(4) else 0


## The length of a list whose members take `size` bytes at least.
func _count(size: int) -> int:
	var count := _u32()
	if count * size > data.size() - at:
		ok = false
	return count if ok else 0


func _skip_list(size: int) -> void:
	_skip(_count(size) * size)


func _bytes_of_list(size: int) -> PackedByteArray:
	var length := _count(size) * size
	var from := at
	return data.slice(from, from + length) if _skip(length) and length > 0 else PackedByteArray()


func _floats_of_list(size: int) -> PackedFloat32Array:
	return _bytes_of_list(size).to_float32_array()


func _text() -> String:
	if not _skip(2):
		return ""
	var length := data.decode_u16(at - 2)
	var from := at
	return data.slice(from, from + length).get_string_from_ascii() if _skip(length) and length > 0 else ""
