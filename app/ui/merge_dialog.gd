extends ConfirmationDialog
## Production three-way terrain merge surface.
##
## Opens inside the editor as one purposeful dialog: it previews the exact merge
## plan, shows the independent and conflicting sample counts, lets the user walk
## conflicts and choose local or external for each, then applies the result as a
## single undoable transaction. The dialog itself never mutates the document; the
## Apply path revalidates the previewed identities before committing.

const SemanticMerge := preload("res://core/semantic_merge.gd")

signal applied(result: Dictionary)
signal focus_sample(index: int)

var document: Object
var plan: Dictionary = {}
var decisions: Dictionary = {}
var conflicts: Array = []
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
	hide()


func _on_canceled() -> void:
	# Cancel is the absence of a commit: nothing to roll back, nothing to save.
	decisions.clear()
	plan = {}
	conflicts.clear()
	cursor = -1


func _step(delta: int) -> void:
	if conflicts.is_empty():
		return
	cursor = wrapi(cursor + delta, 0, conflicts.size())
	_update_detail()
	_update_controls()
	focus_sample.emit(int(conflicts[cursor]))


func _decide(side: String) -> void:
	if cursor < 0 or cursor >= conflicts.size():
		return
	decisions[int(conflicts[cursor])] = side
	var next_undecided := -1
	for offset in range(1, conflicts.size() + 1):
		var probe := wrapi(cursor + offset, 0, conflicts.size())
		if not decisions.has(int(conflicts[probe])):
			next_undecided = probe
			break
	if next_undecided >= 0:
		cursor = next_undecided
		focus_sample.emit(int(conflicts[cursor]))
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
	var decided := 0
	for conflict in conflicts:
		if decisions.has(int(conflict)):
			decided += 1
	var current := String(decisions.get(index, ""))
	var current_text := "undecided" if current.is_empty() else ("keep local" if current == "local" else "take external")
	decision_label.text = "Decisions: %d of %d · this sample: %s" % [decided, conflicts.size(), current_text]


func _update_controls() -> void:
	var ready := not plan.is_empty() and bool(plan.get("ok", false)) \
		and String(plan.get("state", "")) != SemanticMerge.STATE_UP_TO_DATE
	var undecided := 0
	for conflict in conflicts:
		if not decisions.has(int(conflict)):
			undecided += 1
	get_ok_button().disabled = not ready or undecided > 0
	prev_button.disabled = conflicts.size() <= 1
	next_button.disabled = conflicts.size() <= 1
	local_button.disabled = cursor < 0
	external_button.disabled = cursor < 0
	recheck_button.disabled = document == null
