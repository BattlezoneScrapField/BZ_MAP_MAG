extends VBoxContainer
## Reusable docked Slope Studio panel (Cinema 4D / Photoshop Attributes style).
## Hosted directly inside the Right Attributes Inspector with zero modal popup,
## keeping 3D/2D viewports unobstructed for live sculpting preview.

const Document := preload("res://core/map_document.gd")
const Shapes := preload("res://core/slope_shapes.gd")
const ChoiceGroup := preload("res://themes/choice_group.gd")
const SliderField := preload("res://themes/slider_field.gd")
const CollapsibleSection := preload("res://ui/collapsible_section.gd")

signal updated(message: String)
signal preview_state_changed(active: bool)
signal canceled
signal live_changed(on: bool)

var document: Document
var anchor := Vector2.INF
var from_x := SliderField.new()
var from_z := SliderField.new()
var from_height := SliderField.new()
var to_x := SliderField.new()
var to_z := SliderField.new()
var mode_choice := ChoiceGroup.new(2, true)
var target_height := SliderField.new()
var angle := SliderField.new()
var width := SliderField.new()
var falloff := SliderField.new()
var profile := ChoiceGroup.new(0)
var amplitude := SliderField.new()
var terrace_levels := SliderField.new()
var mask_min := LineEdit.new()
var mask_max := LineEdit.new()
var slope_mask := LineEdit.new()
var batch_mode := ChoiceGroup.new(3, true)
var batch_count := SliderField.new()
var batch_spacing := SliderField.new()
var mirror_x := CheckBox.new()
var mirror_z := CheckBox.new()
var message := Label.new()
var preview_button := Button.new()
var apply_button := Button.new()
var cancel_button := Button.new()
# Live is the single obvious preview lifecycle: every parameter change recomputes
# from committed heights through one bounded debounce, and an invalid edit keeps the
# last valid preview instead of clearing it.
var live_check := CheckBox.new()
var live_timer := Timer.new()
# Non-destructive Shape Layer stack. Add as Layer stores the current parameters; the
# list below edits that stack (enable/opacity/order/duplicate/delete) and Bake layers
# commits the composed result as one Undo.
var add_layer_button := Button.new()
var bake_layers_button := Button.new()
var shape_up_button := Button.new()
var shape_down_button := Button.new()
var shape_dup_button := Button.new()
var shape_update_button := Button.new()
var shape_del_button := Button.new()
var shape_list := VBoxContainer.new()
var shape_name_field := LineEdit.new()
var shape_rename_button := Button.new()
var shape_solo_banner := Label.new()
var shape_exit_solo_button := Button.new()
var shape_group_pick := OptionButton.new()
var shape_group_name := LineEdit.new()
var shape_group_new_button := Button.new()
var shape_group_rename_button := Button.new()
var shape_group_assign_button := Button.new()
var history_filter_selected := CheckBox.new()
var history_list := VBoxContainer.new()
var history_note := Label.new()
var selected_shape_uid := 0
var _bound_shape_document: Document

var _target_height_row: Control
var _angle_row: Control
var _amplitude_row: Control
var _terrace_row: Control
var _batch_count_row: Control
var _batch_spacing_row: Control
var _preview_armed := false
var _initialized := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)

	# 1. Main Geometry Section
	var geo_sec := CollapsibleSection.new("Main Geometry", "slope_geo", false)
	add_child(geo_sec)
	add_pair(geo_sec.body, "Start X (m)", from_x, 20000.0, NAN, NAN, "m")
	add_pair(geo_sec.body, "Start Z (m)", from_z, 20000.0, NAN, NAN, "m")
	add_pair(geo_sec.body, "Start H (m)", from_height, 100000.0, -100.0, 400.0, "m")
	add_pair(geo_sec.body, "End X (m)", to_x, 20000.0, NAN, NAN, "m")
	add_pair(geo_sec.body, "End Z (m)", to_z, 20000.0, NAN, NAN, "m")

	# 2. Shape Profile Section
	var shape_sec := CollapsibleSection.new("Shape Profile", "slope_shape", false)
	add_child(shape_sec)
	for name in ["Target elevation", "Exact angle"]:
		mode_choice.add_item(name)
	shape_sec.add_content(mode_choice)
	for name in Shapes.PROFILES:
		profile.add_item(name)
	shape_sec.add_content(profile)
	add_pair(shape_sec.body, "Width (m)", width, 2048.0, 2.0, 512.0, "m")
	width.min_value = Shapes.SPACING
	add_pair(shape_sec.body, "Falloff (m)", falloff, 1024.0, 0.0, 256.0, "m")
	falloff.min_value = 0.0
	_target_height_row = add_pair(shape_sec.body, "Target H (m)", target_height, 100000.0, -100.0, 400.0, "m")
	_angle_row = add_pair(shape_sec.body, "Angle (°)", angle, 90.0, NAN, NAN, "°")
	# Snap grid must start on minimum (AGENTS.md gotcha): with step 0.5 from -90,
	# integer-half angles like 15.0 stay exactly representable.
	angle.min_value = -90.0
	angle.max_value = 90.0
	angle.step = 0.5
	_amplitude_row = add_pair(shape_sec.body, "Amplitude (m)", amplitude, 100000.0, 0.0, 200.0, "m")
	amplitude.min_value = 0.0
	_terrace_row = add_pair(shape_sec.body, "Terrace levels", terrace_levels, 64.0, 1.0, 32.0)

	# 3. Masks Section (collapsible, compact)
	var mask_sec := CollapsibleSection.new("Masks (blank = off)", "slope_masks", true)
	add_child(mask_sec)
	var masks_row := HBoxContainer.new()
	masks_row.add_theme_constant_override("separation", 4)
	mask_sec.add_content(masks_row)
	add_compact_mask(masks_row, "Min", mask_min)
	add_compact_mask(masks_row, "Max", mask_max)
	add_compact_mask(masks_row, "Slope%", slope_mask)

	# 4. Batch & Symmetry Section (collapsible)
	var batch_sec := CollapsibleSection.new("Batch & Symmetry", "slope_batch", true)
	add_child(batch_sec)
	for name in ["Single", "Linear", "Radial"]:
		batch_mode.add_item(name)
	batch_sec.add_content(batch_mode)
	_batch_count_row = add_pair(batch_sec.body, "Count", batch_count, 16.0, 1.0, 16.0)
	batch_count.min_value = 1.0
	_batch_spacing_row = add_pair(batch_sec.body, "Spacing (m)", batch_spacing, 2048.0, 2.0, 512.0, "m")
	batch_spacing.min_value = Shapes.SPACING
	var sym_row := HBoxContainer.new()
	mirror_x.text = "Mirror X"
	sym_row.add_child(mirror_x)
	mirror_z.text = "Mirror Z"
	sym_row.add_child(mirror_z)
	batch_sec.add_content(sym_row)

	# Actions bar (always visible at bottom of Attributes)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 4)
	actions.add_theme_constant_override("v_separation", 4)
	add_child(actions)
	live_check.text = "Live"
	live_check.tooltip_text = "Recompute the preview from committed heights whenever a shape parameter changes; the last valid preview stays visible on invalid input."
	live_check.button_pressed = true
	live_check.toggled.connect(_on_live_toggled)
	actions.add_child(live_check)
	preview_button.text = "Preview"
	preview_button.tooltip_text = "Preview terrain shape in 3D and 2D without committing"
	preview_button.pressed.connect(preview_shape)
	actions.add_child(preview_button)
	apply_button.text = "Apply"
	apply_button.tooltip_text = "Commit previewed shape to terrain as one undo step"
	apply_button.pressed.connect(apply_shape)
	actions.add_child(apply_button)
	cancel_button.text = "Cancel"
	cancel_button.tooltip_text = "Clear live preview and restore committed heights"
	cancel_button.pressed.connect(cancel_shape)
	actions.add_child(cancel_button)
	add_layer_button.text = "Add as Layer"
	add_layer_button.tooltip_text = "Store the current shape as a non-destructive layer instead of baking it into the terrain"
	add_layer_button.pressed.connect(add_shape_layer_from_params)
	actions.add_child(add_layer_button)

	var shape_layers_sec := CollapsibleSection.new("Shape Layers (non-destructive)", "slope_layers", true)
	add_child(shape_layers_sec)
	shape_list.add_theme_constant_override("separation", 2)
	shape_layers_sec.add_content(shape_list)
	var shape_actions := HFlowContainer.new()
	shape_actions.add_theme_constant_override("h_separation", 4)
	shape_actions.add_theme_constant_override("v_separation", 3)
	shape_layers_sec.add_content(shape_actions)
	shape_up_button.text = "Up"
	shape_up_button.tooltip_text = "Move the selected layer earlier in the shape stack"
	shape_up_button.pressed.connect(func(): _move_selected_shape(-1))
	shape_actions.add_child(shape_up_button)
	shape_down_button.text = "Down"
	shape_down_button.pressed.connect(func(): _move_selected_shape(1))
	shape_actions.add_child(shape_down_button)
	shape_dup_button.text = "Duplicate"
	shape_dup_button.pressed.connect(duplicate_selected_shape)
	shape_actions.add_child(shape_dup_button)
	shape_update_button.text = "Update Selected"
	shape_update_button.tooltip_text = "Replace the selected layer's parameters with the current Slope Studio values (one Undo)"
	shape_update_button.pressed.connect(update_selected_shape_params)
	shape_actions.add_child(shape_update_button)
	shape_del_button.text = "Delete"
	shape_del_button.pressed.connect(delete_selected_shape)
	shape_actions.add_child(shape_del_button)
	bake_layers_button.text = "Bake Layers"
	bake_layers_button.tooltip_text = "Bake the composed shape layers into height edits as one Undo and remove the consumed layer records"
	bake_layers_button.pressed.connect(bake_shape_layers_now)
	shape_actions.add_child(bake_layers_button)
	var rename_row := HBoxContainer.new()
	shape_layers_sec.add_content(rename_row)
	shape_name_field.placeholder_text = "Selected layer name"
	shape_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rename_row.add_child(shape_name_field)
	shape_rename_button.text = "Rename"
	shape_rename_button.pressed.connect(rename_selected_shape)
	rename_row.add_child(shape_rename_button)
	var shape_note := Label.new()
	shape_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shape_solo_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shape_solo_banner.text = "SOLO PREVIEW: only one layer is visible. Export still includes every enabled layer. Exit Solo before Bake."
	shape_solo_banner.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25))
	shape_solo_banner.visible = false
	shape_layers_sec.add_content(shape_solo_banner)
	shape_exit_solo_button.text = "Exit Solo"
	shape_exit_solo_button.pressed.connect(func(): _set_shape_solo(0))
	shape_exit_solo_button.visible = false
	shape_layers_sec.add_content(shape_exit_solo_button)
	var group_row := HBoxContainer.new()
	shape_layers_sec.add_content(group_row)
	shape_group_pick.fit_to_longest_item = false
	shape_group_pick.clip_text = true
	shape_group_pick.custom_minimum_size = Vector2(140, 0)
	shape_group_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shape_group_pick.tooltip_text = "Editor-only group for terrain authoring layers; it never changes native export."
	group_row.add_child(shape_group_pick)
	shape_group_new_button.text = "New Group"
	shape_group_new_button.pressed.connect(create_shape_group)
	group_row.add_child(shape_group_new_button)
	var group_name_row := HBoxContainer.new()
	shape_layers_sec.add_content(group_name_row)
	shape_group_name.placeholder_text = "Group name"
	shape_group_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group_name_row.add_child(shape_group_name)
	shape_group_rename_button.text = "Rename Group"
	shape_group_rename_button.pressed.connect(rename_shape_group)
	group_name_row.add_child(shape_group_rename_button)
	shape_group_assign_button.text = "Assign Selected to Group"
	shape_group_assign_button.pressed.connect(assign_selected_to_shape_group)
	shape_layers_sec.add_content(shape_group_assign_button)
	shape_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shape_note.text = "Layers compose as deltas over the committed terrain (Live preview). Bake or native export stages the composed heights; base TER bytes stay untouched. Solo is preview-only."
	shape_layers_sec.add_content(shape_note)

	var history_sec := CollapsibleSection.new("Layer History (read-only)", "slope_history", true)
	add_child(history_sec)
	history_filter_selected.text = "Selected layer only"
	history_filter_selected.button_pressed = true
	history_filter_selected.toggled.connect(func(_on: bool): _refresh_shape_history())
	history_sec.add_content(history_filter_selected)
	history_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	history_note.text = "Session-only index of the global journal. It filters display only and never reverts or rewrites history."
	history_sec.add_content(history_note)
	history_list.add_theme_constant_override("separation", 2)
	history_sec.add_content(history_list)

	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(message)
	live_timer.one_shot = true
	live_timer.wait_time = 0.12
	live_timer.timeout.connect(_live_refresh)
	add_child(live_timer)
	canceled.connect(clear_preview)

	profile.item_selected.connect(func(_index): mark_dirty())
	mode_choice.item_selected.connect(func(_index): mark_dirty())
	batch_mode.item_selected.connect(func(_index): mark_dirty())
	for field in [from_x, from_z, from_height, to_x, to_z, target_height, angle, width, falloff, amplitude, terrace_levels, batch_count, batch_spacing]:
		field.set_field_role(SliderField.Role.PREVIEW_PARAMETER)
		field.value_changed.connect(func(_value): _on_preview_field_changed())
		field.gesture_cancelled.connect(func(_restored): _on_preview_field_cancelled())
	for field in [mask_min, mask_max, slope_mask]:
		field.text_changed.connect(func(_text): mark_dirty())
	mirror_x.toggled.connect(func(_value): mark_dirty())
	mirror_z.toggled.connect(func(_value): mark_dirty())
	_sync_visible_rows()


func _on_preview_field_changed() -> void:
	if document == null:
		return
	if live_check.button_pressed:
		_schedule_live()
	else:
		mark_dirty()


func _on_preview_field_cancelled() -> void:
	if document == null:
		return
	if live_check.button_pressed:
		_schedule_live()
	else:
		mark_dirty()


func _sync_visible_rows() -> void:
	var is_angle := (mode_choice.selected == 1)
	if _target_height_row != null:
		_target_height_row.visible = not is_angle
	if _angle_row != null:
		_angle_row.visible = is_angle
	var prof_name := profile.get_item_text(maxi(profile.selected, 0)).to_lower()
	if _terrace_row != null:
		_terrace_row.visible = (prof_name == "terrace")
	if _amplitude_row != null:
		_amplitude_row.visible = not (prof_name in ["flat", "smooth", "terrace"])
	var is_batch := (batch_mode.selected > 0)
	if _batch_count_row != null:
		_batch_count_row.visible = is_batch
	if _batch_spacing_row != null:
		_batch_spacing_row.visible = is_batch


func add_pair(parent: Control, caption: String, field: SliderField, limit: float, slider_lo: float = NAN, slider_hi: float = NAN, unit: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 84
	row.add_child(label)
	field.min_value = -limit
	field.max_value = limit
	field.step = 1.0
	if is_finite(slider_lo) and is_finite(slider_hi):
		field.set_slider_range(slider_lo, slider_hi)
	if not unit.is_empty():
		field.set_unit_suffix(unit)
	field.set_readout_width(48.0)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	return row


func add_compact_mask(parent: Control, caption: String, field: LineEdit) -> void:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.x = 42
	field.placeholder_text = "off"
	parent.add_child(field)


func begin(value: Document, world_anchor: Vector2, preserve_params: bool = false) -> void:
	live_timer.stop()
	var same_doc := (document == value and _initialized)
	document = value
	if document == null:
		_preview_armed = false
		_initialized = false
		_bind_shape_document()
		_refresh_shape_layers()
		return
	anchor = world_anchor
	var terrain := document.package.terrain
	var spacing: float = terrain.SPACING
	var bounds_min := Vector2(terrain.origin) * spacing
	var bounds_max := Vector2(terrain.origin + terrain.dimensions) * spacing
	from_x.min_value = bounds_min.x
	from_x.max_value = bounds_max.x
	from_z.min_value = bounds_min.y
	from_z.max_value = bounds_max.y
	to_x.min_value = bounds_min.x
	to_x.max_value = bounds_max.x
	to_z.min_value = bounds_min.y
	to_z.max_value = bounds_max.y
	from_height.step = document.package.granularity
	from_height.set_slider_range(terrain.min_height - 50.0, terrain.max_height + 100.0)
	target_height.step = document.package.granularity
	target_height.set_slider_range(terrain.min_height - 50.0, terrain.max_height + 100.0)
	if not (preserve_params and same_doc):
		if world_anchor.is_finite():
			from_x.set_value_no_signal(world_anchor.x)
			from_z.set_value_no_signal(world_anchor.y)
			to_x.set_value_no_signal(world_anchor.x + 96.0)
			to_z.set_value_no_signal(world_anchor.y)
		var sample := Vector2i((Vector2(world_anchor.x, world_anchor.y) / spacing - Vector2(terrain.origin)).round()) if world_anchor.is_finite() else Vector2i(terrain.dimensions) / 2
		var base_h := terrain.heights[clampi(sample.y, 0, terrain.dimensions.y - 1) * terrain.dimensions.x + clampi(sample.x, 0, terrain.dimensions.x - 1)]
		from_height.set_value_no_signal(base_h)
		target_height.set_value_no_signal(base_h + 24.0)
		angle.set_value_no_signal(5.0)
		width.set_value_no_signal(32.0)
		falloff.set_value_no_signal(8.0)
		amplitude.set_value_no_signal(10.0)
		terrace_levels.min_value = 1.0
		terrace_levels.set_value_no_signal(4.0)
		batch_count.set_value_no_signal(1.0)
		batch_spacing.set_value_no_signal(64.0)
		_preview_armed = false
		_initialized = true
		reset_preview_message()
	else:
		_sync_visible_rows()
	_bind_shape_document()
	_refresh_shape_layers()


func reset_preview_message() -> void:
	_sync_visible_rows()
	if live_check.button_pressed:
		message.text = "Live preview on: a parameter change recomputes from committed heights. Apply commits one undo step."
	else:
		message.text = "Preview unavailable until Live is enabled. Enable Live or press Preview."


func mark_dirty() -> void:
	_sync_visible_rows()
	if document == null:
		return
	if live_check.button_pressed:
		_schedule_live()
	else:
		clear_owned_preview()
		message.text = "Preview unavailable until Live is enabled. Enable Live or press Preview."


## Live recompute is debounced; the last change wins.
func _schedule_live() -> void:
	if document == null or not live_check.button_pressed:
		return
	live_timer.start()


func _on_live_toggled(on: bool) -> void:
	if on:
		live_changed.emit(true)
		_schedule_live()
	else:
		live_timer.stop()
		clear_owned_preview()
		message.text = "Preview unavailable until Live is enabled. Enable Live or press Preview."
		live_changed.emit(false)


# --- Non-destructive shape layers --------------------------------------------

func add_shape_layer_from_params() -> void:
	if document == null:
		return
	var uid := document.add_shape_layer(params(), batch(), "")
	if uid < 0:
		message.text = "[ERR] " + document.error
		return
	selected_shape_uid = uid
	_after_shape_layer_change()
	message.text = "Added shape layer #%d. Live composes deltas over the committed terrain." % uid


func _after_shape_layer_change() -> void:
	if document == null:
		return
	live_timer.stop()
	if document.preview_shape_layers():
		var count := document.preview_after.size()
		message.text = "Shape layers composed: %d sample(s) differ from the committed terrain." % count
	else:
		message.text = "[ERR] " + document.error
	preview_state_changed.emit(document.has_preview() and document.preview_owner == "shape_layer")
	_refresh_shape_layers()


func _refresh_shape_layers() -> void:
	if shape_list == null:
		return
	for child in shape_list.get_children():
		shape_list.remove_child(child)
		child.free()
	if document == null:
		return
	var found := false
	for record: Dictionary in document.shape_layers:
		if int(record.get("uid", 0)) == selected_shape_uid:
			found = true
	if not found:
		selected_shape_uid = int(document.shape_layers[0]["uid"]) if not document.shape_layers.is_empty() else 0
	for record: Dictionary in document.shape_layers:
		var uid := int(record.get("uid", 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		shape_list.add_child(row)
		var enabled := CheckBox.new()
		enabled.button_pressed = bool(record.get("enabled", true))
		enabled.tooltip_text = "Include this layer in the composed preview/export"
		enabled.toggled.connect(_on_shape_layer_enabled.bind(uid))
		row.add_child(enabled)
		var solo := CheckBox.new()
		solo.text = "Solo"
		solo.button_pressed = uid == document.shape_solo_uid
		solo.tooltip_text = "Show only this layer in the viewport; export still includes every enabled layer"
		solo.toggled.connect(_on_shape_layer_solo.bind(uid))
		row.add_child(solo)
		var name_button := Button.new()
		name_button.text = "%s · %s" % [String(record.get("name", "Shape")), String(record.get("params", {}).get("profile", ""))]
		name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_button.toggle_mode = true
		name_button.button_pressed = uid == selected_shape_uid
		name_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_button.pressed.connect(_select_shape_layer.bind(uid))
		row.add_child(name_button)
		var blend := OptionButton.new()
		for mode in ["add", "max", "min", "replace"]:
			blend.add_item(mode)
		var blend_index := ["add", "max", "min", "replace"].find(String(record.get("blend", "add")))
		blend.select(maxi(0, blend_index))
		blend.tooltip_text = "Composition math: add accumulates the delta; max/min clamp against the shaped height; replace overwrites"
		blend.custom_minimum_size.x = 76
		blend.item_selected.connect(_on_shape_layer_blend.bind(uid))
		row.add_child(blend)
		var opacity := SliderField.new()
		opacity.min_value = 0.0
		opacity.max_value = 100.0
		opacity.step = 1.0
		opacity.value = float(record.get("opacity", 1.0)) * 100.0
		opacity.set_unit_suffix("%")
		opacity.set_readout_width(38.0)
		opacity.custom_minimum_size.x = 96
		opacity.tooltip_text = "Layer opacity; one Undo step per completed gesture"
		opacity.value_committed.connect(_on_shape_layer_opacity.bind(uid))
		row.add_child(opacity)
	var layer := document.shape_layer_by_uid(selected_shape_uid)
	shape_name_field.text = String(layer.get("name", ""))
	shape_up_button.disabled = selected_shape_uid == 0
	shape_down_button.disabled = selected_shape_uid == 0
	shape_dup_button.disabled = selected_shape_uid == 0
	shape_del_button.disabled = selected_shape_uid == 0
	shape_rename_button.disabled = selected_shape_uid == 0
	shape_update_button.disabled = selected_shape_uid == 0
	bake_layers_button.disabled = document.shape_layers.is_empty() or document.shape_solo_uid != 0
	var solo_layer := document.shape_layer_by_uid(document.shape_solo_uid)
	shape_exit_solo_button.visible = document.shape_solo_uid != 0
	shape_solo_banner.visible = document.shape_solo_uid != 0
	if document.shape_solo_uid != 0:
		shape_solo_banner.text = "SOLO PREVIEW: %s. Export still includes every enabled layer. Exit Solo before Bake." % String(solo_layer.get("name", "layer"))
	_refresh_shape_group_choices()
	_refresh_shape_history()


func _refresh_shape_history() -> void:
	if history_list == null or document == null:
		return
	for child in history_list.get_children():
		history_list.remove_child(child)
		child.free()
	var layer_uid := selected_shape_uid if history_filter_selected.button_pressed else 0
	var entries: Array[Dictionary] = document.history_for_layer(layer_uid, "shape_layer", 12)
	if entries.is_empty():
		var empty := Label.new()
		empty.text = "No shape-layer changes in this session yet."
		history_list.add_child(empty)
		return
	for entry: Dictionary in entries:
		var uid := int(entry.get("layer_uid", 0))
		var layer_name := String(document.shape_layer_by_uid(uid).get("name", ""))
		if layer_name.is_empty():
			layer_name = "layer #%d" % uid if uid > 0 else "all shape layers"
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		history_list.add_child(row)
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text = "#%d · %s · %s" % [int(entry.get("id", 0)), layer_name, String(entry.get("domain", ""))]
		row.add_child(label)
		var entry_id := int(entry.get("id", 0))
		var revert := Button.new()
		revert.text = "Revert"
		revert.tooltip_text = "Apply a dependency-checked compensating change at the current head; global Undo can undo the revert."
		revert.pressed.connect(_revert_history_entry.bind(entry_id))
		row.add_child(revert)


func _on_shape_layer_enabled(on: bool, uid: int) -> void:
	if document == null:
		return
	document.set_shape_layer_enabled(uid, on)
	_after_shape_layer_change()


func _on_shape_layer_solo(on: bool, uid: int) -> void:
	_set_shape_solo(uid if on else 0)


func _select_shape_layer(uid: int) -> void:
	selected_shape_uid = uid
	_refresh_shape_layers()


func _on_shape_layer_blend(index: int, uid: int) -> void:
	if document == null:
		return
	var modes := ["add", "max", "min", "replace"]
	var blend: String = modes[clampi(index, 0, modes.size() - 1)]
	if not document.set_shape_layer_blend(uid, blend):
		message.text = "[ERR] " + document.error
		return
	_after_shape_layer_change()


func _on_shape_layer_opacity(before: float, after: float, uid: int) -> void:
	if document == null:
		return
	document.set_shape_layer_opacity(uid, after / 100.0)
	_after_shape_layer_change()


func _revert_history_entry(entry_id: int) -> void:
	if document == null:
		return
	if not document.revert_shape_history(entry_id):
		message.text = "[ERR] " + document.error
		return
	_after_shape_layer_change()
	message.text = "Reverted shape-layer transaction #%d through a new compensating change. Global Undo can undo the revert." % entry_id


func _move_selected_shape(delta: int) -> void:
	if document == null or selected_shape_uid == 0:
		return
	document.reorder_shape_layer(selected_shape_uid, delta)
	_after_shape_layer_change()


func duplicate_selected_shape() -> void:
	if document == null or selected_shape_uid == 0:
		return
	var uid := document.duplicate_shape_layer(selected_shape_uid)
	if uid > 0:
		selected_shape_uid = uid
	_after_shape_layer_change()


func delete_selected_shape() -> void:
	if document == null or selected_shape_uid == 0:
		return
	document.remove_shape_layer(selected_shape_uid)
	selected_shape_uid = 0
	_after_shape_layer_change()


func _set_shape_solo(uid: int) -> void:
	if document == null:
		return
	if not document.set_shape_solo(uid):
		message.text = "[ERR] " + document.error
		return
	_after_shape_layer_change()
	if uid != 0:
		message.text = "Solo preview: %s. Export still includes every enabled layer." % String(document.shape_layer_by_uid(uid).get("name", "layer"))
	else:
		message.text = "Solo preview off; every enabled layer composes again."


func selected_shape_group_uid() -> int:
	if shape_group_pick == null or shape_group_pick.selected < 0 or shape_group_pick.selected >= shape_group_pick.item_count:
		return 0
	return int(shape_group_pick.get_item_metadata(shape_group_pick.selected))


func _refresh_shape_group_choices() -> void:
	if shape_group_pick == null or document == null:
		return
	var prior := selected_shape_group_uid()
	shape_group_pick.clear()
	shape_group_pick.add_item("No group")
	shape_group_pick.set_item_metadata(0, 0)
	for record: Dictionary in document.shape_groups:
		var members: Array = record.get("members", [])
		shape_group_pick.add_item("%s (%d)" % [String(record.get("name", "Group")), members.size()])
		shape_group_pick.set_item_metadata(shape_group_pick.item_count - 1, int(record.get("uid", 0)))
	var pick := document.shape_group_uid_for_layer(selected_shape_uid)
	if pick == 0 and prior != 0 and document.shape_group_index(prior) >= 0:
		pick = prior
	var row := 0
	for i in shape_group_pick.item_count:
		if int(shape_group_pick.get_item_metadata(i)) == pick:
			row = i
	shape_group_pick.select(row)
	var group := document.shape_group_by_uid(pick)
	shape_group_name.text = String(group.get("name", ""))
	shape_group_new_button.disabled = false
	shape_group_rename_button.disabled = group.is_empty()
	shape_group_assign_button.disabled = selected_shape_uid == 0 or pick == 0


func create_shape_group() -> void:
	if document == null:
		return
	var uid := document.add_shape_group(shape_group_name.text)
	if uid < 0:
		message.text = "[ERR] " + document.error
		return
	_refresh_shape_layers()
	message.text = "Created shape-layer group #%d (editor-only)." % uid


func rename_shape_group() -> void:
	if document == null:
		return
	var uid := selected_shape_group_uid()
	if uid == 0:
		return
	if not document.rename_shape_group(uid, shape_group_name.text):
		message.text = "[ERR] " + document.error
		return
	_refresh_shape_layers()


func assign_selected_to_shape_group() -> void:
	if document == null or selected_shape_uid == 0:
		return
	var uid := selected_shape_group_uid()
	if not document.set_shape_layer_group(selected_shape_uid, uid):
		message.text = "[ERR] " + document.error
		return
	_refresh_shape_layers()


func update_selected_shape_params() -> void:
	if document == null or selected_shape_uid == 0:
		return
	if not document.set_shape_layer_params(selected_shape_uid, params(), batch()):
		message.text = "[ERR] " + document.error
		return
	_after_shape_layer_change()
	message.text = "Updated shape layer #%d with the current parameters." % selected_shape_uid


func rename_selected_shape() -> void:
	if document == null or selected_shape_uid == 0:
		return
	if not document.rename_shape_layer(selected_shape_uid, shape_name_field.text):
		message.text = "[ERR] " + document.error
		return
	_refresh_shape_layers()


func bake_shape_layers_now() -> void:
	if document == null:
		return
	if not document.preview_shape_layers() and not (document.has_preview() and document.preview_owner == "shape_layer"):
		message.text = "[ERR] " + document.error
		return
	if not document.bake_shape_layers():
		message.text = "[ERR] " + document.error
		return
	selected_shape_uid = 0
	preview_state_changed.emit(false)
	message.text = "Baked the shape layers into height edits (1 undo step). Layers consumed."
	updated.emit("Baked shape layers into terrain (1 undo step).")
	_refresh_shape_layers()


func _bind_shape_document() -> void:
	if document == _bound_shape_document:
		return
	if _bound_shape_document != null and _bound_shape_document.shape_layers_changed.is_connected(_on_shape_layers_changed):
		_bound_shape_document.shape_layers_changed.disconnect(_on_shape_layers_changed)
	_bound_shape_document = document
	if document != null and not document.shape_layers_changed.is_connected(_on_shape_layers_changed):
		document.shape_layers_changed.connect(_on_shape_layers_changed)


func _on_shape_layers_changed() -> void:
	if not _initialized:
		return
	_refresh_shape_layers()


## Cancels the debounce and recomputes now (tests and explicit calls).
func flush_live_preview() -> bool:
	live_timer.stop()
	return _live_refresh()


func _live_refresh() -> bool:
	if document == null or not live_check.button_pressed:
		return false
	return preview_shape()


func set_live_state(on: bool) -> void:
	live_check.set_pressed_no_signal(on)


func clear_owned_preview() -> void:
	# This panel owns both the slope-parameter preview and the shape-layer
	# composition; any other owner (Sculpt/Color/Grayscale/Node) is never cleared.
	var was_armed := _preview_armed
	_preview_armed = false
	if document != null and document.has_preview() and document.preview_owner in ["slope", "shape_layer"]:
		document.clear_preview()
	if was_armed:
		preview_state_changed.emit(false)


func clear_preview() -> void:
	live_timer.stop()
	clear_owned_preview()


func cancel_shape() -> void:
	clear_preview()
	message.text = "Preview cancelled. Committed heights unchanged."
	canceled.emit()


func is_preview_active() -> bool:
	return document != null and document.has_preview() and document.preview_owner in ["slope", "shape_layer"]


func params() -> Dictionary:
	var result := {
		"start": Vector2(from_x.value, from_z.value),
		"end": Vector2(to_x.value, to_z.value),
		"start_height": from_height.value,
		"mode": "angle" if mode_choice.selected == 1 else "elevation",
		"target_height": target_height.value,
		"angle_deg": angle.value,
		"width_m": width.value,
		"falloff_m": falloff.value,
		"profile": profile.get_item_text(maxi(profile.selected, 0)),
		"amplitude_m": amplitude.value,
		"terrace_levels": int(terrace_levels.value),
		"granularity": document.package.granularity,
	}
	var minimum := parse_mask(mask_min)
	if not is_nan(minimum):
		result["height_min"] = minimum
	var maximum := parse_mask(mask_max)
	if not is_nan(maximum):
		result["height_max"] = maximum
	var slope := parse_mask(slope_mask)
	if not is_nan(slope):
		result["slope_max_percent"] = slope
	return result


func batch() -> Dictionary:
	var result := {"mode": ["single", "linear", "radial"][batch_mode.selected]}
	result["count"] = int(batch_count.value)
	result["spacing_m"] = batch_spacing.value
	result["mirror_x"] = mirror_x.button_pressed
	result["mirror_z"] = mirror_z.button_pressed
	if mirror_x.button_pressed or mirror_z.button_pressed:
		result["symmetry_origin"] = Vector2(from_x.value, from_z.value)
	return result


func parse_mask(field: LineEdit) -> float:
	var text := field.text.strip_edges()
	if text.is_empty() or not text.is_valid_float():
		return NAN
	return text.to_float()


func preview_shape() -> bool:
	if document == null:
		return false
	_sync_visible_rows()
	mark_dirty_message_free()
	if not document.preview_slope_shape(params(), batch()):
		# An invalid edit must not clear a still-valid slope preview.
		_preview_armed = document.has_preview() and document.preview_owner == "slope"
		preview_state_changed.emit(_preview_armed)
		message.text = document.error
		if _preview_armed:
			message.text += " The last valid preview is kept."
		return false
	_preview_armed = true
	preview_state_changed.emit(true)
	var count := document.preview_after.size()
	var span: float = Vector2(to_x.value - from_x.value, to_z.value - from_z.value).length()
	var shaping := "%s spanning %.0f m" % [profile.get_item_text(maxi(profile.selected, 0)), span]
	if mode_choice.selected == 1:
		shaping += " at %.1f degrees (target height %.2f m)" % [angle.value, from_height.value + span * tan(deg_to_rad(angle.value))]
	else:
		shaping += " to %.2f m" % target_height.value
	message.text = "Previewing %d samples: %s. Apply commits one undo step." % [count, shaping]
	return true


func mark_dirty_message_free() -> void:
	message.text = "Computing preview…"


func apply_shape() -> void:
	live_timer.stop()
	if not preview_shape():
		return
	var count: int = document.preview_after.size()
	document.bake_preview()
	_preview_armed = false
	preview_state_changed.emit(false)
	message.text = "Applied %d terrain samples (1 undo step)." % count
	updated.emit("Shaped %d terrain samples. One undo step." % count)
