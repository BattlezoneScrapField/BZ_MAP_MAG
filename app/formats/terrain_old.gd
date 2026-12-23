extends RefCounted
## Turns terrains of version 3 and 4 into version 5, in memory. The game reads all three.
##
## Version 4 is version 5 without its packing: every block of 16 x 16 samples has all layers
## in full. Version 3 has one point for every 4 x 4 samples; the samples between them are
## interpolated in the way that the game uses for matches over the network. Beyond the last
## point its value goes on.

const BLOCK := 16
## Bytes of one block in version 4: height, colour, three coverages, flags, two words.
const FULL := 1024 + 768 + 3 * 256 + 256 + 4
## Bytes of one block in version 3: 4 x 4 points with height (as steps of the granularity), a
## byte that is not used, colour, three coverages and flags, then the two words.
const SPARSE := 32 + 16 + 48 + 48 + 16 + 4
const CHANNELS := 7
const LAYER_BYTES := [1024, 768, 256, 256, 256, 256]
const UNIFORM_BYTES := [4, 3, 1, 1, 1, 1]

var error := ""
var _source := PackedByteArray()
var _columns := 0
var _rows := 0
var _granularity := 0.1
## Per block row its finished bytes, written by the worker threads.
var _strips: Array[PackedByteArray] = []


## Empty when the file is damaged; `error` says why.
func convert(source: PackedByteArray, granularity: float) -> PackedByteArray:
	var version := source.decode_u32(4)
	var unit := 4 if version == 3 else 1
	var from := Vector2i(source.decode_s16(8), source.decode_s16(10)) * unit
	var to := Vector2i(source.decode_s16(12), source.decode_s16(14)) * unit
	var size := to - from
	if size.x <= 0 or size.y <= 0 or size.x % BLOCK or size.y % BLOCK \
			or maxi(maxi(-from.x, -from.y), maxi(to.x, to.y)) > 32767:
		error = "The size of this terrain is not valid."
		return PackedByteArray()
	_columns = size.x / BLOCK
	_rows = size.y / BLOCK
	if source.size() != 16 + _columns * _rows * (SPARSE if version == 3 else FULL):
		error = "This terrain of version %d is damaged: its length does not fit its size." % version
		return PackedByteArray()
	_source = source
	_granularity = granularity
	_strips.resize(_rows)
	var task := WorkerThreadPool.add_group_task(_sparse_row if version == 3 else _full_row, _rows, -1, true, "terrain")
	WorkerThreadPool.wait_for_group_task_completion(task)
	var result := "TERR".to_ascii_buffer()
	result.resize(16)
	result.encode_u32(4, 5)
	result.encode_s16(8, from.x)
	result.encode_s16(10, from.y)
	result.encode_s16(12, to.x)
	result.encode_s16(14, to.y)
	for strip in _strips:
		result.append_array(strip)
	_strips.clear()
	_source = PackedByteArray()
	return result


func _full_row(row: int) -> void:
	var out := PackedByteArray()
	for column in _columns:
		var at := 16 + (row * _columns + column) * FULL
		_append(out, _source.slice(at, at + FULL))
	_strips[row] = out


## Adds one full block; a layer that has the same value everywhere is stored once.
static func _append(out: PackedByteArray, block: PackedByteArray) -> void:
	var flags := 0
	var packed := PackedByteArray()
	var at := 0
	for layer in LAYER_BYTES.size():
		var bytes := block.slice(at, at + LAYER_BYTES[layer])
		at += LAYER_BYTES[layer]
		if _is_uniform(bytes, layer):
			packed.append_array(bytes.slice(0, UNIFORM_BYTES[layer]))
		else:
			packed.append_array(bytes)
			flags |= 1 << layer
	out.append(flags)
	out.append_array(packed)
	out.append_array(block.slice(at))


static func _is_uniform(bytes: PackedByteArray, layer: int) -> bool:
	if layer == 0:
		var words := bytes.to_int32_array()
		return words.count(words[0]) == words.size()
	if layer == 1 and (bytes[0] != bytes[1] or bytes[1] != bytes[2]):
		return bytes.slice(0, -3) == bytes.slice(3)
	return bytes.count(bytes[0]) == bytes.size()


## The seven channels of the five lines of points that a row of blocks needs.
func _points(row: int) -> PackedFloat32Array:
	var width := _columns * 4 + 1
	var points := PackedFloat32Array()
	points.resize(5 * width * CHANNELS)
	for line in 5:
		var y := mini(row * 4 + line, _rows * 4 - 1)
		for x in width:
			var near := mini(x, _columns * 4 - 1)
			var block := 16 + ((y / 4) * _columns + near / 4) * SPARSE
			var point := (y % 4) * 4 + near % 4
			var to := (line * width + x) * CHANNELS
			points[to] = _source.decode_s16(block + point * 2) * _granularity
			for channel in 3:
				points[to + 1 + channel] = _source[block + 48 + point * 3 + channel]
				points[to + 4 + channel] = _source[block + 96 + point + channel * 16]
	return points


func _sparse_row(row: int) -> void:
	var points := _points(row)
	var stride := (_columns * 4 + 1) * CHANNELS
	var out := PackedByteArray()
	for column in _columns:
		var block := PackedByteArray()
		block.resize(FULL)
		for channel in CHANNELS:
			_fill(block, channel, points, column * 4 * CHANNELS + channel, stride)
		var words := 16 + (row * _columns + column) * SPARSE + SPARSE - 4
		block.encode_u32(FULL - 4, _source.decode_u32(words))
		_append(out, block)
	_strips[row] = out


## One channel of one block, straight lines between its 5 x 5 points.
static func _fill(block: PackedByteArray, channel: int, points: PackedFloat32Array, first: int, stride: int) -> void:
	var start := 0
	var step := 4
	if channel in [1, 2, 3]:
		start = 1024 + channel - 1
		step = 3
	elif channel > 3:
		start = 1792 + (channel - 4) * 256
		step = 1
	var value := points[first]
	var same := true
	for line in 5:
		for x in 5:
			same = same and points[first + line * stride + x * CHANNELS] == value
	if same and value == 0.0:
		return
	for line in 4:
		for part in 4:
			var down := part * 0.25
			var to := start + (line * 4 + part) * BLOCK * step
			var above := first + line * stride
			var left := lerpf(points[above], points[above + stride], down)
			for x in 4:
				above += CHANNELS
				var right := lerpf(points[above], points[above + stride], down)
				var rise := (right - left) * 0.25
				for sample in 4:
					if channel == 0:
						block.encode_float(to, left + rise * sample)
					else:
						block[to] = int(left + rise * sample + 0.5)
					to += step
				left = right
