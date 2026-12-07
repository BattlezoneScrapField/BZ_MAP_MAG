extends SceneTree
## C2 witness: native object transforms and path sequences participate in the
## composed merge preview through the same Top View marker/path data used for
## rendering, without mutating the document or its authoring state.

const EditorScene := preload("res://editor.tscn")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const Package := preload("res://formats/map_package.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")

var failures := 0
var editor = null
var doc = null
var scratch := ""
var brave := ""


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _settle(frames: int = 2) -> void:
	for _i in frames:
		await process_frame


func copy_file(from_path: String, to_path: String) -> bool:
	var input := FileAccess.open(from_path, FileAccess.READ)
	if input == null:
		return false
	var output := FileAccess.open(to_path, FileAccess.WRITE)
	if output == null:
		input.close()
		return false
	output.store_buffer(input.get_buffer(input.get_length()))
	output.close()
	input.close()
	return true


func stage_map(tag: String = "native") -> String:
	var folder := scratch.path_join(tag)
	DirAccess.make_dir_recursive_absolute(folder)
	var stem := brave.get_file().get_basename().to_lower()
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_basename() != stem:
			continue
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	return folder.path_join(stem + ".bzn")


func patch_bzn(map_path: String, transforms: Dictionary, path_edits: Dictionary, removals: Array = []) -> bool:
	var package := Package.new()
	if not package.open(map_path):
		return false
	var bytes := package.member_bytes(package.bzn_name)
	var patched := BznObjects.patch_objects(bytes, package.objects, transforms, removals, [], package.object_count_offset, package.object_insert_offset, {}, {})
	if patched.is_empty():
		return false
	bytes = patched["bytes"]
	var paths := BznPaths.new()
	if not paths.read(bytes, package.bzn_version):
		return false
	bytes = paths.patch(bytes, path_edits)
	if bytes.is_empty():
		return false
	var handle := FileAccess.open(map_path, FileAccess.WRITE)
	if handle == null:
		return false
	handle.store_buffer(bytes)
	handle.close()
	return true


func points_equal(left: Variant, right: Variant) -> bool:
	if left == null or right == null:
		return false
	if left.size() != right.size():
		return false
	for index in left.size():
		if not (left[index] is Vector2) or not (right[index] is Vector2):
			return false
		if not (left[index] as Vector2).is_equal_approx(right[index] as Vector2):
			return false
	return true


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	brave = String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg := scratch.path_join("native.cfg")
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)
	root.size = Vector2i(1280, 720)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	var map_path := stage_map()
	check(editor.open_map(map_path), "setup: the native fixture opens")
	await _settle(3)
	doc = editor.document
	var pid0 := int(doc.package.objects[0]["flag8"])
	var base_transform: Transform3D = doc.package.objects[0]["transform"]
	var local_transform := Transform3D(base_transform.basis, base_transform.origin + Vector3(2.0, 0.0, 0.0))
	var external_transform := Transform3D(base_transform.basis, base_transform.origin + Vector3(6.0, 0.0, 0.0))
	doc.set_object_edit(0, local_transform)
	var path0: Dictionary = doc.package.path_codec.paths[0]
	var path_id := int(path0["id"])
	var local_points: Array = (path0["points"] as Array).duplicate()
	local_points[0] = (local_points[0] as Vector2) + Vector2(4.0, 0.0)
	doc.path_edits[0] = {"id": path_id, "name": String(path0["name"]), "points": local_points, "type": int(path0["type"])}
	var external_points: Array = (path0["points"] as Array).duplicate()
	external_points[0] = (external_points[0] as Vector2) + Vector2(8.0, 0.0)
	check(patch_bzn(map_path, {0: external_transform}, {0: {"id": path_id, "name": String(path0["name"]), "points": external_points, "type": int(path0["type"])}}), "setup: the external BZN changes one object and one path")
	var revision_before := int(doc.edit_revision)
	editor.open_merge_dialog()
	await _settle(3)
	var dialog = editor.merge_dialog
	check(dialog != null and bool(dialog.plan.get("ok", false)), "preview: the native merge plan is available")
	var object_key := "o%d:position" % pid0
	var path_key := "p%d:points" % path_id
	check(Array(dialog.plan.get("objectConflicts", [])).has(object_key), "preview: the object position conflict exists")
	check(Array(dialog.plan.get("pathConflicts", [])).has(path_key), "preview: the path conflict exists")
	var top = editor.top
	var marker_index: int = int(doc.view_for_base(0))
	check(marker_index >= 0, "preview: the object marker index is known")

	var external_preview := SemanticMerge.compose_visual(dialog.plan, {object_key: "external", path_key: "external"})
	top.apply_merge_preview(external_preview)
	top._markers_valid = false
	top._resolve_markers()
	check(top._marker_world[marker_index].distance_to(external_transform.origin) < 0.001, "object preview: the external marker position is used")
	check(points_equal(Array((external_preview["paths"] as Dictionary)[path_id]), external_points), "path preview: the external path sequence is used")
	editor.scene_view.apply_merge_preview(external_preview)
	var preview_path_mesh = editor.scene_view.merge_path_mesh.mesh
	check(preview_path_mesh != null, "3D path preview: the composed path mesh exists")
	var expected_point: Vector3 = editor.scene_view.path_point_world(external_points[0])
	var found_point := false
	if preview_path_mesh != null:
		for surface in (preview_path_mesh as ImmediateMesh).get_surface_count():
			var arrays: Array = (preview_path_mesh as ImmediateMesh).surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				if Vector2(vertex.x, vertex.z).distance_to(Vector2(expected_point.x, expected_point.z)) < 0.05:
					found_point = true
	check(found_point, "3D path preview: the external path point is rendered")

	var local_preview := SemanticMerge.compose_visual(dialog.plan, {object_key: "local", path_key: "local"})
	top.apply_merge_preview(local_preview)
	top._markers_valid = false
	top._resolve_markers()
	check(top._marker_world[marker_index].distance_to(local_transform.origin) < 0.001, "object preview: the local marker position is used")
	check(points_equal(Array((local_preview["paths"] as Dictionary)[path_id]), local_points), "path preview: the local path sequence is used")

	# 3D native model instances follow the same decisions.
	var models = editor.scene_view.object_models
	var fake = MeshInstance3D.new()
	fake.set_meta("native_scale", 1.0)
	models.add_child(fake)
	models.instances[marker_index] = fake
	models.show()
	editor.scene_view.apply_merge_preview(external_preview)
	check(fake.transform.origin.distance_to(external_transform.origin) < 0.001, "3D object preview: the external instance transform is used")
	editor.scene_view.apply_merge_preview(local_preview)
	check(fake.transform.origin.distance_to(local_transform.origin) < 0.001, "3D object preview: the local instance transform is used")
	editor.scene_view.apply_merge_preview({})
	check(fake.transform.origin.distance_to(local_transform.origin) < 0.001, "3D object preview: clearing restores the committed instance")

	top.apply_merge_preview({})
	editor.scene_view.apply_merge_preview({})
	check(editor.scene_view.merge_path_mesh.mesh == null, "3D path preview: clearing removes the paths")
	top._markers_valid = false
	top._resolve_markers()
	check(top._marker_world[marker_index].distance_to(local_transform.origin) < 0.001, "preview: clearing restores the committed marker")
	check(points_equal(doc.path_at(0).get("points", []), local_points), "preview: the committed path is unchanged")
	check(int(doc.edit_revision) == revision_before, "preview: no edit revision was created")
	check((doc.package.objects[0]["transform"] as Transform3D).origin.distance_to(base_transform.origin) < 0.001, "preview: the native object record is unchanged")
	# A committed object the external side deletes: the external decision must
	# mark the committed marker hidden, the local decision must keep it.
	check(patch_bzn(map_path, {}, {}, [0]), "delete setup: the external BZN removes the object")
	dialog.refresh()
	await _settle(3)
	var delete_key := "o%d:delete" % pid0
	check(Array(dialog.plan.get("objectConflicts", [])).has(delete_key), "delete preview: the deletion conflict exists")
	var deleted_preview := SemanticMerge.compose_visual(dialog.plan, {delete_key: "external"})
	top.apply_merge_preview(deleted_preview)
	top._markers_valid = false
	top._resolve_markers()
	check(Array(deleted_preview["deleted"]).has(pid0), "delete preview: the external deletion is recorded")
	check(not top._marker_world[marker_index].is_finite(), "delete preview: the committed marker is hidden")
	var kept_preview := SemanticMerge.compose_visual(dialog.plan, {delete_key: "local"})
	top.apply_merge_preview(kept_preview)
	top._markers_valid = false
	top._resolve_markers()
	check(top._marker_world[marker_index].distance_to(local_transform.origin) < 0.001, "delete preview: the local side keeps the marker")
	editor.scene_view.apply_merge_preview(deleted_preview)
	check(not fake.visible, "3D delete preview: the external deletion hides the instance")
	editor.scene_view.apply_merge_preview(kept_preview)
	check(fake.visible and fake.transform.origin.distance_to(local_transform.origin) < 0.001, "3D delete preview: the local side keeps the instance")
	editor.scene_view.apply_merge_preview({})
	top.apply_merge_preview({})
	dialog.canceled.emit()
	await _settle(1)

	# A locally removed object the external side changes: keeping the external
	# record is previewed as a marker even though the committed view has no slot.
	var map2 := stage_map("native-removed")
	check(editor.open_map(map2), "delete setup: the second native fixture opens")
	await _settle(3)
	var doc2 = editor.document
	var pid2 := int(doc2.package.objects[0]["flag8"])
	var base2: Transform3D = doc2.package.objects[0]["transform"]
	var external2 := Transform3D(base2.basis, base2.origin + Vector3(9.0, 0.0, 0.0))
	check(patch_bzn(map2, {0: external2}, {}), "delete setup: the external BZN moves the locally removed object")
	doc2.remove_base_object(0, true)
	editor.open_merge_dialog()
	await _settle(3)
	var dialog2 = editor.merge_dialog
	var delete_key2 := "o%d:delete" % pid2
	check(Array(dialog2.plan.get("objectConflicts", [])).has(delete_key2), "delete preview: the local-removal conflict exists")
	var external_kept := SemanticMerge.compose_visual(dialog2.plan, {delete_key2: "external"})
	check((external_kept["objects"] as Dictionary).has(pid2), "delete preview: the external record is kept")
	check(((external_kept["objects"] as Dictionary)[pid2] as Transform3D).origin.distance_to(external2.origin) < 0.001, "delete preview: the kept marker uses the external transform")
	var local_gone := SemanticMerge.compose_visual(dialog2.plan, {delete_key2: "local"})
	check(not (local_gone["objects"] as Dictionary).has(pid2) and Array(local_gone["deleted"]).has(pid2), "delete preview: the local deletion is recorded")
	editor.merge_dialog.canceled.emit()
	await _settle(1)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
