extends SceneTree
## Focused Solo + shape-layer group suite (SAIHANDOFF-2 W8.4 partial: R02/R22).
##
## Pins the analysis-preview contract: Solo shows only one layer in the viewport,
## never changes export or BZMAG, refuses Bake with a reason, and has a visible
## banner plus Exit Solo. Logical terrain-layer groups use stable UIDs and parent
## UIDs with cycle rejection, single membership, child reparenting and persistence;
## they never touch native export.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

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
			inf.store_string("[DESCRIPTION]\r\nmissionName = \"plgr\"\r\n")
			inf.close()
	return stage.path_join(raw.get_file())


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


func _params(start: Vector2, end: Vector2, target: float) -> Dictionary:
	return {
		"start": start,
		"end": end,
		"start_height": 100.0,
		"mode": "elevation",
		"target_height": target,
		"angle_deg": 0.0,
		"width_m": 32.0,
		"falloff_m": 8.0,
		"profile": "flat",
		"amplitude_m": 10.0,
		"terrace_levels": 4,
	}


func _batch() -> Dictionary:
	return {"mode": "single", "count": 1, "spacing_m": 64.0, "mirror_x": false, "mirror_z": false}


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass plgr_bzn scratch_dir")
		quit(2)
		return
	var plgr := _stage_plgr(args[0], args[1])
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("solo-groups.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame
	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.slope_studio.begin(doc, Vector2.ZERO)
	for _i in 2:
		await process_frame

	var uid_a := doc.add_shape_layer(_params(Vector2(-32, -32), Vector2(32, -32), 140.0), _batch(), "Alpha")
	var uid_b := doc.add_shape_layer(_params(Vector2(-32, 32), Vector2(32, 32), 60.0), _batch(), "Beta")
	check(uid_a > 0 and uid_b > uid_a, "two shape layers exist with ordered UIDs")
	check(doc.preview_shape_layers(), "the full stack previews")
	var both: Dictionary = doc.preview_after.duplicate()
	var b_only := -1
	for index: int in both:
		if not doc.shape_layer_by_uid(uid_a).is_empty():
			b_only = index
			break
	# Find a sample that only Beta affects (its region is z > 0).
	for index: int in both:
		var point := Vector2i(index % 512, index / 512)
		var world := (Vector2(point) - Vector2(256, 256)) * 2.0
		if world.y > 10.0:
			b_only = index
			break
	check(b_only >= 0, "the second layer has its own sample")

	# --- Solo shows only one layer, never changes export ------------------------
	check(doc.set_shape_solo(uid_b), "Solo can select the second layer")
	check(doc.preview_shape_layers(), "the solo preview composes")
	check(doc.preview_owner == "shape_layer", "solo uses the shape-layer preview owner")
	check(doc.preview_after.get(b_only, null) != null, "the solo layer's region is visible")
	var alpha_only_index := -1
	for index: int in both:
		var point := Vector2i(index % 512, index / 512)
		var world := (Vector2(point) - Vector2(256, 256)) * 2.0
		if world.y < -10.0:
			alpha_only_index = index
			break
	check(alpha_only_index >= 0 and not doc.preview_after.has(alpha_only_index),
		"a non-solo layer's region is absent from the viewport preview")
	var export_heights := doc.export_heights()
	check(doc.shape_export_error().is_empty(), "solo does not break the export composition")
	check(export_heights.has(alpha_only_index) and export_heights.has(b_only),
		"export still includes every enabled layer while Solo is active")
	check(doc.shape_solo_uid == uid_b, "the solo UID is transient document state")
	check(not doc.bake_shape_layers() and doc.error.contains("Solo"),
		"Bake refuses the one-layer solo preview instead of consuming unseen layers")
	var banner_ui = editor.slope_studio
	banner_ui._refresh_shape_layers()
	check(banner_ui.shape_solo_banner.visible and banner_ui.shape_solo_banner.text.contains("SOLO PREVIEW"),
		"the panel shows the SOLO PREVIEW banner")
	check(banner_ui.shape_exit_solo_button.visible, "the panel offers an Exit Solo action")
	check(banner_ui.bake_layers_button.disabled, "Bake is disabled while Solo is active")
	doc.set_shape_solo(0)
	doc.preview_shape_layers()
	check(doc.preview_after == both, "leaving Solo restores the full composition")
	banner_ui._refresh_shape_layers()
	check(not banner_ui.shape_solo_banner.visible, "the banner hides after Exit Solo")
	doc.clear_preview()

	# --- Logical layer groups: stable UID, parent, membership, cycles ----------
	var group_a := doc.add_shape_group("Terrain Group A")
	var group_b := doc.add_shape_group("Terrain Group B")
	check(group_a > 0 and group_b > group_a, "shape groups get ordered stable UIDs")
	check(doc.set_shape_layer_group(uid_a, group_a), "assign the first layer to group A")
	check(doc.set_shape_layer_group(uid_b, group_b), "assign the second layer to group B")
	check(doc.shape_group_members(group_a).size() == 1 and doc.shape_group_uid_for_layer(uid_a) == group_a,
		"group membership resolves by stable layer UID")
	check(doc.set_shape_layer_group(uid_b, group_a), "reassigning a layer moves it between groups")
	check(doc.shape_group_members(group_b).is_empty() and doc.shape_group_members(group_a).size() == 2,
		"single membership is enforced on reassignment")
	check(doc.set_shape_group_parent(group_b, group_a), "a group can be parented")
	var cycle_undo := doc.undo_stack.size()
	check(not doc.set_shape_group_parent(group_a, group_b), "a parent cycle is rejected")
	check(doc.undo_stack.size() == cycle_undo, "a rejected cycle records no history")
	check(doc.remove_shape_group(group_a), "removing a parent group is allowed")
	check(doc.shape_group_by_uid(group_b).get("parent_uid", -1) == 0,
		"the child group moves up to the removed parent's parent")
	doc.undo()
	check(doc.shape_group_members(group_a).size() == 2, "one Undo restores the removed group and membership")

	# --- Group operations do not alter native export ---------------------------
	var edits_with_groups := doc.export_heights().duplicate()
	var groups_before := doc.shape_groups.duplicate(true)
	doc.set_shape_group_parent(group_b, group_a)
	doc.rename_shape_group(group_b, "Renamed B")
	var edits_after := doc.export_heights()
	var groups_after := doc.shape_groups.duplicate(true)
	check(edits_after == edits_with_groups, "group metadata never changes the composed export heights")
	check(groups_after != groups_before, "the group mutation did change the editor model")

	# --- Persistence: groups saved, Solo not saved -----------------------------
	var real := Document.new()
	check(real.open(plgr), "open the real fixture: " + real.error)
	var height_sample: float = real.package.terrain.heights[real.package.terrain.heights.size() / 2 - 1]
	var layer_uid := real.add_shape_layer(_params(Vector2(-100, -100), Vector2(100, -100), height_sample + 15.0), _batch(), "Persisted")
	var real_group := real.add_shape_group("Persisted Group")
	check(layer_uid > 0 and real_group > 0, "real fixture accepts a layer and a group")
	check(real.set_shape_layer_group(layer_uid, real_group), "the layer joins the group")
	check(real.set_shape_solo(layer_uid), "Solo is active before saving")
	var nonce := str(Time.get_ticks_usec())
	var project := scratch.path_join("solo-groups-%s.bzmag" % nonce)
	var writer := Snapshots.new()
	check(writer.save_project(real, project), "save the shaped project: " + writer.error)
	var reopened := Document.new()
	check(reopened.open(project), "reopen the shaped project: " + reopened.error)
	check(reopened.shape_groups.size() == 1 and String(reopened.shape_groups[0]["name"]) == "Persisted Group",
		"reopen restores the layer group")
	var restored_members: Array = reopened.shape_groups[0]["members"]
	check(restored_members == [layer_uid], "reopen restores the member layer UID")
	check(reopened.shape_solo_uid == 0, "Solo is never persisted")

	var text := FileAccess.get_file_as_string(project)
	var data: Dictionary = JSON.parse_string(text)
	var bad_data: Dictionary = data.duplicate(true)
	var bad_groups: Array = bad_data["shapeGroups"]
	bad_groups.append({"uid": 999, "name": "Loop", "parent_uid": 999, "members": []})
	var bad_path := scratch.path_join("solo-groups-bad-%s.bzmag" % nonce)
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE)
	bad_file.store_string(JSON.stringify(bad_data, "", true, true))
	bad_file.close()
	var bad := Document.new()
	check(not bad.open(bad_path) and bad.error.contains("shape-layer group"),
		"a cyclic saved shape-layer group payload is rejected")

	# --- Native export ignores groups entirely --------------------------------
	var plain := Document.new()
	check(plain.open(plgr), "open a plain fixture")
	var grouped := Document.new()
	check(grouped.open(plgr), "open a grouped fixture")
	grouped.add_shape_group("Native Neutral")
	grouped.add_shape_group("Native Neutral Child")
	check(grouped.set_shape_group_parent(2, 1), "nest the native-neutral groups")
	var plain_dir := scratch.path_join("plain-%s" % nonce)
	var grouped_dir := scratch.path_join("grouped-%s" % nonce)
	check(writer.export_native(plain, plain_dir), "export the plain fixture: " + writer.error)
	check(writer.export_native(grouped, grouped_dir), "export the grouped fixture: " + writer.error)
	for member: String in plain.package.files.keys():
		var a := FileAccess.get_file_as_bytes(plain_dir.path_join(member))
		var b := FileAccess.get_file_as_bytes(grouped_dir.path_join(member))
		check(a == b, "native member '%s' is byte-identical with shape-layer groups" % member)

	print("Solo + shape group suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
