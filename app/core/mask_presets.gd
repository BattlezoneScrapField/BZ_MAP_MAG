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
## Diagnostics: how many times list() enumerated a directory in this process.
## Tests and the performance probe use it to prove the metadata cache is real.
static var list_calls := 0


static func valid_domain(value: String) -> bool:
	return value == "color" or value == "sculpt"


static func valid_name(value: String) -> bool:
	var clean := value.strip_edges()
	return not clean.is_empty() and clean.to_utf8_buffer().size() <= MAX_NAME_BYTES \
		and not clean.contains("/") and not clean.contains("\\") and not clean.contains(":") \
		and clean != "." and clean != ".."


static func key(domain: String, name: String) -> String:
	return "%s:%s" % [domain, name.strip_edges()]


static func filename(domain: String, name: String) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	context.update(key(domain, name).to_utf8_buffer())
	return context.finish().hex_encode() + ".json"


static func preset_path(base_root: String, domain: String, name: String) -> String:
	return base_root.path_join("%s" % domain).path_join(filename(domain, name))


## Strict whole-library admission. Bad files are skipped instead of aborting
## the list; no user data is deleted.
func list(domain: String) -> Array[Dictionary]:
	list_calls += 1
	var result: Array[Dictionary] = []
	var directory := root.path_join(domain)
	var handle := DirAccess.open(directory)
	if handle == null:
		return result
	for file in handle.get_files():
		if not file.ends_with(".json"):
			continue
		var payload := _read_preset(directory.path_join(file))
		if payload.is_empty() or String(payload.get("domain", "")) != domain:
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


func save(domain: String, name: String, payload: Dictionary, description: String = "") -> bool:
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
	var record := payload.duplicate(true)
	record["name"] = name.strip_edges()
	record["description"] = description
	var bytes := JSON.stringify(record, "", true, true).to_utf8_buffer()
	if bytes.is_empty() or bytes.size() > MAX_PRESET_BYTES \
			or (_library_count(domain) >= MAX_PRESETS and not exists(domain, name)):
		error = "Preset payload or library limit exceeded."
		return false
	var directory := root.path_join(domain)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		error = "Could not create the preset folder."
		return false
	var target := preset_path(root, domain, name)
	var stage := target + ".stage"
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


func rename(domain: String, old_name: String, new_name: String) -> bool:
	error = ""
	if not valid_name(new_name) or not exists(domain, old_name):
		error = "Invalid preset rename."
		return false
	if old_name.strip_edges() == new_name.strip_edges():
		return true
	if exists(domain, new_name):
		error = "A preset with that name already exists."
		return false
	var payload := load_preset(domain, old_name)
	if payload.is_empty():
		return false
	if not save(domain, new_name, payload, String(payload.get("description", ""))):
		return false
	if not delete(domain, old_name):
		error = "Renamed preset published, but the old copy could not be removed."
		return false
	return true


func delete(domain: String, name: String) -> bool:
	error = ""
	if not exists(domain, name):
		error = "Preset not found."
		return false
	if DirAccess.remove_absolute(preset_path(root, domain, name)) != OK:
		error = "Could not delete the preset."
		return false
	return true


func exists(domain: String, name: String) -> bool:
	return not load_preset(domain, name).is_empty()


func _library_count(domain: String) -> int:
	var handle := DirAccess.open(root.path_join(domain))
	return 0 if handle == null else handle.get_files().size()


func _read_preset(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or bytes.size() > MAX_PRESET_BYTES:
		return {}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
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
