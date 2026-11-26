extends PanelContainer
## Drop-target host for Cinema 4D-style draggable tool palettes (Top/Left/Right/Bottom).
##
## In normal mode renders flat/invisible when empty; in Edit Mode or while a
## palette_group drag is active, highlights as a crisp 2px Golden Default drop slot
## so users can drag any palette strip into Top, Left, Right, or Bottom directly.

signal palette_dropped_in_zone(palette_id: String, dock_zone: String)

var dock_zone := "top"
var palette: Dictionary = {}
var edit_mode := false
var content_box: Container
var hint_label := Label.new()


func _init(zone: String = "top") -> void:
	dock_zone = zone


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var is_side := dock_zone in ["left", "right"]
	if is_side:
		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_theme_constant_override("separation", 4)
		content_box = vbox
	else:
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 2)
		content_box = flow
	add_child(content_box)
	hint_label.text = "[Drop Palette -> %s]" % dock_zone.capitalize()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.visible = false
	content_box.add_child(hint_label)
	_refresh_style()


func clear_strips() -> void:
	for ch in content_box.get_children():
		if ch != hint_label:
			content_box.remove_child(ch)
			ch.queue_free()
	_refresh_style()


func add_strip(strip: Control) -> void:
	content_box.add_child(strip)
	_refresh_style()


func strip_count() -> int:
	var n := 0
	for ch in content_box.get_children():
		if ch != hint_label:
			n += 1
	return n


func set_edit_mode(on: bool, colors: Dictionary = {}) -> void:
	edit_mode = on
	if not colors.is_empty():
		palette = colors
	_refresh_style()


func _refresh_style() -> void:
	var has_strips := strip_count() > 0
	hint_label.visible = edit_mode and not has_strips
	visible = has_strips or edit_mode
	if edit_mode:
		var sb := StyleBoxFlat.new()
		sb.bg_color = palette.get("compareBack", Color("#1C1812"))
		sb.border_color = palette.get("accentTeal", Color("#529FA8"))
		sb.set_border_width_all(1)
		sb.set_content_margin_all(2)
		add_theme_stylebox_override("panel", sb)
	else:
		var empty_sb := StyleBoxEmpty.new()
		add_theme_stylebox_override("panel", empty_sb)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and String((data as Dictionary).get("kind", "")) == "palette_group"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if data is Dictionary and String((data as Dictionary).get("kind", "")) == "palette_group":
		palette_dropped_in_zone.emit(String((data as Dictionary).get("palette_id", "")), dock_zone)
