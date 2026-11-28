extends SceneTree
## T-81 P0 behavioral oracle: a document switch is not consent to drop an edit.
## Requesting Open while a gesture is live must leave the document untouched until
## the user confirms; Cancel must preserve the document and the live gesture, and
## a failed target open must preserve both as well.
##
## Usage: godot --path app --headless --script res://tests/t81_open_cancel.gd -- <brave.bzn> <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0
var editor = null
var doc: Document = null
var terrain: Terrain = null
var brave_bzn := ""
var scratch := ""


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _settle(frames: int = 2) -> void:
	for _i in frames:
		await process_frame


func _own_stroke(panel: Control, point: Vector2) -> void:
	editor.paint_view = panel
	editor.paint_button = MOUSE_BUTTON_LEFT
	editor.paint_background = false
	editor.anchor = point


func _cancel_dialog() -> void:
	editor.confirmation.canceled.emit()
	editor.confirmation.hide()


## Domain switches in the real UI clear the previous composition preview; do the
## same so each case exercises its own admission path.
func _reset_preview() -> void:
	if doc != null and doc.has_active_preview_context():
		doc.clear_preview()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	brave_bzn = String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("t81-open-cancel.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1280, 720)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	check(editor.open_map(brave_bzn), "setup: Brave fixture opens")
	await _settle(4)
	doc = editor.document
	terrain = doc.package.terrain
	var dims := terrain.dimensions

	check(doc.add_sculpt_layer() == 0, "setup: one sculpt layer exists")
	check(doc.add_sculpt_mask(0, 1.0), "setup: the sculpt layer has a mask")
	check(doc.add_color_layer() == 0, "setup: one color layer exists")
	check(doc.add_color_mask(0, 0.0), "setup: the color layer has a mask")
	var water_ok := doc.package.water != null and doc.valid_water_layer(0) and doc.water_block_count() > 0
	check(water_ok, "setup: the fixture carries a water layer")
	if water_ok:
		for block in doc.water_block_count():
			doc.set_water_cover(0, block, false)
	editor.remember_saved_changes()
	await _settle(1)

	# ---------------------------------------------------------------------
	# A. Live native Height stroke + Open request + Cancel.
	# ---------------------------------------------------------------------
	var undo_a := doc.undo_stack.size()
	var heights_a := terrain.heights.duplicate()
	var edits_a := doc.edits.duplicate()
	var index_a := 96 * dims.x + 96
	check(doc.begin_stroke(), "A: the stroke begins")
	doc.dab(Vector2(96, 96), 16.0, 5.0)
	var mid_a := terrain.heights.duplicate()
	var mid_edits_a := doc.edits.duplicate()
	check(mid_a[index_a] != heights_a[index_a], "A: the dab moved the surface")
	_own_stroke(editor.scene_view, Vector2(96, 96))
	editor.request_open(brave_bzn)
	check(editor.confirmation.visible, "A: Open raises the discard confirmation")
	check(doc.stroke_active, "A: the live stroke was not torn down before the answer")
	check(terrain.heights == mid_a, "A: the in-progress surface is byte-identical at the prompt")
	check(doc.undo_stack.size() == undo_a, "A: the prompt recorded no Undo entry")
	_cancel_dialog()
	check(editor.pending_path == "", "A: Cancel leaves no armed target path")
	check(editor.document == doc, "A: Cancel keeps the current document")
	check(doc.stroke_active, "A: Cancel keeps the live gesture")
	check(terrain.heights == mid_a and doc.edits == mid_edits_a,
		"A: Cancel leaves the in-progress surface untouched")
	check(doc.undo_stack.size() == undo_a, "A: Cancel still recorded no Undo entry")
	editor.finish_stroke()
	check(not doc.stroke_active, "A: the preserved stroke still commits normally")
	check(doc.undo_stack.size() == undo_a + 1, "A: the preserved stroke commits exactly one Undo entry")
	_reset_preview()

	# ---------------------------------------------------------------------
	# B. Live Sculpt stroke + Open request + Cancel.
	# ---------------------------------------------------------------------
	var undo_b := doc.undo_stack.size()
	var sculpt_b: Array = doc.sculpt_layers.duplicate(true)
	check(doc.begin_sculpt_stroke(), "B: the sculpt stroke begins")
	check(doc.sculpt_dab(Vector2(192, 192), 16.0, 20.0), "B: the dab is accepted")
	var mid_b: Array = doc.sculpt_layers.duplicate(true)
	_own_stroke(editor.scene_view, Vector2(192, 192))
	editor.request_open(brave_bzn)
	check(doc.sculpt_stroke_active, "B: the live sculpt stroke survives the prompt")
	check(doc.sculpt_layers == mid_b, "B: the live delta stack is byte-identical at the prompt")
	check(doc.undo_stack.size() == undo_b, "B: the prompt recorded no Undo entry")
	_cancel_dialog()
	check(doc.sculpt_stroke_active, "B: Cancel keeps the sculpt stroke")
	check(doc.sculpt_layers == mid_b, "B: Cancel leaves the delta stack untouched")
	editor.finish_stroke()
	check(not doc.sculpt_stroke_active, "B: the preserved sculpt stroke commits")
	check(doc.undo_stack.size() == undo_b + 1, "B: the preserved sculpt stroke commits one Undo entry")
	check(doc.sculpt_layers != sculpt_b, "B: the committed sculpt edits persist")
	_reset_preview()

	# ---------------------------------------------------------------------
	# C. Live Color Mask stroke + Open request + Cancel.
	# ---------------------------------------------------------------------
	var undo_c := doc.undo_stack.size()
	check(doc.begin_color_mask_stroke(), "C: the color mask stroke begins")
	check(doc.color_mask_dab(Vector2(224, 224), 16.0, 1.0), "C: the dab is accepted")
	var mid_c: Array = doc.color_layers.duplicate(true)
	_own_stroke(editor.scene_view, Vector2(224, 224))
	editor.request_open(brave_bzn)
	check(doc.color_mask_stroke_active, "C: the live color mask stroke survives the prompt")
	check(doc.color_layers == mid_c, "C: the live mask stack is byte-identical at the prompt")
	_cancel_dialog()
	check(doc.color_mask_stroke_active, "C: Cancel keeps the color mask stroke")
	check(doc.color_layers == mid_c, "C: Cancel leaves the mask stack untouched")
	check(doc.undo_stack.size() == undo_c, "C: Cancel recorded no Undo entry")
	editor.finish_stroke()
	check(doc.undo_stack.size() == undo_c + 1, "C: the preserved mask stroke commits one Undo entry")
	_reset_preview()

	# ---------------------------------------------------------------------
	# D. Live Sculpt Mask stroke + Open request + Cancel.
	# ---------------------------------------------------------------------
	var undo_d := doc.undo_stack.size()
	check(doc.begin_sculpt_mask_stroke(), "D: the sculpt mask stroke begins")
	check(doc.sculpt_mask_dab(Vector2(256, 256), 16.0, 0.0, Document.BrushShape.BELL, 1.0),
		"D: the dab is accepted")
	var mid_d: Array = doc.sculpt_layers.duplicate(true)
	_own_stroke(editor.scene_view, Vector2(256, 256))
	editor.request_open(brave_bzn)
	check(doc.sculpt_mask_stroke_active, "D: the live sculpt mask stroke survives the prompt")
	check(doc.sculpt_layers == mid_d, "D: the live sculpt mask stack is byte-identical at the prompt")
	_cancel_dialog()
	check(doc.sculpt_mask_stroke_active, "D: Cancel keeps the sculpt mask stroke")
	check(doc.sculpt_layers == mid_d, "D: Cancel leaves the sculpt mask stack untouched")
	editor.finish_stroke()
	check(doc.undo_stack.size() == undo_d + 1, "D: the preserved sculpt mask stroke commits one Undo entry")
	_reset_preview()

	# ---------------------------------------------------------------------
	# E. Live Color Layer stroke + Open request + Cancel.
	# ---------------------------------------------------------------------
	var undo_e := doc.undo_stack.size()
	check(doc.begin_color_stroke(), "E: the color layer stroke begins")
	check(doc.color_dab(Vector2(288, 288), 16.0, 0x00ff00), "E: the dab is accepted")
	var mid_e: Array = doc.color_layers.duplicate(true)
	_own_stroke(editor.scene_view, Vector2(288, 288))
	editor.request_open(brave_bzn)
	check(doc.color_stroke_active, "E: the live color stroke survives the prompt")
	check(doc.color_layers == mid_e, "E: the live sample stack is byte-identical at the prompt")
	_cancel_dialog()
	check(doc.color_stroke_active, "E: Cancel keeps the color stroke")
	check(doc.color_layers == mid_e, "E: Cancel leaves the sample stack untouched")
	editor.finish_stroke()
	check(doc.undo_stack.size() == undo_e + 1, "E: the preserved color stroke commits one Undo entry")
	_reset_preview()

	# ---------------------------------------------------------------------
	# F. Live Water stroke + Open request + Cancel.
	# ---------------------------------------------------------------------
	if water_ok:
		var undo_f := doc.undo_stack.size()
		check(doc.begin_water_stroke(), "F: the water stroke begins")
		doc.water_dab(Vector2(64, 64), 48.0, 0, true)
		var mid_f: Dictionary = doc.water_edits.duplicate(true)
		check(not mid_f.is_empty(), "F: the dab staged cover edits")
		_own_stroke(editor.top, Vector2(64, 64))
		editor.request_open(brave_bzn)
		check(doc.water_stroke_active, "F: the live water stroke survives the prompt")
		check(doc.water_edits == mid_f, "F: the live cover edits are byte-identical at the prompt")
		_cancel_dialog()
		check(doc.water_stroke_active, "F: Cancel keeps the water stroke")
		check(doc.water_edits == mid_f, "F: Cancel leaves the cover edits untouched")
		editor.finish_water_stroke()
		check(doc.undo_stack.size() == undo_f + 1, "F: the preserved water stroke commits one Undo entry")
		_reset_preview()

	# ---------------------------------------------------------------------
	# G. A stale target never leaks into the next confirmation; an accepted
	#    switch tears down the old gesture without committing it.
	# ---------------------------------------------------------------------
	check(doc.begin_stroke(), "G: a stroke begins before the first request")
	doc.dab(Vector2(352, 352), 16.0, 4.0)
	_own_stroke(editor.scene_view, Vector2(352, 352))
	editor.request_open(brave_bzn)
	check(editor.pending_path == brave_bzn, "G: the pending target is recorded")
	_cancel_dialog()
	check(editor.pending_path == "", "G: Cancel clears the pending target")
	check(doc.stroke_active, "G: Cancel keeps the live stroke for the next request")
	editor.request_open(brave_bzn)
	check(editor.pending_path == brave_bzn, "G: the next request records its own target")
	var old_doc: Document = editor.document
	var old_undo := doc.undo_stack.size()
	editor.confirmation.confirmed.emit()
	editor.confirmation.hide()
	await _settle(4)
	check(editor.document != old_doc, "G: a confirmed switch loads a fresh document")
	check(editor.document.package.source_path == brave_bzn.replace("\\", "/"),
		"G: the confirmed target was opened")
	check(not old_doc.has_active_edit_transaction(), "G: the old document no longer owns the gesture")
	check(old_doc.undo_stack.size() == old_undo, "G: the abandoned gesture was cancelled, never committed")
	check(editor.paint_view == null, "G: the editor released its paint ownership")

	# ---------------------------------------------------------------------
	# H. A failed target open preserves the current document and live gesture.
	# ---------------------------------------------------------------------
	doc = editor.document
	terrain = doc.package.terrain
	var undo_h := doc.undo_stack.size()
	var heights_h := terrain.heights.duplicate()
	# The directory exists; the target member does not. That fails cleanly through
	# the package guard instead of raising an engine directory error.
	DirAccess.make_dir_recursive_absolute(scratch.path_join("t81-missing-target"))
	var missing := scratch.path_join("t81-missing-target/absent.bzn")
	check(doc.begin_stroke(), "H: the stroke begins before the failed open")
	doc.dab(Vector2(384, 384), 16.0, 6.0)
	var mid_h := terrain.heights.duplicate()
	_own_stroke(editor.scene_view, Vector2(384, 384))
	editor.request_open(missing)
	check(editor.confirmation.visible, "H: the failed target still asks first")
	editor.confirmation.confirmed.emit()
	editor.confirmation.hide()
	check(editor.document == doc, "H: the failed open keeps the current document")
	check(doc.stroke_active, "H: the failed open keeps the live gesture")
	check(terrain.heights == mid_h, "H: the failed open leaves the in-progress surface untouched")
	check(doc.undo_stack.size() == undo_h, "H: the failed open records no Undo entry")
	doc.end_stroke()
	editor.paint_view = null
	editor.sync_actions()
	check(not doc.has_active_edit_transaction(), "H: the preserved gesture still terminates cleanly")
	check(terrain.heights != heights_h, "H: terminating keeps the preserved in-progress samples")

	# A recovery payload is consumed only after the target opens successfully.
	editor.recovered_draft = {"edits": {"1": 3.0}}
	editor.recovered_draft_slot = "recovery-slot"
	editor.request_open(missing)
	editor.confirmation.confirmed.emit()
	editor.confirmation.hide()
	check(editor.recovered_draft == {"edits": {"1": 3.0}}
		and editor.recovered_draft_slot == "recovery-slot",
		"H: a failed confirmed open preserves the pending recovery payload")
	editor.recovered_draft = {}
	editor.recovered_draft_slot = ""

	# ---------------------------------------------------------------------
	# I. An uncommitted Node Graph draft takes the draft-aware prompt and
	#    Cancel preserves the draft.
	# ---------------------------------------------------------------------
	editor.studio.begin(editor.document, Vector2i(16, 16))
	editor.studio.working[0]["seed"] = 20261127
	check(editor.studio.has_uncommitted_draft(), "I: the Node Graph draft is uncommitted")
	editor.request_open(brave_bzn)
	check(editor.confirmation.dialog_text.contains("Node Graph draft"),
		"I: the prompt names the uncommitted Node Graph draft")
	_cancel_dialog()
	check(editor.studio.has_uncommitted_draft(), "I: Cancel preserves the uncommitted draft")
	check(editor.document == doc, "I: Cancel keeps the current document after a draft-aware prompt")

	editor.free()
	await process_frame
	print("T-81 non-destructive Open/Cancel verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
