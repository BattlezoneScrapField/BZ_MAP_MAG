extends ConfirmationDialog
## Production three-way terrain merge surface.
##
## Opens inside the editor as one purposeful dialog: it previews the exact merge
## plan, shows the independent and conflicting sample counts, lets the user walk
## conflicts and choose local or external for each, resolve only the remaining
## undecided conflicts, explicitly replace every decision, or reset them, then
## applies the result as a single undoable transaction. The dialog itself never
## mutates the document; the Apply path revalidates the previewed identities
## before committing. Conflict bookkeeping is indexed: membership, decided counts
## and next-unresolved navigation do not rescan the whole conflict array, and the
## plan is released as soon as the dialog closes so an obsolete document cannot be
## retained through a hidden dialog.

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
var bulk_local_button := Button.new()
var bulk_external_button := Button.new()
var reset_all_button := Button.new()


func _ready() -> void:
	if _built:
		return
	_built = true
	title = "Merge External Changes"
	min_size = Vector2i(640, 400)
	ok_button_text = "Apply Merge"
	dialog_hide_on_ok = false
	get_ok_button().disabled = true
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(640, 300)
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
	cursor = -1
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
	var state := String(plan.get("state", ""))
	if state == SemanticMerge.STATE_UP_TO_DATE:
		summary.text = "[b]Up to date.[/b] The external package has no terrain or colour change to merge."
	elif state == SemanticMerge.STATE_IDENTITY_ONLY:
		summary.text = "[b]External file identity only.[/b] The native bytes differ but every supported height, colour and protected material value is equivalent. Apply adopts the exact external file identity and keeps your local edits."
	elif state == SemanticMerge.STATE_CONFLICT:
		summary.text = "[b]%d height, %d colour conflict(s).[/b] Every conflict needs a local or external decision before Apply." % [conflicts.size(), colour_conflicts.size()]
	else:
		summary.text = "[b]Merge preview ready.[/b] Independent changes are accepted automatically."
	counts.text = "Heights: %d local-only · %d external-only · %d identical · %d conflicts  |  Colour: %d local-only · %d external-only · %d identical · %d conflicts" % [
		int(plan.get("localOnly", 0)), int(plan.get("externalOnly", 0)), int(plan.get("converged", 0)), conflicts.size(),
		int(plan.get("colourLocalOnly", 0)), int(plan.get("colourExternalOnly", 0)),
		int(plan.get("colourConverged", 0)), colour_conflicts.size()]
	if not conflict_keys.is_empty():
		cursor = 0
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
	decisions.clear()
	cursor = -1
	document = null


## Editor hook: a document switch retires the preview before the old document
## can be replaced. The dialog stays closed until the next explicit open.
func reset() -> void:
	_release_plan()
	hide()


func _step(delta: int) -> void:
	if conflict_keys.is_empty():
		return
	var unresolved_only := decisions.size() < conflict_keys.size()
	var target := _seek(cursor, delta, unresolved_only)
	if target < 0:
		return
	cursor = target
	_update_detail()
	_update_controls()
	focus_sample.emit(_key_sample_index(conflict_keys[cursor]))


## Nearest conflict position in `direction` that still needs a decision. Once
## every conflict is decided the navigation walks the full list for review.
func _seek(from: int, direction: int, unresolved_only: bool) -> int:
	var total := conflict_keys.size()
	for offset in range(1, total + 1):
		var probe := wrapi(from + direction * offset, 0, total)
		if not unresolved_only or not decisions.has(conflict_keys[probe]):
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
	if cursor < 0 or cursor >= conflict_keys.size():
		return
	var key: Variant = conflict_keys[cursor]
	if not _set_decision(key, side):
		return
	var next := _seek(cursor, 1, decisions.size() < conflict_keys.size())
	if next >= 0:
		cursor = next
		focus_sample.emit(_key_sample_index(conflict_keys[cursor]))
	_update_detail()
	_update_controls()


func _set_decision(key: Variant, side: String) -> bool:
	if side != "local" and side != "external":
		return false
	if not conflict_set.has(key):
		return false
	decisions[key] = side
	return true


## Resolve only the conflicts that still lack a decision. A conflict the user
## already decided, manually or in an earlier bulk operation, keeps its choice.
func _decide_remaining(side: String) -> void:
	if conflict_keys.is_empty() or (side != "local" and side != "external"):
		return
	for key: Variant in conflict_keys:
		if not decisions.has(key):
			decisions[key] = side
	_update_detail()
	_update_controls()


## Explicit replace-all: every conflict receives the chosen side, including ones
## the user decided earlier. This is deliberately distinct from Resolve
## Remaining so a bulk action never silently overwrites a manual choice.
func _decide_all(side: String) -> void:
	if conflict_keys.is_empty() or (side != "local" and side != "external"):
		return
	for key: Variant in conflict_keys:
		decisions[key] = side
	_update_detail()
	_update_controls()


func _reset_all_decisions() -> void:
	decisions.clear()
	if not conflict_keys.is_empty():
		cursor = 0
	_update_detail()
	_update_controls()


func _update_detail() -> void:
	if cursor < 0 or cursor >= conflict_keys.size():
		detail.text = ""
		decision_label.text = ""
		return
	var key: Variant = conflict_keys[cursor]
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
			cursor + 1, conflict_keys.size(), point.x, point.y, index, original, local, foreign]
	else:
		var original_colors: PackedInt32Array = plan.get("baselineColors", PackedInt32Array())
		var local_colors: PackedInt32Array = plan.get("localColors", PackedInt32Array())
		var external_colors: PackedInt32Array = plan.get("externalColors", PackedInt32Array())
		detail.text = "Colour conflict %d of %d — sample (%d, %d), index %d\nOriginal #%06X · Local #%06X · External #%06X" % [
			cursor + 1, conflict_keys.size(), point.x, point.y, index,
			int(original_colors[index]), int(local_colors[index]), int(external_colors[index])]
	var current := String(decisions.get(key, ""))
	var current_text := "undecided" if current.is_empty() else ("keep local" if current == "local" else "take external")
	decision_label.text = "Decisions: %d of %d · this conflict: %s" % [decisions.size(), conflict_keys.size(), current_text]


func _update_controls() -> void:
	var state := String(plan.get("state", "")) if not plan.is_empty() else ""
	var ready := not plan.is_empty() and bool(plan.get("ok", false)) \
		and state != SemanticMerge.STATE_UP_TO_DATE
	var undecided := maxi(conflict_keys.size() - decisions.size(), 0)
	var has_conflicts := not conflict_keys.is_empty()
	get_ok_button().text = "Accept External Identity" if state == SemanticMerge.STATE_IDENTITY_ONLY else "Apply Merge"
	get_ok_button().disabled = not ready or undecided > 0
	prev_button.disabled = conflict_keys.size() <= 1
	next_button.disabled = conflict_keys.size() <= 1
	local_button.disabled = cursor < 0
	external_button.disabled = cursor < 0
	remaining_local_button.disabled = not ready or undecided == 0
	remaining_external_button.disabled = not ready or undecided == 0
	bulk_local_button.disabled = not ready or not has_conflicts
	bulk_external_button.disabled = not ready or not has_conflicts
	reset_all_button.disabled = decisions.is_empty()
	recheck_button.disabled = document == null
