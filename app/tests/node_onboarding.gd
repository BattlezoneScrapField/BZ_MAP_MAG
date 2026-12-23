extends SceneTree
## Focused Node Studio onboarding suite (SAIHANDOFF-2 W6.1: R24).
##
## Pins the first-flow contract: a visible Examples action builds one complete,
## valid Noise → Height/RGB/Tile chain with meaningful parameters; Problems names
## every unconnected output or invalid parameter instead of a silent no-op; Preview
## produces a node-owned preview; Bake commits one Undo; Reset restores the default
## chain. The output hint documents the typed ports.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Graph := preload("res://nodes/height_graph.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _stage_plgr(raw: String, scratch: String) -> String:
	var stage := scratch.path_join("plgr-stage")
	DirAccess.make_dir_recursive_absolute(stage)
	var source_dir := raw.get_base_dir()
	var dir := DirAccess.open(source_dir)
	if dir != null:
		for file_name: String in dir.get_files():
			if file_name.to_lower().begins_with(raw.get_file().get_basename().to_lower() + "."):
				var bytes := FileAccess.get_file_as_bytes(source_dir.path_join(file_name))
				var output := FileAccess.open(stage.path_join(file_name), FileAccess.WRITE)
				if output != null:
					output.store_buffer(bytes)
					output.close()
	var inf_path := stage.path_join(raw.get_file().get_basename() + ".inf")
	if not FileAccess.file_exists(inf_path):
		var inf := FileAccess.open(inf_path, FileAccess.WRITE)
		if inf != null:
			inf.store_string("[DESCRIPTION]
missionName = \"plgr\"
")
			inf.close()
	return stage.path_join(raw.get_file())


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass plgr_bzn scratch_dir")
		quit(2)
		return
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)
	var plgr := _stage_plgr(args[0], scratch)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("node-onboarding.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame
	check(editor.open_map(plgr), "open the Stock fixture: " + editor.status.text)
	for _i in 3:
		await process_frame
	var doc: Document = editor.document
	editor.studio.begin(doc, Vector2i(256, 256))
	for _i in 2:
		await process_frame
	var studio = editor.studio

	# --- Visible actions and honest default diagnostics -----------------------
	check(studio.examples_button != null and studio.examples_button.text == "Examples",
		"the Node Studio exposes a visible Examples action")
	check(studio.problems_button != null and studio.reset_button != null,
		"the Node Studio exposes Problems and Reset actions")
	var default_diag: Array[String] = studio.diagnostics()
	check(default_diag.any(func(line: String): return line.contains("Color Output is not connected")),
		"Problems names the unconnected Color Output on a default layer")
	check(default_diag.any(func(line: String): return line.contains("Tile Output is not connected")),
		"Problems names the unconnected Tile Output on a default layer")
	check(not default_diag.any(func(line: String): return line.contains("No problems")),
		"a default layer is not reported as problem-free")

	# --- Examples builds one complete valid chain ----------------------------
	studio.load_example()
	var item: Dictionary = studio.working[studio.selected]
	check(is_equal_approx(float(item.get("scale", 0.0)), 48.0) and is_equal_approx(float(item.get("amplitude", 0.0)), 18.0),
		"Examples sets meaningful noise scale and amplitude")
	check(studio.message.text.contains("Noise") and studio.message.text.contains("Height Output"),
		"Examples states the chain and the next step")
	check(studio.has_uncommitted_draft(), "Examples arms a visible draft")
	var example_diag: Array[String] = studio.diagnostics()
	check(example_diag.size() == 1 and example_diag[0].contains("No problems"),
		"Examples connects Height, RGB and Base Tile outputs without problems")
	studio.show_problems()
	check(studio.problems_box.visible and studio.problems_label.text.contains("No problems"),
		"the Problems panel shows the clean chain in the UI")

	# --- NS22 F: a stale worker result is rejected after document change ----
	studio.preview()
	doc.color_revision += 1
	var stale_waited := 0
	while studio.worker.is_started() and stale_waited < 900:
		await process_frame
		stale_waited += 1
	check(studio.draft_state != studio.DraftState.PREVIEW and not doc.has_preview(),
		"a stale Node Studio preview result is rejected after a document revision change")

	# --- Preview produces a node-owned preview ------------------------------
	studio.preview()
	var waited := 0
	while studio.draft_state != studio.DraftState.PREVIEW and waited < 900:
		await process_frame
		waited += 1
	check(studio.draft_state == studio.DraftState.PREVIEW,
		"Preview reaches the PREVIEW state after %d frames" % waited)
	check(doc.preview_owner == "node" and doc.preview_after.size() > 0,
		"Preview owns a real terrain preview with height deltas")
	check(studio.bake_button != null and not studio.bake_button.disabled,
		"Bake becomes available once the preview exists")

	# --- Bake commits one Undo; Undo restores the committed state -----------
	var undo_before := doc.undo_stack.size()
	studio.bake()
	check(doc.undo_stack.size() == undo_before + 1,
		"Bake commits exactly one Undo entry (%d -> %d)" % [undo_before, doc.undo_stack.size()])
	check(not doc.has_preview() and doc.edits.size() > 0,
		"Bake clears the preview and writes authoring height edits")
	doc.undo()
	check(doc.edits.is_empty() and not doc.has_preview(),
		"Undo restores the pre-bake heights and layer stack")

	# --- Reset restores the default chain -----------------------------------
	studio.load_example()
	studio.reset_selected_layer()
	var reset_item: Dictionary = studio.working[studio.selected]
	check(is_equal_approx(float(reset_item.get("scale", 0.0)), 28.0) and is_equal_approx(float(reset_item.get("amplitude", 0.0)), 10.0),
		"Reset restores the default layer parameters")
	check(studio.diagnostics().any(func(line: String): return line.contains("Color Output is not connected")),
		"the reset layer is honestly reported as height-only again")

	# --- Invalid parameters are named, never a silent no-op ----------------
	studio.working[studio.selected]["scale"] = 0.0
	check(studio.diagnostics().any(func(line: String): return line.contains("scale")),
		"Problems names an invalid noise scale")
	studio.preview()
	check(studio.message.text.to_lower().contains("scale"),
		"Preview refuses invalid parameters with the exact field name")

	# --- NS22 F: the mini preview evaluates the actual selected node graph ---
	studio.load_example()
	studio._selected_nodes.clear()
	studio._selected_nodes.append(Graph.NOISE)
	studio._update_mini_preview(Graph.NOISE)
	check(studio.mini_preview_label.text.contains("actual node output"),
		"the selected-node swatch labels its real graph evaluation")
	var swatch_before: Texture2D = studio.mini_preview_rect.texture
	studio.set_parameter("amplitude", 40.0)
	check(studio.mini_preview_rect.texture != null and studio.mini_preview_rect.texture != swatch_before,
		"editing a parameter re-evaluates the selected-node swatch")
	studio.working[studio.selected]["links"][Graph.BLEND][1] = ""
	studio._selected_nodes.clear()
	studio._selected_nodes.append(Graph.BLEND)
	studio._update_mini_preview(Graph.BLEND)
	check(studio.mini_preview_label.text.contains("incomplete input connection"),
		"an incomplete node shows its missing connection instead of a fabricated swatch")
	studio.load_example()

	print("Node Studio onboarding suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
