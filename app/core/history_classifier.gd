extends RefCounted
## Single classification table for every Undo/Redo payload shape.
##
## MapDocument's history journal, layer filtering and apply dispatch all need
## to agree on which change key belongs to which domain. Keeping the mapping
## here prevents new payload keys from silently falling through to the terrain
## height branch and being mislabelled in the journal.

const TERRAIN_KEYS := ["before", "after"]

const DOMAIN_BY_KEY := {
	"merge_state": "merge",
	"shape_layers": "shape_layer",
	"shape_before": "shape_layer",
	"shader_layers": "shader_layer",
	"shader_layers_before": "shader_layer",
	"sculpt": "sculpt_layer",
	"sculpt_before": "sculpt_layer",
	"color": "color_layer",
	"layers": "procedural_graph",
	"layers_before": "procedural_graph",
	"object": "object",
	"object_batch": "object",
	"object_add": "object",
	"object_add_removed": "object",
	"object_remove": "object",
	"object_label": "object",
	"object_odf": "object",
	"path": "path",
	"path_batch": "path",
	"water": "water",
	"water_height": "water",
	"environment": "environment",
	"shape_groups": "shape_group",
	"object_groups": "layer_group",
	"target_profile": "target_profile",
	"mission_dll": "mission_dll",
	"tile_textures": "tile_texture",
	"profile_conversion": "profile_conversion",
	"material": "terrain_material",
	"materials": "terrain_material",
}

const DOMAIN_BY_KEY_ORDER := [
	"merge_state",
	"shape_layers", "shape_before",
	"shader_layers", "shader_layers_before",
	"sculpt", "sculpt_before",
	"color",
	"layers", "layers_before",
	"object", "object_batch", "object_add", "object_add_removed", "object_remove", "object_label", "object_odf",
	"path", "path_batch",
	"water", "water_height",
	"environment",
	"shape_groups", "object_groups",
	"target_profile", "mission_dll", "tile_textures", "profile_conversion", "material", "materials",
]


static func domain(change: Dictionary) -> String:
	for key: String in DOMAIN_BY_KEY_ORDER:
		if not change.has(key):
			continue
		if key == "materials":
			var materials: Variant = change.get("materials")
			# MapDocument height/edit transactions always carry an empty
			# materials dict; only a populated dict is a material change.
			if materials is Dictionary and (materials as Dictionary).is_empty():
				continue
		return String(DOMAIN_BY_KEY[key])
	if is_terrain_height(change):
		return "terrain_height"
	return "unknown"


static func is_terrain_height(change: Dictionary) -> bool:
	return change.has("before") and change.has("after") \
		and not change.has("target_profile") and not change.has("mission_dll") \
		and not change.has("environment") and not change.has("tile_textures") \
		and not change.has("profile_conversion") and not change.has("color") \
		and not change.has("sculpt") and not change.has("layers") \
		and not change.has("shape_before") and not change.has("shader_layers_before") \
		and not change.has("shape_layers") and not change.has("shader_layers")


static func is_known(change: Dictionary) -> bool:
	return domain(change) != "unknown"


static func layer_uid(change: Dictionary, document: Object) -> int:
	if change.has("shape_layers"):
		var payload: Dictionary = change["shape_layers"]
		return _single_changed_uid(payload.get("before", []), payload.get("after", []), document)
	if change.has("shape_before") and change.has("shape_after"):
		return _single_changed_uid(change["shape_before"], change["shape_after"], document)
	if change.has("shader_layers"):
		var payload: Dictionary = change["shader_layers"]
		var before: Variant = payload.get("before", [])
		var after: Variant = payload.get("after", [])
		if before.is_empty() and after.is_empty() and change.has("shader_layers_before"):
			before = change.get("shader_layers_before", [])
			after = change.get("shader_layers_after", [])
		return _single_changed_uid(before, after, document)
	if change.has("shader_layers_before") and change.has("shader_layers_after"):
		return _single_changed_uid(change["shader_layers_before"], change["shader_layers_after"], document)
	if change.has("shape_groups"):
		var payload: Dictionary = change["shape_groups"]
		return _single_changed_uid(payload.get("before", []), payload.get("after", []), document)
	if change.has("object_groups"):
		var payload: Dictionary = change["object_groups"]
		return _single_changed_uid(payload.get("before", []), payload.get("after", []), document)
	if change.has("sculpt") and change.get("before", null) is Array and change.get("after", null) is Array:
		return _single_changed_uid(change["before"], change["after"], document)
	if change.has("sculpt") or change.has("sculpt_before"):
		var key_before := "active_before" if change.has("active_before") else "sculpt_before_uid"
		var key_after := "active_after" if change.has("active_after") else "sculpt_after_uid"
		var uid_before := int(change.get(key_before, -1))
		var uid_after := int(change.get(key_after, -1))
		if uid_before == uid_after:
			return uid_before if uid_before > 0 else 0
		return 0
	if change.has("color") and change.get("before", null) is Array and change.get("after", null) is Array:
		return _single_changed_uid(change["before"], change["after"], document)
	if change.has("color"):
		var uid_before := int(change.get("active_before", -1))
		var uid_after := int(change.get("active_after", -1))
		if uid_before == uid_after:
			return uid_before if uid_before > 0 else 0
		return 0
	return 0


static func _single_changed_uid(before_variant: Variant, after_variant: Variant, document: Object) -> int:
	var before: Array = before_variant if before_variant is Array else []
	var after: Array = after_variant if after_variant is Array else []
	var touched: Array[int] = []
	if document != null and document.has_method("_changed_layer_uids"):
		var result: Variant = document.call("_changed_layer_uids", before, after)
		if result is Array:
			touched.assign(result)
	else:
		var before_map := {}
		var after_map := {}
		for item in before:
			if item is Dictionary:
				before_map[int((item as Dictionary).get("uid", 0))] = item
		for item in after:
			if item is Dictionary:
				after_map[int((item as Dictionary).get("uid", 0))] = item
		for uid: int in before_map:
			if not after_map.has(uid) or before_map[uid] != after_map[uid]:
				touched.append(uid)
		for uid: int in after_map:
			if not before_map.has(uid):
				touched.append(uid)
	return int(touched[0]) if touched.size() == 1 else 0
