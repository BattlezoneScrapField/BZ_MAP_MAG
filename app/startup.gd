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


const SERVICE_REQUEST_MAX_BYTES := 1024 * 1024
const SERVICE_REQUEST_DEADLINE_MS := 30000
const SERVICE_PUBLISH_MAX_ATTEMPTS := 5
const SERVICE_REQUEST_STATE_MAX := 256
# NS19 Wave B (F84-02/F84-09): admission and retention bounds. The tracked
# window holds at most SERVICE_REQUEST_STATE_MAX in-flight requests;
# beyond it, new names are refused EXPLICITLY (a bounded terminal
# saturation response, never silent eviction of an admitted request).
# first_seen anchors live in a separate bounded map that NEVER loses an
# entry to admission pressure: evicting the oldest in-flight request and
# recreating it later used to reset its deadline indefinitely. The anchor
# map is capped larger and pruned only when its entry is terminal
# (answered or past deadline+retention), so a deadline is monotonic for
# the life of an id. answered_ids is likewise retained with a bounded
# horizon: an id stays answered for SERVICE_ANSWERED_RETENTION_MS after
# its answer (and while its response file may still be consumed); past
# the horizon the id may be reused, which is the documented lifecycle --
# idempotency is preserved inside the retention window, not forever.
const SERVICE_ANCHOR_MAX := 4096
const SERVICE_ANSWERED_RETENTION_MS := 120000
const SERVICE_SATURATION_ERROR := "Validator service saturated: request refused at admission."


## Test-harness validation service. One headless process answers request files
## under `dir` so a stage can validate many independent subjects without paying
## a full engine start for each. Every subject gets a fresh MapPackage and
## CompatibilityEngine inside validate(); the discovered registry is immutable
## after discovery and reused only per (game, vrv), and the harness declares the
## installation fixed for its lifetime so one outer stamp session can reuse root
## stamps. The process exits on a `stop` file. Production never passes this
## entry point; Start-Playtest requires an explicit -ValidatorService argument.
##
## NS18 Wave E publication protocol (T-252): the production client stages the
## request to an owned unique temp file, flushes, then atomically renames it
## to `req-<id>.json`; the consumer only ever reads published immutable
## requests. Legacy in-place writers (the test harness) are covered by an
## explicit bounded completion contract instead of the old two-size-probe
## heuristic: a request becomes eligible only after its size is stable AND a
## small quiet window has passed, an unparseable stable request is retried
## (never answered Malformed) until its per-request deadline, and only then
## receives the bounded terminal Malformed response. Empty requests retry
## until the deadline; oversized requests fail immediately with a bounded
## terminal error (no unbounded state, no endless spin). One authoritative
## `res-<id>.json` is published atomically per request id; a late duplicate
## publication for an already-answered id is suppressed idempotently.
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
	# Bounded completion contract (NS18 Wave E). Per-request state:
	#   first_seen_ms  - when the name was first observed (deadline anchor)
	#   size           - last probed size (-1 = unknown)
	#   stable_since_ms- when the current size was first observed unchanged
	#   retries        - incomplete-read retry count (diagnostics)
	# The dictionary is capped; the oldest entry is evicted past the cap so a
	# flood of abandoned names cannot grow service state without bound.
	var request_state := {}
	var answered_ids := {}
	# id -> first_seen_ms anchors (monotonic deadlines, F84-02) and
	# id -> answered_at_ms marks (bounded retention horizon, F84-09).
	var request_anchors := {}
	var answered_at_ms := {}
	var request_deadline_ms := SERVICE_REQUEST_DEADLINE_MS
	var deadline_env := OS.get_environment("BZMAG_SERVICE_REQUEST_DEADLINE_MS")
	if not deadline_env.is_empty():
		request_deadline_ms = maxi(1000, int(deadline_env))
	AssetIndex.clear_cache()
	AssetIndex.begin_stamp_session()
	var sweep_counter := 0
	var validated_this_pass := 0
	while not FileAccess.file_exists(stop_path):
		validated_this_pass = 0
		# Retention sweeps run ONCE per directory pass (Review II): the
		# answered/anchor/reap scans used to repeat per request file, so
		# flood traffic multiplied sweep cost quadratically. The counter
		# also bounds publish_attempts for externally deleted requests.
		sweep_counter += 1
		var sweep_now := Time.get_ticks_msec()
		for answered_id in answered_at_ms.keys():
			if sweep_now - int(answered_at_ms[answered_id]) >= SERVICE_ANSWERED_RETENTION_MS:
				answered_at_ms.erase(answered_id)
				answered_ids.erase(answered_id)
		for anchor_id in request_anchors.keys():
			var anchor_seen := int(request_anchors[anchor_id])
			var anchor_state_name := "req-%s.json" % anchor_id
			var terminal := answered_at_ms.has(anchor_id) or (sweep_now - anchor_seen >= request_deadline_ms + SERVICE_ANSWERED_RETENTION_MS and not request_state.has(anchor_state_name))
			if terminal and request_anchors.size() > SERVICE_ANCHOR_MAX:
				request_anchors.erase(anchor_id)
		for state_name in request_state.keys():
			if not FileAccess.file_exists(dir.path_join(state_name)):
				request_state.erase(state_name)
		for attempt_name in publish_attempts.keys():
			if not FileAccess.file_exists(dir.path_join(attempt_name)):
				publish_attempts.erase(attempt_name)
		for name in DirAccess.get_files_at(dir):
			# Flood bound: after several full validations in one pass, break
			# to the delay/stop check instead of draining the whole queue
			# in one pass. Remaining files keep their anchors and are
			# served next pass -- admission order changes, deadlines do not.
			if validated_this_pass >= 8:
				break
			if not name.begins_with("req-") or not name.ends_with(".json"):
				continue
			var attempt := int(publish_attempts.get(name, 0))
			if attempt >= SERVICE_PUBLISH_MAX_ATTEMPTS:
				# A response that cannot be published keeps its request record. Do
				# not spin forever on the same defective request; the client timeout
				# and the retained request are the explicit failure signal.
				continue
			var request := dir.path_join(name)
			var id := name.substr(4, name.length() - 9)
			# Idempotent retry: an already-answered id never gets a second
			# authoritative response, even if a duplicate request record for
			# the same id is (re)published after the first answer.
			if answered_ids.has(id):
				DirAccess.remove_absolute(request)
				request_state.erase(name)
				publish_attempts.erase(name)
				continue
			var response_path := dir.path_join("res-%s.json" % id)
			if FileAccess.file_exists(response_path):
				answered_ids[id] = true
				if not answered_at_ms.has(id):
					answered_at_ms[id] = Time.get_ticks_msec()
				DirAccess.remove_absolute(request)
				request_state.erase(name)
				publish_attempts.erase(name)
				continue
			var now_ms := Time.get_ticks_msec()
			# Retention sweeps + vanished-file reaping now run once per
			# directory pass above (Review II); the TRACKED state for a
			# vanished request is dropped there, but its anchor persists --
			# a reappearing name resumes its original deadline instead of
			# minting a fresh window (F84-02).
			if not request_anchors.has(id):
				# Admission: the tracked window is bounded. Past the cap a
				# NEW id is refused with an explicit bounded terminal
				# response instead of evicting an admitted request (whose
				# deadline would be silently recreated on reappearance).
				if request_state.size() >= SERVICE_REQUEST_STATE_MAX:
					print("SERVICE_REQUEST_SATURATED request=%s tracked=%d" % [name, request_state.size()])
					var saturated: Dictionary = {"error": SERVICE_SATURATION_ERROR}
					if _write_json_atomic(response_path, saturated):
						answered_ids[id] = true
						answered_at_ms[id] = now_ms
						publish_attempts.erase(name)
						DirAccess.remove_absolute(request)
					else:
						# Bounded like every other publication path: count the
						# failed refusal write toward the attempt budget so a
						# permanently unwritable response path cannot spin
						# the saturation refusal forever (client timeout and
						# the retained request stay the failure signal).
						publish_attempts[name] = attempt + 1
						printerr("SERVICE_PUBLISH_FAILED request=%s attempt=%d; keeping the request record" % [name, attempt + 1])
					continue
				request_anchors[id] = now_ms
			if not request_state.has(name):
				request_state[name] = {"first_seen_ms": int(request_anchors[id]), "size": -1, "stable_since_ms": now_ms, "retries": 0}
			var state: Dictionary = request_state[name]
			var deadline_hit := now_ms - int(state.get("first_seen_ms", now_ms)) >= request_deadline_ms
			var probe_handle := FileAccess.open(request, FileAccess.READ)
			if probe_handle == null:
				# Vanished or unreadable mid-probe: drop the probe state but
				# KEEP the anchor; an unreadable request cannot reset its
				# own deadline by disappearing and returning (F84-02).
				request_state.erase(name)
				continue
			var probe_size := probe_handle.get_length()
			probe_handle.close()
			if probe_size > SERVICE_REQUEST_MAX_BYTES:
				# Oversized: bounded terminal disposition, never a read.
				request_state.erase(name)
				var oversized: Dictionary = {"error": "Validator service request exceeds the size bound."}
				if _write_json_atomic(response_path, oversized):
					answered_ids[id] = true
					answered_at_ms[id] = now_ms
					publish_attempts.erase(name)
					DirAccess.remove_absolute(request)
				else:
					publish_attempts[name] = attempt + 1
					printerr("SERVICE_PUBLISH_FAILED request=%s attempt=%d; keeping the request record" % [name, attempt + 1])
				continue
			if int(state.get("size", -1)) != probe_size:
				state["size"] = probe_size
				state["stable_since_ms"] = now_ms
				continue
			if now_ms - int(state.get("stable_since_ms", now_ms)) < 60 and not deadline_hit:
				# Quiet window: in-place writers get a bounded chance to
				# finish before an unparseable stable file is retried below.
				continue
			var result: Dictionary = {"error": "Malformed validator service request."}
			# An in-place writer holding the file open must not black out the
			# consumer: a failed READ open retries on the next pass without
			# resetting the deadline anchor (NS18 RELEASE attempt 1).
			var request_text := ""
			var request_handle := FileAccess.open(request, FileAccess.READ)
			if request_handle != null and request_handle.get_length() <= SERVICE_REQUEST_MAX_BYTES:
				request_text = request_handle.get_as_text()
				request_handle.close()
			elif request_handle != null:
				request_handle.close()
			# NOTE: no empty-text short-circuit here. PS WriteAllText(UTF8)
			# emits a BOM; get_as_text() may then yield "" for a short
			# malformed file, and retrying on empty starved the request
			# forever (FAST-route evidence: 5/5 probes unanswered while
			# RELEASE passed intermittently). Empty content flows into the
			# bounded grace/deadline logic below like any truncated input.
			# JSON.new().parse() instead of JSON.parse_string(): the latter
			# logs an engine ERROR per failed parse, and this loop retries
			# incomplete requests every pass -- the log would flood with
			# false errors for every in-flight writer (NS18 Wave E).
			var parsed: Variant = null
			var parse_ok := false
			if not request_text.is_empty():
				var json_parser := JSON.new()
				var parse_error := json_parser.parse(request_text)
				if parse_error == OK:
					parsed = json_parser.data
					parse_ok = true
			if not parse_ok:
				# Incomplete content retries until the deadline. The grace
				# clock is (first_seen, stable_since): a request answered
				# Malformed must be BOTH unparseable-stable for the full
				# grace AND past the writer-pause horizon, so a writer that
				# pauses mid-write longer than any probe interval is never
				# condemned (paused-writer witness, NS18 Wave E). Content
				# that still looks truncated (no closing brace) waits for
				# the deadline; complete-looking malformed content answers
				# after the grace. RELEASE attempt 1 starved on the first
				# version (truncated branch never fell through); attempt 2
				# condemned the paused writer on the second (grace too
				# short vs a 1.5 s pause). Both clocks together bound it.
				state["retries"] = int(state.get("retries", 0)) + 1
				var stable_ms := now_ms - int(state.get("stable_since_ms", now_ms))
				var since_seen_ms := now_ms - int(state.get("first_seen_ms", now_ms))
				var grace_ms := 600
				var pause_horizon_ms := 2500
				# Both truncated-looking ('{"mission":' -- a finished bad
				# file AND a mid-write pause look identical) and
				# complete-looking malformed content answer after the same
				# combined grace: stable past the grace AND seen past the
				# pause horizon. Waiting for the full 30 s deadline on
				# truncated content races the client's own 30 s wait and
				# loses under load (FAST-route evidence). The deadline
				# remains the outer bound for genuinely stuck writers.
				if not deadline_hit and (stable_ms < grace_ms or since_seen_ms < pause_horizon_ms):
					continue
				result = {"error": "Malformed validator service request."}
				request_state.erase(name)
				print("SERVICE_REQUEST_INCOMPLETE request=%s retries=%d deadline_ms=%d" % [name, int(state.get("retries", 0)), request_deadline_ms])
				parsed = null
				_publish_service_result(dir, name, id, request, result, publish_attempts, answered_ids, parsed, answered_at_ms)
				continue
			request_state.erase(name)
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
						# Bounded registry cache (Review II): a client can mint
						# unbounded distinct (game,vrv) keys, each retaining a
						# discovered ModRegistry for the service lifetime.
						# Past the cap the OLDEST cached registry is dropped
						# (discovery is re-runnable; no request state depends
						# on it), keeping cache memory bounded.
						if registries.size() >= 8:
							var oldest_key := String(registries.keys()[0])
							registries.erase(oldest_key)
						registry = ModRegistry.new()
						if not game_dir.is_empty():
							registry.discover_installed(game_dir, vrv_dir)
						registries[registry_key] = registry
					options["_registry"] = registry
					var started := Time.get_ticks_msec()
					var outcome: Variant = PlaytestValidation.validate(mission, options)
					validated_this_pass += 1
					var elapsed := Time.get_ticks_msec() - started
					print("SERVICE_VALIDATE mission=%s ms=%d" % [mission.get_file(), elapsed])
					if outcome is Dictionary:
						result = outcome
					else:
						result = {"error": "Validator produced no result for this subject."}
			_publish_service_result(dir, name, id, request, result, publish_attempts, answered_ids, parsed, answered_at_ms)
		OS.delay_msec(20)
	get_tree().quit()


## Publish the one authoritative response for a request id (NS18 Wave E).
## Idempotent: a second completion for an answered id is suppressed and its
## request record retired without touching the first response. A failed
## publication keeps the request record and counts toward the bounded
## publish-attempt budget; the client timeout remains the failure signal.
func _publish_service_result(dir: String, name: String, id: String, request: String, result: Dictionary, publish_attempts: Dictionary, answered_ids: Dictionary, parsed: Variant, answered_at_ms: Dictionary = {}) -> void:
	if answered_ids.has(id):
		DirAccess.remove_absolute(request)
		publish_attempts.erase(name)
		return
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
		answered_ids[id] = true
		answered_at_ms[id] = Time.get_ticks_msec()
		publish_attempts.erase(name)
		DirAccess.remove_absolute(request)
	else:
		publish_attempts[name] = int(publish_attempts.get(name, 0)) + 1
		printerr("SERVICE_PUBLISH_FAILED request=%s attempt=%d; keeping the request record" % [name, int(publish_attempts[name])])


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

