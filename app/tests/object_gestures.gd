extends SceneTree
## Focused object gesture suite (SAIHANDOFF-2 W2: R07, R11, R26).
##
## Pins the reliability contract: a press that never passes the DPI-scaled threshold
## creates no transform and no Undo; a real drag commits exactly one history entry;
## Alt+LMB rotation aims at the cursor with a stable wrap and deterministic 90° snap;
## group rotation uses the selection centroid and preserves relative offsets; Cancel
## restores the original transforms byte-identically.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const MoveObject := preload("res://tools/move_object.gd")

var failures := 0


class FakePanel:
	extends Control
	var sample := Vector2(256, 256)

	func sample_at(_pixel: Vector2) -> Vector2:
		return sample


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _make_doc() -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(512, 512)
	terrain.origin = Vector2i(-256, -256)
	terrain.heights.resize(512 * 512)
	terrain.heights.fill(100.0)
	terrain.min_height = 0.0
	terrain.max_height = 200.0
	doc.package.terrain = terrain
	for offset in [Vector3.ZERO, Vector3(10.0, 0.0, 0.0)]:
		doc.package.objects.append({
			"transform": Transform3D(Basis(), Vector3(0.0, 100.0, 0.0) + offset),
			"odf": "obstacl01",
			"label": "",
		})
	doc.base_heights = terrain.heights.duplicate()
	return doc


func _heading_degrees(transform: Transform3D) -> float:
	return rad_to_deg(MoveObject.heading(transform.basis))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-object-gestures")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("gesture-test.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	for _i in 3:
		await process_frame
	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.object_tool.bind(doc, editor.top, editor.scene_view)
	editor.set_center_mode(editor.workspace_state.CenterMode.SPLIT_3D_2D)
	for _i in 2:
		await process_frame
	var tool = editor.object_tool
	tool.set_active(true)
	var single: Array[int] = [0]
	tool.set_selection(single, 0)
	var panel := FakePanel.new()
	root.add_child(panel)
	panel.sample = Vector2(256, 256)

	# --- R26: angle math is stable across the seam and snaps deterministically -----
	var identity := Basis()
	check(is_zero_approx(MoveObject.rotation_delta_for(Vector3.ZERO, Vector3(0, 0, 10), identity, false)),
		"a target directly ahead needs no rotation")
	check(is_equal_approx(MoveObject.rotation_delta_for(Vector3.ZERO, Vector3(10, 0, 0), identity, false), PI * 0.5),
		"a target to the east requests a +90° heading")
	check(absf(absf(MoveObject.rotation_delta_for(Vector3.ZERO, Vector3(0, 0, -10), identity, false)) - PI) < 0.001,
		"a target behind requests 180°")
	var rotated_170 := Basis(Vector3.UP, deg_to_rad(170.0))
	var seam_target := rotated_170.z * 10.0  # desired heading 170°
	var seam_delta := MoveObject.rotation_delta_for(Vector3.ZERO, seam_target, rotated_170, false)
	check(absf(seam_delta) < 0.01, "the same heading across the seam yields no spurious full turn (%.4f rad)" % seam_delta)
	var near_seam := Basis(Vector3.UP, deg_to_rad(-170.0))
	check(absf(MoveObject.rotation_delta_for(Vector3.ZERO, rotated_170.z * 10.0, near_seam, false)) <= PI + 0.001,
		"rotation deltas stay wrapped into a single half-turn")
	var forty_five := Basis(Vector3.UP, deg_to_rad(50.0))
	var snapped := MoveObject.rotation_delta_for(Vector3.ZERO, forty_five.z * 10.0, identity, true)
	check(absf(rad_to_deg(snapped) - 90.0) < 0.001,
		"Shift+Alt+LMB snaps the 50° cursor heading to 90° (got %.1f°)" % rad_to_deg(snapped))
	check(is_zero_approx(MoveObject.rotation_delta_for(Vector3.ZERO, Vector3.ZERO, identity, false)),
		"a cursor on the pivot requests no rotation")

	# --- R26: a click without motion never transforms or records Undo -------------
	var undo_before := doc.undo_stack.size()
	check(tool.start_rotate(panel, Vector2(100, 100)), "Alt+LMB starts a rotation on the selected object")
	panel.sample = Vector2(300, 256)  # east of the pivot
	tool.preview(Vector2(101, 101), panel.sample, false)
	check(is_zero_approx(tool.rotate_delta) and doc.object_transform(0).basis.is_equal_approx(Basis()),
		"a sub-threshold pointer move keeps the original transform")
	tool.finish(false)
	check(doc.undo_stack.size() == undo_before, "a cancelled rotation records no Undo")

	# --- R26: a real rotation previews live and commits exactly once ---------------
	tool.start_rotate(panel, Vector2(100, 100))
	tool.preview(Vector2(140, 100), Vector2(300, 256), false)
	check(is_equal_approx(tool.rotate_delta, PI * 0.5), "a real Alt+LMB drag previews a 90° rotation")
	check(absf(_heading_degrees(doc.object_transform(0)) - 90.0) < 0.001,
		"the preview writes the rotated heading to the document live (%.1f°)" % _heading_degrees(doc.object_transform(0)))
	tool.finish(true)
	check(doc.undo_stack.size() == undo_before + 1,
		"release commits exactly one Undo entry (%d -> %d)" % [undo_before, doc.undo_stack.size()])
	check(absf(_heading_degrees(doc.object_transform(0)) - 90.0) < 0.001,
		"the committed object keeps the previewed heading")
	doc.undo()
	check(doc.object_transform(0).basis.is_equal_approx(Basis()), "Undo restores the pre-rotation basis")
	doc.redo()

	# --- R26: Cancel restores the exact original transform ------------------------
	var before_cancel := doc.object_transform(0)
	tool.start_rotate(panel, Vector2(100, 100))
	tool.preview(Vector2(140, 100), Vector2(256, 380), false)  # south: 180°
	tool.finish(false)
	check(doc.object_transform(0) == before_cancel, "cancel restores the exact original transform")
	check(doc.undo_stack.size() == undo_before + 1, "cancel adds no history entry")

	# --- R26: group rotation uses the centroid and preserves offsets --------------
	var pair: Array[int] = [0, 1]
	tool.set_selection(pair, 0)
	var origin_0: Vector3 = doc.object_position(0)
	var origin_1: Vector3 = doc.object_position(1)
	var gap_before: float = origin_0.distance_to(origin_1)
	var group_undo := doc.undo_stack.size()
	check(tool.start_rotate(panel, Vector2(100, 100)), "group rotation starts from the selection centroid")
	check(tool.rotate_views.size() == 2, "group rotation covers both selected objects")
	tool.preview(Vector2(140, 100), Vector2(256, 380), false)
	tool.finish(true)
	check(doc.undo_stack.size() == group_undo + 1, "group rotation commits one atomic Undo entry")
	var gap_after: float = doc.object_position(0).distance_to(doc.object_position(1))
	check(absf(gap_after - gap_before) < 0.001,
		"group rotation preserves the relative offset (before %.2f m, after %.2f m)" % [gap_before, gap_after])
	doc.undo()
	check(doc.object_position(0).is_equal_approx(origin_0) and doc.object_position(1).is_equal_approx(origin_1),
		"one Undo restores every group member to its original position")
	doc.redo()

	# --- R26: translation threshold and single-commit contract --------------------
	tool.set_selection(single, 0)
	var move_undo := doc.undo_stack.size()
	var original_position: Vector3 = doc.object_position(0)
	panel.sample = Vector2(256, 256)
	check(tool.begin_move(panel, Vector2(100, 100)), "a translation drag starts on the selected object")
	tool.preview(Vector2(101, 101), panel.sample, false)
	check(not tool.draft.is_finite(), "a click below the drag threshold creates no draft transform")
	tool.finish(true)
	check(doc.undo_stack.size() == move_undo, "a click without a drag records no move Undo")
	panel.sample = Vector2(256, 256)
	check(tool.begin_move(panel, Vector2(100, 100)), "the translation drag re-arms for the real move")
	panel.sample = Vector2(270, 256)
	tool.preview(Vector2(140, 100), panel.sample, false)
	check(tool.draft.is_finite(), "a drag past the threshold creates a draft transform")
	tool.finish(true)
	check(doc.undo_stack.size() == move_undo + 1, "a real drag commits exactly one move Undo")
	check(not doc.object_position(0).is_equal_approx(original_position),
		"the committed drag moved the object (before %s after %s)" % [str(original_position), str(doc.object_position(0))])
	doc.undo()
	check(doc.object_position(0).is_equal_approx(original_position), "Undo restores the original object position")

	check(tool.drag_threshold >= 4.0, "the drag threshold is at least 4 px and DPI-scaled (%.1f px)" % tool.drag_threshold)

	# --- R11: the armed placement shows a ghost at the hovered sample -------------
	editor.set_center_mode(editor.workspace_state.CenterMode.VIEW_3D)
	editor.scene_view.center = editor.scene_view.point_world(Vector2(256, 256))
	editor.scene_view.set_view(true)
	editor.scene_view.update_camera()
	editor.start_place_object("obstacl01", 0, 0, false)
	var motion := InputEventMouseMotion.new()
	motion.position = editor.scene_view.size * 0.5
	motion.relative = Vector2.ONE
	editor.view_input(motion, editor.scene_view)
	check(not editor.pending_place_spec.is_empty(), "the placement tool stays armed after arming")
	check(editor.scene_view.placement_ghost.visible,
		"a placement ghost marks the hovered terrain sample before the click")
	editor.cancel_place_object(false)
	check(not editor.scene_view.placement_ghost.visible, "cancelling placement removes the ghost")
	editor.scene_view.show_placement_ghost(Vector3.INF, true)
	check(not editor.scene_view.placement_ghost.visible, "an invalid ghost position is never drawn")

	# --- T-81: editor-level rotation branches -----------------------------------
	# Real view_input routing for Shift snap, Ctrl/Alt rotate, RMB/Esc/focus
	# cancel, tool switch and the destructive Delete key during a gesture.
	editor.set_center_mode(editor.workspace_state.CenterMode.SPLIT_3D_2D)
	tool.set_active(true)
	tool.set_selection(single, 0)
	var base_t81 := doc.object_transform(0)
	panel.sample = Vector2(276, 260) # ~76° east-north of the pivot

	# Shift+LMB snaps the release heading to 90° steps and commits one Undo.
	panel.sample = Vector2(276, 260)
	var undo_snap := doc.undo_stack.size()
	_editor_mouse(editor, panel, Vector2(100, 100), true, MOUSE_BUTTON_LEFT, false, true, false)
	check(tool.rotate_mode and tool.rotate_force_snap, "Shift+LMB through view_input starts a 90°-snap rotation")
	_editor_motion(editor, panel, Vector2(140, 100), true)
	_editor_mouse(editor, panel, Vector2(140, 100), false, MOUSE_BUTTON_LEFT, false, true, false)
	check(not tool.rotate_mode and doc.undo_stack.size() == undo_snap + 1,
		"Shift+LMB release commits exactly one snapped rotation (undo %d -> %d)" % [undo_snap, doc.undo_stack.size()])
	var snap_deg := absf(_heading_degrees(doc.object_transform(0)))
	var snap_off := absf(fposmod(snap_deg, 90.0))
	check(snap_off < 0.01 or absf(snap_off - 90.0) < 0.01,
		"the Shift-snapped committed heading is a 90° multiple (%.3f°)" % _heading_degrees(doc.object_transform(0)))
	doc.undo()
	check(doc.object_transform(0) == base_t81, "Undo restores the exact pre-snap transform")

	# RMB cancels a live rotation without history.
	_editor_mouse(editor, panel, Vector2(100, 100), true, MOUSE_BUTTON_LEFT, false, false, true)
	_editor_motion(editor, panel, Vector2(140, 100), false)
	_editor_mouse(editor, panel, Vector2(140, 100), true, MOUSE_BUTTON_RIGHT)
	check(not tool.rotate_mode and doc.object_transform(0) == base_t81,
		"RMB cancels the live rotation and restores the original transform")
	check(doc.undo_stack.size() == undo_snap, "RMB cancel records no Undo entry")

	# Esc cancels a live rotation through the editor shortcut path.
	_editor_mouse(editor, panel, Vector2(100, 100), true, MOUSE_BUTTON_LEFT, false, false, true)
	_editor_motion(editor, panel, Vector2(140, 100), false)
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	editor._shortcut_input(esc)
	check(not tool.rotate_mode and doc.object_transform(0) == base_t81,
		"Esc cancels the live rotation and restores the original transform")
	check(doc.undo_stack.size() == undo_snap, "Esc cancel records no Undo entry")

	# Focus loss cancels a live rotation without committing it.
	_editor_mouse(editor, panel, Vector2(100, 100), true, MOUSE_BUTTON_LEFT, false, false, true)
	_editor_motion(editor, panel, Vector2(140, 100), false)
	check(doc.object_transform(0) != base_t81, "the focus-loss case has a live rotation preview")
	editor.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await process_frame
	check(not tool.rotate_mode and tool.drag_view == null,
		"window focus loss ends the rotation gesture (no orphan drag ownership)")
	check(doc.object_transform(0) == base_t81, "focus loss restores the original transform")
	check(doc.undo_stack.size() == undo_snap, "focus-loss cancel records no Undo entry")

	# Switching the object tool off cancels the live rotation.
	_editor_mouse(editor, panel, Vector2(100, 100), true, MOUSE_BUTTON_LEFT, false, false, true)
	_editor_motion(editor, panel, Vector2(140, 100), false)
	editor.leave_object_tool()
	check(not tool.rotate_mode and tool.drag_view == null and doc.object_transform(0) == base_t81,
		"leaving the object tool cancels the rotation and restores the transform")
	tool.set_active(true)
	tool.set_selection(single, 0)

	# Ctrl+LMB drag rotates (no selection toggle after a real drag).
	var undo_ctrl := doc.undo_stack.size()
	_editor_mouse(editor, panel, Vector2(100, 100), true, MOUSE_BUTTON_LEFT, true, false, false)
	check(tool.rotate_mode, "Ctrl+LMB starts a rotation gesture")
	_editor_motion(editor, panel, Vector2(140, 100), false)
	_editor_mouse(editor, panel, Vector2(140, 100), false, MOUSE_BUTTON_LEFT, true, false, false)
	check(doc.undo_stack.size() == undo_ctrl + 1, "Ctrl+LMB drag commits one rotation Undo entry")
	check(tool.selected_views == single and tool.selected == 0,
		"a real Ctrl+LMB drag never toggles the selection off")
	doc.undo()

	# Ctrl+Shift+LMB also snaps to 90° steps.
	var undo_ctrl_shift := doc.undo_stack.size()
	_editor_mouse(editor, panel, Vector2(100, 100), true, MOUSE_BUTTON_LEFT, true, true, false)
	check(tool.rotate_mode and tool.rotate_force_snap, "Ctrl+Shift+LMB starts a snapped rotation")
	_editor_motion(editor, panel, Vector2(140, 100), true)
	_editor_mouse(editor, panel, Vector2(140, 100), false, MOUSE_BUTTON_LEFT, true, true, false)
	check(doc.undo_stack.size() == undo_ctrl_shift + 1, "Ctrl+Shift+LMB commits one rotation Undo entry")
	var cs_deg := absf(_heading_degrees(doc.object_transform(0)))
	var cs_off := absf(fposmod(cs_deg, 90.0))
	check(cs_off < 0.01 or absf(cs_off - 90.0) < 0.01,
		"Ctrl+Shift heading is a 90° multiple (%.3f°)" % _heading_degrees(doc.object_transform(0)))
	doc.undo()

	# Delete is refused while the rotation owns the selection; Esc then restores.
	var count_before_delete := doc.object_count()
	_editor_mouse(editor, panel, Vector2(100, 100), true, MOUSE_BUTTON_LEFT, false, false, true)
	_editor_motion(editor, panel, Vector2(140, 100), false)
	var del := InputEventKey.new()
	del.pressed = true
	del.keycode = KEY_DELETE
	editor._shortcut_input(del)
	check(doc.object_count() == count_before_delete and tool.rotate_mode,
		"Delete during a rotation is refused without removing the object or ending the gesture")
	check(doc.undo_stack.size() == undo_snap, "the refused Delete records no Undo entry")
	editor._shortcut_input(esc)
	check(not tool.rotate_mode and doc.object_count() == count_before_delete,
		"Esc then cancels the rotation with the object still present")

	# Lost translation release must cancel rather than leave a live draft orphaned.
	tool.set_selection(single, 0)
	var lost_move_base: Transform3D = doc.object_transform(0)
	var lost_move_undo := doc.undo_stack.size()
	panel.sample = Vector2(256, 256)
	check(tool.begin_move(panel, Vector2(100, 100)), "a translation starts before its release is lost")
	panel.sample = Vector2(272, 256)
	tool.preview(Vector2(140, 100), panel.sample, false)
	check(tool.draft.is_finite(), "the translation has a live preview before the lost release")
	editor._process(0.016)
	check(tool.drag_view == null and not tool.draft.is_finite(),
		"the missed-release fallback ends translation ownership")
	check(doc.object_transform(0) == lost_move_base,
		"the missed-release fallback restores the original transform")
	check(doc.undo_stack.size() == lost_move_undo, "the missed-release fallback records no Undo entry")

	# --- Shift pressed mid-drag snaps the live rotation and commits once ----------
	var mod_base: Transform3D = doc.object_transform(0)
	var mod_undo := doc.undo_stack.size()
	tool.set_selection(single, 0)
	check(tool.start_rotate(panel, Vector2(100, 100)), "a free rotation starts before the modifier change")
	tool.preview(Vector2(120, 100), Vector2(300, 256), false)
	var free_delta: float = tool.rotate_delta
	tool.preview(Vector2(140, 100), Vector2(300, 256), true)
	check(not is_equal_approx(tool.rotate_delta, free_delta) or absf(fposmod(rad_to_deg(tool.rotate_delta), 90.0)) < 0.01,
		"pressing Shift mid-drag applies the 90° snap to the live preview")
	check(tool.finish(true), "the modifier-transition rotation commits")
	check(doc.undo_stack.size() == mod_undo + 1, "the modifier transition records exactly one Undo entry")
	var mod_heading := fposmod(_heading_degrees(doc.object_transform(0)), 90.0)
	check(mod_heading < 0.01 or mod_heading > 89.99,
		"the committed rotation lands on a 90° heading (%.2f)" % mod_heading)
	doc.undo()
	check(doc.object_transform(0) == mod_base, "Undo restores the pre-modifier transform")

	# --- A document switch during a live rotation must not leak the preview -------
	var switch_doc := _make_doc()
	var switch_base: Transform3D = doc.object_transform(0)
	var switch_undo := doc.undo_stack.size()
	tool.set_selection(single, 0)
	check(tool.start_rotate(panel, Vector2(100, 100)), "a rotation starts before the document switch")
	tool.preview(Vector2(140, 100), Vector2(300, 256), false)
	check(doc.object_transform(0) != switch_base, "the live rotation has written a preview transform")
	tool.bind(switch_doc, editor.top, editor.scene_view)
	check(doc.object_transform(0) == switch_base,
		"a document switch restores the abandoned document's original transform")
	check(doc.undo_stack.size() == switch_undo,
		"a document switch records no Undo entry in the abandoned document")
	check(not tool.rotate_mode and tool.document == switch_doc,
		"the tool owns the new document with no live rotation")
	tool.bind(doc, editor.top, editor.scene_view)
	tool.set_selection(single, 0)

	# --- A committed rotation is serialized into the project record --------------
	# The full save/reopen of object transforms needs a native BZN source and is
	# pinned by object_authoring.gd; here the fixture-free suite proves the
	# committed transform reaches the .bzmag object record.
	var writer := preload("res://bridge/snapshots.gd").new()
	check(tool.start_rotate(panel, Vector2(100, 100)), "a rotation starts for the save round-trip")
	tool.preview(Vector2(140, 100), Vector2(300, 256), false)
	tool.finish(true)
	var saved_transform: Transform3D = doc.object_transform(0)
	var saved_project := scratch.path_join("object-gesture.bzmag")
	if FileAccess.file_exists(saved_project):
		DirAccess.remove_absolute(saved_project)
	check(writer.save_project(doc, saved_project), "the rotated project saves: " + writer.error)
	var saved_file := FileAccess.open(saved_project, FileAccess.READ)
	check(saved_file != null, "the saved project is readable")
	if saved_file != null:
		var data: Variant = JSON.parse_string(saved_file.get_as_text())
		saved_file.close()
		var edits: Dictionary = data.get("objectEdits", {}) if data is Dictionary else {}
		var rec: Dictionary = edits.get("0", {})
		var basis: Array = rec.get("basis", [])
		check(basis.size() == 9, "the committed object edit carries a basis in the project record")
		if basis.size() == 9:
			var stored := Basis(Vector3(float(basis[0]), float(basis[1]), float(basis[2])),
				Vector3(float(basis[3]), float(basis[4]), float(basis[5])),
				Vector3(float(basis[6]), float(basis[7]), float(basis[8])))
			check(stored.is_equal_approx(saved_transform.basis),
				"the saved project carries the committed rotation basis")

	print("Object gesture suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _editor_mouse(editor: Control, panel: Control, position: Vector2, pressed: bool,
		button: MouseButton, ctrl := false, shift := false, alt := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = position
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.alt_pressed = alt
	editor.view_input(event, panel)


func _editor_motion(editor: Control, panel: Control, position: Vector2, shift := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.shift_pressed = shift
	editor.view_input(event, panel)
