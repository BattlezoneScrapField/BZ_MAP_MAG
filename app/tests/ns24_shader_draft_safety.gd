extends SceneTree
## NS24 Wave C deterministic RED/GREEN suite: Shader Graph draft user-data safety.
##
## Covers:
##  - C1 dirty-state integration across quit, open another map, new map, reload,
##    save/save-as, external/reload guard and clean-saved-map isolation.
##  - C2 per-layer / uncommitted-new draft preservation across layer and panel
##    switches, workspace changes and returning to the same layer.
##  - C3 shader-only and combined Node+Shader autosave/recovery, complete
##    fingerprints and historical node-only compatibility.
##  - C4 stale-base commits (external edit, global Undo, removed target,
##    reopened generation, source drift) plus explicit keep/save-as-new/discard.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")
const ShaderGraphStudio := preload("res://nodes/shader_graph_studio.gd")
const AutoSaveStore := preload("res://core/autosave_store.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")
const WorkspaceState := preload("res://ui/workspace_state.gd")

var failures := 0
var scratch := ""


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func _copy_package(source: String, target: String) -> String:
	DirAccess.make_dir_recursive_absolute(target)
	var stem := source.get_file().get_basename().to_lower()
	for name in DirAccess.get_files_at(source.get_base_dir()):
		var lower := name.to_lower()
		if lower.get_basename() != stem and lower != stem + "_load.dds":
			continue
		var out := FileAccess.open(target.path_join(name), FileAccess.WRITE)
		if out != null:
			out.store_buffer(FileAccess.get_file_as_bytes(source.get_base_dir().path_join(name)))
			out.close()
	return target.path_join(source.get_file())


func _new_editor(name: String):
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join(name + ".cfg")
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(3)
	return editor


func _wait_autosave(editor, timeout_ms: int = 15000) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < timeout_ms:
		await process_frame
		if editor._autosave_thread == null and editor._autosave_job.is_empty():
			return true
		editor._poll_autosave_job()
	return editor._autosave_thread == null and editor._autosave_job.is_empty()


func _default_graph(named: String) -> Dictionary:
	var g := ShaderGraph.make_default_graph()
	g["name"] = named
	return g


func _changed_graph(named: String) -> Dictionary:
	return {
		"schema": 1, "name": named,
		"nodes": [
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 0), {"value": 2.0}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(220, 0), {"scale_m": 4.0}),
		],
		"edges": [{"from": "k", "from_port": 0, "to": "oh", "to_port": 0}],
	}


## Structurally valid Shader Graph draft with no Output node: legitimate work
## in progress, but not evaluator-ready (validate_graph refuses it).
func _graph_without_output(named: String) -> Dictionary:
	return {
		"schema": 1, "name": named,
		"nodes": [ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 0), {"value": 1.0})],
		"edges": [],
	}


func _graph_node_ids(graph: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for n_v in graph.get("nodes", []):
		if n_v is Dictionary:
			ids.append(String((n_v as Dictionary).get("id", "")))
	return ids


func _run_c1(editor, fixture_copy: String) -> void:
	printerr("NS24_C: section C1 start")
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("Layer A", _default_graph("Layer A"))
	var uid_b := doc.add_shader_layer("Layer B", _default_graph("Layer B"))
	check(uid_a > 0 and uid_b > 0, "C1 setup: two shader layers added")
	var clean_path := scratch.path_join("c1-clean-saved.bzmag")
	editor.save_project(clean_path)
	await _settle(2)
	check(FileAccess.file_exists(clean_path) and not editor.has_unsaved_changes(),
		"C1 setup: clean saved map has no unsaved changes")
	editor.open_shader_studio(uid_a)
	await _settle(2)
	var studio = editor.shader_studio
	check(not studio.has_uncommitted_draft(), "C1: fresh Shader Graph draft is clean")
	var added: String = studio.add_node_by_type("FbmNoise")
	check(not added.is_empty() and studio.has_uncommitted_draft(), "C1: node edit makes Shader Graph draft dirty")
	check(editor.has_unsaved_changes(), "C1: clean saved map + Shader-only draft => has_unsaved_changes true")
	editor.sync_actions()
	check(editor.title.text.contains("*"),
		"C1: dirty marker reaches the title for a Shader-only draft (title='%s')" % editor.title.text)

	editor.request_quit()
	await process_frame
	check(editor.close_confirm_dialog.visible and editor.close_confirm_dialog.dialog_text.contains("Shader Graph draft"),
		"C1: quit confirmation names the Shader Graph draft")
	editor.close_confirm_dialog.canceled.emit()
	editor.close_confirm_dialog.hide()
	await process_frame
	check(editor.has_unsaved_changes() and studio.has_uncommitted_draft(), "C1: cancelling quit preserves draft")

	var other_copy := _copy_package(fixture_copy, scratch.path_join("c1-other-copy"))
	editor.request_open(other_copy)
	await process_frame
	check(editor.confirmation.visible and editor.confirmation.dialog_text.contains("Shader Graph draft"),
		"C1: Open another map confirms the Shader Graph draft loss")
	check(editor.document == doc and studio.has_uncommitted_draft(), "C1: open prompt leaves the document and draft untouched")
	editor.confirmation.canceled.emit()
	editor.confirmation.hide()
	await process_frame

	editor.open_new_map_wizard()
	await process_frame
	check(editor.new_map_wizard.visible and editor.document == doc and studio.has_uncommitted_draft(),
		"C1: New Map wizard opens non-destructively while the Shader Graph draft is preserved")
	editor._on_wizard_map_created(other_copy, "bzcc-2.0.185", "stock", "blank")
	await process_frame
	check(editor.status.text.contains("New map was not opened") and editor.document == doc and studio.has_uncommitted_draft(),
		"C1: New Map completion refuses to replace the dirty document")

	editor.reload_from_disk()
	await _settle(2)
	check(editor.status.text.to_lower().contains("refused") and editor.document == doc and studio.has_uncommitted_draft(),
		"C1: Reload From Disk refuses to silently discard Shader Graph draft")

	editor.request_discard_reload()
	await process_frame
	check(editor.confirmation.visible and editor.document == doc and studio.has_uncommitted_draft(),
		"C1: Discard and Reload asks before discarding the Shader Graph draft")
	editor.confirmation.canceled.emit()
	editor.confirmation.hide()
	await process_frame

	editor.request_save()
	await process_frame
	check(editor.draft_save_dialog.visible and editor.draft_save_dialog.dialog_text.contains("Shader Graph"),
		"C1: Save detects the uncommitted Shader Graph draft before opening the save dialog")
	editor.draft_save_dialog.canceled.emit()
	editor.draft_save_dialog.hide()
	await process_frame
	check(not editor._quit_after_save and editor.has_unsaved_changes() and studio.has_uncommitted_draft(),
		"C1: cancelling the Shader draft save decision preserves the draft")

	var save_as_path := scratch.path_join("c1-save-as.bzmag")
	editor.save_project(save_as_path)
	await _settle(2)
	check(FileAccess.file_exists(save_as_path), "C1: Save As writes the committed document")
	check(studio.has_uncommitted_draft() and editor.has_unsaved_changes(),
		"C1: Save As leaves the Shader Graph draft uncommitted and dirty")
	check(editor.status.text.contains("uncommitted Shader Graph draft not included"),
		"C1: save status reports the uncommitted Shader Graph draft")
	studio.discard_draft()
	check(not studio.has_uncommitted_draft(), "C1 cleanup: discard clears the draft")


func _run_c2(editor) -> void:
	printerr("NS24_C: section C2 start")
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("C2 A", _default_graph("C2 A"))
	var uid_b := doc.add_shader_layer("C2 B", _default_graph("C2 B"))
	check(uid_a > 0 and uid_b > 0, "C2 setup: layers A/B added")
	editor.open_shader_studio(uid_a)
	await _settle(2)
	var studio = editor.shader_studio
	var added: String = studio.add_node_by_type("FbmNoise")
	var draft_rev_a: int = studio.draft_revision
	var nodes_a_before: Array[String] = _graph_node_ids(studio.graph)
	check(not added.is_empty() and studio.has_active_uncommitted_draft(), "C2: layer A draft modified")

	editor.open_shader_studio(uid_b)
	await _settle(2)
	check(studio.active_shader_layer_uid == uid_b, "C2: switching to layer B selects B")
	check(not studio.has_active_uncommitted_draft(), "C2: layer B itself is clean")
	check(studio.has_uncommitted_draft() and editor.has_unsaved_changes(),
		"C2: stored layer A draft still keeps document dirty while B is active")
	check(_graph_node_ids(studio.graph) == _graph_node_ids(_default_graph("C2 B")),
		"C2: layer B loads its committed graph, not A's draft")

	editor.open_shader_studio(uid_a)
	await _settle(2)
	check(studio.active_shader_layer_uid == uid_a and studio.has_active_uncommitted_draft(),
		"C2: returning to layer A restores its dirty draft")
	check(_graph_node_ids(studio.graph) == nodes_a_before and studio.draft_revision >= draft_rev_a,
		"C2: restored layer A keeps its graph and revision identity")
	check(not studio.draft_undo_btn.disabled, "C2: restored draft keeps Undo history")

	# Reopening panel / workspace switch with begin(-1) must not reset the draft.
	editor.open_shader_studio(-1)
	await _settle(2)
	check(studio.active_shader_layer_uid == uid_a and _graph_node_ids(studio.graph) == nodes_a_before,
		"C2: reopening Shader panel keeps the active layer draft")
	editor.set_center_mode(WorkspaceState.CenterMode.NODES)
	await _settle(1)
	editor.set_center_mode(WorkspaceState.CenterMode.SHADER_GRAPH)
	await _settle(1)
	editor.open_shader_studio(-1)
	await _settle(2)
	check(_graph_node_ids(studio.graph) == nodes_a_before and studio.has_active_uncommitted_draft(),
		"C2: workspace round trip preserves the draft")

	# Creating an uncommitted new graph gets its own preserved identity.
	check(studio.new_graph_btn.tooltip_text.to_lower().contains("one uncommitted new shader graph draft per document"),
		"C3: UI states the one-unsaved-new-graph-per-document policy explicitly")
	studio.begin_new_graph(doc, Vector2i(64, 64))
	check(studio.active_shader_layer_uid == -1 and studio.has_active_uncommitted_draft(),
		"C2: new uncommitted graph has its own active draft identity")
	check(studio.status_label.text.contains("single uncommitted new Shader Graph draft") \
		and studio.status_label.text.contains("one unsaved-new graph per document"),
		"C3: starting a new draft reports the explicit single-slot policy")
	var new_node: String = studio.add_node_by_type("Voronoi")
	var new_nodes: Array[String] = _graph_node_ids(studio.graph)
	var new_rev: int = studio.draft_revision
	editor.open_shader_studio(uid_b)
	await _settle(2)
	check(not studio.has_active_uncommitted_draft() and studio.has_uncommitted_draft(),
		"C2: switching away preserves the new-graph draft in its slot")
	studio.begin_new_graph(doc, Vector2i(64, 64))
	check(not new_node.is_empty() and _graph_node_ids(studio.graph) == new_nodes and studio.draft_revision == new_rev,
		"C2: returning to new uncommitted graph restores exact draft and revision")
	check(studio.status_label.text.contains("Restored the document's single uncommitted new Shader Graph draft"),
		"C3: reopening the new-draft action restores the same single slot, never a claim of multiple identities")
	check(studio.resolve_draft_conflict("discard_draft"), "C2: explicit discard abandons the new graph draft")
	check(studio.has_uncommitted_draft(), "C2: layer A's stored draft still keeps the document dirty")
	studio.begin(doc, Vector2i(64, 64), uid_a)
	check(studio.has_active_uncommitted_draft(), "C2: returning to layer A still finds its draft")
	check(studio.discard_draft(), "C2: explicit discard clears layer A draft")
	check(not studio.has_uncommitted_draft(), "C2 cleanup: active layer draft discarded")


func _run_c4_external(editor) -> void:
	printerr("NS24_C: section C4 external start")
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("C4 External", _default_graph("C4 External"))
	editor.open_shader_studio(uid_a)
	await _settle(2)
	var studio = editor.shader_studio
	var added: String = studio.add_node_by_type("FbmNoise")
	var draft_nodes: Array[String] = _graph_node_ids(studio.graph)
	check(not added.is_empty(), "C4 external: draft starting graph edited")
	var newer := _changed_graph("External Newer")
	check(doc.update_shader_layer_graph(uid_a, newer), "C4 external: target graph updated externally")
	check(doc.shader_revision > 0, "C4 external: external update changed document revision")
	check(not studio.commit_shader_layer(), "C4 external: plain commit refuses stale base")
	check(studio.last_commit_conflict and studio.draft_conflict and studio.status_label.text.contains("CONFLICT"),
		"C4 external: conflict outcome is explicit")
	check(_graph_node_ids(studio.graph) == draft_nodes, "C4 external: draft graph preserved")
	var committed := doc.shader_layer_by_uid(uid_a)
	check(ShaderGraph.graph_digest((committed as Dictionary).get("graph", {})) == ShaderGraph.graph_digest(newer),
		"C4 external: newer committed graph is not overwritten")
	# Explicit Keep Draft overwrites only after the user chooses it.
	check(studio.resolve_draft_conflict("keep_draft"), "C4 external: Keep Draft explicitly overwrites")
	var after_keep: Dictionary = (doc.shader_layer_by_uid(uid_a) as Dictionary).get("graph", {})
	check(ShaderGraph.graph_digest(after_keep) == ShaderGraph.graph_digest(studio.graph),
		"C4 external: Keep Draft writes the preserved draft")
	check(not studio.draft_conflict and not studio.has_uncommitted_draft(), "C4 external: conflict clears after commit")


func _run_c4_save_new(editor) -> void:
	printerr("NS24_C: section C4 save-new start")
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("C4 SaveNew", _default_graph("C4 SaveNew"))
	editor.open_shader_studio(uid_a)
	await _settle(2)
	var studio = editor.shader_studio
	studio.add_node_by_type("FbmNoise")
	var draft_nodes: Array[String] = _graph_node_ids(studio.graph)
	var newer := _changed_graph("External SaveNew")
	doc.update_shader_layer_graph(uid_a, newer)
	var count_before := doc.shader_layers.size()
	check(not studio.commit_shader_layer(), "C4 save-new: stale base refuses plain commit")
	check(studio.resolve_draft_conflict("save_as_new"), "C4 save-new: explicit Save as New succeeds")
	check(doc.shader_layers.size() == count_before + 1, "C4 save-new: adds exactly one new shader layer")
	var new_uid: int = studio.active_shader_layer_uid
	check(new_uid != uid_a and new_uid > 0, "C4 save-new: fresh target UID")
	check(_graph_node_ids((doc.shader_layer_by_uid(new_uid) as Dictionary).get("graph", {})) == draft_nodes,
		"C4 save-new: new layer carries the preserved draft")
	check(ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_a) as Dictionary).get("graph", {})) == ShaderGraph.graph_digest(newer),
		"C4 save-new: original target keeps external newer graph")


func _run_c4_removed(editor) -> void:
	printerr("NS24_C: section C4 removed start")
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("C4 Removed", _default_graph("C4 Removed"))
	editor.open_shader_studio(uid_a)
	await _settle(2)
	var studio = editor.shader_studio
	studio.add_node_by_type("FbmNoise")
	var draft_nodes: Array[String] = _graph_node_ids(studio.graph)
	check(doc.remove_shader_layer(uid_a), "C4 removed: target layer removed")
	var count_after_remove := doc.shader_layers.size()
	check(not studio.commit_shader_layer(), "C4 removed: plain commit never resurrects deleted target")
	check(doc.shader_layers.size() == count_after_remove, "C4 removed: no silent new layer created")
	check(studio.last_commit_conflict and _graph_node_ids(studio.graph) == draft_nodes,
		"C4 removed: draft preserved with conflict")
	check(not studio.resolve_draft_conflict("keep_draft"), "C4 removed: Keep Draft refuses missing target")
	check(doc.shader_layers.size() == count_after_remove, "C4 removed: Keep Draft creates nothing")
	check(studio.resolve_draft_conflict("save_as_new"), "C4 removed: Save as New explicit path succeeds")
	var new_uid: int = studio.active_shader_layer_uid
	check(new_uid != uid_a and new_uid > 0 and doc.shader_layer_index(uid_a) < 0,
		"C4 removed: explicit Save as New gets a fresh UID, original stays deleted")
	check(_graph_node_ids((doc.shader_layer_by_uid(new_uid) as Dictionary).get("graph", {})) == draft_nodes,
		"C4 removed: saved-as-new layer contains the draft")


func _run_c4_undo(editor) -> void:
	printerr("NS24_C: section C4 undo start")
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("C4 Undo", _default_graph("C4 Undo"))
	var graph_b := _changed_graph("C4 Undo Base")
	check(doc.update_shader_layer_graph(uid_a, graph_b), "C4 undo: base graph set")
	editor.open_shader_studio(uid_a)
	await _settle(2)
	var studio = editor.shader_studio
	studio.add_node_by_type("FbmNoise")
	var draft_nodes: Array[String] = _graph_node_ids(studio.graph)
	doc.undo()
	await _settle(2)
	var history_graph: Dictionary = (doc.shader_layer_by_uid(uid_a) as Dictionary).get("graph", {})
	check(ShaderGraph.graph_digest(history_graph) != ShaderGraph.graph_digest(graph_b),
		"C4 undo: global Undo changed the target graph")
	check(not studio.commit_shader_layer(), "C4 undo: commit refuses a target changed by global Undo")
	check(studio.draft_conflict and _graph_node_ids(studio.graph) == draft_nodes,
		"C4 undo: draft preserved after global Undo conflict")
	check(ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_a) as Dictionary).get("graph", {})) == ShaderGraph.graph_digest(history_graph),
		"C4 undo: Undo history state is not overwritten")
	check(studio.resolve_draft_conflict("discard_draft"), "C4 undo: discard resolves conflict")
	var restored: Dictionary = (doc.shader_layer_by_uid(uid_a) as Dictionary).get("graph", {})
	check(ShaderGraph.graph_digest(restored) == ShaderGraph.graph_digest(history_graph),
		"C4 undo: discard restores the current committed graph")


func _run_c4_context(editor, fixture_copy: String) -> void:
	printerr("NS24_C: section C4 context start")
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("C4 Context", _default_graph("C4 Context"))
	editor.open_shader_studio(uid_a)
	await _settle(2)
	var studio = editor.shader_studio
	studio.add_node_by_type("FbmNoise")
	# Reopened document generation.
	editor.shader_studio.document_generation += 1
	check(not studio.commit_shader_layer(), "C4 context: reopened generation refuses commit")
	check(studio.draft_conflict and studio.draft_conflict_reason.contains("reopened"),
		"C4 context: reopened generation reports conflict reason")
	check(studio.has_active_uncommitted_draft(), "C4 context: draft preserved after generation conflict")
	# Restore generation and binding consistency for the next check.
	editor.shader_studio.document_generation -= 1
	editor.shader_studio.bound_open_generation = editor.shader_studio.document_generation
	editor.shader_studio._refresh_draft_conflict()
	# Source reload/drift.
	var files_before: Dictionary = doc.package.files.duplicate(true)
	doc.package.files["__ns24_source_drift_probe__"] = "drift"
	check(not studio.commit_shader_layer(), "C4 context: source drift refuses commit")
	check(studio.draft_conflict and studio.draft_conflict_reason.contains("Source files"),
		"C4 context: source drift reports conflict reason")
	doc.package.files = files_before
	check(studio.has_active_uncommitted_draft(), "C4 context: draft preserved after source conflict")
	studio.discard_draft()


func _run_c3(editor, fixture_copy: String) -> void:
	printerr("NS24_C: section C3 start")
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("C3 ShaderOnly", _default_graph("C3 ShaderOnly"))
	editor.open_shader_studio(uid_a)
	await _settle(2)
	var studio = editor.shader_studio
	var added: String = studio.add_node_by_type("FbmNoise")
	var draft_nodes: Array[String] = _graph_node_ids(studio.graph)
	var record: Dictionary = editor._studio_draft_record()
	check(record.has("shaderGraph") and not record.has("working"), "C3: shader-only record carries shaderGraph without node fields")
	check(record.get("shaderGraph", {}).get("schema", "") == "bzmag.shader-drafts/1",
		"C3: shader record uses versioned multi-draft schema")
	var fp_draft := doc.recovery_state_fingerprint(record)
	var fp_empty := doc.recovery_state_fingerprint({})
	check(not fp_draft.is_empty() and fp_draft != fp_empty, "C3: shader draft is included in recovery fingerprint")

	# Shader-only autosave (synchronous publish).
	var auto_root := scratch.path_join("c3-autosaves")
	editor.autosave_custom_root = auto_root
	check(editor.autosave_now(), "C3: shader-only autosave_now publishes a slot")
	var slot: String = editor.last_autosave
	check(not slot.is_empty() and FileAccess.file_exists(slot), "C3: autosave slot exists")
	var sidecar := AutoSaveStore.read_draft(slot)
	var saved_draft: Dictionary = sidecar.get("draft", {})
	check(saved_draft.get("shaderGraph", {}).get("schema", "") == "bzmag.shader-drafts/1",
		"C3: autosave sidecar carries the shader draft")
	var saved_nodes := _graph_node_ids(((saved_draft.get("shaderGraph", {}) as Dictionary).get("active", {}) as Dictionary).get("graph", {}))
	check(saved_nodes == draft_nodes, "C3: autosave shader draft preserves the edited graph")
	check(not sidecar.is_empty() and String(sidecar.get("slotSha256", "")) == FileAccess.get_sha256(slot),
		"C3: autosave sidecar is bound to the slot SHA-256")

	# Background publication path with the same immutable record.
	check(editor._start_autosave_job(), "C3: background shader draft autosave starts")
	var finished := await _wait_autosave(editor)
	check(finished and not editor.last_autosave.is_empty(), "C3: background autosave publication completes")
	var bg_sidecar := AutoSaveStore.read_draft(editor.last_autosave)
	check(bg_sidecar.get("draft", {}).get("shaderGraph", {}).get("schema", "") == "bzmag.shader-drafts/1",
		"C3: background publication carries the shader draft")
	check(editor.status.text.contains("Shader Graph draft"), "C3: background status names the Shader Graph draft")

	# Process-interruption recovery from a fingerprint-verified artifact.
	var recovery_path := scratch.path_join("recovery-c3-shader.bzmag")
	var writer := Snapshots.new()
	var draft_now: Dictionary = editor._studio_draft_record()
	check(writer.save_recovery_snapshot(doc, recovery_path, {}, draft_now), "C3: shader recovery snapshot writes: " + writer.error)
	check(RecoveryState.guard_authorizes_discard(writer.recovery_classification),
		"C3: recovery snapshot is complete enough to guard discard (%s)" % writer.recovery_classification)
	var editor2 = await _new_editor("ns24-c3-recovery-editor")
	var opened_recovery: bool = editor2.open_map(recovery_path)
	await _settle(3)
	check(opened_recovery, "C3: recovery snapshot opens in a fresh editor")
	check(editor2.shader_studio.has_uncommitted_draft(), "C3: recovered Shader Graph draft is offered as uncommitted")
	check(_graph_node_ids(editor2.shader_studio.graph) == draft_nodes,
		"C3: recovered Shader Graph draft restores the exact edited graph")
	check(editor2.has_unsaved_changes(), "C3: recovered shader draft marks the reopened document dirty")
	editor2.queue_free()
	await _settle(2)

	# Combined Node + Shader draft in one recovery snapshot/fingerprint.
	editor.open_studio()
	await _settle(2)
	var node_studio = editor.studio
	node_studio.selected = 0
	node_studio.set_parameter("seed", 4242.0)
	check(node_studio.has_uncommitted_draft() and editor.shader_studio.has_uncommitted_draft(),
		"C3 combined: both Node and Shader drafts are uncommitted")
	var combined: Dictionary = editor._studio_draft_record()
	check(combined.has("working") and combined.has("shaderGraph"),
		"C3 combined: record carries both draft families")
	var combined_fp := doc.recovery_state_fingerprint(combined)
	check(combined_fp != fp_draft and combined_fp != doc.recovery_state_fingerprint(record),
		"C3 combined: fingerprint covers the added Node draft too")
	var combined_path := scratch.path_join("recovery-c3-combined.bzmag")
	var writer2 := Snapshots.new()
	check(writer2.save_recovery_snapshot(doc, combined_path, {}, combined), "C3 combined: recovery snapshot writes")
	var editor3 = await _new_editor("ns24-c3-combined-editor")
	var opened_combined: bool = editor3.open_map(combined_path)
	await _settle(3)
	check(opened_combined, "C3 combined: snapshot opens in a fresh editor")
	check(editor3.studio.has_uncommitted_draft() and editor3.shader_studio.has_uncommitted_draft(),
		"C3 combined: both Node and Shader drafts are restored as uncommitted")
	check(is_equal_approx(float(editor3.studio.working[0]["seed"]), 4242.0),
		"C3 combined: restored Node draft keeps its edit")
	check(_graph_node_ids(editor3.shader_studio.graph) == draft_nodes,
		"C3 combined: restored Shader draft keeps its edit")
	editor3.queue_free()
	await _settle(2)

	# Historical node-only record compatibility.
	editor.shader_studio.discard_draft()
	await _settle(1)
	var node_only: Dictionary = editor._studio_draft_record()
	check(node_only.has("working") and not node_only.has("shaderGraph"),
		"C3 historical: node-only draft keeps the historical top-level shape")
	var inspected_node_only: Dictionary = editor._inspect_recovered_draft({
		"schema": AutoSaveStore.DRAFT_SCHEMA,
		"source": doc.package.source_path,
		"sourceRevision": AutoSaveStore.digest(JSON.stringify(doc.package.files).to_utf8_buffer()),
		"draft": node_only,
	})
	check(bool(inspected_node_only.get("has_node", false)),
		"C3 historical: node-only recovery inspection remains valid")
	editor.studio.discard_draft()
	editor.shader_studio.discard_draft()
	await _settle(1)


func _run_f91_04(editor, fixture_copy: String) -> void:
	printerr("NS24_C: section F91-04 start")
	editor.open_map(_copy_package(fixture_copy, scratch.path_join("ns24-f91-04-base")))
	await _settle(3)
	var doc: Document = editor.document
	var studio = editor.shader_studio
	check(doc.shader_layers.is_empty(), "F91-04 setup: fixture has zero shader layers")
	# Zero-layer default draft survives panel reopen and keeps Undo history.
	editor.open_shader_studio(-1)
	await _settle(2)
	studio.add_node_by_type("FbmNoise")
	var zero_layer_digest := ShaderGraph.graph_digest(studio.graph)
	var zero_layer_undo: int = studio._draft_undo_stack.size()
	var zero_layer_rev: int = studio.draft_revision
	studio.begin(doc, Vector2i(64, 64), -1)
	await _settle(1)
	check(studio.has_active_uncommitted_draft() and ShaderGraph.graph_digest(studio.graph) == zero_layer_digest \
		and studio._draft_undo_stack.size() == zero_layer_undo and studio.draft_revision == zero_layer_rev,
		"F91-04: zero-layer document default draft survives panel/workspace reopen")
	check(studio.discard_draft(), "F91-04 cleanup: zero-layer default draft discarded")
	var uid_a := doc.add_shader_layer("F91-04 A", _default_graph("F91-04 A"))
	var uid_b := doc.add_shader_layer("F91-04 B", _default_graph("F91-04 B"))
	var uid_c := doc.add_shader_layer("F91-04 C", _default_graph("F91-04 C"))
	check(uid_a > 0 and uid_b > 0 and uid_c > 0, "F91-04 setup: layers A/B/C added")

	# Witness 1 + 6: dirty valid draft restores normally and keeps Undo history.
	editor.open_shader_studio(uid_a)
	await _settle(2)
	studio.add_node_by_type("FbmNoise")
	studio._set_param_value("n", "scale", 77.0)
	var valid_draft_digest := ShaderGraph.graph_digest(studio.graph)
	var valid_undo_size: int = studio._draft_undo_stack.size()
	var valid_rev: int = studio.draft_revision
	check(valid_undo_size >= 2 and studio.has_active_uncommitted_draft(),
		"F91-04 #1/#6: valid dirty draft carries Undo history")
	editor.open_shader_studio(uid_b)
	await _settle(2)
	check(not studio.has_active_uncommitted_draft(), "F91-04 #1: layer B active clean")
	editor.open_shader_studio(uid_a)
	await _settle(2)
	check(ShaderGraph.graph_digest(studio.graph) == valid_draft_digest and studio.has_active_uncommitted_draft(),
		"F91-04 #1: dirty valid draft restores normally")
	check(studio._draft_undo_stack.size() == valid_undo_size and studio.draft_revision >= valid_rev,
		"F91-04 #6: restored draft keeps its Undo stack and revision")
	check(studio.undo_draft() and not studio.draft_undo_btn.disabled,
		"F91-04 #6: restored draft Undo executes and keeps further history")
	check(studio.redo_draft() and ShaderGraph.graph_digest(studio.graph) == valid_draft_digest,
		"F91-04 #6: restored draft Redo returns to the exact graph")

	# Witness 2: incomplete draft (no Output node) survives panel/workspace switch.
	editor.open_shader_studio(uid_c)
	await _settle(2)
	studio.graph = _graph_without_output("Incomplete Draft C")
	studio.draft_revision += 1
	studio.rebuild_graph_ui()
	studio._sync_draft_ui()
	var incomp_digest := ShaderGraph.graph_digest(studio.graph)
	check(studio.has_active_uncommitted_draft(), "F91-04 #2: incomplete graph draft is dirty")
	check(ShaderGraph.new().validate_structure(studio.graph) and not ShaderGraph.new().validate_graph(studio.graph),
		"F91-04 #2: incomplete graph is structurally valid but not evaluator-ready")
	editor.open_shader_studio(uid_b)
	await _settle(2)
	editor.open_shader_studio(-1)
	await _settle(2)
	editor.set_center_mode(WorkspaceState.CenterMode.NODES)
	await _settle(1)
	editor.set_center_mode(WorkspaceState.CenterMode.SHADER_GRAPH)
	await _settle(1)
	editor.open_shader_studio(-1)
	await _settle(2)
	editor.open_shader_studio(uid_c)
	await _settle(2)
	check(studio.active_shader_layer_uid == uid_c and ShaderGraph.graph_digest(studio.graph) == incomp_digest and studio.has_active_uncommitted_draft(),
		"F91-04 #2: incomplete draft survives panel, workspace and layer switches")

	# Witness 3: invalid-for-evaluation draft survives recovery and refuses commit.
	var incomplete_recovery := scratch.path_join("recovery-f91-04-incomplete.bzmag")
	var writer_inc := Snapshots.new()
	var inc_record: Dictionary = editor._studio_draft_record()
	check(writer_inc.save_recovery_snapshot(doc, incomplete_recovery, {}, inc_record),
		"F91-04 #3: incomplete draft recovery snapshot writes: " + writer_inc.error)
	var editor_inc = await _new_editor("ns24-f91-04-incomplete-reader")
	check(editor_inc.open_map(incomplete_recovery), "F91-04 #3: recovery snapshot opens in a fresh editor")
	await _settle(3)
	var recovered_inc_studio = editor_inc.shader_studio
	var recovered_inc_digest := ShaderGraph.graph_digest(recovered_inc_studio.graph)
	check(recovered_inc_studio.has_uncommitted_draft() 		and _graph_node_ids(recovered_inc_studio.graph) == _graph_node_ids(_graph_without_output("Incomplete Draft C")) 		and ShaderGraph.new().validate_structure(recovered_inc_studio.graph) 		and not ShaderGraph.new().validate_graph(recovered_inc_studio.graph),
		"F91-04 #3: invalid-for-evaluation (no Output) draft survives recovery")
	var inc_rev_before: int = recovered_inc_studio.draft_revision
	check(not recovered_inc_studio.commit_shader_layer(),
		"F91-04 #3: evaluator-invalid draft cannot be committed")
	check(recovered_inc_studio.has_uncommitted_draft() and ShaderGraph.graph_digest(recovered_inc_studio.graph) == recovered_inc_digest and recovered_inc_studio.draft_revision >= inc_rev_before,
		"F91-04 #3: refused commit preserves the incomplete draft bytes")
	var disconnected_graph := {"schema": 1, "name": "Disconnected Output",
		"nodes": [ShaderGraph.make_node("k", "ConstantFloat", Vector2.ZERO, {"value": 1.0}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(200, 0))],
		"edges": []}
	recovered_inc_studio.graph = disconnected_graph
	recovered_inc_studio.draft_revision += 1
	check(not recovered_inc_studio.commit_shader_layer() \
		and recovered_inc_studio.status_label.text.contains("[ERR]") \
		and recovered_inc_studio.status_label.text.contains("connected Output") \
		and recovered_inc_studio.has_active_uncommitted_draft(),
		"F91-04 #3: disconnected Output draft survives and is refused as not evaluator-ready")
	check(ShaderGraph.graph_digest(recovered_inc_studio.graph) == ShaderGraph.graph_digest(disconnected_graph),
		"F91-04 #3: evaluator-invalid connected-output draft keeps its bytes after commit refusal")
	editor_inc.queue_free()
	await _settle(2)

	# Witness 4 + 6: failed slot restoration keeps original record, active graph
	# and Undo history; never loads a clean committed graph over it.
	editor.open_map(_copy_package(fixture_copy, scratch.path_join("ns24-f91-04-fail-base")))
	await _settle(3)
	doc = editor.document
	var uid_x := doc.add_shader_layer("F91-04 X", _default_graph("F91-04 X"))
	var uid_y := doc.add_shader_layer("F91-04 Y", _default_graph("F91-04 Y"))
	editor.open_shader_studio(uid_y)
	await _settle(2)
	studio.add_node_by_type("FbmNoise")
	studio._set_param_value("n", "scale", 61.0)
	editor.open_shader_studio(uid_x)
	await _settle(2)
	studio.add_node_by_type("Voronoi")
	editor.open_shader_studio(uid_y)
	await _settle(2)
	var key_x: String = studio._slot_key(uid_x, false)
	check(studio._draft_slots.has(key_x), "F91-04 #4 setup: X dirty draft is stashed")
	var corrupted: Dictionary = (studio._draft_slots[key_x] as Dictionary).duplicate(true)
	corrupted["graph"] = {"schema": 1, "name": "Corrupt", "nodes": [{"id": "bad", "type": "NoSuchNode", "params": {}}], "edges": []}
	studio._draft_slots[key_x] = corrupted.duplicate(true)
	var corrupted_identity := JSON.stringify(corrupted, "", true, true)
	var y_graph_now := ShaderGraph.graph_digest(studio.graph)
	var y_undo_now: int = studio._draft_undo_stack.size()
	var y_rev_now: int = studio.draft_revision
	check(y_undo_now > 0, "F91-04 #4 setup: active Y draft has Undo history")
	studio.begin(doc, Vector2i(64, 64), uid_x)
	check(studio._draft_slots.has(key_x), "F91-04 #4: failed slot restoration preserves the stored draft")
	check(JSON.stringify(studio._draft_slots[key_x], "", true, true) == corrupted_identity,
		"F91-04 #4: stored draft bytes remain identical on failure")
	check(ShaderGraph.graph_digest(studio.graph) == y_graph_now and studio._draft_undo_stack.size() == y_undo_now and studio.draft_revision == y_rev_now,
		"F91-04 #4/#6: failed restoration leaves active graph and Undo history untouched")
	check(studio.active_shader_layer_uid == uid_y, "F91-04 #4: failed restoration never switches to a clean graph")
	check(studio.last_restore_error.contains("structurally invalid") and studio.status_label.text.contains("[ERR]"),
		"F91-04 #4: restoration diagnostics name the structural error")
	var direct_before := ShaderGraph.graph_digest(studio.graph)
	check(not studio._apply_slot_to_active(corrupted, key_x), "F91-04 #4: _apply_slot_to_active refuses corrupt slot")
	check(ShaderGraph.graph_digest(studio.graph) == direct_before and studio._draft_undo_stack.size() == y_undo_now,
		"F91-04 #4: direct failed apply is transactional")

	# Witness 5: multiple-draft recovery with one rejected record is reported
	# honestly and preserves the unavailable original payload.
	var good_a := {
		"schema": "bzmag.shader-draft/1", "layerUid": uid_x, "isNew": false,
		"baseDigest": ShaderGraph.graph_digest(_default_graph("F91-04 X")),
		"revision": 5, "graph": _changed_graph("Recovered X"),
		"undo": [{"graph": _default_graph("F91-04 X"), "selected": ""}], "redo": [],
	}
	var good_new := {
		"schema": "bzmag.shader-draft/1", "layerUid": -1, "isNew": true,
		"revision": 2, "graph": _changed_graph("Recovered New"),
	}
	var raw_bad := {
		"schema": "bzmag.shader-draft/1", "layerUid": 42, "isNew": false,
		"revision": 3, "graph": {"schema": 1, "nodes": "not-an-array", "edges": []},
	}
	var payload5 := {"schema": "bzmag.shader-drafts/1", "active": good_a, "others": [raw_bad, good_new]}
	var inspected5 := ShaderGraphStudio.inspect_recovery_payload(payload5)
	check(int(inspected5.get("total", 0)) == 3 and (inspected5.get("valid", []) as Array).size() == 2 and (inspected5.get("unavailable", []) as Array).size() == 1,
		"F91-04 #5: inventory separates 2 valid drafts from 1 rejected record")
	check(studio.restore_recovered_draft(doc, payload5, false, "unit-slot"),
		"F91-04 #5: partial recovery restores valid drafts")
	var rep5: Dictionary = studio.last_recovery_report
	var unavail5: Array = rep5.get("unavailable", [])
	check(bool(rep5.get("partial", false)) and int(rep5.get("restored", 0)) == 2 and int(rep5.get("total", 0)) == 3,
		"F91-04 #5: partial recovery report carries total/restored counts")
	check(unavail5.size() == 1 and int((unavail5[0] as Dictionary).get("index", -1)) == 1 \
		and String((unavail5[0] as Dictionary).get("reason", "")).contains("malformed") \
		and JSON.stringify((unavail5[0] as Dictionary).get("raw", {}), "", true, true) == JSON.stringify(raw_bad, "", true, true),
		"F91-04 #5: unavailable record identity, reason and raw payload preserved")
	check(studio.status_label.text.contains("Partially recovered 2 of 3") and studio.status_label.text.contains("unavailable"),
		"F91-04 #5: status explicitly reports partial recovery instead of claiming complete recovery")
	check(ShaderGraph.graph_digest(studio.graph) == ShaderGraph.graph_digest(_changed_graph("Recovered X")),
		"F91-04 #5: first valid active draft restored")
	check(studio._draft_slots.size() == 1, "F91-04 #5: valid stashed draft still preserved")
	var rd5: Dictionary = studio.recovery_draft_record()
	check((rd5.get("unavailable", []) as Array).size() == 1,
		"F91-04 #5: unavailable original payload carried in the next recovery record")
	var payload_env := {
		"schema": AutoSaveStore.DRAFT_SCHEMA, "source": doc.package.source_path,
		"sourceRevision": AutoSaveStore.digest(JSON.stringify(doc.package.files).to_utf8_buffer()),
		"draft": {"shaderGraph": payload5},
	}
	var cand5: Dictionary = editor._inspect_recovered_draft(payload_env)
	check(not cand5.is_empty() and bool(cand5.get("has_shader", false)) and int(cand5.get("shader_unavailable_count", 0)) == 1,
		"F91-04 #5: editor recovery inspection admits the partial candidate and counts unavailable records")
	var diff_has_unavailable := false
	for line_v in cand5.get("diff", []):
		if String(line_v).contains("unavailable"):
			diff_has_unavailable = true
	check(diff_has_unavailable, "F91-04 #5: recovery diff names the unavailable Shader Graph draft")

	# Witness 7: a stale slot never replaces newer active state.
	var key_x_now: String = studio._slot_key(uid_x, false)
	var stale: Dictionary = studio._stash_snapshot()
	stale["graph"] = _default_graph("Stale Old Graph")
	stale["revision"] = 1
	stale["current_digest"] = ShaderGraph.graph_digest(stale["graph"])
	stale["base_digest"] = ShaderGraph.graph_digest(_default_graph("F91-04 X"))
	studio._draft_slots[key_x_now] = stale.duplicate(true)
	var active_digest_before := ShaderGraph.graph_digest(studio.graph)
	var active_rev_before: int = studio.draft_revision
	studio.begin(doc, Vector2i(64, 64), uid_x)
	check(studio.active_shader_layer_uid == uid_x and ShaderGraph.graph_digest(studio.graph) == active_digest_before and studio.draft_revision == active_rev_before,
		"F91-04 #7: stale slot never replaces newer active state")
	check(studio._draft_slots.has(key_x_now), "F91-04 #7: stale slot stays stored rather than being silently applied")

	# Witness 8: duplicate draft identity never overwrites another draft.
	var dup_a: Dictionary = good_a.duplicate(true)
	dup_a["graph"] = _changed_graph("Duplicate First")
	var dup_b: Dictionary = good_a.duplicate(true)
	dup_b["graph"] = _changed_graph("Duplicate Second")
	var payload8 := {"schema": "bzmag.shader-drafts/1", "active": dup_a, "others": [dup_b]}
	var inspected8 := ShaderGraphStudio.inspect_recovery_payload(payload8)
	check((inspected8.get("valid", []) as Array).size() == 1 and (inspected8.get("unavailable", []) as Array).size() == 1 \
		and String(((inspected8.get("unavailable", []) as Array)[0] as Dictionary).get("reason", "")).contains("Duplicate draft identity"),
		"F91-04 #8: duplicate draft identity is refused instead of overwriting")
	check(studio.restore_recovered_draft(doc, payload8, false, "dup-slot"),
		"F91-04 #8: recovery restores the first identity and reports the duplicate")
	check(ShaderGraph.graph_digest(studio.graph) == ShaderGraph.graph_digest(_changed_graph("Duplicate First")),
		"F91-04 #8: earlier draft remains intact after duplicate identity rejection")
	var rep8: Dictionary = studio.last_recovery_report
	var unavail8: Array = rep8.get("unavailable", [])
	check(int(rep8.get("restored", 0)) == 1 and unavail8.size() == 1 \
		and JSON.stringify((unavail8[0] as Dictionary).get("raw", {}), "", true, true) == JSON.stringify(dup_b, "", true, true),
		"F91-04 #8: duplicate draft raw payload preserved and reported")

	# Witness 9: recovered slot keys bind to the real document identity, so
	# stashed layer/new drafts reopen through normal layer switching.
	editor.open_map(_copy_package(fixture_copy, scratch.path_join("ns24-f91-04-keys-base")))
	await _settle(3)
	doc = editor.document
	var key_uid_a := doc.add_shader_layer("F91-04 KeyA", _default_graph("F91-04 KeyA"))
	doc.add_shader_layer("F91-04 KeyB", _default_graph("F91-04 KeyB"))
	var key_good_a := {
		"schema": "bzmag.shader-draft/1", "layerUid": key_uid_a, "isNew": false,
		"baseDigest": ShaderGraph.graph_digest(_default_graph("F91-04 KeyA")),
		"revision": 1, "graph": _changed_graph("Key A Draft"),
	}
	var key_good_new := {
		"schema": "bzmag.shader-draft/1", "layerUid": -1, "isNew": true,
		"revision": 1, "graph": _changed_graph("Key New Draft"),
	}
	check(studio.restore_recovered_draft(doc,
		{"schema": "bzmag.shader-drafts/1", "active": key_good_a, "others": [key_good_new]}, false, "keys-slot"),
		"F91-04 #9: recovery with layer and new drafts restores")
	var key_uid_b := int((doc.shader_layers[1] as Dictionary).get("uid", -1))
	studio.begin(doc, Vector2i(64, 64), key_uid_b)
	await _settle(1)
	check(studio.active_shader_layer_uid == key_uid_b and not studio.has_active_uncommitted_draft(),
		"F91-04 #9: switching to another committed layer works after recovery")
	studio.begin_new_graph(doc, Vector2i(64, 64))
	check(studio.active_shader_layer_uid == -1 and studio._draft_is_new \
		and ShaderGraph.graph_digest(studio.graph) == ShaderGraph.graph_digest(_changed_graph("Key New Draft")),
		"F91-04 #9: recovered uncommitted-new slot restores instead of creating a fresh default")
	studio.begin(doc, Vector2i(64, 64), key_uid_a)
	check(studio.active_shader_layer_uid == key_uid_a \
		and ShaderGraph.graph_digest(studio.graph) == ShaderGraph.graph_digest(_changed_graph("Key A Draft")),
		"F91-04 #9: recovered stashed layer draft reopens with the real document slot key")

	# Witness 10: malformed Undo/Redo snapshots are sanitized, never allowed to
	# wipe the active graph when Undo is pressed.
	var bad_history := {
		"schema": "bzmag.shader-draft/1", "layerUid": key_uid_a, "isNew": false,
		"baseDigest": ShaderGraph.graph_digest(_default_graph("F91-04 KeyA")),
		"revision": 1, "graph": _changed_graph("Hist Safe Graph"),
		"undo": [{"graph": "not-a-graph", "selected": ""}, {"graph": {"schema": 1, "nodes": "bad", "edges": []}, "selected": ""}],
		"redo": [{"graph": 7, "selected": ""}],
	}
	check(studio.restore_recovered_draft(doc, {"schema": "bzmag.shader-drafts/1", "active": bad_history, "others": []}, false, "hist-slot"),
		"F91-04 #10: draft with malformed history restores safely")
	var hist_safe_digest := ShaderGraph.graph_digest(studio.graph)
	check(not studio.undo_draft() and not studio.redo_draft() \
		and ShaderGraph.graph_digest(studio.graph) == hist_safe_digest,
		"F91-04 #10: malformed Undo/Redo entries are dropped and cannot wipe the active graph")

	# Witness 11: unavailable payload survives committing/discarding all valid drafts.
	var unavailable_raw := {
		"schema": "bzmag.shader-draft/1", "layerUid": 999, "isNew": false,
		"revision": 1, "graph": {"schema": 1, "nodes": "broken", "edges": []},
	}
	check(studio.restore_recovered_draft(doc,
		{"schema": "bzmag.shader-drafts/1", "active": key_good_new.duplicate(true), "others": [unavailable_raw.duplicate(true)]},
		false, "partial-slot"), "F91-04 #11: partial recovery restores the valid new draft")
	check(studio.has_uncommitted_draft() and studio._draft_is_new, "F91-04 #11: valid new draft is active")
	check(studio.discard_draft() and not studio.has_uncommitted_draft(),
		"F91-04 #11: discarding the valid draft leaves no editable draft")
	var only_unavailable: Dictionary = studio.recovery_draft_record()
	check(not only_unavailable.is_empty() \
		and (only_unavailable.get("unavailable", []) as Array).size() == 1,
		"F91-04 #11: unavailable payload is preserved after valid drafts are resolved")
	var carried_inspect := ShaderGraphStudio.inspect_recovery_payload(only_unavailable)
	check(int(carried_inspect.get("total", 0)) == 1 and (carried_inspect.get("unavailable", []) as Array).size() == 1,
		"F91-04 #11: carried unavailable record is counted and reported on re-inspection")
	var editor_partial_record: Dictionary = editor._studio_draft_record()
	check(editor_partial_record.has("shaderGraph") \
		and (editor_partial_record["shaderGraph"].get("unavailable", []) as Array).size() == 1,
		"F91-04 #11: editor recovery draft record still carries the unavailable payload")

	# Witness 12: combined Node+Shader recovery with one malformed family
	# applies the valid family and reports the unavailable one.
	var shader_only_payload := {
		"schema": "bzmag.shader-drafts/1", "active": key_good_new.duplicate(true), "others": [],
	}
	var combo_env := {
		"schema": AutoSaveStore.DRAFT_SCHEMA, "source": doc.package.source_path,
		"sourceRevision": AutoSaveStore.digest(JSON.stringify(doc.package.files).to_utf8_buffer()),
		"draft": {"working": "not-an-array", "workingUids": [], "baseLayers": [], "baseUids": [],
			"shaderGraph": shader_only_payload},
	}
	var combo_cand: Dictionary = editor._inspect_recovered_draft(combo_env)
	check(not combo_cand.is_empty() and bool(combo_cand.get("shader_valid", false)) \
		and not bool(combo_cand.get("node_valid", true)),
		"F91-04 #12: combined recovery admits valid Shader draft and marks malformed Node draft unavailable")
	check(editor._apply_recovered_draft(combo_cand) and studio.has_uncommitted_draft(),
		"F91-04 #12: available Shader family is applied from partial combined recovery")
	check(not String(combo_cand.get("node_unavailable_reason", "")).is_empty(),
		"F91-04 #12: unavailable Node family reason is recorded")
	check(editor.diagnostics_drawer.text.contains("Node Graph draft was unavailable"),
		"F91-04 #12: editor reports the unavailable Node family")


func _run_f91_06(editor, fixture_copy: String) -> void:
	printerr("NS24_C: section F91-06 start")
	# Subtest A: two modified Shader Layers plus a modified Node Graph.
	editor.open_map(_copy_package(fixture_copy, scratch.path_join("ns24-f91-06a-base")))
	await _settle(3)
	var doc: Document = editor.document
	var uid_a := doc.add_shader_layer("F91-06 A", _default_graph("F91-06 A"))
	var uid_b := doc.add_shader_layer("F91-06 B", _default_graph("F91-06 B"))
	check(uid_a > 0 and uid_b > 0, "F91-06 setup: Shader Layers A/B added")
	# Atomic batch refusal leaves the document unchanged.
	var layers_before := JSON.stringify(doc.shader_layers, "", true, true)
	var shader_rev_before: int = doc.shader_revision
	var bad_batch := doc.apply_shader_draft_batch([
		{"action": "update", "key": "a", "uid": uid_a, "graph": _changed_graph("Batch Probe")},
		{"action": "update", "key": "b", "uid": uid_b, "graph": {"schema": 1, "nodes": [], "edges": []}},
	])
	check(not bool(bad_batch.get("ok", false)) and JSON.stringify(doc.shader_layers, "", true, true) == layers_before and doc.shader_revision == shader_rev_before,
		"F91-06: rejected batch transaction leaves every Shader Layer unchanged")
	var studio = editor.shader_studio
	editor.open_shader_studio(uid_a)
	await _settle(2)
	studio.add_node_by_type("FbmNoise")
	var draft_a_digest := ShaderGraph.graph_digest(studio.graph)
	editor.open_shader_studio(uid_b)
	await _settle(2)
	studio.add_node_by_type("Voronoi")
	var draft_b_digest := ShaderGraph.graph_digest(studio.graph)
	editor.open_studio()
	await _settle(2)
	var node_studio = editor.studio
	node_studio.selected = 0
	node_studio.set_parameter("seed", 4242.0)
	check(editor._has_node_studio_draft() and editor._has_shader_studio_draft(),
		"F91-06 A: both Node Graph and Shader Graph drafts are dirty")
	var entries_a: Array = editor._enumerate_document_drafts()
	check(entries_a.size() == 3, "F91-06 A: enumeration finds 3 dirty drafts (node + 2 shader), got %d" % entries_a.size())
	var saw_a := false
	var saw_b := false
	var saw_node := false
	for entry_v in entries_a:
		var entry: Dictionary = entry_v
		if String(entry.get("family", "")) == "node":
			saw_node = true
		elif int(entry.get("layer_uid", -1)) == uid_a:
			saw_a = true
		elif int(entry.get("layer_uid", -1)) == uid_b:
			saw_b = true
	check(saw_node and saw_a and saw_b, "F91-06 A: enumeration identifies each target draft")
	editor.request_save()
	await process_frame
	check(editor.draft_save_dialog.visible and editor.draft_save_dialog.dialog_text.contains("Node Graph draft") \
		and editor.draft_save_dialog.dialog_text.contains("Shader Graph draft") \
		and editor.draft_save_dialog.dialog_text.contains("F91-06 A") and editor.draft_save_dialog.dialog_text.contains("F91-06 B"),
		"F91-06 A: save decision dialog enumerates the Node and both Shader drafts with targets")
	editor.draft_save_dialog.canceled.emit()
	editor.draft_save_dialog.hide()
	await process_frame
	check(editor._has_node_studio_draft() and editor._has_shader_studio_draft(),
		"F91-06 A: cancelling the draft save decision preserves every draft")
	var outcome_a: Dictionary = editor._commit_document_drafts()
	var node_rep_a: Dictionary = outcome_a.get("node", {})
	var shader_rep_a: Dictionary = outcome_a.get("shader", {})
	check(bool(outcome_a.get("ok", false)) and String(node_rep_a.get("status", "")) == "committed" \
		and (shader_rep_a.get("committed", []) as Array).size() == 2 \
		and int(shader_rep_a.get("undo_steps", 0)) == 1 and int(outcome_a.get("undo_steps", 0)) == 2,
		"F91-06 A: commits Node and both Shader drafts atomically per family")
	check(not editor._has_node_studio_draft() and not editor._has_shader_studio_draft(),
		"F91-06 A: no dirty draft remains after the document-wide commit")
	check(ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_a) as Dictionary).get("graph", {})) == draft_a_digest \
		and ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_b) as Dictionary).get("graph", {})) == draft_b_digest,
		"F91-06 A: both Shader Layers carry their committed drafts")
	check(is_equal_approx(float((doc.layers[0] as Dictionary).get("seed", 0.0)), 4242.0),
		"F91-06 A: Node Graph draft committed to the layer stack")
	check(editor.status.text.contains("Committed Node Graph draft") and editor.status.text.contains("Committed 2 Shader Graph draft"),
		"F91-06 A: report states exactly what was saved")
	doc.undo()
	await _settle(1)
	check(ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_a) as Dictionary).get("graph", {})) != draft_a_digest \
		and ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_b) as Dictionary).get("graph", {})) != draft_b_digest \
		and is_equal_approx(float((doc.layers[0] as Dictionary).get("seed", 0.0)), 4242.0),
		"F91-06 A: one Undo reverts the whole Shader batch atomically")
	doc.undo()
	await _settle(1)
	check(not is_equal_approx(float((doc.layers[0] as Dictionary).get("seed", 0.0)), 4242.0),
		"F91-06 A: second Undo reverts the Node Graph draft")
	doc.redo()
	doc.redo()
	await _settle(1)

	# Subtest B: active clean layer with another stashed dirty layer.
	editor.open_map(_copy_package(fixture_copy, scratch.path_join("ns24-f91-06b-base")))
	await _settle(3)
	doc = editor.document
	var uid_c := doc.add_shader_layer("F91-06 C", _default_graph("F91-06 C"))
	var uid_d := doc.add_shader_layer("F91-06 D", _default_graph("F91-06 D"))
	editor.open_shader_studio(uid_d)
	await _settle(2)
	studio.add_node_by_type("FbmNoise")
	var draft_d_digest := ShaderGraph.graph_digest(studio.graph)
	editor.open_shader_studio(uid_c)
	await _settle(2)
	check(studio.active_shader_layer_uid == uid_c and not studio.has_active_uncommitted_draft() and editor._has_shader_studio_draft(),
		"F91-06 B: active clean layer with stashed dirty layer keeps document dirty")
	var entries_b: Array = editor._enumerate_document_drafts()
	check(entries_b.size() == 1 and int((entries_b[0] as Dictionary).get("layer_uid", -1)) == uid_d \
		and not bool((entries_b[0] as Dictionary).get("active", true)),
		"F91-06 B: enumeration finds the stashed dirty layer while the active layer is clean")
	var c_digest_before := ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_c) as Dictionary).get("graph", {}))
	var outcome_b: Dictionary = editor._commit_document_drafts()
	var shader_rep_b: Dictionary = outcome_b.get("shader", {})
	check(bool(outcome_b.get("ok", false)) and (shader_rep_b.get("committed", []) as Array).size() == 1 \
		and int(((shader_rep_b.get("committed", []) as Array)[0] as Dictionary).get("uid", -1)) == uid_d,
		"F91-06 B: stashed dirty layer commits through the document-wide path")
	check(studio.active_shader_layer_uid == uid_c and ShaderGraph.graph_digest(studio.graph) == c_digest_before \
		and ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_d) as Dictionary).get("graph", {})) == draft_d_digest \
		and ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_c) as Dictionary).get("graph", {})) == c_digest_before,
		"F91-06 B: active clean layer stays untouched while the stashed draft commits")
	check(not editor._has_shader_studio_draft(), "F91-06 B: no Shader draft remains after commit")

	# Subtest C: Save & Exit with one conflicted and one non-conflicted draft.
	editor.open_map(_copy_package(fixture_copy, scratch.path_join("ns24-f91-06c-base")))
	await _settle(3)
	doc = editor.document
	var uid_e := doc.add_shader_layer("F91-06 E", _default_graph("F91-06 E"))
	var uid_f := doc.add_shader_layer("F91-06 F", _default_graph("F91-06 F"))
	editor.open_shader_studio(uid_e)
	await _settle(2)
	studio.add_node_by_type("FbmNoise")
	var draft_e_digest := ShaderGraph.graph_digest(studio.graph)
	editor.open_shader_studio(uid_f)
	await _settle(2)
	studio.add_node_by_type("Voronoi")
	var draft_f_digest := ShaderGraph.graph_digest(studio.graph)
	var newer_f := _changed_graph("F91-06 F External")
	check(doc.update_shader_layer_graph(uid_f, newer_f), "F91-06 C setup: external newer graph committed on F")
	editor.open_shader_studio(uid_e)
	await _settle(2)
	var entries_c: Array = editor._enumerate_document_drafts()
	var saw_conflict_f := false
	var saw_ready_e := false
	for entry_v in entries_c:
		var entry: Dictionary = entry_v
		if int(entry.get("layer_uid", -1)) == uid_e and not bool(entry.get("conflict", true)):
			saw_ready_e = true
		if int(entry.get("layer_uid", -1)) == uid_f and bool(entry.get("conflict", false)) \
			and String(entry.get("conflict_reason", "")).contains("changed"):
			saw_conflict_f = true
	check(saw_ready_e and saw_conflict_f, "F91-06 C: enumeration identifies one ready and one conflicted draft")
	editor._quit_after_save = true
	editor.request_save()
	await process_frame
	check(editor.draft_save_dialog.visible and editor.draft_save_dialog.dialog_text.contains("CONFLICT") \
		and editor.draft_save_dialog.dialog_text.contains("F91-06 F"),
		"F91-06 C: save decision dialog names the conflicted target layer")
	editor.draft_save_dialog.confirmed.emit()
	await process_frame
	check(not editor._quit_after_save, "F91-06 C: Save & Exit cancels automatic exit while unresolved drafts remain")
	check(editor.status.text.contains("Preserved 1 conflicted") and editor.status.text.contains("Exit cancelled"),
		"F91-06 C: report states partial commit and exit cancellation honestly")
	check(ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_e) as Dictionary).get("graph", {})) == draft_e_digest,
		"F91-06 C: non-conflicted draft E committed")
	check(ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_f) as Dictionary).get("graph", {})) == ShaderGraph.graph_digest(newer_f),
		"F91-06 C: conflicted layer F is not silently overwritten")
	check(studio._draft_slots.has(studio._slot_key(uid_f, false)), "F91-06 C: conflicted Shader draft F preserved")
	if editor.save_dialog.visible:
		editor.save_dialog.hide()
	await process_frame
	editor.open_shader_studio(uid_f)
	await _settle(2)
	check(studio.active_shader_layer_uid == uid_f and studio.draft_conflict \
		and ShaderGraph.graph_digest(studio.graph) == draft_f_digest,
		"F91-06 C: conflicted draft opens with its preserved graph for individual resolution")
	var layers_before_resolve := doc.shader_layers.size()
	check(studio.resolve_draft_conflict("save_as_new"), "F91-06 C: explicit Save as New resolves the conflicted draft")
	check(doc.shader_layers.size() == layers_before_resolve + 1 \
		and ShaderGraph.graph_digest((doc.shader_layer_by_uid(uid_f) as Dictionary).get("graph", {})) == ShaderGraph.graph_digest(newer_f),
		"F91-06 C: individual resolution creates a new layer and preserves the newer target")
	check(not editor._has_shader_studio_draft(), "F91-06 C: no unresolved Shader draft remains after individual resolution")


func _wait_shader_async(studio, max_frames: int = 2400) -> bool:
	var waited := 0
	while waited < max_frames:
		await process_frame
		waited += 1
		if not studio.eval_thread.is_started() and not bool(studio._eval_queued):
			return true
	return false


func _run_f91_07(editor, fixture_copy: String) -> void:
	printerr("NS24_C: section F91-07 async start")
	editor.open_map(_copy_package(fixture_copy, scratch.path_join("ns24-f91-07-base")))
	await _settle(3)
	var doc: Document = editor.document
	var uid := doc.add_shader_layer("F91-07 Shader", _default_graph("F91-07 Shader"))
	check(uid > 0, "F91-07 setup: shader layer added")
	editor.open_shader_studio(uid)
	await _settle(2)
	var studio = editor.shader_studio

	# Successful async evaluation with measured phases.
	studio.eval_radius_m = 64.0
	var started: bool = studio.evaluate_and_preview_async()
	check(started and studio.eval_thread.is_started(), "F91-07: async evaluation starts a bounded worker")
	var done1 := await _wait_shader_async(studio)
	var m1: Dictionary = (studio.last_eval_async_metrics as Dictionary).duplicate(true)
	check(done1 and doc.has_preview() and doc.preview_owner == "shader",
		"F91-07: async evaluation admits a valid Shader preview")
	check(bool(m1.get("worker_started", false)) and bool(m1.get("accepted", false)) and int(m1.get("bounded_outstanding", 0)) == 1,
		"F91-07: async metrics record bounded single-outstanding worker admission")
	check(int(m1.get("prepare_usec", -1)) >= 0 and int(m1.get("evaluate_usec", -1)) > 0 		and int(m1.get("materialize_usec", -1)) >= 0 and int(m1.get("upload_usec", -1)) >= 0 		and int(m1.get("admission_usec", -1)) >= 0,
		"F91-07: prepare, evaluate, materialize, upload and admission phases are measured")
	var preview_after_valid: Dictionary = doc.preview_after.duplicate()
	var preview_owner_valid := String(doc.preview_owner)

	# Latest-request coalescing behind the running worker.
	studio.eval_radius_m = 256.0
	check(studio.evaluate_and_preview_async(), "F91-07: long request starts")
	var coalesced_before: int = int(studio._eval_counters.get("coalesced", 0))
	var queued: bool = studio.evaluate_and_preview_async()
	check(queued and bool(studio._eval_queued) and int(studio._eval_counters.get("coalesced", 0)) == coalesced_before + 1,
		"F91-07: latest request is coalesced behind the running worker")
	var done2 := await _wait_shader_async(studio)
	check(done2 and bool(studio.last_eval_async_metrics.get("accepted", false)) and doc.preview_owner == "shader",
		"F91-07: coalesced latest evaluation completes and is admitted")
	preview_after_valid = doc.preview_after.duplicate()

	# Stale result after document revision change.
	studio.eval_radius_m = 256.0
	check(studio.evaluate_and_preview_async(), "F91-07: stale-test job starts")
	doc.color_revision += 1
	var stale_before: int = int(studio._eval_counters.get("stale_rejected", 0))
	var done3 := await _wait_shader_async(studio)
	var m3: Dictionary = (studio.last_eval_async_metrics as Dictionary).duplicate(true)
	check(done3 and not bool(m3.get("accepted", true)) 		and int(studio._eval_counters.get("stale_rejected", 0)) == stale_before + 1 		and String(m3.get("reject_reason", "")) == "stale_or_changed_context",
		"F91-07: stale result is rejected by document revision identity")
	check(doc.has_preview() and doc.preview_owner == preview_owner_valid and doc.preview_after == preview_after_valid,
		"F91-07: stale result rejection preserves the previous valid preview")

	# Stale result after a draft edit while evaluating.
	studio.eval_radius_m = 256.0
	check(studio.evaluate_and_preview_async(), "F91-07: draft-change job starts")
	var nodes_before: int = (studio.graph.get("nodes", []) as Array).size()
	var added: String = studio.add_node_by_type("FbmNoise")
	var stale_before2: int = int(studio._eval_counters.get("stale_rejected", 0))
	var done4 := await _wait_shader_async(studio)
	check(done4 and not bool(studio.last_eval_async_metrics.get("accepted", true)) 		and int(studio._eval_counters.get("stale_rejected", 0)) == stale_before2 + 1,
		"F91-07: draft edit during evaluation rejects the stale result")
	check(not added.is_empty() and (studio.graph.get("nodes", []) as Array).size() == nodes_before + 1 and studio.has_uncommitted_draft(),
		"F91-07: draft edit is preserved after stale result rejection")
	studio.discard_draft()
	await _settle(1)

	# Solo/selection identity is part of the async binding.
	studio.eval_radius_m = 256.0
	studio.solo_mode = false
	studio.selected_node_id = ""
	check(studio.evaluate_and_preview_async(), "F91-07: solo-identity job starts")
	var solo_stale_before: int = int(studio._eval_counters.get("stale_rejected", 0))
	studio.solo_mode = true
	studio.selected_node_id = "h"
	var done_solo := await _wait_shader_async(studio)
	check(done_solo and not bool(studio.last_eval_async_metrics.get("accepted", true)) \
		and int(studio._eval_counters.get("stale_rejected", 0)) == solo_stale_before + 1,
		"F91-07: Solo/selection change rejects stale composite result")
	studio.solo_mode = false
	studio.selected_node_id = ""

	# Clearing preview while the worker runs must not resurrect the result.
	studio.eval_radius_m = 256.0
	check(studio.evaluate_and_preview_async(), "F91-07: clear-preview job starts")
	doc.clear_preview()
	var clear_stale_before: int = int(studio._eval_counters.get("stale_rejected", 0))
	var done_clear := await _wait_shader_async(studio)
	check(done_clear and not bool(studio.last_eval_async_metrics.get("accepted", true)) \
		and not doc.has_preview() and int(studio._eval_counters.get("stale_rejected", 0)) == clear_stale_before + 1,
		"F91-07: clearing preview during evaluation prevents stale result resurrection")

	# Newer foreign preview ownership must never be overwritten.
	studio.eval_radius_m = 256.0
	check(studio.evaluate_and_preview_async(), "F91-07: ownership job starts")
	var terrain := doc.package.terrain
	var center_idx: int = terrain.dimensions.x * (terrain.dimensions.y / 2) + terrain.dimensions.x / 2
	var foreign_ok: bool = doc.show_preview({center_idx: float(terrain.heights[center_idx]) + 7.5}, {}, "node")
	check(foreign_ok, "F91-07 setup: foreign Node preview takes ownership")
	var own_before: int = int(studio._eval_counters.get("ownership_rejected", 0))
	var done5 := await _wait_shader_async(studio)
	var m5: Dictionary = (studio.last_eval_async_metrics as Dictionary).duplicate(true)
	check(done5 and not bool(m5.get("accepted", true)) 		and int(studio._eval_counters.get("ownership_rejected", 0)) == own_before + 1 		and String(m5.get("reject_reason", "")) == "foreign_preview_owner",
		"F91-07: stale Shader result cannot overwrite newer foreign preview ownership")
	check(doc.preview_owner == "node", "F91-07: newer Node preview ownership is preserved")
	doc.clear_preview()

	# Failed async evaluation preserves the previous valid preview while
	# revoking bake authority.
	studio.eval_radius_m = 64.0
	check(studio.evaluate_and_preview_async(), "F91-07: baseline valid preview job starts")
	var done6 := await _wait_shader_async(studio)
	check(done6 and doc.has_preview() and doc.preview_owner == "shader",
		"F91-07: baseline valid preview re-established")
	var preview_after_before_err: Dictionary = doc.preview_after.duplicate()
	var valid_graph: Dictionary = studio.graph.duplicate(true)
	studio.graph = {
		"schema": 1, "name": "Invalid Cycle",
		"nodes": [
			ShaderGraph.make_node("a", "Math", Vector2.ZERO),
			ShaderGraph.make_node("b", "Math", Vector2.ZERO),
		],
		"edges": [
			{"from": "a", "from_port": 0, "to": "b", "to_port": 0},
			{"from": "b", "from_port": 0, "to": "a", "to_port": 0},
		],
	}
	check(studio.evaluate_and_preview_async(), "F91-07: invalid graph async job starts")
	var done7 := await _wait_shader_async(studio)
	check(done7 and doc.has_preview() and doc.preview_after == preview_after_before_err 		and studio._preview_binding.is_empty() and studio.status_label.text.contains("[ERR]"),
		"F91-07: failed async evaluation preserves the previous valid preview and revokes bake authority")
	check(not studio.bake_to_native_ter(), "F91-07: failed async evaluation revokes bake")
	studio.graph = valid_graph

	# Active edit gesture refuses evaluation startup.
	doc.clear_preview()
	await _settle(1)
	check(doc.begin_stroke(), "F91-07 setup: active edit gesture begins")
	var refused: bool = studio.evaluate_and_preview_async()
	check(not refused and not studio.eval_thread.is_started() and studio.status_label.text.contains("edit gesture"),
		"F91-07: active edit gesture refuses async evaluation startup")
	doc.cancel_stroke()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <fixture.bzn> <scratch_dir>")
		quit(1)
		return
	var fixture := String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	printerr("NS24_C: creating editor")
	var editor = await _new_editor("ns24-shader-draft-editor")
	printerr("NS24_C: editor ready")
	var base_copy := _copy_package(fixture, scratch.path_join("ns24-c1-base"))
	check(editor.open_map(base_copy), "setup: fixture copies and opens")
	await _settle(3)
	await _run_c1(editor, fixture)

	# Fresh document contexts per section keep assertions independent.
	editor.open_map(_copy_package(fixture, scratch.path_join("ns24-c2-base")))
	await _settle(3)
	await _run_c2(editor)

	editor.open_map(_copy_package(fixture, scratch.path_join("ns24-c4a-base")))
	await _settle(3)
	await _run_c4_external(editor)

	editor.open_map(_copy_package(fixture, scratch.path_join("ns24-c4b-base")))
	await _settle(3)
	await _run_c4_save_new(editor)

	editor.open_map(_copy_package(fixture, scratch.path_join("ns24-c4c-base")))
	await _settle(3)
	await _run_c4_removed(editor)

	editor.open_map(_copy_package(fixture, scratch.path_join("ns24-c4d-base")))
	await _settle(3)
	await _run_c4_undo(editor)

	editor.open_map(_copy_package(fixture, scratch.path_join("ns24-c4e-base")))
	await _settle(3)
	await _run_c4_context(editor, fixture)

	editor.open_map(_copy_package(fixture, scratch.path_join("ns24-c3-base")))
	await _settle(3)
	await _run_c3(editor, fixture)

	await _run_f91_04(editor, fixture)
	await _run_f91_06(editor, fixture)
	await _run_f91_07(editor, fixture)

	editor.queue_free()
	await _settle(2)
	print("NS24 Shader Graph draft safety suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
