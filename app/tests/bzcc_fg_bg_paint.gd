extends SceneTree
## Focused Wave A suite: BZCC Foreground/Background LMB/RMB painting, zero RMB
## orbit/paint collision, uniform wireframe LOD world pitch (R01), R25 object attributes
## quick rotate / grid snap / read-only orientation & ODF inspection, and R26 Shift+LMB
## 90° snap rotation.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const BrushPanel := preload("res://tools/brush_panel.gd")
const MoveObject := preload("res://tools/move_object.gd")

var failures := 0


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
	var flat_bytes := Terrain.create_flat(Vector2i(-128, -128), Vector2i(256, 256), 100.0, 0)
	check(terrain.decode(flat_bytes), "decode synthetic 256x256 flat terrain")
	doc.package.terrain = terrain
	doc.package.granularity = 0.1
	doc.base_heights = terrain.heights.duplicate()
	for idx in 2:
		doc.package.objects.append({
			"transform": Transform3D(Basis(), Vector3(float(idx) * 12.0, 100.0, 0.0)),
			"odf": "uepool01" if idx == 0 else "morock03",
			"label": "",
			"team": 0,
		})
	return doc


func _await_wire(view) -> void:
	var guard := 0
	while guard < 900:
		if view.has_method("wire_build_active") and bool(view.wire_build_active()):
			await process_frame
			guard += 1
			continue
		break


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-wave-a")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("wave-a.cfg")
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

	# --- R01: uniform wireframe world pitch across LOD 1, 2 and 4 --------------
	editor.scene_view.wire_grid_step = 0
	editor.show_wire(true)
	await _await_wire(editor.scene_view)
	editor.scene_view.distance = 800.0
	editor.scene_view.pitch = 1.0
	editor.scene_view.update_camera()
	await _await_wire(editor.scene_view)
	var s1: int = editor.scene_view.wire_decimation(1)
	var s2: int = editor.scene_view.wire_decimation(2)
	var s4: int = editor.scene_view.wire_decimation(4)
	check(s1 * 1 == s2 * 2 and s2 * 2 == s4 * 4,
		"R01: LOD 1/2/4 chunks share one identical world wire pitch (%d*1=%d, %d*2=%d, %d*4=%d)" % [s1, s1, s2, s2 * 2, s4, s4 * 4])
	# Verify no horizontal row flooding in _update_chunk_wire
	var any_wire: MeshInstance3D = editor.scene_view.wire_meshes.values()[0]
	var step0: int = int(editor.scene_view.chunk_steps.values()[0])
	var stride0: int = editor.scene_view.wire_decimation(step0)
	var grid_n := (64 / step0) + 1
	var kept_lines := int(ceil(float(grid_n - 1) / float(stride0))) + 1
	var expected_idx := 2 * kept_lines * (grid_n - 1) * 2
	var actual_idx: int = any_wire.mesh.surface_get_array_index_len(0)
	check(actual_idx == expected_idx,
		"R01: chunk wire decimates BOTH rows and columns cleanly (actual=%d expected=%d)" % [actual_idx, expected_idx])
	editor.show_wire(false)

	# --- R09: BZCC LMB Foreground / RMB Background with zero RMB orbit collision -
	editor.activate_terrain_brush()
	editor.brush_panel.set_rmb_background_paint(true)
	editor.brush_panel.set_mode(BrushPanel.Mode.PAINT)
	editor.brush_panel.target.value = 140.0
	editor.brush_panel.bg_target.value = 60.0
	editor.brush_panel.set_pressure(100)
	editor.brush_panel.set_brush_size(8)
	editor.brush_panel.set_shape(Document.BrushShape.SQUARE)

	editor.scene_view.center = editor.scene_view.point_world(Vector2(128, 128))
	editor.scene_view.set_view(true)
	editor.scene_view.update_camera()
	var yaw_before: float = editor.scene_view.yaw
	var pitch_before: float = editor.scene_view.pitch
	var hist_before: int = editor.view_history.size()
	var center_px: Vector2 = editor.top.view_rect().get_center()

	# LMB paints Foreground height (140 m)
	var lmb := InputEventMouseButton.new()
	lmb.button_index = MOUSE_BUTTON_LEFT
	lmb.position = center_px
	lmb.pressed = true
	editor.view_input(lmb, editor.top)
	lmb.pressed = false
	editor.view_input(lmb, editor.top)
	var center_idx := 128 * 256 + 128
	check(doc.package.terrain.heights[center_idx] > 120.0,
		"R09: LMB paints Foreground height toward 140 m (got %.1f)" % doc.package.terrain.heights[center_idx])

	# RMB paints Background height (60 m) in 3D view WITHOUT orbiting or pushing camera history!
	var scene_px: Vector2 = editor.scene_view.size * 0.5
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.position = scene_px
	rmb.pressed = true
	editor.view_input(rmb, editor.scene_view)
	var drag := InputEventMouseMotion.new()
	drag.position = scene_px + Vector2(20, 10)
	drag.relative = Vector2(20, 10)
	drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	editor.view_input(drag, editor.scene_view)
	rmb.pressed = false
	editor.view_input(rmb, editor.scene_view)
	check(is_equal_approx(editor.scene_view.yaw, yaw_before) and is_equal_approx(editor.scene_view.pitch, pitch_before),
		"R09: RMB Background paint in 3D view NEVER orbits camera simultaneously")
	check(editor.view_history.size() == hist_before,
		"R09: RMB Background paint never pollutes camera Back history")
	check(doc.package.terrain.heights[center_idx] < 100.0,
		"R09: RMB paints Background height toward 60 m (got %.1f)" % doc.package.terrain.heights[center_idx])

	# Alt+RMB still orbits cleanly without painting!
	var edits_before: int = doc.undo_stack.size()
	var alt_rmb := InputEventMouseButton.new()
	alt_rmb.button_index = MOUSE_BUTTON_RIGHT
	alt_rmb.alt_pressed = true
	alt_rmb.position = scene_px
	alt_rmb.pressed = true
	editor.view_input(alt_rmb, editor.scene_view)
	var alt_drag := InputEventMouseMotion.new()
	alt_drag.position = scene_px + Vector2(30, 0)
	alt_drag.relative = Vector2(30, 0)
	alt_drag.alt_pressed = true
	alt_drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	editor.view_input(alt_drag, editor.scene_view)
	alt_rmb.pressed = false
	editor.view_input(alt_rmb, editor.scene_view)
	check(not is_equal_approx(editor.scene_view.yaw, yaw_before),
		"R09: Alt+RMB orbits 3D camera cleanly when RMB Background paint is active")
	check(doc.undo_stack.size() == edits_before,
		"R09: Alt+RMB orbit never paints terrain or creates Undo")

	# Color & Tile FG/BG parity
	editor.brush_panel.surface.select(1)
	editor.brush_panel.update_buttons()
	editor.brush_panel.rgb.text = "#FF0000"
	editor.brush_panel.bg_rgb.text = "#0000FF"
	doc.begin_stroke(Terrain.Layer.COLOR)
	editor.brush_panel.apply_dab(doc, Vector2(64, 64), 1.0, false, false)
	doc.end_stroke()
	var fg_c := doc.package.terrain.color_at(64, 64)
	check(fg_c.r > fg_c.b, "R09: LMB Color paints Foreground RGB (#FF0000)")
	doc.begin_stroke(Terrain.Layer.COLOR)
	editor.brush_panel.apply_dab(doc, Vector2(64, 64), 1.0, false, true)
	doc.end_stroke()
	var bg_c := doc.package.terrain.color_at(64, 64)
	check(bg_c.b > bg_c.r, "R09: RMB Color paints Background RGB (#0000FF)")

	editor.brush_panel.surface.select(2)
	editor.brush_panel.update_buttons()
	editor.brush_panel.texture_slot.value = 3
	editor.brush_panel.bg_texture_slot.value = 7
	doc.begin_stroke(Terrain.Layer.TILES)
	editor.brush_panel.apply_dab(doc, Vector2(80, 80), 1.0, false, false)
	doc.end_stroke()
	check((doc.package.terrain.material_value(Terrain.Layer.TILES, doc.package.terrain.block_at(Vector2i(80, 80))) & 15) == 3,
		"R09: LMB Tile paints Foreground slot 3")
	doc.begin_stroke(Terrain.Layer.TILES)
	editor.brush_panel.apply_dab(doc, Vector2(80, 80), 1.0, false, true)
	doc.end_stroke()
	check((doc.package.terrain.material_value(Terrain.Layer.TILES, doc.package.terrain.block_at(Vector2i(80, 80))) & 15) == 7,
		"R09: RMB Tile paints Background slot 7")

	# Persist setting check
	var saved := ConfigFile.new()
	check(saved.load(cfg_path) == OK and bool(saved.get_value("ui", "rmb_background_paint", false)) == true,
		"R09: RMB Background paint setting persists in editor.cfg")

	# --- R25: Object Attributes Quick Rotate, Grid Snap, Read-only Pitch/Roll/Scale --
	var oa = editor.object_attributes
	oa.refresh(doc, 0)
	check(oa.orientation_readonly_label.text.contains("Pitch") and oa.orientation_readonly_label.text.contains("Roll") and oa.orientation_readonly_label.text.contains("Scale"),
		"R25: Attributes explicitly display read-only Pitch/Roll/Scale")
	var yaw0: float = rad_to_deg(MoveObject.heading(doc.object_transform(0).basis))
	var undo_r: int = doc.undo_stack.size()
	oa.quick_rotate_selected(90.0)
	var yaw1: float = rad_to_deg(MoveObject.heading(doc.object_transform(0).basis))
	check(doc.undo_stack.size() == undo_r + 1 and absf(wrapf(yaw1 - yaw0 - 90.0, -180.0, 180.0)) < 0.2,
		"R25: Quick Rotate +90° rotates selected object in 1 undo step (%.1f -> %.1f)" % [yaw0, yaw1])
	oa.grid_snap_check.button_pressed = true
	oa.pos_x.set_value_no_signal(11.3)
	oa.pos_z.set_value_no_signal(-5.7)
	oa.apply_transform()
	check(is_equal_approx(doc.object_position(0).x, 12.0) and is_equal_approx(doc.object_position(0).z, -6.0),
		"R25: Grid Snap on Apply snaps X/Z to 2 m native terrain grid (got %.1f, %.1f)" % [doc.object_position(0).x, doc.object_position(0).z])
	var both: Array[int] = [0, 1]
	oa.refresh_selection(doc, both)
	check(not oa.rot_p90_btn.disabled and not oa.dup_btn.disabled and not oa.remove_btn.disabled,
		"R25: Multi-select enables Quick Rotate, Duplicate and Remove")
	var undo_grp: int = doc.undo_stack.size()
	oa.quick_rotate_selected(-90.0)
	check(doc.undo_stack.size() == undo_grp + 1, "R25: Multi-select Quick Rotate commits 1 atomic undo step")

	# --- R26: Shift+LMB 90° snap rotate with active selection ------------------
	editor._toggle_move_objects(true)
	var sel0: Array[int] = [0]
	editor.object_tool.set_selection(sel0, 0)
	var s_lmb := InputEventMouseButton.new()
	s_lmb.button_index = MOUSE_BUTTON_LEFT
	s_lmb.shift_pressed = true
	s_lmb.position = center_px
	s_lmb.pressed = true
	editor.view_input(s_lmb, editor.top)
	check(editor.object_tool.rotate_mode and editor.object_tool.rotate_force_snap,
		"R26: Shift+LMB with active selection arms 90°-snapped rotation")
	editor.object_tool.preview(center_px + Vector2(40, 0), Vector2(180, 150), false)
	var snapped_deg: float = absf(rad_to_deg(MoveObject.heading(doc.object_transform(0).basis)))
	var rem: float = fmod(snapped_deg + 0.05, 90.0)
	check(rem < 0.2, "R26: Shift+LMB rotation snaps heading to exact 90° increment (got %.2f°)" % snapped_deg)
	s_lmb.pressed = false
	editor.view_input(s_lmb, editor.top)
	check(not editor.object_tool.rotate_mode, "R26: releasing Shift+LMB commits and exits rotation cleanly")

	print("Wave A BZCC FG/BG, Wireframe LOD, Attributes & Shift-Rotate suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
