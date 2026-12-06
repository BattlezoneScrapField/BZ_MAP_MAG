extends SceneTree
## T-120 witness: merged object/path state survives Autosave and independent
## Recovery after the live source folder is gone.
##
## The merge adopts an external BZN; a recovery snapshot is then published and
## the source folder removed. The recovered document must reproduce the adopted
## native tables, the local object/path decisions and reference identities, and
## export/reimport without the original folder.

const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func copy_file(from_path: String, to_path: String) -> void:
	var input := FileAccess.open(from_path, FileAccess.READ)
	var output := FileAccess.open(to_path, FileAccess.WRITE)
	output.store_buffer(input.get_buffer(input.get_length()))
	output.close()
	input.close()


func remove_folder(path: String) -> void:
	for name in DirAccess.get_directories_at(path):
		remove_folder(path.path_join(name))
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func patch_external(map_path: String, transforms: Dictionary) -> bool:
	var package := Package.new()
	if not package.open(map_path):
		return false
	var bytes: PackedByteArray = package.member_bytes(package.bzn_name)
	var patched := BznObjects.patch_objects(bytes, package.objects, transforms, [], [], package.object_count_offset, package.object_insert_offset, {}, {})
	if patched.is_empty():
		return false
	var output := FileAccess.open(map_path, FileAccess.WRITE)
	output.store_buffer(patched["bytes"])
	output.close()
	return true


func shift_transform(value: Transform3D, offset: Vector3) -> Transform3D:
	return Transform3D(value.basis, value.origin + offset)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass the Brave BZN fixture and an existing scratch directory.")
		quit(2)
		return
	var brave := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	run_case(brave, scratch)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func run_case(brave: String, scratch: String) -> void:
	var folder := scratch.path_join("live")
	DirAccess.make_dir_recursive_absolute(folder)
	var source_dir := brave.get_base_dir()
	var stem := brave.get_file().get_basename().to_lower()
	for name: String in DirAccess.get_files_at(source_dir):
		if name.get_basename().to_lower() != stem:
			continue
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	var map_path := folder.path_join(brave.get_file())
	var document := Document.new()
	check(document.open(map_path), "the merge-recovery fixture opens: " + document.error)
	if document.package == null:
		return
	var package: Object = document.package
	var baseline_count: int = package.objects.size()
	var pid0 := int(package.objects[0]["flag8"])
	var pid1 := int(package.objects[1]["flag8"])
	var base0: Transform3D = package.objects[0]["transform"]
	var base1: Transform3D = package.objects[1]["transform"]
	document.set_object_edit(0, shift_transform(base0, Vector3(2.0, 0.0, 0.0)))
	check(patch_external(map_path, {1: shift_transform(base1, Vector3(3.0, 0.0, 0.0))}), "the external package moves a different object")
	var path0: Dictionary = package.path_codec.paths[0]
	var local_points: Array = (path0["points"] as Array).duplicate()
	local_points[0] = (local_points[0] as Vector2) + Vector2(8.0, 0.0)
	document.path_edits[0] = {"id": int(path0["id"]), "name": String(path0["name"]), "points": local_points, "type": int(path0["type"])}
	var plan := SemanticMerge.preview(document)
	check(bool(plan.get("ok", false)), "the merge preview succeeds: " + String(plan.get("error", "")))
	var committed := SemanticMerge.commit(document, plan)
	check(bool(committed.get("ok", false)), "the merge commits: " + String(committed.get("error", "")))
	if not bool(committed.get("ok", false)):
		return
	var writer := Snapshots.new()
	var target := scratch.path_join("recovery-merged.bzmag")
	check(writer.save_recovery_snapshot(document, target, package.files.duplicate()), "the merged state publishes a recovery snapshot: " + writer.error)
	# Remove every live original. The recovery artifact embeds the adopted baseline.
	remove_folder(folder)
	check(not DirAccess.dir_exists_absolute(folder), "the live source folder is removed")
	var recovered := Document.new()
	check(recovered.open(target), "the recovery artifact opens without the live sources: " + recovered.error)
	if recovered.package == null:
		return
	check(String(recovered.recovery_classification).begins_with("COMPLETE"), "the recovery is a complete edit-state recovery: " + recovered.recovery_classification)
	check(recovered.package.objects.size() == baseline_count, "the recovered object table keeps the adopted count")
	var found0 := {}
	var found1 := {}
	for entry in recovered.package.objects:
		if int(entry["flag8"]) == pid0:
			found0 = entry
		if int(entry["flag8"]) == pid1:
			found1 = entry
	var recovered_view0: int = int(recovered.view_for_base(0))
	check(recovered_view0 >= 0 and recovered.object_transform(recovered_view0).origin.distance_to(base0.origin + Vector3(2.0, 0.0, 0.0)) < 0.001, "the recovered local object decision is exact")
	check(not found1.is_empty() and (found1["transform"] as Transform3D).origin.distance_to(base1.origin + Vector3(3.0, 0.0, 0.0)) < 0.001, "the recovered adopted external object is exact")
	var recovered_path := recovered.path_at(0)
	var recovered_points: Array = recovered_path.get("points", [])
	check(recovered_points.size() == local_points.size() and recovered_points[0] == local_points[0], "the recovered path keeps the local sequence and identity")
	var export_dir := scratch.path_join("restored")
	check(writer.export_native(recovered, export_dir), "the recovered state exports natively: " + writer.error)
	var reimport := Document.new()
	check(reimport.open(export_dir.path_join(brave.get_file())), "the recovered native export reimports: " + reimport.error)
	if reimport.package != null:
		var export_ids := {}
		for entry in reimport.package.objects:
			export_ids[int(entry["flag8"])] = entry
		check(export_ids.has(pid0) and (export_ids[pid0]["transform"] as Transform3D).origin.distance_to(base0.origin + Vector3(2.0, 0.0, 0.0)) < 0.001, "the reimport keeps the local object identity and transform")
		check(export_ids.has(pid1) and (export_ids[pid1]["transform"] as Transform3D).origin.distance_to(base1.origin + Vector3(3.0, 0.0, 0.0)) < 0.001, "the reimport keeps the adopted external object identity and transform")
		var export_paths := BznPaths.new()
		check(export_paths.read(reimport.package.member_bytes(reimport.package.bzn_name), reimport.package.bzn_version), "the reimport path table decodes")
		if export_paths.paths.size() > 0:
			check(export_paths.paths[0]["points"][0] == local_points[0], "the reimport keeps the path point identity")
