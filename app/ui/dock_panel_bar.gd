extends HBoxContainer
## Compact Cinema 4D / Houdini-style Dock Panel Title Bar (T-80).
##
## Gives any registered dock panel a drag grip (⋮⋮) for magnetic docking,
## a one-click Undock/Float button (↗), and a Dock menu (▾ / RMB) to dock into
## any workspace zone or combine as tabs.

const DockLayout := preload("res://ui/dock_layout.gd")

signal drag_started(panel_id: String, title: String, global_pos: Vector2)
signal drag_moved(panel_id: String, global_pos: Vector2)
signal drag_ended(panel_id: String, global_pos: Vector2)
signal float_requested(panel_id: String)
signal dock_zone_requested(panel_id: String, zone_id: String)
signal reset_layout_requested

var panel_id := ""
var panel_title := ""
var grip_label := Label.new()
var title_label := Label.new()
var float_btn := Button.new()
var dock_menu_btn := MenuButton.new()
var _context_menu := PopupMenu.new()
var _press_active := false
var _dragging := false
var _press_pos := Vector2.ZERO


func _init(p_id: String = "", p_title: String = "") -> void:
	panel_id = p_id
	panel_title = p_title


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Drag to dock magnetically into any zone or outside to float; right-click for Dock menu"

	grip_label.text = "::"
	grip_label.tooltip_text = "Drag panel header to dock or undock"
	grip_label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(grip_label)

	title_label.text = panel_title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(title_label)

	float_btn.text = "^"
	float_btn.custom_minimum_size = Vector2(22, 0)
	float_btn.tooltip_text = "Undock / Float '%s' into an independent movable window" % panel_title
	float_btn.pressed.connect(func(): float_requested.emit(panel_id))
	add_child(float_btn)

	dock_menu_btn.text = "v"
	dock_menu_btn.flat = false
	dock_menu_btn.custom_minimum_size = Vector2(22, 0)
	dock_menu_btn.tooltip_text = "Dock '%s' into any workspace zone or combine as tab" % panel_title
	_populate_menu(dock_menu_btn.get_popup())
	add_child(dock_menu_btn)

	_populate_menu(_context_menu)
	add_child(_context_menu)


func set_title_text(text: String) -> void:
	panel_title = text
	title_label.text = text
	float_btn.tooltip_text = "Undock / Float '%s' into an independent movable window" % text
	dock_menu_btn.tooltip_text = "Dock '%s' into any workspace zone or combine as tab" % text


func _populate_menu(pop: PopupMenu) -> void:
	pop.clear()
	var items := [
		["Dock: Left Top (Tabs)", DockLayout.ZONE_LEFT_TOP],
		["Dock: Left Bottom", DockLayout.ZONE_LEFT_BOTTOM],
		["Dock: Center Primary", DockLayout.ZONE_CENTER_PRIMARY],
		["Dock: Center Secondary", DockLayout.ZONE_CENTER_SECONDARY],
		["Dock: Right Top", DockLayout.ZONE_RIGHT_TOP],
		["Dock: Right Bottom", DockLayout.ZONE_RIGHT_BOTTOM],
		["Dock: Bottom Drawer", DockLayout.ZONE_BOTTOM],
	]
	for i in items.size():
		pop.add_item(String(items[i][0]), i)
		pop.set_item_metadata(i, String(items[i][1]))
	pop.add_separator()
	pop.add_item("Undock / Float Window", 100)
	pop.add_item("Reset All Docks", 101)
	if not pop.id_pressed.is_connected(_on_menu_id):
		pop.id_pressed.connect(_on_menu_id.bind(pop))


func _on_menu_id(id: int, pop: PopupMenu) -> void:
	if id == 100:
		float_requested.emit(panel_id)
		return
	if id == 101:
		reset_layout_requested.emit()
		return
	var idx := pop.get_item_index(id)
	if idx >= 0:
		var zone := String(pop.get_item_metadata(idx))
		if not zone.is_empty():
			dock_zone_requested.emit(panel_id, zone)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_context_menu.position = DisplayServer.mouse_get_position()
			_context_menu.popup()
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press_active = true
				_dragging = false
				_press_pos = get_global_mouse_position()
				accept_event()
			else:
				if _dragging:
					_dragging = false
					drag_ended.emit(panel_id, get_global_mouse_position())
				_press_active = false
				accept_event()
	elif event is InputEventMouseMotion and _press_active:
		var gp := get_global_mouse_position()
		if not _dragging and gp.distance_to(_press_pos) >= 6.0:
			_dragging = true
			drag_started.emit(panel_id, panel_title, gp)
		elif _dragging:
			drag_moved.emit(panel_id, gp)
		accept_event()
