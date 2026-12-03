extends ConfirmationDialog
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
## dialog closes so an obsolete document cannot be retained.

const SemanticMerge := preload("res://core/semantic_merge.gd")

signal applied(result: Dictionary)
signal focus_sample(index: int)

var document: Object
var plan: Dictionary = {}
var decisions: Dictionary = {}
var conflicts: Array = []
var colour_conflicts: Array = []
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


func _ready() -> void:
	if _built:
		return
	_built = true
	title = "Merge External Changes"
	min_size = Vector2i(780, 560)
	ok_button_text = "Apply Merge"
	dialog_hide_on_ok = false
	get_ok_button().disabled = true
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(780, 460)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	summary.bbcode_enabled = true
	summary.fit_content = false
	summary.scroll_active = false
	summary.custom_minimum_size = Vector2(620, 36)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(summary)
	counts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	counts.custom_minimum_size.x = 620
	counts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(counts)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.custom_minimum_size = Vector2(620, 54)
	root.add_child(detail)
	decision_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	decision_label.custom_minimum_size.x = 620
	decision_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(decision_label)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 4)
	prev_button.text = "◀ Previous Conflict"
	prev_button.pressed.connect(func(): _step(-1))
	nav.add_child(prev_button)
	next_button.text = "Next Conflict ▶"
	next_button.pressed.connect(func(): _step(1))
	nav.add_child(next_button)
	nav.add_child(Control.new())
	local_button.text = "Keep Local Here"
	local_button.pressed.connect(func(): _decide("local"))
	nav.add_child(local_button)
	external_button.text = "Take External Here"
	external_button.pressed.connect(func(): _decide("external"))
	nav.add_child(external_button)
	root.add_child(nav)
	var region_nav := HBoxContainer.new()
	region_nav.add_theme_constant_override("separation", 4)
	category_option.add_item("Both categories", 0)
	category_option.add_item("Height conflicts", 1)
	category_option.add_item("Colour conflicts", 2)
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
	recheck_button.tooltip_text = "Re-analyze the current document and disk version; conflict decisions are cleared"
	recheck_button.pressed.connect(func(): refresh())
	bottom.add_child(recheck_button)
	var hint := Label.new()
	hint.text = "Unchanged samples take the external value; local-only samples stay local. Every conflict needs an explicit side. Resolve Remaining keeps earlier choices; Replace All overwrites them."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 360
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(hint)
	root.add_child(bottom)
	confirmed.connect(_on_confirmed)
	canceled.connect(_on_canceled)
	visibility_changed.connect(_on_visibility_changed)
	# The preview is non-destructive, and the commit revalidates the exact
	# subject, so the dialog stays non-modal: the viewport remains inspectable
	# while conflicts are reviewed. A later edit makes Apply refuse as stale.
	exclusive = false
	_update_controls()


func begin(target: Object) -> void:
	document = target
	decisions.clear()
	cursor = -1
	refresh()
	popup_centered()


func refresh() -> void:
	decisions.clear()
	conflicts.clear()
	colour_conflicts.clear()
	conflict_keys.clear()
	conflict_set.clear()
	height_keys_by_region.clear()
	colour_keys_by_region.clear()
	height_region_of.clear()
	colour_region_of.clear()
	height_region_at.clear()
	colour_region_at.clear()
	active_keys.clear()
	active_position.clear()
	active_regions.clear()
	active_undecided = 0
	height_decided_counts = PackedInt32Array()
	colour_decided_counts = PackedInt32Array()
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
		return
	if not bool(plan.get("ok", false)):
		summary.text = "[color=#ff8a8a]%s[/color]" % String(plan.get("error", "The merge subject cannot be read."))
		counts.text = "Preview unavailable. The document and the disk version were not changed."
		detail.text = ""
		decision_label.text = ""
		_update_controls()
		return
	conflicts = plan.get("conflicts", [])
	colour_conflicts = plan.get("colourConflicts", [])
	conflict_keys.clear()
	for raw_index in conflicts:
		var height_key := int(raw_index)
		conflict_keys.append(height_key)
		conflict_set[height_key] = true
	for raw_index in colour_conflicts:
		var colour_key := "c:%d" % int(raw_index)
		conflict_keys.append(colour_key)
		conflict_set[colour_key] = true
	_rebuild_region_index()
	var state := String(plan.get("state", ""))
	if state == SemanticMerge.STATE_UP_TO_DATE:
		summary.text = "[b]Up to date.[/b] The external package has no terrain or colour change to merge."
	elif state == SemanticMerge.STATE_IDENTITY_ONLY:
		summary.text = "[b]External file identity only.[/b] The native bytes differ but every supported height, colour and protected material value is equivalent. Apply adopts the exact external file identity and keeps your local edits."
	elif state == SemanticMerge.STATE_CONFLICT:
		summary.text = "[b]%d height, %d colour conflict(s).[/b] Every conflict needs a local or external decision before Apply." % [conflicts.size(), colour_conflicts.size()]
	else:
		summary.text = "[b]Merge preview ready.[/b] Independent changes are accepted automatically."
	counts.text = "Heights: %d local-only · %d external-only · %d identical · %d conflicts  |  Colour: %d local-only · %d external-only · %d identical · %d conflicts  |  Regions: %d height · %d colour" % [
		int(plan.get("localOnly", 0)), int(plan.get("externalOnly", 0)), int(plan.get("converged", 0)), conflicts.size(),
		int(plan.get("colourLocalOnly", 0)), int(plan.get("colourExternalOnly", 0)),
		int(plan.get("colourConverged", 0)), colour_conflicts.size(),
		int(plan.get("heightRegionCount", 0)), int(plan.get("colourRegionCount", 0))]
	if not conflict_keys.is_empty():
		cursor = 0
	_sync_region_cursor()
	_update_detail()
	_update_controls()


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


func _on_canceled() -> void:
	# Cancel is the absence of a commit: nothing to roll back, nothing to save.
	_release_plan()


func _on_visibility_changed() -> void:
	if not visible:
		_release_plan()


## Drops the preview and its document reference. Called after Apply, Cancel, the
## window close button and any editor document switch, so a hidden dialog never
## keeps obsolete terrain arrays or a detached document alive.
func _release_plan() -> void:
	plan = {}
	conflicts.clear()
	colour_conflicts.clear()
	conflict_keys.clear()
	conflict_set.clear()
	height_keys_by_region.clear()
	colour_keys_by_region.clear()
	height_region_of.clear()
	colour_region_of.clear()
	height_region_at.clear()
	colour_region_at.clear()
	active_keys.clear()
	active_position.clear()
	active_regions.clear()
	active_undecided = 0
	height_decided_counts = PackedInt32Array()
	colour_decided_counts = PackedInt32Array()
	decisions.clear()
	cursor = -1
	region_cursor = -1
	region_label.text = ""
	document = null


## Editor hook: a document switch retires the preview before the old document
## can be replaced. The dialog stays closed until the next explicit open.
func reset() -> void:
	_release_plan()
	hide()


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


## A height conflict is keyed by its integer sample index; a colour conflict at
## the same sample is a separate decision keyed "c:<index>". Both categories
## keep the same local/external decision identity.
static func _key_sample_index(key: Variant) -> int:
	if key is String:
		return int(String(key).substr(2))
	return int(key)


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
	if side != "local" and side != "external":
		return false
	if not conflict_set.has(key):
		return false
	var existed := decisions.has(key)
	decisions[key] = side
	if not existed:
		_mark_decided(key, true)
	return true


## Keeps the active-filter and per-region undecided counts incremental so a
## decision never rescans the conflict list. Overwriting a decision changes no
## count; the caller must only invoke this for a genuinely new or removed key.
func _mark_decided(key: Variant, added: bool) -> void:
	if active_position.has(key):
		active_undecided += (-1 if added else 1)
	var kind := "colour" if key is String else "height"
	var sample := _key_sample_index(key)
	var region_id := int((colour_region_of if kind == "colour" else height_region_of).get(sample, -1))
	if region_id < 0:
		return
	if kind == "colour":
		if region_id < colour_decided_counts.size():
			colour_decided_counts[region_id] += (1 if added else -1)
	elif region_id < height_decided_counts.size():
		height_decided_counts[region_id] += (1 if added else -1)


func _region_decided_count(kind: String, region_id: int) -> int:
	if region_id < 0:
		return 0
	var counts: PackedInt32Array = height_decided_counts if kind == "height" else colour_decided_counts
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
	var height_regions: PackedInt32Array = plan.get("heightConflictRegion", PackedInt32Array())
	for offset in conflicts.size():
		var sample := int(conflicts[offset])
		var region_id := int(height_regions[offset]) if offset < height_regions.size() else 0
		while height_keys_by_region.size() <= region_id:
			height_keys_by_region.append([])
		(height_keys_by_region[region_id] as Array).append(sample)
		height_region_of[sample] = region_id
	var colour_regions: PackedInt32Array = plan.get("colourConflictRegion", PackedInt32Array())
	for offset in colour_conflicts.size():
		var sample := int(colour_conflicts[offset])
		var region_id := int(colour_regions[offset]) if offset < colour_regions.size() else 0
		while colour_keys_by_region.size() <= region_id:
			colour_keys_by_region.append([])
		(colour_keys_by_region[region_id] as Array).append("c:%d" % sample)
		colour_region_of[sample] = region_id
	height_decided_counts.resize(height_keys_by_region.size())
	colour_decided_counts.resize(colour_keys_by_region.size())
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
	if category_filter != 2:
		for region_id in height_keys_by_region.size():
			height_region_at[region_id] = active_regions.size()
			active_regions.append({"kind": "height", "id": region_id})
	if category_filter != 1:
		for region_id in colour_keys_by_region.size():
			colour_region_at[region_id] = active_regions.size()
			active_regions.append({"kind": "colour", "id": region_id})
	if category_filter == 0:
		for key: Variant in conflict_keys:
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


func _on_category_filter(index: int) -> void:
	category_filter = index
	_rebuild_active()
	cursor = 0 if not active_keys.is_empty() else -1
	region_cursor = -1
	_sync_region_cursor()
	_update_detail()
	_update_controls()


func _region_keys(at: int) -> Array:
	if at < 0 or at >= active_regions.size():
		return []
	var entry: Dictionary = active_regions[at]
	var region_id := int(entry["id"])
	var buckets: Array = height_keys_by_region if String(entry["kind"]) == "height" else colour_keys_by_region
	if region_id < 0 or region_id >= buckets.size():
		return []
	return buckets[region_id]


func _sync_region_cursor() -> void:
	region_cursor = -1
	if cursor < 0 or cursor >= active_keys.size():
		return
	var key: Variant = active_keys[cursor]
	var kind := "colour" if key is String else "height"
	var sample := _key_sample_index(key)
	var region_id := int((colour_region_of if kind == "colour" else height_region_of).get(sample, -1))
	if region_id < 0:
		return
	region_cursor = int((colour_region_at if kind == "colour" else height_region_at).get(region_id, -1))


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
		var existed := decisions.has(key)
		if not remaining_only or not existed:
			decisions[key] = side
			if not existed:
				_mark_decided(key, true)
	_update_detail()
	_update_controls()


func _region_reset() -> void:
	var keys: Array = _region_keys(region_cursor)
	if keys.is_empty():
		return
	for key: Variant in keys:
		if decisions.has(key):
			decisions.erase(key)
			_mark_decided(key, false)
	_update_detail()
	_update_controls()


## Resolve only the conflicts that still lack a decision. A conflict the user
## already decided, manually or in an earlier bulk operation, keeps its choice.
func _decide_remaining(side: String) -> void:
	if conflict_keys.is_empty() or (side != "local" and side != "external"):
		return
	for key: Variant in conflict_keys:
		if not decisions.has(key):
			decisions[key] = side
			_mark_decided(key, true)
	_update_detail()
	_update_controls()


## Explicit replace-all: every conflict receives the chosen side, including ones
## the user decided earlier. This is deliberately distinct from Resolve
## Remaining so a bulk action never silently overwrites a manual choice.
func _decide_all(side: String) -> void:
	if conflict_keys.is_empty() or (side != "local" and side != "external"):
		return
	for key: Variant in conflict_keys:
		if not decisions.has(key):
			_mark_decided(key, true)
		decisions[key] = side
	_update_detail()
	_update_controls()


func _reset_all_decisions() -> void:
	for key: Variant in decisions.keys():
		_mark_decided(key, false)
	decisions.clear()
	cursor = 0 if not active_keys.is_empty() else -1
	_sync_region_cursor()
	_update_detail()
	_update_controls()


func _update_detail() -> void:
	if cursor < 0 or cursor >= active_keys.size():
		detail.text = ""
		decision_label.text = ""
		region_label.text = ""
		return
	var key: Variant = active_keys[cursor]
	var index := _key_sample_index(key)
	var dimensions: Vector2i = plan.get("terrainDimensions", Vector2i.ZERO)
	var point := Vector2i(index % maxi(dimensions.x, 1), index / maxi(dimensions.x, 1))
	if key is int:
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
	var current := String(decisions.get(key, ""))
	var current_text := "undecided" if current.is_empty() else ("keep local" if current == "local" else "take external")
	decision_label.text = "Decisions: %d of %d · this conflict: %s" % [decisions.size(), conflict_keys.size(), current_text]


func _region_summary() -> String:
	if region_cursor < 0 or region_cursor >= active_regions.size():
		return ""
	var entry: Dictionary = active_regions[region_cursor]
	var kind := String(entry["kind"])
	var keys: Array = _region_keys(region_cursor)
	var total_regions := height_keys_by_region.size() if kind == "height" else colour_keys_by_region.size()
	return "%s region %d of %d — %d conflicts, %d unresolved" % [
		"Height" if kind == "height" else "Colour",
		int(entry["id"]) + 1, total_regions, keys.size(), _region_unresolved(region_cursor)]


func _update_controls() -> void:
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
	prev_button.disabled = active_keys.size() <= 1
	next_button.disabled = active_keys.size() <= 1
	local_button.disabled = cursor < 0
	external_button.disabled = cursor < 0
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
