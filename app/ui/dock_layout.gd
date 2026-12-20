extends RefCounted

const ConfigValues := preload("res://core/config_values.gd")
## Generalized Cinema 4D / Houdini / Blender-style Dock Tree & Floating Window Manager (T-80 + R13).
##
## Manages live reparenting of ALL registered editor panels across Left Top (Tabs),
## Left Bottom, Center Primary, Center Secondary, Right Top, Right Bottom, Bottom Drawer,
## AND independent movable/resizable Floating Windows without ever duplicating
## SubViewport renderers or recreating live controls. When 2+ panels share a zone
## (e.g. Right Bottom or Left Bottom), they automatically combine as a TabContainer.
## Serializes versioned layout trees and named user workspaces with strict corruption
## fallback to Golden Default.

const SCHEMA_VERSION := 2

const ZONE_LEFT_TOP := "left_top"
const ZONE_LEFT_BOTTOM := "left_bottom"
const ZONE_CENTER_PRIMARY := "center_primary"
const ZONE_CENTER_SECONDARY := "center_secondary"
const ZONE_RIGHT_TOP := "right_top"
const ZONE_RIGHT_BOTTOM := "right_bottom"
const ZONE_BOTTOM := "bottom"
const ZONE_FLOATING := "floating"

const VALID_ZONES := [
	ZONE_LEFT_TOP,
	ZONE_LEFT_BOTTOM,
	ZONE_CENTER_PRIMARY,
	ZONE_CENTER_SECONDARY,
	ZONE_RIGHT_TOP,
	ZONE_RIGHT_BOTTOM,
	ZONE_BOTTOM,
	ZONE_FLOATING,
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

var panels: Dictionary = {} # panel_id -> {"id", "title", "control", "home_parent", "home_index", "default_zone", "zone"}
var panel_order: Array[String] = []
var placement_2d: String = PLACEMENT_2D_CENTER_RIGHT
var right_vsplit_ratio: float = 0.62
var left_vsplit_ratio: float = 0.62
var saved_workspaces: Dictionary = {} # name -> serialized dict
var floating_windows: Dictionary = {} # panel_id -> Window
var floating_rects: Dictionary = {} # panel_id -> Rect2i
var _prior_zones: Dictionary = {} # panel_id -> zone_id before floating
var _zone_hosts: Dictionary = {} # zone_id -> Control
var _zone_tab_hosts: Dictionary = {} # zone_id -> TabContainer (created dynamically when 2+ panels share a non-TabContainer host)
## Panels whose serialized zone is `floating`; the owner restores them once the scene
## tree and panel registry are ready (never inside the layout load itself).
var _pending_floats: Array[String] = []


func register_panel(panel_id: String, title: String, control: Control, default_zone: String, available: bool = true) -> void:
	if panel_id.is_empty() or control == null:
		return
	var zone := default_zone if default_zone in VALID_ZONES else ZONE_CENTER_PRIMARY
	var home := control.get_parent()
	var home_idx := control.get_index() if home != null else -1
	if not panels.has(panel_id):
		panel_order.append(panel_id)
	panels[panel_id] = {
		"id": panel_id,
		"title": title,
		"control": control,
		"home_parent": home,
		"home_index": home_idx,
		"home_name": control.name,
		"default_zone": zone,
		"zone": zone,
		"available": available,
	}


func register_zone_host(zone_id: String, host: Control) -> void:
	if zone_id in VALID_ZONES and host != null:
		_zone_hosts[zone_id] = host


func zone_host(zone_id: String) -> Control:
	var h: Variant = _zone_hosts.get(zone_id, null)
	return h as Control if (h is Control and is_instance_valid(h)) else null


func panel_zone(panel_id: String) -> String:
	if not panels.has(panel_id):
		return ""
	return String((panels[panel_id] as Dictionary).get("zone", ""))


func is_panel_floating(panel_id: String) -> bool:
	return floating_windows.has(panel_id) and is_instance_valid(floating_windows[panel_id])


func panels_in_zone(zone_id: String) -> Array[String]:
	var out: Array[String] = []
	for pid: String in panel_order:
		if panels.has(pid) and String((panels[pid] as Dictionary).get("zone", "")) == zone_id:
			out.append(pid)
	return out


func _detach_from_floating(panel_id: String) -> void:
	if not floating_windows.has(panel_id):
		return
	var win: Window = floating_windows[panel_id]
	floating_windows.erase(panel_id)
	if is_instance_valid(win):
		floating_rects[panel_id] = Rect2i(win.position, win.size)
		if panels.has(panel_id):
			var ctrl: Control = (panels[panel_id] as Dictionary)["control"]
			if is_instance_valid(ctrl) and ctrl.get_parent() != null:
				ctrl.get_parent().remove_child(ctrl)
		if win.get_parent() != null:
			win.get_parent().remove_child(win)
		win.queue_free()


func float_panel(panel_id: String, owner_node: Node, theme_res: Theme = null, initial_rect: Rect2i = Rect2i()) -> Window:
	if not panels.has(panel_id) or owner_node == null:
		return null
	if is_panel_floating(panel_id):
		var existing: Window = floating_windows[panel_id]
		existing.grab_focus()
		return existing
	var rec: Dictionary = panels[panel_id]
	var ctrl: Control = rec["control"]
	if not is_instance_valid(ctrl):
		return null
	var cur_zone := String(rec.get("zone", rec.get("default_zone", ZONE_CENTER_PRIMARY)))
	if cur_zone != ZONE_FLOATING:
		_prior_zones[panel_id] = cur_zone

	var win := Window.new()
	win.title = String(rec["title"]) + " — BZ_MAP_MAG"
	win.unresizable = false
	win.transient = false
	win.min_size = Vector2i(240, 180)
	if theme_res != null:
		win.theme = theme_res

	var sz := initial_rect.size if initial_rect.size.x >= 240 and initial_rect.size.y >= 180 else Vector2i(420, 360)
	if floating_rects.has(panel_id) and initial_rect.size.x < 240:
		var saved_r: Rect2i = floating_rects[panel_id]
		if saved_r.size.x >= 240 and saved_r.size.y >= 180:
			sz = saved_r.size
	win.size = sz
	if initial_rect.size.x >= 240 and initial_rect.size.y >= 180:
		win.position = initial_rect.position
	elif floating_rects.has(panel_id):
		win.position = (floating_rects[panel_id] as Rect2i).position
	else:
		var offset_idx := floating_windows.size()
		win.position = Vector2i(140 + offset_idx * 34, 120 + offset_idx * 28)

	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win.add_child(frame)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	frame.add_child(col)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	col.add_child(bar)
	var lbl := Label.new()
	lbl.text = String(rec["title"]) + " (Undocked)"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(lbl)
	var redock_btn := Button.new()
	redock_btn.text = "Re-Dock"
	redock_btn.tooltip_text = "Return '%s' back into the main workspace dock" % String(rec["title"])
	redock_btn.pressed.connect(func(): redock_panel(panel_id))
	bar.add_child(redock_btn)

	if ctrl.get_parent() != null:
		ctrl.get_parent().remove_child(ctrl)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ctrl.visible = true
	col.add_child(ctrl)

	win.close_requested.connect(func(): redock_panel(panel_id))
	owner_node.add_child(win)
	win.show()
	# A separate HWND receives its own focus notifications. Forward them so the
	# owner can tell "our panel is focused" from "the app went away".
	if owner_node.has_method("_on_child_window_focus_changed"):
		win.focus_entered.connect(owner_node._on_child_window_focus_changed.bind(true))
		win.focus_exited.connect(owner_node._on_child_window_focus_changed.bind(false))

	floating_windows[panel_id] = win
	rec["zone"] = ZONE_FLOATING
	panels[panel_id] = rec
	_reconcile_dynamic_zone_tabs(cur_zone)
	_refresh_zone_host_visibility()
	layout_mutated.emit("Undocked '%s' into floating window." % String(rec["title"]))
	return win


func redock_panel(panel_id: String, target_zone: String = "") -> bool:
	if not panels.has(panel_id):
		return false
	var rec: Dictionary = panels[panel_id]
	var dest := target_zone
	if dest.is_empty() or dest == ZONE_FLOATING or not (dest in VALID_ZONES):
		dest = String(_prior_zones.get(panel_id, String(rec.get("default_zone", ZONE_CENTER_PRIMARY))))
	if dest == ZONE_FLOATING:
		dest = String(rec.get("default_zone", ZONE_CENTER_PRIMARY))
	return move_panel_to_zone(panel_id, dest)


func move_panel_to_zone(panel_id: String, target_zone: String) -> bool:
	if not panels.has(panel_id) or not (target_zone in VALID_ZONES) or target_zone == ZONE_FLOATING:
		return false
	var prev_zone := panel_zone(panel_id)
	if is_panel_floating(panel_id):
		_detach_from_floating(panel_id)
	if panel_id == "viewport2d":
		match target_zone:
			ZONE_RIGHT_BOTTOM:
				var ok_rb := set_2d_placement(PLACEMENT_2D_UNDER_ATTRIBUTES)
				_reconcile_dynamic_zone_tabs(prev_zone)
				return ok_rb
			ZONE_LEFT_BOTTOM:
				var ok_lb := set_2d_placement(PLACEMENT_2D_UNDER_LEFT)
				_reconcile_dynamic_zone_tabs(prev_zone)
				return ok_lb
			ZONE_CENTER_SECONDARY:
				var ok_cs := set_2d_placement(PLACEMENT_2D_CENTER_RIGHT)
				_reconcile_dynamic_zone_tabs(prev_zone)
				return ok_cs
			ZONE_CENTER_PRIMARY:
				var ok_cp := set_2d_placement(PLACEMENT_2D_CENTER_BELOW)
				_reconcile_dynamic_zone_tabs(prev_zone)
				return ok_cp
	var rec: Dictionary = panels[panel_id]
	var ctrl: Control = rec["control"]
	var host: Control = _zone_hosts.get(target_zone, null)
	if target_zone == String(rec.get("default_zone", "")):
		var home: Variant = rec.get("home_parent", null)
		if home is Control and is_instance_valid(home):
			host = home as Control
	if not is_instance_valid(ctrl) or not is_instance_valid(host):
		return false

	# Detach first so we can cleanly reconcile both previous and destination zones.
	if ctrl.get_parent() != null:
		ctrl.get_parent().remove_child(ctrl)
	rec["zone"] = target_zone
	panels[panel_id] = rec

	# Multi-panel tab combining for non-TabContainer split hosts (Left Bottom, Right Bottom, Bottom)
	if target_zone in [ZONE_LEFT_BOTTOM, ZONE_RIGHT_BOTTOM, ZONE_BOTTOM]:
		ctrl.name = String(rec.get("home_name", rec["title"]))
		host.add_child(ctrl)
		ctrl.visible = bool(rec.get("available", true))
		_reconcile_dynamic_zone_tabs(target_zone)
		if ctrl.get_parent() is TabContainer:
			var tc := ctrl.get_parent() as TabContainer
			var idx := tc.get_tab_idx_from_control(ctrl)
			if idx >= 0:
				tc.current_tab = idx
	else:
		if host is TabContainer:
			ctrl.name = String(rec.get("home_name", rec["title"]))
		host.add_child(ctrl)
		ctrl.visible = true
		if host is TabContainer:
			var tc := host as TabContainer
			tc.current_tab = ctrl.get_index()

	if prev_zone != target_zone:
		_reconcile_dynamic_zone_tabs(prev_zone)
	_refresh_zone_host_visibility()
	layout_mutated.emit("Docked '%s' to %s." % [String(rec["title"]), target_zone])
	return true


func reconcile_zone_tabs(zone_id: String) -> void:
	_reconcile_dynamic_zone_tabs(zone_id)


func set_panel_available(panel_id: String, available: bool) -> void:
	if not panels.has(panel_id):
		return
	var rec: Dictionary = panels[panel_id]
	if bool(rec.get("available", true)) == available:
		return
	rec["available"] = available
	panels[panel_id] = rec
	var z := String(rec.get("zone", ""))
	if z in [ZONE_LEFT_BOTTOM, ZONE_RIGHT_BOTTOM, ZONE_BOTTOM]:
		_reconcile_dynamic_zone_tabs(z)


## When 2+ panels share a dynamic zone host (e.g. Right Bottom or Left Bottom),
## combine them cleanly inside a TabContainer; when <= 1 panel remains, keep it
## directly mounted so existing direct-parent invariants hold. Panels marked
## unavailable (a closed on-demand Merge panel, or a 2D view whose center mode
## is not showing it) never occupy a tab; hiding the last member dissolves the
## stack without deleting any child control.
func _reconcile_dynamic_zone_tabs(zone_id: String) -> void:
	if not (zone_id in [ZONE_LEFT_BOTTOM, ZONE_RIGHT_BOTTOM, ZONE_BOTTOM]):
		return
	var host: Control = zone_host(zone_id)
	if host == null:
		return
	var existing_tc: TabContainer = _zone_tab_hosts.get(zone_id, null) as TabContainer
	if existing_tc != null and not is_instance_valid(existing_tc):
		existing_tc = null
		_zone_tab_hosts.erase(zone_id)
	var members: Array[Control] = []
	var member_titles: Array[String] = []
	for pid: String in panels_in_zone(zone_id):
		if not panels.has(pid):
			continue
		var rec: Dictionary = panels[pid]
		var c: Control = rec["control"]
		if not is_instance_valid(c):
			continue
		if not bool(rec.get("available", true)):
			if existing_tc != null and c.get_parent() == existing_tc:
				existing_tc.remove_child(c)
				host.add_child(c)
			c.visible = false
			continue
		members.append(c)
		member_titles.append(String(rec.get("title", c.name)))
	if members.size() >= 2:
		if existing_tc == null:
			existing_tc = TabContainer.new()
			existing_tc.name = "DockTabStack_" + zone_id
			existing_tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			existing_tc.size_flags_vertical = Control.SIZE_EXPAND_FILL
			host.add_child(existing_tc)
			_zone_tab_hosts[zone_id] = existing_tc
		var keep: Array[Node] = []
		for c: Control in members:
			keep.append(c)
		for child in existing_tc.get_children():
			if child is Control and not (child in keep):
				existing_tc.remove_child(child)
				host.add_child(child)
		for i in members.size():
			var c: Control = members[i]
			if c.get_parent() != existing_tc:
				if c.get_parent() != null:
					c.get_parent().remove_child(c)
				existing_tc.add_child(c)
			c.visible = true
			var tab_index := existing_tc.get_tab_idx_from_control(c)
			if tab_index >= 0:
				existing_tc.set_tab_title(tab_index, member_titles[i])
		existing_tc.visible = true
		if existing_tc.current_tab < 0 or existing_tc.current_tab >= existing_tc.get_tab_count():
			existing_tc.current_tab = 0
	else:
		if existing_tc != null:
			for child in existing_tc.get_children().duplicate():
				if child is Control:
					existing_tc.remove_child(child)
					host.add_child(child)
			if existing_tc.get_parent() != null:
				existing_tc.get_parent().remove_child(existing_tc)
			existing_tc.queue_free()
			_zone_tab_hosts.erase(zone_id)
		for c: Control in members:
			if c.get_parent() != host:
				if c.get_parent() != null:
					c.get_parent().remove_child(c)
				host.add_child(c)
			c.visible = true
	_refresh_zone_host_visibility()


func refresh_zone_visibility() -> void:
	_refresh_zone_host_visibility()


func _refresh_zone_host_visibility() -> void:
	for zid: String in [ZONE_LEFT_BOTTOM, ZONE_RIGHT_BOTTOM]:
		var host := zone_host(zid)
		if host != null:
			host.visible = _has_visible_child(host)


func set_2d_placement(mode: String) -> bool:
	if not (mode in VALID_2D_PLACEMENTS):
		return false
	if is_panel_floating("viewport2d"):
		_detach_from_floating("viewport2d")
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
## TopView or SubViewport nodes. Respects floating state when viewport2d is undocked.
func apply_2d_host(top_box: Control, views_split: SplitContainer, right_bottom_host: Control, left_bottom_host: Control, show_2d: bool) -> void:
	if not is_instance_valid(top_box):
		return
	if is_panel_floating("viewport2d"):
		top_box.visible = true
		_refresh_zone_host_visibility()
		return
	if panels.has("viewport2d"):
		var rec: Dictionary = panels["viewport2d"]
		rec["available"] = show_2d
		panels["viewport2d"] = rec
	var target_parent: Control = views_split
	var target_zone := ZONE_CENTER_SECONDARY
	if placement_2d == PLACEMENT_2D_UNDER_ATTRIBUTES and is_instance_valid(right_bottom_host):
		target_parent = right_bottom_host
		target_zone = ZONE_RIGHT_BOTTOM
	elif placement_2d == PLACEMENT_2D_UNDER_LEFT and is_instance_valid(left_bottom_host):
		target_parent = left_bottom_host
		target_zone = ZONE_LEFT_BOTTOM
	var existing_tc: TabContainer = _zone_tab_hosts.get(target_zone, null) as TabContainer
	if existing_tc != null and is_instance_valid(existing_tc):
		target_parent = existing_tc
	if top_box.get_parent() != target_parent:
		if top_box.get_parent() != null:
			top_box.get_parent().remove_child(top_box)
		target_parent.add_child(top_box)
	top_box.visible = show_2d
	if target_zone in [ZONE_RIGHT_BOTTOM, ZONE_LEFT_BOTTOM]:
		_reconcile_dynamic_zone_tabs(target_zone)
	if is_instance_valid(right_bottom_host):
		right_bottom_host.visible = _has_visible_child(right_bottom_host)
	if is_instance_valid(left_bottom_host):
		left_bottom_host.visible = _has_visible_child(left_bottom_host)


static func _has_visible_child(container: Control) -> bool:
	for child in container.get_children():
		if not (child is Control) or not (child as Control).visible:
			continue
		# A zone tab stack that lost its last panel is still a visible control;
		# counting it would keep an otherwise empty dock host on screen.
		if child is TabContainer and (child as TabContainer).get_tab_count() == 0:
			continue
		return true
	return false


func reset_to_default() -> void:
	var open_floats := floating_windows.keys()
	for pid_v in open_floats:
		_detach_from_floating(String(pid_v))
	floating_rects.clear()
	_prior_zones.clear()
	_pending_floats.clear()
	for zid_v in _zone_tab_hosts.keys():
		var tc: TabContainer = _zone_tab_hosts[zid_v] as TabContainer
		if is_instance_valid(tc):
			for ch in tc.get_children():
				tc.remove_child(ch)
			if tc.get_parent() != null:
				tc.get_parent().remove_child(tc)
			tc.queue_free()
	_zone_tab_hosts.clear()
	placement_2d = PLACEMENT_2D_CENTER_RIGHT
	right_vsplit_ratio = 0.62
	left_vsplit_ratio = 0.62
	for pid: String in panel_order:
		if not panels.has(pid):
			continue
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
			if is_instance_valid(ctrl) and is_instance_valid(host):
				if ctrl.get_parent() != host:
					if ctrl.get_parent() != null:
						ctrl.get_parent().remove_child(ctrl)
					host.add_child(ctrl)
				var h_idx := int(rec.get("home_index", -1))
				if h_idx >= 0 and h_idx < host.get_child_count():
					host.move_child(ctrl, h_idx)
	_refresh_zone_host_visibility()
	layout_mutated.emit("Dock tree reset to Default.")


func serialize() -> Dictionary:
	var panel_zones := {}
	for pid: String in panel_order:
		if panels.has(pid):
			panel_zones[pid] = String((panels[pid] as Dictionary).get("zone", ""))
	var f_rects := {}
	for pid: String in floating_rects:
		var r: Rect2i = floating_rects[pid]
		f_rects[pid] = [r.position.x, r.position.y, r.size.x, r.size.y]
	for pid: String in floating_windows:
		var w: Window = floating_windows[pid]
		if is_instance_valid(w):
			f_rects[pid] = [w.position.x, w.position.y, w.size.x, w.size.y]
	return {
		"schema": SCHEMA_VERSION,
		"placement_2d": placement_2d,
		"right_vsplit_ratio": clampf(right_vsplit_ratio, 0.25, 0.85),
		"left_vsplit_ratio": clampf(left_vsplit_ratio, 0.25, 0.85),
		"panel_zones": panel_zones,
		"floating_rects": f_rects,
	}


func deserialize(data: Variant) -> bool:
	if not (data is Dictionary):
		reset_to_default()
		return false
	var d: Dictionary = data
	if ConfigValues.value_int(d.get("schema", 0), -1) != SCHEMA_VERSION:
		reset_to_default()
		return false
	var p2d := ConfigValues.value_string(d.get("placement_2d", PLACEMENT_2D_CENTER_RIGHT), PLACEMENT_2D_CENTER_RIGHT)
	if not (p2d in VALID_2D_PLACEMENTS):
		reset_to_default()
		return false
	var rr := ConfigValues.value_float(d.get("right_vsplit_ratio", 0.62), 0.62)
	var lr := ConfigValues.value_float(d.get("left_vsplit_ratio", 0.62), 0.62)
	if not is_finite(rr) or not is_finite(lr):
		reset_to_default()
		return false
	# A layout load replaces the live arrangement: close any open floating window so a
	# preset can never stack duplicate windows over an already-undocked panel.
	for pid_open in floating_windows.keys():
		_detach_from_floating(String(pid_open))
	_pending_floats.clear()
	placement_2d = p2d
	right_vsplit_ratio = clampf(rr, 0.25, 0.85)
	left_vsplit_ratio = clampf(lr, 0.25, 0.85)
	var frects: Variant = d.get("floating_rects", {})
	floating_rects.clear()
	if frects is Dictionary:
		for pid_v in (frects as Dictionary):
			var arr: Variant = (frects as Dictionary)[pid_v]
			if arr is Array and (arr as Array).size() == 4:
				floating_rects[String(pid_v)] = Rect2i(
					ConfigValues.value_int(arr[0], 0), ConfigValues.value_int(arr[1], 0),
					ConfigValues.value_int(arr[2], 0), ConfigValues.value_int(arr[3], 0))
	var pzones: Variant = d.get("panel_zones", {})
	var floats: Array[String] = []
	if pzones is Dictionary:
		var pz: Dictionary = pzones
		for pid: String in panel_order:
			if not pz.has(pid):
				continue
			var z := ConfigValues.value_string(pz[pid], "")
			if z == ZONE_FLOATING:
				floats.append(pid)
			elif pid != "viewport2d" and z in VALID_ZONES and z != panel_zone(pid):
				move_panel_to_zone(pid, z)
	set_2d_placement(placement_2d)
	# Floating restoration is deliberately deferred: float_panel() needs the owner
	# node, the theme and the live panel controls, which only the editor has.
	_pending_floats = floats
	return true


## Restores the floating panels recorded by the last deserialize(). Safe to call only
## once the panel registry and zone hosts exist (editor `_ready`). Off-screen or corrupt
## rectangles are clamped onto a live screen; the panels keep their document/SubViewport.
func restore_pending_floats(owner_node: Node, theme_res: Theme = null, viewport_size: Vector2 = Vector2.ZERO) -> int:
	if owner_node == null:
		return 0
	var restored := 0
	var ids := _pending_floats.duplicate()
	_pending_floats.clear()
	var screens := visible_screen_rects(viewport_size)
	for pid: String in ids:
		if not panels.has(pid) or is_panel_floating(pid):
			continue
		var rect := clamp_floating_rect(floating_rects.get(pid, Rect2i()), screens)
		var win := float_panel(pid, owner_node, theme_res, rect)
		if win != null:
			restored += 1
	return restored


func pending_float_ids() -> Array[String]:
	return _pending_floats.duplicate()


## Usable desktop rectangles (or the editor viewport when no display server exists).
static func visible_screen_rects(viewport_size: Vector2 = Vector2.ZERO) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if DisplayServer.get_name() != "headless":
		for i in DisplayServer.get_screen_count():
			out.append(DisplayServer.screen_get_usable_rect(i))
	if out.is_empty() and viewport_size.x >= 320.0 and viewport_size.y >= 200.0:
		out.append(Rect2i(Vector2i.ZERO, Vector2i(viewport_size)))
	if out.is_empty():
		out.append(Rect2i(0, 0, 1280, 720))
	return out


## Keeps a saved floating rectangle on a live screen: a disconnected monitor must not
## leave a panel unreachable, and an oversized window is shrunk to the screen.
static func clamp_floating_rect(rect: Rect2i, screens: Array[Rect2i] = []) -> Rect2i:
	var live := screens if not screens.is_empty() else visible_screen_rects()
	var area: Rect2i = live[0]
	var best := -1
	for screen_r: Rect2i in live:
		var overlap := screen_r.intersection(rect)
		var score := overlap.size.x * overlap.size.y
		if score > best:
			best = score
			area = screen_r
	if best < 48 * 48:
		# No usable overlap: park it near the top-left of the primary live screen.
		rect.position = area.position + Vector2i(96, 72)
	var size := rect.size
	size.x = clampi(size.x, 240, maxi(240, area.size.x - 32))
	size.y = clampi(size.y, 180, maxi(180, area.size.y - 32))
	var pos := rect.position
	pos.x = clampi(pos.x, area.position.x - size.x + 96, area.position.x + area.size.x - 96)
	pos.y = clampi(pos.y, area.position.y, area.position.y + area.size.y - 48)
	return Rect2i(pos, size)


func save_workspace(name: String, extra_state: Dictionary = {}) -> bool:
	var clean := name.strip_edges()
	if clean.is_empty() or clean.length() > 48:
		return false
	var payload := serialize()
	payload["extra"] = extra_state.duplicate(true)
	saved_workspaces[clean] = payload
	return true


func load_workspace(name: String, owner_node: Node = null, theme_res: Theme = null, viewport_size: Vector2 = Vector2.ZERO) -> Dictionary:
	var clean := name.strip_edges()
	if not saved_workspaces.has(clean):
		return {}
	var payload: Dictionary = (saved_workspaces[clean] as Dictionary).duplicate(true)
	if not deserialize(payload):
		return {}
	if owner_node != null:
		restore_pending_floats(owner_node, theme_res, viewport_size)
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
	var ws_raw := ConfigValues.cfg_string(cfg, "dock_tree", "workspaces_json", "")
	if not ws_raw.is_empty():
		var ws_parser := JSON.new()
		var parsed_ws: Variant = ws_parser.data if ws_parser.parse(ws_raw) == OK else null
		if parsed_ws is Dictionary:
			for k in (parsed_ws as Dictionary):
				if (parsed_ws as Dictionary)[k] is Dictionary:
					saved_workspaces[String(k)] = ((parsed_ws as Dictionary)[k] as Dictionary).duplicate(true)
	var state_raw := ConfigValues.cfg_string(cfg, "dock_tree", "state_json", "")
	if state_raw.is_empty():
		return true
	var state_parser := JSON.new()
	var parsed: Variant = state_parser.data if state_parser.parse(state_raw) == OK else null
	return deserialize(parsed)


## Invariant verifier: counts live SubViewport instances under `root_node` so docking
## and floating changes are provably free of duplicated 3D renderers.
static func count_subviewports(root_node: Node) -> int:
	var count := 1 if root_node is SubViewport else 0
	for child in root_node.get_children():
		count += count_subviewports(child)
	return count
