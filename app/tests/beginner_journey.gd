extends SceneTree
## NS19 Wave E: end-to-end beginner journey harness.
##
## One continuous authored session, not isolated panel-presence checks:
## create a new map in a fresh folder -> configure terrain -> sculpt ->
## color/sculpt layers -> procedural node composition + bake ->
## environmental edit -> place/transform/duplicate a native object ->
## edit a path -> undo/redo across steps -> save BZMAG -> reopen and
## verify identical authored state -> export into an isolated native
## package -> reimport and compare. Starts from the blank Stock BZN
## (no TER) exactly like a first-time user. Args: blank BZN, fresh
## scratch dir.
##
## Honest scope (Review III): creation drives Snapshots.create_native_flat_map
## with explicit Stock options -- NOT the New Map wizard dialog (wizard
## inspection/ODF-conversion refusal lives in new_map_wizard tests);
## authoring drives production document/bridge APIs after editor.open_map,
## not panel buttons (panel wiring lives in workspace_dock/node_onboarding/
## unified_layers suites). This harness witnesses that the DOCUMENT-LEVEL
## journey composes end to end; it does not claim dialog-level coverage.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(600.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass blank BZN and a fresh scratch directory.")
		quit(2)
		return
	var blank_bzn := String(args[0])
	var scratch := String(args[1])
	var writer := Snapshots.new()

	# 1-3. Create a new map with explicit Stock/instant options (the same
	# options shape the New Map wizard passes; the wizard dialog itself is
	# witnessed in its own suites, not driven here).
	var target := scratch.path_join("journey-map")
	var create_options := {
		"mod_profile": "stock",
		"mission_profile": "instant",
		"configure_mission": true,
		"sync_mission_dll": true,
		"sanitize_stock_objects": true,
		"trim_showcase_objects": true,
	}
	var created: bool = writer.create_native_flat_map(blank_bzn, target, 2048, 100.0, "", create_options)
	check(created, "journey: new flat map created in a fresh folder (%s)" % writer.error)
	if not created:
		print("FAILURES: %d" % failures)
		quit(1)
		return
	var journey_bzn := target.path_join(blank_bzn.get_file())
	var editor := EditorScene.instantiate()
	root.add_child(editor)
	editor.set_anchors_preset(Control.PRESET_TOP_LEFT)
	editor.size = Vector2(1280, 720) if DisplayServer.get_name() == "headless" else Vector2(root.size)
	check(editor.open_map(journey_bzn), "journey: created map opens in the editor (%s)" % editor.status.text)
	await process_frame
	await process_frame
	var doc: Document = editor.document
	var terrain: Object = doc.package.terrain
	check(terrain.dimensions == Vector2i(1024, 1024) and terrain.origin == Vector2i(-512, -512),
		"journey: terrain dimensions configured (2048 m square)")
	check(String(doc.mod_profile) == "stock", "journey: Stock compatibility profile selected (detected=%s)" % doc.mod_profile)

	# 4. Sculpt terrain with undo/redo.
	var centre: int = 512 * int(terrain.dimensions.x) + 512
	var base_height: float = terrain.heights[centre]
	doc.begin_stroke()
	doc.dab(Vector2(512, 512), 48, 24)
	doc.end_stroke()
	editor._process(0)
	check(terrain.heights[centre] > base_height + 5.0, "journey: sculpt stroke raises terrain")
	doc.undo()
	check(is_equal_approx(terrain.heights[centre], base_height), "journey: undo restores pre-stroke height")
	doc.redo()
	check(terrain.heights[centre] > base_height + 5.0, "journey: redo reapplies the stroke")

	# 5. Color and Sculpt layers with masks.
	check(doc.add_color_layer() == 0, "journey: color layer created")
	check(doc.add_color_mask(0, 0.5), "journey: color mask created")
	check(doc.add_sculpt_layer() == 0, "journey: sculpt layer created")
	check(doc.add_sculpt_mask(0, 0.5), "journey: sculpt mask created")

	# 6-7. Procedural node composition: Examples chain -> preview -> bake.
	# The studio binds on open_map, but layer creation and strokes after
	# binding bump revisions the preview guard checks -- re-begin (the
	# production "open Node Studio" action) so the draft tracks the live
	# document, exactly as a user opening the studio would.
	var studio: Object = editor.studio
	studio.begin(doc, Vector2i(512, 512))
	await process_frame
	await process_frame
	studio.load_example()
	studio.preview()
	var waited := 0
	while studio.draft_state != studio.DraftState.PREVIEW and waited < 900:
		await process_frame
		waited += 1
	check(studio.draft_state == studio.DraftState.PREVIEW, "journey: node preview reaches PREVIEW (%d frames)" % waited)
	var undo_before_bake := doc.undo_stack.size()
	studio.bake()
	check(doc.undo_stack.size() == undo_before_bake + 1, "journey: node bake commits exactly one Undo")
	check(not doc.has_preview(), "journey: bake clears the preview")

	# 7b. Environmental edit through the production document API. The
	# blank map carries a .SKY companion; a writable-layout map accepts
	# surgical edits, a non-writable one must refuse explicitly (never a
	# silent no-op). Either outcome is an honest, checked disposition.
	if doc.can_edit_environment():
		var env_before: Dictionary = doc.effective_environment()
		var fog_before := float(env_before.get("fogStart", 100.0))
		var fog_end := float(env_before.get("fogEnd", fog_before + 100.0))
		# Keep the fogStart < fogEnd invariant: move fogEnd later instead
		# of fogStart past it (validate_edits refuses the inverted pair).
		var fog_target := fog_end + 50.0
		check(doc.set_environment_edits({"fogEnd": fog_target}),
			"journey: environment fog edit accepted on writable SKY (%s)" % doc.error)
		var env_after: Dictionary = doc.effective_environment()
		check(is_equal_approx(float(env_after.get("fogEnd", -1.0)), fog_target),
			"journey: environment edit visible in effective environment")
		doc.undo()
		var env_undone: Dictionary = doc.effective_environment()
		check(is_equal_approx(float(env_undone.get("fogEnd", -1.0)), fog_end),
			"journey: environment edit undo restores fogEnd")
	else:
		check(false, "journey: blank map SKY expected writable (can_edit_environment=false, error=%s)" % doc.error)

	# 8. Place, transform and duplicate a supported native object. The
	# blank map carries one native craft as the template view. Objects are
	# addressed by VIEW index through the document accessors (package
	# .objects is the native stream, not view-addressed).
	var count_start := doc.object_count()
	check(count_start >= 1, "journey: blank map carries a template native object")
	var template_view := 0
	var placed := -1
	if count_start >= 1:
		placed = doc.duplicate_object(template_view, Vector3(40.0, 0.0, -25.0))
		check(placed >= 0 and doc.object_count() == count_start + 1, "journey: duplicate placement creates a native object")
	if placed >= 0:
		var before_move: Transform3D = doc.object_transform(placed)
		check(doc.move_object(placed, before_move.origin + Vector3(5.0, 0.0, 0.0)), "journey: placed object transforms")
		var dup2 := doc.duplicate_object(placed, Vector3(-40.0, 0.0, 25.0))
		check(dup2 >= 0 and doc.object_count() == count_start + 2, "journey: second duplication succeeds")
		# Undo accounting (observed): the second duplication of an added
		# view rides place_native_object, which pushes an object_add AND
		# a transform step; the inverse walk therefore takes one undo
		# for the transform fix-up and one for the addition removal.
		# Placement identity matters, not the exact step count, so undo
		# until the journey placements are gone (bounded) and verify.
		var guard := 0
		while doc.object_count() > count_start and guard < 6:
			doc.undo()
			guard += 1
		check(doc.object_count() == count_start, "journey: undo unwinds both journey placements (guard=%d)" % guard)
		# Redo restores the placements symmetrically.
		guard = 0
		while doc.object_count() < count_start + 2 and guard < 6:
			doc.redo()
			guard += 1
		check(doc.object_count() == count_start + 2, "journey: redo restores both journey placements (guard=%d)" % guard)

	# 9. Path edit through the production document API (edit_path pushes
	# history; the inspector-level drag is the terrain-workflow suite's
	# witness, and set_path_edit is the silent/history-free applier --
	# the journey must use the history-pushing entry point).
	var path_before: Dictionary = doc.path_at(1)
	var path_points: PackedVector2Array = path_before.get("points", PackedVector2Array())
	if not path_points.is_empty():
		var edited_points := PackedVector2Array(path_points)
		var p0: Vector2 = edited_points[0]
		edited_points[0] = p0 + Vector2(2.5, -1.25)
		check(doc.edit_path(1, String(path_before["name"]), edited_points, int(path_before["type"])),
			"journey: path point edit commits")
		check(doc.path_at(1)["points"][0] != path_before["points"][0],
			"journey: path point edit is visible in document state")
		doc.undo()
		check(doc.path_at(1)["points"][0] == path_before["points"][0],
			"journey: path edit undo restores the point")
	else:
		check(false, "journey: blank map path carries points to edit")

	# 10-11. Save BZMAG and reopen: authored state must be identical.
	var saved := scratch.path_join("journey.bzmag")
	check(writer.save_project(doc, saved), "journey: BZMAG document saved (%s)" % writer.error)
	check(not writer.save_project(doc, saved), "journey: project collision refused")
	var reopened := Document.new()
	var heights_before: PackedFloat32Array = terrain.heights.duplicate()
	var objects_before := doc.object_count()
	check(reopened.open(saved), "journey: BZMAG reopens")
	if reopened.package != null and reopened.package.terrain != null:
		check(reopened.package.terrain.heights == heights_before, "journey: reopened heights identical")
		check(reopened.object_count() == objects_before, "journey: reopened object count identical")
		check(reopened.package.terrain.dimensions == terrain.dimensions, "journey: reopened dimensions identical")

	# 12-13. Export into an isolated native package and reimport-compare.
	var export_dir := scratch.path_join("journey-export")
	check(writer.export_native(doc, export_dir), "journey: native export succeeds (%s)" % writer.error)
	var exported := Document.new()
	check(exported.open(export_dir.path_join(journey_bzn.get_file())), "journey: exported package reopens")
	if exported.package != null and exported.package.terrain != null:
		check(exported.package.terrain.heights == heights_before, "journey: exported heights round-trip exactly")
		check(exported.object_count() == objects_before, "journey: exported object count round-trips")
		check(exported.package.terrain.dimensions == terrain.dimensions, "journey: exported dimensions round-trip")

	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
