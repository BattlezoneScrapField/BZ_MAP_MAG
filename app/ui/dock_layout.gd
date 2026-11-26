extends RefCounted
## Flexible Single-Window Dock Tree & Workspace Manager (SAIHANDOFF-2 W7: R13).
##
## Manages live reparenting of registered editor panels across Left, Center, Right,
## Right-Under-Attributes, Left-Bottom, and Bottom-Drawer zones without ever duplicating
## SubViewport renderers or recreating live controls. Serializes versioned layout trees
## and named user workspaces with strict corruption fallback to the Golden Default.

const SCHEMA_VERSION := 2

const ZONE_LEFT_TOP := "left_top"
const ZONE_LEFT_BOTTOM := "left_bottom"
const ZONE_CENTER_PRIMARY := "center_primary"
const ZONE_CENTER_SECONDARY := "center_secondary"
const ZONE_RIGHT_TOP := "right_top"
const ZONE_RIGHT_BOTTOM := "right_bottom"
const ZONE_BOTTOM := "bottom"

const VALID_ZONES := [
	ZONE_LEFT_TOP,
	ZONE_LEFT_BOTTOM,
	ZONE_CENTER_PRIMARY,
	ZONE_CENTER_SECONDARY,
	ZONE_RIGHT_TOP,
	ZONE_RIGHT_BOTTOM,
	ZONE_BOTTOM,
]

const PLACEMENT_2D_CENTER_RIGHT := "center_right"
const PLACEMENT_2D_CENTER_BELOW := "center_below"
const PLACEMENT_2D_UNDER_ATTRIBUTES := "right_bottom"
const PLACEMENT_2D_UNDER_LEFT := "left_bottom"

const VALID_2D_PLACEMENTS := [
	PLACEMENT_2D_CENTER_RIGHT,
	PLACEMENT_2D_CENTER_BELOW,
	PLACEMENT_2D_UNDER_ATTRIBUTES,
	PLACEMENT_2D_UNDER_LEFT,
]

signal layout_mutated(reason: String)

var panels: Dictionary = {} # panel_id -> {"id", "title", "control", "default_zone", "zone"}
var placement_2d: String = PLACEMENT_2D_CENTER_RIGHT
var right_vsplit_ratio: float = 0.62
var left_vsplit_ratio: float = 0.62
var saved_workspaces: Dictionary = {} # name -> serialized dict
var _zone_hosts: Dictionary = {} # zone_id -> Control


func register_panel(panel_id: String, title: String, control: Control, default_zone: String) -> void:
	if panel_id.is_empty() or control == null:
		return
	var zone := default_zone if default_zone in VALID_ZONES else ZONE_CENTER_PRIMARY
	panels[panel_id] = {
		"id": panel_id,
		"title": title,
		"control": control,
		"home_parent": control.get_parent(),
		"default_zone": zone,
		"zone": zone,
	}


func register_zone_host(zone_id: String, host: Control) -> void:
	if zone_id in VALID_ZONES and host != null:
		_zone_hosts[zone_id] = host


func panel_zone(panel_id: String) -> String:
	if not panels.has(panel_id):
		return ""
	return String((panels[panel_id] as Dictionary).get("zone", ""))


func move_panel_to_zone(panel_id: String, target_zone: String) -> bool:
	if not panels.has(panel_id) or not (target_zone in VALID_ZONES):
		return false
	if panel_id == "viewport2d":
		match target_zone:
			ZONE_RIGHT_BOTTOM:
				return set_2d_placement(PLACEMENT_2D_UNDER_ATTRIBUTES)
			ZONE_LEFT_BOTTOM:
				return set_2d_placement(PLACEMENT_2D_UNDER_LEFT)
			ZONE_CENTER_SECONDARY:
				return set_2d_placement(PLACEMENT_2D_CENTER_RIGHT)
			_:
				return set_2d_placement(PLACEMENT_2D_CENTER_BELOW)
	var rec: Dictionary = panels[panel_id]
	var ctrl: Control = rec["control"]
	var host: Control = _zone_hosts.get(target_zone, null)
	if target_zone == String(rec.get("default_zone", "")):
		var home: Variant = rec.get("home_parent", null)
		if home is Control and is_instance_valid(home):
			host = home as Control
	if not is_instance_valid(ctrl) or not is_instance_valid(host):
		return false
	if ctrl.get_parent() != host:
		if ctrl.get_parent() != null:
			ctrl.get_parent().remove_child(ctrl)
		host.add_child(ctrl)
	rec["zone"] = target_zone
	panels[panel_id] = rec
	layout_mutated.emit("Docked '%s' to %s." % [String(rec["title"]), target_zone])
	return true


func set_2d_placement(mode: String) -> bool:
	if not (mode in VALID_2D_PLACEMENTS):
		return false
	placement_2d = mode
	if panels.has("viewport2d"):
		var rec: Dictionary = panels["viewport2d"]
		match mode:
			PLACEMENT_2D_UNDER_ATTRIBUTES:
				rec["zone"] = ZONE_RIGHT_BOTTOM
			PLACEMENT_2D_UNDER_LEFT:
				rec["zone"] = ZONE_LEFT_BOTTOM
			_:
				rec["zone"] = ZONE_CENTER_SECONDARY
		panels["viewport2d"] = rec
	layout_mutated.emit("2D Top View placement set to %s." % placement_label(mode))
	return true


static func placement_label(mode: String) -> String:
	match mode:
		PLACEMENT_2D_CENTER_RIGHT:
			return "Center Split (Right of 3D)"
		PLACEMENT_2D_CENTER_BELOW:
			return "Center Split (Below 3D)"
		PLACEMENT_2D_UNDER_ATTRIBUTES:
			return "Right Dock (Under Attributes)"
		PLACEMENT_2D_UNDER_LEFT:
			return "Left Dock (Under Scene/Tools)"
		_:
			return "Center Split (Right of 3D)"


## Reparents `top_box` cleanly into the chosen dock container WITHOUT ever recreating
## TopView or SubViewport nodes. Updates container visibility automatically.
func apply_2d_host(top_box: Control, views_split: SplitContainer, right_bottom_host: Control, left_bottom_host: Control, show_2d: bool) -> void:
	if not is_instance_valid(top_box):
		return
	var target_parent: Control = views_split
	if placement_2d == PLACEMENT_2D_UNDER_ATTRIBUTES and is_instance_valid(right_bottom_host):
		target_parent = right_bottom_host
	elif placement_2d == PLACEMENT_2D_UNDER_LEFT and is_instance_valid(left_bottom_host):
		target_parent = left_bottom_host
	if top_box.get_parent() != target_parent:
		if top_box.get_parent() != null:
			top_box.get_parent().remove_child(top_box)
		target_parent.add_child(top_box)
	top_box.visible = show_2d
	if is_instance_valid(right_bottom_host):
		right_bottom_host.visible = _has_visible_child(right_bottom_host)
	if is_instance_valid(left_bottom_host):
		left_bottom_host.visible = _has_visible_child(left_bottom_host)


static func _has_visible_child(container: Control) -> bool:
	for child in container.get_children():
		if child is Control and (child as Control).visible:
			return true
	return false


func reset_to_default() -> void:
	placement_2d = PLACEMENT_2D_CENTER_RIGHT
	right_vsplit_ratio = 0.62
	left_vsplit_ratio = 0.62
	for pid: String in panels:
		var rec: Dictionary = panels[pid]
		var def_zone := String(rec.get("default_zone", ZONE_CENTER_PRIMARY))
		rec["zone"] = def_zone
		panels[pid] = rec
		if pid != "viewport2d":
			var host: Control = _zone_hosts.get(def_zone, null)
			var home: Variant = rec.get("home_parent", null)
			if home is Control and is_instance_valid(home):
				host = home as Control
			var ctrl: Control = rec["control"]
			if is_instance_valid(ctrl) and is_instance_valid(host) and ctrl.get_parent() != host:
				if ctrl.get_parent() != null:
					ctrl.get_parent().remove_child(ctrl)
				host.add_child(ctrl)
	layout_mutated.emit("Dock tree reset to Default.")


func serialize() -> Dictionary:
	var panel_zones := {}
	for pid: String in panels:
		panel_zones[pid] = String((panels[pid] as Dictionary).get("zone", ""))
	return {
		"schema": SCHEMA_VERSION,
		"placement_2d": placement_2d,
		"right_vsplit_ratio": clampf(right_vsplit_ratio, 0.25, 0.85),
		"left_vsplit_ratio": clampf(left_vsplit_ratio, 0.25, 0.85),
		"panel_zones": panel_zones,
	}


func deserialize(data: Variant) -> bool:
	if not (data is Dictionary):
		reset_to_default()
		return false
	var d: Dictionary = data
	if int(d.get("schema", 0)) != SCHEMA_VERSION:
		reset_to_default()
		return false
	var p2d := String(d.get("placement_2d", PLACEMENT_2D_CENTER_RIGHT))
	if not (p2d in VALID_2D_PLACEMENTS):
		reset_to_default()
		return false
	var rr := float(d.get("right_vsplit_ratio", 0.62))
	var lr := float(d.get("left_vsplit_ratio", 0.62))
	if not is_finite(rr) or not is_finite(lr):
		reset_to_default()
		return false
	placement_2d = p2d
	right_vsplit_ratio = clampf(rr, 0.25, 0.85)
	left_vsplit_ratio = clampf(lr, 0.25, 0.85)
	var pzones: Variant = d.get("panel_zones", {})
	if pzones is Dictionary:
		for pid_v in (pzones as Dictionary):
			var pid := String(pid_v)
			var z := String((pzones as Dictionary)[pid_v])
			if panels.has(pid) and z in VALID_ZONES and pid != "viewport2d":
				move_panel_to_zone(pid, z)
	set_2d_placement(placement_2d)
	return true


func save_workspace(name: String, extra_state: Dictionary = {}) -> bool:
	var clean := name.strip_edges()
	if clean.is_empty() or clean.length() > 48:
		return false
	var payload := serialize()
	payload["extra"] = extra_state.duplicate(true)
	saved_workspaces[clean] = payload
	return true


func load_workspace(name: String) -> Dictionary:
	var clean := name.strip_edges()
	if not saved_workspaces.has(clean):
		return {}
	var payload: Dictionary = (saved_workspaces[clean] as Dictionary).duplicate(true)
	if not deserialize(payload):
		return {}
	return payload.get("extra", {})


func delete_workspace(name: String) -> bool:
	var clean := name.strip_edges()
	if not saved_workspaces.has(clean):
		return false
	saved_workspaces.erase(clean)
	return true


func workspace_names() -> Array[String]:
	var names: Array[String] = []
	for k in saved_workspaces.keys():
		names.append(String(k))
	names.sort()
	return names


func save_to_config(cfg: ConfigFile) -> void:
	cfg.set_value("dock_tree", "schema", SCHEMA_VERSION)
	cfg.set_value("dock_tree", "state_json", JSON.stringify(serialize()))
	cfg.set_value("dock_tree", "workspaces_json", JSON.stringify(saved_workspaces))


func load_from_config(cfg: ConfigFile) -> bool:
	saved_workspaces.clear()
	if not cfg.has_section("dock_tree"):
		return true
	var ws_raw := String(cfg.get_value("dock_tree", "workspaces_json", ""))
	if not ws_raw.is_empty():
		var parsed_ws: Variant = JSON.parse_string(ws_raw)
		if parsed_ws is Dictionary:
			for k in (parsed_ws as Dictionary):
				if (parsed_ws as Dictionary)[k] is Dictionary:
					saved_workspaces[String(k)] = ((parsed_ws as Dictionary)[k] as Dictionary).duplicate(true)
	var state_raw := String(cfg.get_value("dock_tree", "state_json", ""))
	if state_raw.is_empty():
		return true
	var parsed: Variant = JSON.parse_string(state_raw)
	return deserialize(parsed)


## Invariant verifier: counts live SubViewport instances under `root_node` so docking
## changes are provably free of duplicated 3D renderers.
static func count_subviewports(root_node: Node) -> int:
	var count := 1 if root_node is SubViewport else 0
	for child in root_node.get_children():
		count += count_subviewports(child)
	return count
