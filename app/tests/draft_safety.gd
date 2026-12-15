extends SceneTree

## Focused acceptance for SAIHANDOFF-17: UID-aware draft identity, deletion-aware
## three-way merge, draft-aware autosave payload and the first sculpt layer.

const Document := preload("res://core/map_document.gd")
const Studio := preload("res://nodes/node_studio.gd")
const Graph := preload("res://nodes/height_graph.gd")
const Store := preload("res://core/autosave_store.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Sculpt := preload("res://core/sculpt_layers.gd")
const ColorLayers := preload("res://core/color_layers.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const LayersPanel := preload("res://ui/layers_panel.gd")
const TopView := preload("res://render/top_view.gd")
const BrushPanel := preload("res://tools/brush_panel.gd")
const MaskClipboard := preload("res://core/mask_clipboard.gd")
const MaskThumbnail := preload("res://ui/mask_thumbnail.gd")

var failures := 0
var scratch := ""
var material_refresh_count := 0
var material_refresh_layer := -1
var material_refresh_region := Rect2i()


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _sculpt_snapshot_for_test(doc: Document) -> Array:
	var state: Array = []
	for layer in doc.sculpt_layers:
		state.append((layer as Dictionary).duplicate(true))
	return state


func preview_color_word(terrain: Terrain, colors: Dictionary, index: int) -> int:
	return int(colors.get(index, terrain.committed_material_value(Terrain.Layer.COLOR, index)))


func delta_at(doc: Document, index: int) -> float:
	for layer_v in doc.sculpt_layers:
		var layer: Dictionary = layer_v
		if (layer["deltas"] as Dictionary).has(index):
			return float((layer["deltas"] as Dictionary)[index])
	return 0.0


func watch_material_refresh(doc: Document) -> void:
	material_refresh_count = 0
	material_refresh_layer = -1
	material_refresh_region = Rect2i()
	if not doc.materials_changed.is_connected(_on_test_materials_changed):
		doc.materials_changed.connect(_on_test_materials_changed)


func unwatch_material_refresh(doc: Document) -> void:
	if doc.materials_changed.is_connected(_on_test_materials_changed):
		doc.materials_changed.disconnect(_on_test_materials_changed)


func _on_test_materials_changed(region: Rect2i, layer: int) -> void:
	material_refresh_count += 1
	material_refresh_layer = layer
	material_refresh_region = region


func copy_package(source: String, target: String) -> String:
	DirAccess.make_dir_recursive_absolute(target)
	var stem := source.get_file().get_basename().to_lower()
	for name in DirAccess.get_files_at(source.get_base_dir()):
		if name.to_lower().get_basename() != stem and name.to_lower() != stem + "_load.dds":
			continue
		var out := FileAccess.open(target.path_join(name), FileAccess.WRITE)
		out.store_buffer(FileAccess.get_file_as_bytes(source.get_base_dir().path_join(name)))
		out.close()
	return target.path_join(source.get_file())


func fresh_document(fixture: String, name: String) -> Document:
	var path := copy_package(fixture, scratch.path_join(name))
	var doc := Document.new()
	check(doc.open(path), "open fresh document " + name)
	return doc


func fresh_studio(doc: Document) -> Studio:
	var studio := Studio.new()
	root.add_child(studio)
	studio.begin(doc, Vector2i.ZERO)
	return studio


## Per-test wall time, printed only when BZMAG_PROFILE_TESTS is set. The suite is
## ~100 independent scenarios; without this the only signal is total runtime.
func run_timed(label: String, callable: Callable) -> void:
	var started := Time.get_ticks_msec()
	callable.call()
	if not OS.get_environment("BZMAG_PROFILE_TESTS").is_empty():
		print("TIME %6d ms  %s" % [Time.get_ticks_msec() - started, label])


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass the Brave BZN fixture and a scratch directory.")
		quit(2)
		return
	scratch = args[1]
	run_timed("test_draft_identity", Callable(self, "test_draft_identity").bind(args[0]))
	run_timed("test_deletion_merge", Callable(self, "test_deletion_merge").bind(args[0]))
	run_timed("test_conflict_resolution", Callable(self, "test_conflict_resolution").bind(args[0]))
	run_timed("test_autosave_draft", Callable(self, "test_autosave_draft").bind(args[0]))
	run_timed("test_sculpt", Callable(self, "test_sculpt").bind(args[0]))
	run_timed("test_sculpt_over_committed_edit", Callable(self, "test_sculpt_over_committed_edit").bind(args[0]))
	run_timed("test_sculpt_stroke_transaction", Callable(self, "test_sculpt_stroke_transaction").bind(args[0]))
	run_timed("test_native_export_composes_unbaked_sculpt", Callable(self, "test_native_export_composes_unbaked_sculpt").bind(args[0]))
	run_timed("test_sculpt_bake_preview_ownership", Callable(self, "test_sculpt_bake_preview_ownership").bind(args[0]))
	run_timed("test_recovery_pair_integrity", Callable(self, "test_recovery_pair_integrity").bind(args[0]))
	run_timed("test_active_edit_transaction_guard", Callable(self, "test_active_edit_transaction_guard").bind(args[0]))
	run_timed("test_sculpt_hold_painting", Callable(self, "test_sculpt_hold_painting").bind(args[0]))
	run_timed("test_strict_sculpt_payload_validation", Callable(self, "test_strict_sculpt_payload_validation").bind(args[0]))
	run_timed("test_sculpt_opacity_gestures", Callable(self, "test_sculpt_opacity_gestures").bind(args[0]))
	run_timed("test_live_sculpt_stroke_composition", Callable(self, "test_live_sculpt_stroke_composition").bind(args[0]))
	run_timed("test_sculpt_selection_is_navigation", Callable(self, "test_sculpt_selection_is_navigation").bind(args[0]))
	run_timed("test_sculpt_visibility_and_reorder_recompose", Callable(self, "test_sculpt_visibility_and_reorder_recompose").bind(args[0]))
	run_timed("test_sculpt_opacity_cancel_restores_preview", Callable(self, "test_sculpt_opacity_cancel_restores_preview").bind(args[0]))
	run_timed("test_active_sculpt_uid_serialization", Callable(self, "test_active_sculpt_uid_serialization").bind(args[0]))
	run_timed("test_color_layer_composition", Callable(self, "test_color_layer_composition").bind(args[0]))
	run_timed("test_color_layer_stroke_and_history", Callable(self, "test_color_layer_stroke_and_history").bind(args[0]))
	run_timed("test_color_layer_persistence", Callable(self, "test_color_layer_persistence").bind(args[0]))
	run_timed("test_color_layer_native_export", Callable(self, "test_color_layer_native_export").bind(args[0]))
	run_timed("test_color_layer_raw_validation", Callable(self, "test_color_layer_raw_validation").bind(args[0]))
	run_timed("test_color_empty_override_keeps_native_source", Callable(self, "test_color_empty_override_keeps_native_source").bind(args[0]))
	run_timed("test_color_live_stroke_keeps_other_layers", Callable(self, "test_color_live_stroke_keeps_other_layers").bind(args[0]))
	run_timed("test_color_opacity_gesture_lifecycle", Callable(self, "test_color_opacity_gesture_lifecycle").bind(args[0]))
	run_timed("test_color_opacity_foreign_preview_refusal", Callable(self, "test_color_opacity_foreign_preview_refusal").bind(args[0]))
	run_timed("test_color_opacity_zero_movement_ui", Callable(self, "test_color_opacity_zero_movement_ui").bind(args[0]))
	run_timed("test_color_empty_preview_repaints", Callable(self, "test_color_empty_preview_repaints").bind(args[0]))
	run_timed("test_color_empty_state_on_off_on", Callable(self, "test_color_empty_state_on_off_on").bind(args[0]))
	run_timed("test_color_opacity_zero_to_positive_recovery", Callable(self, "test_color_opacity_zero_to_positive_recovery").bind(args[0]))
	run_timed("test_color_preview_central_admission", Callable(self, "test_color_preview_central_admission").bind(args[0]))
	run_timed("test_color_coverage_contract", Callable(self, "test_color_coverage_contract").bind(args[0]))
	run_timed("test_color_mask_vertical_slice", Callable(self, "test_color_mask_vertical_slice").bind(args[0]))
	run_timed("test_color_mask_undo_integrity", Callable(self, "test_color_mask_undo_integrity").bind(args[0]))
	run_timed("test_color_stroke_coverage_strength", Callable(self, "test_color_stroke_coverage_strength").bind(args[0]))
	run_timed("test_mask_brush_panel_integration", Callable(self, "test_mask_brush_panel_integration").bind(args[0]))
	run_timed("test_mask_stroke_transaction_admission", Callable(self, "test_mask_stroke_transaction_admission").bind(args[0]))
	run_timed("test_sculpt_mask_vertical_slice", Callable(self, "test_sculpt_mask_vertical_slice").bind(args[0]))
	run_timed("test_sculpt_mask_stroke_admission", Callable(self, "test_sculpt_mask_stroke_admission").bind(args[0]))
	run_timed("test_sculpt_mask_live_composition", Callable(self, "test_sculpt_mask_live_composition").bind(args[0]))
	run_timed("test_sculpt_mask_empty_state_and_atomicity", Callable(self, "test_sculpt_mask_empty_state_and_atomicity").bind(args[0]))
	run_timed("test_sculpt_mask_brush_dispatch_and_owner", Callable(self, "test_sculpt_mask_brush_dispatch_and_owner").bind(args[0]))
	run_timed("test_sculpt_mask_history_keeps_composition", Callable(self, "test_sculpt_mask_history_keeps_composition").bind(args[0]))
	run_timed("test_sculpt_mask_two_region_continuity", Callable(self, "test_sculpt_mask_two_region_continuity").bind(args[0]))
	run_timed("test_sculpt_mask_pressure_oracles", Callable(self, "test_sculpt_mask_pressure_oracles").bind(args[0]))
	run_timed("test_sculpt_mask_strict_dab_validation", Callable(self, "test_sculpt_mask_strict_dab_validation").bind(args[0]))
	run_timed("test_empty_foreign_preview_admission", Callable(self, "test_empty_foreign_preview_admission").bind(args[0]))
	run_timed("test_sculpt_stroke_reentrancy", Callable(self, "test_sculpt_stroke_reentrancy").bind(args[0]))
	run_timed("test_empty_sculpt_color_preview_refusal", Callable(self, "test_empty_sculpt_color_preview_refusal").bind(args[0]))
	run_timed("test_empty_color_sculpt_opacity_refusal", Callable(self, "test_empty_color_sculpt_opacity_refusal").bind(args[0]))
	run_timed("test_empty_sculpt_color_opacity_refusal", Callable(self, "test_empty_sculpt_color_opacity_refusal").bind(args[0]))
	run_timed("test_color_mask_flow_oracles", Callable(self, "test_color_mask_flow_oracles").bind(args[0]))
	run_timed("test_mask_operations", Callable(self, "test_mask_operations").bind(args[0]))
	run_timed("test_mask_op_staged_gesture_admission", Callable(self, "test_mask_op_staged_gesture_admission").bind(args[0]))
	run_timed("test_mask_dab_noop_revision", Callable(self, "test_mask_dab_noop_revision").bind(args[0]))
	run_timed("test_mask_ops_undo_matrix", Callable(self, "test_mask_ops_undo_matrix").bind(args[0]))
	run_timed("test_mask_grayscale_visualization", Callable(self, "test_mask_grayscale_visualization").bind(args[0]))
	run_timed("test_mask_ops_persistence_export", Callable(self, "test_mask_ops_persistence_export").bind(args[0]))
	run_timed("test_mask_actions_ui_dispatch", Callable(self, "test_mask_actions_ui_dispatch").bind(args[0]))
	run_timed("test_grayscale_domain_ui_state", Callable(self, "test_grayscale_domain_ui_state").bind(args[0]))
	run_timed("test_grayscale_composed_transitions", Callable(self, "test_grayscale_composed_transitions").bind(args[0]))
	run_timed("test_grayscale_live_mask_edits", Callable(self, "test_grayscale_live_mask_edits").bind(args[0]))
	run_timed("test_grayscale_identity_and_removal", Callable(self, "test_grayscale_identity_and_removal").bind(args[0]))
	run_timed("test_grayscale_export_after_edits", Callable(self, "test_grayscale_export_after_edits").bind(args[0]))
	run_timed("test_grayscale_cancel_releases_context", Callable(self, "test_grayscale_cancel_releases_context").bind(args[0]))
	run_timed("test_grayscale_history_removes_displayed_mask", Callable(self, "test_grayscale_history_removes_displayed_mask").bind(args[0]))
	run_timed("test_top_view_grayscale_parity", Callable(self, "test_top_view_grayscale_parity").bind(args[0]))
	run_timed("test_grayscale_restore_snapshot_integrity", Callable(self, "test_grayscale_restore_snapshot_integrity").bind(args[0]))
	run_timed("test_grayscale_domain_switch_keeps_restore", Callable(self, "test_grayscale_domain_switch_keeps_restore").bind(args[0]))
	run_timed("test_native_stroke_logical_preview_admission", Callable(self, "test_native_stroke_logical_preview_admission").bind(args[0]))
	run_timed("test_cross_domain_gesture_admission", Callable(self, "test_cross_domain_gesture_admission").bind(args[0]))
	run_timed("test_sculpt_opacity_reentrant_begin", Callable(self, "test_sculpt_opacity_reentrant_begin").bind(args[0]))
	run_timed("test_selected_mask_workflow", Callable(self, "test_selected_mask_workflow").bind(args[0]))
	run_timed("test_duplicate_layer_uid_history", Callable(self, "test_duplicate_layer_uid_history").bind(args[0]))
	run_timed("test_document_gesture_serialization_guard", Callable(self, "test_document_gesture_serialization_guard").bind(args[0]))
	run_timed("test_paste_mask_into_unmasked_layer", Callable(self, "test_paste_mask_into_unmasked_layer").bind(args[0]))
	run_timed("test_clipboard_strict_schema", Callable(self, "test_clipboard_strict_schema").bind(args[0]))
	run_timed("test_sparse_thumbnail_coverage", Callable(self, "test_sparse_thumbnail_coverage").bind(args[0]))
	run_timed("test_procedural_uid_history", Callable(self, "test_procedural_uid_history").bind(args[0]))
	run_timed("test_mask_thumbnail_cache_lifecycle", Callable(self, "test_mask_thumbnail_cache_lifecycle").bind(args[0]))
	run_timed("test_staged_gesture_blocks_cross_domain_mutations", Callable(self, "test_staged_gesture_blocks_cross_domain_mutations").bind(args[0]))
	run_timed("test_failed_preview_preserves_owner", Callable(self, "test_failed_preview_preserves_owner").bind(args[0]))
	run_timed("test_slope_plane_propagates_admission", Callable(self, "test_slope_plane_propagates_admission").bind(args[0]))
	run_timed("test_node_bake_uid_history", Callable(self, "test_node_bake_uid_history").bind(args[0]))
	run_timed("test_t66_bake_admission_under_staged_opacity", Callable(self, "test_t66_bake_admission_under_staged_opacity").bind(args[0]))
	run_timed("test_t66_sculpt_bake_admission_under_staged_opacity", Callable(self, "test_t66_sculpt_bake_admission_under_staged_opacity").bind(args[0]))
	run_timed("test_t66_color_opacity_bake_admission", Callable(self, "test_t66_color_opacity_bake_admission").bind(args[0]))
	run_timed("test_t66_water_height_admission", Callable(self, "test_t66_water_height_admission").bind(args[0]))
	run_timed("test_t66_preview_owner_exactness", Callable(self, "test_t66_preview_owner_exactness").bind(args[0]))
	run_timed("test_t66_vrv_preview_determinism", Callable(self, "test_t66_vrv_preview_determinism").bind(args[0]))
	run_timed("test_t67_node_preview_ownership", Callable(self, "test_t67_node_preview_ownership").bind(args[0]))
	run_timed("test_t67_node_preview_bake_history", Callable(self, "test_t67_node_preview_bake_history").bind(args[0]))
	run_timed("test_t67_mask_presets", Callable(self, "test_t67_mask_presets").bind(args[0]))
	run_timed("test_t67_rectangle_mask_painting", Callable(self, "test_t67_rectangle_mask_painting").bind(args[0]))
	run_timed("test_t67_selection_preset_interaction", Callable(self, "test_t67_selection_preset_interaction").bind(args[0]))
	run_timed("test_t71_mask_selection_invariants", Callable(self, "test_t71_mask_selection_invariants").bind(args[0]))
	run_timed("test_t71_node_studio_foreign_preview", Callable(self, "test_t71_node_studio_foreign_preview").bind(args[0]))
	run_timed("test_t71_color_layers_without_sculpt", Callable(self, "test_t71_color_layers_without_sculpt").bind(args[0]))
	run_timed("test_t71_invalid_watr_companion", Callable(self, "test_t71_invalid_watr_companion").bind(args[0]))
	# These two tests suspend on process_frame; without awaiting them the whole
	# harness would quit before their post-await assertions ran.
	await test_t72_production_preset_gui(args[0])
	await test_t72_selection_gui_contract(args[0])
	await test_t74_preset_domain_integrity(args[0])
	await test_t74_preset_async_identity(args[0])
	await test_t74_preset_prompt_concurrency(args[0])
	await test_t74_preset_metadata_cache(args[0])
	await test_t74_selection_invert_admission(args[0])
	run_timed("test_t75_preset_record_integrity", Callable(self, "test_t75_preset_record_integrity").bind(args[0]))
	await test_t75_preset_stale_confirmation_gui(args[0])
	await test_t75_preset_async_library_scope(args[0])
	run_timed("test_t76_preset_atomic_mutations", Callable(self, "test_t76_preset_atomic_mutations").bind(args[0]))
	run_timed("test_t76_preset_identity_and_capacity", Callable(self, "test_t76_preset_identity_and_capacity").bind(args[0]))
	await test_t76_preset_multi_instance_refresh(args[0])
	print("FAILURES: %d" % failures)
	# Every fixture is a full package copy; the suite leaves ~3.3 GiB behind if
	# they are not released. The scratch directory is run-scoped and disposable,
	# and nothing after this point reads it.
	_cleanup_scratch()
	quit(0 if failures == 0 else 1)


## Removes the contents of the scratch directory (never the directory itself, so
## a caller that owns it still sees the path it passed in).
func _cleanup_scratch() -> void:
	if scratch.is_empty() or not DirAccess.dir_exists_absolute(scratch):
		return
	var handle := DirAccess.open(scratch)
	if handle == null:
		return
	for name in handle.get_directories():
		_remove_tree(scratch.path_join(name))
	for name in handle.get_files():
		DirAccess.remove_absolute(scratch.path_join(name))


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		DirAccess.remove_absolute(path)
		return
	var handle := DirAccess.open(path)
	if handle != null:
		for name in handle.get_directories():
			_remove_tree(path.path_join(name))
		for name in handle.get_files():
			DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func test_draft_identity(fixture: String) -> void:
	var doc := fresh_document(fixture, "identity")
	check(doc.add_procedural_layer(Graph.layer()) >= 0, "add second identical layer")
	var studio := fresh_studio(doc)
	studio.sync_from_document()
	check(not studio.has_uncommitted_draft(), "identical committed layers are not a draft")
	var first_uid := studio.working_uids[0]
	studio.selected = 0
	studio.move_layer(1)
	check(studio.working_uids[1] == first_uid and studio.has_uncommitted_draft(),
		"reordering identical layers arms draft through UID identity")
	var order := studio.working_uids.duplicate()
	studio.begin(doc, Vector2i.ZERO, 0)
	check(studio.working_uids == order and studio.has_uncommitted_draft(),
		"tab switch preserves reordered UID identity")
	check(studio.keep_layers(), "keep reordered draft")
	check(doc.layer_uids == order, "commit writes reordered UIDs into MapDocument")
	var path := scratch.path_join("identity.bzmag")
	var writer := Snapshots.new()
	check(writer.save_project(doc, path), "save BZMAG with persistent layer identities")
	var reopened := Document.new()
	check(reopened.open(path) and reopened.layer_uids == order,
		"save/reopen preserves layer identity metadata")
	check(reopened.layers == doc.layers, "save/reopen preserves layer contents")
	studio.discard_draft()
	studio.selected = 0
	studio.move_layer(1)
	studio.selected = 1
	studio.move_layer(-1)
	check(not studio.has_uncommitted_draft(), "reversing a UID-only reorder clears false dirty state")
	studio.queue_free()


func test_deletion_merge(fixture: String) -> void:
	var doc := fresh_document(fixture, "deletion")
	check(doc.add_procedural_layer(Graph.layer()) >= 0, "add layer B")
	var studio := fresh_studio(doc)
	studio.sync_from_document()
	var uid_b := studio.working_uids[1]
	studio.selected = 1
	studio.remove_layer()
	check(studio.has_uncommitted_draft() and studio.working_uids.size() == 1,
		"draft deletes layer B without touching committed stack")
	var addition := Graph.layer()
	addition["seed"] = 1234.0
	check(doc.add_procedural_layer(addition) >= 0, "externally add layer C")
	var retained_from_doc := doc.layer_uids.duplicate()
	var result := studio.sync_from_document()
	check(String(result.get("status", "")) == "merged", "merge succeeds after draft deletion plus external addition")
	check(studio.working_uids.find(uid_b) < 0, "draft deletion is not silently resurrected")
	check(studio.working_uids.size() == 2 and not studio.working.is_empty(), "merged stack has A and C")
	prints("MERGE_UIDS", studio.working_uids, "B", uid_b, "RETAINED", retained_from_doc)

	var seed_c := 0.0
	for i in studio.working_uids.size():
		if studio.working[i]["seed"] == 1234.0:
			seed_c = 1234.0
	check(is_equal_approx(seed_c, 1234.0), "independent external addition survives the merge")
	check(not studio.conflict_pending, "draft deletion plus unrelated addition is not a conflict")

	var doc2 := fresh_document(fixture, "deletion-edit")
	check(doc2.add_procedural_layer(Graph.layer()) >= 0, "add layer B in second fixture")
	var studio2 := fresh_studio(doc2)
	studio2.sync_from_document()
	studio2.selected = 1
	studio2.remove_layer()
	check(doc2.set_procedural_layer_opacity(0, 0.5), "external opacity edit on an unrelated layer")
	check(String(studio2.sync_from_document().get("status", "")) == "merged", "merge with unrelated opacity edit")
	check(is_equal_approx(float(studio2.working[0]["opacity"]), 0.5), "independent opacity edit survives draft deletion")

	var doc3 := fresh_document(fixture, "deletion-conflict")
	check(doc3.add_procedural_layer(Graph.layer()) >= 0, "add layer B in conflict fixture")
	var studio3 := fresh_studio(doc3)
	studio3.sync_from_document()
	studio3.selected = 1
	studio3.remove_layer()
	check(doc3.set_procedural_layer_opacity(1, 0.25), "external edit of the draft-deleted layer")
	check(String(studio3.sync_from_document().get("status", "")) == "conflict",
		"draft deletion plus external edit of the same layer raises conflict")
	check(studio3.conflict_pending and not studio3.build_conflict_diff().is_empty(),
		"conflict exposes a docked diff")
	studio.queue_free()
	studio2.queue_free()
	studio3.queue_free()


func test_conflict_resolution(fixture: String) -> void:
	var doc := fresh_document(fixture, "conflict-resolution")
	check(doc.add_procedural_layer(Graph.layer()) >= 0, "add layer B for resolution test")
	var studio := fresh_studio(doc)
	studio.sync_from_document()
	# Draft edits A seed and deletes B; external edits A opacity and deletes B too.
	studio.selected = 0
	studio.set_parameter("seed", 4321.0)
	var uid_a := studio.working_uids[0]
	var uid_b := studio.working_uids[1]
	studio.selected = 1
	studio.remove_layer()
	check(doc.set_procedural_layer_opacity(0, 0.3), "external independent opacity edit")
	check(doc.remove_procedural_layer(1), "external deletion of the same layer B")
	var status := String(studio.sync_from_document().get("status", ""))
	check(status == "merged", "both sides deleting B is not a conflict: " + status)
	var idx_a := studio.working_uids.find(uid_a)
	check(idx_a >= 0 and not studio.working_uids.has(uid_b), "independent deletion and edits preserved")
	check(is_equal_approx(float(studio.working[idx_a]["seed"]), 4321.0)
		and is_equal_approx(float(studio.working[idx_a]["opacity"]), 0.3),
		"draft edit and external edit coexist after merge")
	check(studio.keep_layers(), "keep merged draft commits in one step")
	studio.queue_free()


func test_autosave_draft(fixture: String) -> void:
	var doc := fresh_document(fixture, "autosave")
	var studio := fresh_studio(doc)
	studio.selected = 0
	studio.set_parameter("seed", 8080.0)
	check(studio.has_uncommitted_draft(), "autosave fixture has an uncommitted draft")
	var payload := {
		"revision": studio.draft_revision,
		"working": studio.working.duplicate(true),
		"workingUids": studio.working_uids.duplicate(),
		"baseLayers": studio.base_snapshot.duplicate(true),
		"baseUids": studio.base_uids.duplicate(),
		"baseLayerRevision": studio.base_layer_revision,
		"selected": studio.selected,
	}
	var root_dir := scratch.path_join("autosaves")
	var store := Store.new()
	var slot: String = store.publish(doc, root_dir, 3, payload)
	check(not slot.is_empty(), "publish committed slot with draft payload")
	var recovered: Dictionary = Store.read_draft(slot)
	check(not recovered.is_empty() and int(recovered.get("schema", 0)) == Store.DRAFT_SCHEMA,
		"recovery draft is a separate validated record")
	var inner: Dictionary = recovered.get("draft", {})
	var restored_work_uids: Array[int] = []
	for uid in (inner.get("workingUids", []) as Array):
		restored_work_uids.append(int(uid))
	var restored_base_uids: Array[int] = []
	for uid in (inner.get("baseUids", []) as Array):
		restored_base_uids.append(int(uid))
	check(restored_work_uids == studio.working_uids and restored_base_uids == studio.base_uids,
		"draft payload records base and draft UID identity")
	var good := slot
	store.failure = "crash"
	studio.set_parameter("seed", 9090.0)
	var payload2 := payload.duplicate(true)
	payload2["working"] = studio.working.duplicate(true)
	check(store.publish(doc, root_dir, 3, payload2).is_empty(), "injected crash stops publication")
	check(Store.latest(Store.project_dir(root_dir, doc.package.source_path)) == good,
		"crash leaves the last good committed slot intact")
	store.failure = ""
	studio.queue_free()


func test_sculpt(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt")
	var terrain := doc.package.terrain
	var original := terrain.encode(doc.edits)
	check(doc.add_sculpt_layer() == 0, "create first sculpt layer")
	check(doc.sculpt_dab(Vector2(512.0, 512.0), 32.0, 20.0), "sculpt dab records sparse delta")
	var layer: Dictionary = doc.sculpt_layers[0]
	check((layer["deltas"] as Dictionary).size() > 0, "sparse delta has records")
	check(doc.edits.is_empty() and terrain.encode(doc.edits) == original,
		"native TER stays byte-identical before Bake")
	check(doc.sculpt_preview() and doc.has_preview(), "sculpt preview composes without committing")
	var preview_index := -1
	var sculpt_deltas: Dictionary = (doc.sculpt_layers[0] as Dictionary)["deltas"]
	for index: int in sculpt_deltas:
		preview_index = index
		break
	var base_sample := doc.base_heights[preview_index]
	var expected := snappedf(base_sample + float(sculpt_deltas[preview_index]), doc.package.granularity)
	check(preview_index >= 0 and is_equal_approx(float(doc.preview_after[preview_index]), expected),
		"preview changes composed height")
	var preview_value := float(doc.preview_after[preview_index])
	doc.clear_preview()
	check(doc.set_sculpt_layer_enabled(0, false), "disable sculpt layer")
	check(not doc.sculpt_preview(), "disabled layer has no previewable result")
	check(doc.set_sculpt_layer_enabled(0, true), "enable sculpt layer")
	check(doc.set_sculpt_layer_opacity(0, 0.5), "set sculpt layer opacity")
	check(doc.sculpt_preview(), "opacity preview composes")
	var half := float(doc.preview_after[preview_index])
	check(absf(half - base_sample) <= absf(float(sculpt_deltas[preview_index]) * 0.5) + doc.package.granularity * 1.5,
		"opacity halves composed delta")
	doc.clear_preview()
	check(doc.set_sculpt_layer_opacity(0, 1.0), "restore full opacity")
	check(doc.sculpt_preview(), "armed full-opacity sculpt preview")
	var export_writer := Snapshots.new()
	check(not export_writer.export_native(doc, scratch.path_join("sculpt-preview")),
		"native export refuses an unbaked sculpt preview")
	check(doc.bake_sculpt_layers(), "bake sculpt layer")
	check(not doc.edits.is_empty() and doc.sculpt_layers.is_empty(), "bake flattens deltas into native edits")
	check(terrain.encode(doc.edits) != original, "baked TER bytes differ from source")
	doc.undo()
	check(doc.edits.is_empty() and terrain.encode(doc.edits) == original, "one undo restores original TER")
	doc.redo()
	check(not doc.edits.is_empty(), "redo restores baked TER")
	var sculpt_bzmag := scratch.path_join("sculpt.bzmag")
	var writer := Snapshots.new()
	# Save before bake to prove sparse records persist in the editor project.
	var fresh := fresh_document(fixture, "sculpt-persist")
	fresh.add_sculpt_layer()
	fresh.sculpt_dab(Vector2(400.0, 400.0), 24.0, 15.0)
	check(writer.save_project(fresh, sculpt_bzmag), "save BZMAG with sculpt layer metadata")
	var reopened := Document.new()
	check(reopened.open(sculpt_bzmag) and reopened.sculpt_layers.size() == 1,
		"reopen restores sculpt layer record")
	var restored: Dictionary = reopened.sculpt_layers[0]
	check((restored["deltas"] as Dictionary).size() > 0 and reopened.edits.is_empty(),
		"reopened sculpt deltas stay non-destructive")
	check(Sculpt.validate_stack(reopened.sculpt_layers, reopened.package.terrain.heights.size()),
		"restored sculpt deltas validate")


## A sculpt layer must compose over the committed document revision, not the
## original TER: a prior +50 m brush edit under a +delta layer survives preview
## and Bake.
func test_sculpt_over_committed_edit(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-committed")
	check(doc.add_sculpt_layer() == 0, "create sculpt layer over committed edit")
	check(doc.sculpt_dab(Vector2(256.0, 256.0), 16.0, 20.0), "sculpt dab for committed-base test")
	var deltas: Dictionary = (doc.sculpt_layers[0] as Dictionary)["deltas"]
	var index := -1
	for key: int in deltas:
		index = key
		break
	check(index >= 0, "committed-base test found a sculpt delta")
	var delta := float(deltas[index])
	var committed := doc.base_heights[index] + 50.0
	doc.set_height(index, committed)
	check(doc.sculpt_preview(), "preview composes over committed edit")
	var composed := float(doc.preview_after.get(index, -1.0))
	check(absf(composed - (committed + delta)) <= doc.package.granularity,
		"preview preserves committed height under sculpt delta")
	check(doc.bake_sculpt_layers(), "bake sculpt over committed edit")
	check(absf(doc.package.terrain.heights[index] - (committed + delta)) <= doc.package.granularity,
		"bake preserves committed height under sculpt delta")
	doc.undo()
	check(is_equal_approx(doc.package.terrain.heights[index], committed),
		"undo restores committed height")
	doc.redo()
	check(absf(doc.package.terrain.heights[index] - (committed + delta)) <= doc.package.granularity,
		"redo restores composed height")


## One continuous sculpt stroke is one Undo entry, however many dabs and
## mirrored passes it contains. Cancelling a stroke records nothing.
func test_sculpt_stroke_transaction(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-stroke")
	check(doc.add_sculpt_layer() == 0, "stroke test creates sculpt layer")
	var start := doc.undo_stack.size()
	check(doc.sculpt_dab(Vector2(200.0, 200.0), 12.0, 20.0), "single dab commits")
	check(doc.undo_stack.size() == start + 1, "one dab creates one Undo entry")
	doc.undo()
	check(doc.undo_stack.size() == start, "single dab undo")
	doc.redo()
	check(doc.undo_stack.size() == start + 1, "single dab redo")

	var many := fresh_document(fixture, "sculpt-stroke-many")
	check(many.add_sculpt_layer() == 0, "many-dab stroke creates sculpt layer")
	start = many.undo_stack.size()
	check(many.begin_sculpt_stroke(), "begin stroke")
	for i in range(50):
		check(many.sculpt_dab(Vector2(120.0 + i * 2.0, 120.0), 8.0, 20.0), "stroke dab")
	check(many.end_sculpt_stroke(), "commit stroke")
	check(many.undo_stack.size() == start + 1, "50 dabs create one Undo entry")
	many.undo()
	check((many.sculpt_layers[0] as Dictionary)["deltas"].is_empty(), "stroke undo clears all deltas")
	many.redo()
	check(not (many.sculpt_layers[0] as Dictionary)["deltas"].is_empty(), "stroke redo restores all deltas")

	var cancelled := fresh_document(fixture, "sculpt-stroke-cancel")
	check(cancelled.add_sculpt_layer() == 0, "cancel stroke creates sculpt layer")
	start = cancelled.undo_stack.size()
	check(cancelled.begin_sculpt_stroke(), "begin cancelled stroke")
	for i in range(10):
		check(cancelled.sculpt_dab(Vector2(140.0 + i * 2.0, 140.0), 8.0, 20.0), "cancel stroke dab")
	cancelled.cancel_sculpt_stroke()
	check(cancelled.undo_stack.size() == start, "cancelled stroke records no Undo entry")
	check((cancelled.sculpt_layers[0] as Dictionary)["deltas"].is_empty(), "cancelled stroke restores prior deltas")
	check(not cancelled.sculpt_stroke_active, "cancelled stroke clears active flag")

	var noop := fresh_document(fixture, "sculpt-stroke-noop")
	check(noop.add_sculpt_layer() == 0, "no-op stroke creates sculpt layer")
	start = noop.undo_stack.size()
	check(noop.begin_sculpt_stroke(), "begin no-op stroke")
	check(noop.sculpt_dab(Vector2(120.0, 120.0), 8.0, 0.0), "zero-amount dab is no-op")
	check(noop.end_sculpt_stroke(), "commit no-op stroke")
	check(noop.undo_stack.size() == start, "no-op stroke records no Undo entry")


## Native export composes enabled sculpt deltas into staging without baking
## the document or creating an Undo entry (SAIHANDOFF-18 P0-3).
func test_native_export_composes_unbaked_sculpt(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-export")
	check(doc.add_sculpt_layer() == 0, "export test creates sculpt layer")
	check(doc.sculpt_dab(Vector2(256.0, 256.0), 16.0, 20.0), "export test records sculpt delta")
	var deltas: Dictionary = (doc.sculpt_layers[0] as Dictionary)["deltas"]
	var index := -1
	for key: int in deltas:
		index = key
		break
	check(index >= 0, "export test found sculpt delta")
	var expected := doc.base_heights[index] + float(deltas[index])
	var writer := Snapshots.new()
	var target := scratch.path_join("sculpt-composed-export")
	check(writer.export_native(doc, target), "native export composes unbaked sculpt layer")
	check(doc.sculpt_layers.size() == 1 and doc.edits.is_empty(), "export leaves document layers unchanged")
	var reimported := Package.new()
	check(reimported.open(target.path_join(doc.package.source_path.get_file())), "composed export reimports")
	var ter_path := target.path_join(doc.package.terrain_name.to_upper())
	check(FileAccess.file_exists(ter_path), "composed export has TER file")
	var ter := Terrain.new()
	check(ter.decode(FileAccess.get_file_as_bytes(ter_path)), "composed TER decodes")
	check(is_equal_approx(ter.heights[index], expected), "composed TER contains sculpt delta")


## Sculpt Bake accepts only a Sculpt-owned preview for the current document
## and stack revision. Cross-tool, stale and modified-layer previews are refused
## without consuming them or clearing sculpt layers.
func test_sculpt_bake_preview_ownership(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-owner")
	check(doc.add_sculpt_layer() == 0, "owner test creates sculpt layer")
	check(doc.sculpt_dab(Vector2(200.0, 200.0), 16.0, 20.0), "owner test records delta")
	check(doc.sculpt_preview(), "sculpt preview owns preview")
	var index := -1
	for key: int in doc.preview_after:
		index = key
		break
	check(index >= 0 and doc.preview_owner == "sculpt", "preview owner is sculpt")
	check(doc.bake_sculpt_layers(), "owned sculpt preview bakes")
	check(doc.sculpt_layers.is_empty(), "owned bake clears layers")

	var cross := fresh_document(fixture, "sculpt-owner-cross")
	check(cross.add_sculpt_layer() == 0, "cross-tool test creates sculpt layer")
	check(cross.sculpt_dab(Vector2(200.0, 200.0), 16.0, 20.0), "cross-tool test records delta")
	check(cross.preview_slope_plane(Vector2i(200, 200), 32.0, 300.0, Vector2(0.02, 0.0)), "slope preview created")
	check(cross.has_preview() and cross.preview_owner != "sculpt", "slope preview is not sculpt-owned")
	var undo_before := cross.undo_stack.size()
	check(not cross.bake_sculpt_layers(), "cross-tool bake refused")
	check(cross.sculpt_layers.size() == 1 and cross.undo_stack.size() == undo_before, "refused bake preserves layers and history")
	check(not cross.sculpt_preview(), "sculpt preview is refused while a foreign preview owns the surface")
	check(cross.has_preview() and cross.preview_owner != "sculpt", "refused sculpt preview keeps the foreign owner intact")
	# Undo is never silently refused under a foreign preview: it clears the
	# preview and applies the history step.
	cross.clear_preview()
	cross.begin_stroke()
	cross.dab(Vector2(300.0, 300.0), 16.0, 10.0)
	cross.end_stroke()
	var edits_after_stroke := cross.edits.duplicate()
	check(cross.preview_slope_plane(Vector2i(200, 200), 32.0, 300.0, Vector2(0.02, 0.0)), "foreign slope preview recreated")
	var undo_depth := cross.undo_stack.size()
	cross.undo()
	check(cross.edits != edits_after_stroke and cross.undo_stack.size() == undo_depth - 1,
		"undo under a foreign preview clears it and applies the history step")
	check(not cross.has_preview(), "undo clears the foreign preview")

	var stale := fresh_document(fixture, "sculpt-owner-stale")
	check(stale.add_sculpt_layer() == 0, "stale test creates sculpt layer")
	check(stale.sculpt_dab(Vector2(200.0, 200.0), 16.0, 20.0), "stale test records delta")
	check(stale.sculpt_preview(), "stale test creates sculpt preview")
	check(stale.set_sculpt_layer_opacity(0, 0.5), "sculpt layer modified after preview")
	check(stale.preview_sculpt_revision == stale.sculpt_revision,
		"layer mutation recomposes the sculpt-owned preview revision")
	check(stale.bake_sculpt_layers(), "recomposed sculpt preview bakes after layer change")


## Recovery sidecars are bound to the exact committed slot by SHA256, and a
## content fingerprint replaces the session-local revision as durable identity.
func test_recovery_pair_integrity(fixture: String) -> void:
	var doc := fresh_document(fixture, "recovery-pair")
	var studio := fresh_studio(doc)
	studio.selected = 0
	studio.set_parameter("seed", 7070.0)
	var payload := {
		"revision": studio.draft_revision,
		"working": studio.working.duplicate(true),
		"workingUids": studio.working_uids.duplicate(),
		"baseLayers": studio.base_snapshot.duplicate(true),
		"baseUids": studio.base_uids.duplicate(),
		"baseLayerRevision": studio.base_layer_revision,
		"selected": studio.selected,
	}
	var root := scratch.path_join("recovery-autosaves")
	var store := Store.new()
	var slot := store.publish(doc, root, 2, payload)
	check(not slot.is_empty(), "recovery pair publishes slot")
	var draft := Store.read_draft(slot)
	check(not draft.is_empty(), "recovery pair reads sidecar")
	check(String(draft.get("slotSha256", "")) == FileAccess.get_sha256(slot),
		"sidecar carries exact slot SHA256")
	var fingerprint := String(draft.get("baseFingerprint", ""))
	check(not fingerprint.is_empty() and fingerprint == Store.base_stack_fingerprint(doc),
		"sidecar carries content-based base fingerprint")
	# A sidecar whose binding was rewritten must not be offered for this slot.
	var path := slot + Store.DRAFT_SUFFIX
	var bytes := FileAccess.get_file_as_string(path)
	var broken := JSON.parse_string(bytes) as Dictionary
	broken["slotSha256"] = "0".repeat(64)
	var write := FileAccess.open(path, FileAccess.WRITE)
	write.store_string(JSON.stringify(broken))
	write.close()
	check(Store.read_draft(slot).is_empty(), "mismatched sidecar binding is rejected")
	studio.queue_free()


## Every operation that serializes a document must refuse while a brush or
## drag transaction is unfinished, and work normally after commit.
func test_active_edit_transaction_guard(fixture: String) -> void:
	var doc := fresh_document(fixture, "txn-guard")
	check(doc.add_sculpt_layer() == 0, "guard test creates sculpt layer")
	check(doc.begin_sculpt_stroke(), "begin stroke for guard test")
	check(doc.sculpt_dab(Vector2(240.0, 240.0), 12.0, 20.0), "staged dab for guard test")
	check(doc.has_active_edit_transaction(), "stroke is an active edit transaction")
	var writer := Snapshots.new()
	check(not writer.save_project(doc, scratch.path_join("txn-guard.bzmag")),
		"save refuses during active stroke")
	check(not writer.export_native(doc, scratch.path_join("txn-guard-export")),
		"export refuses during active stroke")
	var store := Store.new()
	check(store.publish(doc, scratch.path_join("txn-autosave"), 2).is_empty(),
		"autosave defers during active stroke")
	var undo_len := doc.undo_stack.size()
	doc.undo()
	check(doc.undo_stack.size() == undo_len, "undo refuses during active stroke")
	check(doc.end_sculpt_stroke(), "commit stroke")
	check(not doc.has_active_edit_transaction(), "transaction cleared after commit")
	check(writer.save_project(doc, scratch.path_join("txn-guard.bzmag")),
		"save succeeds after commit")
	check(writer.export_native(doc, scratch.path_join("txn-guard-export")),
		"export succeeds after commit")


## Hold painting feeds the same sculpt stroke transaction, so repeated ticks
## stay one Undo and use the hold pressure scale without touching native TER.
func test_sculpt_hold_painting(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-hold")
	check(doc.add_sculpt_layer() == 0, "hold test creates sculpt layer")
	var start := doc.undo_stack.size()
	check(doc.begin_sculpt_stroke(), "begin hold stroke")
	var original_ter := doc.package.terrain.encode(doc.edits)
	for _i in range(20):
		check(doc.sculpt_dab(Vector2(300.0, 300.0), 16.0, 40.0 * 0.15), "hold dab")
	check(doc.end_sculpt_stroke(), "commit hold stroke")
	check(doc.undo_stack.size() == start + 1, "hold ticks create one Undo entry")
	check(not doc.sculpt_layers.is_empty() and (doc.sculpt_layers[0] as Dictionary)["deltas"].size() > 0,
		"hold ticks accumulate sculpt deltas")
	check(doc.package.terrain.encode(doc.edits) == original_ter, "hold painting leaves native TER untouched")
	doc.undo()
	check((doc.sculpt_layers[0] as Dictionary)["deltas"].is_empty(), "hold undo clears deltas")


## Corrupt saved sculpt records are refused at raw validation; they must never
## be normalized into a different valid sample or layer.
func test_strict_sculpt_payload_validation(fixture: String) -> void:
	var valid := Sculpt.layer(1)
	valid["deltas"] = {12: 5.0}
	check(Sculpt.validate_raw_record(valid, 1024), "valid raw sculpt record accepted")
	for bad_key in ["oops", "-1", "1.5", "01"]:
		var rec := Sculpt.layer(1)
		rec["deltas"] = {bad_key: 5.0}
		check(not Sculpt.validate_raw_record(rec, 1024), "reject non-canonical key: " + String(bad_key))
	var out_of_range := Sculpt.layer(1)
	out_of_range["deltas"] = {2000: 5.0}
	check(not Sculpt.validate_raw_record(out_of_range, 1024), "reject out-of-range sample")
	var nan_delta := Sculpt.layer(1)
	nan_delta["deltas"] = {12: NAN}
	check(not Sculpt.validate_raw_record(nan_delta, 1024), "reject NaN delta")
	var inf_delta := Sculpt.layer(1)
	inf_delta["deltas"] = {12: INF}
	check(not Sculpt.validate_raw_record(inf_delta, 1024), "reject infinite delta")
	var huge := Sculpt.layer(1)
	huge["deltas"] = {12: Sculpt.MAX_ABS_DELTA + 1.0}
	check(not Sculpt.validate_raw_record(huge, 1024), "reject excessive delta")
	var bad_opacity := Sculpt.layer(1)
	bad_opacity["opacity"] = 2.5
	check(not Sculpt.validate_raw_record(bad_opacity, 1024), "reject out-of-range opacity")
	var string_uid := Sculpt.layer(1)
	string_uid["uid"] = "1"
	check(not Sculpt.validate_raw_record(string_uid, 1024), "reject string UID")
	var duplicate_uids := [Sculpt.layer(1), Sculpt.layer(1)]
	check(not Sculpt.validate_stack_raw(duplicate_uids, 1024), "reject duplicate layer UID")
	var integral_uid := Sculpt.layer(1)
	integral_uid["uid"] = 1.0
	check(Sculpt.validate_raw_record(integral_uid, 1024), "accept integral float UID representation")
	for bad_uid in [1.5, 0.0, -1.0, NAN, INF, -INF, 9007199254740993.0, 1e30]:
		var rec := Sculpt.layer(1)
		rec["uid"] = bad_uid
		check(not Sculpt.validate_raw_record(rec, 1024), "reject invalid UID: " + str(bad_uid))
	var canonical_duplicates := [Sculpt.layer(1), integral_uid]
	check(not Sculpt.validate_stack_raw(canonical_duplicates, 1024), "reject duplicate UID after canonicalization")


## T-46: opacity gestures stage preview and commit exactly one Undo entry.
func test_sculpt_opacity_gestures(fixture: String) -> void:
	var doc := fresh_document(fixture, "opacity-gesture")
	check(doc.add_sculpt_layer() == 0, "opacity gesture creates sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 16.0, 20.0), "opacity gesture paints a delta")
	var deltas: Dictionary = (doc.sculpt_layers[0] as Dictionary)["deltas"]
	var index := -1
	for key: int in deltas:
		index = key
		break
	check(index >= 0, "opacity gesture found composed sample")
	var uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	var base := doc.base_heights[index]
	var start_undo := doc.undo_stack.size()
	check(doc.begin_sculpt_opacity_preview(0), "begin opacity gesture")
	for i in range(20):
		var v := 0.05 * float(i + 1)
		check(doc.preview_sculpt_layer_opacity(uid, v), "preview opacity %.2f" % v)
	check(doc.undo_stack.size() == start_undo, "opacity preview creates no Undo entries")
	check(doc.has_preview() and doc.preview_owner == "sculpt", "opacity preview owns sculpt surface")
	var previewed := float(doc.preview_after.get(index, -1.0))
	check(absf(previewed - (base + float(deltas[index]) * 0.95)) <= doc.package.granularity * 2.0,
		"opacity preview changes visible surface")
	check(is_equal_approx(float((doc.sculpt_layers[0] as Dictionary)["opacity"]), 1.0),
		"opacity preview does not mutate committed layer")
	check(doc.commit_sculpt_opacity_preview(uid, 0.35), "commit opacity gesture")
	check(doc.undo_stack.size() == start_undo + 1, "commit creates exactly one Undo entry")
	check(is_equal_approx(float((doc.sculpt_layers[0] as Dictionary)["opacity"]), 0.35), "committed opacity stored")
	doc.undo()
	check(is_equal_approx(float((doc.sculpt_layers[0] as Dictionary)["opacity"]), 1.0), "undo restores opacity")
	doc.redo()
	check(is_equal_approx(float((doc.sculpt_layers[0] as Dictionary)["opacity"]), 0.35), "redo restores opacity")

	var cancelled := fresh_document(fixture, "opacity-cancel")
	cancelled.add_sculpt_layer()
	cancelled.sculpt_dab(Vector2(220.0, 220.0), 16.0, 20.0)
	var cancel_uid := int((cancelled.sculpt_layers[0] as Dictionary)["uid"])
	var cancel_undo := cancelled.undo_stack.size()
	check(cancelled.begin_sculpt_opacity_preview(0), "begin cancelled opacity gesture")
	check(cancelled.preview_sculpt_layer_opacity(cancel_uid, 0.25), "preview cancelled opacity")
	cancelled.cancel_sculpt_opacity_preview()
	check(cancelled.undo_stack.size() == cancel_undo, "cancelled opacity creates no Undo")
	check(is_equal_approx(float((cancelled.sculpt_layers[0] as Dictionary)["opacity"]), 1.0), "cancelled opacity restores committed value")
	check(not cancelled.has_preview(), "cancelled opacity clears preview")


## T-46: dabs compose visible heights during the stroke with one Undo at end.
func test_live_sculpt_stroke_composition(fixture: String) -> void:
	var doc := fresh_document(fixture, "live-stroke")
	check(doc.add_sculpt_layer() == 0, "live stroke creates sculpt layer")
	var start_undo := doc.undo_stack.size()
	check(doc.begin_sculpt_stroke(), "begin live stroke")
	check(doc.sculpt_dab(Vector2(256.0, 256.0), 20.0, 30.0), "live stroke first dab")
	check(doc.has_preview() and doc.preview_owner == "sculpt", "first dab composes sculpt-owned preview")
	var deltas: Dictionary = (doc.sculpt_layers[0] as Dictionary)["deltas"]
	var index := -1
	for key: int in deltas:
		index = key
		break
	check(index >= 0 and absf(float(doc.preview_after.get(index, 0.0)) - (doc.base_heights[index] + float(deltas[index]))) <= doc.package.granularity,
		"first dab visible height matches export composition")
	check(doc.edits.is_empty(), "live preview leaves committed terrain untouched")
	check(doc.undo_stack.size() == start_undo, "live dabs add no Undo entries")
	check(doc.sculpt_dab(Vector2(260.0, 256.0), 20.0, 30.0), "live stroke second dab")
	check(doc.preview_after.size() > deltas.size() / 2, "second dab extends composed region")
	var last_visible := float(doc.preview_after.get(index, 0.0))
	var expected := doc.export_heights()
	check(absf(last_visible - float(expected.get(index, 0.0))) <= doc.package.granularity * 2.0,
		"live visible height matches native export composition")
	check(doc.end_sculpt_stroke(), "commit live stroke")
	check(doc.undo_stack.size() == start_undo + 1, "live stroke creates one Undo")
	check(not doc.has_preview(), "document-level commit clears live preview so export is allowed")
	check(doc.sculpt_preview() and doc.has_preview(), "editor recomposes final preview after commit")
	check(absf(float(doc.preview_after.get(index, 0.0)) - float(expected.get(index, 0.0))) <= doc.package.granularity * 2.0,
		"final composed preview matches native export")
	doc.undo()
	check(not doc.has_preview(), "undo clears stale sculpt preview")


## T-46: selecting a sculpt layer is navigation, not a terrain edit.
func test_sculpt_selection_is_navigation(fixture: String) -> void:
	var doc := fresh_document(fixture, "selection-nav")
	check(doc.add_sculpt_layer() == 0, "create layer A")
	check(doc.sculpt_dab(Vector2(180.0, 180.0), 12.0, 15.0), "paint layer A")
	check(doc.add_sculpt_layer() == 1, "create layer B")
	var before_stack := doc.undo_stack.size()
	var before_revision := doc.edit_revision
	var before_sculpt_revision := doc.sculpt_revision
	var before_layers := doc.sculpt_layers.duplicate(true)
	var uid_b := int((doc.sculpt_layers[1] as Dictionary)["uid"])
	check(doc.set_active_sculpt_layer(1), "select layer B")
	check(doc.undo_stack.size() == before_stack, "selection adds no Undo")
	check(doc.edit_revision == before_revision, "selection does not dirty document")
	check(doc.sculpt_revision == before_sculpt_revision, "selection does not bump sculpt revision")
	check(doc.sculpt_layers == before_layers, "selection leaves layer content unchanged")
	check(doc.active_sculpt_uid == uid_b, "selection updates active UID")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 12.0, 15.0), "paint targets selected layer B")
	check(not (doc.sculpt_layers[1] as Dictionary)["deltas"].is_empty(), "selected layer B receives deltas")


## T-46: any validated sculpt layer mutation must leave the viewport showing
## the same composite Native Export would produce, with the preview still
## owned by sculpt and no extra Undo entries.
func test_sculpt_visibility_and_reorder_recompose(fixture: String) -> void:
	var doc := fresh_document(fixture, "visibility-recompose")
	check(doc.add_sculpt_layer() == 0, "visibility test creates layer A")
	check(doc.sculpt_dab(Vector2(180.0, 180.0), 12.0, 25.0), "paint layer A")
	check(doc.add_sculpt_layer() == 1, "visibility test creates layer B")
	check(doc.sculpt_dab(Vector2(260.0, 260.0), 12.0, 25.0), "paint layer B")
	check(doc.sculpt_preview(), "compose both sculpt layers")
	var sample_a := -1
	var sample_b := -1
	for key: int in (doc.sculpt_layers[0] as Dictionary)["deltas"]:
		if not (doc.sculpt_layers[1] as Dictionary)["deltas"].has(key):
			sample_a = key
			break
	for key: int in (doc.sculpt_layers[1] as Dictionary)["deltas"]:
		if not (doc.sculpt_layers[0] as Dictionary)["deltas"].has(key):
			sample_b = key
			break
	check(sample_a >= 0 and sample_b >= 0 and sample_a != sample_b, "distinct dab samples found")
	var full_a := float(doc.preview_after.get(sample_a, -1.0))
	var full_b := float(doc.preview_after.get(sample_b, -1.0))
	var expected_a := float(doc.export_heights().get(sample_a, -1.0))
	var expected_b := float(doc.export_heights().get(sample_b, -1.0))
	check(absf(full_a - expected_a) <= doc.package.granularity * 2.0 and absf(full_b - expected_b) <= doc.package.granularity * 2.0,
		"initial sculpt preview matches native export")
	var undo_before := doc.undo_stack.size()
	check(doc.set_sculpt_layer_enabled(1, false), "disable layer B under preview")
	check(doc.has_preview() and doc.preview_owner == "sculpt", "visibility keeps sculpt-owned preview")
	check(doc.undo_stack.size() == undo_before + 1, "visibility creates one Undo")
	check(absf(float(doc.preview_after.get(sample_a, -1.0)) - full_a) <= doc.package.granularity * 2.0,
		"layer A stays visible after B is disabled")
	check(not doc.preview_after.has(sample_b) and absf(doc.package.terrain.heights[sample_b] - doc.base_heights[sample_b]) <= doc.package.granularity * 2.0,
		"hidden layer B is removed from the visible surface")
	var export_hidden := doc.export_heights()
	check(absf(float(doc.preview_after.get(sample_a, -1.0)) - float(export_hidden.get(sample_a, -1.0))) <= doc.package.granularity * 2.0,
		"visibility preview agrees with native export")
	check(doc.set_sculpt_layer_enabled(1, true), "re-enable layer B")
	check(absf(float(doc.preview_after.get(sample_b, -1.0)) - full_b) <= doc.package.granularity * 2.0,
		"re-enabled layer B returns to the visible surface")

	var order := fresh_document(fixture, "reorder-recompose")
	check(order.add_sculpt_layer() == 0, "reorder test creates layer A")
	check(order.sculpt_dab(Vector2(240.0, 240.0), 14.0, 25.0), "reorder paints layer A")
	check(order.add_sculpt_layer() == 1, "reorder test creates layer B")
	check(order.sculpt_dab(Vector2(244.0, 244.0), 14.0, 25.0), "reorder paints layer B")
	check(order.set_sculpt_layer_opacity(0, 0.25), "reorder sets opacity where order matters")
	check(order.sculpt_preview(), "reorder composes both layers")
	var overlap := -1
	for key: int in (order.sculpt_layers[0] as Dictionary)["deltas"]:
		if (order.sculpt_layers[1] as Dictionary)["deltas"].has(key):
			overlap = key
			break
	check(overlap >= 0, "reorder test found an overlapping sample")
	# Force a near-limit committed height so the order of clamped deltas matters.
	var limit := mini(int(order.MAX_EDITOR_ABS_HEIGHT), int(order.package.granularity * 32000.0))
	order.set_height(overlap, float(limit - 1))
	(order.sculpt_layers[0] as Dictionary)["deltas"][overlap] = 10.0
	(order.sculpt_layers[1] as Dictionary)["deltas"][overlap] = -10.0
	check(order.sculpt_preview(), "near-limit reorder preview composes")
	var before_reorder := float(order.preview_after.get(overlap, -1.0))
	var active_before := order.active_sculpt_uid
	undo_before = order.undo_stack.size()
	check(order.move_sculpt_layer(0, 1), "reorder sculpt layers")
	check(order.active_sculpt_uid == active_before, "reorder preserves active UID")
	check(order.undo_stack.size() == undo_before + 1, "reorder creates one Undo")
	check(order.has_preview() and order.preview_owner == "sculpt", "reorder keeps sculpt-owned preview")
	check(not is_equal_approx(float(order.preview_after.get(overlap, -1.0)), before_reorder),
		"near-limit overlapping heights change when order changes")
	var reordered_export := order.export_heights()
	check(absf(float(order.preview_after.get(overlap, -1.0)) - float(reordered_export.get(overlap, -1.0))) <= order.package.granularity * 2.0,
		"reordered preview matches native export")

	var foreign := fresh_document(fixture, "visibility-foreign-preview")
	check(foreign.add_sculpt_layer() == 0, "foreign preview test creates sculpt layer")
	check(foreign.sculpt_dab(Vector2(200.0, 200.0), 12.0, 20.0), "foreign preview test paints delta")
	check(foreign.preview_slope_plane(Vector2i(200, 200), 32.0, 300.0, Vector2(0.02, 0.0)), "slope owns preview")
	check(foreign.set_sculpt_layer_enabled(0, false), "visibility toggle succeeds under foreign preview")
	check(foreign.preview_owner != "sculpt", "visibility toggle does not steal foreign preview")


## T-46: cancelling an opacity gesture returns to the surface that was visible
## before the gesture, not to the committed terrain.
func test_sculpt_opacity_cancel_restores_preview(fixture: String) -> void:
	var doc := fresh_document(fixture, "opacity-cancel-restore")
	check(doc.add_sculpt_layer() == 0, "opacity cancel test creates layer A")
	check(doc.sculpt_dab(Vector2(180.0, 180.0), 12.0, 25.0), "opacity cancel paints layer A")
	check(doc.add_sculpt_layer() == 1, "opacity cancel test creates layer B")
	check(doc.sculpt_dab(Vector2(270.0, 270.0), 12.0, 25.0), "opacity cancel paints layer B")
	check(doc.sculpt_preview(), "compose prior sculpt preview")
	var sample := -1
	for key: int in (doc.sculpt_layers[1] as Dictionary)["deltas"]:
		if not (doc.sculpt_layers[0] as Dictionary)["deltas"].has(key):
			sample = key
			break
	check(sample >= 0, "opacity cancel found layer B delta")
	var prior := float(doc.preview_after.get(sample, -1.0))
	var uid_b := int((doc.sculpt_layers[1] as Dictionary)["uid"])
	var undo_before := doc.undo_stack.size()
	check(doc.begin_sculpt_opacity_preview(1), "begin opacity gesture on layer B")
	check(doc.preview_sculpt_layer_opacity(uid_b, 0.2), "stage reduced opacity")
	check(absf(float(doc.preview_after.get(sample, -1.0)) - prior) > doc.package.granularity * 0.5,
		"staged opacity changes the visible surface")
	doc.cancel_sculpt_opacity_preview(uid_b)
	check(doc.undo_stack.size() == undo_before, "opacity cancel adds no Undo")
	check(is_equal_approx(float((doc.sculpt_layers[1] as Dictionary)["opacity"]), 1.0), "opacity cancel preserves committed value")
	check(doc.has_preview() and doc.preview_owner == "sculpt", "opacity cancel restores sculpt preview")
	check(absf(float(doc.preview_after.get(sample, -1.0)) - prior) <= doc.package.granularity * 2.0,
		"opacity cancel restores the previous visible composite")

	var none := fresh_document(fixture, "opacity-cancel-none")
	check(none.add_sculpt_layer() == 0, "no prior preview test creates layer")
	check(none.sculpt_dab(Vector2(200.0, 200.0), 12.0, 20.0), "no prior preview paints delta")
	check(none.begin_sculpt_opacity_preview(0), "begin opacity without prior preview")
	check(none.preview_sculpt_layer_opacity(int((none.sculpt_layers[0] as Dictionary)["uid"]), 0.4), "stage opacity without prior preview")
	none.cancel_sculpt_opacity_preview()
	check(not none.has_preview(), "cancel without prior preview clears staged surface")


## T-46: activeSculptUid is editor selection metadata, but a serialized value
## must still be either a valid integral existing UID or an explicit sentinel.
func test_active_sculpt_uid_serialization(fixture: String) -> void:
	var doc := fresh_document(fixture, "active-uid-source")
	check(doc.add_sculpt_layer() == 0, "active UID test creates sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 12.0, 20.0), "active UID test paints delta")
	var writer := Snapshots.new()
	var source := scratch.path_join("active-uid.bzmag")
	check(writer.save_project(doc, source), "save source project for UID validation")
	var raw := JSON.parse_string(FileAccess.get_file_as_string(source)) as Dictionary
	var uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])

	var cases := [
		{"label": "integral int", "value": uid, "accept": true, "expected": uid},
		{"label": "integral float", "value": float(uid), "accept": true, "expected": uid},
		{"label": "missing field", "value": "missing", "accept": true, "expected": uid},
		{"label": "null sentinel", "value": null, "accept": true, "expected": -1},
		{"label": "minus one sentinel", "value": -1, "accept": true, "expected": -1},
		{"label": "fractional", "value": 1.5, "accept": false, "expected": -1},
		{"label": "string", "value": "oops", "accept": false, "expected": -1},
		{"label": "unknown UID", "value": uid + 99, "accept": false, "expected": -1},
		{"label": "zero UID", "value": 0, "accept": false, "expected": -1},
	]
	for item: Dictionary in cases:
		var payload := raw.duplicate(true)
		var value: Variant = item["value"]
		if value is String and String(value) == "missing":
			payload.erase("activeSculptUid")
		else:
			payload["activeSculptUid"] = value
		var case_path := scratch.path_join("uid-case.bzmag")
		var out := FileAccess.open(case_path, FileAccess.WRITE)
		out.store_string(JSON.stringify(payload))
		out.close()
		var reopened := Document.new()
		var ok := reopened.open(case_path)
		check(ok == bool(item["accept"]), "activeSculptUid " + String(item["label"]))
		if ok:
			check(reopened.active_sculpt_uid == int(item["expected"]),
				"activeSculptUid expected value for " + String(item["label"]))
	var legacy := raw.duplicate(true)
	legacy.erase("sculptLayers")
	legacy.erase("activeSculptUid")
	var legacy_path := scratch.path_join("uid-legacy.bzmag")
	var legacy_out := FileAccess.open(legacy_path, FileAccess.WRITE)
	legacy_out.store_string(JSON.stringify(legacy))
	legacy_out.close()
	var legacy_doc := Document.new()
	check(legacy_doc.open(legacy_path) and legacy_doc.active_sculpt_uid == -1,
		"legacy BZMAG without sculpt selection opens")


## T-47: deterministic non-destructive color composition, stroke transactions,
## persistence and native export. Native TER and committed color_edits stay
## untouched; export writes exactly what the composited preview shows.
func test_color_layer_composition(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-composition")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	var source := terrain.source_material_value(Terrain.Layer.COLOR, sample)
	terrain.color_edits[sample] = 0x204060

	var a := ColorLayers.layer(1)
	a["opacity"] = 0.5
	a["samples"] = {sample: {"rgb": 0xff0000, "coverage": 1.0}}
	var b := ColorLayers.layer(2)
	b["opacity"] = 0.5
	b["samples"] = {sample: {"rgb": 0x0000ff, "coverage": 1.0}}
	var stack := [a, b]
	var expected_ab := ColorLayers.blend_word(ColorLayers.blend_word(0x204060, 0xff0000, 0.5), 0x0000ff, 0.5)
	check(ColorLayers.compose_word(source, terrain.color_edits, stack, sample) == expected_ab,
		"two overlapping layers blend in stack order")
	b["enabled"] = false
	check(ColorLayers.compose_word(source, terrain.color_edits, stack, sample) == ColorLayers.blend_word(0x204060, 0xff0000, 0.5),
		"disabled layer falls back to committed RGB plus earlier layers")
	a["enabled"] = false
	b["enabled"] = true
	check(ColorLayers.compose_word(source, terrain.color_edits, stack, sample) == ColorLayers.blend_word(0x204060, 0x0000ff, 0.5),
		"reorder changes overlap result")
	a["enabled"] = true
	b["enabled"] = true
	stack = [b, a]
	var expected_ba := ColorLayers.blend_word(ColorLayers.blend_word(0x204060, 0x0000ff, 0.5), 0xff0000, 0.5)
	check(ColorLayers.compose_word(source, terrain.color_edits, stack, sample) == expected_ba,
		"reordered layers produce the documented order")
	check(expected_ba != expected_ab, "overlapping red and blue are order sensitive")
	a["opacity"] = 0.0
	check(ColorLayers.compose_word(source, terrain.color_edits, [a], sample) == 0x204060,
		"zero opacity shows committed RGB, not original source RGB")
	a["opacity"] = 1.0
	a["samples"][sample]["coverage"] = 0.5
	check(ColorLayers.compose_word(source, terrain.color_edits, [a], sample) == ColorLayers.blend_word(0x204060, 0xff0000, 0.5),
		"partial coverage blends with committed RGB")
	var again := ColorLayers.compose_word(source, terrain.color_edits, [a], sample)
	check(again == ColorLayers.compose_word(source, terrain.color_edits, [a], sample),
		"same composition input gives byte-identical output")
	var opaque := ColorLayers.layer(3)
	opaque["samples"] = {sample: {"rgb": 0xffffff, "coverage": 1.0}}
	check(ColorLayers.compose_word(source, {}, [opaque], sample) == 0xffffff,
		"opaque white layer yields exact 24-bit RGB word")


func test_color_layer_stroke_and_history(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-stroke")
	check(doc.color_layers.is_empty(), "new document has no color layers")
	var committed_before: Dictionary = doc.package.terrain.color_edits.duplicate(true)
	check(doc.add_color_layer() == 0, "add first color layer")
	var uid := int((doc.color_layers[0] as Dictionary)["uid"])
	check(doc.active_color_uid == uid, "new color layer becomes active")
	var undo_before := doc.undo_stack.size()
	check(doc.begin_color_stroke(), "begin color stroke")
	for i in range(3):
		check(doc.color_dab(Vector2(200.0 + i, 200.0), 6.0, 0xff8800, Document.BrushShape.CIRCLE, 1.0),
			"color dab %d" % i)
	check(doc.color_stroke_active, "color stroke stays active across dabs")
	check(doc.undo_stack.size() == undo_before, "no Undo during color stroke")
	check(doc.end_color_stroke(), "commit color stroke")
	check(doc.undo_stack.size() == undo_before + 1, "one continuous stroke equals one Undo")
	check((doc.color_layers[0] as Dictionary)["samples"].size() > 0, "stroke stores sparse RGB samples")
	check(doc.package.terrain.color_edits == committed_before, "color stroke never mutates committed native RGB")
	check(doc.has_preview() and doc.preview_owner == "color", "color stroke leaves composed preview active")
	doc.undo()
	check((doc.color_layers[0] as Dictionary)["samples"].is_empty(), "Undo removes the color stroke")
	doc.redo()
	check(not (doc.color_layers[0] as Dictionary)["samples"].is_empty(), "Redo restores the color stroke")
	var undo_after_redo := doc.undo_stack.size()
	var before_cancel: Dictionary = (doc.color_layers[0] as Dictionary)["samples"].duplicate(true)
	check(doc.begin_color_stroke(), "begin cancel probe")
	doc.color_dab(Vector2(240.0, 240.0), 6.0, 0x00ff00)
	check((doc.color_layers[0] as Dictionary)["samples"] != before_cancel, "cancel probe changed samples")
	doc.cancel_color_stroke()
	check((doc.color_layers[0] as Dictionary)["samples"] == before_cancel,
		"cancel restores exact sparse samples")
	check(doc.undo_stack.size() == undo_after_redo, "cancel creates no Undo")
	check(doc.package.terrain.color_edits == committed_before, "cancel never touches committed native RGB")
	var added := doc.add_color_layer()
	check(added == 1, "add second color layer")
	check(doc.move_color_layer(1, 0), "reorder color layers")
	check(doc.set_color_layer_enabled(0, false), "toggle color layer visibility")
	check(doc.set_color_layer_opacity(0, 0.35), "change color layer opacity")
	check(doc.rename_color_layer(1, "Wash"), "rename color layer")
	check(doc.color_layers.size() == 2, "color layer stack preserved")


func test_color_layer_persistence(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-persist")
	doc.add_color_layer()
	doc.color_dab(Vector2(300.0, 300.0), 10.0, 0x33aaff)
	doc.set_color_layer_opacity(0, 0.6)
	doc.rename_color_layer(0, "Blue Wash")
	var writer := Snapshots.new()
	var target := scratch.path_join("color-layer.bzmag")
	check(writer.save_project(doc, target), "save BZMAG with color layers")
	var reopened := Document.new()
	check(reopened.open(target), "reopen BZMAG with color layers")
	check(reopened.color_layers.size() == 1, "color layer count survives save/reopen")
	var restored: Dictionary = reopened.color_layers[0]
	check(String(restored["name"]) == "Blue Wash", "color layer name survives save/reopen")
	check(is_equal_approx(float(restored["opacity"]), 0.6), "color layer opacity survives save/reopen")
	check((restored["samples"] as Dictionary).size() > 0, "color layer sparse samples survive save/reopen")
	check(reopened.active_color_uid == doc.active_color_uid, "active color UID survives save/reopen")
	check(reopened.export_colors() == doc.export_colors(), "composed RGB survives BZMAG reopen")
	var legacy := JSON.parse_string(FileAccess.get_file_as_string(target)) as Dictionary
	legacy.erase("colorLayers")
	legacy.erase("activeColorUid")
	var legacy_path := scratch.path_join("color-legacy.bzmag")
	var legacy_out := FileAccess.open(legacy_path, FileAccess.WRITE)
	legacy_out.store_string(JSON.stringify(legacy))
	legacy_out.close()
	var legacy_doc := Document.new()
	check(legacy_doc.open(legacy_path) and legacy_doc.color_layers.is_empty(), "legacy BZMAG opens with empty color stack")


func test_color_layer_native_export(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-export")
	var terrain: Terrain = doc.package.terrain
	var sample := 210 * terrain.dimensions.x + 210
	terrain.color_edits[sample] = 0x204060
	doc.add_color_layer()
	var layer_data: Dictionary = doc.color_layers[0]
	layer_data["samples"] = {sample: {"rgb": 0xff0000, "coverage": 1.0}}
	layer_data["opacity"] = 0.5
	var expected := ColorLayers.blend_word(0x204060, 0xff0000, 0.5)
	var export_colors := doc.export_colors()
	check(export_colors.get(sample, -1) == expected, "export_colors contains composed RGB")
	check(terrain.color_edits[sample] == 0x204060, "export composition never mutates committed color edits")
	var writer := Snapshots.new()
	var target := scratch.path_join("color-native")
	check(writer.export_native(doc, target), "native export succeeds with unbaked color layer")
	var reimport := Package.new()
	check(reimport.open(target.path_join(doc.package.source_path.get_file())), "color export reimports")
	check(reimport.terrain.material_value(Terrain.Layer.COLOR, sample) == expected,
		"exported native TER contains composed RGB without Bake")
	check(expected != terrain.color_edits[sample],
		"negative check: exported TER differs from committed color while layer is active")
	check(terrain.source_material_value(Terrain.Layer.COLOR, sample) != expected,
		"negative check: exported TER differs from original source color")


func test_color_layer_raw_validation(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-validation")
	var terrain: Terrain = doc.package.terrain
	var valid := ColorLayers.layer(1)
	valid["samples"] = {12: {"rgb": 0x112233, "coverage": 1.0}}
	check(ColorLayers.validate_raw_record(valid, terrain.heights.size()), "valid color record accepted")
	var cases := [
		{"label": "fractional uid", "value": 1.5, "field": "uid"},
		{"label": "zero uid", "value": 0, "field": "uid"},
		{"label": "negative uid", "value": -1, "field": "uid"},
		{"label": "non-finite opacity", "value": NAN, "field": "opacity"},
		{"label": "oversized opacity", "value": 1.5, "field": "opacity"},
	]
	for item: Dictionary in cases:
		var bad := valid.duplicate(true)
		bad[String(item["field"])] = item["value"]
		check(not ColorLayers.validate_raw_record(bad, terrain.heights.size()),
			"raw validation rejects " + String(item["label"]))
	var bad_key := valid.duplicate(true)
	bad_key["samples"] = {"oops": {"rgb": 0x112233, "coverage": 1.0}}
	check(not ColorLayers.validate_raw_record(bad_key, terrain.heights.size()), "raw validation rejects non-canonical sample key")
	var bad_rgb := valid.duplicate(true)
	bad_rgb["samples"] = {12: {"rgb": 0x1000000, "coverage": 1.0}}
	check(not ColorLayers.validate_raw_record(bad_rgb, terrain.heights.size()), "raw validation rejects RGB beyond 24-bit")
	var bad_coverage := valid.duplicate(true)
	bad_coverage["samples"] = {12: {"rgb": 0x112233, "coverage": 0.0}}
	check(not ColorLayers.validate_raw_record(bad_coverage, terrain.heights.size()), "raw validation rejects zero coverage")
	var duplicate := ColorLayers.layer(2)
	check(not ColorLayers.validate_stack_raw([valid, duplicate, duplicate], terrain.heights.size()),
		"duplicate color UIDs rejected")


## P0 regression: empty composed override is not "no override". A Color Layer
## that cancels a committed native edit must export native source RGB while the
## committed edit and BZMAG layer remain intact.
func test_color_empty_override_keeps_native_source(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-empty-override")
	var terrain: Terrain = doc.package.terrain
	var sample := 210 * terrain.dimensions.x + 210
	var source := terrain.source_material_value(Terrain.Layer.COLOR, sample)
	var committed := source ^ 0xffffff
	if committed == source:
		committed = (source + 1) & 0xffffff
	terrain.color_edits[sample] = committed
	check(doc.add_color_layer() == 0, "add layer for empty-override probe")
	var layer_data: Dictionary = doc.color_layers[0]
	layer_data["samples"] = {sample: {"rgb": source, "coverage": 1.0}}
	layer_data["opacity"] = 1.0
	check(doc.export_colors().is_empty(), "composed override is empty when layer returns sample to source")
	check(terrain.color_edits[sample] == committed, "committed native RGB stays unchanged before export")
	var writer := Snapshots.new()
	var target := scratch.path_join("color-empty-override-export")
	check(writer.export_native(doc, target), "native export succeeds with empty composed override: " + writer.error)
	var reimport := Package.new()
	check(reimport.open(target.path_join(doc.package.source_path.get_file())), "empty-override export reimports")
	check(reimport.terrain.material_value(Terrain.Layer.COLOR, sample) == source,
		"empty composed override exports source RGB, not committed edit")
	check(terrain.color_edits[sample] == committed, "export does not mutate committed native RGB")
	check(doc.color_layers.size() == 1 and (doc.color_layers[0] as Dictionary)["samples"].has(sample),
		"BZMAG color layer survives empty-override export")
	var undo_before := doc.undo_stack.size()
	doc.undo()
	doc.redo()
	check(doc.undo_stack.size() == undo_before, "export does not add Undo history")
	unwatch_material_refresh(doc)


## P0 regression: a new dab must merge into the existing composed preview, not
## replace it with only the current stroke's touched samples.
func test_color_live_stroke_keeps_other_layers(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-live-cumulative")
	var terrain: Terrain = doc.package.terrain
	var a := 200 * terrain.dimensions.x + 200
	var b := 260 * terrain.dimensions.x + 260
	var c := 320 * terrain.dimensions.x + 320
	check(doc.add_color_layer() == 0, "add layer for first committed stroke")
	check(doc.color_dab(Vector2(200.0, 200.0), 3.0, 0xff0000, Document.BrushShape.CIRCLE, 1.0),
		"commit first colored region")
	check(doc.add_color_layer() == 1, "add layer for second committed stroke")
	check(doc.color_dab(Vector2(260.0, 260.0), 3.0, 0x0000ff, Document.BrushShape.CIRCLE, 1.0),
		"commit second colored region")
	var preview: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(preview.has(a) and preview.has(b), "both committed regions are in the composed preview")
	check(doc.begin_color_stroke(), "begin third color stroke")
	check(doc.color_dab(Vector2(320.0, 320.0), 3.0, 0x00ff00, Document.BrushShape.CIRCLE, 1.0),
		"dab third region while stroke active")
	var live: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(live.has(a) and live.has(b) and live.has(c),
		"live dab preserves previously composed samples A and B while adding C")
	check(doc.end_color_stroke(), "end third stroke")
	check(not doc.color_stroke_active and not doc._color_live_preview, "stroke cleanup clears live preview flag")
	unwatch_material_refresh(doc)


## P0 regression: every Color Opacity gesture closes its document preview. The
## zero-movement terminal case is simulated by cancel_color_opacity_preview,
## which is what the SliderField gesture_ended handler now calls.
func test_color_opacity_gesture_lifecycle(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-opacity-gesture")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "add layer for opacity gesture")
	var uid := int((doc.color_layers[0] as Dictionary)["uid"])
	(doc.color_layers[0] as Dictionary)["samples"] = {sample: {"rgb": 0xff8800, "coverage": 1.0}}
	check(doc.color_preview(), "color preview active before opacity gesture")
	var undo_before := doc.undo_stack.size()
	check(doc.begin_color_opacity_preview(0), "begin color opacity gesture")
	check(doc.preview_color_layer_opacity(uid, 0.4), "preview lower opacity")
	check(doc._color_opacity_preview_uid == uid, "gesture tracked in document")
	doc.cancel_color_opacity_preview(uid)
	check(doc._color_opacity_preview_uid == -1, "zero-movement cancel clears gesture UID")
	check(doc.undo_stack.size() == undo_before, "cancel adds no Undo")
	check(terrain.material_previews.has(Terrain.Layer.COLOR), "cancel restores composed color preview")
	check(doc.begin_color_opacity_preview(0), "begin committed opacity gesture")
	check(doc.preview_color_layer_opacity(uid, 0.25), "preview new opacity")
	check(doc.commit_color_opacity_preview(uid, 0.25), "commit opacity")
	check(doc._color_opacity_preview_uid == -1, "commit clears gesture UID")
	check(doc.undo_stack.size() == undo_before + 1, "one opacity commit equals one Undo")
	check(is_equal_approx(float((doc.color_layers[0] as Dictionary)["opacity"]), 0.25),
		"committed opacity value applied")
	var before_noop := doc.undo_stack.size()
	check(doc.begin_color_opacity_preview(0), "begin no-op opacity gesture")
	check(doc.commit_color_opacity_preview(uid, 0.25), "no-op commit succeeds")
	check(doc.undo_stack.size() == before_noop, "no-op opacity adds no Undo")
	check(doc._color_opacity_preview_uid == -1, "no-op gesture still clears UID")
	unwatch_material_refresh(doc)


## P0 regression: Color Opacity must not adopt a foreign preview owner.
func test_color_opacity_foreign_preview_refusal(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-opacity-ownership")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "add layer for foreign-preview probe")
	var uid := int((doc.color_layers[0] as Dictionary)["uid"])
	var stage_heights := {sample: terrain.heights[sample] + 0.5}
	check(doc.show_preview(stage_heights, {}, "slope"), "foreign slope preview active")
	var before_owner := doc.preview_owner
	var before_preview: Dictionary = terrain.material_previews.duplicate(true)
	check(not doc.begin_color_opacity_preview(0), "foreign preview refuses color opacity gesture")
	check(doc._color_opacity_preview_uid == -1, "refused gesture leaves no UID armed")
	check(doc.preview_owner == before_owner, "refused gesture keeps foreign preview owner")
	check(terrain.material_previews == before_preview, "refused gesture leaves foreign preview data unchanged")
	check(not doc.preview_color_layer_opacity(uid, 0.5), "previewing without a gesture is refused")
	check(doc.preview_owner == before_owner and terrain.material_previews == before_preview,
		"refused preview change leaves foreign data untouched")
	doc.clear_preview()
	check(doc.preview_owner.is_empty(), "foreign preview cleanup succeeds")
	check(doc.begin_color_opacity_preview(0), "color opacity gesture allowed after foreign preview cleared")
	doc.cancel_color_opacity_preview(uid)
	check(doc._color_opacity_preview_uid == -1, "gesture cleanup after refusal")
	unwatch_material_refresh(doc)


## P0 regression: zero-movement Color Opacity gesture on the real panel closes
## the document preview via gesture_ended, not only via commit/cancel callbacks.
func test_color_opacity_zero_movement_ui(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-opacity-zero-ui")
	var sample := 200 * doc.package.terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "add layer for zero-movement gesture")
	var uid := int((doc.color_layers[0] as Dictionary)["uid"])
	;(doc.color_layers[0] as Dictionary)["samples"] = {sample: {"rgb": 0xff8800, "coverage": 1.0}}
	check(doc.color_preview(), "color preview active before zero-movement gesture")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	var slider = panel.get("color_opacity")
	slider.gesture_started.emit(float((doc.color_layers[0] as Dictionary)["opacity"]))
	check(doc._color_opacity_preview_uid == uid, "UI gesture arms document preview")
	slider.gesture_ended.emit(true)
	check(doc._color_opacity_preview_uid == -1, "zero-movement UI gesture clears document UID")
	check(not bool(panel.get("_color_opacity_gesture_active")), "zero-movement UI gesture clears panel flag")
	panel.queue_free()
	unwatch_material_refresh(doc)


## P0 regression: clearing the last color preview entry must still repaint the
## renderer region instead of changing the Dictionary only.
func test_color_empty_preview_repaints(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-empty-preview-repaint")
	var terrain: Terrain = doc.package.terrain
	var sample := 210 * terrain.dimensions.x + 210
	var source := terrain.source_material_value(Terrain.Layer.COLOR, sample)
	check(doc.add_color_layer() == 0, "add layer for empty-preview probe")
	var layer_data: Dictionary = doc.color_layers[0]
	layer_data["samples"] = {sample: {"rgb": source ^ 0xffffff, "coverage": 1.0}}
	check(doc.color_preview(), "non-empty color preview established")
	check(terrain.material_previews.has(Terrain.Layer.COLOR), "color preview entry present")
	watch_material_refresh(doc)
	layer_data["samples"] = {sample: {"rgb": source, "coverage": 1.0}}
	check(doc.color_preview(), "empty composed color preview is a valid state")
	check(terrain.material_previews.get(Terrain.Layer.COLOR, {}).is_empty(),
		"empty color preview removes material preview entry")
	check(material_refresh_count > 0 and material_refresh_layer == Terrain.Layer.COLOR,
		"empty color preview emits a COLOR material refresh")
	check(material_refresh_region.has_point(terrain.sample_at(sample)),
		"empty color preview repaints the previously tinted sample")
	unwatch_material_refresh(doc)


## T-48 P0: an empty composition is still an active Color compositing context.
func test_color_empty_state_on_off_on(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-empty-on-off-on")
	var terrain: Terrain = doc.package.terrain
	var sample := 210 * terrain.dimensions.x + 210
	var source := terrain.source_material_value(Terrain.Layer.COLOR, sample)
	check(doc.add_color_layer() == 0, "add layer for ON/OFF/ON")
	var layer_data: Dictionary = doc.color_layers[0]
	layer_data["samples"] = {sample: {"rgb": source ^ 0xffffff, "coverage": 1.0}}
	check(doc.color_preview(), "initial color preview visible")
	var preview: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(preview.has(sample), "initial composed RGB visible")
	check(doc.set_color_layer_enabled(0, false), "disable only color layer")
	check(terrain.material_previews.get(Terrain.Layer.COLOR, {}).is_empty(), "empty composition is valid")
	check(doc.set_color_layer_enabled(0, true), "re-enable color layer")
	preview = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(preview.has(sample) and preview[sample] == (source ^ 0xffffff),
		"ON/OFF/ON restores exact composed RGB without manual preview")
	doc.clear_preview()
	var writer := Snapshots.new()
	var target := scratch.path_join("color-on-off-on-export")
	check(writer.export_native(doc, target), "native export after ON/OFF/ON: " + writer.error)
	var reimport := Package.new()
	var reimport_ok := reimport.open(target.path_join(doc.package.source_path.get_file()))
	check(reimport_ok, "ON/OFF/ON export reimports")
	if reimport_ok:
		check(reimport.terrain.material_value(Terrain.Layer.COLOR, sample) == (source ^ 0xffffff),
			"native export matches restored viewport RGB")
	check(doc.color_preview(), "restored color preview after export")
	var undo_before := doc.undo_stack.size()
	doc.undo()
	doc.redo()
	check(doc.undo_stack.size() == undo_before, "ON/OFF/ON adds no extra Undo")


## T-48 P1: opacity recovery from an empty composition.
func test_color_opacity_zero_to_positive_recovery(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-opacity-zero-recovery")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	var source := terrain.source_material_value(Terrain.Layer.COLOR, sample)
	check(doc.add_color_layer() == 0, "add layer for opacity recovery")
	var uid := int((doc.color_layers[0] as Dictionary)["uid"])
	(doc.color_layers[0] as Dictionary)["samples"] = {sample: {"rgb": source ^ 0xffffff, "coverage": 1.0}}
	check(doc.set_color_layer_opacity(0, 0.0), "set opacity to zero")
	check(doc.color_preview(), "empty zero-opacity preview is valid")
	check(terrain.material_previews.get(Terrain.Layer.COLOR, {}).is_empty(), "zero opacity has no material entries")
	check(doc.begin_color_opacity_preview(0), "begin opacity recovery gesture")
	check(doc.preview_color_layer_opacity(uid, 0.75), "live preview at 75%")
	var live: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(live.has(sample), "live drag restores composed RGB")
	check(doc.commit_color_opacity_preview(uid, 0.75), "commit opacity recovery")
	check(is_equal_approx(float((doc.color_layers[0] as Dictionary)["opacity"]), 0.75),
		"75% opacity committed")
	var preview: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(preview.has(sample), "commit keeps composed RGB visible")
	var export_colors := doc.export_colors()
	check(export_colors.get(sample, -1) == preview[sample], "export matches restored preview")
	doc.undo()
	check(is_equal_approx(float((doc.color_layers[0] as Dictionary)["opacity"]), 0.0),
		"undo restores zero opacity")
	check(terrain.material_previews.get(Terrain.Layer.COLOR, {}).is_empty(),
		"undo restores empty composition")
	doc.redo()
	check(is_equal_approx(float((doc.color_layers[0] as Dictionary)["opacity"]), 0.75),
		"redo restores 75% opacity")
	check((terrain.material_previews.get(Terrain.Layer.COLOR, {}) as Dictionary).has(sample),
		"redo restores visible RGB")


## T-48 P1: centralized Color preview admission must refuse a foreign owner.
func test_color_preview_central_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-preview-admission")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "add layer for admission probe")
	(doc.color_layers[0] as Dictionary)["samples"] = {sample: {"rgb": 0xff8800, "coverage": 1.0}}
	var foreign_heights := {sample: terrain.heights[sample] + 0.5}
	check(doc.show_preview(foreign_heights, {}, "slope"), "foreign slope preview active")
	var owner_before := doc.preview_owner
	var preview_before: Dictionary = terrain.material_previews.duplicate(true)
	check(not doc.color_preview(), "color_preview refuses foreign owner")
	check(not doc.show_color_preview({sample: 0xff0000}), "direct show_color_preview refuses foreign owner")
	check(doc.preview_owner == owner_before, "foreign owner unchanged")
	check(terrain.material_previews == preview_before, "foreign preview bytes unchanged")
	check(doc.preview_before.has(sample) and doc.preview_after.has(sample), "foreign height preview unchanged")
	doc.clear_preview()
	check(doc.color_preview(), "color preview allowed after foreign cleanup")
	unwatch_material_refresh(doc)


## T-48 P1: in-stroke coverage keeps the strongest dab while RGB comes from the
## latest dab; a new stroke replaces coverage.
func test_color_coverage_contract(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-coverage-contract")
	check(doc.add_color_layer() == 0, "add layer for coverage probe")
	check(doc.begin_color_stroke(), "begin first coverage stroke")
	check(doc.color_dab(Vector2(200.0, 200.0), 6.0, 0xff0000, Document.BrushShape.CIRCLE, 1.0),
		"strong red dab")
	check(doc.color_dab(Vector2(200.0, 200.0), 1.0, 0x0000ff, Document.BrushShape.CIRCLE, 1.0),
		"weak blue dab")
	var sample := 200 * doc.package.terrain.dimensions.x + 200
	var samples: Dictionary = (doc.color_layers[0] as Dictionary)["samples"]
	check(samples.has(sample), "coverage probe sample painted")
	check(int((samples[sample] as Dictionary)["rgb"]) == 0x0000ff, "latest RGB wins in stroke")
	var strong_coverage := float((samples[sample] as Dictionary)["coverage"])
	check(strong_coverage > 0.0, "coverage stored")
	check(doc.end_color_stroke(), "commit first coverage stroke")
	check(doc.begin_color_stroke(), "begin second coverage stroke")
	check(doc.color_dab(Vector2(200.0, 200.0), 1.0, 0x00ff00, Document.BrushShape.CIRCLE, 0.3),
		"weak green dab in new stroke")
	samples = (doc.color_layers[0] as Dictionary)["samples"]
	check(int((samples[sample] as Dictionary)["rgb"]) == 0x00ff00, "new stroke replaces RGB")
	check(float((samples[sample] as Dictionary)["coverage"]) < strong_coverage,
		"new stroke replaces coverage instead of inheriting old maximum")
	check(doc.end_color_stroke(), "commit second coverage stroke")


## T-48 first Color Mask vertical slice: sparse strength, preview, export,
## BZMAG persistence and one Undo per mask stroke.
func test_color_mask_vertical_slice(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-mask-slice")
	var terrain: Terrain = doc.package.terrain
	var sample := 230 * terrain.dimensions.x + 230
	var source := terrain.source_material_value(Terrain.Layer.COLOR, sample)
	var painted := source ^ 0xffffff
	check(doc.add_color_layer() == 0, "add masked color layer")
	var layer_data: Dictionary = doc.color_layers[0]
	layer_data["samples"] = {sample: {"rgb": painted, "coverage": 1.0}}
	check(doc.color_preview(), "color visible before mask")
	check((terrain.material_previews.get(Terrain.Layer.COLOR, {}) as Dictionary).get(sample, -1) == painted,
		"unmasked color visible")
	var undo_before := doc.undo_stack.size()
	check(doc.add_color_mask(0, 0.0), "add default-zero mask")
	check((terrain.material_previews.get(Terrain.Layer.COLOR, {}) as Dictionary).is_empty(),
		"zero mask hides color")
	check(doc.undo_stack.size() == undo_before + 1, "add mask creates one Undo")
	check(doc.begin_color_mask_stroke(), "begin mask paint stroke")
	check(doc.color_mask_dab(Vector2(230.0, 230.0), 4.0, 1.0, Document.BrushShape.CIRCLE), "paint white into mask")
	check(doc.end_color_mask_stroke(), "commit mask paint")
	check(doc.undo_stack.size() == undo_before + 2, "mask stroke creates one Undo")
	var preview: Dictionary = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(preview.get(sample, -1) == painted, "mask white restores color")
	check(doc.set_color_mask_enabled(0, false), "disable mask")
	check((terrain.material_previews.get(Terrain.Layer.COLOR, {}) as Dictionary).get(sample, -1) == painted,
		"disabled mask shows full layer")
	check(doc.set_color_mask_enabled(0, true), "re-enable mask")
	check((terrain.material_previews.get(Terrain.Layer.COLOR, {}) as Dictionary).get(sample, -1) == painted,
		"re-enabled mask restores masked result")
	var writer := Snapshots.new()
	var target := scratch.path_join("color-mask-slice.bzmag")
	check(writer.save_project(doc, target), "save BZMAG with color mask")
	var reopened := Document.new()
	check(reopened.open(target), "reopen BZMAG with color mask")
	var restored: Dictionary = reopened.color_layers[0]
	var restored_mask: Dictionary = restored["mask"]
	check(bool(restored_mask["enabled"]), "mask enabled state survives save/reopen")
	check((restored_mask["samples"] as Dictionary).has(sample), "sparse mask samples survive save/reopen")
	check(reopened.export_colors().get(sample, -1) == painted, "masked export composes after reopen")
	doc.clear_preview()
	var export_target := scratch.path_join("color-mask-slice-export")
	check(writer.export_native(doc, export_target), "native export with color mask: " + writer.error)
	var reimport := Package.new()
	var ok := reimport.open(export_target.path_join(doc.package.source_path.get_file()))
	check(ok, "masked native export reimports")
	if ok:
		check(reimport.terrain.material_value(Terrain.Layer.COLOR, sample) == painted,
			"native TER contains masked composed RGB")


## Undo after a committed Mask stroke must restore the exact pre-stroke stack.
## Regression for end_color_mask_stroke() recording before=[] and deleting
## every Color Layer on Undo.
func test_color_mask_undo_integrity(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-mask-undo-integrity")
	var terrain: Terrain = doc.package.terrain
	var sample := 210 * terrain.dimensions.x + 210
	check(doc.add_color_layer() == 0, "undo integrity: add layer A")
	check(doc.begin_color_stroke(), "undo integrity: begin RGB stroke")
	check(doc.color_dab(Vector2(210.0, 210.0), 4.0, 0xff0000, Document.BrushShape.CIRCLE, 1.0),
		"undo integrity: paint RGB")
	check(doc.end_color_stroke(), "undo integrity: end RGB stroke")
	var rgb_before: Dictionary = (doc.color_layers[0] as Dictionary)["samples"].duplicate(true)
	check(doc.add_color_mask(0, 0.0), "undo integrity: add mask")
	var mask_before: Variant = (doc.color_layers[0] as Dictionary)["mask"].duplicate(true)
	var undo_before := doc.undo_stack.size()
	check(doc.begin_color_mask_stroke(), "undo integrity: begin mask stroke")
	check(doc.color_mask_dab(Vector2(210.0, 210.0), 4.0, 1.0, Document.BrushShape.CIRCLE),
		"undo integrity: paint white")
	check(doc.end_color_mask_stroke(), "undo integrity: end mask stroke")
	check(doc.undo_stack.size() == undo_before + 1, "undo integrity: one history entry")
	doc.undo()
	check(doc.color_layers.size() == 1, "undo integrity: Undo keeps Color Layer stack")
	if doc.color_layers.size() == 1:
		var restored: Dictionary = doc.color_layers[0]
		check(restored["samples"] == rgb_before, "undo integrity: RGB samples preserved")
		check(restored["mask"] == mask_before, "undo integrity: exact mask state restored")
	doc.redo()
	check(doc.color_layers.size() == 1, "undo integrity: Redo keeps Color Layer stack")
	if doc.color_layers.size() == 1:
		var redone: Dictionary = doc.color_layers[0]
		check(((redone["mask"] as Dictionary)["samples"] as Dictionary).has(sample),
			"undo integrity: Redo restores painted mask sample")
	doc.undo()
	check(doc.color_layers.size() == 1, "undo integrity: second Undo keeps stack")


## Within one stroke the strongest coverage wins even when a weaker, later dab
## changes the RGB. Two CONE dabs at different offsets exercise real falloff.
func test_color_stroke_coverage_strength(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-stroke-coverage-strength")
	check(doc.add_color_layer() == 0, "coverage strength: add layer")
	var sample := 200 * doc.package.terrain.dimensions.x + 200
	check(doc.begin_color_stroke(), "coverage strength: begin stroke")
	check(doc.color_dab(Vector2(200.0, 200.0), 6.0, 0xff0000, Document.BrushShape.CONE, 1.0),
		"coverage strength: strong red dab")
	var samples: Dictionary = (doc.color_layers[0] as Dictionary)["samples"]
	var strong := float((samples[sample] as Dictionary)["coverage"])
	check(doc.color_dab(Vector2(201.4, 200.0), 6.0, 0x0000ff, Document.BrushShape.CONE, 1.0),
		"coverage strength: weaker blue dab")
	samples = (doc.color_layers[0] as Dictionary)["samples"]
	var after_weak := float((samples[sample] as Dictionary)["coverage"])
	check(is_equal_approx(after_weak, strong), "coverage strength: weaker dab keeps strongest coverage")
	check(int((samples[sample] as Dictionary)["rgb"]) == 0x0000ff, "coverage strength: latest RGB wins")
	check(doc.color_dab(Vector2(200.0, 200.0), 6.0, 0x00ff00, Document.BrushShape.CONE, 1.0),
		"coverage strength: another strong green dab")
	samples = (doc.color_layers[0] as Dictionary)["samples"]
	check(is_equal_approx(float((samples[sample] as Dictionary)["coverage"]), strong),
		"coverage strength: remaining strong dab preserves maximum")
	check(doc.end_color_stroke(), "coverage strength: end stroke")
	check(doc.begin_color_stroke(), "coverage strength: begin new stroke")
	check(doc.color_dab(Vector2(200.0, 200.0), 6.0, 0xffff00, Document.BrushShape.CONE, 0.2),
		"coverage strength: weak dab in new stroke")
	samples = (doc.color_layers[0] as Dictionary)["samples"]
	check(float((samples[sample] as Dictionary)["coverage"]) < strong,
		"coverage strength: new stroke replaces previous maximum")
	doc.cancel_color_stroke()


## BrushPanel Mask target routes dab_at() to color_mask_dab without changing
## RGB. Mirrors produce dabs in the same transaction; reveal/hide set strength.
func test_mask_brush_panel_integration(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-brush-panel")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	check(doc.add_color_layer() == 0, "mask brush: add layer")
	var layer_data: Dictionary = doc.color_layers[0]
	layer_data["samples"] = {sample: {"rgb": 0xff0000, "coverage": 1.0}}
	check(doc.color_preview(), "mask brush: preview before mask")
	check(doc.add_color_mask(0, 0.0), "mask brush: add zero mask")
	var brush := BrushPanel.new()
	root.add_child(brush)
	brush.set_brush_size(8)
	brush.set_pressure(100)
	brush.set_shape(Document.BrushShape.CIRCLE)
	brush.surface.select(Terrain.Layer.COLOR)
	brush.mask_target.set_pressed_no_signal(true)
	brush.mask_reveal.set_pressed_no_signal(true)
	check(brush.paint_layer() == Terrain.Layer.COLOR, "mask brush: color surface selected")
	check(doc.begin_color_mask_stroke(), "mask brush: begin stroke")
	brush.apply_dab(doc, Vector2(220.0, 220.0))
	check(doc.end_color_mask_stroke(), "mask brush: end stroke")
	var mask_samples: Dictionary = ((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(mask_samples.has(sample), "mask brush: white dab stored")
	check(float(mask_samples[sample]) == 1.0, "mask brush: reveal strength is 1")
	var rgb_samples: Dictionary = (doc.color_layers[0] as Dictionary)["samples"]
	check(int((rgb_samples[sample] as Dictionary)["rgb"]) == 0xff0000, "mask brush: RGB preserved")
	var undo_before := doc.undo_stack.size()
	check(doc.begin_color_mask_stroke(), "mask brush: begin hide stroke")
	brush.mask_reveal.set_pressed_no_signal(false)
	brush.apply_dab(doc, Vector2(220.0, 220.0))
	check(doc.end_color_mask_stroke(), "mask brush: end hide stroke")
	check(doc.undo_stack.size() == undo_before + 1, "mask brush: one Undo per stroke")
	mask_samples = ((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(not mask_samples.has(sample) or is_equal_approx(float(mask_samples[sample]), 0.0), "mask brush: hide strength is 0")
	brush.queue_free()


## Conflicting operations must refuse at the model layer while a mask stroke
## owns the document. No partial mutation, history or preview drift.
func test_mask_stroke_transaction_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-stroke-admission")
	check(doc.add_color_layer() == 0, "admission: add layer")
	check(doc.add_color_mask(0, 0.0), "admission: add mask")
	check(doc.begin_color_mask_stroke(), "admission: begin mask stroke")
	var before := doc.color_layers.duplicate(true)
	var history_before := doc.undo_stack.size()
	var rev_before := doc.color_revision
	check(doc.add_color_layer() == -1, "admission: add layer refused")
	check(not doc.remove_color_layer(0), "admission: remove layer refused")
	check(not doc.set_color_layer_enabled(0, false), "admission: toggle layer refused")
	check(not doc.rename_color_layer(0, "renamed"), "admission: rename refused")
	check(not doc.remove_color_mask(0), "admission: remove mask refused")
	check(not doc.set_color_mask_enabled(0, false), "admission: mask enable refused")
	check(not doc.set_color_mask_default(0, 1.0), "admission: mask default refused")
	check(not doc.begin_color_stroke(), "admission: color stroke refused")
	check(doc.color_layers == before, "admission: color layers unchanged")
	check(doc.undo_stack.size() == history_before, "admission: history unchanged")
	check(doc.color_revision == rev_before, "admission: revision unchanged")
	var writer := Snapshots.new()
	check(not writer.save_project(doc, scratch.path_join("admission-refused.bzmag")),
		"admission: save refused")
	check(not writer.export_native(doc, scratch.path_join("admission-refused-export")),
		"admission: export refused")
	doc.undo()
	check(doc.color_layers == before, "admission: undo refused during stroke")
	check(doc.color_mask_stroke_active, "admission: stroke still active")
	doc.cancel_color_mask_stroke()
	check(not doc.color_mask_stroke_active, "admission: cancel ends stroke")


## T-52 Sculpt Mask vertical slice: sparse strength, composition, one Undo per
## stroke, exact Undo/Redo, save/reopen and native export.
func test_sculpt_mask_vertical_slice(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-slice")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	var base := float(doc.base_heights[sample])
	check(doc.add_sculpt_layer() == 0, "add masked sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"paint sculpt delta")
	var layer: Dictionary = doc.sculpt_layers[0]
	check((layer["deltas"] as Dictionary).has(sample), "sculpt delta recorded at sample")
	var full_delta := float((layer["deltas"] as Dictionary)[sample])
	check(doc.sculpt_preview() and doc.has_preview(), "unmasked sculpt preview composes")
	var full_height := float(doc.preview_after[sample])
	doc.clear_preview()

	# Default-zero mask hides the whole layer; composition falls back to native.
	check(doc.add_sculpt_mask(0, 0.0), "add default-zero sculpt mask")
	var masked := doc.export_heights()
	check(is_equal_approx(float(masked.get(sample, base)), base),
		"zero default mask hides sculpt delta")

	# Paint white into the mask: the sample's delta returns at full strength.
	var undo_before := doc.undo_stack.size()
	check(doc.begin_sculpt_mask_stroke(), "begin sculpt mask stroke")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 1.0, Document.BrushShape.CIRCLE),
		"paint white into sculpt mask")
	check(doc.end_sculpt_mask_stroke(), "end sculpt mask stroke")
	check(doc.undo_stack.size() == undo_before + 1, "one Undo per sculpt mask stroke")
	var revealed := doc.export_heights()
	var expected := base + full_delta
	check(is_equal_approx(float(revealed.get(sample, -1.0)), expected),
		"white mask reveals full sculpt delta")

	# Undo returns the exact pre-stroke stack; Redo restores it.
	doc.undo()
	check(doc.sculpt_layers.size() == 1, "Undo keeps sculpt layer stack")
	var undone: Dictionary = doc.sculpt_layers[0]
	check(not ((undone["mask"] as Dictionary)["samples"] as Dictionary).has(sample),
		"Undo removes painted mask sample")
	check(doc.export_heights().get(sample, base) == base, "Undo restores masked result")
	doc.redo()
	var redone: Dictionary = doc.sculpt_layers[0]
	check(((redone["mask"] as Dictionary)["samples"] as Dictionary).has(sample),
		"Redo restores painted mask sample")

	# Partial strength gives a proportional delta on a fresh mask (no sparse override).
	check(doc.remove_sculpt_mask(0), "remove painted mask")
	check(doc.add_sculpt_mask(0, 0.5), "add partial default mask")
	var partial := doc.export_heights()
	var half := base + full_delta * 0.5
	check(is_equal_approx(float(partial.get(sample, -1.0)), half),
		"partial mask strength scales sculpt delta")

	# Disable reveals full layer regardless of sparse overrides.
	check(doc.set_sculpt_mask_enabled(0, false), "disable sculpt mask")
	check(is_equal_approx(float(doc.export_heights().get(sample, -1.0)), expected),
		"disabled mask reveals full sculpt layer")
	check(doc.set_sculpt_mask_enabled(0, true), "re-enable sculpt mask")

	# BZMAG persistence and independent native export.
	var writer := Snapshots.new()
	var target := scratch.path_join("sculpt-mask-slice.bzmag")
	check(writer.save_project(doc, target), "save BZMAG with sculpt mask")
	var reopened := Document.new()
	check(reopened.open(target), "reopen BZMAG with sculpt mask")
	check(reopened.sculpt_layers.size() == 1, "sculpt layer survives save/reopen")
	var restored: Dictionary = reopened.sculpt_layers[0]
	check(not ((restored["mask"] as Dictionary)["samples"] as Dictionary).has(sample)
		and is_equal_approx(float((restored["mask"] as Dictionary)["default"]), 0.5),
		"sculpt mask default strength survives save/reopen")
	check(is_equal_approx(float(reopened.export_heights().get(sample, -1.0)), half),
		"reopened mask composes identically")
	doc.clear_preview()
	var export_target := scratch.path_join("sculpt-mask-slice-export")
	check(writer.export_native(doc, export_target), "native export with sculpt mask: " + writer.error)
	var reimport := Package.new()
	var ok := reimport.open(export_target.path_join(doc.package.source_path.get_file()))
	check(ok, "masked sculpt native export reimports")
	if ok:
		var expected_export := float(doc.export_heights().get(sample, -1.0))
		check(is_equal_approx(reimport.terrain.heights[sample], expected_export),
			"native TER carries the masked composed height")


## A mask stroke owns the layer stack until END. Nested sculpt mutations must
## be refused so the stroke records exactly one Undo and CANCEL can restore it.
func test_sculpt_mask_stroke_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-admission")
	check(doc.add_sculpt_layer() == 0, "admission: add sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"admission: paint sculpt delta")
	check(doc.add_sculpt_mask(0, 0.0), "admission: add sculpt mask")
	check(doc.begin_sculpt_mask_stroke(), "admission: begin sculpt mask stroke")
	var before: Array = doc.sculpt_layers.duplicate(true)
	var history_before := doc.undo_stack.size()
	var revision_before := doc.sculpt_revision
	check(not doc.set_sculpt_layer_enabled(0, false), "admission: toggle sculpt layer refused")
	check(not doc.set_sculpt_layer_opacity(0, 0.5), "admission: sculpt opacity refused")
	check(not doc.rename_sculpt_layer(0, "renamed"), "admission: sculpt rename refused")
	check(not doc.add_sculpt_mask(0, 1.0), "admission: second sculpt mask refused")
	check(not doc.remove_sculpt_mask(0), "admission: remove sculpt mask refused")
	check(not doc.set_sculpt_mask_enabled(0, false), "admission: mask enable refused")
	check(not doc.set_sculpt_mask_default(0, 1.0), "admission: mask default refused")
	check(not doc.begin_sculpt_stroke(), "admission: sculpt stroke refused")
	check(not doc.sculpt_dab(Vector2(230.0, 230.0), 4.0, 20.0, Document.BrushShape.CIRCLE),
		"admission: sculpt dab refused")
	check(not doc.sculpt_preview(), "admission: sculpt preview refused")
	check(doc.sculpt_layers == before, "admission: sculpt layers unchanged")
	check(doc.undo_stack.size() == history_before, "admission: history unchanged")
	check(doc.sculpt_revision == revision_before, "admission: revision unchanged")
	var writer := Snapshots.new()
	check(not writer.save_project(doc, scratch.path_join("sculpt-admission-refused.bzmag")),
		"admission: save refused")
	check(not writer.export_native(doc, scratch.path_join("sculpt-admission-refused-export")),
		"admission: export refused")
	doc.undo()
	check(doc.sculpt_layers == before, "admission: undo refused during mask stroke")
	check(doc.sculpt_mask_stroke_active, "admission: stroke still active")
	doc.cancel_sculpt_mask_stroke()
	check(not doc.sculpt_mask_stroke_active, "admission: cancel ends stroke")
	check(doc.undo_stack.size() == history_before and doc.sculpt_layers == before,
		"admission: cancel leaves no history and no layer change")


## T-53 P0: mask painting must change the VISIBLE surface during the stroke.
## Oracle: base 100 m, sculpt delta +20 m, mask default 0. White -> 120 m,
## black -> 100 m, gray 0.5 -> 110 m; export must agree with the viewport.
func test_sculpt_mask_live_composition(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-live")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	var base := float(doc.base_heights[sample])
	check(doc.add_sculpt_layer() == 0, "live: add sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"live: paint sculpt delta")
	var delta := float(((doc.sculpt_layers[0] as Dictionary)["deltas"] as Dictionary)[sample])
	doc.clear_preview()
	var full := base + delta
	check(doc.add_sculpt_mask(0, 0.0), "live: add default-zero mask")

	# Mask 0 equals the baseline. The composition may be empty yet still owned.
	check(absf(float(doc.export_heights().get(sample, -1.0)) - base) < 0.01,
		"live: export starts at base")
	var history_before := doc.undo_stack.size()
	check(doc.begin_sculpt_mask_stroke(), "live: begin mask stroke")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 1.0, Document.BrushShape.CIRCLE),
		"live: reveal dab")
	# P0 oracle: the dab itself must refresh terrain.heights, not only save data.
	check(absf(terrain.heights[sample] - full) < 0.01,
		"live: white dab shows 120 m during stroke (got %.3f)" % terrain.heights[sample])
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 0.5, Document.BrushShape.CIRCLE),
		"live: gray dab")
	check(absf(terrain.heights[sample] - (base + delta * 0.5)) < 0.01,
		"live: gray dab shows 110 m during stroke")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 0.0, Document.BrushShape.CIRCLE),
		"live: hide dab")
	check(absf(terrain.heights[sample] - base) < 0.01,
		"live: black dab returns to 100 m during stroke")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 1.0, Document.BrushShape.CIRCLE),
		"live: final reveal dab")
	check(doc.end_sculpt_mask_stroke(), "live: end stroke")
	check(doc.undo_stack.size() == history_before + 1, "live: one Undo for the whole stroke")
	check(absf(terrain.heights[sample] - full) < 0.01, "live: final surface stays revealed")
	check(absf(float(doc.export_heights().get(sample, -1.0)) - terrain.heights[sample]) < 0.01,
		"live: viewport matches native export")
	var expected_final: Dictionary = (doc.sculpt_layers[0] as Dictionary).duplicate(true)
	doc.undo()
	check(doc.undo_stack.size() == history_before, "live: undo removes stroke history")
	check(doc.sculpt_layers[0] == {
		"uid": expected_final["uid"], "name": expected_final["name"],
		"enabled": expected_final["enabled"], "opacity": expected_final["opacity"],
		"deltas": expected_final["deltas"],
		"mask": {"enabled": true, "default": 0.0, "samples": {}},
	}, "live: undo restores exact pre-stroke mask")
	check(absf(terrain.heights[sample] - base) < 0.01, "live: undo restores visible base")
	doc.redo()
	check(doc.sculpt_layers[0] == expected_final, "live: redo restores exact mask")
	check(absf(terrain.heights[sample] - full) < 0.01, "live: redo restores visible surface")

	# CANCEL must restore samples AND the visible surface without history.
	history_before = doc.undo_stack.size()
	check(doc.begin_sculpt_mask_stroke(), "live: begin cancel stroke")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 0.0, Document.BrushShape.CIRCLE),
		"live: paint black for cancel")
	check(absf(terrain.heights[sample] - base) < 0.01, "live: cancel setup changed surface")
	doc.cancel_sculpt_mask_stroke()
	check(absf(terrain.heights[sample] - full) < 0.01, "live: cancel restores visible surface")
	check(doc.undo_stack.size() == history_before, "live: cancel adds no history")
	check(doc.sculpt_layers[0] == expected_final, "live: cancel restores exact mask data")


## T-53 P1: empty composition, mask ON/OFF/ON, opacity zero transitions, soft
## pressure falloff, mirrored dabs and invalid-dab atomicity.
func test_sculpt_mask_empty_state_and_atomicity(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-empty")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	var mirrored := 220 * terrain.dimensions.x + (terrain.dimensions.x - 1 - 220)
	var base := float(doc.base_heights[sample])
	check(doc.add_sculpt_layer() == 0, "empty: add sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"empty: paint sculpt delta")
	var delta := float(((doc.sculpt_layers[0] as Dictionary)["deltas"] as Dictionary)[sample])
	doc.clear_preview()
	var full := base + delta
	check(doc.add_sculpt_mask(0, 0.0), "empty: add default-zero mask")
	check(doc.sculpt_preview() and not doc.has_preview(),
		"empty: zero mask is a valid empty sculpt composition")
	check(doc.begin_sculpt_mask_stroke(), "empty: begin preview stroke")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 1.0, Document.BrushShape.CIRCLE),
		"empty: reveal while empty composition")
	check(absf(terrain.heights[sample] - full) < 0.01, "empty: reveal restores delta")
	doc.cancel_sculpt_mask_stroke()

	# ON -> OFF -> ON of a zero mask must expose and then hide the delta again.
	check(doc.set_sculpt_mask_enabled(0, false), "empty: disable zero mask")
	check(absf(float(doc.export_heights().get(sample, -1.0)) - full) < 0.01,
		"empty: disabled mask reveals full delta")
	check(doc.set_sculpt_mask_enabled(0, true), "empty: re-enable zero mask")
	check(absf(float(doc.export_heights().get(sample, -1.0)) - base) < 0.01,
		"empty: re-enabled zero mask hides delta")

	# A soft dab applies weight*pressure; strength is a TARGET blended by weight.
	var brush := BrushPanel.new()
	root.add_child(brush)
	brush.set_brush_size(32)
	brush.set_shape(Document.BrushShape.BELL)
	brush.set_pressure(100)
	brush.sculpt_mask_target.set_pressed_no_signal(true)
	brush.sculpt_mask_reveal.set_pressed_no_signal(true)
	var soft_point := Vector2(220.0, 220.0)
	var soft_index := 220 * terrain.dimensions.x + 222
	check(doc.begin_sculpt_mask_stroke(), "empty: begin soft dab stroke")
	brush.apply_dab(doc, soft_point)
	check(doc.end_sculpt_mask_stroke(), "empty: end soft dab stroke")
	var soft_samples: Dictionary = ((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(soft_samples.has(soft_index), "empty: soft dab stored a sparse sample")
	var soft_value := float(soft_samples.get(soft_index, -1.0))
	check(soft_value > 0.0 and soft_value < 1.0,
		"empty: soft dab strength is partial (%.3f)" % soft_value)
	var soft_export := float(doc.export_heights().get(soft_index, -1.0))
	var soft_base := float(doc.base_heights[soft_index])
	check(absf(soft_export - (soft_base + delta_at(doc, soft_index) * soft_value)) < 0.01,
		"empty: soft dab export matches strength")
	brush.queue_free()

	# Invalid stroke input must leave the stack, preview and history untouched.
	var layer_before: Dictionary = (doc.sculpt_layers[0] as Dictionary).duplicate(true)
	var history_before := doc.undo_stack.size()
	check(doc.begin_sculpt_mask_stroke(), "empty: begin invalid dab stroke")
	check(not doc.sculpt_mask_dab(soft_point, 4.0, NAN, Document.BrushShape.CIRCLE),
		"empty: NaN dab rejected")
	check(not doc.sculpt_mask_dab(soft_point, 0.0, 1.0, Document.BrushShape.CIRCLE),
		"empty: bad radius dab rejected")
	check(doc.sculpt_mask_dab(soft_point, 4.0, 1.0, Document.BrushShape.CIRCLE),
		"empty: valid dab after failure still works")
	check(doc.sculpt_layers[0] != layer_before, "empty: valid dab changed the layer")
	check(doc.undo_stack.size() == history_before, "empty: no Undo before end")
	doc.cancel_sculpt_mask_stroke()
	check(doc.sculpt_layers[0] == layer_before, "empty: cancel restores after failed dab")
	check(doc.undo_stack.size() == history_before, "empty: no Undo after cancel")


## T-53: Sculpt Mask target is explicit; any brush mode routes to mask data,
## and conflicting transactions/previews are refused without data loss.
func test_sculpt_mask_brush_dispatch_and_owner(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-dispatch")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	check(doc.add_sculpt_layer() == 0, "dispatch: add sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"dispatch: paint sculpt delta")
	doc.clear_preview()
	check(doc.add_sculpt_mask(0, 0.0), "dispatch: add mask")
	var brush := BrushPanel.new()
	root.add_child(brush)
	brush.set_brush_size(8)
	brush.set_pressure(100)
	brush.set_shape(Document.BrushShape.CIRCLE)
	brush.sculpt_mask_target.set_pressed_no_signal(true)
	brush.sculpt_mask_reveal.set_pressed_no_signal(true)
	brush.update_buttons()
	check(brush.sculpt_mask_active(), "dispatch: sculpt mask target active")
	check(brush.sculpt_mask_reveal.visible, "dispatch: reveal/hide control visible in height target")
	var deltas_before: Dictionary = ((doc.sculpt_layers[0] as Dictionary)["deltas"] as Dictionary).duplicate(true)
	var strengths := [0.25, 0.4, 0.6, 0.8]
	var brush_modes := [BrushPanel.Mode.RAISE, BrushPanel.Mode.BLEND, BrushPanel.Mode.PAINT, BrushPanel.Mode.SPRAY]
	for i in brush_modes.size():
		var brush_mode: int = brush_modes[i]
		brush.set_mode(brush_mode)
		brush.sculpt_mask_strength.set_value_no_signal(strengths[i])
		var undo_before := doc.undo_stack.size()
		check(doc.begin_sculpt_mask_stroke(), "dispatch: begin %d stroke" % brush_mode)
		brush.apply_dab(doc, Vector2(220.0, 220.0))
		check(doc.end_sculpt_mask_stroke(), "dispatch: end %d stroke" % brush_mode)
		check(doc.undo_stack.size() == undo_before + 1, "dispatch: mode %d records one Undo" % brush_mode)
		var mask_samples: Dictionary = ((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
		check(mask_samples.has(sample), "dispatch: mode %d wrote mask" % brush_mode)
		var deltas: Dictionary = ((doc.sculpt_layers[0] as Dictionary)["deltas"] as Dictionary)
		check(deltas == deltas_before, "dispatch: mode %d did not touch native sculpt deltas" % brush_mode)
		check(doc.edits.is_empty(), "dispatch: mode %d did not touch committed terrain" % brush_mode)

	# Reveal/Hide target in the height context.
	check(doc.begin_sculpt_mask_stroke(), "dispatch: begin hide stroke")
	brush.sculpt_mask_reveal.set_pressed_no_signal(false)
	brush.sculpt_mask_strength.set_value_no_signal(1.0)
	brush.apply_dab(doc, Vector2(220.0, 220.0))
	check(doc.end_sculpt_mask_stroke(), "dispatch: end hide stroke")
	var hidden: Dictionary = ((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(not hidden.has(sample) or absf(float(hidden[sample])) < 0.01,
		"dispatch: hide paints black (sparse default removes the override)")

	# Foreign preview admission: mask stroke refuses if a foreign preview owns
	# the surface, and the foreign buffer is left intact.
	var foreign_doc := fresh_document(fixture, "sculpt-mask-foreign")
	check(foreign_doc.add_sculpt_layer() == 0, "owner: add sculpt layer")
	check(foreign_doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"owner: sculpt delta")
	foreign_doc.clear_preview()
	check(foreign_doc.add_sculpt_mask(0, 0.0), "owner: add mask")
	check(foreign_doc.show_preview({sample: float(foreign_doc.base_heights[sample]) + 5.0}, {}, "slope"),
		"owner: create foreign preview")
	var foreign_before: Dictionary = foreign_doc.preview_after.duplicate(true)
	var foreign_owner := foreign_doc.preview_owner
	check(not foreign_doc.begin_sculpt_mask_stroke(), "owner: foreign preview refuses mask stroke")
	check(foreign_doc.preview_owner == foreign_owner and foreign_doc.preview_after == foreign_before,
		"owner: foreign preview buffer untouched")
	check(not foreign_doc.has_active_edit_transaction(), "owner: refusal leaves no transaction")
	foreign_doc.clear_preview()

	# Native terrain and Color Layer strokes must be refused mid-mask-stroke.
	check(doc.begin_sculpt_mask_stroke(), "owner: begin stroke for conflict checks")
	var layers_before: Array = doc.sculpt_layers.duplicate(true)
	var edits_before := doc.edits.duplicate(true)
	var history_before := doc.undo_stack.size()
	check(not doc.begin_stroke(Terrain.Layer.HEIGHT), "owner: native stroke refused")
	check(not doc.begin_water_stroke(), "owner: water stroke refused")
	check(not doc.begin_color_stroke(), "owner: color stroke refused")
	check(not doc.begin_color_mask_stroke(), "owner: color mask stroke refused")
	check(not doc.show_preview({sample: 42.0}, {}, "slope"), "owner: foreign preview refused")
	check(doc.sculpt_layers == layers_before and doc.edits == edits_before
		and doc.undo_stack.size() == history_before, "owner: refusals leave data intact")
	doc.cancel_sculpt_mask_stroke()
	brush.queue_free()


## T-53: a Sculpt Mask stroke recorded while a Sculpt composition was visible
## must restore that composition on Undo and Redo, not lose the surface.
func test_sculpt_mask_history_keeps_composition(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-history-preview")
	check(doc.add_sculpt_layer() == 0, "history: add layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"history: sculpt delta")
	check(doc.sculpt_preview(), "history: compose sculpt preview")
	var sample := 220 * doc.package.terrain.dimensions.x + 220
	var full := float(doc.preview_after[sample])
	check(doc.add_sculpt_mask(0, 0.0), "history: add mask")
	check(doc.begin_sculpt_mask_stroke(), "history: begin mask stroke")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 1.0, Document.BrushShape.CIRCLE),
		"history: reveal dab")
	check(doc.end_sculpt_mask_stroke(), "history: end mask stroke")
	check(doc.has_preview() and doc.preview_owner == "sculpt", "history: preview survives stroke end")
	check(absf(float(doc.preview_after.get(sample, -1.0)) - full) < 0.01,
		"history: preview matches revealed surface")
	doc.undo()
	# Mask 0 composes to baseline: an owned EMPTY sculpt composition, not a
	# foreign or missing compositor. preview_after is empty by definition.
	check(doc.preview_owner == "sculpt", "history: undo keeps owned empty sculpt composition")
	check(absf(doc.package.terrain.heights[sample] - float(doc.base_heights[sample])) < 0.01,
		"history: undo visible surface shows baseline")
	doc.redo()
	check(doc.has_preview() and doc.preview_owner == "sculpt", "history: redo keeps sculpt preview")
	check(absf(float(doc.preview_after.get(sample, -1.0)) - full) < 0.01,
		"history: redo preview shows revealed surface")


## T-54 P0: Pressure is FLOW (how far one dab moves toward the target), not a
## scaled target. Reveal and Hide are symmetric: 20% flow moves a 0 sample to
## 0.2 and an exposed 1 sample to 0.8 at the brush centre; 100% reaches the
## target in one dab; repeated dabs converge without overshooting.
func test_sculpt_mask_pressure_oracles(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-pressure")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	check(doc.add_sculpt_layer() == 0, "flow: add sculpt layer")
	check(doc.add_sculpt_mask(0, 0.0), "flow: add default-zero mask")
	check(doc.begin_sculpt_mask_stroke(), "flow: begin reveal stroke")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 8.0, 1.0, Document.BrushShape.CIRCLE, 0.2),
		"flow: reveal dab at flow 0.2")
	var samples: Dictionary = ((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(absf(float(samples.get(sample, -1.0)) - 0.2) < 0.005,
		"flow: reveal 20%% moves 0 -> 0.2 (got %.4f)" % float(samples[sample]))
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 8.0, 1.0, Document.BrushShape.CIRCLE, 0.5),
		"flow: reveal dab at flow 0.5")
	check(absf(float(samples[sample]) - 0.6) < 0.005,
		"flow: reveal 50%% moves 0.2 -> 0.6 (got %.4f)" % float(samples[sample]))
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 8.0, 1.0, Document.BrushShape.CIRCLE, 1.0),
		"flow: reveal dab at flow 1.0")
	check(absf(float(samples[sample]) - 1.0) < 0.005, "flow: reveal 100% reaches target")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 8.0, 0.0, Document.BrushShape.CIRCLE, 0.2),
		"flow: hide dab at flow 0.2")
	check(absf(float(samples[sample]) - 0.8) < 0.005,
		"flow: hide 20%% moves 1 -> 0.8, never straight to 0 (got %.4f)" % float(samples[sample]))
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 8.0, 0.0, Document.BrushShape.CIRCLE, 0.2),
		"flow: second hide dab at flow 0.2")
	check(absf(float(samples[sample]) - 0.64) < 0.005,
		"flow: hide 20%% again moves 0.8 -> 0.64 (got %.4f)" % float(samples[sample]))
	doc.cancel_sculpt_mask_stroke()

	# BrushPanel: pressure and hold scale FLOW, the Strength slider sets the
	# target. 20% pressure moves the sample by 0.2 in EITHER direction.
	var brush := BrushPanel.new()
	root.add_child(brush)
	brush.set_brush_size(8)
	brush.set_shape(Document.BrushShape.CIRCLE)
	brush.sculpt_mask_target.set_pressed_no_signal(true)
	brush.sculpt_mask_reveal.set_pressed_no_signal(true)
	brush.sculpt_mask_strength.set_value_no_signal(1.0)
	check(doc.begin_sculpt_mask_stroke(), "flow: begin brush reveal stroke")
	# stroke state was rebuilt at BEGIN: re-read the live samples dictionary.
	samples = ((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	brush.set_pressure(20)
	brush.apply_dab(doc, Vector2(220.0, 220.0))
	check(absf(float(samples.get(sample, -1.0)) - 0.2) < 0.005,
		"flow: brush reveal 20%% writes 0.2 (got %.4f)" % float(samples.get(sample, -1.0)))
	brush.sculpt_mask_reveal.set_pressed_no_signal(false)
	brush.apply_dab(doc, Vector2(220.0, 220.0))
	check(absf(float(samples.get(sample, -1.0)) - 0.16) < 0.005,
		"flow: brush hide 20%% from 0.2 removes only 0.04 (got %.4f)" % float(samples.get(sample, -1.0)))
	var contact := float(samples[sample])
	brush.set_pressure(100)
	brush.apply_dab(doc, Vector2(220.0, 220.0))
	check(doc.end_sculpt_mask_stroke(), "flow: end brush stroke")
	check(not samples.has(sample),
		"flow: brush hide 100%% reaches black from %.4f" % contact)
	brush.queue_free()


## T-54 P1: the public model API must reject, not coerce, invalid sculpt mask
## input, and a failure must never leave a partial mutation behind.
func test_sculpt_mask_strict_dab_validation(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-strict")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	check(doc.add_sculpt_layer() == 0, "strict: add sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"strict: paint sculpt delta")
	doc.clear_preview()
	check(doc.add_sculpt_mask(0, 0.0), "strict: add default-zero mask")
	check(doc.begin_sculpt_mask_stroke(), "strict: begin stroke")
	var history_strict := doc.undo_stack.size()
	var samples_before: Dictionary = ((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"].duplicate(true)
	check(not doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, -0.1, Document.BrushShape.CIRCLE),
		"strict: strength -0.1 rejected")
	check(not doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 1.1, Document.BrushShape.CIRCLE),
		"strict: strength 1.1 rejected")
	check(not doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, NAN, Document.BrushShape.CIRCLE, 0.5),
		"strict: NaN target rejected")
	check(not doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 0.5, Document.BrushShape.CIRCLE, NAN),
		"strict: NaN flow rejected")
	check(not doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 0.5, Document.BrushShape.CIRCLE, 1.5),
		"strict: flow 1.5 rejected")
	check(not doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 0.5, Document.BrushShape.CIRCLE, -0.2),
		"strict: negative flow rejected")
	check(not doc.sculpt_mask_dab(Vector2(NAN, 220.0), 4.0, 0.5, Document.BrushShape.CIRCLE),
		"strict: NaN point rejected")
	check(not doc.sculpt_mask_dab(Vector2(220.0, 220.0), -4.0, 0.5, Document.BrushShape.CIRCLE),
		"strict: negative radius rejected")
	check(not doc.sculpt_mask_dab(Vector2(220.0, 220.0), 300.0, 0.5, Document.BrushShape.CIRCLE),
		"strict: oversized radius rejected")
	var samples_now: Dictionary = ((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(samples_now == samples_before, "strict: no partial mutation after rejected dabs")
	check(doc.sculpt_mask_dab(Vector2(220.0, 220.0), 4.0, 0.5, Document.BrushShape.CIRCLE, 1.0),
		"strict: valid dab after rejections still works")
	check(doc.sculpt_layers.size() == 1, "strict: no layer side effects")
	doc.cancel_sculpt_mask_stroke()
	check(doc.undo_stack.size() == history_strict, "strict: rejected dabs never reached history")
## T-54 P1: begin_sculpt_stroke must refuse while a sculpt stroke is already
## active. The before-snapshot of the user gesture can never be replaced, so
## the whole gesture stays exactly one Undo step.
func test_sculpt_stroke_reentrancy(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-stroke-reentrancy")
	check(doc.add_sculpt_layer() == 0, "reentry: add sculpt layer")
	var history0 := doc.undo_stack.size()
	check(doc.begin_sculpt_stroke(), "reentry: first begin accepted")
	check(not doc.begin_sculpt_stroke(), "reentry: second begin refused")
	check(doc.sculpt_stroke_active, "reentry: first stroke still owns the document")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"reentry: dab A lands in the first stroke")
	check(not doc.begin_sculpt_stroke(), "reentry: begin after dab refused")
	check(doc.sculpt_dab(Vector2(221.0, 221.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"reentry: dab B lands in the same stroke")
	check(doc.end_sculpt_stroke(), "reentry: first stroke ends")
	check(doc.undo_stack.size() == history0 + 1, "reentry: exactly one Undo for the whole gesture")
	var edits_after_first: Dictionary = doc.edits.duplicate()
	check(doc.sculpt_dab(Vector2(222.0, 222.0), 6.0, 20.0, Document.BrushShape.CIRCLE),
		"reentry: one-call fresh stroke works")
	check(doc.undo_stack.size() == history0 + 2, "reentry: one-call stroke adds exactly one more Undo")
	doc.undo()
	check(doc.undo_stack.size() == history0 + 1, "reentry: undo steps back one gesture")
	check(doc.edits == edits_after_first, "reentry: undo restores the exact prior sculpt state")

	# The same one-gesture rule holds for sculpt mask strokes; the layer
	# first needs a mask for the masked gate to be reachable.
	check(doc.add_sculpt_mask(0, 0.0), "reentry: add sculpt mask")
	check(doc.begin_sculpt_mask_stroke(), "reentry: masked stroke begins")
	check(not doc.begin_sculpt_mask_stroke(), "reentry: masked begin refused")
	check(doc.sculpt_mask_stroke_active, "reentry: masked stroke still owns the document")
	doc.cancel_sculpt_mask_stroke()
	check(not doc.sculpt_mask_stroke_active, "reentry: masked cancel clean")


## T-54 P0: an empty preview is still an ACTIVE foreign context. Mask strokes
## must refuse it instead of silently capturing ownership, in both directions,
## while a cleared state admits the stroke and preserves the composition.
func test_empty_foreign_preview_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "empty-foreign-admission")
	check(doc.add_color_layer() == 0, "foreign: add color layer")
	check(doc.color_preview(), "foreign: compose empty color layer")
	check(not doc.has_preview(), "foreign: empty color composition has no pixel buffer")
	check(doc.preview_owner == "color" and doc.has_active_preview_context(),
		"foreign: empty color composition is an active context")
	check(doc.add_sculpt_layer() == 0, "foreign: add sculpt layer")
	check(doc.add_sculpt_mask(0, 0.0), "foreign: add sculpt mask")
	check(not doc.begin_sculpt_mask_stroke(), "foreign: empty color composition refuses mask stroke")
	check(doc._color_composition_active and doc.preview_owner == "color",
		"foreign: empty color composition survives mask admission")

	# Mirror direction: an active empty SCULPT composition refuses color masks.
	var sculpt_doc := fresh_document(fixture, "sculpt-vs-color-mask")
	check(sculpt_doc.add_sculpt_layer() == 0, "foreign: sculpt side layer")
	check(sculpt_doc.sculpt_dab(Vector2(220.0, 220.0), 8.0, 20.0, Document.BrushShape.CIRCLE),
		"foreign: sculpt delta")
	check(sculpt_doc.add_sculpt_mask(0, 0.0), "foreign: add zero mask")
	check(sculpt_doc.sculpt_preview() and not sculpt_doc.has_preview(),
		"foreign: empty sculpt composition owns the document")

	# Non-empty foreign previews still refuse exactly as before.
	check(doc.show_preview({0: float(doc.base_heights[0]) + 3.0}, {}, "slope"),
		"foreign: non-empty foreign preview posted")
	check(not doc.begin_sculpt_mask_stroke(), "foreign: non-empty foreign preview refused")
	check(doc.preview_owner == "slope", "foreign: refusals keep the foreign owner")

	# A safe transition still works: after the foreign preview is cleared the
	# mask stroke is admitted again and the composition is unchanged.
	doc.clear_preview()
	check(doc.begin_sculpt_mask_stroke(), "foreign: cleared state admits mask stroke")
	check(doc.sculpt_mask_stroke_active, "foreign: transition stroke active")
	doc.cancel_sculpt_mask_stroke()
	check(not doc.sculpt_mask_stroke_active, "foreign: transition stroke cancelled")


## T-54 P0: with two sculpt layers over two separate regions and the composed
## surface visible, painting the Sculpt Mask on region B must never hide
## region A - during the stroke, on cancel and on commit - and the native
## export must agree with the visible surface at every step.
func test_sculpt_mask_two_region_continuity(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-mask-two-region")
	var terrain: Terrain = doc.package.terrain
	var dims := terrain.dimensions
	var point_a := Vector2(dims.x * 0.25, dims.y * 0.25)
	var point_b := Vector2(dims.x * 0.75, dims.y * 0.75)
	var sample_a := int(point_a.y) * dims.x + int(point_a.x)
	var sample_b := int(point_b.y) * dims.x + int(point_b.x)
	var base_a := float(doc.base_heights[sample_a])
	var base_b := float(doc.base_heights[sample_b])
	check(doc.add_sculpt_layer() == 0, "dual: add sculpt layer A")
	check(doc.sculpt_dab(point_a, 8.0, 20.0, Document.BrushShape.CIRCLE), "dual: sculpt region A")
	check(doc.add_sculpt_layer() == 1, "dual: add sculpt layer B")
	check(doc.sculpt_dab(point_b, 8.0, -15.0, Document.BrushShape.CIRCLE), "dual: sculpt region B")
	var delta_a := float(((doc.sculpt_layers[0] as Dictionary)["deltas"] as Dictionary)[sample_a])
	var delta_b := float(((doc.sculpt_layers[1] as Dictionary)["deltas"] as Dictionary)[sample_b])
	var expected_a := base_a + delta_a
	var expected_b := base_b + delta_b
	check(doc.add_sculpt_mask(1, 0.0), "dual: add mask on layer B")
	check(doc.sculpt_preview(), "dual: full sculpt composition visible")
	check(doc.preview_after.has(sample_a), "dual: region A is in the composed preview")
	# B's own zero mask hides its delta: region B shows the BASE until the
	# mask stroke reveals it; unmasked region A stays composed all the time.
	check(absf(terrain.heights[sample_a] - expected_a) < 0.01,
		"dual: region A visible before mask (%.3f)" % terrain.heights[sample_a])
	check(absf(terrain.heights[sample_b] - base_b) < 0.01,
		"dual: masked-out region B shows the base before the stroke")

	# Mask stroke on region B: region A must not flicker, drop or jump.
	check(doc.begin_sculpt_mask_stroke(), "dual: begin mask stroke on B")
	check(doc.sculpt_mask_dab(point_b, 8.0, 1.0, Document.BrushShape.CIRCLE, 1.0),
		"dual: reveal dab on B")
	check(absf(terrain.heights[sample_a] - expected_a) < 0.01,
		"dual: region A still at %.3f during stroke (got %.3f)" % [expected_a, terrain.heights[sample_a]])
	check(doc.preview_after.has(sample_a), "dual: region A preview entry survives mask stroke")
	check(absf(terrain.heights[sample_b] - expected_b) < 0.01, "dual: region B revealed during stroke")
	check(doc.sculpt_mask_dab(point_b, 8.0, 0.0, Document.BrushShape.CIRCLE, 1.0),
		"dual: hide dab on B")
	check(absf(terrain.heights[sample_a] - expected_a) < 0.01, "dual: region A still visible after hide dab")
	check(absf(terrain.heights[sample_b] - base_b) < 0.01, "dual: hide dab returns region B to base")
	check(doc.sculpt_mask_dab(point_b, 8.0, 1.0, Document.BrushShape.CIRCLE, 1.0),
		"dual: final reveal dab on B")
	check(doc.end_sculpt_mask_stroke(), "dual: end mask stroke")
	check(absf(terrain.heights[sample_a] - expected_a) < 0.01, "dual: region A visible after commit")
	check(absf(terrain.heights[sample_b] - expected_b) < 0.01, "dual: region B visible after commit")
	check(doc.preview_after.has(sample_a) and doc.preview_after.has(sample_b),
		"dual: full composition stays on screen after commit")
	check(absf(float(doc.export_heights().get(sample_a, -1.0)) - expected_a) < 0.01,
		"dual: native export agrees on region A")
	check(absf(float(doc.export_heights().get(sample_b, -1.0)) - expected_b) < 0.01,
		"dual: native export agrees on region B")

	# Cancel restores the exact pre-stroke composition of BOTH regions.
	check(doc.begin_sculpt_mask_stroke(), "dual: begin stroke for cancel")
	check(doc.sculpt_mask_dab(point_b, 8.0, 1.0, Document.BrushShape.CIRCLE, 1.0),
		"dual: dab before cancel")
	doc.cancel_sculpt_mask_stroke()
	check(absf(terrain.heights[sample_a] - expected_a) < 0.01, "dual: region A intact after cancel")
	check(absf(terrain.heights[sample_b] - expected_b) < 0.01, "dual: region B intact after cancel")
	check(doc.preview_after.has(sample_a) and doc.preview_after.has(sample_b),
		"dual: composed preview of both regions restored after cancel")

	# Undo/Redo of the committed mask stroke keeps the composition exact: the
	# undo target is the pre-stroke mask (empty), so region B falls back to its
	# masked-out base and redo re-reveals it.
	doc.undo()
	check(absf(terrain.heights[sample_b] - base_b) < 0.01, "dual: undo restores masked-out region B")
	check(absf(terrain.heights[sample_a] - expected_a) < 0.01, "dual: region A survives undo")
	doc.redo()
	check(absf(terrain.heights[sample_b] - expected_b) < 0.01, "dual: redo restores region B")
	check(absf(terrain.heights[sample_a] - expected_a) < 0.01, "dual: region A survives redo")


## T-56 P0: an empty but active Sculpt composition owns the preview. Color
## Preview must not read has_preview() as permission to take that owner; refusal
## must leave every bit of state alone, and an explicit clear is the safe path.
func test_empty_sculpt_color_preview_refusal(fixture: String) -> void:
	var doc := fresh_document(fixture, "empty-sculpt-color-preview")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_sculpt_layer() == 0, "empty-sculpt: add sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 8.0, 20.0, Document.BrushShape.CIRCLE),
		"empty-sculpt: keep a real sculpt delta elsewhere")
	check(doc.add_sculpt_mask(0, 0.0), "empty-sculpt: default-zero mask hides the delta")
	check(doc.sculpt_preview(), "empty-sculpt: compose masked sculpt preview")
	check(doc.has_active_preview_context() and not doc.has_preview(),
		"empty-sculpt: active composition has no pixel buffer")
	check(doc.preview_owner == "sculpt", "empty-sculpt: sculpt owns the empty context")
	check(doc.add_color_layer() == 0, "empty-sculpt: add color layer")
	(doc.color_layers[0] as Dictionary)["samples"] = {sample: {"rgb": 0xff8080, "coverage": 1.0}}
	var history_before := doc.undo_stack.size()
	var revision_before := doc.edit_revision
	var terrain_before := terrain.encode(doc.edits)
	var before_preview: Dictionary = terrain.material_previews.duplicate(true)
	check(not doc.color_preview(), "empty-sculpt: color preview refuses the empty foreign sculpt context")
	check(doc.preview_owner == "sculpt" and doc._sculpt_composition_active,
		"empty-sculpt: refusal keeps sculpt owner and active composition")
	check(terrain.material_previews == before_preview, "empty-sculpt: refusal adds no color buffer")
	check(doc.undo_stack.size() == history_before and doc.edit_revision == revision_before,
		"empty-sculpt: refusal adds no history or edit revision")
	check(terrain.encode(doc.edits) == terrain_before, "empty-sculpt: native terrain untouched")
	check(not doc.show_color_preview({sample: 0xff0000}), "empty-sculpt: direct show also refuses")
	check(doc.preview_owner == "sculpt", "empty-sculpt: direct refusal keeps owner")
	doc.clear_preview()
	check(doc.color_preview(), "empty-sculpt: explicit transition admits color preview")
	check(doc.preview_owner == "color" and terrain.material_previews.has(Terrain.Layer.COLOR),
		"empty-sculpt: transition publishes the color sample")
	unwatch_material_refresh(doc)


## T-56 P0: the mirror gap. An empty active Color composition must not be
## silently consumed when a Sculpt Opacity gesture arms and stages a preview.
## Refusal must leave the owner, layer, preview, gesture UID and history intact.
func test_empty_color_sculpt_opacity_refusal(fixture: String) -> void:
	var doc := fresh_document(fixture, "empty-color-sculpt-opacity")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_sculpt_layer() == 0, "empty-color: add sculpt layer")
	var sample_sculpt := 220 * terrain.dimensions.x + 220
	var sculpt_state := _sculpt_snapshot_for_test(doc)
	(sculpt_state[0] as Dictionary)["deltas"] = {sample_sculpt: 20.0}
	check(doc._commit_sculpt_layers(sculpt_state, doc.active_sculpt_uid), "empty-color: stage sculpt delta")
	var uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	check(doc.add_color_layer() == 0, "empty-color: add color layer")
	check(doc.color_preview(), "empty-color: compose empty color layer")
	# Stage the sculpt delta through the layer API: a real sculpt_dab would
	# leave its own nonempty preview and mask the ownership defect under test.
	check(doc.has_active_preview_context() and not doc.has_preview(),
		"empty-color: active color composition has no pixel buffer")
	check(doc.preview_owner == "color" and doc._color_composition_active,
		"empty-color: color owns the empty context")
	var history_before := doc.undo_stack.size()
	var revision_before := doc.edit_revision
	var terrain_before := terrain.encode(doc.edits)
	var opacity_before := float((doc.sculpt_layers[0] as Dictionary)["opacity"])
	check(not doc.begin_sculpt_opacity_preview(0), "empty-color: opacity gesture refuses the foreign empty context")
	check(doc._sculpt_opacity_preview_uid == -1, "empty-color: refusal leaves no armed gesture UID")
	check(doc.preview_owner == "color" and doc._color_composition_active,
		"empty-color: refusal preserves color owner and composition")
	check(not doc.preview_sculpt_layer_opacity(uid, 0.4),
		"empty-color: staging without a gesture is refused")
	check(doc.undo_stack.size() == history_before and doc.edit_revision == revision_before,
		"empty-color: refusal adds no history or edit revision")
	check(terrain.encode(doc.edits) == terrain_before, "empty-color: native terrain untouched")
	check(is_equal_approx(float((doc.sculpt_layers[0] as Dictionary)["opacity"]), opacity_before),
		"empty-color: committed layer opacity untouched")
	doc.cancel_sculpt_opacity_preview()
	check(doc.preview_owner == "color", "empty-color: cancel on a refused gesture changes nothing")
	doc.clear_preview()
	check(doc.begin_sculpt_opacity_preview(0), "empty-color: explicit transition arms the gesture")
	check(doc.preview_sculpt_layer_opacity(uid, 0.4), "empty-color: staging after transition works")
	check(doc.preview_owner == "sculpt" and doc.has_preview(), "empty-color: transition owns sculpt preview")
	check(doc.commit_sculpt_opacity_preview(uid, 0.4), "empty-color: gesture commits")
	check(is_equal_approx(float((doc.sculpt_layers[0] as Dictionary)["opacity"]), 0.4),
		"empty-color: committed opacity applied")
	check(doc.undo_stack.size() == history_before + 1, "empty-color: commit is one Undo")
	unwatch_material_refresh(doc)


## T-55: the last empty-composition ownership gap. An empty but active Sculpt
## composition must not let a Color Opacity gesture arm or stage; refusal leaves
## the gesture UID, owner, history and native state untouched until the context
## is explicitly cleared.
func test_empty_sculpt_color_opacity_refusal(fixture: String) -> void:
	var doc := fresh_document(fixture, "empty-sculpt-color-opacity")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_sculpt_layer() == 0, "empty-sculpt-op: add sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 8.0, 20.0, Document.BrushShape.CIRCLE),
		"empty-sculpt-op: keep a real sculpt delta elsewhere")
	check(doc.add_sculpt_mask(0, 0.0), "empty-sculpt-op: default-zero mask hides the delta")
	check(doc.sculpt_preview(), "empty-sculpt-op: compose masked sculpt preview")
	check(doc.has_active_preview_context() and not doc.has_preview(),
		"empty-sculpt-op: active sculpt composition has no pixel buffer")
	check(doc.add_color_layer() == 0, "empty-sculpt-op: add color layer")
	var uid := int((doc.color_layers[0] as Dictionary)["uid"])
	var history_before := doc.undo_stack.size()
	var revision_before := doc.edit_revision
	var terrain_before := terrain.encode(doc.edits)
	var mats_before: Dictionary = terrain.material_previews.duplicate(true)
	check(not doc.begin_color_opacity_preview(0),
		"empty-sculpt-op: begin refuses the foreign empty sculpt context")
	check(doc._color_opacity_preview_uid == -1, "empty-sculpt-op: refusal leaves no armed gesture UID")
	check(doc.preview_owner == "sculpt" and doc._sculpt_composition_active,
		"empty-sculpt-op: refusal preserves sculpt owner and composition")
	check(not doc.preview_color_layer_opacity(uid, 0.4), "empty-sculpt-op: staging without a gesture is refused")
	check(doc.preview_owner == "sculpt" and terrain.material_previews == mats_before,
		"empty-sculpt-op: refusal adds no color buffer")
	check(doc.undo_stack.size() == history_before and doc.edit_revision == revision_before,
		"empty-sculpt-op: refusal adds no history or edit revision")
	check(terrain.encode(doc.edits) == terrain_before, "empty-sculpt-op: native terrain untouched")
	doc.cancel_color_opacity_preview()
	check(doc.preview_owner == "sculpt", "empty-sculpt-op: cancel on a refused gesture changes nothing")
	doc.clear_preview()
	check(doc.begin_color_opacity_preview(0), "empty-sculpt-op: explicit transition arms the gesture")
	check(doc.preview_color_layer_opacity(uid, 0.4), "empty-sculpt-op: staging after transition works")
	check(doc.commit_color_opacity_preview(uid, 0.4), "empty-sculpt-op: gesture commits")
	check(is_equal_approx(float((doc.color_layers[0] as Dictionary)["opacity"]), 0.4),
		"empty-sculpt-op: committed opacity applied")
	check(doc.undo_stack.size() == history_before + 1, "empty-sculpt-op: commit is one Undo")
	unwatch_material_refresh(doc)


## T-58 RED: Color Mask must share Sculpt Mask flow physics. Brush pressure is
## the alpha of lerp(previous, target), not the target itself; BELL falloff must
## yield graded strengths; invalid args must refuse without partial mutation.
func test_color_mask_flow_oracles(fixture: String) -> void:
	var doc := fresh_document(fixture, "color-mask-flow")
	var terrain: Terrain = doc.package.terrain
	var sample := 220 * terrain.dimensions.x + 220
	check(doc.add_color_layer() == 0, "flow: add color layer")
	check(doc.add_color_mask(0, 0.0), "flow: add default-zero mask")
	var brush := BrushPanel.new()
	root.add_child(brush)
	brush.set_brush_size(8)
	brush.set_shape(Document.BrushShape.CIRCLE)
	brush.surface.select(Terrain.Layer.COLOR)
	brush.mask_target.set_pressed_no_signal(true)
	brush.mask_reveal.set_pressed_no_signal(true)
	brush.set_pressure(20)
	var undo_before := doc.undo_stack.size()
	check(doc.begin_color_mask_stroke(), "flow: begin color reveal stroke")
	brush.apply_dab(doc, Vector2(220.0, 220.0))
	var samples: Dictionary = ((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(absf(float(samples.get(sample, -1.0)) - 0.2) < 0.005,
		"flow: brush reveal 20%% writes 0.2 (got %.4f)" % float(samples.get(sample, -1.0)))
	brush.mask_reveal.set_pressed_no_signal(false)
	brush.apply_dab(doc, Vector2(220.0, 220.0))
	samples = ((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(absf(float(samples.get(sample, -1.0)) - 0.16) < 0.005,
		"flow: brush hide 20%% from 0.2 removes only 0.04 (got %.4f)" % float(samples.get(sample, -1.0)))
	check(doc.end_color_mask_stroke(), "flow: end color stroke")
	check(doc.undo_stack.size() == undo_before + 1, "flow: color stroke is one Undo")
	brush.queue_free()
	unwatch_material_refresh(doc)


## T-59 RED: mask utilities operate on the canonical sparse representation and
## use the existing one-Undo layer commit lifecycle. No active stroke admitted.
func test_mask_operations(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-operations")
	var terrain: Terrain = doc.package.terrain
	var a := 200 * terrain.dimensions.x + 200
	var b := 201 * terrain.dimensions.x + 201
	check(doc.add_color_layer() == 0, "ops: add color layer")
	check(doc.add_color_mask(0, 0.2), "ops: add color mask default 0.2")
	var mask_data: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	var samples_set: Dictionary = mask_data["samples"]
	samples_set[a] = 0.8
	samples_set[b] = 0.0
	var before := doc.undo_stack.size()
	check(doc.invert_color_mask(0), "ops: invert color mask")
	var mask: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	check(is_equal_approx(float(mask["default"]), 0.8), "ops: inverted default 0.8")
	var samples: Dictionary = mask["samples"]
	check(is_equal_approx(float(samples[a]), 0.2), "ops: inverted A 0.2")
	check(is_equal_approx(float(samples[b]), 1.0), "ops: inverted B 1.0")
	check(doc.undo_stack.size() == before + 1, "ops: invert is one Undo")
	doc.undo()
	mask = (doc.color_layers[0] as Dictionary)["mask"]
	check(is_equal_approx(float(mask["default"]), 0.2), "ops: undo restores default")
	doc.redo()
	check(doc.clear_color_mask_overrides(0), "ops: clear color overrides")
	samples = ((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(samples.is_empty(), "ops: clear removes all sparse overrides")
	check(doc.fill_color_mask(0, 1.0), "ops: fill white")
	mask = (doc.color_layers[0] as Dictionary)["mask"]
	check(is_equal_approx(float(mask["default"]), 1.0), "ops: fill sets default 1")
	check((mask["samples"] as Dictionary).is_empty(), "ops: fill clears overrides")
	check(doc.fill_color_mask(0, 0.0), "ops: fill black")
	check(not doc.fill_color_mask(0, 2.0), "ops: invalid strength refused")
	check(doc.add_sculpt_layer() == 0, "ops: add sculpt layer")
	check(doc.add_sculpt_mask(0, 0.25), "ops: add sculpt mask")
	check(doc.invert_sculpt_mask(0), "ops: invert sculpt mask")
	var smask: Dictionary = (doc.sculpt_layers[0] as Dictionary)["mask"]
	check(is_equal_approx(float(smask["default"]), 0.75), "ops: sculpt inverted default")
	check(doc.clear_sculpt_mask_overrides(0), "ops: clear sculpt overrides")
	check(doc.fill_sculpt_mask(0, 1.0), "ops: sculpt fill white")
	check(doc.invert_color_mask(0) and doc.invert_color_mask(0), "ops: double invert color")
	mask = (doc.color_layers[0] as Dictionary)["mask"]
	check(is_equal_approx(float(mask["default"]), 0.0), "ops: double invert restores default")
	check(doc.invert_sculpt_mask(0) and doc.invert_sculpt_mask(0), "ops: double invert sculpt")
	smask = (doc.sculpt_layers[0] as Dictionary)["mask"]
	check(is_equal_approx(float(smask["default"]), 1.0), "ops: double invert restores sculpt default")
	unwatch_material_refresh(doc)


## T-60 P0: structural mask mutations must not serialize with a staged opacity
## gesture. Refusal is silent: no history, no preview owner change, no mutation.
func test_mask_op_staged_gesture_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-op-staged-admission")
	check(doc.add_color_layer() == 0, "staged: add color layer")
	check(doc.add_color_mask(0, 0.25), "staged: add color mask")
	check(doc.add_sculpt_layer() == 0, "staged: add sculpt layer")
	check(doc.add_sculpt_mask(0, 0.25), "staged: add sculpt mask")
	var color_uid := int((doc.color_layers[0] as Dictionary)["uid"])
	var sculpt_uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	var history := doc.undo_stack.size()
	check(doc.begin_color_opacity_preview(0), "staged: begin color opacity")
	check(doc.preview_color_layer_opacity(color_uid, 0.5), "staged: stage color opacity")
	var owner := doc.preview_owner
	var color_before: Variant = (doc.color_layers[0] as Dictionary).duplicate(true)
	var sculpt_before: Variant = (doc.sculpt_layers[0] as Dictionary).duplicate(true)
	check(not doc.fill_color_mask(0, 1.0), "staged: color fill refused")
	check(not doc.clear_color_mask_overrides(0), "staged: color clear refused")
	check(not doc.invert_color_mask(0), "staged: color invert refused")
	check(not doc.fill_sculpt_mask(0, 0.0), "staged: cross-domain sculpt fill refused")
	check(not doc.clear_sculpt_mask_overrides(0), "staged: cross-domain sculpt clear refused")
	check(not doc.invert_sculpt_mask(0), "staged: cross-domain sculpt invert refused")
	check((doc.color_layers[0] as Dictionary) == color_before, "staged: color layer unchanged on refusal")
	check((doc.sculpt_layers[0] as Dictionary) == sculpt_before, "staged: sculpt layer unchanged on refusal")
	check(doc.undo_stack.size() == history, "staged: no history on refusal")
	check(doc.preview_owner == owner, "staged: preview ownership unchanged on refusal")
	doc.cancel_color_opacity_preview(color_uid)
	check(doc._color_opacity_preview_uid == -1, "staged: cancel releases staged gesture")
	check(doc.fill_color_mask(0, 1.0), "staged: fill admitted after cancel")
	check(doc.commit_color_opacity_preview(color_uid, 0.5) == false, "staged: stale commit refused")
	var new_history := doc.undo_stack.size()
	check(doc.begin_color_opacity_preview(0), "staged: begin second color gesture")
	check(doc.commit_color_opacity_preview(color_uid, 0.75), "staged: commit opacity")
	check(doc.undo_stack.size() == new_history + 1, "staged: legal commit->setter keeps one Undo")
	check(doc._color_opacity_preview_uid == -1, "staged: commit releases staged gesture")
	check(doc.fill_color_mask(0, 0.0), "staged: mask op admitted after commit")
	doc.clear_preview()
	check(doc.begin_sculpt_opacity_preview(0), "staged: begin sculpt opacity")
	check(doc.preview_sculpt_layer_opacity(sculpt_uid, 0.6), "staged: stage sculpt opacity")
	check(not doc.fill_sculpt_mask(0, 1.0), "staged: sculpt fill refused")
	check(not doc.invert_color_mask(0), "staged: cross-domain color invert refused")
	doc.cancel_sculpt_opacity_preview(sculpt_uid)
	check(doc.invert_sculpt_mask(0), "staged: sculpt invert admitted after cancel")


## T-60 P1: a dab that cannot change mask data must not bump revision or
## trigger preview work. History stays empty for the whole no-op stroke.
func test_mask_dab_noop_revision(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-dab-noop")
	var terrain: Terrain = doc.package.terrain
	var index := 200 * terrain.dimensions.x + 200
	var point := Vector2(200.0, 200.0)
	check(doc.add_color_layer() == 0, "noop: add color layer")
	check(doc.add_color_mask(0, 0.5), "noop: add color mask 0.5")
	check(doc.add_sculpt_layer() == 0, "noop: add sculpt layer")
	check(doc.add_sculpt_mask(0, 0.5), "noop: add sculpt mask 0.5")
	var color_history := doc.undo_stack.size()
	var color_revision := doc.color_revision
	check(doc.begin_color_mask_stroke(), "noop: begin color mask stroke")
	check(doc.color_mask_dab(point, 4.0, 1.0, Document.BrushShape.CIRCLE, 0.0), "noop: zero-flow color dab")
	check(doc.color_mask_dab(point, 4.0, 0.5, Document.BrushShape.CIRCLE), "noop: target equals default")
	check(doc.color_revision == color_revision, "noop: color revision unchanged")
	var color_mask: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	check((color_mask["samples"] as Dictionary).is_empty(), "noop: color sparse samples unchanged")
	check(doc.end_color_mask_stroke(), "noop: end color mask stroke")
	check(doc.undo_stack.size() == color_history, "noop: no color history entry")
	var sculpt_revision := doc.sculpt_revision
	check(doc.begin_sculpt_mask_stroke(), "noop: begin sculpt mask stroke")
	check(doc.sculpt_mask_dab(point, 4.0, 1.0, Document.BrushShape.CIRCLE, 0.0), "noop: zero-flow sculpt dab")
	check(doc.sculpt_mask_dab(point, 4.0, 0.5, Document.BrushShape.CIRCLE), "noop: sculpt target equals default")
	check(doc.sculpt_revision == sculpt_revision, "noop: sculpt revision unchanged")
	var sculpt_mask: Dictionary = (doc.sculpt_layers[0] as Dictionary)["mask"]
	check((sculpt_mask["samples"] as Dictionary).is_empty(), "noop: sculpt sparse samples unchanged")
	check(doc.end_sculpt_mask_stroke(), "noop: end sculpt mask stroke")
	check(doc.undo_stack.size() == color_history, "noop: no sculpt history entry")
	var history_after_noop := doc.undo_stack.size()
	check(doc.begin_color_mask_stroke(), "noop: begin real color stroke")
	check(doc.color_mask_dab(point, 4.0, 1.0, Document.BrushShape.CIRCLE), "noop: real color dab")
	check(doc.color_revision > color_revision, "noop: real dab bumps revision")
	check(doc.end_color_mask_stroke(), "noop: end real color stroke")
	check(doc.undo_stack.size() == history_after_noop + 1, "noop: real dab records one Undo")
	check(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"].has(index),
		"noop: real dab writes sparse override")


## T-60 P1: every Fill/Clear/Invert operation has a complete one-Undo/Redo
## lifecycle in both domains, without disturbing layer identity or siblings.
func test_mask_ops_undo_matrix(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-ops-undo-matrix")
	var terrain: Terrain = doc.package.terrain
	var a := 200 * terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "matrix: add color layer")
	check(doc.add_sculpt_layer() == 0, "matrix: add sculpt layer")
	check(doc.add_color_mask(0, 0.2), "matrix: add color mask")
	check(doc.add_sculpt_mask(0, 0.3), "matrix: add sculpt mask")
	var color_mask: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	(color_mask["samples"] as Dictionary)[a] = 0.7
	var sculpt_mask: Dictionary = (doc.sculpt_layers[0] as Dictionary)["mask"]
	(sculpt_mask["samples"] as Dictionary)[a] = 0.6
	var color_uid := int((doc.color_layers[0] as Dictionary)["uid"])
	var sculpt_uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	var actions := [
		[doc.fill_color_mask.bind(0, 1.0), doc.fill_sculpt_mask.bind(0, 1.0), "fill white"],
		[doc.fill_color_mask.bind(0, 0.0), doc.fill_sculpt_mask.bind(0, 0.0), "fill black"],
		[doc.clear_color_mask_overrides.bind(0), doc.clear_sculpt_mask_overrides.bind(0), "clear"],
		[doc.invert_color_mask.bind(0), doc.invert_sculpt_mask.bind(0), "invert"],
	]
	for action in actions:
		var color_callable: Callable = action[0]
		var sculpt_callable: Callable = action[1]
		var label := String(action[2])
		var before_color: Variant = (doc.color_layers[0] as Dictionary).duplicate(true)
		var before_sculpt: Variant = (doc.sculpt_layers[0] as Dictionary).duplicate(true)
		var history := doc.undo_stack.size()
		check(color_callable.call(), "matrix: color " + label)
		check(doc.undo_stack.size() == history + 1, "matrix: color " + label + " one Undo")
		var after_color: Variant = (doc.color_layers[0] as Dictionary).duplicate(true)
		check((doc.sculpt_layers[0] as Dictionary) == before_sculpt, "matrix: color " + label + " isolates sculpt")
		doc.undo()
		check((doc.color_layers[0] as Dictionary) == before_color, "matrix: color " + label + " undo restores")
		doc.redo()
		check((doc.color_layers[0] as Dictionary) == after_color, "matrix: color " + label + " redo restores")
		check(int((doc.color_layers[0] as Dictionary)["uid"]) == color_uid, "matrix: color " + label + " UID stable")
		doc.undo()
		check(sculpt_callable.call(), "matrix: sculpt " + label)
		check(doc.undo_stack.size() == history + 1, "matrix: sculpt " + label + " one Undo")
		var after_sculpt: Variant = (doc.sculpt_layers[0] as Dictionary).duplicate(true)
		check((doc.color_layers[0] as Dictionary) == before_color, "matrix: sculpt " + label + " isolates color")
		doc.undo()
		check((doc.sculpt_layers[0] as Dictionary) == before_sculpt, "matrix: sculpt " + label + " undo restores")
		doc.redo()
		check((doc.sculpt_layers[0] as Dictionary) == after_sculpt, "matrix: sculpt " + label + " redo restores")
		check(int((doc.sculpt_layers[0] as Dictionary)["uid"]) == sculpt_uid, "matrix: sculpt " + label + " UID stable")
		doc.undo()
	check(doc.color_layers.size() == 1 and doc.sculpt_layers.size() == 1, "matrix: layer counts preserved")


## T-60 P1: grayscale mask view is editor-only visualization. It owns a
## separate preview context, never mutates layer data, and restores composition.
func test_mask_grayscale_visualization(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-grayscale")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "gray: add color layer")
	check(doc.add_color_mask(0, 0.5), "gray: add color mask")
	var color_mask: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	(color_mask["samples"] as Dictionary)[sample] = 1.0
	var color_snapshot: Variant = (doc.color_layers[0] as Dictionary).duplicate(true)
	var history := doc.undo_stack.size()
	check(doc.show_mask_grayscale("color"), "gray: color grayscale shown")
	check(doc.preview_owner == "mask_grayscale", "gray: grayscale preview owner")
	check(doc.has_active_preview_context(), "gray: empty grayscale still owns context")
	check((doc.color_layers[0] as Dictionary) == color_snapshot, "gray: layer data unchanged")
	check(doc.undo_stack.size() == history, "gray: no Undo")
	check(not doc.bake_preview(), "gray: bake refused while grayscale active")
	var colors: Dictionary = (terrain.material_previews.get(Terrain.Layer.COLOR, {}) as Dictionary)
	var white := (255 << 16) | (255 << 8) | 255
	var mid_gray := 128 * 0x10101
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == white, "gray: sparse white sample decoded")
	check(terrain.material_value(Terrain.Layer.COLOR, sample + 1) == mid_gray, "gray: default 0.5 decoded")
	check(not doc.show_preview({}, {}, "sculpt"), "gray: foreign preview refused")
	check(doc.preview_owner == "mask_grayscale", "gray: refusal keeps grayscale ownership")
	doc.clear_preview()
	check(not doc.has_active_preview_context(), "gray: exit restores composition")
	check(doc.show_mask_grayscale("sculpt") == false, "gray: no sculpt mask refused")
	check(doc.add_sculpt_layer() == 0, "gray: add sculpt layer")
	check(doc.add_sculpt_mask(0, 0.0), "gray: add sculpt mask")
	var sculpt_mask: Dictionary = (doc.sculpt_layers[0] as Dictionary)["mask"]
	(sculpt_mask["samples"] as Dictionary)[sample] = 1.0
	check(doc.show_mask_grayscale("sculpt"), "gray: sculpt grayscale shown")
	colors = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == white, "gray: sculpt sparse white decoded")
	check(terrain.material_value(Terrain.Layer.COLOR, sample + 1) == 0, "gray: sculpt default black decoded")
	doc.clear_preview()
	((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["enabled"] = false
	check(doc.show_mask_grayscale("color"), "gray: disabled mask shown")
	colors = terrain.material_previews.get(Terrain.Layer.COLOR, {})
	check(terrain.material_value(Terrain.Layer.COLOR, sample + 1) == white, "gray: disabled mask reads full strength")
	doc.clear_preview()


## T-60 P1: mask operations survive Save/Reopen and produce the same Native TER
## as the viewport composition. Sculpt and color domains are checked together.
func test_mask_ops_persistence_export(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-ops-persistence")
	var terrain: Terrain = doc.package.terrain
	var sample := 210 * terrain.dimensions.x + 210
	check(doc.add_color_layer() == 0, "persist: add color layer")
	check(doc.add_sculpt_layer() == 0, "persist: add sculpt layer")
	check(doc.color_dab(Vector2(210.0, 210.0), 4.0, 0xff0000, Document.BrushShape.CIRCLE), "persist: paint RGB")
	doc.clear_preview()
	check(doc.sculpt_dab(Vector2(210.0, 210.0), 4.0, 20.0, Document.BrushShape.CIRCLE), "persist: sculpt delta")
	check(doc.add_color_mask(0, 0.0), "persist: add color mask")
	check(doc.add_sculpt_mask(0, 0.0), "persist: add sculpt mask")
	var color_mask: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	(color_mask["samples"] as Dictionary)[sample] = 1.0
	var sculpt_mask: Dictionary = (doc.sculpt_layers[0] as Dictionary)["mask"]
	(sculpt_mask["samples"] as Dictionary)[sample] = 1.0
	check(doc.invert_color_mask(0), "persist: invert color mask")
	check(doc.fill_sculpt_mask(0, 0.5), "persist: fill sculpt mask gray")
	check(doc.clear_color_mask_overrides(0), "persist: clear color overrides")
	var expected_color: Variant = (doc.color_layers[0] as Dictionary)["mask"].duplicate(true)
	var expected_sculpt: Variant = (doc.sculpt_layers[0] as Dictionary)["mask"].duplicate(true)
	var expected_heights := doc.export_heights()
	var expected_colors := doc.export_colors()
	var writer := Snapshots.new()
	var target := scratch.path_join("mask-ops-persistence.bzmag")
	check(writer.save_project(doc, target), "persist: save BZMAG after mask ops")
	var reopened := Document.new()
	check(reopened.open(target), "persist: reopen BZMAG after mask ops")
	check((reopened.color_layers[0] as Dictionary)["mask"] == expected_color, "persist: exact color mask")
	check((reopened.sculpt_layers[0] as Dictionary)["mask"] == expected_sculpt, "persist: exact sculpt mask")
	check(reopened.export_heights() == expected_heights, "persist: exact sculpt composition after reopen")
	check(reopened.export_colors() == expected_colors, "persist: exact color composition after reopen")
	doc.clear_preview()
	var export_target := scratch.path_join("mask-ops-persistence-export")
	check(writer.export_native(doc, export_target), "persist: native export: " + writer.error)
	var reimport := Package.new()
	check(reimport.open(export_target.path_join(doc.package.source_path.get_file())), "persist: reimport native TER")
	var terrain_after = reimport.terrain
	if terrain_after != null:
		var expected_h := float(expected_heights.get(sample, doc.base_heights[sample]))
		check(absf(terrain_after.heights[sample] - expected_h) < 0.01, "persist: native height matches mask op composition")
		var expected_color_word := int(expected_colors.get(sample, terrain.source_material_value(Terrain.Layer.COLOR, sample)))
		check(terrain_after.material_value(Terrain.Layer.COLOR, sample) == expected_color_word,
			"persist: native RGB matches mask op composition")


## T-60 P0: real UI actions must dispatch to the domain-specific API with
## selected-layer identity and refresh the viewport through the panel signal.
func test_mask_actions_ui_dispatch(fixture: String) -> void:
	var doc := fresh_document(fixture, "mask-actions-ui")
	check(doc.add_color_layer() == 0, "ui: add color layer")
	check(doc.add_color_mask(0, 0.25), "ui: add color mask")
	check(doc.add_sculpt_layer() == 0, "ui: add sculpt layer")
	check(doc.add_sculpt_mask(0, 0.25), "ui: add sculpt mask")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	var messages: Array[String] = []
	panel.mask_actions_applied.connect(func(_domain: String, msg: String): messages.append(msg))
	var popup: PopupMenu = panel.color_mask_actions.get_popup()
	check(popup.get_item_text(0) == "Fill White" and popup.get_item_text(1) == "Fill Black" \
		and popup.get_item_text(2) == "Clear Overrides" and popup.get_item_text(3) == "Invert",
		"ui: mask action labels match commands")
	check(popup.is_item_separator(4), "ui: clipboard actions are separated from the utilities")
	check(popup.get_item_text(5) == "Copy Mask" and popup.get_item_text(6) == "Paste Mask" \
		and popup.get_item_text(7) == "Duplicate Mask to New Layer",
		"ui: selected mask clipboard actions wired")
	check(popup.item_count == 17 and popup.is_item_separator(8)
		and popup.get_item_text(9) == "Save as Preset…" and popup.get_item_text(10) == "Apply Preset"
		and popup.get_item_text(11) == "Rename Preset…" and popup.get_item_text(12) == "Delete Preset"
		and popup.get_item_text(14) == "Draw Rectangle Selection" and popup.get_item_text(15) == "Clear Rectangle"
		and popup.get_item_text(16) == "Invert Rectangle",
		"ui: preset and region actions wired in the existing docked menu")
	check(not panel.color_mask_actions.disabled and not panel.sculpt_mask_actions.disabled,
		"ui: mask actions enabled for masked layers")
	check(not panel.color_mask_gray.disabled and not panel.sculpt_mask_gray.disabled,
		"ui: Gray View enabled for masked layers")
	panel._on_mask_action("color", 0)
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 1.0),
		"ui: Fill White reaches color mask")
	panel._on_mask_action("color", 1)
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 0.0),
		"ui: Fill Black reaches color mask")
	panel._on_mask_action("color", 3)
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 1.0),
		"ui: Invert reaches color mask")
	panel._on_mask_action("sculpt", 1)
	check(is_equal_approx(float(((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 0.0),
		"ui: Fill Black reaches sculpt mask")
	panel._on_mask_action("sculpt", 3)
	check(is_equal_approx(float(((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 1.0),
		"ui: Invert reaches sculpt mask")
	check(messages.size() == 5, "ui: one notification per applied mask action")
	doc.clear_preview()
	panel.refresh()
	panel._on_mask_gray_toggled("color", true)
	check(doc.preview_owner == "mask_grayscale", "ui: Gray View posts grayscale preview")
	check(panel.is_mask_grayscale_active(), "ui: Gray View checkbox state")
	panel._on_mask_gray_toggled("color", false)
	check(doc.preview_owner == "color" and not doc.package.terrain.grayscale_active,
		"ui: Gray View exit recomposes color")
	panel.queue_free()


## T-61: grayscale mode has exactly one domain identity, mirrored by the two
## checkboxes. Drives real checkbox signals instead of calling the callback.
func test_grayscale_domain_ui_state(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-domain-ui")
	check(doc.add_sculpt_layer() == 0, "gray ui: sculpt layer")
	check(doc.add_sculpt_mask(0, 0.0), "gray ui: sculpt mask")
	check(doc.add_color_layer() == 0, "gray ui: color layer")
	check(doc.add_color_mask(0, 0.0), "gray ui: color mask")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.sculpt_mask_gray.set_pressed(true)
	check(panel.active_grayscale_domain == "sculpt", "gray ui: sculpt domain active")
	check(panel.sculpt_mask_gray.button_pressed and not panel.color_mask_gray.button_pressed,
		"gray ui: only sculpt checkbox checked")
	check(doc.mask_grayscale_domain() == "sculpt", "gray ui: document domain is sculpt")
	panel.color_mask_gray.set_pressed(true)
	check(panel.active_grayscale_domain == "color", "gray ui: color domain active")
	check(panel.color_mask_gray.button_pressed and not panel.sculpt_mask_gray.button_pressed,
		"gray ui: only color checkbox checked")
	check(doc.mask_grayscale_domain() == "color", "gray ui: document domain is color")
	panel.color_mask_gray.set_pressed(false)
	check(not panel.is_mask_grayscale_active(), "gray ui: exit clears domain")
	check(not panel.sculpt_mask_gray.button_pressed and not panel.color_mask_gray.button_pressed,
		"gray ui: exit clears both checkboxes")
	panel.sculpt_mask_gray.set_pressed(true)
	panel.refresh()
	check(panel.sculpt_mask_gray.button_pressed and not panel.color_mask_gray.button_pressed,
		"gray ui: refresh preserves sculpt identity")
	var other := fresh_document(fixture, "gray-domain-ui-other")
	panel.bind_document(other)
	check(not panel.is_mask_grayscale_active(), "gray ui: document switch exits gray")
	check(doc.preview_owner != "mask_grayscale", "gray ui: old document gray released")
	panel.queue_free()


func nonwhite_color_index(doc: Document, from: int) -> int:
	var terrain: Terrain = doc.package.terrain
	var white := 0xffffff
	for i in range(from, mini(from + 16384, terrain.heights.size())):
		if terrain.material_value(Terrain.Layer.COLOR, i) != white:
			return i
	return from


## T-61: entering Gray from an active non-destructive composition must be a
## one-click transition, and exit must recompose current layer data.
func test_grayscale_composed_transitions(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-composed-transitions")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "gray transition: color layer")
	check(doc.add_color_mask(0, 0.0), "gray transition: color mask")
	check(doc.color_dab(Vector2(200.0, 200.0), 4.0, 0xff0000, Document.BrushShape.CIRCLE), "gray transition: RGB")
	check(doc.color_preview(), "gray transition: compose color")
	var probe := nonwhite_color_index(doc, sample)
	var composed_rgb := terrain.material_value(Terrain.Layer.COLOR, probe)
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.color_mask_gray.set_pressed(true)
	check(doc.preview_owner == "mask_grayscale", "gray transition: entry from color composition")
	check(terrain.material_value(Terrain.Layer.COLOR, probe) == 0, "gray transition: color mask default black visible")
	panel.color_mask_gray.set_pressed(false)
	check(doc.preview_owner == "color", "gray transition: color owner restored")
	check(terrain.material_value(Terrain.Layer.COLOR, probe) == composed_rgb, "gray transition: color RGB restored")
	doc.clear_preview()
	check(doc.add_sculpt_layer() == 0, "gray transition: sculpt layer")
	check(doc.add_sculpt_mask(0, 0.0), "gray transition: sculpt mask")
	check(doc.sculpt_dab(Vector2(210.0, 210.0), 4.0, 20.0, Document.BrushShape.CIRCLE), "gray transition: sculpt delta")
	check(doc.sculpt_preview(), "gray transition: compose sculpt")
	var composed_height := terrain.heights[sample]
	panel.sculpt_mask_gray.set_pressed(true)
	check(doc.preview_owner == "mask_grayscale", "gray transition: entry from sculpt composition")
	check(absf(terrain.heights[sample] - doc.base_heights[sample]) < 0.01,
		"gray transition: sculpt mask default black visible")
	panel.sculpt_mask_gray.set_pressed(false)
	check(doc.preview_owner == "sculpt", "gray transition: sculpt owner restored")
	check(absf(terrain.heights[sample] - composed_height) < 0.01, "gray transition: sculpt height restored")
	panel.queue_free()


## T-61: mutations inside Gray View must refresh the visualization immediately,
## preserve the owner and produce exactly one Undo/Redo per operation.
func test_grayscale_live_mask_edits(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-live-edits")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	var sculpt_sample := 210 * terrain.dimensions.x + 210
	check(doc.add_color_layer() == 0, "gray live: color layer")
	check(doc.add_color_mask(0, 0.0), "gray live: color mask")
	var probe := nonwhite_color_index(doc, sample)
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.color_mask_gray.set_pressed(true)
	check(doc.preview_owner == "mask_grayscale", "gray live: color gray active")
	var history := doc.undo_stack.size()
	panel._on_mask_action("color", 0)
	check(doc.undo_stack.size() == history + 1, "gray live: Fill White one Undo")
	check(doc.preview_owner == "mask_grayscale", "gray live: Fill White keeps owner")
	check(terrain.material_value(Terrain.Layer.COLOR, probe) == 0xffffff, "gray live: Fill White refreshes gray")
	check(panel.color_mask_gray.button_pressed and not panel.sculpt_mask_gray.button_pressed,
		"gray live: Fill White keeps checkbox identity")
	doc.undo()
	check(doc.preview_owner == "mask_grayscale", "gray live: Undo keeps gray")
	check(terrain.material_value(Terrain.Layer.COLOR, probe) == 0, "gray live: Undo refreshes gray to black")
	doc.redo()
	check(terrain.material_value(Terrain.Layer.COLOR, probe) == 0xffffff, "gray live: Redo refreshes gray to white")
	check(doc.invert_color_mask(0), "gray live: invert API")
	check(terrain.material_value(Terrain.Layer.COLOR, probe) == 0, "gray live: invert refreshes gray")
	# A mask brush dab must update only the touched gray samples immediately; the
	# gray view is the live paint surface, not a full-map rebuild per dab.
	var dab_sample := 210 * terrain.dimensions.x + 230
	check(doc.begin_color_mask_stroke(), "gray live: begin color mask stroke")
	check(doc.color_mask_dab(Vector2(230.0, 210.0), 5.0, 1.0), "gray live: color mask dab")
	var layer_mask: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	var expected_value := 1.0
	if bool(layer_mask["enabled"]):
		expected_value = clampf(float((layer_mask["samples"] as Dictionary).get(dab_sample, float(layer_mask["default"]))), 0.0, 1.0)
	var expected_gray := clampi(int(roundf(expected_value * 255.0)), 0, 255)
	check(int(terrain.grayscale_overlay[dab_sample]) == expected_gray,
		"gray live: a mask dab refreshes the touched gray sample immediately")
	check(terrain.material_value(Terrain.Layer.COLOR, dab_sample) == ((expected_gray << 16) | (expected_gray << 8) | expected_gray),
		"gray live: the dab is visible through the gray material value")
	check(doc.end_color_mask_stroke(), "gray live: end color mask stroke")
	panel.color_mask_gray.set_pressed(false)
	check(doc.preview_owner == "color" and not doc.package.terrain.grayscale_active,
		"gray live: exit recomposes color")

	doc.clear_preview()
	check(doc.add_sculpt_layer() == 0, "gray live: sculpt layer")
	check(doc.add_sculpt_mask(0, 0.0), "gray live: sculpt mask")
	check(doc.sculpt_dab(Vector2(210.0, 210.0), 4.0, 20.0, Document.BrushShape.CIRCLE), "gray live: sculpt delta")
	panel.sculpt_mask_gray.set_pressed(true)
	check(doc.preview_owner == "mask_grayscale", "gray live: sculpt gray active")
	var sculpt_history := doc.undo_stack.size()
	panel._on_mask_action("sculpt", 0)
	check(doc.undo_stack.size() == sculpt_history + 1, "gray live: sculpt Fill White one Undo")
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == 0xffffff,
		"gray live: sculpt Fill White refreshes gray")
	doc.undo()
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == 0,
		"gray live: sculpt Undo restores black mask")
	doc.redo()
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == 0xffffff,
		"gray live: sculpt Redo restores white mask")
	panel.sculpt_mask_gray.set_pressed(false)
	panel.queue_free()


## T-61: selected UID and mask identity stay synchronized with the grayscale
## visualization. Domain switches and mask removal must never show stale data.
func test_grayscale_identity_and_removal(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-identity")
	check(doc.add_color_layer() == 0, "gray identity: color A")
	check(doc.add_color_mask(0, 0.0), "gray identity: color A mask")
	check(doc.add_color_layer() == 1, "gray identity: color B")
	check(doc.add_color_mask(1, 1.0), "gray identity: color B mask")
	var uid_a := int((doc.color_layers[0] as Dictionary)["uid"])
	var uid_b := int((doc.color_layers[1] as Dictionary)["uid"])
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.color_mask_gray.set_pressed(true)
	check(doc.mask_grayscale_uid() == uid_b, "gray identity: starts on active layer")
	panel._on_color_selected(0)
	check(doc.mask_grayscale_uid() == uid_a, "gray identity: layer switch recomputes selected mask")
	check(panel.color_mask_gray.button_pressed, "gray identity: layer switch keeps domain")
	panel._on_color_mask_toggled()
	check(doc.preview_owner != "mask_grayscale", "gray identity: mask removal exits gray")
	check(not panel.is_mask_grayscale_active(), "gray identity: mask removal clears UI")
	check(not panel.color_mask_gray.button_pressed and not panel.sculpt_mask_gray.button_pressed,
		"gray identity: mask removal clears checkboxes")
	doc.undo()
	panel.bind_document(doc)
	check(doc.preview_owner != "mask_grayscale", "gray identity: undo removal does not resurrect gray")
	panel.queue_free()


## T-61: Grayscale View is editor-only. Mask edits performed in Gray must reach
## the recomposed viewport, BZMAG and independently reimported Native TER.
func test_grayscale_export_after_edits(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-export")
	var terrain: Terrain = doc.package.terrain
	var sample := 210 * terrain.dimensions.x + 210
	check(doc.add_sculpt_layer() == 0, "gray export: sculpt layer")
	check(doc.sculpt_dab(Vector2(210.0, 210.0), 4.0, 20.0, Document.BrushShape.CIRCLE), "gray export: delta")
	check(doc.add_sculpt_mask(0, 0.0), "gray export: sculpt mask")
	check(doc.add_color_layer() == 0, "gray export: color layer")
	check(doc.color_dab(Vector2(210.0, 210.0), 4.0, 0xff0000, Document.BrushShape.CIRCLE), "gray export: RGB")
	check(doc.add_color_mask(0, 0.0), "gray export: color mask")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	var expected_h := float(doc.base_heights[sample]) + 20.0
	panel.color_mask_gray.set_pressed(true)
	panel._on_mask_action("color", 0)
	check(doc.preview_owner == "mask_grayscale", "gray export: color gray stays active after edit")
	panel.color_mask_gray.set_pressed(false)
	var expected_color := 0xff0000
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == expected_color,
		"gray export: viewport shows revealed RGB")
	panel.sculpt_mask_gray.set_pressed(true)
	panel._on_mask_action("sculpt", 0)
	check(doc.preview_owner == "mask_grayscale", "gray export: sculpt gray stays active after edit")
	panel.sculpt_mask_gray.set_pressed(false)
	check(absf(float(doc.export_heights().get(sample, doc.base_heights[sample])) - expected_h) < 0.01,
		"gray export: sculpt composition revealed after gray")
	doc.clear_preview()
	var writer := Snapshots.new()
	var project := scratch.path_join("gray-export.bzmag")
	check(writer.save_project(doc, project), "gray export: save BZMAG")
	var reopened := Document.new()
	check(reopened.open(project), "gray export: reopen BZMAG")
	check(is_equal_approx(float(((reopened.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 1.0),
		"gray export: sculpt mask default persisted")
	check(is_equal_approx(float(((reopened.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 1.0),
		"gray export: color mask default persisted")
	var target := scratch.path_join("gray-export-native")
	check(writer.export_native(doc, target), "gray export: native export: " + writer.error)
	var reimport := Package.new()
	check(reimport.open(target.path_join(doc.package.source_path.get_file())), "gray export: reimport TER")
	var reimported := reimport.terrain
	if reimported != null:
		check(absf(reimported.heights[sample] - expected_h) < 0.01, "gray export: native height matches viewport")
		check(reimported.material_value(Terrain.Layer.COLOR, sample) == expected_color,
			"gray export: native RGB matches viewport")
	panel.queue_free()


## T-62 P0: Cancel Active Preview must end the whole logical preview context,
## not only the ones with populated preview buffers. Gray View is logically
## active with an empty preview dictionary, so this is the exact document path
## Editor.clear_active_preview() takes for a live grayscale visualization.
func test_grayscale_cancel_releases_context(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-cancel")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "gray cancel: color layer")
	check(doc.add_color_mask(0, 1.0), "gray cancel: color mask")
	check(doc.color_dab(Vector2(200.0, 200.0), 4.0, 0xff0000, Document.BrushShape.CIRCLE),
		"gray cancel: RGB dab")
	check(doc.color_preview(), "gray cancel: composed color")
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == 0xff0000, "gray cancel: composed RGB visible")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.color_mask_gray.set_pressed(true)
	check(doc.preview_owner == "mask_grayscale", "gray cancel: gray context live")
	check(terrain.grayscale_active and terrain.grayscale_overlay.size() == terrain.heights.size(),
		"gray cancel: packed overlay live")
	check(not doc.has_preview() and doc.has_active_preview_context(),
		"gray cancel: empty buffers but logical context")
	var history := doc.undo_stack.size()
	doc.clear_preview()
	check(doc.mask_grayscale_domain() == "" and doc.mask_grayscale_uid() == -1,
		"gray cancel: gray identity released")
	check(doc.preview_owner == "" and not doc.has_active_preview_context(),
		"gray cancel: preview context ended")
	check(not terrain.grayscale_active and terrain.grayscale_overlay.is_empty(),
		"gray cancel: packed overlay released")
	check(String(doc._grayscale_restore_owner) == "" and (doc._grayscale_restore_materials as Dictionary).is_empty() \
			and (doc._grayscale_restore_values as Dictionary).is_empty(),
		"gray cancel: restore snapshots released")
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == terrain.committed_material_value(Terrain.Layer.COLOR, sample),
		"gray cancel: display matches committed terrain")
	check(doc.undo_stack.size() == history, "gray cancel: zero Undo")
	check((doc.color_layers[0] as Dictionary).get("mask", null) is Dictionary,
		"gray cancel: committed mask intact")
	# Empty sculpt mask: no composed samples at all, still a live gray context.
	check(doc.add_sculpt_layer() == 0, "gray cancel: sculpt layer")
	check(doc.add_sculpt_mask(0, 0.0), "gray cancel: empty sculpt mask")
	panel.sculpt_mask_gray.set_pressed(true)
	check(doc.preview_owner == "mask_grayscale" and doc.mask_grayscale_domain() == "sculpt",
		"gray cancel: empty sculpt gray live")
	doc.clear_preview()
	check(not terrain.grayscale_active and doc.preview_owner == "" and doc.mask_grayscale_uid() == -1,
		"gray cancel: empty mask context ended")
	panel.queue_free()


## T-62 P0: a history step that removes the mask Gray View displays must never
## leave a ghost visualization, a dangling UID or an extra Undo entry.
func test_grayscale_history_removes_displayed_mask(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-history-removal")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_color_layer() == 0, "gray history: color layer")
	check(doc.color_dab(Vector2(200.0, 200.0), 4.0, 0xff0000, Document.BrushShape.CIRCLE),
		"gray history: RGB dab")
	doc.clear_preview()
	check(doc.add_color_mask(0, 0.0), "gray history: color mask")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.color_mask_gray.set_pressed(true)
	check(doc.preview_owner == "mask_grayscale", "gray history: gray live")
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == 0, "gray history: black mask displayed")
	var history := doc.undo_stack.size()
	doc.undo()
	check(doc.undo_stack.size() == history - 1, "gray history: Undo consumed exactly one entry")
	check((doc.color_layers[0] as Dictionary).get("mask", null) == null, "gray history: mask removed by Undo")
	check(doc.mask_grayscale_domain() == "" and doc.mask_grayscale_uid() == -1,
		"gray history: gray identity released")
	check(not terrain.grayscale_active and terrain.grayscale_overlay.is_empty(),
		"gray history: no stale overlay")
	check(doc.preview_owner != "mask_grayscale", "gray history: owner no longer claims gray")
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == 0xff0000,
		"gray history: committed RGB visible after Undo")
	doc.redo()
	check((doc.color_layers[0] as Dictionary).get("mask", null) is Dictionary, "gray history: Redo restores mask")
	check(doc.preview_owner != "mask_grayscale" and not terrain.grayscale_active,
		"gray history: Redo does not resurrect gray")
	check(terrain.material_value(Terrain.Layer.COLOR, sample) == 0xffffff,
		"gray history: Redo recomposes the masked layer out again")
	# Sculpt domain: heights must return to the committed composition.
	doc.clear_preview()
	check(doc.add_sculpt_layer() == 0, "gray history: sculpt layer")
	check(doc.sculpt_dab(Vector2(210.0, 210.0), 4.0, 20.0, Document.BrushShape.CIRCLE),
		"gray history: sculpt delta")
	doc.clear_preview()
	check(doc.add_sculpt_mask(0, 0.0), "gray history: sculpt mask")
	panel.sculpt_mask_gray.set_pressed(true)
	var sculpt_sample := 210 * terrain.dimensions.x + 210
	var sculpt_composed := float(doc.base_heights[sculpt_sample]) + 20.0
	doc.undo()
	check(doc.mask_grayscale_domain() == "" and not terrain.grayscale_active,
		"gray history: sculpt gray released")
	check(absf(terrain.heights[sculpt_sample] - sculpt_composed) < 0.01,
		"gray history: sculpt composition visible after Undo")
	# T-62: the ghost-free state must also be the state that saves and exports.
	var writer := Snapshots.new()
	var project := scratch.path_join("gray-history-removal.bzmag")
	check(writer.save_project(doc, project), "gray history: save BZMAG after the mask-removing Undo")
	var reopened := Document.new()
	check(reopened.open(project), "gray history: reopen BZMAG after the mask-removing Undo")
	check((reopened.sculpt_layers[0] as Dictionary).get("mask", null) == null,
		"gray history: the removed sculpt mask stays removed")
	check(reopened.package.terrain == null or not reopened.package.terrain.grayscale_active,
		"gray history: the gray overlay is never serialized")
	var expected_heights := doc.export_heights()
	var expected_colors := doc.export_colors()
	doc.clear_preview()
	var target := scratch.path_join("gray-history-removal-native")
	check(writer.export_native(doc, target), "gray history: native export after the mask-removing Undo: " + writer.error)
	var reimport := Package.new()
	check(reimport.open(target.path_join(doc.package.source_path.get_file())), "gray history: reimport native TER")
	var reimported = reimport.terrain
	if reimported != null:
		check(absf(reimported.heights[sculpt_sample] - float(expected_heights.get(sculpt_sample, doc.base_heights[sculpt_sample]))) < 0.01,
			"gray history: native height matches the committed composition")
		check(reimported.material_value(Terrain.Layer.COLOR, sample) == int(expected_colors.get(sample, terrain.source_material_value(Terrain.Layer.COLOR, sample))),
			"gray history: native RGB matches the committed composition")
	panel.queue_free()


func _top_pixel(top: TopView, start: Vector2i, x: int, y: int) -> Color:
	var image: Image = top._tile_images.get(start, null)
	if image == null:
		return Color(-1.0, -1.0, -1.0, 1.0)
	return image.get_pixel(x, y)


## T-62 P1: Gray View must show the mask in the 2D viewport from the user's
## current material mode, and that mode must survive the entry/exit round trip.
func test_top_view_grayscale_parity(fixture: String) -> void:
	var doc := fresh_document(fixture, "top-gray")
	var terrain: Terrain = doc.package.terrain
	check(doc.add_sculpt_layer() == 0, "top gray: sculpt layer")
	check(doc.add_sculpt_mask(0, 0.0), "top gray: sculpt mask")
	var mask: Dictionary = (doc.sculpt_layers[0] as Dictionary)["mask"]
	(mask["samples"] as Dictionary)[2] = 1.0
	var top := TopView.new()
	top.palette = {"background": Color(0.0, 0.0, 0.0), "surface": Color(0.2, 0.2, 0.2),
		"textPrimary": Color(1.0, 1.0, 1.0), "compareBack": Color(0.0, 0.0, 0.0),
		"bevelLight": Color(0.6, 0.6, 0.6), "accentTeal": Color(0.0, 0.6, 0.6),
		"borderHighlight": Color(1.0, 1.0, 0.0)}
	root.add_child(top)
	top.size = Vector2(400, 400)
	top.bind(doc)
	var height_pixel := _top_pixel(top, Vector2i.ZERO, 0, 0)
	check(top.preview_layer == Terrain.Layer.HEIGHT, "top gray: starts in Height View")
	check(doc.show_mask_grayscale("sculpt"), "top gray: gray overlay posted")
	top.refresh(Rect2i(Vector2i.ZERO, terrain.dimensions))
	check(top.preview_layer == Terrain.Layer.HEIGHT, "top gray: Height View preserved during Gray")
	check(_top_pixel(top, Vector2i.ZERO, 0, 0).is_equal_approx(Color8(0, 0, 0)),
		"top gray: Height View shows mask default")
	check(_top_pixel(top, Vector2i.ZERO, 1, 0).is_equal_approx(Color8(255, 255, 255)),
		"top gray: Height View shows sparse full strength")
	doc.exit_mask_grayscale()
	check(not terrain.grayscale_active, "top gray: exit clears the overlay")
	top.refresh(Rect2i(Vector2i.ZERO, terrain.dimensions))
	check(top.preview_layer == Terrain.Layer.HEIGHT, "top gray: Height View restored after Gray")
	check(_top_pixel(top, Vector2i.ZERO, 0, 0).is_equal_approx(height_pixel),
		"top gray: Height shading restored after Gray")
	top.show_material(Terrain.Layer.TILES, 0)
	# A full-map mode switch is budgeted across frames now; finish it before
	# reading the raster so this compares tile shading with tile shading.
	if top.has_method("drain_surface_rebuild"):
		top.drain_surface_rebuild()
	var tiles_pixel := _top_pixel(top, Vector2i.ZERO, 0, 0)
	check(doc.show_mask_grayscale("sculpt"), "top gray: gray overlay posted in Tile View")
	top.refresh(Rect2i(Vector2i.ZERO, terrain.dimensions))
	check(_top_pixel(top, Vector2i.ZERO, 1, 0).is_equal_approx(Color8(255, 255, 255)),
		"top gray: Tile View shows mask")
	doc.exit_mask_grayscale()
	top.refresh(Rect2i(Vector2i.ZERO, terrain.dimensions))
	check(top.preview_layer == Terrain.Layer.TILES and top.preview_tile_lane == 0,
		"top gray: Tile View restored")
	check(_top_pixel(top, Vector2i.ZERO, 0, 0).is_equal_approx(tiles_pixel),
		"top gray: Tile shading restored after Gray")
	top.queue_free()


## T-63 P0: entering Gray View from a composed visualization must snapshot that
## visualization for the whole session. show_mask_grayscale() -> show_preview()
## -> clear_preview() -> _reset_grayscale_state() used to wipe the freshly
## captured restore fields before the visualization was even visible, so exit
## fell back to the Gray domain instead of the owner the user came from.
func test_grayscale_restore_snapshot_integrity(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-restore-integrity")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_sculpt_layer() == 0, "gray restore: sculpt layer")
	check(doc.sculpt_dab(Vector2(200.0, 200.0), 4.0, 20.0, Document.BrushShape.CIRCLE),
		"gray restore: sculpt delta")
	check(doc.add_sculpt_mask(0, 1.0), "gray restore: sculpt mask")
	check(doc.sculpt_preview(), "gray restore: sculpt composition")
	check(doc.preview_owner == "sculpt" and doc.has_preview(), "gray restore: sculpt owns the document")
	var sculpt_height := terrain.heights[sample]
	check(doc.add_color_layer() == 0, "gray restore: color layer")
	check(doc.add_color_mask(0, 0.5), "gray restore: color mask")
	var history := doc.undo_stack.size()
	check(doc.show_mask_grayscale("color"), "gray restore: color gray shown from a sculpt composition")
	check(String(doc._grayscale_restore_owner) == "sculpt",
		"gray restore: incoming owner survives the gray entry (got '%s')" % String(doc._grayscale_restore_owner))
	check(doc._grayscale_restore_sculpt, "gray restore: sculpt composition flag survives the gray entry")
	check(not (doc._grayscale_restore_values as Dictionary).is_empty(),
		"gray restore: incoming heights survive the gray entry")
	var exited := doc.exit_mask_grayscale()
	check(exited == "sculpt", "gray restore: exit reports the original owner (got '%s')" % exited)
	check(doc.preview_owner == "sculpt",
		"gray restore: original sculpt owner restored (got '%s')" % doc.preview_owner)
	check(absf(terrain.heights[sample] - sculpt_height) < 0.01,
		"gray restore: original heights restored (%.3f vs %.3f)" % [terrain.heights[sample], sculpt_height])
	check(not terrain.grayscale_active and doc.mask_grayscale_uid() == -1,
		"gray restore: gray visualization released after exit")
	check(String(doc._grayscale_restore_owner) == "" and (doc._grayscale_restore_values as Dictionary).is_empty()
			and (doc._grayscale_restore_materials as Dictionary).is_empty(),
		"gray restore: restore snapshots released after exit")
	check(doc.undo_stack.size() == history, "gray restore: visualization switching records no Undo")

	# Mirror direction: a Color composition entered through Sculpt Gray must come
	# back as the same Color composition, RGB samples included.
	var mirror := fresh_document(fixture, "gray-restore-mirror")
	var mirror_terrain: Terrain = mirror.package.terrain
	check(mirror.add_color_layer() == 0, "gray mirror: color layer")
	check(mirror.add_color_mask(0, 1.0), "gray mirror: color mask")
	check(mirror.color_dab(Vector2(200.0, 200.0), 4.0, 0xff0000, Document.BrushShape.CIRCLE),
		"gray mirror: RGB dab")
	check(mirror.color_preview(), "gray mirror: color composition")
	var composed_rgb := mirror_terrain.material_value(Terrain.Layer.COLOR, sample)
	check(mirror.add_sculpt_layer() == 0, "gray mirror: sculpt layer")
	check(mirror.add_sculpt_mask(0, 0.0), "gray mirror: sculpt mask")
	var mirror_history := mirror.undo_stack.size()
	check(mirror.show_mask_grayscale("sculpt"), "gray mirror: sculpt gray shown from a color composition")
	check(String(mirror._grayscale_restore_owner) == "color",
		"gray mirror: incoming color owner survives the gray entry (got '%s')" % String(mirror._grayscale_restore_owner))
	check(mirror._grayscale_restore_color, "gray mirror: color composition flag survives the gray entry")
	var mirror_exit := mirror.exit_mask_grayscale()
	check(mirror_exit == "color", "gray mirror: exit reports the original owner (got '%s')" % mirror_exit)
	check(mirror.preview_owner == "color",
		"gray mirror: original color owner restored (got '%s')" % mirror.preview_owner)
	check(mirror_terrain.material_value(Terrain.Layer.COLOR, sample) == composed_rgb,
		"gray mirror: original RGB restored")
	check(mirror.undo_stack.size() == mirror_history, "gray mirror: visualization switching records no Undo")


## T-63 P0: one Gray session may switch domains. The snapshot of the
## visualization the user entered from must survive that switch, so leaving the
## session still returns to the original owner.
func test_grayscale_domain_switch_keeps_restore(fixture: String) -> void:
	var doc := fresh_document(fixture, "gray-domain-switch")
	var terrain: Terrain = doc.package.terrain
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_sculpt_layer() == 0, "gray switch: sculpt layer")
	check(doc.sculpt_dab(Vector2(200.0, 200.0), 4.0, 20.0, Document.BrushShape.CIRCLE),
		"gray switch: sculpt delta")
	check(doc.add_sculpt_mask(0, 1.0), "gray switch: sculpt mask")
	check(doc.sculpt_preview(), "gray switch: sculpt composition")
	var sculpt_height := terrain.heights[sample]
	check(doc.add_color_layer() == 0, "gray switch: color layer")
	check(doc.add_color_mask(0, 0.5), "gray switch: color mask")
	check(doc.show_mask_grayscale("color"), "gray switch: color gray")
	check(doc.show_mask_grayscale("sculpt"), "gray switch: sculpt gray in the same session")
	check(doc.mask_grayscale_domain() == "sculpt", "gray switch: document follows the new domain")
	check(String(doc._grayscale_restore_owner) == "sculpt",
		"gray switch: incoming owner survives a domain switch (got '%s')" % String(doc._grayscale_restore_owner))
	check(doc._grayscale_restore_sculpt, "gray switch: incoming composition flag survives a domain switch")
	var exited := doc.exit_mask_grayscale()
	check(exited == "sculpt", "gray switch: exit reports the original owner (got '%s')" % exited)
	check(doc.preview_owner == "sculpt",
		"gray switch: original sculpt owner restored (got '%s')" % doc.preview_owner)
	check(absf(terrain.heights[sample] - sculpt_height) < 0.01, "gray switch: original heights restored")
	check(String(doc._grayscale_restore_owner) == "", "gray switch: snapshots released after exit")


## T-63 P0: native terrain and water strokes must refuse an active logical
## preview context, not only a populated preview buffer. Gray View and an empty
## non-destructive composition own the surface with has_preview() == false.
func test_native_stroke_logical_preview_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "native-logical-admission")
	var terrain: Terrain = doc.package.terrain
	check(doc.add_color_layer() == 0, "native admit: color layer")
	check(doc.add_color_mask(0, 1.0), "native admit: full color mask")
	check(doc.show_mask_grayscale("color"), "native admit: color gray shown")
	check(not doc.has_preview() and doc.has_active_preview_context(),
		"native admit: gray context is logically active with empty buffers")
	var revision := doc.edit_revision
	var history := doc.undo_stack.size()
	check(not doc.begin_stroke(Terrain.Layer.HEIGHT), "native admit: height stroke refused under Gray View")
	check(not doc.stroke_active, "native admit: refusal starts no terrain transaction")
	check(not doc.begin_water_stroke(), "native admit: water stroke refused under Gray View")
	check(not doc.water_stroke_active, "native admit: refusal starts no water transaction")
	check(doc.preview_owner == "mask_grayscale" and terrain.grayscale_active,
		"native admit: gray ownership and overlay kept")
	check(doc.edit_revision == revision and doc.undo_stack.size() == history,
		"native admit: refusals mutate nothing")

	# Empty Color composition: ownership without a single changed sample.
	var color_doc := fresh_document(fixture, "native-empty-color")
	check(color_doc.add_color_layer() == 0, "native admit: empty color layer")
	check(color_doc.add_color_mask(0, 1.0), "native admit: empty color mask")
	check(color_doc.color_preview(), "native admit: empty color composition")
	check(color_doc.preview_owner == "color" and color_doc.has_active_preview_context()
			and not color_doc.has_preview(),
		"native admit: empty color composition owns the document")
	check(not color_doc.begin_stroke(Terrain.Layer.HEIGHT),
		"native admit: height stroke refused under an empty color composition")
	check(not color_doc.begin_water_stroke(),
		"native admit: water stroke refused under an empty color composition")
	check(color_doc.preview_owner == "color", "native admit: color ownership kept")

	# Empty Sculpt composition: nothing is posted, the composition still owns.
	var sculpt_doc := fresh_document(fixture, "native-empty-sculpt")
	check(sculpt_doc.add_sculpt_layer() == 0, "native admit: sculpt layer")
	check(sculpt_doc.sculpt_dab(Vector2(220.0, 220.0), 8.0, 20.0, Document.BrushShape.CIRCLE),
		"native admit: sculpt delta")
	check(sculpt_doc.add_sculpt_mask(0, 0.0), "native admit: default-zero sculpt mask")
	check(sculpt_doc.sculpt_preview(), "native admit: empty sculpt composition")
	check(sculpt_doc.has_active_preview_context() and not sculpt_doc.has_preview(),
		"native admit: empty sculpt composition owns the document")
	check(not sculpt_doc.begin_water_stroke(), "native admit: water stroke refused under an empty sculpt composition")
	check(not sculpt_doc.begin_stroke(Terrain.Layer.HEIGHT),
		"native admit: height stroke refused under an empty sculpt composition")
	check(sculpt_doc.preview_owner == "sculpt", "native admit: sculpt ownership kept")

	# Positive control: with no preview context the native strokes still start.
	var plain := fresh_document(fixture, "native-plain-admission")
	check(plain.begin_stroke(Terrain.Layer.HEIGHT), "native admit: stroke admitted without a preview context")
	plain.end_stroke()
	check(plain.begin_water_stroke(), "native admit: water stroke admitted without a preview context")
	plain.end_water_stroke(Terrain.Layer.COLOR)


## T-63 P0: staged opacity gestures are document-level transactions. A gesture
## started in one domain must refuse a stroke admitted by the other domain, and
## native/water strokes must refuse both.
func test_cross_domain_gesture_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "cross-domain-gesture")
	check(doc.add_sculpt_layer() == 0, "gesture: sculpt layer")
	check(doc.add_sculpt_mask(0, 0.2), "gesture: sculpt mask")
	check(doc.add_color_layer() == 0, "gesture: color layer")
	check(doc.add_color_mask(0, 0.2), "gesture: color mask")
	var sculpt_uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	var color_uid := int((doc.color_layers[0] as Dictionary)["uid"])
	var history := doc.undo_stack.size()
	var color_before: Variant = (doc.color_layers[0] as Dictionary).duplicate(true)
	var sculpt_before: Variant = (doc.sculpt_layers[0] as Dictionary).duplicate(true)
	check(doc.begin_sculpt_opacity_preview(0), "gesture: begin sculpt opacity")
	check(doc._sculpt_opacity_preview_uid == sculpt_uid and not doc.has_preview(),
		"gesture: staged sculpt gesture posts no preview")
	check(not doc.begin_color_mask_stroke(), "gesture: sculpt gesture refuses color mask stroke")
	check(not doc.color_mask_stroke_active, "gesture: refusal starts no color mask transaction")
	check(not doc.begin_color_stroke(), "gesture: sculpt gesture refuses color stroke")
	check(not doc.color_stroke_active, "gesture: refusal starts no color stroke transaction")
	check(not doc.begin_stroke(Terrain.Layer.HEIGHT), "gesture: sculpt gesture refuses native height stroke")
	check(not doc.stroke_active, "gesture: refusal starts no native transaction")
	check(not doc.begin_water_stroke(), "gesture: sculpt gesture refuses water stroke")
	check(not doc.water_stroke_active, "gesture: refusal starts no water transaction")
	check((doc.color_layers[0] as Dictionary) == color_before and (doc.sculpt_layers[0] as Dictionary) == sculpt_before,
		"gesture: refusals leave both layers intact")
	check(doc.undo_stack.size() == history, "gesture: refusals record no history")
	check(doc.commit_sculpt_opacity_preview(sculpt_uid, 0.6), "gesture: own commit stays legal")
	check(doc._sculpt_opacity_preview_uid == -1, "gesture: own commit releases the gesture")
	check(doc.undo_stack.size() == history + 1, "gesture: own commit records exactly one Undo")

	# Mirror direction: a staged Color gesture owns the document too.
	var mirror := fresh_document(fixture, "cross-domain-gesture-mirror")
	check(mirror.add_sculpt_layer() == 0, "gesture mirror: sculpt layer")
	check(mirror.add_sculpt_mask(0, 0.2), "gesture mirror: sculpt mask")
	check(mirror.add_color_layer() == 0, "gesture mirror: color layer")
	check(mirror.add_color_mask(0, 0.2), "gesture mirror: color mask")
	var mirror_color_uid := int((mirror.color_layers[0] as Dictionary)["uid"])
	var mirror_sculpt_uid := int((mirror.sculpt_layers[0] as Dictionary)["uid"])
	var mirror_history := mirror.undo_stack.size()
	var mirror_color_before: Variant = (mirror.color_layers[0] as Dictionary).duplicate(true)
	var mirror_sculpt_before: Variant = (mirror.sculpt_layers[0] as Dictionary).duplicate(true)
	check(mirror.begin_color_opacity_preview(0), "gesture mirror: begin color opacity")
	check(mirror._color_opacity_preview_uid == mirror_color_uid and not mirror.has_preview(),
		"gesture mirror: staged color gesture posts no preview")
	check(not mirror.begin_sculpt_mask_stroke(), "gesture mirror: color gesture refuses sculpt mask stroke")
	check(not mirror.sculpt_mask_stroke_active, "gesture mirror: refusal starts no sculpt mask transaction")
	check(not mirror.begin_sculpt_stroke(), "gesture mirror: color gesture refuses sculpt stroke")
	check(not mirror.sculpt_stroke_active, "gesture mirror: refusal starts no sculpt stroke transaction")
	check(not mirror.begin_stroke(Terrain.Layer.HEIGHT), "gesture mirror: color gesture refuses native height stroke")
	check(not mirror.stroke_active, "gesture mirror: refusal starts no native transaction")
	check(not mirror.begin_water_stroke(), "gesture mirror: color gesture refuses water stroke")
	check(not mirror.water_stroke_active, "gesture mirror: refusal starts no water transaction")
	check((mirror.color_layers[0] as Dictionary) == mirror_color_before
			and (mirror.sculpt_layers[0] as Dictionary) == mirror_sculpt_before,
		"gesture mirror: refusals leave both layers intact")
	check(mirror.undo_stack.size() == mirror_history, "gesture mirror: refusals record no history")
	check(mirror.commit_color_opacity_preview(mirror_color_uid, 0.7), "gesture mirror: own color commit stays legal")
	check(mirror._color_opacity_preview_uid == -1, "gesture mirror: own color commit releases the gesture")
	check(mirror.undo_stack.size() == mirror_history + 1, "gesture mirror: own color commit records one Undo")
	check(mirror.begin_sculpt_opacity_preview(0), "gesture mirror: sculpt gesture admitted after the commit")
	mirror.cancel_sculpt_opacity_preview(mirror_sculpt_uid)


## T-63 P1: a second BEGIN during an unfinished Sculpt opacity gesture must be
## refused outright: the original staged identity, value and commit path stay
## exactly as they were, mirroring the Color domain contract.
func test_sculpt_opacity_reentrant_begin(fixture: String) -> void:
	var doc := fresh_document(fixture, "sculpt-opacity-reentrancy")
	check(doc.add_sculpt_layer() == 0, "reentrant: first sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 8.0, 20.0, Document.BrushShape.CIRCLE),
		"reentrant: sculpt delta")
	check(doc.add_sculpt_layer() == 1, "reentrant: second sculpt layer")
	var first_uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	var second_uid := int((doc.sculpt_layers[1] as Dictionary)["uid"])
	var second_before: float = float((doc.sculpt_layers[1] as Dictionary)["opacity"])
	var history := doc.undo_stack.size()
	check(doc.begin_sculpt_opacity_preview(0), "reentrant: first BEGIN")
	check(doc._sculpt_opacity_preview_uid == first_uid, "reentrant: gesture identity staged")
	check(doc.preview_sculpt_layer_opacity(first_uid, 0.4), "reentrant: staged value 0.4")
	var staged: float = float(doc._sculpt_opacity_preview_value)
	check(not doc.begin_sculpt_opacity_preview(1), "reentrant: second BEGIN refused")
	check(doc._sculpt_opacity_preview_uid == first_uid, "reentrant: original gesture identity preserved")
	check(is_equal_approx(float(doc._sculpt_opacity_preview_value), staged), "reentrant: original staged value preserved")
	check(not doc.preview_sculpt_layer_opacity(second_uid, 0.9), "reentrant: foreign staged value refused")
	check(is_equal_approx(float((doc.sculpt_layers[1] as Dictionary)["opacity"]), second_before),
		"reentrant: refused layer untouched")
	check(doc.commit_sculpt_opacity_preview(first_uid, 0.5), "reentrant: original commit still legal after refusal")
	check(is_equal_approx(float((doc.sculpt_layers[0] as Dictionary)["opacity"]), 0.5),
		"reentrant: original gesture committed")
	check(is_equal_approx(float((doc.sculpt_layers[1] as Dictionary)["opacity"]), second_before),
		"reentrant: second layer never edited")
	check(doc.undo_stack.size() == history + 1, "reentrant: exactly one Undo for the original gesture")
	check(doc.begin_sculpt_opacity_preview(1), "reentrant: BEGIN admitted after the commit")
	doc.cancel_sculpt_opacity_preview(second_uid)


## T-63 Stage B: the Selected Mask workflow. Copy is read-only and detached from
## the live layer, Paste is one Undo (or none for a no-op) and validates the
## payload against the target document first, and Duplicate creates a layer that
## owns an independent mask copy instead of sharing one mutable dictionary.
func test_selected_mask_workflow(fixture: String) -> void:
	var doc := fresh_document(fixture, "selected-mask-workflow")
	var terrain: Terrain = doc.package.terrain
	var dims := terrain.dimensions
	var sample := 200 * dims.x + 200
	check(doc.add_color_layer() == 0, "mask workflow: color layer")
	check(doc.add_color_mask(0, 0.25), "mask workflow: color mask")
	var mask: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	(mask["samples"] as Dictionary)[sample] = 0.8
	var history := doc.undo_stack.size()
	var payload := doc.copy_mask("color", 0)
	check(not payload.is_empty(), "mask workflow: copy produces a payload: " + doc.error)
	check(int(payload.get("schema", -1)) == 1, "mask workflow: payload is schema 1")
	check(String(payload.get("domain", "")) == "color", "mask workflow: payload carries the domain")
	check(int(payload.get("width", 0)) == dims.x and int(payload.get("height", 0)) == dims.y,
		"mask workflow: payload carries the terrain shape")
	check(is_equal_approx(float(payload.get("default", -1.0)), 0.25), "mask workflow: payload default copied")
	check((payload["samples"] as Dictionary).size() == 1, "mask workflow: payload sparse overrides copied")
	check(doc.undo_stack.size() == history, "mask workflow: Copy records no Undo")

	# The payload is detached: mutating the layer afterwards cannot reach it.
	check(doc.fill_color_mask(0, 0.0), "mask workflow: mutate the source mask after Copy")
	check(is_equal_approx(float(payload.get("default", -1.0)), 0.25), "mask workflow: payload is a deep copy")
	check(not is_same(payload["samples"], ((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]),
		"mask workflow: payload samples are not shared with the layer")

	# Paste restores the copied mask as exactly one Undo step.
	var paste_history := doc.undo_stack.size()
	check(doc.paste_mask("color", 0, payload), "mask workflow: paste admitted: " + doc.error)
	check(doc.undo_stack.size() == paste_history + 1, "mask workflow: Paste is one Undo")
	var restored: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	check(is_equal_approx(float(restored["default"]), 0.25), "mask workflow: paste restores the default")
	check((restored["samples"] as Dictionary).has(sample), "mask workflow: paste restores sparse overrides")
	check(not is_same(restored["samples"], payload["samples"]),
		"mask workflow: pasted mask does not alias the clipboard")
	doc.undo()
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 0.0),
		"mask workflow: Undo restores the pre-paste mask")
	doc.redo()
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 0.25),
		"mask workflow: Redo re-applies the paste")
	var noop_history := doc.undo_stack.size()
	check(doc.paste_mask("color", 0, payload), "mask workflow: identical paste admitted")
	check(doc.undo_stack.size() == noop_history, "mask workflow: no-op paste records no Undo")

	# Admission: wrong domain, wrong shape and malformed payloads are refused
	# before any mutation.
	check(doc.add_sculpt_layer() == 0, "mask workflow: sculpt layer for the domain check")
	check(doc.add_sculpt_mask(0, 0.4), "mask workflow: sculpt mask for the domain check")
	var before_refusal: Variant = (doc.color_layers[0] as Dictionary).duplicate(true)
	var before_sculpt: Variant = (doc.sculpt_layers[0] as Dictionary).duplicate(true)
	var refusal_history := doc.undo_stack.size()
	check(not doc.paste_mask("sculpt", 0, payload), "mask workflow: cross-domain paste refused")
	check((doc.sculpt_layers[0] as Dictionary) == before_sculpt,
		"mask workflow: cross-domain refusal leaves the sculpt mask intact")
	var wrong_shape := payload.duplicate(true)
	wrong_shape["width"] = dims.x + 1
	check(not doc.paste_mask("color", 0, wrong_shape), "mask workflow: wrong terrain shape refused")
	var bad_index := payload.duplicate(true)
	(bad_index["samples"] as Dictionary)[terrain.heights.size() + 3] = 0.5
	check(not doc.paste_mask("color", 0, bad_index), "mask workflow: out-of-range sample refused")
	var bad_strength := payload.duplicate(true)
	(bad_strength["samples"] as Dictionary)[sample] = 2.5
	check(not doc.paste_mask("color", 0, bad_strength), "mask workflow: out-of-range strength refused")
	var bad_schema := payload.duplicate(true)
	bad_schema["schema"] = 99
	check(not doc.paste_mask("color", 0, bad_schema), "mask workflow: unknown schema refused")
	check(not doc.paste_mask("color", 0, {}), "mask workflow: empty payload refused")
	check((doc.color_layers[0] as Dictionary) == before_refusal, "mask workflow: refusals leave the layer intact")
	check(doc.undo_stack.size() == refusal_history, "mask workflow: refusals record no history")
	var color_uid := int((doc.color_layers[0] as Dictionary)["uid"])
	check(doc.begin_color_opacity_preview(0), "mask workflow: stage an opacity gesture")
	check(not doc.paste_mask("color", 0, payload), "mask workflow: paste refused during a staged gesture")
	doc.cancel_color_opacity_preview(color_uid)

	# Duplicate: independent layer, independent mask dictionary, one Undo.
	var duplicate_history := doc.undo_stack.size()
	var created := doc.duplicate_mask_layer("color", 0)
	check(created == 1, "mask workflow: duplicate creates a second color layer (got %d)" % created)
	check(doc.undo_stack.size() == duplicate_history + 1, "mask workflow: Duplicate is one Undo")
	var source_mask: Dictionary = (doc.color_layers[0] as Dictionary)["mask"]
	var copied_mask: Dictionary = (doc.color_layers[created] as Dictionary)["mask"]
	check(is_equal_approx(float(copied_mask["default"]), float(source_mask["default"])),
		"mask workflow: duplicate copies the default")
	check(not is_same(source_mask["samples"], copied_mask["samples"]),
		"mask workflow: duplicated mask is an independent dictionary")
	check(String((doc.color_layers[created] as Dictionary)["name"]).ends_with("mask copy"),
		"mask workflow: duplicate layer is named after the source")
	check(doc.fill_color_mask(created, 0.0), "mask workflow: edit the duplicated mask")
	check(is_equal_approx(float(source_mask["default"]), 0.25)
			and (source_mask["samples"] as Dictionary).has(sample),
		"mask workflow: editing the duplicate never touches the source")
	doc.undo()
	check(is_equal_approx(float(((doc.color_layers[created] as Dictionary)["mask"] as Dictionary)["default"]), 0.25),
		"mask workflow: Undo reverts the duplicate's own edit")
	doc.undo()
	check(doc.color_layers.size() == 1, "mask workflow: Undo removes the duplicated layer")
	doc.redo()
	check(doc.color_layers.size() == 2, "mask workflow: Redo restores the duplicated layer")

	# Bounded thumbnails: fixed raster, effective strength, disabled = full.
	var thumb_mask := {"enabled": true, "default": 0.0, "samples": {0: 1.0, dims.x + 1: 0.5}}
	var thumb := MaskThumbnail.build(thumb_mask, dims)
	check(thumb != null, "mask workflow: thumbnail built")
	var image: Image = thumb.get_image()
	check(image.get_width() == 64 and image.get_height() == 64, "mask workflow: thumbnail is 64x64")
	check(image.get_pixel(0, 0).is_equal_approx(Color8(255, 255, 255)),
		"mask workflow: thumbnail shows a full-strength override")
	check(image.get_pixel(2, 2).is_equal_approx(Color8(0, 0, 0)),
		"mask workflow: thumbnail shows the mask default")
	var bounded := MaskThumbnail.build(thumb_mask, dims, 4096)
	check(bounded.get_image().get_width() == 128, "mask workflow: thumbnail size is bounded")
	var disabled: Dictionary = thumb_mask.duplicate(true)
	disabled["enabled"] = false
	var disabled_image: Image = MaskThumbnail.build(disabled, dims).get_image()
	check(disabled_image.get_pixel(2, 2).is_equal_approx(Color8(255, 255, 255)),
		"mask workflow: disabled mask reads full strength")
	check(MaskThumbnail.build(null, dims) == null, "mask workflow: no mask means no thumbnail")

	# Dock dispatch: the same three actions through the real Layers panel.
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	check(panel.color_mask_thumb.texture != null, "mask workflow: dock shows the selected mask thumbnail")
	check(panel.mask_clipboard.is_empty(), "mask workflow: dock clipboard starts empty")
	panel._on_mask_action("color", 4)
	check(not panel.mask_clipboard.is_empty(), "mask workflow: dock Copy fills the clipboard")
	check(String(panel.mask_clipboard.get("domain", "")) == "color", "mask workflow: dock payload keeps the domain")
	var dock_active := doc.color_index_by_uid(doc.active_color_uid)
	check(doc.fill_color_mask(dock_active, 1.0), "mask workflow: dock layer mutated after Copy")
	var dock_history := doc.undo_stack.size()
	panel._on_mask_action("color", 5)
	check(doc.undo_stack.size() == dock_history + 1, "mask workflow: dock Paste is one Undo")
	check(is_equal_approx(float(((doc.color_layers[dock_active] as Dictionary)["mask"] as Dictionary)["default"]), 0.25),
		"mask workflow: dock Paste restores the copied mask")
	panel._on_mask_action("color", 6)
	check(doc.color_layers.size() == 3, "mask workflow: dock Duplicate adds an independent layer")
	panel.queue_free()

	# The workflow must not change native output: export is the composition.
	var expected_heights := doc.export_heights()
	var expected_colors := doc.export_colors()
	var writer := Snapshots.new()
	var project := scratch.path_join("selected-mask-workflow.bzmag")
	check(writer.save_project(doc, project), "mask workflow: save BZMAG")
	var reopened := Document.new()
	check(reopened.open(project), "mask workflow: reopen BZMAG")
	check(reopened.color_layers.size() == 3, "mask workflow: duplicated layers persist")
	check((reopened.color_layers[1] as Dictionary).get("mask", null) is Dictionary,
		"mask workflow: duplicated mask persists")
	doc.clear_preview()
	var target := scratch.path_join("selected-mask-workflow-native")
	check(writer.export_native(doc, target), "mask workflow: native export: " + writer.error)
	var reimport := Package.new()
	check(reimport.open(target.path_join(doc.package.source_path.get_file())), "mask workflow: reimport native TER")
	var reimported = reimport.terrain
	if reimported != null:
		check(reimported.material_value(Terrain.Layer.COLOR, sample) == int(expected_colors.get(sample, 0xffffff)),
			"mask workflow: native RGB matches the composed layer stack")
		check(absf(reimported.heights[sample] - float(expected_heights.get(sample, doc.base_heights[sample]))) < 0.01,
			"mask workflow: native height matches the composed layer stack")


## T-63: a layer UID allocated by an add or a mask Duplicate belongs to that
## history entry. Undo must release it and Redo must reallocate the same UID, so
## the next new layer never skips a freed number.
func test_duplicate_layer_uid_history(fixture: String) -> void:
	var doc := fresh_document(fixture, "duplicate-uid-history")
	check(doc.add_color_layer() == 0, "uid history: color layer A")
	check(doc.add_color_mask(0, 0.25), "uid history: color mask")
	var uid_before: int = doc.next_color_uid
	check(doc.duplicate_mask_layer("color", 0) == 1, "uid history: duplicate color layer")
	check(doc.next_color_uid == uid_before + 1, "uid history: duplicate advances the color allocator")
	doc.undo()
	check(doc.color_layers.size() == 1, "uid history: Undo removes the duplicate")
	check(doc.next_color_uid == uid_before, "uid history: Undo restores the color allocator")
	var fresh_index := doc.add_color_layer()
	check(fresh_index == 1, "uid history: fresh color layer takes the freed UID")
	check(int((doc.color_layers[1] as Dictionary)["uid"]) == uid_before,
		"uid history: the fresh color layer UID equals the undone duplicate")
	doc.undo()
	check(doc.next_color_uid == uid_before, "uid history: Undo of the fresh layer restores the allocator")
	doc.redo()
	check(doc.next_color_uid == uid_before + 1, "uid history: Redo of the fresh layer advances the allocator")

	var sculpt := fresh_document(fixture, "duplicate-uid-history-sculpt")
	check(sculpt.add_sculpt_layer() == 0, "uid history: sculpt layer A")
	check(sculpt.add_sculpt_mask(0, 0.25), "uid history: sculpt mask")
	var sculpt_uid_before: int = sculpt.next_sculpt_uid
	check(sculpt.duplicate_mask_layer("sculpt", 0) == 1, "uid history: duplicate sculpt layer")
	check(sculpt.next_sculpt_uid == sculpt_uid_before + 1, "uid history: duplicate advances the sculpt allocator")
	sculpt.undo()
	check(sculpt.sculpt_layers.size() == 1, "uid history: Undo removes the sculpt duplicate")
	check(sculpt.next_sculpt_uid == sculpt_uid_before, "uid history: Undo restores the sculpt allocator")
	check(sculpt.add_sculpt_layer() == 1, "uid history: fresh sculpt layer takes the freed UID")
	check(int((sculpt.sculpt_layers[1] as Dictionary)["uid"]) == sculpt_uid_before,
		"uid history: the fresh sculpt layer UID equals the undone duplicate")


## T-64 P0: a staged opacity gesture owns every operation that captures or
## navigates the committed document, including zero-movement and empty-preview
## gestures. Commit/Cancel release the same gate without losing the staged state.
func test_document_gesture_serialization_guard(fixture: String) -> void:
	for domain in ["color", "sculpt"]:
		for movement in [false, true]:
			var doc := fresh_document(fixture, "gesture-serialization-%s-%s" % [domain, str(movement)])
			if domain == "color":
				check(doc.add_color_layer() == 0, "gesture serialization: color layer")
				check(doc.add_color_mask(0, 0.25), "gesture serialization: color history")
			else:
				check(doc.add_sculpt_layer() == 0, "gesture serialization: sculpt layer")
				check(doc.add_sculpt_mask(0, 0.25), "gesture serialization: sculpt history")
			var uid := doc.active_color_uid if domain == "color" else doc.active_sculpt_uid
			var began := doc.begin_color_opacity_preview(0) if domain == "color" else doc.begin_sculpt_opacity_preview(0)
			check(began, "gesture serialization: BEGIN " + domain)
			var staged := false
			if movement:
				staged = doc.preview_color_layer_opacity(uid, 0.4) if domain == "color" else doc.preview_sculpt_layer_opacity(uid, 0.4)
				check(staged, "gesture serialization: staged opacity changes the preview")
			check(doc.has_active_edit_gesture(), "gesture serialization: gesture owns the document")
			var before_layers: Variant = doc.color_layers.duplicate(true) if domain == "color" else doc.sculpt_layers.duplicate(true)
			var before_undo: int = doc.undo_stack.size()
			var before_redo: int = doc.redo_stack.size()
			var before_edit_revision: int = doc.edit_revision
			var before_layer_revision: int = doc.layer_stack_revision
			var before_uid: int = doc.next_layer_id
			var writer := Snapshots.new()
			var project := scratch.path_join("gesture-refused-%s-%s.bzmag" % [domain, str(movement)])
			var exported := scratch.path_join("gesture-refused-%s-%s-native" % [domain, str(movement)])
			DirAccess.remove_absolute(project)
			if DirAccess.dir_exists_absolute(exported):
				DirAccess.remove_absolute(exported)
			check(not writer.save_project(doc, project), "gesture serialization: Save refused")
			check(not FileAccess.file_exists(project), "gesture serialization: Save creates no partial file")
			check(not writer.export_native(doc, exported), "gesture serialization: Native Export refused")
			check(not DirAccess.dir_exists_absolute(exported), "gesture serialization: Export creates no folder")
			var store := Store.new()
			var autosave_root := scratch.path_join("gesture-autosave-%s-%s" % [domain, str(movement)])
			check(store.publish(doc, autosave_root, 2).is_empty(), "gesture serialization: autosave deferred")
			check(not DirAccess.dir_exists_absolute(Store.project_dir(autosave_root, doc.package.source_path)),
				"gesture serialization: autosave creates no slot directory")
			doc.undo()
			check(doc.undo_stack.size() == before_undo, "gesture serialization: Undo refused")
			doc.redo()
			check(doc.redo_stack.size() == before_redo, "gesture serialization: Redo refused")
			check(doc.add_procedural_layer() < 0, "gesture serialization: Procedural Add refused")
			check(doc.remove_procedural_layer(0) == false, "gesture serialization: Procedural Remove refused")
			check(doc.next_layer_id == before_uid and doc.layer_stack_revision == before_layer_revision,
				"gesture serialization: refused procedural edits consume no UID or revision")
			var after_layers: Variant = doc.color_layers if domain == "color" else doc.sculpt_layers
			check(after_layers == before_layers and doc.undo_stack.size() == before_undo and doc.redo_stack.size() == before_redo
				and doc.edit_revision == before_edit_revision, "gesture serialization: refusals preserve committed data and history")
			check((doc._color_opacity_preview_uid == uid if domain == "color" else doc._sculpt_opacity_preview_uid == uid),
				"gesture serialization: staged identity survives refusals")
			var value := 0.4 if movement else 1.0
			var committed := doc.commit_color_opacity_preview(uid, value) if domain == "color" else doc.commit_sculpt_opacity_preview(uid, value)
			check(committed and not doc.has_active_edit_gesture(), "gesture serialization: original gesture commits after refusals")
			check(writer.save_project(doc, project), "gesture serialization: Save accepted after commit")
			doc.clear_preview()
			check(writer.export_native(doc, exported), "gesture serialization: Export accepted after commit")

			var cancelled := fresh_document(fixture, "gesture-cancel-%s-%s" % [domain, str(movement)])
			if domain == "color":
				cancelled.add_color_layer()
				cancelled.add_color_mask(0, 0.25)
			else:
				cancelled.add_sculpt_layer()
				cancelled.add_sculpt_mask(0, 0.25)
			var cancel_uid := cancelled.active_color_uid if domain == "color" else cancelled.active_sculpt_uid
			check(cancelled.begin_color_opacity_preview(0) if domain == "color" else cancelled.begin_sculpt_opacity_preview(0),
				"gesture serialization: BEGIN for Cancel")
			if movement:
				check(cancelled.preview_color_layer_opacity(cancel_uid, 0.35) if domain == "color" else cancelled.preview_sculpt_layer_opacity(cancel_uid, 0.35),
					"gesture serialization: stage for Cancel")
			if domain == "color":
				cancelled.cancel_color_opacity_preview(cancel_uid)
			else:
				cancelled.cancel_sculpt_opacity_preview(cancel_uid)
			check(not cancelled.has_active_edit_gesture(), "gesture serialization: Cancel releases the document")
			check(writer.save_project(cancelled, scratch.path_join("gesture-cancel-%s-%s.bzmag" % [domain, str(movement)])),
				"gesture serialization: Save accepted after Cancel")


## T-64 P1: Paste creates a mask on a compatible unmasked target in one Undo;
## existing masks, strict admission, persistence and native composition stay exact.
func test_paste_mask_into_unmasked_layer(fixture: String) -> void:
	for domain in ["color", "sculpt"]:
		var doc := fresh_document(fixture, "paste-unmasked-" + domain)
		if domain == "color":
			check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.2), "paste unmasked: color source")
			check(doc.color_dab(Vector2(100.0, 100.0), 8.0, 0x336699, Document.BrushShape.CIRCLE),
				"paste unmasked: color source sample")
			check(doc.add_color_layer() == 1, "paste unmasked: color target")
		else:
			check(doc.add_sculpt_layer() == 0 and doc.add_sculpt_mask(0, 0.2), "paste unmasked: sculpt source")
			check(doc.sculpt_dab(Vector2(100.0, 100.0), 8.0, 20.0, Document.BrushShape.CIRCLE),
				"paste unmasked: sculpt source sample")
			check(doc.add_sculpt_layer() == 1, "paste unmasked: sculpt target")
		var payload := doc.copy_mask(domain, 0)
		check(not payload.is_empty(), "paste unmasked: Copy source mask")
		check(doc.fill_color_mask(0, 1.0) if domain == "color" else doc.fill_sculpt_mask(0, 1.0),
			"paste unmasked: source changes independently after Copy")
		var target: Dictionary = doc.color_layers[1] if domain == "color" else doc.sculpt_layers[1]
		check(target.get("mask", null) == null, "paste unmasked: target begins without a mask")
		var history: int = doc.undo_stack.size()
		check(doc.paste_mask(domain, 1, payload), "paste unmasked: Paste creates target mask: " + doc.error)
		check(doc.undo_stack.size() == history + 1, "paste unmasked: one Undo entry")
		check(((doc.color_layers[1] if domain == "color" else doc.sculpt_layers[1]) as Dictionary).get("mask", null) is Dictionary,
			"paste unmasked: target receives a mask")
		var pasted: Variant = ((doc.color_layers[1] if domain == "color" else doc.sculpt_layers[1]) as Dictionary)["mask"]
		check(pasted is Dictionary and not is_same((pasted as Dictionary)["samples"], payload["samples"]),
			"paste unmasked: target and clipboard are independent")
		doc.undo()
		check(((doc.color_layers[1] if domain == "color" else doc.sculpt_layers[1]) as Dictionary).get("mask", null) == null,
			"paste unmasked: Undo removes the created mask")
		doc.redo()
		check(((doc.color_layers[1] if domain == "color" else doc.sculpt_layers[1]) as Dictionary).get("mask", null) is Dictionary,
			"paste unmasked: Redo restores the created mask")
		var noop_history: int = doc.undo_stack.size()
		check(doc.paste_mask(domain, 1, payload) and doc.undo_stack.size() == noop_history,
			"paste unmasked: identical replacement is a no-op")
		var uid := doc.active_color_uid if domain == "color" else doc.active_sculpt_uid
		check(doc.begin_color_opacity_preview(1) if domain == "color" else doc.begin_sculpt_opacity_preview(1),
			"paste unmasked: stage opacity on target")
		var staged_history: int = doc.undo_stack.size()
		check(not doc.paste_mask(domain, 1, payload) and doc.undo_stack.size() == staged_history,
			"paste unmasked: staged opacity refuses Paste")
		if domain == "color":
			doc.cancel_color_opacity_preview(uid)
		else:
			doc.cancel_sculpt_opacity_preview(uid)
		var writer := Snapshots.new()
		var project := scratch.path_join("paste-unmasked-" + domain + ".bzmag")
		check(writer.save_project(doc, project), "paste unmasked: save BZMAG")
		var reopened := Document.new()
		check(reopened.open(project), "paste unmasked: reopen BZMAG")
		var reopened_target: Dictionary = reopened.color_layers[1] if domain == "color" else reopened.sculpt_layers[1]
		check(reopened_target.get("mask", null) is Dictionary,
			"paste unmasked: created mask persists")
		doc.clear_preview()
		var exported := scratch.path_join("paste-unmasked-" + domain + "-native")
		check(writer.export_native(doc, exported), "paste unmasked: native export: " + writer.error)


## T-64 P1: clipboard schema and dimensions are strict Variant values, never
## silently coerced strings/floats; malformed sparse keys and values are refused.
func test_clipboard_strict_schema(fixture: String) -> void:
	var doc := fresh_document(fixture, "clipboard-strict")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25), "clipboard strict: color mask")
	var dims: Vector2i = doc.package.terrain.dimensions
	var payload := doc.copy_mask("color", 0)
	check(MaskClipboard.validate(payload, "color", dims, doc.package.terrain.heights.size()),
		"clipboard strict: canonical capture admitted")
	for value in ["1", 1.5, NAN, INF, true]:
		var bad: Dictionary = payload.duplicate(true)
		bad["schema"] = value
		check(not MaskClipboard.validate(bad, "color", dims, doc.package.terrain.heights.size()),
			"clipboard strict: schema rejected " + str(value))
	for field in ["width", "height"]:
		for value in [str(dims.x), 1.5, NAN, INF, -1, 0]:
			var bad: Dictionary = payload.duplicate(true)
			bad[field] = value
			check(not MaskClipboard.validate(bad, "color", dims, doc.package.terrain.heights.size()),
				"clipboard strict: %s rejected %s" % [field, str(value)])
	var bad_default: Dictionary = payload.duplicate(true)
	bad_default["default"] = NAN
	check(not MaskClipboard.validate(bad_default, "color", dims, doc.package.terrain.heights.size()),
		"clipboard strict: NaN default rejected")
	bad_default["default"] = INF
	check(not MaskClipboard.validate(bad_default, "color", dims, doc.package.terrain.heights.size()),
		"clipboard strict: infinite default rejected")
	var fractional: Dictionary = payload.duplicate(true)
	(fractional["samples"] as Dictionary)[1.5] = 0.5
	check(not MaskClipboard.validate(fractional, "color", dims, doc.package.terrain.heights.size()),
		"clipboard strict: fractional sparse key rejected")
	var duplicate: Dictionary = payload.duplicate(true)
	(duplicate["samples"] as Dictionary)[5.0] = 0.25
	(duplicate["samples"] as Dictionary)[5] = 0.75
	check(not MaskClipboard.validate(duplicate, "color", dims, doc.package.terrain.heights.size()),
		"clipboard strict: duplicate canonical sparse address rejected")
	var before: Variant = (doc.color_layers[0] as Dictionary).duplicate(true)
	var history: int = doc.undo_stack.size()
	var bad_schema: Dictionary = payload.duplicate(true)
	bad_schema["schema"] = "1"
	check(not doc.paste_mask("color", 0, bad_schema), "clipboard strict: model Paste refuses string schema")
	check((doc.color_layers[0] as Dictionary) == before and doc.undo_stack.size() == history,
		"clipboard strict: failed Paste changes no layer or history")


## T-64 P1: every occupied thumbnail bin must reveal its sparse samples. Tiny
## white/black/gray islands, thin lines, gradients and disabled/default masks
## retain bounded output and use no terrain-sized working dictionary.
func test_sparse_thumbnail_coverage(fixture: String) -> void:
	var dims := Vector2i(1024, 1024)
	var count := dims.x * dims.y
	var spot := 5 * dims.x + 5
	var spot_image: Image = MaskThumbnail.build({"enabled": true, "default": 0.0, "samples": {spot: 1.0}}, dims).get_image()
	check(spot_image.get_pixel(0, 0).is_equal_approx(Color8(255, 255, 255)),
		"thumbnail sparse: off-grid white spot is visible")
	check(spot_image.get_pixel(1, 0).is_equal_approx(Color8(0, 0, 0)),
		"thumbnail sparse: one sample does not flood neighboring output bins")
	var away := 500 * dims.x + 500
	var away_image: Image = MaskThumbnail.build({"enabled": true, "default": 0.0, "samples": {away: 1.0}}, dims).get_image()
	check(away_image.get_pixel(31, 31).is_equal_approx(Color8(255, 255, 255)),
		"thumbnail sparse: distant white spot is visible")
	var black_image: Image = MaskThumbnail.build({"enabled": true, "default": 1.0, "samples": {spot: 0.0}}, dims).get_image()
	check(black_image.get_pixel(0, 0).is_equal_approx(Color8(0, 0, 0)),
		"thumbnail sparse: black spot on white default is visible")
	var gray_image: Image = MaskThumbnail.build({"enabled": true, "default": 0.5, "samples": {spot: 0.75}}, dims).get_image()
	check(gray_image.get_pixel(0, 0).is_equal_approx(Color8(191, 191, 191)),
		"thumbnail sparse: gray spot differs from its nonzero default")
	var line: Dictionary = {}
	for x in range(1000, 1020):
		line[500 * dims.x + x] = 1.0
	var line_image: Image = MaskThumbnail.build({"enabled": true, "default": 0.0, "samples": line}, dims, 8).get_image()
	var line_visible := false
	for y in 8:
		for x in 8:
			if line_image.get_pixel(x, y).is_equal_approx(Color8(255, 255, 255)):
				line_visible = true
	check(line_visible, "thumbnail sparse: thin line is visible")
	var gradient: Dictionary = {}
	for i in 100000:
		gradient[(i * 7919) % count] = float(i % 255) / 254.0
	var large_dims := Vector2i(2048, 2048)
	var gradient_image: Image = MaskThumbnail.build({"enabled": true, "default": 0.0, "samples": gradient}, large_dims, 128).get_image()
	check(gradient_image.get_width() == 128 and gradient_image.get_height() == 128,
		"thumbnail sparse: large sparse payload stays bounded at 128x128")
	var disabled: Image = MaskThumbnail.build({"enabled": false, "default": 0.0, "samples": {spot: 0.0}}, dims).get_image()
	check(disabled.get_pixel(0, 0).is_equal_approx(Color8(255, 255, 255)),
		"thumbnail sparse: disabled mask remains full strength")
	var default_only: Image = MaskThumbnail.build({"enabled": true, "default": 0.5, "samples": {}}, dims).get_image()
	check(default_only.get_pixel(0, 0).is_equal_approx(Color8(128, 128, 128)),
		"thumbnail sparse: default-only mask remains exact")


## T-64 P1: Procedural UIDs belong to history and failed commits consume none.
## Node Studio negative draft identities must still become unique positive UIDs
## only when the draft is committed.
func test_procedural_uid_history(fixture: String) -> void:
	var doc := fresh_document(fixture, "procedural-uid-history")
	var initial_next: int = doc.next_layer_id
	check(doc.add_procedural_layer() == 1, "procedural UID: first add")
	var allocated: int = doc.layer_uid(1)
	check(allocated == initial_next and doc.next_layer_id == initial_next + 1,
		"procedural UID: allocation advances exactly once")
	doc.undo()
	check(doc.next_layer_id == initial_next and doc.layer_index_by_uid(allocated) < 0,
		"procedural UID: Undo releases the allocated UID")
	check(doc.add_procedural_layer() == 1 and doc.layer_uid(1) == allocated,
		"procedural UID: next Add reuses the freed UID")
	doc.redo()
	check(doc.next_layer_id == initial_next + 1, "procedural UID: Redo restores allocator state")
	var before_failed: int = doc.next_layer_id
	check(doc.add_color_layer() == 0, "procedural UID: color layer for foreign gesture")
	var color_uid := doc.active_color_uid
	check(doc.begin_color_opacity_preview(0), "procedural UID: staged color gesture")
	check(doc.add_procedural_layer() < 0 and doc.next_layer_id == before_failed,
		"procedural UID: failed Add consumes no identity")
	doc.cancel_color_opacity_preview(color_uid)
	check(doc.add_procedural_layer() >= 0, "procedural UID: multiple Add remains valid")
	doc.undo()
	doc.redo()
	var uids: Array[int] = doc.layer_uids.duplicate()
	check(uids.size() == uids.size() and not uids.has(0), "procedural UID: no zero identity")
	for i in uids.size():
		for j in range(i + 1, uids.size()):
			check(uids[i] != uids[j], "procedural UID: no duplicate live identity")
	var studio := fresh_studio(doc)
	studio.sync_from_document()
	studio.add_layer()
	studio.add_layer()
	var draft_uids: Array[int] = studio.working_uids.duplicate()
	check(draft_uids.has(-1) and draft_uids.has(-2), "procedural UID: Node Studio keeps negative draft identities")
	var before_draft: int = doc.next_layer_id
	check(studio.keep_layers(), "procedural UID: Node Studio draft commit")
	check(doc.next_layer_id == before_draft + 2 and not doc.layer_uids.has(-1) and not doc.layer_uids.has(-2),
		"procedural UID: draft commit allocates two positive identities")
	var committed_uids: Array[int] = doc.layer_uids.duplicate()
	doc.undo()
	check(doc.next_layer_id == before_draft and doc.layer_uids.size() == committed_uids.size() - 2,
		"procedural UID: Undo draft commit releases its identities")
	var reusable_uid: int = doc.next_layer_id
	check(doc.add_procedural_layer() >= 0 and doc.layer_uid(doc.layers.size() - 1) == reusable_uid,
		"procedural UID: freed draft identity is reusable")
	doc.undo()
	check(doc.layer_uids.size() == committed_uids.size() - 2,
		"procedural UID: Undo restores exact committed identities")
	var save_snapshot: Array[int] = doc.layer_uids.duplicate()
	var save_next: int = doc.next_layer_id
	doc.redo()
	check(doc.layer_uid(doc.layers.size() - 1) == reusable_uid, "procedural UID: Redo restores the reuse")
	doc.layer_uids = save_snapshot
	doc.next_layer_id = save_next
	var writer := Snapshots.new()
	var project := scratch.path_join("procedural-uid-history.bzmag")
	check(writer.save_project(doc, project), "procedural UID: save BZMAG")
	var reopened := Document.new()
	check(reopened.open(project) and reopened.layer_uids == save_snapshot,
		"procedural UID: save/reopen preserves exact identities")
	studio.queue_free()


## T-64 P1: thumbnail entries are keyed by live layer identity, pruned after
## add/delete/undo/redo cycles and reused while the layer revision is unchanged.
func test_mask_thumbnail_cache_lifecycle(fixture: String) -> void:
	var doc := fresh_document(fixture, "thumbnail-cache")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25), "thumbnail cache: masked color layer")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	var first: Texture2D = panel.color_mask_thumb.texture
	panel.refresh()
	check(panel.color_mask_thumb.texture == first, "thumbnail cache: unchanged revision reuses texture")
	for _i in range(100):
		check(doc.add_color_layer() >= 0, "thumbnail cache: Add cycle")
		doc.remove_color_layer(doc.color_layers.size() - 1)
		panel.refresh()
	check(panel._mask_thumb_cache.size() <= ColorLayers.MAX_LAYERS,
		"thumbnail cache: stale entries stay bounded across Add/Delete cycles")
	var active_uid: int = doc.active_color_uid
	doc.remove_color_layer(doc.color_index_by_uid(active_uid))
	panel.refresh()
	check(not panel._mask_thumb_cache.has("color:%d" % active_uid), "thumbnail cache: deleted UID is released immediately")
	doc.undo()
	panel.refresh()
	check(panel._mask_thumb_cache.has("color:%d" % active_uid), "thumbnail cache: Undo restores the layer thumbnail")
	doc.redo()
	panel.refresh()
	check(not panel._mask_thumb_cache.has("color:%d" % active_uid), "thumbnail cache: Redo Delete releases the thumbnail")
	doc.undo()
	panel.refresh()
	check(doc.fill_color_mask(doc.color_index_by_uid(active_uid), 1.0), "thumbnail cache: mask mutation")
	panel.refresh()
	check(panel.color_mask_thumb.texture != null and panel.color_mask_thumb.texture != first,
		"thumbnail cache: painting invalidates the correct revision")
	var other := fresh_document(fixture, "thumbnail-cache-other")
	panel.bind_document(other)
	check(panel._mask_thumb_cache.is_empty(),
		"thumbnail cache: document replacement releases stale textures")
	panel.queue_free()


## T-65 P0: a staged opacity gesture owns the document even while its preview
## buffer is empty. Every public Object/Path/Mission/Environment mutation must
## refuse without history and leave the gesture armed.
func test_staged_gesture_blocks_cross_domain_mutations(fixture: String) -> void:
	var doc := fresh_document(fixture, "t65-cross-domain")
	check(doc.add_color_layer() == 0, "t65 admission: color layer")
	var uid := doc.active_color_uid
	check(doc.begin_color_opacity_preview(0), "t65 admission: begin color gesture")
	check(doc.has_active_edit_gesture() and not doc.has_preview(),
		"t65 admission: empty staged gesture owns the document")
	var path_before: Dictionary = doc.path_at(1)
	var altered_points: PackedVector2Array = (path_before["points"] as PackedVector2Array).duplicate()
	altered_points.insert(1, (altered_points[0] + altered_points[1]) * 0.5)
	var object_before: Transform3D = doc.object_transform(0)
	var object_pos := object_before.origin + Vector3(1.0, 0.0, 1.0)
	if not doc.valid_object_position(object_pos):
		object_pos = object_before.origin + Vector3(-1.0, 0.0, -1.0)
	var dll_before := doc.effective_mission_dll()
	var env_before: Dictionary = doc.environment_edits.duplicate(true)
	var target_before := {"mod": doc.mod_profile, "mission": doc.mission_profile, "engine": doc.engine_profile}
	var history_before := doc.undo_stack.size()
	var uid_before := doc.next_layer_id

	check(not doc.edit_path(1, String(path_before["name"]), altered_points, int(path_before["type"])),
		"t65 admission: edit_path refused")
	check(doc.create_path("GesturePath", PackedVector2Array([Vector2(10.0, 10.0), Vector2(30.0, 10.0)]), 0) < 0,
		"t65 admission: create_path refused")
	check(not doc.remove_path(1), "t65 admission: remove_path refused")
	check(doc.create_paths_batch([{"name": "GestureBatch", "points": PackedVector2Array([Vector2(10.0, 30.0), Vector2(30.0, 30.0)]), "type": 0}]).is_empty(),
		"t65 admission: create_paths_batch refused")
	check(not doc.edit_paths_batch([{"index": 1, "name": String(path_before["name"]), "points": altered_points, "type": int(path_before["type"])}]),
		"t65 admission: edit_paths_batch refused")
	check(not doc.move_object(0, object_pos), "t65 admission: move_object refused")
	check(not doc.move_objects_batch([0], Vector3(1.0, 0.0, 1.0)), "t65 admission: move_objects_batch refused")
	check(not doc.rotate_object(0, 0.5), "t65 admission: rotate_object refused")
	check(doc.duplicate_object(0, object_pos) < 0, "t65 admission: duplicate_object refused")
	check(not doc.remove_object(0), "t65 admission: remove_object refused")
	check(not doc.set_object_label(0, "GestureLabel"), "t65 admission: set_object_label refused")
	check(not bool(doc.convert_objects_to_profile("stock", "blank")["ok"]),
		"t65 admission: convert_objects_to_profile refused")
	check(not doc.set_target_profile("stock", "duel"), "t65 admission: set_target_profile refused")
	check(not doc.set_mission_dll("AuditGesture.dll"), "t65 admission: set_mission_dll refused")
	check(not doc.set_environment_edits({"fogStart": 200.0}), "t65 admission: set_environment_edits refused")

	check(doc.path_at(1) == path_before and doc.object_transform(0) == object_before,
		"t65 admission: Path and Object survive refusals")
	check(doc.effective_mission_dll() == dll_before and doc.environment_edits == env_before,
		"t65 admission: Mission DLL and SKY edits survive refusals")
	check(doc.mod_profile == target_before["mod"] and doc.mission_profile == target_before["mission"]
		and doc.engine_profile == target_before["engine"], "t65 admission: target profile survives refusals")
	check(doc.undo_stack.size() == history_before and doc.next_layer_id == uid_before,
		"t65 admission: refusals create no history and consume no identity")
	check(doc._color_opacity_preview_uid == uid and doc.has_active_edit_gesture(),
		"t65 admission: gesture survives refusals")
	check(doc.commit_color_opacity_preview(uid, 1.0), "t65 admission: own commit still legal")
	check(doc.edit_path(1, String(path_before["name"]), altered_points, int(path_before["type"])),
		"t65 admission: Path edit admitted after commit")

	# Mirror: a staged Sculpt gesture must also refuse Object mutation.
	var sculpt := fresh_document(fixture, "t65-cross-domain-sculpt")
	check(sculpt.add_sculpt_layer() == 0, "t65 admission: sculpt layer")
	var sculpt_uid := sculpt.active_sculpt_uid
	check(sculpt.begin_sculpt_opacity_preview(0), "t65 admission: begin sculpt gesture")
	var sculpt_object: Transform3D = sculpt.object_transform(0)
	check(not sculpt.move_object(0, sculpt_object.origin + Vector3(0.5, 0.0, 0.5)),
		"t65 admission: sculpt gesture refuses move_object")
	check(sculpt.object_transform(0) == sculpt_object and sculpt._sculpt_opacity_preview_uid == sculpt_uid,
		"t65 admission: sculpt gesture and Object state intact")
	sculpt.cancel_sculpt_opacity_preview(sculpt_uid)


## T-65 P0: an invalid or foreign preview operation must not clear the preview
## already on screen. Sculpt, Color, Grayscale, owned Slope and staged gestures
## all keep their buffer, owner and restore snapshot.
func test_failed_preview_preserves_owner(fixture: String) -> void:
	var bad_shape := {
		"start": Vector2(10.0, 10.0), "end": Vector2(10.0, 10.0),
		"start_height": 100.0, "target_height": 110.0,
		"mode": "elevation", "width_m": 16.0, "falloff_m": 4.0,
	}
	var valid_shape := {
		"start": Vector2(0.0, 0.0), "end": Vector2(64.0, 0.0),
		"start_height": 100.0, "target_height": 110.0,
		"mode": "elevation", "width_m": 16.0, "falloff_m": 4.0,
	}
	var sculpt := fresh_document(fixture, "t65-preview-sculpt")
	check(sculpt.add_sculpt_layer() == 0, "t65 preview: sculpt layer")
	check(sculpt.sculpt_dab(Vector2(200.0, 200.0), 12.0, 20.0), "t65 preview: sculpt delta")
	check(sculpt.sculpt_preview(), "t65 preview: sculpt preview created")
	var sculpt_values: Dictionary = sculpt.preview_after.duplicate(true)
	var sculpt_heights: PackedFloat32Array = sculpt.package.terrain.heights.duplicate()
	check(not sculpt.preview_slope_shape(bad_shape), "t65 preview: invalid slope refused")
	check(sculpt.preview_owner == "sculpt" and sculpt.preview_after == sculpt_values
		and sculpt.package.terrain.heights == sculpt_heights,
		"t65 preview: invalid slope preserves sculpt preview and surface")
	check(not sculpt.preview_slope_shape(valid_shape), "t65 preview: foreign valid slope refused")
	check(sculpt.preview_owner == "sculpt" and sculpt.preview_after == sculpt_values,
		"t65 preview: foreign slope does not capture sculpt preview")

	var color := fresh_document(fixture, "t65-preview-color")
	check(color.add_color_layer() == 0 and color.color_dab(Vector2(200.0, 200.0), 8.0, 0xff0000),
		"t65 preview: color sample")
	check(color.color_preview(), "t65 preview: color preview created")
	var color_materials: Dictionary = color.package.terrain.material_previews.duplicate(true)
	var color_owner := color.preview_owner
	check(not color.preview_vrv_shape("unsupported_op", {}), "t65 preview: invalid VRV refused")
	check(color.preview_owner == color_owner and color.package.terrain.material_previews == color_materials,
		"t65 preview: invalid VRV preserves color preview")

	var gray := fresh_document(fixture, "t65-preview-gray")
	check(gray.add_color_layer() == 0 and gray.add_color_mask(0, 0.5), "t65 preview: gray mask layer")
	check(gray.show_mask_grayscale("color"), "t65 preview: grayscale active")
	var overlay_before: PackedByteArray = gray.package.terrain.grayscale_overlay.duplicate()
	var gray_owner := gray.preview_owner
	check(not gray.preview_slope_shape(bad_shape), "t65 preview: invalid slope under grayscale refused")
	check(gray.preview_owner == gray_owner and gray.package.terrain.grayscale_active
		and gray.package.terrain.grayscale_overlay == overlay_before,
		"t65 preview: invalid slope preserves grayscale overlay")

	var staged := fresh_document(fixture, "t65-preview-staged")
	check(staged.add_sculpt_layer() == 0, "t65 preview: staged sculpt layer")
	var staged_uid := staged.active_sculpt_uid
	check(staged.begin_sculpt_opacity_preview(0), "t65 preview: staged gesture")
	check(not staged.preview_vrv_shape("smooth", {"strength": 30, "grain_m": 16},
		Rect2i(190, 190, 20, 20)), "t65 preview: VRV refuses staged sculpt gesture")
	check(staged._sculpt_opacity_preview_uid == staged_uid and not staged.has_preview(),
		"t65 preview: staged gesture survives VRV refusal")
	staged.cancel_sculpt_opacity_preview(staged_uid)

	var stroke := fresh_document(fixture, "t65-preview-stroke")
	check(stroke.add_color_layer() == 0 and stroke.add_color_mask(0, 0.5), "t65 preview: masked color layer")
	check(stroke.begin_color_mask_stroke(), "t65 preview: mask stroke begins")
	check(not stroke.preview_slope_shape(valid_shape), "t65 preview: slope refuses active mask stroke")
	check(stroke.color_mask_stroke_active and not stroke.has_preview(),
		"t65 preview: mask stroke survives slope refusal")
	stroke.cancel_color_mask_stroke()

	var owned := fresh_document(fixture, "t65-preview-owned")
	check(owned.preview_slope_shape(valid_shape), "t65 preview: owned slope preview created")
	var first_values: Dictionary = owned.preview_after.duplicate(true)
	var first_owner := owned.preview_owner
	var first_display: PackedFloat32Array = owned.package.terrain.heights.duplicate()
	check(not owned.preview_slope_shape(bad_shape), "t65 preview: invalid owned replacement refused")
	check(owned.preview_after == first_values and owned.preview_owner == first_owner,
		"t65 preview: invalid replacement preserves owned preview")
	var replacement := valid_shape.duplicate()
	replacement["target_height"] = 130.0
	check(owned.preview_slope_shape(replacement), "t65 preview: valid owned replacement admitted")
	check(owned.preview_owner == first_owner and owned.preview_after != first_values
		and owned.package.terrain.heights != first_display,
		"t65 preview: valid replacement updates owned preview and displayed surface")


## T-65 P0: preview_slope_plane must report the real show_preview result. A
## downstream admission refusal returns false and keeps the existing surface.
func test_slope_plane_propagates_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "t65-slope-return")
	var heights_before: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	check(not doc.preview_slope_plane(Vector2i(-1, 3), 8.0, 100.0, Vector2.ZERO),
		"t65 slope: invalid anchor refused")
	check(not doc.preview_slope_plane(Vector2i(200, 200), 32.0, 100.0, Vector2(NAN, 0.0)),
		"t65 slope: non-finite grade refused")
	check(doc.package.terrain.heights == heights_before and not doc.has_preview(),
		"t65 slope: invalid geometry commits nothing")

	check(doc.preview_slope_plane(Vector2i(200, 200), 32.0, 300.0, Vector2(0.02, 0.0)),
		"t65 slope: valid preview succeeds")
	var values: Dictionary = doc.preview_after.duplicate(true)
	var owner := doc.preview_owner
	doc.clear_preview()
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.5), "t65 slope: mask layer for gray view")
	check(doc.show_mask_grayscale("color"), "t65 slope: grayscale owns the surface")
	var gray_values: Dictionary = doc.preview_after.duplicate(true)
	var overlay: PackedByteArray = doc.package.terrain.grayscale_overlay.duplicate()
	check(not doc.preview_slope_plane(Vector2i(200, 200), 32.0, 320.0, Vector2(0.02, 0.0)),
		"t65 slope: downstream refusal returns false")
	check(doc.preview_owner == "mask_grayscale" and doc.preview_after == gray_values
		and doc.package.terrain.grayscale_overlay == overlay,
		"t65 slope: refusal preserves grayscale preview")
	check(values.size() > 0 and owner == "slope", "t65 slope: earlier preview was a real slope preview")
	doc.clear_preview()
	check(doc.preview_slope_plane(Vector2i(200, 200), 32.0, 300.0, Vector2(0.02, 0.0)),
		"t65 slope: valid preview after grayscale refusal succeeds")

	var staged := fresh_document(fixture, "t65-slope-staged")
	check(staged.add_sculpt_layer() == 0, "t65 slope: staged sculpt layer")
	var uid := staged.active_sculpt_uid
	check(staged.begin_sculpt_opacity_preview(0), "t65 slope: staged gesture")
	check(not staged.preview_slope_plane(Vector2i(200, 200), 32.0, 300.0, Vector2(0.02, 0.0)),
		"t65 slope: staged gesture refuses slope preview")
	check(staged._sculpt_opacity_preview_uid == uid and not staged.has_preview(),
		"t65 slope: staged gesture survives refusal")
	staged.cancel_sculpt_opacity_preview(uid)


## T-65 P1: Node Studio Bake must stage provisional UIDs and restore the global
## allocator through Undo/Redo exactly like an ordinary procedural commit.
func test_node_bake_uid_history(fixture: String) -> void:
	var doc := fresh_document(fixture, "t65-node-bake-uid")
	var initial_next := doc.next_layer_id
	var initial_count := doc.layers.size()
	var sample := 200 * doc.package.terrain.dimensions.x + 200
	check(doc.show_preview({sample: doc.package.terrain.heights[sample] + 5.0}),
		"t65 bake: preview posted")
	var staged: Array = doc.layers.duplicate(true)
	staged.append(Graph.layer())
	var staged_uids: Array[int] = doc.layer_uids.duplicate()
	staged_uids.append(-1)
	check(doc.bake_preview(staged, staged_uids), "t65 bake: staged preview baked: " + doc.error)
	check(doc.layers.size() == initial_count + 1, "t65 bake: new layer committed")
	var allocated := doc.layer_uid(doc.layers.size() - 1)
	check(allocated > 0 and doc.next_layer_id == allocated + 1,
		"t65 bake: provisional UID becomes positive and advances once")
	var entry: Dictionary = doc.undo_stack[doc.undo_stack.size() - 1]
	check(entry.has("next_uid_before") and entry.has("next_uid_after")
		and int(entry["next_uid_before"]) == initial_next
		and int(entry["next_uid_after"]) == allocated + 1,
		"t65 bake: history records allocator before and after")
	doc.undo()
	check(doc.next_layer_id == initial_next and doc.layer_index_by_uid(allocated) < 0,
		"t65 bake: Undo releases the allocated identity")
	check(doc.add_procedural_layer() == initial_count and doc.layer_uid(initial_count) == allocated,
		"t65 bake: next Add reuses the released identity")
	doc.undo()
	doc.redo()
	check(doc.next_layer_id == allocated + 1 and doc.layer_uid(initial_count) == allocated,
		"t65 bake: Redo restores the allocation state")
	var uid_list: Array[int] = doc.layer_uids.duplicate()
	for i in uid_list.size():
		check(uid_list[i] > 0, "t65 bake: no provisional identity survives Bake")
		for j in range(i + 1, uid_list.size()):
			check(uid_list[i] != uid_list[j], "t65 bake: no duplicate live identity")

	var multiple := fresh_document(fixture, "t65-node-bake-multi")
	var multi_index := 200 * multiple.package.terrain.dimensions.x + 200
	check(multiple.show_preview({multi_index: multiple.package.terrain.heights[multi_index] + 5.0}),
		"t65 bake multi: preview posted")
	var multi_staged: Array = multiple.layers.duplicate(true)
	multi_staged.append(Graph.layer())
	multi_staged.append(Graph.layer())
	var multi_uids: Array[int] = multiple.layer_uids.duplicate()
	multi_uids.append(-1)
	multi_uids.append(-1)
	check(multiple.bake_preview(multi_staged, multi_uids), "t65 bake multi: duplicate provisionals bake")
	var multi_allocated: Array[int] = [multiple.layer_uid(multiple.layers.size() - 2), multiple.layer_uid(multiple.layers.size() - 1)]
	check(multi_allocated[0] > 0 and multi_allocated[1] > 0 and multi_allocated[0] != multi_allocated[1],
		"t65 bake multi: duplicate provisionals receive distinct positive identities")
	multiple.undo()
	check(multiple.next_layer_id == mini(multi_allocated[0], multi_allocated[1]),
		"t65 bake multi: Undo restores the pre-allocation counter")
	multiple.redo()
	check(multiple.next_layer_id == maxi(multi_allocated[0], multi_allocated[1]) + 1,
		"t65 bake multi: Redo restores the final counter")

	var failed := fresh_document(fixture, "t65-node-bake-failed")
	var fail_index := 200 * failed.package.terrain.dimensions.x + 200
	check(failed.show_preview({fail_index: failed.package.terrain.heights[fail_index] + 5.0}),
		"t65 bake failed: preview posted")
	var fail_next := failed.next_layer_id
	var fail_initial_count := failed.layers.size()
	check(not failed.bake_preview([{}], [-1]) and failed.next_layer_id == fail_next,
		"t65 bake failed: invalid stack consumes no identity")
	check(failed.bake_preview(), "t65 bake failed: plain bake still succeeds after refusal")
	var studio := fresh_studio(failed)
	studio.sync_from_document()
	studio.add_layer()
	studio.discard_draft()
	check(failed.next_layer_id == fail_next and failed.layers.size() == fail_initial_count,
		"t65 bake failed: cancelled draft consumes no identity")
	studio.queue_free()


## T-66 P0: Bake must never commit a preview while an opacity gesture still
## owns the document. The refusal must leave preview, layers, native heights,
## history and the staged UID byte-identical, and the gesture must still commit.
func test_t66_bake_admission_under_staged_opacity(fixture: String) -> void:
	var doc := fresh_document(fixture, "t66-bake-staged-sculpt")
	var terrain: Terrain = doc.package.terrain
	check(doc.add_sculpt_layer() == 0, "t66 bake: sculpt layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 12.0, 20.0), "t66 bake: sculpt delta")
	check(doc.sculpt_preview(), "t66 bake: sculpt preview")
	var sculpt_uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	var history := doc.undo_stack.size()
	var preview: Dictionary = doc.preview_after.duplicate(true)
	var native: PackedFloat32Array = terrain.heights.duplicate()
	var layers_before: Variant = (doc.sculpt_layers[0] as Dictionary).duplicate(true)
	var revision := doc.edit_revision
	check(doc.begin_sculpt_opacity_preview(0), "t66 bake: staged sculpt opacity gesture")
	check(doc.preview_sculpt_layer_opacity(sculpt_uid, 0.5), "t66 bake: staged opacity 0.5")
	var staged_preview: Dictionary = doc.preview_after.duplicate(true)
	var staged_heights: PackedFloat32Array = terrain.heights.duplicate()
	check(not doc.bake_preview(), "t66 bake: generic Bake refuses staged opacity")
	check(doc._sculpt_opacity_preview_uid == sculpt_uid, "t66 bake: gesture UID survives refusal")
	check(doc.preview_owner == "sculpt" and doc.preview_after == staged_preview and terrain.heights == staged_heights,
		"t66 bake: refusal preserves preview and native heights")
	check((doc.sculpt_layers[0] as Dictionary) == layers_before, "t66 bake: refusal preserves layers")
	check(doc.undo_stack.size() == history and doc.edit_revision == revision,
		"t66 bake: refusal records no history")
	check(doc.commit_sculpt_opacity_preview(sculpt_uid, 0.5), "t66 bake: gesture still commits after refusal")
	doc.cancel_sculpt_opacity_preview(sculpt_uid)
	check(doc._sculpt_opacity_preview_uid == -1, "t66 bake: cancel is a safe no-op after commit")
	check(doc.bake_preview(), "t66 bake: legal Bake succeeds after commit")
	check(doc.undo_stack.size() == history + 2, "t66 bake: commit and Bake each add one Undo")

	var foreign := fresh_document(fixture, "t66-bake-staged-color")
	check(foreign.add_color_layer() == 0, "t66 bake: color layer")
	var color_sample := 200 * foreign.package.terrain.dimensions.x + 200
	(foreign.color_layers[0] as Dictionary)["samples"] = {color_sample: {"rgb": 0xff0000, "coverage": 1.0}}
	check(foreign.color_preview(), "t66 bake: color preview")
	var color_uid := int((foreign.color_layers[0] as Dictionary)["uid"])
	var color_history := foreign.undo_stack.size()
	check(foreign.begin_color_opacity_preview(0), "t66 bake: staged color gesture")
	check(foreign.preview_color_layer_opacity(color_uid, 0.4), "t66 bake: staged color opacity 0.4")
	check(not foreign.bake_preview(), "t66 bake: generic Bake refuses staged color opacity")
	check(foreign._color_opacity_preview_uid == color_uid, "t66 bake: color gesture UID survives refusal")
	check(foreign.undo_stack.size() == color_history, "t66 bake: color refusal records no history")
	foreign.cancel_color_opacity_preview(color_uid)


## T-66 P0: Sculpt Bake must not delete the layer stack mid-gesture, and must
## refuse foreign preview owners without touching the staged value.
func test_t66_sculpt_bake_admission_under_staged_opacity(fixture: String) -> void:
	var doc := fresh_document(fixture, "t66-sculpt-bake-staged")
	var terrain: Terrain = doc.package.terrain
	check(doc.add_sculpt_layer() == 0, "t66 sculpt bake: layer")
	check(doc.sculpt_dab(Vector2(220.0, 220.0), 12.0, 20.0), "t66 sculpt bake: delta")
	check(doc.sculpt_preview(), "t66 sculpt bake: preview")
	var uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	var history := doc.undo_stack.size()
	var native: PackedFloat32Array = terrain.heights.duplicate()
	check(doc.begin_sculpt_opacity_preview(0), "t66 sculpt bake: staged gesture")
	check(doc.preview_sculpt_layer_opacity(uid, 0.4), "t66 sculpt bake: staged 0.4")
	var staged_heights: PackedFloat32Array = terrain.heights.duplicate()
	check(not doc.bake_sculpt_layers(), "t66 sculpt bake: refuses staged opacity")
	check(doc.sculpt_layers.size() == 1 and doc.preview_owner == "sculpt",
		"t66 sculpt bake: refusal preserves stack and owner")
	check(terrain.heights == staged_heights and doc.undo_stack.size() == history,
		"t66 sculpt bake: refusal preserves native heights and history")
	check(doc.commit_sculpt_opacity_preview(uid, 0.4), "t66 sculpt bake: gesture commits after refusal")
	check(doc.sculpt_preview(), "t66 sculpt bake: recomposed preview")
	check(doc.bake_sculpt_layers(), "t66 sculpt bake: legal Bake succeeds")
	check(doc.sculpt_layers.is_empty(), "t66 sculpt bake: legal Bake clears stack")

	var foreign := fresh_document(fixture, "t66-sculpt-bake-foreign")
	check(foreign.add_sculpt_layer() == 0, "t66 sculpt bake: foreign layer")
	check(foreign.sculpt_dab(Vector2(220.0, 220.0), 12.0, 20.0), "t66 sculpt bake: foreign delta")
	check(foreign.preview_slope_plane(Vector2i(200, 200), 32.0, 300.0, Vector2(0.02, 0.0)),
		"t66 sculpt bake: slope preview")
	var slope_history := foreign.undo_stack.size()
	check(not foreign.bake_sculpt_layers(), "t66 sculpt bake: foreign preview refused")
	check(foreign.sculpt_layers.size() == 1 and foreign.undo_stack.size() == slope_history,
		"t66 sculpt bake: foreign refusal preserves stack and history")


## T-66 P0: staged Color Opacity must not be baked in by a generic Bake, and
## an active mask stroke must never let a Bake commit staged samples.
func test_t66_color_opacity_bake_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "t66-bake-color-opacity")
	check(doc.add_color_layer() == 0, "t66 color bake: layer")
	var sample := 200 * doc.package.terrain.dimensions.x + 200
	(doc.color_layers[0] as Dictionary)["samples"] = {sample: {"rgb": 0xff0000, "coverage": 1.0}}
	check(doc.color_preview(), "t66 color bake: preview")
	var uid := int((doc.color_layers[0] as Dictionary)["uid"])
	var history := doc.undo_stack.size()
	check(doc.begin_color_opacity_preview(0), "t66 color bake: staged gesture")
	check(doc.preview_color_layer_opacity(uid, 0.3), "t66 color bake: staged 0.3")
	check(not doc.bake_preview(), "t66 color bake: refuses staged opacity")
	check(doc._color_opacity_preview_uid == uid and doc.undo_stack.size() == history,
		"t66 color bake: staged identity and history survive")
	check(doc.commit_color_opacity_preview(uid, 0.3), "t66 color bake: gesture commits")
	check(doc.bake_preview(), "t66 color bake: legal Bake succeeds")

	var masked := fresh_document(fixture, "t66-bake-mask-stroke")
	check(masked.add_color_mask(0, 1.0) if masked.add_color_layer() == 0 else false,
		"t66 color bake: mask stroke fixture")
	check(masked.begin_color_mask_stroke(), "t66 color bake: mask stroke begins")
	var mask_history := masked.undo_stack.size()
	check(not masked.bake_preview(), "t66 color bake: refuses active mask stroke")
	check(masked.color_mask_stroke_active and masked.undo_stack.size() == mask_history,
		"t66 color bake: mask stroke survives refusal")
	masked.cancel_color_mask_stroke()

	var water := fresh_document(fixture, "t66-bake-water-stroke")
	check(water.begin_water_stroke(), "t66 color bake: water stroke begins")
	var water_history := water.undo_stack.size()
	check(not water.bake_preview(), "t66 color bake: refuses active water stroke")
	check(water.water_stroke_active and water.undo_stack.size() == water_history,
		"t66 color bake: water stroke survives refusal")
	water.end_water_stroke(0)


## T-66 P0: Water Height is a document mutation and must carry the same
## gesture admission as Paths, Objects and Environment. Undo/Redo uses the
## internal primitive and must remain unaffected.
func test_t66_water_height_admission(fixture: String) -> void:
	var plain := fresh_document(fixture, "t66-water-plain")
	var water_layer: int = int(plain.package.water.layers[0]["index"]) if not plain.package.water.layers.is_empty() else 0
	var before := plain.water_layer_height(water_layer)
	check(plain.set_water_height(water_layer, before + 10.0), "t66 water: normal committed edit")
	check(plain.undo_stack.size() == 1, "t66 water: one Undo for committed edit")
	plain.undo()
	check(is_equal_approx(plain.water_layer_height(water_layer), before), "t66 water: undo restores height")
	plain.redo()
	check(is_equal_approx(plain.water_layer_height(water_layer), before + 10.0), "t66 water: redo restores height")
	var noop_history := plain.undo_stack.size()
	var revision := plain.edit_revision
	check(plain.set_water_height(water_layer, before + 10.0), "t66 water: unchanged value is a no-op")
	check(plain.undo_stack.size() == noop_history and plain.edit_revision == revision,
		"t66 water: no-op adds no Undo and no revision")

	var color := fresh_document(fixture, "t66-water-color-gesture")
	check(color.add_color_layer() == 0, "t66 water: color layer")
	var color_uid := int((color.color_layers[0] as Dictionary)["uid"])
	var color_before := color.water_layer_height(water_layer)
	var color_history := color.undo_stack.size()
	check(color.begin_color_opacity_preview(0), "t66 water: staged color gesture")
	check(not color.set_water_height(water_layer, color_before + 10.0), "t66 water: color gesture refuses Water Height")
	check(is_equal_approx(color.water_layer_height(water_layer), color_before), "t66 water: refused edit leaves water unchanged")
	check(color._color_opacity_preview_uid == color_uid, "t66 water: refused edit preserves gesture UID")
	check(color.undo_stack.size() == color_history, "t66 water: refused edit adds no Undo")
	color.cancel_color_opacity_preview(color_uid)

	var sculpt := fresh_document(fixture, "t66-water-sculpt-gesture")
	check(sculpt.add_sculpt_layer() == 0, "t66 water: sculpt layer")
	check(sculpt.sculpt_dab(Vector2(220.0, 220.0), 12.0, 20.0), "t66 water: sculpt delta")
	var sculpt_uid := int((sculpt.sculpt_layers[0] as Dictionary)["uid"])
	var sculpt_before := sculpt.water_layer_height(water_layer)
	check(sculpt.begin_sculpt_opacity_preview(0), "t66 water: staged sculpt gesture")
	check(not sculpt.set_water_height(water_layer, sculpt_before + 10.0), "t66 water: sculpt gesture refuses Water Height")
	check(is_equal_approx(sculpt.water_layer_height(water_layer), sculpt_before), "t66 water: sculpt refusal leaves water unchanged")
	sculpt.cancel_sculpt_opacity_preview(sculpt_uid)

	var stroke := fresh_document(fixture, "t66-water-stroke")
	check(stroke.begin_water_stroke(), "t66 water: active water stroke")
	check(not stroke.set_water_height(water_layer, stroke.water_layer_height(water_layer) + 10.0),
		"t66 water: active water stroke refuses height change")
	stroke.end_water_stroke(water_layer)

	var preview := fresh_document(fixture, "t66-water-preview")
	var sample := 200 * preview.package.terrain.dimensions.x + 200
	check(preview.show_preview({sample: preview.package.terrain.heights[sample] + 1.0}, {}, "slope"),
		"t66 water: foreign preview active")
	var preview_before_height := preview.water_layer_height(water_layer)
	check(not preview.set_water_height(water_layer, preview_before_height + 10.0),
		"t66 water: foreign preview refuses height change")
	preview.clear_preview()
	check(preview.set_water_height(water_layer, preview_before_height + 10.0),
		"t66 water: normal edit admitted after preview cleared")


## T-66 P0: exact gesture ownership. A staged Color gesture admits only the
## Color domain preview; Sculpt preview must not capture the document. The
## mirror case refuses Color publication during a Sculpt gesture.
func test_t66_preview_owner_exactness(fixture: String) -> void:
	var doc := fresh_document(fixture, "t66-preview-color-gesture")
	check(doc.add_color_layer() == 0, "t66 preview owner: color layer")
	var color_sample := 200 * doc.package.terrain.dimensions.x + 200
	(doc.color_layers[0] as Dictionary)["samples"] = {color_sample: {"rgb": 0xff0000, "coverage": 1.0}}
	var color_uid := int((doc.color_layers[0] as Dictionary)["uid"])
	var history := doc.undo_stack.size()
	var native: PackedFloat32Array = doc.package.terrain.heights.duplicate()
	check(doc.begin_color_opacity_preview(0), "t66 preview owner: staged Color gesture")
	check(not doc.sculpt_preview(), "t66 preview owner: Sculpt Preview refused under Color gesture")
	check(doc._color_opacity_preview_uid == color_uid, "t66 preview owner: refused Sculpt Preview keeps gesture UID")
	check(doc.preview_owner.is_empty() and doc.package.terrain.heights == native,
		"t66 preview owner: no stale owner or native mutation after refusal")
	check(doc.undo_stack.size() == history, "t66 preview owner: refusal adds no Undo")
	check(doc.color_preview() and doc.preview_owner == "color",
		"t66 preview owner: own Color Preview admitted")
	doc.cancel_color_opacity_preview(color_uid)

	var mirror := fresh_document(fixture, "t66-preview-sculpt-gesture")
	check(mirror.add_color_layer() == 0, "t66 preview owner: mirror color layer")
	var mirror_sample := 200 * mirror.package.terrain.dimensions.x + 200
	(mirror.color_layers[0] as Dictionary)["samples"] = {mirror_sample: {"rgb": 0xff0000, "coverage": 1.0}}
	var mirror_uid := int((mirror.color_layers[0] as Dictionary)["uid"])
	check(mirror.begin_color_opacity_preview(0), "t66 preview owner: mirror staged gesture")
	check(mirror.preview_color_layer_opacity(mirror_uid, 0.4), "t66 preview owner: own Color Preview admitted")
	check(mirror.preview_owner == "color", "t66 preview owner: own Color publication owns the surface")
	check(mirror._color_opacity_preview_uid == mirror_uid, "t66 preview owner: own Color publication keeps UID")
	mirror.cancel_color_opacity_preview(mirror_uid)
	mirror.clear_preview()
	check(mirror.add_sculpt_layer() == 0, "t66 preview owner: mirror sculpt layer")
	check(mirror.sculpt_dab(Vector2(220.0, 220.0), 12.0, 20.0), "t66 preview owner: mirror sculpt delta")
	var mirror_sculpt_uid := int((mirror.sculpt_layers[0] as Dictionary)["uid"])
	check(mirror.begin_sculpt_opacity_preview(0), "t66 preview owner: mirror Sculpt gesture")
	check(not mirror.show_preview({}, {Terrain.Layer.COLOR: {mirror_sample: 0xff0000}}, "color"),
		"t66 preview owner: direct Color publication refused under Sculpt gesture")
	check(mirror._sculpt_opacity_preview_uid == mirror_sculpt_uid, "t66 preview owner: Sculpt gesture UID survives refusal")
	check(mirror.preview_owner.is_empty(), "t66 preview owner: no stale owner after cross-domain refusal")
	mirror.cancel_sculpt_opacity_preview(mirror_sculpt_uid)


## T-66 P1: identical VRV Preview inputs must not accumulate displacement on
## the displayed surface. Repeated evaluation, parameter A/B/A, Cancel and
## one-Undo Apply all operate on the committed baseline.
func test_t66_vrv_preview_determinism(fixture: String) -> void:
	var doc := fresh_document(fixture, "t66-vrv-determinism")
	var terrain: Terrain = doc.package.terrain
	var dims := terrain.dimensions
	var native: PackedFloat32Array = terrain.heights.duplicate()
	var region := Rect2i(maxi(0, dims.x / 2 - 24), maxi(0, dims.y / 2 - 24), 48, 48)
	var operations := ["smooth", "rough_plus", "rough_minus", "relief_plus", "relief_minus"]
	for op in operations:
		var params := {"strength": 35, "grain_m": 16, "seed": 7, "symmetry": "none"}
		check(doc.preview_vrv_shape(String(op), params, region), "t66 vrv: %s Preview A" % op)
		var first: Dictionary = doc.preview_after.duplicate(true)
		var shown: PackedFloat32Array = terrain.heights.duplicate()
		check(not first.is_empty(), "t66 vrv: %s produced values" % op)
		check(doc.preview_vrv_shape(String(op), params, region), "t66 vrv: %s Preview A repeat" % op)
		check(doc.preview_after == first and terrain.heights == shown,
			"t66 vrv: %s repeated preview is deterministic" % op)
		doc.clear_preview()
		check(terrain.heights == native, "t66 vrv: %s Cancel restores exact baseline" % op)

	var params_a := {"strength": 25, "grain_m": 16, "seed": 7, "symmetry": "none"}
	var params_b := {"strength": 65, "grain_m": 16, "seed": 7, "symmetry": "none"}
	check(doc.preview_vrv_shape("rough_plus", params_a, region), "t66 vrv: parameter A")
	var first_values: Dictionary = doc.preview_after.duplicate(true)
	check(doc.preview_vrv_shape("rough_plus", params_b, region), "t66 vrv: parameter B")
	check(doc.preview_after != first_values, "t66 vrv: parameter B differs from A")
	check(doc.preview_vrv_shape("rough_plus", params_a, region), "t66 vrv: parameter A again")
	check(doc.preview_after == first_values, "t66 vrv: parameter A restored exactly")
	doc.clear_preview()
	var history := doc.undo_stack.size()
	check(doc.preview_vrv_shape("rough_plus", params_a, region), "t66 vrv: apply preview")
	check(doc.bake_preview(), "t66 vrv: Apply bakes preview")
	check(doc.undo_stack.size() == history + 1, "t66 vrv: Apply records one Undo")
	doc.undo()
	check(terrain.heights == native, "t66 vrv: Undo restores exact baseline")
	doc.redo()
	check(terrain.heights != native, "t66 vrv: Redo re-applies baked result")



## T-67 P0: a Node Studio result must publish as an owned "node" preview and
## strict publication must refuse a foreign composition instead of clearing it.
func test_t67_node_preview_ownership(fixture: String) -> void:
	var doc := fresh_document(fixture, "t67-node-owner")
	var terrain: Terrain = doc.package.terrain
	var native: PackedFloat32Array = terrain.heights.duplicate()
	var sample := 200 * terrain.dimensions.x + 200
	check(doc.add_sculpt_layer() == 0, "t67 node: sculpt layer")
	check(doc.sculpt_dab(Vector2(200.0, 200.0), 12.0, 20.0, Document.BrushShape.CIRCLE),
		"t67 node: sculpt delta")
	check(doc.sculpt_preview(), "t67 node: sculpt owns the surface")
	var sculpt_values: Dictionary = doc.preview_after.duplicate(true)
	var sculpt_shown: PackedFloat32Array = terrain.heights.duplicate()
	var history := doc.undo_stack.size()

	# Strict owner-aware publication is refused before any buffer is cleared.
	var candidate := {sample: native[sample] + 9.0}
	check(not doc.show_preview(candidate, {}, "node", true),
		"t67 node: strict publication refuses a foreign Sculpt preview")
	check(doc.preview_owner == "sculpt" and doc.preview_after == sculpt_values
		and terrain.heights == sculpt_shown and doc.undo_stack.size() == history,
		"t67 node: refusal preserves composition, display and history")

	# The current default path must not be silently repurposed for node results.
	check(doc.show_preview(candidate), "t67 node: legacy ownerless publication is still available")
	check(doc.preview_owner.is_empty(), "t67 node: legacy publication keeps the empty owner")

	doc.clear_preview()
	check(doc.bake_preview([], [], "node") == false, "t67 node: ownerless preview cannot be baked as node")
	check(doc.undo_stack.size() == history, "t67 node: failed owner bake records no Undo")
	check(doc.show_preview(candidate, {}, "node", true), "t67 node: owned publication admitted on a free surface")
	check(doc.preview_owner == "node" and not doc.preview_after.is_empty(), "t67 node: document owns the node preview")
	check(doc.show_preview({sample: native[sample] + 12.0}, {}, "node", true),
		"t67 node: owned replacement updates the node preview")
	check(doc.preview_owner == "node" and absf(float(doc.preview_after[sample]) - (native[sample] + 12.0)) < 0.01,
		"t67 node: owned replacement keeps ownership and new data")
	doc.clear_preview()
	check(terrain.heights == native, "t67 node: cancel restores exact native heights")

	# Invalid async result must not clear a live Node preview.
	check(doc.show_preview(candidate, {}, "node", true), "t67 node: preview for stale-result guard")
	var preserved: Dictionary = doc.preview_after.duplicate(true)
	check(not doc.show_preview({"oops": 1.0}, {}, "node", true), "t67 node: invalid result refused")
	check(doc.preview_owner == "node" and doc.preview_after == preserved,
		"t67 node: invalid result preserves the live preview")
	doc.clear_preview()


## T-67 P0: Node Bake must consume only a node-owned preview, produce one Undo
## and leave native TER restored exactly by Undo and reproduced by Redo.
func test_t67_node_preview_bake_history(fixture: String) -> void:
	var doc := fresh_document(fixture, "t67-node-bake")
	var terrain: Terrain = doc.package.terrain
	var native: PackedFloat32Array = terrain.heights.duplicate()
	var sample := 200 * terrain.dimensions.x + 200
	var candidate := {sample: native[sample] + 7.0}
	var history := doc.undo_stack.size()
	check(doc.show_preview(candidate, {}, "node", true), "t67 bake: node preview published")
	check(doc.bake_preview([], [], "node"), "t67 bake: node-owned Bake admitted")
	check(doc.undo_stack.size() == history + 1, "t67 bake: one atomic Undo")
	check(absf(terrain.heights[sample] - (native[sample] + 7.0)) < 0.01,
		"t67 bake: native sample receives the preview value")
	check(not doc.has_preview() and doc.preview_owner.is_empty(), "t67 bake: preview ownership released")
	doc.undo()
	check(terrain.heights == native, "t67 bake: Undo restores exact native baseline")
	doc.redo()
	check(absf(terrain.heights[sample] - (native[sample] + 7.0)) < 0.01,
		"t67 bake: Redo restores the baked value")


## T-67 P1: global Mask Presets are versioned, strictly validated, atomically
## published, independent of BZMAG and applied with clipboard Undo semantics.
func test_t67_mask_presets(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t67-presets")
	var terrain: Terrain = doc.package.terrain
	var dims := terrain.dimensions
	var color_sample := 200 * dims.x + 200
	var sculpt_sample := 210 * dims.x + 210
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25), "t67 preset: color layer and mask")
	check(doc.add_sculpt_layer() == 0 and doc.add_sculpt_mask(0, 0.0), "t67 preset: sculpt layer and mask")
	(doc.color_layers[0] as Dictionary)["mask"]["samples"] = {color_sample: 0.8}
	(doc.sculpt_layers[0] as Dictionary)["mask"]["samples"] = {sculpt_sample: 0.6}
	var color_payload := doc.copy_mask("color", 0)
	var sculpt_payload := doc.copy_mask("sculpt", 0)
	check(not color_payload.is_empty() and not sculpt_payload.is_empty(), "t67 preset: clipboard capture")

	var store := Presets.new()
	store.root = scratch.path_join("mask-presets")
	var history := doc.undo_stack.size()
	check(store.save("color", "Edge Fade", color_payload, "soft boundary"), "t67 preset: atomic save")
	check(store.save("sculpt", "Ridge Reveal", sculpt_payload), "t67 preset: sculpt save")
	check(doc.undo_stack.size() == history, "t67 preset: saving records no document Undo")
	var loaded := store.load_preset("color", "Edge Fade")
	check(int(loaded.get("schema", -1)) == Presets.SCHEMA and String(loaded.get("domain", "")) == "color",
		"t67 preset: schema and domain survive JSON round trip")
	check((loaded["samples"] as Dictionary) == (color_payload["samples"] as Dictionary),
		"t67 preset: sparse samples survive JSON integers-as-floats")
	check(store.list("color").size() == 1 and store.list("sculpt").size() == 1,
		"t67 preset: library listing is domain separated")

	# Save is a detached snapshot: later live edits cannot change stored data.
	check(doc.fill_color_mask(0, 0.0), "t67 preset: mutate source mask after save")
	check(is_equal_approx(float(store.load_preset("color", "Edge Fade")["default"]), 0.25),
		"t67 preset: stored data is independent of the layer")
	var apply_history := doc.undo_stack.size()
	check(doc.apply_mask_preset("color", 0, loaded), "t67 preset: apply to existing mask")
	check(doc.undo_stack.size() == apply_history + 1, "t67 preset: apply records one Undo")
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 0.25),
		"t67 preset: applied default restored")
	doc.undo()
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 0.0),
		"t67 preset: Undo restores pre-apply mask")
	doc.redo()
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 0.25),
		"t67 preset: Redo reapplies the preset")
	var noop_history := doc.undo_stack.size()
	check(doc.apply_mask_preset("color", 0, loaded), "t67 preset: identical apply admitted")
	check(doc.undo_stack.size() == noop_history, "t67 preset: identical apply records no Undo")

	var fresh := fresh_document(fixture, "t67-preset-unmasked")
	check(fresh.add_color_layer() == 0, "t67 preset: unmasked target")
	var fresh_history := fresh.undo_stack.size()
	check(fresh.apply_mask_preset("color", 0, loaded), "t67 preset: apply to unmasked layer")
	check((fresh.color_layers[0] as Dictionary).get("mask", null) is Dictionary,
		"t67 preset: apply creates a mask")
	check(fresh.undo_stack.size() == fresh_history + 1, "t67 preset: unmasked apply is one Undo")
	fresh.undo()
	check((fresh.color_layers[0] as Dictionary).get("mask", null) == null,
		"t67 preset: Undo removes the created mask")

	# Reject incompatible dimensions, domain and malformed records before any mutation.
	var wrong_dims := loaded.duplicate(true)
	wrong_dims["width"] = dims.x + 1
	check(not doc.apply_mask_preset("color", 0, wrong_dims), "t67 preset: apply rejects bad dimensions")
	var out_of_range := loaded.duplicate(true)
	out_of_range["samples"] = {dims.x * dims.y: 0.5}
	check(not store.save("color", "Out of Range", out_of_range), "t67 preset: out-of-range sample rejected")
	check(not store.save("sculpt", "Cross Domain", color_payload), "t67 preset: cross-domain save rejected")
	check(not doc.apply_mask_preset("sculpt", 0, color_payload), "t67 preset: cross-domain apply rejected")
	var malformed := loaded.duplicate(true)
	malformed["samples"] = {"oops": 0.5}
	check(not doc.apply_mask_preset("color", 0, malformed), "t67 preset: malformed samples rejected")
	check(doc.undo_stack.size() == noop_history, "t67 preset: all refusals record no Undo")

	check(store.rename("color", "Edge Fade", "Soft Edge"), "t67 preset: rename")
	check(store.exists("color", "Soft Edge") and not store.exists("color", "Edge Fade"),
		"t67 preset: rename replaces the old name")
	check(doc.undo_stack.size() == noop_history, "t67 preset: rename records no Undo")
	check(store.delete("color", "Soft Edge"), "t67 preset: delete")
	check(store.list("color").is_empty(), "t67 preset: deleted preset leaves the library")

	# T-164: a stray oversized record is refused by its FILE LENGTH before any
	# read. A 300 MiB sparse file matching a preset's canonical name is never
	# materialized by list()/record_identity(); the peak-memory delta keeps the
	# read-then-check shape from passing silently.
	var stray_dir := store.root.path_join("color")
	DirAccess.make_dir_recursive_absolute(stray_dir)
	var stray := stray_dir.path_join(Presets.filename("color", "Stray Oversized"))
	var stray_handle := FileAccess.open(stray, FileAccess.WRITE)
	stray_handle.seek(300 * 1024 * 1024)
	stray_handle.store_8(0)
	stray_handle.close()
	var stray_length := FileAccess.open(stray, FileAccess.READ).get_length()
	check(stray_length > Presets.MAX_PRESET_BYTES, "t67 preset: the oversized probe exceeds the preset bound")
	var peak_before := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	var stray_identity := store.record_identity("color", "Stray Oversized")
	var stray_list := store.list("color")
	var peak_after := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	check(stray_identity["state"] == Presets.STATE_UNREADABLE and String(stray_identity["digest"]).is_empty(),
		"t67 preset: an oversized record is unreadable, never digested")
	check(stray_list.is_empty(), "t67 preset: an oversized record is not listed")
	var stray_grew := (peak_after - peak_before) / 1048576.0
	check(stray_grew < 64.0, "t67 preset: an oversized record is refused without being read (peak grew %.1f MiB)" % stray_grew)
	DirAccess.remove_absolute(stray)

	# Reopen in a new store instance: presets are reusable across sessions.
	check(store.save("color", "Persistent", color_payload), "t67 preset: save for reopen")
	var reopened_store := Presets.new()
	reopened_store.root = store.root
	var reopened := reopened_store.load_preset("color", "Persistent")
	check(not reopened.is_empty() and (reopened["samples"] as Dictionary) == (color_payload["samples"] as Dictionary),
		"t67 preset: reusable from a fresh store instance")
	var writer := Snapshots.new()
	var project := scratch.path_join("t67-preset-roundtrip.bzmag")
	check(writer.save_project(doc, project), "t67 preset: BZMAG save")
	var reopened_doc := Document.new()
	check(reopened_doc.open(project), "t67 preset: BZMAG reopen")
	check((reopened_doc.color_layers[0] as Dictionary)["mask"] == (doc.color_layers[0] as Dictionary)["mask"],
		"t67 preset: mask state survives BZMAG round trip")



## T-67 P1: a rectangle is an editor-side constraint enforced at the sample
## mutation boundary, including mirrored dabs, large brushes and inverted rects.
func test_t67_rectangle_mask_painting(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t67-rect-paint")
	var terrain: Terrain = doc.package.terrain
	var dims := terrain.dimensions
	var inside := 210 * dims.x + 210
	var outside := 210 * dims.x + 260
	var far_outside := 210 * dims.x + 300
	var edge_outside := 210 * dims.x + 232
	check(doc.add_sculpt_layer() == 0 and doc.add_sculpt_mask(0, 0.0), "t67 rect: sculpt layer and mask")
	check(doc.set_mask_selection(Rect2i(200, 200, 32, 32), true), "t67 rect: set half-open rectangle")
	check(doc.begin_sculpt_mask_stroke(), "t67 rect: begin stroke")
	# Large brush crosses the border; only samples inside the rect may change.
	check(doc.sculpt_mask_dab(Vector2(216.0, 216.0), 64.0, 1.0, Document.BrushShape.CIRCLE, 1.0),
		"t67 rect: dab crosses the rectangle border")
	var mask: Dictionary = (doc.sculpt_layers[0] as Dictionary)["mask"]
	var samples: Dictionary = mask["samples"]
	check(samples.has(inside), "t67 rect: inside sample painted")
	check(not samples.has(outside) and not samples.has(far_outside) and not samples.has(edge_outside),
		"t67 rect: outside samples unchanged")
	var stroke_history := doc.undo_stack.size()
	check(doc.end_sculpt_mask_stroke(), "t67 rect: commit stroke")
	check(doc.undo_stack.size() == stroke_history + 1, "t67 rect: one Undo for the stroke")
	doc.undo()
	check(((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"].is_empty(),
		"t67 rect: Undo restores empty mask")
	doc.redo()
	check(((doc.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"].has(inside),
		"t67 rect: Redo restores constrained mask")

	# Inverted selection: every sample outside the rectangle may change.
	var inverse := fresh_document(fixture, "t67-rect-inverse")
	check(inverse.add_sculpt_layer() == 0 and inverse.add_sculpt_mask(0, 0.0), "t67 rect: inverse layer")
	check(inverse.set_mask_selection(Rect2i(200, 200, 32, 32), true), "t67 rect: inverse base rectangle")
	check(inverse.invert_mask_selection(), "t67 rect: inversion admitted")
	check(inverse.begin_sculpt_mask_stroke(), "t67 rect: inverted stroke begins")
	check(inverse.sculpt_mask_dab(Vector2(260.0, 210.0), 8.0, 1.0, Document.BrushShape.CIRCLE, 1.0),
		"t67 rect: inverted dab paints outside")
	var inv_samples: Dictionary = ((inverse.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(inv_samples.has(outside) and not inv_samples.has(inside),
		"t67 rect: inverted selection excludes the rectangle")
	inverse.cancel_sculpt_mask_stroke()

	# Mirrored dab must satisfy the constraint independently per sample.
	var mirror := fresh_document(fixture, "t67-rect-mirror")
	check(mirror.add_sculpt_layer() == 0 and mirror.add_sculpt_mask(0, 0.0), "t67 rect: mirror layer")
	check(mirror.set_mask_selection(Rect2i(200, 200, 32, 32), true), "t67 rect: mirror rectangle")
	check(mirror.begin_sculpt_mask_stroke(), "t67 rect: mirror stroke begins")
	var mirrored_point := Vector2(dims.x - 1 - 216.0, 216.0)
	check(mirror.sculpt_mask_dab(mirrored_point, 64.0, 1.0, Document.BrushShape.CIRCLE, 1.0),
		"t67 rect: mirrored dab rejected by selection")
	var mirror_samples: Dictionary = ((mirror.sculpt_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(mirror_samples.is_empty(), "t67 rect: mirrored dab writes nothing outside the selection")
	mirror.cancel_sculpt_mask_stroke()

	# Lifecycle: zero-size and out-of-map rectangles clear the constraint;
	# document switch must not leave a stale filter behind.
	check(doc.set_mask_selection(Rect2i(5, 5, 0, 10), true), "t67 rect: zero-size selection clears constraint")
	check(not doc.mask_selection_enabled, "t67 rect: zero-size selection not active")
	check(doc.set_mask_selection(Rect2i(dims.x - 8, dims.y - 8, 40, 40), true), "t67 rect: clipped border rect")
	check(doc.mask_selection_rect.end == dims, "t67 rect: border rect clipped to map limits")
	check(doc.set_mask_selection(Rect2i(-20, -20, 40, 40), true), "t67 rect: partly outside selection clipped")
	check(doc.mask_selection_rect.position == Vector2i.ZERO, "t67 rect: negative origin clipped")
	var other := fresh_document(fixture, "t67-rect-other-doc")
	check(other.set_mask_selection(Rect2i(), false), "t67 rect: no selection means unconstrained")
	check(other.sample_in_mask_selection(0, 0) and other.sample_in_mask_selection(dims.x - 1, dims.y - 1),
		"t67 rect: no selection accepts every sample")


## Presets, clipboard and whole-mask operations stay whole-mask under an active
## rectangle; only the brush obeys the region constraint.
func test_t67_selection_preset_interaction(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t67-selection-policy")
	var terrain: Terrain = doc.package.terrain
	var dims := terrain.dimensions
	var inside := 210 * dims.x + 210
	var outside := 210 * dims.x + 260
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.0), "t67 policy: color mask")
	(doc.color_layers[0] as Dictionary)["mask"]["samples"] = {inside: 1.0, outside: 1.0}
	var payload := doc.copy_mask("color", 0)
	var store := Presets.new()
	store.root = scratch.path_join("t67-policy-presets")
	check(store.save("color", "Whole", payload), "t67 policy: save whole-mask preset")
	check(doc.set_mask_selection(Rect2i(200, 200, 32, 32), true), "t67 policy: active rectangle")
	check(doc.fill_color_mask(0, 0.0), "t67 policy: Fill stays whole-mask")
	check(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"].is_empty(),
		"t67 policy: Fill ignores the rectangle")
	check(doc.apply_mask_preset("color", 0, store.load_preset("color", "Whole")),
		"t67 policy: Apply Preset ignores the rectangle")
	var restored: Dictionary = ((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(restored.has(inside) and restored.has(outside), "t67 policy: preset restores every sample")
	check(doc.paste_mask("color", 0, payload), "t67 policy: Paste ignores the rectangle")
	check(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"] == restored,
		"t67 policy: clipboard payload stays whole-mask")
	check(doc.invert_color_mask(0), "t67 policy: Invert ignores the rectangle")
	var inverted: Dictionary = ((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"]
	check(is_equal_approx(float(inverted[inside]), 0.0) and is_equal_approx(float(inverted[outside]), 0.0)
		and is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 1.0),
		"t67 policy: inverted mask is whole-mask")


## T-71 CORE-2/CORE-4: selection inversion is an exact toggle, a full-map
## inversion forbids every sample, and refusals never report false success.
func test_t71_mask_selection_invariants(fixture: String) -> void:
	var doc := fresh_document(fixture, "t71-selection-invariants")
	var dims: Vector2i = doc.package.terrain.dimensions
	var inside := 210 * dims.x + 210
	var outside := 210 * dims.x + 260
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.0),
		"t71 selection: masked color layer")
	check(doc.set_mask_selection(Rect2i(200, 200, 32, 32), true),
		"t71 selection: rectangle set")
	check(doc.sample_in_mask_selection(210, 210) and not doc.sample_in_mask_selection(260, 210),
		"t71 selection: initial rectangle admits only the interior")
	check(doc.invert_mask_selection(), "t71 selection: first invert admitted")
	check(not doc.sample_in_mask_selection(210, 210) and doc.sample_in_mask_selection(260, 210),
		"t71 selection: first invert flips sample filtering")
	check(doc.invert_mask_selection(), "t71 selection: second invert admitted")
	check(not doc.mask_selection_inverted and doc.sample_in_mask_selection(210, 210)
		and not doc.sample_in_mask_selection(260, 210),
		"t71 selection: second invert restores the original selection")
	# A single band is representable as a rectangle; it must not inherit the
	# inverted flag from an earlier complement.
	check(doc.invert_mask_selection(), "t71 selection: band invert admitted")
	check(doc.set_mask_selection(Rect2i(0, 0, 32, dims.y), true),
		"t71 selection: edge band set")
	check(doc.invert_mask_selection() and not doc.mask_selection_inverted,
		"t71 selection: single-band complement clears the inverted flag")
	check(not doc.sample_in_mask_selection(16, 210) and doc.sample_in_mask_selection(260, 210),
		"t71 selection: single-band complement filters the correct half")
	# Full-map inversion must leave an active selection that admits no sample.
	check(doc.set_mask_selection(Rect2i(0, 0, dims.x, dims.y), true),
		"t71 selection: full map set")
	check(doc.invert_mask_selection(), "t71 selection: full map invert admitted")
	check(doc.mask_selection_enabled and doc.mask_selection_rect == Rect2i(0, 0, dims.x, dims.y)
		and doc.mask_selection_inverted,
		"t71 selection: full map stays active and inverted instead of clearing")
	check(doc.begin_color_mask_stroke(), "t71 selection: inverted full map admits a stroke")
	check(doc.color_mask_dab(Vector2(210.0, 210.0), 2.0, 1.0, Document.BrushShape.CIRCLE),
		"t71 selection: dab admitted but has no eligible samples")
	check(doc.color_mask_dab(Vector2(260.0, 210.0), 2.0, 1.0, Document.BrushShape.CIRCLE),
		"t71 selection: second dab also has no eligible samples")
	check(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["samples"].is_empty(),
		"t71 selection: inverted full map admits no sample")
	doc.cancel_color_mask_stroke()
	check(not doc.sample_in_mask_selection(210, 210) and not doc.sample_in_mask_selection(260, 210),
		"t71 selection: inverted full map admits no sample")
	check(doc.invert_mask_selection() and doc.sample_in_mask_selection(210, 210)
		and doc.sample_in_mask_selection(260, 210),
		"t71 selection: second full-map invert restores unrestricted coverage")
	# CORE-4: a document refusal must not be reported as a completed selection.
	var staged := fresh_document(fixture, "t71-selection-refusal")
	check(staged.add_sculpt_layer() == 0 and staged.begin_sculpt_opacity_preview(0),
		"t71 refusal: staged opacity gesture opened")
	var previous_rect := staged.mask_selection_rect
	check(not staged.set_mask_selection(Rect2i(200, 200, 32, 32), true),
		"t71 refusal: selection change refused during gesture")
	check(staged.mask_selection_rect == previous_rect and staged.error.contains("gesture"),
		"t71 refusal: refusal preserves state and reports the document error")
	staged.cancel_sculpt_opacity_preview()


## T-71 CORE-6: a node-draft mutation must not clear another tool's preview.
func test_t71_node_studio_foreign_preview(fixture: String) -> void:
	var doc := fresh_document(fixture, "t71-node-foreign")
	check(doc.add_sculpt_layer() == 0, "t71 node: sculpt layer")
	check(doc.sculpt_dab(Vector2(200.0, 200.0), 8.0, 20.0, Document.BrushShape.CIRCLE),
		"t71 node: sculpt delta")
	check(doc.sculpt_preview() and doc.preview_owner == "sculpt",
		"t71 node: sculpt owns the surface")
	var studio := fresh_studio(doc)
	studio.set_parameter("opacity", 0.5)
	check(doc.preview_owner == "sculpt" and doc.has_preview(),
		"t71 node: parameter edit preserves a foreign preview")
	studio.queue_free()
	doc.clear_preview()


## T-71 CORE-5 and CORE-8: strict reader paths and loud WATR failures.
func test_t71_color_layers_without_sculpt(fixture: String) -> void:
	var doc := fresh_document(fixture, "t71-no-sculpt")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t71 color only: layer and mask")
	var writer := Snapshots.new()
	var project := scratch.path_join("t71-color-only.bzmag")
	check(writer.save_project(doc, project), "t71 color only: save BZMAG")
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(project))
	record.erase("sculptLayers")
	var stripped := scratch.path_join("t71-color-no-sculpt.bzmag")
	var out := FileAccess.open(stripped, FileAccess.WRITE)
	out.store_string(JSON.stringify(record))
	out.close()
	var reopened := Document.new()
	check(reopened.open(stripped), "t71 color only: schema-valid file opens: " + reopened.error)
	check(reopened.color_layers.size() == 1,
		"t71 color only: color layers survive when sculptLayers is absent")
	doc.clear_preview()


func test_t71_invalid_watr_companion(fixture: String) -> void:
	var stage := copy_package(fixture, scratch.path_join("t71-bad-wat"))
	var wat_path := ""
	for name in DirAccess.get_files_at(stage.get_base_dir()):
		if name.get_extension().to_lower() == "wat" or name.to_lower().ends_with(".wat"):
			wat_path = stage.get_base_dir().path_join(name)
			break
	check(not wat_path.is_empty(), "t71 wat: companion staged")
	if wat_path.is_empty():
		return
	var bytes := FileAccess.get_file_as_bytes(wat_path)
	check(bytes.size() > 0, "t71 wat: staged companion bytes available")
	if bytes.is_empty():
		return
	bytes.resize(bytes.size() - 1)
	var out := FileAccess.open(wat_path, FileAccess.WRITE)
	check(out != null, "t71 wat: staged companion opened for write")
	if out == null:
		return
	out.store_buffer(bytes)
	out.close()
	var package := Package.new()
	var bzn_path := ""
	for name in DirAccess.get_files_at(stage.get_base_dir()):
		if name.get_extension().to_lower() == "bzn" or name.to_lower().ends_with(".bzn"):
			bzn_path = stage.get_base_dir().path_join(name)
			break
	check(not package.open(bzn_path), "t71 wat: truncated companion is refused")
	check(package.error.contains("WATR"), "t71 wat: error names the WATR companion: " + package.error)

## T-72: production Layers-panel preset workflow with no injected callback.
func test_t72_production_preset_gui(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t72-preset-gui")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t72 preset GUI: masked color layer")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.set_mask_preset_root(scratch.path_join("t72-presets"))
	check(not panel.mask_preset_input.is_valid(), "t72 preset GUI: no injected test callback")
	check(preset_row_exists(panel), "t72 preset GUI: production name row exists")
	var messages: Array[String] = []
	panel.mask_actions_applied.connect(func(_domain: String, msg: String): messages.append(msg))

	panel._on_mask_action("color", 7)
	check(panel.preset_row.visible and panel.preset_name_edit.visible and not panel.preset_pick.visible,
		"t72 preset GUI: Save asks for a name")
	panel.preset_name_edit.text = "Edge Fade"
	panel._on_preset_confirm()
	await process_frame
	var store := Presets.new()
	store.root = scratch.path_join("t72-presets")
	check(store.exists("color", "Edge Fade"), "t72 preset GUI: Save writes through production UI")
	check(messages.size() == 1 and messages[0].contains("Edge Fade"),
		"t72 preset GUI: Save reports the written preset")

	panel._on_mask_action("color", 7)
	panel.preset_name_edit.text = "Ridge"
	panel._on_preset_confirm()
	await process_frame
	check(store.exists("color", "Ridge"), "t72 preset GUI: second preset saved")
	check(store.list("color").size() == 2, "t72 preset GUI: two presets listed")

	check(doc.fill_color_mask(0, 0.0), "t72 preset GUI: mutate mask to 0")
	panel.refresh()
	panel._on_mask_action("color", 8)
	check(panel.preset_row.visible and panel.preset_pick.visible and panel.preset_pick.item_count == 2,
		"t72 preset GUI: Apply offers an explicit choice")
	panel.preset_pick.select(1)
	panel._on_preset_confirm()
	await process_frame
	check(is_equal_approx(float(((doc.color_layers[0] as Dictionary)["mask"] as Dictionary)["default"]), 0.25),
		"t72 preset GUI: Apply restores the selected preset")

	panel.refresh()
	panel._on_mask_action("color", 9)
	check(panel.preset_pick.item_count == 2, "t72 preset GUI: Rename offers explicit choice")
	panel.preset_pick.select(0)
	panel._on_preset_confirm()
	await process_frame
	panel.preset_name_edit.text = "Soft Edge"
	panel._on_preset_confirm()
	await process_frame
	check(not store.exists("color", "Edge Fade") and store.exists("color", "Soft Edge"),
		"t72 preset GUI: Rename changes the chosen preset only")

	panel.refresh()
	panel._on_mask_action("color", 10)
	var ridge_index := preset_pick_index(panel, "Ridge")
	check(ridge_index >= 0, "t72 preset GUI: Delete lists the named preset")
	panel.preset_pick.select(maxi(ridge_index, 0))
	panel._on_preset_confirm()
	await process_frame
	check(panel.preset_row.visible and panel.preset_prompt_label.text.contains("Delete preset"),
		"t72 preset GUI: Delete asks for explicit confirmation")
	panel._on_preset_cancel()
	await process_frame
	check(store.list("color").size() == 2, "t72 preset GUI: Cancel deletes nothing")
	panel._on_mask_action("color", 10)
	ridge_index = preset_pick_index(panel, "Ridge")
	check(ridge_index >= 0, "t72 preset GUI: Delete re-lists the named preset")
	panel.preset_pick.select(maxi(ridge_index, 0))
	panel._on_preset_confirm()
	await process_frame
	panel._on_preset_confirm()
	await process_frame
	check(store.list("color").size() == 1 and not store.exists("color", "Ridge"),
		"t72 preset GUI: confirmed Delete removes the chosen preset")
	panel.queue_free()


func preset_pick_index(panel: Node, prefix: String) -> int:
	for i in panel.preset_pick.item_count:
		if String(panel.preset_pick.get_item_text(i)).begins_with(prefix):
			return i
	return -1


func preset_row_exists(panel: Node) -> bool:
	return panel.get("preset_row") != null


## T-72: rectangle gesture is one-shot and selection mode is visible in the UI.
func test_t72_selection_gui_contract(fixture: String) -> void:
	var doc := fresh_document(fixture, "t72-selection-gui")
	var dims: Vector2i = doc.package.terrain.dimensions
	root.size = Vector2i(1120, 690)
	var editor_scene := preload("res://editor.tscn")
	var editor := editor_scene.instantiate()
	editor.settings_path = scratch.path_join("t72-selection-editor.cfg")
	root.add_child(editor)
	for _i in 4:
		await process_frame
	check(editor.open_map(doc.package.source_path), "t72 selection UI: open map")
	for _i in 4:
		await process_frame
	editor.set_mask_select_tool(true)
	var view_rect: Rect2 = editor.top.view_rect()
	check(view_rect.has_area(), "t72 selection UI: top view has a drawable rect")
	var start_point := view_rect.position + view_rect.size * 0.35
	var end_point := view_rect.position + view_rect.size * 0.65
	check(editor.top.sample_at(start_point).x >= 0.0 and editor.top.sample_at(end_point).x >= 0.0,
		"t72 selection UI: both drag points map onto the terrain")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = start_point
	editor.view_input(press, editor.top)
	var motion := InputEventMouseMotion.new()
	motion.position = end_point
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	editor.view_input(motion, editor.top)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = end_point
	editor.view_input(release, editor.top)
	check(not editor.mask_select_tool and not editor.mask_selecting,
		"t72 selection UI: drag release returns to brush")
	check(editor.document.mask_selection_enabled and editor.top.mask_selection.has_area(),
		"t72 selection UI: committed constraint and overlay persist")
	check(editor.tool_badge.text.contains("MASK INCLUDE RECT"),
		"t72 selection UI: status badge names paint-inside")
	editor.layers_panel._handle_mask_rect_action(13, "color")
	check(editor.tool_badge.text.contains("MASK EXCLUDE RECT"),
		"t72 selection UI: status badge names paint-outside after invert")
	editor.layers_panel._handle_mask_rect_action(12, "color")
	check(not editor.document.mask_selection_enabled and editor.top.mask_selection == Rect2i(),
		"t72 selection UI: Clear keeps 2D mirror honest")
	check(editor.scene_view.mask_selection == Rect2i(),
		"t72 selection UI: Clear keeps 3D mirror honest")
	check(editor.tool_badge.text.find("MASK") < 0, "t72 selection UI: badge drops stale mode")
	check(dims.x > 0, "t72 selection UI: fixture dimensions valid")
	editor.queue_free()


func preset_file_hashes(directory: String) -> Dictionary:
	var hashes := {}
	for file in DirAccess.get_files_at(directory):
		var context := HashingContext.new()
		if context.start(HashingContext.HASH_SHA256) != OK:
			continue
		context.update(FileAccess.get_file_as_bytes(directory.path_join(file)))
		hashes[file] = context.finish().hex_encode()
	return hashes


func sculpt_mask_defaults(doc: Document) -> Array:
	var defaults: Array = []
	for layer_v in doc.sculpt_layers:
		var mask_data: Variant = (layer_v as Dictionary).get("mask", null)
		defaults.append(-1.0 if mask_data == null else float((mask_data as Dictionary)["default"]))
	return defaults


## T-74 P0-1: the chooser is bound to the action's explicit domain. The item
## the user sees, selects and confirms is exactly the store entry acted upon,
## even when the two libraries differ in size and alphabetical order.
func test_t74_preset_domain_integrity(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t74-preset-domain")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t74 domain: masked color layer")
	check(doc.add_sculpt_layer() == 0 and doc.add_sculpt_mask(0, 0.4),
		"t74 domain: masked sculpt layer")
	var preset_root := scratch.path_join("t74-presets")
	var store := Presets.new()
	store.root = preset_root
	check(store.save("color", "Alpha Color", doc.copy_mask("color", 0)), "t74 domain: color preset A")
	check(store.save("color", "Zulu Color", doc.copy_mask("color", 0)), "t74 domain: color preset B")
	check(store.save("sculpt", "Ridge", doc.copy_mask("sculpt", 0)), "t74 domain: sculpt preset")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.set_mask_preset_root(preset_root)
	var messages: Array[String] = []
	panel.mask_actions_applied.connect(func(_domain: String, msg: String): messages.append(msg))

	check(doc.fill_color_mask(0, 0.0) and doc.fill_sculpt_mask(0, 0.0),
		"t74 domain: both targets reset before apply")
	panel.refresh()
	panel._on_mask_action("sculpt", 8)
	check(panel.preset_pick.item_count == 1,
		"t74 domain: sculpt Apply lists only the sculpt library (%d items)" % panel.preset_pick.item_count)
	check(panel.preset_pick.item_count == 1
		and String(panel.preset_pick.get_item_text(0)).begins_with("Ridge"),
		"t74 domain: sculpt Apply shows the sculpt preset")
	panel._on_preset_confirm()
	await process_frame
	check(is_equal_approx(float((((doc.sculpt_layers[0] as Dictionary)["mask"]) as Dictionary)["default"]), 0.4),
		"t74 domain: sculpt Apply wrote the sculpt preset")
	check(is_equal_approx(float((((doc.color_layers[0] as Dictionary)["mask"]) as Dictionary)["default"]), 0.0),
		"t74 domain: sculpt Apply left the color mask untouched")

	panel.refresh()
	panel._on_mask_action("color", 8)
	check(panel.preset_pick.item_count == 2,
		"t74 domain: color Apply lists only the color library (%d items)" % panel.preset_pick.item_count)
	check(panel.preset_pick.item_count == 2
		and String(panel.preset_pick.get_item_text(0)).begins_with("Alpha Color")
		and String(panel.preset_pick.get_item_text(1)).begins_with("Zulu Color"),
		"t74 domain: color chooser is the alphabetical color library")
	panel.preset_pick.select(1)
	panel._on_preset_confirm()
	await process_frame
	check(is_equal_approx(float((((doc.color_layers[0] as Dictionary)["mask"]) as Dictionary)["default"]), 0.25),
		"t74 domain: color Apply wrote the color preset")

	var color_hashes := preset_file_hashes(preset_root.path_join("color"))
	panel.refresh()
	panel._on_mask_action("sculpt", 9)
	check(panel.preset_pick.item_count == 1
		and String(panel.preset_pick.get_item_text(0)).begins_with("Ridge"),
		"t74 domain: sculpt Rename lists the sculpt library")
	panel._on_preset_confirm()
	await process_frame
	panel.preset_name_edit.text = "Ridge Two"
	panel._on_preset_confirm()
	await process_frame
	check(store.exists("sculpt", "Ridge Two") and not store.exists("sculpt", "Ridge"),
		"t74 domain: sculpt Rename changed the selected sculpt preset")
	check(preset_file_hashes(preset_root.path_join("color")) == color_hashes,
		"t74 domain: sculpt Rename left the color files byte-identical")

	var color_before_delete := preset_file_hashes(preset_root.path_join("color"))
	panel.refresh()
	panel._on_mask_action("sculpt", 10)
	check(panel.preset_pick.item_count == 1
		and String(panel.preset_pick.get_item_text(0)).begins_with("Ridge Two"),
		"t74 domain: sculpt Delete lists the sculpt library")
	panel._on_preset_confirm()
	await process_frame
	check(panel.preset_prompt_label.text.contains("Delete preset 'Ridge Two'"),
		"t74 domain: Delete confirms the visible sculpt choice")
	panel._on_preset_confirm()
	await process_frame
	check(store.list("sculpt").is_empty(), "t74 domain: Delete removed the selected sculpt preset")
	check(preset_file_hashes(preset_root.path_join("color")) == color_before_delete,
		"t74 domain: sculpt Delete left the color files byte-identical")
	check(messages.size() == 4, "t74 domain: each completed action reported exactly once")
	panel.queue_free()


## T-74 P0-2: after every await the action resolves its layer by UID inside the
## originating document. A reorder retargets nothing, a deletion and a document
## switch refuse instead of mutating a foreign layer or project.
func test_t74_preset_async_identity(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t74-async-identity")
	check(doc.add_sculpt_layer() == 0 and doc.add_sculpt_mask(0, 0.9), "t74 async: sculpt layer A")
	check(doc.add_sculpt_layer() == 1 and doc.add_sculpt_mask(1, 0.1), "t74 async: sculpt layer B")
	var preset_root := scratch.path_join("t74-async-presets")
	var store := Presets.new()
	store.root = preset_root
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.set_mask_preset_root(preset_root)
	check(doc.set_active_sculpt_layer(0), "t74 async: layer A active")

	panel._on_mask_action("sculpt", 7)
	check(panel.preset_row.visible, "t74 async: Save prompt open")
	check(doc.move_sculpt_layer(0, 1), "t74 async: reorder while Save prompt is open")
	panel.preset_name_edit.text = "Moved Ridge"
	panel._on_preset_confirm()
	await process_frame
	check(store.exists("sculpt", "Moved Ridge"), "t74 async: Save commits after reorder")
	check(is_equal_approx(float(store.load_preset("sculpt", "Moved Ridge")["default"]), 0.9),
		"t74 async: Save followed the original UID, not the stale index")

	check(doc.set_active_sculpt_layer(0), "t74 async: layer B active for the deletion case")
	panel.refresh()
	panel._on_mask_action("sculpt", 7)
	check(doc.remove_sculpt_layer(0), "t74 async: target layer deleted while Save prompt is open")
	panel.preset_name_edit.text = "Ghost"
	panel._on_preset_confirm()
	await process_frame
	check(not store.exists("sculpt", "Ghost"), "t74 async: deleted target writes no preset")
	check(panel.sculpt_status.text.contains("no longer exists"),
		"t74 async: refusal names the missing layer")

	var doc2 := fresh_document(fixture, "t74-async-apply")
	check(doc2.add_sculpt_layer() == 0 and doc2.add_sculpt_mask(0, 0.9), "t74 async apply: layer A")
	check(doc2.add_sculpt_layer() == 1 and doc2.add_sculpt_mask(1, 0.5), "t74 async apply: layer B")
	var apply_panel := LayersPanel.new()
	root.add_child(apply_panel)
	apply_panel.bind_document(doc2)
	apply_panel.set_mask_preset_root(preset_root)
	check(doc2.fill_sculpt_mask(0, 0.0), "t74 async apply: layer A reset")
	check(doc2.set_active_sculpt_layer(0), "t74 async apply: layer A active")
	apply_panel.refresh()
	apply_panel._on_mask_action("sculpt", 8)
	check(apply_panel.preset_pick.item_count == 1, "t74 async apply: chooser lists the saved preset")
	check(doc2.move_sculpt_layer(0, 1), "t74 async apply: reorder while Apply prompt is open")
	apply_panel._on_preset_confirm()
	await process_frame
	check(is_equal_approx(float((((doc2.sculpt_layers[1] as Dictionary)["mask"]) as Dictionary)["default"]), 0.9),
		"t74 async apply: preset landed on the original layer at its new slot")
	check(is_equal_approx(float((((doc2.sculpt_layers[0] as Dictionary)["mask"]) as Dictionary)["default"]), 0.5),
		"t74 async apply: the layer that took the old index is untouched")

	var doc_b := fresh_document(fixture, "t74-async-switch")
	check(doc_b.add_sculpt_layer() == 0 and doc_b.add_sculpt_mask(0, 0.1), "t74 async switch: document B")
	var switch_panel := LayersPanel.new()
	root.add_child(switch_panel)
	switch_panel.bind_document(doc2)
	switch_panel.set_mask_preset_root(preset_root)
	switch_panel.refresh()
	var doc_a_before := sculpt_mask_defaults(doc2)
	switch_panel._on_mask_action("sculpt", 8)
	check(switch_panel.preset_row.visible, "t74 async switch: Apply prompt open")
	var doc_b_history := doc_b.undo_stack.size()
	var doc_b_before := sculpt_mask_defaults(doc_b)
	switch_panel.bind_document(doc_b)
	check(not switch_panel.preset_row.visible, "t74 async switch: rebind closes the stale prompt")
	switch_panel._on_preset_confirm()
	await process_frame
	check(doc_b.undo_stack.size() == doc_b_history, "t74 async switch: new document records no Undo")
	check(sculpt_mask_defaults(doc_b) == doc_b_before, "t74 async switch: new document mask unchanged")
	check(sculpt_mask_defaults(doc2) == doc_a_before, "t74 async switch: old document unchanged")

	switch_panel.refresh()
	switch_panel._on_mask_action("sculpt", 7)
	switch_panel.refresh()
	switch_panel.preset_name_edit.text = "After Refresh"
	switch_panel._on_preset_confirm()
	await process_frame
	check(store.exists("sculpt", "After Refresh"),
		"t74 async: a harmless panel refresh keeps the pending Save alive")
	panel.queue_free()
	apply_panel.queue_free()
	switch_panel.queue_free()


## T-74 P0-3: one visible confirmation resolves at most one pending action.
func test_t74_preset_prompt_concurrency(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t74-preset-concurrency")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25), "t74 prompt: masked color layer")
	check(doc.add_sculpt_layer() == 0 and doc.add_sculpt_mask(0, 0.5), "t74 prompt: masked sculpt layer")
	var preset_root := scratch.path_join("t74-concurrency-presets")
	var store := Presets.new()
	store.root = preset_root
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.set_mask_preset_root(preset_root)
	var messages: Array[String] = []
	panel.mask_actions_applied.connect(func(_domain: String, msg: String): messages.append(msg))

	panel.refresh()
	panel._on_mask_action("color", 7)
	check(panel.preset_row.visible and panel.preset_prompt_label.text.contains("Save Mask Preset"),
		"t74 prompt: Save prompt open")
	panel._on_mask_action("color", 8)
	check(panel.preset_prompt_label.text.contains("Save Mask Preset"),
		"t74 prompt: a second same-domain action cannot steal the open prompt")
	check(panel.color_status.text.contains("open preset prompt"),
		"t74 prompt: the second action reports the refusal")
	panel._on_mask_action("sculpt", 7)
	check(panel.sculpt_status.text.contains("open preset prompt"),
		"t74 prompt: a cross-domain action is refused while a prompt is open")
	panel.preset_name_edit.text = "Only One"
	panel._on_preset_confirm()
	await process_frame
	check(store.list("color").size() == 1 and store.exists("color", "Only One"),
		"t74 prompt: one confirmation writes exactly one preset")
	var color_snapshot := preset_file_hashes(preset_root.path_join("color"))
	panel._on_preset_confirm()
	panel._on_preset_cancel()
	await process_frame
	check(preset_file_hashes(preset_root.path_join("color")) == color_snapshot,
		"t74 prompt: duplicate Confirm/Cancel after the prompt closed mutate nothing")
	check(messages.size() == 1, "t74 prompt: exactly one action reported")

	panel.refresh()
	panel._on_mask_action("color", 7)
	panel._on_preset_cancel()
	await process_frame
	check(preset_file_hashes(preset_root.path_join("color")) == color_snapshot,
		"t74 prompt: Cancel writes nothing")
	check(messages.size() == 1, "t74 prompt: Cancel reports nothing as completed")
	panel.queue_free()


## T-74 P1: a normal refresh must not re-enumerate the preset library.
func test_t74_preset_metadata_cache(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t74-preset-cache")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25), "t74 cache: masked color layer")
	var preset_root := scratch.path_join("t74-cache-presets")
	var store := Presets.new()
	store.root = preset_root
	check(store.save("color", "Cached", doc.copy_mask("color", 0)), "t74 cache: seeded preset")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.set_mask_preset_root(preset_root)
	Presets.list_calls = 0
	panel.refresh()
	var cold := Presets.list_calls
	check(cold == 0, "t74 cache: a warm refresh re-enumerates nothing (%d calls)" % cold)
	panel.refresh()
	panel.refresh()
	check(Presets.list_calls == cold, "t74 cache: repeated refreshes stay on the metadata cache")

	panel._on_mask_action("color", 7)
	panel.preset_name_edit.text = "Fresh"
	panel._on_preset_confirm()
	await process_frame
	check(Presets.list_calls == 1, "t74 cache: Save invalidates exactly once (%d calls)" % Presets.list_calls)
	panel.refresh()
	panel.refresh()
	check(Presets.list_calls == 1, "t74 cache: post-save refreshes reuse the new metadata")
	panel._on_mask_action("color", 8)
	check(panel.preset_pick.item_count == 2,
		"t74 cache: the saved preset is visible without extra enumeration (%d items)" % panel.preset_pick.item_count)
	panel._on_preset_cancel()
	await process_frame
	panel.queue_free()


## T-74 P1: selection mutation has one admission policy. A staged opacity
## gesture refuses both rectangle set and rectangle invert, and a refusal
## preserves the exact previous selection.
func test_t74_selection_invert_admission(fixture: String) -> void:
	var doc := fresh_document(fixture, "t74-selection-invert")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.0),
		"t74 invert: masked color layer")
	check(doc.set_mask_selection(Rect2i(200, 200, 32, 32), true), "t74 invert: rectangle set")
	var rect_before := doc.mask_selection_rect
	var inverted_before := doc.mask_selection_inverted
	check(doc.begin_color_opacity_preview(0), "t74 invert: staged color opacity gesture")
	check(not doc.invert_mask_selection(),
		"t74 invert: refused while a staged opacity gesture owns the document")
	check(doc.mask_selection_enabled and doc.mask_selection_rect == rect_before
		and doc.mask_selection_inverted == inverted_before,
		"t74 invert: refusal preserves the exact selection state")
	check(doc.error.contains("gesture"), "t74 invert: refusal names the gesture")
	doc.cancel_color_opacity_preview()
	check(doc.invert_mask_selection(), "t74 invert: admitted after the gesture is cancelled")
	check(not doc.sample_in_mask_selection(210, 210) and doc.sample_in_mask_selection(260, 210),
		"t74 invert: complement filtering is exact")
	check(doc.invert_mask_selection() and doc.sample_in_mask_selection(210, 210)
		and not doc.sample_in_mask_selection(260, 210),
		"t74 invert: double invert restores the original rectangle")

	var sculpt_doc := fresh_document(fixture, "t74-selection-invert-sculpt")
	check(sculpt_doc.add_sculpt_layer() == 0 and sculpt_doc.add_sculpt_mask(0, 0.0),
		"t74 invert: masked sculpt layer")
	check(sculpt_doc.set_mask_selection(Rect2i(200, 200, 32, 32), true),
		"t74 invert: sculpt rectangle set")
	check(sculpt_doc.begin_sculpt_opacity_preview(0), "t74 invert: staged sculpt opacity gesture")
	check(not sculpt_doc.invert_mask_selection(),
		"t74 invert: refused during a sculpt opacity gesture")
	sculpt_doc.cancel_sculpt_opacity_preview()
	check(sculpt_doc.invert_mask_selection(),
		"t74 invert: sculpt cancel restores invert admission")


## T-75 P0/P1: a destructive confirmation is bound to the record's bytes, the
## library exposes only canonical files, and rename is capacity-neutral.
func test_t75_preset_record_integrity(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t75-preset-store")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t75 store: masked color layer")
	check(doc.add_sculpt_layer() == 0 and doc.add_sculpt_mask(0, 0.4),
		"t75 store: masked sculpt layer")
	var payload := doc.copy_mask("color", 0)
	var sculpt_payload := doc.copy_mask("sculpt", 0)
	var preset_root := scratch.path_join("t75-presets")
	var store := Presets.new()
	store.root = preset_root
	check(store.save("color", "Ridge", payload), "t75 store: canonical seed")

	# --- P1 canonical file identity
	var directory := preset_root.path_join("color")
	var canonical := directory.path_join(Presets.filename("color", "Ridge"))
	check(FileAccess.file_exists(canonical), "t75 canonical: canonical file exists")
	var stray := directory.path_join("arbitrary-copy.json")
	check(copy_preset_file(canonical, stray), "t75 canonical: stray copy of a valid record")
	var listed := store.list("color")
	check(listed.size() == 1 and String(listed[0]["name"]) == "Ridge",
		"t75 canonical: a stray copy is not a second preset (%d entries)" % listed.size())
	check(store.ignored.size() == 1 and store.ignored[0].contains("arbitrary-copy.json"),
		"t75 canonical: the ignored file is diagnosed, not deleted")
	check(FileAccess.file_exists(stray), "t75 canonical: the stray user file is preserved")
	var wrong_domain := directory.path_join("sculpt-record.json")
	var sculpt_json := JSON.stringify(_preset_record(sculpt_payload, "Ridge"), "", true, true)
	check(write_text_file(wrong_domain, sculpt_json), "t75 canonical: wrong-domain record written")
	check(write_text_file(directory.path_join("corrupt.json"), "{not json"),
		"t75 canonical: corrupt json written")
	var null_domain := directory.path_join(Presets.filename("color", "Null Domain"))
	check(write_text_file(null_domain,
		JSON.stringify({"domain": null, "schema": 1, "width": 4, "height": 4, "samples": {}})),
		"t75 canonical: null-domain record written")
	check(write_text_file(directory.path_join("null-dims.json"),
		JSON.stringify({"domain": "color", "schema": 1, "width": null, "height": null, "samples": {}})),
		"t75 canonical: null-dimension record written")
	check(store.list("color").size() == 1, "t75 canonical: corrupt, null-field and cross-domain files never list")
	check(store.ignored.size() >= 3, "t75 canonical: malformed records are diagnosed, not deleted")
	var null_identity := store.record_identity("color", "Null Domain")
	check(String(null_identity.get("state", "")) == Presets.STATE_INVALID,
		"t75 canonical: a null-domain record reports present_invalid")
	check(store.list("sculpt").is_empty(), "t75 canonical: cross-domain file does not leak into sculpt")
	check(store.delete("color", "Ridge"), "t75 canonical: delete the canonical record")
	check(store.list("color").is_empty(), "t75 canonical: malformed leftovers do not become entries")
	check(FileAccess.file_exists(stray), "t75 canonical: delete touches only its own record")

	# --- P0 stale Delete confirmation
	check(store.save("color", "Ridge", payload), "t75 toctou: delete seed")
	var delete_identity := store.record_identity("color", "Ridge")
	check(not String(delete_identity["digest"]).is_empty()
			and String(delete_identity["path"]).ends_with(Presets.filename("color", "Ridge")),
		"t75 toctou: the delete identity is the canonical record digest")
	var newer := payload.duplicate(true)
	newer["default"] = 0.75
	check(store.save("color", "Ridge", newer), "t75 toctou: record replaced while the prompt is open")
	check(not store.delete("color", "Ridge", delete_identity),
		"t75 toctou: the stale confirmation is refused")
	check(store.error.contains("changed on disk"),
		"t75 toctou: refusal names the change: " + store.error)
	var surviving_delete := store.load_preset("color", "Ridge")
	check(not surviving_delete.is_empty()
			and is_equal_approx(float(surviving_delete.get("default", -1.0)), 0.75),
		"t75 toctou: the unseen replacement survives")
	check(store.delete("color", "Ridge", store.record_identity("color", "Ridge")),
		"t75 toctou: an unchanged record still deletes")

	# --- P0 stale Replace confirmation
	check(store.save("color", "Ridge", payload), "t75 toctou: replace seed")
	var replace_identity := store.record_identity("color", "Ridge")
	var concurrent := payload.duplicate(true)
	concurrent["default"] = 0.5
	check(store.save("color", "Ridge", concurrent), "t75 toctou: concurrent writer published")
	var attempted := payload.duplicate(true)
	attempted["default"] = 0.9
	check(not store.save("color", "Ridge", attempted, "", replace_identity),
		"t75 toctou: the stale replace is refused")
	var surviving_replace := store.load_preset("color", "Ridge")
	check(not surviving_replace.is_empty()
			and is_equal_approx(float(surviving_replace.get("default", -1.0)), 0.5),
		"t75 toctou: newer data is not overwritten")
	check(store.save("color", "Ridge", attempted, "", store.record_identity("color", "Ridge")),
		"t75 toctou: a fresh identity admits the replace")

	# --- Cross-domain identity
	check(store.save("sculpt", "Ridge", sculpt_payload), "t75 domain: same name in the sculpt library")
	var sculpt_identity := store.record_identity("sculpt", "Ridge")
	check(store.delete("color", "Ridge", store.record_identity("color", "Ridge")),
		"t75 domain: deleting the color record")
	check(store.exists("sculpt", "Ridge") and store.record_identity("sculpt", "Ridge") == sculpt_identity,
		"t75 domain: the identically named sculpt record is untouched")

	# --- P1 capacity-neutral rename at MAX_PRESETS
	var capacity_root := scratch.path_join("t75-capacity")
	var capacity := Presets.new()
	capacity.root = capacity_root
	check(seed_preset_library(capacity_root, payload, Presets.MAX_PRESETS),
		"t75 capacity: seeded %d canonical records" % Presets.MAX_PRESETS)
	check(capacity.list("color").size() == Presets.MAX_PRESETS, "t75 capacity: full library listed")
	var stage_path := capacity_root.path_join("color").path_join(
		Presets.filename("color", "Cap 1") + ".stage")
	check(write_text_file(stage_path, "stale staging bytes"), "t75 capacity: stale stage file left behind")
	check(capacity.list("color").size() == Presets.MAX_PRESETS,
		"t75 capacity: a stale stage file never becomes a preset")
	check(not capacity.save("color", "Overflow", payload),
		"t75 capacity: a 513th record is still refused")
	check(capacity.rename("color", "Cap 1", "Cap 1 Renamed"),
		"t75 capacity: rename admitted at full capacity (%s)" % capacity.error)
	check(capacity.list("color").size() == Presets.MAX_PRESETS,
		"t75 capacity: the rename keeps exactly %d records" % Presets.MAX_PRESETS)
	check(capacity.exists("color", "Cap 1 Renamed") and not capacity.exists("color", "Cap 1"),
		"t75 capacity: the record moved to the new name")
	check(FileAccess.file_exists(stage_path), "t75 capacity: the rename never consumed the stage file")
	var renamed := capacity.load_preset("color", "Cap 1 Renamed")
	check(not renamed.is_empty()
			and (renamed["samples"] as Dictionary) == (payload["samples"] as Dictionary),
		"t75 capacity: the rename preserved the mask samples")
	check(not capacity.rename("color", "Cap 2", "Cap 3"),
		"t75 capacity: a rename onto an existing name is refused")
	check(capacity.exists("color", "Cap 2") and capacity.exists("color", "Cap 3"),
		"t75 capacity: the refused rename destroyed nothing")

	# --- P1 concurrent writers
	var shared_root := scratch.path_join("t75-shared")
	var writer_a := Presets.new()
	writer_a.root = shared_root
	var writer_b := Presets.new()
	writer_b.root = shared_root
	var bytes_a := payload.duplicate(true)
	bytes_a["default"] = 0.1
	var bytes_b := payload.duplicate(true)
	bytes_b["default"] = 0.9
	check(writer_a.save("color", "Race", bytes_a), "t75 race: writer A published")
	var stale_race := writer_a.record_identity("color", "Race")
	check(writer_b.save("color", "Race", bytes_b), "t75 race: writer B published the same name")
	var survivor := writer_a.load_preset("color", "Race")
	check(not survivor.is_empty() and is_equal_approx(float(survivor["default"]), 0.9),
		"t75 race: the last complete publication wins atomically")
	check(writer_a.list("color").size() == 1, "t75 race: exactly one canonical record remains")
	check(stage_files(shared_root.path_join("color")).is_empty(),
		"t75 race: per-writer staging leaves no residue")
	check(not writer_a.delete("color", "Race", stale_race),
		"t75 race: a stale identity cannot delete a record another writer changed")
	check(writer_a.exists("color", "Race"), "t75 race: the writer's data survived the stale delete")


## T-75 P0: the real Layers panel cannot delete a record that was replaced
## while its confirmation was visible.
func test_t75_preset_stale_confirmation_gui(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t75-stale-gui")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t75 gui: masked color layer")
	var preset_root := scratch.path_join("t75-gui-presets")
	var store := Presets.new()
	store.root = preset_root
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.set_mask_preset_root(preset_root)
	var messages: Array[String] = []
	panel.mask_actions_applied.connect(func(_domain: String, msg: String): messages.append(msg))

	panel._on_mask_action("color", 7)
	panel.preset_name_edit.text = "Ridge"
	panel._on_preset_confirm()
	await process_frame
	check(store.exists("color", "Ridge"), "t75 gui: preset saved through the production UI")

	panel.refresh()
	panel._on_mask_action("color", 10)
	var index := preset_pick_index(panel, "Ridge")
	check(index >= 0, "t75 gui: Delete lists the saved preset")
	panel.preset_pick.select(maxi(index, 0))
	panel._on_preset_confirm()
	await process_frame
	check(panel.preset_prompt_label.text.contains("Delete preset 'Ridge'"),
		"t75 gui: Delete confirmation is open")
	var replacement := doc.copy_mask("color", 0)
	replacement["default"] = 1.0
	check(store.save("color", "Ridge", replacement),
		"t75 gui: another writer replaced the record while the prompt was open")
	panel._on_preset_confirm()
	await process_frame
	check(store.exists("color", "Ridge"),
		"t75 gui: the unseen replacement survives the stale confirmation")
	var surviving_gui := store.load_preset("color", "Ridge")
	check(not surviving_gui.is_empty()
			and is_equal_approx(float(surviving_gui.get("default", -1.0)), 1.0),
		"t75 gui: the replacement bytes are untouched")
	check(panel.color_status.text.contains("changed on disk"),
		"t75 gui: the refusal is reported: " + panel.color_status.text)
	check(messages.size() == 1,
		"t75 gui: a refused Delete is never reported as completed (%d messages)" % messages.size())

	panel.refresh()
	panel._on_mask_action("color", 10)
	index = preset_pick_index(panel, "Ridge")
	panel.preset_pick.select(maxi(index, 0))
	panel._on_preset_confirm()
	await process_frame
	panel._on_preset_confirm()
	await process_frame
	check(not store.exists("color", "Ridge"),
		"t75 gui: a renewed confirmation deletes the current record")
	check(messages.size() == 2 and messages[1].contains("deleted"),
		"t75 gui: Save and the renewed Delete each report once (%d)" % messages.size())
	panel.queue_free()


## T-75 P1: Rename/Delete are global library mutations. They survive a layer
## reorder, they are cancelled by a document rebind, and they never report a
## completion on a document the panel moved away from.
func test_t75_preset_async_library_scope(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t75-async-scope")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t75 async: first color layer")
	check(doc.add_color_layer() == 1 and doc.add_color_mask(1, 0.5),
		"t75 async: second color layer")
	var preset_root := scratch.path_join("t75-async-presets")
	var store := Presets.new()
	store.root = preset_root
	check(store.save("color", "Ridge", doc.copy_mask("color", 0)), "t75 async: seeded preset")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.set_mask_preset_root(preset_root)
	var messages: Array[String] = []
	panel.mask_actions_applied.connect(func(_domain: String, msg: String): messages.append(msg))

	panel.refresh()
	panel._on_mask_action("color", 9)
	check(panel.preset_pick.item_count == 1, "t75 async: Rename lists the preset")
	panel._on_preset_confirm()
	await process_frame
	check(doc.move_color_layer(0, 1), "t75 async: layers reordered inside the rename prompt")
	panel.preset_name_edit.text = "Ridge Renamed"
	var history := doc.undo_stack.size()
	panel._on_preset_confirm()
	await process_frame
	check(store.exists("color", "Ridge Renamed") and not store.exists("color", "Ridge"),
		"t75 async: the global rename ignores the layer identity")
	check(doc.undo_stack.size() == history, "t75 async: a library rename records no document Undo")
	check(messages.size() == 1 and messages[0].contains("renamed"),
		"t75 async: the rename reports once on its own document")

	# A document rebind cancels the visible prompt: no global mutation sneaks in.
	var other := fresh_document(fixture, "t75-async-other")
	check(other.add_color_layer() == 0 and other.add_color_mask(0, 0.1), "t75 async: second document")
	panel.refresh()
	panel._on_mask_action("color", 10)
	panel.preset_pick.select(0)
	panel._on_preset_confirm()
	await process_frame
	check(panel.preset_row.visible and panel.preset_prompt_label.text.contains("Delete preset"),
		"t75 async: Delete confirmation open")
	var before := preset_file_hashes(preset_root.path_join("color"))
	panel.bind_document(other)
	check(not panel.preset_row.visible, "t75 async: rebind closes the stale confirmation")
	panel._on_preset_confirm()
	await process_frame
	check(preset_file_hashes(preset_root.path_join("color")) == before,
		"t75 async: a cancelled confirmation mutates no file")
	check(messages.size() == 1, "t75 async: a cancelled Delete reports nothing")
	panel.queue_free()


## T-76 P0: Rename is a two-phase transaction inside the library critical
## section. A foreign writer that replaces the source between destination
## publication and source removal must win: the newer source survives, and the
## result is reported as partial instead of success.
func test_t76_preset_atomic_mutations(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t76-atomic")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t76 atomic: masked color layer")
	var payload := doc.copy_mask("color", 0)
	var preset_root := scratch.path_join("t76-atomic-presets")
	var store := Presets.new()
	store.root = preset_root
	check(store.save("color", "Ridge", payload), "t76 atomic: canonical seed")
	var identity := store.record_identity("color", "Ridge")
	check(String(identity["state"]) == Presets.STATE_VALID and bool(identity["exists"]),
		"t76 atomic: a valid record reports present_valid")
	check(not DirAccess.dir_exists_absolute(preset_root.path_join(Presets.LOCK_DIR_NAME)),
		"t76 atomic: the library lock is released after a normal save")

	# --- T-185: the stale-lock probe reads the owner record by its FILE length
	# and never trusts untyped pid/created_unix fields.
	var t185_lock_dir := preset_root.path_join(Presets.LOCK_DIR_NAME)
	DirAccess.make_dir_recursive_absolute(t185_lock_dir)
	var t185_owner_path := t185_lock_dir.path_join(Presets.LOCK_OWNER_FILE)
	var t185_huge_owner := FileAccess.open(t185_owner_path, FileAccess.WRITE)
	t185_huge_owner.seek(300 * 1024 * 1024)
	t185_huge_owner.store_8(0)
	t185_huge_owner.close()
	var t185_peak_before := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	check(not store._break_stale_lock(t185_lock_dir), "t185: an oversized lock owner never breaks the lock")
	var t185_peak_after := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	var t185_grew := (t185_peak_after - t185_peak_before) / 1048576.0
	check(t185_grew < 128.0, "t185: the oversized lock owner is refused without being read (peak grew %.1f MiB)" % t185_grew)
	check(DirAccess.dir_exists_absolute(t185_lock_dir), "t185: the oversized owner leaves the lock in place")
	write_text_file(t185_owner_path, "{\"pid\": null, \"created_unix\": null}")
	check(not store._break_stale_lock(t185_lock_dir), "t185: a null pid never breaks the lock")
	write_text_file(t185_owner_path, JSON.stringify({"pid": 99999999, "created_unix": null}))
	check(store._break_stale_lock(t185_lock_dir), "t185: a dead owner with a null created time still breaks the lock")
	check(not DirAccess.dir_exists_absolute(t185_lock_dir), "t185: breaking the lock removes the lock directory")

	# A writer outside this library protocol replaces the source exactly between
	# destination publication and source removal.
	var newer := payload.duplicate(true)
	newer["default"] = 0.85
	store.rename_publish_probe = func(_domain: String, old_name: String, _new_name: String) -> void:
		var records := preload("res://core/mask_presets.gd")
		write_text_file(records.preset_path(preset_root, "color", old_name),
			JSON.stringify(_preset_record(newer, old_name), "", true, true))
	check(not store.rename("color", "Ridge", "Ridge Renamed", identity),
		"t76 atomic: a rename whose source changed is never reported as success")
	store.rename_publish_probe = Callable()
	check(String(store.last_rename_partial.get("reason", "")) == "source_changed",
		"t76 atomic: the partial state is recorded (%s)" % str(store.last_rename_partial))
	check(store.error.contains("partially completed") and store.error.contains("Ridge Renamed"),
		"t76 atomic: the refusal names the partial rename: " + store.error)
	var surviving_source := store.load_preset("color", "Ridge")
	check(not surviving_source.is_empty()
			and is_equal_approx(float(surviving_source.get("default", -1.0)), 0.85),
		"t76 atomic: the newer source data survives the rename")
	var published_copy := store.load_preset("color", "Ridge Renamed")
	check(not published_copy.is_empty()
			and is_equal_approx(float(published_copy.get("default", -1.0)), 0.25),
		"t76 atomic: the destination holds the pre-change copy (recoverable)")
	check(store.list("color").size() == 2, "t76 atomic: both records stay inspectable")
	check(store.delete("color", "Ridge Renamed", store.record_identity("color", "Ridge Renamed")),
		"t76 atomic: the partial destination is reconciled explicitly")
	check(store.exists("color", "Ridge"), "t76 atomic: reconciliation never deletes the newer source")

	# --- P0 same-target publication: one snapshot admits exactly one writer.
	var writer_a := Presets.new()
	writer_a.root = preset_root
	var writer_b := Presets.new()
	writer_b.root = preset_root
	check(writer_a.save("color", "Harmony", payload), "t76 cas: writer A seed")
	var shared := writer_a.record_identity("color", "Harmony")
	var bytes_a := payload.duplicate(true)
	bytes_a["default"] = 0.1
	var bytes_b := payload.duplicate(true)
	bytes_b["default"] = 0.9
	check(writer_a.save("color", "Harmony", bytes_a, "", shared), "t76 cas: writer A published")
	check(not writer_b.save("color", "Harmony", bytes_b, "", shared),
		"t76 cas: writer B's stale publication is refused (%s)" % writer_b.error)
	check(writer_b.error.contains("changed on disk"), "t76 cas: the conflict is explicit")
	var winner := writer_b.load_preset("color", "Harmony")
	check(not winner.is_empty() and is_equal_approx(float(winner.get("default", -1.0)), 0.1),
		"t76 cas: the published winner is not overwritten")
	check(stage_files(preset_root.path_join("color")).is_empty(),
		"t76 cas: a refused publication removes its stage file")
	check(not DirAccess.dir_exists_absolute(preset_root.path_join(Presets.LOCK_DIR_NAME)),
		"t76 cas: the lock is released after a refused publication")

	# --- P1 lock ownership: a held lock fails closed, a crashed owner is
	# recovered, and neither path can leave the library permanently blocked.
	var lock_root := scratch.path_join("t76-lock")
	var locked := Presets.new()
	locked.root = lock_root
	check(locked.save("color", "Lock Seed", payload), "t76 lock: seed on a free library")
	var lock_dir := lock_root.path_join(Presets.LOCK_DIR_NAME)
	check(DirAccess.make_dir_recursive_absolute(lock_dir) == OK, "t76 lock: foreign lock directory created")
	var held_owner := JSON.stringify({
		"pid": 999999,
		"created_unix": int(Time.get_unix_time_from_system()),
	})
	check(write_text_file(lock_dir.path_join(Presets.LOCK_OWNER_FILE), held_owner),
		"t76 lock: live owner record written")
	var lock_start := Time.get_ticks_msec()
	check(not locked.save("color", "Lock Seed", payload, "", locked.record_identity("color", "Lock Seed")),
		"t76 lock: a held lock refuses the publication instead of racing it")
	check(locked.error.contains("Another editor"),
		"t76 lock: the refusal names the other writer: " + locked.error)
	check(Time.get_ticks_msec() - lock_start >= Presets.LOCK_TIMEOUT_MSEC,
		"t76 lock: the wait is bounded before it fails closed")
	check(DirAccess.dir_exists_absolute(lock_dir), "t76 lock: a refused writer never steals the lock")
	var dead_owner := JSON.stringify({
		"pid": 999999,
		"created_unix": int(Time.get_unix_time_from_system()) - 120,
	})
	check(write_text_file(lock_dir.path_join(Presets.LOCK_OWNER_FILE), dead_owner),
		"t76 lock: crashed owner record written")
	var recovery_start := Time.get_ticks_msec()
	check(locked.save("color", "Lock Seed", payload, "", locked.record_identity("color", "Lock Seed")),
		"t76 lock: a lock owned by a dead process is recovered (%s)" % locked.error)
	check(Time.get_ticks_msec() - recovery_start < Presets.LOCK_TIMEOUT_MSEC,
		"t76 lock: recovery happens before the timeout")
	check(not DirAccess.dir_exists_absolute(lock_dir),
		"t76 lock: the recovered lock is released, not leaked")


## T-76 P1: absence, corruption and I/O failure are distinct identities, an
## unreadable record is never overwritten by an unguarded Save, and capacity
## admission cannot be exceeded by writers that create different names.
func test_t76_preset_identity_and_capacity(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t76-identity")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t76 identity: masked color layer")
	var payload := doc.copy_mask("color", 0)
	var preset_root := scratch.path_join("t76-identity-presets")
	var store := Presets.new()
	store.root = preset_root
	DirAccess.make_dir_recursive_absolute(preset_root.path_join("color"))

	check(String(store.record_identity("color", "Never").get("state", "")) == Presets.STATE_ABSENT,
		"t76 identity: an unused name is absent")
	var empty_path := Presets.preset_path(preset_root, "color", "Empty")
	check(write_text_file(empty_path, ""), "t76 identity: zero-byte canonical file written")
	var empty_identity := store.record_identity("color", "Empty")
	check(String(empty_identity["state"]) == Presets.STATE_INVALID and not bool(empty_identity["exists"]),
		"t76 identity: a zero-byte record is present_invalid, not absent")
	check(not store.save("color", "Empty", payload),
		"t76 identity: an unguarded Save never overwrites a corrupt record")
	check(store.error.contains("cannot be read"),
		"t76 identity: the refusal explains the preservation: " + store.error)
	check(FileAccess.file_exists(empty_path), "t76 identity: the corrupt record is preserved")
	check(not store.delete("color", "Empty"), "t76 identity: Delete never removes a corrupt file")
	check(FileAccess.file_exists(empty_path), "t76 identity: a refused Delete preserves the file")
	check(store.save("color", "Empty", payload, "", empty_identity),
		"t76 identity: an explicit Replace is the safe recovery path (%s)" % store.error)
	check(String(store.record_identity("color", "Empty")["state"]) == Presets.STATE_VALID,
		"t76 identity: the recovered record is present_valid")

	var broken_path := Presets.preset_path(preset_root, "color", "Broken")
	check(write_text_file(broken_path, "{not json"), "t76 identity: invalid JSON record written")
	check(String(store.record_identity("color", "Broken")["state"]) == Presets.STATE_INVALID,
		"t76 identity: invalid JSON is present_invalid")
	check(not store.save("color", "Broken", payload), "t76 identity: invalid JSON blocks an unguarded Save")
	check(FileAccess.get_file_as_bytes(broken_path).get_string_from_utf8() == "{not json",
		"t76 identity: the invalid record's bytes are untouched")
	check(not store.rename("color", "Broken", "Broken Renamed"),
		"t76 identity: a corrupt source cannot be renamed")
	check(not store.rename("color", "Empty", "Broken"),
		"t76 identity: a rename never overwrites a corrupt destination")
	check(store.exists("color", "Empty") and FileAccess.file_exists(broken_path),
		"t76 identity: the refused rename preserved both sides")

	# A directory squatting on the canonical name is an unreadable record, never
	# an empty slot a write may claim.
	var squat_path := Presets.preset_path(preset_root, "color", "Squat")
	check(DirAccess.make_dir_recursive_absolute(squat_path) == OK, "t76 identity: squatter directory created")
	var squat_identity := store.record_identity("color", "Squat")
	check(String(squat_identity["state"]) == Presets.STATE_UNREADABLE and not bool(squat_identity["exists"]),
		"t76 identity: a directory on the canonical name is present_unreadable")
	check(not store.save("color", "Squat", payload), "t76 identity: an unreadable record blocks Save")
	check(DirAccess.dir_exists_absolute(squat_path), "t76 identity: the squatter is preserved")

	# --- P1 capacity: the admission and the publication share one boundary.
	var capacity_root := scratch.path_join("t76-capacity")
	var capacity := Presets.new()
	capacity.root = capacity_root
	check(seed_preset_library(capacity_root, payload, Presets.MAX_PRESETS - 1),
		"t76 capacity: seeded %d canonical records" % (Presets.MAX_PRESETS - 1))
	var creator_a := Presets.new()
	creator_a.root = capacity_root
	var creator_b := Presets.new()
	creator_b.root = capacity_root
	check(creator_a.save("color", "New A", payload), "t76 capacity: the 512th record is admitted")
	check(not creator_b.save("color", "New B", payload),
		"t76 capacity: a parallel create cannot exceed the limit (%s)" % creator_b.error)
	check(creator_b.error.contains("limit"), "t76 capacity: the refusal names the limit")
	check(creator_a.list("color").size() == Presets.MAX_PRESETS,
		"t76 capacity: exactly %d canonical records remain" % Presets.MAX_PRESETS)
	check(creator_a.exists("color", "New A") and not creator_a.exists("color", "New B"),
		"t76 capacity: no silent deletion and no phantom success")
	check(creator_a.save("color", "Cap 1", payload), "t76 capacity: Replace is admitted at capacity")
	check(creator_a.rename("color", "Cap 2", "Cap 2 Renamed"),
		"t76 capacity: Rename stays capacity-neutral (%s)" % creator_a.error)
	check(not creator_a.rename("color", "Cap 3", "New A"),
		"t76 capacity: Rename onto an occupied slot is refused")
	check(creator_a.list("color").size() == Presets.MAX_PRESETS, "t76 capacity: the full library is intact")
	check(creator_b.delete("color", "Cap 4"), "t76 capacity: Delete frees a slot")
	check(creator_b.save("color", "New B", payload), "t76 capacity: the freed slot admits a create")
	check(creator_a.list("color").size() == Presets.MAX_PRESETS, "t76 capacity: the library stays full")


## T-76 P1: two editor instances share one preset root. A bounded signature
## probe makes an external create/delete visible without re-enumerating JSON on
## every refresh, and a stale Apply is refused instead of reusing old bytes.
func test_t76_preset_multi_instance_refresh(fixture: String) -> void:
	const Presets := preload("res://core/mask_presets.gd")
	var doc := fresh_document(fixture, "t76-refresh")
	check(doc.add_color_layer() == 0 and doc.add_color_mask(0, 0.25),
		"t76 refresh: masked color layer")
	var preset_root := scratch.path_join("t76-refresh-presets")
	var first := Presets.new()
	first.root = preset_root
	check(first.save("color", "Local", doc.copy_mask("color", 0)), "t76 refresh: local seed")
	var panel := LayersPanel.new()
	root.add_child(panel)
	panel.bind_document(doc)
	panel.set_mask_preset_root(preset_root)
	panel._preset_probe_interval_msec = 0
	panel._refresh_mask_presets("color")
	var listed := Presets.list_calls
	panel._refresh_mask_presets("color")
	check(Presets.list_calls == listed, "t76 refresh: an unchanged library is not re-enumerated")
	check(panel._mask_preset_names["color"].size() == 1,
		"t76 refresh: the local preset is visible (%d)" % panel._mask_preset_names["color"].size())

	# Second editor instance: same root, different process-equivalent store.
	var second := Presets.new()
	second.root = preset_root
	var external := doc.copy_mask("color", 0)
	external["default"] = 0.75
	check(second.save("color", "External", external), "t76 refresh: the other instance created a preset")
	panel._refresh_mask_presets("color")
	check(Presets.list_calls == listed + 1,
		"t76 refresh: an external create invalidates the metadata cache once (%d)" % Presets.list_calls)
	check(panel._mask_preset_names["color"].size() == 2,
		"t76 refresh: the external preset becomes visible")
	panel.refresh()
	panel._on_mask_action("color", 8)
	check(panel.preset_pick.item_count == 2,
		"t76 refresh: the production Apply picker knows the external record (%d)" % panel.preset_pick.item_count)
	check(preset_pick_index(panel, "External") >= 0, "t76 refresh: the external name is selectable")
	panel._on_preset_cancel()
	await process_frame

	# The picker entry is a name, not bytes: if the record disappears while the
	# Apply prompt is open, the action must fail closed with an explicit status.
	panel.refresh()
	panel._on_mask_action("color", 8)
	var external_index := preset_pick_index(panel, "External")
	check(external_index >= 0, "t76 refresh: Apply lists the external preset")
	panel.preset_pick.select(maxi(external_index, 0))
	var history := doc.undo_stack.size()
	check(second.delete("color", "External"), "t76 refresh: the other instance deleted the preset")
	panel._on_preset_confirm()
	await process_frame
	check(doc.undo_stack.size() == history, "t76 refresh: a vanished preset records no Undo")
	check(panel.color_status.text.contains("not found"),
		"t76 refresh: a stale Apply reports the loss: " + panel.color_status.text)
	panel._refresh_mask_presets("color")
	check(panel._mask_preset_names["color"].size() == 1,
		"t76 refresh: an external delete leaves the catalog (%d)" % panel._mask_preset_names["color"].size())
	panel.queue_free()


func _preset_record(payload: Dictionary, name: String) -> Dictionary:
	var record := payload.duplicate(true)
	record["name"] = name
	record["description"] = ""
	return record


func copy_preset_file(source: String, target: String) -> bool:
	return write_text_file(target, FileAccess.get_file_as_bytes(source).get_string_from_utf8())


func write_text_file(path: String, text: String) -> bool:
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle == null:
		return false
	handle.store_string(text)
	handle.close()
	return true


func seed_preset_library(root_path: String, payload: Dictionary, count: int) -> bool:
	const Presets := preload("res://core/mask_presets.gd")
	var directory := root_path.path_join("color")
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return false
	for i in count:
		var record := _preset_record(payload, "Cap %d" % (i + 1))
		if not write_text_file(directory.path_join(Presets.filename("color", String(record["name"]))),
				JSON.stringify(record, "", true, true)):
			return false
	return true


func stage_files(directory: String) -> Array[String]:
	var result: Array[String] = []
	for file in DirAccess.get_files_at(directory):
		if file.contains(".stage"):
			result.append(file)
	return result


