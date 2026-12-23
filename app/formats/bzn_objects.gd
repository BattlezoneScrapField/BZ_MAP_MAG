extends RefCounted

const Layouts := preload("res://formats/bzn_layouts.gd")
const BznText := preload("res://formats/bzn_text.gd")
const MAX_RECORDS := 150_000
const MAX_OBJECTS := 8192
const MAX_LABEL_LENGTH := 64

var objects: Array[Dictionary] = []
var bytes := PackedByteArray()
var records: Array[Vector3i] = []
var count_offset := -1
var object_count := 0
var insert_offset := -1
var mission_dll := ""


## A mission DLL name read from an untrusted BZN is later joined to asset and
## map folders during compatibility/export/playtest. Accept only a plain
## filename with the normal DLL syntax, never a path, drive or traversal.
static func valid_mission_dll_name(value: Variant) -> bool:
	if not (value is String):
		return false
	var clean := String(value).strip_edges()
	if clean.is_empty():
		return true
	if clean.length() > 127 or clean.get_file() != clean or ":" in clean:
		return false
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9_][A-Za-z0-9_. -]*\\.dll$")
	return re.search(clean) != null


func read(data: PackedByteArray, version: int, stop: int) -> bool:
	objects.clear()
	records.clear()
	count_offset = -1
	object_count = 0
	insert_offset = -1
	mission_dll = ""
	data = BznText.binary(data)
	if not Layouts.supports_object_table(version) or stop <= 0 or stop > data.size():
		return false
	var header := RegEx.new()
	header.compile("^version \\[1\\] =\\r?\\n[0-9]+\\r?\\nsaveType \\[1\\] =\\r?\\n0\\r?\\nbinarySave \\[1\\] =\\r?\\ntrue\\r?\\n")
	var match_header := header.search(data.slice(0, 128).get_string_from_ascii())
	if match_header == null:
		return false
	bytes = data
	if not decode_records(match_header.get_end(), stop):
		bytes = PackedByteArray()
		return false
	var mission := read_string(0)
	var count_at := mission.y + 3
	if mission.x < 0 or not is_record(count_at, 4, 4) or not is_record(records.size() - 1, 4, 4):
		bytes = PackedByteArray()
		records.clear()
		return false
	# The GameObject stream ends immediately before the Mission section:
	# [0, 640] groupTargets -> string(dllName) -> [4, 4] number of areas -> the areas -> [4, 4] pathCount.
	var mission_at := -1
	var dll_name := ""
	# Most maps have no areas; each one has six values.
	var areas_at := records.size() - 2
	var areas := 0
	while mission_at < 0 and areas_at > count_at and is_record(areas_at, 4, 4):
		if bytes.decode_u32(records[areas_at].z) == areas:
			for candidate: int in [areas_at - 3, areas_at - 2]:
				if candidate <= count_at or not is_record(candidate, 0, 640):
					continue
				var dll := read_string(candidate + 1)
				if dll.x >= 0 and dll.y == areas_at:
					mission_at = candidate
					dll_name = string_value(dll.x) if dll.x != candidate + 1 else ""
					break
		areas += 1
		areas_at -= 6
	if mission_at < 0:
		bytes = PackedByteArray()
		records.clear()
		return false
	mission_dll = dll_name.strip_edges()
	insert_offset = records[mission_at].z - 3
	count_offset = records[count_at].z
	object_count = bytes.decode_u32(count_offset)
	if object_count > MAX_OBJECTS or insert_offset <= count_offset:
		bytes = PackedByteArray()
		records.clear()
		return false
	for index in range(count_at + 1, mission_at):
		if objects.size() >= object_count:
			break
		var item := read_object(index)
		if not item.is_empty():
			if not objects.is_empty():
				objects[objects.size() - 1]["end"] = item["start"]
			objects.append(item)
	if not objects.is_empty():
		objects[objects.size() - 1]["end"] = insert_offset
	bytes = PackedByteArray()
	records.clear()
	if objects.size() != object_count:
		objects.clear()
		object_count = 0
		return false
	return true


func decode_records(start: int, stop: int) -> bool:
	var offset := start
	while offset + 3 <= stop and records.size() < MAX_RECORDS:
		var tag := bytes[offset]
		var size := bytes.decode_u16(offset + 1)
		var begin := offset + 3
		if tag > 14 or begin + size > stop:
			return false
		if tag == 13:
			var null_at := bytes.find(0, begin)
			if null_at < begin or null_at >= begin + size:
				return false
			size = null_at - begin + 1
		records.append(Vector3i(tag, size, begin))
		offset = begin + size
	return offset == stop


func is_record(index: int, tag: int, size: int) -> bool:
	return index >= 0 and index < records.size() and records[index].x == tag and records[index].y == size


func read_string(index: int) -> Vector2i:
	if not is_record(index, 2, 1):
		return Vector2i(-1, index)
	var length := bytes[records[index].z]
	if is_record(index + 1, 2, length):
		return Vector2i(index + 1, index + 2)
	if length == 0:
		return Vector2i(index, index + 1)
	return Vector2i(-1, index)


func string_value(index: int) -> String:
	var record := records[index]
	return bytes.slice(record.z, record.z + record.y).get_string_from_ascii()


func vector_at(offset: int) -> Vector3:
	return Vector3(bytes.decode_float(offset), bytes.decode_float(offset + 4), bytes.decode_float(offset + 8))


func read_object(index: int) -> Dictionary:
	var start := records[index].z - 3
	var class_record := read_string(index)
	var cursor := class_record.y
	if class_record.x < 0 or not is_record(cursor, 4, 4):
		return {}
	var odf := string_value(class_record.x)
	if odf.is_empty() or odf.length() > 127 or odf.get_file() != odf or ":" in odf:
		return {}
	var sequence := bytes.decode_u32(records[cursor].z)
	cursor += 1
	if not is_record(cursor, 2, 1) and not is_record(cursor, 4, 4):
		return {}
	var team_record := records[cursor]
	var team := bytes[team_record.z] if team_record.y == 1 else bytes.decode_u32(team_record.z)
	cursor += 1
	var label := ""
	if not (sequence & 0x800000):
		var found := read_string(cursor)
		if found.x < 0:
			return {}
		label = string_value(found.x)
		cursor = found.y
	if not is_record(cursor, 1, 1) or not is_record(cursor + 1, 8, 4) or not is_record(cursor + 2, 12, 64):
		return {}
	var flag1 := bytes[records[cursor].z]
	var flag8 := bytes.decode_u32(records[cursor + 1].z)
	var position_at := records[cursor + 2].z
	var placement := Transform3D(Basis(vector_at(position_at), vector_at(position_at + 16), vector_at(position_at + 32)), vector_at(position_at + 48))
	if not placement.is_finite():
		return {}
	return {"odf": odf, "label": label, "team": team, "sequence": sequence, "transform": placement,
		"position_offset": position_at + 48, "matrix_offset": position_at, "start": start,
		"end": 0, "flag1": flag1, "flag8": flag8, "team_is_byte": team_record.y == 1}


static func fields(entry: Dictionary) -> Dictionary:
	return {"odf": entry["odf"], "label": entry["label"], "team": entry["team"], "sequence": entry["sequence"], "transform": entry["transform"]}


static func u16(value: int) -> PackedByteArray:
	var payload := PackedByteArray()
	payload.resize(2)
	payload.encode_u16(0, value)
	return payload


static func u32(value: int) -> PackedByteArray:
	var payload := PackedByteArray()
	payload.resize(4)
	payload.encode_u32(0, value)
	return payload


static func tag_record(tag: int, payload: PackedByteArray) -> PackedByteArray:
	var result := PackedByteArray([tag])
	result.append_array(u16(payload.size()))
	result.append_array(payload)
	return result


static func string_record(label: String) -> PackedByteArray:
	var payload: PackedByteArray = label.to_ascii_buffer()
	var result := PackedByteArray([2, 1, 0, payload.size()])
	result.append(2)
	result.append_array(u16(payload.size()))
	result.append_array(payload)
	return result


static func write_transform(data: PackedByteArray, matrix_offset: int, origin_offset: int, transform: Transform3D) -> void:
	for axis in 3:
		var vector: Vector3 = transform.basis.x if axis == 0 else (transform.basis.y if axis == 1 else transform.basis.z)
		var at: int = matrix_offset + axis * 16
		data.encode_float(at, vector.x)
		data.encode_float(at + 4, vector.y)
		data.encode_float(at + 8, vector.z)
	data.encode_float(origin_offset, transform.origin.x)
	data.encode_float(origin_offset + 4, transform.origin.y)
	data.encode_float(origin_offset + 8, transform.origin.z)


static func build_block(source: PackedByteArray, entry: Dictionary, sequence: int, label: String, transform: Transform3D, pointer_id: int = -1, odf_override: String = "", team_override: int = -1) -> PackedByteArray:
	var use_odf := odf_override if not odf_override.is_empty() else String(entry["odf"])
	var result := string_record(use_odf)
	result.append_array(tag_record(4, u32(sequence)))
	var team: int = team_override if team_override >= 0 else int(entry["team"])
	if entry["team_is_byte"]:
		result.append_array(tag_record(2, PackedByteArray([team & 0xff])))
	else:
		result.append_array(tag_record(4, u32(team)))
	if not (sequence & 0x800000):
		result.append_array(string_record(label))
	var flag1: PackedByteArray = PackedByteArray()
	flag1.resize(1)
	flag1[0] = entry["flag1"]
	result.append_array(tag_record(1, flag1))
	var ptr_id := pointer_id if pointer_id > 0 else int(entry["flag8"])
	result.append_array(tag_record(8, u32(ptr_id)))
	var matrix: PackedByteArray = source.slice(entry["matrix_offset"], entry["matrix_offset"] + 64)
	write_transform(matrix, 0, 48, transform)
	result.append(12)
	result.append_array(u16(64))
	result.append_array(matrix)
	result.append_array(source.slice(entry["matrix_offset"] + 64, entry["end"]))
	return result


static func build_spawnpoint_block(sequence: int, transform: Transform3D, pointer_id: int, team: int = 0, label: String = "") -> PackedByteArray:
	var result := string_record("pspwn_1")
	var seq := (sequence & ~0x800000) if not label.is_empty() else (sequence | 0x800000)
	result.append_array(tag_record(4, u32(seq)))
	result.append_array(tag_record(2, PackedByteArray([team & 0xff])))
	if not label.is_empty():
		result.append_array(string_record(label))
	result.append_array(tag_record(1, PackedByteArray([0])))
	result.append_array(tag_record(8, u32(pointer_id)))
	var matrix := PackedByteArray()
	matrix.resize(64)
	matrix.encode_float(0, 1.0)
	matrix.encode_float(20, 1.0)
	matrix.encode_float(40, 1.0)
	matrix.encode_float(60, 1.0)
	write_transform(matrix, 0, 48, transform)
	result.append(12)
	result.append_array(u16(64))
	result.append_array(matrix)
	var spawn_tail := PackedByteArray()
	spawn_tail.resize(32)
	var prefix := "Spawn".to_ascii_buffer()
	for i in prefix.size():
		spawn_tail[i] = prefix[i]
	var root_str := "myroot".to_ascii_buffer()
	for i in root_str.size():
		spawn_tail[6 + i] = root_str[i]
	spawn_tail[31] = 2
	result.append_array(tag_record(2, spawn_tail))
	return result


## Strictly verified class-specific native BZN object builders for BZCC 2.0.185
## binary layouts (1192 / 1196). Every entry's record structure and physics
## parameters are derived from direct differential binary inspection of Stock
## BZCC 2.0.185 maps (plgr.bzn 1192, st_dunes.bzn 1187, braveliltoaster.bzn 1196).
## NEVER synthesize unverified classes with a generic blob.
const VERIFIED_NATIVE_CLASSES := {
	"pspwn_1": {
		"odf": "pspwn_1",
		"builder": "spawnpnt",
		"classLabel": "spawnpnt",
		"displayName": "Spawn Point",
		"category": "Mission",
		"faction": "Neutral",
		"defaultTeam": 0,
		"unitName": "Spawn",
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "SPAWN_VERIFIED",
		"evidence": "Stock st_dunes.bzn / native 1192 Stock Strategy & Instant Playtest",
	},
	"uepool01": {
		"odf": "uepool01",
		"builder": "deposit_building",
		"classLabel": "deposit",
		"displayName": "Biometal Pool",
		"category": "Resource",
		"faction": "Neutral",
		"defaultTeam": 0,
		"unitName": "Biometal Pool",
		"mass": 439800.0,
		"inertia": 90890000.0,
		"powerFlags": 0,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "VISUAL_PLACEMENT_VERIFIED",
		"evidence": "Stock st_dunes.bzn + Brave 1196 25-record Building/deposit tail; BZCC 2.0.185 Playtest & visual verification 2026-11-22",
	},
	"npscrx": {
		"odf": "npscrx",
		"builder": "scrap",
		"classLabel": "scrap",
		"displayName": "Loose Scrap",
		"category": "Resource",
		"faction": "Neutral",
		"defaultTeam": 0,
		"unitName": "Scrap",
		"mass": 35.98,
		"inertia": 8.543,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "VISUAL_PLACEMENT_VERIFIED",
		"evidence": "Stock st_dunes.bzn + Brave 1196 24-record Scrap tail; BZCC 2.0.185 Playtest & visual verification 2026-11-22",
	},
	"morock03": {
		"odf": "morock03",
		"builder": "i76building",
		"classLabel": "I76Building",
		"displayName": "Big Rock",
		"category": "Prop",
		"faction": "Neutral",
		"defaultTeam": 0,
		"unitName": "Big Rock",
		"mass": 199800.0,
		"inertia": 10490000.0,
		"powerFlags": 0,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "VISUAL_PLACEMENT_VERIFIED",
		"evidence": "Stock st_dunes.bzn + Brave 1196 25-record I76Building tail; BZCC 2.0.185 Playtest & visual verification 2026-11-22",
	},
	"mograss02": {
		"odf": "mograss02",
		"builder": "i76building",
		"classLabel": "I76Building",
		"displayName": "Grass",
		"category": "Prop",
		"faction": "Neutral",
		"defaultTeam": 0,
		"unitName": "Tree",
		"mass": 760052.0,
		"inertia": 105467664.0,
		"powerFlags": 0,
		"versions": [1196],
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "NOT_RUN",
		"gameplayBehavior": "NOT_RUN",
		"evidence": "Brave Lil Toaster 1196 279-byte I76Building record; from-scratch rebuild is byte-identical inside the record boundary in compatibility_truth.gd (T-99); engine load and runtime appearance not witnessed",
	},
	"ibpgen": {
		"odf": "ibpgen",
		"builder": "powerplant_building",
		"classLabel": "powerplant",
		"displayName": "ISDF Power Generator",
		"category": "Building",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Power",
		"mass": 2053000.0,
		"inertia": 503000000.0,
		"powerFlags": 1,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "POWER_GRID_AND_TEAM_VERIFIED",
		"evidence": "Stock plgr.bzn 1192 25-record powerplant tail; BZCC 2.0.185 Playtest (+2 team-1 power) 2026-11-22",
	},
	"iblite": {
		"odf": "iblite",
		"builder": "i76sign_building",
		"classLabel": "i76sign",
		"displayName": "ISDF Light Post",
		"category": "Prop",
		"faction": "ISDF",
		"defaultTeam": 0,
		"unitName": "Light",
		"mass": 741.9,
		"inertia": 922.8,
		"powerFlags": 0,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "VISUAL_PLACEMENT_VERIFIED",
		"evidence": "Stock plgr.bzn 1192 25-record i76sign tail; BZCC 2.0.185 Playtest & visual verification 2026-11-22",
	},
	"morock01": {
		"odf": "morock01",
		"builder": "i76building",
		"classLabel": "I76Building",
		"displayName": "Giant Rock",
		"category": "Prop",
		"faction": "Neutral",
		"defaultTeam": 0,
		"unitName": "Big Rock",
		"mass": 1964670.88,
		"inertia": 450801568.0,
		"powerFlags": 0,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "VISUAL_PLACEMENT_VERIFIED",
		"evidence": "0-byte-diff vs Brave 1196; BZCC 2.0.185 Playtest & visual verification 2026-11-22",
	},
	"mopalm02": {
		"odf": "mopalm02",
		"builder": "i76building",
		"classLabel": "I76Building",
		"displayName": "Palm Tree",
		"category": "Prop",
		"faction": "Neutral",
		"defaultTeam": 0,
		"unitName": "Tree",
		"mass": 3803541.0,
		"inertia": 1298955264.0,
		"powerFlags": 0,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "VISUAL_PLACEMENT_VERIFIED",
		"evidence": "0-byte-diff vs Brave 1196; BZCC 2.0.185 Playtest & visual verification 2026-11-22",
	},
	"ibsbay": {
		"odf": "ibsbay",
		"builder": "building_25",
		"classLabel": "supplydepot",
		"displayName": "ISDF Service Bay",
		"category": "Building",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Service Bay",
		"mass": 11059936.0,
		"inertia": 9866676224.0,
		"powerFlags": 3,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "POWER_GRID_AND_TEAM_VERIFIED",
		"evidence": "0-byte-diff vs Stock plgr.bzn 1192; BZCC 2.0.185 Playtest (-1 team-1 power & repair pad) 2026-11-22",
	},
	"ibtcen": {
		"odf": "ibtcen",
		"builder": "building_25",
		"classLabel": "techcenter",
		"displayName": "ISDF Tech Center",
		"category": "Building",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Tech Center",
		"mass": 3244487.75,
		"inertia": 1742606592.0,
		"powerFlags": 1,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "POWER_GRID_AND_TEAM_VERIFIED",
		"evidence": "0-byte-diff vs Stock plgr.bzn 1192; BZCC 2.0.185 Playtest (-2 team-1 power) 2026-11-22",
	},
	"ibtrain": {
		"odf": "ibtrain",
		"builder": "building_25",
		"classLabel": "barracks",
		"displayName": "ISDF Training Facility",
		"category": "Building",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Training Fac.",
		"mass": 3244038.0,
		"inertia": 1742342400.0,
		"powerFlags": 1,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "POWER_GRID_AND_TEAM_VERIFIED",
		"evidence": "0-byte-diff vs Stock plgr.bzn 1192; BZCC 2.0.185 Playtest (-2 team-1 power) 2026-11-22",
	},
	"ibwseg": {
		"odf": "ibwseg",
		"builder": "i76building",
		"classLabel": "I76Building",
		"displayName": "ISDF Wall Segment",
		"category": "Prop",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Wall",
		"mass": 215979.3,
		"inertia": 28647160.0,
		"powerFlags": 0,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "VISUAL_PLACEMENT_VERIFIED",
		"evidence": "0-byte-diff vs Stock plgr.bzn 1192; BZCC 2.0.185 Playtest & visual verification 2026-11-22",
	},
	"ibwstr": {
		"odf": "ibwstr",
		"builder": "i76building",
		"classLabel": "I76Building",
		"displayName": "ISDF Wall Strut",
		"category": "Prop",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Wall Strut",
		"mass": 549425.38,
		"inertia": 51400796.0,
		"powerFlags": 0,
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "ENGINE_LOAD_VERIFIED",
		"gameplayBehavior": "VISUAL_PLACEMENT_VERIFIED",
		"evidence": "0-byte-diff vs Stock plgr.bzn 1192; BZCC 2.0.185 Playtest & visual verification 2026-11-22",
	},
	"ibgtow": {
		"odf": "ibgtow",
		"builder": "turret",
		"classLabel": "turret",
		"displayName": "ISDF Gun Tower",
		"category": "Defence",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Gun Tower",
		"mass": 1774993.75,
		"inertia": 416851008.0,
		"powerFlags": 1,
		"versions": [1192],
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "NOT_RUN",
		"gameplayBehavior": "NOT_RUN",
		"evidence": "Stock plgr.bzn 1192 genuine turret record (313 B, direct differential tail walk); from-scratch rebuild byte-identical in compatibility_truth.gd T-213 (NS15 cc-resolve); engine load and runtime behavior not witnessed (native run needs explicit operator authorization)",
	},
	"ibgtoww1": {
		"odf": "ibgtoww1",
		"builder": "turret",
		"classLabel": "turret",
		"displayName": "ISDF Gun Tower Mk2",
		"category": "Defence",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Gun Tower",
		"mass": 2563827.5,
		"inertia": 780746688.0,
		"powerFlags": 1,
		"versions": [1192],
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "NOT_RUN",
		"gameplayBehavior": "NOT_RUN",
		"evidence": "Stock plgr.bzn 1192 genuine turret record (315 B, direct differential tail walk); from-scratch rebuild byte-identical in compatibility_truth.gd T-213 (NS15 cc-resolve); engine load and runtime behavior not witnessed (native run needs explicit operator authorization)",
	},
	"ivmbike": {
		"odf": "ivmbike",
		"builder": "wingman",
		"classLabel": "wingman",
		"displayName": "Mortar Bike",
		"category": "Vehicle",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Mortar Bike",
		"mass": 1742.46276855469,
		"inertiaA": 101995.9453125,
		"inertiaB": 5631.21484375,
		"healthPool": 1000.0,
		"energyPool": 1000.0,
		"thirdPool": 3.0,
		"powerFlags": 3,
		"trailByte": 4,
		"vectorsHex": ["aa0020345578243700000000", "000000000000000090a8be2a", "000020acd1ff472b00000000"],
		"versions": [1192],
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "NOT_RUN",
		"gameplayBehavior": "NOT_RUN",
		"evidence": "Stock plgr.bzn 1192 genuine wingman record (321 B, differential tail walk NS17 T-248); from-scratch rebuild byte-identical in compatibility_truth.gd; engine load/behavior NOT_RUN (native run needs explicit operator authorization)",
	},
	"ivmisl": {
		"odf": "ivmisl",
		"builder": "wingman",
		"classLabel": "wingman",
		"displayName": "Missile Scout",
		"category": "Vehicle",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Missile Scout",
		"mass": 13666.5419921875,
		"inertiaA": 50705.52734375,
		"inertiaB": 169041.6875,
		"healthPool": 2500.0,
		"energyPool": 2500.0,
		"thirdPool": 1.0,
		"powerFlags": 3,
		"trailByte": 5,
		"vectorsHex": ["9fff9fb43a6ba5b700000000", "0000000000000000768efbaa", "00000000ffff47b800000000"],
		"versions": [1192],
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "NOT_RUN",
		"gameplayBehavior": "NOT_RUN",
		"evidence": "Stock plgr.bzn 1192 genuine wingman record (322 B, differential tail walk NS17 T-248); from-scratch rebuild byte-identical in compatibility_truth.gd; engine load/behavior NOT_RUN (native run needs explicit operator authorization)",
	},
	"ivscout": {
		"odf": "ivscout",
		"builder": "wingman",
		"classLabel": "wingman",
		"displayName": "Scout",
		"category": "Vehicle",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Scout",
		"mass": 5725.951171875,
		"inertiaA": 279101.90625,
		"inertiaB": 39265.48046875,
		"healthPool": 1500.0,
		"energyPool": 1500.0,
		"thirdPool": 1.0,
		"powerFlags": 3,
		"trailByte": 9,
		"vectorsHex": ["37002034da3c70b600000000", "00000000000000002a15d329", "000080aafeffbfb600000000"],
		"versions": [1192],
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "NOT_RUN",
		"gameplayBehavior": "NOT_RUN",
		"evidence": "Stock plgr.bzn 1192 genuine wingman record (315 B, differential tail walk NS17 T-248); from-scratch rebuild byte-identical in compatibility_truth.gd; engine load/behavior NOT_RUN (native run needs explicit operator authorization)",
	},
	"ivtank": {
		"odf": "ivtank",
		"builder": "wingman",
		"classLabel": "wingman",
		"displayName": "Sabre",
		"category": "Vehicle",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Sabre",
		"mass": 13076.2099609375,
		"inertiaA": 59181.0,
		"inertiaB": 144904.8125,
		"healthPool": 2200.0,
		"energyPool": 2200.0,
		"thirdPool": 5.0,
		"powerFlags": 3,
		"trailByte": 255,
		"vectorsHex": ["f800a0b410b98d3700000000", "0000000000000000801e53aa", "0000002b0100383800000000"],
		"versions": [1192],
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "NOT_RUN",
		"gameplayBehavior": "NOT_RUN",
		"evidence": "Stock plgr.bzn 1192 genuine wingman record (314 B, differential tail walk NS17 T-248); from-scratch rebuild byte-identical in compatibility_truth.gd; engine load/behavior NOT_RUN (native run needs explicit operator authorization)",
	},
	"ivintc": {
		"odf": "ivintc",
		"builder": "wingman",
		"classLabel": "wingman",
		"displayName": "Interceptor",
		"category": "Vehicle",
		"faction": "ISDF",
		"defaultTeam": 1,
		"unitName": "Interceptor",
		"mass": 16519.3828125,
		"inertiaA": 23158.13671875,
		"inertiaB": 219474.859375,
		"healthPool": 2000.0,
		"energyPool": 2000.0,
		"thirdPool": 0.0,
		"powerFlags": 3,
		"trailByte": 255,
		"vectorsHex": ["700120345d1d353800000000", "0000000000000000db33c62f", "0000a6ad00004eb900000000"],
		"versions": [1192],
		"binaryMatch": "BINARY_DIFF_VERIFIED",
		"engineLoad": "NOT_RUN",
		"gameplayBehavior": "NOT_RUN",
		"evidence": "Stock plgr.bzn 1192 genuine wingman record (320 B, differential tail walk NS17 T-248); from-scratch rebuild byte-identical in compatibility_truth.gd; engine load/behavior NOT_RUN (native run needs explicit operator authorization)",
	},
}


static func f32(value: float) -> PackedByteArray:
	var payload := PackedByteArray()
	payload.resize(4)
	payload.encode_float(0, value)
	return payload


static func native_class_spec(odf: String) -> Dictionary:
	var stem := odf.strip_edges().get_file().to_lower()
	if stem.ends_with(".odf"):
		stem = stem.substr(0, stem.length() - 4)
	return VERIFIED_NATIVE_CLASSES.get(stem, {})


static func supports_native_new_class(odf: String, bzn_version: int) -> bool:
	var spec := native_class_spec(odf)
	if spec.is_empty():
		return false
	var versions: Array = spec.get("versions", [1192, 1196])
	return versions.has(bzn_version)


static func _build_common_header(odf: String, sequence: int, label: String, transform: Transform3D, pointer_id: int, team: int) -> PackedByteArray:
	var result := string_record(odf)
	var seq := (sequence & ~0x800000) if not label.is_empty() else (sequence | 0x800000)
	result.append_array(tag_record(4, u32(seq)))
	result.append_array(tag_record(2, PackedByteArray([clampi(team, 0, 15) & 0xff])))
	if not label.is_empty():
		result.append_array(string_record(label))
	result.append_array(tag_record(1, PackedByteArray([0])))
	result.append_array(tag_record(8, u32(pointer_id)))
	var matrix := PackedByteArray()
	matrix.resize(64)
	matrix.encode_float(0, 1.0)
	matrix.encode_float(20, 1.0)
	matrix.encode_float(40, 1.0)
	matrix.encode_float(60, 1.0)
	write_transform(matrix, 0, 48, transform)
	result.append(12)
	result.append_array(u16(64))
	result.append_array(matrix)
	return result


static func _build_gameobject_body_tail(unit_name: String, mass: float, inertia: float, power_flags: int, include_building_byte: bool, bzn_version: int) -> PackedByteArray:
	var tail := PackedByteArray()
	if include_building_byte:
		tail.append_array(tag_record(2, PackedByteArray([0])))
	var inv_mass := 1.0 / maxf(mass, 0.0001)
	var inv_inertia := 1.0 / maxf(inertia, 0.0001)
	tail.append_array(tag_record(5, f32(1.0)))
	tail.append_array(tag_record(5, f32(mass)))
	tail.append_array(tag_record(5, f32(inv_mass)))
	tail.append_array(tag_record(5, f32(0.0)))
	tail.append_array(tag_record(5, f32(1e30)))
	tail.append_array(tag_record(5, f32(inertia)))
	tail.append_array(tag_record(5, f32(inv_inertia)))
	var zero_vec := PackedByteArray()
	zero_vec.resize(12)
	for _i in 3:
		tail.append_array(tag_record(9, zero_vec))
	tail.append_array(string_record(unit_name))
	tail.append_array(tag_record(2, PackedByteArray([0x6c])))
	tail.append_array(tag_record(3, PackedByteArray([0xff, 0xff])))
	tail.append_array(tag_record(4, u32(65535)))
	tail.append_array(tag_record(3, u16(power_flags)))
	var trail_byte := 0x00 if bzn_version >= 1196 else 0xff
	tail.append_array(tag_record(2, PackedByteArray([trail_byte])))
	tail.append_array(tag_record(4, u32(0)))
	tail.append_array(tag_record(2, PackedByteArray([0])))
	tail.append_array(tag_record(4, u32(0)))
	tail.append_array(tag_record(8, u32(0)))
	tail.append_array(tag_record(4, u32(0)))
	tail.append_array(tag_record(1, PackedByteArray([0])))
	tail.append_array(tag_record(2, PackedByteArray([1])))
	return tail


static func build_native_class_block(odf: String, sequence: int, label: String, transform: Transform3D, pointer_id: int, team: int = 0, bzn_version: int = 1192) -> PackedByteArray:
	if not supports_native_new_class(odf, bzn_version) or pointer_id <= 0:
		return PackedByteArray()
	var spec := native_class_spec(odf)
	var builder := String(spec.get("builder", ""))
	var canonical_odf := String(spec.get("odf", odf.strip_edges()))
	if builder == "spawnpnt":
		return build_spawnpoint_block(sequence, transform, pointer_id, team, label)
	if builder in ["deposit_building", "i76building", "powerplant_building", "i76sign_building", "building_25"]:
		var out := _build_common_header(canonical_odf, sequence, label, transform, pointer_id, team)
		out.append_array(_build_gameobject_body_tail(
			String(spec["unitName"]),
			float(spec["mass"]),
			float(spec["inertia"]),
			int(spec.get("powerFlags", 0)),
			true,
			bzn_version
		))
		return out
	if builder == "scrap":
		var out := _build_common_header(canonical_odf, sequence, label, transform, pointer_id, team)
		out.append_array(_build_gameobject_body_tail(
			String(spec["unitName"]),
			float(spec["mass"]),
			float(spec["inertia"]),
			0,
			false,
			bzn_version
		))
		return out
	if builder == "turret":
		return _build_turret_block(spec, canonical_odf, sequence, label, transform, pointer_id, team, bzn_version)
	if builder == "wingman":
		return _build_wingman_block(spec, canonical_odf, sequence, label, transform, pointer_id, team, bzn_version)
	return PackedByteArray()


## Wingman (craft) body tail (NS17 T-248). Derived by differential walk of
## the five genuine Stock plgr.bzn 1192 records (ivmbike/ivmisl/ivscout/
## ivtank/ivintc, 314-322 B): prologue (4,4)=0, three (5,4) floats
## (health/ammo/third pools, per-stem), (2,1)=6 pilot-name LENGTH byte,
## (2,6) "ispilo" pilot string, then the mass block with TWO inertia
## values (1.0, mass, 1/mass, 1/A, A, B, 1/B), three NON-zero (9,12)
## vectors (replayed byte-exact per stem via vectorsHex until their
## fields get semantics), name string, the shared 0x6c flag block with
## powerFlags=3, a per-stem trail byte (4/5/9/255/255), zeros, pointer
## slot, ending (1,1)=1,(2,1)=1. 1192-only; engine load NOT_RUN.
static func _build_wingman_block(spec: Dictionary, canonical_odf: String, sequence: int, label: String, transform: Transform3D, pointer_id: int, team: int, bzn_version: int) -> PackedByteArray:
	var out := _build_common_header(canonical_odf, sequence, label, transform, pointer_id, team)
	var mass := float(spec["mass"])
	var inertia_a := float(spec["inertiaA"])
	var inertia_b := float(spec["inertiaB"])
	out.append_array(tag_record(4, u32(0)))
	out.append_array(tag_record(5, f32(float(spec.get("healthPool", 0.0)))))
	out.append_array(tag_record(5, f32(float(spec.get("energyPool", 0.0)))))
	out.append_array(tag_record(5, f32(float(spec.get("thirdPool", 0.0)))))
	var pilot := "ispilo"
	out.append_array(tag_record(2, PackedByteArray([pilot.length()])))
	out.append_array(tag_record(2, pilot.to_ascii_buffer()))
	var inv_mass := 1.0 / maxf(mass, 0.0001)
	out.append_array(tag_record(5, f32(1.0)))
	out.append_array(tag_record(5, f32(mass)))
	out.append_array(tag_record(5, f32(inv_mass)))
	out.append_array(tag_record(5, f32(1.0 / maxf(inertia_a, 0.0001))))
	out.append_array(tag_record(5, f32(inertia_a)))
	out.append_array(tag_record(5, f32(inertia_b)))
	out.append_array(tag_record(5, f32(1.0 / maxf(inertia_b, 0.0001))))
	var vectors_hex: Array = spec.get("vectorsHex", [])
	for vh in vectors_hex:
		var payload := PackedByteArray()
		var hex_text := String(vh)
		for i in range(0, hex_text.length(), 2):
			payload.append(hex_text.substr(i, 2).hex_decode()[0])
		out.append_array(tag_record(9, payload))
	out.append_array(string_record(String(spec["unitName"])))
	out.append_array(tag_record(2, PackedByteArray([0x6c])))
	out.append_array(tag_record(3, PackedByteArray([0xff, 0xff])))
	out.append_array(tag_record(4, u32(65535)))
	out.append_array(tag_record(3, u16(int(spec.get("powerFlags", 0)))))
	var trail_byte := clampi(int(spec.get("trailByte", 0xff)), 0, 255)
	out.append_array(tag_record(2, PackedByteArray([trail_byte])))
	out.append_array(tag_record(4, u32(0)))
	out.append_array(tag_record(2, PackedByteArray([0])))
	out.append_array(tag_record(4, u32(0)))
	out.append_array(tag_record(8, u32(0)))
	out.append_array(tag_record(4, u32(0)))
	out.append_array(tag_record(1, PackedByteArray([1])))
	out.append_array(tag_record(2, PackedByteArray([1])))
	return out


## Turret body tail (NS15 cc-resolve, T-213). Derived by direct differential
## walk of the genuine Stock plgr.bzn 1192 turret records (ibgtow 313 B,
## ibgtoww1 315 B): the verified GameObject float/vector block is preceded
## by a turret prologue — (2,1)=0 building byte, (4,4)=0, then three
## (5,4) floats (health pool / energy pool / zero, all 10000.0 / 10000.0 /
## 0.0 in both genuine records), a (2,1)=0 byte — and followed by the
## standard flag block with three turret differences: the name tag byte is
## 0x4c (76) instead of 0x6c (108), the post-trail (4,4) slots carry
## (1, 17) instead of (0, 0), and the record ends with (1,1)=1,(2,1)=1
## instead of (1,1)=0,(2,1)=1. Every other record (mass/inertia block,
## vectors, name string, 0xffff pair, power flags, trail byte, zeros,
## pointer slot) matches _build_gameobject_body_tail exactly, so the
## turret tail is built by composing that block between the prologue and
## the turret-specific suffix rather than duplicating the float math.
static func _build_turret_block(spec: Dictionary, canonical_odf: String, sequence: int, label: String, transform: Transform3D, pointer_id: int, team: int, bzn_version: int) -> PackedByteArray:
	var out := _build_common_header(canonical_odf, sequence, label, transform, pointer_id, team)
	var mass := float(spec["mass"])
	var inertia := float(spec["inertia"])
	var power_flags := int(spec.get("powerFlags", 0))
	# Turret prologue: building byte, (4,4) zero, health/energy/zero floats,
	# (2,1) zero byte. Health/energy values are replayed from the genuine
	# records via spec fields when present, defaulting to the witnessed
	# 10000.0 / 10000.0 / 0.0 triple.
	out.append_array(tag_record(2, PackedByteArray([0])))
	out.append_array(tag_record(4, u32(0)))
	out.append_array(tag_record(5, f32(float(spec.get("healthPool", 10000.0)))))
	out.append_array(tag_record(5, f32(float(spec.get("energyPool", 10000.0)))))
	out.append_array(tag_record(5, f32(0.0)))
	out.append_array(tag_record(2, PackedByteArray([0])))
	# Shared GameObject mass/inertia/vector block (no building byte here --
	# the prologue already emitted it).
	var inv_mass := 1.0 / maxf(mass, 0.0001)
	var inv_inertia := 1.0 / maxf(inertia, 0.0001)
	out.append_array(tag_record(5, f32(1.0)))
	out.append_array(tag_record(5, f32(mass)))
	out.append_array(tag_record(5, f32(inv_mass)))
	out.append_array(tag_record(5, f32(0.0)))
	out.append_array(tag_record(5, f32(1e30)))
	out.append_array(tag_record(5, f32(inertia)))
	out.append_array(tag_record(5, f32(inv_inertia)))
	var zero_vec := PackedByteArray()
	zero_vec.resize(12)
	for _i in 3:
		out.append_array(tag_record(9, zero_vec))
	out.append_array(string_record(String(spec["unitName"])))
	# Turret flag block: name byte 0x4c and the (1, 17) post-trail pair are
	# the witnessed turret differences from the building tail.
	out.append_array(tag_record(2, PackedByteArray([0x4c])))
	out.append_array(tag_record(3, PackedByteArray([0xff, 0xff])))
	out.append_array(tag_record(4, u32(65535)))
	out.append_array(tag_record(3, u16(power_flags)))
	var trail_byte := 0x00 if bzn_version >= 1196 else 0xff
	out.append_array(tag_record(2, PackedByteArray([trail_byte])))
	out.append_array(tag_record(4, u32(1)))
	out.append_array(tag_record(2, PackedByteArray([17])))
	out.append_array(tag_record(4, u32(0)))
	out.append_array(tag_record(8, u32(0)))
	out.append_array(tag_record(4, u32(0)))
	out.append_array(tag_record(1, PackedByteArray([1])))
	out.append_array(tag_record(2, PackedByteArray([1])))
	return out


static func patch_mission_dll(source: PackedByteArray, insert_offset: int, table_start: int, new_dll: String) -> PackedByteArray:
	# Between insert_offset and table_start: [0, 640] groupTargets (643 bytes) -> string(dllName)
	# -> [4, 4] number of areas -> the areas -> [4, 4] pathCount.
	var dll_start := insert_offset + 643
	if insert_offset < 0 or table_start > source.size() or dll_start + 4 + 14 > table_start:
		return PackedByteArray()
	if source[insert_offset] != 0 or source.decode_u16(insert_offset + 1) != 640:
		return PackedByteArray()
	if source[dll_start] != 2 or source.decode_u16(dll_start + 1) != 1:
		return PackedByteArray()
	var length := source[dll_start + 3]
	var dll_end := dll_start + 4
	if source[dll_end] == 2 and source.decode_u16(dll_end + 1) == length:
		dll_end += 3 + length
	elif length > 0:
		return PackedByteArray()
	if dll_end + 14 > table_start or source[dll_end] != 4 or source.decode_u16(dll_end + 1) != 4:
		return PackedByteArray()
	var clean_dll := new_dll.strip_edges()
	if not valid_mission_dll_name(clean_dll):
		return PackedByteArray()
	var encoded_dll := PackedByteArray([2, 1, 0, 0]) if clean_dll.is_empty() else string_record(clean_dll)
	var result := PackedByteArray()
	result.append_array(source.slice(0, dll_start))
	result.append_array(encoded_dll)
	result.append_array(source.slice(dll_end))
	return result


static func patch_objects(source: PackedByteArray, entries: Array[Dictionary], transforms: Dictionary,
		removals: Array, insert_blocks: Array, count_offset: int, insert_offset: int, label_edits: Dictionary = {}, odf_edits: Dictionary = {}) -> Dictionary:
	if count_offset < 0 or insert_offset <= 0 or insert_offset + 7 > source.size() or count_offset + 4 > insert_offset:
		return {}
	var result := PackedByteArray()
	var cursor := 0
	var shift := 0
	var removed := {}
	for index in removals:
		if not (index is int) or index < 0 or index >= entries.size():
			return {}
		removed[index] = true
	for index in entries.size():
		var entry: Dictionary = entries[index]
		if removed.has(index):
			var rem_start: int = int(entry["start"])
			var rem_end: int = int(entry["end"])
			if rem_start < cursor or rem_end <= rem_start or rem_end > insert_offset:
				return {}
			result.append_array(source.slice(cursor, rem_start))
			cursor = rem_end
			continue
		var start: int = entry["start"]
		var end: int = entry["end"]
		if start < cursor or end <= start or end > insert_offset:
			return {}
		result.append_array(source.slice(cursor, start))
		var transform: Transform3D = transforms[index] if transforms.has(index) else entry["transform"]
		if label_edits.has(index) or odf_edits.has(index):
			var new_label := String(label_edits[index]) if label_edits.has(index) else String(entry["label"])
			if new_label.length() > 128:
				return {}
			var new_odf := String(odf_edits[index]).strip_edges() if odf_edits.has(index) else String(entry["odf"])
			if new_odf.is_empty() or new_odf.length() > 127 or new_odf.get_file() != new_odf or ":" in new_odf:
				return {}
			var seq := int(entry["sequence"])
			if label_edits.has(index):
				if new_label.is_empty():
					seq = seq | 0x800000
				else:
					seq = seq & ~0x800000
			var rebuilt := build_block(source, entry, seq, new_label, transform, int(entry["flag8"]), new_odf, int(entry["team"]))
			result.append_array(rebuilt)
			shift += rebuilt.size() - (end - start)
		else:
			var block := source.slice(start, end)
			if transforms.has(index):
				write_transform(block, entry["matrix_offset"] - start, entry["position_offset"] - start, transform)
			result.append_array(block)
		cursor = end
	if cursor > insert_offset:
		return {}
	if cursor < insert_offset:
		result.append_array(source.slice(cursor, insert_offset))
	var count := entries.size() - removed.size()
	var inserted := 0
	for block in insert_blocks:
		if not (block is PackedByteArray) or block.is_empty():
			return {}
		result.append_array(block)
		shift += block.size()
		inserted += 1
	if count + inserted > MAX_OBJECTS:
		return {}
	for index in removed:
		shift -= entries[index]["end"] - entries[index]["start"]
	result.append_array(source.slice(insert_offset))
	if count_offset + 4 > result.size():
		return {}
	result.encode_u32(count_offset, count + inserted)
	return {"bytes": result, "shift": shift}
