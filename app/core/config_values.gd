extends RefCounted
## Typed readers for ConfigFile values.
##
## settings.cfg is user-editable. A hand-edited array, dictionary or numeric
## string must fall back to its default instead of aborting the reader with an
## invalid String()/int()/bool()/float() constructor call.


static func cfg_string(cfg: ConfigFile, section: String, key: String, fallback: String) -> String:
	var value: Variant = cfg.get_value(section, key, fallback)
	if value is String:
		return value
	return fallback


static func cfg_bool(cfg: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = cfg.get_value(section, key, fallback)
	if value is bool:
		return value
	return fallback


static func cfg_int(cfg: ConfigFile, section: String, key: String, fallback: int) -> int:
	var value: Variant = cfg.get_value(section, key, fallback)
	if value is int:
		return value
	if value is float and is_finite(value) and value == floorf(value):
		return int(value)
	return fallback


static func cfg_float(cfg: ConfigFile, section: String, key: String, fallback: float) -> float:
	var value: Variant = cfg.get_value(section, key, fallback)
	if value is float and is_finite(value):
		return value
	if value is int:
		return float(value)
	return fallback
