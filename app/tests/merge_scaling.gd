extends SceneTree
## Scaling witness for conflict handling on a supported 1024x1024 native map.
##
## The previous dialog rescanned the whole conflict array for every decision and
## the commit validated each decision with a linear membership search, so N
## resolved conflicts cost O(N^2). This oracle builds real native packages with
## 100, 1,000, 10,000 and 100,000 conflicting samples, then measures the real
## product path: dialog preview, per-sample decisions in the dialog, reset, bulk
## decision, and the transactional commit. Times are single observations on this
## host, printed per scale; the assertions only require that the measured growth
## stays far below the quadratic curve the old bookkeeping would produce.

const Document := preload("res://core/map_document.gd")
const SemanticMerge := preload("res://core/semantic_merge.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const MergeDialog := preload("res://ui/merge_dialog.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

const SCALES := [100, 1000, 10000, 100000]

var failures := 0
var dialogs: Array = []


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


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


func stage_case(scratch: String, tag: String, brave: String) -> Dictionary:
	var folder := scratch.path_join(tag)
	DirAccess.make_dir_recursive_absolute(folder)
	var stem := brave.get_file().get_basename().to_lower()
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_basename() != stem:
			continue
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky", "dds", "des", "tga"]:
			if not copy_file(source_dir.path_join(name), folder.path_join(name)):
				return {}
	var map_path := folder.path_join(stem + ".bzn")
	var document := Document.new()
	if not document.open(map_path):
		printerr("Could not open " + tag + ": " + document.error)
		return {}
	return {"document": document, "map": map_path, "stem": stem}


func patch_ter(map_path: String, changes: Dictionary, colours: Dictionary = {}) -> bool:
	var path := map_path.get_basename() + ".ter"
	var terrain := Terrain.new()
	if not terrain.decode(FileAccess.get_file_as_bytes(path)):
		printerr("Could not decode staged TER: " + terrain.error)
		return false
	var encoded := terrain.encode(changes, colours if not colours.is_empty() else null)
	if encoded.is_empty():
		return false
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(encoded)
	output.close()
	return FileAccess.get_file_as_bytes(path) == encoded


func microseconds() -> int:
	return Time.get_ticks_usec()


func make_dialog() -> Object:
	var dialog := MergeDialog.new()
	root.add_child(dialog)
	dialogs.append(dialog)
	return dialog


func run_scale(scratch: String, brave: String, count: int) -> Dictionary:
	var staged := stage_case(scratch, "scale-%d" % count, brave)
	if staged.is_empty():
		return {}
	var document: Object = staged["document"]
	var map_path: String = staged["map"]
	var baseline: PackedFloat32Array = document.package.terrain.heights.duplicate()
	var external := {}
	for index in count:
		document.set_height(index, baseline[index] + 5.0)
		external[index] = baseline[index] + 7.0
	# Every scale carries height and colour conflicts so the selection cache has
	# to cover both key kinds, not just the integer height keys.
	var colour_count: int = maxi(count / 10, 10)
	var colour_external := {}
	var colour_local := {}
	for step in colour_count:
		var colour_index: int = count + step
		var word: int = document.package.terrain.source_material_value(Terrain.Layer.COLOR, colour_index)
		colour_external[colour_index] = (word ^ 0x020000) & 0xffffff
		colour_local[colour_index] = (word ^ 0x010000) & 0xffffff
	document.apply_materials(Terrain.Layer.COLOR, colour_local)
	if not patch_ter(map_path, external, colour_external):
		printerr("Could not build the %d-conflict external package" % count)
		return {}
	var total: int = count + colour_count
	var dialog := make_dialog()
	var started := microseconds()
	# The standalone SceneTree has no real window manager; drive the dialog state
	# directly instead of popup_centered so the measurement stays free of engine
	# window errors. This is the same preview path the production begin() runs.
	dialog.document = document
	dialog.refresh()
	var preview_us := microseconds() - started
	check(int(dialog.plan.get("conflictCount", 0)) == count and int(dialog.plan.get("colourConflictCount", 0)) == colour_count,
		"scale %d: the dialog previews every height and colour conflict" % count)
	check(dialog.conflicts.size() == count, "scale %d: the dialog height conflict list is complete" % count)
	check(dialog.colour_conflicts.size() == colour_count, "scale %d: the dialog colour conflict list is complete" % count)
	check(dialog.conflict_keys.size() == total, "scale %d: the combined dialog conflict list is complete" % count)
	var dims: Vector2i = document.package.terrain.dimensions
	var whole := Rect2i(Vector2i.ZERO, dims)
	started = microseconds()
	var region_summary: Dictionary = dialog.select_regions_in_rect(whole, 0, "regions")
	var select_us := microseconds() - started
	check(int(region_summary.get("conflicts", 0)) == total, "scale %d: a whole-map region selection covers every conflict" % count)
	var block_summary: Dictionary = dialog.select_regions_in_rect(Rect2i(Vector2i.ZERO, Vector2i(64, 16)), 0, "blocks")
	var block_selected := int(block_summary.get("conflicts", 0))
	check(block_selected > 0 and block_selected < total, "scale %d: a small block rectangle selects a strict subset (%d of %d)" % [count, block_selected, total])
	dialog._selection_decide("external", true)
	check(dialog.decisions.size() == block_selected, "scale %d: remaining decisions stay inside the block selection" % count)
	dialog._selection_reset()
	check(dialog.decisions.is_empty(), "scale %d: reset clears only the selected decisions" % count)
	var sample_summary: Dictionary = dialog.select_regions_in_rect(Rect2i(Vector2i.ZERO, Vector2i(64, 5)), 0, "samples")
	var sample_selected := int(sample_summary.get("conflicts", 0))
	check(sample_selected > 0 and sample_selected <= block_selected, "scale %d: exact-sample selection respects the rectangle (%d)" % [count, sample_selected])
	dialog._selection_deselect()
	dialog.select_regions_in_rect(whole, 0, "regions")
	check(dialog.selection_total == total, "scale %d: the restored region selection is complete" % count)
	var rebuild_mark: int = dialog.selection_rebuilds
	var scan_mark: int = dialog.selection_key_scans
	started = microseconds()
	for step in total:
		dialog._decide("local")
	var individual_us := microseconds() - started
	check(dialog.decisions.size() == total and dialog.get_ok_button().disabled == false, "scale %d: %d individual decisions complete and enable Apply" % [count, total])
	check(dialog.selection_rebuilds == rebuild_mark and dialog.selection_key_scans == scan_mark, "scale %d: individual decisions never rebuild or rescan the selection cache" % count)
	started = microseconds()
	dialog._reset_all_decisions()
	var reset_us := microseconds() - started
	check(dialog.decisions.is_empty() and dialog.get_ok_button().disabled, "scale %d: reset retires every decision" % count)
	started = microseconds()
	dialog._selection_decide("external", true)
	var selection_us := microseconds() - started
	check(dialog.decisions.size() == total, "scale %d: one selection action decides every selected conflict" % count)
	dialog._reset_all_decisions()
	started = microseconds()
	dialog._decide_all("local")
	var bulk_us := microseconds() - started
	check(dialog.decisions.size() == total and dialog.get_ok_button().disabled == false, "scale %d: the bulk decision completes" % count)
	started = microseconds()
	var commit := SemanticMerge.commit(document, dialog.plan, dialog.decisions)
	var commit_us := microseconds() - started
	check(bool(commit.get("ok", false)), "scale %d: the bulk decisions commit: %s" % [count, String(commit.get("error", ""))])
	check(document.package.terrain.heights[0] == baseline[0] + 5.0, "scale %d: the local height choice is applied" % count)
	check(document.package.terrain.material_value(Terrain.Layer.COLOR, count) == colour_local[count], "scale %d: the local colour choice is applied" % count)
	print("MEASURE merge-scale conflicts=%d colour=%d preview=%d ms select=%d ms individual=%d ms selection=%d ms reset=%d ms bulk=%d ms commit=%d ms" % [
		count, colour_count, preview_us / 1000, select_us / 1000, individual_us / 1000, selection_us / 1000, reset_us / 1000, bulk_us / 1000, commit_us / 1000])
	dialog.reset()
	return {"individual_us": individual_us, "bulk_us": bulk_us, "preview_us": preview_us, "commit_us": commit_us, "selection_us": selection_us}


## Dense selection on a genuine 4096 m (2048x2048 sample) native map. The flat
## map is generated from the Stock PLGR mission through the same production
## writer the performance battery uses; the merge oracle then builds 100,000
## height conflicts and drives the full selection/decision/commit path.
func run_2048_scale(scratch: String, plgr: String) -> Dictionary:
	var folder := scratch.path_join("scale-2048")
	var writer := Snapshots.new()
	if not writer.create_native_flat_map(plgr, folder, 4096, 100.0, "", {
		"mod_profile": "stock",
		"mission_profile": "strategy",
		"configure_mission": true,
		"sync_mission_dll": true,
		"sanitize_stock_objects": true,
	}):
		printerr("Could not create the 4096 m native map: " + writer.error)
		return {}
	var map_path := folder.path_join(plgr.get_file())
	var document := Document.new()
	if not document.open(map_path):
		printerr("Could not open the 4096 m map: " + document.error)
		return {}
	var dims: Vector2i = document.package.terrain.dimensions
	check(dims == Vector2i(2048, 2048), "2048: the generated map is 2048x2048 samples")
	var count := 100000
	var baseline: PackedFloat32Array = document.package.terrain.heights.duplicate()
	var external := {}
	for index in count:
		document.set_height(index, baseline[index] + 5.0)
		external[index] = baseline[index] + 7.0
	var patch_started := microseconds()
	if not patch_ter(map_path, external):
		printerr("Could not build the 2048-conflict external package")
		return {}
	var patch_us := microseconds() - patch_started
	var dialog := make_dialog()
	var started := microseconds()
	dialog.document = document
	dialog.refresh()
	var preview_us := microseconds() - started
	check(int(dialog.plan.get("conflictCount", 0)) == count, "2048: the dialog previews %d conflicts" % count)
	var whole := Rect2i(Vector2i.ZERO, dims)
	var select_started := microseconds()
	var summary: Dictionary = dialog.select_regions_in_rect(whole, 0, "regions")
	var select_us := microseconds() - select_started
	check(int(summary.get("conflicts", 0)) == count, "2048: a dense whole-map selection covers every conflict")
	var rebuild_mark: int = dialog.selection_rebuilds
	var scan_mark: int = dialog.selection_key_scans
	started = microseconds()
	for step in count:
		dialog._decide("local")
	var individual_us := microseconds() - started
	check(dialog.selection_rebuilds == rebuild_mark and dialog.selection_key_scans == scan_mark,
		"2048: individual decisions never rebuild or rescan the dense selection")
	check(dialog.decisions.size() == count and not dialog.get_ok_button().disabled,
		"2048: every dense decision completes")
	dialog._reset_all_decisions()
	started = microseconds()
	dialog._selection_decide("external", true)
	var selection_us := microseconds() - started
	check(dialog.decisions.size() == count, "2048: one selection action decides the dense set")
	started = microseconds()
	var commit := SemanticMerge.commit(document, dialog.plan, dialog.decisions)
	var commit_us := microseconds() - started
	check(bool(commit.get("ok", false)), "2048: the dense selection commits: " + String(commit.get("error", "")))
	check(document.package.terrain.heights[0] == baseline[0] + 7.0, "2048: the external choice is applied")
	print("MEASURE merge-scale-2048 conflicts=%d preview=%d ms select=%d ms individual=%d ms selection=%d ms patch=%d ms commit=%d ms" % [
		count, preview_us / 1000, select_us / 1000, individual_us / 1000, selection_us / 1000, patch_us / 1000, commit_us / 1000])
	dialog.reset()
	return {"individual_us": individual_us, "preview_us": preview_us, "commit_us": commit_us}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass the Brave BZN fixture, an existing scratch directory and optionally plgr.bzn.")
		quit(2)
		return
	var brave: String = args[0]
	var scratch: String = args[1].simplify_path()
	var plgr: String = args[2] if args.size() >= 3 else ""
	DirAccess.make_dir_recursive_absolute(scratch)
	var results := {}
	for count in SCALES:
		var result := run_scale(scratch, brave, count)
		if result.is_empty():
			quit(1)
			return
		results[count] = result
	# Near-linear check. A per-decision rescan makes aggregate cost quadratic, and
	# the average per-decision cost of a quadratic algorithm grows about 10x for
	# every 10x conflict increase (not 100x). The indexed structures must stay
	# near-flat across the largest 10x step; the small additive allowance only
	# absorbs single-run timer noise.
	var small_us := float(results[SCALES[2]]["individual_us"]) / float(SCALES[2])
	var large_us := float(results[SCALES[3]]["individual_us"]) / float(SCALES[3])
	check(large_us <= small_us * 3.0 + 5.0, "scaling: per-decision cost stays near-linear (%.3f us -> %.3f us)" % [small_us, large_us])
	check(float(results[SCALES[3]]["bulk_us"]) <= float(results[SCALES[3]]["individual_us"]) + 1.0, "scaling: the bulk decision is not slower than %d individual decisions" % SCALES[3])
	var small_sel_us := float(results[SCALES[2]]["selection_us"]) / float(SCALES[2])
	var large_sel_us := float(results[SCALES[3]]["selection_us"]) / float(SCALES[3])
	check(large_sel_us <= small_sel_us * 3.0 + 5.0, "scaling: one selected bulk action stays near-linear (%.3f us -> %.3f us)" % [small_sel_us, large_sel_us])
	if not plgr.is_empty():
		if run_2048_scale(scratch, plgr).is_empty():
			quit(1)
			return
	for dialog in dialogs:
		root.remove_child(dialog)
		dialog.free()
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
