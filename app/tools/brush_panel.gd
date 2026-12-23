extends PanelContainer

const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const ChoiceGroup := preload("res://themes/choice_group.gd")
const SliderField := preload("res://themes/slider_field.gd")
const WIDTHS := [4, 8, 16, 32, 64, 128]
const PRESSURES := [10, 20, 50, 100]
enum Mode { RAISE, LOWER, BLEND, PAINT, SPRAY, PICK }

signal brush_changed
signal rmb_background_changed(enabled: bool)

var radius_m := 32.0
var pressure := 20
var shape := Document.BrushShape.BELL
var mode := Mode.RAISE
var mirror_x := false
var mirror_z := false
var rmb_background_paint := false
var mirror_x_button: Button
var mirror_z_button: Button
var rmb_bg_check := CheckBox.new()
var size_buttons: Array[Button] = []
var mode_buttons: Array[Button] = []
var shape_buttons: Array[Button] = []
var pressure_buttons: Array[Button] = []
var pressure_label := Label.new()
var target_label := Label.new()
var target := SliderField.new()
var bg_target_label := Label.new()
var bg_target := SliderField.new()
var surface := ChoiceGroup.new(4, true)
var rgb := LineEdit.new()
var bg_rgb := LineEdit.new()
var color_layer_target := CheckBox.new()
var mask_target := CheckBox.new()
var mask_reveal := CheckBox.new()
var sculpt_mask_target := CheckBox.new()
var sculpt_mask_reveal := CheckBox.new()
var sculpt_mask_strength := SliderField.new()
var texture_slot := SliderField.new()
var bg_texture_slot := SliderField.new()
var texture_lane := SliderField.new()
var alpha_lane := SliderField.new()
var alpha_value := SliderField.new()

var _modes_grid: GridContainer
var _height_box := VBoxContainer.new()
var _color_box := VBoxContainer.new()
var _tile_box := VBoxContainer.new()
var _alpha_box := VBoxContainer.new()


func _ready() -> void:
	custom_minimum_size.x = 176
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["top", "left", "bottom", "right"]:
		margin.add_theme_constant_override("margin_" + side, 4)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 4)
	margin.add_child(layout)
	section(layout, "Terrain Brush", "Paint height, native color, tile IDs or blending coverage")
	for name in ["Height", "Color", "Tile", "Blend"]:
		surface.add_item(name)
	layout.add_child(surface)
	surface.item_selected.connect(func(_index): update_buttons())
	_modes_grid = grid(layout, 2)
	var texts := ["Raise", "Lower", "Blend", "Paint", "Spray", "Pick"]
	var hints := ["Shift+D", "Lower from the current height", "Shift+F", "Shift+A", "Shift+S", "Shift+G"]
	for index in texts.size():
		mode_buttons.append(choice(_modes_grid, texts[index], hints[index], set_mode.bind(index)))
	section(layout, "Shape", "Shift+Q/W/E/R")
	var shapes := grid(layout, 2)
	var names := ["Square", "Circle", "Cone", "Bell"]
	var keys := ["Q", "W", "E", "R"]
	for index in names.size():
		shape_buttons.append(choice(shapes, names[index], "Shift+" + keys[index], set_shape.bind(index)))
	section(layout, "Size (2 m cells)", "Shift+1–6. Size is the full width in terrain samples.")
	var sizes := grid(layout, 3)
	for index in WIDTHS.size():
		var width: int = WIDTHS[index]
		size_buttons.append(choice(sizes, str(width), "Shift+%d · %d m wide" % [index + 1, width * 2], set_brush_size.bind(width)))
	layout.add_child(pressure_label)
	var pressures := grid(layout, 2)
	for index in PRESSURES.size():
		var value: int = PRESSURES[index]
		pressure_buttons.append(choice(pressures, "%d%%" % value, "Shift+" + ["Z", "X", "C", "V"][index], set_pressure.bind(value)))
	section(layout, "Symmetry & Controls", "Live mirror and BZCC Foreground/Background LMB/RMB painting")
	var symmetry := grid(layout, 2)
	mirror_x_button = choice(symmetry, "Mirror X", "Mirror every brush dab across the X axis", func(): set_mirror_x(not mirror_x))
	mirror_z_button = choice(symmetry, "Mirror Z", "Mirror every brush dab across the Z axis", func(): set_mirror_z(not mirror_z))
	rmb_bg_check.text = "RMB paints background"
	rmb_bg_check.clip_text = true
	rmb_bg_check.tooltip_text = "BZCC Foreground/Background mode: LMB paints Foreground, RMB paints Background height/color/tile (or lowers in Raise mode). Hold Alt+RMB to orbit with zero collision."
	rmb_bg_check.toggled.connect(func(on: bool):
		rmb_background_paint = on
		update_buttons()
		rmb_background_changed.emit(on))
	layout.add_child(rmb_bg_check)

	_height_box.add_theme_constant_override("separation", 2)
	layout.add_child(_height_box)
	target_label.text = "Foreground height (m) [LMB]"
	_height_box.add_child(target_label)
	target.min_value = -3000
	target.max_value = 3000
	target.step = 0.1
	target.set_slider_range(-100.0, 400.0)
	target.set_unit_suffix("m")
	target.set_readout_width(48.0)
	target.value = 100
	target.tooltip_text = "Use Pick (LMB) to sample Foreground height."
	_height_box.add_child(target)
	bg_target_label.text = "Background height (m) [RMB]"
	_height_box.add_child(bg_target_label)
	bg_target.min_value = -3000
	bg_target.max_value = 3000
	bg_target.step = 0.1
	bg_target.set_slider_range(-100.0, 400.0)
	bg_target.set_unit_suffix("m")
	bg_target.set_readout_width(48.0)
	bg_target.value = 0.0
	bg_target.tooltip_text = "Used when RMB = Background is enabled (RMB in Pick mode samples Background height)."
	_height_box.add_child(bg_target)
	sculpt_mask_target.text = "Sculpt Mask"
	sculpt_mask_target.tooltip_text = "Paint the active sculpt layer's mask instead of height."
	sculpt_mask_target.toggled.connect(func(_on): update_buttons())
	_height_box.add_child(sculpt_mask_target)
	sculpt_mask_reveal.text = "Mask: Reveal / Hide"
	sculpt_mask_reveal.tooltip_text = "Checked paints white (reveal); unchecked paints black (hide)."
	sculpt_mask_reveal.set_pressed_no_signal(true)
	sculpt_mask_reveal.toggled.connect(func(_on): brush_changed.emit())
	_height_box.add_child(sculpt_mask_reveal)
	sculpt_mask_strength.min_value = 0.0
	sculpt_mask_strength.max_value = 1.0
	sculpt_mask_strength.step = 0.05
	sculpt_mask_strength.set_slider_range(0.0, 1.0)
	sculpt_mask_strength.set_unit_suffix("")
	sculpt_mask_strength.set_readout_width(48.0)
	sculpt_mask_strength.value = 1.0
	sculpt_mask_strength.value_changed.connect(func(_value): brush_changed.emit())
	_height_box.add_child(sculpt_mask_strength)

	_color_box.add_theme_constant_override("separation", 2)
	layout.add_child(_color_box)
	section(_color_box, "Foreground RGB [LMB]", "Native vertex color as #RRGGBB")
	rgb.text = "#B0A080"
	rgb.max_length = 7
	rgb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_color_box.add_child(rgb)
	section(_color_box, "Background RGB [RMB]", "Native vertex color for RMB Background paint as #RRGGBB")
	bg_rgb.text = "#404040"
	bg_rgb.max_length = 7
	bg_rgb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_color_box.add_child(bg_rgb)
	color_layer_target.text = "Color Layer"
	color_layer_target.tooltip_text = "Paint into the active non-destructive color layer instead of native RGB."
	color_layer_target.toggled.connect(func(_on): brush_changed.emit())
	_color_box.add_child(color_layer_target)
	mask_target.text = "Mask"
	mask_target.tooltip_text = "Paint the active Color Layer's mask instead of RGB."
	mask_target.toggled.connect(func(on):
		if on:
			color_layer_target.set_pressed_no_signal(true)
		brush_changed.emit())
	_color_box.add_child(mask_target)
	mask_reveal.text = "Reveal"
	mask_reveal.tooltip_text = "Checked paints white (reveal); unchecked paints black (hide)."
	mask_reveal.set_pressed_no_signal(true)
	mask_reveal.toggled.connect(func(_on): brush_changed.emit())
	_color_box.add_child(mask_reveal)

	_tile_box.add_theme_constant_override("separation", 2)
	layout.add_child(_tile_box)
	section(_tile_box, "Foreground Slot (0–15) [LMB]", "Native TRN texture slot 0–15")
	texture_slot.min_value = 0
	texture_slot.max_value = 15
	texture_slot.step = 1
	texture_slot.set_readout_width(34.0)
	_tile_box.add_child(texture_slot)
	section(_tile_box, "Background Slot (0–15) [RMB]", "Native TRN texture slot 0–15 for RMB Background paint")
	bg_texture_slot.min_value = 0
	bg_texture_slot.max_value = 15
	bg_texture_slot.step = 1
	bg_texture_slot.value = 0
	bg_texture_slot.set_readout_width(34.0)
	_tile_box.add_child(bg_texture_slot)
	section(_tile_box, "Tile lane (0–3)", "0 is base. Lanes 1–3 keep their existing coverage and alpha.")
	texture_lane.min_value = 0
	texture_lane.max_value = 3
	texture_lane.step = 1
	texture_lane.set_readout_width(34.0)
	texture_lane.value_changed.connect(func(_value): brush_changed.emit())
	_tile_box.add_child(texture_lane)

	_alpha_box.add_theme_constant_override("separation", 2)
	layout.add_child(_alpha_box)
	section(_alpha_box, "Blend lane (1–3)", "Native texture blending lane; lane 1 = texture layer 1 (alpha lane 2)")
	alpha_lane.min_value = 1
	alpha_lane.max_value = 3
	alpha_lane.step = 1
	alpha_lane.value = 1
	alpha_lane.set_readout_width(34.0)
	alpha_lane.value_changed.connect(func(_value): brush_changed.emit())
	_alpha_box.add_child(alpha_lane)
	section(_alpha_box, "Coverage (0–255)", "Per-sample texture coverage; 0 hides the lane, 255 draws it at full strength")
	alpha_value.min_value = 0
	alpha_value.max_value = 255
	alpha_value.step = 1
	alpha_value.value = 255
	alpha_value.set_readout_width(46.0)
	_alpha_box.add_child(alpha_value)
	update_buttons()


func sync_height_range(min_h: float, max_h: float) -> void:
	var lo := minf(min_h - 50.0, minf(target.value, bg_target.value) - 20.0)
	var hi := maxf(max_h + 100.0, maxf(target.value, bg_target.value) + 20.0)
	if hi - lo < 100.0:
		hi = lo + 100.0
	target.set_slider_range(lo, hi)
	bg_target.set_slider_range(lo, hi)


func grid(parent: Control, columns: int) -> GridContainer:
	var result := GridContainer.new()
	result.columns = columns
	result.add_theme_constant_override("h_separation", 4)
	result.add_theme_constant_override("v_separation", 4)
	parent.add_child(result)
	return result


func section(parent: Control, text: String, description: String) -> void:
	var label := Label.new()
	label.text = text
	label.tooltip_text = description
	parent.add_child(label)


func choice(parent: Control, text: String, tip: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = text
	control.tooltip_text = tip
	control.toggle_mode = true
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.pressed.connect(action)
	parent.add_child(control)
	return control


func set_mode(value: int) -> void:
	mode = value
	update_buttons()


func set_shape(value: int) -> void:
	shape = value
	update_buttons()


func set_brush_size(value: float) -> void:
	radius_m = value
	update_buttons()


func set_pressure(value: int) -> void:
	pressure = value
	update_buttons()


func set_mirror_x(value: bool) -> void:
	mirror_x = value
	update_buttons()


func set_mirror_z(value: bool) -> void:
	mirror_z = value
	update_buttons()


func set_rmb_background_paint(enabled: bool, emit_signal: bool = true) -> void:
	rmb_background_paint = enabled
	rmb_bg_check.set_pressed_no_signal(enabled)
	update_buttons()
	if emit_signal:
		rmb_background_changed.emit(enabled)


func use_picked_height(height: float) -> void:
	target.value = height
	set_mode(Mode.PAINT)


func use_picked_bg_height(height: float) -> void:
	bg_target.value = height
	set_mode(Mode.PAINT)


func sculpt_mask_active() -> bool:
	return paint_layer() == Terrain.Layer.HEIGHT and sculpt_mask_target.button_pressed


func update_buttons() -> void:
	var layer := paint_layer()
	var mask_active := sculpt_mask_active()
	for index in size_buttons.size():
		size_buttons[index].set_pressed_no_signal(WIDTHS[index] == radius_m)
	for index in mode_buttons.size():
		mode_buttons[index].set_pressed_no_signal(mode == index)
		mode_buttons[index].disabled = layer != Terrain.Layer.HEIGHT or mask_active
	for index in shape_buttons.size():
		shape_buttons[index].set_pressed_no_signal(shape == index)
	for index in pressure_buttons.size():
		pressure_buttons[index].set_pressed_no_signal(PRESSURES[index] == pressure)
	mirror_x_button.set_pressed_no_signal(mirror_x)
	mirror_z_button.set_pressed_no_signal(mirror_z)
	rmb_bg_check.set_pressed_no_signal(rmb_background_paint)
	pressure_label.text = "Pressure · %d%%" % pressure
	if _modes_grid != null:
		_modes_grid.visible = (layer == Terrain.Layer.HEIGHT and not mask_active)
	_height_box.visible = (layer == Terrain.Layer.HEIGHT)
	bg_target_label.visible = not mask_active
	bg_target.visible = not mask_active
	sculpt_mask_reveal.visible = mask_active
	sculpt_mask_strength.visible = mask_active
	_color_box.visible = (layer == Terrain.Layer.COLOR)
	_tile_box.visible = (layer == Terrain.Layer.TILES)
	_alpha_box.visible = layer >= 2 and layer <= 4
	target.editable = (layer == Terrain.Layer.HEIGHT and not mask_active)
	bg_target.editable = (layer == Terrain.Layer.HEIGHT and not mask_active)
	rgb.editable = layer == Terrain.Layer.COLOR
	bg_rgb.editable = layer == Terrain.Layer.COLOR
	texture_slot.editable = layer == Terrain.Layer.TILES
	bg_texture_slot.editable = layer == Terrain.Layer.TILES
	texture_lane.editable = layer == Terrain.Layer.TILES
	alpha_lane.editable = layer >= 2 and layer <= 4
	alpha_value.editable = layer >= 2 and layer <= 4
	brush_changed.emit()


func paint_layer() -> int:
	if surface.selected == 3:
		return 1 + clampi(int(alpha_lane.value), 1, 3)
	return [Terrain.Layer.HEIGHT, Terrain.Layer.COLOR, Terrain.Layer.TILES][maxi(0, surface.selected)]


func valid_rgb() -> bool:
	return rgb.text.length() == 7 and rgb.text.begins_with("#") and Color.html_is_valid(rgb.text)


func valid_bg_rgb() -> bool:
	return bg_rgb.text.length() == 7 and bg_rgb.text.begins_with("#") and Color.html_is_valid(bg_rgb.text)


func apply_dab(document: Document, point: Vector2, hold_scale: float = 1.0, accumulate: bool = false, background: bool = false) -> void:
	dab_at(document, point, hold_scale, accumulate, background)
	if mirror_x:
		dab_at(document, mirrored(document, point, true), hold_scale, accumulate, background)
	if mirror_z:
		dab_at(document, mirrored(document, point, false), hold_scale, accumulate, background)


func mirrored(document: Document, point: Vector2, across_x: bool) -> Vector2:
	var dimensions := document.package.terrain.dimensions
	return Vector2(dimensions.x - 1 - point.x, point.y) if across_x else Vector2(point.x, dimensions.y - 1 - point.y)


func dab_at(document: Document, point: Vector2, hold_scale: float = 1.0, accumulate: bool = false, background: bool = false) -> void:
	if point.x < 0 or point.y < 0:
		return
	var height_layer := paint_layer() == Terrain.Layer.HEIGHT
	if height_layer and sculpt_mask_target.button_pressed:
		# Sculpt Mask is an explicit target: every gesture, including Blend,
		# Paint and Spray modes, routes only into the mask data domain.
		# Pressure and Hold scale the FLOW (how far one dab moves toward the
		# target), never the target itself: 20% takes 0 -> 0.2 and 1 -> 0.8.
		var target_strength := clampf(sculpt_mask_strength.value, 0.0, 1.0)
		var reveal := sculpt_mask_reveal.button_pressed
		if background:
			reveal = not reveal
		if not reveal:
			target_strength = 1.0 - target_strength
		document.sculpt_mask_dab(point, radius_m, target_strength, shape,
			(pressure / 100.0) * hold_scale)
		return
	if document.active_sculpt_uid >= 0 and height_layer and mode in [Mode.RAISE, Mode.LOWER]:
		var raise_dir := (mode == Mode.RAISE) != background
		var amount := 40.0 if raise_dir else -40.0
		document.sculpt_dab(point, radius_m, amount * (pressure / 100.0) * hold_scale, shape)
		return
	var strength := (pressure / 100.0) * hold_scale
	match paint_layer():
		Terrain.Layer.COLOR:
			if mask_target.button_pressed:
				var reveal_col := mask_reveal.button_pressed
				if background:
					reveal_col = not reveal_col
				var mask_target_strength := 1.0 if reveal_col else 0.0
				document.color_mask_dab(point, radius_m, mask_target_strength, shape, strength)
				return
			var hex := bg_rgb.text if background else rgb.text
			var ok_hex := valid_bg_rgb() if background else valid_rgb()
			if ok_hex:
				if color_layer_target.button_pressed:
					document.color_dab(point, radius_m, Terrain.rgb_word(Color.html(hex)), shape, strength)
				else:
					document.dab_material(point, radius_m, Terrain.rgb_word(Color.html(hex)), shape, strength, 0, accumulate)
			return
		Terrain.Layer.TILES:
			var slot_val := int(bg_texture_slot.value) if background else int(texture_slot.value)
			document.dab_material(point, radius_m, slot_val, shape, strength, int(texture_lane.value), accumulate)
			return
		2, 3, 4:
			var coverage := int(alpha_value.value)
			document.dab_material(point, radius_m, coverage, shape, strength, int(alpha_lane.value), accumulate)
			return
	var paint_h := bg_target.value if background else target.value
	match mode:
		Mode.RAISE:
			document.dab(point, radius_m, -40 if background else 40, Document.Brush.OFFSET, shape, strength, accumulate)
		Mode.LOWER:
			document.dab(point, radius_m, 40 if background else -40, Document.Brush.OFFSET, shape, strength, accumulate)
		Mode.BLEND:
			document.dab(point, radius_m, pressure * hold_scale, Document.Brush.SMOOTH, shape, 1.0, accumulate)
		Mode.PAINT:
			document.dab(point, radius_m, paint_h, Document.Brush.FLATTEN, shape, strength, accumulate)
		Mode.SPRAY:
			document.dab(point, radius_m, paint_h, Document.Brush.SPRAY, shape, strength, accumulate)


func shortcut(key: Key) -> bool:
	var keys := [KEY_Q, KEY_W, KEY_E, KEY_R]
	if key in keys:
		set_shape(keys.find(key))
		return true
	keys = [KEY_Z, KEY_X, KEY_C, KEY_V]
	if key in keys:
		set_pressure(PRESSURES[keys.find(key)])
		return true
	if key >= KEY_1 and key <= KEY_6:
		set_brush_size(WIDTHS[key - KEY_1])
		return true
	var tool := {KEY_A: Mode.PAINT, KEY_S: Mode.SPRAY, KEY_D: Mode.RAISE, KEY_F: Mode.BLEND, KEY_G: Mode.PICK}
	if tool.has(key):
		set_mode(tool[key])
		return true
	return false
