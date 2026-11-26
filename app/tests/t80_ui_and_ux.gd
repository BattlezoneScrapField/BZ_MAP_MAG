extends SceneTree
## T-80 Comprehensive Verification & Visual Proof Suite (SRC-034: ALL 13 User Requests).
##
## Verifies deterministically (and captures real GPU screenshots when not headless):
##  1. Configurable static grid/wireframe density across zoom (+ Auto mode + persistence)
##  2. Unsaved-changes confirmation on app close & new/open + window '*' dirty title
##  3. Favorites removed from main toolbar, embedded inside FileDialog with Remove button
##  4. Dedicated Textures / 16 Tiles (0..15) panel + FG/BG paint + slot edit -> BZMAG & TRN
##  5. Instant reference-like tool/mode palettes + draggable/RMB-editable/Edit-Mode palettes
##  6. Layers panel empty-space fix (hidden mask thumb when texture == null)
##  7. Program icon (app/assets/icon.png + multi-res icon.ico + project/export wiring)
##  8. UI Refactoring (tools & modes front-and-center)
##  9. Dynamic even distribution across top bars (no giant empty right void)
## 10. Cinema 4D / Houdini / Blender generalized docking + magnetic overlay + tab stacking
## 11. ALL panels undockable into real movable Windows & cleanly re-dockable (0 SubViewport dup)
## 12. 3D/2D selection outline + Ctrl+hold/drag smooth/90-snap rotation vs Ctrl+click multi-select
## 13. Zero false [MISS] on Stock & custom:unknown maps + Steam BZ2R auto-discovery

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const DockLayout := preload("res://ui/dock_layout.gd")
const MoveObject := preload("res://tools/move_object.gd")
const NativeAssets := preload("res://formats/native_assets.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _save_shot(scratch: String, filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(scratch.path_join(filename))


func _find_button_by_tooltip(node: Node, needle: String) -> Button:
	if node is Button and String((node as Button).tooltip_text).to_lower().contains(needle.to_lower()):
		return node as Button
	for ch in node.get_children(true):
		var found := _find_button_by_tooltip(ch, needle)
		if found != null:
			return found
	return null


func _has_fav_path(favs: PackedStringArray, target: String) -> bool:
	var norm := target.replace("\\", "/").trim_suffix("/")
	for f in favs:
		if String(f).replace("\\", "/").trim_suffix("/") == norm:
			return true
	return false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4:
		printerr("Pass brave_bzn plgr_bzn game_dir scratch_dir [optional_vrv_dir]")
		quit(2)
		return
	var brave_bzn := args[0]
	var plgr_bzn := args[1]
	var game_dir := args[2]
	var scratch := args[3]
	var vrv_dir := args[4] if args.size() >= 5 else ""
	DirAccess.make_dir_recursive_absolute(scratch)

	var cfg_path := scratch.path_join("t80-editor.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1440, 840)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	editor.size = Vector2(1440, 840)
	for _i in 4:
		await process_frame

	# =========================================================================
	# 7. Program Icon assets & config wiring
	# =========================================================================
	check(FileAccess.file_exists("res://assets/icon.png"), "R007: app/assets/icon.png exists")
	check(FileAccess.file_exists("res://assets/icon.ico"), "R007: app/assets/icon.ico exists")
	var icon_img := Image.new()
	check(icon_img.load(ProjectSettings.globalize_path("res://assets/icon.png")) == OK and icon_img.get_width() >= 256,
		"R007: icon.png decodes cleanly (>=256px)")
	var proj_txt := FileAccess.get_file_as_string("res://project.godot")
	check(proj_txt.contains('config/icon="res://assets/icon.png"') and proj_txt.contains('config/windows_native_icon="res://assets/icon.ico"'),
		"R007: project.godot wires config/icon and config/windows_native_icon")
	var exp_txt := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(exp_txt.contains('application/icon="res://assets/icon.ico"'),
		"R007: export_presets.cfg wires application/icon")

	# =========================================================================
	# 13. Auto-discovery & Zero false [MISS] on Stock + custom:unknown maps
	# =========================================================================
	var writer := Snapshots.new()
	var run_tag := writer.nonce().left(8)
	var stock_dir := scratch.path_join("t80-stock-map-" + run_tag)
	check(writer.create_native_flat_map(plgr_bzn, stock_dir, 1024, 100.0, "", {
		"mod_profile": "stock", "mission_profile": "strategy", "configure_mission": true, "sync_mission_dll": true, "sanitize_stock_objects": true,
	}), "R013: stage Stock 1192 fixture: " + writer.error)
	var stock_bzn := stock_dir.path_join(plgr_bzn.get_file())

	# Even before manually setting game_path, verify resolve_dependency_stack("custom:unknown", game_dir) includes Stock native roots!
	editor.mod_registry.discover_installed(game_dir, vrv_dir)
	var unk_stack: Dictionary = editor.mod_registry.resolve_dependency_stack("custom:unknown", game_dir, vrv_dir)
	check(not bool(unk_stack.get("knownProfile", true)) and not bool(unk_stack.get("complete", true)),
		"R013: custom:unknown still truthfully reports knownProfile=false and complete=false")
	check((unk_stack.get("dependencyStack", []) as Array).size() >= 1,
		"R013: custom:unknown dependencyStack includes Stock native roots (got %d)" % (unk_stack.get("dependencyStack", []) as Array).size())

	editor.game_path.text = game_dir
	editor.vrv_path.text = vrv_dir
	check(editor.open_map(brave_bzn), "Open Brave map for T-80 UX verification")
	for _i in 3:
		await process_frame

	# Force custom:unknown on Brave and open Object Browser -> Stock ODFs must NOT show [MISS]!
	editor.document.mod_profile = "custom:unknown"
	editor.open_object_browser()
	await process_frame
	var miss_stock := 0
	var avail_stock := 0
	for entry: Dictionary in editor.object_browser.catalog_entries:
		var stem := String(entry.get("stem", ""))
		if stem in ["ibpgen", "morock03", "mopalm02", "pspwn_1", "uepool01", "npscrx"]:
			if String(entry.get("assetAvailability", "")) == "MISSING":
				miss_stock += 1
			else:
				avail_stock += 1
	check(miss_stock == 0 and avail_stock == 6,
		"R013: Stock verified objects show AVAILABLE (not [MISS]) even on custom:unknown map (avail=%d, miss=%d)" % [avail_stock, miss_stock])
	editor.document.mod_profile = "stock"
	editor.open_object_browser()
	await process_frame

	# =========================================================================
	# 1. Configurable static grid/wireframe density across zoom
	# =========================================================================
	editor.show_wire(true)
	editor.set_wire_grid_step(4) # 8m static
	editor.scene_view.distance = 80.0
	editor.scene_view.update_camera()
	var pitch_close: int = editor.scene_view.wire_world_pitch()
	editor.scene_view.distance = 2200.0
	editor.scene_view.update_camera()
	var pitch_far: int = editor.scene_view.wire_world_pitch()
	check(pitch_close == 4 and pitch_far == 4,
		"R001: Static 8m grid density does not change on zoom (close=%d, far=%d)" % [pitch_close, pitch_far])
	editor.set_wire_grid_step(8) # 16m static
	editor.scene_view.distance = 120.0
	editor.scene_view.update_camera()
	var p16_close: int = editor.scene_view.wire_world_pitch()
	editor.scene_view.distance = 2400.0
	editor.scene_view.update_camera()
	var p16_far: int = editor.scene_view.wire_world_pitch()
	check(p16_close == 8 and p16_far == 8,
		"R001: Static 16m grid density stays constant across zoom (close=%d, far=%d)" % [p16_close, p16_far])
	editor.set_wire_grid_step(0) # Auto mode still works dynamically
	editor.scene_view.distance = 50.0
	editor.scene_view.update_camera()
	var pauto_close: int = editor.scene_view.wire_world_pitch()
	editor.scene_view.distance = 3200.0
	editor.scene_view.update_camera()
	var pauto_far: int = editor.scene_view.wire_world_pitch()
	check(pauto_far > pauto_close,
		"R001: Optional Auto grid mode adapts across zoom (%d -> %d)" % [pauto_close, pauto_far])
	editor.set_wire_grid_step(4)
	editor.show_wire(false)

	# =========================================================================
	# 3. Favorites removed from main toolbar + embedded Remove inside FileDialog
	# =========================================================================
	var main_top_has_fav := false
	var cur_p: Node = editor.favorites_row.get_parent()
	while cur_p != null:
		if cur_p == editor.open_dialog:
			break
		if cur_p == editor:
			main_top_has_fav = true
			break
		cur_p = cur_p.get_parent()
	check(not main_top_has_fav, "R003: Favorites bar is removed from the main editor toolbar")
	var fav_rm_btn := _find_button_by_tooltip(editor.open_dialog, "Remove selected favorite")
	check(fav_rm_btn != null, "R003: FileDialog Favorites header has an injected Remove button")
	var fav_dir := scratch.path_join("t80-fav-folder")
	DirAccess.make_dir_recursive_absolute(fav_dir)
	var fav_keep := fav_dir.path_join("keep.txt")
	var f := FileAccess.open(fav_keep, FileAccess.WRITE)
	f.store_string("untouched")
	f.close()
	editor.add_favorite(fav_dir)
	editor.sync_dialog_favorites(editor.open_dialog)
	check(_has_fav_path(editor.open_dialog.get_favorite_list(), fav_dir),
		"R003: FileDialog native Favorites list mirrors app favorites")
	editor.open_dialog.popup_centered_ratio(0.62)
	await process_frame
	await process_frame
	_save_shot(scratch, "t80-file-dialog-favorites.png")
	editor.open_dialog.hide()
	editor.remove_favorite(fav_dir)
	check(not _has_fav_path(editor.open_dialog.get_favorite_list(), fav_dir),
		"R003: Removing favorite clears it from FileDialog native Favorites list")
	check(FileAccess.file_exists(fav_keep), "R003: Removing favorite never touches files on disk")

	# =========================================================================
	# 6. Layers panel empty-space bug fixed
	# =========================================================================
	editor.left_tabs.current_tab = 1 # Layers
	await process_frame
	check(not editor.layers_panel.sculpt_mask_thumb.visible and not editor.layers_panel.color_mask_thumb.visible,
		"R006: Mask thumbnail placeholders stay hidden when no mask exists (zero blank gap)")
	editor.document.add_sculpt_layer()
	editor.document.add_sculpt_mask(0)
	editor.layers_panel.refresh()
	await process_frame
	check(editor.layers_panel.sculpt_mask_thumb.visible,
		"R006: Mask thumbnail becomes visible once a real mask exists")
	editor.document.undo()
	editor.document.undo()
	editor.layers_panel.refresh()

	# =========================================================================
	# 4. Textures / 16 Tiles (0..15) panel + slot edit -> BZMAG & native TRN
	# =========================================================================
	check(editor.left_tabs.get_tab_count() >= 5 and editor.left_tabs.get_tab_title(4) == "Textures",
		"R004: Left dock exposes dedicated Textures tab at index 4 (keeping Layers at 1)")
	editor.open_textures_panel()
	await process_frame
	check(editor.textures_panel.is_visible_in_tree() and editor.textures_panel._slot_buttons.size() == 16,
		"R004: Textures panel displays all 16 native tile slots (0..15)")
	editor.textures_panel._on_slot_pressed(3)
	var t_wait0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_wait0 < 6000:
		await process_frame
		if editor.object_thread == null or not editor.object_thread.is_started():
			break
	await process_frame
	check(int(editor.brush_panel.texture_slot.value) == 3 and editor.brush_panel.surface.selected == 2,
		"R004: Clicking slot #03 activates Tile Paint on FG slot 3")
	# Pick a texture that the game/profile index really resolves on disk. A TRN string
	# alone does not prove the asset exists, so the oracle checks the decoded index.
	editor._populate_available_textures()
	var env: Dictionary = editor.mod_registry.resolve_content_environment(editor.document, game_dir, vrv_dir)
	var assets := NativeAssets.new()
	assets.index_game(game_dir, String(env["mapFolder"]), env["linkedFolders"] + env["modAssetRoots"], String(env["modProfile"]))
	var real_tile := ""
	for name_v: String in editor.textures_panel._available_textures:
		if name_v.to_lower().ends_with(".dds") or name_v.to_lower().ends_with(".tga"):
			if assets.index.has(name_v) and FileAccess.file_exists(String(assets.index[name_v])):
				real_tile = name_v
				break
	check(not real_tile.is_empty(), "R004: an indexed game/mod .dds or .tga tile resolves to a real file")
	editor.textures_panel.selected_slot = 2
	editor.textures_panel.slot_name_edit.text = real_tile
	editor.textures_panel.apply_slot_edit()
	check(not real_tile.is_empty() and editor.document.effective_tile_texture(2) == real_tile,
		"R004: Editing TileTexture2 updates document live with the resolved tile '%s'" % real_tile)
	var t_wait1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_wait1 < 6000:
		await process_frame
		if editor.object_thread == null or not editor.object_thread.is_started():
			break
	await process_frame
	_save_shot(scratch, "t80-textures-tiles.png")

	var bzmag_path := scratch.path_join("t80-tile-test-%s.bzmag" % run_tag)
	check(writer.save_project(editor.document, bzmag_path), "R004: Save .bzmag with tile texture override: " + writer.error)
	var exp_dir := scratch.path_join("t80-tile-export-" + run_tag)
	check(writer.export_native(editor.document, exp_dir), "R004: Export native map with tile texture override: " + writer.error)
	var exp_trn := FileAccess.get_file_as_string(exp_dir.path_join("braveliltoaster.trn"))
	check(not real_tile.is_empty() and exp_trn.contains(real_tile),
		"R004: Exported native .trn contains the resolved TileTexture2='%s'" % real_tile)
	var reopened := Document.new()
	check(reopened.open(bzmag_path) and reopened.effective_tile_texture(2) == real_tile,
		"R004: Reopened .bzmag preserves the resolved TileTexture2")
	editor.document.undo()
	check(editor.document.effective_tile_texture(2) != real_tile,
		"R004: Undo restores original TileTexture2 cleanly")

	# =========================================================================
	# 12. 3D/2D Selection Outline + Ctrl+hold/drag Rotation vs Ctrl+click Select
	# =========================================================================
	editor.open_map(stock_bzn)
	for _i in 3:
		await process_frame
	editor.document.place_native_object("morock03", Vector3(0.0, 100.0, 0.0), 0)
	editor.document.place_native_object("morock01", Vector3(24.0, 100.0, 0.0), 0)
	if DisplayServer.get_name() != "headless":
		editor.objects_button.set_pressed_no_signal(true)
		editor.toggle_objects()
		var t_wait2 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t_wait2 < 6000:
			await process_frame
			if editor.object_thread == null or not editor.object_thread.is_started():
				break
	editor._toggle_move_objects(true)
	var sel0: Array[int] = [0]
	editor.select_object_views(sel0)
	editor.focus_object_view(0)
	editor.scene_view.distance = 45.0
	editor.scene_view.update_camera()
	await process_frame
	await process_frame
	check(editor.scene_view.object_selection_outline.visible,
		"R012: 3D selection outline renders visibly for selected object")
	_save_shot(scratch, "t80-selection-outline.png")

	# Ctrl+LMB hold + drag rotates selected object (1 Undo), whereas stationary Ctrl+LMB toggles selection!
	var orig_basis: Basis = editor.document.object_transform(0).basis
	var undo_before: int = editor.document.undo_stack.size()
	var center_px: Vector2 = editor.top.path_point_pixel(Vector2(editor.document.object_position(0).x, editor.document.object_position(0).z))
	var press_ev := InputEventMouseButton.new()
	press_ev.button_index = MOUSE_BUTTON_LEFT
	press_ev.pressed = true
	press_ev.ctrl_pressed = true
	press_ev.position = center_px
	editor.view_input(press_ev, editor.top)
	var drag_ev := InputEventMouseMotion.new()
	drag_ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag_ev.ctrl_pressed = true
	drag_ev.position = center_px + Vector2(60.0, 0.0)
	editor.view_input(drag_ev, editor.top)
	var rel_ev := InputEventMouseButton.new()
	rel_ev.button_index = MOUSE_BUTTON_LEFT
	rel_ev.pressed = false
	rel_ev.ctrl_pressed = true
	rel_ev.position = center_px + Vector2(60.0, 0.0)
	editor.view_input(rel_ev, editor.top)
	check(not editor.document.object_transform(0).basis.is_equal_approx(orig_basis),
		"R012: Ctrl+LMB hold/drag rotates selected object")
	check(editor.document.undo_stack.size() == undo_before + 1,
		"R012: Ctrl+LMB hold/drag commits exactly 1 Undo")
	editor.document.undo()
	check(editor.document.object_transform(0).basis.is_equal_approx(orig_basis),
		"R012: Undo restores pre-Ctrl-rotation basis")

	# Stationary Ctrl+LMB click on second object without drag preserves additive multi-select!
	var obj1_pos: Vector3 = editor.document.object_position(1)
	var obj1_px: Vector2 = editor.top.path_point_pixel(Vector2(obj1_pos.x, obj1_pos.z))
	var click_dn := InputEventMouseButton.new()
	click_dn.button_index = MOUSE_BUTTON_LEFT
	click_dn.pressed = true
	click_dn.ctrl_pressed = true
	click_dn.position = obj1_px
	editor.view_input(click_dn, editor.top)
	var click_up := InputEventMouseButton.new()
	click_up.button_index = MOUSE_BUTTON_LEFT
	click_up.pressed = false
	click_up.ctrl_pressed = true
	click_up.position = obj1_px
	editor.view_input(click_up, editor.top)
	check(editor.object_tool.selected_views.size() == 2 and editor.object_tool.selected_views.has(0) and editor.object_tool.selected_views.has(1),
		"R012: Stationary Ctrl+LMB click preserves additive multi-select (got %s)" % str(editor.object_tool.selected_views))

	# =========================================================================
	# 2. Unsaved-changes close confirmation + window '*' title
	# =========================================================================
	check(not is_auto_accept_quit(), "R002: auto_accept_quit is disabled so close confirmation runs")
	editor.document.dab(Vector2(100, 100), 16.0, 4.0)
	editor.sync_actions()
	check(editor.has_unsaved_changes(), "R002: terrain edit marks document dirty")
	check(root.title.contains("*") and editor.title.text.contains("*"),
		"R002: dirty state marks OS window title and status title with '*'")
	editor.request_quit()
	await process_frame
	check(editor.close_confirm_dialog.visible, "R002: Closing app with unsaved changes shows Save/Discard/Cancel dialog")
	editor.close_confirm_dialog.hide()

	# =========================================================================
	# 5, 8, 9. Instant Mode/Brush Palettes, Edit Mode, Drag/Dock, Even Top Bars
	# =========================================================================
	check(editor.workspace_palette_buttons.size() >= 10,
		"R005/R008: Built-in instant mode/brush palettes expose >=10 direct buttons (%d)" % editor.workspace_palette_buttons.size())
	editor.set_palette_edit_mode(true)
	await process_frame
	check(editor.palette_edit_mode and editor.palette_edit_banner.visible,
		"R005: Palette Edit Mode shows active editing banner and controls")
	_save_shot(scratch, "t80-edit-palettes.png")
	# Move a built-in palette to Left dock and back
	check(editor.move_any_palette_to_dock("builtin_modes", "left"),
		"R005: Drag/move built-in Modes palette to Left dock succeeds")
	await process_frame
	check(editor.move_any_palette_to_dock("builtin_modes", "top"),
		"R005: Moving Modes palette back to Top dock succeeds")
	editor.set_palette_edit_mode(false)
	await process_frame
	_save_shot(scratch, "t80-main-workspace.png")

	# Check even top bar distribution (right-side controls reach close to window right edge, no giant trailing dead void)
	var search_rect: Rect2 = editor.tool_search.get_global_rect()
	check(search_rect.end.x >= editor.size.x - 24.0,
		"R009: Top bar dynamically spans full width (search end=%.0f vs width=%.0f)" % [search_rect.end.x, editor.size.x])

	# =========================================================================
	# 10 & 11. Generalized Cinema 4D Docking + ALL Panels Undockable/Float
	# =========================================================================
	var vp_count_initial := DockLayout.count_subviewports(editor)
	var all_pids := ["scene", "layers", "assets", "tools", "textures", "viewport3d", "viewport2d", "attributes", "nodes", "shader", "diagnostics"]
	for pid: String in all_pids:
		check(editor.dock_layout.panels.has(pid), "R010: Panel '%s' is registered in generalized DockLayout" % pid)

	# Undock/Float multiple panels including 3D Viewport, 2D Top View, Textures, Attributes -> 0 SubViewport duplication!
	for pid: String in ["textures", "viewport2d", "attributes", "viewport3d"]:
		check(editor.float_dock_panel(pid), "R011: Panel '%s' floats cleanly into independent Window" % pid)
		await process_frame
		check(editor.dock_layout.is_panel_floating(pid), "R011: Panel '%s' reports floating state" % pid)
		check(DockLayout.count_subviewports(root) == vp_count_initial,
			"R011: Floating '%s' causes ZERO SubViewport duplication (%d == %d)" % [pid, DockLayout.count_subviewports(root), vp_count_initial])
	_save_shot(scratch, "t80-floating-and-docked.png")

	# Re-dock all floating panels cleanly
	for pid: String in ["textures", "viewport2d", "attributes", "viewport3d"]:
		check(editor.redock_dock_panel(pid), "R011: Panel '%s' re-docks cleanly back into workspace" % pid)
		await process_frame
		check(not editor.dock_layout.is_panel_floating(pid), "R011: Panel '%s' no longer floating after redock" % pid)
	check(DockLayout.count_subviewports(root) == vp_count_initial,
		"R011: SubViewport count invariant holds after redocking all panels")

	# Move non-2D panels into Right Bottom & Left Bottom (tab stacking!)
	check(editor.dock_panel_to_zone("textures", DockLayout.ZONE_RIGHT_BOTTOM),
		"R010: Textures panel docks cleanly to Right Bottom")
	check(editor.dock_panel_to_zone("layers", DockLayout.ZONE_RIGHT_BOTTOM),
		"R010: Layers panel combines as a Tab with Textures in Right Bottom")
	await process_frame
	check(editor.dock_layout.panel_zone("textures") == DockLayout.ZONE_RIGHT_BOTTOM
		and editor.dock_layout.panel_zone("layers") == DockLayout.ZONE_RIGHT_BOTTOM,
		"R010: Multiple panels combine cleanly into a shared zone TabContainer")

	# Magnetic drop overlay resolves target rects cleanly
	editor._on_panel_drag_started("textures", "Textures", Vector2(200, 200))
	check(editor.dock_drop_overlay.active and editor.dock_drop_overlay.targets.size() >= 5,
		"R010: Magnetic DockDropOverlay activates with live drop targets (%d)" % editor.dock_drop_overlay.targets.size())
	editor._on_panel_drag_ended("textures", Vector2(-999, -999)) # outside -> floats!
	await process_frame
	check(editor.dock_layout.is_panel_floating("textures"),
		"R010/R011: Dropping a panel outside dock zones floats it automatically")

	# Reset layout re-docks every floating panel cleanly
	editor.reset_workspace_layout()
	await process_frame
	check(not editor.dock_layout.is_panel_floating("textures") and editor.dock_layout.floating_windows.is_empty(),
		"R010/R011: Reset Workspace Layout re-docks all floating panels and closes floating Windows")

	editor.free()
	print("T-80 UI & UX comprehensive verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
