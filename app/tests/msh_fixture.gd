extends RefCounted
## A model of the game (`.msh`) made for the tests: one triangle on one part.


static func triangle(texture := "none", flags := 0) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_data("DOCB".to_ascii_buffer())
	out.put_u32(1)
	out.put_u32(1)
	out.put_data(_zeros(40))
	_text(out, "root")
	out.put_data(_zeros(4 + 64 + 12 + 28))
	# The shape in one piece, for the graphics card, its bones and movements: none.
	for list in 5 + 1 + 1 + 1 + 4 + 1:
		out.put_u32(0)
	# The one part.
	_text(out, "body")
	out.put_data(_zeros(8))
	out.put_u32(flags)
	for value in [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]:
		out.put_float(value)
	out.put_u32(0)
	out.put_u32(0)
	out.put_u32(3)
	for point: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.UP]:
		for value in [point.x, point.y, point.z, 0.0, 0.0, 1.0, point.x, point.y]:
			out.put_float(value)
	out.put_u32(1)
	for value in [0, 3, 3, 0]:
		out.put_u32(value)
	out.put_u32(0x9709513E)
	_text(out, "skin")
	for value in 17:
		out.put_float(1.0)
	out.put_u32(0x7951FC0B)
	_text(out, texture)
	out.put_data(_zeros(8))
	out.put_u32(0x9709513F)
	out.put_u32(3)
	for corner in 3:
		out.put_u16(corner)
	out.put_u32(0xA93EB864)
	return out.data_array


static func _text(out: StreamPeerBuffer, value: String) -> void:
	out.put_u16(value.length())
	out.put_data(value.to_ascii_buffer())


static func _zeros(count: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(count)
	return bytes
