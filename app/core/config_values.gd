extends RefCounted
## Typed readers for ConfigFile values.
##
## settings.cfg is user-editable. A hand-edited array, dictionary or numeric
## string must fall back to its default instead of aborting the reader with an
## invalid String()/int()/bool()/float() constructor call.


static func cfg_string(cfg: ConfigFile, section: String, key: String, fallback: String) -> String:
	return value_string(cfg.get_value(section, key, fallback), fallback)


static func cfg_bool(cfg: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	return value_bool(cfg.get_value(section, key, fallback), fallback)


static func cfg_int(cfg: ConfigFile, section: String, key: String, fallback: int) -> int:
	return value_int(cfg.get_value(section, key, fallback), fallback)


static func cfg_float(cfg: ConfigFile, section: String, key: String, fallback: float) -> float:
	return value_float(cfg.get_value(section, key, fallback), fallback)


## Writes settings through a private sibling temp file, verifies the temp file
## parses, then atomically renames it over the target. A power cut or failed
## write leaves the previous valid settings file untouched instead of a
## truncated ConfigFile that would silently reset the user's layout and paths.
static func save_atomic(settings: ConfigFile, path: String) -> bool:
	if settings == null or path.is_empty():
		return false
	var target := path
	if target.begins_with("user://") or target.begins_with("res://"):
		target = ProjectSettings.globalize_path(target)
	var folder := target.get_base_dir()
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):
		return false
	var prefix := "." + target.get_file() + ".tmp-"
	_sweep_abandoned_temps(folder, prefix)
	var temporary := folder.path_join(prefix + str(OS.get_process_id()))
	var write_error := settings.save(temporary)
	if write_error != OK:
		_remove_temp(temporary)
		return false
	var probe := ConfigFile.new()
	if probe.load(temporary) != OK:
		_remove_temp(temporary)
		return false
	if DirAccess.rename_absolute(temporary, target) != OK:
		_remove_temp(temporary)
		return false
	return true


static func _remove_temp(path: String) -> void:
	# Only the empty directory or file this helper itself created may be removed.
	if DirAccess.dir_exists_absolute(path):
		DirAccess.remove_absolute(path)
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func _sweep_abandoned_temps(folder: String, prefix: String) -> void:
	var handle := DirAccess.open(folder)
	if handle == null:
		return
	for name in handle.get_files():
		var leaf := String(name)
		if not leaf.begins_with(prefix):
			continue
		var suffix := leaf.substr(prefix.length())
		if not suffix.is_valid_int():
			continue
		var pid := suffix.to_int()
		if pid > 0 and pid != OS.get_process_id() and OS.is_process_running(pid):
			continue
		handle.remove(leaf)


## Variant accessors for JSON payloads that ride inside a config value. The same
## constructor-error problem applies to `{"schema": null}` and friends.
static func value_string(value: Variant, fallback: String) -> String:
	if value is String:
		return value
	return fallback


static func value_bool(value: Variant, fallback: bool) -> bool:
	if value is bool:
		return value
	return fallback


static func value_int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float and is_finite(value) and value == floorf(value):
		return int(value)
	return fallback


static func value_float(value: Variant, fallback: float) -> float:
	if value is float and is_finite(value):
		return value
	if value is int:
		return float(value)
	return fallback
