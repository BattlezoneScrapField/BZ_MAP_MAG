extends RefCounted
## Global reusable Mask Presets. Stored outside BZMAG so a preset survives
## project changes; the payload reuses MaskClipboard's schema and validation.
##
## T-76: every canonical record mutation (save, replace, delete, rename) runs
## inside one short library critical section, so identity verification,
## capacity admission and publication are one atomic decision instead of a
## check followed by a separate filesystem action.

const MaskClipboard := preload("res://core/mask_clipboard.gd")
const ConfigValues := preload("res://core/config_values.gd")

const SCHEMA := 1
const MAX_NAME_BYTES := 96
const MAX_DESCRIPTION_BYTES := 512
const MAX_PRESET_BYTES := 8 * 1024 * 1024
const MAX_PRESETS := 512

## A record's on-disk state is part of its identity. "Missing" and "present but
## unreadable" must never be confused: an I/O failure is not proof of absence
## and must not authorise a silent overwrite.
const STATE_ABSENT := "absent"
const STATE_VALID := "present_valid"
const STATE_INVALID := "present_invalid"
const STATE_UNREADABLE := "present_unreadable"
const STATE_READ_ERROR := "read_error"

## Locking: mkdir is the one atomic exclusive-create primitive Godot exposes on
## both Windows and POSIX, so the library lock is a directory next to the
## records. A second process's make_dir_absolute fails while the owner holds it.
const LOCK_DIR_NAME := ".library.lock"
const LOCK_OWNER_FILE := "owner.json"
const MAX_LOCK_OWNER_BYTES := 64 * 1024
const LOCK_TIMEOUT_MSEC := 2000
const LOCK_STALE_MSEC := 15000
const LOCK_POLL_MSEC := 10

var root := "user://mask_presets"
var error := ""
## Files the last list() refused to expose as actionable records, with the
## reason. Nothing here is ever deleted: a stray file is only reported.
var ignored: Array[String] = []
## Set when rename() published the destination but could not remove the source.
## Both records are valid and preserved; the caller must report this state.
var last_rename_partial: Dictionary = {}
## Test seam: invoked after the destination is published and before the source
## is removed, so a fault-injection test can interleave a foreign write at the
## one point where the two-phase rename is vulnerable. Production leaves it
## empty.
var rename_publish_probe := Callable()
## Diagnostics: how many times list() enumerated a directory in this process.
## Tests and the performance probe use it to prove the metadata cache is real.
static var list_calls := 0
static var _stage_serial := 0
## Lock directories held by this process, path -> reentrancy depth. A nested
## rename -> write -> delete on the same library must not deadlock itself.
static var _held_locks: Dictionary = {}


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
	if bytes.is_empty():
		return ""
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


## Compares the snapshot the user approved with what is on disk now. The state
## is compared too when the snapshot has one: a record that turned unreadable
## is not the valid record the confirmation was bound to.
static func _identity_matches(expect: Dictionary, current: Dictionary) -> bool:
	if expect.is_empty():
		return true
	if String(expect.get("path", "")) != String(current.get("path", "")):
		return false
	if String(expect.get("digest", "")) != String(current.get("digest", "")):
		return false
	if expect.has("state") and String(expect.get("state", "")) != String(current.get("state", "")):
		return false
	return true


## Snapshot of the exact bytes of a canonical record, plus its on-disk state.
## A destructive confirmation is bound to this snapshot, not to a preset name.
func record_identity(domain: String, name: String) -> Dictionary:
	var path := ""
	if valid_domain(domain) and valid_name(name):
		path = preset_path(root, domain, name)
	if path.is_empty():
		return {"path": "", "digest": "", "exists": false, "state": STATE_ABSENT}
	if not FileAccess.file_exists(path):
		# A directory squatting on the canonical name is not an empty slot.
		if DirAccess.dir_exists_absolute(path):
			return {"path": path, "digest": "", "exists": false, "state": STATE_UNREADABLE}
		return {"path": path, "digest": "", "exists": false, "state": STATE_ABSENT}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"path": path, "digest": "", "exists": false, "state": STATE_UNREADABLE}
	var length := file.get_length()
	if length > MAX_PRESET_BYTES:
		# The bound is on the FILE, before any read: a huge stray file in the
		# preset folder must not be materialized just because the library lists it.
		file.close()
		return {"path": path, "digest": "", "exists": false, "state": STATE_UNREADABLE}
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length:
		return {"path": path, "digest": "", "exists": false, "state": STATE_READ_ERROR}
	if bytes.is_empty():
		# A zero-byte record is present but cannot hold a preset: it is not absent.
		return {"path": path, "digest": "", "exists": false, "state": STATE_INVALID}
	var digest := _sha256(bytes)
	var payload := _read_preset(path)
	var state := STATE_INVALID
	if not payload.is_empty() and is_canonical_record(path.get_file(), payload, domain):
		state = STATE_VALID
	return {"path": path, "digest": digest, "exists": state == STATE_VALID, "state": state}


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
## An empty dictionary means "the caller has no snapshot"; an existing record is
## then only replaceable if it is a valid preset, never if it is unreadable.
func save(domain: String, name: String, payload: Dictionary, description: String = "",
		expect: Dictionary = {}) -> bool:
	if not _acquire_lock():
		return false
	var result := _write_locked(domain, name, payload, description, expect, true)
	_release_lock()
	return result


func _write(domain: String, name: String, payload: Dictionary, description: String,
		expect: Dictionary, enforce_capacity: bool) -> bool:
	if not _acquire_lock():
		return false
	var result := _write_locked(domain, name, payload, description, expect, enforce_capacity)
	_release_lock()
	return result


func _write_locked(domain: String, name: String, payload: Dictionary, description: String,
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
	var current := record_identity(domain, name)
	if not _identity_matches(expect, current):
		error = "Preset '%s' changed on disk while this action was waiting; review the library and try again." % name.strip_edges()
		return false
	var current_state := String(current.get("state", STATE_ABSENT))
	if expect.is_empty() and current_state != STATE_ABSENT and current_state != STATE_VALID:
		error = "Preset '%s' exists on disk but cannot be read; it was preserved. Confirm an explicit replace to overwrite it." % name.strip_edges()
		return false
	var record := payload.duplicate(true)
	record["name"] = name.strip_edges()
	record["description"] = description
	var bytes := JSON.stringify(record, "", true, true).to_utf8_buffer()
	var target := preset_path(root, domain, name)
	var replaces_record := current_state == STATE_VALID
	# Capacity admission happens inside the same critical section as the
	# publication, so two writers cannot both admit themselves to the last slot.
	if bytes.is_empty() or bytes.size() > MAX_PRESET_BYTES \
			or (enforce_capacity and not replaces_record and _library_count(domain, MAX_PRESETS) >= MAX_PRESETS):
		error = "Preset payload or library limit (%d) exceeded." % MAX_PRESETS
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
	# Never report success for bytes that are not the ones now on disk.
	var published := record_identity(domain, name)
	if String(published.get("state", "")) != STATE_VALID \
			or String(published.get("digest", "")) != _sha256(bytes):
		error = "Preset '%s' was written but could not be verified; review the library." % name.strip_edges()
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


## Recoverable two-phase rename. The destination is published first; the source
## is removed only if it is still byte-identical to the snapshot this rename
## read. A newer source is preserved and the result is reported as a partial
## rename (both records stay valid and inspectable) instead of a false success.
func rename(domain: String, old_name: String, new_name: String, expect: Dictionary = {}) -> bool:
	if not _acquire_lock():
		return false
	var result := _rename_locked(domain, old_name, new_name, expect)
	_release_lock()
	return result


func _rename_locked(domain: String, old_name: String, new_name: String, expect: Dictionary) -> bool:
	error = ""
	last_rename_partial = {}
	if not valid_domain(domain) or not valid_name(old_name) or not valid_name(new_name):
		error = "Invalid preset rename."
		return false
	var source := record_identity(domain, old_name)
	if String(source.get("state", "")) != STATE_VALID:
		error = "Preset '%s' was not found or is unreadable; nothing was renamed." % old_name.strip_edges()
		return false
	if old_name.strip_edges() == new_name.strip_edges():
		return true
	if not _identity_matches(expect, source):
		error = "Preset '%s' changed on disk while the rename was pending; review the library and try again." % old_name.strip_edges()
		return false
	# The destination must still be an empty slot. An existing file of any state
	# is user data: a corrupt record is never overwritten by a rename.
	var destination := record_identity(domain, new_name)
	if String(destination.get("state", "")) != STATE_ABSENT:
		error = "A preset named '%s' already exists on disk; nothing was renamed." % new_name.strip_edges()
		return false
	var payload := _read_preset(String(source.get("path", "")))
	if payload.is_empty():
		error = "Preset '%s' could not be read; nothing was renamed." % old_name.strip_edges()
		return false
	if _library_count(domain, MAX_PRESETS + 1) > MAX_PRESETS:
		error = "Preset payload or library limit (%d) exceeded." % MAX_PRESETS
		return false
	if not _write_locked(domain, new_name, payload, String(payload.get("description", "")), destination, false):
		return false
	if rename_publish_probe.is_valid():
		rename_publish_probe.call(domain, old_name.strip_edges(), new_name.strip_edges())
	# The destination now exists. Remove the source only if it is still exactly
	# the record this rename read; a newer source must survive.
	var current_source := record_identity(domain, old_name)
	if not _identity_matches(source, current_source):
		last_rename_partial = {
			"old_name": old_name.strip_edges(),
			"new_name": new_name.strip_edges(),
			"reason": "source_changed",
		}
		error = "Rename partially completed: '%s' was updated by another writer and was preserved; '%s' now holds the earlier copy. Review both presets." % [
			old_name.strip_edges(), new_name.strip_edges()]
		return false
	if not _delete_locked(domain, old_name, source):
		last_rename_partial = {
			"old_name": old_name.strip_edges(),
			"new_name": new_name.strip_edges(),
			"reason": "source_delete_failed",
		}
		error = "Rename partially completed: '%s' was published, but '%s' could not be removed. Both presets were preserved; delete the old one after reviewing it." % [
			new_name.strip_edges(), old_name.strip_edges()]
		return false
	return true


func delete(domain: String, name: String, expect: Dictionary = {}) -> bool:
	if not _acquire_lock():
		return false
	var result := _delete_locked(domain, name, expect)
	_release_lock()
	return result


func _delete_locked(domain: String, name: String, expect: Dictionary) -> bool:
	error = ""
	if not valid_domain(domain) or not valid_name(name):
		error = "Invalid preset name or domain."
		return false
	var current := record_identity(domain, name)
	if String(current.get("state", "")) != STATE_VALID:
		error = "Preset '%s' was not found or is unreadable; nothing was deleted." % name.strip_edges()
		return false
	if not _identity_matches(expect, current):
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


## --- Library critical section ------------------------------------------------
## Covers identity verification, capacity admission and publication only.
## Ordinary mask painting never touches this lock.

func _lock_path() -> String:
	return root.path_join(LOCK_DIR_NAME)


func _acquire_lock() -> bool:
	var path := _lock_path()
	if _held_locks.has(path):
		_held_locks[path] = int(_held_locks[path]) + 1
		return true
	if DirAccess.make_dir_recursive_absolute(root) != OK:
		error = "Could not create the preset folder."
		return false
	var deadline := Time.get_ticks_msec() + LOCK_TIMEOUT_MSEC
	while true:
		if DirAccess.make_dir_absolute(path) == OK:
			_write_lock_owner(path)
			_held_locks[path] = 1
			return true
		if _break_stale_lock(path):
			continue
		if Time.get_ticks_msec() >= deadline:
			error = "Another editor is updating this preset library; nothing was changed. Try again."
			return false
		OS.delay_msec(LOCK_POLL_MSEC)
	return false


func _write_lock_owner(path: String) -> void:
	var owner := {
		"pid": OS.get_process_id(),
		"created_unix": int(Time.get_unix_time_from_system()),
		"purpose": "preset-library",
		"root": root,
		"token": "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()],
	}
	var file := FileAccess.open(path.path_join(LOCK_OWNER_FILE), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(owner))
	file.close()


func _release_lock() -> void:
	var path := _lock_path()
	if not _held_locks.has(path):
		return
	var depth := int(_held_locks[path]) - 1
	if depth > 0:
		_held_locks[path] = depth
		return
	_held_locks.erase(path)
	DirAccess.remove_absolute(path.path_join(LOCK_OWNER_FILE))
	DirAccess.remove_absolute(path)


## Our library lock contains exactly one regular owner record, nothing else.
static func _owned_lock_shape(path: String) -> bool:
	var handle := DirAccess.open(path)
	if handle == null:
		return false
	if not Array(handle.get_directories()).is_empty():
		return false
	var files := Array(handle.get_files())
	if files.size() != 1 or String(files[0]).to_lower() != LOCK_OWNER_FILE.to_lower():
		return false
	return not handle.is_link(LOCK_OWNER_FILE)


## A lock is broken only when its recorded owner process is verifiably gone and
## the lock is older than the stale threshold. An unreadable owner is never
## guessed away: the caller waits and then fails closed.
func _break_stale_lock(path: String) -> bool:
	var owner_path := path.path_join(LOCK_OWNER_FILE)
	if not FileAccess.file_exists(owner_path) or not _owned_lock_shape(path):
		return false
	var raw := _read_lock_owner_raw(owner_path)
	if raw.is_empty():
		return false
	var json := JSON.new()
	if json.parse(raw.get_string_from_utf8()) != OK or not (json.data is Dictionary):
		return false
	var owner: Dictionary = json.data
	var purpose_value: Variant = owner.get("purpose", null)
	if purpose_value != null and (not purpose_value is String or String(purpose_value) != "preset-library"):
		return false
	var root_value: Variant = owner.get("root", null)
	if root_value != null and (not root_value is String or String(root_value) != root):
		return false
	var pid_value: Variant = owner.get("pid", -1)
	if not (pid_value is int or pid_value is float) or not is_finite(float(pid_value)):
		return false
	var pid := int(pid_value)
	if pid <= 0 or pid == OS.get_process_id():
		return false
	if OS.is_process_running(pid):
		return false
	var created := 0
	var created_value: Variant = owner.get("created_unix", 0)
	if (created_value is int or created_value is float) and is_finite(float(created_value)):
		created = int(created_value)
	if created > 0 and (int(Time.get_unix_time_from_system()) - created) * 1000 < LOCK_STALE_MSEC:
		return false
	# The owner must not have changed between the two reads.
	if _read_lock_owner_raw(owner_path) != raw:
		return false
	DirAccess.remove_absolute(owner_path)
	DirAccess.remove_absolute(path)
	return true


## The owner record is self-written and tiny. A replaced or corrupt file is
## refused by its FILE length before any read, so a stray huge file can never be
## materialized on the lock poll path; the same read serves the change check.
static func _read_lock_owner_raw(owner_path: String) -> PackedByteArray:
	var handle := FileAccess.open(owner_path, FileAccess.READ)
	if handle == null:
		return PackedByteArray()
	var length := handle.get_length()
	if length <= 0 or length > MAX_LOCK_OWNER_BYTES:
		handle.close()
		return PackedByteArray()
	var raw := handle.get_buffer(length)
	handle.close()
	return raw if raw.size() == length else PackedByteArray()


func _read_preset(path: String) -> Dictionary:
	if path.is_empty():
		return {}
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null:
		return {}
	var length := handle.get_length()
	if length <= 0 or length > MAX_PRESET_BYTES:
		# Refuse by FILE LENGTH: a plain get_file_as_bytes would already have
		# materialized a stray multi-hundred-megabyte record.
		handle.close()
		return {}
	var bytes := handle.get_buffer(length)
	handle.close()
	if bytes.size() != length:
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
	# A valid-JSON record is still untrusted data: null or container fields must
	# read as absent here, never abort the listing with an Invalid-call error.
	var domain := ConfigValues.value_string(payload.get("domain", ""), "")
	if ConfigValues.value_int(payload.get("schema", -1), -1) != SCHEMA or not valid_domain(domain):
		return {}
	var width := ConfigValues.value_int(payload.get("width", 0), 0)
	var height := ConfigValues.value_int(payload.get("height", 0), 0)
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
	if not valid_name(ConfigValues.value_string(payload.get("name", ""), "")) or not (payload.get("description", null) is String):
		return {}
	return payload
