extends Control
## Cinema 4D / Houdini / Blender-style live Magnetic Dock Drop Overlay (T-80).
##
## Draws crisp 2px Golden Default magnetic snap zones over live dock targets
## during a panel drag, with zero blur, rounded corners, gradients or animations.

var palette: Dictionary = {}
var active := false
var dragging_title := ""
var targets: Array[Dictionary] = [] # [{"zone", "label", "rect", "mode": "dock"|"tab"|"float"}]
var hovered_index := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 100


func begin_drag(panel_title: String, drop_targets: Array[Dictionary]) -> void:
	dragging_title = panel_title
	targets = drop_targets
	hovered_index = -1
	active = true
	visible = true
	queue_redraw()


func update_pointer(global_pos: Vector2) -> Dictionary:
	if not active:
		return {}
	var local_pos := global_pos - global_position
	var best := -1
	for i in targets.size():
		var r: Rect2 = targets[i]["rect"]
		if r.has_point(local_pos):
			best = i
			break
	if best != hovered_index:
		hovered_index = best
		queue_redraw()
	if best >= 0 and best < targets.size():
		return targets[best]
	return {"zone": "floating", "label": "Float Window", "mode": "float", "rect": Rect2(local_pos - Vector2(60, 14), Vector2(120, 28))}


func end_drag() -> void:
	active = false
	hovered_index = -1
	targets.clear()
	visible = false
	queue_redraw()


func _draw() -> void:
	if not active:
		return
	var hi: Color = palette.get("borderHighlight", Color("#F0D060"))
	var teal: Color = palette.get("accentTeal", Color("#529FA8"))
	var bg: Color = palette.get("surface", Color("#322C22"))
	var fg: Color = palette.get("textPrimary", Color("#E8DCC4"))
	var font := get_theme_default_font()
	var font_sz := 12
	for i in targets.size():
		var t: Dictionary = targets[i]
		var r: Rect2 = t["rect"]
		var is_hov := (i == hovered_index)
		var border_col := hi if is_hov else teal
		if is_hov:
			# Flat solid Golden Default highlight bar + crisp 2px border (no translucent blur)
			draw_rect(r, border_col, false, 2.0)
			var tag_rect := Rect2(r.position + Vector2(4, 4), Vector2(minf(r.size.x - 8, 220.0), 22.0))
			draw_rect(tag_rect, bg, true)
			draw_rect(tag_rect, hi, false, 2.0)
			if font != null:
				draw_string(font, tag_rect.position + Vector2(6, 15),
					"%s -> %s" % [dragging_title, String(t["label"])],
					HORIZONTAL_ALIGNMENT_LEFT, tag_rect.size.x - 10, font_sz, hi)
		else:
			draw_rect(r, border_col, false, 1.0)
			var small_tag := Rect2(r.position + Vector2(3, 3), Vector2(minf(r.size.x - 6, 140.0), 18.0))
			draw_rect(small_tag, bg, true)
			draw_rect(small_tag, border_col, false, 1.0)
			if font != null:
				draw_string(font, small_tag.position + Vector2(4, 13), String(t["label"]),
					HORIZONTAL_ALIGNMENT_LEFT, small_tag.size.x - 8, 10, fg)
