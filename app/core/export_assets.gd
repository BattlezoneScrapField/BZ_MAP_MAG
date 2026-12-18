extends RefCounted
## Collects user-authored assets required by placed map objects so a native
## export folder is self-contained and portable between mods without the
## editor or its asset profile.
##
## Stock game assets are intentionally not copied: every supported target
## runtime (Stock, VSR, VRV) already provides them. Non-stock roots (map
## folder, linked folders, Workshop/custom mods) are resolved through the same
## layered index the CompatibilityEngine uses, so the export closure matches
## what the editor proved present.

const AssetIndex := preload("res://core/asset_index.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const ProjectPaths := preload("res://core/project_paths.gd")

const STOCK_SOURCES := ["stock", "stock-pak"]
const MAX_ASSET_FILES := 8192


static func plan(document: Object, registry: ModRegistry, game_dir: String = "", vrv_dir: String = "", extra_roots: Array = [], require_stock_resolution: bool = true) -> Dictionary:
	var result := {
		"ok": false,
		"error": "",
		"warnings": [] as Array[String],
		"files": {},
		"requiredOdfs": [] as Array[String],
		"missingOdfs": [] as Array[String],
		"missingFiles": [] as Array[String],
		"userAssetCount": 0,
	}
	if document == null or document.package == null:
		result["error"] = "No open map to collect export assets for."
		return result
	var reg: ModRegistry = registry if registry != null else ModRegistry.new()
	if not game_dir.strip_edges().is_empty() and reg.last_game_dir != game_dir:
		reg.discover_installed(game_dir, vrv_dir)
	var env := reg.resolve_content_environment(document, game_dir, vrv_dir, "", "", "", "", extra_roots)
	var layered_roots: Array[Dictionary] = []
	for lr_v in env.get("layeredRoots", []):
		layered_roots.append(lr_v as Dictionary)
	var layered := AssetIndex.index_layered_roots(layered_roots)
	var first_hit: Dictionary = layered.get("firstHit", {})
	var first_source: Dictionary = layered.get("firstSource", {})
	var package_lower := {}
	for member: String in document.package.files:
		package_lower[member.to_lower()] = member

	var required_odfs := _collect_required_odfs(document)
	result["requiredOdfs"] = required_odfs
	var files := {}
	var errors: Array[String] = []
	var warnings: Array[String] = []

	# Resolve ODF inheritance and every referenced mesh/material/texture/sound.
	for odf_v in required_odfs:
		var key := AssetIndex.normalize_key(String(odf_v), "odf")
		if key.is_empty():
			continue
		if not first_hit.has(key):
			if require_stock_resolution:
				(result["missingOdfs"] as Array).append(key)
			else:
				warnings.append("ODF '%s' was not resolved without a configured game directory; assuming the runtime provides it." % key)
			continue
		var dep := AssetIndex.inspect_odf_dependencies(key, layered)
		if not bool(dep.get("found", false)):
			if require_stock_resolution:
				(result["missingOdfs"] as Array).append(key)
			else:
				warnings.append("ODF '%s' was not resolved without a configured game directory; assuming the runtime provides it." % key)
			continue
		if not bool(dep.get("contentParsed", false)):
			errors.append("ODF '%s' is indexed but could not be parsed (%s)." % [key, String(dep.get("readError", "no INI content"))])
			continue
		if not bool(dep.get("inheritanceComplete", true)):
			errors.append("ODF '%s' has an incomplete inheritance chain." % key)
		for missing_parent_v in dep.get("missingParents", []):
			errors.append("ODF '%s' is missing parent ODF '%s'." % [key, String(missing_parent_v)])
		var geometry_name := String(dep.get("geometryName", ""))
		var mesh_path := String(dep.get("meshPath", ""))
		if bool(dep.get("meshMissing", false)) or (not geometry_name.is_empty() and mesh_path.is_empty()):
			errors.append("ODF '%s' is missing geometry mesh '%s'." % [key, geometry_name])
		elif not mesh_path.is_empty() and String(dep.get("meshReadStatus", "")) in [AssetIndex.INSPECT_MISSING, AssetIndex.INSPECT_ENTRY_CORRUPT]:
			errors.append("ODF '%s' references unreadable/corrupt geometry mesh '%s'." % [key, geometry_name])
		for req_missing_v in dep.get("requiredMissingTextures", []):
			(result["missingFiles"] as Array).append("texture:" + String(req_missing_v))
		for missing_tex_v in dep.get("missingTextures", []):
			if not (String(missing_tex_v) in (dep.get("requiredMissingTextures", []) as Array)):
				warnings.append("Optional texture reference '%s' for ODF '%s' was not found in mounted roots." % [String(missing_tex_v), key])
		for missing_sound_v in dep.get("missingSounds", []):
			warnings.append("Sound reference '%s' for ODF '%s' was not found in mounted roots." % [String(missing_sound_v), key])
		for parent_v in dep.get("parentChain", []):
			var parent_key := String(parent_v)
			if not first_hit.has(parent_key):
				parent_key = parent_key if parent_key.ends_with(".odf") else parent_key + ".odf"
			var parent_path := String(first_hit.get(parent_key, ""))
			if parent_path.is_empty():
				continue
			_add_source_file(files, document, package_lower, first_hit, first_source, parent_key, parent_path, warnings, errors)
			_collect_odf_references(parent_path, first_hit, first_source, document, package_lower, files, warnings, errors)
		if not mesh_path.is_empty():
			_add_resolved_file(files, document, package_lower, mesh_path, _source_for_path(mesh_path, first_source, first_hit), warnings, errors)
		var geom_stem := String(dep.get("geometryName", "")).replace("\\", "/").get_file().get_basename().to_lower()
		if not geom_stem.is_empty():
			var mat_key := geom_stem + ".material"
			if first_hit.has(mat_key):
				var mat_path := String(first_hit[mat_key])
				_add_source_file(files, document, package_lower, first_hit, first_source, mat_key, mat_path, warnings, errors)
				_collect_material_textures(mat_path, first_hit, first_source, document, package_lower, files, warnings, errors)

	# Vrvsnd labels reference a .wav/.ogg supplied by the map/mod.
	for view in document.object_count():
		var lbl := String(document.object_label(view))
		if lbl.to_lower().begins_with("vrvsnd:"):
			var parts := lbl.split(":")
			if parts.size() >= 2:
				var snd_key := String(parts[1]).strip_edges().get_file().to_lower()
				if not snd_key.is_empty() and first_hit.has(snd_key):
					_add_source_file(files, document, package_lower, first_hit, first_source, snd_key, String(first_hit[snd_key]), warnings, errors)
				elif not snd_key.is_empty():
					warnings.append("Vrvsnd sound '%s' was not found in mounted roots." % snd_key)

	# Mission DLL must travel with the map when it is not a stock runtime DLL.
	var dll_name: String = String(document.effective_mission_dll()).strip_edges()
	if not dll_name.is_empty():
		var dll_path := _find_mission_dll(dll_name, env, game_dir)
		if dll_path.is_empty():
			if require_stock_resolution:
				errors.append("Mission DLL '%s' was not found in the map/asset roots or Stock Missions folder." % dll_name)
			else:
				warnings.append("Mission DLL '%s' was not resolved without a configured game directory." % dll_name)
		elif _is_user_asset_path(dll_path, env, game_dir):
			_add_resolved_file(files, document, package_lower, dll_path, "mission-dll", warnings, errors)
		if dll_name.to_lower() == "luamission.dll":
			var lua_name := String(document.package.source_path).get_file().get_basename() + ".lua"
			if not package_lower.has(lua_name.to_lower()):
				var lua_path := _find_in_roots(lua_name, env, document)
				if not lua_path.is_empty():
					_add_resolved_file(files, document, package_lower, lua_path, "mission-lua", warnings, errors)
				else:
					errors.append("LuaMission map has no '%s' script beside it or in mounted roots." % lua_name)

	if not (result["missingOdfs"] as Array).is_empty():
		errors.append("Missing object ODF dependencies: %s." % ", ".join((result["missingOdfs"] as Array)))
	if not (result["missingFiles"] as Array).is_empty():
		errors.append("Missing required asset dependencies: %s." % ", ".join((result["missingFiles"] as Array)))
	if files.size() > MAX_ASSET_FILES:
		errors.append("Export asset closure exceeds the %d-file bound." % MAX_ASSET_FILES)
	result["files"] = files
	result["warnings"] = warnings
	result["userAssetCount"] = files.size()
	if not errors.is_empty():
		result["error"] = errors[0]
		return result
	result["ok"] = true
	return result


static func _collect_required_odfs(document: Object) -> Array[String]:
	var seen := {}
	for view in document.object_count():
		var raw_odf := String(document.object_odf(view)).strip_edges().to_lower()
		var odf := raw_odf.substr(0, raw_odf.length() - 4) if raw_odf.ends_with(".odf") else raw_odf
		var key := AssetIndex.normalize_key(raw_odf, "odf")
		if not key.is_empty():
			seen[key] = true
		var lbl := String(document.object_label(view))
		if lbl.to_lower().begins_with("vrvsnd:") and odf != "vrv_sndpoint":
			seen["vrv_sndpoint.odf"] = true
	var out: Array[String] = []
	for key: String in seen:
		out.append(key)
	out.sort()
	return out


static func _collect_odf_references(path: String, first_hit: Dictionary, first_source: Dictionary, document: Object, package_lower: Dictionary, files: Dictionary, warnings: Array[String], errors: Array[String]) -> void:
	if "::" in path:
		if _is_user_source(_source_for_resolved_path(path, first_source, first_hit)):
			errors.append("Packed user ODF '%s' cannot be exported individually; use a loose asset folder." % path)
		return
	var parsed := AssetIndex.parse_odf_file(path)
	if not bool(parsed.get("ok", false)):
		errors.append("Could not parse ODF asset: " + path)
		return
	for sound_v in parsed.get("sounds", []):
		var sound_key := String(sound_v).replace("\\", "/").get_file().to_lower()
		if first_hit.has(sound_key):
			_add_source_file(files, document, package_lower, first_hit, first_source, sound_key, String(first_hit[sound_key]), warnings, errors)
		else:
			warnings.append("ODF sound reference '%s' was not found in mounted roots." % sound_key)
	for tex_v in parsed.get("textures", []):
		_collect_texture_ref(String(tex_v), first_hit, first_source, document, package_lower, files, warnings, errors)


static func _collect_material_textures(mat_path: String, first_hit: Dictionary, first_source: Dictionary, document: Object, package_lower: Dictionary, files: Dictionary, warnings: Array[String], errors: Array[String]) -> void:
	if "::" in mat_path:
		if _is_user_source(_source_for_resolved_path(mat_path, first_source, first_hit)):
			errors.append("Packed user material '%s' cannot be exported individually; use a loose asset folder." % mat_path)
		return
	var read := AssetIndex.read_asset_bytes(mat_path, 128 * 1024)
	if not bool(read.get("ok", false)):
		errors.append("Material '%s' is unreadable: %s" % [mat_path.get_file(), String(read.get("error", "unreadable"))])
		return
	var text := String((read.get("bytes", PackedByteArray()) as PackedByteArray).get_string_from_ascii())
	for tex_name in AssetIndex._extract_material_textures_text(text):
		_collect_texture_ref(String(tex_name), first_hit, first_source, document, package_lower, files, warnings, errors)


static func _collect_texture_ref(ref_name: String, first_hit: Dictionary, first_source: Dictionary, document: Object, package_lower: Dictionary, files: Dictionary, warnings: Array[String], errors: Array[String]) -> void:
	var clean := ref_name.replace("\\", "/").get_file().to_lower()
	if clean.is_empty():
		return
	var resolved := _resolve_asset_key(clean, first_hit)
	if resolved.is_empty():
		warnings.append("Texture reference '%s' was not found in mounted roots." % clean)
		return
	var path := String(first_hit[resolved])
	_add_source_file(files, document, package_lower, first_hit, first_source, resolved, path, warnings, errors)
	if resolved.get_extension() == "material":
		_collect_material_textures(path, first_hit, first_source, document, package_lower, files, warnings, errors)


static func _resolve_asset_key(name: String, first_hit: Dictionary) -> String:
	if first_hit.has(name):
		return name
	if name.get_extension() == "material":
		return ""
	var stem := name.get_basename()
	for ext in [".dds", ".tga", ".png"]:
		if first_hit.has(stem + ext):
			return stem + ext
	return ""


static func _add_source_file(files: Dictionary, document: Object, package_lower: Dictionary, first_hit: Dictionary, first_source: Dictionary, key: String, path: String, warnings: Array[String], errors: Array[String]) -> void:
	_add_resolved_file(files, document, package_lower, path, String(first_source.get(key, _source_for_resolved_path(path, first_source, first_hit))), warnings, errors)


static func _add_resolved_file(files: Dictionary, document: Object, package_lower: Dictionary, path: String, source_id: String, warnings: Array[String], errors: Array[String]) -> void:
	if path.is_empty() or not _is_user_source(source_id):
		return
	if "::" in path:
		errors.append("Packed user asset '%s' cannot be exported individually; use a loose asset folder." % path)
		return
	if not FileAccess.file_exists(path):
		errors.append("Required user asset is missing on disk: " + path)
		return
	var dest := path.replace("\\", "/").get_file()
	var dest_lower := dest.to_lower()
	if package_lower.has(dest_lower):
		# A same-named map member already travels in package.files.
		return
	if files.has(dest_lower):
		var existing: Dictionary = files[dest_lower]
		if String(existing.get("source", "")).simplify_path().to_lower() != path.simplify_path().to_lower():
			errors.append("Conflicting user assets share the name '%s': %s and %s." % [dest, String(existing.get("source", "")), path])
		return
	files[dest_lower] = {"name": dest, "source": path.simplify_path(), "sourceId": source_id}


static func _is_user_source(source_id: String) -> bool:
	return not (source_id in STOCK_SOURCES) and not source_id.begins_with("stock")


static func _is_user_asset_path(path: String, env: Dictionary, game_dir: String) -> bool:
	var clean := Paths.norm(path)
	var effective_game := String(env.get("gameRoot", game_dir))
	var user_roots: Array[String] = []
	var map_folder := String(env.get("mapFolder", ""))
	if not map_folder.is_empty():
		user_roots.append(map_folder)
	for key in ["linkedFolders", "modAssetRoots"]:
		for r_v in env.get(key, []):
			user_roots.append(String(r_v))
	for root in user_roots:
		if Paths.under(clean, root):
			return true
	if not effective_game.strip_edges().is_empty() and Paths.under(clean, effective_game):
		return false
	return true


static func _find_mission_dll(dll_name: String, env: Dictionary, game_dir: String) -> String:
	var lower := dll_name.to_lower()
	for root_v in env.get("missionDllRoots", []):
		var root := String(root_v)
		if root.is_empty():
			continue
		var direct := root.path_join(dll_name)
		if FileAccess.file_exists(direct):
			return direct
		var handle := DirAccess.open(root)
		if handle == null:
			continue
		for fname in handle.get_files():
			if fname.to_lower() == lower:
				return root.path_join(fname)
	return ""


static func _find_in_roots(filename: String, env: Dictionary, document: Object) -> String:
	var lower := filename.to_lower()
	for root_v in env.get("searchRoots", []):
		var root := String(root_v)
		if root.is_empty():
			continue
		var direct := root.path_join(filename)
		if FileAccess.file_exists(direct):
			return direct
		var handle := DirAccess.open(root)
		if handle == null:
			continue
		for fname in handle.get_files():
			if fname.to_lower() == lower:
				return root.path_join(fname)
	return ""


static func _source_for_path(path: String, first_source: Dictionary, first_hit: Dictionary) -> String:
	var lower := path.replace("\\", "/").get_file().to_lower()
	if first_hit.has(lower):
		return String(first_source.get(lower, ""))
	return ""


static func _source_for_resolved_path(path: String, first_source: Dictionary, first_hit: Dictionary) -> String:
	var lower := path.replace("\\", "/").get_file().to_lower()
	if first_hit.has(lower):
		return String(first_source.get(lower, ""))
	return "custom"


class Paths:
	static func norm(path: String) -> String:
		return path.replace("\\", "/").simplify_path().to_lower()

	static func under(path: String, root: String) -> bool:
		var p := norm(path)
		var r := norm(root)
		return p == r or p.begins_with(r.trim_suffix("/") + "/")
