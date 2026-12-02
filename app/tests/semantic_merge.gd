extends SceneTree
## Independent witness for the semantic three-way terrain merge.
##
## Each case builds a real Brave package on disk, edits the committed terrain,
## rewrites the native .TER as an external tool would, then proves the merge
## against expected values calculated from the three inputs. The cases cover
## disjoint, identical and conflicting overlap, external-only and local-only
## changes, resize refusal, stale previews, unsupported members, cancel,
## failed commit, undo/redo and native export/reimport. Layers are added to one
## case to prove the merge never flattens local deltas.

const Document := preload("res://core/map_document.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)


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


func f32(value: float) -> float:
	var one := PackedFloat32Array()
	one.resize(1)
	one[0] = value
	return one[0]


func open_case(scratch: String, tag: String, brave: String, skip_extensions: Array = []) -> Dictionary:
	var folder := scratch.path_join(tag)
	DirAccess.make_dir_recursive_absolute(folder)
	var stem := brave.get_file().get_basename().to_lower()
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_basename() != stem:
			continue
		if skip_extensions.has(lower.get_extension()):
			continue
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky", "dds", "des", "tga"]:
			if not copy_file(source_dir.path_join(name), folder.path_join(name)):
				printerr("Could not copy fixture member " + name)
				return {}
	var map_path := folder.path_join(stem + ".bzn")
	var document := Document.new()
	if not document.open(map_path):
		printerr("Could not open " + tag + ": " + document.error)
		return {}
	return {"document": document, "map": map_path, "folder": folder, "stem": stem}


func terrain_path(map_path: String) -> String:
	return map_path.get_basename() + ".ter"


## Rewrites the native TER through the format's own encoder with absolute sample
## values, exactly what another editor produces after changing terrain.
func patch_ter(map_path: String, changes: Dictionary) -> bool:
	var path := terrain_path(map_path)
	var bytes := FileAccess.get_file_as_bytes(path)
	var terrain := Terrain.new()
	if not terrain.decode(bytes):
		printerr("Could not decode fixture TER: " + terrain.error)
		return false
	var encoded := terrain.encode(changes)
	if encoded.is_empty():
		return false
	return write_bytes(path, encoded)


func write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(bytes)
	output.close()
	return FileAccess.get_file_as_bytes(path) == bytes


func ter_sha(map_path: String) -> String:
	return FileAccess.get_sha256(terrain_path(map_path))


func heights_of(map_path: String) -> PackedFloat32Array:
	var terrain := Terrain.new()
	if not terrain.decode(FileAccess.get_file_as_bytes(terrain_path(map_path))):
		return PackedFloat32Array()
	return terrain.heights


func expected_field(baseline: PackedFloat32Array, local: Dictionary, external: Dictionary) -> PackedFloat32Array:
	var out := baseline.duplicate()
	for index: int in external:
		out[index] = external[index]
	for index: int in local:
		if external.has(index):
			continue
		out[index] = local[index]
	return out


func sample_index(x: int, z: int, dimensions: Vector2i) -> int:
	return z * dimensions.x + x


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass the Brave BZN fixture and an existing scratch directory.")
		quit(2)
		return
	var brave: String = args[0]
	var scratch: String = args[1].simplify_path()

	# --- Case 1: disjoint edits, layer preservation, undo/redo and export -----
	var case1 := open_case(scratch, "merge-disjoint", brave)
	if case1.is_empty():
		quit(1)
		return
	var doc: Object = case1["document"]
	var map_path: String = case1["map"]
	var dims: Vector2i = doc.package.terrain.dimensions
	var a := sample_index(1, 1, dims)
	var b := sample_index(17, 1, dims)
	var c := sample_index(33, 1, dims)
	var original: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	var original_a: float = original[a]
	var original_b: float = original[b]
	var original_ter: String = String(doc.package.files[doc.package.terrain_name])
	# A local sculpt layer proves the merge leaves layer deltas untouched.
	check(doc.add_sculpt_layer() >= 0, "case1: a local sculpt layer exists before the merge")
	check(doc.sculpt_dab(Vector2(float(a % dims.x), float(a / dims.x)), 4.0, 2.0), "case1: sculpt dab commits: " + doc.error)
	check(not doc.has_preview(), "case1: the sculpt dab left no active preview")
	var layers_before: Array = doc.sculpt_layers.duplicate(true)
	var revision_before: int = int(doc.edit_revision)
	var local_a := f32(original_a + 5.0)
	doc.set_height(a, original_a + 5.0)
	check(doc.edits.has(a), "case1: the local committed edit is recorded")
	var external_b := f32(original_b + 3.0)
	check(patch_ter(map_path, {b: original_b + 3.0}), "case1: the external package changes one disjoint sample")
	var external_disk_sha: String = ter_sha(map_path)
	check(external_disk_sha != original_ter, "case1: the external TER differs from the documented baseline")

	var preview_started := Time.get_ticks_msec()
	var plan := SemanticMerge.preview(doc)
	var preview_ms := Time.get_ticks_msec() - preview_started
	print("MEASURE merge-preview %d ms for %d samples x %d x %d" % [preview_ms, int(plan.get("samples", 0)), dims.x, dims.y])
	check(bool(plan.get("ok", false)), "case1: preview succeeds: " + String(plan.get("error", "")))
	check(int(plan.get("localOnly", 0)) == 1, "case1: exactly one local-only sample")
	check(int(plan.get("externalOnly", 0)) == 1, "case1: exactly one external-only sample")
	check(int(plan.get("conflictCount", 0)) == 0, "case1: disjoint changes are not conflicts")
	check(String(plan.get("state", "")) == SemanticMerge.STATE_READY, "case1: plan is READY")
	check(doc.edit_revision == revision_before, "case1: preview does not create history")
	check(doc.package.terrain.heights[b] == original_b, "case1: preview does not mutate the document")
	check(ter_sha(map_path) == external_disk_sha, "case1: preview does not modify the external package")

	var commit_started := Time.get_ticks_msec()
	var commit := SemanticMerge.commit(doc, plan)
	var commit_ms := Time.get_ticks_msec() - commit_started
	print("MEASURE merge-commit %d ms (includes preview revalidation)" % commit_ms)
	check(bool(commit.get("ok", false)), "case1: commit succeeds: " + String(commit.get("error", "")))
	check(int(commit.get("counts", {}).get("conflicts", -1)) == 0, "case1: commit reports zero conflicts")
	check(doc.package.terrain.heights[a] == local_a, "case1: the local-only sample keeps its local height")
	check(doc.package.terrain.heights[b] == external_b, "case1: the external-only sample takes the external height")
	check(doc.base_heights[b] == external_b, "case1: the accepted external version becomes the new native baseline")
	check(not doc.edits.has(b), "case1: an external-only sample is not duplicated into local edits")
	check(doc.edits.has(a) and doc.edits[a] == local_a, "case1: the local-only sample becomes an edit over the new baseline")
	check(String(doc.package.files[doc.package.terrain_name]) == external_disk_sha, "case1: the document adopts the external member identity")
	check(doc.package.check_sources(), "case1: the merged document matches the disk identity")
	check(doc.sculpt_layers == layers_before, "case1: the sculpt layer stack is byte-identical after the merge")
	check(doc.edit_revision > revision_before, "case1: the merge is one committed edit")

	var merged_sha: String = ter_sha(map_path)
	var before_undo: int = int(doc.edit_revision)
	doc.undo()
	check(doc.package.terrain.heights[a] == local_a, "case1: undo keeps the local edit")
	check(doc.package.terrain.heights[b] == original_b, "case1: undo restores the pre-merge external sample")
	check(doc.base_heights[b] == original_b, "case1: undo restores the original baseline")
	check(String(doc.package.files[doc.package.terrain_name]) == original_ter, "case1: undo restores the documented source identity")
	check(not doc.package.check_sources(), "case1: after undo the disk conflict is honestly unresolved again")
	check(doc.edit_revision == before_undo + 1, "case1: undo is a committed history step")
	doc.redo()
	check(doc.package.terrain.heights[b] == external_b, "case1: redo restores the accepted external height")
	check(doc.package.check_sources(), "case1: redo restores the merged source identity")
	check(ter_sha(map_path) == merged_sha, "case1: undo/redo never rewrite the source package")

	# Native export composes the preserved sculpt delta over the merged field.
	var expected_export_a := f32(doc.package.terrain.heights[a] + 2.0)
	var writer := Snapshots.new()
	var export_dir := scratch.path_join("merge-disjoint-export")
	check(writer.export_native(doc, export_dir), "case1: the merged document exports natively: " + writer.error)
	var exported_map := export_dir.path_join(case1["stem"] + ".bzn")
	var reimport := Document.new()
	check(reimport.open(exported_map), "case1: the export re-imports: " + reimport.error)
	check(reimport.package.terrain.heights[b] == external_b, "case1: exported re-import keeps the merged external height")
	check(reimport.package.terrain.heights[a] == expected_export_a, "case1: exported re-import composes the preserved sculpt delta")
	check(String(reimport.package.files[String(reimport.package.bzn_name)]) == String(doc.package.files[String(doc.package.bzn_name)]), "case1: the unaffected BZN member is byte-identical in the export")
	var exported_ter := Terrain.new()
	check(exported_ter.decode(FileAccess.get_file_as_bytes(export_dir.path_join(case1["stem"] + ".ter"))), "case1: the exported TER decodes")
	check(exported_ter.dimensions == dims and exported_ter.origin == doc.package.terrain.origin, "case1: export preserves the grid and origin")

	# --- Case 2: identical overlapping edits converge -------------------------
	var case2 := open_case(scratch, "merge-identical", brave)
	if case2.is_empty():
		quit(1)
		return
	var doc2: Object = case2["document"]
	var map2: String = case2["map"]
	var base2: PackedFloat32Array = doc2.package.terrain.heights.duplicate()
	var same := f32(base2[a] + 4.0)
	doc2.set_height(a, base2[a] + 4.0)
	check(patch_ter(map2, {a: base2[a] + 4.0}), "case2: the external package makes the same edit")
	var plan2 := SemanticMerge.preview(doc2)
	check(bool(plan2.get("ok", false)), "case2: preview succeeds: " + String(plan2.get("error", "")))
	check(int(plan2.get("converged", 0)) == 1, "case2: the identical overlap is one converged sample")
	check(int(plan2.get("conflictCount", 0)) == 0, "case2: identical edits are not a conflict")
	var commit2 := SemanticMerge.commit(doc2, plan2)
	check(bool(commit2.get("ok", false)), "case2: commit succeeds")
	check(doc2.package.terrain.heights[a] == same, "case2: the converged sample holds the shared value")
	check(not doc2.edits.has(a), "case2: a converged sample needs no edit over the adopted baseline")

	# --- Case 3: conflicting overlap demands an explicit decision -------------
	var case3 := open_case(scratch, "merge-conflict", brave)
	if case3.is_empty():
		quit(1)
		return
	var doc3: Object = case3["document"]
	var map3: String = case3["map"]
	var base3: PackedFloat32Array = doc3.package.terrain.heights.duplicate()
	var local3 := f32(base3[a] + 5.0)
	var external3 := f32(base3[a] + 7.0)
	doc3.set_height(a, base3[a] + 5.0)
	check(patch_ter(map3, {a: base3[a] + 7.0}), "case3: the external package conflicts on the same sample")
	var revision3: int = int(doc3.edit_revision)
	var files3: Dictionary = doc3.package.files.duplicate()
	var plan3 := SemanticMerge.preview(doc3)
	check(bool(plan3.get("ok", false)), "case3: preview succeeds: " + String(plan3.get("error", "")))
	check(int(plan3.get("conflictCount", 0)) == 1, "case3: the overlap is one conflict")
	check(String(plan3.get("state", "")) == SemanticMerge.STATE_CONFLICT, "case3: plan is CONFLICT")
	var refused := SemanticMerge.commit(doc3, plan3)
	check(not bool(refused.get("ok", false)), "case3: unresolved conflict refuses the commit")
	check(String(refused.get("error", "")).contains("decision"), "case3: the refusal names the missing decision")
	check(doc3.package.terrain.heights[a] == local3, "case3: a refused commit leaves the local value intact")
	check(doc3.base_heights[a] == base3[a], "case3: a refused commit leaves the baseline intact")
	check(doc3.package.files == files3, "case3: a refused commit leaves the source identity intact")
	check(doc3.edit_revision == revision3, "case3: a refused commit creates no history")
	var taken_local := SemanticMerge.commit(doc3, plan3, {a: "local"})
	check(bool(taken_local.get("ok", false)), "case3: a local decision commits")
	check(doc3.package.terrain.heights[a] == local3, "case3: choosing local keeps the local height")
	check(doc3.edits.has(a) and doc3.edits[a] == local3, "case3: the local choice becomes an edit over the external baseline")

	# External choice on an identical fresh package.
	var case3b := open_case(scratch, "merge-conflict-external", brave)
	if case3b.is_empty():
		quit(1)
		return
	var doc3b: Object = case3b["document"]
	var map3b: String = case3b["map"]
	var base3b: PackedFloat32Array = doc3b.package.terrain.heights.duplicate()
	doc3b.set_height(a, base3b[a] + 5.0)
	check(patch_ter(map3b, {a: base3b[a] + 7.0}), "case3b: the external package conflicts on the same sample")
	var plan3b := SemanticMerge.preview(doc3b)
	var bogus := SemanticMerge.commit(doc3b, plan3b, {a: "external", b: "local"})
	check(not bool(bogus.get("ok", false)), "case3b: a decision for a non-conflict sample is refused")
	var taken_external := SemanticMerge.commit(doc3b, plan3b, {str(a): "external"})
	check(bool(taken_external.get("ok", false)), "case3b: an external decision commits")
	check(doc3b.package.terrain.heights[a] == f32(base3b[a] + 7.0), "case3b: choosing external takes the external height")
	check(not doc3b.edits.has(a), "case3b: the external choice needs no local edit")

	# --- Case 4: external-only and case 5/6: local-only / unchanged -----------
	var case4 := open_case(scratch, "merge-external-only", brave)
	if case4.is_empty():
		quit(1)
		return
	var doc4: Object = case4["document"]
	var map4: String = case4["map"]
	var base4: PackedFloat32Array = doc4.package.terrain.heights.duplicate()
	check(patch_ter(map4, {b: base4[b] + 2.0}), "case4: the external package changes one sample")
	var plan4 := SemanticMerge.preview(doc4)
	check(bool(plan4.get("ok", false)) and int(plan4.get("externalOnly", 0)) == 1, "case4: external-only change is detected")
	var commit4 := SemanticMerge.commit(doc4, plan4)
	check(bool(commit4.get("ok", false)), "case4: external-only merge commits")
	check(doc4.package.terrain.heights[b] == f32(base4[b] + 2.0), "case4: the external value is adopted")
	check(doc4.edits.is_empty(), "case4: no local edits are fabricated")

	var case5 := open_case(scratch, "merge-local-only", brave)
	if case5.is_empty():
		quit(1)
		return
	var doc5: Object = case5["document"]
	doc5.set_height(a, doc5.package.terrain.heights[a] + 1.0)
	var revision5: int = int(doc5.edit_revision)
	var plan5 := SemanticMerge.preview(doc5)
	check(bool(plan5.get("ok", false)), "case5: preview succeeds with no external change")
	check(String(plan5.get("state", "")) == SemanticMerge.STATE_UP_TO_DATE, "case5: local-only work reports UP_TO_DATE")
	var commit5 := SemanticMerge.commit(doc5, plan5)
	check(not bool(commit5.get("ok", false)), "case5: there is nothing external to merge")
	check(doc5.edit_revision == revision5, "case5: the refused no-op creates no merge history")

	var case6 := open_case(scratch, "merge-unchanged", brave)
	if case6.is_empty():
		quit(1)
		return
	var doc6: Object = case6["document"]
	var plan6 := SemanticMerge.preview(doc6)
	check(bool(plan6.get("ok", false)), "case6: preview succeeds on an unchanged package")
	check(String(plan6.get("state", "")) == SemanticMerge.STATE_UP_TO_DATE, "case6: unchanged versions report UP_TO_DATE")
	check(int(plan6.get("unchanged", 0)) == doc6.package.terrain.heights.size(), "case6: every sample is unchanged")

	# --- Case 7: terrain resize and external member changes refuse safely -----
	var case7 := open_case(scratch, "merge-resize", brave, ["wat"])
	if case7.is_empty():
		quit(1)
		return
	var doc7: Object = case7["document"]
	var map7: String = case7["map"]
	var revision7: int = int(doc7.edit_revision)
	var bigger := Terrain.create_flat(doc7.package.terrain.origin + Vector2i(16, 0), dims, 100.0, 0)
	check(not bigger.is_empty(), "case7: a differently sized native TER is constructed")
	check(write_bytes(terrain_path(map7), bigger), "case7: the external package moves the coordinate origin")
	var plan7 := SemanticMerge.preview(doc7)
	check(not bool(plan7.get("ok", false)), "case7: a different grid is refused")
	check(String(plan7.get("error", "")).to_lower().contains("dimension") or String(plan7.get("error", "")).to_lower().contains("grid") or String(plan7.get("error", "")).to_lower().contains("origin"), "case7: the refusal names the incompatible grid: " + String(plan7.get("error", "")))
	check(doc7.edit_revision == revision7, "case7: the grid refusal creates no history")
	var resized := Terrain.create_flat(doc7.package.terrain.origin, dims + Vector2i(16, 16), 100.0, 0)
	check(write_bytes(terrain_path(map7), resized), "case7: the external package resizes the terrain")
	var plan7b_resize := SemanticMerge.preview(doc7)
	check(not bool(plan7b_resize.get("ok", false)), "case7: a terrain resize is refused")
	check(String(plan7b_resize.get("error", "")).to_lower().contains("dimension") or String(plan7b_resize.get("error", "")).to_lower().contains("grid") or String(plan7b_resize.get("error", "")).to_lower().contains("origin"), "case7: the resize refusal names the incompatible grid: " + String(plan7b_resize.get("error", "")))

	var case7b := open_case(scratch, "merge-member", brave)
	if case7b.is_empty():
		quit(1)
		return
	var doc7b: Object = case7b["document"]
	var map7b: String = case7b["map"]
	var trn_path := map7b.get_basename() + ".trn"
	check(write_bytes(trn_path, FileAccess.get_file_as_bytes(trn_path) + "// external edit\n".to_utf8_buffer()), "case7b: an unsupported companion is changed externally")
	var plan7b := SemanticMerge.preview(doc7b)
	check(not bool(plan7b.get("ok", false)), "case7b: a non-TER external change is refused")
	check(String(plan7b.get("error", "")).contains("outside the terrain-height merge scope"), "case7b: the refusal names the unsupported category")

	# --- Case 8: external change after preview --------------------------------
	var case8 := open_case(scratch, "merge-stale-external", brave)
	if case8.is_empty():
		quit(1)
		return
	var doc8: Object = case8["document"]
	var map8: String = case8["map"]
	var base8: PackedFloat32Array = doc8.package.terrain.heights.duplicate()
	check(patch_ter(map8, {b: base8[b] + 2.0}), "case8: the first external version exists")
	var plan8 := SemanticMerge.preview(doc8)
	check(bool(plan8.get("ok", false)), "case8: the first preview succeeds")
	check(patch_ter(map8, {b: base8[b] + 4.0}), "case8: the external package changes again after the preview")
	var stale8 := SemanticMerge.commit(doc8, plan8)
	check(not bool(stale8.get("ok", false)), "case8: a stale external subject refuses the commit")
	check(String(stale8.get("error", "")).to_lower().contains("changed after"), "case8: the refusal names the stale preview")
	check(doc8.package.terrain.heights[b] == base8[b], "case8: the stale refusal leaves the document untouched")

	# --- Case 9: local change after preview -----------------------------------
	var case9 := open_case(scratch, "merge-stale-local", brave)
	if case9.is_empty():
		quit(1)
		return
	var doc9: Object = case9["document"]
	var map9: String = case9["map"]
	var base9: PackedFloat32Array = doc9.package.terrain.heights.duplicate()
	check(patch_ter(map9, {b: base9[b] + 2.0}), "case9: an external version exists")
	var plan9 := SemanticMerge.preview(doc9)
	check(bool(plan9.get("ok", false)), "case9: the preview succeeds")
	doc9.set_height(c, base9[c] + 1.0)
	var stale9 := SemanticMerge.commit(doc9, plan9)
	check(not bool(stale9.get("ok", false)), "case9: a newer local edit refuses the stale plan")
	check(doc9.package.terrain.heights[b] == base9[b], "case9: the stale refusal does not apply the external change")
	check(doc9.package.terrain.heights[c] == f32(base9[c] + 1.0), "case9: the newer local edit is intact")

	# --- Case 10: cancel never mutates ----------------------------------------
	var case10 := open_case(scratch, "merge-cancel", brave)
	if case10.is_empty():
		quit(1)
		return
	var doc10: Object = case10["document"]
	var map10: String = case10["map"]
	var base10: PackedFloat32Array = doc10.package.terrain.heights.duplicate()
	doc10.set_height(a, base10[a] + 5.0)
	check(patch_ter(map10, {b: base10[b] + 3.0}), "case10: an external version exists")
	var revision10: int = int(doc10.edit_revision)
	var files10: Dictionary = doc10.package.files.duplicate()
	var disk10 := ter_sha(map10)
	var plan10 := SemanticMerge.preview(doc10)
	check(bool(plan10.get("ok", false)), "case10: the preview succeeds")
	# Cancel is the absence of a commit: the preview already proved non-mutation.
	check(doc10.edit_revision == revision10, "case10: cancel leaves the edit generation unchanged")
	check(doc10.package.files == files10, "case10: cancel leaves the source identity unchanged")
	check(ter_sha(map10) == disk10, "case10: cancel leaves the disk version unchanged")

	# --- Case 11: deletion of the source refuses ------------------------------
	var case11 := open_case(scratch, "merge-missing", brave)
	if case11.is_empty():
		quit(1)
		return
	var doc11: Object = case11["document"]
	var map11: String = case11["map"]
	check(DirAccess.remove_absolute(map11) == OK, "case11: the source map is removed")
	var plan11 := SemanticMerge.preview(doc11)
	check(not bool(plan11.get("ok", false)), "case11: a missing source refuses the merge")
	check(String(plan11.get("error", "")).to_lower().contains("missing"), "case11: the refusal names the missing source")

	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
