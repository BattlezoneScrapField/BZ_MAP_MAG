extends PanelContainer
## Production three-way terrain merge surface.
##
## Opens inside the editor as one purposeful dialog: it previews the exact merge
## plan, shows the independent and conflicting sample counts, groups conflicts
## into contiguous native 16x16 block regions, and lets the user filter by
## category, walk conflicts or regions, choose local or external per conflict,
## resolve only remaining conflicts (globally or inside one region), explicitly
## replace every decision, or reset them, then applies the result as a single
## undoable transaction. The dialog itself never mutates the document; the Apply
## path revalidates the previewed identities before committing. Conflict
## bookkeeping is indexed: membership, decided counts and region membership do
## not rescan the whole conflict array, and the plan is released as soon as the
## dialog closes so an obsolete document cannot be retained. The Top View
## selection is materialized once per selection, category filter or plan change;
## later per-conflict decisions update a counter, so a selected bulk action never
## turns individual decisions into repeated full-selection reconstruction.

const SemanticMerge := preload("res://core/semantic_merge.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

signal confirmed
signal canceled
signal dismissed
signal applied(result: Dictionary)
signal focus_sample(index: int)
signal plan_changed(plan: Dictionary)
signal region_select_requested
signal overlay_reset(status: Dictionary)
signal overlay_delta(delta: Dictionary)
signal overlay_selection(selection: Dictionary)
signal overlay_settings(settings: Dictionary)
signal composed_preview(preview: Dictionary)

var document: Object
var plan: Dictionary = {}
var decisions: Dictionary = {}
var conflicts: Array = []
var colour_conflicts: Array = []
var tile_conflicts: Array = []
var weight_conflicts: Array = []
var object_conflicts: Array = []
var path_conflicts: Array = []
var conflict_keys: Array = []
var conflict_set: Dictionary = {}
var cursor := -1
var category_filter := 0
var region_cursor := -1
var active_keys: Array = []
var active_position: Dictionary = {}
var height_keys_by_region: Array = []
var colour_keys_by_region: Array = []
var height_region_of: Dictionary = {}
var colour_region_of: Dictionary = {}
var height_region_at: Dictionary = {}
var colour_region_at: Dictionary = {}
var active_regions: Array = []
var active_undecided := 0
var height_decided_counts := PackedInt32Array()
var colour_decided_counts := PackedInt32Array()
var tile_keys_by_region: Array = []
var coverage_keys_by_region: Array = []
var tile_region_of: Dictionary = {}
var coverage_region_of: Dictionary = {}
var tile_region_at: Dictionary = {}
var coverage_region_at: Dictionary = {}
var tile_decided_counts := PackedInt32Array()
var coverage_decided_counts := PackedInt32Array()
var tile_local_counts := PackedInt32Array()
var tile_external_counts := PackedInt32Array()
var coverage_local_counts := PackedInt32Array()
var coverage_external_counts := PackedInt32Array()
var material_block_totals := {}
var material_block_local := {}
var material_block_external := {}
var _built := false

var summary := RichTextLabel.new()
var counts := Label.new()
var detail := Label.new()
var decision_label := Label.new()
var prev_button := Button.new()
var next_button := Button.new()
var local_button := Button.new()
var external_button := Button.new()
var recheck_button := Button.new()
var remaining_local_button := Button.new()
var remaining_external_button := Button.new()
var region_remaining_local_button := Button.new()
var region_remaining_external_button := Button.new()
var bulk_local_button := Button.new()
var bulk_external_button := Button.new()
var reset_all_button := Button.new()
var category_option := OptionButton.new()
var region_prev_button := Button.new()
var region_next_button := Button.new()
var region_label := Label.new()
var region_local_button := Button.new()
var region_external_button := Button.new()
var region_reset_button := Button.new()
var selection_height_regions := {}
var selection_colour_regions := {}
var select_region_button := Button.new()
var selection_mode_option := OptionButton.new()
var selection_remaining_local_button := Button.new()
var selection_remaining_external_button := Button.new()
var selection_replace_local_button := Button.new()
var selection_replace_external_button := Button.new()
var selection_reset_button := Button.new()
var selection_deselect_button := Button.new()
var selection_label := Label.new()
# Selection scope. Membership is materialized once per selection, category
# filter or plan change; per-decision control updates never rebuild it.
var selection_mode := "regions"
var selection_height_blocks := {}
var selection_colour_blocks := {}
var selection_material_blocks := {}
var selection_tile_regions := {}
var selection_coverage_regions := {}
var selection_rect := Rect2i()
var last_selection_rect := Rect2i()
var last_selection_category := -1
var selection_keys: Array = []
var selection_key_set: Dictionary = {}
var selection_total := 0
var selection_decided := 0
var selection_rebuilds := 0
var selection_key_scans := 0
# Per-region and per-native-block resolution state for the editor-only heatmap.
# Totals are built with the plan; local/external counts move incrementally so an
# individual decision never rebuilds the complete overlay.
var height_local_counts := PackedInt32Array()
var height_external_counts := PackedInt32Array()
var colour_local_counts := PackedInt32Array()
var colour_external_counts := PackedInt32Array()
var height_block_totals := {}
var colour_block_totals := {}
var height_block_local := {}
var height_block_external := {}
var colour_block_local := {}
var colour_block_external := {}
var overlay_pending := {}
var _composed_queued := false
var merge_overlay_visible := true
var merge_overlay_opacity := 0.45
var merge_overlay_toggle := CheckBox.new()
var composed_toggle := CheckBox.new()
var comparison_option := OptionButton.new()
var comparison_mode := "composed"
var merge_overlay_opacity_slider := HSlider.new()
var ok_button := Button.new()
var cancel_button := Button.new()


func _ready() -> void:
	if _built:
		return
	_built = true
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 6)
	scroll.add_child(root)
	summary.bbcode_enabled = true
	summary.fit_content = false
	summary.scroll_active = false
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(summary)
	counts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	counts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(counts)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(detail)
	decision_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	decision_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(decision_label)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 4)
	prev_button.text = "◀ Previous Conflict"
	prev_button.tooltip_text = "Move to the previous conflict in the selected category"
	prev_button.pressed.connect(func(): _step(-1))
	nav.add_child(prev_button)
	next_button.text = "Next Conflict ▶"
	next_button.tooltip_text = "Move to the next conflict in the selected category"
	next_button.pressed.connect(func(): _step(1))
	nav.add_child(next_button)
	nav.add_child(Control.new())
	local_button.text = "Keep Local Here"
	local_button.tooltip_text = "Keep the local version for this conflict (one undoable merge decision)"
	local_button.pressed.connect(func(): _decide("local"))
	nav.add_child(local_button)
	external_button.text = "Take External Here"
	external_button.tooltip_text = "Take the external disk version for this conflict (one undoable merge decision)"
	external_button.pressed.connect(func(): _decide("external"))
	nav.add_child(external_button)
	root.add_child(nav)
	var region_nav := HBoxContainer.new()
	region_nav.add_theme_constant_override("separation", 4)
	category_option.add_item("All categories", 0)
	category_option.add_item("Height conflicts", 1)
	category_option.add_item("Colour conflicts", 2)
	category_option.add_item("Material conflicts", 3)
	category_option.add_item("Object/path conflicts", 4)
	category_option.tooltip_text = "Restrict conflict and region navigation to one merge category; decisions already made are kept"
	category_option.item_selected.connect(_on_category_filter)
	region_nav.add_child(category_option)
	region_prev_button.text = "◀ Previous Region"
	region_prev_button.tooltip_text = "Jump to the previous region that still has an undecided conflict in the selected category"
	region_prev_button.pressed.connect(func(): _region_step(-1))
	region_nav.add_child(region_prev_button)
	region_next_button.text = "Next Region ▶"
	region_next_button.tooltip_text = "Jump to the next region that still has an undecided conflict in the selected category"
	region_next_button.pressed.connect(func(): _region_step(1))
	region_nav.add_child(region_next_button)
	region_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	region_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	region_nav.add_child(region_label)
	root.add_child(region_nav)
	var region_actions := HBoxContainer.new()
	region_actions.add_theme_constant_override("separation", 4)
	region_local_button.text = "Keep Local in Region"
	region_local_button.tooltip_text = "Decide every conflict of the selected category in the current region as local"
	region_local_button.pressed.connect(func(): _region_decide("local", false))
	region_actions.add_child(region_local_button)
	region_external_button.text = "Take External in Region"
	region_external_button.tooltip_text = "Decide every conflict of the selected category in the current region as external"
	region_external_button.pressed.connect(func(): _region_decide("external", false))
	region_actions.add_child(region_external_button)
	region_reset_button.text = "Reset Region"
	region_reset_button.tooltip_text = "Clear only the decisions of the selected category inside the current region"
	region_reset_button.pressed.connect(func(): _region_reset())
	region_actions.add_child(region_reset_button)
	root.add_child(region_actions)
	var selection := HBoxContainer.new()
	selection.add_theme_constant_override("separation", 4)
	select_region_button.text = "Select in Top View"
	select_region_button.tooltip_text = "Drag a rectangle in the Top View; the selection mode decides whether whole connected conflict regions, the native 16x16 blocks the rectangle touches, or only conflicts whose sample lies inside it are selected; the category filter scopes the rectangle to height, colour or material"
	select_region_button.pressed.connect(func(): region_select_requested.emit())
	selection.add_child(select_region_button)
	selection_mode_option.add_item("Connected regions", 0)
	selection_mode_option.add_item("Native blocks", 1)
	selection_mode_option.add_item("Exact samples", 2)
	selection_mode_option.tooltip_text = "Selection granularity: whole connected conflict regions (height, colour, texture lane or coverage), intersected native blocks, or exact conflict samples inside the rectangle"
	selection_mode_option.item_selected.connect(_on_selection_mode_changed)
	selection.add_child(selection_mode_option)
	selection_deselect_button.text = "Deselect"
	selection_deselect_button.tooltip_text = "Clear the viewport selection only; every conflict decision is preserved"
	selection_deselect_button.pressed.connect(func(): _selection_deselect())
	selection.add_child(selection_deselect_button)
	merge_overlay_toggle.text = "Heatmap"
	merge_overlay_toggle.tooltip_text = "Show the editor-only conflict overlay in the Top View; native terrain, colour and export bytes are never modified"
	merge_overlay_toggle.button_pressed = true
	merge_overlay_toggle.toggled.connect(_on_overlay_visibility)
	selection.add_child(merge_overlay_toggle)
	composed_toggle.text = "Composed"
	composed_toggle.tooltip_text = "Show the composed merged Height/RGB/tile/coverage result in the Top View; the document and its bytes are never modified"
	composed_toggle.button_pressed = true
	composed_toggle.toggled.connect(_on_composed_visibility)
	selection.add_child(composed_toggle)
	comparison_option.add_item("Composed", 0)
	comparison_option.add_item("Original", 1)
	comparison_option.add_item("Local", 2)
	comparison_option.add_item("External", 3)
	comparison_option.select(0)
	comparison_option.tooltip_text = "Four-way comparison: Original, Local, External or the decision-composed result. The preview never changes the document or its native bytes."
	comparison_option.item_selected.connect(_on_comparison_changed)
	selection.add_child(comparison_option)
	selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selection_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selection.add_child(selection_label)
	root.add_child(selection)
	var selection_actions := HBoxContainer.new()
	selection_actions.add_theme_constant_override("separation", 4)
	selection_remaining_local_button.text = "Remaining Local in Selection"
	selection_remaining_local_button.tooltip_text = "Decide only the undecided conflicts in the selection as local; every earlier choice is preserved"
	selection_remaining_local_button.pressed.connect(func(): _selection_decide("local", true))
	selection_actions.add_child(selection_remaining_local_button)
	selection_remaining_external_button.text = "Remaining External in Selection"
	selection_remaining_external_button.tooltip_text = "Decide only the undecided conflicts in the selection as external; every earlier choice is preserved"
	selection_remaining_external_button.pressed.connect(func(): _selection_decide("external", true))
	selection_actions.add_child(selection_remaining_external_button)
	selection_replace_local_button.text = "Replace Selected with Local"
	selection_replace_local_button.tooltip_text = "Overwrite every decision in the selection, including manual choices; conflicts outside the selection are untouched"
	selection_replace_local_button.pressed.connect(func(): _selection_decide("local", false))
	selection_actions.add_child(selection_replace_local_button)
	selection_replace_external_button.text = "Replace Selected with External"
	selection_replace_external_button.tooltip_text = "Overwrite every decision in the selection, including manual choices; conflicts outside the selection are untouched"
	selection_replace_external_button.pressed.connect(func(): _selection_decide("external", false))
	selection_actions.add_child(selection_replace_external_button)
	selection_reset_button.text = "Reset Selected Decisions"
	selection_reset_button.tooltip_text = "Clear only the decisions of the selected conflicts; the selection and every other decision stay intact"
	selection_reset_button.pressed.connect(func(): _selection_reset())
	selection_actions.add_child(selection_reset_button)
	root.add_child(selection_actions)
	var remaining := HBoxContainer.new()
	remaining.add_theme_constant_override("separation", 4)
	remaining_local_button.text = "Resolve Remaining Local"
	remaining_local_button.tooltip_text = "Decide only the conflicts that still have no decision; every conflict you already decided is preserved"
	remaining_local_button.pressed.connect(func(): _decide_remaining("local"))
	remaining.add_child(remaining_local_button)
	remaining_external_button.text = "Resolve Remaining External"
	remaining_external_button.tooltip_text = "Decide only the conflicts that still have no decision; every conflict you already decided is preserved"
	remaining_external_button.pressed.connect(func(): _decide_remaining("external"))
	remaining.add_child(remaining_external_button)
	region_remaining_local_button.text = "Remaining in Region Local"
	region_remaining_local_button.tooltip_text = "Decide only the undecided conflicts of the selected category inside the current region as local"
	region_remaining_local_button.pressed.connect(func(): _region_decide("local", true))
	remaining.add_child(region_remaining_local_button)
	region_remaining_external_button.text = "Remaining in Region External"
	region_remaining_external_button.tooltip_text = "Decide only the undecided conflicts of the selected category inside the current region as external"
	region_remaining_external_button.pressed.connect(func(): _region_decide("external", true))
	remaining.add_child(region_remaining_external_button)
	root.add_child(remaining)
	var bulk := HBoxContainer.new()
	bulk.add_theme_constant_override("separation", 4)
	bulk_local_button.text = "Replace All with Local"
	bulk_local_button.tooltip_text = "Overwrite every conflict decision with local, including ones you made manually; independent external changes are unaffected"
	bulk_local_button.pressed.connect(func(): _decide_all("local"))
	bulk.add_child(bulk_local_button)
	bulk_external_button.text = "Replace All with External"
	bulk_external_button.tooltip_text = "Overwrite every conflict decision with external, including ones you made manually; independent local changes are unaffected"
	bulk_external_button.pressed.connect(func(): _decide_all("external"))
	bulk.add_child(bulk_external_button)
	reset_all_button.text = "Reset All Decisions"
	reset_all_button.tooltip_text = "Clear every conflict decision; nothing else changes"
	reset_all_button.pressed.connect(func(): _reset_all_decisions())
	bulk.add_child(reset_all_button)
	root.add_child(bulk)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 4)
	recheck_button.text = "Recheck Preview"
	recheck_button.tooltip_text = "Re-analyze the current document and disk version; only decisions whose exact conflict is unchanged are kept"
	recheck_button.pressed.connect(func(): refresh())
	bottom.add_child(recheck_button)
	var opacity_label := Label.new()
	opacity_label.text = "Heatmap opacity"
	bottom.add_child(opacity_label)
	merge_overlay_opacity_slider.min_value = 0.1
	merge_overlay_opacity_slider.max_value = 0.9
	merge_overlay_opacity_slider.step = 0.05
	merge_overlay_opacity_slider.value = merge_overlay_opacity
	merge_overlay_opacity_slider.custom_minimum_size = Vector2(110, 0)
	merge_overlay_opacity_slider.tooltip_text = "Conflict overlay opacity; unresolved blocks are warm (height) or cool (colour), resolved blocks turn green for local and dark teal for external"
	merge_overlay_opacity_slider.value_changed.connect(_on_overlay_opacity)
	bottom.add_child(merge_overlay_opacity_slider)
	var hint := Label.new()
	hint.text = "Unchanged samples take the external value; local-only samples stay local. Every conflict needs an explicit side. Resolve Remaining keeps earlier choices; Replace All overwrites them."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(hint)
	root.add_child(bottom)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	cancel_button.text = "Cancel"
	cancel_button.tooltip_text = "Close the merge without changing the document"
	cancel_button.pressed.connect(func() -> void: canceled.emit())
	actions.add_child(cancel_button)
	ok_button.text = "Apply Merge"
	ok_button.disabled = true
	ok_button.tooltip_text = "Apply the previewed merge as one undoable transaction"
	ok_button.pressed.connect(func() -> void: confirmed.emit())
	actions.add_child(ok_button)
	root.add_child(actions)
	confirmed.connect(_on_confirmed)
	canceled.connect(_on_canceled)
	visibility_changed.connect(_on_visibility_changed)
	_update_controls()


func get_ok_button() -> Button:
	return ok_button


## The merge surface is a dock panel now; this compatibility method activates it
## without opening a separate window.
func popup_centered() -> void:
	show()
	if is_inside_tree():
		grab_focus()


func begin(target: Object) -> void:
	document = target
	decisions.clear()
	cursor = -1
	refresh()
	popup_centered()


func refresh() -> void:
	# Capture before any state is rebuilt. A decision survives only when its
	# exact conflict and both sides are unchanged in the new plan.
	var preserved_decisions := _capture_decision_stamps()
	decisions.clear()
	conflicts.clear()
	colour_conflicts.clear()
	tile_conflicts.clear()
	weight_conflicts.clear()
	object_conflicts.clear()
	path_conflicts.clear()
	conflict_keys.clear()
	conflict_set.clear()
	height_keys_by_region.clear()
	colour_keys_by_region.clear()
	tile_keys_by_region.clear()
	coverage_keys_by_region.clear()
	height_region_of.clear()
	colour_region_of.clear()
	tile_region_of.clear()
	coverage_region_of.clear()
	height_region_at.clear()
	colour_region_at.clear()
	tile_region_at.clear()
	coverage_region_at.clear()
	active_keys.clear()
	active_position.clear()
	active_regions.clear()
	active_undecided = 0
	height_decided_counts = PackedInt32Array()
	colour_decided_counts = PackedInt32Array()
	tile_decided_counts = PackedInt32Array()
	coverage_decided_counts = PackedInt32Array()
	height_local_counts = PackedInt32Array()
	height_external_counts = PackedInt32Array()
	colour_local_counts = PackedInt32Array()
	colour_external_counts = PackedInt32Array()
	tile_local_counts = PackedInt32Array()
	tile_external_counts = PackedInt32Array()
	coverage_local_counts = PackedInt32Array()
	coverage_external_counts = PackedInt32Array()
	height_block_totals.clear()
	colour_block_totals.clear()
	height_block_local.clear()
	height_block_external.clear()
	colour_block_local.clear()
	colour_block_external.clear()
	material_block_totals.clear()
	material_block_local.clear()
	material_block_external.clear()
	overlay_pending.clear()
	decisions.clear()
	_clear_selection()
	last_selection_rect = Rect2i()
	last_selection_category = -1
	category_filter = 0
	if _built and category_option.item_count > 0:
		category_option.select(0)
	cursor = -1
	region_cursor = -1
	region_label.text = ""
	plan = SemanticMerge.preview(document) if document != null else {}
	if plan.is_empty():
		summary.text = "[color=#ff8a8a]No map is open.[/color]"
		counts.text = ""
		detail.text = ""
		_update_controls()
		plan_changed.emit({})
		_emit_overlay_reset()
		return
	if not bool(plan.get("ok", false)):
		summary.text = "[color=#ff8a8a]%s[/color]" % String(plan.get("error", "The merge subject cannot be read."))
		counts.text = "Preview unavailable. The document and the disk version were not changed."
		detail.text = ""
		decision_label.text = ""
		_update_controls()
		plan_changed.emit({})
		_emit_overlay_reset()
		return
	conflicts = plan.get("conflicts", [])
	colour_conflicts = plan.get("colourConflicts", [])
	tile_conflicts = plan.get("tileConflicts", [])
	weight_conflicts = plan.get("weightConflicts", [])
	object_conflicts = plan.get("objectConflicts", [])
	path_conflicts = plan.get("pathConflicts", [])
	conflict_keys.clear()
	for raw_index in conflicts:
		var height_key := int(raw_index)
		conflict_keys.append(height_key)
		conflict_set[height_key] = true
	for raw_index in colour_conflicts:
		var colour_key := "c:%d" % int(raw_index)
		conflict_keys.append(colour_key)
		conflict_set[colour_key] = true
	for key: String in tile_conflicts:
		conflict_keys.append(key)
		conflict_set[key] = true
	for key: String in weight_conflicts:
		conflict_keys.append(key)
		conflict_set[key] = true
	for key: String in object_conflicts:
		conflict_keys.append(key)
		conflict_set[key] = true
	for key: String in path_conflicts:
		conflict_keys.append(key)
		conflict_set[key] = true
	_rebuild_region_index()
	var state := String(plan.get("state", ""))
	var material_conflict_count: int = tile_conflicts.size() + weight_conflicts.size()
	var native_conflict_count: int = object_conflicts.size() + path_conflicts.size()
	if state == SemanticMerge.STATE_UP_TO_DATE:
		summary.text = "[b]Up to date.[/b] The external package has no terrain, material, object or path change to merge."
	elif state == SemanticMerge.STATE_IDENTITY_ONLY:
		summary.text = "[b]External file identity only.[/b] The native bytes differ but every supported height, colour, tile, coverage, object-transform and path-point value is equivalent. Apply adopts the exact external file identity and keeps your local edits."
	elif state == SemanticMerge.STATE_CONFLICT:
		var conflict_parts: Array = []
		if conflicts.size() > 0:
			conflict_parts.append("%d height conflict(s)" % conflicts.size())
		if colour_conflicts.size() > 0:
			conflict_parts.append("%d colour conflict(s)" % colour_conflicts.size())
		if material_conflict_count > 0:
			conflict_parts.append("%d material conflict(s)" % material_conflict_count)
		if native_conflict_count > 0:
			conflict_parts.append("%d object/path conflict(s)" % native_conflict_count)
		summary.text = "[b]%s.[/b] Every conflict needs a local or external decision before Apply." % ", ".join(conflict_parts)
	else:
		summary.text = "[b]Merge preview ready.[/b] Independent changes are accepted automatically."
	counts.text = "Heights: %d local-only · %d external-only · %d identical · %d conflicts  |  Colour: %d local-only · %d external-only · %d identical · %d conflicts  |  Tiles: %d external-only · %d conflicts  |  Coverage: %d external-only · %d conflicts  |  Objects: %d local-only · %d external-only · %d conflicts  |  Paths: %d local-only · %d external-only · %d conflicts  |  Regions: %d height · %d colour · %d texture · %d coverage" % [
		int(plan.get("localOnly", 0)), int(plan.get("externalOnly", 0)), int(plan.get("converged", 0)), conflicts.size(),
		int(plan.get("colourLocalOnly", 0)), int(plan.get("colourExternalOnly", 0)),
		int(plan.get("colourConverged", 0)), colour_conflicts.size(),
		int(plan.get("tileExternalOnly", 0)), tile_conflicts.size(),
		int(plan.get("weightExternalOnly", 0)), weight_conflicts.size(),
		int(plan.get("objectLocalOnly", 0)), int(plan.get("objectExternalOnly", 0)), object_conflicts.size(),
		int(plan.get("pathLocalOnly", 0)), int(plan.get("pathExternalOnly", 0)), path_conflicts.size(),
		int(plan.get("heightRegionCount", 0)), int(plan.get("colourRegionCount", 0)),
		int(plan.get("tileRegionCount", 0)), int(plan.get("coverageRegionCount", 0))]
	if not conflict_keys.is_empty():
		cursor = 0
	_sync_region_cursor()
	_restore_decision_stamps(preserved_decisions)
	_update_detail()
	_update_controls()
	plan_changed.emit(plan)
	_emit_overlay_reset()
	_flush_overlay_deltas()


func _on_confirmed() -> void:
	if plan.is_empty() or not bool(plan.get("ok", false)):
		return
	var accept_identity := String(plan.get("state", "")) == SemanticMerge.STATE_IDENTITY_ONLY
	var result := SemanticMerge.commit(document, plan, decisions, accept_identity)
	if not bool(result.get("ok", false)):
		summary.text = "[color=#ff8a8a]Merge not applied: %s[/color]" % String(result.get("error", "unknown failure"))
		return
	applied.emit(result)
	_release_plan()
	hide()
	dismissed.emit()


func _on_canceled() -> void:
	# Cancel is the absence of a commit: nothing to roll back, nothing to save.
	_release_plan()
	hide()
	dismissed.emit()


func _on_visibility_changed() -> void:
	if visible:
		return
	# A TabContainer hides inactive tabs by toggling child visibility. Keep the
	# preview alive when the user merely switches to the 2D tab; explicit hide()
	# while this panel is the active tab (or closing outside a tab stack) still
	# releases the plan and overlay immediately.
	if get_parent() is TabContainer:
		var tabs := get_parent() as TabContainer
		var own_tab := tabs.get_tab_idx_from_control(self)
		if own_tab >= 0 and tabs.current_tab != own_tab:
			return
	_release_plan()


## Drops the preview and its document reference. Called after Apply, Cancel, the
## window close button and any editor document switch, so a hidden dialog never
## keeps obsolete terrain arrays or a detached document alive.
func _release_plan() -> void:
	plan = {}
	composed_preview.emit({})
	conflicts.clear()
	colour_conflicts.clear()
	tile_conflicts.clear()
	weight_conflicts.clear()
	object_conflicts.clear()
	path_conflicts.clear()
	conflict_keys.clear()
	conflict_set.clear()
	height_keys_by_region.clear()
	colour_keys_by_region.clear()
	tile_keys_by_region.clear()
	coverage_keys_by_region.clear()
	height_region_of.clear()
	colour_region_of.clear()
	tile_region_of.clear()
	coverage_region_of.clear()
	height_region_at.clear()
	colour_region_at.clear()
	tile_region_at.clear()
	coverage_region_at.clear()
	active_keys.clear()
	active_position.clear()
	active_regions.clear()
	active_undecided = 0
	height_decided_counts = PackedInt32Array()
	colour_decided_counts = PackedInt32Array()
	tile_decided_counts = PackedInt32Array()
	coverage_decided_counts = PackedInt32Array()
	height_local_counts = PackedInt32Array()
	height_external_counts = PackedInt32Array()
	colour_local_counts = PackedInt32Array()
	colour_external_counts = PackedInt32Array()
	tile_local_counts = PackedInt32Array()
	tile_external_counts = PackedInt32Array()
	coverage_local_counts = PackedInt32Array()
	coverage_external_counts = PackedInt32Array()
	height_block_totals.clear()
	colour_block_totals.clear()
	height_block_local.clear()
	height_block_external.clear()
	colour_block_local.clear()
	colour_block_external.clear()
	material_block_totals.clear()
	material_block_local.clear()
	material_block_external.clear()
	overlay_pending.clear()
	decisions.clear()
	_clear_selection()
	last_selection_rect = Rect2i()
	last_selection_category = -1
	selection_mode = "regions"
	if _built and selection_mode_option.item_count > 0:
		selection_mode_option.select(0)
	cursor = -1
	region_cursor = -1
	region_label.text = ""
	document = null
	plan_changed.emit({})
	overlay_reset.emit({})
	overlay_selection.emit({})


## Editor hook: a document switch retires the preview before the old document
## can be replaced. The dialog stays closed until the next explicit open.
func reset() -> void:
	_release_plan()
	hide()
	dismissed.emit()


func _step(delta: int) -> void:
	if active_keys.is_empty():
		return
	var target := _seek(active_keys, cursor, delta, active_undecided > 0)
	if target < 0:
		return
	cursor = target
	_sync_region_cursor()
	_update_detail()
	_update_controls()
	focus_sample.emit(_key_sample_index(active_keys[cursor]))


## Nearest conflict position in `direction` that still needs a decision. Once
## every conflict is decided the navigation walks the full filtered list for
## review.
func _seek(keys: Array, from: int, direction: int, unresolved_only: bool) -> int:
	var total := keys.size()
	for offset in range(1, total + 1):
		var probe := wrapi(from + direction * offset, 0, total)
		if not unresolved_only or not decisions.has(keys[probe]):
			return probe
	return -1


## Conflict keys carry their category. A height conflict is a bare integer sample
## index; colour is "c:<index>", a texture lane is "t<0-3>:<block>" and coverage
## is "a<1-3>:<sample>". The kind decides which navigation and decision rules
## apply.
static func _key_kind(key: Variant) -> String:
	if key is int:
		return "height"
	if key is String:
		var text := String(key)
		if text.begins_with("c:"):
			return "colour"
		if text.begins_with("t"):
			return "tile"
		if text.begins_with("a"):
			return "weight"
		if text.begins_with("o"):
			if text.ends_with(":delete"):
				return "object_delete"
			if text.ends_with(":position"):
				return "object_position"
			if text.ends_with(":orientation"):
				return "object_orientation"
			return "object"
		if text.begins_with("p"):
			return "path"
	return "height"


func _native_pid(key: String, suffix: String) -> int:
	var text := key.substr(1)
	if not suffix.is_empty() and text.ends_with(suffix):
		text = text.substr(0, text.length() - suffix.length())
	return text.to_int() if text.is_valid_int() else -1


func _world_to_sample(world: Vector3, is_2d: bool) -> int:
	var dims: Vector2i = plan.get("terrainDimensions", Vector2i.ZERO)
	var origin: Vector2i = plan.get("terrainOrigin", Vector2i.ZERO)
	if dims.x <= 0 or dims.y <= 0:
		return 0
	var spacing := float(Terrain.SPACING)
	var x := clampi(int(round(world.x / spacing)) - origin.x, 0, dims.x - 1)
	var z := clampi(int(round((world.y if is_2d else world.z) / spacing)) - origin.y, 0, dims.y - 1)
	return z * dims.x + x


func _object_pid(key: String) -> int:
	var text := key.substr(1)
	for suffix in [":delete", ":position", ":orientation"]:
		if text.ends_with(suffix):
			text = text.substr(0, text.length() - suffix.length())
			break
	return text.to_int() if text.is_valid_int() else -1


func _object_transform_for(key: String) -> Transform3D:
	var pid := _object_pid(key)
	for field in ["objectLocal", "objectExternal", "objectBaseline"]:
		var map: Dictionary = plan.get(field, {})
		if map.has(pid):
			return map[pid]
	return Transform3D()


func _key_sample_index(key: Variant) -> int:
	var kind := _key_kind(key)
	if kind == "height":
		return int(key)
	var text := String(key)
	if kind == "object" or kind == "object_delete" or kind == "object_position" or kind == "object_orientation":
		return _world_to_sample(_object_transform_for(text).origin, false)
	if kind == "path":
		var path_id := _native_pid(text, ":points")
		for field in ["pathLocal", "pathExternal", "pathBaseline"]:
			var map: Dictionary = plan.get(field, {})
			var points: Array = map.get(path_id, [])
			if not points.is_empty() and points[0] is Vector2:
				var point: Vector2 = points[0]
				return _world_to_sample(Vector3(point.x, point.y, 0.0), true)
		return 0
	var raw := text.substr(text.find(":") + 1)
	if kind == "tile":
		var block := raw.to_int()
		var dims: Vector2i = plan.get("terrainDimensions", Vector2i.ZERO)
		if dims.x <= 0:
			return 0
		var columns: int = maxi(dims.x / maxi(Terrain.BLOCK, 1), 1)
		var point := Vector2i((block % columns) * Terrain.BLOCK, (block / columns) * Terrain.BLOCK)
		return point.y * dims.x + point.x
	return raw.to_int()


## A decision is preserved only when the new plan still contains the exact
## conflict and both sides have the same values. The signature binds the document,
## the terrain subject (name, dimensions, origin), the conflict category and key,
## and the baseline/local/external values. Native object/path keys carry the
## pointer identity, so a reordered table cannot reuse a decision merely because
## a sample index matches.
## Exact binary identity for one signature component. Display formatting can
## collapse adjacent float32 values; the Variant byte encoding cannot.
static func _exact_signature_value(value: Variant) -> String:
	return var_to_bytes(value).hex_encode()


func _decision_signature(plan_data: Dictionary, key: Variant) -> String:
	if plan_data.is_empty() or not bool(plan_data.get("ok", false)):
		return ""
	var kind := _key_kind(key)
	var parts := PackedStringArray()
	parts.append("doc:%d" % int(plan_data.get("documentId", -1)))
	parts.append("terrain:%s|%s|%s" % [String(plan_data.get("terrainName", "")),
		var_to_str(plan_data.get("terrainDimensions", Vector2i.ZERO)),
		var_to_str(plan_data.get("terrainOrigin", Vector2i.ZERO))])
	match kind:
		"height":
			var index := int(key)
			var baseline: Array = plan_data.get("baselineHeights", [])
			var local: Array = plan_data.get("localHeights", [])
			var external: Array = plan_data.get("externalHeights", [])
			if index < 0 or index >= baseline.size() or index >= local.size() or index >= external.size():
				return ""
			parts.append("h:%d|%s|%s|%s" % [index,
				_exact_signature_value(baseline[index]), _exact_signature_value(local[index]), _exact_signature_value(external[index])])
		"colour":
			var index := int(String(key).substr(2))
			var baseline: Array = plan_data.get("baselineColors", [])
			var local: Array = plan_data.get("localColors", [])
			var external: Array = plan_data.get("externalColors", [])
			if index < 0 or index >= baseline.size() or index >= local.size() or index >= external.size():
				return ""
			parts.append("c:%d|%s|%s|%s" % [index,
				_exact_signature_value(baseline[index]), _exact_signature_value(local[index]), _exact_signature_value(external[index])])
		"tile":
			var text := String(key)
			var colon := text.find(":")
			var lane := int(text.substr(1, colon - 1))
			var block := int(text.substr(colon + 1))
			var baseline: Array = plan_data.get("tileBaseline", [])
			var local: Array = plan_data.get("tileLocal", [])
			var external: Array = plan_data.get("tileExternal", [])
			if block < 0 or block >= baseline.size() or block >= local.size() or block >= external.size():
				return ""
			var shift := lane * 4
			# The full block word is the relevant material context: the same lane
			# nibble under a changed cross-lane pairing is not the same conflict.
			parts.append("t:%d:%d|%d|%d|%d|w:%d|%d|%d" % [lane, block,
				(int(baseline[block]) >> shift) & 15,
				(int(local[block]) >> shift) & 15,
				(int(external[block]) >> shift) & 15,
				int(baseline[block]), int(local[block]), int(external[block])])
		"weight":
			var text := String(key)
			var colon := text.find(":")
			var lane := int(text.substr(1, colon - 1))
			var index := int(text.substr(colon + 1))
			var lane_index := lane - 1
			var baseline: Array = plan_data.get("weightBaseline", [])
			var local: Array = plan_data.get("weightLocal", [])
			var external: Array = plan_data.get("weightExternal", [])
			if lane_index < 0 or lane_index >= baseline.size() or lane_index >= local.size() or lane_index >= external.size():
				return ""
			var baseline_bytes: PackedByteArray = baseline[lane_index]
			var local_bytes: PackedByteArray = local[lane_index]
			var external_bytes: PackedByteArray = external[lane_index]
			if index < 0 or index >= baseline_bytes.size() or index >= local_bytes.size() or index >= external_bytes.size():
				return ""
			var cross_lane := PackedStringArray()
			var lane_count := mini(baseline.size(), mini(local.size(), external.size()))
			for other_lane in lane_count:
				var other_base: PackedByteArray = baseline[other_lane]
				var other_local: PackedByteArray = local[other_lane]
				var other_external: PackedByteArray = external[other_lane]
				if index < other_base.size() and index < other_local.size() and index < other_external.size():
					cross_lane.append("%d/%d/%d" % [int(other_base[index]), int(other_local[index]), int(other_external[index])])
			parts.append("a:%d:%d|%d|%d|%d|ctx:%s" % [lane, index,
				int(baseline_bytes[index]), int(local_bytes[index]), int(external_bytes[index]), "|".join(cross_lane)])
		"object", "object_delete", "object_position", "object_orientation":
			var text := String(key)
			var suffix := ""
			if kind == "object_delete":
				suffix = ":delete"
			elif kind == "object_position":
				suffix = ":position"
			elif kind == "object_orientation":
				suffix = ":orientation"
			var pid := _native_pid(text, suffix)
			if pid < 0:
				return ""
			var baseline: Dictionary = plan_data.get("objectBaseline", {})
			var local: Dictionary = plan_data.get("objectLocal", {})
			var external: Dictionary = plan_data.get("objectExternal", {})
			var local_deleted: Dictionary = plan_data.get("objectLocalDeleted", {})
			var external_deleted: Dictionary = plan_data.get("objectExternalDeleted", {})
			var baseline_identity: Dictionary = plan_data.get("objectBaselineIdentity", {})
			var local_identity: Dictionary = plan_data.get("objectLocalIdentity", {})
			var external_identity: Dictionary = plan_data.get("objectExternalIdentity", {})
			var local_label: Dictionary = plan_data.get("objectLabelLocal", {})
			var local_odf: Dictionary = plan_data.get("objectOdfLocal", {})
			var additions: Dictionary = plan_data.get("objectAdditionTemplates", {})
			parts.append("o:%d:%s|%s|%s|%s|%s|%s|id:%s|%s|%s|ll:%s|lo:%s|ad:%s" % [pid, suffix,
				_exact_signature_value(baseline.get(pid)), _exact_signature_value(local.get(pid)), _exact_signature_value(external.get(pid)),
				_exact_signature_value(local_deleted.get(pid, false)), _exact_signature_value(external_deleted.get(pid, false)),
				String(baseline_identity.get(pid, "")), String(local_identity.get(pid, "")), String(external_identity.get(pid, "")),
				_exact_signature_value(local_label.get(pid, null)), _exact_signature_value(local_odf.get(pid, null)),
				_exact_signature_value(additions.get(pid, null))])
		"path":
			var path_id := _native_pid(String(key), ":points")
			if path_id < 0:
				return ""
			var baseline: Dictionary = plan_data.get("pathBaseline", {})
			var local: Dictionary = plan_data.get("pathLocal", {})
			var external: Dictionary = plan_data.get("pathExternal", {})
			var names: Dictionary = plan_data.get("pathNames", {})
			parts.append("p:%d|%s|%s|%s|n:%s" % [path_id,
				_exact_signature_value(baseline.get(path_id)), _exact_signature_value(local.get(path_id)),
				_exact_signature_value(external.get(path_id)), String(names.get(path_id, ""))])
		_:
			return ""
	return "|".join(parts)


func _capture_decision_stamps() -> Dictionary:
	var captured := {}
	if decisions.is_empty() or plan.is_empty():
		return captured
	for key: Variant in decisions:
		var signature := _decision_signature(plan, key)
		if signature.is_empty():
			continue
		captured[key] = {"signature": signature, "side": String(decisions[key])}
	return captured


## Replays preserved choices through the ordinary decision path so region,
## block and overlay counters stay consistent with the rebuilt plan.
func _restore_decision_stamps(captured: Dictionary) -> int:
	var restored := 0
	for key: Variant in captured:
		if not conflict_set.has(key):
			continue
		var entry: Dictionary = captured[key]
		if _decision_signature(plan, key) != String(entry["signature"]):
			continue
		if _apply_decision(key, String(entry["side"])):
			restored += 1
	return restored


func _decide(side: String) -> void:
	if cursor < 0 or cursor >= active_keys.size():
		return
	var key: Variant = active_keys[cursor]
	if not _set_decision(key, side):
		return
	var next := _seek(active_keys, cursor, 1, active_undecided > 0)
	if next >= 0:
		cursor = next
		focus_sample.emit(_key_sample_index(active_keys[cursor]))
	_sync_region_cursor()
	_update_detail()
	_update_controls()


func _set_decision(key: Variant, side: String) -> bool:
	return _apply_decision(key, side)


## Keeps the active-filter and per-region undecided counts incremental so a
## decision never rescans the conflict list. Overwriting a decision changes no
## count; the caller must only invoke this for a genuinely new or removed key.
func _mark_decided(key: Variant, added: bool) -> void:
	if active_position.has(key):
		active_undecided += (-1 if added else 1)
	if selection_key_set.has(key):
		selection_decided = maxi(selection_decided + (1 if added else -1), 0)
	var kind := _key_kind(key)
	if kind == "height" or kind == "colour":
		var sample := _key_sample_index(key)
		var region_id := int((colour_region_of if kind == "colour" else height_region_of).get(sample, -1))
		if region_id < 0:
			return
		if kind == "colour":
			if region_id < colour_decided_counts.size():
				colour_decided_counts[region_id] += (1 if added else -1)
		elif region_id < height_decided_counts.size():
			height_decided_counts[region_id] += (1 if added else -1)
		return
	if kind == "tile" or kind == "weight":
		var block := _sample_block(_key_sample_index(key))
		var material_region := int((tile_region_of if kind == "tile" else coverage_region_of).get(block, -1))
		if material_region < 0:
			return
		var counts: PackedInt32Array = tile_decided_counts if kind == "tile" else coverage_decided_counts
		if material_region < counts.size():
			counts[material_region] += (1 if added else -1)


## A region may contain a mixture of local and external choices; the heatmap
## needs the split, not only the total, to distinguish resolved sides.
func _adjust_region_side(key: Variant, side: String, delta: int) -> void:
	var kind := _key_kind(key)
	if kind == "tile" or kind == "weight":
		var block := _sample_block(_key_sample_index(key))
		var material_region := int((tile_region_of if kind == "tile" else coverage_region_of).get(block, -1))
		if material_region < 0:
			return
		var local_counts: PackedInt32Array = tile_local_counts if kind == "tile" else coverage_local_counts
		var external_counts: PackedInt32Array = tile_external_counts if kind == "tile" else coverage_external_counts
		if side == "local" and material_region < local_counts.size():
			local_counts[material_region] = maxi(local_counts[material_region] + delta, 0)
		elif material_region < external_counts.size():
			external_counts[material_region] = maxi(external_counts[material_region] + delta, 0)
		return
	if kind != "height" and kind != "colour":
		return
	var sample := _key_sample_index(key)
	var region_id := int((colour_region_of if kind == "colour" else height_region_of).get(sample, -1))
	if region_id < 0:
		return
	if kind == "colour":
		if region_id < colour_local_counts.size():
			if side == "local":
				colour_local_counts[region_id] = maxi(colour_local_counts[region_id] + delta, 0)
			else:
				colour_external_counts[region_id] = maxi(colour_external_counts[region_id] + delta, 0)
	elif region_id < height_local_counts.size():
		if side == "local":
			height_local_counts[region_id] = maxi(height_local_counts[region_id] + delta, 0)
		else:
			height_external_counts[region_id] = maxi(height_external_counts[region_id] + delta, 0)


## Block-level status is what the Top View draws. The delta is queued and sent
## once per user action, so one selection-wide decision still emits one update.
func _adjust_block_side(key: Variant, side: String, delta: int) -> void:
	var kind := _key_kind(key)
	var material := kind == "tile" or kind == "weight"
	if not material and kind != "height" and kind != "colour":
		return
	var block := _sample_block(_key_sample_index(key))
	if block < 0:
		return
	var local_map: Dictionary = material_block_local if material else (colour_block_local if kind == "colour" else height_block_local)
	var external_map: Dictionary = material_block_external if material else (colour_block_external if kind == "colour" else height_block_external)
	if side == "local":
		local_map[block] = maxi(int(local_map.get(block, 0)) + delta, 0)
	else:
		external_map[block] = maxi(int(external_map.get(block, 0)) + delta, 0)
	var prefix := "m" if material else ("c" if kind == "colour" else "h")
	var pending_key := "%s:%d" % [prefix, block]
	var pair: Array = overlay_pending.get(pending_key, [0, 0])
	if side == "local":
		pair[0] = int(pair[0]) + delta
	else:
		pair[1] = int(pair[1]) + delta
	overlay_pending[pending_key] = pair


## Single decision entry point: keeps the region counters, block counters,
## active-filter count and selection count consistent for new choices, changed
## sides and removals.
func _apply_decision(key: Variant, side: String) -> bool:
	if not conflict_set.has(key) or (side != "local" and side != "external"):
		return false
	var old := String(decisions.get(key, ""))
	if old == side:
		return true
	if old.is_empty():
		decisions[key] = side
		_mark_decided(key, true)
		_adjust_region_side(key, side, 1)
		_adjust_block_side(key, side, 1)
	else:
		decisions[key] = side
		_adjust_region_side(key, old, -1)
		_adjust_region_side(key, side, 1)
		_adjust_block_side(key, old, -1)
		_adjust_block_side(key, side, 1)
	return true


func _erase_decision(key: Variant) -> bool:
	var old := String(decisions.get(key, ""))
	if old.is_empty():
		return false
	decisions.erase(key)
	_adjust_region_side(key, old, -1)
	_adjust_block_side(key, old, -1)
	_mark_decided(key, false)
	return true


func _flush_overlay_deltas() -> void:
	if overlay_pending.is_empty():
		return
	var height := {}
	var colour := {}
	var material := {}
	for pending_key in overlay_pending:
		var key := String(pending_key)
		var pair: Array = overlay_pending[pending_key]
		var target := height
		if key.begins_with("c:"):
			target = colour
		elif key.begins_with("m:"):
			target = material
		target[int(key.substr(2))] = pair
	overlay_pending.clear()
	overlay_delta.emit({"height": height, "colour": colour, "material": material})


func _region_decided_count(kind: String, region_id: int) -> int:
	if region_id < 0:
		return 0
	var counts: PackedInt32Array = PackedInt32Array()
	match kind:
		"height":
			counts = height_decided_counts
		"colour":
			counts = colour_decided_counts
		"tile":
			counts = tile_decided_counts
		"coverage":
			counts = coverage_decided_counts
	return int(counts[region_id]) if region_id < counts.size() else 0


func _region_unresolved(at: int) -> int:
	if at < 0 or at >= active_regions.size():
		return 0
	var entry: Dictionary = active_regions[at]
	return _region_keys(at).size() - _region_decided_count(String(entry["kind"]), int(entry["id"]))


## Builds per-region conflict buckets from the plan's parallel mapping. Region
## ids come from the core and are deterministic (ascending native block order),
## so bucket order never depends on dictionary iteration.
func _rebuild_region_index() -> void:
	height_keys_by_region.clear()
	colour_keys_by_region.clear()
	height_region_of.clear()
	colour_region_of.clear()
	height_block_totals.clear()
	colour_block_totals.clear()
	var height_regions: PackedInt32Array = plan.get("heightConflictRegion", PackedInt32Array())
	for offset in conflicts.size():
		var sample := int(conflicts[offset])
		var region_id := int(height_regions[offset]) if offset < height_regions.size() else 0
		while height_keys_by_region.size() <= region_id:
			height_keys_by_region.append([])
		(height_keys_by_region[region_id] as Array).append(sample)
		height_region_of[sample] = region_id
		var height_block := _sample_block(sample)
		height_block_totals[height_block] = int(height_block_totals.get(height_block, 0)) + 1
	var colour_regions: PackedInt32Array = plan.get("colourConflictRegion", PackedInt32Array())
	for offset in colour_conflicts.size():
		var sample := int(colour_conflicts[offset])
		var region_id := int(colour_regions[offset]) if offset < colour_regions.size() else 0
		while colour_keys_by_region.size() <= region_id:
			colour_keys_by_region.append([])
		(colour_keys_by_region[region_id] as Array).append("c:%d" % sample)
		colour_region_of[sample] = region_id
		var colour_block := _sample_block(sample)
		colour_block_totals[colour_block] = int(colour_block_totals.get(colour_block, 0)) + 1
	var tile_regions: PackedInt32Array = plan.get("tileConflictRegion", PackedInt32Array())
	for offset in tile_conflicts.size():
		var tile_key := String(tile_conflicts[offset])
		var tile_region := int(tile_regions[offset]) if offset < tile_regions.size() else 0
		while tile_keys_by_region.size() <= tile_region:
			tile_keys_by_region.append([])
		(tile_keys_by_region[tile_region] as Array).append(tile_key)
		var tile_block := _sample_block(_key_sample_index(tile_key))
		tile_region_of[tile_block] = tile_region
		material_block_totals[tile_block] = int(material_block_totals.get(tile_block, 0)) + 1
	var coverage_regions: PackedInt32Array = plan.get("coverageConflictRegion", PackedInt32Array())
	for offset in weight_conflicts.size():
		var coverage_key := String(weight_conflicts[offset])
		var coverage_region := int(coverage_regions[offset]) if offset < coverage_regions.size() else 0
		while coverage_keys_by_region.size() <= coverage_region:
			coverage_keys_by_region.append([])
		(coverage_keys_by_region[coverage_region] as Array).append(coverage_key)
		var coverage_block := _sample_block(_key_sample_index(coverage_key))
		coverage_region_of[coverage_block] = coverage_region
		material_block_totals[coverage_block] = int(material_block_totals.get(coverage_block, 0)) + 1
	height_decided_counts.resize(height_keys_by_region.size())
	colour_decided_counts.resize(colour_keys_by_region.size())
	tile_decided_counts.resize(tile_keys_by_region.size())
	coverage_decided_counts.resize(coverage_keys_by_region.size())
	height_local_counts.resize(height_keys_by_region.size())
	height_external_counts.resize(height_keys_by_region.size())
	colour_local_counts.resize(colour_keys_by_region.size())
	colour_external_counts.resize(colour_keys_by_region.size())
	tile_local_counts.resize(tile_keys_by_region.size())
	tile_external_counts.resize(tile_keys_by_region.size())
	coverage_local_counts.resize(coverage_keys_by_region.size())
	coverage_external_counts.resize(coverage_keys_by_region.size())
	_rebuild_active()


## The category filter governs conflict navigation, region navigation and
## region-scoped decisions. "Both" keeps height regions then colour regions;
## regions are always single-category, so a region action can never silently
## resolve the other category.
func _rebuild_active() -> void:
	active_keys.clear()
	active_position.clear()
	active_regions.clear()
	height_region_at.clear()
	colour_region_at.clear()
	if category_filter == 0 or category_filter == 1:
		for region_id in height_keys_by_region.size():
			height_region_at[region_id] = active_regions.size()
			active_regions.append({"kind": "height", "id": region_id})
	if category_filter == 0 or category_filter == 2:
		for region_id in colour_keys_by_region.size():
			colour_region_at[region_id] = active_regions.size()
			active_regions.append({"kind": "colour", "id": region_id})
	if category_filter == 0 or category_filter == 3:
		for region_id in tile_keys_by_region.size():
			tile_region_at[region_id] = active_regions.size()
			active_regions.append({"kind": "tile", "id": region_id})
		for region_id in coverage_keys_by_region.size():
			coverage_region_at[region_id] = active_regions.size()
			active_regions.append({"kind": "coverage", "id": region_id})
	if category_filter == 0:
		for key: Variant in conflict_keys:
			active_position[key] = active_keys.size()
			active_keys.append(key)
	elif category_filter == 3:
		for key: String in tile_conflicts:
			active_position[key] = active_keys.size()
			active_keys.append(key)
		for key: String in weight_conflicts:
			active_position[key] = active_keys.size()
			active_keys.append(key)
	elif category_filter == 4:
		for key: String in object_conflicts:
			active_position[key] = active_keys.size()
			active_keys.append(key)
		for key: String in path_conflicts:
			active_position[key] = active_keys.size()
			active_keys.append(key)
	else:
		var buckets: Array = height_keys_by_region if category_filter == 1 else colour_keys_by_region
		for bucket: Array in buckets:
			for key: Variant in bucket:
				active_position[key] = active_keys.size()
				active_keys.append(key)
	active_undecided = active_keys.size()
	for key: Variant in active_keys:
		if decisions.has(key):
			active_undecided -= 1
	_rebuild_selection_membership()


func _on_category_filter(index: int) -> void:
	category_filter = index
	_rebuild_active()
	cursor = 0 if not active_keys.is_empty() else -1
	region_cursor = -1
	_sync_region_cursor()
	_update_detail()
	_update_controls()
	_emit_overlay_selection()
	_emit_overlay_settings()


func _region_keys(at: int) -> Array:
	if at < 0 or at >= active_regions.size():
		return []
	var entry: Dictionary = active_regions[at]
	var region_id := int(entry["id"])
	var buckets: Array = []
	match String(entry["kind"]):
		"height":
			buckets = height_keys_by_region
		"colour":
			buckets = colour_keys_by_region
		"tile":
			buckets = tile_keys_by_region
		"coverage":
			buckets = coverage_keys_by_region
	if region_id < 0 or region_id >= buckets.size():
		return []
	return buckets[region_id]


func _sync_region_cursor() -> void:
	region_cursor = -1
	if cursor < 0 or cursor >= active_keys.size():
		return
	var key: Variant = active_keys[cursor]
	var kind := _key_kind(key)
	var region_id := -1
	var region_at: Dictionary = {}
	match kind:
		"height":
			region_id = int(height_region_of.get(int(key), -1))
			region_at = height_region_at
		"colour":
			region_id = int(colour_region_of.get(_key_sample_index(key), -1))
			region_at = colour_region_at
		"tile":
			region_id = int(tile_region_of.get(_sample_block(_key_sample_index(key)), -1))
			region_at = tile_region_at
		"weight":
			region_id = int(coverage_region_of.get(_sample_block(_key_sample_index(key)), -1))
			region_at = coverage_region_at
		_:
			return
	if region_id < 0:
		return
	region_cursor = int(region_at.get(region_id, -1))


## Walks regions in deterministic plan order. It prefers a region that still has
## an undecided conflict in the active category and falls back to review order
## once everything is decided.
func _region_step(direction: int) -> void:
	if active_regions.is_empty():
		return
	var total := active_regions.size()
	var chosen := -1
	for offset in range(1, total + 1):
		var probe := wrapi(region_cursor + direction * offset, 0, total)
		if _region_unresolved(probe) > 0:
			chosen = probe
			break
	if chosen < 0:
		for offset in range(1, total + 1):
			var probe := wrapi(region_cursor + direction * offset, 0, total)
			if not _region_keys(probe).is_empty():
				chosen = probe
				break
	if chosen < 0:
		return
	region_cursor = chosen
	var keys: Array = _region_keys(chosen)
	var target: Variant = keys[0]
	for key: Variant in keys:
		if not decisions.has(key):
			target = key
			break
	var position := int(active_position.get(target, 0))
	if position < 0 or position >= active_keys.size():
		return
	cursor = position
	_update_detail()
	_update_controls()
	focus_sample.emit(_key_sample_index(target))


## Region-scoped decision. `remaining_only` is the Resolve Remaining contract
## applied to one region: earlier choices survive unless all was asked for.
func _region_decide(side: String, remaining_only: bool) -> void:
	if side != "local" and side != "external":
		return
	var keys: Array = _region_keys(region_cursor)
	if keys.is_empty():
		return
	for key: Variant in keys:
		if remaining_only and decisions.has(key):
			continue
		_apply_decision(key, side)
	_update_detail()
	_update_controls()


func _region_reset() -> void:
	var keys: Array = _region_keys(region_cursor)
	if keys.is_empty():
		return
	for key: Variant in keys:
		_erase_decision(key)
	_update_detail()
	_update_controls()


## Resolve only the conflicts that still lack a decision. A conflict the user
## already decided, manually or in an earlier bulk operation, keeps its choice.
func _decide_remaining(side: String) -> void:
	if conflict_keys.is_empty() or (side != "local" and side != "external"):
		return
	for key: Variant in conflict_keys:
		if not decisions.has(key):
			_apply_decision(key, side)
	_update_detail()
	_update_controls()


## Explicit replace-all: every conflict receives the chosen side, including ones
## the user decided earlier. This is deliberately distinct from Resolve
## Remaining so a bulk action never silently overwrites a manual choice.
func _decide_all(side: String) -> void:
	if conflict_keys.is_empty() or (side != "local" and side != "external"):
		return
	for key: Variant in conflict_keys:
		_apply_decision(key, side)
	_update_detail()
	_update_controls()


func _reset_all_decisions() -> void:
	for key: Variant in decisions.keys():
		_erase_decision(key)
	cursor = 0 if not active_keys.is_empty() else -1
	_sync_region_cursor()
	_update_detail()
	_update_controls()


static func _format_transform(value: Transform3D) -> String:
	return "(%.1f, %.1f, %.1f)" % [value.origin.x, value.origin.y, value.origin.z]


func _update_detail() -> void:
	if cursor < 0 or cursor >= active_keys.size():
		detail.text = ""
		decision_label.text = ""
		region_label.text = ""
		return
	var key: Variant = active_keys[cursor]
	var dimensions: Vector2i = plan.get("terrainDimensions", Vector2i.ZERO)
	var kind := _key_kind(key)
	var current := String(decisions.get(key, ""))
	var current_text := "undecided" if current.is_empty() else ("keep local" if current == "local" else "take external")
	if kind == "tile":
		var text := String(key)
		var colon := text.find(":")
		var lane := text.substr(1, colon - 1).to_int()
		var block := text.substr(colon + 1).to_int()
		var columns: int = maxi(dimensions.x / maxi(Terrain.BLOCK, 1), 1)
		var block_point := Vector2i((block % columns) * Terrain.BLOCK, (block / columns) * Terrain.BLOCK)
		var shift := lane * 4
		var baseline_words: PackedInt32Array = plan.get("tileBaseline", PackedInt32Array())
		var local_words: PackedInt32Array = plan.get("tileLocal", PackedInt32Array())
		var external_words: PackedInt32Array = plan.get("tileExternal", PackedInt32Array())
		var original_nibble := (int(baseline_words[block]) >> shift) & 15 if block < baseline_words.size() else 0
		var local_nibble := (int(local_words[block]) >> shift) & 15 if block < local_words.size() else 0
		var external_nibble := (int(external_words[block]) >> shift) & 15 if block < external_words.size() else 0
		detail.text = "Texture lane conflict %d of %d — native block %d at (%d, %d), lane %d\nOriginal id %d · Local id %d · External id %d" % [
			cursor + 1, active_keys.size(), block, block_point.x, block_point.y, lane,
			original_nibble, local_nibble, external_nibble]
	elif kind == "weight":
		var text := String(key)
		var colon := text.find(":")
		var lane := text.substr(1, colon - 1).to_int()
		var index := text.substr(colon + 1).to_int()
		var point := Vector2i(index % maxi(dimensions.x, 1), index / maxi(dimensions.x, 1))
		var baseline_lanes: Array = plan.get("weightBaseline", [])
		var local_lanes: Array = plan.get("weightLocal", [])
		var external_lanes: Array = plan.get("weightExternal", [])
		var lane_index := lane - 1
		var original_value := int((baseline_lanes[lane_index] as PackedByteArray)[index]) if lane_index < baseline_lanes.size() and index < (baseline_lanes[lane_index] as PackedByteArray).size() else 0
		var local_value := int((local_lanes[lane_index] as PackedByteArray)[index]) if lane_index < local_lanes.size() and index < (local_lanes[lane_index] as PackedByteArray).size() else 0
		var external_value := int((external_lanes[lane_index] as PackedByteArray)[index]) if lane_index < external_lanes.size() and index < (external_lanes[lane_index] as PackedByteArray).size() else 0
		detail.text = "Coverage conflict %d of %d — sample (%d, %d), index %d, lane %d\nOriginal %d · Local %d · External %d" % [
			cursor + 1, active_keys.size(), point.x, point.y, index, lane,
			original_value, local_value, external_value]
	elif kind == "object" or kind == "object_delete" or kind == "object_position" or kind == "object_orientation":
		var object_key := String(key)
		var pid := _object_pid(object_key)
		var odf: String = String((plan.get("objectOdf", {}) as Dictionary).get(pid, ""))
		var baseline_xf: Transform3D = (plan.get("objectBaseline", {}) as Dictionary).get(pid, Transform3D())
		var local_xf: Transform3D = (plan.get("objectLocal", {}) as Dictionary).get(pid, baseline_xf)
		var external_xf: Transform3D = (plan.get("objectExternal", {}) as Dictionary).get(pid, baseline_xf)
		var local_deleted: bool = (plan.get("objectLocalDeleted", {}) as Dictionary).has(pid)
		var external_deleted: bool = (plan.get("objectExternalDeleted", {}) as Dictionary).has(pid)
		var local_text := "deleted" if local_deleted else _format_transform(local_xf)
		var external_text := "deleted" if external_deleted else _format_transform(external_xf)
		var field_label := "transform"
		if kind == "object_delete":
			field_label = "deletion"
		elif kind == "object_position":
			field_label = "position"
		elif kind == "object_orientation":
			field_label = "orientation"
		detail.text = "Object %s conflict %d of %d — pointer id %d (%s)\nOriginal %s\nLocal %s · External %s" % [
			field_label, cursor + 1, active_keys.size(), pid, odf,
			_format_transform(baseline_xf), local_text, external_text]
	elif kind == "path":
		var path_id := _native_pid(String(key), ":points")
		var path_name := String((plan.get("pathNames", {}) as Dictionary).get(path_id, ""))
		var baseline_points: Array = (plan.get("pathBaseline", {}) as Dictionary).get(path_id, [])
		var local_points: Array = (plan.get("pathLocal", {}) as Dictionary).get(path_id, [])
		var external_points: Array = (plan.get("pathExternal", {}) as Dictionary).get(path_id, [])
		detail.text = "Path %s conflict %d of %d — path id %d, %d original point(s)\nLocal %d point(s) · External %d point(s); the whole sequence is one semantic unit" % [
			path_name, cursor + 1, active_keys.size(), path_id,
			baseline_points.size(), local_points.size(), external_points.size()]
	else:
		var index := _key_sample_index(key)
		var point := Vector2i(index % maxi(dimensions.x, 1), index / maxi(dimensions.x, 1))
		if kind == "height":
			var original_values: PackedFloat32Array = plan.get("baselineHeights", PackedFloat32Array())
			var local_values: PackedFloat32Array = plan.get("localHeights", PackedFloat32Array())
			var external_values: PackedFloat32Array = plan.get("externalHeights", PackedFloat32Array())
			var original: float = float(original_values[index])
			var local: float = float(local_values[index])
			var foreign: float = float(external_values[index])
			detail.text = "Height conflict %d of %d — sample (%d, %d), index %d\nOriginal %.4f m · Local %.4f m · External %.4f m" % [
				cursor + 1, active_keys.size(), point.x, point.y, index, original, local, foreign]
		else:
			var original_colors: PackedInt32Array = plan.get("baselineColors", PackedInt32Array())
			var local_colors: PackedInt32Array = plan.get("localColors", PackedInt32Array())
			var external_colors: PackedInt32Array = plan.get("externalColors", PackedInt32Array())
			detail.text = "Colour conflict %d of %d — sample (%d, %d), index %d\nOriginal #%06X · Local #%06X · External #%06X" % [
				cursor + 1, active_keys.size(), point.x, point.y, index,
				int(original_colors[index]), int(local_colors[index]), int(external_colors[index])]
	region_label.text = _region_summary()
	decision_label.text = "Decisions: %d of %d · this conflict: %s" % [decisions.size(), conflict_keys.size(), current_text]


func _region_summary() -> String:
	if region_cursor < 0 or region_cursor >= active_regions.size():
		return ""
	var entry: Dictionary = active_regions[region_cursor]
	var kind := String(entry["kind"])
	var keys: Array = _region_keys(region_cursor)
	var label := "Height"
	var total_regions := height_keys_by_region.size()
	match kind:
		"colour":
			label = "Colour"
			total_regions = colour_keys_by_region.size()
		"tile":
			label = "Texture lane"
			total_regions = tile_keys_by_region.size()
		"coverage":
			label = "Coverage"
			total_regions = coverage_keys_by_region.size()
	return "%s region %d of %d — %d conflicts, %d unresolved" % [
		label, int(entry["id"]) + 1, total_regions, keys.size(), _region_unresolved(region_cursor)]


## Every rectangle that ends with no selection publishes that fact through one
## path: controls refresh and the Top View receives an explicit empty selection,
## so an invalid, empty or off-map rectangle can never leave the previous
## outline behind.
func _finish_empty_selection(status: Dictionary) -> Dictionary:
	_update_controls()
	_emit_overlay_selection()
	return status


## Maps a viewport sample rectangle to the merge selection. `category` uses the
## dialog filter numbering (0 both, 1 height, 2 colour; -1 is also both) and is
## captured with the selection; a later category change only narrows the active
## scope, never the stored membership. `mode` is "regions" (whole connected
## conflict region touched by the rectangle), "blocks" (only the native 16x16
## blocks the rectangle intersects) or "samples" (only conflicts whose sample
## lies inside the rectangle). The rectangle is intersected with the map first:
## an empty or fully off-map rectangle clears the selection instead of clamping
## onto an arbitrary map edge.
func select_regions_in_rect(sample_rect: Rect2i, category: int = -1, mode: String = "regions") -> Dictionary:
	_clear_selection()
	selection_mode = mode if mode in ["regions", "blocks", "samples"] else "regions"
	last_selection_rect = Rect2i()
	last_selection_category = -1
	var empty := {"heightRegions": 0, "colourRegions": 0, "materialRegions": 0,
		"heightBlocks": 0, "colourBlocks": 0, "materialBlocks": 0, "conflicts": 0, "mode": selection_mode}
	var dims: Vector2i = plan.get("terrainDimensions", Vector2i.ZERO)
	if plan.is_empty() or not bool(plan.get("ok", false)) or dims.x <= 0 or dims.y <= 0:
		return _finish_empty_selection(empty)
	if sample_rect.size.x <= 0 or sample_rect.size.y <= 0:
		return _finish_empty_selection(empty)
	var far := sample_rect.position + sample_rect.size
	if far.x <= 0 or far.y <= 0 or sample_rect.position.x >= dims.x or sample_rect.position.y >= dims.y:
		return _finish_empty_selection(empty)
	var low := sample_rect.position.clamp(Vector2i.ZERO, dims - Vector2i.ONE)
	var high := (far - Vector2i.ONE).clamp(Vector2i.ZERO, dims - Vector2i.ONE)
	if high.x < low.x or high.y < low.y:
		return _finish_empty_selection(empty)
	last_selection_rect = Rect2i(low, high - low + Vector2i.ONE)
	last_selection_category = category if category in [-1, 0, 1, 2, 3, 4] else -1
	if last_selection_category == 4:
		# Object/path conflicts are point identities, not spatial regions; the
		# rectangle control is disabled in that category and never silently turns
		# into an unrelated terrain selection.
		_rebuild_selection_membership()
		return _finish_empty_selection(empty)
	selection_rect = last_selection_rect
	var block: int = maxi(Terrain.BLOCK, 1)
	var bx0 := low.x / block
	var bx1 := high.x / block
	var bz0 := low.y / block
	var bz1 := high.y / block
	var columns: int = maxi(dims.x / block, 1)
	if selection_mode == "blocks":
		for bz in range(bz0, bz1 + 1):
			for bx in range(bx0, bx1 + 1):
				var block_id := bz * columns + bx
				if last_selection_category != 2 and last_selection_category != 3:
					selection_height_blocks[block_id] = true
				if last_selection_category != 1 and last_selection_category != 3:
					selection_colour_blocks[block_id] = true
				if last_selection_category != 1 and last_selection_category != 2:
					selection_material_blocks[block_id] = true
	elif selection_mode == "regions":
		if last_selection_category != 2 and last_selection_category != 3:
			_select_region_blocks(plan.get("heightRegions", []), columns, bx0, bx1, bz0, bz1, selection_height_regions)
		if last_selection_category != 1 and last_selection_category != 3:
			_select_region_blocks(plan.get("colourRegions", []), columns, bx0, bx1, bz0, bz1, selection_colour_regions)
		if last_selection_category != 1 and last_selection_category != 2:
			_select_region_blocks(plan.get("tileRegions", []), columns, bx0, bx1, bz0, bz1, selection_tile_regions)
			_select_region_blocks(plan.get("coverageRegions", []), columns, bx0, bx1, bz0, bz1, selection_coverage_regions)
	# "samples" membership comes from selection_rect during the indexed rebuild.
	_rebuild_selection_membership()
	_update_controls()
	_emit_overlay_selection()
	return {
		"heightRegions": selection_height_regions.size(),
		"colourRegions": selection_colour_regions.size(),
		"materialRegions": selection_tile_regions.size() + selection_coverage_regions.size(),
		"heightBlocks": selection_height_blocks.size(),
		"colourBlocks": selection_colour_blocks.size(),
		"materialBlocks": selection_material_blocks.size(),
		"conflicts": selection_total,
		"mode": selection_mode,
	}


func _select_region_blocks(regions: Array, columns: int, bx0: int, bx1: int, bz0: int, bz1: int, target: Dictionary) -> void:
	for region_v in regions:
		var region: Dictionary = region_v
		for block_v in region.get("blocks", []):
			var b := int(block_v)
			var bx := b % columns
			var bz := b / columns
			if bx >= bx0 and bx <= bx1 and bz >= bz0 and bz <= bz1:
				target[int(region.get("id", 0))] = true
				break


func _selection_includes_height() -> bool:
	return last_selection_category not in [2, 3] and category_filter not in [2, 3]


func _selection_includes_colour() -> bool:
	return last_selection_category not in [1, 3] and category_filter not in [1, 3]


func _selection_includes_material() -> bool:
	return last_selection_category not in [1, 2] and category_filter not in [1, 2]


func _has_selection() -> bool:
	if not selection_height_regions.is_empty() or not selection_colour_regions.is_empty():
		return true
	if not selection_tile_regions.is_empty() or not selection_coverage_regions.is_empty():
		return true
	if not selection_height_blocks.is_empty() or not selection_colour_blocks.is_empty():
		return true
	if not selection_material_blocks.is_empty():
		return true
	return selection_mode == "samples" and selection_rect.has_area()


func _clear_selection() -> void:
	selection_height_regions.clear()
	selection_colour_regions.clear()
	selection_tile_regions.clear()
	selection_coverage_regions.clear()
	selection_height_blocks.clear()
	selection_colour_blocks.clear()
	selection_material_blocks.clear()
	selection_rect = Rect2i()
	selection_keys.clear()
	selection_key_set.clear()
	selection_total = 0
	selection_decided = 0


## Materializes the current selection once. Individual decisions update only the
## O(1) selection_decided counter, so resolving N selected conflicts is O(N)
## total instead of O(N * selection) through repeated control refreshes.
func _rebuild_selection_membership() -> void:
	selection_keys.clear()
	selection_key_set.clear()
	selection_total = 0
	selection_decided = 0
	selection_rebuilds += 1
	if plan.is_empty() or not bool(plan.get("ok", false)) or not _has_selection():
		return
	match selection_mode:
		"blocks":
			if _selection_includes_height():
				for index in conflicts:
					selection_key_scans += 1
					if selection_height_blocks.has(_sample_block(int(index))):
						_add_selection_key(int(index))
			if _selection_includes_colour():
				for index in colour_conflicts:
					selection_key_scans += 1
					if selection_colour_blocks.has(_sample_block(int(index))):
						_add_selection_key("c:%d" % int(index))
			if _selection_includes_material():
				for raw_key in tile_conflicts:
					var tile_key := String(raw_key)
					selection_key_scans += 1
					if selection_material_blocks.has(_sample_block(_key_sample_index(tile_key))):
						_add_selection_key(tile_key)
				for raw_key in weight_conflicts:
					var coverage_key := String(raw_key)
					selection_key_scans += 1
					if selection_material_blocks.has(_sample_block(_key_sample_index(coverage_key))):
						_add_selection_key(coverage_key)
		"samples":
			if _selection_includes_height():
				for index in conflicts:
					selection_key_scans += 1
					if _sample_in_selection(int(index)):
						_add_selection_key(int(index))
			if _selection_includes_colour():
				for index in colour_conflicts:
					selection_key_scans += 1
					if _sample_in_selection(int(index)):
						_add_selection_key("c:%d" % int(index))
			if _selection_includes_material():
				for raw_key in tile_conflicts:
					var tile_key := String(raw_key)
					selection_key_scans += 1
					if _sample_in_selection(_key_sample_index(tile_key)):
						_add_selection_key(tile_key)
				for raw_key in weight_conflicts:
					var coverage_key := String(raw_key)
					selection_key_scans += 1
					if _sample_in_selection(_key_sample_index(coverage_key)):
						_add_selection_key(coverage_key)
		_:
			if _selection_includes_height():
				for height_region_v in selection_height_regions:
					var height_id := int(height_region_v)
					if height_id >= 0 and height_id < height_keys_by_region.size():
						var height_bucket: Array = height_keys_by_region[height_id]
						selection_key_scans += height_bucket.size()
						for key: Variant in height_bucket:
							_add_selection_key(key)
			if _selection_includes_colour():
				for colour_region_v in selection_colour_regions:
					var colour_id := int(colour_region_v)
					if colour_id >= 0 and colour_id < colour_keys_by_region.size():
						var colour_bucket: Array = colour_keys_by_region[colour_id]
						selection_key_scans += colour_bucket.size()
						for key: Variant in colour_bucket:
							_add_selection_key(key)
			if _selection_includes_material():
				for tile_region_v in selection_tile_regions:
					var tile_id := int(tile_region_v)
					if tile_id >= 0 and tile_id < tile_keys_by_region.size():
						var tile_bucket: Array = tile_keys_by_region[tile_id]
						selection_key_scans += tile_bucket.size()
						for key: Variant in tile_bucket:
							_add_selection_key(key)
				for coverage_region_v in selection_coverage_regions:
					var coverage_id := int(coverage_region_v)
					if coverage_id >= 0 and coverage_id < coverage_keys_by_region.size():
						var coverage_bucket: Array = coverage_keys_by_region[coverage_id]
						selection_key_scans += coverage_bucket.size()
						for key: Variant in coverage_bucket:
							_add_selection_key(key)
	selection_total = selection_keys.size()
	for key: Variant in selection_keys:
		if decisions.has(key):
			selection_decided += 1


func _add_selection_key(key: Variant) -> void:
	if selection_key_set.has(key):
		return
	selection_key_set[key] = true
	selection_keys.append(key)


func _sample_block(index: int) -> int:
	var dims: Vector2i = plan.get("terrainDimensions", Vector2i.ZERO)
	if dims.x <= 0:
		return -1
	var block: int = maxi(Terrain.BLOCK, 1)
	var columns: int = maxi(dims.x / block, 1)
	var point := Vector2i(index % dims.x, index / dims.x)
	return (point.y / block) * columns + point.x / block


func _sample_in_selection(index: int) -> bool:
	var dims: Vector2i = plan.get("terrainDimensions", Vector2i.ZERO)
	if dims.x <= 0:
		return false
	return selection_rect.has_point(Vector2i(index % dims.x, index / dims.x))


func _on_selection_mode_changed(index: int) -> void:
	var modes := ["regions", "blocks", "samples"]
	if index < 0 or index >= modes.size() or String(modes[index]) == selection_mode:
		return
	selection_mode = String(modes[index])
	var rect := last_selection_rect
	var category := last_selection_category
	if rect.has_area():
		select_regions_in_rect(rect, category, selection_mode)
	else:
		_rebuild_selection_membership()
		_update_controls()
		_emit_overlay_selection()


## Resolving the selection may iterate the affected keys once; it never rebuilds
## the selection array. `remaining_only` keeps every existing choice.
func _selection_decide(side: String, remaining_only: bool) -> void:
	if side != "local" and side != "external":
		return
	if selection_keys.is_empty():
		return
	for key: Variant in selection_keys:
		if remaining_only and decisions.has(key):
			continue
		_apply_decision(key, side)
	_update_detail()
	_update_controls()


func _selection_reset() -> void:
	if selection_keys.is_empty():
		return
	for key: Variant in selection_keys:
		_erase_decision(key)
	_update_detail()
	_update_controls()


## Clears only the viewport scope. Decisions already made stay intact.
func _selection_deselect() -> void:
	_clear_selection()
	last_selection_rect = Rect2i()
	last_selection_category = -1
	_update_controls()
	_emit_overlay_selection()


func _update_selection_label() -> void:
	if not _has_selection():
		selection_label.text = "No viewport selection. Select in Top View to scope decisions."
		return
	var scope := ""
	if selection_mode == "blocks":
		scope = "%d height + %d colour + %d material native block(s)" % [selection_height_blocks.size(), selection_colour_blocks.size(), selection_material_blocks.size()]
	elif selection_mode == "samples":
		scope = "exact rectangle %d x %d sample(s)" % [selection_rect.size.x, selection_rect.size.y]
	else:
		scope = "%d height + %d colour + %d material region(s)" % [selection_height_regions.size(), selection_colour_regions.size(), selection_tile_regions.size() + selection_coverage_regions.size()]
	var remaining := maxi(selection_total - selection_decided, 0)
	selection_label.text = "%s selected · %d conflict(s) in the active category · %d decided · %d undecided" % [
		scope, selection_total, selection_decided, remaining]


func _selection_status() -> Dictionary:
	var height_regions: Array = []
	for region_id_v in selection_height_regions:
		height_regions.append(int(region_id_v))
	var colour_regions: Array = []
	for region_id_v in selection_colour_regions:
		colour_regions.append(int(region_id_v))
	var tile_regions: Array = []
	for region_id_v in selection_tile_regions:
		tile_regions.append(int(region_id_v))
	var coverage_regions: Array = []
	for region_id_v in selection_coverage_regions:
		coverage_regions.append(int(region_id_v))
	var height_blocks: Array = []
	for block_v in selection_height_blocks:
		height_blocks.append(int(block_v))
	var colour_blocks: Array = []
	for block_v in selection_colour_blocks:
		colour_blocks.append(int(block_v))
	var material_blocks: Array = []
	for block_v in selection_material_blocks:
		material_blocks.append(int(block_v))
	return {
		"mode": selection_mode,
		"heightRegions": height_regions,
		"colourRegions": colour_regions,
		"tileRegions": tile_regions,
		"coverageRegions": coverage_regions,
		"heightBlocks": height_blocks,
		"colourBlocks": colour_blocks,
		"materialBlocks": material_blocks,
		"rect": selection_rect,
		"total": selection_total,
		"decided": selection_decided,
	}


func _emit_overlay_selection() -> void:
	overlay_selection.emit(_selection_status())


func _emit_overlay_settings() -> void:
	overlay_settings.emit({
		"visible": merge_overlay_visible,
		"opacity": merge_overlay_opacity,
		"category": category_filter,
	})


## One status snapshot per plan. Individual decisions travel as deltas, so the
## editor never rebuilds this dictionary while the user is resolving conflicts.
func _emit_overlay_reset() -> void:
	overlay_pending.clear()
	var status := {}
	if not plan.is_empty() and bool(plan.get("ok", false)):
		status = {
			"height": height_block_totals.duplicate(),
			"colour": colour_block_totals.duplicate(),
			"material": material_block_totals.duplicate(),
			"local": {"height": height_block_local.duplicate(), "colour": colour_block_local.duplicate(), "material": material_block_local.duplicate()},
			"external": {"height": height_block_external.duplicate(), "colour": colour_block_external.duplicate(), "material": material_block_external.duplicate()},
			"selection": _selection_status(),
			"visible": merge_overlay_visible,
			"opacity": merge_overlay_opacity,
			"category": category_filter,
		}
	overlay_reset.emit(status)


func _on_overlay_visibility(on: bool) -> void:
	merge_overlay_visible = on
	_emit_overlay_settings()


func _on_composed_visibility(on: bool) -> void:
	if on:
		_queue_composed_preview()
	else:
		composed_preview.emit({})


func _on_comparison_changed(index: int) -> void:
	match index:
		1:
			comparison_mode = "original"
		2:
			comparison_mode = "local"
		3:
			comparison_mode = "external"
		_:
			comparison_mode = "composed"
	_queue_composed_preview()


## Coalesces decision bursts into one composed array build per deferred frame.
func _queue_composed_preview() -> void:
	if _composed_queued:
		return
	_composed_queued = true
	call_deferred("_emit_composed_preview")


func _emit_composed_preview() -> void:
	_composed_queued = false
	if not is_inside_tree() or not composed_toggle.button_pressed or document == null or plan.is_empty() or not bool(plan.get("ok", false)):
		composed_preview.emit({})
		return
	composed_preview.emit(SemanticMerge.compose_visual(plan, decisions, comparison_mode))


func _on_overlay_opacity(value: float) -> void:
	merge_overlay_opacity = clampf(value, 0.05, 1.0)
	_emit_overlay_settings()


func _set_tip_state(button: Button, enabled: bool, reason: String) -> void:
	if not button.has_meta("base_tooltip"):
		button.set_meta("base_tooltip", button.tooltip_text)
	button.disabled = not enabled
	button.tooltip_text = String(button.get_meta("base_tooltip")) if enabled else reason


func _update_controls() -> void:
	_flush_overlay_deltas()
	_queue_composed_preview()
	var state := String(plan.get("state", "")) if not plan.is_empty() else ""
	var ready := not plan.is_empty() and bool(plan.get("ok", false)) \
		and state != SemanticMerge.STATE_UP_TO_DATE
	var undecided := maxi(conflict_keys.size() - decisions.size(), 0)
	var has_conflicts := not conflict_keys.is_empty()
	var region_undecided := _region_unresolved(region_cursor)
	var region_decided := false
	if region_cursor >= 0 and region_cursor < active_regions.size():
		var region_entry: Dictionary = active_regions[region_cursor]
		region_decided = _region_decided_count(String(region_entry["kind"]), int(region_entry["id"])) > 0
	get_ok_button().text = "Accept External Identity" if state == SemanticMerge.STATE_IDENTITY_ONLY else "Apply Merge"
	get_ok_button().disabled = not ready or undecided > 0
	var nav_reason := "Only one conflict is available in this category." if has_conflicts else "No conflicts available to navigate."
	_set_tip_state(prev_button, active_keys.size() > 1, nav_reason)
	_set_tip_state(next_button, active_keys.size() > 1, nav_reason)
	var cursor_reason := "Select a conflict to keep local or take external." if has_conflicts else "No conflict selected."
	_set_tip_state(local_button, cursor >= 0, cursor_reason)
	_set_tip_state(external_button, cursor >= 0, cursor_reason)
	remaining_local_button.disabled = not ready or undecided == 0
	remaining_external_button.disabled = not ready or undecided == 0
	bulk_local_button.disabled = not ready or not has_conflicts
	bulk_external_button.disabled = not ready or not has_conflicts
	reset_all_button.disabled = decisions.is_empty()
	recheck_button.disabled = document == null
	category_option.disabled = not has_conflicts
	region_prev_button.disabled = active_regions.size() <= 1
	region_next_button.disabled = active_regions.size() <= 1
	region_local_button.disabled = _region_keys(region_cursor).is_empty()
	region_external_button.disabled = _region_keys(region_cursor).is_empty()
	region_reset_button.disabled = not region_decided
	region_remaining_local_button.disabled = region_undecided == 0
	region_remaining_external_button.disabled = region_undecided == 0
	var selection_remaining := maxi(selection_total - selection_decided, 0)
	var spatial_scope := category_filter != 4
	select_region_button.disabled = not ready or not has_conflicts or not spatial_scope
	selection_mode_option.disabled = not has_conflicts or not spatial_scope
	selection_remaining_local_button.disabled = selection_remaining == 0
	selection_remaining_external_button.disabled = selection_remaining == 0
	selection_replace_local_button.disabled = selection_total == 0
	selection_replace_external_button.disabled = selection_total == 0
	selection_reset_button.disabled = selection_decided == 0
	selection_deselect_button.disabled = not _has_selection()
	_update_selection_label()
