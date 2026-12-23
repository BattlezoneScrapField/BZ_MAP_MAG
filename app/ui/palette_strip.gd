extends PanelContainer
## Cinema 4D-style Draggable & Directly Editable Palette Strip (T-80).
##
## Renders a command palette group (built-in or user-defined) with:
## - Drag grip (`::`) to drag the group between Top / Left / Right / Bottom / Floating
##   zones or reorder groups within a zone
## - RMB context menu: Edit Mode, Add Command, Remove Button, Layout (Row/Col/Grid),
##   Size (Compact/Normal/Large), Dock Zone, New Palette, Palette Manager, Reset
## - Explicit Edit Mode: Golden Default highlight border, direct drag-reorder of buttons
##   within or across palettes, inline `×` remove per button, and `+` add button.

const CommandRegistry := preload("res://ui/command_registry.gd")

const MAX_ROW_WIDTH := 640.0

signal edit_mode_toggled(enabled: bool)
signal palette_moved_to_dock(palette_id: String, dock_zone: String)
signal palette_layout_changed(palette_id: String, layout_mode: String)
signal palette_size_changed(palette_id: String, size_mode: String)
signal palette_add_command_requested(palette_id: String)
signal palette_remove_command_requested(palette_id: String, slot_index: int)
signal palette_reorder_command_requested(src_palette_id: String, src_slot: int, dst_palette_id: String, dst_slot: int)
signal palette_new_requested
signal palette_delete_requested(palette_id: String)
signal palette_manager_requested
signal palette_reset_requested
signal palette_group_reordered(src_palette_id: String, dst_palette_id: String)

var registry: CommandRegistry
var palette_id := ""
var palette_data: Dictionary = {}
var theme_palette: Dictionary = {}
var edit_mode := false
var is_builtin := false
var buttons: Array[Button] = []

var grip_label := Label.new()
var _content_host: Control
var _ctx_menu := PopupMenu.new()
var _ctx_slot := -1


func build(reg: CommandRegistry, pal: Dictionary, in_edit_mode: bool, builtin: bool = false, colors: Dictionary = {}) -> Array[Button]:
	registry = reg
	palette_data = pal
	palette_id = String(pal.get("id", "custom"))
	if not colors.is_empty():
		theme_palette = colors
	edit_mode = in_edit_mode
	is_builtin = builtin
	buttons.clear()
	name = "UserPalette_" + palette_id

	for ch in get_children():
		if ch != _ctx_menu:
			remove_child(ch)
			ch.queue_free()
	if _ctx_menu.get_parent() != self:
		add_child(_ctx_menu)
		_ctx_menu.id_pressed.connect(_on_ctx_id_pressed)

	var layout_mode := String(pal.get("layout", "row"))
	var size_mode := String(pal.get("size", "normal"))
	var sep := 2 if size_mode == "compact" else 4

	var root_box: BoxContainer = VBoxContainer.new() if layout_mode == "column" else HBoxContainer.new()
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_box.add_theme_constant_override("separation", sep)
	add_child(root_box)

	var hdr_box: BoxContainer = HBoxContainer.new()
	hdr_box.add_theme_constant_override("separation", 3)
	hdr_box.mouse_filter = Control.MOUSE_FILTER_STOP
	hdr_box.tooltip_text = "Drag '::' to move palette '%s' to Top/Left/Right/Bottom or reorder; Right-click to customize or toggle Edit Mode" % String(pal.get("name", "Palette"))
	hdr_box.gui_input.connect(_on_header_gui_input)
	root_box.add_child(hdr_box)

	grip_label = Label.new()
	grip_label.text = "::"
	grip_label.mouse_filter = Control.MOUSE_FILTER_PASS
	hdr_box.add_child(grip_label)

	var title_lbl := Label.new()
	title_lbl.text = String(pal.get("name", "Palette"))
	title_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	hdr_box.add_child(title_lbl)

	if layout_mode == "column":
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", sep)
		_content_host = col
	elif layout_mode == "grid":
		var grid := GridContainer.new()
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 3)
		grid.add_theme_constant_override("v_separation", 3)
		_content_host = grid
	else:
		var row := HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", sep)
		row.add_theme_constant_override("v_separation", sep)
		_content_host = row
	root_box.add_child(_content_host)
	if layout_mode == "row":
		_keep_in_one_row.call_deferred(_content_host)

	var min_h := 20 if size_mode == "compact" else (30 if size_mode == "large" else 24)
	var cmds: Array = pal.get("commands", [])
	for slot_idx in cmds.size():
		var cid := String(cmds[slot_idx])
		var cmd := reg.get_command(cid) if reg != null else {}
		var btn := _make_cmd_button(cid, cmd, slot_idx, min_h)
		if edit_mode:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 1)
			cell.add_child(btn)
			var del_btn := Button.new()
			del_btn.text = "x"
			del_btn.custom_minimum_size = Vector2(18, min_h)
			del_btn.tooltip_text = "Remove '%s' from palette '%s'" % [btn.text, String(pal.get("name", ""))]
			del_btn.pressed.connect(func(): palette_remove_command_requested.emit(palette_id, slot_idx))
			cell.add_child(del_btn)
			_content_host.add_child(cell)
		else:
			_content_host.add_child(btn)
		buttons.append(btn)

	if edit_mode:
		var add_btn := Button.new()
		add_btn.text = "+ Add"
		add_btn.custom_minimum_size.y = min_h
		add_btn.tooltip_text = "Add a command to palette '%s'" % String(pal.get("name", ""))
		add_btn.pressed.connect(func(): palette_add_command_requested.emit(palette_id))
		_content_host.add_child(add_btn)

	_apply_edit_frame()
	return buttons


func _make_cmd_button(cid: String, cmd: Dictionary, slot_idx: int, min_h: int) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size.y = min_h
	btn.set_meta("command_id", cid)
	btn.set_meta("palette_id", palette_id)
	btn.set_meta("slot_index", slot_idx)
	if cmd.is_empty():
		btn.text = "[?] " + cid
		btn.tooltip_text = "Unknown or unavailable command '%s' (disabled placeholder)" % cid
		btn.disabled = true
	else:
		btn.text = String(cmd["label"])
		var sc := String(cmd.get("shortcut", ""))
		var base_tip := String(cmd["tooltip"])
		var suffix := (" (%s)" % sc) if not sc.is_empty() and not base_tip.contains(sc) else ""
		btn.tooltip_text = "%s%s%s" % [
			base_tip,
			suffix,
			"\n[Edit Mode: drag to reorder, x to remove]" if edit_mode else "\nRight-click to edit palette"]
		btn.toggle_mode = (cmd.get("active_check", Callable()) as Callable).is_valid()
		btn.disabled = (not edit_mode) and (not registry.is_command_enabled(cid))
		if btn.toggle_mode:
			btn.set_pressed_no_signal(registry.is_command_active(cid))
		btn.pressed.connect(func():
			if not edit_mode and registry != null:
				registry.execute(cid))
	btn.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			_open_context_menu(slot_idx)
			btn.accept_event())
	btn.set_drag_forwarding(
		func(at_pos: Vector2) -> Variant:
			if not edit_mode:
				return null
			var preview := Label.new()
			preview.text = "[Move: %s]" % btn.text
			btn.set_drag_preview(preview)
			return {"kind": "palette_button", "palette_id": palette_id, "slot": slot_idx, "command_id": cid},
		func(_at_pos: Vector2, data: Variant) -> bool:
			return data is Dictionary and String((data as Dictionary).get("kind", "")) in ["palette_button", "palette_group"],
		func(_at_pos: Vector2, data: Variant) -> void:
			if not (data is Dictionary):
				return
			var d: Dictionary = data
			var kind := String(d.get("kind", ""))
			if kind == "palette_button":
				palette_reorder_command_requested.emit(String(d["palette_id"]), int(d["slot"]), palette_id, slot_idx)
			elif kind == "palette_group":
				palette_group_reordered.emit(String(d["palette_id"]), palette_id)
	)
	return btn


## A flow asks for the width of one button only, so every strip stood upright. It
## asks for one row now, unless that is too wide for the side of a window.
func _keep_in_one_row(row: Control) -> void:
	if not is_instance_valid(row) or String(palette_data.get("dock", "top")) in ["left", "right"]:
		return
	var width := 0.0
	for child in row.get_children():
		if child is Control:
			width += (child as Control).get_combined_minimum_size().x + row.get_theme_constant("h_separation")
	row.custom_minimum_size.x = minf(width, MAX_ROW_WIDTH)


func _apply_edit_frame() -> void:
	if edit_mode:
		var sb := StyleBoxFlat.new()
		sb.bg_color = theme_palette.get("surface", Color("#2C261E"))
		sb.border_color = theme_palette.get("borderHighlight", Color("#F0D060"))
		sb.set_border_width_all(2)
		sb.set_content_margin_all(3)
		add_theme_stylebox_override("panel", sb)
	else:
		remove_theme_stylebox_override("panel")


func _get_drag_data(_at_position: Vector2) -> Variant:
	var preview := Label.new()
	preview.text = "[Palette: %s]" % String(palette_data.get("name", palette_id))
	set_drag_preview(preview)
	return {"kind": "palette_group", "palette_id": palette_id}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and String((data as Dictionary).get("kind", "")) in ["palette_group", "palette_button"]


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var kind := String(d.get("kind", ""))
	if kind == "palette_group":
		palette_group_reordered.emit(String(d["palette_id"]), palette_id)
	elif kind == "palette_button":
		var dst_slot := (palette_data.get("commands", []) as Array).size()
		palette_reorder_command_requested.emit(String(d["palette_id"]), int(d["slot"]), palette_id, dst_slot)


func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_open_context_menu(-1)
		accept_event()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_open_context_menu(-1)
		accept_event()


func _open_context_menu(slot_idx: int) -> void:
	_ctx_slot = slot_idx
	_ctx_menu.clear()
	_ctx_menu.add_check_item("Edit Palettes Mode", 1)
	_ctx_menu.set_item_checked(_ctx_menu.get_item_index(1), edit_mode)
	_ctx_menu.add_item("Add Command to Palette…", 2)
	if slot_idx >= 0:
		_ctx_menu.add_item("Remove This Button", 3)
	_ctx_menu.add_separator()
	_ctx_menu.add_item("Dock: Top", 10)
	_ctx_menu.add_item("Dock: Left", 11)
	_ctx_menu.add_item("Dock: Right", 12)
	_ctx_menu.add_item("Dock: Bottom", 13)
	_ctx_menu.add_item("Undock / Float Window", 14)
	_ctx_menu.add_separator()
	_ctx_menu.add_item("Layout: Row", 20)
	_ctx_menu.add_item("Layout: Column", 21)
	_ctx_menu.add_item("Layout: Grid", 22)
	_ctx_menu.add_separator()
	_ctx_menu.add_item("Size: Compact", 30)
	_ctx_menu.add_item("Size: Normal", 31)
	_ctx_menu.add_item("Size: Large", 32)
	_ctx_menu.add_separator()
	_ctx_menu.add_item("New Palette…", 40)
	if not is_builtin:
		_ctx_menu.add_item("Delete Palette", 41)
	_ctx_menu.add_item("Open Palette Manager", 42)
	_ctx_menu.add_item("Reset Palettes to Defaults", 43)
	_ctx_menu.position = DisplayServer.mouse_get_position()
	_ctx_menu.popup()


func _on_ctx_id_pressed(id: int) -> void:
	match id:
		1:
			edit_mode_toggled.emit(not edit_mode)
		2:
			palette_add_command_requested.emit(palette_id)
		3:
			if _ctx_slot >= 0:
				palette_remove_command_requested.emit(palette_id, _ctx_slot)
		10:
			palette_moved_to_dock.emit(palette_id, "top")
		11:
			palette_moved_to_dock.emit(palette_id, "left")
		12:
			palette_moved_to_dock.emit(palette_id, "right")
		13:
			palette_moved_to_dock.emit(palette_id, "bottom")
		14:
			palette_moved_to_dock.emit(palette_id, "float")
		20:
			palette_layout_changed.emit(palette_id, "row")
		21:
			palette_layout_changed.emit(palette_id, "column")
		22:
			palette_layout_changed.emit(palette_id, "grid")
		30:
			palette_size_changed.emit(palette_id, "compact")
		31:
			palette_size_changed.emit(palette_id, "normal")
		32:
			palette_size_changed.emit(palette_id, "large")
		40:
			palette_new_requested.emit()
		41:
			palette_delete_requested.emit(palette_id)
		42:
			palette_manager_requested.emit()
		43:
			palette_reset_requested.emit()
