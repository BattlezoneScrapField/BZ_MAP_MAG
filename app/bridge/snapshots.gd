extends RefCounted

const Package := preload("res://formats/map_package.gd")
const Document := preload("res://core/map_document.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const BznText := preload("res://formats/bzn_text.gd")
const Layouts := preload("res://formats/bzn_layouts.gd")
const MissionProfiles := preload("res://core/mission_profiles.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Water := preload("res://formats/water_v5.gd")
const SkyEnv := preload("res://formats/sky_env.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")
const ProjectPaths := preload("res://core/project_paths.gd")
const ExportAssets := preload("res://core/export_assets.gd")

var error := ""
## Result of the last recovery write. The artifact may be PARTIAL while the
## write itself succeeded; callers must not treat that as a complete recovery.
var recovery_classification := ""
var recovery_reason := ""
var recovery_dependencies: Array = []

## Target-lock ownership held by this writer. The owner file is kept open for
## the whole lifetime of the lock: Windows refuses to delete a file (or the
## directory holding it) while that handle is open, so a live lock cannot be
## stolen even when its PID was recycled. The generation token is what makes
## release and takeover ownership-bound instead of path-bound.
const LOCK_RECORD_SCHEMA := 1
const LOCK_ACQUIRE_ATTEMPTS := 8
const LOCK_OWNERLESS_GRACE_SECONDS := 5
const STAGE_OWNER_SUFFIX := ".owner"
const STAGE_OWNERLESS_GRACE_SECONDS := 5.0
## Filesystem entry identity: a reparse point is a substituted object, a plain
## entry is safe to touch, and an unreadable parent is UNKNOWN. Callers must
## fail closed on UNKNOWN instead of treating it as a plain entry.
enum EntryState { ENTRY_UNCERTAIN, ENTRY_PLAIN, ENTRY_LINK }
var _lock_dir := ""
var _lock_token := ""
var _lock_owner_handle: FileAccess = null
## One private staging folder per operation. The sibling owner marker stays
## open for the whole write: a live stage cannot be swept by another process,
## while a crashed writer's handle closes with its process and the next
## operation reclaims both stage and marker.
var _stage_owner_handle: FileAccess = null
var _stage_owner_path := ""


## JSON.parse_string logs an engine ERROR on malformed input; untrusted lock and
## artifact records must fail as data, not as engine log noise.
static func parse_json_text(text: String) -> Variant:
	if text.is_empty():
		return null
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data


func _begin_owned_stage(stage: String, recursive: bool = false) -> bool:
	var made := DirAccess.make_dir_recursive_absolute(stage) if recursive else DirAccess.make_dir_absolute(stage)
	if made != OK:
		return false
	var marker := stage + STAGE_OWNER_SUFFIX
	var owner := FileAccess.open(marker, FileAccess.WRITE)
	if owner == null:
		DirAccess.remove_absolute(stage)
		return false
	owner.store_string(JSON.stringify({"schema": 1, "pid": OS.get_process_id(), "token": nonce()}))
	owner.flush()
	_stage_owner_handle = owner
	_stage_owner_path = marker
	_test_barrier("STAGE")
	return true


func _release_stage_owner() -> void:
	if _stage_owner_handle != null:
		_stage_owner_handle.close()
		_stage_owner_handle = null
	if not _stage_owner_path.is_empty():
		DirAccess.remove_absolute(_stage_owner_path)
		_stage_owner_path = ""


func _cleanup_owned_stage(stage: String) -> void:
	remove_tree(stage, stage)
	_release_stage_owner()


static func _is_lower_hex32(value: String) -> bool:
	if value.length() != 32:
		return false
	for index in 32:
		var character := value[index]
		if not ((character >= "0" and character <= "9") or (character >= "a" and character <= "f")):
			return false
	return true


static func _is_snapshots_stage_name(name: String) -> bool:
	for prefix in [".bzmag-", ".bzmag-new-", ".bzmag-flat-"]:
		if not name.begins_with(prefix):
			continue
		if _is_lower_hex32(name.substr(prefix.length())):
			return true
	return false


## Sweeps crash-left staging folders in a user folder. A live writer keeps its
## owner marker open; deleting that marker is the liveness probe (Windows
## refuses while the handle is open), so a concurrent operation is never
## disturbed. Marker-less stages (a crash before the marker opened, or older
## builds) wait out a grace window for the same protection.
func sweep_abandoned_stages(parent: String) -> void:
	if parent.is_empty() or not DirAccess.dir_exists_absolute(parent):
		return
	var handle := DirAccess.open(parent)
	if handle == null:
		return
	var stage_names := {}
	for raw in handle.get_directories():
		var name := String(raw)
		if not _is_snapshots_stage_name(name):
			continue
		stage_names[name] = true
		var stage_path := parent.path_join(name)
		var marker_path := parent.path_join(name + STAGE_OWNER_SUFFIX)
		if FileAccess.file_exists(marker_path):
			if DirAccess.remove_absolute(marker_path) != OK and FileAccess.file_exists(marker_path):
				continue
			remove_tree(stage_path, parent)
		else:
			var age := Time.get_unix_time_from_system() - float(FileAccess.get_modified_time(stage_path))
			if age >= STAGE_OWNERLESS_GRACE_SECONDS:
				remove_tree(stage_path, parent)
	for raw in handle.get_files():
		var name := String(raw)
		if not name.ends_with(STAGE_OWNER_SUFFIX):
			continue
		var base := name.substr(0, name.length() - STAGE_OWNER_SUFFIX.length())
		if not _is_snapshots_stage_name(base) or stage_names.has(base):
			continue
		var marker_path := parent.path_join(name)
		if DirAccess.remove_absolute(marker_path) != OK and FileAccess.file_exists(marker_path):
			continue
	# Save-version workflows create a new target per save, so a released
	# .<target>.bzmag.lock folder would otherwise accumulate with every save.
	# Reclaim only released/dead locks here: the live owner of the current
	# writer keeps its owner file open, so the delete probe skips it.
	for raw in handle.get_directories():
		var lock_name := String(raw)
		if not _is_target_lock_name(lock_name):
			continue
		var lock_path := parent.path_join(lock_name)
		if _physical_entry_state(lock_path, parent) != EntryState.ENTRY_PLAIN:
			continue
		if not DirAccess.dir_exists_absolute(lock_path) or not _owned_target_lock_shape(lock_path):
			continue
		if _read_target_lock_record(lock_path).is_empty():
			# Ownerless or malformed locks are not evidence of our generation;
			# acquisition handles a truly abandoned empty directory itself.
			continue
		var owner_path := lock_path.path_join("owner")
		if DirAccess.remove_absolute(owner_path) != OK and FileAccess.file_exists(owner_path):
			continue
		if _dir_is_empty(lock_path):
			DirAccess.remove_absolute(lock_path)


func create_flat_map(mission: String, template: String, target: String, helper: String) -> bool:
	if OS.get_name() != "Windows" or not FileAccess.file_exists(helper):
		return fail("The Windows flat-map helper is unavailable.")
	if not mission.is_absolute_path() or not template.is_absolute_path() or not target.is_absolute_path() or exists(target):
		return fail("Choose a blank BZN, a TER template and a new map folder.")
	sweep_abandoned_stages(target.get_base_dir())
	var stage := target.get_base_dir().path_join(".bzmag-new-" + nonce())
	var arguments := PackedStringArray(["-NoProfile", "-NonInteractive", "-File", helper, "-Mission", mission,
		"-VrvTemplate", template, "-Destination", stage])
	var output := []
	if OS.execute("powershell.exe", arguments, output, true) != 0:
		return fail(str(output[0]).strip_edges() if not output.is_empty() else "Could not create the flat map.")
	var names := DirAccess.get_files_at(stage)
	var package := Package.new()
	if not package.open(stage.path_join(mission.get_file())):
		return rollback(stage, names, "The new map failed verification. " + package.error)
	if exists(target) or DirAccess.rename_absolute(stage, target) != OK:
		return rollback(stage, names, "Could not publish the new map to the chosen folder.")
	return true


## Bounded, single-source inspection of an optional TER template. The wizard
## summary and create_native_flat_map both use this so the pre-create report can
## never claim dimensions or validity the writer will reject.
static func inspect_ter_template(template_ter: String) -> Dictionary:
	var path := template_ter.strip_edges()
	if path.is_empty():
		return {"ok": true, "provided": false, "error": "", "bytes": PackedByteArray()}
	if not FileAccess.file_exists(path):
		return {"ok": false, "provided": true, "error": "Selected TER template file was not found.", "bytes": PackedByteArray()}
	# The template is user-selected: bound the FILE before loading it, or a
	# stray multi-hundred-megabyte file is materialized just to be rejected.
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null or handle.get_length() <= 0 \
			or handle.get_length() > Package.MAX_MEMBER_BYTES:
		if handle != null:
			handle.close()
		return {"ok": false, "provided": true,
			"error": "Selected TER template is unreadable or larger than the package member bound.", "bytes": PackedByteArray()}
	var bytes := handle.get_buffer(handle.get_length())
	handle.close()
	var decoded := Terrain.new()
	if not decoded.decode(bytes):
		return {"ok": false, "provided": true, "error": "Invalid TER template: " + decoded.error, "bytes": PackedByteArray()}
	return {
		"ok": true, "provided": true, "error": "", "bytes": bytes,
		"origin": decoded.origin, "dimensions": decoded.dimensions,
		"min_height": decoded.min_height, "max_height": decoded.max_height,
	}


## Creates a verified flat map package directly without requiring VRV templates.
## Copies the source blank BZN + companions into a staged folder, updates TRN
## [Size] to the requested dimensions/height, synthesizes a verified native TER
## v5 file via Terrain.create_flat (or copies an explicit template TER), and
## validates by full Package.open() before atomic publish.
func create_native_flat_map(source_bzn: String, target: String, size_m: int = 2048, height: float = 100.0, template_ter: String = "", options: Dictionary = {}) -> bool:
	if not source_bzn.is_absolute_path() or not FileAccess.file_exists(source_bzn) or source_bzn.get_extension().to_lower() != "bzn":
		return fail("Choose an existing blank BZN source file.")
	if not target.is_absolute_path() or exists(target):
		return fail("Choose a new destination folder for the map.")
	var samples := size_m / int(Terrain.SPACING)
	if size_m < 128 or size_m > 4096 or samples % Terrain.BLOCK != 0 or not is_finite(height) or absf(height) > 50000.0:
		return fail("Map size must be between 128 m and 4096 m in 32 m steps, with a finite initial height.")
	var src_dir := source_bzn.get_base_dir()
	var stem := source_bzn.get_file().get_basename()
	var trn_name := ""
	var inf_name := ""
	var extra_files: Array[String] = []
	for fname in DirAccess.get_files_at(src_dir):
		var lower := fname.to_lower()
		if lower.get_basename() != stem.to_lower():
			continue
		var ext := lower.get_extension()
		if ext == "ter":
			continue
		elif ext == "trn":
			trn_name = fname
		elif ext == "inf":
			inf_name = fname
		elif ext in ["bzn", "lua", "sky", "des"]:
			extra_files.append(fname)
	if trn_name.is_empty():
		return fail("Source blank map must include a same-stem .trn companion.")
	var ter_bytes := PackedByteArray()
	var half := samples / 2
	var origin := Vector2i(-half, -half)
	var dims := Vector2i(samples, samples)
	if not template_ter.strip_edges().is_empty():
		var template_info := inspect_ter_template(template_ter)
		if not bool(template_info.get("ok", false)):
			return fail(String(template_info.get("error", "Invalid TER template.")))
		ter_bytes = template_info["bytes"]
		origin = template_info["origin"]
		dims = template_info["dimensions"]
		samples = dims.x
		size_m = samples * int(Terrain.SPACING)
		height = float(template_info["min_height"])
	else:
		ter_bytes = Terrain.create_flat(origin, dims, height, 0)
		if ter_bytes.is_empty():
			return fail("Could not generate native flat TER v5 data.")
	var stage := target.get_base_dir().path_join(".bzmag-new-" + nonce())
	sweep_abandoned_stages(target.get_base_dir())
	if not _begin_owned_stage(stage, true):
		return fail("Could not reserve staging folder for the new map.")
	var written: PackedStringArray = []
	for fname in extra_files:
		if DirAccess.copy_absolute(src_dir.path_join(fname), stage.path_join(fname)) != OK:
			return rollback(stage, written, "Could not copy " + fname)
		written.append(fname)
	var bzn_file := source_bzn.get_file()
	if not options.is_empty():
		var flat_ter := Terrain.new()
		if not flat_ter.decode(ter_bytes):
			return rollback(stage, written, "Could not decode generated TER.")
		var configured_bzn := _configure_mission_bzn(FileAccess.get_file_as_bytes(stage.path_join(bzn_file)), flat_ter, height, options)
		if configured_bzn.is_empty():
			return rollback(stage, written, error if not error.is_empty() else "Could not configure native mission BZN.")
		if not write_bytes(stage.path_join(bzn_file), configured_bzn):
			return rollback(stage, written, "Could not write configured " + bzn_file)
		if String(options.get("mission_profile", "")) == "lua":
			var lua_name := stem + ".lua"
			if not FileAccess.file_exists(stage.path_join(lua_name)):
				var lua_stub := "-- Auto-generated BZCC LuaMission companion\r\nfunction Start()\r\nend\r\nfunction Update(timestep)\r\nend\r\n"
				if not write_bytes(stage.path_join(lua_name), lua_stub.to_utf8_buffer()):
					return rollback(stage, written, "Could not write " + lua_name)
				written.append(lua_name)
	if inf_name.is_empty():
		var synth_inf := stem + ".inf"
		var synth_text := "[DESCRIPTION]\r\nmissionName = \"%s\"\r\n" % stem
		if not write_bytes(stage.path_join(synth_inf), synth_text.to_utf8_buffer()):
			return rollback(stage, written, "Could not write " + synth_inf)
		written.append(synth_inf)
	else:
		if DirAccess.copy_absolute(src_dir.path_join(inf_name), stage.path_join(inf_name)) != OK:
			return rollback(stage, written, "Could not copy " + inf_name)
		written.append(inf_name)
	var trn_handle := FileAccess.open(src_dir.path_join(trn_name), FileAccess.READ)
	if trn_handle == null or trn_handle.get_length() <= 0 \
			or trn_handle.get_length() > Package.MAX_MEMBER_BYTES:
		if trn_handle != null:
			trn_handle.close()
		return rollback(stage, written, "The source .trn is unreadable or larger than the package member bound.")
	var trn_source_text := trn_handle.get_as_text()
	trn_handle.close()
	var trn_text := _rewrite_trn_size(trn_source_text, origin, dims, height)
	var trn_bytes := trn_text.to_utf8_buffer()
	if not write_bytes(stage.path_join(trn_name), trn_bytes):
		return rollback(stage, written, "Could not write " + trn_name)
	written.append(trn_name)
	var ter_name := stem + ".ter"
	if not write_bytes(stage.path_join(ter_name), ter_bytes):
		return rollback(stage, written, "Could not write " + ter_name)
	written.append(ter_name)
	var verify := Package.new()
	if not verify.open(stage.path_join(source_bzn.get_file())):
		return rollback(stage, written, "New map failed native package verification: " + verify.error)
	if exists(target) or DirAccess.rename_absolute(stage, target) != OK:
		return rollback(stage, written, "Could not publish new map folder.")
	_release_stage_owner()
	return true


func _configure_mission_bzn(source_bytes: PackedByteArray, terrain: Terrain, height: float, options: Dictionary) -> PackedByteArray:
	var mod_id := String(options.get("mod_profile", "stock")).strip_edges().to_lower()
	var mis_id := String(options.get("mission_profile", "blank")).strip_edges().to_lower()
	var configure_mission := bool(options.get("configure_mission", false))
	var sanitize_stock := bool(options.get("sanitize_stock_objects", false))
	var allow_drop_vrv := bool(options.get("allow_drop_vrv_objects", false))
	var manual_odf_map: Dictionary = options.get("manual_odf_map", {})
	source_bytes = BznText.binary(source_bytes)
	var layout := Layouts.recognize(source_bytes)
	var ver := int(layout.get("version", 0))
	if ver <= 0:
		fail("Unrecognized BZN layout in template.")
		return PackedByteArray()
	var path_codec := BznPaths.new()
	if not path_codec.read(source_bytes, ver):
		fail("Could not decode BZN path table in template.")
		return PackedByteArray()
	var obj_codec := BznObjects.new()
	if not obj_codec.read(source_bytes, ver, path_codec.table_start):
		fail("Could not decode BZN object table in template.")
		return PackedByteArray()
	if not BznObjects.valid_mission_dll_name(obj_codec.mission_dll):
		fail("Unsupported mission DLL name in template.")
		return PackedByteArray()

	var current_bytes := source_bytes
	var table_start := path_codec.table_start
	var ptr_counts := path_codec.pointer_counts(current_bytes)

	# 1. Validate & apply semantic ODF conversion (never heuristic _vsr stripping!)
	if mod_id in ["stock", "vsr"]:
		var plan := ModRegistry.plan_bzn_odf_conversion(obj_codec.objects, ptr_counts, mod_id, manual_odf_map, allow_drop_vrv)
		var odf_edits: Dictionary = plan["odfEdits"]
		var removals: Array = plan["removals"].duplicate()
		var unsupported: Array = plan["unsupported"]
		if not unsupported.is_empty():
			fail("Incompatible template ODF(s) for '%s': %s" % [mod_id, "; ".join(unsupported)])
			return PackedByteArray()
		if (not odf_edits.is_empty() or not removals.is_empty()) and not sanitize_stock:
			var needed: Array = plan["summaryLines"]
			fail("Source template requires explicit verified ODF conversion for '%s': %s" % [mod_id, "; ".join(needed)])
			return PackedByteArray()

		# Trim unreferenced PLGR playground showcase objects (obj[1..N]) when creating a clean Stock map from plgr.bzn
		var is_plgr_showcase := (mod_id == "stock" and obj_codec.mission_dll.to_lower() == "luamission.dll"
			and obj_codec.objects.size() > 20 and String(obj_codec.objects[0].get("odf", "")).to_lower() == "player")
		if is_plgr_showcase and bool(options.get("trim_showcase_objects", true)):
			for idx in range(1, obj_codec.objects.size()):
				var pid := int(obj_codec.objects[idx].get("flag8", 0))
				if pid <= 0 or int(ptr_counts.get(pid, 0)) <= 1:
					if not (idx in removals):
						removals.append(idx)
			if mis_id in ["strategy", "instant", "mpi", "duel"] and not odf_edits.has(0):
				odf_edits[0] = "ivscout"

		var xform_edits := {}
		for idx in obj_codec.objects.size():
			if idx in removals:
				continue
			var entry: Dictionary = obj_codec.objects[idx]
			if odf_edits.has(idx) or is_plgr_showcase or configure_mission:
				var xf: Transform3D = entry["transform"]
				if not is_equal_approx(xf.origin.y, height):
					xf.origin.y = height
					xform_edits[idx] = xf

		var insert_blocks: Array = []
		if configure_mission and mod_id == "stock" and mis_id in ["strategy", "instant", "mpi", "duel"]:
			var spawn_count := 0
			for idx in obj_codec.objects.size():
				if not (idx in removals) and String(obj_codec.objects[idx].get("odf", "")).to_lower() == "pspwn_1":
					spawn_count += 1
			if spawn_count < 2:
				var next_ptr := 1
				for pid: int in ptr_counts:
					if pid < 4294967295:
						next_ptr = maxi(next_ptr, pid + 1)
				var max_seq := 1
				for entry: Dictionary in obj_codec.objects:
					max_seq = maxi(max_seq, (int(entry["sequence"]) & ~0x800000) + 1)
				var p1_pts := MissionProfiles.preset_points("Player_1", terrain, Vector2.INF)
				var p2_pts := MissionProfiles.preset_points("RecyclerEnemy", terrain, Vector2.INF)
				var p1_xz := p1_pts[0] if not p1_pts.is_empty() else Vector2(-256.0, -256.0)
				var p2_xz := p2_pts[0] if not p2_pts.is_empty() else Vector2(256.0, 256.0)
				for sp_xz: Vector2 in [p1_xz, p2_xz]:
					if spawn_count >= 2:
						break
					var alloc_ptr := allocate_unique_pointer_id(ptr_counts, next_ptr)
					if alloc_ptr <= 0:
						fail("Could not allocate unique pointer ID for spawnpoint.")
						return PackedByteArray()
					ptr_counts[alloc_ptr] = 1
					next_ptr = alloc_ptr + 1
					var sp_xf := Transform3D(Basis.IDENTITY, Vector3(sp_xz.x, height, sp_xz.y))
					insert_blocks.append(BznObjects.build_spawnpoint_block(max_seq, sp_xf, alloc_ptr, 0))
					max_seq += 1
					spawn_count += 1

		if not odf_edits.is_empty() or not removals.is_empty() or not xform_edits.is_empty() or not insert_blocks.is_empty():
			var patched_obj := BznObjects.patch_objects(current_bytes, obj_codec.objects, xform_edits, removals, insert_blocks, obj_codec.count_offset, obj_codec.insert_offset, {}, odf_edits)
			if patched_obj.is_empty():
				fail("Could not patch template objects for %s mission." % mod_id)
				return PackedByteArray()
			current_bytes = patched_obj["bytes"]
			if not path_codec.read(current_bytes, ver) or not obj_codec.read(current_bytes, ver, path_codec.table_start):
				fail("Re-reading patched object table failed.")
				return PackedByteArray()
			table_start = path_codec.table_start

	var sync_dll := bool(options.get("sync_mission_dll", false))
	if not configure_mission and not sanitize_stock and not sync_dll:
		return current_bytes

	# 2. Configure Mission DLL & Required Paths when configure_mission or sync_mission_dll is enabled
	if configure_mission or sync_dll or (mod_id == "stock" and mis_id == "blank" and obj_codec.mission_dll.to_lower() == "luamission.dll"):
		var contract := MissionProfiles.contract_for(mis_id, mod_id)
		var target_dll := String(contract.get("dll", "")).strip_edges()
		if not target_dll.is_empty() or mis_id == "blank":
			var with_dll := BznObjects.patch_mission_dll(current_bytes, obj_codec.insert_offset, table_start, target_dll)
			if with_dll.is_empty():
				fail("Could not patch BZN mission DLL.")
				return PackedByteArray()
			current_bytes = with_dll
			if not path_codec.read(current_bytes, ver):
				fail("Could not decode BZN path table after DLL update.")
				return PackedByteArray()
		if not configure_mission:
			return current_bytes
		var req_paths: Array = contract.get("required", [])
		var rec_paths: Array = contract.get("recommended", [])
		var wanted: Array[String] = []
		for r_v in req_paths:
			var r := String(r_v)
			if not (r in wanted):
				wanted.append(r)
		if mis_id in ["strategy", "instant", "mpi", "duel"]:
			for r_v in rec_paths:
				var r := String(r_v)
				if r in ["Player_1", "Player_2", "Recycler", "RecyclerEnemy", "gtow1", "gtow2", "gtow3", "gtow4", "gtow5", "turretEnemy1", "turretEnemy2", "hold1", "hold2", "stage1", "Stage1"] and not (r in wanted):
					wanted.append(r)
		var existing_by_lower := {}
		for idx in path_codec.paths.size():
			existing_by_lower[String(path_codec.paths[idx]["name"]).to_lower()] = idx
		var path_edits := {}
		var ptr_ids := path_codec.pointer_counts(current_bytes)
		var next_id := 1
		for p: Dictionary in path_codec.paths:
			next_id = maxi(next_id, int(p["id"]) + 1)
		var next_slot := path_codec.paths.size()
		# Update existing edge_path to fit new terrain bounds
		if existing_by_lower.has("edge_path"):
			var e_idx: int = existing_by_lower["edge_path"]
			var e_rec: Dictionary = path_codec.paths[e_idx]
			path_edits[e_idx] = {
				"id": e_rec["id"],
				"name": e_rec["name"],
				"points": MissionProfiles.propose_edge_path(terrain),
				"type": 2,
			}
		for pname: String in wanted:
			var key := pname.to_lower()
			if existing_by_lower.has(key):
				continue
			var alloc_id := allocate_unique_pointer_id(ptr_ids, next_id)
			if alloc_id <= 0:
				alloc_id = next_id
			ptr_ids[alloc_id] = 1
			next_id = alloc_id + 1
			path_edits[next_slot] = {
				"id": alloc_id,
				"name": pname,
				"points": MissionProfiles.preset_points(pname, terrain, Vector2.INF),
				"type": MissionProfiles.preset_type(pname),
			}
			next_slot += 1
		if not path_edits.is_empty():
			current_bytes = path_codec.patch(current_bytes, path_edits)
	return current_bytes


static func _rewrite_trn_size(content: String, origin: Vector2i, dims: Vector2i, height: float) -> String:
	var min_x := origin.x * int(Terrain.SPACING)
	var min_z := origin.y * int(Terrain.SPACING)
	var width_m := dims.x * int(Terrain.SPACING)
	var depth_m := dims.y * int(Terrain.SPACING)
	var lines := content.replace("\r\n", "\n").split("\n")
	var out: PackedStringArray = []
	var in_size := false
	var wrote := {"minx": false, "minz": false, "width": false, "depth": false, "height": false}
	var values := {
		"minx": "MinX = %d" % min_x,
		"minz": "MinZ = %d" % min_z,
		"width": "Width = %d" % width_m,
		"depth": "Depth = %d" % depth_m,
		"height": "Height = %.1f" % height,
	}
	for line in lines:
		var trimmed := line.strip_edges()
		if trimmed.begins_with("[") and trimmed.ends_with("]"):
			if in_size:
				for k in wrote:
					if not wrote[k]:
						out.append(values[k])
			in_size = trimmed.to_lower() == "[size]"
			out.append(line)
			continue
		if in_size and trimmed.contains("="):
			var key := trimmed.get_slice("=", 0).strip_edges().to_lower()
			if values.has(key):
				out.append(values[key])
				wrote[key] = true
				continue
		out.append(line)
	if in_size:
		for k in wrote:
			if not wrote[k]:
				out.append(values[k])
	return "\r\n".join(out)


func save_project(document: Document, target: String) -> bool:
	return save_project_record(document, target, false)


## Canonical lock path for a target. Windows path identity is case-insensitive,
## so the target is simplified and lower-cased before the lock name is derived;
## two aliases of the same target can never acquire two different locks.
static func target_lock_path(target: String) -> String:
	var key := target.simplify_path().replace("\\", "/")
	if OS.get_name() == "Windows":
		key = key.to_lower()
	return key.get_base_dir().path_join("." + key.get_file() + ".lock")


static func _new_lock_token() -> String:
	return "%d-%s" % [OS.get_process_id(), Crypto.new().generate_random_bytes(12).hex_encode()]


## Reads the lock owner record. Legacy locks stored only a PID; they load as a
## record without a token and can only be replaced through the handle probe.
static func _read_lock_record(lock_path: String) -> Dictionary:
	var owner_path := lock_path.path_join("owner")
	var handle := FileAccess.open(owner_path, FileAccess.READ)
	if handle == null:
		return {}
	var length := handle.get_length()
	if length <= 0 or length > 64 * 1024:
		# The record is self-written and tiny; a replaced or corrupt file is
		# never read whole and never trusted.
		handle.close()
		return {}
	var text := handle.get_as_text()
	handle.close()
	var parsed: Variant = parse_json_text(text)
	if parsed is Dictionary:
		var record: Dictionary = parsed
		var schema_value: Variant = record.get("schema", 0)
		var pid_value: Variant = record.get("pid", 0)
		var token_value: Variant = record.get("token", "")
		if (schema_value is int or schema_value is float) \
				and (pid_value is int or pid_value is float) \
				and token_value is String:
			return record
		return {}
	if parsed is float or parsed is int:
		return {"pid": int(parsed)}
	return {}


## Target lock names are derived only from our own `.<map>.bzmag.lock` form.
static func _is_target_lock_name(name: String) -> bool:
	if not name.begins_with(".") or not name.to_lower().ends_with(".bzmag.lock"):
		return false
	var leaf := name.substr(1, name.length() - 6)
	if leaf.is_empty() or leaf.get_file() != leaf or not leaf.to_lower().ends_with(".bzmag"):
		return false
	return leaf.to_lower() != ".bzmag"


## Our target lock contains exactly one regular owner file, nothing else. A
## foreign directory that merely shares the lock name is never reclaimed.
static func _owned_target_lock_shape(lock_path: String) -> bool:
	var handle := DirAccess.open(lock_path)
	if handle == null:
		return false
	if not Array(handle.get_directories()).is_empty():
		return false
	var files := Array(handle.get_files())
	if files.size() != 1 or String(files[0]).to_lower() != "owner":
		return false
	return not handle.is_link("owner")


## Accepts the current schema/pid/token owner record and the legacy pid-only
## record this editor wrote before schema 1. Anything else is foreign data.
static func _read_target_lock_record(lock_path: String) -> Dictionary:
	var record := _read_lock_record(lock_path)
	if record.is_empty():
		return {}
	if record.has("schema"):
		var schema_value: Variant = record.get("schema", null)
		var pid_value: Variant = record.get("pid", null)
		var token_value: Variant = record.get("token", null)
		if (schema_value is int or schema_value is float) and is_finite(float(schema_value)) \
				and float(schema_value) == floorf(float(schema_value)) and int(schema_value) == LOCK_RECORD_SCHEMA \
				and (pid_value is int or pid_value is float) and is_finite(float(pid_value)) \
				and float(pid_value) == floorf(float(pid_value)) and int(pid_value) >= 0 \
				and token_value is String and not String(token_value).is_empty():
			return record
		return {}
	if record.size() == 1 and record.has("pid"):
		var legacy_pid: Variant = record.get("pid", null)
		if (legacy_pid is int or legacy_pid is float) and is_finite(float(legacy_pid)) \
				and float(legacy_pid) == floorf(float(legacy_pid)) and int(legacy_pid) >= 0:
			return record
	return {}


static func _dir_is_empty(path: String) -> bool:
	var handle := DirAccess.open(path)
	if handle == null:
		return false
	return Array(handle.get_files()).is_empty() and Array(handle.get_directories()).is_empty()


## True only while this writer still owns the exact lock generation it acquired.
func _lock_owned() -> bool:
	if _lock_dir.is_empty() or _lock_token.is_empty() or _lock_owner_handle == null:
		return false
	return String(_read_lock_record(_lock_dir).get("token", "")) == _lock_token


## Target-scoped writer ownership. The lock is a directory next to the target,
## so creation is atomic on the local filesystem. A live owner refuses a second
## writer; a dead owner or an owner file that never appeared is reclaimed.
##
## Ownership liveness is the open handle on the owner file, not the PID: the
## reclaimer must actually delete the owner record, and Windows refuses that
## deletion while the owning process holds the file open. A recycled PID whose
## process holds no handle is therefore correctly treated as dead, while a live
## owner can never lose its lock between the liveness check and the reclamation.
func _acquire_target_lock(target: String) -> String:
	var lock_path := target_lock_path(target)
	var token := _new_lock_token()
	for _attempt in LOCK_ACQUIRE_ATTEMPTS:
		if DirAccess.make_dir_absolute(lock_path) == OK:
			# The owner file is opened before it is written and stays open for the
			# whole save. If another reclaimer removed this just-created empty
			# directory, the open fails and the acquisition retries instead of
			# holding a lock that no longer exists at the canonical path.
			var owner := FileAccess.open(lock_path.path_join("owner"), FileAccess.WRITE)
			if owner == null:
				if DirAccess.get_files_at(lock_path).is_empty():
					DirAccess.remove_absolute(lock_path)
				continue
			var payload := JSON.stringify({"schema": LOCK_RECORD_SCHEMA, "pid": OS.get_process_id(), "token": token})
			owner.store_string(payload)
			owner.flush()
			_test_barrier("OWNER")
			# Acquisition succeeds only after the published record reads back as the
			# exact generation this writer wrote. A short, failed or replaced write
			# fails closed without publishing an artifact; the stale record is left
			# for the ordinary liveness probe to reclaim later.
			if not owner_record_matches(lock_path.path_join("owner"), payload):
				owner.close()
				return ""
			_lock_dir = lock_path
			_lock_token = token
			_lock_owner_handle = owner
			return lock_path
		if not exists(lock_path):
			continue
		# A lock path that is a reparse point or sits behind an unreadable parent
		# is a substituted object, not the lock this protocol creates. Reading its
		# owner or removing it through the target would cross the containment
		# boundary, so refuse the save.
		var state := _physical_entry_state(lock_path, target.get_base_dir())
		if state != EntryState.ENTRY_PLAIN:
			return ""
		# Only a directory is a lock this protocol creates. A file or device at the
		# lock name is foreign data and is never removed as a stale lock.
		if not DirAccess.dir_exists_absolute(lock_path):
			return ""
		var owner_path := lock_path.path_join("owner")
		if FileAccess.file_exists(owner_path) or DirAccess.dir_exists_absolute(owner_path):
			# Reclaim only a directory shaped exactly like our lock and carrying
			# a record this editor wrote. A foreign tree sharing the name is
			# refused rather than recursively deleted.
			if not _owned_target_lock_shape(lock_path) or _read_target_lock_record(lock_path).is_empty():
				return ""
			_test_barrier("LOCK")
			# The ownership generation is only replaceable when its owner record
			# can actually be deleted. An open writer handle makes that deletion
			# fail; anything else (a dead process, a recycled PID, an interrupted
			# acquisition) leaves the record deletable and therefore stale.
			if DirAccess.remove_absolute(owner_path) != OK and FileAccess.file_exists(owner_path):
				return ""
			if not _dir_is_empty(lock_path):
				# A successor generation filled the directory before our final
				# unlink; let the next attempt observe its live owner instead of
				# touching anything inside it.
				continue
			if DirAccess.remove_absolute(lock_path) != OK and DirAccess.dir_exists_absolute(lock_path):
				continue
			continue
		# The owner file may not have been written yet. Treat a fresh lock as
		# busy; only an old EMPTY ownerless directory is stale. Any unknown
		# contents make the directory foreign and fail closed.
		if not _dir_is_empty(lock_path):
			return ""
		var age := Time.get_unix_time_from_system() - FileAccess.get_modified_time(lock_path)
		if age < LOCK_OWNERLESS_GRACE_SECONDS:
			return ""
		if DirAccess.remove_absolute(lock_path) != OK and DirAccess.dir_exists_absolute(lock_path):
			continue
	return ""


## Releases only this writer's in-process ownership. It deliberately removes
## nothing from disk: after the handle closes, any path-based unlink races a
## takeover that may already own the canonical path. The next acquisition's
## delete-probe reclaims the now-stale owner record exactly once, so an old
## release can never delete, damage or replace a newer ownership generation.
func _release_target_lock(_lock_path: String) -> void:
	var owner := _lock_owner_handle
	_lock_dir = ""
	_lock_token = ""
	_lock_owner_handle = null
	if owner != null:
		owner.close()


## True only when the published owner record reads back byte-exact. A short,
## failed or replaced write is not an acquisition; callers fail closed instead
## of publishing under an unverified generation.
func owner_record_matches(path: String, payload: String) -> bool:
	var readback := FileAccess.open(path, FileAccess.READ)
	if readback == null:
		return false
	var matches := readback.get_as_text() == payload
	readback.close()
	return matches


## Deterministic test hook; only the editor/test build honors it. A packaged
## product ignores inherited environment variables and never pauses saves.
func _test_barrier(name: String) -> void:
	if not OS.has_feature("editor"):
		return
	var ready := OS.get_environment("BZMAG_RECOVERY_TEST_" + name + "_READY")
	if ready.is_empty():
		return
	var writer := FileAccess.open(ready, FileAccess.WRITE)
	if writer != null:
		writer.store_string(name)
		writer.close()
	var wait := OS.get_environment("BZMAG_RECOVERY_TEST_" + name + "_WAIT")
	if wait.is_empty():
		return
	var deadline := Time.get_ticks_msec() + 30000
	while not FileAccess.file_exists(wait) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(20)


## Conflict-safe recovery snapshot. Captures the full editor state without
## requiring unchanged source files; it is NOT an ordinary native export. An
## uncommitted Node Graph draft is part of that editor state: without it a
## reload would silently drop the only copy of the user's graph work.
func save_recovery_snapshot(document: Document, target: String, observed_files: Dictionary, studio_draft: Dictionary = {}, allow_stage_name: bool = false, profile: Variant = null) -> bool:
	return save_project_record(document, target, true, observed_files, studio_draft, allow_stage_name, profile)


## Target-scoped publication. One writer owns a target path at a time; a stale
## owner whose process is gone is reclaimed. The body keeps immutable sidecar
## blobs on any failed artifact rename, so a concurrent adopter can never lose
## the bytes another recovery references.
func save_project_record(document: Document, target: String, recovery: bool, observed_files: Dictionary = {}, studio_draft: Dictionary = {}, allow_stage_name: bool = false, profile: Variant = null) -> bool:
	recovery_classification = ""
	recovery_reason = ""
	recovery_dependencies = []
	if document.has_active_edit_gesture():
		return fail("Finish the active edit gesture before saving.")
	if not target.is_absolute_path() or target.get_extension().to_lower() != "bzmag":
		return fail("Choose a new .bzmag file in an existing folder.")
	if recovery:
		var leaf := target.get_file().to_lower()
		var allowed := leaf.begins_with("recovery-") or (allow_stage_name and leaf.begins_with("slot-"))
		if not allowed:
			return fail("A recovery snapshot must be named recovery-*.bzmag.")
	elif not document.package.check_sources():
		return fail(document.package.error)
	var lock_path := _acquire_target_lock(target)
	if lock_path.is_empty():
		return fail("Another recovery or project save owns this target.")
	var result := _save_project_record_body(document, target, recovery, observed_files, studio_draft, profile)
	_release_target_lock(lock_path)
	return result


func _profile_add(profile: Variant, key: String, start_usec: int) -> void:
	if profile != null and profile is Dictionary:
		profile[key] = int(profile.get(key, 0)) + int(Time.get_ticks_usec() - start_usec)


## NS22 F87-06: immutable recovery snapshot preparation. Runs on the calling
## (UI) thread and detaches every document-owned container from the record, so
## the background publisher can never race with later document edits.
func prepare_recovery_record(document: Document, studio_draft: Dictionary = {}, observed_files: Dictionary = {}) -> Dictionary:
	var record := {"schema": 2, "source": document.package.source_path, "files": document.package.files.duplicate(true)}
	record.merge(RecoveryState.state_record(document, studio_draft, null))
	return {
		"record": record,
		"source": document.package.source_path,
		"files": document.package.files.duplicate(true),
		"original_files": document.package.files.duplicate(true),
		"original_members": document.package.original_members.duplicate(),
		"original_members_reason": String(document.package.original_members_reason),
		"observed_files": observed_files.duplicate(true),
		"edit_revision": document.edit_revision,
	}


## Publishes a prepared immutable recovery snapshot without touching any live
## Document. Safe to call from a worker thread (F87-06).
func publish_prepared_recovery(prepared: Dictionary, target: String, profile: Variant = null) -> bool:
	recovery_classification = ""
	recovery_reason = ""
	recovery_dependencies = []
	if not target.is_absolute_path() or target.get_extension().to_lower() != "bzmag":
		return fail("Choose a new .bzmag file in an existing folder.")
	var leaf := target.get_file().to_lower()
	if not (leaf.begins_with("recovery-") or leaf.begins_with("slot-")):
		return fail("A recovery snapshot must be named recovery-*.bzmag.")
	if prepared.is_empty():
		return fail("Recovery snapshot preparation was empty.")
	var lock_path := _acquire_target_lock(target)
	if lock_path.is_empty():
		return fail("Another recovery or project save owns this target.")
	var result := _save_project_record_body(null, target, true, {}, {}, profile, prepared)
	_release_target_lock(lock_path)
	return result


func _save_project_record_body(document: Document, target: String, recovery: bool, observed_files: Dictionary, studio_draft: Dictionary, profile: Variant = null, prepared: Dictionary = {}) -> bool:
	var prepared_mode: bool = not prepared.is_empty()
	var file_snapshot: Dictionary
	var original_members: Dictionary
	var original_reason := ""
	var edit_generation := 0
	if exists(target):
		return fail("Choose a new .bzmag file in an existing folder.")
	var blob_dir_name := ""
	var blob_target := ""
	var blob_reuse := false
	var sidecar_baseline := false
	var record: Dictionary
	if prepared_mode:
		record = (prepared.get("record", {}) as Dictionary).duplicate(false)
		if record.is_empty():
			return fail("Recovery snapshot preparation was empty.")
		file_snapshot = prepared.get("files", {}) as Dictionary
		original_members = prepared.get("original_members", {}) as Dictionary
		original_reason = String(prepared.get("original_members_reason", ""))
		edit_generation = int(prepared.get("edit_revision", 0))
	else:
		file_snapshot = document.package.files
		original_members = document.package.original_members
		original_reason = String(document.package.original_members_reason)
		edit_generation = document.edit_revision
		record = {"schema": 2 if recovery else 1, "source": document.package.source_path, "files": document.package.files}
		var t_record := Time.get_ticks_usec() if profile != null else 0
		record.merge(RecoveryState.state_record(document, studio_draft if recovery else {}, profile))
		if profile != null:
			_profile_add(profile, "state_record_total", t_record)
	# Ordinary project files are portable: store in-tree source/profile paths
	# relative to the .bzmag folder. Recovery fingerprints keep their original
	# representation, and legacy absolute paths still resolve unchanged.
	if not recovery:
		var rel_source := ProjectPaths.relative_path(target.get_base_dir(), document.package.source_path)
		if not rel_source.is_empty():
			record["source"] = rel_source
		var saved_profile := String(record.get("assetProfile", ""))
		if not saved_profile.is_empty() and saved_profile.is_absolute_path():
			var rel_profile := ProjectPaths.relative_path(target.get_base_dir(), saved_profile)
			if not rel_profile.is_empty():
				record["assetProfile"] = rel_profile
				if record.get("dependencies", null) is Dictionary:
					(record["dependencies"] as Dictionary)["assetProfile"] = rel_profile
	var t_prof := Time.get_ticks_usec() if profile != null else 0
	if recovery:
		var original_files: Dictionary = (prepared.get("original_files", {}) as Dictionary).duplicate() if prepared_mode else document.package.files.duplicate()
		var observed_copy: Dictionary = (prepared.get("observed_files", {}) as Dictionary).duplicate() if prepared_mode else observed_files.duplicate()
		record["recovery"] = true
		record["originalFiles"] = original_files
		record["observedFiles"] = observed_copy
		record["editGeneration"] = edit_generation
		# Binds the artifact to the exact edited state it claims to hold. The
		# reader recomputes it after applying the record, so a truncated or
		# semantically incomplete snapshot is refused instead of reported saved.
		t_prof = Time.get_ticks_usec() if profile != null else 0
		record["stateFingerprint"] = RecoveryState.fingerprint(record)
		if profile != null:
			_profile_add(profile, "fingerprint", t_prof)
		# Immutable original bytes: the recovery no longer depends on the live
		# source folder still holding the bytes the edits were made against.
		# Small baselines travel inside the artifact; larger ones are published
		# as content-addressed sidecar blobs next to it.
		blob_dir_name = target.get_file() + ".blobs"
		t_prof = Time.get_ticks_usec() if profile != null else 0
		var baseline := RecoveryState.encode_baseline(file_snapshot, original_members, original_reason, blob_dir_name)
		if profile != null:
			_profile_add(profile, "baseline_encode", t_prof)
			t_prof = Time.get_ticks_usec()
		var baseline_classification := RecoveryState.classify_baseline(baseline)
		if profile != null:
			_profile_add(profile, "baseline_classify", t_prof)
			t_prof = Time.get_ticks_usec()
		record["baseline"] = baseline
		record["baselineIdentity"] = RecoveryState.baseline_identity(original_files, baseline)
		if profile != null:
			_profile_add(profile, "baseline_identity", t_prof)
		record["recoveryClassification"] = String(baseline_classification.get("classification", RecoveryState.CLASSIFICATION_FAILED))
		record["recoveryReason"] = String(baseline_classification.get("reason", ""))
		record["recoveryDependencies"] = baseline_classification.get("dependencies", [])
		sidecar_baseline = String(baseline.get("storage", "embedded")) == "sidecar"
		if sidecar_baseline:
			# An existing folder is adopted only when it is byte-for-byte the
			# manifest this attempt would publish. That makes an interrupted
			# publication between blob and artifact rename recoverable without
			# deleting or trusting a folder by its name or age.
			blob_target = target.get_base_dir().path_join(blob_dir_name)
			if exists(blob_target):
				if not recovery_blobs_match(blob_target, baseline, original_members):
					return fail("An existing recovery blob folder does not match this baseline.")
				blob_reuse = true
	var stage := target.get_base_dir().path_join(".bzmag-" + nonce())
	sweep_abandoned_stages(target.get_base_dir())
	t_prof = Time.get_ticks_usec() if profile != null else 0
	if not _begin_owned_stage(stage):
		return fail("Could not reserve staging folder.")
	if profile != null:
		_profile_add(profile, "stage_dir_create", t_prof)
	var temporary := stage.path_join("project.bzmag")
	t_prof = Time.get_ticks_usec() if profile != null else 0
	var bytes := JSON.stringify(record, "", true, true).to_utf8_buffer()
	if profile != null:
		_profile_add(profile, "json_stringify", t_prof)
		t_prof = Time.get_ticks_usec()
	var ok := write_bytes(temporary, bytes)
	if profile != null:
		_profile_add(profile, "stage_write", t_prof)
		t_prof = Time.get_ticks_usec()
	if ok:
		ok = FileAccess.get_file_as_bytes(temporary) == bytes
	if profile != null:
		_profile_add(profile, "write_readback", t_prof)
	var baseline_record: Dictionary = record.get("baseline", {})
	if ok and sidecar_baseline and not blob_reuse:
		t_prof = Time.get_ticks_usec() if profile != null else 0
		ok = write_recovery_blobs(stage.path_join(blob_dir_name), baseline_record, original_members)
		if profile != null:
			_profile_add(profile, "blob_write", t_prof)
	if ok:
		if sidecar_baseline and not blob_reuse:
			# Blobs publish before the artifact: an artifact must never reference a
			# sidecar that is not already complete and verified.
			t_prof = Time.get_ticks_usec() if profile != null else 0
			var blob_ok: bool = exists(blob_target) or DirAccess.rename_absolute(stage.path_join(blob_dir_name), blob_target) == OK
			if profile != null:
				_profile_add(profile, "blob_publish_rename", t_prof)
			if not blob_ok:
				_cleanup_owned_stage(stage)
				return fail("Could not publish the recovery blob folder.")
			_test_barrier("BLOBS")
		# The staged bytes are published only while this writer still holds the
		# exact ownership generation it acquired. A displaced lock must never
		# authorize a commit: another writer may already be publishing here.
		if ok and not _lock_owned():
			_cleanup_owned_stage(stage)
			return fail("Target ownership changed while the artifact was staged; nothing was published.")
		t_prof = Time.get_ticks_usec() if profile != null else 0
		ok = not exists(target) and DirAccess.rename_absolute(temporary, target) == OK
		if profile != null:
			_profile_add(profile, "artifact_publish_rename", t_prof)
		if ok:
			_test_barrier("ARTIFACT")
		# A published blob folder is immutable and is never deleted by a failed
		# artifact rename. A concurrent or later writer may already have adopted
		# these exact bytes, so removing them could destroy the only copy another
		# recovery references. Orphan folders are content-addressed and reusable.
	t_prof = Time.get_ticks_usec() if profile != null else 0
	_cleanup_owned_stage(stage)
	if profile != null:
		_profile_add(profile, "stage_cleanup", t_prof)
	if ok and recovery:
		# A recovery save is only reported successful when the artifact it just
		# published reopens, reproduces the exact state it recorded, and its own
		# baseline passes the independent classification/decode check. A partial
		# artifact is preserved but never advertised as complete.
		var verify := Document.new()
		t_prof = Time.get_ticks_usec() if profile != null else 0
		var verify_opened: bool = verify.open(target)
		if profile != null:
			_profile_add(profile, "verify_reopen", t_prof)
			t_prof = Time.get_ticks_usec()
		if not verify_opened:
			recovery_classification = RecoveryState.CLASSIFICATION_FAILED
			recovery_reason = "The written artifact did not reopen."
			return fail("Recovery snapshot was written to " + target + " but does not reopen: " + verify.error)
		# Verify the state the reopened artifact actually reconstructed, including
		# the draft it decoded from its fingerprint-verified baseline. Comparing
		# against the original supplied studio_draft would accept an artifact whose
		# embedded draft differs from the one the writer was asked to capture.
		var verify_fp_ok: bool = String(verify.recovery_state_fingerprint(verify.recovered_studio_draft)) == String(record["stateFingerprint"])
		if profile != null:
			_profile_add(profile, "verify_fingerprint", t_prof)
			t_prof = Time.get_ticks_usec()
		if not verify_fp_ok:
			recovery_classification = RecoveryState.CLASSIFICATION_FAILED
			recovery_reason = "The written artifact does not reproduce the edited state."
			return fail("Recovery snapshot was written to " + target + " but does not reproduce the edited state.")
		var artifact_record: Variant = parse_json_text(FileAccess.get_file_as_string(target))
		if profile != null:
			_profile_add(profile, "verify_parse_json", t_prof)
			t_prof = Time.get_ticks_usec()
		if not artifact_record is Dictionary:
			recovery_classification = RecoveryState.CLASSIFICATION_FAILED
			recovery_reason = "The written artifact is not valid JSON."
			return fail("Recovery snapshot was written to " + target + " but is not a valid artifact.")
		var artifact_classification := RecoveryState.classify_artifact(artifact_record, target.get_base_dir())
		if profile != null:
			_profile_add(profile, "verify_classify_artifact", t_prof)
		var classification := String(artifact_classification.get("classification", RecoveryState.CLASSIFICATION_FAILED))
		if classification != String(record["recoveryClassification"]):
			recovery_classification = RecoveryState.CLASSIFICATION_FAILED
			recovery_reason = "The written artifact's classification disagrees with its own baseline."
			return fail("Recovery snapshot was written to " + target + " but its recovery classification is inconsistent.")
		recovery_classification = classification
		recovery_reason = String(artifact_classification.get("reason", ""))
		recovery_dependencies = artifact_classification.get("dependencies", [])
	if ok:
		error = ""
		return true
	return fail("Project save failed. Choose a new writable path.")


func export_native(document: Document, target: String, options: Dictionary = {}) -> bool:
	if document.has_active_edit_gesture():
		return fail("Finish the active edit gesture before exporting.")
	if document.has_preview():
		return fail("Apply or clear the terrain preview before exporting.")
	target = target.simplify_path()
	if not target.is_absolute_path() or exists(target):
		return fail("Choose a new export folder.")
	var package := document.package
	var missing_dependencies := package.missing_external_dependencies()
	if not missing_dependencies.is_empty():
		return fail("Recovery requires external package member(s) that are missing or changed: %s. Restore the original folder or load an independent recovery." % ", ".join(missing_dependencies))
	if not package.check_sources():
		return fail(package.error)
	var asset_plan := {}
	if bool(options.get("export_dependencies", false)):
		var reg: Variant = options.get("registry", null)
		var registry: ModRegistry = reg if reg is Object and reg.has_method("resolve_content_environment") else ModRegistry.new()
		var game_dir := String(options.get("game_dir", registry.last_game_dir))
		var vrv_dir := String(options.get("vrv_dir", registry.last_vrv_dir))
		if not game_dir.strip_edges().is_empty() and registry.last_game_dir != game_dir:
			registry.discover_installed(game_dir, vrv_dir)
		var extra_roots: Array = options.get("extra_roots", [])
		asset_plan = ExportAssets.plan(document, registry, game_dir, vrv_dir, extra_roots, bool(options.get("require_stock_resolution", true)))
		if not bool(asset_plan.get("ok", false)):
			return fail("Could not export required user assets: " + String(asset_plan.get("error", "unknown asset resolution failure")))
	var bzn := PackedByteArray()
	var suffix := PackedByteArray()
	var object_shift := 0
	var wat := PackedByteArray()
	var sky := PackedByteArray()
	if document.has_water_file_edits():
		wat = Water.encode(package.water_bytes, document.water_edits, document.water_heights)
		if wat.is_empty():
			return fail("The native water edits could not be applied to this map.")
	if document.has_environment_edits():
		if package.sky_name.is_empty() or package.sky_bytes.is_empty() or not SkyEnv.is_writable(package.sky_env):
			return fail("Cannot export environment edits: " + String(package.sky_env.get("writeRefusalReason", "this map has no verified writable native .SKY layout.")))
		sky = SkyEnv.encode_sky(package.sky_bytes, document.environment_edits)
		if sky.is_empty():
			return fail("The native .SKY environment edits could not be encoded.")
	if not document.path_edits.is_empty() or document.has_object_file_edits() or document.has_mission_dll_edit():
		var source_bzn := package.member_bytes(package.bzn_name)
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		if source_bzn.is_empty() or digest.update(source_bzn) != OK or digest.finish().hex_encode() != package.files[package.bzn_name]:
			return fail("BZN changed while preparing mission edits.")
		source_bzn = BznText.binary(source_bzn)
		suffix = source_bzn.slice(package.path_codec.table_end)
		if document.has_object_file_edits():
			if package.object_count_offset < 0 or package.object_insert_offset <= package.object_count_offset or package.object_insert_offset >= package.path_codec.table_start - 7:
				return fail("This BZN layout does not support native object edits yet.")
			if document.object_count() > BznObjects.MAX_OBJECTS:
				return fail("Object count exceeds the native BZN limit (%d)." % BznObjects.MAX_OBJECTS)
			var pointer_counts := package.path_codec.pointer_counts(source_bzn)
			var next_pointer_id := 1
			for ptr_id: int in pointer_counts:
				if ptr_id < 4294967295:
					next_pointer_id = maxi(next_pointer_id, ptr_id + 1)
			var blocks: Array = []
			for addition: Dictionary in document.object_additions:
				var allocated_ptr := allocate_unique_pointer_id(pointer_counts, next_pointer_id)
				if allocated_ptr <= 0:
					return fail("No unused native object pointer ID is available.")
				pointer_counts[allocated_ptr] = 1
				next_pointer_id = 1 if allocated_ptr >= 4294967295 else allocated_ptr + 1
				var add_label := String(addition["label"])
				var add_seq := int(addition["sequence"])
				if add_label.is_empty():
					add_seq = add_seq | 0x800000
				else:
					add_seq = add_seq & ~0x800000
				var block := PackedByteArray()
				if bool(addition.get("native_class", false)):
					var add_odf := String(addition.get("odf", ""))
					var add_team := int(addition.get("team", 0))
					block = BznObjects.build_native_class_block(add_odf, add_seq, add_label, addition["transform"], allocated_ptr, add_team, package.bzn_version)
					if block.is_empty():
						return fail("No verified native class builder for ODF '%s' on BZN %d." % [add_odf, package.bzn_version])
				else:
					var template_idx := int(addition.get("template", -1))
					if template_idx < 0 or template_idx >= package.objects.size():
						return fail("Missing native object template for insertion.")
					var template: Dictionary = package.objects[template_idx]
					var add_odf := String(addition.get("odf", ""))
					if add_odf.is_empty() and document.object_odf_edits.has(template_idx):
						add_odf = String(document.object_odf_edits[template_idx])
					block = BznObjects.build_block(source_bzn, template, add_seq, add_label, addition["transform"], allocated_ptr, add_odf)
				blocks.append(block)
			var removals: Array = []
			for index: int in document.object_removals:
				if index < 0 or index >= package.objects.size():
					return fail("Invalid object removal index.")
				var ptr_id := int(package.objects[index]["flag8"])
				if ptr_id > 0 and int(pointer_counts.get(ptr_id, 0)) > 1:
					return fail("Cannot remove an object referenced by another mission record.")
				removals.append(index)
			var patch := BznObjects.patch_objects(source_bzn, package.objects, document.object_export_edits(),
				removals, blocks, package.object_count_offset, package.object_insert_offset, document.object_label_edits, document.object_odf_edits)
			if patch.is_empty():
				return fail("The native object edits could not be applied to this BZN.")
			bzn = patch["bytes"]
			object_shift = int(patch["shift"])
			package.path_codec.shift(object_shift)
		else:
			bzn = source_bzn
		if document.has_mission_dll_edit():
			if package.object_insert_offset < 0 or package.object_insert_offset + object_shift >= package.path_codec.table_start - 7:
				package.path_codec.shift(-object_shift)
				return fail("This BZN layout does not support native mission DLL edits.")
			var shifted_insert := package.object_insert_offset + object_shift
			var shifted_table := package.path_codec.table_start
			var before_dll_len := bzn.size()
			var dll_patched := BznObjects.patch_mission_dll(bzn, shifted_insert, shifted_table, document.effective_mission_dll())
			if dll_patched.is_empty():
				package.path_codec.shift(-object_shift)
				return fail("Could not patch native BZN mission DLL.")
			var dll_shift := dll_patched.size() - before_dll_len
			bzn = dll_patched
			object_shift += dll_shift
			package.path_codec.shift(dll_shift)
		if not document.path_edits.is_empty():
			bzn = package.path_codec.patch(bzn, document.path_edits)
		package.path_codec.shift(-object_shift)
	var stage := target.get_base_dir().path_join(".bzmag-" + nonce())
	sweep_abandoned_stages(target.get_base_dir())
	if not _begin_owned_stage(stage):
		return fail("Could not reserve export staging folder.")
	# Compose enabled sculpt, shape, color and shader layers into export staging only.
	# The editable document, its BZMAG layers and its Undo history stay untouched.
	var export_edits := document.export_heights()
	var export_colors := document.export_colors()
	var export_tiles := document.export_tiles()
	var terrain := package.terrain.encode(export_edits, export_colors, export_tiles)
	var trn_bytes := PackedByteArray()
	if document.has_tile_texture_edits() and not package.trn_name.is_empty():
		var rewritten_trn := _rewrite_trn_textures(package.member_bytes(package.trn_name).get_string_from_utf8(), document.tile_texture_edits)
		trn_bytes = rewritten_trn.to_utf8_buffer()
	var names := PackedStringArray(package.files.keys())
	if not document.shape_export_error().is_empty():
		return rollback(stage, names, document.shape_export_error())
	if not document.shader_export_error().is_empty():
		return rollback(stage, names, document.shader_export_error())
	var hashes := {}
	for name in names:
		var output := stage.path_join(name)
		var expected: String = package.files[name]
		if name == package.terrain_name and (not export_edits.is_empty() or not export_colors.is_empty() or not export_tiles.is_empty() or package.terrain.has_material_edits()):
			if not write_bytes(output, terrain) or FileAccess.get_file_as_bytes(output) != terrain:
				return rollback(stage, names, "Could not write and verify " + name)
			expected = FileAccess.get_sha256(output)
		elif name == package.bzn_name and not bzn.is_empty():
			if not write_bytes(output, bzn) or FileAccess.get_file_as_bytes(output) != bzn:
				return rollback(stage, names, "Could not write and verify " + name)
			expected = FileAccess.get_sha256(output)
		elif name == package.water_name and not wat.is_empty():
			if not write_bytes(output, wat) or FileAccess.get_file_as_bytes(output) != wat:
				return rollback(stage, names, "Could not write and verify " + name)
			expected = FileAccess.get_sha256(output)
		elif name == package.sky_name and not sky.is_empty():
			if not write_bytes(output, sky) or FileAccess.get_file_as_bytes(output) != sky:
				return rollback(stage, names, "Could not write and verify " + name)
			expected = FileAccess.get_sha256(output)
		elif name == package.trn_name and not trn_bytes.is_empty():
			if not write_bytes(output, trn_bytes) or FileAccess.get_file_as_bytes(output) != trn_bytes:
				return rollback(stage, names, "Could not write and verify " + name)
			expected = FileAccess.get_sha256(output)
		elif package.has_embedded_member(name):
			var embedded := package.member_bytes(name)
			if not write_bytes(output, embedded) or FileAccess.get_file_as_bytes(output) != embedded:
				return rollback(stage, names, "Could not write and verify recovered member " + name)
			expected = FileAccess.get_sha256(output)
		else:
			var source := package.member_path(name)
			if not FileAccess.file_exists(source):
				return rollback(stage, names, "Recovery is missing external package member " + name + ". Restore the original folder or load an independent recovery.")
			if DirAccess.copy_absolute(source, output) != OK:
				return rollback(stage, names, "Could not copy external package member " + name)
		if expected == "" or FileAccess.get_sha256(output) != expected:
			return rollback(stage, names, "Member verification failed for " + name)
		hashes[name] = expected
	var extra_files: Dictionary = asset_plan.get("files", {}) if not asset_plan.is_empty() else {}
	for key_v in extra_files:
		var rec: Dictionary = extra_files[key_v]
		var extra_name := String(rec.get("name", ""))
		var extra_source := String(rec.get("source", ""))
		var extra_output := stage.path_join(extra_name)
		if extra_name.is_empty() or extra_source.is_empty() or FileAccess.file_exists(extra_output) 				or not FileAccess.file_exists(extra_source):
			return rollback(stage, names, "Could not export required user asset: " + extra_name)
		if DirAccess.copy_absolute(extra_source, extra_output) != OK:
			return rollback(stage, names, "Could not copy required user asset " + extra_name)
		if FileAccess.get_sha256(extra_output) != FileAccess.get_sha256(extra_source):
			return rollback(stage, names, "User asset verification failed for " + extra_name)
	var reimport := Package.new()
	# Verify against the composed export heights, which may include unbaked
	# sculpt deltas that are intentionally absent from the editable document.
	var expected_heights := package.terrain.heights.duplicate()
	for index: int in export_edits:
		if index >= 0 and index < expected_heights.size():
			expected_heights[index] = float(export_edits[index])
	if not reimport.open(stage.path_join(package.source_path.get_file())) or reimport.files != hashes or reimport.terrain.heights != expected_heights:
		return rollback(stage, names, "Export re-import failed. " + reimport.error)
	for layer in [Terrain.Layer.COLOR, Terrain.Layer.TILES]:
		# Reimport oracle uses composed export colors/tiles, not the editable committed
		# edits: unbaked color/shader layers are present in the TER but absent there.
		var edits: Dictionary = export_colors if layer == Terrain.Layer.COLOR else export_tiles
		for index: int in edits:
			if reimport.terrain.material_value(layer, index) != edits[index]:
				return rollback(stage, names, "Modified terrain material did not re-import as edited.")
	for layer in [2, 3, 4]:
		var lane_edits: Dictionary = package.terrain.weight_edits.get(layer, {})
		for index: int in lane_edits:
			if reimport.terrain.material_value(layer, index) != int(lane_edits[index]):
				return rollback(stage, names, "Modified terrain weight lane did not re-import as edited.")
	if not wat.is_empty():
		if reimport.water == null or reimport.water.width != package.water.width or reimport.water.depth != package.water.depth or reimport.water.invalid_layer_flags != package.water.invalid_layer_flags:
			return rollback(stage, names, "Modified water did not re-import as edited.")
		var reimported := {}
		for entry: Dictionary in reimport.water.layers:
			reimported[int(entry["index"])] = entry
		for entry: Dictionary in document.water_layers_effective():
			var index := int(entry["index"])
			if not reimported.has(index) or reimported[index]["tiles"] != entry["tiles"] or absf(float(reimported[index]["height"]) - float(entry["height"])) > 0.0005:
				return rollback(stage, names, "Modified water did not re-import as edited.")
		if reimported.size() != document.water_layers_effective().size():
			return rollback(stage, names, "Modified water did not re-import as edited.")
	if not sky.is_empty():
		if not SkyEnv.is_writable(reimport.sky_env) or reimport.sky_bytes.size() != package.sky_bytes.size():
			return rollback(stage, names, "Modified .SKY did not re-import cleanly.")
		var eff_env := document.effective_environment()
		var reimp_fields: Dictionary = reimport.sky_env.get("fields", {})
		for k: String in eff_env:
			var want: Variant = eff_env[k]
			var got: Variant = reimp_fields.get(k, null)
			if want is Array and got is Array and (want as Array).size() == 4 and (got as Array).size() == 4:
				for ci in 4:
					if absf(float(want[ci]) - float(got[ci])) > 0.0005:
						return rollback(stage, names, "Modified .SKY color '%s' did not re-import as edited." % k)
			elif (want is float or want is int) and (got is float or got is int):
				if absf(float(want) - float(got)) > 0.0005:
					return rollback(stage, names, "Modified .SKY value '%s' did not re-import as edited." % k)
	if not bzn.is_empty():
		var path_indices := document.path_indices()
		if reimport.path_codec.table_start != package.path_codec.table_start + object_shift or reimport.paths.size() != path_indices.size() or bzn.slice(reimport.path_codec.table_end) != suffix:
			return rollback(stage, names, "Modified BZN did not retain the expected path table and original trailer.")
		if reimport.mission_dll != document.effective_mission_dll():
			return rollback(stage, names, "Modified BZN mission DLL did not re-import as edited.")
		for index in reimport.paths.size():
			if not Document.same_path_fields(reimport.paths[index], document.path_at(path_indices[index])):
				return rollback(stage, names, "Modified BZN path did not re-import as edited.")
		if reimport.objects.size() != document.object_count():
			return rollback(stage, names, "Modified BZN did not re-import the expected native object count.")
		for index in reimport.objects.size():
			if BznObjects.fields(reimport.objects[index]) != expected_object_fields(document, index):
				return rollback(stage, names, "Modified BZN object did not re-import as edited.")
	if not trn_bytes.is_empty():
		var reimp_tex: Dictionary = reimport.metadata.get("trn", {}).get("texture", {})
		for slot: int in document.tile_texture_edits:
			var want_t := String(document.tile_texture_edits[slot])
			var got_t := String(reimp_tex.get("tiletexture%d" % slot, "")).strip_edges().trim_prefix('"').trim_suffix('"')
			if got_t != want_t:
				return rollback(stage, names, "Modified .TRN TileTexture%d did not re-import cleanly." % slot)
	if not package.check_sources():
		return rollback(stage, names, package.error)
	if exists(target) or DirAccess.rename_absolute(stage, target) != OK:
		return rollback(stage, names, "Could not publish export to the new folder.")
	_release_stage_owner()
	return true


static func _rewrite_trn_textures(content: String, slot_edits: Dictionary) -> String:
	# Surgical line-level patch: keep every untouched line, comment, spacing,
	# terminator and unknown section byte-for-byte (including CRLF or LF).
	var pieces := content.split("\r\n", true)
	var sep := "\r\n"
	if pieces.size() == 1:
		pieces = content.split("\n", true)
		sep = "\n"
		if pieces.size() == 1:
			pieces = content.split("\r", true)
			sep = "\r"
	var out: PackedStringArray = []
	var in_tex := false
	var saw_tex := false
	var written_slots := {}
	var line_count := pieces.size()
	for idx in line_count:
		var line := pieces[idx]
		var trimmed := line.strip_edges()
		if trimmed.begins_with("[") and trimmed.ends_with("]"):
			if in_tex:
				for slot: int in slot_edits:
					if not written_slots.has(slot):
						var v := String(slot_edits[slot]).strip_edges()
						if not v.is_empty():
							out.append('TileTexture%d = "%s"' % [slot, v])
						written_slots[slot] = true
			in_tex = trimmed.to_lower() == "[texture]"
			if in_tex:
				saw_tex = true
			out.append(line)
			continue
		if in_tex and trimmed.contains("="):
			var key := trimmed.get_slice("=", 0).strip_edges().to_lower()
			if key.begins_with("tiletexture"):
				var idx_str := key.substr(11)
				if idx_str.is_valid_int():
					var slot := idx_str.to_int()
					if slot_edits.has(slot):
						written_slots[slot] = true
						var v := String(slot_edits[slot]).strip_edges()
						if not v.is_empty():
							# Preserve leading whitespace of a patched line.
							var leading := ""
							for ch in line:
								if ch == " " or ch == "\t":
									leading += ch
								else:
									break
							out.append('%sTileTexture%d = "%s"' % [leading, slot, v])
						continue
		out.append(line)
	if in_tex:
		for slot: int in slot_edits:
			if not written_slots.has(slot):
				var v := String(slot_edits[slot]).strip_edges()
				if not v.is_empty():
					out.append('TileTexture%d = "%s"' % [slot, v])
				written_slots[slot] = true
	elif not saw_tex:
		var any_nonempty := false
		for slot: int in slot_edits:
			if not String(slot_edits[slot]).strip_edges().is_empty():
				any_nonempty = true
				break
		if any_nonempty:
			if content.ends_with(sep) or content.is_empty():
				out.append("")
			out.append("[Texture]")
			var sorted_slots := slot_edits.keys()
			sorted_slots.sort()
			for slot_v in sorted_slots:
				var slot := int(slot_v)
				var v := String(slot_edits[slot]).strip_edges()
				if not v.is_empty():
					out.append('TileTexture%d = "%s"' % [slot, v])
	return sep.join(out)

static func allocate_unique_pointer_id(used_ids: Dictionary, start: int = 1, max_probes: int = 65536) -> int:
	var candidate := start if start >= 1 and start <= 4294967295 else 1
	var limit := mini(max_probes, 4294967295)
	for _attempt in limit:
		if not used_ids.has(candidate):
			return candidate
		candidate = 1 if candidate >= 4294967295 else candidate + 1
	return -1


static func expected_object_fields(document: Document, view: int) -> Dictionary:
	return {"odf": document.object_odf(view), "label": document.object_label(view), "team": document.object_team(view),
		"sequence": document.object_sequence(view), "transform": document.object_transform(view)}


func write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(bytes)
	output.flush()
	var ok := output.get_error() == OK
	output.close()
	return ok


func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


func nonce() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


func discard(stage: String, names: PackedStringArray) -> void:
	remove_tree(stage, stage)
	_release_stage_owner()


## Windows resolves these names to devices even with a directory prefix, and a
## trailing space or dot is silently normalized by the normal path APIs. A
## recursive cleanup must never hand such a name to a filesystem call.
const WINDOWS_RESERVED_NAMES := ["CON", "PRN", "AUX", "NUL",
	"COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
	"LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"]


static func _safe_tree_entry(name: String) -> bool:
	if name.is_empty() or name == "." or name == "..":
		return false
	if name.contains("/") or name.contains("\\") or name.contains(":"):
		return false
	if name != name.strip_edges() or name.ends_with("."):
		return false
	var stem := name.get_slice(".", 0).to_upper()
	return not WINDOWS_RESERVED_NAMES.has(stem)


## Entry identity through the parent directory. An unreadable parent is
## ENTRY_UNCERTAIN, never a plain entry: a caller that cannot prove what it is
## about to touch must not touch it (fail closed).
static func _entry_state(path: String) -> int:
	var parent := path.get_base_dir()
	var name := path.get_file()
	if parent.is_empty() or name.is_empty():
		return EntryState.ENTRY_UNCERTAIN
	var handle := DirAccess.open(parent)
	if handle == null:
		return EntryState.ENTRY_UNCERTAIN
	if handle.is_link(name):
		return EntryState.ENTRY_LINK
	return EntryState.ENTRY_PLAIN


## Reparse-point test for an absolute path. The directory handle is opened on
## the parent (inside the containment boundary) and the entry itself is queried,
## so a junction is detected without traversing it. Uncertainty reads as false
## for callers that only need the yes/no question; recursive removal uses
## `_entry_state` so it can fail closed instead.
static func is_link_path(path: String) -> bool:
	return _entry_state(path) == EntryState.ENTRY_LINK


## Canonical path identity. Windows is case-insensitive, so comparison is
## case-folded there; both forms are separator-normalized and stripped of a
## trailing separator so `V:/x` and `v:\x\` name the same boundary.
static func _canonical_key(path: String) -> String:
	var key := path.simplify_path().replace("\\", "/")
	while key.length() > 1 and key.ends_with("/"):
		key = key.substr(0, key.length() - 1)
	if OS.get_name() == "Windows":
		key = key.to_lower()
	return key


## Canonical containment test. `root` is the highest path this writer may touch;
## every recursive step is checked against it before any filesystem access.
static func _within_tree(path: String, root: String) -> bool:
	if root.is_empty():
		return true
	var candidate := _canonical_key(path)
	var boundary := _canonical_key(root)
	return candidate == boundary or candidate.begins_with(boundary + "/")


## Physical containment, not only lexical membership. Every component between
## `root` and `path` is resolved one parent directory at a time; a reparse point
## anywhere on that path, or a parent that cannot be opened, is UNCERTAIN. The
## final component's own state is returned, so a final-entry junction can still
## be removed as the link entry itself.
static func _physical_entry_state(path: String, root: String) -> int:
	if not _within_tree(path, root):
		return EntryState.ENTRY_UNCERTAIN
	var boundary := root.simplify_path()
	if _canonical_key(path) == _canonical_key(boundary):
		return _entry_state(path)
	if _entry_state(boundary) != EntryState.ENTRY_PLAIN:
		return EntryState.ENTRY_UNCERTAIN
	var relative := _canonical_key(path).substr(_canonical_key(boundary).length())
	var segments := relative.trim_prefix("/").split("/", false)
	var current := boundary
	for index in maxi(0, segments.size() - 1):
		current = current.path_join(segments[index])
		if _entry_state(current) != EntryState.ENTRY_PLAIN or not DirAccess.dir_exists_absolute(current):
			return EntryState.ENTRY_UNCERTAIN
	return _entry_state(path)


## Removes a folder tree this writer created itself (a private stage or a
## just-published sidecar whose artifact rename failed). `root` bounds every
## recursive step, a reparse point is removed as the link entry itself and never
## traversed, an uncertain entry is never touched, and device-resolving or
## trailing-space/dot names are refused instead of being resolved. Never used
## on a path the writer does not own.
func remove_tree(path: String, root: String = "") -> void:
	var boundary := root if not root.is_empty() else path
	if not _within_tree(path, boundary):
		return
	var state := _physical_entry_state(path, boundary)
	if state == EntryState.ENTRY_UNCERTAIN:
		# Parent access failed or an intermediate component is a reparse point:
		# the physical target is unknown, so nothing below it may be traversed.
		return
	if state == EntryState.ENTRY_LINK:
		# The link entry is ours; its target may point anywhere. Remove only the
		# link, never the content it references.
		DirAccess.remove_absolute(path)
		return
	if DirAccess.dir_exists_absolute(path):
		for name in DirAccess.get_directories_at(path):
			if _safe_tree_entry(name):
				remove_tree(path.path_join(name), boundary)
		for name in DirAccess.get_files_at(path):
			if _safe_tree_entry(name):
				DirAccess.remove_absolute(path.path_join(name))
		# Re-validate immediately before the final removal: a directory swapped
		# for a link after the first check must not be removed through.
		if _physical_entry_state(path, boundary) == EntryState.ENTRY_PLAIN:
			DirAccess.remove_absolute(path)
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## True when an existing folder is exactly the sidecar this baseline would
## publish: the same file set, and every file's size and SHA-256 match the
## manifest. Only such a folder may be adopted; it is never removed afterwards.
func recovery_blobs_match(dir: String, baseline: Dictionary, captured: Dictionary) -> bool:
	var members: Variant = baseline.get("members", {})
	if not members is Dictionary or (members as Dictionary).is_empty():
		return false
	var found := DirAccess.get_files_at(dir)
	var expected := {}
	for name_value in (members as Dictionary):
		var name := String(name_value)
		var entry_value: Variant = (members as Dictionary)[name]
		if not entry_value is Dictionary:
			return false
		var digest := String((entry_value as Dictionary).get("sha256", ""))
		if digest.is_empty():
			return false
		expected[digest] = true
		var path := dir.path_join(digest)
		var bytes_value: Variant = captured.get(name, null)
		if not bytes_value is PackedByteArray or (bytes_value as PackedByteArray).is_empty():
			return false
		var bytes: PackedByteArray = bytes_value
		if bytes.size() != int((entry_value as Dictionary).get("size", -1)):
			return false
		if RecoveryState.sha256_bytes(bytes) != digest:
			return false
		var input := FileAccess.open(path, FileAccess.READ)
		if input == null or input.get_length() != bytes.size():
			if input != null:
				input.close()
			return false
		var stored := input.get_buffer(bytes.size())
		input.close()
		if RecoveryState.sha256_bytes(stored) != digest:
			return false
	if found.size() != expected.size():
		return false
	for file_name in found:
		if not expected.has(file_name):
			return false
	return true


## Writes a sidecar baseline's content-addressed blobs into a private staging
## folder. Every member is re-hashed from the captured bytes and read back, so a
## published sidecar is exactly the manifest the artifact declares.
func write_recovery_blobs(dir: String, baseline: Dictionary, captured: Dictionary) -> bool:
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	var members: Variant = baseline.get("members", {})
	if not members is Dictionary or (members as Dictionary).is_empty():
		return false
	for name_value in (members as Dictionary):
		var name := String(name_value)
		var entry_value: Variant = (members as Dictionary)[name]
		if not entry_value is Dictionary:
			return false
		var entry: Dictionary = entry_value
		var bytes_value: Variant = captured.get(name, null)
		if not bytes_value is PackedByteArray or (bytes_value as PackedByteArray).is_empty():
			return false
		var bytes: PackedByteArray = bytes_value
		var digest := RecoveryState.sha256_bytes(bytes)
		if digest != String(entry.get("sha256", "")) or bytes.size() != int(entry.get("size", -1)):
			return false
		var path := dir.path_join(digest)
		if not write_bytes(path, bytes) or FileAccess.get_file_as_bytes(path) != bytes:
			return false
	return true


func rollback(stage: String, names: PackedStringArray, message: String) -> bool:
	discard(stage, names)
	return fail(message)


func fail(message: String) -> bool:
	error = message
	return false
