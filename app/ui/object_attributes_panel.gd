extends VBoxContainer
## Docked Right-Inspector Attributes panel for the currently selected BZN object.
## Replaces the old modal Object Label dialog and exposes transform, team,
## label, native capability, and safe actions right beside the viewport.

const Document := preload("res://core/map_document.gd")
const ObjectOrientation := preload("res://core/object_orientation.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const SliderField := preload("res://themes/slider_field.gd")
const CollapsibleSection := preload("res://ui/collapsible_section.gd")

signal updated(message: String)
signal focus_requested(view_index: int)
signal sound_edit_requested(view_index: int)
signal selection_cleared
signal select_team_requested(team_id: int)
signal select_class_requested(odf: String)
signal group_selection_requested(views: Array[int])

var document: Document
var selected_view := -1
var selected_views: Array[int] = []
var name_resolver: Callable = Callable()
var odf_inspector: Callable = Callable()
var _group_centroid := Vector3.ZERO
var _group_centroid_exact := Vector3.ZERO
var header_label := Label.new()
var pos_x := SliderField.new()
var pos_y := SliderField.new()
var pos_z := SliderField.new()
var yaw_deg := SliderField.new()
var pitch_deg := SliderField.new()
var roll_deg := SliderField.new()
var orientation_readonly_label := Label.new()
var grid_snap_check := CheckBox.new()
var rot_m90_btn := Button.new()
var rot_m15_btn := Button.new()
var rot_p15_btn := Button.new()
var rot_p90_btn := Button.new()
var pitch_m15_btn := Button.new()
var pitch_p15_btn := Button.new()
var roll_m15_btn := Button.new()
var roll_p15_btn := Button.new()
var group_pick := OptionButton.new()
var group_name := LineEdit.new()
var group_new_btn := Button.new()
var group_rename_btn := Button.new()
var group_add_btn := Button.new()
var group_remove_btn := Button.new()
var group_select_btn := Button.new()
var group_visible := CheckBox.new()
var group_note := Label.new()
var apply_xform_btn := Button.new()
var focus_btn := Button.new()
var floor_offset := SliderField.new()
var free_y := CheckBox.new()
var floor_btn := Button.new()
var label_field := LineEdit.new()
var apply_label_btn := Button.new()
var dup_btn := Button.new()
var remove_btn := Button.new()
var sound_btn := Button.new()
var select_team_btn := Button.new()
var select_class_btn := Button.new()
var meta_label := Label.new()
var odf_props_label := Label.new()
var status_label := Label.new()
var _rebuilding := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)

	header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_label.text = "No object selected. Click an object in the Scene Tree or viewport (Move Object)."
	add_child(header_label)

	var xform_sec := CollapsibleSection.new("Transform", "obj_transform", false)
	add_child(xform_sec)
	_add_coord_row(xform_sec.body, "X (m)", pos_x, -65536.0, 65536.0, 0.5, "m")
	_add_coord_row(xform_sec.body, "Y (m)", pos_y, -10000.0, 10000.0, 0.1, "m")
	_add_coord_row(xform_sec.body, "Z (m)", pos_z, -65536.0, 65536.0, 0.5, "m")
	_add_coord_row(xform_sec.body, "Yaw (°)", yaw_deg, -180.0, 180.0, 1.0, "°")
	_add_coord_row(xform_sec.body, "Pitch (°)", pitch_deg, -180.0, 180.0, 0.5, "°")
	_add_coord_row(xform_sec.body, "Roll (°)", roll_deg, -180.0, 180.0, 0.5, "°")
	var rot_row := HFlowContainer.new()
	rot_row.add_theme_constant_override("h_separation", 4)
	rot_row.add_theme_constant_override("v_separation", 3)
	xform_sec.add_content(rot_row)
	for spec in [[rot_m90_btn, "-90°", -90.0], [rot_m15_btn, "-15°", -15.0], [rot_p15_btn, "+15°", 15.0], [rot_p90_btn, "+90°", 90.0]]:
		var rbtn: Button = spec[0]
		rbtn.text = String(spec[1])
		rbtn.tooltip_text = "Rotate selected object(s) around Y by %s (1 undo step)" % String(spec[1])
		rbtn.pressed.connect(quick_rotate_selected.bind(float(spec[2])))
		rot_row.add_child(rbtn)
	var tilt_row := HFlowContainer.new()
	tilt_row.add_theme_constant_override("h_separation", 4)
	tilt_row.add_theme_constant_override("v_separation", 3)
	xform_sec.add_content(tilt_row)
	for spec in [[pitch_m15_btn, "Pitch -15°", Vector3.RIGHT, -15.0], [pitch_p15_btn, "Pitch +15°", Vector3.RIGHT, 15.0],
			[roll_m15_btn, "Roll -15°", Vector3.BACK, -15.0], [roll_p15_btn, "Roll +15°", Vector3.BACK, 15.0]]:
		var tbtn: Button = spec[0]
		tbtn.text = String(spec[1])
		tbtn.tooltip_text = "Rotate the selected object about its local %s axis by %+.0f° (1 undo step)" % [
			"X (pitch)" if (spec[2] as Vector3) == Vector3.RIGHT else "Z (roll)", float(spec[3])]
		tbtn.pressed.connect(quick_rotate_local_selected.bind(spec[2], float(spec[3])))
		tilt_row.add_child(tbtn)
	orientation_readonly_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	orientation_readonly_label.text = "Pitch / Yaw / Roll are written to the native 3x3 basis. Scale stays read-only. In-game visual direction is not independently verified."
	xform_sec.add_content(orientation_readonly_label)
	grid_snap_check.text = "Snap X/Z to 2 m Terrain Grid on Apply"
	grid_snap_check.tooltip_text = "Snaps applied X/Z coordinates to exact 2 m native terrain sample increments."
	xform_sec.add_content(grid_snap_check)
	_add_coord_row(xform_sec.body, "Floor +m", floor_offset, -50.0, 50.0, 0.1, "m")
	var floor_row := HFlowContainer.new()
	floor_row.add_theme_constant_override("h_separation", 4)
	floor_row.add_theme_constant_override("v_separation", 3)
	xform_sec.add_content(floor_row)
	floor_btn.text = "Place to Floor"
	floor_btn.tooltip_text = "Snap the selected object(s) onto the terrain surface plus the floor offset, as one undo step."
	floor_btn.pressed.connect(place_to_floor)
	floor_row.add_child(floor_btn)
	free_y.text = "Free Y (airborne)"
	free_y.tooltip_text = "Author Y freely for airborne or bridge objects. Place to Floor refuses instead of snapping them into the ground; no verified per-class airborne flag exists, so the choice stays explicit."
	floor_row.add_child(free_y)
	var xform_btns := HFlowContainer.new()
	xform_btns.add_theme_constant_override("h_separation", 4)
	xform_sec.add_content(xform_btns)
	apply_xform_btn.text = "Apply Transform"
	apply_xform_btn.pressed.connect(apply_transform)
	xform_btns.add_child(apply_xform_btn)
	focus_btn.text = "Focus Camera"
	focus_btn.pressed.connect(func():
		if selected_view >= 0:
			focus_requested.emit(selected_view))
	xform_btns.add_child(focus_btn)

	var id_sec := CollapsibleSection.new("Label & Actions", "obj_identity", false)
	add_child(id_sec)
	var lbl_row := HBoxContainer.new()
	lbl_row.add_theme_constant_override("separation", 4)
	id_sec.add_content(lbl_row)
	var ll := Label.new()
	ll.text = "Label"
	ll.custom_minimum_size.x = 46
	lbl_row.add_child(ll)
	label_field.placeholder_text = "ASCII label (empty clears)"
	label_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label_field.text_submitted.connect(func(_t: String): apply_label())
	lbl_row.add_child(label_field)
	apply_label_btn.text = "Set"
	apply_label_btn.pressed.connect(apply_label)
	lbl_row.add_child(apply_label_btn)

	var act_row := HFlowContainer.new()
	act_row.add_theme_constant_override("h_separation", 4)
	act_row.add_theme_constant_override("v_separation", 3)
	id_sec.add_content(act_row)
	dup_btn.text = "Duplicate"
	dup_btn.pressed.connect(duplicate_selected)
	act_row.add_child(dup_btn)
	remove_btn.text = "Remove"
	remove_btn.pressed.connect(remove_selected)
	act_row.add_child(remove_btn)
	sound_btn.text = "Sound Point…"
	sound_btn.tooltip_text = "Open the sound point editor for this sound object"
	sound_btn.pressed.connect(func():
		if selected_view >= 0:
			sound_edit_requested.emit(selected_view))
	act_row.add_child(sound_btn)
	select_team_btn.text = "Select Team"
	select_team_btn.pressed.connect(func():
		if document != null and document.valid_view_object(selected_view):
			select_team_requested.emit(document.object_team(selected_view)))
	act_row.add_child(select_team_btn)
	select_class_btn.text = "Select Class"
	select_class_btn.pressed.connect(func():
		if document != null and document.valid_view_object(selected_view):
			select_class_requested.emit(document.object_odf(selected_view)))
	act_row.add_child(select_class_btn)

	var group_sec := CollapsibleSection.new("Logical Groups (Editor-only)", "obj_groups", true)
	add_child(group_sec)
	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 4)
	group_sec.add_content(pick_row)
	group_pick.fit_to_longest_item = false
	group_pick.clip_text = true
	group_pick.custom_minimum_size = Vector2(150, 0)
	group_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group_pick.tooltip_text = "Editor-only object group; choosing one lets Add/Remove/Select operate on it."
	group_pick.item_selected.connect(func(_index: int): _on_group_picked())
	pick_row.add_child(group_pick)
	group_new_btn.text = "New"
	group_new_btn.tooltip_text = "Create a logical group with the name below (editor-only)"
	group_new_btn.pressed.connect(create_group)
	pick_row.add_child(group_new_btn)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 4)
	group_sec.add_content(name_row)
	group_name.placeholder_text = "Group name"
	group_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(group_name)
	group_rename_btn.text = "Rename"
	group_rename_btn.tooltip_text = "Rename the selected logical group"
	group_rename_btn.pressed.connect(rename_group)
	name_row.add_child(group_rename_btn)
	var group_actions := HFlowContainer.new()
	group_actions.add_theme_constant_override("h_separation", 4)
	group_actions.add_theme_constant_override("v_separation", 3)
	group_sec.add_content(group_actions)
	group_add_btn.text = "Add Selected"
	group_add_btn.tooltip_text = "Put every selected object into the picked group (one object belongs to at most one group)"
	group_add_btn.pressed.connect(add_selection_to_group)
	group_actions.add_child(group_add_btn)
	group_remove_btn.text = "Remove Selected"
	group_remove_btn.tooltip_text = "Remove every selected object from the picked group (native objects are unchanged)"
	group_remove_btn.pressed.connect(remove_selection_from_group)
	group_actions.add_child(group_remove_btn)
	group_select_btn.text = "Select Members"
	group_select_btn.tooltip_text = "Select all objects of the picked group in both views"
	group_select_btn.pressed.connect(select_group_members)
	group_actions.add_child(group_select_btn)
	group_visible.text = "Editor visible"
	group_visible.tooltip_text = "Hide or show this group's markers in the editor. Native export is unaffected: no BZN parent or group pointer is written."
	group_visible.toggled.connect(_on_group_visible_toggled)
	group_actions.add_child(group_visible)
	group_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	group_note.text = "Editor-only grouping. Native export still writes each object record unchanged; no BZN parent pointers are created."
	group_sec.add_content(group_note)

	var cap_sec := CollapsibleSection.new("Native Metadata & Capabilities", "obj_meta", false)
	add_child(cap_sec)
	meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cap_sec.add_content(meta_label)

	var odf_sec := CollapsibleSection.new("ODF Properties (Read-only)", "obj_odf_props", true)
	add_child(odf_sec)
	odf_props_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	odf_sec.add_content(odf_props_label)

	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status_label)
	refresh(null, -1)


func _set_action_enabled(button: Button, enabled: bool, base_tip: String, reason: String) -> void:
	button.disabled = not enabled
	button.tooltip_text = base_tip if enabled else reason


## Keeps the control's original tooltip and swaps in the reason only while it is
## disabled (or not editable), then restores the description when usable again.
func _set_tip_state(button: BaseButton, enabled: bool, reason: String) -> void:
	if not button.has_meta("base_tooltip"):
		button.set_meta("base_tooltip", button.tooltip_text)
	var base_tip := String(button.get_meta("base_tooltip"))
	button.disabled = not enabled
	button.tooltip_text = base_tip if enabled else reason


func _add_coord_row(parent: Control, caption: String, field: SliderField, lo: float, hi: float, step_val: float, unit: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = caption
	lbl.custom_minimum_size.x = 54
	row.add_child(lbl)
	field.min_value = lo
	field.max_value = hi
	field.step = step_val
	field.set_unit_suffix(unit)
	field.set_readout_width(52.0)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)


func refresh(doc: Document, view_index: int) -> void:
	var views: Array[int] = []
	if view_index >= 0:
		views.append(view_index)
	refresh_selection(doc, views)


func refresh_selection(doc: Document, views: Array[int]) -> void:
	_rebuilding = true
	document = doc
	selected_views.clear()
	if document != null:
		var seen := {}
		for v in views:
			if document.valid_view_object(v) and not seen.has(v):
				seen[v] = true
				selected_views.append(v)
	selected_view = selected_views[selected_views.size() - 1] if not selected_views.is_empty() else -1
	var is_multi := selected_views.size() > 1
	var valid := document != null and selected_view >= 0
	var orientation_problem := ""
	if valid and not is_multi:
		orientation_problem = document.object_orientation_problem(selected_view)
	var orientation_ok := orientation_problem.is_empty()
	var orientation_reason := "Select an object first."
	if valid and not orientation_ok:
		orientation_reason = "Orientation editing unavailable: " + orientation_problem
	var tilt_reason := orientation_reason
	if valid and is_multi:
		tilt_reason = "Select a single object for Pitch/Roll; Quick Rotate still works on a group."
	for ctrl in [pos_x, pos_y, pos_z]:
		(ctrl as SliderField).editable = valid
	yaw_deg.editable = valid and not is_multi and orientation_ok
	pitch_deg.editable = valid and not is_multi and orientation_ok
	roll_deg.editable = valid and not is_multi and orientation_ok
	for rbtn in [rot_m90_btn, rot_m15_btn, rot_p15_btn, rot_p90_btn]:
		_set_tip_state(rbtn, valid and orientation_ok, orientation_reason)
	for tbtn in [pitch_m15_btn, pitch_p15_btn, roll_m15_btn, roll_p15_btn]:
		_set_tip_state(tbtn, valid and not is_multi and orientation_ok, tilt_reason)
	_set_tip_state(grid_snap_check, valid, "Select an object first.")
	_set_action_enabled(apply_xform_btn, valid,
		"Apply the edited X/Y/Z and rotation values as one undo step.",
		"Select an object first.")
	apply_xform_btn.text = "Apply Group Move" if is_multi else "Apply Transform"
	_set_action_enabled(focus_btn, valid,
		"Focus the 3D camera on the selected object.",
		"Select an object first.")
	_set_tip_state(floor_btn, valid, "Select an object first.")
	floor_offset.editable = valid
	_set_tip_state(free_y, valid, "Select an object first.")
	_set_action_enabled(apply_label_btn, valid and not is_multi,
		"Apply the label text to the selected object.",
		"Select a single object first.")
	_set_action_enabled(dup_btn, valid,
		"Duplicate the selected object(s) as one undo step.",
		"Select an object first.")
	_set_action_enabled(remove_btn, valid,
		"Remove the selected object(s); Undo restores them.",
		"Select an object first.")
	_set_action_enabled(select_team_btn, valid,
		"Select all objects on the same team.",
		"Select an object first.")
	_set_action_enabled(select_class_btn, valid,
		"Select all objects of the same ODF class.",
		"Select an object first.")
	label_field.editable = valid and not is_multi
	_set_tip_state(group_new_btn, document != null, "Open a map first.")
	if not valid:
		header_label.text = "No object selected. Pick an object in Scene Tree or viewport (Move Object)."
		orientation_readonly_label.text = "Pitch / Yaw / Roll: no object selected"
		label_field.text = ""
		meta_label.text = ""
		odf_props_label.text = ""
		sound_btn.disabled = true
		sound_btn.visible = false
		status_label.text = ""
		group_pick.clear()
		group_pick.add_item("No group")
		group_pick.set_item_metadata(0, 0)
		var no_doc_or_sel := "Open a map first." if document == null else "Select an object first to inspect its logical group."
		_set_tip_state(group_pick, false, no_doc_or_sel)
		group_name.text = ""
		var group_reason := "Open a map first." if document == null else "Pick or create a logical group first."
		_set_tip_state(group_rename_btn, false, group_reason)
		_set_tip_state(group_add_btn, false, group_reason)
		_set_tip_state(group_remove_btn, false, group_reason)
		_set_tip_state(group_select_btn, false, group_reason)
		_set_tip_state(group_visible, false, group_reason)
		group_visible.set_pressed_no_signal(true)
		_rebuilding = false
		return
	_bind_group_signal()
	_refresh_group_choices()

	var terrain := document.package.terrain
	var lo := Vector2(terrain.origin) * terrain.SPACING
	var hi := lo + Vector2(terrain.dimensions) * terrain.SPACING
	pos_x.set_slider_range(lo.x, hi.x)
	pos_z.set_slider_range(lo.y, hi.y)
	pos_y.set_slider_range(terrain.min_height - 50.0, terrain.max_height + 100.0)

	if is_multi:
		var sum := Vector3.ZERO
		var teams := {}
		var classes := {}
		for v in selected_views:
			sum += document.object_position(v)
			teams[document.object_team(v)] = true
			classes[document.object_odf(v)] = true
		# The slider snaps its displayed value; keep the exact centroid so a
		# group move applies the user's delta, not a snapped approximation.
		_group_centroid_exact = sum / float(selected_views.size())
		pos_x.set_value_no_signal(_group_centroid_exact.x)
		pos_y.set_value_no_signal(_group_centroid_exact.y)
		pos_z.set_value_no_signal(_group_centroid_exact.z)
		# Use the snapped display value as the group's baseline so the slider's
		# displayed delta is exactly the offset applied to every object.
		_group_centroid = Vector3(pos_x.value, pos_y.value, pos_z.value)
		yaw_deg.set_value_no_signal(0.0)
		pitch_deg.set_value_no_signal(0.0)
		roll_deg.set_value_no_signal(0.0)
		orientation_readonly_label.text = "Multi-select: Quick Rotate buttons rotate group around centroid (1 undo). Pitch/Roll/Scale stay read-only for a group."
		label_field.text = ""
		sound_btn.visible = false
		sound_btn.disabled = true
		header_label.text = "Multi-Selection: %d objects (Group Move/Rotate/Dup/Remove)" % selected_views.size()
		meta_label.text = "Selected: %d objects · %d team(s) · %d ODF class(es)\nEdit centroid X/Y/Z and click Apply Group Move, or use Quick Rotate / Place to Floor / Duplicate / Remove." % [
			selected_views.size(), teams.size(), classes.size()]
		odf_props_label.text = "Select a single object to inspect read-only ODF properties."
		status_label.text = ""
		_bind_group_signal()
		_refresh_group_choices()
		_rebuilding = false
		return

	var odf := document.object_odf(selected_view)
	var team := document.object_team(selected_view)
	var xform := document.object_transform(selected_view)
	var lbl := document.object_label(selected_view)
	var euler := ObjectOrientation.editable_euler(xform.basis)
	var sc := ObjectOrientation.editable_scale(xform.basis)
	pos_x.set_value_no_signal(xform.origin.x)
	pos_y.set_value_no_signal(xform.origin.y)
	pos_z.set_value_no_signal(xform.origin.z)
	yaw_deg.set_value_no_signal(rad_to_deg(euler.y))
	pitch_deg.set_value_no_signal(rad_to_deg(euler.x))
	roll_deg.set_value_no_signal(rad_to_deg(euler.z))
	orientation_readonly_label.text = "Pitch %.1f° · Yaw %.1f° · Roll %.1f° · Scale %.2f, %.2f, %.2f (native 3x3 basis; scale read-only; in-game direction unverified)" % [
		rad_to_deg(euler.x), rad_to_deg(euler.y), rad_to_deg(euler.z), sc.x, sc.y, sc.z]
	if not orientation_problem.is_empty():
		orientation_readonly_label.text += " · orientation editing unavailable: " + orientation_problem
	label_field.text = lbl

	var human_name := ""
	if name_resolver.is_valid():
		human_name = String(name_resolver.call(odf)).strip_edges()
	var uid_str := document.object_stable_key(selected_view)
	if not human_name.is_empty():
		header_label.text = "%s (%s)  |  #%d  |  Team %d  |  %s" % [human_name, odf, selected_view, team, uid_str]
	else:
		header_label.text = "Object #%d  |  %s  |  Team %d  |  %s" % [selected_view, odf, team, uid_str]
	var is_snd := Document.is_sound_point_odf(odf)
	sound_btn.visible = is_snd
	sound_btn.disabled = not is_snd

	var stem := odf.get_basename().to_lower()
	var cap_lines: Array[String] = [
		"ODF: %s | Mod Profile: %s | BZN %d | UID: %s" % [odf, document.mod_profile, document.package.bzn_version, uid_str],
	]
	if BznObjects.VERIFIED_NATIVE_CLASSES.has(stem):
		var spec: Dictionary = BznObjects.VERIFIED_NATIVE_CLASSES[stem]
		cap_lines.append("Class: %s (%s)" % [String(spec.get("classLabel", "")), String(spec.get("category", ""))])
		cap_lines.append("Tiers: Binary=%s | Engine=%s | Gameplay=%s" % [
			String(spec.get("binaryMatch", "")), String(spec.get("engineLoad", "")), String(spec.get("gameplayBehavior", ""))])
	else:
		cap_lines.append("Serialization: In-map native record (Move/Rotate/Label/Clone supported)")
	cap_lines.append("Transform fields: X/Y/Z/Yaw/Pitch/Roll writable · Scale read-only (the native writer stores the full 3x3 basis; in-game direction unverified)")
	meta_label.text = "\n".join(cap_lines)

	var odf_lines: Array[String] = []
	if odf_inspector.is_valid():
		var props: Dictionary = odf_inspector.call(odf)
		if bool(props.get("found", false)):
			for key_spec in [
				["humanName", "Game Name"],
				["unitName", "unitName"],
				["classLabel", "classLabel"],
				["geometryName", "geometryName"],
				["scrapCost", "scrapCost"],
				["maxHealth", "maxHealth"],
				["maxAmmo", "maxAmmo"],
				["assetPath", "Source"],
			]:
				var raw_v: Variant = props.get(String(key_spec[0]), null)
				if raw_v == null:
					continue
				var val := str(raw_v).strip_edges()
				if not val.is_empty():
					odf_lines.append("%s: %s" % [String(key_spec[1]), val])
		else:
			odf_lines.append("ODF '%s' not indexed in current content roots (open Assets or set game path in Settings)." % odf)
	else:
		odf_lines.append("ODF inspection unavailable.")
	odf_props_label.text = "\n".join(odf_lines)
	status_label.text = ""
	_rebuilding = false


var _bound_document: Document


func _bind_group_signal() -> void:
	if document == _bound_document:
		return
	if _bound_document != null and _bound_document.object_groups_changed.is_connected(_on_groups_changed):
		_bound_document.object_groups_changed.disconnect(_on_groups_changed)
	_bound_document = document
	if document != null and not document.object_groups_changed.is_connected(_on_groups_changed):
		document.object_groups_changed.connect(_on_groups_changed)


func _on_groups_changed() -> void:
	if not _rebuilding:
		_refresh_group_choices()


func selected_group_uid() -> int:
	if group_pick == null or group_pick.selected < 0 or group_pick.selected >= group_pick.item_count:
		return 0
	return int(group_pick.get_item_metadata(group_pick.selected))


func _refresh_group_choices() -> void:
	if group_pick == null:
		return
	var prior := selected_group_uid()
	group_pick.clear()
	group_pick.add_item("No group")
	group_pick.set_item_metadata(0, 0)
	if document != null:
		for record: Dictionary in document.object_groups:
			var uid := int(record.get("uid", 0))
			var members: Array = record.get("members", [])
			group_pick.add_item("%s (%d)" % [String(record.get("name", "Group")), members.size()])
			group_pick.set_item_metadata(group_pick.item_count - 1, uid)
	var pick := prior
	if pick != 0 and (document == null or document.object_group_index(pick) < 0):
		pick = 0
	if pick == 0 and document != null and selected_view >= 0:
		pick = document.object_group_uid_for(selected_view)
	var row := 0
	for i in group_pick.item_count:
		if int(group_pick.get_item_metadata(i)) == pick:
			row = i
	group_pick.select(row)
	_set_tip_state(group_pick, document != null, "Open a map first.")
	_set_tip_state(group_new_btn, document != null, "Open a map first.")
	_on_group_picked()


func _on_group_picked() -> void:
	var uid := selected_group_uid()
	var record: Dictionary = document.object_group_by_uid(uid) if document != null and uid != 0 else {}
	var has_group := not record.is_empty()
	group_name.text = String(record.get("name", ""))
	group_visible.set_pressed_no_signal(bool(record.get("editor_visible", true)))
	var no_group := "Pick or create a logical group first."
	_set_tip_state(group_rename_btn, has_group, no_group)
	var selection_reason := no_group if not has_group else "Select one or more objects first."
	_set_tip_state(group_add_btn, has_group and not selected_views.is_empty(), selection_reason)
	_set_tip_state(group_remove_btn, has_group and not selected_views.is_empty(), selection_reason)
	_set_tip_state(group_select_btn, has_group, no_group)
	_set_tip_state(group_visible, has_group, no_group)


func create_group() -> void:
	if _rebuilding or document == null:
		return
	var uid := document.add_object_group(group_name.text)
	if uid < 0:
		status_label.text = "[ERR] " + document.error
		return
	for i in group_pick.item_count:
		if int(group_pick.get_item_metadata(i)) == uid:
			group_pick.select(i)
	_on_group_picked()
	status_label.text = "[OK] Created logical group #%d (editor-only)." % uid


func rename_group() -> void:
	if _rebuilding or document == null:
		return
	var uid := selected_group_uid()
	if uid == 0:
		return
	if not document.rename_object_group(uid, group_name.text):
		status_label.text = "[ERR] " + document.error
		return
	_refresh_group_choices()
	status_label.text = "[OK] Renamed logical group #%d (editor-only)." % uid


func add_selection_to_group() -> void:
	if _rebuilding or document == null:
		return
	var uid := selected_group_uid()
	if uid == 0 or selected_views.is_empty():
		return
	if not document.set_objects_in_group(uid, selected_views):
		status_label.text = "[ERR] " + document.error
		return
	_refresh_group_choices()
	status_label.text = "[OK] Added %d object(s) to the logical group (editor-only)." % selected_views.size()


func remove_selection_from_group() -> void:
	if _rebuilding or document == null:
		return
	var uid := selected_group_uid()
	if uid == 0 or selected_views.is_empty():
		return
	if not document.remove_objects_from_group(uid, selected_views):
		status_label.text = "[ERR] " + document.error
		return
	_refresh_group_choices()
	status_label.text = "[OK] Removed %d object(s) from the logical group." % selected_views.size()


func select_group_members() -> void:
	var uid := selected_group_uid()
	if document == null or uid == 0:
		return
	var views: Array[int] = document.object_group_members(uid)
	if views.is_empty():
		status_label.text = "The group has no resolvable objects."
		return
	group_selection_requested.emit(views)


func _on_group_visible_toggled(on: bool) -> void:
	if _rebuilding or document == null:
		return
	var uid := selected_group_uid()
	if uid == 0:
		return
	if not document.set_object_group_visible(uid, on):
		status_label.text = "[ERR] " + document.error
		return
	status_label.text = "[OK] Group markers %s (editor-only; native export unchanged)." % ("shown" if on else "hidden")


func quick_rotate_selected(delta_deg: float) -> void:
	if _rebuilding or document == null or selected_views.is_empty():
		return
	var radians := deg_to_rad(delta_deg)
	if selected_views.size() > 1:
		var sum := Vector3.ZERO
		for v in selected_views:
			sum += document.object_position(v)
		var pivot := sum / float(selected_views.size())
		if not document.rotate_objects_batch(selected_views, pivot, radians):
			status_label.text = "[ERR] " + document.error
			return
		refresh_selection(document, selected_views)
		status_label.text = "[OK] Rotated %d objects by %+.0f° (1 undo step)." % [selected_views.size(), delta_deg]
		updated.emit("Rotated %d selected objects by %+.0f° (1 undo step)." % [selected_views.size(), delta_deg])
		return
	if not document.valid_view_object(selected_view):
		return
	if not document.rotate_object(selected_view, radians):
		status_label.text = "[ERR] " + document.error
		return
	refresh(document, selected_view)
	status_label.text = "[OK] Rotated object #%d by %+.0f°." % [selected_view, delta_deg]
	updated.emit("Rotated object #%d (%s) by %+.0f°." % [selected_view, document.object_odf(selected_view), delta_deg])


## Rotates one selected object about its own X (pitch) or Z (roll) axis. Kept to
## a single object: a group tilt would need an explicit pivot contract.
func quick_rotate_local_selected(axis: Vector3, delta_deg: float) -> void:
	if _rebuilding or document == null or selected_views.size() != 1:
		return
	if not document.valid_view_object(selected_view):
		return
	if not document.rotate_object_local(selected_view, axis, deg_to_rad(delta_deg)):
		status_label.text = "[ERR] " + document.error
		return
	refresh(document, selected_view)
	var label := "pitch" if axis == Vector3.RIGHT else "roll"
	status_label.text = "[OK] Rotated object #%d %s by %+.1f°." % [selected_view, label, delta_deg]
	updated.emit("Rotated object #%d (%s) about its local %s axis by %+.1f°." % [selected_view, document.object_odf(selected_view), label, delta_deg])


func apply_transform() -> void:
	if _rebuilding or document == null or selected_view < 0:
		return
	var target_pos := Vector3(pos_x.value, pos_y.value, pos_z.value)
	if grid_snap_check.button_pressed:
		var spacing := document.package.terrain.SPACING if document.package != null and document.package.terrain != null else 2.0
		target_pos.x = snappedf(target_pos.x, spacing)
		target_pos.z = snappedf(target_pos.z, spacing)
	if selected_views.size() > 1:
		var delta := target_pos - _group_centroid
		if delta.length() <= 0.001:
			status_label.text = "Group position unchanged."
			return
		if not document.move_objects_batch(selected_views, delta):
			status_label.text = "[ERR] " + document.error
			return
		refresh_selection(document, selected_views)
		status_label.text = "[OK] Moved %d objects (1 undo step)." % selected_views.size()
		updated.emit("Moved %d selected objects by (%.1f, %.1f, %.1f) (1 undo step)." % [selected_views.size(), delta.x, delta.y, delta.z])
		return
	if not document.valid_view_object(selected_view):
		return
	var cur := document.object_transform(selected_view)
	var cur_euler := ObjectOrientation.editable_euler(cur.basis)
	var target_basis := cur.basis
	var d_pitch := pitch_deg.value - rad_to_deg(cur_euler.x)
	var d_yaw := yaw_deg.value - rad_to_deg(cur_euler.y)
	var d_roll := roll_deg.value - rad_to_deg(cur_euler.z)
	if absf(d_pitch) > 0.05 or absf(d_yaw) > 0.05 or absf(d_roll) > 0.05:
		var composed := ObjectOrientation.compose_absolute(cur.basis, pitch_deg.value, yaw_deg.value, roll_deg.value)
		if not bool(composed.get("ok", false)):
			# Refuse before any mutation: a failed orientation must not leave an
			# unintended partial position change behind.
			status_label.text = "[ERR] " + String(composed.get("error", "The object basis cannot be reoriented safely."))
			return
		target_basis = composed["basis"]
	var after := Transform3D(target_basis, target_pos)
	if cur.is_equal_approx(after):
		status_label.text = "Transform unchanged."
		return
	# Position and orientation share one history entry, so Apply is one logical
	# undo step and a refused orientation cannot leave a moved object behind.
	if not document.set_object_transforms_batch([selected_view], [after]):
		status_label.text = "[ERR] " + document.error
		return
	refresh(document, selected_view)
	status_label.text = "[OK] Updated object #%d transform (1 undo step)." % selected_view
	updated.emit("Updated object #%d (%s) transform (1 undo step)." % [selected_view, document.object_odf(selected_view)])


## Snaps each selected object onto the terrain surface (bilinear at its XZ) plus the
## explicit floor offset. Free Y refuses instead of silently burying an airborne or
## bridge object; the whole selection commits as one history entry.
func place_to_floor() -> void:
	if _rebuilding or document == null or selected_views.is_empty():
		return
	if free_y.button_pressed:
		status_label.text = "Free Y is on: disable it to snap the selection to the floor."
		return
	var transforms: Array[Transform3D] = []
	var changed := false
	for v in selected_views:
		var xform := document.object_transform(v)
		var floor_y := terrain_height_at(xform.origin.x, xform.origin.z)
		var snapped := Transform3D(xform.basis, Vector3(xform.origin.x, floor_y + floor_offset.value, xform.origin.z))
		transforms.append(snapped)
		if snapped != xform:
			changed = true
	if not changed:
		status_label.text = "Selection is already on the floor (offset %.1f m)." % floor_offset.value
		return
	if not document.set_object_transforms_batch(selected_views, transforms):
		status_label.text = "[ERR] " + document.error
		return
	refresh_selection(document, selected_views)
	status_label.text = "[OK] Placed %d object(s) on the floor (1 undo step)." % selected_views.size()
	updated.emit("Placed %d object(s) on the terrain floor (1 undo step)." % selected_views.size())


## Bilinear terrain height in world meters at a world XZ position, using the same
## composed heights the viewport renders.
func terrain_height_at(world_x: float, world_z: float) -> float:
	var terrain := document.package.terrain
	var sample := Vector2(world_x, world_z) / terrain.SPACING - Vector2(terrain.origin)
	var lo := Vector2i(int(floorf(sample.x)), int(floorf(sample.y)))
	lo = lo.clamp(Vector2i.ZERO, terrain.dimensions - Vector2i.ONE)
	var hi := (lo + Vector2i.ONE).min(terrain.dimensions - Vector2i.ONE)
	var tx := clampf(sample.x - float(lo.x), 0.0, 1.0)
	var tz := clampf(sample.y - float(lo.y), 0.0, 1.0)
	var row := terrain.dimensions.x
	var h00 := terrain.heights[lo.y * row + lo.x]
	var h10 := terrain.heights[lo.y * row + hi.x]
	var h01 := terrain.heights[hi.y * row + lo.x]
	var h11 := terrain.heights[hi.y * row + hi.x]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func apply_label() -> void:
	if _rebuilding or document == null or not document.valid_view_object(selected_view):
		return
	var next_label := label_field.text.strip_edges()
	if not document.set_object_label(selected_view, next_label):
		status_label.text = "[ERR] " + document.error
		return
	status_label.text = "[OK] Updated label."
	updated.emit("Updated object #%d label: %s" % [selected_view, next_label if not next_label.is_empty() else "(cleared)"])


func duplicate_selected() -> void:
	if document == null or selected_views.is_empty():
		return
	if selected_views.size() > 1:
		var created: Array[int] = []
		for v in selected_views:
			if not document.valid_view_object(v):
				continue
			var origin := document.object_position(v)
			var dup := document.duplicate_object(v, origin + Vector3(4.0, 0.0, 4.0))
			if dup >= 0:
				created.append(dup)
		if created.is_empty():
			status_label.text = "[ERR] " + document.error
			return
		group_selection_requested.emit(created)
		status_label.text = "[OK] Duplicated %d object(s)." % created.size()
		updated.emit("Duplicated %d selected object(s)." % created.size())
		return
	if not document.valid_view_object(selected_view):
		return
	var origin := document.object_position(selected_view)
	var dup := document.duplicate_object(selected_view, origin + Vector3(4.0, 0.0, 4.0))
	if dup < 0:
		status_label.text = "[ERR] " + document.error
		return
	refresh(document, dup)
	updated.emit("Duplicated object as #%d (%s)." % [dup, document.object_odf(dup)])


func remove_selected() -> void:
	if document == null or selected_views.is_empty():
		return
	if selected_views.size() > 1:
		var ordered := selected_views.duplicate()
		ordered.sort()
		ordered.reverse()
		var removed := 0
		for v in ordered:
			if document.valid_view_object(v) and document.remove_object(v):
				removed += 1
		if removed == 0:
			status_label.text = "[ERR] " + document.error
			return
		refresh(document, -1)
		selection_cleared.emit()
		updated.emit("Removed %d object(s). Undo restores them." % removed)
		return
	if not document.valid_view_object(selected_view):
		return
	var removed_odf := document.object_odf(selected_view)
	if not document.remove_object(selected_view):
		status_label.text = "[ERR] " + document.error
		return
	refresh(document, -1)
	selection_cleared.emit()
	updated.emit("Removed %s. Undo restores it." % removed_odf)
