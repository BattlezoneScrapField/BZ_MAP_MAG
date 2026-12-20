extends VBoxContainer
## Docked Procedural Node Workspace hosted in the Central Workspace "Nodes" tab.
## Central canvas holds full-size GraphEdit; layer parameters live in
## attributes_panel (hosted inside Right Attributes Inspector) and stay synced
## with the Left Dock LayersPanel and MapDocument.layers.

const Graph := preload("res://nodes/height_graph.gd")
const NodeGraphV2 := preload("res://nodes/node_graph_v2.gd")
const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const ChoiceGroup := preload("res://themes/choice_group.gd")
const SliderField := preload("res://themes/slider_field.gd")
const CollapsibleSection := preload("res://ui/collapsible_section.gd")

signal updated(message: String)
signal preview_display(layer: int)
signal layers_changed(selected_index: int)
signal viewport_requested
signal draft_state_changed(has_draft: bool, has_conflict: bool, detail: String)
signal preview_state_changed(active: bool)
signal conflict_diff_changed(lines: PackedStringArray)

enum DraftState { COMMITTED, DRAFT, PREVIEW, BAKED }

var document: Document
var bound_document_id := -1
var base_layer_revision := -1
var draft_revision := 0
var preview_generation := 0
var draft_state: int = DraftState.COMMITTED
var working: Array = [Graph.layer()]
var working_uids: Array[int] = [1]
var base_snapshot: Array = [Graph.layer()]
var base_uids: Array[int] = [1]
var conflict_pending := false
var conflict_reason := ""
var _next_draft_uid := -1
var selected := 0
var focus: Vector2i
var nodes := GraphEdit.new()
var layer_select := ChoiceGroup.new(0)
var enabled := CheckButton.new()
var parameters := {}
var color_parameters := {}
var range_field := SliderField.new()
var message := Label.new()
var draft_badge := Label.new()
var conflict_bar := HBoxContainer.new()
var conflict_label := Label.new()
var conflict_keep_button: Button
var conflict_committed_button: Button
var conflict_discard_button: Button
var conflict_diff_label: Label
var bake_button: Button
var preview_button: Button
var keep_button: Button
var discard_button: Button
var viewport_button: Button
var examples_button: Button
var problems_button: Button
var reset_button: Button
var add_node_button: Button
var auto_arrange_button: Button
var zoom_fit_button: Button
var live_check := CheckBox.new()
var live_timer := Timer.new()
var node_drawer := VBoxContainer.new()
var node_search_edit := LineEdit.new()
var node_catalog_list := ItemList.new()
var mini_preview_rect := TextureRect.new()
var mini_preview_label := Label.new()
var _node_badges: Dictionary = {} # node_name -> Label
var _selected_nodes: Array[String] = []
var _highlighted_nodes: Array[String] = []
var _catalog_entries: Array[Dictionary] = []
var _copied_layer: Dictionary = {}
var problems_box := VBoxContainer.new()
var problems_label := Label.new()
var preview_channel := ChoiceGroup.new(0)
var attributes_panel := VBoxContainer.new()
var loading := false
var worker := Thread.new()
var job_graph: Graph
var generation := 0
var job_generation := -1
var job_document: Document
var job_document_id := -1
var job_revision := -1
var job_layer_revision := -1
var job_draft_revision := -1
var job_color_revision := -1
var job_sculpt_revision := -1
var job_shape_revision := -1
var job_color_hash := -1
var job_tile_hash := -1
var job_document_generation := -1
var job_focus := Vector2i(-999999, -999999)
var job_range := -1.0
var job_preview_generation := -1
var job_started_usec := 0
var job_prepare_usec := 0
var job_v2_digests: Array[String] = []
var job_cancel_token: Array = []
var document_generation := 0
var bound_open_generation := -1
var _preview_queued := false
var _preview_coalesced_requests := 0
var _preview_cancelled_jobs := 0
var _preview_stale_rejected := 0
## NS24 Wave D: Graph v2 multi-instance editor surface. It shares the same
## working layer stack as v1 (no second document authority); v1 layers keep
## their original canvas while v2 layers show the dynamic GraphEdit below.
var v2_bar := HBoxContainer.new()
var v2_type_select := OptionButton.new()
var v2_add_button: Button
var v2_remove_button: Button
var v2_undo_button: Button
var v2_redo_button: Button
var v2_convert_button: Button
var v2_example_button: Button
var v2_hint := Label.new()
var v2_nodes := GraphEdit.new()
var v2_inspector_sec: CollapsibleSection
var v2_inspector_box := VBoxContainer.new()
var v2_node_title := Label.new()
var selected_v2_node_id := ""
var _v2_rebuilding := false
var _v2_types: Array[String] = []
var _v2_undo_stack: Array[Dictionary] = []
var _v2_redo_stack: Array[Dictionary] = []
const V2_HISTORY_LIMIT := 64
var last_preview_metrics: Dictionary = {}


func _set_tip_state(button: Button, enabled: bool, reason: String) -> void:
	if not button.has_meta("base_tooltip"):
		button.set_meta("base_tooltip", button.tooltip_text)
	button.disabled = not enabled
	button.tooltip_text = String(button.get_meta("base_tooltip")) if enabled else reason


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)

	# Compact wrapping top action strip for the central Node Graph canvas.
	# A horizontal scroll keeps the strip one row tall at large UI font sizes.
	var actions_scroll := ScrollContainer.new()
	actions_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	actions_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(actions_scroll)
	var actions := HBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation", 4)
	actions_scroll.add_child(actions)
	preview_button = button(actions, "Preview", preview)
	preview_button.tooltip_text = "Evaluate the current layer around the terrain cursor and preview without committing."
	live_check.text = "Live"
	live_check.tooltip_text = "Automatically re-evaluate preview after edits (debounced 0.25 s)"
	live_check.button_pressed = false
	live_check.toggled.connect(func(on: bool):
		if on and document != null:
			_schedule_live_preview())
	actions.add_child(live_check)
	bake_button = button(actions, "Bake to Terrain", bake)
	bake_button.tooltip_text = "Bake the current layer preview into native terrain (1 undo step)."
	keep_button = button(actions, "Keep Layers", keep_layers)
	discard_button = button(actions, "Discard Draft", discard_draft)
	discard_button.tooltip_text = "Discard the uncommitted layer draft and restore the committed layer."
	_set_tip_state(discard_button, false, "No uncommitted layer draft to discard.")
	viewport_button = button(actions, "View 3D/2D", func(): viewport_requested.emit())
	examples_button = button(actions, "Examples", load_example)
	problems_button = button(actions, "Problems", show_problems)
	reset_button = button(actions, "Reset Layer", reset_selected_layer)
	add_node_button = button(actions, "+ Nodes", toggle_node_drawer)
	auto_arrange_button = button(actions, "Auto-Arrange", auto_arrange)
	zoom_fit_button = button(actions, "Zoom Fit", zoom_to_fit)
	examples_button.tooltip_text = "Load a known-good Noise → Height/RGB/Tile chain into the selected layer"
	problems_button.tooltip_text = "List actionable problems: unconnected outputs, invalid parameters, stack errors"
	reset_button.tooltip_text = "Reset the selected layer to the default chain"
	add_node_button.tooltip_text = "Search and jump to any node or auto-wire its chain (Space / Tab / Right-click canvas)"
	auto_arrange_button.tooltip_text = "Arrange all nodes cleanly by topological column depth"
	zoom_fit_button.tooltip_text = "Frame the entire node graph inside the canvas"
	for b in [preview_button, bake_button, keep_button, discard_button, viewport_button]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	draft_badge.text = "[COMMITTED]"
	actions.add_child(draft_badge)

	live_timer.one_shot = true
	live_timer.wait_time = 0.25
	live_timer.timeout.connect(func():
		if live_check.button_pressed and is_visible_in_tree() and document != null:
			preview())
	add_child(live_timer)

	# Inline non-modal conflict resolution bar (shown only on true stack conflict)
	conflict_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conflict_bar.add_theme_constant_override("separation", 6)
	conflict_bar.visible = false
	add_child(conflict_bar)
	conflict_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conflict_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	conflict_bar.add_child(conflict_label)
	conflict_keep_button = button(conflict_bar, "Keep Draft", func(): resolve_conflict("keep_draft"))
	conflict_committed_button = button(conflict_bar, "Keep Committed", func(): resolve_conflict("keep_committed"))
	conflict_discard_button = button(conflict_bar, "Discard Draft", func(): resolve_conflict("discard_draft"))

	# NS24 Wave D: Graph v2 toolbar (multi-instance schema 2).
	v2_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v2_bar.add_theme_constant_override("separation", 4)
	var v2_bar_scroll := ScrollContainer.new()
	v2_bar_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v2_bar_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v2_bar_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(v2_bar_scroll)
	v2_bar_scroll.add_child(v2_bar)
	v2_convert_button = button(v2_bar, "Convert to Graph v2", enable_v2_for_selected)
	v2_convert_button.tooltip_text = "Migrate this legacy v1 layer into schema 2 without changing other layers; cancels if unsupported"
	v2_example_button = button(v2_bar, "Two-Noise v2 Example", load_v2_example)
	v2_example_button.tooltip_text = "Load the first practical v2 graph: Input Height → Noise A + Noise B → Blend → Mask → Output Height"
	v2_type_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v2_type_select.custom_minimum_size.x = 170
	v2_type_select.fit_to_longest_item = false
	v2_type_select.clip_text = true
	var v2_keys := NodeGraphV2.NODE_DEFS.keys()
	v2_keys.sort()
	for tk in v2_keys:
		var tname := String(tk)
		_v2_types.append(tname)
		var def: Dictionary = NodeGraphV2.NODE_DEFS[tname]
		v2_type_select.add_item("%s [%s]" % [String(def.get("title", tname)), tname])
	v2_bar.add_child(v2_type_select)
	v2_add_button = button(v2_bar, "+ Add V2 Node", _on_v2_add_pressed)
	v2_add_button.tooltip_text = "Add a second/third instance of any node type to the selected Graph v2 layer"
	v2_remove_button = button(v2_bar, "Remove V2 Node", remove_selected_v2_node)
	v2_undo_button = button(v2_bar, "Undo V2", undo_v2)
	v2_undo_button.tooltip_text = "Undo the last Graph v2 edit in the selected layer."
	v2_redo_button = button(v2_bar, "Redo V2", redo_v2)
	v2_redo_button.tooltip_text = "Redo the last undone Graph v2 edit."
	_set_tip_state(v2_undo_button, false, "Nothing to undo in this Graph v2 layer.")
	_set_tip_state(v2_redo_button, false, "Nothing to redo in this Graph v2 layer.")
	for b in [v2_convert_button, v2_example_button, v2_add_button, v2_remove_button, v2_undo_button, v2_redo_button]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v2_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v2_hint.text = "Graph v2: exactly one active output per channel (height/color/tile)."
	v2_bar.add_child(v2_hint)

	var view_row := HFlowContainer.new()
	view_row.add_theme_constant_override("h_separation", 6)
	view_row.add_theme_constant_override("v_separation", 3)
	add_child(view_row)
	label(view_row, "Preview channel:")
	for name in ["Auto", "Height", "Color", "Base tile"]:
		preview_channel.add_item(name)
	preview_channel.disabled = true
	preview_channel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_channel.item_selected.connect(func(_index): show_preview_channel())
	view_row.add_child(preview_channel)

	var output_hint := Label.new()
	output_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	output_hint.tooltip_text = "Outputs: Height (green) · RGB · Base Tile. Ports show typed sockets; select a node to edit it in Attributes."
	output_hint.text = "Outputs: Height · RGB · Base Tile. Select a node to edit in Attributes."
	add_child(output_hint)

	# Searchable docked Add / Jump-to-Node drawer (toggled via "+ Nodes", Space, Tab or RMB on canvas)
	node_drawer.visible = false
	node_drawer.add_theme_constant_override("separation", 3)
	add_child(node_drawer)
	var drawer_row := HBoxContainer.new()
	drawer_row.add_theme_constant_override("separation", 4)
	node_drawer.add_child(drawer_row)
	node_search_edit.placeholder_text = "Search node (Noise, Slope, Color Ramp, Tile, Output…)"
	node_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node_search_edit.text_changed.connect(func(_t: String): _rebuild_node_catalog())
	node_search_edit.text_submitted.connect(func(_t: String): _activate_first_catalog_node())
	drawer_row.add_child(node_search_edit)
	button(drawer_row, "Focus", _activate_selected_catalog_node)
	button(drawer_row, "Close", func(): node_drawer.visible = false)
	node_catalog_list.custom_minimum_size.y = 84
	node_catalog_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node_catalog_list.item_activated.connect(func(_idx: int): _activate_selected_catalog_node())
	node_drawer.add_child(node_catalog_list)
	_rebuild_node_catalog()

	# Full central GraphEdit
	nodes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nodes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nodes.right_disconnects = true
	nodes.minimap_enabled = false
	nodes.snapping_enabled = false
	nodes.show_menu = false
	add_child(nodes)
	make_graph()
	nodes.connection_request.connect(connect_nodes)
	nodes.disconnection_request.connect(disconnect_nodes)
	nodes.node_selected.connect(_on_graph_node_selected)
	nodes.node_deselected.connect(_on_graph_node_deselected)
	nodes.gui_input.connect(_on_graph_gui_input)

	v2_nodes.visible = false
	v2_nodes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v2_nodes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v2_nodes.right_disconnects = true
	v2_nodes.minimap_enabled = false
	v2_nodes.snapping_enabled = false
	v2_nodes.show_menu = false
	add_child(v2_nodes)
	v2_nodes.connection_request.connect(_on_v2_connection_request)
	v2_nodes.disconnection_request.connect(_on_v2_disconnection_request)
	v2_nodes.node_selected.connect(_on_v2_node_selected)
	v2_nodes.node_deselected.connect(_on_v2_node_deselected)
	v2_nodes.gui_input.connect(_on_v2_graph_gui_input)

	message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.text = "Connect Height, Color or Base Tile output. Preview around the terrain cursor."
	add_child(message)
	problems_box.visible = false
	add_child(problems_box)
	problems_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problems_box.add_child(problems_label)

	# Build Right-Inspector Node Attributes panel (hosted in AttributesInspector)
	attributes_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attributes_panel.add_theme_constant_override("separation", 4)

	var layer_sec := CollapsibleSection.new("Active Procedural Layer", "node_layer", false)
	attributes_panel.add_child(layer_sec)
	layer_sec.add_content(layer_select)
	layer_select.item_selected.connect(load_layer)
	var lbtns := HFlowContainer.new()
	lbtns.add_theme_constant_override("h_separation", 3)
	layer_sec.add_content(lbtns)
	button(lbtns, "+ Add", add_layer)
	button(lbtns, "Dup", duplicate_layer)
	button(lbtns, "Copy", copy_layer)
	button(lbtns, "Paste", paste_layer)
	button(lbtns, "− Del", remove_layer)
	button(lbtns, "▲ Up", move_layer.bind(-1))
	button(lbtns, "▼ Dn", move_layer.bind(1))
	enabled.text = "Layer Enabled"
	enabled.toggled.connect(func(on): set_parameter("enabled", on))
	layer_sec.add_content(enabled)

	var prev_sec := CollapsibleSection.new("Selected Node Mini Preview", "node_mini_preview", false)
	attributes_panel.add_child(prev_sec)
	var prev_row := HBoxContainer.new()
	prev_row.add_theme_constant_override("separation", 6)
	prev_sec.add_content(prev_row)
	mini_preview_rect.custom_minimum_size = Vector2(64, 64)
	mini_preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mini_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prev_row.add_child(mini_preview_rect)
	mini_preview_label.text = "Select a node to inspect its 2D output swatch around the cursor."
	mini_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mini_preview_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_row.add_child(mini_preview_label)

	var noise_sec := CollapsibleSection.new("Noise & Height Range", "node_noise", false)
	attributes_panel.add_child(noise_sec)
	parameter(noise_sec.body, "Opacity", "opacity", 0, 1, 0.05)
	parameter(noise_sec.body, "Seed", "seed", 0, 999999, 1, "", 0, 9999)
	parameter(noise_sec.body, "Scale", "scale", 2, 512, 1, "m")
	parameter(noise_sec.body, "Noise", "amplitude", 0, 100, 0.5, "m")
	parameter(noise_sec.body, "Min H", "low", -3000, 3000, 1, "m", -200, 500)
	parameter(noise_sec.body, "Max H", "high", -3000, 3000, 1, "m", -200, 500)
	var rad_grp := HBoxContainer.new()
	rad_grp.add_theme_constant_override("separation", 4)
	var rad_lbl := Label.new()
	rad_lbl.text = "Radius"
	rad_lbl.custom_minimum_size.x = 76
	rad_grp.add_child(rad_lbl)
	spin(rad_grp, range_field, 32, 256, 16, "m")
	noise_sec.add_content(rad_grp)
	range_field.value = 128
	range_field.value_changed.connect(func(_value): invalidate())

	var mat_sec := CollapsibleSection.new("Vertex Color & Base Tile", "node_materials", false)
	attributes_panel.add_child(mat_sec)
	color_parameter(mat_sec.body, "RGB low", "color_low")
	color_parameter(mat_sec.body, "RGB high", "color_high")
	parameter(mat_sec.body, "Tile below", "tile_low", 0, 15, 1)
	parameter(mat_sec.body, "Tile above", "tile_high", 0, 15, 1)
	parameter(mat_sec.body, "Tile at", "tile_height", -100000, 100000, 1, "m", -200, 500)

	var mask_sec := CollapsibleSection.new("Slope & Mask", "node_masks", true)
	attributes_panel.add_child(mask_sec)
	parameter(mask_sec.body, "Slope min", "slope_low", 0, 90, 1, "°")
	parameter(mask_sec.body, "Slope max", "slope_high", 0, 90, 1, "°")
	parameter(mask_sec.body, "Mask wt", "mask_weight", 0, 1, 0.05)

	conflict_diff_label = Label.new()
	conflict_diff_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	conflict_diff_label.visible = false
	attributes_panel.add_child(conflict_diff_label)
	conflict_diff_changed.connect(_show_conflict_diff)

	# NS24 Wave D: per-instance Graph v2 inspector.
	v2_inspector_sec = CollapsibleSection.new("Graph v2 Node Parameters", "node_v2_inspector", false)
	attributes_panel.add_child(v2_inspector_sec)
	v2_node_title.text = "Select a Graph v2 node"
	v2_node_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v2_inspector_sec.add_content(v2_node_title)
	v2_inspector_box.add_theme_constant_override("separation", 4)
	v2_inspector_sec.add_content(v2_inspector_box)
	v2_inspector_sec.visible = false


## NS24 Wave D: Graph v2 editor surface -------------------------------------

func _selected_layer_has_v2() -> bool:
	return selected >= 0 and selected < working.size() and Graph.is_v2_layer(working[selected])


func _selected_v2_graph() -> Dictionary:
	if not _selected_layer_has_v2():
		return {}
	var raw: Variant = (working[selected] as Dictionary).get("graph", {})
	return raw as Dictionary if raw is Dictionary else {}


func _v2_snapshot() -> Dictionary:
	return {
		"working": working.duplicate(true),
		"uids": working_uids.duplicate(),
		"selected": selected,
		"v2_selected": selected_v2_node_id,
	}


func _push_v2_history_snapshot() -> void:
	if working.is_empty():
		return
	_v2_undo_stack.append(_v2_snapshot())
	if _v2_undo_stack.size() > V2_HISTORY_LIMIT:
		_v2_undo_stack.pop_front()
	_v2_redo_stack.clear()
	_update_v2_undo_buttons()


func _update_v2_undo_buttons() -> void:
	if v2_undo_button != null:
		_set_tip_state(v2_undo_button, not _v2_undo_stack.is_empty(), "Nothing to undo in this Graph v2 layer.")
	if v2_redo_button != null:
		_set_tip_state(v2_redo_button, not _v2_redo_stack.is_empty(), "Nothing to redo in this Graph v2 layer.")


func _clear_v2_history() -> void:
	if _v2_undo_stack.is_empty() and _v2_redo_stack.is_empty():
		return
	_v2_undo_stack.clear()
	_v2_redo_stack.clear()
	_update_v2_undo_buttons()


func _v2_malformed_guard() -> bool:
	if not _selected_layer_has_v2():
		return false
	var status := Graph.layer_graph_status(working[selected])
	var kind := String(status.get("kind", ""))
	if kind == NodeGraphV2.STATUS_VALID or kind == NodeGraphV2.STATUS_INCOMPLETE:
		return false
	set_message("[ERR] Stored Graph v2 data is %s: %s; original bytes preserved and left untouched." % [
		kind.replace("_", " "), String(status.get("error", "invalid"))])
	return true


func enable_v2_for_selected() -> bool:
	if document == null or working.is_empty():
		return false
	if _selected_layer_has_v2():
		var status := Graph.layer_graph_status(working[selected])
		var kind := String(status.get("kind", ""))
		if kind != NodeGraphV2.STATUS_VALID and kind != NodeGraphV2.STATUS_INCOMPLETE:
			_refresh_v2_ui()
			set_message("[ERR] Stored Graph v2 data is " + kind.replace("_", " ") + ": " + String(status.get("error", "invalid")) + " Original bytes are preserved.")
			return false
		_refresh_v2_ui()
		set_message("Layer %d already uses Graph v2." % (selected + 1))
		return true
	var migrated := Graph.migrate_layer_to_v2(working[selected])
	if migrated.is_empty():
		set_message("This v1 graph cannot be migrated safely; it stays on the working v1 route.")
		return false
	_push_v2_history_snapshot()
	working[selected] = migrated
	_mark_draft_mutated()
	set_message("Layer %d converted to Graph v2 (schema 2). Other v1 layers keep their existing route." % (selected + 1))
	return true


func load_v2_example() -> bool:
	if document == null or working.is_empty():
		return false
	if _v2_malformed_guard():
		return false
	_push_v2_history_snapshot()
	var item: Dictionary = (working[selected] as Dictionary).duplicate(true)
	item["graph"] = NodeGraphV2.make_example_graph()
	working[selected] = Graph.normalize_layer(item)
	selected_v2_node_id = "n4"
	_mark_draft_mutated()
	set_message("Loaded Graph v2 example: Input Height → Noise A + Noise B → Blend → Mask → Output Height.")
	return true


func add_v2_node(type_name: String, pos: Vector2 = Vector2(200, 200)) -> String:
	if document == null or working.is_empty() or not NodeGraphV2.NODE_DEFS.has(type_name):
		return ""
	if _v2_malformed_guard():
		return ""
	var candidate_layer: Dictionary = (working[selected] as Dictionary).duplicate(true)
	if not _selected_layer_has_v2():
		var migrated := Graph.migrate_layer_to_v2(working[selected])
		if migrated.is_empty():
			set_message("[ERR] Cannot convert this v1 layer to Graph v2; fix its links or load Two-Noise v2 Example.")
			return ""
		candidate_layer = migrated.duplicate(true)
	var graph: Dictionary = candidate_layer.get("graph", {})
	var nid := NodeGraphV2.add_node(graph, type_name, pos)
	if nid.is_empty():
		set_message("[ERR] Could not add Graph v2 node (node budget or malformed graph).")
		return ""
	_push_v2_history_snapshot()
	candidate_layer["graph"] = graph
	working[selected] = Graph.normalize_layer(candidate_layer)
	selected_v2_node_id = nid
	_mark_draft_mutated()
	set_message("Added Graph v2 node %s (%s)." % [nid, type_name])
	return nid


func remove_selected_v2_node() -> bool:
	if document == null or selected_v2_node_id.is_empty():
		return false
	if _v2_malformed_guard():
		return false
	var graph: Dictionary = _selected_v2_graph().duplicate(true)
	if graph.is_empty():
		return false
	if not NodeGraphV2.remove_node(graph, selected_v2_node_id):
		return false
	var removed := selected_v2_node_id
	_push_v2_history_snapshot()
	working[selected]["graph"] = graph
	selected_v2_node_id = ""
	working[selected] = Graph.normalize_layer(working[selected])
	_mark_draft_mutated()
	set_message("Removed Graph v2 node %s." % removed)
	return true


func _on_v2_add_pressed() -> void:
	var idx := v2_type_select.selected
	if idx < 0 or idx >= _v2_types.size():
		return
	var graph := _selected_v2_graph()
	var count := (graph.get("nodes", []) as Array).size() if not graph.is_empty() else 1
	add_v2_node(_v2_types[idx], Vector2(120.0 + float(count % 3) * 70.0, 80.0 + float(count % 5) * 55.0))


func _on_v2_connection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	if _v2_malformed_guard():
		return
	var graph := _selected_v2_graph()
	if graph.is_empty():
		return
	var candidate: Dictionary = graph.duplicate(true)
	var edges: Array = candidate.get("edges", [])
	for i in range(edges.size() - 1, -1, -1):
		var e: Dictionary = edges[i]
		if String(e.get("to", "")) == String(to_node) and int(e.get("to_port", -1)) == to_port:
			edges.remove_at(i)
	edges.append({"from": String(from_node), "from_port": from_port, "to": String(to_node), "to_port": to_port})
	candidate["edges"] = edges
	var validator := NodeGraphV2.new()
	if not validator.validate_graph(candidate):
		set_message("[ERR] " + validator.error)
		return
	_push_v2_history_snapshot()
	working[selected]["graph"] = candidate
	_mark_draft_mutated()
	set_message("Graph v2 connected %s → %s." % [String(from_node), String(to_node)])


func _on_v2_disconnection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	if _v2_malformed_guard():
		return
	var graph := _selected_v2_graph()
	if graph.is_empty():
		return
	var candidate: Dictionary = graph.duplicate(true)
	var edges: Array = candidate.get("edges", [])
	var removed := false
	for i in range(edges.size() - 1, -1, -1):
		var e: Dictionary = edges[i]
		if String(e.get("from", "")) == String(from_node) and int(e.get("from_port", -1)) == from_port \
			and String(e.get("to", "")) == String(to_node) and int(e.get("to_port", -1)) == to_port:
			edges.remove_at(i)
			removed = true
	if not removed:
		return
	candidate["edges"] = edges
	_push_v2_history_snapshot()
	working[selected]["graph"] = candidate
	_mark_draft_mutated()
	set_message("Graph v2 disconnected %s → %s." % [String(from_node), String(to_node)])


func _on_v2_node_selected(node: Node) -> void:
	if node is GraphNode:
		selected_v2_node_id = String(node.name)
		_rebuild_v2_inspector()


func _on_v2_node_deselected(node: Node) -> void:
	if node is GraphNode and String(node.name) == selected_v2_node_id:
		selected_v2_node_id = ""
		_rebuild_v2_inspector()


func _on_v2_graph_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_DELETE and not selected_v2_node_id.is_empty():
			remove_selected_v2_node()
			v2_nodes.accept_event()


func _on_v2_node_moved(node_id: String, gn: GraphNode) -> void:
	if _v2_rebuilding:
		return
	if _v2_malformed_guard():
		return
	var graph := _selected_v2_graph()
	var node := NodeGraphV2.find_node(graph, node_id)
	if node.is_empty():
		return
	var pos_arr: Array = node.get("pos", [0.0, 0.0]) if node.get("pos") is Array else [0.0, 0.0]
	var old_pos := Vector2(float(pos_arr[0]) if pos_arr.size() >= 2 else 0.0, float(pos_arr[1]) if pos_arr.size() >= 2 else 0.0)
	var new_pos := gn.position_offset
	if new_pos.distance_to(old_pos) < 0.01:
		return
	_push_v2_history_snapshot()
	node["pos"] = [new_pos.x, new_pos.y]
	_mark_v2_light_mutated()


func _mark_v2_light_mutated() -> void:
	draft_revision += 1
	draft_state = DraftState.DRAFT if has_uncommitted_draft() else DraftState.COMMITTED
	invalidate()
	_update_v2_hint()
	_sync_draft_ui()
	_schedule_live_preview()


func _set_v2_node_param(node_id: String, key: String, value: Variant) -> bool:
	if _v2_malformed_guard():
		return false
	var graph := _selected_v2_graph()
	var node := NodeGraphV2.find_node(graph, node_id)
	if node.is_empty():
		return false
	var params: Dictionary = node.get("params", {})
	if params.get(key) == value:
		return true
	var candidate: Dictionary = params.duplicate(true)
	candidate[key] = value
	var ntype := String(node.get("type", ""))
	var p_err := NodeGraphV2.validate_node_params(ntype, candidate)
	if not p_err.is_empty():
		set_message("[ERR] Node '%s': %s" % [node_id, p_err])
		return false
	_push_v2_history_snapshot()
	node["params"] = candidate
	_mark_v2_light_mutated()
	return true


func focus_v2_node(node_id: String) -> bool:
	var graph := _selected_v2_graph()
	if NodeGraphV2.find_node(graph, node_id).is_empty():
		return false
	selected_v2_node_id = node_id
	for child in v2_nodes.get_children():
		if child is GraphNode:
			(child as GraphNode).selected = (String(child.name) == node_id)
	_rebuild_v2_inspector()
	return true


func _refresh_v2_ui() -> void:
	var is_v2 := _selected_layer_has_v2()
	if nodes != null:
		nodes.visible = not is_v2
	if v2_nodes != null:
		v2_nodes.visible = is_v2
	if v2_inspector_sec != null:
		v2_inspector_sec.visible = is_v2
	if not is_v2:
		return
	if not selected_v2_node_id.is_empty() and NodeGraphV2.find_node(_selected_v2_graph(), selected_v2_node_id).is_empty():
		selected_v2_node_id = ""
	_update_v2_hint()
	_rebuild_v2_graph_ui()
	_rebuild_v2_inspector()
	_update_v2_undo_buttons()


func _update_v2_hint() -> void:
	if v2_hint == null or working.is_empty() or selected < 0 or selected >= working.size():
		return
	if not _selected_layer_has_v2():
		v2_hint.text = "Graph v2: exactly one active output per channel (height/color/tile)."
		return
	var status := Graph.layer_graph_status(working[selected])
	var kind := String(status.get("kind", ""))
	if kind != NodeGraphV2.STATUS_VALID and kind != NodeGraphV2.STATUS_INCOMPLETE:
		v2_hint.text = "[ERR] " + kind.replace("_", " ") + ": " + String(status.get("error", "invalid")) + " (original bytes preserved)"
		return
	var graph: Dictionary = status.get("graph", {})
	if kind == NodeGraphV2.STATUS_INCOMPLETE:
		v2_hint.text = "Graph v2 draft (editable): " + String(status.get("error", "incomplete")) + " — preview/bake blocked until ready."
		return
	var comp := NodeGraphV2.compile_graph_raw(graph)
	if not bool(comp.get("ok", false)):
		v2_hint.text = "[ERR] " + String(comp.get("error", "evaluation not ready"))
		return
	var outputs: Dictionary = comp.get("outputs", {})
	var h_id := String(outputs.get("height", ""))
	var c_id := String(outputs.get("color", ""))
	var t_id := String(outputs.get("tile", ""))
	v2_hint.text = "Graph v2 ready · height=%s · color=%s · tile=%s" % [
		h_id if not h_id.is_empty() else "none", c_id if not c_id.is_empty() else "none",
		t_id if not t_id.is_empty() else "none"]


func _rebuild_v2_graph_ui() -> void:
	_v2_rebuilding = true
	v2_nodes.clear_connections()
	for child in v2_nodes.get_children():
		if child is GraphNode:
			v2_nodes.remove_child(child)
			child.queue_free()
	var graph := _selected_v2_graph()
	if graph.is_empty():
		_v2_rebuilding = false
		return
	for n_v in graph.get("nodes", []):
		if not (n_v is Dictionary):
			continue
		var n: Dictionary = n_v
		var nid := String(n.get("id", ""))
		var ntype := String(n.get("type", ""))
		var def: Dictionary = NodeGraphV2.NODE_DEFS.get(ntype, {})
		if def.is_empty():
			continue
		var gn := GraphNode.new()
		gn.name = nid
		var nlabel := String(n.get("label", def.get("title", ntype)))
		gn.title = "%s · %s" % [nlabel, nid]
		gn.custom_minimum_size.x = 156
		var pos_arr: Array = n.get("pos", [0.0, 0.0]) if n.get("pos") is Array else [0.0, 0.0]
		gn.position_offset = Vector2(float(pos_arr[0]) if pos_arr.size() >= 2 else 0.0, float(pos_arr[1]) if pos_arr.size() >= 2 else 0.0)
		var ins: Array = def.get("inputs", [])
		var outs: Array = def.get("outputs", [])
		var rows := maxi(1, maxi(ins.size(), outs.size()))
		for r in rows:
			var has_in := r < ins.size()
			var has_out := r < outs.size()
			var in_t: int = int((ins[r] as Array)[1]) if has_in else 0
			var out_t: int = int((outs[r] as Array)[1]) if has_out else 0
			var row_lbl := Label.new()
			var in_txt := "%s (%s)" % [String((ins[r] as Array)[0]), NodeGraphV2.SOCKET_LABELS.get(in_t, "?")] if has_in else ""
			var out_txt := "%s (%s)" % [String((outs[r] as Array)[0]), NodeGraphV2.SOCKET_LABELS.get(out_t, "?")] if has_out else ""
			if not in_txt.is_empty() and not out_txt.is_empty():
				row_lbl.text = "%s  →  %s" % [in_txt, out_txt]
			else:
				row_lbl.text = in_txt if not in_txt.is_empty() else out_txt
			gn.add_child(row_lbl)
			var in_color: Color = NodeGraphV2.SOCKET_COLORS.get(in_t, Color.WHITE)
			var out_color: Color = NodeGraphV2.SOCKET_COLORS.get(out_t, Color.WHITE)
			gn.set_slot(r, has_in, in_t, in_color, has_out, out_t, out_color)
		v2_nodes.add_child(gn)
		var nid_c := nid
		var gn_ref: GraphNode = gn
		gn.position_offset_changed.connect(func(): _on_v2_node_moved(nid_c, gn_ref))
		if nid == selected_v2_node_id:
			gn.selected = true
	for e_v in graph.get("edges", []):
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v
		v2_nodes.connect_node(String(e.get("from", "")), int(e.get("from_port", 0)),
			String(e.get("to", "")), int(e.get("to_port", 0)))
	_v2_rebuilding = false


func _v2_enum_options(ntype: String, key: String) -> Array[String]:
	if ntype == "Noise" and key == "noise_type":
		return ["simplex", "value"]
	if ntype == "Blend" and key == "mode":
		return ["add", "multiply", "max", "min", "lerp"]
	return []


func _v2_param_bounds(ntype: String, key: String, val: Variant) -> Dictionary:
	# NS24 F91-03: UI bounds come from the same canonical PARAM_SCHEMA consumed
	# by serialization/migration/evaluation; no parallel hardcoded table.
	var schema: Dictionary = NodeGraphV2.PARAM_SCHEMA.get(ntype, {})
	var spec: Variant = schema.get(key, null)
	if spec is Dictionary:
		var s: Dictionary = spec
		var kind := String(s.get("type", "float"))
		return {
			"min": float(s.get("min", 0.0)),
			"max": float(s.get("max", 0.0)),
			"step": float(s.get("step", 1.0)),
			"is_int": kind == "int" or kind == "color",
		}
	if val is int:
		return {"min": -100000.0, "max": 100000.0, "step": 1.0, "is_int": true}
	return {"min": -1000.0, "max": 1000.0, "step": 0.05, "is_int": false}


func _rebuild_v2_inspector() -> void:
	for child in v2_inspector_box.get_children():
		v2_inspector_box.remove_child(child)
		child.queue_free()
	if not _selected_layer_has_v2():
		v2_node_title.text = "Graph v2 not selected"
		return
	var graph := _selected_v2_graph()
	var node := NodeGraphV2.find_node(graph, selected_v2_node_id)
	if node.is_empty():
		v2_node_title.text = "Select a Graph v2 node to edit its per-instance parameters"
		return
	var nid := String(node.get("id", ""))
	var ntype := String(node.get("type", ""))
	var def: Dictionary = NodeGraphV2.NODE_DEFS.get(ntype, {})
	v2_node_title.text = "%s (%s) · %s" % [String(node.get("label", def.get("title", ntype))), nid, ntype]
	var desc := Label.new()
	desc.text = String(def.get("desc", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v2_inspector_box.add_child(desc)
	var params: Dictionary = node.get("params", {})
	var keys := params.keys()
	keys.sort()
	for key_v in keys:
		var key := String(key_v)
		var val: Variant = params[key_v]
		if val is bool:
			var chk := CheckBox.new()
			chk.text = key
			chk.button_pressed = bool(val)
			chk.toggled.connect(func(on: bool): _set_v2_node_param(nid, key, on))
			v2_inspector_box.add_child(chk)
		elif val is String:
			var row := HBoxContainer.new()
			var lbl := Label.new()
			lbl.text = key
			lbl.custom_minimum_size.x = 90
			row.add_child(lbl)
			var opts := _v2_enum_options(ntype, key)
			if not opts.is_empty():
				var opt := OptionButton.new()
				opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				for o in opts:
					opt.add_item(o)
				opt.select(maxi(0, opts.find(String(val))))
				opt.item_selected.connect(func(idx: int): _set_v2_node_param(nid, key, opts[idx]))
				row.add_child(opt)
			else:
				var le := LineEdit.new()
				le.text = String(val)
				le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				le.text_changed.connect(func(t: String): _set_v2_node_param(nid, key, t))
				row.add_child(le)
			v2_inspector_box.add_child(row)
		elif val is int or val is float:
			var row := HBoxContainer.new()
			var lbl := Label.new()
			lbl.text = key
			lbl.custom_minimum_size.x = 90
			row.add_child(lbl)
			var bounds := _v2_param_bounds(ntype, key, val)
			var spinbox := SpinBox.new()
			spinbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spinbox.min_value = float(bounds["min"])
			spinbox.max_value = float(bounds["max"])
			spinbox.step = float(bounds["step"])
			spinbox.value = float(val)
			var is_int := bool(bounds["is_int"])
			spinbox.value_changed.connect(func(v: float):
				_set_v2_node_param(nid, key, int(round(v)) if is_int else v))
			row.add_child(spinbox)
			v2_inspector_box.add_child(row)


func undo_v2() -> bool:
	if _v2_undo_stack.is_empty():
		return false
	_v2_redo_stack.append(_v2_snapshot())
	var snap: Dictionary = _v2_undo_stack.pop_back()
	_restore_v2_snapshot(snap)
	return true


func redo_v2() -> bool:
	if _v2_redo_stack.is_empty():
		return false
	_v2_undo_stack.append(_v2_snapshot())
	var snap: Dictionary = _v2_redo_stack.pop_back()
	_restore_v2_snapshot(snap)
	return true


func _restore_v2_snapshot(snap: Dictionary) -> void:
	working = (snap.get("working", []) as Array).duplicate(true)
	working_uids.clear()
	for uid in (snap.get("uids", []) as Array):
		working_uids.append(int(uid))
	selected = clampi(int(snap.get("selected", 0)), 0, maxi(0, working.size() - 1))
	selected_v2_node_id = String(snap.get("v2_selected", ""))
	draft_revision += 1
	draft_state = DraftState.DRAFT if has_uncommitted_draft() else DraftState.COMMITTED
	invalidate()
	_load_layer_ui(selected, false)
	_sync_draft_ui()
	_schedule_live_preview()
	_update_v2_undo_buttons()


static func _normalized_stack(raw: Array) -> Array:
	var out: Array = []
	for item in raw:
		out.append(Graph.normalize_layer(item as Dictionary))
	return out


## Layer identity is part of the draft, not just layer contents. Two identical
## layers with swapped UIDs are a real edit and must arm save/recovery warnings.
static func _stacks_equal(layers_a: Array, uids_a: Array, layers_b: Array, uids_b: Array) -> bool:
	return _normalized_stack(layers_a) == _normalized_stack(layers_b) and uids_a == uids_b


func has_uncommitted_draft() -> bool:
	if document == null or bound_document_id != document.document_id:
		return false
	if conflict_pending:
		return true
	document.ensure_layer_uids()
	return not _stacks_equal(working, working_uids, document.layers, document.layer_uids)


func _reset_working_from_document(initial_layer: int = -1) -> void:
	if document == null:
		return
	document.ensure_layer_uids()
	working = _normalized_stack(document.layers)
	working_uids = document.layer_uids.duplicate()
	base_snapshot = working.duplicate(true)
	base_uids = working_uids.duplicate()
	base_layer_revision = document.layer_stack_revision
	conflict_pending = false
	conflict_reason = ""
	draft_state = DraftState.COMMITTED
	_v2_undo_stack.clear()
	_v2_redo_stack.clear()
	selected_v2_node_id = ""
	var target_layer := clampi(initial_layer if initial_layer >= 0 else selected, 0, working.size() - 1)
	_load_layer_ui(target_layer, false)
	_sync_draft_ui()


func _sync_draft_ui() -> void:
	var is_draft := has_uncommitted_draft()
	if conflict_pending:
		draft_badge.text = "[CONFLICT · DRAFT]"
		conflict_label.text = "Layer stack conflict: %s" % conflict_reason
		conflict_bar.visible = true
	else:
		conflict_bar.visible = false
		match draft_state:
			DraftState.PREVIEW:
				draft_badge.text = "[PREVIEW · DRAFT]" if is_draft else "[PREVIEW]"
			DraftState.BAKED:
				draft_badge.text = "[BAKED]"
			_:
				draft_badge.text = "[DRAFT]" if is_draft else "[COMMITTED]"
	if discard_button != null:
		_set_tip_state(discard_button, is_draft or conflict_pending, "No uncommitted layer draft to discard.")
	if keep_button != null:
		keep_button.text = "Keep Layers *" if is_draft else "Keep Layers"
	draft_state_changed.emit(is_draft, conflict_pending, conflict_reason)


func begin(value: Document, center: Vector2i, initial_layer: int = -1) -> void:
	if value == null:
		close_studio()
		return
	var same_doc := (document == value and bound_document_id == value.document_id and bound_open_generation == document_generation)
	focus = center
	if same_doc:
		if has_uncommitted_draft():
			var keep_idx := clampi(initial_layer if initial_layer >= 0 else selected, 0, working.size() - 1)
			_load_layer_ui(keep_idx, false)
			_sync_draft_ui()
			return
		if document.layer_stack_revision != base_layer_revision or _normalized_stack(working) != _normalized_stack(document.layers):
			invalidate()
			_reset_working_from_document(initial_layer)
		else:
			var target_idx := clampi(initial_layer if initial_layer >= 0 else selected, 0, working.size() - 1)
			_load_layer_ui(target_idx, false)
			_sync_draft_ui()
		return
	invalidate()
	document = value
	bound_document_id = value.document_id
	bound_open_generation = document_generation
	draft_revision = 0
	_reset_working_from_document(initial_layer)
	set_message("Connect Height, Color or Base Tile output. Preview around the terrain cursor.")


static func _relative_order(source: Array, reference: Array) -> Array[int]:
	var out: Array[int] = []
	for uid_v in source:
		var uid := int(uid_v)
		if reference.has(uid):
			out.append(uid)
	return out


func _raise_merge_conflict(reason: String, resolution: String) -> bool:
	if resolution == "keep_draft" or resolution == "keep_committed":
		return false
	invalidate()
	conflict_pending = true
	conflict_reason = reason
	draft_state = DraftState.DRAFT
	_sync_draft_ui()
	conflict_diff_changed.emit(build_conflict_diff())
	set_message("Conflict: %s Inspect the Node Inspector diff, then choose an action." % reason)
	return true


## Docked, non-modal conflict summary. Lists independent changes separately from
## values that need a decision, so the user can see what each resolution keeps.
func _show_conflict_diff(lines: PackedStringArray) -> void:
	if conflict_diff_label == null:
		return
	conflict_diff_label.text = "Conflict diff · %s" % (" | ".join(lines) if not lines.is_empty() else conflict_reason)
	conflict_diff_label.tooltip_text = conflict_diff_label.text
	conflict_diff_label.visible = true


func build_conflict_diff() -> PackedStringArray:
	var lines := PackedStringArray()
	if document == null:
		return lines
	document.ensure_layer_uids()
	var base_by_uid := {}
	for i in mini(base_snapshot.size(), base_uids.size()):
		base_by_uid[base_uids[i]] = base_snapshot[i]
	var doc_by_uid := {}
	for i in mini(document.layers.size(), document.layer_uids.size()):
		doc_by_uid[document.layer_uids[i]] = document.layers[i]
	var work_by_uid := {}
	for i in mini(working.size(), working_uids.size()):
		work_by_uid[working_uids[i]] = working[i]
	var uids: Array[int] = []
	for uid in base_by_uid:
		if not uids.has(int(uid)):
			uids.append(int(uid))
	for uid in doc_by_uid:
		if not uids.has(int(uid)):
			uids.append(int(uid))
	for uid in work_by_uid:
		if not uids.has(int(uid)):
			uids.append(int(uid))
	for uid in uids:
		var base: Variant = base_by_uid.get(uid, null)
		var doc: Variant = doc_by_uid.get(uid, null)
		var work: Variant = work_by_uid.get(uid, null)
		var label := "Layer %d" % (document.layer_index_by_uid(uid) + 1)
		if base == null and work != null:
			lines.append("%s · draft addition (kept by Keep Draft)" % label)
		elif doc == null and work != null:
			lines.append("%s · removed externally, edited in draft (conflict)" % label)
		elif work == null and doc != null:
			lines.append("%s · draft deletion%s" % [label, " (conflict)" if base != null and doc != base else " (independent)"])
		elif doc == null and base != null:
			lines.append("%s · removed externally (kept removed)" % label)
		elif base != null and doc is Dictionary and work is Dictionary:
			var keys := {}
			for k in (base as Dictionary).keys():
				keys[k] = true
			for k in (doc as Dictionary).keys():
				keys[k] = true
			for k in (work as Dictionary).keys():
				keys[k] = true
			for k in keys:
				var bv: Variant = (base as Dictionary).get(k, null)
				var dv: Variant = (doc as Dictionary).get(k, null)
				var wv: Variant = (work as Dictionary).get(k, null)
				if wv != bv and dv != bv and wv != dv:
					lines.append("%s · %s: draft=%s, committed=%s (conflict)" % [label, str(k), str(wv), str(dv)])
				elif wv != bv:
					lines.append("%s · %s: draft change (independent)" % [label, str(k)])
				elif dv != bv:
					lines.append("%s · %s: committed change (independent)" % [label, str(k)])
	return lines


## Controlled three-way merge by stable layer UID. `resolution` is empty for an
## automatic merge, or "keep_draft"/"keep_committed" when the user resolves an
## already-raised conflict; independent changes survive either resolution.
func sync_from_document(select_idx: int = -1, resolution: String = "") -> Dictionary:
	if document == null:
		return {"status": "noop", "reason": ""}
	document.ensure_layer_uids()
	if bound_document_id != document.document_id:
		invalidate()
		bound_document_id = document.document_id
		_reset_working_from_document(select_idx)
		return {"status": "synced", "reason": ""}

	var doc_norm := _normalized_stack(document.layers)
	var doc_uids: Array[int] = document.layer_uids.duplicate()
	if not has_uncommitted_draft() and not conflict_pending:
		if base_layer_revision == document.layer_stack_revision and _stacks_equal(working, working_uids, document.layers, document.layer_uids):
			if select_idx >= 0 and select_idx != selected:
				_load_layer_ui(clampi(select_idx, 0, working.size() - 1), false)
			return {"status": "noop", "reason": ""}
		invalidate()
		_reset_working_from_document(select_idx)
		return {"status": "synced", "reason": ""}

	var work_norm := _normalized_stack(working)
	var work_uids: Array[int] = working_uids.duplicate()
	var base_by_uid := {}
	for i in mini(base_snapshot.size(), base_uids.size()):
		base_by_uid[base_uids[i]] = base_snapshot[i]
	var work_by_uid := {}
	for i in work_uids.size():
		if work_uids[i] >= 0:
			work_by_uid[work_uids[i]] = work_norm[i]
	var doc_by_uid := {}
	for i in doc_uids.size():
		doc_by_uid[doc_uids[i]] = doc_norm[i]
	var retained_uids: Array[int] = doc_uids.duplicate()
	var active_uid := work_uids[selected] if selected >= 0 and selected < work_uids.size() else -1

	# A layer deleted in the draft stays deleted unless committed also edited it.
	for uid_v in base_by_uid:
		var uid := int(uid_v)
		if work_by_uid.has(uid) or not doc_by_uid.has(uid):
			continue
		if doc_by_uid[uid] == base_by_uid[uid]:
			retained_uids.erase(uid)
			continue
		if _raise_merge_conflict("A layer deleted in the Node Graph draft was edited externally.", resolution):
			return {"status": "conflict", "reason": conflict_reason}
		if resolution != "keep_committed":
			retained_uids.erase(uid)
		else:
			work_norm.append((doc_by_uid[uid] as Dictionary).duplicate(true))
			work_uids.append(uid)
			work_by_uid[uid] = doc_by_uid[uid]
		# keep_draft: honor the draft deletion and keep the external edit out.

	# A layer removed externally is honored unless the draft actually edited it.
	for uid_v in work_by_uid.duplicate():
		var uid := int(uid_v)
		if uid < 0 or doc_by_uid.has(uid):
			continue
		var base_item: Variant = base_by_uid.get(uid, null)
		if base_item == null or work_by_uid[uid] == base_item or resolution == "keep_committed":
			var at := work_uids.find(uid)
			if at >= 0:
				work_uids.remove_at(at)
				work_norm.remove_at(at)
			work_by_uid.erase(uid)
			retained_uids.erase(uid)
			continue
		if _raise_merge_conflict("A layer with uncommitted Node Graph edits was removed externally.", resolution):
			return {"status": "conflict", "reason": conflict_reason}
		# keep_draft: retain the edited layer and recommit it with the draft.

	# Ordering: honor a draft-only reorder; confront two incompatible reorders.
	var base_order := _relative_order(base_uids, base_uids)
	for uid_v in base_order.duplicate():
		if not retained_uids.has(int(uid_v)) or not work_by_uid.has(int(uid_v)):
			base_order.erase(uid_v)
	var draft_order := _relative_order(work_uids, base_order)
	var doc_order := _relative_order(doc_uids, base_order)
	var order_conflict := false
	if draft_order != doc_order and draft_order != base_order and doc_order != base_order:
		for i in draft_order.size():
			for j in range(i + 1, draft_order.size()):
				var a := int(draft_order[i])
				var b := int(draft_order[j])
				if doc_order.has(a) and doc_order.has(b) and doc_order.find(a) > doc_order.find(b):
					if _raise_merge_conflict("Layer order was changed in both Layers and Node Graph.", resolution):
						return {"status": "conflict", "reason": conflict_reason}
					order_conflict = true
					break
			if order_conflict:
				break
	var draft_reordered := draft_order != base_order and (doc_order == base_order or (order_conflict and resolution == "keep_draft"))

	# Field-level merge for every layer present in both committed and draft state.
	var merged_by_uid := {}
	for i in doc_uids.size():
		var uid := doc_uids[i]
		var doc_item: Dictionary = doc_norm[i]
		if not retained_uids.has(uid):
			continue
		if not work_by_uid.has(uid):
			merged_by_uid[uid] = doc_item.duplicate(true)
			continue
		var work_item: Dictionary = work_by_uid[uid]
		var base_v: Variant = base_by_uid.get(uid, null)
		if base_v == null:
			if work_item != doc_item and resolution != "keep_committed":
				if _raise_merge_conflict("Layer stack diverged without a common base snapshot.", resolution):
					return {"status": "conflict", "reason": conflict_reason}
			merged_by_uid[uid] = (work_item if resolution != "keep_committed" else doc_item).duplicate(true)
			continue
		var base_item: Dictionary = base_v
		var merged_item := base_item.duplicate(true)
		var all_keys := {}
		for k in base_item.keys():
			all_keys[k] = true
		for k in work_item.keys():
			all_keys[k] = true
		for k in doc_item.keys():
			all_keys[k] = true
		for k in all_keys:
			var bv: Variant = base_item.get(k, null)
			var wv: Variant = work_item.get(k, null)
			var dv: Variant = doc_item.get(k, null)
			var w_changed: bool = (wv != bv)
			var d_changed: bool = (dv != bv)
			if w_changed and d_changed and wv != dv:
				if _raise_merge_conflict("Both Layers and Node Graph edited '%s' on Layer %d." % [str(k), i + 1], resolution):
					return {"status": "conflict", "reason": conflict_reason}
				var chosen: Variant = dv if resolution == "keep_committed" else wv
				merged_item[k] = chosen.duplicate(true) if (chosen is Dictionary or chosen is Array) else chosen
			elif w_changed:
				merged_item[k] = wv.duplicate(true) if (wv is Dictionary or wv is Array) else wv
			elif d_changed:
				merged_item[k] = dv.duplicate(true) if (dv is Dictionary or dv is Array) else dv
			else:
				merged_item[k] = bv.duplicate(true) if (bv is Dictionary or bv is Array) else bv
		merged_by_uid[uid] = Graph.normalize_layer(merged_item)
	# Layers added only in the draft survive; draft deletions are not in work_by_uid.
	for i in work_uids.size():
		if work_uids[i] < 0:
			merged_by_uid[work_uids[i]] = work_norm[i].duplicate(true)

	var final_uids: Array[int] = []
	if draft_reordered:
		for uid_v in work_uids:
			var uid := int(uid_v)
			if merged_by_uid.has(uid) and not final_uids.has(uid):
				final_uids.append(uid)
		for uid_v in doc_uids:
			var uid := int(uid_v)
			if not merged_by_uid.has(uid) or final_uids.has(uid):
				continue
			var insert_at := 0
			for back in range(doc_uids.find(uid) - 1, -1, -1):
				var anchor := int(doc_uids[back])
				if final_uids.has(anchor):
					insert_at = final_uids.find(anchor) + 1
					break
			final_uids.insert(insert_at, uid)
	else:
		for uid_v in doc_uids:
			if merged_by_uid.has(int(uid_v)):
				final_uids.append(int(uid_v))
		for uid_v in work_uids:
			if int(uid_v) < 0 and merged_by_uid.has(int(uid_v)):
				final_uids.append(int(uid_v))
	if final_uids.size() > Graph.MAX_LAYERS:
		if _raise_merge_conflict("Merging external layers with uncommitted draft layers exceeds %d layers." % Graph.MAX_LAYERS, resolution):
			return {"status": "conflict", "reason": conflict_reason}
		while final_uids.size() > Graph.MAX_LAYERS:
			var dropped: int = final_uids.pop_back()
			merged_by_uid.erase(dropped)

	var merged_layers: Array = []
	for uid in final_uids:
		merged_layers.append(merged_by_uid[uid])
	invalidate()
	working = merged_layers
	working_uids = final_uids
	base_snapshot = doc_norm.duplicate(true)
	base_uids = doc_uids.duplicate()
	base_layer_revision = document.layer_stack_revision
	draft_revision += 1
	conflict_pending = false
	conflict_reason = ""
	draft_state = DraftState.DRAFT if has_uncommitted_draft() else DraftState.COMMITTED
	var next_sel := select_idx
	if next_sel < 0:
		var followed := working_uids.find(active_uid)
		next_sel = followed if followed >= 0 else selected
	_load_layer_ui(clampi(next_sel, 0, working.size() - 1), false)
	_sync_draft_ui()
	set_message("Preserved uncommitted Node Graph draft across layer update. Keep Layers to commit.")
	return {"status": "merged", "reason": ""}


## Conflict resolution merges independent changes before choosing sides. Keep
## Draft commits the merged working stack; Keep Committed restores the document
## stack. Neither choice throws away edits that never conflicted.
func resolve_conflict(action: String) -> bool:
	match action:
		"keep_draft", "keep_committed":
			var result := sync_from_document(selected, action)
			if result.get("status") == "conflict":
				return false
			return keep_layers()
		"discard_draft":
			discard_draft()
			return true
		"cancel":
			return false
	return false


func discard_draft() -> void:
	if document == null:
		return
	invalidate()
	draft_revision += 1
	_reset_working_from_document(selected)
	layers_changed.emit(selected)
	updated.emit("Discarded uncommitted Node Graph draft and restored committed layers.")
	set_message("Discarded draft edits. Restored committed procedural layers.")


func button(parent: Control, caption: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = caption
	control.pressed.connect(action)
	parent.add_child(control)
	return control


func label(parent: Control, caption: String) -> void:
	var control := Label.new()
	control.text = caption
	parent.add_child(control)


func spin(parent: Control, field: SliderField, minimum: float, maximum: float, step: float, unit: String = "", slider_lo: float = NAN, slider_hi: float = NAN) -> void:
	field.min_value = minimum
	field.max_value = maximum
	field.step = step
	if is_finite(slider_lo) and is_finite(slider_hi):
		field.set_slider_range(slider_lo, slider_hi)
	if not unit.is_empty():
		field.set_unit_suffix(unit)
	field.set_readout_width(44.0)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(field)


func parameter(bar: Control, caption: String, key: String, minimum: float, maximum: float, step: float, unit: String = "", slider_lo: float = NAN, slider_hi: float = NAN) -> void:
	var grp := HBoxContainer.new()
	grp.add_theme_constant_override("separation", 4)
	var lbl := Label.new()
	lbl.text = caption
	lbl.custom_minimum_size.x = 76
	grp.add_child(lbl)
	var field := SliderField.new()
	spin(grp, field, minimum, maximum, step, unit, slider_lo, slider_hi)
	field.value_changed.connect(func(value): set_parameter(key, value))
	bar.add_child(grp)
	parameters[key] = field


func color_parameter(bar: Control, caption: String, key: String) -> void:
	var grp := HBoxContainer.new()
	grp.add_theme_constant_override("separation", 4)
	var lbl := Label.new()
	lbl.text = caption
	lbl.custom_minimum_size.x = 76
	grp.add_child(lbl)
	var field := ColorPickerButton.new()
	field.custom_minimum_size = Vector2(64, 22)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.edit_alpha = false
	field.color_changed.connect(func(color: Color): set_parameter(key, Terrain.rgb_word(color)))
	grp.add_child(field)
	bar.add_child(grp)
	color_parameters[key] = field


func make_graph() -> void:
	var positions := {
		Graph.INPUT: Vector2(30, 32), Graph.NOISE: Vector2(30, 134),
		Graph.BLEND: Vector2(170, 54), Graph.CLAMP: Vector2(313, 55), Graph.OUTPUT: Vector2(475, 55),
		Graph.COLOR_RAMP: Vector2(170, 173), Graph.COLOR_BLEND: Vector2(325, 193), Graph.COLOR_OUTPUT: Vector2(475, 193),
		Graph.EXISTING_COLOR: Vector2(30, 230), Graph.SLOPE: Vector2(30, 326), Graph.SLOPE_MASK: Vector2(170, 326),
		Graph.MASK: Vector2(30, 418), Graph.HEIGHT_MASK: Vector2(170, 418),
		Graph.EXISTING_TILE: Vector2(30, 510), Graph.THRESHOLD: Vector2(170, 510),
		Graph.TILE_SELECT: Vector2(325, 510), Graph.TILE_OUTPUT: Vector2(475, 510)
	}
	var inks := [Color("#F0D060"), Color("#008080"), Color("#D4C89A"), Color("#9C9371"), Color("#AAD9CB"), Color("#E6A871")]
	var types := ["Height", "Noise Δ", "RGB", "Tile ID", "Slope °", "Mask"]
	for name: String in Graph.NODE_NAMES:
		var node := GraphNode.new()
		node.name = name
		node.title = {Graph.INPUT: "Height", Graph.OUTPUT: "Height Output", Graph.TILE_OUTPUT: "Base Tile Output"}.get(name, name)
		node.custom_minimum_size.x = 100
		node.position_offset = positions[name]
		var inputs: Array = Graph.PORTS[name]
		var output := Graph.output_type(name)
		for row in maxi(1, inputs.size()):
			var input_type: int = inputs[row] if not inputs.is_empty() else output
			var description: String = types[input_type]
			if name == Graph.COLOR_BLEND and row < 2:
				description = ["Base RGB", "Paint RGB"][row]
			var has_output := row == 0 and name not in Graph.OUTPUT_NODES
			if has_output and input_type != output:
				description += " → " + types[output]
			label(node, description)
			node.set_slot(row, not inputs.is_empty(), input_type, inks[input_type], has_output, output, inks[output])
		var badge := Label.new()
		badge.text = "[OK]"
		badge.add_theme_font_size_override("font_size", 10)
		node.add_child(badge)
		_node_badges[name] = badge
		nodes.add_child(node)
	_refresh_node_diagnostics()


const NODE_CATALOG_META := {
	Graph.INPUT: ["Inputs", "Committed terrain height (m)"],
	Graph.NOISE: ["Generators", "Simplex height delta (Seed / Scale / Noise)"],
	Graph.EXISTING_COLOR: ["Inputs", "Committed TER vertex color RGB"],
	Graph.EXISTING_TILE: ["Inputs", "Committed TER base tile slot 0–15"],
	Graph.SLOPE: ["Inputs", "Terrain slope angle in degrees"],
	Graph.MASK: ["Inputs", "Constant layer mask weight"],
	Graph.BLEND: ["Terrain", "Adds Noise Δ onto Height"],
	Graph.CLAMP: ["Terrain", "Clamps height to [Min H, Max H]"],
	Graph.COLOR_RAMP: ["Color", "Maps height into RGB low → RGB high"],
	Graph.COLOR_BLEND: ["Color", "Blends Base RGB & Paint RGB by Mask"],
	Graph.HEIGHT_MASK: ["Masks", "Soft height-band mask [Min H, Max H]"],
	Graph.SLOPE_MASK: ["Masks", "Soft slope-angle mask [Slope min, Slope max]"],
	Graph.THRESHOLD: ["Masks", "Binary mask at Tile height threshold"],
	Graph.TILE_SELECT: ["Tiles", "Selects Tile below/above from height & mask"],
	Graph.OUTPUT: ["Outputs", "Writes Height channel (Native TER)"],
	Graph.COLOR_OUTPUT: ["Outputs", "Writes Vertex Color RGB (Native TER)"],
	Graph.TILE_OUTPUT: ["Outputs", "Writes Base Tile ID 0–15 (Native TER)"],
}


func toggle_node_drawer() -> void:
	node_drawer.visible = not node_drawer.visible
	if node_drawer.visible:
		_rebuild_node_catalog()
		node_search_edit.grab_focus()
		node_search_edit.select_all()


func _rebuild_node_catalog() -> void:
	var q := node_search_edit.text.strip_edges().to_lower()
	_catalog_entries.clear()
	node_catalog_list.clear()
	for name: String in Graph.NODE_NAMES:
		var meta: Array = NODE_CATALOG_META.get(name, ["Node", ""])
		var cat := String(meta[0])
		var desc := String(meta[1])
		var hay := ("%s %s %s" % [name, cat, desc]).to_lower()
		if not q.is_empty() and not hay.contains(q):
			continue
		_catalog_entries.append({"name": name, "category": cat, "desc": desc})
		node_catalog_list.add_item("[%s] %s — %s" % [cat, name, desc])
	if node_catalog_list.item_count > 0:
		node_catalog_list.select(0)


func _activate_first_catalog_node() -> void:
	if _catalog_entries.is_empty():
		return
	focus_node(String(_catalog_entries[0]["name"]))
	node_drawer.visible = false


func _activate_selected_catalog_node() -> void:
	var sel := node_catalog_list.get_selected_items()
	var idx := sel[0] if not sel.is_empty() else 0
	if idx >= 0 and idx < _catalog_entries.size():
		focus_node(String(_catalog_entries[idx]["name"]))
		node_drawer.visible = false


func focus_node(node_name: String) -> bool:
	var target: GraphNode = nodes.get_node_or_null(NodePath(node_name)) as GraphNode
	if target == null:
		return false
	for child in nodes.get_children():
		if child is GraphNode:
			(child as GraphNode).selected = (child == target)
	_selected_nodes = [node_name]
	_update_connection_highlights()
	_update_mini_preview(node_name)
	var half := nodes.size * 0.5
	nodes.scroll_offset = target.position_offset * nodes.zoom - half + target.size * 0.5
	set_message("Focused node '%s' (%s)." % [node_name, String(NODE_CATALOG_META.get(node_name, ["", ""])[1])])
	return true


func focus_selected_node() -> bool:
	if _selected_nodes.is_empty():
		return false
	return focus_node(_selected_nodes[_selected_nodes.size() - 1])


func auto_arrange() -> void:
	var columns := {
		0: [Graph.INPUT, Graph.NOISE, Graph.EXISTING_COLOR, Graph.SLOPE, Graph.MASK, Graph.EXISTING_TILE],
		1: [Graph.BLEND, Graph.COLOR_RAMP, Graph.SLOPE_MASK, Graph.HEIGHT_MASK, Graph.THRESHOLD],
		2: [Graph.CLAMP, Graph.COLOR_BLEND, Graph.TILE_SELECT],
		3: [Graph.OUTPUT, Graph.COLOR_OUTPUT, Graph.TILE_OUTPUT],
	}
	for col: int in columns:
		var list: Array = columns[col]
		for row in list.size():
			var gn := nodes.get_node_or_null(NodePath(String(list[row]))) as GraphNode
			if gn != null:
				gn.position_offset = Vector2(36.0 + float(col) * 200.0, 28.0 + float(row) * 108.0)
	set_message("Auto-arranged %d nodes into 4 topological columns." % Graph.NODE_NAMES.size())


func zoom_to_fit() -> void:
	var min_pt := Vector2(INF, INF)
	var max_pt := Vector2(-INF, -INF)
	for child in nodes.get_children():
		if child is GraphNode:
			var gn: GraphNode = child
			min_pt = min_pt.min(gn.position_offset)
			max_pt = max_pt.max(gn.position_offset + gn.size.max(Vector2(120, 72)))
	if not min_pt.is_finite() or not max_pt.is_finite():
		return
	var span := (max_pt - min_pt).max(Vector2(200, 150)) + Vector2(60, 60)
	var avail := nodes.size.max(Vector2(320, 240))
	nodes.zoom = clampf(minf(avail.x / span.x, avail.y / span.y), 0.35, 1.25)
	nodes.scroll_offset = (min_pt - Vector2(24, 24)) * nodes.zoom
	set_message("Framed full node graph (zoom %.0f%%)." % (nodes.zoom * 100.0))


func _on_graph_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		toggle_node_drawer()
		nodes.accept_event()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_SPACE or k == KEY_TAB:
			toggle_node_drawer()
			nodes.accept_event()
		elif k == KEY_F and not event.ctrl_pressed and not event.alt_pressed:
			if not focus_selected_node():
				zoom_to_fit()
			nodes.accept_event()


func _on_graph_node_selected(node: Node) -> void:
	if node is GraphNode:
		var nm := String(node.name)
		if not _selected_nodes.has(nm):
			_selected_nodes.append(nm)
		_update_connection_highlights()
		_update_mini_preview(nm)


func _on_graph_node_deselected(node: Node) -> void:
	if node is GraphNode:
		_selected_nodes.erase(String(node.name))
		_update_connection_highlights()
		if not _selected_nodes.is_empty():
			_update_mini_preview(_selected_nodes[_selected_nodes.size() - 1])


func _update_connection_highlights() -> void:
	_highlighted_nodes.clear()
	if _selected_nodes.is_empty() or working.is_empty():
		for child in nodes.get_children():
			if child is GraphNode:
				(child as GraphNode).modulate = Color(1, 1, 1, 1)
		return
	var links: Dictionary = working[selected].get("links", {})
	var related := {}
	for sel_name: String in _selected_nodes:
		related[sel_name] = true
		# Walk upstream
		var up_q: Array[String] = [sel_name]
		while not up_q.is_empty():
			var cur: String = up_q.pop_back()
			for src_v in links.get(cur, []):
				var src := String(src_v)
				if not src.is_empty() and not related.has(src):
					related[src] = true
					up_q.append(src)
		# Walk downstream
		var dn_q: Array[String] = [sel_name]
		while not dn_q.is_empty():
			var cur: String = dn_q.pop_back()
			for to_k: String in links:
				if (links[to_k] as Array).has(cur) and not related.has(to_k):
					related[to_k] = true
					dn_q.append(to_k)
	for k: String in related:
		_highlighted_nodes.append(k)
	for child in nodes.get_children():
		if child is GraphNode:
			var gn: GraphNode = child
			gn.modulate = Color(1.0, 1.0, 1.0, 1.0) if related.has(String(gn.name)) else Color(0.68, 0.68, 0.68, 0.72)


func _refresh_node_diagnostics() -> void:
	if working.is_empty() or selected < 0 or selected >= working.size():
		return
	var item: Dictionary = working[selected]
	var links: Dictionary = item.get("links", {})
	var clamp_bad := float(item.get("low", 0.0)) > float(item.get("high", 0.0))
	var scale_bad := float(item.get("scale", 28.0)) <= 0.0
	var slope_bad := float(item.get("slope_low", 5.0)) > float(item.get("slope_high", 30.0))
	for name: String in Graph.NODE_NAMES:
		var lbl: Label = _node_badges.get(name, null)
		if lbl == null:
			continue
		var status_txt := "[OK]"
		var tint := Color(0.75, 0.92, 0.75)
		if name == Graph.CLAMP and clamp_bad:
			status_txt = "[ERR: Min H > Max H]"
			tint = Color(1.0, 0.45, 0.35)
		elif name == Graph.NOISE and scale_bad:
			status_txt = "[ERR: Scale <= 0]"
			tint = Color(1.0, 0.45, 0.35)
		elif name == Graph.SLOPE_MASK and slope_bad:
			status_txt = "[ERR: Slope Min > Max]"
			tint = Color(1.0, 0.45, 0.35)
		elif name in Graph.OUTPUT_NODES:
			var row: Array = links.get(name, [])
			if row.is_empty() or String(row[0]).is_empty():
				status_txt = "[UNCONNECTED]"
				tint = Color(0.95, 0.78, 0.35)
			else:
				status_txt = "[ACTIVE]"
				tint = Color(0.55, 0.95, 0.65)
		else:
			var inputs: Array = Graph.PORTS[name]
			if not inputs.is_empty():
				var row: Array = links.get(name, [])
				var missing := 0
				for v in row:
					if String(v).is_empty():
						missing += 1
				if missing == row.size():
					status_txt = "[IDLE]"
					tint = Color(0.72, 0.72, 0.66)
				elif missing > 0 and name != Graph.TILE_SELECT:
					status_txt = "[INCOMPLETE]"
					tint = Color(0.95, 0.72, 0.32)
		lbl.text = status_txt
		lbl.add_theme_color_override("font_color", tint)


func _update_mini_preview(node_name: String) -> void:
	if document == null or document.package == null or document.package.terrain == null or working.is_empty():
		return
	var terrain := document.package.terrain
	var item: Dictionary = Graph.normalize_layer(working[selected])
	var graph := Graph.new()
	var links: Dictionary = item["links"]
	var state := {}
	var order := []
	# Topological order of the selected node and every node upstream of it, so
	# the swatch shows the ACTUAL evaluated node output for the current links
	# and parameters instead of a name-based illustrative formula.
	if not graph.visit(node_name, links, state, order):
		mini_preview_label.text = "%s · invalid graph" % node_name
		return
	for node: String in order:
		var inputs: Array = links.get(node, [])
		var incomplete: bool = (inputs == ["", ""]) if node == Graph.TILE_SELECT else ("" in inputs)
		if incomplete:
			mini_preview_label.text = "%s · incomplete input connection" % node_name
			return
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.seed = int(item["seed"])
	noise.frequency = 1.0 / maxf(0.001, float(item["scale"]))
	var entry := {"layer": item, "order": order, "noise": noise}
	var output_type: int = Graph.new().output_type(node_name)
	var sz := 48
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rad_s := maxi(8, int(round(range_field.value / terrain.SPACING)))
	var min_x := clampi(focus.x - rad_s, 0, terrain.dimensions.x - 1)
	var min_z := clampi(focus.y - rad_s, 0, terrain.dimensions.y - 1)
	var span_x := maxi(1, mini(focus.x + rad_s, terrain.dimensions.x - 1) - min_x)
	var span_z := maxi(1, mini(focus.y + rad_s, terrain.dimensions.y - 1) - min_z)
	var low_h := terrain.min_height
	var span_h := maxf(1.0, terrain.max_height - terrain.min_height)
	var amplitude := maxf(1.0, absf(float(item.get("amplitude", 10.0))))
	for py in sz:
		var tz := min_z + int((float(py) / float(sz - 1)) * float(span_z))
		var row := tz * terrain.dimensions.x
		for px in sz:
			var tx := min_x + int((float(px) / float(sz - 1)) * float(span_x))
			var sample := Vector2i(tx, tz)
			var index := row + tx
			var height := float(terrain.heights[index])
			var color := Terrain.word_color(terrain.material_value(Terrain.Layer.COLOR, index))
			var tile := terrain.material_value(Terrain.Layer.TILES, terrain.block_at(sample)) & 15
			var slope := Graph.source_slope(terrain.heights, terrain.dimensions, sample)
			var values := {}
			graph.evaluate_layer(entry, sample + terrain.origin, height, color, tile, slope, values)
			var value: Variant = values.get(node_name, height)
			var col := Color.GRAY
			match output_type:
				Graph.Port.RGB:
					col = value if value is Color else color
				Graph.Port.TILE:
					var tt := clampf(float(int(value)) / 15.0, 0.0, 1.0)
					col = Color(0.25 + 0.65 * tt, 0.28 + 0.55 * tt, 0.20 + 0.45 * tt, 1.0)
				Graph.Port.MASK:
					var mask_value := clampf(float(value), 0.0, 1.0)
					col = Color(mask_value, mask_value, mask_value, 1.0)
				Graph.Port.SLOPE:
					var st := clampf(float(value) / 90.0, 0.0, 1.0)
					col = Color(st * 0.6, st * 0.9, st * 0.85, 1.0)
				Graph.Port.DELTA:
					var dt := clampf(float(value) / (amplitude * 2.0) + 0.5, 0.0, 1.0)
					col = Color(0.08 + 0.86 * dt, 0.12 + 0.76 * dt, 0.25 + 0.55 * dt, 1.0)
				_:
					var ht := clampf((float(value) - low_h) / span_h, 0.0, 1.0)
					col = Color(ht * 0.95, ht * 0.86, ht * 0.52, 1.0)
			img.set_pixel(px, py, col)
	mini_preview_rect.texture = ImageTexture.create_from_image(img)
	mini_preview_label.text = "%s · actual node output%s\n%s" % [node_name, " · " + String(_node_badges.get(node_name).text if _node_badges.has(node_name) else ""), String(NODE_CATALOG_META.get(node_name, ["", ""])[1])]


func _schedule_live_preview() -> void:
	if live_check.button_pressed and document != null:
		live_timer.start()


func duplicate_layer() -> void:
	if working.is_empty() or working.size() >= Graph.MAX_LAYERS:
		return
	_clear_v2_history()
	var copy: Dictionary = (working[selected] as Dictionary).duplicate(true)
	working.insert(selected + 1, copy)
	working_uids.insert(selected + 1, _next_draft_uid)
	_next_draft_uid -= 1
	_load_layer_ui(selected + 1, false)
	_mark_draft_mutated()
	set_message("Duplicated Layer %d as Layer %d." % [selected, selected + 1])


func copy_layer() -> void:
	if working.is_empty():
		return
	_copied_layer = (working[selected] as Dictionary).duplicate(true)
	set_message("Copied Layer %d parameters and links." % (selected + 1))


func paste_layer() -> void:
	if _copied_layer.is_empty() or working.is_empty():
		set_message("Copy a layer first before pasting.")
		return
	_clear_v2_history()
	working[selected] = _copied_layer.duplicate(true)
	_load_layer_ui(selected, false)
	_mark_draft_mutated()
	set_message("Pasted layer parameters and links into Layer %d." % (selected + 1))


## One-click guided example: a complete, valid Height + RGB + Base Tile chain with
## meaningful parameters, so an uninstructed user can press Preview and see a result.
func load_example() -> void:
	if document == null or working.is_empty():
		return
	if _selected_layer_has_v2():
		load_v2_example()
		return
	_clear_v2_history()
	var item: Dictionary = working[selected]
	item["enabled"] = true
	item["opacity"] = 1.0
	item["seed"] = 42.0
	item["scale"] = 48.0
	item["amplitude"] = 18.0
	item["low"] = -50.0
	item["high"] = 150.0
	item["color_low"] = Terrain.rgb_word(Color(0.22, 0.28, 0.20))
	item["color_high"] = Terrain.rgb_word(Color(0.55, 0.48, 0.33))
	item["tile_low"] = 0
	item["tile_high"] = 3
	item["tile_height"] = 50.0
	var links: Dictionary = item["links"].duplicate(true)
	links[Graph.BLEND] = [Graph.INPUT, Graph.NOISE]
	links[Graph.CLAMP] = [Graph.BLEND]
	links[Graph.OUTPUT] = [Graph.CLAMP]
	links[Graph.COLOR_RAMP] = [Graph.CLAMP]
	links[Graph.COLOR_OUTPUT] = [Graph.COLOR_RAMP]
	links[Graph.TILE_SELECT] = [Graph.CLAMP, ""]
	links[Graph.TILE_OUTPUT] = [Graph.TILE_SELECT]
	item["links"] = links
	working[selected] = Graph.normalize_layer(item)
	_mark_draft_mutated()
	_load_layer_ui(selected, false)
	problems_box.visible = false
	set_message("Example chain: Height → Noise Δ (48 m, ±18 m) → Clamp → Height Output; RGB ramp → Color Output; Height → Tile Select → Base Tile. Press Preview, then Bake.")


func reset_selected_layer() -> void:
	if document == null or working.is_empty():
		return
	_clear_v2_history()
	working[selected] = Graph.layer()
	_mark_draft_mutated()
	_load_layer_ui(selected, false)
	problems_box.visible = false
	set_message("Layer reset to the default Height → Noise → Clamp → Output chain. Preview when ready.")


## Actionable diagnostics for the selected layer and the draft stack. Never a silent
## no-op: an unconnected output or invalid parameter is named explicitly.
func diagnostics() -> Array[String]:
	var result: Array[String] = []
	if document == null:
		result.append("No map is open. Open a map before using the Node Graph.")
		return result
	var graph := Graph.new()
	if not graph.validate_stack(working):
		result.append("Stack: " + graph.error)
	if _selected_layer_has_v2():
		var status := Graph.layer_graph_status(working[selected])
		var kind := String(status.get("kind", ""))
		if kind != NodeGraphV2.STATUS_VALID and kind != NodeGraphV2.STATUS_INCOMPLETE:
			result.append("Graph v2: " + String(status.get("error", "malformed or unsupported graph data.")))
			return result
		var v2_graph: Dictionary = status.get("graph", {})
		var comp := NodeGraphV2.compile_graph_raw(v2_graph)
		if not bool(comp.get("ok", false)):
			result.append("Graph v2 draft (editable, not ready for preview/bake): " + String(comp.get("error", "evaluation not ready.")))
		else:
			var outputs: Dictionary = comp.get("outputs", {})
			result.append("Graph v2 nodes: %d · edges: %d · active outputs height=%s color=%s tile=%s (one per channel)" % [
				(v2_graph.get("nodes", []) as Array).size(), (v2_graph.get("edges", []) as Array).size(),
				String(outputs.get("height", "")) if not String(outputs.get("height", "")).is_empty() else "none",
				String(outputs.get("color", "")) if not String(outputs.get("color", "")).is_empty() else "none",
				String(outputs.get("tile", "")) if not String(outputs.get("tile", "")).is_empty() else "none"])
		if result.is_empty():
			result.append("No problems: the Graph v2 draft validates deterministically.")
		return result
	var item: Dictionary = working[selected] if selected >= 0 and selected < working.size() else {}
	if not item.is_empty():
		var links: Dictionary = item.get("links", {})
		for output: String in [Graph.OUTPUT, Graph.COLOR_OUTPUT, Graph.TILE_OUTPUT]:
			var row: Array = links.get(output, [])
			if row.is_empty() or String(row[0]).is_empty():
				result.append("%s is not connected; that channel will not be produced by this layer." % output)
		if float(item.get("low", 0.0)) > float(item.get("high", 0.0)):
			result.append("Clamp minimum is above maximum; fix Min H / Max H.")
		if float(item.get("scale", 0.0)) <= 0.0:
			result.append("Noise scale must be positive.")
	if result.is_empty():
		result.append("No problems: the selected layer's parameters are valid and Height, RGB and Base Tile outputs are connected.")
	return result


func show_problems() -> void:
	var lines := diagnostics()
	problems_label.text = "
".join(lines)
	problems_box.visible = true
	set_message(lines[0])


func load_layer(index: int) -> void:
	_clear_v2_history()
	_load_layer_ui(index, false)


func _load_layer_ui(index: int, clear_preview_flag: bool = false) -> void:
	if clear_preview_flag:
		invalidate()
	loading = true
	if working.is_empty():
		working = [Graph.layer()]
		working_uids.clear()
		working_uids.append(_next_draft_uid)
		_next_draft_uid -= 1
	selected = clampi(index, 0, working.size() - 1)
	layer_select.clear()
	for i in working.size():
		layer_select.add_item("Layer %d" % (i + 1))
	layer_select.select(selected)
	var item: Dictionary = working[selected]
	enabled.button_pressed = item["enabled"]
	for key: String in parameters:
		parameters[key].set_value_no_signal(item[key])
	for key: String in color_parameters:
		color_parameters[key].color = Terrain.word_color(int(item[key]))
	if _selected_layer_has_v2():
		_refresh_v2_ui()
	else:
		if nodes != null:
			nodes.visible = true
		if v2_nodes != null:
			v2_nodes.visible = false
		if v2_inspector_sec != null:
			v2_inspector_sec.visible = false
		render_connections()
		_refresh_node_diagnostics()
		_update_connection_highlights()
		if not _selected_nodes.is_empty():
			_update_mini_preview(_selected_nodes[_selected_nodes.size() - 1])
	loading = false


func _mark_draft_mutated() -> void:
	draft_revision += 1
	draft_state = DraftState.DRAFT if has_uncommitted_draft() else DraftState.COMMITTED
	invalidate()
	if _selected_layer_has_v2():
		_refresh_v2_ui()
	else:
		_refresh_node_diagnostics()
		_update_connection_highlights()
		if not _selected_nodes.is_empty():
			_update_mini_preview(_selected_nodes[_selected_nodes.size() - 1])
	_sync_draft_ui()
	_schedule_live_preview()


func render_connections() -> void:
	nodes.clear_connections()
	var links: Dictionary = working[selected]["links"]
	for to: String in links:
		for port in links[to].size():
			var source: String = links[to][port]
			if source != "":
				nodes.connect_node(source, 0, to, port)


func connect_nodes(from: StringName, _from_port: int, to: StringName, port: int) -> void:
	_clear_v2_history()
	var links: Dictionary = working[selected]["links"].duplicate(true)
	links[String(to)][port] = String(from)
	var graph := Graph.new()
	if graph.validate_links(links, true):
		working[selected]["links"] = links
		render_connections()
		_mark_draft_mutated()
	else:
		set_message(graph.error)


func disconnect_nodes(_from: StringName, _from_port: int, to: StringName, port: int) -> void:
	_clear_v2_history()
	working[selected]["links"][String(to)][port] = ""
	render_connections()
	_mark_draft_mutated()


func add_layer() -> void:
	if working.size() < Graph.MAX_LAYERS:
		_clear_v2_history()
		working.append(Graph.layer())
		working_uids.append(_next_draft_uid)
		_next_draft_uid -= 1
		_load_layer_ui(working.size() - 1, false)
		_mark_draft_mutated()


func remove_layer() -> void:
	if working.size() > 1:
		_clear_v2_history()
		working.remove_at(selected)
		if selected < working_uids.size():
			working_uids.remove_at(selected)
		_load_layer_ui(mini(selected, working.size() - 1), false)
		_mark_draft_mutated()


func move_layer(direction: int) -> void:
	var next := selected + direction
	if next >= 0 and next < working.size():
		_clear_v2_history()
		var item: Dictionary = working.pop_at(selected)
		working.insert(next, item)
		if selected < working_uids.size():
			var uid: int = working_uids.pop_at(selected)
			working_uids.insert(next, uid)
		_load_layer_ui(next, false)
		_mark_draft_mutated()


func set_parameter(key: String, value: Variant) -> void:
	if not loading and selected >= 0 and selected < working.size():
		if working[selected].get(key) == value:
			return
		_clear_v2_history()
		working[selected][key] = value
		_mark_draft_mutated()


func invalidate(clear_preview: bool = true) -> void:
	generation += 1
	var had_prev := (draft_state == DraftState.PREVIEW) or (document != null and document.has_preview())
	if clear_preview:
		if bake_button != null:
			_set_tip_state(bake_button, false, "No preview is available to bake; run Preview first.")
		if preview_channel != null:
			preview_channel.disabled = true
		if document:
			if document.preview_owner == "node" or document.preview_owner.is_empty():
				document.clear_preview()
			preview_display.emit(-1)
		if draft_state == DraftState.PREVIEW:
			draft_state = DraftState.DRAFT if has_uncommitted_draft() else DraftState.COMMITTED
		if had_prev:
			preview_state_changed.emit(false)
	_preview_queued = false
	if worker.is_started():
		if not job_cancel_token.is_empty():
			job_cancel_token[0] = true
		set_message("Preview discarded. Finish the current evaluation before retrying.")


func clear_preview_only() -> void:
	_preview_queued = false
	invalidate()
	_sync_draft_ui()


func preview() -> void:
	if document == null:
		return
	# Rapid edits must not accumulate obsolete preview tasks: while one worker
	# runs, request one latest-revision retry instead of spawning a second thread.
	if worker.is_started():
		_preview_queued = true
		_preview_coalesced_requests += 1
		if not job_cancel_token.is_empty():
			job_cancel_token[0] = true
		return
	if document.has_active_edit_gesture():
		set_message("Finish the current edit gesture before evaluating Node Studio.")
		return
	_preview_queued = false
	# An owned composition stays visible until the user cancels it; a Node
	# Preview must not silently take over another tool's surface.
	if document.has_active_preview_context() and document.preview_owner != "node":
		set_message("Cancel the current preview before evaluating Node Studio.")
		return
	# Validate before touching the previous preview: an invalid evaluation must
	# not erase a still-valid preview or mutate the committed document.
	var preview_graph := Graph.new()
	if not preview_graph.validate_stack(working):
		set_message("[ERR] " + preview_graph.error)
		return
	for layer_v in working:
		if not (layer_v is Dictionary) or not Graph.is_v2_layer(layer_v):
			continue
		var layer_status := Graph.layer_graph_status(layer_v)
		if String(layer_status.get("kind", "")) != NodeGraphV2.STATUS_VALID:
			set_message("[ERR] Graph v2 is not evaluation-ready: " + String(layer_status.get("error", "incomplete draft")))
			return
	var prepare_start := Time.get_ticks_usec()
	invalidate(false)
	var terrain := document.package.terrain
	var surface := preview_graph.material_snapshot(working, terrain, focus, range_field.value)
	# Immutable snapshot: the worker never touches the live working stack,
	# terrain heights or document state. Every later mutation changes
	# draft_revision / document revision and makes this result stale.
	var snapshot_layers: Array = working.duplicate(true)
	var snapshot_heights: PackedFloat32Array = terrain.heights.duplicate()
	var v2_digests: Array[String] = []
	for layer_v in snapshot_layers:
		if layer_v is Dictionary and Graph.is_v2_layer(layer_v):
			v2_digests.append(NodeGraphV2.graph_digest(Graph.v2_graph(layer_v as Dictionary)))
	var cancel_token: Array = [false]
	job_cancel_token = cancel_token
	var job := preview_graph.compute_channels.bind(snapshot_layers, snapshot_heights,
		terrain.dimensions, terrain.origin, focus, range_field.value, document.package.granularity, surface, cancel_token)
	var prepare_usec := Time.get_ticks_usec() - prepare_start
	var start_usec := Time.get_ticks_usec()
	var start_error := worker.start(job)
	if start_error != OK:
		set_message("Unable to start the preview worker.")
		last_preview_metrics = {"prepare_usec": prepare_usec, "start_error": start_error, "worker_started": false}
		return
	job_generation = generation
	job_graph = preview_graph
	job_document = document
	job_document_id = document.document_id
	job_document_generation = document_generation
	job_revision = document.edit_revision
	job_layer_revision = document.layer_stack_revision
	job_draft_revision = draft_revision
	job_color_revision = document.color_revision
	job_sculpt_revision = document.sculpt_revision
	job_shape_revision = document.shape_revision
	job_color_hash = terrain.color_edits.hash()
	job_tile_hash = terrain.tile_edits.hash()
	job_focus = focus
	job_range = float(range_field.value)
	job_preview_generation = document.preview_generation
	job_started_usec = start_usec
	job_prepare_usec = prepare_usec
	job_v2_digests = v2_digests
	_set_tip_state(preview_button, false, "Preview is already evaluating…")
	set_message("Evaluating preview…")


func _current_v2_digests() -> Array[String]:
	var out: Array[String] = []
	for layer_v in working:
		if layer_v is Dictionary and Graph.is_v2_layer(layer_v):
			out.append(NodeGraphV2.graph_digest(Graph.v2_graph(layer_v as Dictionary)))
	return out


func _process(_delta: float) -> void:
	if worker.is_started() and not worker.is_alive():
		var finished_usec := Time.get_ticks_usec()
		var result: Variant = worker.wait_to_finish()
		job_graph = null
		_set_tip_state(preview_button, true, "")
		var admission_start := Time.get_ticks_usec()
		var accepted := false
		var cancelled_result: bool = result is Dictionary and bool((result as Dictionary).get("cancelled", false))
		if cancelled_result:
			_set_tip_state(preview_button, true, "")
			_preview_cancelled_jobs += 1
		elif result is Dictionary:
			accepted = accept_preview(result)
		var admission_usec := Time.get_ticks_usec() - admission_start
		last_preview_metrics = {
			"prepare_usec": job_prepare_usec,
			"evaluation_wall_usec": maxi(0, finished_usec - job_started_usec),
			"admission_usec": admission_usec,
			"worker_started": true,
			"accepted": accepted,
			"cancelled": cancelled_result,
			"coalesced_requests": _preview_coalesced_requests,
			"cancelled_jobs": _preview_cancelled_jobs,
			"stale_rejected": _preview_stale_rejected,
			"bounded_outstanding": 1,
			"draft_revision": draft_revision,
		}
		job_document = null
		if _preview_queued:
			_preview_queued = false
			preview()


func accept_preview(result: Dictionary) -> bool:
	if (document == null or generation != job_generation or document != job_document
		or document.document_id != job_document_id or document_generation != job_document_generation
		or document.edit_revision != job_revision
		or document.layer_stack_revision != job_layer_revision or draft_revision != job_draft_revision
		or _current_v2_digests() != job_v2_digests
		or focus != job_focus or not is_equal_approx(float(range_field.value), job_range)
		or document.preview_generation != job_preview_generation
		or (document.preview_owner != "" and document.preview_owner != "node")
		or document.package == null or document.package.terrain == null
		or document.color_revision != job_color_revision
		or document.sculpt_revision != job_sculpt_revision
		or document.shape_revision != job_shape_revision
		or document.package.terrain.color_edits.hash() != job_color_hash
		or document.package.terrain.tile_edits.hash() != job_tile_hash
		or document.has_active_edit_gesture()):
		_preview_stale_rejected += 1
		return false
	if not bool(result.get("ok", true)):
		set_message("[ERR] " + String(result.get("error", "Graph evaluation failed.")))
		return false
	var materials: Dictionary = result["materials"]
	if not document.show_preview(result["heights"], materials, "node", true):
		set_message(document.error)
		return false
	preview_generation += 1
	draft_state = DraftState.PREVIEW
	_set_tip_state(bake_button, document.has_preview(), "No preview is available to bake; run Preview first.")
	preview_channel.disabled = bake_button.disabled
	show_preview_channel()
	preview_state_changed.emit(document.has_preview())
	_sync_draft_ui()
	layers_changed.emit(selected)
	set_message("Preview: %d heights · %d colors · %d tile blocks. Switch to 3D/2D to inspect or Bake to commit." % [
		result["heights"].size(), materials[Terrain.Layer.COLOR].size(), materials[Terrain.Layer.TILES].size()])
	return true


func show_preview_channel() -> void:
	if document == null or not document.has_preview():
		return
	var layer := Terrain.Layer.HEIGHT
	if preview_channel.selected > 0:
		layer = [Terrain.Layer.HEIGHT, Terrain.Layer.COLOR, Terrain.Layer.TILES][preview_channel.selected - 1]
	else:
		var materials := document.package.terrain.material_previews
		if materials.has(Terrain.Layer.COLOR):
			layer = Terrain.Layer.COLOR
		elif materials.has(Terrain.Layer.TILES):
			layer = Terrain.Layer.TILES
	preview_display.emit(layer)


func keep_layers() -> bool:
	if document == null:
		return false
	var graph := Graph.new()
	if not graph.validate_stack(working):
		set_message(graph.error)
		return false
	if not document.replace_procedural_layers(working, selected, working_uids):
		set_message(document.error)
		return false
	document.ensure_layer_uids()
	working = _normalized_stack(document.layers)
	working_uids = document.layer_uids.duplicate()
	base_snapshot = working.duplicate(true)
	base_uids = working_uids.duplicate()
	base_layer_revision = document.layer_stack_revision
	conflict_pending = false
	conflict_reason = ""
	draft_state = DraftState.COMMITTED
	_v2_undo_stack.clear()
	_v2_redo_stack.clear()
	_load_layer_ui(clampi(selected, 0, working.size() - 1), false)
	_sync_draft_ui()
	layers_changed.emit(selected)
	updated.emit("Committed node stack to document history (1 undo step). Save Project to persist.")
	set_message("Layers committed to history. Terrain changes only on Bake.")
	return true


func bake() -> void:
	if document == null:
		return
	var bake_graph := Graph.new()
	if not bake_graph.validate_stack(working):
		set_message("[ERR] " + bake_graph.error)
		return
	for layer_v in working:
		if not (layer_v is Dictionary) or not Graph.is_v2_layer(layer_v):
			continue
		var layer_status := Graph.layer_graph_status(layer_v)
		if String(layer_status.get("kind", "")) != NodeGraphV2.STATUS_VALID:
			set_message("[ERR] Graph v2 is not evaluation-ready; bake refused and preview preserved: " + String(layer_status.get("error", "incomplete draft")))
			return
	var heights := document.preview_after.size()
	var materials := document.package.terrain.material_previews
	var colors: int = materials.get(Terrain.Layer.COLOR, {}).size()
	var tiles: int = materials.get(Terrain.Layer.TILES, {}).size()
	if not document.bake_preview(working, working_uids, "node"):
		set_message(document.error)
		return
	document.ensure_layer_uids()
	working = _normalized_stack(document.layers)
	working_uids = document.layer_uids.duplicate()
	base_snapshot = working.duplicate(true)
	base_uids = working_uids.duplicate()
	base_layer_revision = document.layer_stack_revision
	conflict_pending = false
	conflict_reason = ""
	draft_state = DraftState.BAKED
	_v2_undo_stack.clear()
	_v2_redo_stack.clear()
	_update_v2_undo_buttons()
	_set_tip_state(bake_button, false, "No preview is available to bake; run Preview first.")
	preview_channel.disabled = true
	preview_display.emit(-1)
	preview_state_changed.emit(false)
	_load_layer_ui(clampi(selected, 0, working.size() - 1), false)
	_sync_draft_ui()
	layers_changed.emit(selected)
	updated.emit("Baked %d heights · %d colors · %d tile blocks (1 atomic undo step)." % [heights, colors, tiles])


func close_studio() -> void:
	invalidate()
	document = null
	bound_document_id = -1
	bound_open_generation = -1
	base_layer_revision = -1
	conflict_pending = false
	conflict_reason = ""
	draft_state = DraftState.COMMITTED
	_v2_undo_stack.clear()
	_v2_redo_stack.clear()
	selected_v2_node_id = ""
	_sync_draft_ui()


func set_message(value: String) -> void:
	message.text = value
	message.tooltip_text = value


func _exit_tree() -> void:
	if not job_cancel_token.is_empty():
		job_cancel_token[0] = true
	if worker.is_started():
		worker.wait_to_finish()
