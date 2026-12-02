extends ConfirmationDialog
## Production three-way terrain merge surface.
##
## Opens inside the editor as one purposeful dialog: it previews the exact merge
## plan, shows the independent and conflicting sample counts, lets the user walk
## conflicts and choose local or external for each, or resolve them in bulk, then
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
	var bulk := HBoxContainer.new()
	bulk.add_theme_constant_override("separation", 4)
	bulk_local_button.text = "Keep All Local"
	bulk_local_button.tooltip_text = "Decide every remaining conflict as local; independent external changes are unaffected"
	bulk_local_button.pressed.connect(func(): _decide_all("local"))
	bulk.add_child(bulk_local_button)
	bulk_external_button.text = "Take All External"
	bulk_external_button.tooltip_text = "Decide every remaining conflict as external; independent local changes are unaffected"
	bulk_external_button.pressed.connect(func(): _decide_all("external"))
	bulk.add_child(bulk_external_button)
	reset_all_button.text = "Reset All Decisions"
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
	hint.text = "Unchanged samples take the external value; local-only samples stay local. Every conflict needs an explicit side."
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
	for raw_index in conflicts:
		conflict_set[int(raw_index)] = true
	var state := String(plan.get("state", ""))
	if state == SemanticMerge.STATE_UP_TO_DATE:
		summary.text = "[b]Up to date.[/b] The external package has no terrain-height change to merge."
	elif state == SemanticMerge.STATE_CONFLICT:
		summary.text = "[b]%d conflicting sample(s).[/b] Every conflict needs a local or external decision before Apply." % conflicts.size()
	else:
		summary.text = "[b]Merge preview ready.[/b] Independent changes are accepted automatically."
	counts.text = "Samples: %d · local-only: %d · external-only: %d · identical: %d · conflicts: %d" % [
		int(plan.get("samples", 0)), int(plan.get("localOnly", 0)), int(plan.get("externalOnly", 0)),
		int(plan.get("converged", 0)), conflicts.size()]
	if conflicts.size() > 0:
		cursor = 0
	_update_detail()
	_update_controls()


func _on_confirmed() -> void:
	if plan.is_empty() or not bool(plan.get("ok", false)):
		return
	var result := SemanticMerge.commit(document, plan, decisions)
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
	if conflicts.is_empty():
		return
	var unresolved_only := decisions.size() < conflicts.size()
	var target := _seek(cursor, delta, unresolved_only)
	if target < 0:
		return
	cursor = target
	_update_detail()
	_update_controls()
	focus_sample.emit(int(conflicts[cursor]))


## Nearest conflict position in `direction` that still needs a decision. Once
## every conflict is decided the navigation walks the full list for review.
func _seek(from: int, direction: int, unresolved_only: bool) -> int:
	var total := conflicts.size()
	for offset in range(1, total + 1):
		var probe := wrapi(from + direction * offset, 0, total)
		if not unresolved_only or not decisions.has(int(conflicts[probe])):
			return probe
	return -1


func _decide(side: String) -> void:
	if cursor < 0 or cursor >= conflicts.size():
		return
	var index := int(conflicts[cursor])
	if not _set_decision(index, side):
		return
	var next := _seek(cursor, 1, decisions.size() < conflicts.size())
	if next >= 0:
		cursor = next
		focus_sample.emit(int(conflicts[cursor]))
	_update_detail()
	_update_controls()


func _set_decision(index: int, side: String) -> bool:
	if side != "local" and side != "external":
		return false
	if not conflict_set.has(index):
		return false
	decisions[index] = side
	return true


## Explicit bulk decisions. They only touch the conflict set, so independent
## nonconflicting local or external changes keep their own automatic rule.
func _decide_all(side: String) -> void:
	if conflicts.is_empty() or (side != "local" and side != "external"):
		return
	for raw_index in conflicts:
		decisions[int(raw_index)] = side
	_update_detail()
	_update_controls()


func _reset_all_decisions() -> void:
	decisions.clear()
	if not conflicts.is_empty():
		cursor = 0
	_update_detail()
	_update_controls()


func _update_detail() -> void:
	if cursor < 0 or cursor >= conflicts.size():
		detail.text = ""
		decision_label.text = ""
		return
	var index := int(conflicts[cursor])
	var dimensions: Vector2i = plan.get("terrainDimensions", Vector2i.ZERO)
	var point := Vector2i(index % maxi(dimensions.x, 1), index / maxi(dimensions.x, 1))
	var original_values: PackedFloat32Array = plan.get("baselineHeights", PackedFloat32Array())
	var local_values: PackedFloat32Array = plan.get("localHeights", PackedFloat32Array())
	var external_values: PackedFloat32Array = plan.get("externalHeights", PackedFloat32Array())
	var original: float = float(original_values[index])
	var local: float = float(local_values[index])
	var foreign: float = float(external_values[index])
	detail.text = "Conflict %d of %d — sample (%d, %d), index %d\nOriginal %.4f m · Local %.4f m · External %.4f m" % [
		cursor + 1, conflicts.size(), point.x, point.y, index, original, local, foreign]
	var current := String(decisions.get(index, ""))
	var current_text := "undecided" if current.is_empty() else ("keep local" if current == "local" else "take external")
	decision_label.text = "Decisions: %d of %d · this sample: %s" % [decisions.size(), conflicts.size(), current_text]


func _update_controls() -> void:
	var ready := not plan.is_empty() and bool(plan.get("ok", false)) \
		and String(plan.get("state", "")) != SemanticMerge.STATE_UP_TO_DATE
	var undecided := maxi(conflicts.size() - decisions.size(), 0)
	get_ok_button().disabled = not ready or undecided > 0
	prev_button.disabled = conflicts.size() <= 1
	next_button.disabled = conflicts.size() <= 1
	local_button.disabled = cursor < 0
	external_button.disabled = cursor < 0
	bulk_local_button.disabled = not ready or conflicts.is_empty()
	bulk_external_button.disabled = not ready or conflicts.is_empty()
	reset_all_button.disabled = decisions.is_empty()
	recheck_button.disabled = document == null
