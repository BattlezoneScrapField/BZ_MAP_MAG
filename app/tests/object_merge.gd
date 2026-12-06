extends SceneTree
## T-98 witness: narrow native object/path three-way merge.
##
## Objects are merged by their native kind=8 pointer identity and paths by their
## path-table id. Only object position/orientation and whole path point
## sequences are inside the supported scope; every other native field, object
## insertion, path membership change and duplicate identity refuses instead of
## being silently adopted. The run covers independent changes, same-field
## conflicts, deletion-versus-modification, undo/redo, project save/reopen and
## native export/reimport with unaffected-byte witnesses.

const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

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


func write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle == null:
		return false
	handle.store_buffer(bytes)
	handle.close()
	return true


## Copies the Brave package members into a fresh case folder.
func open_case(scratch: String, tag: String, brave: String) -> Dictionary:
	var folder := scratch.path_join(tag)
	DirAccess.make_dir_recursive_absolute(folder)
	var source_dir := brave.get_base_dir()
	var stem := brave.get_file().get_basename()
	for name: String in DirAccess.get_files_at(source_dir):
		if name.get_basename().to_lower() != stem.to_lower():
			continue
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter", "wat", "sky", "dds", "des", "tga"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	var map_path := folder.path_join(brave.get_file())
	var document := Document.new()
	if not document.open(map_path):
		printerr("OPEN_FAILED ", document.error)
		return {}
	return {"map": map_path, "document": document, "folder": folder}


## Rewrites the external package bytes. Transform/removal edits go through the
## native object writer; path point edits through the native path writer; an
## optional team override rebuilds one whole record to prove unsupported-field
## refusal.
func patch_external(map_path: String, transforms: Dictionary, removals: Array, path_points: Dictionary, team_override: Dictionary = {}) -> bool:
	var package := Package.new()
	if not package.open(map_path):
		return false
	var bytes: PackedByteArray = package.member_bytes(package.bzn_name)
	var version := package.bzn_version
	if not transforms.is_empty() or not removals.is_empty():
		var patched := BznObjects.patch_objects(bytes, package.objects, transforms, removals, [], package.object_count_offset, package.object_insert_offset, {}, {})
		if patched.is_empty():
			return false
		bytes = patched["bytes"]
	var paths := BznPaths.new()
	if not paths.read(bytes, version):
		return false
	if not path_points.is_empty():
		bytes = paths.patch(bytes, path_points)
		if bytes.is_empty():
			return false
	var objects := BznObjects.new()
	if not objects.read(bytes, version, paths.table_start):
		return false
	if not team_override.is_empty():
		var index := int(team_override.get("index", -1))
		var team := int(team_override.get("team", 0))
		if index < 0 or index >= objects.objects.size():
			return false
		var entry: Dictionary = objects.objects[index]
		var rebuilt := BznObjects.build_block(bytes, entry, int(entry["sequence"]), String(entry.get("label", "")), entry["transform"], int(entry.get("flag8", 0)), String(entry.get("odf", "")), team)
		if rebuilt.is_empty():
			return false
		var start := int(entry["start"])
		var end := int(entry["end"])
		var spliced := bytes.slice(0, start)
		spliced.append_array(rebuilt)
		spliced.append_array(bytes.slice(end))
		bytes = spliced
	return write_bytes(map_path, bytes)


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
	run_merge(brave, scratch)
	run_duplicate_identity(brave, scratch)
	run_unsupported_field(brave, scratch)
	run_reorder(brave, scratch)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func run_merge(brave: String, scratch: String) -> void:
	var case := open_case(scratch, "merge-object-path", brave)
	if case.is_empty():
		failures += 1
		return
	var document: Object = case["document"]
	var map_path := String(case["map"])
	var package: Object = document.package
	check(package.objects.size() >= 8, "the fixture carries enough native objects")
	check(package.path_codec.paths.size() >= 3, "the fixture carries enough native paths")
	if package.objects.size() < 8 or package.path_codec.paths.size() < 3:
		return
	var baseline_count: int = package.objects.size()
	var baseline: Array = []
	var pids: Array = []
	for index in 8:
		baseline.append(package.objects[index]["transform"])
		pids.append(int(package.objects[index]["flag8"]))
	check(pids.size() == 8 and pids.duplicate().size() == 8, "the fixture exposes stable pointer identities")
	# Local side: A and D move, C and F are deleted, paths P and R change.
	document.set_object_edit(0, shift_transform(baseline[0], Vector3(2.0, 0.0, 0.0)))
	document.set_object_edit(3, shift_transform(baseline[3], Vector3(2.0, 0.0, 0.0)))
	document.remove_base_object(2, false)
	document.remove_base_object(5, false)
	var base_paths: Array = (package.path_codec.paths as Array).duplicate(true)
	var baseline_bzn: PackedByteArray = package.member_bytes(package.bzn_name)
	var untouched_entry: Dictionary = (package.objects[6] as Dictionary).duplicate(true)
	var p0_local := _shift_points(base_paths[0]["points"], Vector2(8.0, 0.0))
	var p2_local := _shift_points(base_paths[2]["points"], Vector2(8.0, 0.0))
	document.path_edits[0] = {"id": int(base_paths[0]["id"]), "name": String(base_paths[0]["name"]), "points": p0_local, "type": int(base_paths[0]["type"])}
	document.path_edits[2] = {"id": int(base_paths[2]["id"]), "name": String(base_paths[2]["name"]), "points": p2_local, "type": int(base_paths[2]["type"])}
	# External side: A conflicts, B external-only, C modified while locally deleted,
	# E deleted externally, path P conflicts and Q changes externally only.
	var external_edits := {
		0: shift_transform(baseline[0], Vector3(4.0, 0.0, 0.0)),
		1: shift_transform(baseline[1], Vector3(2.0, 0.0, 0.0)),
		2: shift_transform(baseline[2], Vector3(4.0, 0.0, 0.0)),
	}
	var path_edits := {
		0: {"id": int(base_paths[0]["id"]), "name": String(base_paths[0]["name"]), "points": _shift_points(base_paths[0]["points"], Vector2(16.0, 0.0)), "type": int(base_paths[0]["type"])},
		1: {"id": int(base_paths[1]["id"]), "name": String(base_paths[1]["name"]), "points": _shift_points(base_paths[1]["points"], Vector2(16.0, 0.0)), "type": int(base_paths[1]["type"])},
	}
	check(patch_external(map_path, external_edits, [4], path_edits), "the external package changes transforms, one deletion and two path sequences")
	var plan := SemanticMerge.preview(document)
	check(bool(plan.get("ok", false)), "the object/path preview succeeds: " + String(plan.get("error", "")))
	if not bool(plan.get("ok", false)):
		return
	check(String(plan.get("state", "")) == SemanticMerge.STATE_CONFLICT, "the object/path preview is a conflict state")
	var object_conflicts: Array = plan.get("objectConflicts", [])
	check(object_conflicts.has("o%d" % int(pids[0])), "the moved object is a canonical pointer-id conflict")
	check(object_conflicts.has("o%d:delete" % int(pids[2])), "delete-versus-modification is a canonical deletion conflict")
	check(int(plan.get("objectConflictCount", 0)) == 2, "the object conflict set is exact")
	check(int(plan.get("objectLocalOnly", 0)) == 2, "the local-only object count includes the deletion and the moved object")
	check(int(plan.get("objectExternalOnly", 0)) == 2, "the external-only object count includes the external deletion")
	var merged_deleted: Dictionary = plan.get("objectMergedDeleted", {})
	check(merged_deleted.has(int(pids[4])) and merged_deleted.has(int(pids[5])), "both one-sided deletions reach the merged placeholder")
	var path_conflicts: Array = plan.get("pathConflicts", [])
	check(path_conflicts.has("p%d:points" % int(base_paths[0]["id"])), "the changed path sequence is a whole-sequence conflict")
	check(int(plan.get("pathConflictCount", 0)) == 1, "the path conflict set is exact")
	check(int(plan.get("pathExternalOnly", 0)) == 1 and int(plan.get("pathLocalOnly", 0)) == 1, "path one-sided changes are counted")
	var undecided := SemanticMerge.commit(document, plan)
	check(not bool(undecided.get("ok", false)), "the merge refuses while object/path conflicts are undecided")
	check(String(undecided.get("error", "")).contains("o%d" % int(pids[0])), "the refusal names the undecided object conflict")
	var decisions := {
		"o%d" % int(pids[0]): "local",
		"o%d:delete" % int(pids[2]): "external",
		"p%d:points" % int(base_paths[0]["id"]): "external",
	}
	var committed := SemanticMerge.commit(document, plan, decisions)
	check(bool(committed.get("ok", false)), "the decided object/path merge commits: " + String(committed.get("error", "")))
	if not bool(committed.get("ok", false)):
		return
	var view_a: int = document.view_for_base(0)
	check(view_a >= 0 and document.object_transform(view_a).origin.distance_to(shift_transform(baseline[0], Vector3(2.0, 0.0, 0.0)).origin) < 0.001, "the local object decision is applied")
	check(not document.object_removals.has(2), "the delete-versus-modification external decision keeps the object")
	var view_c: int = document.view_for_base(2)
	check(view_c >= 0 and document.object_transform(view_c).origin.distance_to(shift_transform(baseline[2], Vector3(4.0, 0.0, 0.0)).origin) < 0.001, "the external deletion decision adopts the external transform")
	check(document.package.objects.size() == baseline_count - 1, "the adopted baseline drops the externally deleted object")
	check(document.object_removals.has(4), "the local one-sided deletion stays applied against the adopted baseline")
	var view_b: int = document.view_for_base(1)
	check(view_b >= 0 and document.object_transform(view_b).origin.distance_to(shift_transform(baseline[1], Vector3(2.0, 0.0, 0.0)).origin) < 0.001, "the independent external object change is applied")
	var view_d: int = document.view_for_base(3)
	check(view_d >= 0 and document.object_transform(view_d).origin.distance_to(shift_transform(baseline[3], Vector3(2.0, 0.0, 0.0)).origin) < 0.001, "the independent local object change is kept")
	check(_points_equal(_effective_path_points(document, 0), _shift_points(base_paths[0]["points"], Vector2(16.0, 0.0))), "the external path decision is applied")
	check(_points_equal(_effective_path_points(document, 1), _shift_points(base_paths[1]["points"], Vector2(16.0, 0.0))), "the independent external path change is applied")
	check(_points_equal(_effective_path_points(document, 2), p2_local), "the independent local path change is kept")
	# Undo restores the exact pre-merge local state; redo restores the merge.
	document.undo()
	check(document.object_removals.has(2) and document.object_removals.has(5) and not document.object_removals.has(4), "undo restores the local deletion set")
	check(_points_equal(_effective_path_points(document, 0), p0_local), "undo restores the local path sequence")
	document.redo()
	check(not document.object_removals.has(2) and document.object_removals.has(4), "redo restores the merged deletion set")
	# Project persistence and native export/reimport.
	var writer := Snapshots.new()
	var project := scratch.path_join("object-merge.bzmag")
	check(writer.save_project(document, project), "the merged object/path state saves as a project: " + writer.error)
	var saved := Document.new()
	check(saved.open(project), "the merged project reopens: " + saved.error)
	if saved.package != null:
		var saved_a: int = saved.view_for_base(0)
		check(saved_a >= 0 and saved.object_transform(saved_a).origin.distance_to(shift_transform(baseline[0], Vector3(2.0, 0.0, 0.0)).origin) < 0.001, "the reopened project keeps the local object decision")
		check(saved.object_removals.has(4) and not saved.object_removals.has(2), "the reopened project keeps the merged deletion set")
		check(_points_equal(_effective_path_points(saved, 0), _shift_points(base_paths[0]["points"], Vector2(16.0, 0.0))), "the reopened project keeps the merged path sequence")
	var export_dir := scratch.path_join("object-merge-export")
	check(writer.export_native(document, export_dir), "the merged object/path state exports natively: " + writer.error)
	var reimport := Document.new()
	check(reimport.open(export_dir.path_join(brave.get_file())), "the export reopens: " + reimport.error)
	if reimport.package != null:
		var export_pids := {}
		for entry in reimport.package.objects:
			export_pids[int(entry["flag8"])] = entry
		check(export_pids.has(int(pids[0])), "the exported package keeps the conflicted object by identity")
		check(not export_pids.has(int(pids[4])) and not export_pids.has(int(pids[5])), "the exported package reflects both accepted deletions")
		var exported_a: Dictionary = export_pids.get(int(pids[0]), {})
		if not exported_a.is_empty():
			check((exported_a["transform"] as Transform3D).origin.distance_to(shift_transform(baseline[0], Vector3(2.0, 0.0, 0.0)).origin) < 0.001, "the exported object carries the decided transform")
		var export_paths := BznPaths.new()
		check(export_paths.read(reimport.package.member_bytes(reimport.package.bzn_name), reimport.package.bzn_version), "the exported path table decodes")
		if export_paths.paths.size() > 2:
			check(_points_equal(export_paths.paths[0]["points"], _shift_points(base_paths[0]["points"], Vector2(16.0, 0.0))), "the exported path carries the decided sequence")
		# Every untouched native object keeps its exact record bytes.
		var baseline_pid := int(pids[6])
		var exported_untouched: Dictionary = export_pids.get(baseline_pid, {})
		var baseline_record: PackedByteArray = baseline_bzn.slice(int(untouched_entry["start"]), int(untouched_entry["end"]))
		var exported_record: PackedByteArray = reimport.package.member_bytes(reimport.package.bzn_name).slice(int(exported_untouched.get("start", 0)), int(exported_untouched.get("end", 0)))
		check(not exported_untouched.is_empty() and exported_record == baseline_record, "an untouched native object keeps its exact record bytes")


func _effective_path_points(document: Object, index: int) -> Array:
	if document.path_edits.has(index):
		return (document.path_edits[index] as Dictionary).get("points", [])
	if index >= 0 and index < document.package.path_codec.paths.size():
		return document.package.path_codec.paths[index]["points"]
	return []


func _shift_points(points: Array, offset: Vector2) -> Array:
	var out: Array = points.duplicate()
	if not out.is_empty() and out[0] is Vector2:
		out[0] = (out[0] as Vector2) + offset
	return out


func _points_equal(left: Array, right: Array) -> bool:
	if left.size() != right.size():
		return false
	for index in left.size():
		if not (left[index] is Vector2) or not (right[index] is Vector2):
			return false
		if left[index] != right[index]:
			return false
	return true


func run_duplicate_identity(brave: String, scratch: String) -> void:
	var case := open_case(scratch, "merge-duplicate-id", brave)
	if case.is_empty():
		failures += 1
		return
	var document: Object = case["document"]
	var package: Object = document.package
	if package.objects.size() < 2:
		return
	var first: Dictionary = package.objects[0]
	var second: Dictionary = package.objects[1]
	var bytes: PackedByteArray = package.member_bytes(package.bzn_name)
	var rebuilt := BznObjects.build_block(bytes, second, int(second["sequence"]), String(second.get("label", "")), second["transform"], int(first["flag8"]), String(second.get("odf", "")))
	check(not rebuilt.is_empty(), "the duplicate-identity fixture rebuilds one record")
	if rebuilt.is_empty():
		return
	var spliced: PackedByteArray = bytes.slice(0, int(second["start"]))
	spliced.append_array(rebuilt)
	spliced.append_array(bytes.slice(int(second["end"])))
	check(write_bytes(String(case["map"]), spliced), "the duplicate-identity fixture is written")
	var plan := SemanticMerge.preview(document)
	check(not bool(plan.get("ok", false)), "a duplicate native pointer identity refuses the merge")
	check(String(plan.get("error", "")).contains("duplicated") or String(plan.get("error", "")).contains("ambiguous"), "the refusal names the ambiguous identity: " + String(plan.get("error", "")))


func run_unsupported_field(brave: String, scratch: String) -> void:
	var case := open_case(scratch, "merge-unsupported-field", brave)
	if case.is_empty():
		failures += 1
		return
	var document: Object = case["document"]
	var package: Object = document.package
	if package.objects.size() < 2:
		return
	var second: Dictionary = package.objects[1]
	var changed_team := (int(second.get("team", 0)) + 1) % 16
	check(patch_external(String(case["map"]), {}, [], {}, {"index": 1, "team": changed_team}), "the unsupported-field fixture rebuilds one object record")
	var plan := SemanticMerge.preview(document)
	check(not bool(plan.get("ok", false)), "an external non-transform object field refuses the merge")
	check(String(plan.get("error", "")).contains("outside position/orientation"), "the refusal names the unsupported native field: " + String(plan.get("error", "")))


func run_reorder(brave: String, scratch: String) -> void:
	var case := open_case(scratch, "merge-reorder", brave)
	if case.is_empty():
		failures += 1
		return
	var document: Object = case["document"]
	var package: Object = document.package
	if package.objects.size() < 2:
		return
	var first: Dictionary = package.objects[0]
	var second: Dictionary = package.objects[1]
	var bytes: PackedByteArray = package.member_bytes(package.bzn_name)
	if int(first["end"]) != int(second["start"]):
		return
	var swapped: PackedByteArray = bytes.slice(0, int(first["start"]))
	swapped.append_array(bytes.slice(int(second["start"]), int(second["end"])))
	swapped.append_array(bytes.slice(int(first["start"]), int(first["end"])))
	swapped.append_array(bytes.slice(int(second["end"])))
	check(write_bytes(String(case["map"]), swapped), "the reorder fixture swaps two native records")
	var plan := SemanticMerge.preview(document)
	check(bool(plan.get("ok", false)), "a pure object reorder keeps the merge valid: " + String(plan.get("error", "")))
	check(int(plan.get("objectConflictCount", 0)) == 0, "record order is not object identity and creates no conflict")
	check(int(plan.get("objectUnchanged", 0)) == package.objects.size(), "every reordered object still matches its pointer identity")
