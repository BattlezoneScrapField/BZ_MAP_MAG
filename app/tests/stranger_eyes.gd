extends SceneTree
## Stage 7 (The stranger's eyes): first-run clarity, menu truth, stale tooltip
## recovery, disabled-control reasons, large-font layout and keyboard focus.
## Usage:
##   godot --headless --path app --script res://tests/stranger_eyes.gd -- <brave_bzn> <game_dir> <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const WorkspaceState := preload("res://ui/workspace_state.gd")
const CollapsibleSection := preload("res://ui/collapsible_section.gd")

var failures := 0
var editor: Control


func _initialize() -> void:
	call_deferred("run")
	create_timer(180.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL " + label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func _find_menu(text: String) -> MenuButton:
	for node in editor.find_children("*", "MenuButton", true, false):
		var mb := node as MenuButton
		if mb != null and mb.text == text:
			return mb
	return null


func _menu_item_index(mb: MenuButton, needle: String) -> int:
	if mb == null:
		return -1
	var pop := mb.get_popup()
	for i in pop.item_count:
		if pop.get_item_text(i).contains(needle):
			return i
	return -1


func _inside_scroll(c: Control) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer or p is GraphEdit:
			return true
		p = p.get_parent()
	return false


func _top_level_outside(win: Rect2) -> Array[String]:
	var out: Array[String] = []
	var stack: Array[Node] = [editor]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for ch in node.get_children():
			stack.append(ch)
		if not node is Control:
			continue
		var c := node as Control
		if not c.is_visible_in_tree() or _inside_scroll(c):
			continue
		var r := c.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			out.append("%s zero-size" % str(c.get_path()))
			continue
		if r.position.x < win.position.x - 1.0 or r.position.y < win.position.y - 1.0 \
				or r.end.x > win.end.x + 1.0 or r.end.y > win.end.y + 1.0:
			out.append("%s %s" % [c.get_class(), str(r)])
	return out


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("Usage: stranger_eyes.gd -- <brave_bzn> <game_dir> <scratch_dir>")
		quit(2)
		return
	var brave := String(args[0])
	var game_dir := String(args[1])
	var scratch := String(args[2])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("stranger.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	var cfg := ConfigFile.new()
	cfg.set_value("autosave", "root", scratch.path_join("empty-autosaves"))
	cfg.save(cfg_path)

	root.size = Vector2i(1120, 690)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	await _settle(4)

	# 1. First-run affordance: no dead Recover button when zero slots exist, and
	# no cryptic startup report overwrites the initial Ready status.
	var recover_btn: Button = editor.first_run_recover_btn
	check(recover_btn != null and recover_btn.disabled
		and String(recover_btn.text) == "No Autosaves Yet"
		and String(recover_btn.tooltip_text).contains("Autosave runs automatically"),
		"first-run Recover button is disabled with an explanation when no autosaves exist")
	check(not String(editor.status.text).begins_with("Wireframe grid density"),
		"boot status is not overwritten by saved wire grid density: " + String(editor.status.text))

	# 2. No-document menu items are disabled instead of silently doing nothing.
	var file_menu := _find_menu("File")
	var terrain_menu := _find_menu("Terrain")
	var objects_menu := _find_menu("Objects")
	var paths_menu := _find_menu("Paths")
	var env_menu := _find_menu("Env")
	var file_save_i := _menu_item_index(file_menu, "Save Project")
	var terrain_brush_i := _menu_item_index(terrain_menu, "Terrain Brush")
	var objects_move_i := _menu_item_index(objects_menu, "Move / Edit Object")
	var paths_move_i := _menu_item_index(paths_menu, "Move Path Points")
	check(file_menu != null and file_save_i >= 0 and file_menu.get_popup().is_item_disabled(file_save_i),
		"File > Save Project is disabled before a map opens")
	check(terrain_menu != null and terrain_brush_i >= 0 and terrain_menu.get_popup().is_item_disabled(terrain_brush_i),
		"Terrain > Terrain Brush is disabled before a map opens")
	check(objects_menu != null and objects_move_i >= 0 and objects_menu.get_popup().is_item_disabled(objects_move_i),
		"Objects > Move / Edit Object is disabled before a map opens")
	check(paths_menu != null and paths_move_i >= 0 and paths_menu.get_popup().is_item_disabled(paths_move_i),
		"Paths > Move Path Points is disabled before a map opens")
	check(env_menu != null and _menu_item_index(env_menu, "Water Editor") >= 0
		and env_menu.get_popup().is_item_disabled(_menu_item_index(env_menu, "Water Editor")),
		"Env > Water Editor is disabled before a map opens")

	# Direct action paths still fail with a readable next step and no script error.
	editor.status.text = ""
	editor.request_save()
	check(String(editor.status.text).contains("Open a map first"), "Save before map gives a next-step message")
	editor.status.text = ""
	editor.request_export()
	check(String(editor.status.text).contains("Open a map first"), "Export before map gives a next-step message")
	editor.status.text = ""
	editor._toggle_move_objects(true)
	check(String(editor.status.text).contains("Open a map first") and not editor.move_objects_button.button_pressed,
		"Move Object before map reports the reason without crashing")
	editor.status.text = ""
	editor._toggle_move_paths(true)
	check(String(editor.status.text).contains("Open a map first") and not editor.move_path_button.button_pressed,
		"Move Path before map reports the reason without crashing")
	editor.object_tool.set_active(true)
	check(not editor.object_tool.active,
		"MoveObject.set_active refuses safely without a document")

	# 3. Disabled primary actions explain why; enabling restores the action tooltip.
	check(editor.save_button.disabled and editor.save_button.tooltip_text.contains("Open a map first")
		and editor.export_button.tooltip_text.contains("Open a map first")
		and editor.playtest_button.tooltip_text.contains("Open a map first"),
		"disabled primary toolbar actions explain why before a map opens")
	check(editor.tool_shelf_buttons["brush"].disabled
		and String(editor.tool_shelf_buttons["brush"].tooltip_text).contains("Open a map first"),
		"disabled shelf tool explains why before a map opens")
	var tools = editor.tools_panel
	check(tools.buttons["terrain_brush"].disabled and String(tools.buttons["terrain_brush"].tooltip_text).contains("Open a map first")
		and tools.buttons["slope_studio"].disabled and tools.buttons["mission_studio"].disabled
		and not tools.buttons["new_map"].disabled and String(tools.buttons["new_map"].tooltip_text).contains("Create a new"),
		"tools palette locks map tools with a reason while keeping project tools available")
	var textures = editor.textures_panel
	check(textures.load_btn.disabled and String(textures.load_btn.tooltip_text).contains("Open a map first")
		and textures._lane_buttons[0].disabled and String(textures._lane_buttons[0].tooltip_text).contains("Open a map first")
		and String(textures._slot_buttons[0].tooltip_text).contains("Open a map first"),
		"textures panel explains that a map must be opened first")
	editor.left_tabs.current_tab = 1
	await _settle(2)
	var layers = editor.layers_panel
	check(layers.add_btn.disabled and String(layers.add_btn.tooltip_text).contains("Open a map first")
		and layers.sculpt_mask_btn.disabled and String(layers.sculpt_mask_btn.tooltip_text).contains("Open a map first"),
		"layers panel explains that a map must be opened first")
	editor.left_tabs.current_tab = 0
	await _settle(2)
	var attrs = editor.object_attributes
	check(attrs.apply_xform_btn.disabled and String(attrs.apply_xform_btn.tooltip_text).contains("Select an object first")
		and attrs.focus_btn.disabled and String(attrs.focus_btn.tooltip_text).contains("Select an object first")
		and attrs.apply_label_btn.disabled and String(attrs.apply_label_btn.tooltip_text).contains("Select a single object first")
		and attrs.dup_btn.disabled and String(attrs.dup_btn.tooltip_text).contains("Select an object first")
		and attrs.remove_btn.disabled and String(attrs.remove_btn.tooltip_text).contains("Select an object first")
		and attrs.select_team_btn.disabled and String(attrs.select_team_btn.tooltip_text).contains("Select an object first")
		and attrs.select_class_btn.disabled and String(attrs.select_class_btn.tooltip_text).contains("Select an object first")
		and attrs.rot_m90_btn.disabled and String(attrs.rot_m90_btn.tooltip_text).contains("Select an object first")
		and attrs.pitch_p15_btn.disabled and String(attrs.pitch_p15_btn.tooltip_text).contains("Select an object first")
		and attrs.grid_snap_check.disabled and String(attrs.grid_snap_check.tooltip_text).contains("Select an object first")
		and attrs.floor_btn.disabled and String(attrs.floor_btn.tooltip_text).contains("Select an object first")
		and attrs.free_y.disabled and String(attrs.free_y.tooltip_text).contains("Select an object first")
		and attrs.group_new_btn.disabled and String(attrs.group_new_btn.tooltip_text).contains("Open a map first")
		and attrs.group_rename_btn.disabled and String(attrs.group_rename_btn.tooltip_text).contains("Open a map first"),
		"object attribute actions explain why they are disabled when nothing is available")
	editor.open_target_profile(0)
	await _settle(3)
	var profile = editor.target_profile_dialog
	check(profile.analyze_btn.disabled and String(profile.analyze_btn.tooltip_text).contains("Open a map")
		and profile.convert_btn.disabled and String(profile.convert_btn.tooltip_text).contains("Open a map")
		and profile.switch_btn.disabled and String(profile.switch_btn.tooltip_text).contains("Open a map"),
		"target profile actions explain that a map must be opened first")
	editor.open_target_profile(1)
	await _settle(3)
	if profile.toggle_mod_btn.disabled:
		check(String(profile.toggle_mod_btn.tooltip_text).contains("Stock profile"),
			"mods manager explains why Stock cannot be toggled")

	# 4. Open a map: toolbar tooltips restore, menus enable, object actions enable.
	editor.game_path.text = game_dir
	var opened: bool = editor.open_map(brave)
	check(opened, "fixture map opens")
	await _settle(3)
	check(not editor.save_button.disabled and not String(editor.save_button.tooltip_text).contains("Open a map first")
		and String(editor.save_button.tooltip_text).contains("snapshot"),
		"Save tooltip returns to its action description after opening a map")
	check(not editor.export_button.disabled and not String(editor.export_button.tooltip_text).contains("Open a map first")
		and String(editor.export_button.tooltip_text).contains("Export"),
		"Export tooltip returns to its action description after opening a map")
	check(not editor.playtest_button.disabled and not String(editor.playtest_button.tooltip_text).contains("Open a map first")
		and String(editor.playtest_button.tooltip_text).contains("Launch Battlezone"),
		"Playtest tooltip returns to its action description after opening a map")
	check(not editor.merge_button.disabled and not String(editor.merge_button.tooltip_text).contains("Open a map first"),
		"Merge tooltip returns to its action description after opening a map")
	check(editor.undo_button.disabled and String(editor.undo_button.tooltip_text) == "Nothing to undo yet."
		and editor.redo_button.disabled and String(editor.redo_button.tooltip_text) == "Nothing to redo yet.",
		"disabled Undo/Redo explain that there is nothing to undo/redo yet")
	check(not editor.tool_shelf_buttons["brush"].disabled
		and String(editor.tool_shelf_buttons["brush"].tooltip_text).contains("Terrain brush"),
		"shelf tool tooltip returns to its action description after opening a map")
	check(not tools.buttons["terrain_brush"].disabled and String(tools.buttons["terrain_brush"].tooltip_text).contains("Paint height")
		and not tools.buttons["nodes"].disabled and String(tools.buttons["nodes"].tooltip_text).contains("Node Graph")
		and (not tools.buttons["water_editor"].disabled or String(tools.buttons["water_editor"].tooltip_text).contains("no native .WAT"))
		and (not tools.buttons["move_object"].disabled or String(tools.buttons["move_object"].tooltip_text).contains("no objects")),
		"tools palette restores descriptions (or map-specific reasons) after a map opens")
	check(not file_menu.get_popup().is_item_disabled(file_save_i)
		and not terrain_menu.get_popup().is_item_disabled(terrain_brush_i)
		and not objects_menu.get_popup().is_item_disabled(objects_move_i)
		and not paths_menu.get_popup().is_item_disabled(paths_move_i),
		"document-only menu items enable after a map opens")
	if editor.document.object_count() > 0:
		var sel: Array[int] = [0]
		editor.object_attributes.refresh_selection(editor.document, sel)
		check(not attrs.apply_xform_btn.disabled and String(attrs.apply_xform_btn.tooltip_text).contains("Apply the edited")
			and not attrs.dup_btn.disabled and String(attrs.dup_btn.tooltip_text).contains("Duplicate")
			and not attrs.remove_btn.disabled and String(attrs.remove_btn.tooltip_text).contains("Remove")
			and not attrs.grid_snap_check.disabled and String(attrs.grid_snap_check.tooltip_text).contains("Snaps applied")
			and not attrs.floor_btn.disabled and String(attrs.floor_btn.tooltip_text).contains("Snap the selected")
			and not attrs.free_y.disabled and String(attrs.free_y.tooltip_text).contains("Author Y freely")
			and not attrs.group_new_btn.disabled and String(attrs.group_new_btn.tooltip_text).contains("Create a logical group")
			and not attrs.group_pick.disabled and String(attrs.group_pick.tooltip_text).contains("Editor-only object group"),
			"object attribute actions restore their action tooltips when an object is selected")
		var ori_problem: String = editor.document.object_orientation_problem(0)
		if ori_problem.is_empty():
			check(not attrs.rot_m90_btn.disabled and String(attrs.rot_m90_btn.tooltip_text).contains("Rotate selected")
				and not attrs.pitch_p15_btn.disabled and String(attrs.pitch_p15_btn.tooltip_text).contains("Rotate the selected"),
				"rotation and tilt buttons restore their descriptions for a rotatable object")
		else:
			check(attrs.rot_m90_btn.disabled and String(attrs.rot_m90_btn.tooltip_text).contains("Orientation editing unavailable"),
				"unrotatable object explains why rotation is disabled")
		if editor.document.object_groups.is_empty():
			check(attrs.group_rename_btn.disabled and String(attrs.group_rename_btn.tooltip_text).contains("Pick or create a logical group first")
				and attrs.group_select_btn.disabled and String(attrs.group_select_btn.tooltip_text).contains("Pick or create a logical group first"),
				"logical group actions explain that a group must be picked or created first")
	editor.left_tabs.current_tab = 1
	await _settle(3)
	check(not layers.add_btn.disabled and String(layers.add_btn.tooltip_text).contains("Add a new procedural layer")
		and layers.remove_btn.disabled and String(layers.remove_btn.tooltip_text).contains("at least one layer")
		and layers.up_btn.disabled and String(layers.up_btn.tooltip_text).contains("already first")
		and layers.bake_btn.disabled and String(layers.bake_btn.tooltip_text).contains("Nothing to bake")
		and layers.sculpt_del_btn.disabled and String(layers.sculpt_del_btn.tooltip_text).contains("No sculpt layer to delete"),
		"layers panel restores descriptions and explains why actions are disabled")
	check(layers.size.x <= editor.layers_scroll.size.x + 1.0,
		"Layers panel fits inside the left dock without covering the viewport (%s <= %s)" % [str(layers.size), str(editor.layers_scroll.size)])

	# 4b. Studio panels and docked tools never show a disabled control without a reason.
	editor.open_mission_studio()
	await _settle(3)
	var mission = editor.mission_studio
	var paths_resizable: bool = editor.document.package.path_codec.can_resize
	if paths_resizable:
		check(not mission.generate_profile_button.disabled
			and String(mission.generate_profile_button.tooltip_text).contains("Create every missing")
			and String(mission.snap_check.tooltip_text).contains("Snap path drags"),
			"mission studio buttons restore descriptions on a resizable map")
	else:
		check(mission.generate_profile_button.disabled
			and String(mission.generate_profile_button.tooltip_text).contains("read-only and cannot be resized"),
			"mission studio explains why path creation is disabled on a read-only layout")
	editor.open_environment_studio()
	await _settle(3)
	var env = editor.environment_studio
	var env_editable: bool = editor.document.can_edit_environment() and not editor.document.effective_environment().is_empty()
	if env_editable:
		check(not env.apply_button.disabled and String(env.apply_button.tooltip_text).contains("Write the edited")
			and String(env.fog_start_field.tooltip_text).contains("fog begins"),
			"environment studio restores descriptions for a writable .SKY")
	else:
		check(env.apply_button.disabled and not String(env.apply_button.tooltip_text).is_empty()
			and (String(env.apply_button.tooltip_text).contains("Read-only") or String(env.apply_button.tooltip_text).contains("No readable") or String(env.apply_button.tooltip_text).contains("No environment"))
			and not String(env.fog_start_field.tooltip_text).is_empty(),
			"environment studio explains why writable controls are disabled on a read-only .SKY")
	editor.open_sound_editor()
	await _settle(3)
	var sound = editor.sound_editor
	check(sound.apply_btn.disabled and String(sound.apply_btn.tooltip_text).contains("sound point")
		and sound.duplicate_btn.disabled and String(sound.duplicate_btn.tooltip_text).contains("sound point"),
		"sound editor explains disabled Apply/Duplicate when no sound point is selected")
	editor.open_merge_dialog()
	await _settle(4)
	var merge = editor.merge_dialog
	check(merge.prev_button.disabled and String(merge.prev_button.tooltip_text).contains("conflict")
		and String(merge.prev_button.tooltip_text).contains("navigate")
		and String(merge.next_button.tooltip_text).contains("navigate"),
		"merge dialog disabled conflict navigation explains why")
	check(merge.local_button.disabled and (String(merge.local_button.tooltip_text).contains("Select a conflict") or String(merge.local_button.tooltip_text).contains("No conflict selected"))
		and merge.external_button.disabled and (String(merge.external_button.tooltip_text).contains("Select a conflict") or String(merge.external_button.tooltip_text).contains("No conflict selected")),
		"merge dialog disabled local/external actions explain why")
	merge.dismissed.emit()
	await _settle(2)
	editor.open_object_browser()
	await _settle(4)
	var browser = editor.object_browser
	check(browser.first_button.disabled and String(browser.first_button.tooltip_text) == "Already on the first page.",
		"Object Browser first-page button explains why it is disabled on page 1")
	if browser.place_mode_button.disabled:
		var place_tip := String(browser.place_mode_button.tooltip_text)
		check(place_tip.contains("Cannot place") or place_tip.contains("Select a catalog entry") or place_tip.contains("view-only"),
			"disabled Object Browser placement explains why: " + place_tip)
	else:
		check(String(browser.place_mode_button.tooltip_text).contains("Click in 2D"),
			"enabled Object Browser placement keeps its action description")
	editor.open_new_map_wizard()
	await _settle(3)
	var wizard = editor.new_map_wizard
	wizard.set_creation_blocked("Save or discard unsaved edits before creating a new map.")
	check(wizard.create_button.disabled and String(wizard.create_button.tooltip_text) == "Save or discard unsaved edits before creating a new map.",
		"blocked New Map creation puts the reason on the disabled button")
	wizard.set_creation_blocked("")
	check(not wizard.create_button.disabled and String(wizard.create_button.tooltip_text).contains("Create the map package"),
		"New Map creation restores its description when unblocked")
	editor.set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	await _settle(3)

	# 5. Keyboard focus reaches collapsible section headers.
	var sections := editor.find_children("*", "Button", true, false).filter(func(n: Node) -> bool:
		return n is Button and (n as Button).text.begins_with("▾ ") or n is Button and (n as Button).text.begins_with("▸ "))
	var focusable := 0
	var titled := 0
	for s in sections:
		var btn := s as Button
		if btn.focus_mode == Control.FOCUS_ALL:
			focusable += 1
		var caption := btn.text.trim_prefix("▾ ").trim_prefix("▸ ")
		if btn.tooltip_text.strip_edges() == caption.strip_edges() and not caption.strip_edges().is_empty():
			titled += 1
	if not sections.is_empty():
		check(focusable == sections.size(), "all collapsible section headers are keyboard-focusable")
		check(titled == sections.size(), "clipped collapsible section headers keep their full title in a tooltip")

	# 6. Palette tooltips do not duplicate a shortcut that is already in the tip.
	var duplicate_tip := ""
	for node in editor.find_children("*", "Button", true, false):
		var b := node as Button
		if b == null or not String(b.tooltip_text).contains("Shift+"):
			continue
		for key in ["Shift+D", "Shift+F", "Shift+A", "Shift+S", "Shift+G", "Shift+Q", "Shift+W", "Shift+E", "Shift+R"]:
			if String(b.tooltip_text).count(key) > 1:
				duplicate_tip = "%s: %s" % [b.text, b.tooltip_text]
				break
		if not duplicate_tip.is_empty():
			break
	check(duplicate_tip.is_empty(), "palette tooltips do not duplicate shortcut labels" + ("" if duplicate_tip.is_empty() else ": " + duplicate_tip))

	# 7. Layout at 1120x690 with font 12 and accessibility font 24: top-level
	# controls stay inside the window; wide inspector content scrolls horizontally.
	var win_rect := editor.get_global_rect()
	var out_normal := _top_level_outside(win_rect)
	check(out_normal.is_empty(), "default 1120x690 layout keeps top-level controls inside the window: " + "; ".join(out_normal.slice(0, 4)))
	editor.ui_font_size = 24
	editor.set_wintage_theme(editor.theme_slug, false, false)
	await _settle(5)
	var out_large := _top_level_outside(win_rect)
	check(out_large.is_empty(), "font 24 layout keeps top-level controls inside 1120x690: " + "; ".join(out_large.slice(0, 4)))
	editor.open_textures_panel()
	await _settle(4)
	var out_textures := _top_level_outside(win_rect)
	check(out_textures.is_empty(), "Textures tab at font 24 scrolls inside the dock instead of expanding the window: " + "; ".join(out_textures.slice(0, 4)))
	editor.open_object_browser()
	await _settle(6)
	var out_browser := _top_level_outside(win_rect)
	check(out_browser.is_empty(), "Object Browser at font 24 scrolls inside the dock instead of expanding the window: " + "; ".join(out_browser.slice(0, 4)))
	editor.open_mission_studio()
	await _settle(3)
	var out_mission := _top_level_outside(win_rect)
	check(out_mission.is_empty(), "Mission Studio at font 24 stays inside 1120x690: " + "; ".join(out_mission.slice(0, 4)))
	editor.open_environment_studio()
	await _settle(3)
	var out_env := _top_level_outside(win_rect)
	check(out_env.is_empty(), "Environment Studio at font 24 stays inside 1120x690: " + "; ".join(out_env.slice(0, 4)))
	editor.show_playtest_setup()
	await _settle(4)
	var out_settings := _top_level_outside(win_rect)
	check(out_settings.is_empty(), "Settings page at font 24 stays inside 1120x690: " + "; ".join(out_settings.slice(0, 4)))
	editor.set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	editor.open_new_map_wizard()
	await _settle(4)
	var out_wizard := _top_level_outside(win_rect)
	check(out_wizard.is_empty(), "New Map page at font 24 stays inside 1120x690: " + "; ".join(out_wizard.slice(0, 4)))
	editor.set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	await _settle(3)
	editor.open_studio()
	await _settle(4)
	var nodes = editor.studio
	check(nodes.bake_button.disabled and String(nodes.bake_button.tooltip_text).contains("No preview")
		and nodes.discard_button.disabled and String(nodes.discard_button.tooltip_text).contains("No uncommitted")
		and nodes.v2_undo_button.disabled and String(nodes.v2_undo_button.tooltip_text).contains("Nothing to undo")
		and nodes.v2_redo_button.disabled and String(nodes.v2_redo_button.tooltip_text).contains("Nothing to redo"),
		"Node Studio disabled actions explain why")
	var out_nodes := _top_level_outside(win_rect)
	check(out_nodes.is_empty(), "Node Graph workspace at font 24 stays inside 1120x690: " + "; ".join(out_nodes.slice(0, 4)))
	editor.open_shader_studio(-1)
	await _settle(4)
	var shader_studio = editor.shader_studio
	check(shader_studio.delete_node_btn.disabled and String(shader_studio.delete_node_btn.tooltip_text).contains("Select a node"),
		"Shader Studio disabled Delete Node explains why")
	var out_shader := _top_level_outside(win_rect)
	check(out_shader.is_empty(), "Shader Graph workspace at font 24 stays inside 1120x690: " + "; ".join(out_shader.slice(0, 4)))
	editor.set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	await _settle(3)
	check(editor.attributes_inspector.scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO
		and editor.tools_panel.get_child(0) is ScrollContainer
		and (editor.tools_panel.get_child(0) as ScrollContainer).horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO,
		"wide docked content becomes horizontally scrollable instead of pushing docks off-screen")
	check(editor.attributes_inspector.get_global_rect().end.x <= win_rect.end.x + 1.0
		and editor.attributes_inspector.get_global_rect().size.x >= 180.0,
		"right Attributes dock stays visible and usable at font 24 (%s)" % str(editor.attributes_inspector.get_global_rect()))
	editor.ui_font_size = 12
	editor.set_wintage_theme(editor.theme_slug, false, false)
	await _settle(3)
	editor.queue_free()
	await process_frame
	print("Stranger eyes UX checks complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
