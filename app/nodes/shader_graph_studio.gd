extends VBoxContainer
## Docked Procedural Terrain Shader Graph Studio (SAIHANDOFF-2 W9: R21).
##
## Full interactive typed GraphEdit + searchable 26-node palette + dynamic node
## parameter & multi-stop ColorRamp editor + selected-node Solo preview + Live/Bake
## integration with MapDocument non-destructive shader_layers and Native TER export.

const ShaderGraph := preload("res://nodes/shader_graph.gd")
const Document := preload("res://core/map_document.gd")
const ColorLayers := preload("res://core/color_layers.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const SliderField := preload("res://themes/slider_field.gd")
const CollapsibleSection := preload("res://ui/collapsible_section.gd")

signal updated(message: String)
signal shader_layers_changed
signal preview_state_changed(active: bool)
signal viewport_requested

var document: Document
var graph: Dictionary = ShaderGraph.make_default_graph()
var active_shader_layer_uid := -1
var selected_node_id := ""
var solo_mode := false
var focus := Vector2i(128, 128)
var eval_radius_m := 128.0
var last_result: Dictionary = {}

var graph_edit := GraphEdit.new()
var node_search := LineEdit.new()
var node_palette := ItemList.new()
var palette_drawer := VBoxContainer.new()
var live_check := CheckBox.new()
var solo_check := CheckBox.new()
var eval_btn := Button.new()
var add_layer_btn := Button.new()
var bake_btn := Button.new()
var default_btn := Button.new()
var arrange_btn := Button.new()
var fit_btn := Button.new()
var add_node_btn := Button.new()
var viewport_btn := Button.new()
var tier_badge := Label.new()
var status_label := Label.new()

var attributes_panel := VBoxContainer.new()
var preview_swatch := TextureRect.new()
var preview_caption := Label.new()
var node_inspector_box := VBoxContainer.new()
var node_title_label := Label.new()
var delete_node_btn := Button.new()

var _palette_types: Array[String] = []
var _node_counter := 1
var _rebuilding := false
var _live_timer := Timer.new()
var _preview_binding: Dictionary = {}
## NS23 Wave G: Shader Graph draft state. The working graph is a real user
## document concern with its own identity, dirty flag and draft Undo/Redo,
## independent of the committed MapDocument layer stack (no duplicate document
## authority: Keep Shader Layer/Bake remain the only commit paths).
var draft_dirty := false
var draft_revision := 0
var _draft_base_digest := ""
var _draft_last_mutation_key := ""
var _draft_undo_stack: Array[Dictionary] = []
var _draft_redo_stack: Array[Dictionary] = []
var draft_undo_btn := Button.new()
var draft_redo_btn := Button.new()
var draft_label := Label.new()
const DRAFT_HISTORY_LIMIT := 64


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)

	var actions := HFlowContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("h_separation", 4)
	actions.add_theme_constant_override("v_separation", 3)
	add_child(actions)

	eval_btn.text = "Preview Shader"
	eval_btn.pressed.connect(evaluate_and_preview)
	actions.add_child(eval_btn)

	live_check.text = "Live"
	live_check.button_pressed = false
	live_check.toggled.connect(func(on: bool):
		if on and document != null:
			_schedule_live())
	actions.add_child(live_check)

	solo_check.text = "Solo Node"
	solo_check.tooltip_text = "Inspect the selected intermediate node's output directly in the 2D swatch"
	solo_check.toggled.connect(func(on: bool):
		solo_mode = on
		if document != null:
			evaluate_and_preview())
	actions.add_child(solo_check)

	add_layer_btn.text = "Keep Shader Layer"
	add_layer_btn.tooltip_text = "Store this shader graph as a non-destructive Shader Layer in MapDocument (persists in .bzmag and bakes on Native Export)"
	add_layer_btn.pressed.connect(commit_shader_layer)
	actions.add_child(add_layer_btn)

	bake_btn.text = "Bake Native TER"
	bake_btn.tooltip_text = "Bake Tier B native outputs (TER Vertex Color RGB / Base Tile / Height Delta) into committed terrain (1 undo step)"
	bake_btn.pressed.connect(bake_to_native_ter)
	actions.add_child(bake_btn)

	add_node_btn.text = "+ Add Node"
	add_node_btn.pressed.connect(toggle_palette_drawer)
	actions.add_child(add_node_btn)

	draft_undo_btn.text = "Undo Draft"
	draft_undo_btn.tooltip_text = "Undo the last Shader Graph draft edit (independent of the project Undo stack)"
	draft_undo_btn.pressed.connect(undo_draft)
	actions.add_child(draft_undo_btn)
	draft_redo_btn.text = "Redo Draft"
	draft_redo_btn.tooltip_text = "Redo the last undone Shader Graph draft edit"
	draft_redo_btn.pressed.connect(redo_draft)
	actions.add_child(draft_redo_btn)
	draft_label.text = "Draft clean"
	actions.add_child(draft_label)

	default_btn.text = "Default Shader"
	default_btn.pressed.connect(load_default_shader)
	actions.add_child(default_btn)

	arrange_btn.text = "Auto-Arrange"
	arrange_btn.pressed.connect(auto_arrange)
	actions.add_child(arrange_btn)

	fit_btn.text = "Zoom Fit"
	fit_btn.pressed.connect(zoom_to_fit)
	actions.add_child(fit_btn)

	viewport_btn.text = "View 3D/2D"
	viewport_btn.pressed.connect(func(): viewport_requested.emit())
	actions.add_child(viewport_btn)

	tier_badge.text = "[Tier B: Native TER RGB/Tile/Height · Tier A: OutputShaderPreview is Editor-Only]"
	tier_badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(tier_badge)

	# Searchable 26+ node palette drawer
	palette_drawer.visible = false
	palette_drawer.add_theme_constant_override("separation", 3)
	add_child(palette_drawer)
	var pal_row := HBoxContainer.new()
	pal_row.add_theme_constant_override("separation", 4)
	palette_drawer.add_child(pal_row)
	node_search.placeholder_text = "Search shader node (Noise, Voronoi, Blur, Edge, Ramp, Slope, Output…)"
	node_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node_search.text_changed.connect(func(_t: String): _rebuild_palette())
	node_search.text_submitted.connect(func(_t: String): _add_first_palette_node())
	pal_row.add_child(node_search)
	var pal_add := Button.new()
	pal_add.text = "Insert"
	pal_add.pressed.connect(_add_selected_palette_node)
	pal_row.add_child(pal_add)
	var pal_close := Button.new()
	pal_close.text = "Close"
	pal_close.pressed.connect(func(): palette_drawer.visible = false)
	pal_row.add_child(pal_close)
	node_palette.custom_minimum_size.y = 104
	node_palette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node_palette.item_activated.connect(func(_i: int): _add_selected_palette_node())
	palette_drawer.add_child(node_palette)
	_rebuild_palette()

	graph_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graph_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph_edit.right_disconnects = true
	graph_edit.minimap_enabled = false
	graph_edit.show_menu = false
	graph_edit.connection_request.connect(_on_connection_request)
	graph_edit.disconnection_request.connect(_on_disconnection_request)
	graph_edit.node_selected.connect(_on_node_selected)
	graph_edit.node_deselected.connect(_on_node_deselected)
	graph_edit.gui_input.connect(_on_graph_gui_input)
	add_child(graph_edit)

	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.text = "Procedural Terrain Shader Graph ready. Press Preview Shader or + Add Node."
	add_child(status_label)

	_live_timer.one_shot = true
	_live_timer.wait_time = 0.25
	_live_timer.timeout.connect(func():
		if live_check.button_pressed and is_visible_in_tree() and document != null:
			evaluate_and_preview())
	add_child(_live_timer)

	# Build docked Right Attributes panel for Shader Graph
	attributes_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attributes_panel.add_theme_constant_override("separation", 4)
	var prev_sec := CollapsibleSection.new("Shader Swatch Preview", "shader_preview", false)
	attributes_panel.add_child(prev_sec)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 6)
	prev_sec.add_content(prow)
	preview_swatch.custom_minimum_size = Vector2(72, 72)
	preview_swatch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_swatch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prow.add_child(preview_swatch)
	preview_caption.text = "Press Preview Shader to evaluate region."
	preview_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(preview_caption)

	var insp_sec := CollapsibleSection.new("Selected Shader Node", "shader_node_insp", false)
	attributes_panel.add_child(insp_sec)
	var nhead := HBoxContainer.new()
	nhead.add_theme_constant_override("separation", 4)
	insp_sec.add_content(nhead)
	node_title_label.text = "No node selected"
	node_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nhead.add_child(node_title_label)
	delete_node_btn.text = "Delete Node"
	delete_node_btn.disabled = true
	delete_node_btn.pressed.connect(delete_selected_node)
	nhead.add_child(delete_node_btn)
	node_inspector_box.add_theme_constant_override("separation", 4)
	insp_sec.add_content(node_inspector_box)

	rebuild_graph_ui()


func begin(doc: Document, center: Vector2i, layer_uid: int = -1) -> void:
	_preview_binding.clear()
	document = doc
	focus = center
	if doc != null and layer_uid > 0:
		var rec: Dictionary = doc.shader_layer_by_uid(layer_uid)
		if not rec.is_empty():
			active_shader_layer_uid = layer_uid
			graph = ShaderGraph.deserialize_graph(rec.get("graph", {}))
			if graph.is_empty():
				graph = ShaderGraph.make_default_graph()
		else:
			# The requested layer no longer exists: never keep the previous
			# draft graph as if it belonged to this missing layer.
			active_shader_layer_uid = -1
			graph = ShaderGraph.make_default_graph()
	elif doc != null and doc.shader_layers.is_empty():
		active_shader_layer_uid = -1
		graph = ShaderGraph.make_default_graph()
	elif doc != null and not doc.shader_layers.is_empty() and active_shader_layer_uid <= 0:
		var first: Dictionary = doc.shader_layers[0]
		active_shader_layer_uid = int(first.get("uid", -1))
		graph = ShaderGraph.deserialize_graph(first.get("graph", {}))
		if graph.is_empty():
			graph = ShaderGraph.make_default_graph()
	_reset_draft_history()
	rebuild_graph_ui()


## NS23 Wave G draft state helpers ------------------------------------------

func has_uncommitted_draft() -> bool:
	return document != null and ShaderGraph.graph_digest(graph) != _draft_base_digest


func _reset_draft_history() -> void:
	_draft_base_digest = ShaderGraph.graph_digest(graph)
	_draft_undo_stack.clear()
	_draft_redo_stack.clear()
	_draft_last_mutation_key = ""
	draft_dirty = false
	_sync_draft_ui()


func _push_draft_snapshot(key: String = "") -> void:
	if document == null:
		return
	if not key.is_empty() and key == _draft_last_mutation_key:
		return
	_draft_undo_stack.append({
		"graph": ShaderGraph.serialize_graph(graph),
		"selected": selected_node_id,
		"digest": ShaderGraph.graph_digest(graph),
	})
	if _draft_undo_stack.size() > DRAFT_HISTORY_LIMIT:
		_draft_undo_stack.pop_front()
	_draft_redo_stack.clear()
	_draft_last_mutation_key = key
	draft_revision += 1
	draft_dirty = has_uncommitted_draft()
	_sync_draft_ui()


func _sync_draft_ui() -> void:
	draft_dirty = has_uncommitted_draft()
	if draft_undo_btn != null:
		draft_undo_btn.disabled = _draft_undo_stack.is_empty()
	if draft_redo_btn != null:
		draft_redo_btn.disabled = _draft_redo_stack.is_empty()
	if draft_label != null:
		draft_label.text = "Draft modified (rev %d)" % draft_revision if draft_dirty else "Draft clean"


func undo_draft() -> bool:
	if _draft_undo_stack.is_empty():
		return false
	_draft_redo_stack.append({
		"graph": ShaderGraph.serialize_graph(graph),
		"selected": selected_node_id,
	})
	var snapshot: Dictionary = _draft_undo_stack.pop_back()
	graph = ShaderGraph.deserialize_graph(snapshot.get("graph", {}))
	selected_node_id = String(snapshot.get("selected", ""))
	_draft_last_mutation_key = ""
	draft_revision += 1
	rebuild_graph_ui()
	_sync_draft_ui()
	_schedule_live()
	return true


func redo_draft() -> bool:
	if _draft_redo_stack.is_empty():
		return false
	_draft_undo_stack.append({
		"graph": ShaderGraph.serialize_graph(graph),
		"selected": selected_node_id,
		"digest": ShaderGraph.graph_digest(graph),
	})
	var snapshot: Dictionary = _draft_redo_stack.pop_back()
	graph = ShaderGraph.deserialize_graph(snapshot.get("graph", {}))
	selected_node_id = String(snapshot.get("selected", ""))
	_draft_last_mutation_key = ""
	draft_revision += 1
	rebuild_graph_ui()
	_sync_draft_ui()
	_schedule_live()
	return true


func discard_draft() -> bool:
	if document == null or not has_uncommitted_draft():
		return false
	if active_shader_layer_uid > 0:
		begin(document, focus, active_shader_layer_uid)
	else:
		graph = ShaderGraph.make_default_graph()
		selected_node_id = ""
		_reset_draft_history()
		rebuild_graph_ui()
	return true


func _set_param_value(node_id: String, key: String, value: Variant) -> void:
	var n := _find_node(node_id)
	if n.is_empty():
		return
	_push_draft_snapshot("param:%s:%s" % [node_id, key])
	(n["params"] as Dictionary)[key] = value
	draft_dirty = has_uncommitted_draft()
	_sync_draft_ui()
	_schedule_live()


func toggle_palette_drawer() -> void:
	palette_drawer.visible = not palette_drawer.visible
	if palette_drawer.visible:
		_rebuild_palette()
		node_search.grab_focus()


func _rebuild_palette() -> void:
	var q := node_search.text.strip_edges().to_lower()
	_palette_types.clear()
	node_palette.clear()
	var keys := ShaderGraph.NODE_DEFS.keys()
	keys.sort()
	for ntype_v in keys:
		var ntype := String(ntype_v)
		var def: Dictionary = ShaderGraph.NODE_DEFS[ntype]
		var hay := ("%s %s %s %s" % [ntype, def["title"], def["category"], def["desc"]]).to_lower()
		if not q.is_empty() and not hay.contains(q):
			continue
		_palette_types.append(ntype)
		var tier_tag := " [EDITOR-ONLY]" if String(def["tier"]) == "editor" else (" [NATIVE TER]" if String(def["tier"]) == "native" else "")
		node_palette.add_item("[%s] %s%s — %s" % [String(def["category"]), String(def["title"]), tier_tag, String(def["desc"])])
	if node_palette.item_count > 0:
		node_palette.select(0)


func _add_first_palette_node() -> void:
	if _palette_types.is_empty():
		return
	add_node_by_type(_palette_types[0])
	palette_drawer.visible = false


func _add_selected_palette_node() -> void:
	var sel := node_palette.get_selected_items()
	var idx := sel[0] if not sel.is_empty() else 0
	if idx >= 0 and idx < _palette_types.size():
		add_node_by_type(_palette_types[idx])
		palette_drawer.visible = false


func add_node_by_type(ntype: String, pos: Vector2 = Vector2(220, 180)) -> String:
	if not ShaderGraph.NODE_DEFS.has(ntype):
		return ""
	var nodes_arr: Array = graph.get("nodes", [])
	if nodes_arr.size() >= ShaderGraph.MAX_NODES:
		status_label.text = "[ERR] Maximum node count (%d) reached." % ShaderGraph.MAX_NODES
		return ""
	_push_draft_snapshot("")
	var nid := _unique_node_id(ntype.to_lower())
	nodes_arr.append(ShaderGraph.make_node(nid, ntype, pos + Vector2(float(_node_counter % 5) * 24.0, float(_node_counter % 4) * 20.0)))
	graph["nodes"] = nodes_arr
	selected_node_id = nid
	rebuild_graph_ui()
	status_label.text = "Added node '%s' (%s)." % [nid, String(ShaderGraph.NODE_DEFS[ntype]["title"])]
	_schedule_live()
	return nid


func _unique_node_id(prefix: String) -> String:
	var existing := {}
	for n_v in graph.get("nodes", []):
		if n_v is Dictionary:
			existing[String((n_v as Dictionary).get("id", ""))] = true
	while true:
		var cand := "%s_%d" % [prefix, _node_counter]
		_node_counter += 1
		if not existing.has(cand):
			return cand
	return prefix


func delete_selected_node() -> void:
	if selected_node_id.is_empty():
		return
	_push_draft_snapshot("")
	var nodes_arr: Array = graph.get("nodes", [])
	for i in range(nodes_arr.size() - 1, -1, -1):
		if String((nodes_arr[i] as Dictionary).get("id", "")) == selected_node_id:
			nodes_arr.remove_at(i)
	var edges_arr: Array = graph.get("edges", [])
	for i in range(edges_arr.size() - 1, -1, -1):
		var e: Dictionary = edges_arr[i]
		if String(e.get("from", "")) == selected_node_id or String(e.get("to", "")) == selected_node_id:
			edges_arr.remove_at(i)
	var removed := selected_node_id
	selected_node_id = ""
	rebuild_graph_ui()
	status_label.text = "Deleted node '%s'." % removed
	_schedule_live()


func load_default_shader() -> void:
	_push_draft_snapshot("")
	graph = ShaderGraph.make_default_graph()
	selected_node_id = ""
	rebuild_graph_ui()
	status_label.text = "Loaded default Slope & Noise Terrain Shader."
	_schedule_live()


func rebuild_graph_ui() -> void:
	_draft_last_mutation_key = ""
	_rebuilding = true
	graph_edit.clear_connections()
	for child in graph_edit.get_children():
		if child is GraphNode:
			graph_edit.remove_child(child)
			child.queue_free()
	for n_v in graph.get("nodes", []):
		if not (n_v is Dictionary):
			continue
		var n: Dictionary = n_v
		var nid := String(n["id"])
		var ntype := String(n["type"])
		var def: Dictionary = ShaderGraph.NODE_DEFS.get(ntype, {})
		if def.is_empty():
			continue
		var gn := GraphNode.new()
		gn.name = nid
		gn.title = String(def["title"])
		gn.custom_minimum_size.x = 148
		var pos_arr: Array = n.get("pos", [0.0, 0.0])
		gn.position_offset = Vector2(float(pos_arr[0]), float(pos_arr[1])) if pos_arr.size() >= 2 else Vector2.ZERO
		var ins: Array = def["inputs"]
		var outs: Array = def["outputs"]
		var rows := maxi(1, maxi(ins.size(), outs.size()))
		for r in rows:
			var has_in := r < ins.size()
			var has_out := r < outs.size()
			var in_t: int = int((ins[r] as Array)[1]) if has_in else 0
			var out_t: int = int((outs[r] as Array)[1]) if has_out else 0
			var row_lbl := Label.new()
			var in_txt := "%s (%s)" % [String((ins[r] as Array)[0]), ShaderGraph.SOCKET_LABELS[in_t]] if has_in else ""
			var out_txt := "%s (%s)" % [String((outs[r] as Array)[0]), ShaderGraph.SOCKET_LABELS[out_t]] if has_out else ""
			if not in_txt.is_empty() and not out_txt.is_empty():
				row_lbl.text = "%s  →  %s" % [in_txt, out_txt]
			else:
				row_lbl.text = in_txt if not in_txt.is_empty() else out_txt
			gn.add_child(row_lbl)
			gn.set_slot(r, has_in, in_t, ShaderGraph.SOCKET_COLORS[in_t], has_out, out_t, ShaderGraph.SOCKET_COLORS[out_t])
		gn.position_offset_changed.connect(func():
			_push_draft_snapshot("pos:%s" % nid)
			n["pos"] = [gn.position_offset.x, gn.position_offset.y]
			_sync_draft_ui())
		graph_edit.add_child(gn)
		if nid == selected_node_id:
			gn.selected = true
	for e_v in graph.get("edges", []):
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v
		graph_edit.connect_node(String(e["from"]), int(e.get("from_port", 0)), String(e["to"]), int(e.get("to_port", 0)))
	_rebuilding = false
	_rebuild_node_inspector()
	_sync_draft_ui()


func _on_connection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	var candidate: Dictionary = graph.duplicate(true)
	var edges: Array = candidate["edges"]
	for i in range(edges.size() - 1, -1, -1):
		var e: Dictionary = edges[i]
		if String(e.get("to", "")) == String(to_node) and int(e.get("to_port", -1)) == to_port:
			edges.remove_at(i)
	edges.append({"from": String(from_node), "from_port": from_port, "to": String(to_node), "to_port": to_port})
	var validator := ShaderGraph.new()
	if not validator.validate_graph(candidate):
		status_label.text = "[ERR] " + validator.error
		return
	_push_draft_snapshot("")
	graph = candidate
	rebuild_graph_ui()
	status_label.text = "Connected %s → %s." % [String(from_node), String(to_node)]
	_schedule_live()


func _on_disconnection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	_push_draft_snapshot("")
	var edges: Array = graph.get("edges", [])
	for i in range(edges.size() - 1, -1, -1):
		var e: Dictionary = edges[i]
		if String(e.get("from", "")) == String(from_node) and int(e.get("from_port", -1)) == from_port \
			and String(e.get("to", "")) == String(to_node) and int(e.get("to_port", -1)) == to_port:
			edges.remove_at(i)
	rebuild_graph_ui()
	status_label.text = "Disconnected %s → %s." % [String(from_node), String(to_node)]
	_schedule_live()


func _on_node_selected(node: Node) -> void:
	if node is GraphNode:
		_draft_last_mutation_key = ""
		selected_node_id = String(node.name)
		_rebuild_node_inspector()
		if solo_mode and document != null:
			evaluate_and_preview()


func _on_node_deselected(node: Node) -> void:
	if node is GraphNode and String(node.name) == selected_node_id:
		selected_node_id = ""
		_rebuild_node_inspector()


func _on_graph_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		toggle_palette_drawer()
		graph_edit.accept_event()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_SPACE or k == KEY_TAB:
			toggle_palette_drawer()
			graph_edit.accept_event()
		elif k == KEY_DELETE and not selected_node_id.is_empty():
			delete_selected_node()
			graph_edit.accept_event()


func _find_node(nid: String) -> Dictionary:
	for n_v in graph.get("nodes", []):
		if n_v is Dictionary and String((n_v as Dictionary).get("id", "")) == nid:
			return n_v as Dictionary
	return {}


func _rebuild_node_inspector() -> void:
	for child in node_inspector_box.get_children():
		node_inspector_box.remove_child(child)
		child.queue_free()
	var n := _find_node(selected_node_id)
	if n.is_empty():
		node_title_label.text = "No node selected"
		delete_node_btn.disabled = true
		return
	var ntype := String(n["type"])
	var edit_nid := String(n["id"])
	var def: Dictionary = ShaderGraph.NODE_DEFS.get(ntype, {})
	node_title_label.text = "%s (%s)" % [String(def.get("title", ntype)), selected_node_id]
	delete_node_btn.disabled = false
	var desc_lbl := Label.new()
	desc_lbl.text = String(def.get("desc", ""))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node_inspector_box.add_child(desc_lbl)
	var params: Dictionary = n.get("params", {})
	for key_v in params.keys():
		var key := String(key_v)
		var val: Variant = params[key]
		if key == "stops" and val is Array:
			_add_ramp_editor(node_inspector_box, n)
		elif key == "color" and val is Array and (val as Array).size() >= 3:
			var row := HBoxContainer.new()
			var lbl := Label.new(); lbl.text = "Color"; lbl.custom_minimum_size.x = 76; row.add_child(lbl)
			var pick := ColorPickerButton.new()
			pick.edit_alpha = false
			pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var ca: Array = val
			pick.color = Color(float(ca[0]), float(ca[1]), float(ca[2]), 1.0)
			pick.color_changed.connect(func(c: Color):
				_set_param_value(edit_nid, key, [c.r, c.g, c.b])
				_schedule_live())
			row.add_child(pick)
			node_inspector_box.add_child(row)
		elif val is bool:
			var chk := CheckBox.new()
			chk.text = key
			chk.button_pressed = bool(val)
			chk.toggled.connect(func(on: bool):
				_set_param_value(edit_nid, key, on)
				_schedule_live())
			node_inspector_box.add_child(chk)
		elif val is String:
			var row := HBoxContainer.new()
			var lbl := Label.new(); lbl.text = key; lbl.custom_minimum_size.x = 76; row.add_child(lbl)
			var opts := _enum_options_for(ntype, key)
			if not opts.is_empty():
				var opt := OptionButton.new()
				opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				for o: String in opts:
					opt.add_item(o)
				var sel_i := maxi(0, opts.find(String(val)))
				opt.select(sel_i)
				opt.item_selected.connect(func(idx: int):
					_set_param_value(edit_nid, key, opts[idx])
					_schedule_live())
				row.add_child(opt)
			else:
				var le := LineEdit.new()
				le.text = String(val)
				le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				le.text_changed.connect(func(t: String):
					_set_param_value(edit_nid, key, t)
					_schedule_live())
				row.add_child(le)
			node_inspector_box.add_child(row)
		elif val is int or val is float:
			var row := HBoxContainer.new()
			var lbl := Label.new(); lbl.text = key; lbl.custom_minimum_size.x = 76; row.add_child(lbl)
			var sf := SliderField.new()
			sf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sf.min_value = -10000.0
			sf.max_value = 10000.0
			sf.step = 1.0 if (val is int or key in ["seed", "octaves", "radius", "slot_low", "slot_high"]) else 0.05
			sf.set_slider_range(_slider_lo(key), _slider_hi(key))
			sf.value = float(val)
			var is_int := val is int or key in ["seed", "octaves", "radius", "slot_low", "slot_high"]
			sf.value_changed.connect(func(v: float):
				_set_param_value(edit_nid, key, int(round(v)) if is_int else v)
				_schedule_live())
			row.add_child(sf)
			node_inspector_box.add_child(row)


func _add_ramp_editor(parent: Control, node_dict: Dictionary) -> void:
	var ramp_nid := String(node_dict.get("id", ""))
	var params: Dictionary = node_dict["params"]
	var stops: Array = params.get("stops", [])
	var hdr := Label.new()
	hdr.text = "Color Ramp Stops (%d)" % stops.size()
	parent.add_child(hdr)
	for i in stops.size():
		var st: Dictionary = stops[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var pos_f := SliderField.new()
		pos_f.min_value = 0.0; pos_f.max_value = 1.0; pos_f.step = 0.02
		pos_f.set_slider_range(0.0, 1.0)
		pos_f.value = float(st.get("pos", 0.0))
		pos_f.custom_minimum_size.x = 96
		pos_f.value_changed.connect(func(v: float):
			_push_draft_snapshot("ramp:%s:%d:pos" % [ramp_nid, i])
			st["pos"] = clampf(v, 0.0, 1.0)
			_sync_draft_ui()
			_schedule_live())
		row.add_child(pos_f)
		var cp := ColorPickerButton.new()
		cp.edit_alpha = false
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ca: Array = st.get("color", [0.5, 0.5, 0.5])
		cp.color = Color(float(ca[0]), float(ca[1]), float(ca[2]), 1.0)
		cp.color_changed.connect(func(c: Color):
			_push_draft_snapshot("ramp:%s:%d:color" % [ramp_nid, i])
			st["color"] = [c.r, c.g, c.b]
			_sync_draft_ui()
			_schedule_live())
		row.add_child(cp)
		var rm := Button.new()
		rm.text = "−"
		rm.tooltip_text = "Remove this stop (a Color Ramp keeps at least two stops)"
		rm.disabled = stops.size() <= 2
		rm.pressed.connect(_remove_ramp_stop.bind(ramp_nid, i))
		row.add_child(rm)
		parent.add_child(row)
	var add_stop := Button.new()
	add_stop.text = "+ Add Stop"
	add_stop.pressed.connect(func():
		_push_draft_snapshot("")
		stops.append({"pos": 0.5, "color": [0.5, 0.5, 0.5]})
		_rebuild_node_inspector()
		_schedule_live())
	parent.add_child(add_stop)


## NS23 Wave G: ColorRamp stop removal with the minimum-stop rule (>= 2), one
## draft Undo step, and a clear refusal message for the last removable state.
func _remove_ramp_stop(node_id: String, index: int) -> void:
	var n := _find_node(node_id)
	if n.is_empty():
		return
	var stops: Array = (n["params"] as Dictionary).get("stops", [])
	if stops.size() <= 2:
		status_label.text = "[ERR] A Color Ramp keeps at least two stops."
		return
	_push_draft_snapshot("")
	stops.remove_at(clampi(index, 0, stops.size() - 1))
	_rebuild_node_inspector()
	_schedule_live()


static func _enum_options_for(ntype: String, key: String) -> Array[String]:
	if ntype == "FbmNoise" and key == "noise_type": return ["simplex", "value"]
	if ntype == "Voronoi" and key == "mode": return ["f1", "f2", "edge"]
	if ntype == "Math" and key == "op": return ["add", "sub", "mul", "div", "min", "max", "pow", "invert", "abs", "smoothstep"]
	if ntype == "CurvatureMask" and key == "mode": return ["ridge", "valley", "both"]
	if ntype == "MixBlend" and key == "mode": return ["normal", "multiply", "screen", "overlay", "add", "sub", "min", "max"]
	if ntype == "ColorRamp" and key == "interp": return ["linear", "smooth", "constant"]
	if ntype == "Blur" and key == "mode": return ["gaussian", "box"]
	if ntype == "Morphology" and key == "op": return ["dilate", "erode"]
	return []


static func _slider_lo(key: String) -> float:
	match key:
		"octaves": return 1.0
		"radius": return 0.0
		"slot_low", "slot_high": return 0.0
		"scale": return 4.0
		"in_min", "in_max", "low", "high": return -100.0
		_: return 0.0


static func _slider_hi(key: String) -> float:
	match key:
		"octaves": return 8.0
		"radius": return 8.0
		"slot_low", "slot_high": return 15.0
		"scale": return 256.0
		"seed": return 9999.0
		"in_min", "in_max", "low", "high": return 300.0
		"low_deg", "high_deg": return 90.0
		"rotation_deg": return 360.0
		_: return 1.0


func auto_arrange() -> void:
	_push_draft_snapshot("")
	var nodes_arr: Array = graph.get("nodes", [])
	var col_counts := {}
	for n_v in nodes_arr:
		var n: Dictionary = n_v
		var ntype := String(n["type"])
		var cat := String((ShaderGraph.NODE_DEFS.get(ntype, {}) as Dictionary).get("category", "Masks & Math"))
		var col := 0 if cat == "Inputs" else (1 if cat == "Generators" else (2 if cat == "Masks & Math" else (3 if cat == "Color & Filters" else 4)))
		var row := int(col_counts.get(col, 0))
		col_counts[col] = row + 1
		n["pos"] = [36.0 + float(col) * 215.0, 32.0 + float(row) * 124.0]
	rebuild_graph_ui()
	status_label.text = "Auto-arranged %d shader nodes." % nodes_arr.size()


func zoom_to_fit() -> void:
	var min_pt := Vector2(INF, INF)
	var max_pt := Vector2(-INF, -INF)
	for child in graph_edit.get_children():
		if child is GraphNode:
			var gn: GraphNode = child
			min_pt = min_pt.min(gn.position_offset)
			max_pt = max_pt.max(gn.position_offset + gn.size.max(Vector2(150, 80)))
	if not min_pt.is_finite():
		return
	var span := (max_pt - min_pt).max(Vector2(240, 160)) + Vector2(60, 60)
	var avail := graph_edit.size.max(Vector2(360, 240))
	graph_edit.zoom = clampf(minf(avail.x / span.x, avail.y / span.y), 0.35, 1.25)
	graph_edit.scroll_offset = (min_pt - Vector2(24, 24)) * graph_edit.zoom


func _schedule_live() -> void:
	if live_check.button_pressed and document != null:
		_live_timer.start()


func _capture_preview_binding(region: Rect2i, has_native: bool) -> Dictionary:
	if document == null or document.package == null or document.package.terrain == null:
		return {}
	var terrain := document.package.terrain
	return {
		"document_id": document.document_id,
		"graph_digest": ShaderGraph.graph_digest(graph),
		"source_revision": document.document_id_source_revision(),
		"edit_revision": document.edit_revision,
		"sculpt_revision": document.sculpt_revision,
		"shape_revision": document.shape_revision,
		"color_revision": document.color_revision,
		"shader_revision": document.shader_revision,
		"undo_size": document.undo_stack.size(),
		"edits_hash": document.edits.hash(),
		"color_edits_hash": terrain.color_edits.hash(),
		"tile_edits_hash": terrain.tile_edits.hash(),
		"region": region,
		"focus": focus,
		"eval_radius_m": eval_radius_m,
		"active_shader_layer_uid": active_shader_layer_uid,
		"preview_owner": "shader",
		"preview_generation": document.preview_generation,
		"has_native_outputs": has_native,
	}


func _is_preview_binding_current() -> bool:
	if _preview_binding.is_empty() or document == null or document.package == null or document.package.terrain == null:
		return false
	if not bool(_preview_binding.get("has_native_outputs", false)):
		return false
	if not document.has_preview() or document.preview_owner != "shader":
		return false
	var terrain := document.package.terrain
	if int(_preview_binding.get("document_id", -1)) != document.document_id:
		return false
	if String(_preview_binding.get("graph_digest", "")) != ShaderGraph.graph_digest(graph):
		return false
	if String(_preview_binding.get("source_revision", "")) != document.document_id_source_revision():
		return false
	if int(_preview_binding.get("edit_revision", -1)) != document.edit_revision:
		return false
	if int(_preview_binding.get("sculpt_revision", -1)) != document.sculpt_revision:
		return false
	if int(_preview_binding.get("shape_revision", -1)) != document.shape_revision:
		return false
	if int(_preview_binding.get("color_revision", -1)) != document.color_revision:
		return false
	if int(_preview_binding.get("shader_revision", -1)) != document.shader_revision:
		return false
	if int(_preview_binding.get("undo_size", -1)) != document.undo_stack.size():
		return false
	if int(_preview_binding.get("edits_hash", -1)) != document.edits.hash():
		return false
	if int(_preview_binding.get("color_edits_hash", -1)) != terrain.color_edits.hash():
		return false
	if int(_preview_binding.get("tile_edits_hash", -1)) != terrain.tile_edits.hash():
		return false
	if Vector2i(_preview_binding.get("focus", Vector2i(-999999, -999999))) != focus:
		return false
	if not is_equal_approx(float(_preview_binding.get("eval_radius_m", -1.0)), eval_radius_m):
		return false
	if int(_preview_binding.get("active_shader_layer_uid", -999)) != active_shader_layer_uid:
		return false
	if int(_preview_binding.get("preview_generation", -1)) != document.preview_generation:
		return false
	return true


func evaluate_and_preview() -> Dictionary:
	if document == null or document.package == null or document.package.terrain == null:
		_preview_binding.clear()
		status_label.text = "Open a map before evaluating the Shader Graph."
		return {"ok": false}
	var terrain := document.package.terrain
	var rad_s := maxi(16, int(round(eval_radius_m / terrain.SPACING)))
	var region := Rect2i(focus - Vector2i(rad_s, rad_s), Vector2i(rad_s * 2, rad_s * 2)).intersection(Rect2i(Vector2i.ZERO, terrain.dimensions))
	var runner := ShaderGraph.new()
	var solo_id := selected_node_id if solo_mode and not selected_node_id.is_empty() else ""
	# Evaluate shader inputs against the stable committed baseline (Native + Sculpt + Shape heights,
	# Native + Color Layers RGB, committed tiles), NEVER against transient preview buffers.
	var eval_heights := document.shader_height_baseline()
	var eval_colors := ColorLayers.compose_all(terrain, document.color_layers, terrain.color_edits)
	var eval_tiles := terrain.tile_edits
	var res := runner.evaluate_region(graph, terrain, region, solo_id, eval_heights, eval_colors, eval_tiles)
	last_result = res
	if not bool(res.get("ok", false)):
		# Preserve any existing visualization per ownership policy, but revoke bake authority.
		_preview_binding.clear()
		status_label.text = "[ERR] " + String(res.get("error", "Evaluation failed."))
		return res
	var img: Image = res["preview_image"]
	if img != null and not img.is_empty():
		preview_swatch.texture = ImageTexture.create_from_image(img)
	var native_outs: Array = res.get("native_outputs", [])
	var ed_only := bool(res.get("has_editor_only_output", false))
	preview_caption.text = "%s\nNative TER outputs: %s%s\nRegion %dx%d (halo %d)" % [
		("SOLO: " + solo_id) if not solo_id.is_empty() else "Shader Composite",
		", ".join(native_outs) if not native_outs.is_empty() else "none",
		" · [EDITOR-ONLY PREVIEW]" if ed_only else "",
		region.size.x, region.size.y, int(res.get("halo", 0))]
	# Show live terrain preview on the 3D/2D viewports when no foreign preview owns it.
	# Build height candidates from committed native heights (document.edits / base_heights),
	# never from terrain.heights (which already holds any previous shader preview).
	if not document.has_active_preview_context() or document.preview_owner == "shader":
		var heights_preview := {}
		for idx_v in res["heights"]:
			var idx := int(idx_v)
			if idx < 0 or idx >= document.base_heights.size():
				continue
			var native_base := float(document.edits.get(idx, document.base_heights[idx]))
			heights_preview[idx] = native_base + float(res["heights"][idx_v])
		var mats := {}
		if not (res["colors"] as Dictionary).is_empty():
			mats[Terrain.Layer.COLOR] = res["colors"]
		if not (res["tiles"] as Dictionary).is_empty():
			var tile_words := {}
			for blk_v in res["tiles"]:
				var blk := int(blk_v)
				var base_word := terrain.committed_material_value(Terrain.Layer.TILES, blk)
				tile_words[blk] = (base_word & 0xfff0) | (int(res["tiles"][blk_v]) & 15)
			mats[Terrain.Layer.TILES] = tile_words
		if heights_preview.is_empty() and mats.is_empty():
			_preview_binding.clear()
			if document.has_preview() and document.preview_owner == "shader":
				document.clear_preview()
				preview_state_changed.emit(false)
		else:
			if document.show_preview(heights_preview, mats, "shader", true):
				_preview_binding = _capture_preview_binding(region, true)
				preview_state_changed.emit(true)
			else:
				_preview_binding.clear()
	else:
		_preview_binding.clear()
	status_label.text = "Evaluated %d RGB · %d Tile · %d Height samples (halo %d)." % [
		(res["colors"] as Dictionary).size(), (res["tiles"] as Dictionary).size(), (res["heights"] as Dictionary).size(), int(res.get("halo", 0))]
	return res


func commit_shader_layer() -> bool:
	if document == null:
		return false
	var validator := ShaderGraph.new()
	if not validator.validate_graph(graph):
		status_label.text = "[ERR] " + validator.error
		return false
	if active_shader_layer_uid > 0 and document.shader_layer_index(active_shader_layer_uid) >= 0:
		if not document.update_shader_layer_graph(active_shader_layer_uid, graph):
			status_label.text = "[ERR] " + document.error
			return false
		status_label.text = "[OK] Updated Shader Layer #%d (1 undo step)." % active_shader_layer_uid
	else:
		var uid := document.add_shader_layer(String(graph.get("name", "Terrain Shader")), graph)
		if uid <= 0:
			status_label.text = "[ERR] " + document.error
			return false
		active_shader_layer_uid = uid
		status_label.text = "[OK] Added Shader Layer #%d (1 undo step)." % uid
	# The committed layer is now the draft baseline; the graph is no longer dirty
	# and the draft history belongs to the previous editing session.
	_draft_base_digest = ShaderGraph.graph_digest(graph)
	_draft_undo_stack.clear()
	_draft_redo_stack.clear()
	_draft_last_mutation_key = ""
	draft_dirty = false
	_sync_draft_ui()
	shader_layers_changed.emit()
	updated.emit(status_label.text)
	return true


func bake_to_native_ter() -> bool:
	if document == null or document.package == null:
		return false
	if not _is_preview_binding_current():
		status_label.text = "[ERR] Shader preview is stale or missing Tier B native outputs. Press Preview Shader before baking."
		return false
	# The active saved shader layer (if any) produced this preview; mute it in
	# the same atomic transaction so a later native export cannot apply the same
	# graph a second time over the baked edits (NS22 Wave E).
	var consume_uid := active_shader_layer_uid if active_shader_layer_uid > 0 else 0
	if not document.bake_preview([], [], "shader", consume_uid):
		status_label.text = "[ERR] " + document.error
		return false
	_preview_binding.clear()
	preview_state_changed.emit(false)
	status_label.text = "[OK] Baked Shader Graph native TER outputs (1 atomic undo step)."
	updated.emit(status_label.text)
	return true
