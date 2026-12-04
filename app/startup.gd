extends Node

const PlaytestValidation := preload("res://bridge/playtest_validation.gd")
const AssetIndex := preload("res://core/asset_index.gd")
const ModRegistry := preload("res://core/mod_registry.gd")


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		var icon_tex: Texture2D = load("res://assets/icon.png") as Texture2D
		if icon_tex != null:
			var icon_img := icon_tex.get_image()
			if icon_img != null and not icon_img.is_empty():
				DisplayServer.set_icon(icon_img)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "--validate-playtest-service":
		_run_validation_service(args)
		return
	if args.is_empty() or args[0] != "--validate-playtest":
		get_tree().change_scene_to_file.call_deferred("res://editor.tscn")
		return
	if args.size() < 3:
		get_tree().quit(2)
		return
	var options := _parse_validation_options(args, 3)
	var output := FileAccess.open(args[2], FileAccess.WRITE)
	if output == null:
		get_tree().quit(2)
		return
	output.store_string(JSON.stringify(PlaytestValidation.validate(args[1], options)))
	output.close()
	get_tree().quit()


func _parse_validation_options(args: PackedStringArray, start: int) -> Dictionary:
	var options := {}
	var i := start
	while i < args.size():
		var flag := String(args[i])
		if flag == "--noscript":
			options["noscript"] = true
			i += 1
		elif flag in ["--game", "--vrv", "--mod", "--mission", "--asset-profile", "--asset-roots"] and i + 1 < args.size():
			var val := String(args[i + 1])
			match flag:
				"--game":
					options["game"] = val
				"--vrv":
					options["vrv"] = val
				"--mod":
					options["mod"] = val
				"--mission":
					options["mission"] = val
				"--asset-profile":
					options["asset_profile"] = val
				"--asset-roots":
					var roots: Array[String] = []
					for tok in val.split(";"):
						var clean := tok.strip_edges()
						if not clean.is_empty():
							roots.append(clean)
					options["asset_roots"] = roots
			i += 2
		else:
			i += 1
	return options


## Test-harness validation service. One headless process answers request files
## under `dir` so a stage can validate many independent subjects without paying
## a full engine start for each. Every subject gets a fresh MapPackage and
## CompatibilityEngine inside validate(); the discovered registry is immutable
## after discovery and reused only per (game, vrv), and the harness declares the
## installation fixed for its lifetime so one outer stamp session can reuse root
## stamps. The process exits on a `stop` file. Production never passes this
## entry point; Start-Playtest requires an explicit -ValidatorService argument.
func _run_validation_service(args: PackedStringArray) -> void:
	if args.size() < 2:
		get_tree().quit(2)
		return
	var dir := String(args[1]).replace("\\", "/")
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		get_tree().quit(2)
		return
	var ready := FileAccess.open(dir.path_join("ready"), FileAccess.WRITE)
	if ready == null:
		get_tree().quit(2)
		return
	ready.store_string("ready")
	ready.close()
	var stop_path := dir.path_join("stop")
	# The discovery result for one (game, vrv) installation is immutable: the
	# registry only reads during detect/evaluate. Reusing it removes the repeated
	# Steam/Workshop scan without carrying any per-subject mutable compatibility
	# state. The harness declares the installation fixed for its lifetime, so one
	# outer stamp session reuses root stamps across requests; each validate()
	# still reads the mission bytes directly, and a production call always opens
	# its own uncached session.
	var registries := {}
	AssetIndex.clear_cache()
	AssetIndex.begin_stamp_session()
	while not FileAccess.file_exists(stop_path):
		for name in DirAccess.get_files_at(dir):
			if not name.begins_with("req-") or not name.ends_with(".json"):
				continue
			var request := dir.path_join(name)
			var id := name.substr(4, name.length() - 9)
			var result: Dictionary = {"error": "Malformed validator service request."}
			var text := FileAccess.get_file_as_string(request)
			var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
			if parsed is Dictionary and parsed.has("mission"):
				var mission := String(parsed.get("mission", ""))
				var options: Dictionary = {}
				if parsed.get("options") is Dictionary:
					options = parsed.get("options")
				var game_dir := String(options.get("game", "")).strip_edges()
				var vrv_dir := String(options.get("vrv", "")).strip_edges()
				var registry_key := game_dir + "|" + vrv_dir
				var registry: ModRegistry = registries.get(registry_key, null)
				if registry == null:
					registry = ModRegistry.new()
					if not game_dir.is_empty():
						registry.discover_installed(game_dir, vrv_dir)
					registries[registry_key] = registry
				options["_registry"] = registry
				var started := Time.get_ticks_msec()
				var outcome: Variant = PlaytestValidation.validate(mission, options)
				var elapsed := Time.get_ticks_msec() - started
				print("SERVICE_VALIDATE mission=%s ms=%d" % [mission.get_file(), elapsed])
				if outcome is Dictionary:
					result = outcome
				else:
					result = {"error": "Validator produced no result for this subject."}
			_write_json_atomic(dir.path_join("res-%s.json" % id), result)
			DirAccess.remove_absolute(request)
		OS.delay_msec(20)
	get_tree().quit()


func _write_json_atomic(path: String, value: Variant) -> void:
	var stage := path + ".tmp"
	var file := FileAccess.open(stage, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(value))
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(stage, path)

