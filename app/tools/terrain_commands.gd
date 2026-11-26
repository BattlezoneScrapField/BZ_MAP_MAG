extends VBoxContainer
## Docked Shape Terrain panel (Slope Plane, Mirror Heights, VRV Smooth/Rough/Relief).
## Hosted directly inside the Right Attributes Inspector without modal popups.

const Document := preload("res://core/map_document.gd")
const ChoiceGroup := preload("res://themes/choice_group.gd")
const SliderField := preload("res://themes/slider_field.gd")

signal updated(message: String)
signal preview_state_changed(active: bool)
signal live_changed(on: bool)

var document: Document
var center: Vector2i
var radius_m := 32.0
var operation := ChoiceGroup.new(0)
var direction := ChoiceGroup.new(2, true)
var height := SliderField.new()
var grade_x := SliderField.new()
var grade_z := SliderField.new()
var slope_fields := VBoxContainer.new()
var mirror_fields := VBoxContainer.new()
var vrv_fields := VBoxContainer.new()
var vrv_scope := ChoiceGroup.new(2, true)
var vrv_strength := SliderField.new()
var vrv_grain := SliderField.new()
var vrv_softness := SliderField.new()
var vrv_contrast := SliderField.new()
var vrv_seed := SliderField.new()
var vrv_symmetry := ChoiceGroup.new(4, true)
var vrv_grain_row: HBoxContainer
var vrv_noise_rows: Array[Control] = []
var message := Label.new()
var live_check := CheckBox.new()
var live_timer := Timer.new()
var preview_button := Button.new()
var apply_button := Button.new()
var keep_layer_button := Button.new()
var cancel_button := Button.new()
var _preview_armed := false
var _rebuilding := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)
	for op_name in ["Slope plane", "Mirror heights", "VRV Smooth", "VRV Rough +", "VRV Rough -", "VRV Relief +", "VRV Relief -"]:
		operation.add_item(op_name)
	add_child(operation)
	operation.item_selected.connect(choose_operation)

	slope_fields.add_theme_constant_override("separation", 3)
	add_child(slope_fields)
	add_number(slope_fields, "Anchor H (m)", height, 100000.0, 0.1, -100.0, 400.0, "m")
	add_number(slope_fields, "Grade X (%)", grade_x, 1000.0, 0.1, -100.0, 100.0, "%")
	add_number(slope_fields, "Grade Z (%)", grade_z, 1000.0, 0.1, -100.0, 100.0, "%")

	mirror_fields.add_theme_constant_override("separation", 3)
	add_child(mirror_fields)
	for dir_name in ["Min X → Max X", "Max X → Min X", "Min Z → Max Z", "Max Z → Min Z"]:
		direction.add_item(dir_name)
	mirror_fields.add_child(direction)

	vrv_fields.add_theme_constant_override("separation", 3)
	add_child(vrv_fields)
	for scope_label in ["Around cursor", "Whole map"]:
		vrv_scope.add_item(scope_label)
	vrv_scope.item_selected.connect(func(_idx): mark_dirty())
	vrv_fields.add_child(vrv_scope)
	add_spin_row(vrv_fields, "Strength (%)", vrv_strength, 0.0, 100.0, 1.0, 35.0, "%")
	vrv_grain_row = add_spin_row(vrv_fields, "Grain (m)", vrv_grain, 2.0, 64.0, 2.0, 16.0, "m")
	vrv_noise_rows.append(add_spin_row(vrv_fields, "Softness (%)", vrv_softness, 0.0, 100.0, 1.0, 50.0, "%"))
	vrv_noise_rows.append(add_spin_row(vrv_fields, "Contrast (%)", vrv_contrast, 0.0, 100.0, 1.0, 35.0, "%"))
	vrv_noise_rows.append(add_spin_row(vrv_fields, "Seed", vrv_seed, 1.0, 999999.0, 1.0, 1.0, "", 1.0, 9999.0))
	var sym_row := HBoxContainer.new()
	var sym_lbl := Label.new()
	sym_lbl.text = "Symmetry"
	sym_lbl.custom_minimum_size.x = 84
	sym_row.add_child(sym_lbl)
	for sym_name in ["None", "X", "Z", "XZ"]:
		vrv_symmetry.add_item(sym_name)
	vrv_symmetry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vrv_symmetry.item_selected.connect(func(_idx): mark_dirty())
	sym_row.add_child(vrv_symmetry)
	vrv_fields.add_child(sym_row)
	vrv_noise_rows.append(sym_row)

	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 4)
	actions.add_theme_constant_override("v_separation", 4)
	add_child(actions)
	live_check.text = "Live"
	live_check.tooltip_text = "Recompute Shape Terrain preview live from committed heights on every parameter change; the last valid preview stays visible on invalid input."
	live_check.button_pressed = true
	live_check.toggled.connect(_on_live_toggled)
	actions.add_child(live_check)
	preview_button.text = "Preview"
	preview_button.tooltip_text = "Recompute preview now without committing"
	preview_button.pressed.connect(preview_plane)
	actions.add_child(preview_button)
	apply_button.text = "Apply"
	apply_button.pressed.connect(apply_terrain)
	actions.add_child(apply_button)
	keep_layer_button.text = "Keep as Layer"
	keep_layer_button.tooltip_text = "Store this VRV shape as a non-destructive Shape Layer (toggle, blend, undo, saved in .bzmag and baked on export)"
	keep_layer_button.pressed.connect(keep_as_shape_layer)
	actions.add_child(keep_layer_button)
	cancel_button.text = "Cancel"
	cancel_button.pressed.connect(func(): clear_preview(); message.text = "Preview cleared.")
	actions.add_child(cancel_button)

	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(message)
	live_timer.one_shot = true
	live_timer.wait_time = 0.12
	live_timer.timeout.connect(_on_live_timer_timeout)
	add_child(live_timer)
	choose_operation(0)


func add_number(parent: Control, caption: String, field: SliderField, limit: float, step: float, slider_lo: float, slider_hi: float, unit: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 84
	row.add_child(label)
	field.min_value = -limit
	field.max_value = limit
	field.step = step
	field.set_slider_range(slider_lo, slider_hi)
	if not unit.is_empty():
		field.set_unit_suffix(unit)
	field.set_readout_width(48.0)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.set_field_role(SliderField.Role.PREVIEW_PARAMETER)
	field.value_changed.connect(func(_value): mark_dirty())
	field.gesture_cancelled.connect(func(_restored): mark_dirty())
	row.add_child(field)


func add_spin_row(parent: Control, caption: String, field: SliderField, lo: float, hi: float, step: float, initial: float, unit: String = "", slider_lo: float = NAN, slider_hi: float = NAN) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 84
	row.add_child(label)
	field.min_value = lo
	field.max_value = hi
	field.step = step
	if is_finite(slider_lo) and is_finite(slider_hi):
		field.set_slider_range(slider_lo, slider_hi)
	if not unit.is_empty():
		field.set_unit_suffix(unit)
	field.set_readout_width(48.0)
	field.value = initial
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.set_field_role(SliderField.Role.PREVIEW_PARAMETER)
	field.value_changed.connect(func(_value): mark_dirty())
	field.gesture_cancelled.connect(func(_restored): mark_dirty())
	row.add_child(field)
	return row


func begin(value: Document, anchor: Vector2i, radius: float) -> void:
	live_timer.stop()
	_rebuilding = true
	document = value
	center = anchor
	radius_m = radius
	var terrain := document.package.terrain
	height.step = document.package.granularity
	var current_h := terrain.heights[center.y * terrain.dimensions.x + center.x]
	height.set_slider_range(terrain.min_height - 50.0, terrain.max_height + 100.0)
	height.set_value_no_signal(current_h)
	_rebuilding = false
	choose_operation(operation.selected)


func set_live_state(on: bool) -> void:
	live_check.set_pressed_no_signal(on)


func is_preview_active() -> bool:
	return _preview_armed and document != null and document.has_preview() and document.preview_owner in ["slope", "vrv", "shape"]


func _on_live_toggled(on: bool) -> void:
	if _rebuilding:
		return
	if on:
		live_changed.emit(true)
		if operation.selected != 1:
			_schedule_live()
	else:
		live_timer.stop()
		clear_owned_preview()
		message.text = "Preview unavailable until Live is enabled. Enable Live or press Preview."
		live_changed.emit(false)


func mark_dirty() -> void:
	if _rebuilding or document == null:
		return
	if operation.selected == 1:
		clear_owned_preview()
		return
	if live_check.button_pressed:
		_schedule_live()
	else:
		clear_owned_preview()
		message.text = "Preview unavailable until Live is enabled. Enable Live or press Preview."


func _schedule_live() -> void:
	if document == null or not live_check.button_pressed or operation.selected == 1:
		return
	live_timer.start()


func flush_live_preview() -> bool:
	live_timer.stop()
	return _live_refresh()


func _live_refresh() -> bool:
	if document == null or not live_check.button_pressed or operation.selected == 1:
		return false
	return preview_plane()


func _on_live_timer_timeout() -> void:
	if not is_visible_in_tree():
		return
	_live_refresh()


func choose_operation(index: int) -> void:
	live_timer.stop()
	clear_owned_preview()
	slope_fields.visible = index == 0
	mirror_fields.visible = index == 1
	vrv_fields.visible = index >= 2
	vrv_grain_row.visible = index in [2, 3, 4]
	var show_noise := index in [3, 4]
	for node in vrv_noise_rows:
		node.visible = show_noise
	preview_button.disabled = index == 1
	live_check.disabled = index == 1
	keep_layer_button.visible = index >= 2
	keep_layer_button.disabled = index < 2
	if index == 0:
		message.text = "Plane at terrain cursor (%.0f m brush radius)." % radius_m
	elif index == 1:
		message.text = "Copy one half of the map into the opposite half."
	else:
		message.text = "VRV shape filter on cursor region (%.0f m) or whole map." % radius_m
	if document != null and index != 1 and live_check.button_pressed and not _rebuilding:
		_schedule_live()


func vrv_op_name(index: int) -> String:
	match index:
		2:
			return "smooth"
		3:
			return "rough_plus"
		4:
			return "rough_minus"
		5:
			return "relief_plus"
		6:
			return "relief_minus"
	return ""


func vrv_region() -> Rect2i:
	if vrv_scope.selected == 1 or document == null:
		return Rect2i()
	return document.brush_region(Vector2(center), radius_m)


func vrv_params() -> Dictionary:
	var sym_values := ["none", "x", "z", "xz"]
	var sym_idx := clampi(vrv_symmetry.selected, 0, sym_values.size() - 1)
	return {
		"strength": int(vrv_strength.value),
		"grain_m": int(vrv_grain.value),
		"softness": int(vrv_softness.value),
		"contrast": int(vrv_contrast.value),
		"seed": int(vrv_seed.value),
		"symmetry": sym_values[sym_idx],
	}


func preview_plane() -> bool:
	if document == null or operation.selected == 1:
		return false
	# Keep any foreign preview (Sculpt/Color/Grayscale/Node) intact; only replace our own.
	var had_own := is_preview_active()
	if document.has_preview() and not (document.preview_owner in ["slope", "vrv", "shape"]):
		message.text = "A %s preview is active; cancel or finish it before Shape Terrain." % document.preview_owner
		return false
	if operation.selected == 0:
		# If switching from VRV preview owned by this panel, clear first so owner "slope" is admitted cleanly.
		if document.has_preview() and document.preview_owner == "vrv":
			document.clear_preview()
		if not document.preview_slope_plane(center, radius_m, height.value, Vector2(grade_x.value, grade_z.value) / 100.0):
			message.text = document.error + (" The last valid preview is kept." if had_own and is_preview_active() else "")
			return false
		_preview_armed = true
		preview_state_changed.emit(true)
		message.text = "Live previewing %d height samples. Apply to keep." % document.preview_after.size()
		return true
	var op := vrv_op_name(operation.selected)
	if op.is_empty():
		return false
	if document.has_preview() and document.preview_owner == "slope":
		document.clear_preview()
	if not document.preview_vrv_shape(op, vrv_params(), vrv_region()):
		message.text = document.error + (" The last valid preview is kept." if had_own and is_preview_active() else "")
		return false
	_preview_armed = true
	preview_state_changed.emit(true)
	message.text = "Live previewing %d height samples (%s). Apply to keep." % [document.preview_after.size(), operation.get_item_text(operation.selected)]
	return true


func apply_terrain() -> void:
	if document == null:
		return
	live_timer.stop()
	var count: int
	if operation.selected == 1:
		count = document.mirror_heights(direction.selected)
		if count < 0:
			message.text = document.error
			return
	else:
		if not is_preview_active() and not preview_plane():
			return
		count = document.preview_after.size()
		document.bake_preview()
		_preview_armed = false
		preview_state_changed.emit(false)
	var text := "Shaped %d height samples." % count if count else "The terrain already matches the selected shape."
	message.text = text
	updated.emit(text)


func keep_as_shape_layer() -> int:
	if document == null or operation.selected < 2:
		return -1
	live_timer.stop()
	clear_owned_preview()
	var op := vrv_op_name(operation.selected)
	if op.is_empty():
		return -1
	var uid := document.add_vrv_shape_layer(op, vrv_params(), vrv_region(), operation.get_item_text(operation.selected))
	if uid <= 0:
		message.text = document.error
		return -1
	document.preview_shape_layers()
	var text := "Kept %s as non-destructive Shape Layer #%d (1 undo step)." % [operation.get_item_text(operation.selected), uid]
	message.text = text
	updated.emit(text)
	return uid


func clear_owned_preview() -> void:
	var was_armed := _preview_armed
	_preview_armed = false
	if document != null and document.has_preview() and document.preview_owner in ["slope", "vrv", "shape"]:
		document.clear_preview()
	if was_armed:
		preview_state_changed.emit(false)


func clear_preview() -> void:
	live_timer.stop()
	clear_owned_preview()
