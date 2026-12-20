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
var last_eval_metrics: Dictionary = {}
## NS24 F91-07: interactive Shader Graph evaluation runs on one bounded worker
## with revision-checked immutable snapshots. Synchronous evaluate_and_preview()
## remains the deterministic one-shot API for tests/tooling.
var eval_thread := Thread.new()
var last_eval_async_metrics: Dictionary = {}
var _eval_job: Dictionary = {}
var _eval_queued := false
var _eval_cancel_token: Array = []
var _eval_counters := {
	"started": 0, "coalesced": 0, "stale_rejected": 0, "ownership_rejected": 0,
	"completed": 0, "failed": 0, "start_failures": 0,
}

## NS24 Wave C2: draft identity belongs to (document id, open generation,
## layer UID or uncommitted-new identity), never to the transient panel
## visibility. Switching layers saves the active draft slot first.
var bound_document_id := -1
var bound_open_generation := -1
var document_generation := 0
var draft_conflict := false
var draft_conflict_reason := ""
var last_commit_conflict := false
var _draft_document_id := -1
var _draft_document_generation := -1
var _draft_source_revision := ""
var _draft_is_new := false
var _draft_slots: Dictionary = {}
var _active_draft_key := ""
## NS24 F91-04: the last restoration/recovery diagnostics and the raw payloads
## that could not be restored. Unavailable records are never silently dropped.
var last_restore_error := ""
var last_recovery_report: Dictionary = {}
var _unavailable_recovery_records: Array[Dictionary] = []

var graph_edit := GraphEdit.new()
var node_search := LineEdit.new()
var node_palette := ItemList.new()
var palette_drawer := VBoxContainer.new()
var live_check := CheckBox.new()
var solo_check := CheckBox.new()
var eval_btn := Button.new()
var add_layer_btn := Button.new()
var bake_btn := Button.new()
var new_graph_btn := Button.new()
var default_btn := Button.new()
var arrange_btn := Button.new()
var fit_btn := Button.new()
var add_node_btn := Button.new()
var viewport_btn := Button.new()
var tier_badge := Label.new()
var status_label := Label.new()
var conflict_bar := HBoxContainer.new()
var conflict_label := Label.new()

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


func _set_tip_state(button: Button, enabled: bool, reason: String) -> void:
	if not button.has_meta("base_tooltip"):
		button.set_meta("base_tooltip", button.tooltip_text)
	button.disabled = not enabled
	button.tooltip_text = String(button.get_meta("base_tooltip")) if enabled else reason


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)

	# One-row horizontal scroll strip keeps the Shader toolbar compact at large UI fonts.
	var actions_scroll := ScrollContainer.new()
	actions_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	actions_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(actions_scroll)
	var actions := HBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation", 4)
	actions_scroll.add_child(actions)

	eval_btn.text = "Preview Shader"
	eval_btn.pressed.connect(evaluate_and_preview_async)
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
			evaluate_and_preview_async())
	actions.add_child(solo_check)

	add_layer_btn.text = "Keep Shader Layer"
	add_layer_btn.tooltip_text = "Store this shader graph as a non-destructive Shader Layer in MapDocument (persists in .bzmag and bakes on Native Export)"
	add_layer_btn.pressed.connect(commit_shader_layer)
	actions.add_child(add_layer_btn)

	bake_btn.text = "Bake Full Map to TER"
	bake_btn.tooltip_text = "Evaluate the graph over the entire terrain and bake Tier B native outputs (RGB / Base Tile / Height Delta) into committed terrain (1 undo step)"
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

	new_graph_btn.text = "New Uncommitted"
	new_graph_btn.tooltip_text = "One uncommitted new Shader Graph draft per document. Reopening returns to the same draft; commit (Keep Shader Layer) or Discard it before starting another."
	new_graph_btn.pressed.connect(func():
		if document != null:
			begin_new_graph(document, focus))
	actions.add_child(new_graph_btn)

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

	# NS24 Wave C4: explicit, non-modal conflict outcomes. Never overwrite a
	# changed target, and never silently recreate a removed target as a new one.
	conflict_bar.visible = false
	conflict_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conflict_bar.add_theme_constant_override("separation", 4)
	add_child(conflict_bar)
	conflict_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conflict_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	conflict_bar.add_child(conflict_label)
	var keep_conflict := Button.new()
	keep_conflict.text = "Keep Draft"
	keep_conflict.tooltip_text = "Explicitly replace the existing target layer with this draft"
	keep_conflict.pressed.connect(func(): resolve_draft_conflict("keep_draft"))
	conflict_bar.add_child(keep_conflict)
	var new_conflict := Button.new()
	new_conflict.text = "Save as New"
	new_conflict.tooltip_text = "Commit the preserved draft as an explicit new Shader Layer"
	new_conflict.pressed.connect(func(): resolve_draft_conflict("save_as_new"))
	conflict_bar.add_child(new_conflict)
	var discard_conflict := Button.new()
	discard_conflict.text = "Discard Draft"
	discard_conflict.tooltip_text = "Explicitly discard this draft and restore the committed graph"
	discard_conflict.pressed.connect(func(): resolve_draft_conflict("discard_draft"))
	conflict_bar.add_child(discard_conflict)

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
			evaluate_and_preview_async())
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
	delete_node_btn.tooltip_text = "Remove the selected node from this Shader Graph draft."
	_set_tip_state(delete_node_btn, false, "Select a node to delete from the Shader Graph draft.")
	delete_node_btn.pressed.connect(delete_selected_node)
	nhead.add_child(delete_node_btn)
	node_inspector_box.add_theme_constant_override("separation", 4)
	insp_sec.add_content(node_inspector_box)

	rebuild_graph_ui()


func begin(doc: Document, center: Vector2i, layer_uid: int = -1) -> void:
	_preview_binding.clear()
	focus = center
	if doc == null:
		close_document()
		return
	var fresh_context := _bind_document_context(doc)
	if not fresh_context:
		if layer_uid > 0:
			if not _draft_is_new and active_shader_layer_uid == layer_uid:
				_sync_draft_ui()
				return
			_stash_active_draft()
			_open_layer_draft_or_committed(layer_uid)
			return
		# Panel reopen / workspace switch: keep the active layer, uncommitted-new
		# draft or zero-layer default-slot draft alive instead of resetting it.
		if not _active_draft_key.is_empty() or _draft_is_new or active_shader_layer_uid > 0:
			_sync_draft_ui()
			return
	if layer_uid > 0:
		_open_layer_draft_or_committed(layer_uid)
	elif doc.shader_layers.is_empty():
		_open_layer_draft_or_committed(-1)
	else:
		var first_uid := int((doc.shader_layers[0] as Dictionary).get("uid", -1))
		_open_layer_draft_or_committed(first_uid)


## NS24 Wave C2: create or restore an explicitly uncommitted new graph. It is a
## distinct draft slot from every committed Shader Layer; switching away stores
## it, and returning restores the exact revision and draft undo history.
func begin_new_graph(doc: Document, center: Vector2i) -> void:
	_preview_binding.clear()
	focus = center
	if doc == null:
		close_document()
		return
	var fresh_context := _bind_document_context(doc)
	if not fresh_context:
		_stash_active_draft()
	var key := _slot_key(-1, true)
	if _draft_slots.has(key):
		if _restore_draft_slot(key):
			status_label.text = "Restored the document's single uncommitted new Shader Graph draft. One unsaved-new graph is allowed per document."
			_sync_draft_ui()
			updated.emit(status_label.text)
			return
		status_label.text = "[ERR] " + (last_restore_error if not last_restore_error.is_empty() else "The stored uncommitted new Shader Graph draft could not be restored; its bytes are preserved.")
		_sync_draft_ui()
		updated.emit(status_label.text)
		return
	active_shader_layer_uid = -1
	_draft_is_new = true
	draft_conflict = false
	draft_conflict_reason = ""
	last_commit_conflict = false
	_active_draft_key = key
	graph = ShaderGraph.make_default_graph()
	selected_node_id = ""
	draft_revision = 0
	_draft_undo_stack.clear()
	_draft_redo_stack.clear()
	_draft_last_mutation_key = ""
	_draft_document_id = doc.document_id
	_draft_document_generation = document_generation
	_draft_source_revision = doc.document_id_source_revision()
	_draft_base_digest = ShaderGraph.graph_digest(graph)
	draft_dirty = true
	rebuild_graph_ui()
	_sync_draft_ui()
	status_label.text = "Started the document's single uncommitted new Shader Graph draft (one unsaved-new graph per document)."
	updated.emit(status_label.text)


func close_document() -> void:
	_preview_binding.clear()
	if eval_thread.is_started():
		if not _eval_cancel_token.is_empty():
			_eval_cancel_token[0] = true
		_eval_queued = false
	else:
		_eval_job = {}
		_eval_queued = false
	document = null
	active_shader_layer_uid = -1
	bound_document_id = -1
	bound_open_generation = -1
	_draft_slots.clear()
	_active_draft_key = ""
	_draft_is_new = false
	draft_conflict = false
	draft_conflict_reason = ""
	last_commit_conflict = false
	_draft_document_id = -1
	_draft_document_generation = -1
	_draft_source_revision = ""
	last_restore_error = ""
	last_recovery_report = {}
	_unavailable_recovery_records.clear()
	graph = ShaderGraph.make_default_graph()
	selected_node_id = ""
	draft_revision = 0
	_draft_base_digest = ShaderGraph.graph_digest(graph)
	_draft_undo_stack.clear()
	_draft_redo_stack.clear()
	_draft_last_mutation_key = ""
	draft_dirty = false
	_sync_draft_ui()
	rebuild_graph_ui()


func _slot_key(layer_uid: int, is_new: bool, base_digest: String = "") -> String:
	var doc_id := document.document_id if document != null else -1
	var kind := "new" if is_new else "layer"
	var uid_token := "0" if is_new else str(layer_uid)
	var base_token := base_digest.left(12) if is_new else ""
	return "%d:%d:%s:%s:%s" % [doc_id, document_generation, kind, uid_token, base_token]


func _bind_document_context(doc: Document) -> bool:
	if document == doc and bound_document_id == doc.document_id and bound_open_generation == document_generation:
		return false
	_draft_slots.clear()
	_active_draft_key = ""
	if eval_thread.is_started():
		if not _eval_cancel_token.is_empty():
			_eval_cancel_token[0] = true
		_eval_queued = false
	else:
		_eval_job = {}
		_eval_queued = false
	document = doc
	bound_document_id = doc.document_id
	bound_open_generation = document_generation
	active_shader_layer_uid = -1
	_draft_is_new = false
	draft_conflict = false
	draft_conflict_reason = ""
	last_commit_conflict = false
	last_restore_error = ""
	last_recovery_report = {}
	_unavailable_recovery_records.clear()
	_draft_document_id = doc.document_id
	_draft_document_generation = document_generation
	_draft_source_revision = doc.document_id_source_revision()
	return true


func _open_layer_draft_or_committed(uid: int) -> bool:
	last_restore_error = ""
	var key := _slot_key(uid, false)
	if _draft_slots.has(key):
		if _restore_draft_slot(key):
			return true
		# F91-04: restoration failed. Keep the stored draft byte-for-byte, do not
		# load a clean committed graph over it, and leave the active graph,
		# draft Undo/Redo history and diagnostics untouched.
		if last_restore_error.is_empty():
			last_restore_error = "Stored Shader Graph draft for layer #%d could not be restored; original draft bytes preserved." % uid
		status_label.text = "[ERR] " + last_restore_error
		_sync_draft_ui()
		updated.emit(status_label.text)
		return false
	_draft_is_new = false
	draft_conflict = false
	draft_conflict_reason = ""
	last_commit_conflict = false
	if uid > 0:
		var rec: Dictionary = document.shader_layer_by_uid(uid)
		if not rec.is_empty():
			active_shader_layer_uid = uid
			var loaded := ShaderGraph.deserialize_graph(rec.get("graph", {}))
			graph = loaded if not loaded.is_empty() else ShaderGraph.make_default_graph()
			selected_node_id = ""
			_active_draft_key = key
			_draft_document_id = document.document_id
			_draft_document_generation = document_generation
			_draft_source_revision = document.document_id_source_revision()
			_reset_draft_history()
			rebuild_graph_ui()
			return true
		# The requested layer is gone and no preserved draft slot exists:
		# never keep the previous graph as if it belonged to this missing layer.
		active_shader_layer_uid = -1
	else:
		active_shader_layer_uid = -1
	_active_draft_key = key
	graph = ShaderGraph.make_default_graph()
	selected_node_id = ""
	_draft_document_id = document.document_id
	_draft_document_generation = document_generation
	_draft_source_revision = document.document_id_source_revision()
	_reset_draft_history()
	rebuild_graph_ui()
	return true


func _stash_active_draft() -> void:
	if document == null or _active_draft_key.is_empty():
		return
	if not (has_active_uncommitted_draft() or _draft_is_new or draft_conflict or not _draft_undo_stack.is_empty()):
		_draft_slots.erase(_active_draft_key)
		return
	_draft_slots[_active_draft_key] = _stash_snapshot()


func _apply_slot_to_active(slot: Dictionary, key: String) -> bool:
	last_restore_error = ""
	var slot_graph := ShaderGraph.deserialize_graph(slot.get("graph", {}))
	if slot_graph.is_empty():
		last_restore_error = "Stored Shader Graph draft has a malformed or unsupported graph payload."
		return false
	var validator := ShaderGraph.new()
	# Structural validity only: a temporarily incomplete draft (for example
	# while an Output node is not wired yet) is still legitimate authored work.
	if not validator.validate_structure(slot_graph):
		last_restore_error = "Stored Shader Graph draft is structurally invalid: " + validator.error
		return false
	var next_undo: Array[Dictionary] = _clean_history_entries(slot.get("undo", []))
	var next_redo: Array[Dictionary] = _clean_history_entries(slot.get("redo", []))
	var next_base := String(slot.get("base_digest", ""))
	if next_base.is_empty():
		next_base = ShaderGraph.graph_digest(slot_graph)
	var next_revision := maxi(int(slot.get("revision", 0)), 0)
	var next_selected := String(slot.get("selected", ""))
	# All validation and local preparation finished: commit atomically now.
	graph = slot_graph
	selected_node_id = next_selected
	active_shader_layer_uid = int(slot.get("layer_uid", -1))
	_draft_is_new = bool(slot.get("is_new", false))
	_draft_base_digest = next_base
	_draft_undo_stack = next_undo
	_draft_redo_stack = next_redo
	_draft_last_mutation_key = String(slot.get("last_key", ""))
	draft_revision = next_revision
	_active_draft_key = key
	_draft_document_id = document.document_id
	_draft_document_generation = document_generation
	_draft_source_revision = String(slot.get("source_revision", document.document_id_source_revision()))
	draft_conflict = bool(slot.get("conflict", false))
	var recorded_conflict := draft_conflict
	draft_conflict_reason = String(slot.get("conflict_reason", ""))
	var recorded_reason := draft_conflict_reason
	_refresh_draft_conflict()
	if recorded_conflict and not draft_conflict:
		draft_conflict = true
		draft_conflict_reason = recorded_reason if not recorded_reason.is_empty() else "Preserved conflict from the draft."
	rebuild_graph_ui()
	_sync_draft_ui()
	return true


func _restore_draft_slot(key: String) -> bool:
	if not _draft_slots.has(key):
		return false
	var slot_copy: Dictionary = (_draft_slots[key] as Dictionary).duplicate(true)
	if not _apply_slot_to_active(slot_copy, key):
		return false
	_draft_slots.erase(key)
	return true


## NS23 Wave G draft state helpers ------------------------------------------

func has_active_uncommitted_draft() -> bool:
	if document == null or bound_document_id != document.document_id:
		return false
	if _draft_is_new or draft_conflict:
		return true
	return ShaderGraph.graph_digest(graph) != _draft_base_digest


func _slot_dirty(slot: Dictionary) -> bool:
	if bool(slot.get("is_new", false)) or bool(slot.get("conflict", false)):
		return true
	var base := String(slot.get("base_digest", ""))
	var current := String(slot.get("current_digest", ""))
	if current.is_empty():
		var slot_graph := ShaderGraph.deserialize_graph(slot.get("graph", {}))
		if slot_graph.is_empty():
			return false
		current = ShaderGraph.graph_digest(slot_graph)
	return current != base


func _has_stashed_uncommitted_drafts() -> bool:
	for slot_v in _draft_slots.values():
		if slot_v is Dictionary and _slot_dirty(slot_v as Dictionary):
			return true
	return false


## Document-wide question used by the editor's unsaved-change gates: any
## active or stashed per-layer draft is authored user work.
func has_uncommitted_draft() -> bool:
	if document == null or bound_document_id != document.document_id:
		return false
	return has_active_uncommitted_draft() or _has_stashed_uncommitted_drafts()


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
	draft_dirty = has_active_uncommitted_draft()
	_sync_draft_ui()


func _sync_draft_ui() -> void:
	var active_dirty := has_active_uncommitted_draft()
	draft_dirty = active_dirty
	if draft_undo_btn != null:
		draft_undo_btn.disabled = _draft_undo_stack.is_empty()
	if draft_redo_btn != null:
		draft_redo_btn.disabled = _draft_redo_stack.is_empty()
	if draft_label != null:
		var stashed := 0
		for slot_v in _draft_slots.values():
			if slot_v is Dictionary and _slot_dirty(slot_v as Dictionary):
				stashed += 1
		var stash_note := " · %d preserved layer draft(s)" % stashed if stashed > 0 else ""
		if draft_conflict:
			draft_label.text = "Draft conflict (rev %d)%s" % [draft_revision, stash_note]
		elif _draft_is_new:
			draft_label.text = "New draft (rev %d)%s" % [draft_revision, stash_note]
		elif active_dirty:
			draft_label.text = "Draft modified (rev %d)%s" % [draft_revision, stash_note]
		else:
			draft_label.text = "Draft clean" + stash_note
	if conflict_bar != null:
		conflict_bar.visible = draft_conflict
	if conflict_label != null:
		conflict_label.text = "Shader draft conflict: " + draft_conflict_reason if draft_conflict else ""


func _commit_conflict_reason() -> String:
	if document == null:
		return "No open document."
	if bound_document_id != document.document_id or _draft_document_id != document.document_id:
		return "Document identity changed since this draft was created."
	if bound_open_generation != document_generation or _draft_document_generation != document_generation:
		return "Document was reopened or reloaded since this draft began."
	if not _draft_source_revision.is_empty() and document.document_id_source_revision() != _draft_source_revision:
		return "Source files changed or the document was reloaded since this draft began."
	if _draft_is_new:
		return ""
	if active_shader_layer_uid > 0:
		var rec: Dictionary = document.shader_layer_by_uid(active_shader_layer_uid)
		if rec.is_empty():
			return "Target Shader Layer #%d was removed; the draft is preserved." % active_shader_layer_uid
		var committed_graph := ShaderGraph.deserialize_graph(rec.get("graph", {}))
		var committed_digest := ShaderGraph.graph_digest(committed_graph if not committed_graph.is_empty() else rec.get("graph", {}))
		if committed_digest != _draft_base_digest:
			return "Target Shader Layer #%d changed since this draft began (external edit, Undo/Redo or reload)." % active_shader_layer_uid
	return ""


func _refresh_draft_conflict() -> void:
	var reason := _commit_conflict_reason()
	if reason.is_empty():
		draft_conflict = false
		draft_conflict_reason = ""
	else:
		draft_conflict = true
		draft_conflict_reason = reason


## NS24 F91-06: document-wide enumeration of every dirty Shader Graph draft,
## active or stashed, with target identity and conflict state. Read-only.
func list_document_drafts() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if document == null or bound_document_id != document.document_id:
		return entries
	if has_active_uncommitted_draft() or draft_conflict or _draft_is_new:
		var active_slot := _stash_snapshot()
		entries.append(_draft_entry(_active_draft_key, active_slot, true))
	for key_v in _draft_slots:
		var key := String(key_v)
		if key == _active_draft_key:
			continue
		var slot_v: Variant = _draft_slots[key]
		if slot_v is Dictionary and _slot_dirty(slot_v as Dictionary):
			entries.append(_draft_entry(key, (slot_v as Dictionary).duplicate(true), false))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var an := 1 if bool(a.get("is_new", false)) else 0
		var bn := 1 if bool(b.get("is_new", false)) else 0
		if an != bn:
			return an < bn
		return int(a.get("layer_uid", 0)) < int(b.get("layer_uid", 0)))
	return entries


func _draft_entry(key: String, slot: Dictionary, is_active: bool) -> Dictionary:
	var uid := int(slot.get("layer_uid", -1))
	var is_new := bool(slot.get("is_new", false))
	var graph_v: Variant = slot.get("graph", {})
	var graph_name := "Terrain Shader"
	if graph_v is Dictionary:
		graph_name = String((graph_v as Dictionary).get("name", "Terrain Shader"))
	var target := "uncommitted new graph"
	if not is_new:
		var rec: Dictionary = document.shader_layer_by_uid(uid) if (document != null and uid > 0) else {}
		var layer_name := String(rec.get("name", ""))
		target = "Shader Layer #%d%s" % [uid, (" '" + layer_name + "'") if not layer_name.is_empty() else ""]
	var conflict_reason := _slot_conflict_reason(slot)
	var validation_error := ""
	var validator := ShaderGraph.new()
	if not (graph_v is Dictionary) or not validator.validate_graph(graph_v):
		validation_error = validator.error if not validator.error.is_empty() else "malformed graph payload"
	else:
		var ready_err := validator.evaluation_ready_error(graph_v)
		if not ready_err.is_empty():
			validation_error = ready_err
	return {
		"key": key,
		"layer_uid": uid,
		"is_new": is_new,
		"active": is_active,
		"name": graph_name,
		"target": target,
		"revision": int(slot.get("revision", 0)),
		"conflict": not conflict_reason.is_empty(),
		"conflict_reason": conflict_reason,
		"validation_error": validation_error,
		"graph": graph_v,
	}


func _slot_conflict_reason(slot: Dictionary) -> String:
	if document == null:
		return "No open document."
	var slot_doc_id := int(slot.get("document_id", bound_document_id))
	if bound_document_id != document.document_id or slot_doc_id != document.document_id:
		return "Document identity changed since this draft was created."
	var slot_gen := int(slot.get("document_generation", bound_open_generation))
	if bound_open_generation != document_generation or slot_gen != document_generation:
		return "Document was reopened or reloaded since this draft began."
	var slot_source := String(slot.get("source_revision", ""))
	if not slot_source.is_empty() and document.document_id_source_revision() != slot_source:
		return "Source files changed or the document was reloaded since this draft began."
	if bool(slot.get("conflict", false)):
		var recorded := String(slot.get("conflict_reason", ""))
		return recorded if not recorded.is_empty() else "Preserved conflict from the draft."
	if bool(slot.get("is_new", false)):
		return ""
	var uid := int(slot.get("layer_uid", -1))
	if uid <= 0:
		return "Draft has no target Shader Layer."
	var rec: Dictionary = document.shader_layer_by_uid(uid)
	if rec.is_empty():
		return "Target Shader Layer #%d was removed; the draft is preserved." % uid
	var committed_graph := ShaderGraph.deserialize_graph(rec.get("graph", {}))
	var committed_digest := ShaderGraph.graph_digest(committed_graph if not committed_graph.is_empty() else rec.get("graph", {}))
	var base := String(slot.get("base_digest", ""))
	if not base.is_empty() and committed_digest != base:
		return "Target Shader Layer #%d changed since this draft began (external edit, Undo/Redo or reload)." % uid
	return ""


func _public_draft_entry(entry: Dictionary) -> Dictionary:
	return {
		"key": String(entry.get("key", "")),
		"layer_uid": int(entry.get("layer_uid", -1)),
		"is_new": bool(entry.get("is_new", false)),
		"active": bool(entry.get("active", false)),
		"name": String(entry.get("name", "")),
		"target": String(entry.get("target", "")),
		"revision": int(entry.get("revision", 0)),
		"conflict": bool(entry.get("conflict", false)),
		"conflict_reason": String(entry.get("conflict_reason", "")),
		"validation_error": String(entry.get("validation_error", "")),
	}


## NS24 F91-06: commit every eligible (non-conflicted, valid) Shader Graph draft
## in one atomic document transaction; conflicted/invalid drafts stay preserved
## and are reported explicitly. Returns a structured summary for the editor.
func commit_document_drafts() -> Dictionary:
	var report := {
		"ok": true, "committed": [], "unresolved": [], "invalid": [],
		"errors": [], "undo_steps": 0, "remaining": 0, "message": "",
	}
	var entries := list_document_drafts()
	if entries.is_empty():
		report["message"] = "No uncommitted Shader Graph drafts to commit."
		return report
	var eligible_ops: Array = []
	var eligible_entries: Array[Dictionary] = []
	for entry in entries:
		if bool(entry.get("conflict", false)):
			var unresolved := _public_draft_entry(entry)
			unresolved["reason"] = String(entry.get("conflict_reason", "conflict"))
			report["unresolved"].append(unresolved)
			continue
		if not String(entry.get("validation_error", "")).is_empty():
			var invalid := _public_draft_entry(entry)
			invalid["reason"] = String(entry.get("validation_error", "invalid graph"))
			report["invalid"].append(invalid)
			continue
		var graph_v: Variant = entry.get("graph", {})
		if not (graph_v is Dictionary):
			var invalid2 := _public_draft_entry(entry)
			invalid2["reason"] = "malformed graph payload"
			report["invalid"].append(invalid2)
			continue
		var is_new := bool(entry.get("is_new", false))
		var uid := int(entry.get("layer_uid", -1))
		var op := {
			"action": "add" if (is_new or uid <= 0) else "update",
			"key": String(entry.get("key", "")),
			"uid": uid,
			"graph": (graph_v as Dictionary).duplicate(true),
			"name": String((graph_v as Dictionary).get("name", "Terrain Shader")) if (is_new or uid <= 0) else "",
		}
		eligible_ops.append(op)
		eligible_entries.append(entry)
	if eligible_ops.is_empty():
		report["ok"] = false
		report["remaining"] = entries.size()
		report["message"] = _shader_commit_report_message(report, 0)
		status_label.text = report["message"]
		_sync_draft_ui()
		return report
	var batch := document.apply_shader_draft_batch(eligible_ops)
	if not bool(batch.get("ok", false)):
		report["ok"] = false
		report["errors"].append(String(batch.get("error", "batch commit failed")))
		report["remaining"] = entries.size()
		report["message"] = "Shader Graph draft commit refused: " + String(batch.get("error", "batch commit failed"))
		status_label.text = "[ERR] " + report["message"]
		_sync_draft_ui()
		return report
	var result_by_key := {}
	for res_v in batch.get("results", []):
		if res_v is Dictionary:
			result_by_key[String((res_v as Dictionary).get("key", ""))] = res_v
	for entry in eligible_entries:
		var key := String(entry.get("key", ""))
		var res: Dictionary = result_by_key.get(key, {})
		var new_uid := int(res.get("uid", -1))
		var was_active := bool(entry.get("active", false))
		_draft_slots.erase(key)
		var committed_entry := _public_draft_entry(entry)
		committed_entry["uid"] = new_uid
		committed_entry["action"] = String(res.get("action", "add" if bool(entry.get("is_new", false)) else "update"))
		committed_entry["committed_name"] = String(res.get("name", entry.get("name", "")))
		report["committed"].append(committed_entry)
		if was_active and new_uid > 0:
			active_shader_layer_uid = new_uid
			_draft_is_new = false
			draft_conflict = false
			draft_conflict_reason = ""
			last_commit_conflict = false
			_draft_document_id = document.document_id
			_draft_document_generation = document_generation
			_draft_source_revision = document.document_id_source_revision()
			_draft_base_digest = ShaderGraph.graph_digest(graph)
			_active_draft_key = _slot_key(new_uid, false)
			_draft_undo_stack.clear()
			_draft_redo_stack.clear()
			_draft_last_mutation_key = ""
			draft_dirty = false
	report["undo_steps"] = int(batch.get("undo_steps", 1))
	report["ok"] = (report["unresolved"] as Array).is_empty() and (report["invalid"] as Array).is_empty() and (report["errors"] as Array).is_empty()
	# Recount any remaining dirty drafts (for example active clean + unresolved).
	report["remaining"] = list_document_drafts().size()
	report["message"] = _shader_commit_report_message(report, eligible_entries.size())
	status_label.text = ("[OK] " if report["ok"] else "[PARTIAL] ") + report["message"]
	_sync_draft_ui()
	shader_layers_changed.emit()
	updated.emit(status_label.text)
	return report


func _shader_commit_report_message(report: Dictionary, committed_count: int) -> String:
	var committed: Array = report.get("committed", [])
	var unresolved: Array = report.get("unresolved", [])
	var invalid: Array = report.get("invalid", [])
	var errors: Array = report.get("errors", [])
	var parts: PackedStringArray = []
	if not committed.is_empty():
		var labels: PackedStringArray = []
		for item_v in committed:
			if item_v is Dictionary:
				var item: Dictionary = item_v
				labels.append("#%d '%s'" % [int(item.get("uid", -1)), String(item.get("committed_name", item.get("name", "")))])
		parts.append("Committed %d Shader Graph draft(s) in %d atomic Undo step(s): %s" % [
			committed.size(), int(report.get("undo_steps", 1)), ", ".join(labels)])
	elif committed_count == 0 and unresolved.is_empty() and invalid.is_empty() and errors.is_empty():
		parts.append("No eligible Shader Graph drafts were committed")
	if not unresolved.is_empty():
		var labels2: PackedStringArray = []
		for item_v in unresolved:
			if item_v is Dictionary:
				var item: Dictionary = item_v
				labels2.append("%s (%s)" % [String(item.get("target", "draft")), String(item.get("reason", "conflict"))])
		parts.append("Preserved %d conflicted draft(s): %s" % [unresolved.size(), "; ".join(labels2)])
	if not invalid.is_empty():
		var labels3: PackedStringArray = []
		for item_v in invalid:
			if item_v is Dictionary:
				var item: Dictionary = item_v
				labels3.append("%s (%s)" % [String(item.get("target", "draft")), String(item.get("reason", "invalid"))])
		parts.append("Preserved %d invalid draft(s): %s" % [invalid.size(), "; ".join(labels3)])
	if not errors.is_empty():
		parts.append("Commit errors: " + "; ".join(errors))
	if parts.is_empty():
		return "No Shader Graph drafts committed."
	return ". ".join(parts) + "."


func undo_draft() -> bool:
	while not _draft_undo_stack.is_empty():
		var snapshot: Dictionary = _draft_undo_stack.pop_back()
		var restored := ShaderGraph.deserialize_graph(snapshot.get("graph", {}))
		if restored.is_empty() or not ShaderGraph.new().validate_structure(restored):
			continue
		_draft_redo_stack.append({
			"graph": ShaderGraph.serialize_graph(graph),
			"selected": selected_node_id,
		})
		graph = restored
		selected_node_id = String(snapshot.get("selected", ""))
		_draft_last_mutation_key = ""
		draft_revision += 1
		rebuild_graph_ui()
		_sync_draft_ui()
		_schedule_live()
		return true
	return false


func redo_draft() -> bool:
	while not _draft_redo_stack.is_empty():
		var snapshot: Dictionary = _draft_redo_stack.pop_back()
		var restored := ShaderGraph.deserialize_graph(snapshot.get("graph", {}))
		if restored.is_empty() or not ShaderGraph.new().validate_structure(restored):
			continue
		_draft_undo_stack.append({
			"graph": ShaderGraph.serialize_graph(graph),
			"selected": selected_node_id,
			"digest": ShaderGraph.graph_digest(graph),
		})
		graph = restored
		selected_node_id = String(snapshot.get("selected", ""))
		_draft_last_mutation_key = ""
		draft_revision += 1
		rebuild_graph_ui()
		_sync_draft_ui()
		_schedule_live()
		return true
	return false


func discard_draft() -> bool:
	if document == null:
		return false
	if not (has_active_uncommitted_draft() or _draft_is_new or draft_conflict):
		return false
	_draft_slots.erase(_active_draft_key)
	draft_conflict = false
	draft_conflict_reason = ""
	_draft_is_new = false
	if active_shader_layer_uid > 0:
		var rec: Dictionary = document.shader_layer_by_uid(active_shader_layer_uid)
		if not rec.is_empty():
			var loaded := ShaderGraph.deserialize_graph(rec.get("graph", {}))
			graph = loaded if not loaded.is_empty() else ShaderGraph.make_default_graph()
			selected_node_id = ""
			_active_draft_key = _slot_key(active_shader_layer_uid, false)
			_draft_document_id = document.document_id
			_draft_document_generation = document_generation
			_draft_source_revision = document.document_id_source_revision()
			_reset_draft_history()
			rebuild_graph_ui()
			return true
		# The target disappeared: an explicit discard abandons this draft instead
		# of resurrecting the deleted layer.
		active_shader_layer_uid = -1
	_active_draft_key = ""
	graph = ShaderGraph.make_default_graph()
	selected_node_id = ""
	_draft_document_id = document.document_id
	_draft_document_generation = document_generation
	_draft_source_revision = document.document_id_source_revision()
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
			evaluate_and_preview_async()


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
		_set_tip_state(delete_node_btn, false, "Select a node to delete from the Shader Graph draft.")
		return
	var ntype := String(n["type"])
	var edit_nid := String(n["id"])
	var def: Dictionary = ShaderGraph.NODE_DEFS.get(ntype, {})
	node_title_label.text = "%s (%s)" % [String(def.get("title", ntype)), selected_node_id]
	_set_tip_state(delete_node_btn, true, "")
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
		"document_generation": document_generation,
		"draft_identity": _active_draft_key,
		"draft_revision": draft_revision,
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
	if int(_preview_binding.get("document_generation", -1)) != document_generation:
		return false
	if String(_preview_binding.get("draft_identity", "")) != _active_draft_key:
		return false
	if int(_preview_binding.get("draft_revision", -1)) != draft_revision:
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
	var total_start := Time.get_ticks_usec()
	if document == null or document.package == null or document.package.terrain == null:
		_preview_binding.clear()
		status_label.text = "Open a map before evaluating the Shader Graph."
		last_eval_metrics = {"ok": false, "prepare_usec": 0, "evaluate_usec": 0,
			"materialize_usec": 0, "upload_usec": 0, "admission_usec": 0,
			"total_usec": Time.get_ticks_usec() - total_start}
		return {"ok": false}
	var terrain := document.package.terrain
	var rad_s := maxi(16, int(round(eval_radius_m / terrain.SPACING)))
	var region := Rect2i(focus - Vector2i(rad_s, rad_s), Vector2i(rad_s * 2, rad_s * 2)).intersection(Rect2i(Vector2i.ZERO, terrain.dimensions))
	var runner := ShaderGraph.new()
	var solo_id := selected_node_id if solo_mode and not selected_node_id.is_empty() else ""
	# Evaluate shader inputs against the stable committed baseline (Native + Sculpt + Shape heights,
	# Native + Color Layers RGB, committed tiles), NEVER against transient preview buffers.
	var prepare_start := Time.get_ticks_usec()
	var eval_heights := document.shader_height_baseline()
	var eval_colors := ColorLayers.compose_all(terrain, document.color_layers, terrain.color_edits)
	var eval_tiles := terrain.tile_edits
	var prepare_usec := Time.get_ticks_usec() - prepare_start
	var evaluate_start := Time.get_ticks_usec()
	var res := runner.evaluate_region(graph, terrain, region, solo_id, eval_heights, eval_colors, eval_tiles)
	var evaluate_usec := Time.get_ticks_usec() - evaluate_start
	return _apply_evaluation_result(res, region, solo_id,
		{"total_start": total_start, "prepare_usec": prepare_usec, "evaluate_usec": evaluate_usec})


## Shared result materialization/upload/admission path (main thread only).
## base_metrics carries total_start/prepare_usec/evaluate_usec (+ optional async fields).
func _apply_evaluation_result(res: Dictionary, region: Rect2i, solo_id: String, base_metrics: Dictionary) -> Dictionary:
	var total_start := int(base_metrics.get("total_start", Time.get_ticks_usec()))
	var prepare_usec := int(base_metrics.get("prepare_usec", 0))
	var evaluate_usec := int(base_metrics.get("evaluate_usec", 0))
	last_result = res
	if not bool(res.get("ok", false)):
		# Preserve any existing visualization per ownership policy, but revoke bake authority.
		_preview_binding.clear()
		status_label.text = "[ERR] " + String(res.get("error", "Evaluation failed."))
		last_eval_metrics = {"ok": false, "prepare_usec": prepare_usec, "evaluate_usec": evaluate_usec,
			"materialize_usec": 0, "upload_usec": 0, "admission_usec": 0,
			"total_usec": Time.get_ticks_usec() - total_start}
		return res
	var img: Image = res.get("preview_image", null)
	var native_outs: Array = res.get("native_outputs", [])
	var ed_only := bool(res.get("has_editor_only_output", false))
	var materialize_start := Time.get_ticks_usec()
	preview_caption.text = "%s\nNative TER outputs: %s%s\nRegion %dx%d (halo %d)" % [
		("SOLO: " + solo_id) if not solo_id.is_empty() else "Shader Composite",
		", ".join(native_outs) if not native_outs.is_empty() else "none",
		" · [EDITOR-ONLY PREVIEW]" if ed_only else "",
		region.size.x, region.size.y, int(res.get("halo", 0))]
	# Show live terrain preview on the 3D/2D viewports when no foreign preview owns it.
	# Build height candidates from committed native heights (document.edits / base_heights),
	# never from terrain.heights (which already holds any previous shader preview).
	var show_on_viewport := document != null and document.package != null and document.package.terrain != null \
		and (not document.has_active_preview_context() or document.preview_owner == "shader")
	var heights_preview := {}
	var mats := {}
	if show_on_viewport:
		var terrain := document.package.terrain
		for idx_v in res["heights"]:
			var idx := int(idx_v)
			if idx < 0 or idx >= document.base_heights.size():
				continue
			var native_base := float(document.edits.get(idx, document.base_heights[idx]))
			heights_preview[idx] = native_base + float(res["heights"][idx_v])
		if not (res["colors"] as Dictionary).is_empty():
			mats[Terrain.Layer.COLOR] = res["colors"]
		if not (res["tiles"] as Dictionary).is_empty():
			var tile_words := {}
			for blk_v in res["tiles"]:
				var blk := int(blk_v)
				var base_word := terrain.committed_material_value(Terrain.Layer.TILES, blk)
				tile_words[blk] = (base_word & 0xfff0) | (int(res["tiles"][blk_v]) & 15)
			mats[Terrain.Layer.TILES] = tile_words
	var materialize_usec := Time.get_ticks_usec() - materialize_start
	var upload_start := Time.get_ticks_usec()
	if img != null and not img.is_empty():
		preview_swatch.texture = ImageTexture.create_from_image(img)
	var upload_usec := Time.get_ticks_usec() - upload_start
	var admission_start := Time.get_ticks_usec()
	var admitted := false
	if show_on_viewport:
		if heights_preview.is_empty() and mats.is_empty():
			_preview_binding.clear()
			if document.has_preview() and document.preview_owner == "shader":
				document.clear_preview()
				preview_state_changed.emit(false)
		else:
			if document.show_preview(heights_preview, mats, "shader", true):
				_preview_binding = _capture_preview_binding(region, true)
				admitted = true
				preview_state_changed.emit(true)
			else:
				_preview_binding.clear()
				status_label.text = "[ERR] " + String(document.error)
	else:
		_preview_binding.clear()
	var admission_usec := Time.get_ticks_usec() - admission_start
	last_eval_metrics = {
		"ok": true, "admitted": admitted, "prepare_usec": prepare_usec, "evaluate_usec": evaluate_usec,
		"materialize_usec": materialize_usec, "upload_usec": upload_usec,
		"admission_usec": admission_usec, "total_usec": Time.get_ticks_usec() - total_start,
		"region_w": region.size.x, "region_h": region.size.y, "solo": not solo_id.is_empty(),
	}
	for key_v in base_metrics:
		if not last_eval_metrics.has(String(key_v)):
			last_eval_metrics[String(key_v)] = base_metrics[key_v]
	status_label.text = "Evaluated %d RGB · %d Tile · %d Height samples (halo %d) in %.1f ms." % [
		(res["colors"] as Dictionary).size(), (res["tiles"] as Dictionary).size(), (res["heights"] as Dictionary).size(), int(res.get("halo", 0)),
		float(last_eval_metrics["total_usec"]) / 1000.0]
	return res


## F91-07: worker-thread evaluation of an immutable snapshot. It must never
## touch Document, Studio UI or mutable shared containers; only snapshot values.
func _eval_worker(snapshot: Dictionary) -> Dictionary:
	var eval_start := Time.get_ticks_usec()
	var runner := ShaderGraph.new()
	var token: Array = snapshot.get("cancel_token", []) if snapshot.get("cancel_token", null) is Array else []
	var res: Dictionary = runner.evaluate_region(
		snapshot["graph"], snapshot["terrain"], snapshot["region"], String(snapshot["solo_id"]),
		snapshot["heights"], snapshot["colors"], snapshot["tiles"], token)
	return {"ok": bool(res.get("ok", false)), "cancelled": bool(res.get("cancelled", false)), "res": res, "evaluate_usec": Time.get_ticks_usec() - eval_start}


func _build_immutable_eval_snapshot(region: Rect2i, solo_id: String) -> Dictionary:
	var terrain := document.package.terrain
	var prepare_start := Time.get_ticks_usec()
	var graph_copy: Dictionary = graph.duplicate(true)
	var eval_heights: PackedFloat32Array = document.shader_height_baseline()
	var eval_colors: Dictionary = ColorLayers.compose_all(terrain, document.color_layers, terrain.color_edits).duplicate(true)
	var eval_tiles: Dictionary = terrain.tile_edits.duplicate(true)
	# Complete the baseline maps over the evaluation rectangle so the worker
	# never calls terrain.committed_material_value() and needs no live Terrain.
	var bounds := Rect2i(Vector2i.ZERO, terrain.dimensions)
	var halo := 0
	if ShaderGraph.new().validate_graph(graph_copy):
		halo = ShaderGraph.compute_halo_radius(graph_copy)
	var eval_rect := region.grow(halo).intersection(bounds)
	if eval_rect.has_area():
		for z in range(eval_rect.position.y, eval_rect.end.y):
			for x in range(eval_rect.position.x, eval_rect.end.x):
				var idx := z * terrain.dimensions.x + x
				if not eval_colors.has(idx):
					eval_colors[idx] = terrain.committed_material_value(Terrain.Layer.COLOR, idx)
		var blocks_x := terrain.dimensions.x / Terrain.BLOCK
		var bz0 := eval_rect.position.y / Terrain.BLOCK
		var bz1 := (eval_rect.end.y - 1) / Terrain.BLOCK
		var bx0 := eval_rect.position.x / Terrain.BLOCK
		var bx1 := (eval_rect.end.x - 1) / Terrain.BLOCK
		for bz in range(bz0, bz1 + 1):
			for bx in range(bx0, bx1 + 1):
				var blk := bz * blocks_x + bx
				if not eval_tiles.has(blk):
					eval_tiles[blk] = terrain.committed_material_value(Terrain.Layer.TILES, blk)
	# Detached read-only terrain view: dimensions/origin/heights only; all
	# material fallbacks are pre-populated above.
	var detached := Terrain.new()
	detached.dimensions = terrain.dimensions
	detached.origin = terrain.origin
	detached.heights = eval_heights.duplicate()
	var prepare_usec := Time.get_ticks_usec() - prepare_start
	return {
		"graph": graph_copy,
		"terrain": detached,
		"region": region,
		"solo_id": solo_id,
		"heights": eval_heights,
		"colors": eval_colors,
		"tiles": eval_tiles,
		"prepare_usec": prepare_usec,
	}


func _capture_eval_binding() -> Dictionary:
	if document == null or document.package == null or document.package.terrain == null:
		return {}
	var terrain := document.package.terrain
	return {
		"document": document,
		"document_id": document.document_id,
		"document_generation": document_generation,
		"draft_identity": _active_draft_key,
		"draft_revision": draft_revision,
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
		"focus": focus,
		"eval_radius_m": eval_radius_m,
		"active_shader_layer_uid": active_shader_layer_uid,
		"solo_mode": solo_mode,
		"selected_node_id": selected_node_id,
		"preview_owner": document.preview_owner,
		"had_shader_preview": document.has_preview() and document.preview_owner == "shader",
		"preview_generation": document.preview_generation,
	}


func _eval_binding_current(binding: Dictionary) -> bool:
	if binding.is_empty() or document == null or document.package == null or document.package.terrain == null:
		return false
	if not (binding.get("document", null) == document):
		return false
	if document.has_active_edit_gesture():
		return false
	var terrain := document.package.terrain
	if int(binding.get("document_id", -1)) != document.document_id:
		return false
	if int(binding.get("document_generation", -1)) != document_generation:
		return false
	if String(binding.get("draft_identity", "")) != _active_draft_key:
		return false
	if int(binding.get("draft_revision", -1)) != draft_revision:
		return false
	if String(binding.get("graph_digest", "")) != ShaderGraph.graph_digest(graph):
		return false
	if String(binding.get("source_revision", "")) != document.document_id_source_revision():
		return false
	if int(binding.get("edit_revision", -1)) != document.edit_revision:
		return false
	if int(binding.get("sculpt_revision", -1)) != document.sculpt_revision:
		return false
	if int(binding.get("shape_revision", -1)) != document.shape_revision:
		return false
	if int(binding.get("color_revision", -1)) != document.color_revision:
		return false
	if int(binding.get("shader_revision", -1)) != document.shader_revision:
		return false
	if int(binding.get("undo_size", -1)) != document.undo_stack.size():
		return false
	if int(binding.get("edits_hash", -1)) != document.edits.hash():
		return false
	if int(binding.get("color_edits_hash", -1)) != terrain.color_edits.hash():
		return false
	if int(binding.get("tile_edits_hash", -1)) != terrain.tile_edits.hash():
		return false
	if Vector2i(binding.get("focus", Vector2i(-999999, -999999))) != focus:
		return false
	if not is_equal_approx(float(binding.get("eval_radius_m", -1.0)), eval_radius_m):
		return false
	if int(binding.get("active_shader_layer_uid", -999)) != active_shader_layer_uid:
		return false
	if bool(binding.get("solo_mode", false)) != solo_mode:
		return false
	if String(binding.get("selected_node_id", "")) != selected_node_id:
		return false
	if String(binding.get("preview_owner", "")) != document.preview_owner:
		return false
	var had_shader_preview := document.has_preview() and document.preview_owner == "shader"
	if bool(binding.get("had_shader_preview", false)) != had_shader_preview:
		return false
	if int(binding.get("preview_generation", -1)) != document.preview_generation:
		return false
	return true


## F91-07: interactive async evaluation. Returns true when a worker started or
## the latest request was coalesced behind the running one.
func evaluate_and_preview_async() -> bool:
	if document == null or document.package == null or document.package.terrain == null:
		_preview_binding.clear()
		status_label.text = "Open a map before evaluating the Shader Graph."
		return false
	if document.has_active_edit_gesture():
		status_label.text = "Finish the current edit gesture before evaluating the Shader Graph."
		return false
	if eval_thread.is_started():
		_eval_queued = true
		_eval_counters["coalesced"] = int(_eval_counters.get("coalesced", 0)) + 1
		if not _eval_cancel_token.is_empty():
			_eval_cancel_token[0] = true
		status_label.text = "Shader Graph evaluation queued (latest request replaces stale work)."
		return true
	_eval_queued = false
	var terrain := document.package.terrain
	var rad_s := maxi(16, int(round(eval_radius_m / terrain.SPACING)))
	var region := Rect2i(focus - Vector2i(rad_s, rad_s), Vector2i(rad_s * 2, rad_s * 2)).intersection(Rect2i(Vector2i.ZERO, terrain.dimensions))
	var solo_id := selected_node_id if solo_mode and not selected_node_id.is_empty() else ""
	var request_start := Time.get_ticks_usec()
	var binding := _capture_eval_binding()
	var cancel_token: Array = [false]
	var snapshot := _build_immutable_eval_snapshot(region, solo_id)
	snapshot["cancel_token"] = cancel_token
	_eval_cancel_token = cancel_token
	var prepare_usec := int(snapshot.get("prepare_usec", 0))
	var start_error := eval_thread.start(_eval_worker.bind(snapshot))
	if start_error != OK:
		_eval_counters["start_failures"] = int(_eval_counters.get("start_failures", 0)) + 1
		status_label.text = "[ERR] Unable to start the Shader Graph evaluation worker."
		last_eval_async_metrics = {"worker_started": false, "start_error": start_error,
			"prepare_usec": prepare_usec, "ok": false, "preserved_preview": true}
		return false
	_eval_job = {
		"binding": binding,
		"region": region,
		"solo_id": solo_id,
		"prepare_usec": prepare_usec,
		"request_start": request_start,
	}
	_eval_counters["started"] = int(_eval_counters.get("started", 0)) + 1
	status_label.text = "Evaluating Shader Graph in background…"
	return true


func _process(_delta: float) -> void:
	if not eval_thread.is_started() or eval_thread.is_alive():
		return
	var finished_usec := Time.get_ticks_usec()
	var result: Variant = eval_thread.wait_to_finish()
	var job: Dictionary = _eval_job.duplicate(true)
	_eval_job = {}
	var metrics := {
		"worker_started": true, "ok": false, "accepted": false,
		"prepare_usec": int(job.get("prepare_usec", 0)), "evaluate_usec": 0,
		"materialize_usec": 0, "upload_usec": 0, "admission_usec": 0,
		"wall_usec": maxi(0, finished_usec - int(job.get("request_start", finished_usec))),
		"bounded_outstanding": 1,
		"coalesced": int(_eval_counters.get("coalesced", 0)),
		"stale_rejected": int(_eval_counters.get("stale_rejected", 0)),
		"ownership_rejected": int(_eval_counters.get("ownership_rejected", 0)),
		"started": int(_eval_counters.get("started", 0)),
	}
	if result is Dictionary:
		var wrapper: Dictionary = result
		metrics["evaluate_usec"] = int(wrapper.get("evaluate_usec", 0))
		var res: Dictionary = wrapper.get("res", {}) if wrapper.get("res", null) is Dictionary else {}
		var binding: Dictionary = job.get("binding", {}) if job.get("binding", null) is Dictionary else {}
		if bool(wrapper.get("cancelled", false)) or bool(res.get("cancelled", false)):
			_eval_counters["cancelled"] = int(_eval_counters.get("cancelled", 0)) + 1
			metrics["cancelled"] = int(_eval_counters["cancelled"])
			metrics["reject_reason"] = "cancelled"
		elif bool(wrapper.get("ok", false)) and not res.is_empty():
			var same_document: bool = document != null and binding.get("document", null) == document
			if same_document and document.preview_owner != "" and document.preview_owner != "shader":
				# A newer Node/other preview took ownership while the worker ran:
				# never overwrite it, preserve it untouched.
				_eval_counters["ownership_rejected"] = int(_eval_counters.get("ownership_rejected", 0)) + 1
				metrics["ownership_rejected"] = int(_eval_counters.get("ownership_rejected", 0))
				metrics["reject_reason"] = "foreign_preview_owner"
				_preview_binding.clear()
			elif not _eval_binding_current(binding):
				_eval_counters["stale_rejected"] = int(_eval_counters.get("stale_rejected", 0)) + 1
				metrics["stale_rejected"] = int(_eval_counters.get("stale_rejected", 0))
				metrics["reject_reason"] = "stale_or_changed_context"
				# Preserve the previous valid preview and ownership untouched.
			else:
				var applied: Dictionary = _apply_evaluation_result(res, job.get("region", Rect2i()), String(job.get("solo_id", "")), {
					"total_start": int(job.get("request_start", finished_usec)),
					"prepare_usec": int(job.get("prepare_usec", 0)),
					"evaluate_usec": int(metrics["evaluate_usec"]),
					"async": true,
				})
				metrics["ok"] = bool(applied.get("ok", false))
				metrics["accepted"] = bool(last_eval_metrics.get("admitted", false))
				metrics["materialize_usec"] = int(last_eval_metrics.get("materialize_usec", 0))
				metrics["upload_usec"] = int(last_eval_metrics.get("upload_usec", 0))
				metrics["admission_usec"] = int(last_eval_metrics.get("admission_usec", 0))
				metrics["total_usec"] = int(last_eval_metrics.get("total_usec", 0))
				if bool(applied.get("ok", false)):
					_eval_counters["completed"] = int(_eval_counters.get("completed", 0)) + 1
				else:
					_eval_counters["failed"] = int(_eval_counters.get("failed", 0)) + 1
		else:
			# Evaluation failure: preserve any previous visualization/binding policy
			# (same ownership semantics as sync failure; revoke bake authority only).
			if _eval_binding_current(binding):
				_preview_binding.clear()
				var err_res: Dictionary = res if not res.is_empty() else {}
				last_result = err_res
				status_label.text = "[ERR] " + String(err_res.get("error", "Evaluation failed."))
				_eval_counters["failed"] = int(_eval_counters.get("failed", 0)) + 1
			else:
				_eval_counters["stale_rejected"] = int(_eval_counters.get("stale_rejected", 0)) + 1
				metrics["stale_rejected"] = int(_eval_counters.get("stale_rejected", 0))
				metrics["reject_reason"] = "stale_or_changed_context"
	else:
		_eval_counters["failed"] = int(_eval_counters.get("failed", 0)) + 1
	last_eval_async_metrics = metrics
	if _eval_queued:
		_eval_queued = false
		evaluate_and_preview_async()


func commit_shader_layer() -> bool:
	return _commit_shader_layer_internal(false, false)


## NS24 Wave C4: explicit conflict outcomes. keep_draft overwrites an existing
## changed target only after the user chooses it; save_as_new never pretends a
## removed target still exists; discard_draft restores committed bytes.
func resolve_draft_conflict(action: String) -> bool:
	match action:
		"keep_draft":
			return _commit_shader_layer_internal(true, false)
		"save_as_new":
			return _commit_shader_layer_internal(false, true)
		"discard_draft":
			return discard_draft()
		"cancel":
			return false
	return false


func _refuse_commit(reason: String) -> bool:
	last_commit_conflict = true
	draft_conflict = true
	draft_conflict_reason = reason
	status_label.text = "[CONFLICT] " + reason
	_sync_draft_ui()
	updated.emit(status_label.text)
	return false


func _commit_shader_layer_internal(force_override: bool, save_as_new: bool) -> bool:
	last_commit_conflict = false
	if document == null:
		return false
	if bound_document_id != document.document_id or _draft_document_id != document.document_id:
		return _refuse_commit("Document identity changed since this draft was created; reopen the draft in its own document.")
	var validator := ShaderGraph.new()
	if not validator.validate_graph(graph):
		status_label.text = "[ERR] " + validator.error
		return false
	var ready_err := validator.evaluation_ready_error(graph)
	if not ready_err.is_empty():
		status_label.text = "[ERR] " + ready_err
		return false
	var conflict_reason := _commit_conflict_reason()
	if force_override and (conflict_reason.contains("Document identity") or conflict_reason.contains("reopened") or conflict_reason.contains("Source files")):
		return _refuse_commit("Draft cannot overwrite in a changed document context; choose Save as New or Discard. " + conflict_reason)
	if force_override and conflict_reason.contains("was removed"):
		return _refuse_commit("Target Shader Layer #%d was removed; choose Save as New or Discard." % active_shader_layer_uid)
	if not force_override and not save_as_new and not conflict_reason.is_empty():
		return _refuse_commit(conflict_reason)
	var old_key := _active_draft_key
	var committed_uid := -1
	var updating_existing := active_shader_layer_uid > 0 and document.shader_layer_index(active_shader_layer_uid) >= 0
	if save_as_new or _draft_is_new or active_shader_layer_uid <= 0:
		committed_uid = document.add_shader_layer(String(graph.get("name", "Terrain Shader")), graph)
		if committed_uid <= 0:
			status_label.text = "[ERR] " + document.error
			return false
		status_label.text = "[OK] Added Shader Layer #%d (1 undo step)." % committed_uid
	elif updating_existing:
		if not document.update_shader_layer_graph(active_shader_layer_uid, graph):
			status_label.text = "[ERR] " + document.error
			return false
		committed_uid = active_shader_layer_uid
		status_label.text = "[OK] Updated Shader Layer #%d (1 undo step)." % committed_uid
	else:
		return _refuse_commit("Target Shader Layer #%d was removed; choose Save as New or Discard." % active_shader_layer_uid)
	_draft_slots.erase(old_key)
	active_shader_layer_uid = committed_uid
	_draft_is_new = false
	draft_conflict = false
	draft_conflict_reason = ""
	last_commit_conflict = false
	_draft_document_id = document.document_id
	_draft_document_generation = document_generation
	_draft_source_revision = document.document_id_source_revision()
	_draft_base_digest = ShaderGraph.graph_digest(graph)
	_active_draft_key = _slot_key(committed_uid, false)
	_draft_undo_stack.clear()
	_draft_redo_stack.clear()
	_draft_last_mutation_key = ""
	draft_dirty = false
	_sync_draft_ui()
	shader_layers_changed.emit()
	updated.emit(status_label.text)
	return true


## NS24 Wave C3: the Shader Graph portion of the shared recovery draft record.
## Combined records keep the Node Graph keys at the top level and add
## "shaderGraph"; shader-only records contain only this key. Historical records
## without it remain valid node-only drafts.
func recovery_draft_record() -> Dictionary:
	if document == null or bound_document_id != document.document_id:
		return {}
	var others: Array = []
	for key_v in _draft_slots:
		var key := String(key_v)
		if key == _active_draft_key:
			continue
		var slot_v: Variant = _draft_slots[key]
		if slot_v is Dictionary and _slot_dirty(slot_v as Dictionary):
			others.append((slot_v as Dictionary).duplicate(true))
	var active: Dictionary = _stash_snapshot() if has_active_uncommitted_draft() else {}
	if active.is_empty() and others.is_empty() and _unavailable_recovery_records.is_empty():
		return {}
	var record := {
		"schema": "bzmag.shader-drafts/1",
		"active": active,
		"others": others,
	}
	# F91-04: records that could not be restored during an earlier recovery are
	# carried forward verbatim so a later recovery snapshot never erases them,
	# even after every valid draft has been committed or discarded.
	if not _unavailable_recovery_records.is_empty():
		record["unavailable"] = _unavailable_recovery_records.duplicate(true)
	return record


## Sanitizes persisted draft Undo/Redo entries. Any entry whose graph payload
## is malformed or structurally invalid is dropped instead of being restored
## into a state where Undo would later wipe the active draft.
static func _clean_history_entries(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw is Array):
		return out
	for item in (raw as Array):
		if not (item is Dictionary):
			continue
		var snap: Dictionary = item
		var loaded := ShaderGraph.deserialize_graph(snap.get("graph", {}))
		if loaded.is_empty():
			continue
		if not ShaderGraph.new().validate_structure(loaded):
			continue
		var clean: Dictionary = snap.duplicate(true)
		clean["graph"] = ShaderGraph.serialize_graph(loaded)
		clean["selected"] = String(snap.get("selected", ""))
		out.append(clean)
	return out


static func _recovery_identity_fields(rec: Variant) -> Dictionary:
	if not (rec is Dictionary):
		return {"layer_uid": -1, "is_new": false}
	var d: Dictionary = rec
	return {
		"layer_uid": int(d.get("layerUid", d.get("layer_uid", -1))),
		"is_new": bool(d.get("isNew", d.get("is_new", false))),
	}


## Detailed parser: structural draft validation (no Output node is still a
## legitimate incomplete draft) plus the exact reason when a record is rejected.
static func _parse_recovery_snapshot_detailed(raw: Variant) -> Dictionary:
	var id := _recovery_identity_fields(raw)
	if not (raw is Dictionary):
		return {"ok": false, "reason": "snapshot is not a Dictionary", "layer_uid": -1, "is_new": false, "snapshot": {}}
	var rec: Dictionary = raw
	var schema_value := String(rec.get("schema", ""))
	if not schema_value.is_empty() and schema_value != "bzmag.shader-draft/1":
		return {"ok": false, "reason": "unsupported draft schema '%s'" % schema_value,
			"layer_uid": int(id["layer_uid"]), "is_new": bool(id["is_new"]), "snapshot": {}}
	var loaded := ShaderGraph.deserialize_graph(rec.get("graph", {}))
	if loaded.is_empty():
		return {"ok": false, "reason": "graph payload is malformed or uses an unsupported Shader Graph schema",
			"layer_uid": int(id["layer_uid"]), "is_new": bool(id["is_new"]), "snapshot": {}}
	var validator := ShaderGraph.new()
	if not validator.validate_structure(loaded):
		return {"ok": false, "reason": "graph is structurally invalid: " + validator.error,
			"layer_uid": int(id["layer_uid"]), "is_new": bool(id["is_new"]), "snapshot": {}}
	var clean_undo: Array = _clean_history_entries(rec.get("undo", []))
	var clean_redo: Array = _clean_history_entries(rec.get("redo", []))
	return {
		"ok": true,
		"reason": "",
		"layer_uid": int(id["layer_uid"]),
		"is_new": bool(id["is_new"]),
		"snapshot": {
			"schema": "bzmag.shader-draft/1",
			"layer_uid": int(id["layer_uid"]),
			"is_new": bool(id["is_new"]),
			"base_digest": String(rec.get("baseDigest", rec.get("base_digest", ""))),
			"current_digest": String(rec.get("current_digest", "")),
			"source_revision": String(rec.get("sourceRevision", rec.get("source_revision", ""))),
			"revision": maxi(int(rec.get("revision", 1)), 1),
			"graph": ShaderGraph.serialize_graph(loaded),
			"selected": String(rec.get("selected", "")),
			"undo": clean_undo,
			"redo": clean_redo,
			"last_key": String(rec.get("last_key", "")),
			"conflict": bool(rec.get("conflict", false)),
			"conflict_reason": String(rec.get("conflictReason", rec.get("conflict_reason", ""))),
		},
	}


static func _parse_recovery_snapshot(raw: Variant) -> Dictionary:
	var parsed := _parse_recovery_snapshot_detailed(raw)
	return (parsed["snapshot"] as Dictionary) if bool(parsed.get("ok", false)) else {}


## F91-04: inspect a Shader Graph recovery payload without mutating the studio.
## Returns every valid record and exact reasons for every rejected/unavailable
## record. Duplicate draft identities never overwrite an earlier record.
static func inspect_recovery_payload(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "error": "Shader Graph recovery payload is not a Dictionary.",
			"total": 0, "valid": [], "unavailable": []}
	var rec: Dictionary = raw
	var schema_value := String(rec.get("schema", ""))
	var source_snapshots: Array = []
	if schema_value == "bzmag.shader-drafts/1":
		var active_raw: Variant = rec.get("active", {})
		if active_raw is Dictionary:
			if not (active_raw as Dictionary).is_empty():
				source_snapshots.append(active_raw)
		elif active_raw != null:
			source_snapshots.append(active_raw)
		var others_raw: Variant = rec.get("others", [])
		if others_raw is Array:
			for item in (others_raw as Array):
				source_snapshots.append(item)
		elif others_raw != null:
			source_snapshots.append(others_raw)
	elif schema_value == "bzmag.shader-draft/1" or schema_value.is_empty():
		source_snapshots.append(rec)
	else:
		return {"ok": false, "error": "Unsupported Shader Graph recovery schema '%s'." % schema_value,
			"total": 0, "valid": [], "unavailable": []}
	var valid: Array[Dictionary] = []
	var unavailable: Array[Dictionary] = []
	var seen_identity := {}
	for i in source_snapshots.size():
		var raw_snap: Variant = source_snapshots[i]
		var parsed := _parse_recovery_snapshot_detailed(raw_snap)
		if not bool(parsed.get("ok", false)):
			unavailable.append({
				"index": i,
				"layer_uid": int(parsed.get("layer_uid", -1)),
				"is_new": bool(parsed.get("is_new", false)),
				"reason": String(parsed.get("reason", "invalid Shader Graph draft record")),
				"raw": raw_snap.duplicate(true) if (raw_snap is Dictionary or raw_snap is Array) else raw_snap,
			})
			continue
		var clean: Dictionary = parsed["snapshot"]
		var id_key := "new" if bool(clean.get("is_new", false)) else "layer:%d" % int(clean.get("layer_uid", -1))
		if seen_identity.has(id_key):
			unavailable.append({
				"index": i,
				"layer_uid": int(clean.get("layer_uid", -1)),
				"is_new": bool(clean.get("is_new", false)),
				"reason": "Duplicate draft identity %s; the earlier draft record was preserved." % id_key,
				"raw": raw_snap.duplicate(true) if (raw_snap is Dictionary or raw_snap is Array) else raw_snap,
			})
			continue
		seen_identity[id_key] = i
		valid.append({"index": i, "snapshot": clean})
	# Carry forward raw records that were preserved from an earlier partial
	# recovery; they are reported again and never silently discarded.
	var carried_count := 0
	var carried_raw: Variant = rec.get("unavailable", [])
	if carried_raw is Array:
		for item in (carried_raw as Array):
			if item is Dictionary:
				unavailable.append((item as Dictionary).duplicate(true))
				carried_count += 1
	return {
		"ok": not valid.is_empty(),
		"error": "" if not valid.is_empty() else "No structurally valid Shader Graph draft records.",
		"total": source_snapshots.size() + carried_count,
		"valid": valid,
		"unavailable": unavailable,
	}


static func recovery_report_summary(report: Dictionary) -> String:
	var total := int(report.get("total", 0))
	var restored := int(report.get("restored", 0))
	var unavailable: Variant = report.get("unavailable", [])
	var bad: Array = unavailable if unavailable is Array else []
	if bad.is_empty():
		return "Recovered %d Shader Graph draft(s) completely." % restored
	var parts: PackedStringArray = []
	for entry_v in bad:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var target := "new graph" if bool(entry.get("is_new", false)) else "layer #%d" % int(entry.get("layer_uid", -1))
		parts.append("#%d (%s): %s" % [int(entry.get("index", -1)), target, String(entry.get("reason", "unavailable"))])
	return "Partially recovered %d of %d Shader Graph draft(s); unavailable: %s. Original unavailable payload(s) were preserved." % [
		restored, total, "; ".join(parts)]


func restore_recovered_draft(doc: Document, raw: Variant, conflict_override: bool = false, slot_label: String = "") -> bool:
	last_recovery_report = {}
	_unavailable_recovery_records.clear()
	if doc == null:
		return false
	var inspected := inspect_recovery_payload(raw)
	var unavailable: Array = inspected.get("unavailable", [])
	for entry_v in unavailable:
		if entry_v is Dictionary:
			_unavailable_recovery_records.append((entry_v as Dictionary).duplicate(true))
	var valid_entries: Array = inspected.get("valid", [])
	if valid_entries.is_empty():
		last_recovery_report = {
			"slot": slot_label, "total": int(inspected.get("total", 0)), "restored": 0,
			"unavailable": unavailable.duplicate(true), "partial": not unavailable.is_empty(),
			"summary": "Shader Graph recovery unavailable: " + String(inspected.get("error", "no valid records")),
		}
		status_label.text = "[ERR] " + String(last_recovery_report["summary"])
		_sync_draft_ui()
		return false
	# Build slots locally first; only mutate the live studio after every valid
	# record was accepted and the active slot applied successfully. Bind the
	# target document BEFORE computing slot keys so restored stashes use the
	# real document id/generation (not the closed document's -1 identity).
	_preview_binding.clear()
	document = doc
	bound_document_id = doc.document_id
	bound_open_generation = document_generation
	var new_slots := {}
	var first_entry: Dictionary = valid_entries[0]
	var first_clean: Dictionary = first_entry["snapshot"]
	var first_key := _slot_key(int(first_clean.get("layer_uid", -1)), bool(first_clean.get("is_new", false)))
	for entry_v in valid_entries:
		var entry: Dictionary = entry_v
		var clean: Dictionary = entry["snapshot"]
		var snap_key := _slot_key(int(clean.get("layer_uid", -1)), bool(clean.get("is_new", false)))
		if new_slots.has(snap_key):
			unavailable.append({
				"index": int(entry.get("index", -1)),
				"layer_uid": int(clean.get("layer_uid", -1)),
				"is_new": bool(clean.get("is_new", false)),
				"reason": "Duplicate draft identity %s; the earlier draft record was preserved." % snap_key,
				"raw": (clean as Dictionary).duplicate(true),
			})
			continue
		new_slots[snap_key] = (clean as Dictionary).duplicate(true)
	if not new_slots.has(first_key):
		first_key = String(new_slots.keys()[0])
	first_clean = (new_slots[first_key] as Dictionary).duplicate(true)
	_draft_slots = new_slots
	_active_draft_key = ""
	var active_snap: Dictionary = (new_slots[first_key] as Dictionary).duplicate(true)
	if not _apply_slot_to_active(active_snap, first_key):
		last_recovery_report = {
			"slot": slot_label, "total": int(inspected.get("total", 0)), "restored": 0,
			"unavailable": unavailable.duplicate(true), "partial": not unavailable.is_empty(),
			"error": last_restore_error,
			"summary": "Shader Graph recovery failed to apply the active draft: " + last_restore_error,
		}
		_draft_slots.clear()
		_active_draft_key = ""
		status_label.text = "[ERR] " + String(last_recovery_report["summary"])
		_sync_draft_ui()
		return false
	_draft_slots.erase(first_key)
	var restored_count := _draft_slots.size() + 1
	if conflict_override and not draft_conflict:
		draft_conflict = true
		draft_conflict_reason = "Recovered Shader Graph draft base differs from the project."
	if not draft_conflict and bool(active_snap.get("conflict", false)):
		draft_conflict = true
		draft_conflict_reason = String(active_snap.get("conflict_reason", "Recovered Shader Graph draft records a conflict."))
	var partial := not unavailable.is_empty()
	last_recovery_report = {
		"slot": slot_label,
		"total": int(inspected.get("total", 0)),
		"restored": restored_count,
		"unavailable": unavailable.duplicate(true),
		"partial": partial,
	}
	last_recovery_report["summary"] = recovery_report_summary(last_recovery_report)
	status_label.text = String(last_recovery_report["summary"]) + " Keep Shader Layer, Save as New or Discard."
	_sync_draft_ui()
	updated.emit(status_label.text)
	return true


func _stash_snapshot() -> Dictionary:
	return {
		"schema": "bzmag.shader-draft/1",
		"document_id": _draft_document_id,
		"document_generation": _draft_document_generation,
		"layer_uid": active_shader_layer_uid,
		"is_new": _draft_is_new,
		"base_digest": _draft_base_digest,
		"current_digest": ShaderGraph.graph_digest(graph),
		"source_revision": _draft_source_revision,
		"revision": draft_revision,
		"graph": ShaderGraph.serialize_graph(graph),
		"selected": selected_node_id,
		"undo": _draft_undo_stack.duplicate(true),
		"redo": _draft_redo_stack.duplicate(true),
		"last_key": _draft_last_mutation_key,
		"conflict": draft_conflict,
		"conflict_reason": draft_conflict_reason,
	}


## Evaluates the active graph over the full terrain and publishes it as the
## shader preview. Keeps the existing preview untouched on evaluation failure.
func _prepare_full_map_bake_preview() -> bool:
	var terrain := document.package.terrain
	var region := Rect2i(Vector2i.ZERO, terrain.dimensions)
	var runner := ShaderGraph.new()
	var eval_heights := document.shader_height_baseline()
	var eval_colors := ColorLayers.compose_all(terrain, document.color_layers, terrain.color_edits)
	var eval_tiles := terrain.tile_edits
	var res: Dictionary = runner.evaluate_region(graph, terrain, region, "", eval_heights, eval_colors, eval_tiles)
	if not bool(res.get("ok", false)):
		status_label.text = "[ERR] " + String(res.get("error", "Full-map shader evaluation failed."))
		last_result = res
		return false
	var heights_preview := {}
	var mats := {}
	for idx_v in res.get("heights", {}):
		var idx := int(idx_v)
		if idx < 0 or idx >= document.base_heights.size():
			continue
		var native_base := float(document.edits.get(idx, document.base_heights[idx]))
		heights_preview[idx] = native_base + float(res["heights"][idx_v])
	if res.get("colors", null) is Dictionary and not (res["colors"] as Dictionary).is_empty():
		mats[Terrain.Layer.COLOR] = res["colors"]
	if res.get("tiles", null) is Dictionary and not (res["tiles"] as Dictionary).is_empty():
		var tile_words := {}
		for blk_v in res["tiles"]:
			var blk := int(blk_v)
			var base_word := terrain.committed_material_value(Terrain.Layer.TILES, blk)
			tile_words[blk] = (base_word & 0xfff0) | (int(res["tiles"][blk_v]) & 15)
		mats[Terrain.Layer.TILES] = tile_words
	if not document.show_preview(heights_preview, mats, "shader", true):
		status_label.text = "[ERR] " + document.error
		return false
	last_result = res
	return true


func bake_to_native_ter() -> bool:
	if document == null or document.package == null:
		return false
	if solo_mode and not selected_node_id.is_empty():
		status_label.text = "[ERR] Exit Solo before baking: Bake applies the whole graph, not a single node."
		return false
	if not _is_preview_binding_current():
		status_label.text = "[ERR] Shader preview is stale or missing Tier B native outputs. Press Preview Shader before baking."
		return false
	# A preview is region-limited for interactive speed. Baking must never leave
	# the rest of the map unshaded while muting the layer, so evaluate the full
	# terrain now using the same verified graph/baseline.
	if not _prepare_full_map_bake_preview():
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
	status_label.text = "[OK] Baked Shader Graph native TER outputs over the full map (1 atomic undo step)."
	updated.emit(status_label.text)
	return true



func cancel_pending_eval() -> void:
	_eval_job = {}
	_eval_queued = false
	if not _eval_cancel_token.is_empty():
		_eval_cancel_token[0] = true
	_preview_binding.clear()


func _exit_tree() -> void:
	if not _eval_cancel_token.is_empty():
		_eval_cancel_token[0] = true
	if eval_thread.is_started():
		eval_thread.wait_to_finish()
