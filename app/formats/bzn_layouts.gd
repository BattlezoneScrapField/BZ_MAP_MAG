extends RefCounted
## Versions of map files (.bzn), and what the editor and Battlezone 2.0.185 do with them.
##
## Every version in this range is built the same way: one value after the other, each
## with its kind and size. The readers find the objects and the paths by their build and
## refuse a map whose counts do not fit, so the number of the version alone decides
## nothing about an edit. Checked with all maps of the game and of the Workshop that were
## installed on 2026-12-23: 1068 maps of the versions 1180 to 1200, 733 of them text.

const READ := "READ"
const INSPECT_PATHS := "INSPECT_PATHS"
const EDIT_PATH_POINTS := "EDIT_PATH_POINTS"
const EDIT_PATH_STRUCTURE := "EDIT_PATH_STRUCTURE"
const INSPECT_OBJECTS := "INSPECT_OBJECTS"
const EDIT_OBJECT_TRANSFORM := "EDIT_OBJECT_TRANSFORM"
const EDIT_OBJECT_COUNT := "EDIT_OBJECT_COUNT"
const ENGINE_PLAYTEST := "ENGINE_PLAYTEST"
const CONVERT_TO_185 := "CONVERT_TO_185"
const EDITS := [READ, INSPECT_PATHS, EDIT_PATH_POINTS, EDIT_PATH_STRUCTURE,
	INSPECT_OBJECTS, EDIT_OBJECT_TRANSFORM, EDIT_OBJECT_COUNT]
const ALL_CAPABILITIES := [READ, INSPECT_PATHS, EDIT_PATH_POINTS, EDIT_PATH_STRUCTURE,
	INSPECT_OBJECTS, EDIT_OBJECT_TRANSFORM, EDIT_OBJECT_COUNT, ENGINE_PLAYTEST, CONVERT_TO_185]

const OLDEST := 1180
## What 2.0.185 writes itself. It reads all that is older, too.
const OF_THE_GAME := 1192
## The last version whose new values the converter can take out again.
const NEWEST := 1203
const HEADER_PREFIX := "version [1] ="
const MAX_HEADER_BYTES := 128


## Classifies raw BZN bytes. Returns a result dictionary:
## { "profile": id or "", "version": int, "encoding": "binary"/"text"/"",
##   "reason": human-readable classification note }. Recognition only asserts
## the header shape; structural acceptance is the codecs' job.
static func recognize(data: PackedByteArray) -> Dictionary:
	var result := {"profile": "", "version": 0, "encoding": "", "reason": ""}
	if data.is_empty():
		result["reason"] = "The BZN is empty."
		return result
	var header := data.slice(0, MAX_HEADER_BYTES).get_string_from_ascii().replace("\r", "")
	if not header.begins_with(HEADER_PREFIX):
		result["reason"] = "The BZN does not start with the version header."
		return result
	var lines := header.split("\n", false)
	# Expected shape: "version [1] =", "<digits>", "saveType [1] =", "0", "binarySave [1] =", "true"/"false".
	if lines.size() < 4 or lines[0] != HEADER_PREFIX or not lines[1].is_valid_int():
		result["reason"] = "The BZN header is malformed."
		return result
	var version := lines[1].strip_edges().to_int()
	var binary := false
	if lines.size() >= 6 and lines[4] == "binarySave [1] =":
		if lines[5] == "true":
			binary = true
		elif lines[5] == "false":
			binary = false
		else:
			result["reason"] = "The binarySave marker is neither true nor false."
			return result
	else:
		result["reason"] = "The save header is missing its binarySave marker."
		return result
	var encoding := "binary" if binary else "text"
	result["version"] = version
	result["encoding"] = encoding
	var id := profile_id_for(version, encoding)
	result["profile"] = id
	if id.is_empty():
		result["reason"] = "Maps of version %d are not known to this editor, only %d to %d." % [version, OLDEST, NEWEST]
	else:
		result["reason"] = "Map version %d, %s." % [version, encoding]
	return result


static func profile_id_for(version: int, encoding: String) -> String:
	if version < OLDEST or version > NEWEST or not encoding in ["binary", "text"]:
		return ""
	return "%s-%d" % [encoding, version]


static func profile(id: String) -> Dictionary:
	var encoding := id.get_slice("-", 0)
	var version := id.get_slice("-", 1).to_int()
	if id.is_empty() or profile_id_for(version, encoding) != id:
		return {}
	return {"version": version, "encoding": encoding, "capabilities": _capabilities(version)}


static func _capabilities(version: int) -> Dictionary:
	var result := {}
	for capability: String in EDITS:
		result[capability] = "NATIVE"
	result[ENGINE_PLAYTEST] = "NATIVE" if version <= OF_THE_GAME else "UNSUPPORTED"
	result[CONVERT_TO_185] = "NATIVE" if version > OF_THE_GAME else "UNSUPPORTED"
	return result


static func capabilities(id: String) -> Dictionary:
	return profile(id).get("capabilities", {}) as Dictionary


static func capability_status(id: String, capability: String) -> String:
	return String(capabilities(id).get(capability, "UNSUPPORTED"))


static func has_capability(id: String, capability: String) -> bool:
	return capability_status(id, capability) != "UNSUPPORTED"


static func supports_path_table(version: int) -> bool:
	return version >= OLDEST and version <= NEWEST


static func supports_object_table(version: int) -> bool:
	return supports_path_table(version)


## How a map gets into 2.0.185: "native" as it is, "convert" after the converter has
## taken out what is newer, "refuse" not at all.
static func playtest_route(version: int, _encoding: String) -> String:
	if version < OLDEST or version > NEWEST:
		return "refuse"
	return "native" if version <= OF_THE_GAME else "convert"
