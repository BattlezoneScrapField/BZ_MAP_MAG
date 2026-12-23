extends SceneTree
## Focused Shape `Live [x]` suite (SAIHANDOFF-2 W3: R23).
##
## Pins the preview lifecycle the user asked for: one obvious Live toggle, recompute
## from committed heights on every parameter change through a bounded debounce, keep
## the last valid preview on an invalid edit, deterministic A→B→A results, one-Undo
## Apply, no clearing of a foreign preview, and an explicit Live-off state.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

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
	terrain.dimensions = Vector2i(512, 512)
	terrain.origin = Vector2i(-256, -256)
	terrain.heights.resize(512 * 512)
	terrain.heights.fill(100.0)
	terrain.min_height = 0.0
	terrain.max_height = 200.0
	doc.package.terrain = terrain
	doc.package.granularity = 0.1
	doc.base_heights = terrain.heights.duplicate()
	return doc


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-shape-live")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("shape-live.cfg")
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
	for _i in 2:
		await process_frame
	var panel = editor.slope_studio
	panel.begin(doc, Vector2(0, 0))
	for _i in 2:
		await process_frame
	# The committed baseline before any preview: the preview composes over it and
	# Apply writes the composed samples into the authoring edits.
	var baseline: PackedFloat32Array = doc.package.terrain.heights.duplicate()

	check(panel.live_check.button_pressed,
		"Live is the default shape-preview mode")
	check(panel.preview_shape() and panel.is_preview_active(),
		"the first Live preview arms and shows a slope-owned preview")
	check(not doc.preview_after.is_empty(), "the preview contributes real terrain samples")

	# --- A profile change must not make the preview disappear -------------------
	panel.profile.select(1)
	panel.mark_dirty()
	check(panel.flush_live_preview() and panel.is_preview_active(),
		"a profile change recomputes and keeps the preview visible")
	check(not doc.preview_after.is_empty(), "the recomputed preview still contributes samples")

	# --- An invalid edit keeps the last valid visualization ---------------------
	panel.mask_min.text = "1000"
	panel.mask_max.text = "2000"
	panel.mark_dirty()
	var invalid_ok: bool = panel.flush_live_preview()
	check(not invalid_ok, "a mask that covers no terrain refuses the update")
	check(panel.is_preview_active() and doc.has_preview() and doc.preview_owner == "slope",
		"the last valid slope preview stays alive after an invalid edit")
	check(panel.message.text.contains("last valid preview is kept"),
		"the panel explains that the last valid preview is kept (got '%s')" % panel.message.text)
	panel.mask_min.text = ""
	panel.mask_max.text = ""
	check(panel.flush_live_preview(), "the restored parameters preview again")

	# --- Deterministic A -> B -> A ---------------------------------------------
	panel.target_height.value = 120.0
	panel.mark_dirty()
	check(panel.flush_live_preview(), "target A previews")
	var a_after: Dictionary = doc.preview_after.duplicate()
	var a_before: Dictionary = doc.preview_before.duplicate()
	panel.target_height.value = 140.0
	panel.mark_dirty()
	check(panel.flush_live_preview(), "target B previews")
	check(doc.preview_after != a_after, "target B changes the previewed heights")
	panel.target_height.value = 120.0
	panel.mark_dirty()
	check(panel.flush_live_preview(), "target A previews again")
	check(doc.preview_after == a_after and doc.preview_before == a_before,
		"A -> B -> A returns the exact first composition (no cumulative drift)")

	# --- Apply commits exactly one Undo entry ----------------------------------
	var undo_before := doc.undo_stack.size()
	var preview_count := doc.preview_after.size()
	panel.apply_shape()
	check(doc.undo_stack.size() == undo_before + 1,
		"Apply commits exactly one Undo entry (%d -> %d)" % [undo_before, doc.undo_stack.size()])
	check(not doc.has_preview(), "Apply clears the preview instead of serializing preview data")
	check(preview_count > 0 and doc.package.terrain.heights != baseline, "Apply writes the composed heights (%d previewed samples)" % preview_count)
	check(doc.edits.size() > 0, "the shaped samples are recorded as authoring edits over the base terrain")
	doc.undo()
	check(doc.package.terrain.heights == baseline, "Undo restores the exact committed heights")

	# --- Live off is an explicit state, not a stale preview --------------------
	panel.live_check.set_pressed_no_signal(false)
	panel._on_live_toggled(false)
	check(not panel.is_preview_active(), "turning Live off clears the owned preview")
	check(panel.message.text.contains("Preview unavailable until Live is enabled"),
		"Live off states that the preview is unavailable (got '%s')" % panel.message.text)
	panel.mark_dirty()
	check(not doc.has_preview(), "parameter edits with Live off do not silently preview")
	panel.live_check.set_pressed_no_signal(true)
	panel._on_live_toggled(true)
	check(panel.flush_live_preview() and panel.is_preview_active(),
		"turning Live back on restores the live preview")

	# --- A foreign preview is never cleared by this panel ----------------------
	panel.clear_preview()
	doc.clear_preview()
	check(doc.show_preview({0: 101.0}, {}, "sculpt"), "a foreign sculpt preview is admitted")
	panel.live_check.set_pressed_no_signal(false)
	panel._on_live_toggled(false)
	panel.mark_dirty()
	check(doc.has_preview() and doc.preview_owner == "sculpt",
		"Live-off parameter edits preserve a foreign Sculpt preview")
	panel.live_check.set_pressed_no_signal(true)
	panel._on_live_toggled(true)
	panel.flush_live_preview()
	check(doc.has_preview() and doc.preview_owner == "sculpt",
		"a slope Live refresh is refused while a foreign preview owns the document")
	doc.clear_preview()

	# --- R23: Shape Terrain (terrain_commands.gd) also has Live [x] parity -----
	var shape_panel = editor.terrain_tools
	shape_panel.begin(doc, Vector2i(256, 256), 32.0)
	check(shape_panel.live_check.button_pressed,
		"R23: Shape Terrain defaults to Live preview on")
	shape_panel.height.value = 125.0
	shape_panel.grade_x.value = 10.0
	shape_panel.mark_dirty()
	check(shape_panel.flush_live_preview() and shape_panel.is_preview_active() and not doc.preview_after.is_empty(),
		"R23: Shape Terrain Live updates preview on parameter change without extra clicks")
	var sh_a: Dictionary = doc.preview_after.duplicate()
	shape_panel.height.value = 145.0
	shape_panel.mark_dirty()
	check(shape_panel.flush_live_preview() and doc.preview_after != sh_a,
		"R23: Shape Terrain Live recomputes immediately from committed heights")
	shape_panel.height.value = 125.0
	shape_panel.mark_dirty()
	check(shape_panel.flush_live_preview() and doc.preview_after == sh_a,
		"R23: Shape Terrain Live A -> B -> A is deterministic with zero drift")
	shape_panel.live_check.set_pressed_no_signal(false)
	shape_panel._on_live_toggled(false)
	check(not shape_panel.is_preview_active() and shape_panel.message.text.contains("Preview unavailable until Live is enabled"),
		"R23: Shape Terrain Live off clears its preview and states why")
	shape_panel.live_check.set_pressed_no_signal(true)
	shape_panel._on_live_toggled(true)
	shape_panel.clear_preview()

	print("Shape Live suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
