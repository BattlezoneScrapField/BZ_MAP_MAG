extends RefCounted
## Portable project-path helpers.
##
## A .bzmag project stored next to its map must not carry machine-bound
## absolute paths when a relative path can express the same file. Legacy
## absolute values still resolve unchanged.


static func slash(path: String) -> String:
	return path.strip_edges().replace("\\", "/")


static func valid_profile_value(value: Variant) -> bool:
	if not (value is String):
		return false
	var raw := slash(String(value))
	if raw.is_empty():
		return true
	if raw.get_extension().to_lower() != "json":
		return false
	if raw.contains("\n") or raw.contains("\r") or raw.contains("::"):
		return false
	return raw.is_absolute_path() or not raw.begins_with("/") and not raw.begins_with("~")


static func resolve_asset_profile(base_file: String, raw: String) -> String:
	var value := raw.strip_edges()
	if value.is_empty():
		return ""
	if value.is_absolute_path():
		# Legacy absolute profiles keep their exact spelling (identity equality
		# and recovery fingerprints compare this string verbatim).
		return value
	var base := base_file.strip_edges()
	if base.is_empty():
		return ""
	var joined := base.get_base_dir().path_join(value)
	if value.contains("..") or value.begins_with("./") or value.begins_with(".\\"):
		return slash(joined).simplify_path()
	return joined


static func resolve_path(base_file: String, raw: String) -> String:
	var value := slash(raw)
	if value.is_empty():
		return ""
	if value.is_absolute_path():
		return value.simplify_path()
	if base_file.strip_edges().is_empty():
		return ""
	return slash(base_file.get_base_dir()).path_join(value).simplify_path()


static func relative_path(from_dir: String, target_path: String) -> String:
	var from := slash(from_dir).simplify_path()
	var to := slash(target_path).simplify_path()
	if from.is_empty() or to.is_empty() or not to.is_absolute_path():
		return ""
	var from_parts := from.split("/", false)
	var to_parts := to.split("/", false)
	if from_parts.is_empty() or to_parts.is_empty():
		return ""
	if not _same_root(String(from_parts[0]), String(to_parts[0])):
		return ""
	# Only produce portable relative paths when both paths are on the same drive.
	if OS.get_name() == "Windows" and not String(from_parts[0]).ends_with(":"):
		return ""
	var common := 0
	while common < from_parts.size() and common < to_parts.size() \
			and _same_part(String(from_parts[common]), String(to_parts[common])):
		common += 1
	var parts: Array[String] = []
	for _i in range(common, from_parts.size()):
		parts.append("..")
	for j in range(common, to_parts.size()):
		parts.append(String(to_parts[j]))
	if parts.is_empty():
		parts.append(".")
	return "/".join(parts)


static func _same_root(a: String, b: String) -> bool:
	if OS.get_name() == "Windows":
		return a.to_lower() == b.to_lower()
	return a == b


static func _same_part(a: String, b: String) -> bool:
	if OS.get_name() == "Windows":
		return a.to_lower() == b.to_lower()
	return a == b
