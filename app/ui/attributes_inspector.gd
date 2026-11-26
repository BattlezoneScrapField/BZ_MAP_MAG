extends PanelContainer
## Right-hand docked Attributes / Inspector host.
## Routes contexts without creating popup Windows or recreating heavy panels.

const WorkspaceState := preload("res://ui/workspace_state.gd")
const DockLayout := preload("res://ui/dock_layout.gd")

signal close_requested
signal context_picked(context_id: int)
signal drag_started(panel_id: String, title: String, global_pos: Vector2)
signal drag_moved(panel_id: String, global_pos: Vector2)
signal drag_ended(panel_id: String, global_pos: Vector2)
signal float_requested
signal dock_zone_requested(zone_id: String)
signal reset_layout_requested

var state: WorkspaceState
var hdr := HBoxContainer.new()
var grip_label := Label.new()
var header_label := Label.new()
var pin_button := Button.new()
var float_button := Button.new()
var dock_menu_button := MenuButton.new()
var close_button := Button.new()
var scroll := ScrollContainer.new()
var host_stack := VBoxContainer.new()
var empty_label := Label.new()
var panels: Dictionary = {} # int(InspectorContext) -> Control
var active_context: int = WorkspaceState.InspectorContext.NONE
var _ctx_menu := PopupMenu.new()
var _press_active := false
var _dragging := false
var _press_pos := Vector2.ZERO


func _ready() -> void:
	custom_minimum_size.x = 224
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 4)
	add_child(outer)

	hdr.add_theme_constant_override("separation", 3)
	hdr.mouse_filter = Control.MOUSE_FILTER_STOP
	hdr.tooltip_text = "Drag Attributes header to dock magnetically or float; right-click for Dock menu"
	hdr.gui_input.connect(_on_hdr_gui_input)
	outer.add_child(hdr)

	grip_label.text = "::"
	grip_label.mouse_filter = Control.MOUSE_FILTER_PASS
	hdr.add_child(grip_label)

	header_label.text = "Attributes"
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header_label.mouse_filter = Control.MOUSE_FILTER_PASS
	hdr.add_child(header_label)

	pin_button.text = "Pin"
	pin_button.toggle_mode = true
	pin_button.tooltip_text = "Pin current Attributes context so viewport selection does not replace it"
	pin_button.toggled.connect(func(on: bool):
		if state != null:
			state.set_pinned(on))
	hdr.add_child(pin_button)

	float_button.text = "^"
	float_button.custom_minimum_size = Vector2(22, 0)
	float_button.tooltip_text = "Undock / Float Attributes into an independent movable window"
	float_button.pressed.connect(func(): float_requested.emit())
	hdr.add_child(float_button)

	dock_menu_button.text = "v"
	dock_menu_button.flat = false
	dock_menu_button.custom_minimum_size = Vector2(22, 0)
	dock_menu_button.tooltip_text = "Dock Attributes into any workspace zone or float"
	_populate_dock_menu(dock_menu_button.get_popup())
	hdr.add_child(dock_menu_button)

	close_button.text = "×"
	close_button.tooltip_text = "Hide Attributes Inspector"
	close_button.pressed.connect(func(): close_requested.emit())
	hdr.add_child(close_button)

	_populate_dock_menu(_ctx_menu)
	add_child(_ctx_menu)

	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer.add_child(scroll)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["top", "bottom", "left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 4)
	scroll.add_child(pad)

	host_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_stack.add_theme_constant_override("separation", 4)
	pad.add_child(host_stack)

	empty_label.text = "Select a tool, object, path or layer to inspect attributes."
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host_stack.add_child(empty_label)


func bind_state(ws: WorkspaceState) -> void:
	state = ws
	state.inspector_context_changed.connect(show_context)
	state.pin_changed.connect(func(on: bool): pin_button.set_pressed_no_signal(on))
	pin_button.set_pressed_no_signal(state.pinned_inspector)
	show_context(state.active_inspector_context)


func register_panel(context_id: int, panel: Control) -> void:
	panels[context_id] = panel
	if panel.get_parent() != host_stack:
		if panel.get_parent() != null:
			panel.get_parent().remove_child(panel)
		host_stack.add_child(panel)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.visible = (context_id == active_context)
	_sync_empty_state()


func show_context(context_id: int) -> void:
	active_context = context_id
	var label_str: String = String(WorkspaceState.CONTEXT_LABELS.get(context_id, "Attributes"))
	header_label.text = "Attributes · " + label_str if context_id != WorkspaceState.InspectorContext.NONE else "Attributes"
	header_label.tooltip_text = header_label.text
	for key_v in panels:
		var key := int(key_v)
		var ctrl: Control = panels[key]
		if is_instance_valid(ctrl):
			ctrl.visible = (key == context_id)
	_sync_empty_state()
	scroll.scroll_vertical = 0


func current_panel() -> Control:
	return panels.get(active_context, null)


func _sync_empty_state() -> void:
	var has_active: bool = panels.has(active_context) and is_instance_valid(panels[active_context])
	empty_label.visible = not has_active


func _populate_dock_menu(pop: PopupMenu) -> void:
	pop.clear()
	var items := [
		["Dock: Left Top (Tabs)", DockLayout.ZONE_LEFT_TOP],
		["Dock: Left Bottom", DockLayout.ZONE_LEFT_BOTTOM],
		["Dock: Center Primary", DockLayout.ZONE_CENTER_PRIMARY],
		["Dock: Center Secondary", DockLayout.ZONE_CENTER_SECONDARY],
		["Dock: Right Top (Default)", DockLayout.ZONE_RIGHT_TOP],
		["Dock: Right Bottom", DockLayout.ZONE_RIGHT_BOTTOM],
	]
	for i in items.size():
		pop.add_item(String(items[i][0]), i)
		pop.set_item_metadata(i, String(items[i][1]))
	pop.add_separator()
	pop.add_item("Undock / Float Window", 100)
	pop.add_item("Reset All Docks", 101)
	if not pop.id_pressed.is_connected(_on_dock_menu_id):
		pop.id_pressed.connect(_on_dock_menu_id.bind(pop))


func _on_dock_menu_id(id: int, pop: PopupMenu) -> void:
	if id == 100:
		float_requested.emit()
		return
	if id == 101:
		reset_layout_requested.emit()
		return
	var idx := pop.get_item_index(id)
	if idx >= 0:
		var z := String(pop.get_item_metadata(idx))
		if not z.is_empty():
			dock_zone_requested.emit(z)


func _on_hdr_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_ctx_menu.position = DisplayServer.mouse_get_position()
			_ctx_menu.popup()
			hdr.accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press_active = true
				_dragging = false
				_press_pos = get_global_mouse_position()
				hdr.accept_event()
			else:
				if _dragging:
					_dragging = false
					drag_ended.emit("attributes", get_global_mouse_position())
				_press_active = false
				hdr.accept_event()
	elif event is InputEventMouseMotion and _press_active:
		var gp := get_global_mouse_position()
		if not _dragging and gp.distance_to(_press_pos) >= 6.0:
			_dragging = true
			drag_started.emit("attributes", "Attributes", gp)
		elif _dragging:
			drag_moved.emit("attributes", gp)
		hdr.accept_event()
