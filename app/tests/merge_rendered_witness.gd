extends SceneTree
## C3 rendered witness: the composed merge preview is actually drawn in a
## viewport. The native marker and path pixels are read back from a rendered
## SubViewport after external/local and mixed (partial) decisions.

const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const Package := preload("res://formats/map_package.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const TopView := preload("res://render/top_view.gd")

var failures := 0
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


func _settle(frames: int = 3) -> void:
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
	var folder := scratch.path_join("rendered")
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


func green_at(image: Image, center: Vector2, radius: int = 4) -> bool:
	var cx := int(round(center.x))
	var cy := int(round(center.y))
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var x := cx + dx
			var y := cy + dy
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			var colour := image.get_pixel(x, y)
			if colour.g > 0.6 and colour.r < 0.5 and colour.b < 0.5:
				return true
	return false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	brave = String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var map_path := stage_map()
	var document := Document.new()
	check(document.open(map_path), "setup: the rendered fixture opens")
	if document.package == null:
		quit(1)
		return
	var pid0 := int(document.package.objects[0]["flag8"])
	var base_transform: Transform3D = document.package.objects[0]["transform"]
	var local_transform := Transform3D(base_transform.basis, base_transform.origin + Vector3(2.0, 0.0, 0.0))
	var external_transform := Transform3D(base_transform.basis, base_transform.origin + Vector3(6.0, 0.0, 0.0))
	document.set_object_edit(0, local_transform)
	var path0: Dictionary = document.package.path_codec.paths[0]
	var path_id := int(path0["id"])
	var local_points: Array = (path0["points"] as Array).duplicate()
	local_points[0] = (local_points[0] as Vector2) + Vector2(4.0, 0.0)
	document.path_edits[0] = {"id": path_id, "name": String(path0["name"]), "points": local_points, "type": int(path0["type"])}
	var external_points: Array = (path0["points"] as Array).duplicate()
	external_points[0] = (external_points[0] as Vector2) + Vector2(8.0, 0.0)
	check(patch_bzn(map_path, {0: external_transform}, {0: {"id": path_id, "name": String(path0["name"]), "points": external_points, "type": int(path0["type"])}}), "setup: the external BZN changes one object and one path")
	var plan := SemanticMerge.preview(document)
	check(bool(plan.get("ok", false)), "preview: the native plan is available")
	var object_key := "o%d:position" % pid0
	var path_key := "p%d:points" % path_id
	check(Array(plan.get("objectConflicts", [])).has(object_key) and Array(plan.get("pathConflicts", [])).has(path_key), "preview: both native conflicts exist")

	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 480)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var top := TopView.new()
	top.size = Vector2(640, 480)
	top.palette = {
		"background": Color(0.06, 0.06, 0.08),
		"surface": Color(0.22, 0.22, 0.25),
		"textPrimary": Color(0.92, 0.86, 0.62),
		"borderHighlight": Color(1.0, 0.88, 0.42),
		"accentTeal": Color(0.10, 1.0, 0.10),
		"accentTealDeep": Color(0.05, 0.55, 0.55),
		"accentViolet": Color(0.62, 0.32, 0.86),
		"success": Color(0.25, 0.85, 0.35),
		"bevelLight": Color(0.55, 0.55, 0.60),
		"compareBack": Color(0.02, 0.02, 0.03),
	}
	viewport.add_child(top)
	top.bind(document)
	top.apply_merge_preview(SemanticMerge.compose_visual(plan, {object_key: "external", path_key: "external"}))
	top.queue_redraw()
	await _settle(4)
	var image: Image = viewport.get_texture().get_image()
	check(image != null and image.get_width() > 0, "render: the viewport produced an image")
	var external_marker := top.path_point_pixel(Vector2(external_transform.origin.x, external_transform.origin.z))
	var external_path := top.path_point_pixel(external_points[0])
	check(green_at(image, external_marker), "render: the external object marker pixel is drawn")
	check(green_at(image, external_path), "render: the external path point pixel is drawn")

	# Partial resolution: the object stays external, the path goes local.
	top.apply_merge_preview(SemanticMerge.compose_visual(plan, {object_key: "external", path_key: "local"}))
	top.queue_redraw()
	await _settle(4)
	image = viewport.get_texture().get_image()
	check(green_at(image, external_marker), "render: the mixed decision keeps the external object marker")
	check(green_at(image, top.path_point_pixel(local_points[0])), "render: the mixed decision uses the local path point")

	top.apply_merge_preview(SemanticMerge.compose_visual(plan, {object_key: "local", path_key: "local"}))
	top.queue_redraw()
	await _settle(4)
	image = viewport.get_texture().get_image()
	check(green_at(image, top.path_point_pixel(Vector2(local_transform.origin.x, local_transform.origin.z))), "render: the local object marker pixel is drawn")
	top.apply_merge_preview({})
	check(int(document.edit_revision) >= 0 and (document.package.objects[0]["transform"] as Transform3D).origin.distance_to(base_transform.origin) < 0.001, "render: the document is unchanged")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
