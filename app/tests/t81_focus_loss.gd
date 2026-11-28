extends SceneTree
## T-81 P0 behavioral oracle: OS focus loss (or a lost mouse capture) must abort
## every in-flight paint gesture instead of committing it or leaving it orphaned.
## Covers native Height/Color/Tile strokes, Sculpt, Color Layer, both masks and
## Water, plus the already committed work and Undo history around them.
##
## Usage: godot --path app --headless --script res://tests/t81_focus_loss.gd -- <brave.bzn> <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0
var editor = null
var doc: Document = null
var terrain: Terrain = null


func _initialize() -> void:
	call_deferred("run")
	# A broken oracle must fail loudly instead of leaving headless Godot alive.
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _settle(frames: int = 2) -> void:
	for _i in frames:
		await process_frame


func _own_stroke(panel: Control, point: Vector2) -> void:
	# Mirror the editor's own bookkeeping: paint_view is what proves the editor
	# still believes it owns the gesture.
	editor.paint_view = panel
	editor.paint_button = MOUSE_BUTTON_LEFT
	editor.paint_background = false
	editor.anchor = point


func _focus_out(app_level: bool = true) -> void:
	if app_level:
		editor.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	else:
		editor.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	# The editor defers its decision by one frame so a new window's focus-in can
	# win, and the missed-release fallback lives in _process. One frame exercises
	# the real engine order without reaching into private state.
	await process_frame


func _assert_clean(label: String, undo_before: int) -> void:
	check(not doc.has_active_edit_transaction(), label + ": no stroke ownership remains")
	check(editor.paint_view == null, label + ": paint_view was released")
	check(doc.undo_stack.size() == undo_before, label + ": no Undo entry was recorded")


## Layer composition previews are legitimate UI state; a domain switch goes
## through clear_incompatible_preview. Reset it so each case starts neutral.
func _reset_preview() -> void:
	if doc != null and doc.has_active_preview_context():
		doc.clear_preview()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	var brave_bzn := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("t81-focus-loss.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1280, 720)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	check(editor.open_map(brave_bzn), "setup: Brave fixture opens")
	await _settle(4)
	doc = editor.document
	terrain = doc.package.terrain
	var dims := terrain.dimensions

	check(doc.add_sculpt_layer() == 0, "setup: one sculpt layer exists")
	check(doc.add_sculpt_mask(0, 1.0), "setup: the sculpt layer has a fully revealing mask")
	check(doc.add_color_layer() == 0, "setup: one color layer exists")
	check(doc.add_color_mask(0, 0.0), "setup: the color layer has a fully hiding mask")
	var water_ok := doc.package.water != null and doc.valid_water_layer(0) and doc.water_block_count() > 0
	check(water_ok, "setup: the fixture carriers a water layer")
	if water_ok:
		for block in doc.water_block_count():
			doc.set_water_cover(0, block, false)
	editor.remember_saved_changes()
	await _settle(1)

	# ---------------------------------------------------------------------
	# A. Native Height stroke.
	# ---------------------------------------------------------------------
	var undo0 := doc.undo_stack.size()
	var heights0 := terrain.heights.duplicate()
	var edits0 := doc.edits.duplicate()
	var height_index := 96 * dims.x + 96
	check(doc.begin_stroke(), "height: stroke begins")
	doc.dab(Vector2(96, 96), 16.0, 5.0)
	check(terrain.heights[height_index] != heights0[height_index], "height: the dab moved the surface")
	_own_stroke(editor.scene_view, Vector2(96, 96))
	await _focus_out()
	check(not doc.stroke_active, "height: focus loss cancels the stroke")
	_assert_clean("height", undo0)
	check(terrain.heights == heights0, "height: every touched sample was restored byte-exactly")
	check(doc.edits == edits0, "height: no native edit survived the cancelled stroke")
	_reset_preview()

	# ---------------------------------------------------------------------
	# B. Native Color stroke (window-level focus-out path).
	# ---------------------------------------------------------------------
	undo0 = doc.undo_stack.size()
	var colors0 := terrain.color_edits.duplicate()
	check(doc.begin_stroke(Terrain.Layer.COLOR), "color: stroke begins")
	doc.dab_material(Vector2(128, 128), 16.0, 0xff0000, Document.BrushShape.BELL, 1.0)
	check(terrain.color_edits != colors0, "color: the dab staged native edits")
	_own_stroke(editor.top, Vector2(128, 128))
	await _focus_out(false)
	check(not doc.stroke_active, "color: window focus loss cancels the stroke")
	_assert_clean("color", undo0)
	check(terrain.color_edits == colors0, "color: native color edits were restored")
	_reset_preview()

	# ---------------------------------------------------------------------
	# C. Native Tile stroke.
	# ---------------------------------------------------------------------
	undo0 = doc.undo_stack.size()
	var tiles0 := terrain.tile_edits.duplicate()
	check(doc.begin_stroke(Terrain.Layer.TILES), "tile: stroke begins")
	doc.dab_material(Vector2(160, 160), 16.0, 3, Document.BrushShape.BELL, 1.0, 0)
	check(terrain.tile_edits != tiles0, "tile: the dab staged native block edits")
	_own_stroke(editor.scene_view, Vector2(160, 160))
	await _focus_out()
	check(not doc.stroke_active, "tile: focus loss cancels the stroke")
	_assert_clean("tile", undo0)
	check(terrain.tile_edits == tiles0, "tile: native texture edits were restored")
	_reset_preview()

	# ---------------------------------------------------------------------
	# D. Sculpt stroke.
	# ---------------------------------------------------------------------
	undo0 = doc.undo_stack.size()
	var sculpt0: Array = doc.sculpt_layers.duplicate(true)
	check(doc.begin_sculpt_stroke(), "sculpt: stroke begins")
	check(doc.sculpt_dab(Vector2(192, 192), 16.0, 20.0), "sculpt: the dab is accepted")
	check(doc.sculpt_layers != sculpt0, "sculpt: the dab moved live deltas")
	_own_stroke(editor.scene_view, Vector2(192, 192))
	await _focus_out()
	check(not doc.sculpt_stroke_active, "sculpt: focus loss cancels the stroke")
	_assert_clean("sculpt", undo0)
	check(doc.sculpt_layers == sculpt0, "sculpt: the delta stack was restored byte-exactly")
	_reset_preview()

	# ---------------------------------------------------------------------
	# E. Color Layer stroke.
	# ---------------------------------------------------------------------
	undo0 = doc.undo_stack.size()
	var color_layers0: Array = doc.color_layers.duplicate(true)
	check(doc.begin_color_stroke(), "color layer: stroke begins")
	check(doc.color_dab(Vector2(224, 224), 16.0, 0x00ff00), "color layer: the dab is accepted")
	check(doc.color_layers != color_layers0, "color layer: the dab moved live samples")
	_own_stroke(editor.scene_view, Vector2(224, 224))
	await _focus_out()
	check(not doc.color_stroke_active, "color layer: focus loss cancels the stroke")
	_assert_clean("color layer", undo0)
	check(doc.color_layers == color_layers0, "color layer: the sample stack was restored byte-exactly")
	_reset_preview()

	# ---------------------------------------------------------------------
	# F. Sculpt Mask stroke.
	# ---------------------------------------------------------------------
	undo0 = doc.undo_stack.size()
	var sculpt_mask0: Array = doc.sculpt_layers.duplicate(true)
	check(doc.begin_sculpt_mask_stroke(), "sculpt mask: stroke begins")
	check(doc.sculpt_mask_dab(Vector2(256, 256), 16.0, 0.0, Document.BrushShape.BELL, 1.0),
		"sculpt mask: the dab is accepted")
	check(doc.sculpt_layers != sculpt_mask0, "sculpt mask: the dab moved live mask samples")
	_own_stroke(editor.scene_view, Vector2(256, 256))
	await _focus_out()
	check(not doc.sculpt_mask_stroke_active, "sculpt mask: focus loss cancels the stroke")
	_assert_clean("sculpt mask", undo0)
	check(doc.sculpt_layers == sculpt_mask0, "sculpt mask: the mask stack was restored byte-exactly")
	_reset_preview()

	# ---------------------------------------------------------------------
	# G. Color Mask stroke.
	# ---------------------------------------------------------------------
	undo0 = doc.undo_stack.size()
	var color_mask0: Array = doc.color_layers.duplicate(true)
	check(doc.begin_color_mask_stroke(), "color mask: stroke begins")
	check(doc.color_mask_dab(Vector2(288, 288), 16.0, 1.0), "color mask: the dab is accepted")
	check(doc.color_layers != color_mask0, "color mask: the dab moved live mask samples")
	_own_stroke(editor.scene_view, Vector2(288, 288))
	await _focus_out()
	check(not doc.color_mask_stroke_active, "color mask: focus loss cancels the stroke")
	_assert_clean("color mask", undo0)
	check(doc.color_layers == color_mask0, "color mask: the mask stack was restored byte-exactly")
	_reset_preview()

	# ---------------------------------------------------------------------
	# H. Water stroke.
	# ---------------------------------------------------------------------
	if water_ok:
		undo0 = doc.undo_stack.size()
		var water0: Dictionary = doc.water_edits.duplicate(true)
		check(doc.begin_water_stroke(), "water: stroke begins")
		doc.water_dab(Vector2(64, 64), 48.0, 2, true)
		check(doc.water_edits != water0, "water: the dab staged cover edits")
		_own_stroke(editor.top, Vector2(64, 64))
		editor.water_tools.layer_button.select(0)
		await _focus_out()
		check(not doc.water_stroke_active, "water: focus loss cancels the stroke")
		_assert_clean("water", undo0)
		check(doc.water_edits == water0, "water: the originating layer is restored after selection changes")
		_reset_preview()

	# ---------------------------------------------------------------------
	# I. Missed release (no release event reached the editor): the _process
	#    fallback must cancel, never commit a stroke the user finished outside.
	# ---------------------------------------------------------------------
	undo0 = doc.undo_stack.size()
	var heights_i := terrain.heights.duplicate()
	var edits_i := doc.edits.duplicate()
	check(doc.begin_stroke(), "missed release: stroke begins")
	doc.dab(Vector2(320, 320), 16.0, 9.0)
	_own_stroke(editor.scene_view, Vector2(320, 320))
	editor._process(0.016)
	check(not doc.stroke_active, "missed release: the fallback cancels the orphan stroke")
	_assert_clean("missed release", undo0)
	check(terrain.heights == heights_i and doc.edits == edits_i,
		"missed release: no pixels were committed by the abandoned stroke")

	# ---------------------------------------------------------------------
	# J. Committed work survives, and the next gesture is admitted normally.
	# ---------------------------------------------------------------------
	var undo_j := doc.undo_stack.size()
	var base_j := terrain.heights.duplicate()
	var committed_index := 416 * dims.x + 416
	check(doc.begin_stroke(), "committed work: the stroke begins")
	doc.dab(Vector2(416, 416), 16.0, 7.0)
	doc.end_stroke()
	check(doc.undo_stack.size() == undo_j + 1, "committed work: one Undo entry for the committed gesture")
	var committed_value := terrain.heights[committed_index]
	check(committed_value != base_j[committed_index], "committed work: the committed edit exists")

	var undo_k := doc.undo_stack.size()
	check(doc.begin_stroke(), "committed work: a new stroke is admitted")
	doc.dab(Vector2(448, 448), 16.0, 9.0)
	_own_stroke(editor.scene_view, Vector2(448, 448))
	await _focus_out()
	check(doc.undo_stack.size() == undo_k, "committed work: the cancelled stroke added no history")
	check(terrain.heights[committed_index] == committed_value,
		"committed work: the earlier committed edit was not rolled back")
	check(terrain.heights[448 * dims.x + 448] == base_j[448 * dims.x + 448],
		"committed work: only the cancelled stroke was restored")

	# Save/Undo admission returns after the cancellation.
	check(not doc.has_active_edit_transaction(), "committed work: serialization admission is free again")
	var save_path := scratch.path_join("t81-focus-loss-save.bzmag")
	editor.save_project(save_path)
	await _settle(1)
	check(FileAccess.file_exists(save_path), "committed work: Save is available after focus-loss cancellation")
	doc.undo()
	check(doc.undo_stack.size() == undo_k - 1, "committed work: Undo still walks the committed history")
	check(terrain.heights[committed_index] == base_j[committed_index],
		"committed work: Undo reverts the committed edit, not the cancelled stroke")

	editor.free()
	await process_frame
	print("T-81 focus-loss gesture lifecycle verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
