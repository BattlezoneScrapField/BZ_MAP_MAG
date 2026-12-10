extends RefCounted

const Package := preload("res://formats/map_package.gd")
const Layouts := preload("res://formats/bzn_layouts.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const CompatibilityEngine := preload("res://core/compatibility_engine.gd")


static func validate(mission: String, options: Dictionary = {}) -> Dictionary:
	var input := FileAccess.open(mission, FileAccess.READ)
	if input == null or input.get_length() > Package.MAX_MEMBER_BYTES:
		return {"error": "Could not read a bounded BZN."}
	var layout := Layouts.recognize(input.get_buffer(Layouts.MAX_HEADER_BYTES))
	var version: int = layout["version"]
	if version == 0:
		return {"error": layout["reason"]}
	var route := Layouts.playtest_route(version, layout["encoding"])
	if route == "refuse":
		return {"error": "BZN version %d has no verified 2.0.185 launch route for this layout." % version}
	var package := Package.new()
	if not package.open(mission):
		return {"error": package.error}
	if package.layout_id != layout["profile"] or not package.path_codec.can_resize or package.object_count_offset < 0:
		return {"error": "The BZN path table, trailer or object records do not match the verified layout."}
	var sequences := {}
	var odfs: Array[String] = []
	var seen_odfs := {}
	for object: Dictionary in package.objects:
		var sequence: int = object["sequence"]
		if sequences.has(sequence):
			return {"error": "The BZN object table contains duplicate sequence numbers."}
		sequences[sequence] = true
		var raw_odf := String(object.get("odf", "")).strip_edges()
		if not raw_odf.is_empty():
			var odf_file := raw_odf if raw_odf.to_lower().ends_with(".odf") else raw_odf + ".odf"
			var key := odf_file.to_lower()
			if not seen_odfs.has(key):
				seen_odfs[key] = true
				odfs.append(odf_file)
	odfs.sort()
	if not package.check_sources():
		return {"error": package.error}

	var result := {"route": route, "version": version, "files": package.files, "odfs": odfs}
	if not options.is_empty():
		# Request options arrive as JSON Variants; a null or wrongly typed value
		# must not reach String()/bool()/Array casts, which abort the service.
		var game_dir := _option_text(options, "game")
		var vrv_dir := _option_text(options, "vrv")
		var mod_id := _option_text(options, "mod").to_lower()
		var mis_id := _option_text(options, "mission").to_lower()
		var asset_profile := _option_text(options, "asset_profile")
		var extra_roots: Array = options["asset_roots"] if options.get("asset_roots") is Array else []
		var noscript := false
		if options.get("noscript") is bool:
			noscript = bool(options["noscript"])
		# The test-harness service may pass one immutable, already-discovered
		# registry for its fixed installation. Production never sets this key,
		# so the canonical route always creates and discovers its own registry.
		var reg: ModRegistry = null
		if options.get("_registry") is ModRegistry:
			reg = options["_registry"]
		if reg == null:
			reg = ModRegistry.new()
			if not game_dir.is_empty():
				reg.discover_installed(game_dir, vrv_dir)
		var detected := ModRegistry.detect_map_profiles(package, reg)
		if mod_id.is_empty():
			mod_id = String(detected.get("recommendedMod", "stock"))
		if mis_id.is_empty():
			mis_id = String(detected.get("recommendedMission", "blank"))
		var compat := CompatibilityEngine.evaluate(
			package, reg, mod_id, mis_id, "bzcc-2.0.185",
			game_dir, vrv_dir, {}, noscript, null, asset_profile, extra_roots)
		result["compatibility"] = compat
	return result


static func _option_text(options: Dictionary, key: String) -> String:
	var value: Variant = options.get(key, "")
	if value is String:
		return String(value).strip_edges()
	return ""
