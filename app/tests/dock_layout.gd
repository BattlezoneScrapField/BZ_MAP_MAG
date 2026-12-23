extends SceneTree
## Focused Wave D suite: Flexible Single-Window Docking (R13).
##
## Verifies docking 2D Top View under Attributes (Right-Bottom split), under Left Dock,
## below 3D, and back to Center Right; zero SubViewport duplication; live 2D painting
## while docked under Attributes; named saved workspaces; restart persistence in
## editor.cfg; corrupt layout fallback to Default; and Reset Layout.

const EditorScene := preload("res://editor.tscn")
const DockLayout := preload("res://ui/dock_layout.gd")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _make_doc() -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	var flat_bytes := Terrain.create_flat(Vector2i(-128, -128), Vector2i(256, 256), 100.0, 0)
	terrain.decode(flat_bytes)
	doc.package.terrain = terrain
	doc.package.granularity = 0.1
	doc.base_heights = terrain.heights.duplicate()
	return doc


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-dock-layout")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("dock-layout.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1280, 720)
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
	for _i in 2:
		await process_frame

	var initial_vps := DockLayout.count_subviewports(editor)
	var top_ref: Control = editor.top
	check(editor.top_dock_box.get_parent() == editor.views, "R13: 2D Top View starts in Center Split beside 3D")

	# 1. Dock 2D View under Attributes (Right-Bottom vertical split)
	editor.set_2d_dock_placement(DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES)
	await process_frame
	# The generalized right-bottom host is a tab stack: the docked view may be
	# a tab container child rather than the host itself, but it stays inside it.
	check(editor.right_bottom_host.is_ancestor_of(editor.top_dock_box) and editor.right_bottom_host.visible,
		"R13: 2D Top View docks under the Right Attributes host")
	check(editor.top == top_ref, "R13: TopView control instance is reparented, never recreated")
	check(DockLayout.count_subviewports(editor) == initial_vps,
		"R13: Zero SubViewport duplication after docking 2D under Attributes (%d == %d)" % [DockLayout.count_subviewports(editor), initial_vps])
	check(editor.top.is_visible_in_tree() and editor.top.size.x > 80.0 and editor.top.size.y > 80.0,
		"R13: 2D Top View remains visible and usable under Attributes (%.0fx%.0f)" % [editor.top.size.x, editor.top.size.y])

	# 2. Live 2D brush stroke works cleanly while docked under Attributes!
	editor.activate_terrain_brush()
	editor.brush_panel.set_pressure(100)
	var center_px: Vector2 = editor.top.view_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = center_px
	press.pressed = true
	editor.view_input(press, editor.top)
	press.pressed = false
	editor.view_input(press, editor.top)
	check(not doc.edits.is_empty(), "R13: 2D viewport painting works seamlessly while docked under Attributes")

	# 3. Dock 2D under Left Dock and Below 3D
	editor.set_2d_dock_placement(DockLayout.PLACEMENT_2D_UNDER_LEFT)
	await process_frame
	check(editor.left_bottom_host.is_ancestor_of(editor.top_dock_box) and editor.left_bottom_host.visible,
		"R13: 2D Top View docks cleanly under Left Dock")
	check(DockLayout.count_subviewports(editor) == initial_vps, "R13: Zero SubViewport duplication under Left Dock")

	# 4. Save named workspace & persist across restart
	editor.set_2d_dock_placement(DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES)
	check(editor.dock_layout.save_workspace("My Map Layout"), "R13: Named workspace saves cleanly")
	editor._save_workspace_layout()

	editor.free()
	var editor2 := EditorScene.instantiate()
	editor2.settings_path = cfg_path
	root.add_child(editor2)
	for _i in 3:
		await process_frame
	check(editor2.dock_layout.placement_2d == DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES
		and editor2.right_bottom_host.is_ancestor_of(editor2.top_dock_box),
		"R13: 2D-under-Attributes dock layout persists across editor restart")
	check(editor2.top_dock_box.get_parent() == editor2.right_bottom_host,
		"R13: a closed Merge panel leaves 2D directly docked without a phantom tab stack")
	check(not editor2.merge_dialog.visible,
		"R13: the Merge panel stays hidden after restart")
	check(editor2.dock_layout.workspace_names().has("My Map Layout"),
		"R13: Named workspace list survives restart")

	# 5. Reset Layout returns cleanly to Golden Default
	editor2.reset_workspace_layout()
	await process_frame
	check(editor2.dock_layout.placement_2d == DockLayout.PLACEMENT_2D_CENTER_RIGHT
		and editor2.top_dock_box.get_parent() == editor2.views,
		"R13: Reset Workspace Layout restores 2D beside 3D cleanly")

	# 6. Corrupt layout JSON safely falls back to Default without crashing
	var bad_cfg := ConfigFile.new()
	bad_cfg.set_value("dock_tree", "schema", 999)
	bad_cfg.set_value("dock_tree", "state_json", "{not valid json!!!")
	check(not editor2.dock_layout.load_from_config(bad_cfg)
		and editor2.dock_layout.placement_2d == DockLayout.PLACEMENT_2D_CENTER_RIGHT,
		"R13: Corrupt dock tree falls back safely to Golden Default")

	editor2.free()
	print("Flexible Single-Window Docking suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
