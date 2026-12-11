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
const CommandRegistry := preload("res://ui/command_registry.gd")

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


func _sha256_hex(buffer: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(buffer)
	return context.finish().hex_encode()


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

	# ---------------------------------------------------------------------
	# J. The recovery guard binds the complete editor state: an uncommitted
	#    Node Graph draft is embedded, a document-only guard is refused, and
	#    reopening the artifact restores the draft without committing it.
	# ---------------------------------------------------------------------
	var copy_folder := scratch.path_join("guard-map")
	DirAccess.make_dir_recursive_absolute(copy_folder)
	var copy_stem := brave_bzn.get_file().get_basename().to_lower()
	for name in DirAccess.get_files_at(brave_bzn.get_base_dir()):
		if name.get_basename().to_lower() == copy_stem:
			var copy_bytes := FileAccess.get_file_as_bytes(brave_bzn.get_base_dir().path_join(name))
			var copy_out := FileAccess.open(copy_folder.path_join(name.to_lower()), FileAccess.WRITE)
			copy_out.store_buffer(copy_bytes)
			copy_out.close()
	var copy_bzn := copy_folder.path_join(brave_bzn.get_file().to_lower()).simplify_path()
	check(editor.open_map(copy_bzn), "J: the copied package opens")
	await _settle(2)
	editor.studio.begin(editor.document, Vector2i(16, 16))
	editor.studio.working[0]["seed"] = 202612.0
	check(editor.studio.has_uncommitted_draft(), "J: the recovery draft is armed")
	var staged_target := scratch.path_join("guard-saves").path_join("saved.bzmag")
	DirAccess.make_dir_recursive_absolute(staged_target.get_base_dir())
	# A companion edit is a real external change the loader does not parse.
	var dds_path := copy_folder.path_join(copy_stem + ".dds")
	var dds_bytes := FileAccess.get_file_as_bytes(dds_path)
	dds_bytes.append(0x20)
	var dds_out := FileAccess.open(dds_path, FileAccess.WRITE)
	dds_out.store_buffer(dds_bytes)
	dds_out.close()
	editor.save_project(staged_target)
	check(not FileAccess.file_exists(staged_target), "J: the ordinary save is refused on the external change")
	check(not editor.recovery_guard.is_empty(), "J: a recovery guard is captured")
	var guard_path := String(editor.recovery_guard.get("path", ""))
	check(FileAccess.file_exists(guard_path), "J: the guard artifact exists")
	check(String(editor.recovery_guard.get("fingerprint", "")) == editor.document.recovery_state_fingerprint(editor._studio_draft_record()),
		"J: the guard binds the complete editor state including the draft")
	check(editor.document.recovery_state_fingerprint(editor._studio_draft_record()) != editor.document.recovery_state_fingerprint(),
		"J: a draft-only state is not a document-only state")
	# The authorization is the exact artifact bytes, not merely a parseable file.
	var guard_bytes := FileAccess.get_file_as_bytes(guard_path)
	var guard_append := guard_bytes.duplicate()
	guard_append.append(0x20)
	var guard_out := FileAccess.open(guard_path, FileAccess.WRITE)
	guard_out.store_buffer(guard_append)
	guard_out.close()
	editor.reload_from_disk()
	check(editor.document.package.source_path == copy_bzn and editor.studio.has_uncommitted_draft(),
		"J: a byte-appended guard does not authorize the reload")
	var guard_restore := FileAccess.open(guard_path, FileAccess.WRITE)
	guard_restore.store_buffer(guard_bytes)
	guard_restore.close()
	# A document-only fingerprint must not authorize dropping the draft.
	editor.recovery_guard["fingerprint"] = editor.document.recovery_state_fingerprint()
	editor.reload_from_disk()
	check(editor.document.package.source_path == copy_bzn and editor.studio.has_uncommitted_draft(),
		"J: a document-only guard refuses to reload over the draft")
	# The complete guard authorizes taking the disk version.
	editor.recovery_guard["fingerprint"] = editor.document.recovery_state_fingerprint(editor._studio_draft_record())
	editor.reload_from_disk()
	check(editor.document != null and editor.document.package.source_path == copy_bzn, "J: the complete guard authorizes the reload")
	check(not editor.studio.has_uncommitted_draft(), "J: reload closes the previous draft")
	# Reopen the artifact: the draft returns as a draft, never committed.
	check(editor.open_map(guard_path), "J: the recovery artifact opens")
	await _settle(2)
	check(not editor.document.recovered_studio_draft.is_empty(), "J: the artifact exposes the captured draft")
	check(editor.studio.has_uncommitted_draft(), "J: the captured draft is restored as an uncommitted draft")
	check(editor.studio.working.size() >= 1 and is_equal_approx(float(editor.studio.working[0]["seed"]), 202612.0),
		"J: the restored draft keeps the exact graph parameter")
	check(editor.document.layers.is_empty() or not is_equal_approx(float(editor.document.layers[0]["seed"]), 202612.0),
		"J: restoring the draft never commits it into document.layers")

	# ---------------------------------------------------------------------
	# K. Explicit informed discard: ordinary reload refuses, Cancel keeps the
	#    edit, a document switch retires the pending answer, Confirm discards.
	# ---------------------------------------------------------------------
	editor.open_map(copy_bzn)
	await _settle(2)
	editor.document.set_height(64 * editor.document.package.terrain.dimensions.x + 64, 123.0)
	check(editor.has_unsaved_changes(), "K: an unsaved edit arms the discard prompt")
	editor.reload_from_disk()
	check(editor.document.package.source_path == copy_bzn and editor.has_unsaved_changes(),
		"K: ordinary reload refuses without a complete guard")
	editor.request_discard_reload()
	check(editor.pending_discard_reload and editor.confirmation.visible, "K: the explicit discard confirmation is armed")
	_cancel_dialog()
	check(not editor.pending_discard_reload and editor.has_unsaved_changes(), "K: Cancel keeps the unsaved edit")
	# A graph-only draft change does not move edit_revision; the complete-state
	# fingerprint must still retire the stale confirmation.
	editor.studio.begin(editor.document, Vector2i(16, 16))
	editor.studio.working[0]["seed"] = 111.0
	editor.request_discard_reload()
	var draft_armed_revision: int = editor.document.edit_revision
	editor.studio.working[0]["seed"] = 222.0
	check(editor.document.edit_revision == draft_armed_revision,
		"K: a draft-only change does not advance the document edit generation")
	editor.confirmation.confirmed.emit()
	editor.confirmation.hide()
	check(editor.document.package.source_path == copy_bzn and editor.has_unsaved_changes(),
		"K: a draft-only stale confirmation does not reload")
	# A same-document edit advances the generation as well as the fingerprint.
	editor.request_discard_reload()
	var armed_complete_state: String = editor.document.recovery_state_fingerprint(editor._studio_draft_record())
	editor.document.set_height(64 * editor.document.package.terrain.dimensions.x + 65, 222.0)
	check(editor.document.recovery_state_fingerprint(editor._studio_draft_record()) != armed_complete_state,
		"K: a same-document edit changes the complete state fingerprint")
	editor.confirmation.confirmed.emit()
	editor.confirmation.hide()
	check(editor.document.package.source_path == copy_bzn and editor.has_unsaved_changes(),
		"K: a stale same-document confirmation does not reload")
	# A pending answer must not act on a different document.
	editor.request_discard_reload()
	editor.open_map(brave_bzn)
	await _settle(2)
	check(editor.pending_discard_document_id == -1 and not editor.pending_discard_reload,
		"K: opening a document retires the stale confirmation")
	editor.confirmation.confirmed.emit()
	editor.confirmation.hide()
	check(editor.document != null and editor.document.package.source_path == brave_bzn.simplify_path(),
		"K: a stale confirmation does not reload another document")
	editor.open_map(copy_bzn)
	await _settle(2)
	editor.document.set_height(64 * editor.document.package.terrain.dimensions.x + 64, 321.0)
	editor.request_discard_reload()
	editor.confirmation.confirmed.emit()
	editor.confirmation.hide()
	check(editor.document != null and editor.document.package.source_path == copy_bzn, "K: Confirm reloads the disk version")
	check(not editor.has_unsaved_changes(), "K: the explicit discard really discarded the edit")

	# ---------------------------------------------------------------------
	# L. A failed target reload leaves the document and the draft intact.
	# ---------------------------------------------------------------------
	editor.studio.begin(editor.document, Vector2i(16, 16))
	editor.studio.working[0]["seed"] = 777777.0
	check(editor.studio.has_uncommitted_draft(), "L: the draft is armed before a failed reload")
	var dds2_bytes := FileAccess.get_file_as_bytes(dds_path)
	dds2_bytes.append(0x20)
	var dds2_out := FileAccess.open(dds_path, FileAccess.WRITE)
	dds2_out.store_buffer(dds2_bytes)
	dds2_out.close()
	editor.save_project(staged_target)
	check(not editor.recovery_guard.is_empty(), "L: a complete guard is captured for the reload attempt")
	var bad_bzn := FileAccess.open(copy_bzn, FileAccess.WRITE)
	bad_bzn.store_string("not a bzn")
	bad_bzn.close()
	editor.reload_from_disk()
	check(editor.document != null and editor.document.package.source_path == copy_bzn,
		"L: a failed target reload keeps the live document")
	check(editor.studio.has_uncommitted_draft() and is_equal_approx(float(editor.studio.working[0]["seed"]), 777777.0),
		"L: a failed target reload keeps the uncommitted draft")

	# ---------------------------------------------------------------------
	# M. Untrusted guard and helper-result bytes: the verifiers refuse by FILE
	#    length before materializing, and valid-JSON null fields never abort
	#    the reload path with an Invalid-call constructor error.
	# ---------------------------------------------------------------------
	var probe_dir := scratch.path_join("untrusted-readers")
	DirAccess.make_dir_recursive_absolute(probe_dir)
	var source_path: String = editor.document.package.source_path
	var guard_cases := [
		{"field": "recovery", "record": {"recovery": null}, "reason": "not a recovery snapshot"},
		{"field": "source", "record": {"recovery": true, "source": null}, "reason": "different source"},
		{"field": "stateFingerprint", "record": {"recovery": true, "source": source_path, "stateFingerprint": null}, "reason": "different editor state"},
		{"field": "editGeneration", "record": {"recovery": true, "source": source_path, "stateFingerprint": "probe", "editGeneration": null}, "reason": "different edit generation"},
	]
	for guard_case in guard_cases:
		var record: Dictionary = guard_case["record"]
		var raw := JSON.stringify(record).to_utf8_buffer()
		var path := probe_dir.path_join("guard-%s.json" % guard_case["field"])
		var out := FileAccess.open(path, FileAccess.WRITE)
		out.store_buffer(raw)
		out.close()
		var verdict: Dictionary = editor._verify_recovery_guard(path, _sha256_hex(raw), "probe", 0)
		check(verdict is Dictionary and String(verdict.get("reason", "")).contains(String(guard_case["reason"])),
			"M: a null %s field is refused with its schema reason" % guard_case["field"])
	var huge_verdict_path := probe_dir.path_join("guard-huge.json")
	var huge_verdict_out := FileAccess.open(huge_verdict_path, FileAccess.WRITE)
	huge_verdict_out.seek(768 * 1024 * 1024)
	huge_verdict_out.store_8(0)
	huge_verdict_out.close()
	var guard_peak_before := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	var huge_verdict: Dictionary = editor._verify_recovery_guard(huge_verdict_path, "", "", -1)
	var guard_peak_after := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	var guard_grew := (guard_peak_after - guard_peak_before) / 1048576.0
	check(huge_verdict is Dictionary and huge_verdict.get("ok", false) == false,
		"M: an oversized guard artifact is refused")
	check(guard_grew < 256.0, "M: an oversized guard artifact is refused without being read (peak grew %.1f MiB)" % guard_grew)
	var huge_result := probe_dir.path_join("playtest-result-huge.json")
	var huge_result_out := FileAccess.open(huge_result, FileAccess.WRITE)
	huge_result_out.seek(300 * 1024 * 1024)
	huge_result_out.store_8(0)
	huge_result_out.close()
	var result_peak_before := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	editor.launcher_pid = OS.get_process_id()
	editor.game_pid = 0
	editor.playtest_result = huge_result
	editor.poll_playtest()
	var result_peak_after := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	var result_grew := (result_peak_after - result_peak_before) / 1048576.0
	check(editor.game_pid == 0, "M: an oversized playtest result records no game process")
	check(result_grew < 128.0, "M: an oversized playtest result is refused without being read (peak grew %.1f MiB)" % result_grew)
	editor.playtest_result = ""
	editor.launcher_pid = -1

	# ---------------------------------------------------------------------
	# N. A dock state loaded from user-editable settings is untrusted JSON:
	#    null or container fields must fall back to typed defaults instead of
	#    aborting the load, while a wrong schema still resets the layout.
	# ---------------------------------------------------------------------
	var dock = editor.dock_layout
	var dock_cases := [
		{"label": "placement", "data": {"schema": 2, "placement_2d": null}},
		{"label": "ratios", "data": {"schema": 2, "placement_2d": "center_right", "right_vsplit_ratio": null, "left_vsplit_ratio": {"bad": 1}}},
		{"label": "floating rect", "data": {"schema": 2, "placement_2d": "center_right", "floating_rects": {"scene": [null, 10, 20, 30]}}},
		{"label": "zone", "data": {"schema": 2, "placement_2d": "center_right", "panel_zones": {"scene": null}}},
	]
	for dock_case in dock_cases:
		check(dock.deserialize(dock_case["data"]),
			"N: a dock state with a null %s loads with typed defaults" % dock_case["label"])
	check(not dock.deserialize({"schema": null}), "N: an invalid schema still resets the layout")

	# ---------------------------------------------------------------------
	# O. The user-writable command-palette store: an oversized file is refused
	#    by FILE length, and valid-JSON null fields use typed defaults.
	# ---------------------------------------------------------------------
	var registry := CommandRegistry.new()
	check(not registry.import_json_string("{\"schema\": null, \"palettes\": []}"),
		"O: a null palette schema is refused cleanly")
	check(registry.error.contains("schema"), "O: the null-schema refusal names the schema")
	check(not registry.import_json_string("{\"schema\": \"bzmag.palettes/1\", \"palettes\": [{\"name\": null}]}"),
		"O: a null palette name is refused cleanly")
	check(registry.error.contains("palette name"), "O: the null-name refusal names the palette name")
	check(registry.import_json_string(JSON.stringify({
		"schema": "bzmag.palettes/1",
		"palettes": [{
			"name": "Probe Palette", "id": "probe.palette",
			"dock": null, "layout": null, "size": null, "visible": null,
			"commands": ["file.open"],
		}],
	})), "O: a palette with null option fields imports with typed defaults")
	check(registry.palettes.size() == 1
		and String(registry.palettes[0].get("dock", "")) == "top"
		and String(registry.palettes[0].get("layout", "")) == "row"
		and String(registry.palettes[0].get("size", "")) == "normal"
		and bool(registry.palettes[0].get("visible", false)),
		"O: the imported palette falls back to its typed option defaults")
	check(registry.import_json_string(JSON.stringify({
		"schema": "bzmag.palettes/1",
		"palettes": [{"name": "Probe Palette", "id": "probe.palette", "commands": []}],
		"workspace_palettes": [{"name": "Probe Workspace", "id": "probe.workspace", "visible": null, "commands": []}],
	})), "O: a workspace palette with a null visible flag imports")
	check(registry.workspace_palettes.size() == 1
		and bool(registry.workspace_palettes[0].get("visible", false)),
		"O: the imported workspace palette falls back to visible")
	var huge_store := probe_dir.path_join("palette-store-huge.json")
	var huge_store_out := FileAccess.open(huge_store, FileAccess.WRITE)
	huge_store_out.seek(300 * 1024 * 1024)
	huge_store_out.store_8(0)
	huge_store_out.close()
	var store_peak_before := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	check(not registry.load_from_file(huge_store), "O: an oversized palette store is refused")
	var store_peak_after := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	var store_grew := (store_peak_after - store_peak_before) / 1048576.0
	check(store_grew < 128.0,
		"O: the oversized palette store is refused without being read (peak grew %.1f MiB)" % store_grew)

	editor.free()
	await process_frame
	print("T-81 non-destructive Open/Cancel verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
