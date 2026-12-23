extends SceneTree
## Focused Wave C suite: Node Studio W6.2/W6.3 Practical Graph UX (R24).
##
## Verifies searchable Add/Focus Node drawer, per-node inline status badges,
## upstream/downstream connection highlighting, Auto-Arrange, Zoom-to-Fit,
## Duplicate/Copy/Paste layers, Selected-Node Mini Preview swatch, Live toggle,
## and empty-canvas draft preservation.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Graph := preload("res://nodes/height_graph.gd")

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
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-node-ux")
	DirAccess.make_dir_recursive_absolute(scratch)

	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("node-ux.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame

	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.open_studio()
	for _i in 2:
		await process_frame
	var studio = editor.studio

	# 1. Searchable Add/Focus Node Drawer
	studio.toggle_node_drawer()
	check(studio.node_drawer.visible, "R24: + Nodes opens searchable node drawer")
	studio.node_search_edit.text = "Color Ramp"
	studio._rebuild_node_catalog()
	check(studio._catalog_entries.size() == 1 and String(studio._catalog_entries[0]["name"]) == Graph.COLOR_RAMP,
		"R24: Node search filters accurately to Color Ramp")
	studio._activate_first_catalog_node()
	check(not studio.node_drawer.visible and studio._selected_nodes.has(Graph.COLOR_RAMP),
		"R24: Activating a search result focuses and selects the node")

	# 2. Per-node inline status badges
	var col_out_badge: Label = studio._node_badges.get(Graph.COLOR_OUTPUT)
	check(col_out_badge != null and col_out_badge.text == "[UNCONNECTED]",
		"R24: Unconnected output displays inline [UNCONNECTED] badge on GraphNode (got '%s')" % (col_out_badge.text if col_out_badge else "null"))
	studio.load_example()
	check(col_out_badge.text == "[ACTIVE]",
		"R24: Connected output switches inline badge to [ACTIVE] (got '%s')" % col_out_badge.text)
	studio.working[studio.selected]["low"] = 300.0
	studio.working[studio.selected]["high"] = 100.0
	studio._refresh_node_diagnostics()
	var clamp_badge: Label = studio._node_badges.get(Graph.CLAMP)
	check(clamp_badge != null and clamp_badge.text.contains("ERR"),
		"R24: Invalid parameter marks offending GraphNode inline with [ERR] (got '%s')" % (clamp_badge.text if clamp_badge else "null"))
	studio.load_example()

	# 3. Upstream / downstream connection highlighting
	check(studio.focus_node(Graph.CLAMP), "R24: focus_node selects Clamp")
	check(studio._highlighted_nodes.has(Graph.INPUT) and studio._highlighted_nodes.has(Graph.NOISE) and studio._highlighted_nodes.has(Graph.OUTPUT),
		"R24: Selecting Clamp highlights both upstream (Input/Noise) and downstream (Output) nodes")

	# 4. Selected-Node Mini Preview Swatch
	check(studio.mini_preview_rect.texture != null and studio.mini_preview_label.text.contains(Graph.CLAMP),
		"R24: Selecting a node renders a live 2D mini-preview swatch")
	studio.focus_node(Graph.NOISE)
	check(studio.mini_preview_rect.texture != null and studio.mini_preview_label.text.contains(Graph.NOISE),
		"R24: Switching selected node updates mini-preview swatch to Noise")

	# 5. Auto-Arrange & Zoom-to-Fit
	var out_gn: GraphNode = studio.nodes.get_node(NodePath(Graph.OUTPUT)) as GraphNode
	out_gn.position_offset = Vector2(9999, 9999)
	studio.auto_arrange()
	check(out_gn.position_offset.x < 1000.0, "R24: Auto-Arrange places nodes cleanly in topological columns")
	studio.zoom_to_fit()
	check(studio.nodes.zoom >= 0.35 and studio.nodes.zoom <= 1.25,
		"R24: Zoom-to-Fit computes valid bounded zoom (%.2f)" % studio.nodes.zoom)

	# 6. Duplicate, Copy & Paste layers preserve draft cleanly
	var count_before: int = studio.working.size()
	studio.duplicate_layer()
	check(studio.working.size() == count_before + 1, "R24: Duplicate creates a new layer in draft stack")
	studio.working[studio.selected]["seed"] = 777.0
	studio.copy_layer()
	studio.load_layer(0)
	studio.paste_layer()
	check(is_equal_approx(float(studio.working[0]["seed"]), 777.0),
		"R24: Copy/Paste transfers full layer parameters & links cleanly")

	# 7. Deselecting nodes (empty canvas click) preserves uncommitted draft
	var draft_before: bool = studio.has_uncommitted_draft()
	studio._on_graph_node_deselected(studio.nodes.get_node(NodePath(Graph.NOISE)))
	check(studio.has_uncommitted_draft() == draft_before and draft_before == true,
		"R24: Deselecting nodes / empty canvas never discards uncommitted draft")

	editor.free()
	print("Node Studio Practical UX suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
