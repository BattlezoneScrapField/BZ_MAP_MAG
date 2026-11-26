extends SceneTree
## T-80 P1 behavioral oracle: every terminal branch of the unsaved-changes guard.
## Save & Exit writes before exit, a failed Save keeps the app and the edits alive,
## Cancel keeps the document untouched, Discard is explicit, an uncommitted Node Graph
## draft takes the draft-aware route and cancelling it must not arm a later quit.
##
## Usage: godot --path app --headless --script res://tests/t80_close_guard.gd -- <brave.bzn> <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	# Watchdog: a broken oracle must fail loudly instead of leaving headless Godot alive.
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func _wait_for_jobs(editor, timeout_ms: int = 8000) -> void:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < timeout_ms:
		await process_frame
		if editor.object_thread == null or not editor.object_thread.is_started():
			return


func _make_dirty(editor) -> bool:
	var doc = editor.document
	if not doc.begin_stroke():
		return false
	doc.dab(Vector2(64, 64), 16.0, 4.0)
	doc.end_stroke()
	editor.sync_actions()
	return editor.has_unsaved_changes()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	var brave_bzn := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("t80-close-guard.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	check(editor.open_map(brave_bzn), "setup: Brave fixture opens")
	await _settle(3)
	await _wait_for_jobs(editor)
	var quits: Array[int] = []
	editor.quit_override = func(code: int): quits.append(code)

	# ---------------------------------------------------------------------
	# A. Save & Exit succeeds: save first, then quit.
	# ---------------------------------------------------------------------
	check(_make_dirty(editor), "A: terrain edit marks the document dirty")
	check(root.title.contains("*"), "A: dirty state marks the OS window title")
	editor.request_quit()
	await process_frame
	check(editor.close_confirm_dialog.visible, "A: close request raises the Save/Discard/Cancel dialog")
	# The real OK button hides the dialog before the confirmed handler opens the next
	# one; emitting the signal directly must reproduce that order.
	editor.close_confirm_dialog.hide()
	editor.close_confirm_dialog.confirmed.emit()
	await process_frame
	check(editor._quit_after_save, "A: Save & Exit arms quit-after-save")
	check(editor.save_dialog.visible, "A: Save & Exit opens the save dialog")
	editor.save_dialog.hide()
	var nonce := str(Time.get_ticks_usec())
	var good_path := scratch.path_join("t80-close-%s.bzmag" % nonce)
	editor.save_project(good_path)
	await process_frame
	check(FileAccess.file_exists(good_path), "A: Save & Exit wrote the project file before exiting")
	var probe := Document.new()
	check(probe.open(good_path), "A: the written project reopens cleanly")
	check(quits == [0], "A: exactly one quit request follows the successful write (got %s)" % str(quits))
	check(not editor._quit_after_save, "A: quit-after-save flag is cleared after the write")
	check(not editor.has_unsaved_changes(), "A: successful save clears the dirty state")

	# ---------------------------------------------------------------------
	# B. Save fails: app stays open, edits stay alive, failure is reported.
	# ---------------------------------------------------------------------
	check(_make_dirty(editor), "B: new edit is dirty before the failed save")
	var quits_before_fail := quits.size()
	editor.request_quit()
	await process_frame
	editor.close_confirm_dialog.hide()
	editor.close_confirm_dialog.confirmed.emit()
	await process_frame
	editor.save_dialog.hide()
	var bad_path := scratch.path_join("t80-missing-dir-%s/deeper/project.bzmag" % nonce)
	editor.save_project(bad_path)
	await process_frame
	check(not FileAccess.file_exists(bad_path), "B: the invalid save target was not written")
	check(quits.size() == quits_before_fail, "B: a failed save never quits the application")
	check(not editor._quit_after_save, "B: a failed save clears quit-after-save")
	check(editor.has_unsaved_changes(), "B: unsaved edits survive the failed save")
	check(not editor.status.text.is_empty() and editor.status.text != "Saved " + bad_path,
		"B: the save failure is reported to the user ('%s')" % editor.status.text)
	_save_shot(scratch, "t80-close-save-failed.png")

	# ---------------------------------------------------------------------
	# C. Cancel: process stays, document unchanged.
	# ---------------------------------------------------------------------
	var edits_before_cancel: Dictionary = editor.document.edits.duplicate()
	editor.request_quit()
	await process_frame
	check(editor.close_confirm_dialog.visible, "C: close request raises the dialog")
	editor.close_confirm_dialog.canceled.emit()
	editor.close_confirm_dialog.hide()
	await process_frame
	check(quits.size() == quits_before_fail, "C: Cancel never quits the application")
	check(not editor._quit_after_save, "C: Cancel clears quit-after-save")
	check(editor.document.edits == edits_before_cancel, "C: Cancel leaves the document untouched")
	check(editor.has_unsaved_changes(), "C: the document remains dirty after Cancel")

	# ---------------------------------------------------------------------
	# D. Discard: explicit consent, then quit; nothing is written.
	# ---------------------------------------------------------------------
	var quits_before_discard := quits.size()
	editor.request_quit()
	await process_frame
	editor.close_confirm_dialog.custom_action.emit("discard_exit")
	await process_frame
	check(quits.size() == quits_before_discard + 1 and quits.back() == 0,
		"D: Discard & Exit requests the quit exactly once after explicit consent")
	check(not editor._quit_after_save, "D: Discard leaves no armed quit-after-save")
	check(editor.has_unsaved_changes(), "D: Discard is an explicit loss of the unsaved edits")

	# ---------------------------------------------------------------------
	# E. Uncommitted Node Graph draft: draft-aware route, and cancelling it
	#    must not leave quit-after-save armed for a later manual save.
	# ---------------------------------------------------------------------
	editor.studio.begin(editor.document, Vector2i(16, 16))
	editor.studio.working[0]["seed"] = 4242
	check(editor.studio.has_uncommitted_draft(), "E: modified Node Graph working stack is an uncommitted draft")
	var quits_before_draft := quits.size()
	editor.request_quit()
	await process_frame
	check(editor.close_confirm_dialog.visible and editor.close_confirm_dialog.dialog_text.contains("Node Graph draft"),
		"E: close confirmation names the uncommitted Node Graph draft")
	editor.close_confirm_dialog.hide()
	editor.close_confirm_dialog.confirmed.emit()
	await process_frame
	check(editor.draft_save_dialog.visible, "E: Save & Exit with a draft opens the draft commit dialog")
	check(not editor.save_dialog.visible, "E: the plain save dialog does not open before the draft decision")
	editor.draft_save_dialog.canceled.emit()
	editor.draft_save_dialog.hide()
	await process_frame
	check(not editor._quit_after_save,
		"E: cancelling the draft dialog disarms quit-after-save (no later surprise exit)")
	check(quits.size() == quits_before_draft, "E: cancelling the draft dialog never quits")
	check(editor.has_unsaved_changes() and editor.studio.has_uncommitted_draft(),
		"E: the draft and the document survive the cancelled save")
	editor.close_confirm_dialog.hide()
	editor.draft_save_dialog.hide()

	# ---------------------------------------------------------------------
	# F. Active gesture: close follows the transaction contract (finish first).
	# ---------------------------------------------------------------------
	if editor.document.sculpt_index_by_uid(editor.document.active_sculpt_uid) < 0:
		editor.document.add_sculpt_layer()
	check(editor.document.begin_sculpt_stroke(), "F: a sculpt stroke can begin")
	check(editor.document.sculpt_stroke_active, "F: the sculpt stroke is active before close")
	editor.paint_view = editor.top # the editor only finishes a stroke it is tracking
	editor.request_quit()
	await process_frame
	check(not editor.document.sculpt_stroke_active,
		"F: close request finishes the active sculpt stroke before asking to save")
	check(editor.close_confirm_dialog.visible, "F: the close confirmation still runs after the stroke finishes")
	check(quits.size() == quits_before_draft, "F: an active gesture never forces an unconditional quit")
	editor.close_confirm_dialog.canceled.emit()
	editor.close_confirm_dialog.hide()
	await process_frame

	editor.free()
	await process_frame
	print("T-80 unsaved-changes close guard verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _save_shot(directory: String, filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var img: Image = root.get_texture().get_image()
	if img != null:
		img.save_png(directory.path_join(filename))
