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
