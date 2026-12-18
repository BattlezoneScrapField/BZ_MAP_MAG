extends RefCounted
## Pure checkpoint of the persisted editor state.
##
## The editor owns only two operations: capturing this baseline when a project
## is saved/opened, and comparing the live document against it. Keeping the
## field list in one place prevents dirty detection from drifting behind the
## persisted state schema (the NS25 weight/blend lane regression).


static func capture(document: Object) -> Dictionary:
	if document == null or document.package == null or document.package.terrain == null:
		return {}
	var terrain: Object = document.package.terrain
	var weights := {}
	for layer: int in [2, 3, 4]:
		var lane: Variant = terrain.weight_edits.get(layer, {})
		weights[layer] = (lane as Dictionary).duplicate(true) if lane is Dictionary else {}
	return {
		"edits": document.edits.duplicate(),
		"files": document.package.files.duplicate(),
		"layers": document.layers.duplicate(true),
		"layer_uids": document.layer_uids.duplicate(),
		"next_layer_id": document.next_layer_id,
		"next_sculpt_uid": document.next_sculpt_uid,
		"next_color_uid": document.next_color_uid,
		"next_shader_uid": document.next_shader_uid,
		"next_group_uid": document.next_group_uid,
		"next_shape_uid": document.next_shape_uid,
		"next_shape_group_uid": document.next_shape_group_uid,
		"sculpt_layers": document.sculpt_layers.duplicate(true),
		"color_layers": document.color_layers.duplicate(true),
		"path_edits": document.path_edits.duplicate(true),
		"object_groups": document.object_groups.duplicate(true),
		"shape_layers": document.shape_layers.duplicate(true),
		"shape_groups": document.shape_groups.duplicate(true),
		"shader_layers": document.shader_layers.duplicate(true),
		"object_edits": document.object_edits.duplicate(true),
		"object_label_edits": document.object_label_edits.duplicate(),
		"object_odf_edits": document.object_odf_edits.duplicate(),
		"object_additions": document.object_additions.duplicate(true),
		"object_removals": document.object_removals.duplicate(),
		"asset_profile": document.asset_profile,
		"engine_profile": document.engine_profile,
		"mod_profile": document.mod_profile,
		"mission_profile": document.mission_profile,
		"profile_explicit": document.profile_explicit,
		"colors": terrain.color_edits.duplicate(),
		"tiles": terrain.tile_edits.duplicate(),
		"weight_edits": weights,
		"tile_texture_edits": document.tile_texture_edits.duplicate(),
		"water_edits": document.water_edits.duplicate(true),
		"water_heights": document.water_heights.duplicate(),
		"mission_dll": document.effective_mission_dll(),
		"environment_edits": document.environment_edits.duplicate(true),
	}


static func has_changes(document: Object, snapshot: Dictionary) -> bool:
	if document == null or document.package == null or document.package.terrain == null:
		return false
	if snapshot.is_empty():
		return true
	var terrain: Object = document.package.terrain
	return document.edits != snapshot.get("edits", {}) \
		or document.package.files != snapshot.get("files", {}) \
		or document.layers != snapshot.get("layers", []) 		or document.layer_uids != snapshot.get("layer_uids", []) 		or document.next_layer_id != int(snapshot.get("next_layer_id", 0)) 		or document.next_sculpt_uid != int(snapshot.get("next_sculpt_uid", 0)) 		or document.next_color_uid != int(snapshot.get("next_color_uid", 0)) 		or document.next_shader_uid != int(snapshot.get("next_shader_uid", 0)) 		or document.next_group_uid != int(snapshot.get("next_group_uid", 0)) 		or document.next_shape_uid != int(snapshot.get("next_shape_uid", 0)) 		or document.next_shape_group_uid != int(snapshot.get("next_shape_group_uid", 0)) \
		or document.sculpt_layers != snapshot.get("sculpt_layers", []) \
		or document.color_layers != snapshot.get("color_layers", []) \
		or document.path_edits != snapshot.get("path_edits", {}) \
		or document.object_groups != snapshot.get("object_groups", []) \
		or document.shape_layers != snapshot.get("shape_layers", []) \
		or document.shape_groups != snapshot.get("shape_groups", []) \
		or document.shader_layers != snapshot.get("shader_layers", []) \
		or document.object_edits != snapshot.get("object_edits", {}) \
		or document.object_label_edits != snapshot.get("object_label_edits", {}) \
		or document.object_odf_edits != snapshot.get("object_odf_edits", {}) \
		or document.object_additions != snapshot.get("object_additions", []) \
		or document.object_removals != snapshot.get("object_removals", {}) \
		or document.asset_profile != snapshot.get("asset_profile", "") \
		or document.engine_profile != snapshot.get("engine_profile", "bzcc-2.0.185") \
		or document.mod_profile != snapshot.get("mod_profile", "stock") \
		or document.mission_profile != snapshot.get("mission_profile", "blank") \
		or document.profile_explicit != bool(snapshot.get("profile_explicit", false)) \
		or terrain.color_edits != snapshot.get("colors", {}) \
		or terrain.tile_edits != snapshot.get("tiles", {}) \
		or _weight_maps_changed(terrain.weight_edits, snapshot.get("weight_edits", {})) \
		or document.tile_texture_edits != snapshot.get("tile_texture_edits", {}) \
		or document.water_edits != snapshot.get("water_edits", {}) \
		or document.water_heights != snapshot.get("water_heights", {}) \
		or document.effective_mission_dll() != String(snapshot.get("mission_dll", "")) \
		or document.environment_edits != snapshot.get("environment_edits", {})


static func _weight_maps_changed(current: Dictionary, saved: Variant) -> bool:
	var baseline: Dictionary = saved if saved is Dictionary else {}
	for layer: int in [2, 3, 4]:
		var live: Dictionary = current.get(layer, {}) if current.get(layer, {}) is Dictionary else {}
		var old: Dictionary = baseline.get(layer, {}) if baseline.get(layer, {}) is Dictionary else {}
		if live != old:
			return true
	return false
