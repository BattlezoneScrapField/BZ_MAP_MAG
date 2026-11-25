extends RefCounted
## Global reusable Mask Presets. Stored outside BZMAG so a preset survives
## project changes; the payload reuses MaskClipboard's schema and validation.

const MaskClipboard := preload("res://core/mask_clipboard.gd")

const SCHEMA := 1
const MAX_NAME_BYTES := 96
const MAX_DESCRIPTION_BYTES := 512
const MAX_PRESET_BYTES := 8 * 1024 * 1024
const MAX_PRESETS := 512

var root := "user://mask_presets"
var error := ""
## Files the last list() refused to expose as actionable records, with the
## reason. Nothing here is ever deleted: a stray file is only reported.
var ignored: Array[String] = []
## Diagnostics: how many times list() enumerated a directory in this process.
## Tests and the performance probe use it to prove the metadata cache is real.
static var list_calls := 0
static var _stage_serial := 0


static func valid_domain(value: String) -> bool:
	return value == "color" or value == "sculpt"


static func valid_name(value: String) -> bool:
	var clean := value.strip_edges()
	return not clean.is_empty() and clean.to_utf8_buffer().size() <= MAX_NAME_BYTES \
		and not clean.contains("/") and not clean.contains("\\") and not clean.contains(":") \
		and clean != "." and clean != ".."


static func key(domain: String, name: String) -> String:
	return "%s:%s" % [domain, name.strip_edges()]


static func _sha256(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	context.update(bytes)
	return context.finish().hex_encode()


static func filename(domain: String, name: String) -> String:
	var digest := _sha256(key(domain, name).to_utf8_buffer())
	return "" if digest.is_empty() else digest + ".json"


## A listed record must own exactly one on-disk file: the canonical filename is
## derived from its own domain and name, so a copied or renamed JSON can never
## appear as a second actionable preset.
static func is_canonical_record(file: String, payload: Dictionary, domain: String) -> bool:
	if String(payload.get("domain", "")) != domain:
		return false
	return file == filename(domain, String(payload.get("name", "")))


## Stage suffixes are unique per writer and per call, and they never end in
## ".json", so a stage file left behind by a crash is invisible to list() and
## never consumes a preset slot.
static func _stage_token() -> String:
	_stage_serial += 1
	return "%d-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec(), _stage_serial]


static func _identity_matches(expect: Dictionary, current: Dictionary) -> bool:
	if expect.is_empty():
		return true
	return String(expect.get("digest", "")) == String(current.get("digest", "")) \
		and String(expect.get("path", "")) == String(current.get("path", ""))


## Snapshot of the exact bytes of a canonical record. A destructive confirmation
## is bound to this snapshot, not to a preset name.
func record_identity(domain: String, name: String) -> Dictionary:
	var path := ""
	if valid_domain(domain) and valid_name(name):
		path = preset_path(root, domain, name)
	var digest := ""
	if not path.is_empty() and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			digest = _sha256(bytes)
	return {"path": path, "digest": digest, "exists": not digest.is_empty()}


static func preset_path(base_root: String, domain: String, name: String) -> String:
	return base_root.path_join("%s" % domain).path_join(filename(domain, name))


## Strict whole-library admission. Bad files are skipped instead of aborting
## the list; no user data is deleted.
func list(domain: String) -> Array[Dictionary]:
	list_calls += 1
	ignored.clear()
	var result: Array[Dictionary] = []
	var directory := root.path_join(domain)
	var handle := DirAccess.open(directory)
	if handle == null:
		return result
	for file in handle.get_files():
		if not file.ends_with(".json"):
			continue
		var payload := _read_preset(directory.path_join(file))
		if payload.is_empty():
			ignored.append("%s (unreadable or invalid record)" % file)
			continue
		if not is_canonical_record(file, payload, domain):
			# Preserved, never deleted: it just is not a preset of this domain.
			ignored.append("%s (not the canonical file of '%s')" % [file, String(payload.get("name", ""))])
			continue
		result.append({
			"name": String(payload["name"]),
			"domain": String(payload["domain"]),
			"description": String(payload.get("description", "")),
			"width": int(payload["width"]),
			"height": int(payload["height"]),
			"default": float(payload["default"]),
			"samples": (payload["samples"] as Dictionary).size(),
		})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["name"]).nocasecmp_to(String(b["name"])) < 0)
	return result


## `expect` is a record_identity() snapshot of the record the user was shown.
## An empty dictionary keeps the unguarded behaviour used by pure store callers.
func save(domain: String, name: String, payload: Dictionary, description: String = "",
		expect: Dictionary = {}) -> bool:
	return _write(domain, name, payload, description, expect, true)


func _write(domain: String, name: String, payload: Dictionary, description: String,
		expect: Dictionary, enforce_capacity: bool) -> bool:
	error = ""
	if not valid_domain(domain) or not valid_name(name):
		error = "Invalid preset name or domain."
		return false
	if description.to_utf8_buffer().size() > MAX_DESCRIPTION_BYTES:
		error = "Preset description is too long."
		return false
	if not MaskClipboard.validate(payload, domain, Vector2i(int(payload.get("width", 0)), int(payload.get("height", 0))),
		int(payload.get("width", 0)) * int(payload.get("height", 0))):
		error = "Invalid mask payload."
		return false
	if not _identity_matches(expect, record_identity(domain, name)):
		error = "Preset '%s' changed on disk while this action was waiting; review the library and try again." % name.strip_edges()
		return false
	var record := payload.duplicate(true)
	record["name"] = name.strip_edges()
	record["description"] = description
	var bytes := JSON.stringify(record, "", true, true).to_utf8_buffer()
	var target := preset_path(root, domain, name)
	var replaces_record := FileAccess.file_exists(target)
	if bytes.is_empty() or bytes.size() > MAX_PRESET_BYTES \
			or (enforce_capacity and not replaces_record and _library_count(domain, MAX_PRESETS) >= MAX_PRESETS):
		error = "Preset payload or library limit exceeded."
		return false
	var directory := root.path_join(domain)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		error = "Could not create the preset folder."
		return false
	# Per-writer staging path: two editor instances can never write, verify or
	# publish each other's staged bytes.
	var stage := "%s.stage-%s" % [target, _stage_token()]
	var handle := FileAccess.open(stage, FileAccess.WRITE)
	if handle == null:
		error = "Could not stage the preset."
		return false
	handle.store_buffer(bytes)
	handle.close()
	var probe := _read_preset(stage)
	var probe_samples: Dictionary = {} if probe.is_empty() else (probe["samples"] as Dictionary)
	if probe.is_empty() or String(probe.get("name", "")) != name.strip_edges() \
			or probe_samples != (payload["samples"] as Dictionary):
		DirAccess.remove_absolute(stage)
		error = "Preset failed verification."
		return false
	# Last check before the atomic publication: a record that changed while the
	# bytes were staged must not be replaced by this stale request.
	if not _identity_matches(expect, record_identity(domain, name)):
		DirAccess.remove_absolute(stage)
		error = "Preset '%s' changed on disk while this action was waiting; review the library and try again." % name.strip_edges()
		return false
	if DirAccess.rename_absolute(stage, target) != OK:
		DirAccess.remove_absolute(stage)
		error = "Could not publish the preset."
		return false
	return true


func load_preset(domain: String, name: String) -> Dictionary:
	error = ""
	if not valid_domain(domain) or not valid_name(name):
		error = "Invalid preset name or domain."
		return {}
	var result := _read_preset(preset_path(root, domain, name))
	if result.is_empty():
		error = "Preset not found or corrupt."
		return {}
	return result


## Capacity-neutral transaction: the source record is removed by this same
## operation, so a full library must not refuse the rename merely because the
## destination briefly appears as an extra record.
func rename(domain: String, old_name: String, new_name: String, expect: Dictionary = {}) -> bool:
	error = ""
	if not valid_name(new_name) or not exists(domain, old_name):
		error = "Invalid preset rename."
		return false
	if old_name.strip_edges() == new_name.strip_edges():
		return true
	if exists(domain, new_name):
		error = "A preset with that name already exists."
		return false
	if not _identity_matches(expect, record_identity(domain, old_name)):
		error = "Preset '%s' changed on disk while the rename was pending; review the library and try again." % old_name.strip_edges()
		return false
	var payload := load_preset(domain, old_name)
	if payload.is_empty():
		return false
	if _library_count(domain, MAX_PRESETS + 1) > MAX_PRESETS:
		error = "Preset payload or library limit exceeded."
		return false
	# The destination must still be absent. A writer that created it during the
	# prompts wins, and this rename refuses instead of overwriting it.
	var destination := record_identity(domain, new_name)
	if destination["exists"]:
		error = "A preset with that name already exists."
		return false
	if not _write(domain, new_name, payload, String(payload.get("description", "")), destination, false):
		return false
	if not delete(domain, old_name):
		error = "Renamed preset published, but the old copy could not be removed."
		return false
	return true


func delete(domain: String, name: String, expect: Dictionary = {}) -> bool:
	error = ""
	if not exists(domain, name):
		error = "Preset not found."
		return false
	if not _identity_matches(expect, record_identity(domain, name)):
		error = "Preset '%s' changed on disk while the confirmation was open; the deletion was refused." % name.strip_edges()
		return false
	if DirAccess.remove_absolute(preset_path(root, domain, name)) != OK:
		error = "Could not delete the preset."
		return false
	return true


func exists(domain: String, name: String) -> bool:
	return not load_preset(domain, name).is_empty()


## An occupied slot is a valid canonical record: the filename must equal
## filename(domain, payload.name). Stray copies, corrupt JSON and leftover stage
## files never consume capacity. Counting stops once `cap` is reached.
func _library_count(domain: String, cap: int = MAX_PRESETS + 1) -> int:
	var directory := root.path_join(domain)
	var handle := DirAccess.open(directory)
	if handle == null:
		return 0
	var count := 0
	for file in handle.get_files():
		if not file.ends_with(".json"):
			continue
		var payload := _read_preset(directory.path_join(file))
		if payload.is_empty() or not is_canonical_record(file, payload, domain):
			continue
		count += 1
		if count >= cap:
			break
	return count


func _read_preset(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or bytes.size() > MAX_PRESET_BYTES:
		return {}
	# JSON.new().parse keeps a stray or corrupt user file quiet: enumeration
	# must report it, not spam the engine log on every listing.
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK:
		return {}
	var parsed: Variant = json.data
	if not parsed is Dictionary:
		return {}
	var payload := parsed as Dictionary
	var domain := String(payload.get("domain", ""))
	if int(payload.get("schema", -1)) != SCHEMA or not valid_domain(domain):
		return {}
	var width := int(payload.get("width", 0))
	var height := int(payload.get("height", 0))
	if width <= 0 or height <= 0 or width * height > MaskClipboard.MAX_SAMPLES:
		return {}
	# JSON turns integer sample keys into strings. Restore canonical int keys
	# before MaskClipboard.validate, rejecting anything not a plain decimal.
	var raw_samples: Variant = payload.get("samples", null)
	if not raw_samples is Dictionary:
		return {}
	var samples := {}
	for key: Variant in (raw_samples as Dictionary):
		var index := -1
		if key is int:
			index = int(key)
		elif key is String and String(key).is_valid_int():
			index = String(key).to_int()
		else:
			return {}
		if index < 0 or index >= width * height or samples.has(index):
			return {}
		samples[index] = (raw_samples as Dictionary)[key]
	payload["samples"] = samples
	if not MaskClipboard.validate(payload, domain, Vector2i(width, height), width * height):
		return {}
	if not valid_name(String(payload.get("name", ""))) or not (payload.get("description", null) is String):
		return {}
	return payload
