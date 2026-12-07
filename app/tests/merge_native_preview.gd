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


func stage_map() -> String:
	var folder := scratch.path_join("native")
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


func patch_bzn(map_path: String, transforms: Dictionary, path_edits: Dictionary) -> bool:
	var package := Package.new()
	if not package.open(map_path):
		return false
	var bytes := package.member_bytes(package.bzn_name)
	var patched := BznObjects.patch_objects(bytes, package.objects, transforms, [], [], package.object_count_offset, package.object_insert_offset, {}, {})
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
	var marker_index := -1
	for index in doc.package.objects.size():
		if int(doc.package.objects[index]["flag8"]) == pid0:
			marker_index = index
			break
	check(marker_index >= 0, "preview: the object marker index is known")

	var external_preview := SemanticMerge.compose_visual(dialog.plan, {object_key: "external", path_key: "external"})
	top.apply_merge_preview(external_preview)
	top._markers_valid = false
	top._resolve_markers()
	check(top._marker_world[marker_index].distance_to(external_transform.origin) < 0.001, "object preview: the external marker position is used")
	check(points_equal(Array((external_preview["paths"] as Dictionary)[path_id]), external_points), "path preview: the external path sequence is used")

	var local_preview := SemanticMerge.compose_visual(dialog.plan, {object_key: "local", path_key: "local"})
	top.apply_merge_preview(local_preview)
	top._markers_valid = false
	top._resolve_markers()
	check(top._marker_world[marker_index].distance_to(local_transform.origin) < 0.001, "object preview: the local marker position is used")
	check(points_equal(Array((local_preview["paths"] as Dictionary)[path_id]), local_points), "path preview: the local path sequence is used")

	top.apply_merge_preview({})
	top._markers_valid = false
	top._resolve_markers()
	check(top._marker_world[marker_index].distance_to(local_transform.origin) < 0.001, "preview: clearing restores the committed marker")
	check(points_equal(doc.path_at(0).get("points", []), local_points), "preview: the committed path is unchanged")
	check(int(doc.edit_revision) == revision_before, "preview: no edit revision was created")
	check((doc.package.objects[0]["transform"] as Transform3D).origin.distance_to(base_transform.origin) < 0.001, "preview: the native object record is unchanged")
	dialog.canceled.emit()
	await _settle(1)
	check(top.merge_preview.is_empty(), "preview: closing the merge clears the native preview")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
