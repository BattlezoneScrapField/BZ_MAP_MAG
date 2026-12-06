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
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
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
	run_missing_identity(brave, scratch)
	run_unsupported_field(brave, scratch)
	run_reorder(brave, scratch)
	run_same_object_fields(brave, scratch)
	run_same_object_conflicts(brave, scratch)
	run_field_matrix(brave, scratch)
	run_deletion_authoring_state(brave, scratch)
	run_path_reorder(brave, scratch)
	run_protected_native_bytes(brave, scratch)
	run_baseline_identity(brave, scratch)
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
	var unique_pids := {}
	for pid: int in pids:
		unique_pids[pid] = true
	check(pids.size() == 8 and unique_pids.size() == pids.size(), "the fixture exposes eight distinct pointer identities")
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
	check(object_conflicts.has("o%d:position" % int(pids[0])), "the moved object is a canonical position conflict")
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
		"o%d:position" % int(pids[0]): "local",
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
	check(String(plan.get("error", "")).contains("outside the supported position/orientation fields"), "the refusal names the unsupported native field: " + String(plan.get("error", "")))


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


func create_reference_case(scratch: String, tag: String, brave: String) -> Dictionary:
	var folder := scratch.path_join(tag)
	DirAccess.make_dir_recursive_absolute(folder)
	var source_dir := brave.get_base_dir()
	var stem := brave.get_file().get_basename().to_lower()
	for name: String in DirAccess.get_files_at(source_dir):
		if name.get_basename().to_lower() != stem:
			continue
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	var map_path := folder.path_join(brave.get_file())
	var probe := Package.new()
	if not probe.open(map_path) or probe.objects.is_empty():
		printerr("Could not probe the reference fixture: " + probe.error)
		return {}
	var pid := int(probe.objects[0]["flag8"])
	var bytes: PackedByteArray = probe.member_bytes(probe.bzn_name)
	var patched := false
	for index in range(1, probe.objects.size()):
		var entry: Dictionary = probe.objects[index]
		var at := int(entry["start"])
		while at + 7 <= int(entry["end"]):
			if bytes[at] == 8 and bytes.decode_u16(at + 1) == 4 and bytes.decode_u32(at + 3) == 0:
				bytes.encode_u32(at + 3, pid)
				patched = true
				break
			at += 1
		if patched:
			break
	if not patched:
		printerr("Could not find an unused native pointer slot for the reference fixture.")
		return {}
	if not write_bytes(map_path, bytes):
		printerr("Could not write the reference fixture.")
		return {}
	var document := Document.new()
	if not document.open(map_path):
		printerr("Could not open the reference fixture: " + document.error)
		return {}
	return {"map": map_path, "document": document, "folder": folder}


func patch_external_reference_to(map_path: String, target_pid: int) -> int:
	var package := Package.new()
	if not package.open(map_path):
		return -1
	var bytes: PackedByteArray = package.member_bytes(package.bzn_name)
	for index in range(1, package.objects.size()):
		var entry: Dictionary = package.objects[index]
		var at := int(entry["start"])
		while at + 7 <= int(entry["end"]):
			if bytes[at] == 8 and bytes.decode_u16(at + 1) == 4 and bytes.decode_u32(at + 3) == 0:
				var patched := bytes.duplicate()
				patched.encode_u32(at + 3, target_pid)
				return index if write_bytes(map_path, patched) else -1
			at += 1
	return -1


func rewrite_member(map_path: String, mutator: Callable) -> bool:
	var package := Package.new()
	if not package.open(map_path):
		return false
	var bytes: PackedByteArray = package.member_bytes(package.bzn_name)
	var patched: PackedByteArray = mutator.call(bytes, package)
	if patched.is_empty() or patched == bytes:
		return false
	return write_bytes(map_path, patched)


func flip_object_matrix_word(map_path: String, object_index: int, byte_offset: int) -> bool:
	return rewrite_member(map_path, func(bytes: PackedByteArray, package: Object) -> PackedByteArray:
		if object_index < 0 or object_index >= package.objects.size():
			return PackedByteArray()
		var entry: Dictionary = package.objects[object_index]
		var at := int(entry["matrix_offset"]) + byte_offset
		if at < int(entry["start"]) or at >= int(entry["end"]):
			return PackedByteArray()
		var out := bytes.duplicate()
		out[at] = out[at] ^ 0x5a
		return out)


func flip_mission_byte(map_path: String, relative: int) -> bool:
	return rewrite_member(map_path, func(bytes: PackedByteArray, package: Object) -> PackedByteArray:
		var at := int(package.object_insert_offset) + relative
		if at < 0 or at >= bytes.size():
			return PackedByteArray()
		var out := bytes.duplicate()
		out[at] = out[at] ^ 0x5a
		return out)


func reorder_path_records(map_path: String, order: Array) -> bool:
	return rewrite_member(map_path, func(bytes: PackedByteArray, package: Object) -> PackedByteArray:
		var codec: Object = package.path_codec
		if order.size() != codec.paths.size():
			return PackedByteArray()
		var head := bytes.slice(0, int(codec.table_start))
		var tail := bytes.slice(int(codec.table_end), bytes.size())
		var records: Array = []
		for entry: Dictionary in codec.paths:
			records.append(bytes.slice(int(entry["start"]), int(entry["end"])))
		var seen := {}
		var body := PackedByteArray()
		for raw_index in order:
			var index := int(raw_index)
			if index < 0 or index >= records.size() or seen.has(index):
				return PackedByteArray()
			seen[index] = true
			body.append_array(records[index])
		var out := PackedByteArray()
		out.append_array(head)
		out.append_array(body)
		out.append_array(tail)
		return out)


func zero_pointer_id(map_path: String, object_index: int) -> bool:
	return rewrite_member(map_path, func(bytes: PackedByteArray, package: Object) -> PackedByteArray:
		if object_index < 0 or object_index >= package.objects.size():
			return PackedByteArray()
		var entry: Dictionary = package.objects[object_index]
		var at := int(entry["start"])
		while at + 7 <= int(entry["end"]):
			if bytes[at] == 8 and bytes.decode_u16(at + 1) == 4 and bytes.decode_u32(at + 3) == int(entry["flag8"]):
				var out := bytes.duplicate()
				out.encode_u32(at + 3, 0)
				return out
			at += 1
		return PackedByteArray())


func rotate_transform(value: Transform3D, axis: Vector3, angle: float) -> Transform3D:
	return Transform3D(value.basis.rotated(axis, angle), value.origin)


func transform_close(left: Transform3D, right: Transform3D) -> bool:
	if left.origin.distance_to(right.origin) > 0.0001:
		return false
	return (left.basis.x - right.basis.x).length() <= 0.0001 \
		and (left.basis.y - right.basis.y).length() <= 0.0001 \
		and (left.basis.z - right.basis.z).length() <= 0.0001


func effective_path_points(document: Object, path_id: int) -> Array:
	var paths: Array = document.package.path_codec.paths
	for index in paths.size():
		var entry: Dictionary = paths[index]
		if int(entry.get("id", 0)) != path_id:
			continue
		if document.path_edits.has(index):
			return (document.path_edits[index] as Dictionary).get("points", [])
		return entry["points"]
	return []


func run_missing_identity(brave: String, scratch: String) -> void:
	var case := open_case(scratch, "merge-missing-id", brave)
	if case.is_empty():
		failures += 1
		return
	var document: Object = case["document"]
	if document.package.objects.is_empty():
		return
	check(zero_pointer_id(String(case["map"]), 0), "the missing-identity fixture zeroes one pointer id")
	var plan := SemanticMerge.preview(document)
	check(not bool(plan.get("ok", false)), "a missing native pointer identity refuses the merge")
	check(String(plan.get("error", "")).contains("no pointer identity"), "the refusal names the missing identity: " + String(plan.get("error", "")))


func run_same_object_fields(brave: String, scratch: String) -> void:
	for direction in ["local-position", "local-orientation"]:
		var case := open_case(scratch, "merge-fields-" + direction, brave)
		if case.is_empty():
			failures += 1
			continue
		var document: Object = case["document"]
		var map_path := String(case["map"])
		var package: Object = document.package
		var pid := int(package.objects[0]["flag8"])
		var base: Transform3D = package.objects[0]["transform"]
		var shifted := shift_transform(base, Vector3(2.5, 0.0, 0.0))
		var rotated := rotate_transform(base, Vector3.UP, 0.35)
		if direction == "local-position":
			document.set_object_edit(0, shifted)
			check(patch_external(map_path, {0: rotated}, [], {}), "the external orientation-only change is written")
		else:
			document.set_object_edit(0, rotated)
			check(patch_external(map_path, {0: shifted}, [], {}), "the external position-only change is written")
		var expected := Transform3D(rotated.basis, shifted.origin)
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)), "the independent-field preview succeeds: " + String(plan.get("error", "")))
		if not bool(plan.get("ok", false)):
			continue
		check(int(plan.get("objectConflictCount", 0)) == 0, "independent position and orientation changes do not conflict")
		check(int(plan.get("objectFieldMerged", 0)) == 1, "the same object reports one field-level merge")
		var merged: Transform3D = (plan.get("objectMerged", {}) as Dictionary).get(pid, Transform3D())
		check(transform_close(merged, expected), "the preview keeps position and orientation independently")
		var committed := SemanticMerge.commit(document, plan)
		check(bool(committed.get("ok", false)), "the independent-field merge commits: " + String(committed.get("error", "")))
		if not bool(committed.get("ok", false)):
			continue
		var view: int = int(document.view_for_base(0))
		check(view >= 0 and transform_close(document.object_transform(view), expected), "the committed object carries both independent changes")
		var local_state := Transform3D(base.basis, shifted.origin) if direction == "local-position" else Transform3D(rotated.basis, base.origin)
		document.undo()
		check(view >= 0 and transform_close(document.object_transform(int(document.view_for_base(0))), local_state), "undo restores the exact pre-merge local transform")
		document.redo()
		check(view >= 0 and transform_close(document.object_transform(int(document.view_for_base(0))), expected), "redo restores the field-level merge")
		var writer := Snapshots.new()
		var project := scratch.path_join("fields-" + direction + ".bzmag")
		check(writer.save_project(document, project), "the field-level merge saves as a project")
		var saved := Document.new()
		check(saved.open(project), "the field-level project reopens")
		if saved.package != null:
			var saved_view := saved.view_for_base(0)
			check(saved_view >= 0 and transform_close(saved.object_transform(saved_view), expected), "save/reopen keeps both independent changes")
		var export_dir := scratch.path_join("fields-export-" + direction)
		check(writer.export_native(document, export_dir), "the field-level merge exports natively")
		var reimport := Document.new()
		check(reimport.open(export_dir.path_join(brave.get_file())), "the native field export reopens")
		if reimport.package != null:
			var found: Dictionary = {}
			for entry in reimport.package.objects:
				if int(entry["flag8"]) == pid:
					found = entry
			check(not found.is_empty() and transform_close(found["transform"], expected), "native export/reimport keeps both independent changes")


func run_same_object_conflicts(brave: String, scratch: String) -> void:
	var case := open_case(scratch, "merge-field-conflicts", brave)
	if case.is_empty():
		failures += 1
		return
	var document: Object = case["document"]
	var map_path := String(case["map"])
	var package: Object = document.package
	var pid := int(package.objects[0]["flag8"])
	var base: Transform3D = package.objects[0]["transform"]
	var local_shift := shift_transform(base, Vector3(2.0, 0.0, 0.0))
	var external_shift := shift_transform(base, Vector3(4.0, 0.0, 0.0))
	var local_rotation := rotate_transform(base, Vector3.UP, 0.17)
	var external_rotation := rotate_transform(base, Vector3.UP, 0.35)
	document.set_object_edit(0, Transform3D(local_rotation.basis, local_shift.origin))
	check(patch_external(map_path, {0: Transform3D(external_rotation.basis, external_shift.origin)}, [], {}), "the conflicting field fixture is written")
	var plan := SemanticMerge.preview(document)
	check(bool(plan.get("ok", false)), "the same-object two-field conflict preview succeeds: " + String(plan.get("error", "")))
	if not bool(plan.get("ok", false)):
		return
	var conflicts: Array = plan.get("objectConflicts", [])
	check(conflicts.has("o%d:position" % pid) and conflicts.has("o%d:orientation" % pid), "position and orientation carry independent canonical conflict identities")
	check(int(plan.get("objectConflictCount", 0)) == 2, "the same object contributes two field conflicts")
	var undecided := SemanticMerge.commit(document, plan)
	check(not bool(undecided.get("ok", false)), "both field conflicts must be decided")
	var decisions := {
		"o%d:position" % pid: "local",
		"o%d:orientation" % pid: "external",
	}
	var committed := SemanticMerge.commit(document, plan, decisions)
	check(bool(committed.get("ok", false)), "mixed field decisions commit: " + String(committed.get("error", "")))
	if not bool(committed.get("ok", false)):
		return
	var expected := Transform3D(external_rotation.basis, local_shift.origin)
	var view: int = int(document.view_for_base(0))
	check(view >= 0 and transform_close(document.object_transform(view), expected), "the position decision preserves merged orientation and vice versa")
	document.undo()
	check(view >= 0 and transform_close(document.object_transform(int(document.view_for_base(0))), Transform3D(local_rotation.basis, local_shift.origin)), "undo restores the exact local field state")
	document.redo()
	check(view >= 0 and transform_close(document.object_transform(int(document.view_for_base(0))), expected), "redo restores the mixed field decisions")


func run_field_matrix(brave: String, scratch: String) -> void:
	# Identical field edits converge instead of conflicting.
	var same_position := open_case(scratch, "merge-same-position", brave)
	if same_position.is_empty():
		failures += 1
	else:
		var document: Object = same_position["document"]
		var base: Transform3D = document.package.objects[0]["transform"]
		var shared := shift_transform(base, Vector3(2.0, 0.0, 0.0))
		document.set_object_edit(0, shared)
		check(patch_external(String(same_position["map"]), {0: shared}, [], {}), "the identical-position fixture is written")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)) and int(plan.get("objectConflictCount", 0)) == 0, "identical position changes converge")
		check(int(plan.get("objectConverged", 0)) == 1, "identical position changes are counted as converged")
		var committed := SemanticMerge.commit(document, plan)
		check(bool(committed.get("ok", false)), "the identical-position merge commits")
	var same_orientation := open_case(scratch, "merge-same-orientation", brave)
	if same_orientation.is_empty():
		failures += 1
	else:
		var document: Object = same_orientation["document"]
		var base: Transform3D = document.package.objects[0]["transform"]
		var shared := rotate_transform(base, Vector3.UP, 0.4)
		document.set_object_edit(0, shared)
		check(patch_external(String(same_orientation["map"]), {0: shared}, [], {}), "the identical-orientation fixture is written")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)) and int(plan.get("objectConflictCount", 0)) == 0, "identical orientation changes converge")
		check(int(plan.get("objectConverged", 0)) == 1, "identical orientation changes are counted as converged")
		var committed := SemanticMerge.commit(document, plan)
		check(bool(committed.get("ok", false)), "the identical-orientation merge commits")
	# A nonuniform scale is part of the opaque basis unit and survives unchanged.
	var scale_case := open_case(scratch, "merge-nonuniform-scale", brave)
	if scale_case.is_empty():
		failures += 1
	else:
		var document: Object = scale_case["document"]
		var base: Transform3D = document.package.objects[0]["transform"]
		var local_shift := shift_transform(base, Vector3(1.5, 0.0, 0.0))
		var scaled_basis := Basis(base.basis.x * 2.0, base.basis.y * 0.5, base.basis.z * 1.5)
		var external_scaled := Transform3D(scaled_basis, base.origin)
		document.set_object_edit(0, local_shift)
		check(patch_external(String(scale_case["map"]), {0: external_scaled}, [], {}), "the nonuniform-scale fixture is written")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)) and int(plan.get("objectConflictCount", 0)) == 0, "an independent nonuniform scale merges")
		var committed := SemanticMerge.commit(document, plan)
		check(bool(committed.get("ok", false)), "the nonuniform-scale merge commits")
		if bool(committed.get("ok", false)):
			var view: int = int(document.view_for_base(0))
			check(transform_close(document.object_transform(view), Transform3D(scaled_basis, local_shift.origin)), "the merged object keeps the nonuniform scale and local position")
	# A sheared basis is never decomposed into components; it is one opaque unit.
	var shear_case := open_case(scratch, "merge-sheared-basis", brave)
	if shear_case.is_empty():
		failures += 1
	else:
		var document: Object = shear_case["document"]
		var base: Transform3D = document.package.objects[0]["transform"]
		var local_shift := shift_transform(base, Vector3(1.0, 0.0, 0.0))
		var sheared_basis := Basis(base.basis.x + Vector3(0.0, 0.2, 0.0), base.basis.y, base.basis.z)
		var external_sheared := Transform3D(sheared_basis, base.origin)
		document.set_object_edit(0, local_shift)
		check(patch_external(String(shear_case["map"]), {0: external_sheared}, [], {}), "the sheared-basis fixture is written")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)) and int(plan.get("objectConflictCount", 0)) == 0, "a sheared basis merges as one opaque basis unit")
		var committed := SemanticMerge.commit(document, plan)
		check(bool(committed.get("ok", false)), "the sheared-basis merge commits")
		if bool(committed.get("ok", false)):
			var view: int = int(document.view_for_base(0))
			check(transform_close(document.object_transform(view), Transform3D(sheared_basis, local_shift.origin)), "the sheared basis is preserved exactly, not rebuilt")
	# A difference below native float32 precision is not a local change.
	var quantized := open_case(scratch, "merge-quantization", brave)
	if quantized.is_empty():
		failures += 1
	else:
		var document: Object = quantized["document"]
		var base: Transform3D = document.package.objects[0]["transform"]
		var below_native := Transform3D(base.basis, base.origin + Vector3(0.000000001, 0.0, 0.0))
		var external_shift := shift_transform(base, Vector3(2.0, 0.0, 0.0))
		document.set_object_edit(0, below_native)
		check(patch_external(String(quantized["map"]), {0: external_shift}, [], {}), "the quantization fixture is written")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)) and int(plan.get("objectConflictCount", 0)) == 0, "a below-float32 local delta is not a conflict")
		check(int(plan.get("objectExternalOnly", 0)) == 1, "the quantized local value counts as unchanged")
		var committed := SemanticMerge.commit(document, plan)
		check(bool(committed.get("ok", false)), "the quantized merge commits")
		if bool(committed.get("ok", false)):
			var view: int = int(document.view_for_base(0))
			check(transform_close(document.object_transform(view), external_shift), "the external value is adopted at native precision")
	# Conflicting positions with an orientation both sides changed identically.
	var position_case := open_case(scratch, "merge-position-independent-orientation", brave)
	if position_case.is_empty():
		failures += 1
	else:
		var document: Object = position_case["document"]
		var base: Transform3D = document.package.objects[0]["transform"]
		var shared_rotation := rotate_transform(base, Vector3.UP, 0.3)
		var local := Transform3D(shared_rotation.basis, base.origin + Vector3(2.0, 0.0, 0.0))
		var external := Transform3D(shared_rotation.basis, base.origin + Vector3(4.0, 0.0, 0.0))
		document.set_object_edit(0, local)
		check(patch_external(String(position_case["map"]), {0: external}, [], {}), "the position-conflict fixture is written")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)), "the position-conflict preview succeeds: " + String(plan.get("error", "")))
		var conflicts: Array = plan.get("objectConflicts", [])
		check(conflicts.size() == 1 and String(conflicts[0]).ends_with(":position"), "only the position field conflicts")
		var pid := int(document.package.objects[0]["flag8"])
		var committed := SemanticMerge.commit(document, plan, {"o%d:position" % pid: "local"})
		check(bool(committed.get("ok", false)), "the position decision commits: " + String(committed.get("error", "")))
		if bool(committed.get("ok", false)):
			var view: int = int(document.view_for_base(0))
			check(transform_close(document.object_transform(view), local), "the position decision preserves the converged orientation")
	# Conflicting orientations with a position both sides changed identically.
	var orientation_case := open_case(scratch, "merge-orientation-independent-position", brave)
	if orientation_case.is_empty():
		failures += 1
	else:
		var document: Object = orientation_case["document"]
		var base: Transform3D = document.package.objects[0]["transform"]
		var shared_position := base.origin + Vector3(2.0, 0.0, 0.0)
		var local := Transform3D(rotate_transform(base, Vector3.UP, 0.2).basis, shared_position)
		var external := Transform3D(rotate_transform(base, Vector3.UP, 0.4).basis, shared_position)
		document.set_object_edit(0, local)
		check(patch_external(String(orientation_case["map"]), {0: external}, [], {}), "the orientation-conflict fixture is written")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)), "the orientation-conflict preview succeeds: " + String(plan.get("error", "")))
		var conflicts: Array = plan.get("objectConflicts", [])
		check(conflicts.size() == 1 and String(conflicts[0]).ends_with(":orientation"), "only the orientation field conflicts")
		var pid := int(document.package.objects[0]["flag8"])
		var committed := SemanticMerge.commit(document, plan, {"o%d:orientation" % pid: "external"})
		check(bool(committed.get("ok", false)), "the orientation decision commits: " + String(committed.get("error", "")))
		if bool(committed.get("ok", false)):
			var view: int = int(document.view_for_base(0))
			check(transform_close(document.object_transform(view), external), "the orientation decision preserves the converged position")


func run_deletion_authoring_state(brave: String, scratch: String) -> void:
	var label_case := open_case(scratch, "merge-delete-label", brave)
	if label_case.is_empty():
		failures += 1
	else:
		var document: Object = label_case["document"]
		var package: Object = document.package
		var baseline_count: int = int((package.objects as Array).size())
		var pid := int(package.objects[0]["flag8"])
		document.set_base_object_label(0, "kept_label")
		check(patch_external(String(label_case["map"]), {}, [0], {}), "the label-deletion fixture removes the object externally")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)), "a local label edit versus external deletion previews: " + String(plan.get("error", "")))
		var key := "o%d:delete" % pid
		check(Array(plan.get("objectConflicts", [])).has(key), "the label edit produces a deletion conflict")
		var refuse := SemanticMerge.commit(document, plan, {key: "local"})
		check(not bool(refuse.get("ok", false)) and String(refuse.get("error", "")).contains("re-insert"), "keeping the locally edited object refuses explicitly")
		check(package.objects.size() == baseline_count and document.object_label_edits.has(0), "the refused decision leaves the document unchanged")
		var commit := SemanticMerge.commit(document, plan, {key: "external"})
		check(bool(commit.get("ok", false)), "accepting the external deletion commits: " + String(commit.get("error", "")))
		if bool(commit.get("ok", false)):
			check(not document.object_label_edits.has(0), "the external deletion drops the label edit with the object")
			document.undo()
			check(document.object_label_edits.has(0) and document.package.objects.size() == baseline_count, "undo restores the label edit and the object")
			document.redo()
			check(not document.object_label_edits.has(0), "redo drops the deleted object's label edit again")
	var odf_case := open_case(scratch, "merge-delete-odf", brave)
	if odf_case.is_empty():
		failures += 1
	else:
		var document: Object = odf_case["document"]
		var package: Object = document.package
		var pid := int(package.objects[1]["flag8"])
		document.set_base_object_odf(1, "morock03")
		check(patch_external(String(odf_case["map"]), {}, [1], {}), "the ODF-deletion fixture removes the object externally")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)), "a local ODF edit versus external deletion previews: " + String(plan.get("error", "")))
		var key := "o%d:delete" % pid
		check(Array(plan.get("objectConflicts", [])).has(key), "the ODF edit produces a deletion conflict")
		var commit := SemanticMerge.commit(document, plan, {key: "external"})
		check(bool(commit.get("ok", false)), "the ODF edit deletion conflict commits: " + String(commit.get("error", "")))
		if bool(commit.get("ok", false)):
			check(document.object_odf_edits.is_empty(), "the deleted object's ODF edit is dropped")
	var transform_case := open_case(scratch, "merge-delete-transform", brave)
	if transform_case.is_empty():
		failures += 1
	else:
		var document: Object = transform_case["document"]
		var package: Object = document.package
		var pid := int(package.objects[2]["flag8"])
		var base: Transform3D = package.objects[2]["transform"]
		document.set_object_edit(2, shift_transform(base, Vector3(3.0, 0.0, 0.0)))
		check(patch_external(String(transform_case["map"]), {}, [2], {}), "the transform-deletion fixture removes the object externally")
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)), "a local transform edit versus external deletion previews: " + String(plan.get("error", "")))
		var key := "o%d:delete" % pid
		check(Array(plan.get("objectConflicts", [])).has(key), "the transform edit produces a deletion conflict instead of a refusal")
		var refuse := SemanticMerge.commit(document, plan, {key: "local"})
		check(not bool(refuse.get("ok", false)), "keeping a locally moved object refuses")
		var commit := SemanticMerge.commit(document, plan, {key: "external"})
		check(bool(commit.get("ok", false)), "accepting the external transform deletion commits: " + String(commit.get("error", "")))
	var addition_case := open_case(scratch, "merge-delete-template", brave)
	if addition_case.is_empty():
		failures += 1
	else:
		var document: Object = addition_case["document"]
		var view: int = int(document.view_for_base(0))
		if view >= 0:
			var added_view: int = int(document.duplicate_object(view, document.object_position(view) + Vector3(1.0, 0.0, 1.0)))
			check(added_view >= 0 and not document.object_additions.is_empty(), "the local insertion fixture duplicates one object")
			check(patch_external(String(addition_case["map"]), {}, [0], {}), "the template-deletion fixture removes the template externally")
			var plan := SemanticMerge.preview(document)
			check(not bool(plan.get("ok", false)), "external deletion of a local insertion template refuses")
			check(String(plan.get("error", "")).contains("template of a local insertion"), "the refusal names the template dependency: " + String(plan.get("error", "")))
	var reference_case := create_reference_case(scratch, "merge-reference-delete", brave)
	if reference_case.is_empty():
		failures += 1
	else:
		var document: Object = reference_case["document"]
		var package: Object = document.package
		var pid := int(package.objects[0]["flag8"])
		check(int(package.path_codec.pointer_counts(package.member_bytes(package.bzn_name)).get(pid, 0)) > 1, "the reference fixture makes one native record reference the object")
		check(patch_external(String(reference_case["map"]), {}, [0], {}), "the reference fixture deletes the referenced object externally")
		var plan := SemanticMerge.preview(document)
		check(not bool(plan.get("ok", false)), "external deletion of a referenced object refuses")
		check(String(plan.get("error", "")).contains("referenced by another native record"), "the refusal names the reference dependency: " + String(plan.get("error", "")))
	# An external reference added while both objects are kept must still stop a
	# local removal of the referenced object at commit.
	var external_ref_case := open_case(scratch, "merge-external-reference", brave)
	if external_ref_case.is_empty():
		failures += 1
	else:
		var document: Object = external_ref_case["document"]
		var package: Object = document.package
		var baseline_count := int((package.objects as Array).size())
		var pid0 := int(package.objects[0]["flag8"])
		var ref_index := patch_external_reference_to(String(external_ref_case["map"]), pid0)
		check(ref_index > 0, "the external reference fixture points an unused slot at the object")
		if ref_index > 0:
			var ref_pid := int(package.objects[ref_index]["flag8"])
			document.remove_base_object(0, false)
			document.remove_base_object(ref_index, false)
			var plan := SemanticMerge.preview(document)
			check(bool(plan.get("ok", false)), "the externally referenced local-deletion preview succeeds: " + String(plan.get("error", "")))
			if bool(plan.get("ok", false)):
				var key0 := "o%d:delete" % pid0
				var key_ref := "o%d:delete" % ref_pid
				check(Array(plan.get("objectConflicts", [])).has(key0) and Array(plan.get("objectConflicts", [])).has(key_ref), "both local deletions become deletion conflicts")
				var refuse := SemanticMerge.commit(document, plan, {key0: "local", key_ref: "external"})
				check(not bool(refuse.get("ok", false)) and String(refuse.get("error", "")).contains("still references"), "removing the externally referenced object refuses at commit")
				check(document.object_removals.has(0) and document.object_removals.has(ref_index) and int((package.objects as Array).size()) == baseline_count, "the refused referenced deletion leaves the document unchanged")
				var keep := SemanticMerge.commit(document, plan, {key0: "external", key_ref: "external"})
				check(bool(keep.get("ok", false)), "keeping both objects accepts the external reference: " + String(keep.get("error", "")))
				if bool(keep.get("ok", false)):
					check(document.object_removals.is_empty(), "keeping both objects clears the local deletions")
	# A local whole-path removal is a membership change; the merge refuses it.
	var removal_case := open_case(scratch, "merge-path-removal", brave)
	if removal_case.is_empty():
		failures += 1
	else:
		var document: Object = removal_case["document"]
		var removed := false
		for index in document.package.path_codec.paths.size():
			if document.remove_path(index):
				removed = true
				break
		if not removed:
			document.path_edits[0] = {}
			removed = true
		check(removed, "the path-removal fixture removes one local path")
		var base: Transform3D = document.package.objects[0]["transform"]
		check(patch_external(String(removal_case["map"]), {0: shift_transform(base, Vector3(1.0, 0.0, 0.0))}, [], {}), "the path-removal fixture changes an unrelated object externally")
		var plan := SemanticMerge.preview(document)
		check(not bool(plan.get("ok", false)), "a local path removal refuses the merge")
		check(String(plan.get("error", "")).contains("path removal"), "the refusal names the path removal: " + String(plan.get("error", "")))
	# A template deleted by both sides cannot be re-bound to a local insertion.
	var both_template_case := open_case(scratch, "merge-both-template", brave)
	if both_template_case.is_empty():
		failures += 1
	else:
		var document: Object = both_template_case["document"]
		var view: int = int(document.view_for_base(0))
		if view >= 0:
			var added_view: int = int(document.duplicate_object(view, document.object_position(view) + Vector3(1.0, 0.0, 1.0)))
			check(added_view >= 0 and not document.object_additions.is_empty(), "the both-deleted template fixture creates a local insertion")
			document.remove_base_object(0, false)
			check(patch_external(String(both_template_case["map"]), {}, [0], {}), "the both-deleted template fixture removes the template externally")
			var plan := SemanticMerge.preview(document)
			check(not bool(plan.get("ok", false)), "a template deleted by both sides refuses")
			check(String(plan.get("error", "")).contains("template of a local insertion"), "the refusal names the template dependency: " + String(plan.get("error", "")))


func run_path_reorder(brave: String, scratch: String) -> void:
	var case := open_case(scratch, "merge-path-reorder", brave)
	if case.is_empty():
		failures += 1
		return
	var document: Object = case["document"]
	var map_path := String(case["map"])
	var package: Object = document.package
	var base_paths: Array = (package.path_codec.paths as Array).duplicate(true)
	if base_paths.size() < 3:
		return
	var base_ids: Array = []
	for entry: Dictionary in base_paths:
		base_ids.append(int(entry["id"]))
	var p0_local := _shift_points(base_paths[0]["points"], Vector2(8.0, 0.0))
	var p2_local := _shift_points(base_paths[2]["points"], Vector2(9.0, 0.0))
	document.path_edits[0] = {"id": int(base_paths[0]["id"]), "name": String(base_paths[0]["name"]), "points": p0_local, "type": int(base_paths[0]["type"])}
	document.path_edits[2] = {"id": int(base_paths[2]["id"]), "name": String(base_paths[2]["name"]), "points": p2_local, "type": int(base_paths[2]["type"])}
	var order: Array = []
	for index in base_paths.size():
		order.append(index)
	order[0] = 2
	order[1] = 1
	order[2] = 0
	check(reorder_path_records(map_path, order), "the path-reorder fixture swaps the native path records")
	var reordered := Package.new()
	if reordered.open(map_path):
		var id1 := int(base_ids[1])
		for index in reordered.path_codec.paths.size():
			if int(reordered.path_codec.paths[index]["id"]) != id1:
				continue
			var external_entry: Dictionary = reordered.path_codec.paths[index]
			var points := _shift_points(external_entry["points"], Vector2(16.0, 0.0))
			check(patch_external(map_path, {}, [], {index: {"id": id1, "name": String(external_entry["name"]), "points": points, "type": int(external_entry["type"])}}), "the reorder case also changes one path externally")
	var plan := SemanticMerge.preview(document)
	check(bool(plan.get("ok", false)), "the reordered path table preview succeeds: " + String(plan.get("error", "")))
	if not bool(plan.get("ok", false)):
		return
	check(int(plan.get("pathConflictCount", 0)) == 0, "the reorder itself creates no path conflict")
	check(int(plan.get("pathLocalOnly", 0)) == 2 and int(plan.get("pathExternalOnly", 0)) == 1, "reordered paths keep their independent edit counts")
	var committed := SemanticMerge.commit(document, plan)
	check(bool(committed.get("ok", false)), "the reordered path merge commits: " + String(committed.get("error", "")))
	if not bool(committed.get("ok", false)):
		return
	var expected_ids: Array = []
	for raw_index in order:
		expected_ids.append(int(base_ids[int(raw_index)]))
	var adopted_ids: Array = []
	for entry: Dictionary in document.package.path_codec.paths:
		adopted_ids.append(int(entry["id"]))
	check(adopted_ids == expected_ids, "the adopted path table follows the external record order")
	check(_points_equal(effective_path_points(document, int(base_ids[0])), p0_local), "the first swapped path edit follows its stable id")
	check(_points_equal(effective_path_points(document, int(base_ids[2])), p2_local), "the second swapped path edit follows its stable id")
	var id1_points := _shift_points((base_paths[1] as Dictionary)["points"], Vector2(16.0, 0.0))
	check(_points_equal(effective_path_points(document, int(base_ids[1])), id1_points), "the external-only path change is applied")
	document.undo()
	var undone_ids: Array = []
	for entry: Dictionary in document.package.path_codec.paths:
		undone_ids.append(int(entry["id"]))
	check(undone_ids == base_ids, "undo restores the baseline path order")
	check(_points_equal(effective_path_points(document, int(base_ids[0])), p0_local), "undo restores the local edits at their baseline slots")
	document.redo()
	check(_points_equal(effective_path_points(document, int(base_ids[2])), p2_local), "redo re-expresses the local edit at the adopted slot")
	var writer := Snapshots.new()
	var export_dir := scratch.path_join("path-reorder-export")
	check(writer.export_native(document, export_dir), "the reordered path state exports natively")
	var reimport := Document.new()
	check(reimport.open(export_dir.path_join(brave.get_file())), "the reordered native path export reopens")
	if reimport.package != null:
		var export_ids: Array = []
		for entry: Dictionary in reimport.package.path_codec.paths:
			export_ids.append(int(entry["id"]))
		check(export_ids == expected_ids, "native export keeps the adopted path order and ids")
		check(_points_equal(effective_path_points(reimport, int(base_ids[0])), p0_local), "native export keeps the first reordered path edit")
		check(_points_equal(effective_path_points(reimport, int(base_ids[2])), p2_local), "native export keeps the second reordered path edit")
	# Three-path cyclic permutation.
	var cycle_case := open_case(scratch, "merge-path-cycle", brave)
	if cycle_case.is_empty():
		failures += 1
		return
	var cycle_document: Object = cycle_case["document"]
	var cycle_map := String(cycle_case["map"])
	var cycle_paths: Array = (cycle_document.package.path_codec.paths as Array).duplicate(true)
	var cycle_local: Array = []
	for index in 3:
		var shifted := _shift_points(cycle_paths[index]["points"], Vector2(3.0 + index, 0.0))
		cycle_local.append(shifted)
		cycle_document.path_edits[index] = {"id": int(cycle_paths[index]["id"]), "name": String(cycle_paths[index]["name"]), "points": shifted, "type": int(cycle_paths[index]["type"])}
	var cycle_order: Array = []
	for index in cycle_paths.size():
		cycle_order.append(index)
	cycle_order[0] = 1
	cycle_order[1] = 2
	cycle_order[2] = 0
	check(reorder_path_records(cycle_map, cycle_order), "the three-path cycle fixture is written")
	var cycle_plan := SemanticMerge.preview(cycle_document)
	check(bool(cycle_plan.get("ok", false)), "the three-path cycle preview succeeds: " + String(cycle_plan.get("error", "")))
	if bool(cycle_plan.get("ok", false)):
		var cycle_commit := SemanticMerge.commit(cycle_document, cycle_plan, {}, true)
		check(bool(cycle_commit.get("ok", false)), "the three-path cycle commits: " + String(cycle_commit.get("error", "")))
		if bool(cycle_commit.get("ok", false)):
			check(_points_equal(effective_path_points(cycle_document, int(cycle_paths[0]["id"])), cycle_local[0]), "cycle path 0 keeps its own edit")
			check(_points_equal(effective_path_points(cycle_document, int(cycle_paths[1]["id"])), cycle_local[1]), "cycle path 1 keeps its own edit")
			check(_points_equal(effective_path_points(cycle_document, int(cycle_paths[2]["id"])), cycle_local[2]), "cycle path 2 keeps its own edit")
	# A local path addition survives an unrelated external native change.
	var add_case := open_case(scratch, "merge-path-addition", brave)
	if add_case.is_empty():
		failures += 1
		return
	var add_document: Object = add_case["document"]
	var add_map := String(add_case["map"])
	var add_package: Object = add_document.package
	var path_count: int = int((add_package.path_codec.paths as Array).size())
	var max_path_id := 0
	for entry: Dictionary in add_package.path_codec.paths:
		max_path_id = maxi(max_path_id, int(entry["id"]))
	var new_path_id := max_path_id + 1
	var added_points := PackedVector2Array([Vector2(4.0, 4.0), Vector2(8.0, 8.0)])
	add_document.path_edits[path_count] = {"id": new_path_id, "name": "added_route", "points": added_points, "type": 0}
	var add_base: Transform3D = add_package.objects[0]["transform"]
	check(patch_external(add_map, {0: shift_transform(add_base, Vector3(1.0, 0.0, 0.0))}, [], {}), "the path-addition fixture changes an unrelated native object")
	var add_plan := SemanticMerge.preview(add_document)
	check(bool(add_plan.get("ok", false)), "the local path addition preview succeeds: " + String(add_plan.get("error", "")))
	if bool(add_plan.get("ok", false)):
		var add_commit := SemanticMerge.commit(add_document, add_plan)
		check(bool(add_commit.get("ok", false)), "the local path addition commits: " + String(add_commit.get("error", "")))
		if bool(add_commit.get("ok", false)):
			check(add_document.path_edits.has(path_count), "the local path addition keeps its stable slot")
			var add_writer := Snapshots.new()
			var add_export := scratch.path_join("path-addition-export")
			check(add_writer.export_native(add_document, add_export), "the local path addition exports natively")
			var add_reimport := Document.new()
			check(add_reimport.open(add_export.path_join(brave.get_file())), "the added path export reopens")
			if add_reimport.package != null:
				check((add_reimport.package.path_codec.paths as Array).size() == path_count + 1, "native export writes the added path record")
				var found_points: Array = []
				for entry: Dictionary in add_reimport.package.path_codec.paths:
					if int(entry["id"]) == new_path_id:
						found_points = entry["points"]
				check(_points_equal(found_points, added_points), "native export keeps the added path points and identity")


func run_protected_native_bytes(brave: String, scratch: String) -> void:
	var matrix_case := open_case(scratch, "merge-matrix-word", brave)
	if matrix_case.is_empty():
		failures += 1
	else:
		check(flip_object_matrix_word(String(matrix_case["map"]), 1, 12), "the non-authored matrix word fixture is written")
		var plan := SemanticMerge.preview(matrix_case["document"])
		check(not bool(plan.get("ok", false)), "a change in a non-authored matrix word refuses")
		check(String(plan.get("error", "")).contains("outside the supported position/orientation fields"), "the refusal names the protected transform words: " + String(plan.get("error", "")))
	var mission_case := open_case(scratch, "merge-mission-byte", brave)
	if mission_case.is_empty():
		failures += 1
	else:
		check(flip_mission_byte(String(mission_case["map"]), 8), "the mission-section byte fixture is written")
		var plan := SemanticMerge.preview(mission_case["document"])
		check(not bool(plan.get("ok", false)), "a mission-section change refuses even without object edits")
		check(String(plan.get("error", "")).contains("outside the supported object records and path table"), "the refusal names the unsupported native bytes: " + String(plan.get("error", "")))
	var mixed_case := open_case(scratch, "merge-mission-and-transform", brave)
	if mixed_case.is_empty():
		failures += 1
	else:
		var document: Object = mixed_case["document"]
		var base: Transform3D = document.package.objects[0]["transform"]
		check(patch_external(String(mixed_case["map"]), {0: shift_transform(base, Vector3(1.0, 0.0, 0.0))}, [], {}), "the mixed fixture writes a supported transform change")
		check(flip_mission_byte(String(mixed_case["map"]), 8), "the mixed fixture also changes mission bytes")
		var plan := SemanticMerge.preview(document)
		check(not bool(plan.get("ok", false)), "a supported transform change does not authorize mission-byte adoption")


func run_baseline_identity(brave: String, scratch: String) -> void:
	var fallback_case := open_case(scratch, "merge-baseline-fallback", brave)
	if fallback_case.is_empty():
		failures += 1
	else:
		var document: Object = fallback_case["document"]
		var package: Object = document.package
		package.original_members.erase(String(package.bzn_name))
		var plan := SemanticMerge.preview(document)
		check(bool(plan.get("ok", false)), "a live member whose digest matches the parsed subject is a valid fallback: " + String(plan.get("error", "")))
		var resolved_baseline: PackedByteArray = plan.get("baselineBznBytes", PackedByteArray())
		check(not resolved_baseline.is_empty() and resolved_baseline == package.member_bytes(package.bzn_name), "the fallback plan carries the verified baseline bytes for the history entry")
		var base: Transform3D = package.objects[0]["transform"]
		check(patch_external(String(fallback_case["map"]), {0: shift_transform(base, Vector3(1.0, 0.0, 0.0))}, [], {}), "the fallback fixture changes the external member")
		var stale_plan := SemanticMerge.preview(document)
		check(not bool(stale_plan.get("ok", false)), "a live member that is not the parsed subject refuses")
		check(String(stale_plan.get("error", "")).contains("not the parsed subject"), "the refusal names the unverified baseline: " + String(stale_plan.get("error", "")))
	var mismatch_case := open_case(scratch, "merge-baseline-mismatch", brave)
	if mismatch_case.is_empty():
		failures += 1
	else:
		var document: Object = mismatch_case["document"]
		var package: Object = document.package
		var captured: PackedByteArray = (package.original_members[String(package.bzn_name)] as PackedByteArray).duplicate()
		captured[0] = captured[0] ^ 0x5a
		package.original_members[String(package.bzn_name)] = captured
		var plan := SemanticMerge.preview(document)
		check(not bool(plan.get("ok", false)), "a captured baseline that does not match its package identity refuses")
		check(String(plan.get("error", "")).contains("does not match the package identity"), "the refusal names the captured baseline mismatch: " + String(plan.get("error", "")))
	var candidate_case := open_case(scratch, "merge-candidate-validation", brave)
	if candidate_case.is_empty():
		failures += 1
	else:
		var document: Object = candidate_case["document"]
		var package: Object = document.package
		var bzn_name := String(package.bzn_name)
		var revision_before: int = int(document.edit_revision)
		var count_before: int = int((package.objects as Array).size())
		var captured: Dictionary = package.original_members.duplicate()
		var intact := SemanticMerge._candidate_native_problem(captured, bzn_name, int(package.bzn_version), package.path_codec.paths, package.objects)
		check(intact.is_empty(), "the intact candidate codec re-reads before mutation: " + intact)
		var broken: Dictionary = captured.duplicate()
		var broken_bzn: PackedByteArray = (broken[bzn_name] as PackedByteArray).duplicate()
		broken_bzn[0] = broken_bzn[0] ^ 0x5a
		broken[bzn_name] = broken_bzn
		var problem := SemanticMerge._candidate_native_problem(broken, bzn_name, int(package.bzn_version), package.path_codec.paths, package.objects)
		check(not problem.is_empty(), "a corrupted candidate BZN is rejected by the pre-mutation validator")
		check(String(problem).contains("path table does not parse") or String(problem).contains("does not parse"), "the validator names the parse failure: " + problem)
		var wrong_paths := SemanticMerge._candidate_native_problem(captured, bzn_name, int(package.bzn_version), [], package.objects)
		check(not wrong_paths.is_empty(), "a candidate whose planned path table disagrees with its bytes is rejected")
		check(int(document.edit_revision) == revision_before and int((package.objects as Array).size()) == count_before, "candidate validation never mutates the document")
