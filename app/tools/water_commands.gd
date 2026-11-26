extends VBoxContainer
## Docked Water Editor panel inside Right Attributes Inspector.
## Painting mode is controlled explicitly by paint_toggle + WorkspaceState,
## never tied to modal Window visibility.

const Document := preload("res://core/map_document.gd")
const NativeAssets := preload("res://formats/native_assets.gd")
const ChoiceGroup := preload("res://themes/choice_group.gd")
const SliderField := preload("res://themes/slider_field.gd")

signal updated(message: String)
signal painting_changed
signal appearance_changed(settings: Dictionary)

const BUILTIN_PRESETS := [
	{"id": "clear", "label": "Procedural · Clear Water", "shallow": Color(0.30, 0.64, 0.70, 0.78), "deep": Color(0.05, 0.20, 0.28, 0.90), "wave_speed": 0.35, "uv_scale": 0.03125, "texture_path": ""},
	{"id": "ocean", "label": "Procedural · Deep Ocean", "shallow": Color(0.14, 0.42, 0.58, 0.84), "deep": Color(0.02, 0.09, 0.18, 0.94), "wave_speed": 0.48, "uv_scale": 0.022, "texture_path": ""},
	{"id": "toxic", "label": "Procedural · Toxic Mire", "shallow": Color(0.36, 0.68, 0.22, 0.84), "deep": Color(0.11, 0.24, 0.07, 0.94), "wave_speed": 0.22, "uv_scale": 0.035, "texture_path": ""},
	{"id": "lava", "label": "Procedural · Molten Lava", "shallow": Color(0.95, 0.42, 0.12, 0.92), "deep": Color(0.36, 0.08, 0.04, 0.97), "wave_speed": 0.18, "uv_scale": 0.028, "texture_path": ""},
	{"id": "ice", "label": "Procedural · Glacial Ice", "shallow": Color(0.72, 0.88, 0.96, 0.86), "deep": Color(0.35, 0.56, 0.68, 0.92), "wave_speed": 0.04, "uv_scale": 0.040, "texture_path": ""},
]

var document: Document
var layer_button := ChoiceGroup.new(2, true)
var elevation := SliderField.new()
var radius := SliderField.new()
var paint_toggle := CheckButton.new()
var apply_button := Button.new()
var match_terrain_button := Button.new()
var surface_option := OptionButton.new()
var uv_scale_field := SliderField.new()
var opacity_field := SliderField.new()
var wave_speed_field := SliderField.new()
var show_outline_check := CheckBox.new()
var visibility_note := Label.new()
var message := Label.new()
var preview_note := Label.new()
var _surface_entries: Array[Dictionary] = []
var _texture_cache: Dictionary = {}
var _adapter_path := ""
var _scanned_game_dir := ""
var _rebuilding_appearance := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)
	var caption := Label.new()
	caption.text = "Water Layer (8 native WAT layers)"
	add_child(caption)
	add_child(layer_button)
	layer_button.item_selected.connect(func(_index: int): choose_layer())

	elevation.min_value = -100000.0
	elevation.max_value = 100000.0
	elevation.step = 0.1
	elevation.set_slider_range(-100.0, 400.0)
	elevation.set_unit_suffix("m")
	elevation.set_readout_width(48.0)
	elevation.value_changed.connect(func(_value: float):
		message.text = "Apply Elevation records one undo step."
		update_visibility_diagnostic())
	add_field(self, "Elevation (m)", elevation)

	radius.min_value = 1.0
	radius.max_value = 1024.0
	radius.set_slider_range(1.0, 256.0)
	radius.set_unit_suffix("m")
	radius.set_readout_width(48.0)
	radius.value = 32.0
	add_field(self, "Radius (m)", radius)

	paint_toggle.text = "Paint coverage (LMB paint · Shift erase)"
	paint_toggle.toggled.connect(func(_pressed: bool): painting_changed.emit())
	add_child(paint_toggle)

	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 4)
	actions.add_theme_constant_override("v_separation", 3)
	add_child(actions)
	apply_button.text = "Apply Elevation"
	apply_button.pressed.connect(apply_elevation)
	actions.add_child(apply_button)
	match_terrain_button.text = "Raise Above Terrain"
	match_terrain_button.tooltip_text = "Set this water layer's elevation just above the painted blocks (or map mean) so it is clearly visible in 3D (one undo step)."
	match_terrain_button.pressed.connect(raise_above_terrain)
	actions.add_child(match_terrain_button)

	var app_caption := Label.new()
	app_caption.text = "Surface Texture / Appearance (Approximate Editor Preview)"
	app_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(app_caption)

	var tex_row := HBoxContainer.new()
	tex_row.add_theme_constant_override("separation", 4)
	add_child(tex_row)
	var tex_lbl := Label.new()
	tex_lbl.text = "Surface"
	tex_lbl.custom_minimum_size.x = 84
	tex_row.add_child(tex_lbl)
	surface_option.fit_to_longest_item = false
	surface_option.clip_text = true
	surface_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surface_option.tooltip_text = "Choose a built-in procedural water material or a decoded BZCC/mod water texture for the 3D editor preview."
	surface_option.item_selected.connect(func(_idx: int): _on_surface_selected())
	tex_row.add_child(surface_option)

	uv_scale_field.min_value = 0.005
	uv_scale_field.max_value = 0.25
	uv_scale_field.step = 0.005
	uv_scale_field.set_slider_range(0.005, 0.12)
	uv_scale_field.set_readout_width(48.0)
	uv_scale_field.value = 0.03125
	uv_scale_field.value_changed.connect(func(_v: float): _emit_appearance())
	add_field(self, "Tile Scale", uv_scale_field)

	opacity_field.min_value = 0.15
	opacity_field.max_value = 1.0
	opacity_field.step = 0.05
	opacity_field.set_slider_range(0.15, 1.0)
	opacity_field.set_readout_width(48.0)
	opacity_field.value = 1.0
	opacity_field.value_changed.connect(func(_v: float): _emit_appearance())
	add_field(self, "Opacity", opacity_field)

	wave_speed_field.min_value = 0.0
	wave_speed_field.max_value = 2.0
	wave_speed_field.step = 0.05
	wave_speed_field.set_slider_range(0.0, 1.5)
	wave_speed_field.set_readout_width(48.0)
	wave_speed_field.value = 0.35
	wave_speed_field.value_changed.connect(func(_v: float): _emit_appearance())
	add_field(self, "Wave Speed", wave_speed_field)

	show_outline_check.text = "Show 3D Coverage Outline (visible even under terrain)"
	show_outline_check.button_pressed = true
	show_outline_check.toggled.connect(func(_on: bool): _emit_appearance())
	add_child(show_outline_check)

	visibility_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(visibility_note)

	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(message)
	preview_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_note.text = "3D preview: Approximate procedural/textured water surface (editor-only). Export writes WAT coverage and height only."
	add_child(preview_note)
	_populate_surface_options("", "", [])


func add_field(parent: Control, caption: String, field: SliderField) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 84
	row.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)


func begin(value: Document, game_dir: String = "", adapter: String = "", extra_roots: Array = []) -> void:
	document = value
	if not adapter.is_empty():
		_adapter_path = adapter
	if not game_dir.is_empty() and game_dir != _scanned_game_dir:
		_populate_surface_options(game_dir, _adapter_path, extra_roots)
	if document == null or document.package == null or document.package.water == null:
		apply_button.disabled = true
		match_terrain_button.disabled = true
		paint_toggle.disabled = true
		paint_toggle.set_pressed_no_signal(false)
		visibility_note.text = ""
		message.text = "This map does not contain a native .WAT water file."
		painting_changed.emit()
		return
	apply_button.disabled = false
	match_terrain_button.disabled = false
	paint_toggle.disabled = false
	var terrain := document.package.terrain
	elevation.set_slider_range(terrain.min_height - 50.0, terrain.max_height + 100.0)
	refresh_layers()
	choose_layer()
	_emit_appearance()
	painting_changed.emit()


func _populate_surface_options(game_dir: String, adapter: String, extra_roots: Array) -> void:
	_rebuilding_appearance = true
	_scanned_game_dir = game_dir
	var prev_id := ""
	if surface_option.selected >= 0 and surface_option.selected < _surface_entries.size():
		prev_id = String(_surface_entries[surface_option.selected].get("id", ""))
	_surface_entries.clear()
	surface_option.clear()
	for preset: Dictionary in BUILTIN_PRESETS:
		_surface_entries.append(preset.duplicate(true))
		surface_option.add_item(String(preset["label"]))
	var seen_files := {}
	var scan_dirs: Array[String] = []
	if not game_dir.is_empty():
		scan_dirs.append(game_dir.path_join("bz2r_res/baked/Worlds/Textures/Water"))
		scan_dirs.append(game_dir.path_join("bz2r_res/baked/Worlds/Rend"))
		scan_dirs.append(game_dir.path_join("bz2r_res/baked/Worlds/Pluto"))
	for r_v in extra_roots:
		var r := String(r_v).strip_edges()
		if not r.is_empty() and not (r in scan_dirs):
			scan_dirs.append(r)
	for dir_path: String in scan_dirs:
		if not DirAccess.dir_exists_absolute(dir_path):
			continue
		var d := DirAccess.open(dir_path)
		if d == null:
			continue
		var files := Array(d.get_files())
		files.sort()
		for fname_v in files:
			var fname := String(fname_v)
			var low := fname.to_lower()
			var ext := low.get_extension()
			if not (ext in ["dds", "tga", "png"]):
				continue
			if low.ends_with("_n." + ext) or low.ends_with("_s." + ext) or low.ends_with("_e." + ext):
				continue
			var is_water_dir := dir_path.to_lower().ends_with("/water")
			var is_water_name := ("water" in low) or ("lava" in low) or ("toxic" in low) or ("ice" in low) or ("acid" in low)
			if not is_water_dir and not is_water_name:
				continue
			if seen_files.has(low):
				continue
			seen_files[low] = true
			var full_path := dir_path.path_join(fname)
			var tint := Color(0.55, 0.85, 0.90, 0.82)
			var deep := Color(0.10, 0.25, 0.32, 0.92)
			if "lava" in low:
				tint = Color(1.0, 0.55, 0.25, 0.92)
				deep = Color(0.35, 0.10, 0.05, 0.96)
			elif "toxic" in low or "acid" in low:
				tint = Color(0.48, 0.80, 0.30, 0.86)
				deep = Color(0.12, 0.28, 0.08, 0.94)
			elif "ice" in low:
				tint = Color(0.78, 0.92, 1.0, 0.88)
				deep = Color(0.38, 0.56, 0.70, 0.92)
			var entry := {
				"id": "tex:" + low,
				"label": "Game Texture · %s" % fname,
				"shallow": tint,
				"deep": deep,
				"wave_speed": 0.28,
				"uv_scale": 0.03125,
				"texture_path": full_path,
				"adapter": adapter,
			}
			_surface_entries.append(entry)
			surface_option.add_item(String(entry["label"]))
	var select_idx := 0
	if not prev_id.is_empty():
		for i in _surface_entries.size():
			if String(_surface_entries[i].get("id", "")) == prev_id:
				select_idx = i
				break
	if surface_option.item_count > 0:
		surface_option.select(select_idx)
	_rebuilding_appearance = false


func _on_surface_selected() -> void:
	if _rebuilding_appearance:
		return
	var entry := current_surface_entry()
	_rebuilding_appearance = true
	uv_scale_field.set_value_no_signal(float(entry.get("uv_scale", 0.03125)))
	wave_speed_field.set_value_no_signal(float(entry.get("wave_speed", 0.35)))
	_rebuilding_appearance = false
	_emit_appearance()


func current_surface_entry() -> Dictionary:
	if _surface_entries.is_empty():
		return BUILTIN_PRESETS[0]
	return _surface_entries[clampi(surface_option.selected, 0, _surface_entries.size() - 1)]


func current_appearance() -> Dictionary:
	var entry := current_surface_entry()
	var tex_path := String(entry.get("texture_path", ""))
	var tex_obj: ImageTexture = null
	var tex_warning := ""
	if not tex_path.is_empty():
		if _texture_cache.has(tex_path):
			tex_obj = _texture_cache[tex_path]
		else:
			var adapter := String(entry.get("adapter", _adapter_path))
			if tex_path.get_extension().to_lower() == "dds" and (adapter.is_empty() or not FileAccess.file_exists(adapter)):
				tex_warning = "DDS preview adapter missing; falling back to tinted procedural water."
			else:
				var img := NativeAssets.read_image(adapter, tex_path)
				if img != null and not img.is_empty():
					tex_obj = ImageTexture.create_from_image(img)
					_texture_cache[tex_path] = tex_obj
				else:
					tex_warning = "Could not decode %s; using procedural water fallback." % tex_path.get_file()
	return {
		"id": String(entry.get("id", "clear")),
		"label": String(entry.get("label", "Procedural · Clear Water")),
		"shallow": entry.get("shallow", Color(0.30, 0.64, 0.70, 0.78)),
		"deep": entry.get("deep", Color(0.05, 0.20, 0.28, 0.90)),
		"uv_scale": uv_scale_field.value,
		"opacity": opacity_field.value,
		"wave_speed": wave_speed_field.value,
		"texture": tex_obj,
		"texture_path": tex_path,
		"warning": tex_warning,
		"show_outline": show_outline_check.button_pressed,
	}


func _emit_appearance() -> void:
	if _rebuilding_appearance:
		return
	var settings := current_appearance()
	appearance_changed.emit(settings)
	if not String(settings.get("warning", "")).is_empty():
		visibility_note.text = "[NOTE] " + String(settings["warning"])
	else:
		update_visibility_diagnostic()


func set_painting(enabled: bool) -> void:
	paint_toggle.set_pressed_no_signal(enabled)
	painting_changed.emit()


func refresh_layers() -> void:
	if document == null:
		return
	var selected := layer_button.selected
	layer_button.clear()
	for layer in document.WATER_LAYERS:
		layer_button.add_item("L%d · %.1f m (%d)" % [layer + 1, document.water_layer_height(layer), document.water_cover_count(layer)])
	layer_button.select(clampi(selected, 0, layer_button.item_count - 1))
	update_visibility_diagnostic()


func choose_layer() -> void:
	if document == null:
		return
	elevation.set_value_no_signal(document.water_layer_height(current_layer()))
	message.text = "Left drag paints layer %d coverage in both views. Shift erases." % (current_layer() + 1)
	update_visibility_diagnostic()


func layer_terrain_height_range(layer: int) -> Vector2:
	if document == null or document.package == null or document.package.terrain == null or document.package.water == null:
		return Vector2(NAN, NAN)
	var terrain := document.package.terrain
	var water := document.package.water
	var cover := document.water_effective_cover(layer)
	if cover.is_empty():
		return Vector2(terrain.min_height, terrain.max_height)
	var lo := INF
	var hi := -INF
	var row := terrain.dimensions.x
	for block_v in cover:
		var block := int(block_v)
		var bx := (block % water.width) * document.WATER_BLOCK
		var bz := (block / water.width) * document.WATER_BLOCK
		var sx := clampi(bx + document.WATER_BLOCK / 2, 0, terrain.dimensions.x - 1)
		var sz := clampi(bz + document.WATER_BLOCK / 2, 0, terrain.dimensions.y - 1)
		var h := terrain.heights[sz * row + sx]
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return Vector2(lo, hi) if is_finite(lo) else Vector2(terrain.min_height, terrain.max_height)


func update_visibility_diagnostic() -> void:
	if document == null or document.package == null or document.package.water == null:
		visibility_note.text = ""
		return
	var layer := current_layer()
	var count := document.water_cover_count(layer)
	var h := document.water_layer_height(layer)
	if count == 0:
		visibility_note.text = "Layer %d has 0 covered blocks. Paint coverage (or pick a covered layer) to see water." % (layer + 1)
		return
	var span := layer_terrain_height_range(layer)
	if is_finite(span.x) and h <= span.x:
		visibility_note.text = "[WARN] Layer %d sits at %.1f m — below terrain (%.1f–%.1f m), so terrain occludes it in 3D. Click 'Raise Above Terrain' or raise Elevation." % [layer + 1, h, span.x, span.y]
	else:
		visibility_note.text = "Layer %d visible: %d block(s) at %.1f m (terrain %.1f–%.1f m)." % [layer + 1, count, h, span.x, span.y]


func raise_above_terrain() -> void:
	if document == null or document.package == null or document.package.water == null:
		return
	var layer := current_layer()
	var span := layer_terrain_height_range(layer)
	var target_h := snappedf((span.x + 2.0) if is_finite(span.x) else (document.package.terrain.min_height + 2.0), 0.1)
	elevation.set_value_no_signal(target_h)
	apply_elevation()


func apply_elevation() -> void:
	if document == null:
		return
	var layer := current_layer()
	if not document.set_water_height(layer, elevation.value):
		message.text = document.error
		return
	updated.emit("Water layer %d elevation set to %.1f m." % [layer + 1, elevation.value])
	refresh_layers()


func current_layer() -> int:
	return maxi(0, layer_button.selected)


func radius_m() -> float:
	return radius.value


func painting() -> bool:
	return paint_toggle.button_pressed and document != null and document.package != null and document.package.water != null
