extends RefCounted
## Maps that the game saved as text, in the binary form that the rest of the editor
## works with. The game reads both. The two hold the same values in the same order;
## the text has a name for each, the binary form its kind and size.
##
## Nothing is guessed: a name that is not known here refuses the map.

const FIRST_VERSION := 1180
const MAX_VALUES := 65535
## Up to these versions two of the numbers stand there as the character itself.
const LAST_AS_LETTER := {"independence": 1183, "saveFlags": 1186}

enum { VOID, BOOL, CHAR, SHORT, LONG, FLOAT, POINTER = 8, VECTOR, POINTS, MATRIX = 12 }

const KINDS := {
	"abandoned": LONG, "addAmmo": FLOAT, "addHealth": FLOAT, "aiProcess": BOOL, "animStart": BOOL,
	"buildActive": BOOL, "buildCount": LONG, "buildDoneTime": FLOAT, "buildMatrix": MATRIX,
	"buildQueued": BOOL, "buildTime": FLOAT, "cargoHandle": LONG, "count": LONG, "curAmmo": FLOAT,
	"curHealth": FLOAT, "deployTimer": FLOAT, "EffectsMask": LONG, "ejectRatio": FLOAT,
	"EsoldierCount": LONG, "force": LONG, "groupNumber": CHAR, "hasEntered": BOOL, "holder": LONG,
	"I": FLOAT, "illumination": FLOAT, "independence": CHAR, "inside": BOOL, "interesting": BOOL,
	"isDamped": SHORT, "isSeen": SHORT, "IsoldierCount": LONG, "isUser": BOOL, "isVisible": SHORT,
	"k_i": FLOAT, "mass": FLOAT, "mass_inv": FLOAT, "maxAmmo": FLOAT, "maxHealth": FLOAT,
	"navHandle": LONG, "navSlot": LONG, "ownerObj": LONG, "param": LONG, "pointCount": LONG,
	"points": POINTS, "powerHandle": LONG, "priority": LONG, "saveFlags": CHAR, "saveMatrix": MATRIX,
	"saveTeam": LONG, "saveType": LONG, "scoreTimer": FLOAT, "scrapTimer": FLOAT,
	"scriptPowerOverride": LONG, "senseCount": LONG, "senseHandle": LONG, "seq_count": LONG,
	"size": LONG, "spawnHandle": LONG, "spawnTimer": FLOAT, "startMat": MATRIX, "team": CHAR,
	"transform": MATRIX, "turnOff": BOOL, "turretAligned": BOOL, "undeffloat": FLOAT,
	"upgradeHandle": LONG, "v_mag": FLOAT, "v_mag_inv": FLOAT, "value": LONG, "who": LONG,
}
## Whole numbers that the text has with the digits 0 to f.
const HEX_NUMBERS := {"seqno": LONG, "saveSeqno": LONG}
const VECTORS := ["v", "omega", "Accel"]
## `name = text`: its length, then the letters.
const STRINGS := ["msn_filename", "objClass", "curPilot", "name", "saveClass", "saveLabel", "saveName",
	"dllName", "buildClass"]
const POINTERS := ["objAddr", "where", "sObject", "path"]
## `name = 00ff00ff`: bytes, as they are.
const BYTES := ["groupTargets", "state", "pathType", "PadData", "PadData2", "Nozzle1", "Nozzle2", "Walker_IK"]
const HEADINGS := ["euler =", "undefaicmd =", "[GameObject]", "[AiMission]", "[AOIs]", "[AOI]", "[AiPaths]", ""]

var error := ""
var _lines: PackedStringArray
var _out := PackedByteArray()
var _at := 0
var _version := 0
## The name of the value before.
var _before := ""

## Why the last text map could not be read.
static var last_error := ""
static var _last_source := PackedByteArray()
static var _last_result := PackedByteArray()


## The map in its binary form: what is binary already, or is no map, comes back as it is.
static func binary(data: PackedByteArray) -> PackedByteArray:
	if not is_text(data):
		return data
	if data == _last_source:
		return _last_result
	var reader := new()
	var result: PackedByteArray = reader.read(data)
	last_error = reader.error
	if result.is_empty():
		return data
	_last_source = data
	_last_result = result
	return result


static func is_text(data: PackedByteArray) -> bool:
	var start := data.slice(0, 128).get_string_from_ascii().replace("\r", "").split("\n")
	return start.size() > 6 and start[0] == "version [1] =" and start[4] == "binarySave [1] =" and start[5] == "false"


## Empty when the map is not built as expected; `error` says why.
func read(data: PackedByteArray) -> PackedByteArray:
	error = ""
	_lines = data.get_string_from_ascii().replace("\r", "").split("\n")
	_version = _lines[1].to_int()
	if _version < FIRST_VERSION:
		return _fail("Text maps of version %d are older than this editor reads." % _version)
	var line_end := "\r\n" if data.slice(0, 20).has(13) else "\n"
	_out = (line_end.join(["version [1] =", _lines[1], "saveType [1] =", _lines[3], "binarySave [1] =", "true", ""])).to_ascii_buffer()
	_at = 6
	_before = ""
	while _at < _lines.size():
		if not _value():
			return _fail("Line %d of the text map is not known: %s" % [_at + 1, _lines[_at].left(60)])
	return _out


func _fail(message: String) -> PackedByteArray:
	error = message
	return PackedByteArray()


## The value at the current line, and on to the next one.
func _value() -> bool:
	var line := _lines[_at]
	_at += 1
	var name := ""
	var known := true
	if line.ends_with("] ="):
		var bracket := line.rfind(" [")
		name = line.substr(0, bracket).strip_edges()
		known = _numbers(name, line.substr(bracket + 2).to_int())
	elif not line in HEADINGS:
		var equals := line.find(" =")
		name = line.substr(0, equals).strip_edges()
		known = _words(name, line.substr(equals + 3))
	if not known:
		_at -= 1
	_before = name if not name.is_empty() else _before
	return known


## `name [count] =` and the values below.
func _numbers(name: String, count: int) -> bool:
	if count < 1 or count > MAX_VALUES:
		return false
	if name in VECTORS:
		return count == 1 and _named_floats(VECTOR, 3, 3)
	if name in HEX_NUMBERS:
		var number := _next()
		return count == 1 and number.is_valid_hex_number() and _whole(HEX_NUMBERS[name], number.hex_to_int())
	if not name in KINDS:
		return false
	match int(KINDS[name]):
		MATRIX:
			return count == 1 and _named_floats(MATRIX, 12, 3)
		POINTS:
			return _named_floats(POINTS, count * 2, 0)
		BOOL:
			var word := _next()
			_record(BOOL, 1)
			_out[-1] = 1 if word in ["true", "1"] else 0
			return count == 1 and word in ["true", "false", "1", "0"]
		FLOAT:
			_record(FLOAT, count * 4)
			for index in count:
				var number := _next()
				if not number.is_valid_float():
					return false
				_out.encode_float(_out.size() - (count - index) * 4, number.to_float())
			return true
		CHAR when _version <= int(LAST_AS_LETTER.get(name, 0)):
			var letter := _next()
			return count == 1 and letter.length() == 1 and _whole(CHAR, letter.unicode_at(0))
		_:
			if count == 1:
				var number := _next()
				# An area on the map has the number of its team in a wider field.
				var kind: int = LONG if name == "team" and _before == "path" else KINDS[name]
				return number.is_valid_int() and _whole(kind, number.to_int())
			_record(LONG, count * 4)
			for index in count:
				var number := _next()
				if KINDS[name] != LONG or not number.is_valid_int():
					return false
				_out.encode_u32(_out.size() - (count - index) * 4, number.to_int() & 0xffffffff)
			return true


## `name = words`
func _words(name: String, words: String) -> bool:
	if name in POINTERS:
		return words.is_valid_hex_number() and _whole(POINTER, words.hex_to_int())
	if name == "what":
		return words.length() >= 2 and words.is_valid_hex_number() and _whole(CHAR, words.left(2).hex_to_int())
	if name in BYTES:
		# Long ones go on below, without a name.
		while _at < _lines.size() and not _lines[_at].contains("=") and _lines[_at].is_valid_hex_number():
			words += _lines[_at]
			_at += 1
		var bytes := words.hex_decode()
		_record(VOID, 0)
		_out.encode_u16(_out.size() - 2, bytes.size())
		_out.append_array(bytes)
		return bytes.size() * 2 == words.length()
	if name == "g_TerrainName":
		return _letters(words, 100)
	# A mark for the start of a player has nothing but a name, in a field of its own.
	if name == "name" and _before == "transform":
		return _letters(words, 32)
	# The name of a path stands behind its length.
	if name == "label" and _before == "size":
		return _letters(words, words.length())
	if name in STRINGS or name in ["label", "GetClass()"]:
		if words.length() > 255 or not _whole(CHAR, words.length()):
			return false
		return words.is_empty() or _letters(words, words.length())
	return false


func _next() -> String:
	_at += 1
	return _lines[_at - 1] if _at <= _lines.size() else ""


## Room for a value at the end of the map.
func _record(kind: int, size: int) -> void:
	var start := _out.size()
	_out.resize(start + 3 + size)
	_out[start] = kind
	_out.encode_u16(start + 1, size)


func _whole(kind: int, number: int) -> bool:
	match kind:
		CHAR:
			_record(kind, 1)
			_out[-1] = number & 0xff
		SHORT:
			_record(kind, 2)
			_out.encode_u16(_out.size() - 2, number & 0xffff)
		_:
			_record(kind, 4)
			_out.encode_u32(_out.size() - 4, number & 0xffffffff)
	return true


func _letters(words: String, room: int) -> bool:
	_record(CHAR, room)
	var start := _out.size() - room
	for index in words.length():
		_out[start + index] = words.unicode_at(index) & 0xff
	return words.length() <= room


## Lines of `name [1] =` and a number. After every group of so many a zero follows
## in the binary form of a matrix, and a one after the last.
func _named_floats(kind: int, count: int, group: int) -> bool:
	var fourth := kind == MATRIX
	_record(kind, 64 if fourth else count * 4)
	var place := _out.size() - (64 if fourth else count * 4)
	for index in count:
		if not _next().begins_with("  "):
			return false
		var number := _next()
		if not number.is_valid_float():
			return false
		_out.encode_float(place, number.to_float())
		place += 4
		if fourth and index % group == group - 1:
			_out.encode_float(place, 1.0 if index == count - 1 else 0.0)
			place += 4
	return true
