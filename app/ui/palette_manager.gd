extends VBoxContainer
## Docked Cinema 4D-style Palette Manager (SAIHANDOFF-2 W7: R19).
##
## Lets users create, rename, delete, style and reorder custom tool palettes bound
## exclusively to audited CommandRegistry command IDs, plus safe JSON import/export
## and Reset to Defaults. Zero modal windows; unknown IDs stay disabled placeholders.

const CommandRegistry := preload("res://ui/command_registry.gd")

signal status_message(text: String)
signal palettes_updated

var registry: CommandRegistry
var palette_option := OptionButton.new()
var new_btn := Button.new()
var rename_btn := Button.new()
var delete_btn := Button.new()
var reset_btn := Button.new()
var palette_name_edit := LineEdit.new()
var dock_option := OptionButton.new()
var layout_option := OptionButton.new()
var size_option := OptionButton.new()
var visible_check := CheckBox.new()
var palette_cmds_list := ItemList.new()
var move_up_btn := Button.new()
var move_dn_btn := Button.new()
var remove_cmd_btn := Button.new()
var cmd_search := LineEdit.new()
var cmd_category := OptionButton.new()
var cmd_catalog_list := ItemList.new()
var add_cmd_btn := Button.new()
var json_edit := TextEdit.new()
var export_json_btn := Button.new()
var import_json_btn := Button.new()
var status_label := Label.new()

var _rebuilding := false
var _selected_palette_id := ""
var _filtered_commands: Array[Dictionary] = []


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)

	var hdr := Label.new()
	hdr.text = "Palette Manager (Custom Toolbars)"
	add_child(hdr)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 4)
	add_child(top_row)
	palette_option.fit_to_longest_item = false
	palette_option.clip_text = true
	palette_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette_option.item_selected.connect(_on_palette_selected)
	top_row.add_child(palette_option)
	new_btn.text = "New"
	new_btn.pressed.connect(create_palette_from_field)
	top_row.add_child(new_btn)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 4)
	add_child(name_row)
	palette_name_edit.placeholder_text = "Palette name…"
	palette_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(palette_name_edit)
	rename_btn.text = "Rename"
	rename_btn.pressed.connect(rename_selected_palette)
	name_row.add_child(rename_btn)
	delete_btn.text = "Delete"
	delete_btn.pressed.connect(delete_selected_palette)
	name_row.add_child(delete_btn)

	var style_grid := GridContainer.new()
	style_grid.columns = 2
	style_grid.add_theme_constant_override("h_separation", 4)
	style_grid.add_theme_constant_override("v_separation", 3)
	add_child(style_grid)
	_add_opt_row(style_grid, "Dock", dock_option, ["top", "left", "right", "bottom", "float"])
	_add_opt_row(style_grid, "Layout", layout_option, ["row", "column", "grid"])
	_add_opt_row(style_grid, "Size", size_option, ["compact", "normal", "large"])
	visible_check.text = "Visible"
	visible_check.button_pressed = true
	visible_check.toggled.connect(func(_on: bool): _apply_style())
	style_grid.add_child(visible_check)
	reset_btn.text = "Reset Defaults"
	reset_btn.pressed.connect(reset_defaults)
	style_grid.add_child(reset_btn)

	var cur_lbl := Label.new()
	cur_lbl.text = "Commands in Selected Palette"
	add_child(cur_lbl)
	palette_cmds_list.custom_minimum_size.y = 84
	palette_cmds_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(palette_cmds_list)

	var order_row := HFlowContainer.new()
	order_row.add_theme_constant_override("h_separation", 4)
	add_child(order_row)
	move_up_btn.text = "▲ Up"
	move_up_btn.pressed.connect(func(): move_selected_command(-1))
	order_row.add_child(move_up_btn)
	move_dn_btn.text = "▼ Down"
	move_dn_btn.pressed.connect(func(): move_selected_command(1))
	order_row.add_child(move_dn_btn)
	remove_cmd_btn.text = "Remove"
	remove_cmd_btn.pressed.connect(remove_selected_command)
	order_row.add_child(remove_cmd_btn)

	var cat_lbl := Label.new()
	cat_lbl.text = "Command Catalog (Double-click or Add)"
	add_child(cat_lbl)
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 4)
	add_child(filter_row)
	cmd_search.placeholder_text = "Search commands…"
	cmd_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_search.text_changed.connect(func(_t: String): _refresh_catalog())
	filter_row.add_child(cmd_search)
	cmd_category.item_selected.connect(func(_i: int): _refresh_catalog())
	filter_row.add_child(cmd_category)

	cmd_catalog_list.custom_minimum_size.y = 110
	cmd_catalog_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_catalog_list.item_activated.connect(func(_idx: int): add_selected_catalog_command())
	add_child(cmd_catalog_list)

	add_cmd_btn.text = "+ Add Command to Palette"
	add_cmd_btn.pressed.connect(add_selected_catalog_command)
	add_child(add_cmd_btn)

	var io_lbl := Label.new()
	io_lbl.text = "Safe JSON Import / Export (Data Only)"
	add_child(io_lbl)
	json_edit.custom_minimum_size.y = 64
	json_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	json_edit.placeholder_text = "Click Export JSON or paste bzmag.palettes/1 JSON to import…"
	add_child(json_edit)
	var io_row := HFlowContainer.new()
	io_row.add_theme_constant_override("h_separation", 4)
	add_child(io_row)
	export_json_btn.text = "Export JSON"
	export_json_btn.pressed.connect(export_json_to_box)
	io_row.add_child(export_json_btn)
	import_json_btn.text = "Import JSON"
	import_json_btn.pressed.connect(import_json_from_box)
	io_row.add_child(import_json_btn)

	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status_label)


func _add_opt_row(parent: Control, caption: String, opt: OptionButton, values: Array) -> void:
	var lbl := Label.new()
	lbl.text = caption
	parent.add_child(lbl)
	for v in values:
		opt.add_item(String(v))
	opt.item_selected.connect(func(_idx: int): _apply_style())
	parent.add_child(opt)


func bind(reg: CommandRegistry) -> void:
	registry = reg
	_refresh_categories()
	refresh()


func _refresh_categories() -> void:
	_rebuilding = true
	cmd_category.clear()
	if registry != null:
		for c: String in registry.categories():
			cmd_category.add_item(c)
	else:
		cmd_category.add_item("All")
	cmd_category.select(0)
	_rebuilding = false


func refresh() -> void:
	if registry == null:
		return
	_rebuilding = true
	var prior_id := _selected_palette_id
	palette_option.clear()
	for p: Dictionary in registry.palettes:
		palette_option.add_item("%s [%s]" % [String(p["name"]), String(p["dock"])])
		palette_option.set_item_metadata(palette_option.item_count - 1, String(p["id"]))
	var sel_idx := -1
	for i in palette_option.item_count:
		if String(palette_option.get_item_metadata(i)) == prior_id:
			sel_idx = i
			break
	if sel_idx < 0 and palette_option.item_count > 0:
		sel_idx = 0
	if sel_idx >= 0:
		palette_option.select(sel_idx)
		_selected_palette_id = String(palette_option.get_item_metadata(sel_idx))
	else:
		_selected_palette_id = ""
	_rebuilding = false
	_sync_selected_palette_ui()
	_refresh_catalog()


func _on_palette_selected(idx: int) -> void:
	if _rebuilding or idx < 0 or idx >= palette_option.item_count:
		return
	_selected_palette_id = String(palette_option.get_item_metadata(idx))
	_sync_selected_palette_ui()


func _sync_selected_palette_ui() -> void:
	_rebuilding = true
	var idx := registry.palette_index(_selected_palette_id) if registry != null else -1
	var has_p := idx >= 0
	rename_btn.disabled = not has_p
	delete_btn.disabled = not has_p
	dock_option.disabled = not has_p
	layout_option.disabled = not has_p
	size_option.disabled = not has_p
	visible_check.disabled = not has_p
	move_up_btn.disabled = not has_p
	move_dn_btn.disabled = not has_p
	remove_cmd_btn.disabled = not has_p
	add_cmd_btn.disabled = not has_p
	palette_cmds_list.clear()
	if has_p:
		var p: Dictionary = registry.palettes[idx]
		palette_name_edit.text = String(p.get("name", ""))
		_select_option_text(dock_option, String(p.get("dock", "top")))
		_select_option_text(layout_option, String(p.get("layout", "row")))
		_select_option_text(size_option, String(p.get("size", "normal")))
		visible_check.set_pressed_no_signal(bool(p.get("visible", true)))
		for cid_v in p.get("commands", []):
			var cid := String(cid_v)
			var cmd := registry.get_command(cid)
			if cmd.is_empty():
				palette_cmds_list.add_item("[MISSING] %s (disabled placeholder)" % cid)
			else:
				var sc := String(cmd.get("shortcut", ""))
				palette_cmds_list.add_item("%s%s [%s]" % [String(cmd["label"]), (" (%s)" % sc) if not sc.is_empty() else "", cid])
	else:
		palette_name_edit.text = ""
	_rebuilding = false


static func _select_option_text(opt: OptionButton, text: String) -> void:
	for i in opt.item_count:
		if opt.get_item_text(i) == text:
			opt.select(i)
			return


func _refresh_catalog() -> void:
	if registry == null:
		return
	var cat := cmd_category.get_item_text(cmd_category.selected) if cmd_category.selected >= 0 and cmd_category.selected < cmd_category.item_count else "All"
	_filtered_commands = registry.all_commands(cmd_search.text, cat)
	cmd_catalog_list.clear()
	for rec: Dictionary in _filtered_commands:
		var sc := String(rec.get("shortcut", ""))
		cmd_catalog_list.add_item("[%s] %s%s" % [String(rec["category"]), String(rec["label"]), (" · " + sc) if not sc.is_empty() else ""])


func create_palette_from_field() -> void:
	if registry == null:
		return
	var name := palette_name_edit.text.strip_edges()
	if name.is_empty():
		name = "Custom %d" % (registry.palettes.size() + 1)
	var pid := registry.create_palette(name, "top", "row", "normal")
	if pid.is_empty():
		status_label.text = "[ERR] " + registry.error
		return
	_selected_palette_id = pid
	refresh()
	status_label.text = "[OK] Created palette '%s'." % name
	status_message.emit(status_label.text)
	palettes_updated.emit()


func rename_selected_palette() -> void:
	if registry == null or _selected_palette_id.is_empty():
		return
	if not registry.rename_palette(_selected_palette_id, palette_name_edit.text):
		status_label.text = "[ERR] " + registry.error
		return
	refresh()
	status_label.text = "[OK] Renamed palette."
	palettes_updated.emit()


func delete_selected_palette() -> void:
	if registry == null or _selected_palette_id.is_empty():
		return
	if registry.delete_palette(_selected_palette_id):
		_selected_palette_id = ""
		refresh()
		status_label.text = "[OK] Deleted palette."
		palettes_updated.emit()


func _apply_style() -> void:
	if _rebuilding or registry == null or _selected_palette_id.is_empty():
		return
	var dock := dock_option.get_item_text(dock_option.selected)
	var lay := layout_option.get_item_text(layout_option.selected)
	var sz := size_option.get_item_text(size_option.selected)
	registry.set_palette_style(_selected_palette_id, dock, lay, sz, visible_check.button_pressed)
	refresh()
	palettes_updated.emit()


func add_selected_catalog_command() -> void:
	if registry == null or _selected_palette_id.is_empty():
		return
	var sel := cmd_catalog_list.get_selected_items()
	if sel.is_empty():
		return
	var idx := sel[0]
	if idx < 0 or idx >= _filtered_commands.size():
		return
	var cid := String(_filtered_commands[idx]["id"])
	if not registry.add_command_to_palette(_selected_palette_id, cid):
		status_label.text = "[ERR] " + registry.error
		return
	_sync_selected_palette_ui()
	status_label.text = "[OK] Added '%s'." % String(_filtered_commands[idx]["label"])
	palettes_updated.emit()


func remove_selected_command() -> void:
	if registry == null or _selected_palette_id.is_empty():
		return
	var sel := palette_cmds_list.get_selected_items()
	if sel.is_empty():
		return
	if registry.remove_command_from_palette(_selected_palette_id, sel[0]):
		_sync_selected_palette_ui()
		palettes_updated.emit()


func move_selected_command(delta: int) -> void:
	if registry == null or _selected_palette_id.is_empty():
		return
	var sel := palette_cmds_list.get_selected_items()
	if sel.is_empty():
		return
	var from_i := sel[0]
	var to_i := from_i + delta
	if registry.move_command_in_palette(_selected_palette_id, from_i, to_i):
		_sync_selected_palette_ui()
		if to_i >= 0 and to_i < palette_cmds_list.item_count:
			palette_cmds_list.select(to_i)
		palettes_updated.emit()


func reset_defaults() -> void:
	if registry == null:
		return
	registry.reset_to_defaults()
	_selected_palette_id = ""
	refresh()
	status_label.text = "[OK] Reset custom palettes to defaults."
	palettes_updated.emit()


func export_json_to_box() -> void:
	if registry == null:
		return
	json_edit.text = registry.export_json_string()
	status_label.text = "[OK] Exported %d palette(s) to JSON." % registry.palettes.size()


func import_json_from_box() -> void:
	if registry == null:
		return
	if not registry.import_json_string(json_edit.text, false):
		status_label.text = "[ERR] " + registry.error
		return
	refresh()
	status_label.text = "[OK] Imported %d palette(s)." % registry.palettes.size()
	palettes_updated.emit()


## Renders one custom user palette into a host container. Returns an Array of created
## Buttons with metadata `command_id` so the editor can sync enabled/active states live.
static func build_palette_strip(reg: CommandRegistry, palette: Dictionary, parent: Control) -> Array[Button]:
	var buttons: Array[Button] = []
	if reg == null or not bool(palette.get("visible", true)):
		return buttons
	var layout_mode := String(palette.get("layout", "row"))
	var size_mode := String(palette.get("size", "normal"))
	var container: Control
	if layout_mode == "column":
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2 if size_mode == "compact" else 4)
		container = col
	elif layout_mode == "grid":
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 3)
		grid.add_theme_constant_override("v_separation", 3)
		container = grid
	else:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 2 if size_mode == "compact" else 4)
		flow.add_theme_constant_override("v_separation", 2 if size_mode == "compact" else 3)
		container = flow
	container.name = "UserPalette_" + String(palette.get("id", "custom"))
	parent.add_child(container)
	var title_lbl := Label.new()
	title_lbl.text = String(palette.get("name", "Palette")) + ":"
	container.add_child(title_lbl)
	var min_h := 20 if size_mode == "compact" else (30 if size_mode == "large" else 24)
	for cid_v in palette.get("commands", []):
		var cid := String(cid_v)
		var cmd := reg.get_command(cid)
		var btn := Button.new()
		btn.custom_minimum_size.y = min_h
		btn.set_meta("command_id", cid)
		if cmd.is_empty():
			btn.text = "[?] " + cid
			btn.tooltip_text = "Unknown or unavailable command '%s' (disabled placeholder)" % cid
			btn.disabled = true
		else:
			btn.text = String(cmd["label"])
			var sc := String(cmd.get("shortcut", ""))
			var base_tip := String(cmd["tooltip"])
			btn.tooltip_text = base_tip + ((" (%s)" % sc) if not sc.is_empty() and not base_tip.contains(sc) else "")
			btn.toggle_mode = (cmd.get("active_check", Callable()) as Callable).is_valid()
			btn.disabled = not reg.is_command_enabled(cid)
			if btn.toggle_mode:
				btn.set_pressed_no_signal(reg.is_command_active(cid))
			btn.pressed.connect(func(): reg.execute(cid))
		container.add_child(btn)
		buttons.append(btn)
	return buttons
