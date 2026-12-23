extends SceneTree
## Focused primary tool shelf suite (SAIHANDOFF-2 W4: R20, with R06 label checks).
##
## Pins the discoverability contract: Brush, Shape, Select/Move, Place, Path, Water and
## Nodes are visible in one top row, every button drives the same WorkspaceState.Tool
## as the Tools palette and menus, exactly one tool reads active, unavailable tools
## are disabled with a reason, and rapid switching leaves a consistent state.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Water := preload("res://formats/water_v5.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _make_doc(objects: bool, water: bool) -> Document:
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
	doc.base_heights = terrain.heights.duplicate()
	if objects:
		doc.package.objects.append({
			"transform": Transform3D(Basis(), Vector3(0.0, 100.0, 0.0)),
			"odf": "obstacl01",
			"label": "",
		})
	if water:
		var wat := Water.new()
		wat.width = 8
		wat.depth = 8
		wat.first_height = 90.0
		var tiles := PackedVector2Array([Vector2(3, 4)])
		wat.first_tiles = tiles
		wat.layers = [{"index": 0, "height": 90.0, "tiles": tiles}]
		doc.package.water = wat
		doc.water_heights[0] = 90.0
	return doc


func _active_ids(editor) -> Array[String]:
	var ids: Array[String] = []
	for id: String in editor.tool_shelf_buttons:
		if (editor.tool_shelf_buttons[id] as Button).button_pressed:
			ids.append(id)
	return ids


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-tool-shelf")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("tool-shelf.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	for _i in 3:
		await process_frame

	# --- No map: the shelf exists and explains its disabled state ----------------
	var shelf = editor.tool_shelf
	check(shelf is HFlowContainer and shelf.name == "PrimaryToolShelf",
		"the primary tool shelf is a wrapping row in the top workspace")
	check(editor.tool_shelf_buttons.size() == 7,
		"the shelf exposes the seven primary tools (got %d)" % editor.tool_shelf_buttons.size())
	for id: String in ["brush", "shape", "select", "place", "path", "water", "nodes"]:
		check(editor.tool_shelf_buttons.has(id), "shelf contains '%s'" % id)
		check(not String((editor.tool_shelf_buttons[id] as Button).tooltip_text).is_empty(),
			"the '%s' shelf button explains itself in a tooltip" % id)
	editor.sync_tool_shelf()
	for id: String in editor.tool_shelf_buttons:
		check((editor.tool_shelf_buttons[id] as Button).disabled,
			"the '%s' tool is disabled without a map" % id)

	# --- Map with objects and water: every tool maps to WorkspaceState.Tool -------
	var doc := _make_doc(true, true)
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.object_tool.bind(doc, editor.top, editor.scene_view)
	editor.set_center_mode(editor.workspace_state.CenterMode.SPLIT_3D_2D)
	editor.sync_actions()
	for _i in 2:
		await process_frame
	for id: String in editor.tool_shelf_buttons:
		check(not (editor.tool_shelf_buttons[id] as Button).disabled,
			"the '%s' tool is available on a map with objects and water" % id)

	var cases := [
		["brush", editor.workspace_state.Tool.TERRAIN_BRUSH],
		["shape", editor.workspace_state.Tool.SLOPE],
		["select", editor.workspace_state.Tool.OBJECT_MOVE],
		["path", editor.workspace_state.Tool.PATH_MOVE],
		["water", editor.workspace_state.Tool.WATER_PAINT],
	]
	for entry in cases:
		var id: String = entry[0]
		(editor.tool_shelf_buttons[id] as Button).pressed.emit()
		editor.sync_actions()
		check(editor.workspace_state.active_tool == int(entry[1]),
			"pressing '%s' selects its WorkspaceState tool" % id)
		var active := _active_ids(editor)
		check(active.size() == 1 and active[0] == id,
			"exactly '%s' reads active after the switch (got %s)" % [id, str(active)])

	# --- Place opens the browser, arming placement lights the same button --------
	(editor.tool_shelf_buttons["place"] as Button).pressed.emit()
	editor.sync_actions()
	check(editor.workspace_state.left_tab == editor.workspace_state.LeftTab.ASSETS,
		"the Place shelf button opens the Assets dock")
	editor.start_place_object("obstacl01", 0, 0, false)
	editor.sync_actions()
	check(editor.workspace_state.active_tool == editor.workspace_state.Tool.OBJECT_PLACE,
		"arming a placement selects OBJECT_PLACE in the shared state")
	check("place" in _active_ids(editor), "the Place shelf button reads active while placement is armed")
	editor.cancel_place_object(false)
	editor.sync_actions()

	# --- Nodes is a center mode, not a tool id ----------------------------------
	(editor.tool_shelf_buttons["nodes"] as Button).pressed.emit()
	editor.sync_actions()
	check(editor.workspace_state.center_mode == editor.workspace_state.CenterMode.NODES,
		"the Nodes shelf button opens the Node Graph workspace")
	check("nodes" in _active_ids(editor), "Nodes reads active while the graph workspace is open")
	editor.set_center_mode(editor.workspace_state.CenterMode.SPLIT_3D_2D)
	editor.sync_actions()

	# --- Rapid switching leaves a consistent single-tool state ------------------
	for id: String in ["brush", "shape", "select", "path", "brush", "water", "shape"]:
		(editor.tool_shelf_buttons[id] as Button).pressed.emit()
		editor.sync_actions()
	var final_active := _active_ids(editor)
	check(final_active.size() == 1 and final_active[0] == "shape",
		"rapid switching ends with exactly the last tool active (got %s)" % str(final_active))

	# --- R06: no implementation words leak into the shelf -----------------------
	for id: String in editor.tool_shelf_buttons:
		var button: Button = editor.tool_shelf_buttons[id]
		check(not button.text.contains("Docked") and not button.tooltip_text.contains("Docked")
			and not button.tooltip_text.contains("No Modal Popup"),
			"'%s' uses a functional label, not an implementation note" % id)

	print("Primary tool shelf suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
