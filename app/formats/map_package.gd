extends RefCounted

const Terrain := preload("res://formats/terrain_v5.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const Water := preload("res://formats/water_v5.gd")
const SkyEnv := preload("res://formats/sky_env.gd")
const Layouts := preload("res://formats/bzn_layouts.gd")
const BznText := preload("res://formats/bzn_text.gd")
const TerrainFolders := preload("res://formats/terrain_folders.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")
const MAX_MEMBER_BYTES := 128 * 1024 * 1024
const MAP_EXTENSIONS := ["bzn", "ter", "trn", "inf", "wat", "sky", "des", "dds", "tga", "png", "lua", "dll", "odf", "aip"]

## Files that belong to the terrain. The map names its terrain, and maps for one player
## often use the terrain of a map for several, which lies in another folder.
const TERRAIN_EXTENSIONS := ["ter", "trn", "wat", "sky"]

var error := ""
var source_path := ""
## Folder of every member that does not lie beside the map.
var _folders: Dictionary = {}
var files: Dictionary = {}
var terrain_name := ""
var trn_name := ""
var bzn_name := ""
var terrain: Terrain
var water: Water
var bzn_version := 0
var layout_id := ""
var layout_reason := ""
var mission_name := ""
var mission_dll := ""
var granularity := 0.1
var metadata: Dictionary = {}
var paths: Array[Dictionary] = []
var objects: Array[Dictionary] = []
var object_count_offset := -1
var object_insert_offset := -1
var water_name := ""
var water_bytes := PackedByteArray()
var sky_name := ""
var sky_bytes := PackedByteArray()
var sky_env: Dictionary = {}
var path_codec := BznPaths.new()
## Member bytes supplied by an embedded recovery baseline. Empty for a live load;
## in that mode every member and its hash come from here and the folder is only
## consulted for identity, never for content.
var _baseline_members: Dictionary = {}
var _baseline_mode := false
## Single immutable byte observation per member for the current open. Hashing,
## parsing and baseline capture all read this map instead of re-reading the
## folder, so an external write cannot assemble a document from mixed
## generations (for example a new BZN with an old TER).
var _observed_members: Dictionary = {}
## Original bytes of the editable members, captured when the package opened.
## A recovery snapshot embeds these, never the folder's current bytes, so an
## external modification cannot erase the baseline the local edits refer to.
## Empty when the editable set exceeds the bounded recovery budget.
var original_members: Dictionary = {}
var original_members_reason := ""


## Authoritative package membership for a given map file: member name -> its folder.
## A member belongs to the package when it shares the map stem, is one of the supported
## extensions, belongs to the terrain that the map names, or is named by an INF companion
## reference. This is the single resolver used by
## ExternalChange so watcher additions mean the same thing the loader means.
## A damaged package that lost a required member still reports the members it can
## resolve; only an ambiguous (case-colliding) set refuses to resolve at all.
static func package_members_for(path: String) -> Dictionary:
	var members := {}
	var folder := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		return members
	var stem := path.get_file().get_basename().to_lower()
	var roles := {}
	for name in DirAccess.get_files_at(folder):
		var lower := name.to_lower()
		if lower.get_basename() != stem and lower != stem + "_load.dds":
			continue
		if lower.get_extension() not in MAP_EXTENSIONS:
			continue
		if lower.get_basename() == stem:
			if roles.has(lower.get_extension()):
				return {}
			roles[lower.get_extension()] = name
		members[name] = folder
	members.merge(TerrainFolders.members(path, TerrainFolders.name_in(_head_of(path)), TERRAIN_EXTENSIONS))
	var inf_path := folder.path_join(String(roles["inf"])) if roles.has("inf") else ""
	var settings_static: Dictionary = {}
	# Companion resolution needs the INF; a damaged package that lost it still
	# reports the stem-resolved members above rather than no membership at all.
	if roles.has("inf"):
		# Bounded INF read: a huge or unreadable INF cannot make the watcher
		# allocate without limit, and the stem-resolved members stay authoritative.
		var inf_file := FileAccess.open(inf_path, FileAccess.READ)
		if inf_file != null and inf_file.get_length() <= 1024 * 1024:
			settings_static = read_settings_static(inf_file.get_as_text())
		if inf_file != null:
			inf_file.close()
	var info_section: Dictionary = settings_static.get("description", {})
	for key in ["maptga", "mapdesc", "maploadtga"]:
		var asset: String = String(info_section.get(key, "")).strip_edges().trim_prefix('"').trim_suffix('"')
		if asset == "" or asset.get_file() != asset or ":" in asset or asset in [".", ".."]:
			continue
		for name in DirAccess.get_files_at(folder):
			if name.nocasecmp_to(asset) == 0:
				members[name] = folder
	return members


## The beginning of a map file, enough for the name of its terrain.
static func _head_of(path: String) -> PackedByteArray:
	var handle := FileAccess.open(path, FileAccess.READ)
	return handle.get_buffer(mini(handle.get_length(), TerrainFolders.HEAD)) if handle != null else PackedByteArray()


static func read_settings_static(content: String) -> Dictionary:
	var result := {}
	var section := ""
	for raw in content.split("\n"):
		var line := raw.get_slice("//", 0).strip_edges()
		if line.begins_with("[") and line.ends_with("]"):
			section = line.substr(1, line.length() - 2).to_lower()
			if not result.has(section):
				result[section] = {}
		elif section != "" and line.contains("="):
			result[section][line.get_slice("=", 0).strip_edges().to_lower()] = line.substr(line.find("=") + 1).strip_edges()
	return result


func open(path: String) -> bool:
	source_path = path
	_baseline_members = {}
	_baseline_mode = false
	_observed_members = {}
	_folders = {}
	files = {}
	var folder := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		return fail("Source map folder does not exist: " + folder)
	var stem := path.get_file().get_basename().to_lower()
	var roles := {}
	for name in DirAccess.get_files_at(folder):
		var lower := name.to_lower()
		if lower.get_basename() != stem and lower != stem + "_load.dds":
			continue
		var extension := lower.get_extension()
		if extension not in MAP_EXTENSIONS:
			continue
		if lower.get_basename() == stem:
			if roles.has(extension):
				return fail("Case-colliding package members.")
			roles[extension] = name
		if not _observe(name):
			return false
	if roles.has("bzn"):
		var wanted := TerrainFolders.name_in(_observed_members[roles["bzn"]])
		var terrain_members := TerrainFolders.members(path, wanted, TERRAIN_EXTENSIONS)
		if not terrain_members.is_empty():
			for extension: String in TERRAIN_EXTENSIONS:
				roles.erase(extension)
			for name: String in terrain_members:
				if String(terrain_members[name]) != folder:
					_folders[name] = terrain_members[name]
				if not files.has(name) and not _observe(name):
					return false
				roles[name.get_extension().to_lower()] = name
		elif not roles.has("ter") and not wanted.is_empty():
			return fail("The terrain of this map, %s.trn with %s.ter, was not found beside it, in its mod or in the game." % [wanted, wanted])
	return _open_parsed(path, roles, true)


## Reads one member once: its digest, and its bytes when the parser needs them.
func _observe(name: String) -> bool:
	var read := FileAccess.open(member_path(name), FileAccess.READ)
	if read == null or read.get_length() > MAX_MEMBER_BYTES:
		return fail("Could not read bounded package member " + name)
	var observed := read.get_buffer(read.get_length())
	read.close()
	var digest := RecoveryState.sha256_bytes(observed)
	if digest.is_empty():
		return fail("Could not hash " + name)
	files[name] = digest
	# Only members the parser or the recovery baseline needs are retained.
	# Image and code companions contribute an identity hash, not a second
	# full copy of the asset in memory.
	if RecoveryState.EDIT_MEMBER_EXTENSIONS.has(name.get_extension().to_lower()):
		_observed_members[name] = observed
	_maybe_test_inter_read_mutation(name)
	return true


func member_path(name: String) -> String:
	return String(_folders.get(name, source_path.get_base_dir())).path_join(name)


## Deterministic test hook; production never sets this variable. When it names a
## member, that member's file is changed exactly once immediately after its own
## read. This exercises an external writer between individual package member
## reads; the recorded digest still covers the bytes actually read, so use-time
## source checks refuse the mixed observation.
func _maybe_test_inter_read_mutation(name: String) -> void:
	# Only the editor/test build carries this write hook. A packaged product
	# ignores an inherited environment variable and never mutates user maps.
	if not OS.has_feature("editor"):
		return
	var victim := OS.get_environment("BZMAG_PACKAGE_TEST_MUTATE_AFTER_READ")
	if victim.is_empty() or victim != name:
		return
	var path := member_path(name)
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return
	OS.set_environment("BZMAG_PACKAGE_TEST_MUTATE_AFTER_READ", "")
	bytes.append(0x5a)
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle == null:
		return
	handle.store_buffer(bytes)
	handle.close()


## Opens the same package identity from an embedded recovery baseline instead of
## the live folder. `members` maps member name -> PackedByteArray. Member hashes
## are computed from those bytes, so the loaded state is the baseline state even
## when the folder now holds different, fewer or no files.
func open_members(path: String, members: Dictionary) -> bool:
	source_path = path
	_baseline_members = {}
	_baseline_mode = true
	_observed_members = {}
	_folders = {}
	files = {}
	var stem := path.get_file().get_basename().to_lower()
	var roles := {}
	for name: String in members:
		var bytes: Variant = members[name]
		if not bytes is PackedByteArray:
			return fail("Invalid recovery baseline member " + name)
		var member_bytes: PackedByteArray = bytes
		if member_bytes.size() > MAX_MEMBER_BYTES:
			return fail("Recovery baseline member is too large: " + name)
		_baseline_members[name] = member_bytes
		var digest := ""
		var context := HashingContext.new()
		context.start(HashingContext.HASH_SHA256)
		context.update(member_bytes)
		digest = context.finish().hex_encode()
		if digest.is_empty():
			return fail("Could not hash recovery baseline member " + name)
		files[name] = digest
		var lower := name.to_lower()
		if lower.get_basename() == stem:
			var extension := lower.get_extension()
			if roles.has(extension):
				return fail("Case-colliding recovery baseline members.")
			roles[extension] = name
	if roles.has("bzn"):
		var wanted := TerrainFolders.name_in(members[roles["bzn"]]).to_lower()
		for name: String in members:
			var lower := name.to_lower()
			if lower.get_basename() == wanted and lower.get_extension() in TERRAIN_EXTENSIONS:
				roles[lower.get_extension()] = name
	for role in ["bzn", "trn", "ter"]:
		if not roles.has(role):
			return fail("Recovery baseline is missing the ." + role + " member.")
	return _open_parsed(path, roles, false)


## Bounded live read: refuse by intrinsic file length before any byte is
## materialized. The open-time scan bounds every member, but after open the
## retained copies are cleared and later reads re-read the live folder; a
## member grown past the contract after open must fail closed here, never
## allocate the whole file first. Callers already refuse empty results.
##
## The length is snapshotted ONCE: a concurrent writer may grow the file
## between the gate and the allocation, and asking for the validated snapshot
## can never exceed the checked bound (NS21 F86-04). A short read means the
## file was truncated under us; return empty instead of handing a truncated
## record to a parser or digest.
func _read_bounded_live(path: String) -> PackedByteArray:
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null:
		return PackedByteArray()
	var length := handle.get_length()
	if length > MAX_MEMBER_BYTES:
		handle.close()
		return PackedByteArray()
	return _read_bounded_from(handle, length)


func _read_bounded_from(handle: FileAccess, length: int) -> PackedByteArray:
	var bytes := handle.get_buffer(length)
	handle.close()
	if bytes.size() != length:
		return PackedByteArray()
	return bytes


func _member_bytes(name: String) -> PackedByteArray:
	if _baseline_mode:
		return _baseline_members.get(name, PackedByteArray())
	if _observed_members.has(name):
		return _observed_members[name]
	var path := member_path(name)
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	return _read_bounded_live(path)


func _member_text(name: String) -> String:
	if _baseline_mode:
		var bytes: PackedByteArray = _baseline_members.get(name, PackedByteArray())
		return bytes.get_string_from_utf8()
	if _observed_members.has(name):
		return (_observed_members[name] as PackedByteArray).get_string_from_utf8()
	var path := member_path(name)
	if not FileAccess.file_exists(path):
		return ""
	return _read_bounded_live(path).get_string_from_utf8()


## Text of a member for reference scanning, preferring the authoritative bytes.
## A recovered document embeds only the edit members; an external companion is
## read from the live folder ONLY while its digest still matches the revision
## the artifact recorded. A companion the artifact never recorded at all (the
## baseline carries no .lua) is still read: ignoring it would let a rename drop
## a mission reference the live document refuses to drop.
func member_reference_text(name: String) -> String:
	if _baseline_mode and _baseline_members.has(name):
		return (_baseline_members[name] as PackedByteArray).get_string_from_utf8()
	if _observed_members.has(name):
		return (_observed_members[name] as PackedByteArray).get_string_from_utf8()
	var path := member_path(name)
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null or handle.get_length() > MAX_MEMBER_BYTES:
		# A guard must not materialize a file that the package contract could
		# never admit; an unreadable or oversized companion is unchanged by the
		# document's edits and answers no reference.
		if handle != null:
			handle.close()
		return ""
	if _baseline_mode and files.has(name) and files[name] != FileAccess.get_sha256(path):
		handle.close()
		return ""
	var text := handle.get_as_text()
	handle.close()
	return text


## Shared decode path. `disk_mode` keeps the historical behavior of adding INF
## metadata companions found next to the map; a baseline load has no such
## companions and must not adopt live bytes into its identity.
func _open_parsed(path: String, roles: Dictionary, disk_mode: bool) -> bool:
	var folder := path.get_base_dir()
	var stem := path.get_file().get_basename().to_lower()
	for role in ["bzn", "trn"]:
		if not roles.has(role):
			return fail("The .%s of this map is missing." % role)
	bzn_name = roles["bzn"]
	trn_name = roles["trn"]
	var bzn_bytes := _member_bytes(bzn_name)
	if not read_header_bytes(bzn_bytes):
		return false
	# The layout registry decides which save layouts this editor may decode.
	# A matching version number alone never grants read or write capability.
	var layout := Layouts.recognize(bzn_bytes)
	layout_id = layout["profile"]
	layout_reason = layout["reason"]
	if layout_id.is_empty() or int(layout["version"]) != bzn_version:
		return fail(layout_reason)
	# Everything below works on the binary form; a text map is turned into it.
	bzn_bytes = BznText.binary(bzn_bytes)
	if BznText.is_text(bzn_bytes):
		return fail("This text map could not be read. " + BznText.last_error)
	if path_codec.read(bzn_bytes, bzn_version):
		paths = path_codec.paths
		var object_reader := BznObjects.new()
		if object_reader.read(bzn_bytes, bzn_version, path_codec.table_start):
			if not BznObjects.valid_mission_dll_name(object_reader.mission_dll):
				return fail("Unsupported mission DLL name in BZN.")
			objects = object_reader.objects
			object_count_offset = object_reader.count_offset
			object_insert_offset = object_reader.insert_offset
			mission_dll = object_reader.mission_dll
	for role in ["trn", "inf"]:
		metadata[role] = read_settings(_member_text(roles[role])) if roles.has(role) else {}
	var info: Dictionary = metadata["inf"].get("description", {})
	var folder_files := DirAccess.get_files_at(folder) if disk_mode and DirAccess.dir_exists_absolute(folder) else PackedStringArray()
	if disk_mode:
		for key in ["maptga", "mapdesc", "maploadtga"]:
			var asset: String = info.get(key, "").strip_edges().trim_prefix('"').trim_suffix('"')
			if asset == "" or asset.get_file() != asset or ":" in asset or asset in [".", ".."]:
				continue
			# These three INF fields may name local companions with a different stem.
			for name in folder_files:
				if name.nocasecmp_to(asset) == 0 and not files.has(name):
					var local := folder.path_join(name)
					var input := FileAccess.open(local, FileAccess.READ)
					if input == null or input.get_length() > MAX_MEMBER_BYTES:
						return fail("Could not read metadata companion " + name)
					var companion_bytes := input.get_buffer(input.get_length())
					input.close()
					var companion_digest := RecoveryState.sha256_bytes(companion_bytes)
					if companion_digest.is_empty():
						return fail("Could not hash " + name)
					files[name] = companion_digest
					if RecoveryState.EDIT_MEMBER_EXTENSIONS.has(name.get_extension().to_lower()):
						_observed_members[name] = companion_bytes
	mission_name = info.get("missionname", stem).strip_edges().trim_prefix('"').trim_suffix('"')
	var value: String = metadata["trn"].get("size", {}).get("heightgranularity", "0.1")
	if not value.is_valid_float() or not is_finite(value.to_float()) or value.to_float() < 0.00001:
		return fail("Invalid TRN HeightGranularity.")
	granularity = value.to_float()
	var grid: String = metadata["trn"].get("size", {}).get("meterspergrid", "8.0")
	if grid.is_valid_float() and not is_equal_approx(grid.to_float(), Terrain.SPACING * 4.0):
		return fail("The points of this terrain are not 2 m apart (MetersPerGrid = %s). The editor does not know such terrains." % grid)
	if not roles.has("ter"):
		return fail("This map has no .ter with the heights of its terrain.")
	terrain_name = roles["ter"]
	terrain = Terrain.new()
	var bytes := _member_bytes(terrain_name)
	if not terrain.decode(bytes, granularity):
		return fail(terrain.error)
	if roles.has("wat"):
		var preview := Water.new()
		water_bytes = Water.modern(_member_bytes(roles["wat"]))
		if not preview.decode(water_bytes, terrain):
			return fail("The .wat of this map could not be read. " + preview.error)
		water = preview
		water_name = roles["wat"]
	if roles.has("sky"):
		sky_name = roles["sky"]
		sky_bytes = _member_bytes(sky_name)
		sky_env = SkyEnv.decode_sky(sky_bytes)
	if _baseline_mode:
		# The baseline members are already the captured original bytes; reuse the
		# same buffers instead of hashing and copying every member a second time.
		original_members = _baseline_members.duplicate()
		original_members_reason = ""
	else:
		_capture_original_members()
	# The single-read observation has served hashing, parsing and baseline
	# capture. Keep only the bounded editable baseline; later export/source
	# checks read the live folder under an explicit identity check.
	_observed_members.clear()
	return true


## Snapshot the editable member bytes while the disk state still matches the
## identity this package recorded. Bounded, and all-or-nothing: a partial set
## could not reconstruct a package, so it is dropped and the reason is kept.
func _capture_original_members() -> void:
	original_members = {}
	original_members_reason = ""
	var captured := {}
	var total := 0
	for name: String in files:
		if not RecoveryState.EDIT_MEMBER_EXTENSIONS.has(name.get_extension().to_lower()):
			continue
		var bytes := _member_bytes(name)
		if bytes.is_empty():
			original_members_reason = "The editable member " + name + " could not be read."
			return
		total += bytes.size()
		if total > RecoveryState.MAX_SIDECAR_BASELINE_BYTES:
			original_members_reason = "The editable baseline exceeds the %d-byte recovery budget." % RecoveryState.MAX_SIDECAR_BASELINE_BYTES
			return
		captured[name] = bytes
	original_members = captured


func read_header(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return fail("Unable to read BZN header.")
	# The header needs only the first 256 bytes (see read_header_bytes); refuse
	# an oversized subject by length instead of materializing it whole. The
	# length is snapshotted once so a concurrent grow cannot widen the read.
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null:
		return fail("Unable to read BZN header.")
	var length := handle.get_length()
	if length > MAX_MEMBER_BYTES:
		handle.close()
		return fail("Unable to read BZN header.")
	var head := handle.get_buffer(mini(256, length))
	handle.close()
	return read_header_bytes(head)


func read_header_bytes(bzn_bytes: PackedByteArray) -> bool:
	if bzn_bytes.is_empty():
		return fail("Unable to read BZN header.")
	var header := bzn_bytes.slice(0, min(256, bzn_bytes.size())).get_string_from_ascii()
	var pattern := RegEx.new()
	pattern.compile("(?i)^version[ \\t]+\\[1\\][ \\t]*=[ \\t]*\\r?\\n[ \\t]*([0-9]+)[ \\t]*\\r?\\n")
	var result := pattern.search(header)
	if result == null:
		return fail("Unrecognized BZN header.")
	bzn_version = result.get_string(1).to_int()
	return true


func read_settings(content: String) -> Dictionary:
	var result := {}
	var section := ""
	for raw in content.split("\n"):
		var line := raw.get_slice("//", 0).strip_edges()
		if line.begins_with("[") and line.ends_with("]"):
			section = line.substr(1, line.length() - 2).to_lower()
			if not result.has(section):
				result[section] = {}
		elif section != "" and line.contains("="):
			result[section][line.get_slice("=", 0).strip_edges().to_lower()] = line.substr(line.find("=") + 1).strip_edges()
	return result


func check_sources() -> bool:
	for name: String in files:
		# An embedded recovery baseline is the authoritative identity for the
		# members it carries. Only the deliberately external companions are still
		# checked against the live folder, so a recovered document does not
		# pretend the deleted original folder is present.
		if _baseline_mode and _baseline_members.has(name):
			continue
		if files[name] != FileAccess.get_sha256(member_path(name)):
			return fail("Source changed or disappeared: " + name)
	return true


func has_embedded_member(name: String) -> bool:
	return _baseline_mode and _baseline_members.has(name)


## True when this package was reconstructed from a recovery baseline instead of
## the live folder. Such a document has no external subject to merge against.
func is_baseline_mode() -> bool:
	return _baseline_mode


func member_bytes(name: String) -> PackedByteArray:
	return _member_bytes(name)


## Package members that a recovered document still expects from the live folder.
## A missing or modified member is a named dependency rather than a generic save
## failure, so export can state exactly what the recovery cannot reach.
func missing_external_dependencies() -> PackedStringArray:
	var missing: PackedStringArray = []
	if not _baseline_mode:
		return missing
	for name: String in files:
		if _baseline_members.has(name):
			continue
		if files[name] != FileAccess.get_sha256(member_path(name)):
			missing.append(name)
	return missing


func fail(message: String) -> bool:
	error = message
	return false
