extends Node

const PlaytestValidation := preload("res://bridge/playtest_validation.gd")
const AssetIndex := preload("res://core/asset_index.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const RecoveryDocument := preload("res://core/map_document.gd")


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		var icon_tex: Texture2D = load("res://assets/icon.png") as Texture2D
		if icon_tex != null:
			var icon_img := icon_tex.get_image()
			if icon_img != null and not icon_img.is_empty():
				DisplayServer.set_icon(icon_img)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "--validate-recovery":
		_run_recovery_validation(args)
		return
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


## Canonical recovery authority for the standalone retention and bundle tools.
## It opens the artifact through the same MapDocument loader a user relies on,
## so payload, identity, manifest, declared classification, state fingerprint
## and state reproduction all receive the canonical decision. Read-only.
func _run_recovery_validation(args: PackedStringArray) -> void:
	if args.size() < 3:
		get_tree().quit(2)
		return
	var artifact := String(args[1])
	var output_path := String(args[2])
	var document := RecoveryDocument.new()
	var opened := document.open(artifact)
	var result := {
		"schema": "bzmag.recovery-validation/1",
		"ok": opened,
		"classification": String(document.recovery_classification),
		"baseline": String(document.recovery_baseline),
		"dependencies": document.recovery_dependencies,
		"error": String(document.error),
	}
	var output := FileAccess.open(output_path, FileAccess.WRITE)
	if output == null:
		get_tree().quit(2)
		return
	output.store_string(JSON.stringify(result))
	output.close()
	get_tree().quit(0 if opened else 1)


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
	var publish_attempts := {}
	# NS17 Wave K fix: a request is read only after its size is stable across
	# two probes 30 ms apart. The client stages via .tmp + rename, but the
	# test harness and any legacy writer can WriteAllText in place; reading a
	# half-written request used to publish a permanent "Malformed" response
	# (found by the declared-suite INTEGRATION run: one playtest-assets FAIL
	# while both RELEASE attempts passed). Unstable/empty reads retry on the
	# next loop pass instead of answering.
	var size_probes := {}
	AssetIndex.clear_cache()
	AssetIndex.begin_stamp_session()
	while not FileAccess.file_exists(stop_path):
		for name in DirAccess.get_files_at(dir):
			if not name.begins_with("req-") or not name.ends_with(".json"):
				continue
			var attempt := int(publish_attempts.get(name, 0))
			if attempt >= 5:
				# A response that cannot be published keeps its request record. Do
				# not spin forever on the same defective request; the client timeout
				# and the retained request are the explicit failure signal.
				continue
			var request := dir.path_join(name)
			var id := name.substr(4, name.length() - 9)
			var probe_handle := FileAccess.open(request, FileAccess.READ)
			if probe_handle == null:
				continue
			var probe_size := probe_handle.get_length()
			probe_handle.close()
			if int(size_probes.get(name, -1)) != probe_size:
				size_probes[name] = probe_size
				continue
			var result: Dictionary = {"error": "Malformed validator service request."}
			# A request record is small and tool-written; bound it before reading
			# so a stray file cannot exhaust memory in the service loop.
			var request_text := ""
			var request_handle := FileAccess.open(request, FileAccess.READ)
			if request_handle != null and request_handle.get_length() <= 1024 * 1024:
				request_text = request_handle.get_as_text()
				request_handle.close()
			elif request_handle != null:
				request_handle.close()
			var parsed: Variant = JSON.parse_string(request_text) if not request_text.is_empty() else null
			if parsed == null and request_text.is_empty():
				# Still being written (or vanished): retry next pass, never
				# publish a Malformed verdict for a transient empty read.
				continue
			size_probes.erase(name)
			if parsed is Dictionary and parsed.has("mission"):
				var mission_value: Variant = parsed.get("mission")
				var options: Dictionary = {}
				if parsed.get("options") is Dictionary:
					options = parsed.get("options")
				if not mission_value is String or String(mission_value).is_empty():
					result = {"error": "Malformed validator service request."}
				else:
					var mission := String(mission_value)
					var game_dir := ""
					var game_value: Variant = options.get("game", "")
					if game_value is String:
						game_dir = String(game_value).strip_edges()
					var vrv_dir := ""
					var vrv_value: Variant = options.get("vrv", "")
					if vrv_value is String:
						vrv_dir = String(vrv_value).strip_edges()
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
			var simulate_failure := false
			if parsed is Dictionary and parsed.get("options") is Dictionary:
				var parsed_options: Dictionary = parsed.get("options")
				var failure_value: Variant = parsed_options.get("_test_fail_response_publish", false)
				simulate_failure = failure_value is bool and bool(failure_value)
			# Test-only slow-service hook; production never sets this variable.
			var hold_ms := int(OS.get_environment("BZMAG_SERVICE_TEST_HOLD_MS"))
			if hold_ms > 0:
				OS.delay_msec(hold_ms)
			var published := false
			if simulate_failure:
				printerr("SERVICE_TEST_PUBLISH_FAILURE request=%s" % name)
			else:
				published = _write_json_atomic(dir.path_join("res-%s.json" % id), result)
			if published:
				publish_attempts.erase(name)
				DirAccess.remove_absolute(request)
			else:
				publish_attempts[name] = attempt + 1
				printerr("SERVICE_PUBLISH_FAILED request=%s attempt=%d; keeping the request record" % [name, attempt + 1])
		OS.delay_msec(20)
	get_tree().quit()


func _write_json_atomic(path: String, value: Variant) -> bool:
	# NS16 B3 (T-222): atomic publication. Stage to a unique sibling temp
	# file (never a fixed '<path>.tmp' two publishers could share), write
	# once, flush/close, then rename over the destination in a single step.
	# DirAccess.rename_absolute replaces an existing destination on Windows,
	# so no remove-then-rename window exists where a reader can observe a
	# missing or partial response. Readers still re-read obsessively on a
	# transient sharing violation (see Start-Playtest client) because
	# antivirus/indexer handles can briefly hold a renamed file open.
	var stage := path + ".tmp-" + str(Time.get_ticks_usec())
	var file := FileAccess.open(stage, FileAccess.WRITE)
	if file == null:
		printerr("SERVICE_PUBLISH_OPEN_FAILED path=%s" % stage)
		return false
	file.store_string(JSON.stringify(value))
	file.flush()
	file.close()
	var rename_error := DirAccess.rename_absolute(stage, path)
	if rename_error != OK:
		printerr("SERVICE_PUBLISH_RENAME_FAILED path=%s error=%d" % [path, rename_error])
		return false
	return FileAccess.file_exists(path)

