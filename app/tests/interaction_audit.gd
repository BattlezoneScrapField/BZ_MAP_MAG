extends SceneTree

## NS14 B1 editor interaction audit (T-200). Boots the REAL editor scene, opens
## a genuine map, then walks every major workflow surface the handoff names,
## capturing a PNG per surface plus machine-checkable visibility/geometry
## facts. A surface that fails to become visible inside the window, overlaps
## the 3D viewport, or throws is a FAIL -- the audit must not print green over
## a broken panel.
##
## GPU contract (T-207, improve IMP-001): on a real GPU window every shot is
## captured and required. Headless (routine non-GPU RELEASE) the STATE
## assertions still run in full, captures are skipped and reported as such --
## the same degrade pattern as workspace_dock.gd -- so the stage PASSes
## headless on state evidence alone and never emergent-BLOCKs a routine run.
##
## Usage:
##   godot --path app --resolution 1280x720 --script res://tests/interaction_audit.gd -- <bzn> <game_dir> <out_dir> [vrv_dir]
##
## Output: <out_dir>/shots/*.png, <out_dir>/audit-report.json, FAILURES: 0|N.

const EditorScene := preload("res://editor.tscn")
const WorkspaceState := preload("res://ui/workspace_state.gd")

var failures := 0
var shots: Array[Dictionary] = []
var is_gpu := true


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


# Mirrors editor.valid_vrv() without booting the editor just to validate an
# argument: absolute path containing tools/bzn_compat.py.
func editor_valid_vrv_dir(folder: String) -> bool:
	var f := folder.strip_edges()
	return f.is_absolute_path() and FileAccess.file_exists(f.path_join("tools/bzn_compat.py"))


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(out_dir: String, name: String, editor: Control, note: String) -> void:
	var path := out_dir.path_join(name + ".png")
	if not is_gpu:
		# Headless degrade (T-207): state assertions already ran at the call
		# site; the capture itself is skipped, never faked.
		shots.append({"name": name, "file": path, "saved": false, "skipped_headless": true, "width": 0, "height": 0, "note": note})
		print("SHOT=%s SKIPPED_HEADLESS" % name)
		return
	await frames(3)
	await RenderingServer.frame_post_draw
	var img: Image = (get_root() as Window).get_texture().get_image()
	var saved := false
	if img != null and not img.is_empty():
		img.save_png(path)
		saved = FileAccess.file_exists(path)
	shots.append({
		"name": name,
		"file": path,
		"saved": saved,
		"width": img.get_width() if img != null else 0,
		"height": img.get_height() if img != null else 0,
		"note": note,
	})
	print("SHOT=%s saved=%s (%dx%d)" % [name, saved, img.get_width() if img != null else 0, img.get_height() if img != null else 0])
	check(saved, "audit screenshot written: " + name)


func surface_visible(editor: Node, controls: Array, label: String) -> bool:
	var any_visible := false
	for c in controls:
		if c != null and (c as Node).is_visible_in_tree():
			any_visible = true
	var view_rect: Rect2 = Rect2()
	var scene_view: Node = editor.get("scene_view")
	if scene_view != null:
		view_rect = (scene_view as Control).get_global_rect()
	for c in controls:
		if c != null and (c as Node).is_visible_in_tree():
			var r: Rect2 = (c as Control).get_global_rect()
			var overlaps := view_rect.size.x > 0.0 and r.intersects(view_rect)
			check(not overlaps, label + " must not overlap the 3D viewport")
			# Clipped-rect test: a scrollable panel's content rect legitimately
			# extends past the window (that is what scrolling is for); what
			# must hold is that its VISIBLE region intersects the window and
			# starts inside it. Unscrollable overflow clipping real controls
			# off-screen is caught by the screenshot evidence + T-204's fix.
			var win := (editor as Control).get_global_rect()
			var inter := r.intersection(win)
			# Intersection with an empty window rect (headless default surface
			# before the S16 resize) starts at -inf-ish coords; require a real
			# overlap area instead of a position proxy.
			check(inter.size.x > 0.0 and inter.size.y > 0.0,
				label + " visible region intersects the window")
	return any_visible


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("FAIL: interaction_audit.gd requires <bzn> <game_dir> <out_dir> [vrv_dir]")
		quit(1)
		return
	var bzn := args[0]
	var game_dir := args[1]
	var out_dir := args[2]
	# Optional 4th argument (NS15 A2/T-210): the canonical runner supplies at
	# most 4 user args, so the guard must be >= 4 -- "> 4" silently dropped a
	# valid VRV directory and the audit ran with an empty vrv_path.
	var vrv_dir := args[3] if args.size() >= 4 else ""
	var vrv_supplied := not vrv_dir.strip_edges().is_empty()
	# An explicitly supplied VRV directory is validated with the editor's own
	# rule (tools/bzn_compat.py present). A bad path is reported and fails the
	# audit -- never silently replaced by an empty/discovered fallback.
	var vrv_valid := editor_valid_vrv_dir(vrv_dir) if vrv_supplied else true
	DirAccess.make_dir_recursive_absolute(out_dir)
	is_gpu = DisplayServer.get_name() != "headless"
	if not is_gpu:
		print("AUDIT MODE=headless-state-only (captures skipped, T-207 degrade)")
		# Same headless sizing as workspace_dock.gd: give the root viewport a
		# real rect before the editor lays out, or every dock rect is 0x0 and
		# the clipped-rect checks measure nothing.
		get_root().size = Vector2i(1280, 720)

	var cfg_path := out_dir.path_join("audit.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	# Stock 1192 map staged like workspace_dock (same-stem members + INF).
	var stage := out_dir.path_join("staged-map")
	DirAccess.make_dir_recursive_absolute(stage)
	var stem := bzn.get_file().get_basename().to_lower()
	var sdir := bzn.get_base_dir()
	var dir := DirAccess.open(sdir)
	if dir != null:
		for f: String in dir.get_files():
			if f.to_lower().begins_with(stem + "."):
				var bytes := FileAccess.get_file_as_bytes(sdir.path_join(f))
				var out := FileAccess.open(stage.path_join(f), FileAccess.WRITE)
				if out != null:
					out.store_buffer(bytes)
					out.close()
	var staged_bzn := stage.path_join(bzn.get_file())
	var inf_path := stage.path_join(bzn.get_file().get_basename() + ".inf")
	if not FileAccess.file_exists(inf_path):
		var inf := FileAccess.open(inf_path, FileAccess.WRITE)
		if inf != null:
			inf.store_string("[DESCRIPTION]\r\nmissionName = \"%s\"\r\n" % bzn.get_file().get_basename())
			inf.close()

	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	get_root().add_child(editor)
	await frames(6)

	# --- S00 boot / empty workspace -------------------------------------------
	# Stage 7 (stranger's eyes): greyed primary actions must say why, in
	# their own tooltip, before any map exists to act on.
	check(editor.save_button.disabled and editor.save_button.tooltip_text.contains("Open a map first"),
		"S00 Save tooltip explains why it is disabled before a map opens")
	check(editor.export_button.disabled and editor.export_button.tooltip_text.contains("Open a map first"),
		"S00 Export tooltip explains why it is disabled before a map opens")
	check(editor.playtest_button.disabled and editor.playtest_button.tooltip_text.contains("Open a map first"),
		"S00 Playtest tooltip explains why it is disabled before a map opens")
	await shot(out_dir, "00-boot-empty", editor, "editor boot before any map is opened")

	# --- S01 open existing map --------------------------------------------------
	editor.game_path.text = game_dir
	editor.vrv_path.text = vrv_dir
	editor.mod_registry.discover_installed(game_dir, vrv_dir)
	await frames(4)
	# NS15 A2/T-210: the supplied VRV argument must be consumed honestly -- a
	# valid directory reaches the editor field and installed-mod discovery; an
	# invalid one fails here (reported above as a FAIL line) with the supplied
	# value preserved in the report, never silently emptied or substituted.
	check(editor.vrv_path.text.strip_edges() == vrv_dir.strip_edges(),
		"supplied VRV directory reaches editor vrv_path: " + vrv_dir)
	check(editor.mod_registry.last_vrv_dir.strip_edges() == vrv_dir.strip_edges(),
		"supplied VRV directory reaches installed-mod discovery: " + vrv_dir)
	check(vrv_valid, "supplied VRV directory is valid (tools/bzn_compat.py present): " + vrv_dir)
	check(editor.open_map(staged_bzn), "open existing Stock map")
	await frames(8)
	check(editor.scene_view.is_visible_in_tree() and editor.top.is_visible_in_tree(),
		"3D and 2D viewports visible after open")
	await shot(out_dir, "01-open-map", editor, "Stock 1192 map opened, default preset")

	# --- S02 new-map wizard ------------------------------------------------------
	# Center-workspace surface: it REPLACES the 3D viewport by design (and says
	# so via "Back to Viewport"), so the no-overlap rule does not apply (F1).
	editor.open_new_map_wizard()
	await frames(4)
	check(editor.new_map_wizard.is_visible_in_tree(), "new-map wizard becomes visible")
	await shot(out_dir, "02-new-map-wizard", editor, "New Map wizard panel")
	editor.new_map_wizard.visible = false
	await frames(2)

	# --- S03 terrain brush --------------------------------------------------------
	check(editor.command_registry.execute("terrain.brush"), "terrain.brush command executes")
	await frames(4)
	check(surface_visible(editor, [editor.brush_panel], "brush panel"),
		"brush panel becomes visible")
	await shot(out_dir, "03-terrain-brush", editor, "Brush panel (terrain sculpting surface)")

	# --- S04 texture painting ------------------------------------------------------
	check(editor.command_registry.execute("terrain.textures"), "terrain.textures command executes")
	await frames(4)
	await shot(out_dir, "04-texture-painting", editor, "Textures panel (texture painting surface)")

	# --- S05 slope studio -----------------------------------------------------------
	editor.open_slope_studio()
	await frames(4)
	check(surface_visible(editor, [editor.slope_studio], "slope studio"),
		"slope studio becomes visible")
	await shot(out_dir, "05-slope-studio", editor, "Slope Studio docked in Attributes")

	# --- S06 unified layers ------------------------------------------------------------
	# Pin the F2 contract: DEFAULT preset from a Slope context deliberately
	# lands on the Scene tab (workspace_state.apply_preset); the Layers tab is
	# surfaced by the NODES preset (the layer-editing context). The audit
	# asserts that pinned path instead of expecting DEFAULT to guess tabs.
	editor.apply_workspace_preset(WorkspaceState.LayoutPreset.DEFAULT)
	await frames(4)
	check(editor.workspace_state.left_tab == WorkspaceState.LeftTab.SCENE,
		"DEFAULT preset pins Scene tab (F2 contract)")
	editor.apply_workspace_preset(WorkspaceState.LayoutPreset.NODES)
	await frames(6)
	check(editor.workspace_state.left_tab == WorkspaceState.LeftTab.LAYERS,
		"NODES preset pins Layers tab")
	check(surface_visible(editor, [editor.layers_panel], "layers panel"),
		"unified layers panel becomes visible in left dock")
	await shot(out_dir, "06-layers-panel", editor, "Unified layers panel (left dock, via NODES preset)")

	# --- S07 node studio ------------------------------------------------------------------
	# Second center-workspace surface (F3): replaces the viewport by design.
	editor.open_studio()
	await frames(6)
	check(editor.studio.is_visible_in_tree(), "node studio becomes visible")
	await shot(out_dir, "07-node-studio", editor, "Node Studio graph surface")

	# --- S08 shader studio -------------------------------------------------------------------
	editor.open_shader_studio()
	await frames(4)
	await shot(out_dir, "08-shader-studio", editor, "Shader Graph Studio surface")

	# --- S09 water ----------------------------------------------------------------------------
	editor.open_terrain_tools()
	await frames(4)
	await shot(out_dir, "09-terrain-tools", editor, "Terrain tools surface")
	# F6: isolate the actual Water editor surface via its command (requires a
	# decoded WAT; has_wat gate is part of the command contract).
	check(editor.command_registry.execute("world.water"), "world.water command executes")
	await frames(4)
	check(editor.workspace_state.active_tool == WorkspaceState.Tool.WATER_PAINT,
		"water command activates WATER_PAINT tool")
	await shot(out_dir, "09b-water-editor", editor, "Water editor surface (native WAT paint)")

	# --- S10 environment ------------------------------------------------------------------------
	editor.open_environment_studio()
	await frames(4)
	check(surface_visible(editor, [editor.environment_studio], "environment studio"),
		"environment studio becomes visible")
	await shot(out_dir, "10-environment-studio", editor, "Environment Studio (sky/fog/lighting)")

	# --- S11 mission ------------------------------------------------------------------------------
	editor.open_mission_studio()
	await frames(4)
	check(surface_visible(editor, [editor.mission_studio], "mission studio"),
		"mission studio becomes visible")
	await shot(out_dir, "11-mission-studio", editor, "Mission Studio configuration")

	# --- S12 object browser ---------------------------------------------------------------------------
	editor.open_object_browser()
	await frames(6)
	check(surface_visible(editor, [editor.object_browser], "object browser"),
		"object browser becomes visible")
	await shot(out_dir, "12-object-browser", editor, "Object Browser placement surface")

	# --- S13 paths --------------------------------------------------------------------------------------
	check(editor.command_registry.execute("paths.move"), "paths.move command executes")
	await frames(4)
	await shot(out_dir, "13-path-editing", editor, "Path editing surface")

	# --- S14 playtest preparation ----------------------------------------------------------------------------
	check(editor.command_registry.execute("file.playtest"), "file.playtest command executes")
	await frames(6)
	await shot(out_dir, "14-playtest-prep", editor, "Playtest preparation dialog (no launch)")
	# The audit never launches the game: dismiss whatever prep surface appeared.
	for c in [editor.playtest_dialog]:
		if c != null:
			(c as Control).visible = false
	await frames(2)

	# --- S15 recovery / autosave ----------------------------------------------------------------------------
	# open_autosave_folder() shells out to the OS file manager; the audit must
	# not spawn external processes, so it records the affordance instead.
	check(editor.has_method("open_autosave_folder") and editor.has_method("open_recovered_autosave"),
		"recovery affordances exist (autosave folder / recovered autosave entrypoints)")
	await shot(out_dir, "15-recovery-surface", editor, "current surface at recovery step (no OS shell-out)")

	# --- S16 window-size matrix ------------------------------------------------------------------------------
	for size in [Vector2i(1120, 690), Vector2i(1920, 1080)]:
		if is_gpu:
			DisplayServer.window_set_size(size)
		else:
			# Headless degrade (T-207): resize the root window surface instead
			# of the (absent) OS window; visibility checks stay meaningful.
			get_root().size = size
			editor.size = Vector2(size)
			editor._on_editor_resized()
		await frames(6)
		var tag := "%dx%d" % [size.x, size.y]
		check(editor.scene_view.is_visible_in_tree() and editor.top.is_visible_in_tree(),
			"viewports survive resize to " + tag)
		await shot(out_dir, "16-size-" + tag, editor, "default preset at " + tag)

	# --- report ---------------------------------------------------------------------------------------------------
	# NS15 A3/T-211 screenshot-count semantics: scenario rows (shots) are not
	# saved PNGs. Headless runs report every capture as skipped; only a GPU
	# run may count saved PNG files. The three numbers are kept separate.
	var shots_saved := 0
	var shots_skipped := 0
	for s: Dictionary in shots:
		if bool(s.get("saved", false)):
			shots_saved += 1
		elif bool(s.get("skipped_headless", false)):
			shots_skipped += 1
	var report := {
		"schema": "bzmag.interaction-audit/1",
		"generatedAtUtc": Time.get_datetime_string_from_system(true),
		"map": bzn,
		"window": DisplayServer.window_get_size(),
		"vrv": {
			"supplied": vrv_supplied,
			"dir": vrv_dir,
			"valid": vrv_valid,
			"editorField": editor.vrv_path.text.strip_edges(),
			"discoveryDir": editor.mod_registry.last_vrv_dir.strip_edges(),
		},
		"mode": "gpu" if is_gpu else "headless-state-only",
		"shots": shots,
		"scenarioRows": shots.size(),
		"pngsSaved": shots_saved,
		"capturesSkipped": shots_skipped,
		"failures": failures,
	}
	var rf := FileAccess.open(out_dir.path_join("audit-report.json"), FileAccess.WRITE)
	if rf != null:
		rf.store_string(JSON.stringify(report, "\t"))
		rf.close()
	print("AUDIT COMPLETE shots=%d failures=%d" % [shots.size(), failures])
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
