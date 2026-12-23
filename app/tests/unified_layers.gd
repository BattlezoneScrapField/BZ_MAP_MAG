extends SceneTree
## Wave F Unified Non-Destructive Procedural Layers Suite (R02 + R22).
##
## Verifies:
## 1. VRV Smooth/Rough/Relief non-destructive Shape Layers (add, blend, opacity,
##    toggle, BZMAG persistence, native TER export & reimport, TerrainCommands Keep as Layer).
## 2. Unified Scene Tree hierarchy: nested Object Logical Groups (Parent/Child,
##    [HIDDEN] badge, click group selects members) + Terrain authoring branches
##    (Sculpt, Color, Shape [VRV], Shader).
## 3. Cross-domain dependency-safe local reversal (can_revert_history /
##    revert_history_entry) on sculpt, color, shader, and object_group domains
##    plus conservative refusal when a later dependent edit exists.
## 4. Honest export_effects_report() distinguishing BAKED_TO_TER / NATIVE_BZN / EDITOR_ONLY.
## 5. 32-layer composition performance budget.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const ShapeLayers := preload("res://core/shape_layers.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _stage_plgr(raw: String, scratch: String) -> String:
	var stage := scratch.path_join("plgr-stage")
	DirAccess.make_dir_recursive_absolute(stage)
	var source_dir := raw.get_base_dir()
	var dir := DirAccess.open(source_dir)
	if dir != null:
		for file_name: String in dir.get_files():
			if file_name.to_lower().begins_with(raw.get_file().get_basename().to_lower() + "."):
				var bytes := FileAccess.get_file_as_bytes(source_dir.path_join(file_name))
				var out := FileAccess.open(stage.path_join(file_name), FileAccess.WRITE)
				if out != null:
					out.store_buffer(bytes)
					out.close()
	var inf_path := stage.path_join(raw.get_file().get_basename() + ".inf")
	if not FileAccess.file_exists(inf_path):
		var inf := FileAccess.open(inf_path, FileAccess.WRITE)
		if inf != null:
			inf.store_string("[DESCRIPTION]\nmissionName = \"plgr\"\n")
			inf.close()
	return stage.path_join(raw.get_file())


func _find_tree_item_by_key(node: TreeItem, target_key: String) -> TreeItem:
	if node == null:
		return null
	var meta: Variant = node.get_metadata(0)
	if meta is Dictionary and String((meta as Dictionary).get("key", "")) == target_key:
		return node
	var child := node.get_first_child()
	while child != null:
		var hit := _find_tree_item_by_key(child, target_key)
		if hit != null:
			return hit
		child = child.get_next()
	return null


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass plgr_bzn scratch_dir")
		quit(2)
		return
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)
	var plgr := _stage_plgr(args[0], scratch)

	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("unified-layers.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame

	check(editor.open_map(plgr), "open plgr fixture in editor")
	for _i in 2:
		await process_frame
	var doc: Document = editor.document

	# 1. VRV Shape Non-Destructive Layer via TerrainCommands Keep as Layer
	editor.open_terrain_tools()
	editor.terrain_tools.operation.select(3) # VRV Rough +
	editor.terrain_tools.choose_operation(3)
	editor.terrain_tools.vrv_scope.select(0) # Around cursor
	editor.terrain_tools.vrv_strength.value = 60.0
	editor.terrain_tools.vrv_grain.value = 16.0
	editor.terrain_tools.vrv_seed.value = 7.0
	var vrv_uid: int = editor.terrain_tools.keep_as_shape_layer()
	check(vrv_uid > 0, "TerrainCommands.keep_as_shape_layer creates non-destructive VRV shape layer")
	check(doc.shape_layers.size() == 1 and ShapeLayers.is_vrv_layer(doc.shape_layers[0]), "stored shape layer has kind=vrv_shape")
	check(doc.has_preview() and doc.preview_owner == "shape_layer", "VRV shape layer composes into shape_layer preview")
	var vrv_export_1 := doc.export_heights()
	check(not vrv_export_1.is_empty(), "enabled VRV shape layer composes non-empty height deltas into export_heights()")
	check(doc.set_shape_layer_opacity(vrv_uid, 0.5), "set VRV shape layer opacity to 0.5")
	check(doc.set_shape_layer_blend(vrv_uid, "max"), "set VRV shape layer blend to max")
	check(doc.set_shape_layer_enabled(vrv_uid, false), "mute VRV shape layer")
	check(doc.export_heights().is_empty(), "muted VRV shape layer contributes zero export deltas")
	check(doc.set_shape_layer_enabled(vrv_uid, true), "re-enable VRV shape layer")
	doc.clear_shape_layer_preview()

	# Save BZMAG + Reopen + Native Export & Reimport verification
	var proj_path := scratch.path_join("vrv-layer.bzmag")
	var snap := Snapshots.new()
	check(snap.save_project(doc, proj_path), "save project with VRV shape layer: " + snap.error)
	var reopened := Document.new()
	check(reopened.open(proj_path), "reopen project with VRV shape layer: " + reopened.error)
	check(reopened.shape_layers.size() == 1 and ShapeLayers.is_vrv_layer(reopened.shape_layers[0]), "BZMAG round-trip preserves VRV shape layer")
	check(String(reopened.shape_layers[0].get("vrv_op", "")) == "rough_plus", "BZMAG round-trip preserves vrv_op")
	check(String(reopened.shape_layers[0].get("blend", "")) == "max", "BZMAG round-trip preserves blend")
	check(is_equal_approx(float(reopened.shape_layers[0].get("opacity", 0.0)), 0.5), "BZMAG round-trip preserves opacity")
	var exp_dir := scratch.path_join("vrv-native-export")
	check(snap.export_native(reopened, exp_dir), "native export with VRV shape layer succeeds and reimports cleanly: " + snap.error)
	var reimp := Package.new()
	check(reimp.open(exp_dir.path_join(reopened.package.bzn_name)), "independent Package.open reimports exported TER")
	var expected_h := reopened.export_heights()
	var sample_matched := 0
	for idx_v in expected_h:
		var idx := int(idx_v)
		if is_equal_approx(reimp.terrain.heights[idx], float(expected_h[idx_v])):
			sample_matched += 1
	check(sample_matched == expected_h.size() and sample_matched > 0, "all %d exported VRV shape height samples match reimported TER" % expected_h.size())

	# 2. Unified Scene Tree Hierarchy (Nested Object Logical Groups + Terrain Layers)
	var g_parent := doc.add_object_group("Base Defense")
	var g_child := doc.add_object_group("North Turrets")
	check(g_parent > 0 and g_child > 0, "create parent and child object logical groups")
	check(doc.set_object_group_parent(g_child, g_parent), "nest child logical group under parent")
	check(doc.set_object_group_visible(g_child, false), "mark child logical group hidden")
	if doc.object_count() >= 2:
		check(doc.set_objects_in_group(g_child, [0, 1]), "assign two objects to child group")
	var sc_idx := doc.add_sculpt_layer()
	var cl_idx := doc.add_color_layer()
	var sh_uid := doc.add_shader_layer("Slope Rock", ShaderGraph.make_default_graph())
	check(sc_idx >= 0 and cl_idx >= 0 and sh_uid > 0, "create sculpt, color, and shader layers")
	editor.scene_tree.rebuild()
	var tree_root: TreeItem = editor.scene_tree.tree.get_root()
	var p_item: TreeItem = _find_tree_item_by_key(tree_root, "object_logical_group:%d" % g_parent)
	var c_item: TreeItem = _find_tree_item_by_key(tree_root, "object_logical_group:%d" % g_child)
	check(p_item != null and c_item != null, "Scene Tree renders parent and child Object Logical Group nodes")
	check(c_item != null and c_item.get_parent() == p_item, "child Object Logical Group is nested directly under parent TreeItem")
	check(c_item != null and c_item.get_text(0).contains("[HIDDEN]"), "hidden Object Logical Group displays [HIDDEN] badge")
	check(_find_tree_item_by_key(tree_root, "shape_layer:%d" % vrv_uid) != null, "Scene Tree renders VRV Shape Layer under Terrain")
	check(_find_tree_item_by_key(tree_root, "shader_layer:%d" % sh_uid) != null, "Scene Tree renders Shader Layer under Terrain")
	check(_find_tree_item_by_key(tree_root, "sculpt_layers") != null, "Scene Tree renders Sculpt Layers branch under Terrain")
	check(_find_tree_item_by_key(tree_root, "color_layers") != null, "Scene Tree renders Color Layers branch under Terrain")
	# Clicking logical group selects its member objects
	editor._on_scene_tree_selected("object_logical_group", g_child)
	if doc.object_count() >= 2:
		check(editor.object_tool.selected_views.size() == 2, "selecting logical group selects all member objects")

	# 3. Cross-Domain Dependency-Safe Local Reversal
	var g_solo := doc.add_object_group("Temp Squad")
	check(doc.rename_object_group(g_solo, "Temp Squad Renamed"), "rename temp object group")
	var og_entries := doc.history_for_layer(g_solo, "layer_group", 20)
	check(og_entries.size() >= 2, "object group journal tracks add and rename entries")
	var og_add_id := int(og_entries[og_entries.size() - 1]["id"])
	var og_ren_id := int(og_entries[0]["id"])
	var og_blocked := doc.can_revert_history(og_add_id)
	check(not bool(og_blocked.get("ok", false)) and String(og_blocked.get("reason", "")).contains("depends"),
		"older object_group add refused because later rename depends on it")
	check(doc.revert_history_entry(og_ren_id), "newest object_group rename locally reverted via compensating head tx")
	check(String(doc.object_group_by_uid(g_solo).get("name", "")) == "Temp Squad", "object group name restored after local revert")
	doc.undo()
	check(String(doc.object_group_by_uid(g_solo).get("name", "")) == "Temp Squad Renamed", "global Undo reverses compensating object_group revert")

	# Shader layer local reversal
	check(doc.rename_shader_layer(sh_uid, "Slope Rock V2"), "rename shader layer")
	var sg_entries := doc.history_for_layer(sh_uid, "shader_layer", 20)
	check(sg_entries.size() >= 2, "shader layer journal records add and rename")
	check(not bool(doc.can_revert_history(int(sg_entries[sg_entries.size() - 1]["id"])).get("ok", false)),
		"older shader_layer add blocked by later rename")
	check(doc.revert_history_entry(int(sg_entries[0]["id"])), "newest shader_layer rename locally reverted")
	check(String(doc.shader_layer_by_uid(sh_uid).get("name", "")) == "Slope Rock", "shader layer name restored")

	# Sculpt & Color layer local reversal
	var sc_uid := int((doc.sculpt_layers[sc_idx] as Dictionary)["uid"])
	check(doc.rename_sculpt_layer(sc_idx, "Ridge Sculpt"), "rename sculpt layer")
	var sc_entries := doc.history_for_layer(sc_uid, "sculpt_layer", 20)
	check(sc_entries.size() >= 1 and doc.revert_history_entry(int(sc_entries[0]["id"])), "sculpt_layer rename locally reverted")
	check(String((doc.sculpt_layers[doc.sculpt_index_by_uid(sc_uid)] as Dictionary)["name"]) != "Ridge Sculpt", "sculpt layer name restored")

	var cl_uid := int((doc.color_layers[cl_idx] as Dictionary)["uid"])
	check(doc.rename_color_layer(cl_idx, "Moss Tint"), "rename color layer")
	var cl_entries := doc.history_for_layer(cl_uid, "color_layer", 20)
	check(cl_entries.size() >= 1 and doc.revert_history_entry(int(cl_entries[0]["id"])), "color_layer rename locally reverted")
	check(String((doc.color_layers[doc.color_index_by_uid(cl_uid)] as Dictionary)["name"]) != "Moss Tint", "color layer name restored")

	# 4. Honest Export Effects Report
	var preview_only_graph := {
		"schema": 1, "name": "Preview Only",
		"nodes": [
			ShaderGraph.make_node("n1", "ConstantColor", Vector2(0, 0), {"color": [0.9, 0.3, 0.7]}),
			ShaderGraph.make_node("n2", "OutputShaderPreview", Vector2(200, 0)),
		],
		"edges": [{"from": "n1", "from_port": 0, "to": "n2", "to_port": 0}],
	}
	var po_uid := doc.add_shader_layer("Preview Only", preview_only_graph)
	check(po_uid > 0, "add Tier-A preview-only shader layer")
	var rep := doc.export_effects_report()
	var saw_ter := false
	var saw_ed_groups := false
	var saw_ed_preview := false
	for row: Dictionary in rep:
		if String(row["domain"]) == "shape_layer" and String(row["classification"]) == "BAKED_TO_TER":
			saw_ter = true
		if String(row["domain"]) == "object_groups" and String(row["classification"]) == "EDITOR_ONLY":
			saw_ed_groups = true
		if String(row["domain"]) == "shader_layer" and int(row["uid"]) == po_uid and String(row["classification"]) == "EDITOR_ONLY":
			saw_ed_preview = true
	check(saw_ter, "export_effects_report classifies enabled shape layer as BAKED_TO_TER")
	check(saw_ed_groups, "export_effects_report classifies Object Logical Groups as EDITOR_ONLY")
	check(saw_ed_preview, "export_effects_report classifies Tier-A OutputShaderPreview shader as EDITOR_ONLY")
	var saw_node_layers := false
	for row: Dictionary in rep:
		if String(row["domain"]) == "node_layers" and String(row["classification"]) == "EDITOR_ONLY":
			saw_node_layers = true
	check(saw_node_layers, "export_effects_report declares unbaked procedural node layers EDITOR_ONLY")
	editor.layers_panel.refresh()
	check(editor.layers_panel.export_effects_label.text.contains("BAKED_TO_TER") and editor.layers_panel.export_effects_label.text.contains("EDITOR_ONLY"),
		"LayersPanel renders live Export Effects Report")

	# 5. 32-Layer Composition Performance Budget
	var perf_doc := Document.new()
	perf_doc.package = Package.new()
	var pt := Terrain.new()
	pt.decode(Terrain.create_flat(Vector2i(-128, -128), Vector2i(256, 256), 50.0, 0))
	perf_doc.package.terrain = pt
	perf_doc.package.granularity = 0.1
	perf_doc.base_heights = pt.heights.duplicate()
	var small_reg := Rect2i(100, 100, 32, 32)
	for k in 32:
		var u := perf_doc.add_vrv_shape_layer("rough_plus", {"strength": 20, "grain_m": 16, "softness": 50, "contrast": 25, "seed": k + 1, "symmetry": "none"}, small_reg, "L%d" % k)
		check(u > 0, "add perf layer %d" % k)
	var t0 := Time.get_ticks_msec()
	var composed_32 := perf_doc.export_heights()
	var dt := Time.get_ticks_msec() - t0
	check(not composed_32.is_empty() and dt < 2000, "32-layer composition completed cleanly in %d ms" % dt)

	# NS16 F (T-230): sculpt/color solo parity with shape solo. Solo is a
	# transient preview: invalid uid refuses, valid uid composes only that
	# layer into the preview, export still composes every enabled layer,
	# and sculpt Bake refuses while solo is active.
	check(doc.add_sculpt_layer() >= 0 and doc.add_sculpt_layer() >= 0,
		"NS16 F: two sculpt layers created for solo parity")
	var sculpt_uid_a: int = int((doc.sculpt_layers[0] as Dictionary)["uid"])
	check(not doc.set_sculpt_solo(999999), "NS16 F: solo of a missing sculpt layer refuses")
	check(doc.set_sculpt_solo(sculpt_uid_a), "NS16 F: sculpt solo engages")
	check(doc.set_active_sculpt_layer(0), "NS16 F: soloed sculpt layer activated for fixture deltas")
	check(doc.sculpt_dab(Vector2(64, 64), 16.0, 2.0, 0), "NS16 F: public sculpt dab commits fixture deltas")
	var solo_deltas: Dictionary = (doc.sculpt_layers[0] as Dictionary)["deltas"]
	check(not solo_deltas.is_empty(), "NS16 F: solo fixture stroke left real deltas (%d samples)" % solo_deltas.size())
	check(doc.sculpt_preview(), "NS16 F: sculpt solo preview composes")
	check(doc.preview_owner == "sculpt", "NS16 F: sculpt solo preview keeps sculpt ownership")
	check(not doc.bake_sculpt_layers(), "NS16 F: sculpt Bake refuses while solo is active")
	doc.clear_preview()
	check(doc.set_sculpt_solo(0), "NS16 F: sculpt solo exits")
	check(doc.add_color_layer() >= 0 and doc.add_color_layer() >= 0,
		"NS16 F: two color layers created for solo parity")
	var color_uid_a: int = int((doc.color_layers[0] as Dictionary)["uid"])
	check(not doc.set_color_solo(999999), "NS16 F: solo of a missing color layer refuses")
	check(doc.set_color_solo(color_uid_a), "NS16 F: color solo engages")
	check(doc.color_preview(), "NS16 F: color solo preview composes")
	check(doc.preview_owner == "color", "NS16 F: color solo preview keeps color ownership")
	check(doc.export_colors() is Dictionary,
		"NS16 F: export composition still runs while color solo is active")
	doc.clear_preview()
	check(doc.set_color_solo(0), "NS16 F: color solo exits")

	# NS17 Wave G (T-245): shader-layer solo parity. The document-level solo
	# was missing (only the studio's per-node Solo existed): invalid uid
	# refuses, valid uid engages, preview composition honors it while
	# export composition ignores it, and a shader-owned Bake refuses while
	# solo is active (the preview contains one layer; Bake consumes all).
	check(doc.add_shader_layer("NS17 Solo A", ShaderGraph.make_default_graph()) > 0
		and doc.add_shader_layer("NS17 Solo B", ShaderGraph.make_default_graph()) > 0,
		"NS17 G: two shader layers created for solo parity")
	var shader_uid_a: int = int((doc.shader_layers[0] as Dictionary)["uid"])
	check(not doc.set_shader_solo(999999), "NS17 G: solo of a missing shader layer refuses")
	check(doc.set_shader_solo(shader_uid_a), "NS17 G: shader solo engages")
	var solo_stack: Array = doc._shader_solo_stack()
	check(solo_stack.size() == 1 and int((solo_stack[0] as Dictionary)["uid"]) == shader_uid_a,
		"NS17 G: preview stack contains only the soloed shader layer")
	var export_stack_view: Dictionary = doc._compose_shader_layers(false)
	check(export_stack_view.has("heights"),
		"NS17 G: export composition still runs while shader solo is active")
	check(doc.set_shader_solo(0), "NS17 G: shader solo exits")
	check(doc._shader_solo_stack().size() == doc.shader_layers.size(),
		"NS17 G: exiting solo restores the full preview stack")

	# NS22 Wave E: shape group edits mark the editor dirty and local reversal
	# works in their own shape_group domain (never routed to object groups).
	editor.remember_saved_changes()
	check(not editor.has_unsaved_changes(), "clean baseline before shape group tests")
	var shape_group_uid := doc.add_shape_group("NS22 Group")
	check(shape_group_uid > 0, "add shape logical group")
	check(editor.has_unsaved_changes(), "creating a shape group marks the document dirty")
	check(doc.rename_shape_group(shape_group_uid, "NS22 Renamed"), "rename shape group")
	var group_entry := -1
	for item: Dictionary in doc.history_journal:
		if String(item.get("domain", "")) == "shape_group" and int(item.get("layer_uid", 0)) == shape_group_uid:
			group_entry = int(item.get("id", -1))
	check(group_entry > 0, "shape group rename recorded in its own local-reversal domain")
	check(doc.revert_history_entry(group_entry), "shape group rename can be locally reverted: " + doc.error)
	check(String(doc.shape_group_by_uid(shape_group_uid).get("name", "")) == "NS22 Group",
		"local reversal restores the previous shape group name")
	editor.remember_saved_changes()
	check(not editor.has_unsaved_changes(), "remembering saved changes clears shape group dirtiness")

	# NS22 Wave E: Layers panel shader controls (rename, opacity, reorder) wired
	# to the document mutation APIs.
	var ui_uid := int((doc.shader_layers[0] as Dictionary)["uid"])
	editor.layers_panel.refresh()
	editor.layers_panel.shader_list.select(0)
	editor.layers_panel.shader_name_edit.text = "NS22 Renamed Shader"
	editor.layers_panel._on_shader_rename()
	check(String(doc.shader_layer_by_uid(ui_uid).get("name", "")) == "NS22 Renamed Shader",
		"Layers panel renames the selected shader layer")
	editor.layers_panel._on_shader_opacity_changed(45.0)
	check(is_equal_approx(float(doc.shader_layer_by_uid(ui_uid).get("opacity", 1.0)), 0.45),
		"Layers panel sets shader layer opacity")
	var before_index := doc.shader_layer_index(ui_uid)
	editor.layers_panel._on_shader_move(1 if before_index == 0 else -1)
	var expected_index := 1 if before_index == 0 else before_index - 1
	check(doc.shader_layer_index(ui_uid) == expected_index, "Layers panel reorders the selected shader layer")

	# NS23 Wave D: sculpt/color/shader duplication (one Undo step, stable UID,
	# copied content) + solo UI parity + shape groups in the Scene Tree.
	doc.clear_preview()
	doc.clear_shape_layer_preview()
	var sculpt_count_before := doc.sculpt_layers.size()
	if sculpt_count_before == 0:
		doc.add_sculpt_layer()
		sculpt_count_before = doc.sculpt_layers.size()
	doc.set_active_sculpt_layer(0)
	doc.sculpt_dab(Vector2(64, 64), 16.0, 2.0, 0)
	var sculpt_src_uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	var sculpt_src_deltas: Dictionary = (doc.sculpt_layers[0] as Dictionary)["deltas"]
	var sculpt_dup_idx := doc.duplicate_sculpt_layer(0)
	check(sculpt_dup_idx == 1 and doc.sculpt_layers.size() == sculpt_count_before + 1,
		"NS23 D: sculpt duplicate inserts the copy after its source")
	check(int((doc.sculpt_layers[sculpt_dup_idx] as Dictionary)["uid"]) != sculpt_src_uid
		and (doc.sculpt_layers[sculpt_dup_idx] as Dictionary)["deltas"] == sculpt_src_deltas
		and not sculpt_src_deltas.is_empty(),
		"NS23 D: sculpt duplicate gets a new UID and copies %d deltas" % sculpt_src_deltas.size())
	check(String((doc.sculpt_layers[sculpt_dup_idx] as Dictionary)["name"]).ends_with(" copy"),
		"NS23 D: sculpt duplicate name marks the copy")
	check(doc.active_sculpt_uid == int((doc.sculpt_layers[sculpt_dup_idx] as Dictionary)["uid"]),
		"NS23 D: sculpt duplicate becomes active")
	doc.undo()
	check(doc.sculpt_layers.size() == sculpt_count_before, "NS23 D: undo removes the sculpt duplicate")
	doc.redo()
	check(doc.sculpt_layers.size() == sculpt_count_before + 1, "NS23 D: redo restores the sculpt duplicate")

	var color_count_before := doc.color_layers.size()
	if color_count_before == 0:
		doc.add_color_layer()
		color_count_before = doc.color_layers.size()
	doc.set_active_color_layer(0)
	doc.begin_color_stroke()
	doc.color_dab(Vector2(64, 64), 16.0, 0x3366cc)
	doc.end_color_stroke()
	var color_src_uid := int((doc.color_layers[0] as Dictionary)["uid"])
	var color_src_samples: Dictionary = (doc.color_layers[0] as Dictionary)["samples"]
	var color_dup_idx := doc.duplicate_color_layer(0)
	check(color_dup_idx == 1 and doc.color_layers.size() == color_count_before + 1,
		"NS23 D: color duplicate inserts the copy after its source")
	check(int((doc.color_layers[color_dup_idx] as Dictionary)["uid"]) != color_src_uid
		and (doc.color_layers[color_dup_idx] as Dictionary)["samples"] == color_src_samples
		and not color_src_samples.is_empty(),
		"NS23 D: color duplicate gets a new UID and copies %d samples" % color_src_samples.size())
	check(doc.active_color_uid == int((doc.color_layers[color_dup_idx] as Dictionary)["uid"]),
		"NS23 D: color duplicate becomes active")
	doc.undo()
	check(doc.color_layers.size() == color_count_before, "NS23 D: undo removes the color duplicate")
	doc.redo()
	check(doc.color_layers.size() == color_count_before + 1, "NS23 D: redo restores the color duplicate")

	var shader_count_before := doc.shader_layers.size()
	if shader_count_before == 0:
		doc.add_shader_layer("NS23 Shader Source", ShaderGraph.make_default_graph())
		shader_count_before = doc.shader_layers.size()
	var sh_src_uid := int((doc.shader_layers[0] as Dictionary)["uid"])
	var sh_src_graph := String(JSON.stringify(ShaderGraph.serialize_graph((doc.shader_layers[0] as Dictionary)["graph"])))
	var sh_dup_uid := doc.duplicate_shader_layer(sh_src_uid)
	check(sh_dup_uid > 0 and doc.shader_layers.size() == shader_count_before + 1,
		"NS23 D: shader duplicate inserts a new layer")
	var sh_dup_idx := doc.shader_layer_index(sh_dup_uid)
	check(sh_dup_idx == 1 and sh_dup_uid != sh_src_uid,
		"NS23 D: shader duplicate sits after its source with a fresh UID")
	check(String(JSON.stringify(ShaderGraph.serialize_graph((doc.shader_layers[sh_dup_idx] as Dictionary)["graph"]))) == sh_src_graph,
		"NS23 D: shader duplicate preserves the graph")
	doc.undo()
	check(doc.shader_layers.size() == shader_count_before and doc.shader_layer_index(sh_dup_uid) < 0,
		"NS23 D: undo removes the shader duplicate")
	doc.redo()
	check(doc.shader_layer_index(sh_dup_uid) >= 0, "NS23 D: redo restores the shader duplicate")

	# Layers panel UI: duplicate + solo toggles for each domain.
	editor.layers_panel.refresh()
	doc.set_active_sculpt_layer(0)
	editor.layers_panel._on_sculpt_duplicate()
	check(doc.sculpt_layers.size() == sculpt_count_before + 2,
		"NS23 D: Layers panel duplicates the active sculpt layer")
	doc.set_active_sculpt_layer(0)
	doc.clear_preview()
	var solo_sculpt_uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	editor.layers_panel._on_sculpt_solo_toggled(true)
	check(doc.sculpt_solo_uid == solo_sculpt_uid, "NS23 D: Layers panel solo engages for the active sculpt layer")
	check(doc.has_preview() and doc.preview_owner == "sculpt", "NS23 D: sculpt solo composes an owned preview")
	editor.layers_panel._on_sculpt_solo_toggled(false)
	check(doc.sculpt_solo_uid == 0, "NS23 D: Layers panel sculpt solo exits")
	doc.clear_preview()

	doc.set_active_color_layer(0)
	editor.layers_panel.refresh()
	editor.layers_panel._on_color_duplicate()
	check(doc.color_layers.size() == color_count_before + 2,
		"NS23 D: Layers panel duplicates the active color layer")
	doc.set_active_color_layer(0)
	var solo_color_uid := int((doc.color_layers[0] as Dictionary)["uid"])
	editor.layers_panel._on_color_solo_toggled(true)
	check(doc.color_solo_uid == solo_color_uid, "NS23 D: Layers panel solo engages for the active color layer")
	editor.layers_panel._on_color_solo_toggled(false)
	check(doc.color_solo_uid == 0, "NS23 D: Layers panel color solo exits")
	doc.clear_preview()

	editor.layers_panel.refresh()
	editor.layers_panel.shader_list.select(0)
	doc.clear_preview()
	var before_ui_shader_count := doc.shader_layers.size()
	editor.layers_panel._on_shader_duplicate()
	check(doc.shader_layers.size() == before_ui_shader_count + 1,
		"NS23 D: Layers panel duplicates the selected shader layer")
	editor.layers_panel.shader_list.select(1)
	editor.layers_panel._refresh_shader_and_export_report()
	check(editor.layers_panel._selected_shader_uid() == int((doc.shader_layers[1] as Dictionary)["uid"]),
		"NS23 D: shader list refresh preserves the selected row")

	# Shape groups rendered in the Scene Tree hierarchy.
	var tree_group := doc.add_shape_group("NS23 Scene Group")
	check(tree_group > 0, "NS23 D: create shape group for scene tree")
	var vrv_layer_uid := int((doc.shape_layers[0] as Dictionary)["uid"])
	check(doc.set_shape_layer_group(vrv_layer_uid, tree_group), "NS23 D: assign the shape layer to the group")
	editor.scene_tree.rebuild()
	var group_item := _find_tree_item_by_key(editor.scene_tree.tree.get_root(), "shape_group:%d" % tree_group)
	check(group_item != null, "NS23 D: shape group is rendered in the Scene Tree hierarchy")
	var member_item := _find_tree_item_by_key(editor.scene_tree.tree.get_root(),
		"shape_group_member:%d:%d" % [tree_group, vrv_layer_uid])
	check(member_item != null, "NS23 D: grouped shape layer is rendered under its group")

	# Persistence: duplicates survive save/reopen; solo stays transient.
	doc.clear_preview()
	doc.set_shader_solo(int((doc.shader_layers[0] as Dictionary)["uid"]))
	var dup_save := scratch.path_join("ns23-layers.bzmag")
	check(snap.save_project(doc, dup_save), "NS23 D: save project with duplicated layers: " + snap.error)
	var dup_reopen := Document.new()
	check(dup_reopen.open(dup_save), "NS23 D: reopen duplicated-layer project: " + dup_reopen.error)
	check(dup_reopen.sculpt_layers.size() == doc.sculpt_layers.size()
		and dup_reopen.color_layers.size() == doc.color_layers.size()
		and dup_reopen.shader_layers.size() == doc.shader_layers.size(),
		"NS23 D: reopen preserves duplicated sculpt/color/shader layer counts")
	check(dup_reopen.sculpt_solo_uid == 0 and dup_reopen.color_solo_uid == 0 and dup_reopen.shader_solo_uid == 0,
		"NS23 D: solo state is never persisted")
	# Review fix: removing a soloed layer clears the transient solo identity.
	doc.set_shader_solo(int((doc.shader_layers[0] as Dictionary)["uid"]))
	doc.remove_shader_layer(int((doc.shader_layers[0] as Dictionary)["uid"]))
	check(doc.shader_solo_uid == 0, "NS23 D: deleting the soloed shader layer clears shader solo")
	var solo_sculpt_layer_uid := int((doc.sculpt_layers[0] as Dictionary)["uid"])
	doc.set_sculpt_solo(solo_sculpt_layer_uid)
	doc.remove_sculpt_layer(0)
	check(doc.sculpt_solo_uid == 0, "NS23 D: deleting the soloed sculpt layer clears sculpt solo")

	print("Unified Non-Destructive Layers suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
