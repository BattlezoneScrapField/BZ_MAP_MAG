extends SceneTree
## Post-Roadmap Cross-Domain Shader Composition & Integrity Audit Suite (SAIHANDOFF-46 Waves B-E).
##
## Groups covered (Section 11):
##   Group A: Repeated Shader Live Preview idempotence, A/B/A, Live timer, Solo, material non-compounding, foreign preview refusal.
##   Group B: Stale Shader Bake refusal (Native->Editor-only, Invalid, Empty, Graph edit, Focus/Region, Layer UID, Document, Undo/Redo).
##   Group C: Cross-domain Color Layer + Shader Layer RGB composition, opacity/mask algebra, discrete OutputTile opacity policy.
##   Group D: Composed Sculpt+Shape height baseline for Shader inputs, Preview/Bake/Export parity, cache invalidation (Color/Material/Sculpt/Shape).
##   Group E: History, Undo/Redo, local reversal, BZMAG roundtrip.
##   Group F: Native TER export, independent Package.open reimport, exact quantized height/RGB/tile, terrain_oracle.exe decode, source untouched.
##
## Usage:
##   godot --headless --path app --script res://tests/shader_composition_audit.gd -- <plgr.bzn> <scratch_dir> [terrain_oracle_exe]

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const ColorLayers := preload("res://core/color_layers.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _make_flat_doc(w: int, h: int, fill_h: float = 100.0, fill_rgb: int = 0x000000, fill_tile: int = 1) -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	doc.package.granularity = 0.1
	doc.package.terrain_name = "audit.ter"
	var t := Terrain.new()
	t.decode(Terrain.create_flat(Vector2i(-w / 2, -h / 2), Vector2i(w, h), fill_h, fill_tile))
	doc.package.terrain = t
	doc.base_heights = t.heights.duplicate()
	# Set deterministic native vertex color if non-white requested via color_edits
	if fill_rgb != 0xffffff:
		for i in t.heights.size():
			t.color_edits[i] = fill_rgb
	return doc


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


func _height_delta_graph(scale_m: float, val: float = 1.0) -> Dictionary:
	return {
		"schema": 1,
		"name": "ConstDelta_%.1f" % scale_m,
		"nodes": [
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 0), {"value": val}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(220, 0), {"scale_m": scale_m}),
		],
		"edges": [
			{"from": "k", "from_port": 0, "to": "oh", "to_port": 0},
		],
	}


func _editor_only_graph() -> Dictionary:
	return {
		"schema": 1,
		"name": "EditorOnly",
		"nodes": [
			ShaderGraph.make_node("c", "ConstantColor", Vector2(0, 0), {"color": [1.0, 0.2, 0.8]}),
			ShaderGraph.make_node("p", "OutputShaderPreview", Vector2(220, 0)),
		],
		"edges": [
			{"from": "c", "from_port": 0, "to": "p", "to_port": 0},
		],
	}


func _empty_output_graph() -> Dictionary:
	return {
		"schema": 1,
		"name": "EmptyNoOutput",
		"nodes": [
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 0), {"value": 0.5}),
		],
		"edges": [],
	}


func _invalid_cycle_graph() -> Dictionary:
	return {
		"schema": 1,
		"name": "InvalidCycle",
		"nodes": [
			ShaderGraph.make_node("a", "Math", Vector2(0, 0), {"op": "add"}),
			ShaderGraph.make_node("b", "Math", Vector2(160, 0), {"op": "add"}),
		],
		"edges": [
			{"from": "a", "from_port": 0, "to": "b", "to_port": 0},
			{"from": "b", "from_port": 0, "to": "a", "to_port": 0},
		],
	}


func _solid_color_graph(r: float, g: float, b: float, mask_val: float = -1.0) -> Dictionary:
	var nodes: Array = [
		ShaderGraph.make_node("c", "ConstantColor", Vector2(0, 0), {"color": [r, g, b]}),
		ShaderGraph.make_node("oc", "OutputColor", Vector2(240, 0)),
	]
	var edges: Array = [
		{"from": "c", "from_port": 0, "to": "oc", "to_port": 0},
	]
	if mask_val >= 0.0:
		nodes.append(ShaderGraph.make_node("m", "MaskInput", Vector2(0, 120), {"value": mask_val}))
		edges.append({"from": "m", "from_port": 0, "to": "oc", "to_port": 1})
	return {"schema": 1, "name": "SolidColor", "nodes": nodes, "edges": edges}


func _solid_tile_graph(slot_hi: int, slot_lo: int = 0, selector: float = 1.0, mask_val: float = -1.0) -> Dictionary:
	var nodes: Array = [
		ShaderGraph.make_node("s", "ConstantFloat", Vector2(0, 0), {"value": selector}),
		ShaderGraph.make_node("ot", "OutputTile", Vector2(240, 0), {"slot_low": slot_lo, "slot_high": slot_hi, "threshold": 0.5}),
	]
	var edges: Array = [
		{"from": "s", "from_port": 0, "to": "ot", "to_port": 0},
	]
	if mask_val >= 0.0:
		nodes.append(ShaderGraph.make_node("m", "MaskInput", Vector2(0, 120), {"value": mask_val}))
		edges.append({"from": "m", "from_port": 0, "to": "ot", "to_port": 1})
	return {"schema": 1, "name": "SolidTile", "nodes": nodes, "edges": edges}


func _sha256_file(path: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass <plgr.bzn> <scratch_dir> [terrain_oracle_exe]")
		quit(2)
		return
	var plgr_raw := String(args[0])
	var scratch := String(args[1])
	var oracle_exe := String(args[2]) if args.size() >= 3 else ""
	DirAccess.make_dir_recursive_absolute(scratch)
	var plgr := _stage_plgr(plgr_raw, scratch)

	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("audit.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame

	# =========================================================================
	# GROUP A: Repeated Shader Live Preview Idempotence, A/B/A, Material & Foreign
	# =========================================================================
	var doc_a := _make_flat_doc(64, 64, 100.0, 0x000000, 1)
	var t_a := doc_a.package.terrain
	var studio: Control = editor.shader_studio
	studio.begin(doc_a, Vector2i(32, 32), -1)
	studio.eval_radius_m = 64.0
	studio.graph = _height_delta_graph(10.0)
	studio.rebuild_graph_ui()

	var center_idx := 32 * 64 + 32
	var undo_before_a := doc_a.undo_stack.size()
	var rev_before_a := doc_a.document_id_source_revision()

	var r1: Dictionary = studio.evaluate_and_preview()
	check(bool(r1.get("ok", false)), "GroupA: first Evaluate succeeds")
	var h_after_1 := t_a.heights[center_idx]
	var prev_before_1: Dictionary = doc_a.preview_before.duplicate()
	var prev_after_1: Dictionary = doc_a.preview_after.duplicate()
	check(is_equal_approx(h_after_1, 110.0), "GroupA: first Evaluate yields 110.0m (got %.2f)" % h_after_1)
	check(doc_a.preview_owner == "shader", "GroupA: preview_owner is 'shader'")

	# Second identical Evaluate MUST be idempotent (110m, NOT 120m!)
	var r2: Dictionary = studio.evaluate_and_preview()
	check(bool(r2.get("ok", false)), "GroupA: second Evaluate succeeds")
	var h_after_2 := t_a.heights[center_idx]
	check(is_equal_approx(h_after_2, 110.0), "GroupA: repeated Evaluate stays 110.0m, zero accumulation (got %.2f)" % h_after_2)
	check(doc_a.preview_before == prev_before_1, "GroupA: preview_before unchanged across repeated Evaluate")
	check(doc_a.preview_after == prev_after_1, "GroupA: preview_after unchanged across repeated Evaluate")
	check(doc_a.undo_stack.size() == undo_before_a, "GroupA: repeated preview creates zero Undo entries")
	check(doc_a.document_id_source_revision() == rev_before_a, "GroupA: source revision unchanged")

	# Third Evaluate STILL 110m
	studio.evaluate_and_preview()
	check(is_equal_approx(t_a.heights[center_idx], 110.0), "GroupA: third Evaluate stays 110.0m (got %.2f)" % t_a.heights[center_idx])

	# A/B/A oracle: scale 10 -> 20 -> 10
	studio.graph["nodes"][1]["params"]["scale_m"] = 20.0
	studio.evaluate_and_preview()
	check(is_equal_approx(t_a.heights[center_idx], 120.0), "GroupA A/B/A: scale 20 yields 120.0m (got %.2f)" % t_a.heights[center_idx])
	studio.graph["nodes"][1]["params"]["scale_m"] = 10.0
	studio.evaluate_and_preview()
	check(is_equal_approx(t_a.heights[center_idx], 110.0), "GroupA A/B/A: return to scale 10 yields exact 110.0m (got %.2f)" % t_a.heights[center_idx])
	check(doc_a.preview_after == prev_after_1, "GroupA A/B/A: full preview_after matches initial A exactly")

	# Masked OutputColor non-compounding: native black + 50% blue evaluated 3x stays 0x000080 (NOT 0x0000C0 -> 0x0000E0)
	studio.graph = _solid_color_graph(0.0, 0.0, 1.0, 0.5)
	studio.evaluate_and_preview()
	var col_1 := t_a.material_value(Terrain.Layer.COLOR, center_idx)
	studio.evaluate_and_preview()
	var col_2 := t_a.material_value(Terrain.Layer.COLOR, center_idx)
	studio.evaluate_and_preview()
	var col_3 := t_a.material_value(Terrain.Layer.COLOR, center_idx)
	check(col_1 == col_2 and col_2 == col_3 and absi((col_1 & 255) - 128) <= 1,
		"GroupA: masked OutputColor does not compound across 3 evaluations (0x%06X, 0x%06X, 0x%06X)" % [col_1, col_2, col_3])

	# Solo node mode does not corrupt height baseline or compound
	studio.graph = _height_delta_graph(10.0)
	studio.selected_node_id = "k"
	studio.solo_mode = true
	studio.evaluate_and_preview()
	studio.evaluate_and_preview()
	check(is_equal_approx(t_a.heights[center_idx], 110.0), "GroupA: Solo node preview does not accumulate height (got %.2f)" % t_a.heights[center_idx])
	studio.solo_mode = false

	# Owned cancellation restores exact 100.0m baseline
	doc_a.clear_preview()
	check(is_equal_approx(t_a.heights[center_idx], 100.0) and not doc_a.has_preview(),
		"GroupA: clearing owned preview restores exact 100.0m baseline")

	# Foreign preview refusal: foreign "slope" preview MUST NOT be overwritten by Shader Studio
	check(doc_a.show_preview({center_idx: 142.0}, {}, "slope"), "GroupA: establish foreign 'slope' preview")
	studio.graph = _height_delta_graph(10.0)
	studio.evaluate_and_preview()
	check(doc_a.preview_owner == "slope" and is_equal_approx(t_a.heights[center_idx], 142.0),
		"GroupA: foreign preview owner 'slope' and heights preserved untouched")
	doc_a.clear_preview()

	# =========================================================================
	# GROUP B: Stale Shader Bake Refusal & Exact Identity Binding
	# =========================================================================
	var doc_b := _make_flat_doc(64, 64, 100.0, 0x000000, 1)
	var t_b := doc_b.package.terrain
	studio.begin(doc_b, Vector2i(32, 32), -1)
	studio.eval_radius_m = 64.0

	# B1: Native Graph A -> Editor-only Graph B -> Evaluate -> Bake MUST REFUSE & ZERO MUTATION
	studio.graph = _height_delta_graph(10.0)
	studio.evaluate_and_preview()
	check(doc_b.has_preview() and doc_b.preview_owner == "shader", "GroupB: Graph A preview active")
	studio.graph = _editor_only_graph()
	studio.evaluate_and_preview()
	check(not doc_b.has_preview(), "GroupB: evaluating editor-only Graph B clears stale Graph A shader preview")
	var baked_b1: bool = studio.bake_to_native_ter()
	check(not baked_b1 and doc_b.edits.is_empty() and doc_b.undo_stack.is_empty() and is_equal_approx(t_b.heights[center_idx], 100.0),
		"GroupB: Bake refused after Native A -> Editor-only B (baked=%s edits=%d)" % [str(baked_b1), doc_b.edits.size()])

	# B2: Native Graph A -> Editor-only Graph B WITHOUT calling evaluate_and_preview -> Bake MUST REFUSE!
	studio.graph = _height_delta_graph(10.0)
	studio.evaluate_and_preview()
	studio.graph = _editor_only_graph()
	var baked_b2: bool = studio.bake_to_native_ter()
	check(not baked_b2 and doc_b.edits.is_empty() and doc_b.undo_stack.is_empty(),
		"GroupB: Bake refused when graph switched to Editor-only B without re-eval")

	# B3: Native Graph A -> Invalid Graph B (cycle) -> Evaluate & Bake MUST REFUSE!
	studio.graph = _height_delta_graph(10.0)
	studio.evaluate_and_preview()
	studio.graph = _invalid_cycle_graph()
	var inv_res: Dictionary = studio.evaluate_and_preview()
	check(not bool(inv_res.get("ok", true)), "GroupB: invalid cycle graph evaluation fails")
	var baked_b3: bool = studio.bake_to_native_ter()
	check(not baked_b3 and doc_b.edits.is_empty() and doc_b.undo_stack.is_empty(),
		"GroupB: Bake refused after invalid graph B (zero native mutation)")
	doc_b.clear_preview()

	# B4: Native Graph A -> Empty output graph -> Bake MUST REFUSE!
	studio.graph = _height_delta_graph(10.0)
	studio.evaluate_and_preview()
	studio.graph = _empty_output_graph()
	studio.evaluate_and_preview()
	var baked_b4: bool = studio.bake_to_native_ter()
	check(not baked_b4 and doc_b.edits.is_empty(),
		"GroupB: Bake refused after empty output graph (zero native mutation)")

	# B5: Graph edit after Preview (without re-evaluating) -> Bake MUST REFUSE stale Graph A!
	studio.graph = _height_delta_graph(10.0)
	studio.evaluate_and_preview()
	studio.graph["nodes"][1]["params"]["scale_m"] = 25.0 # mutated after Preview!
	var baked_b5_stale: bool = studio.bake_to_native_ter()
	check(not baked_b5_stale and doc_b.edits.is_empty(),
		"GroupB: Bake refuses stale Graph A preview after graph param edited without re-evaluation")
	# Now re-evaluate Graph C (+25m) -> Bake MUST commit +25m (not +10m!) in 1 Undo!
	studio.evaluate_and_preview()
	check(studio.bake_to_native_ter(), "GroupB: Bake succeeds after re-evaluating Graph C (+25m)")
	check(is_equal_approx(t_b.heights[center_idx], 125.0) and doc_b.undo_stack.size() == 1,
		"GroupB: Baked exact Graph C (+25m => 125.0m, got %.2f) in 1 Undo" % t_b.heights[center_idx])
	doc_b.undo()
	check(doc_b.edits.is_empty() and is_equal_approx(t_b.heights[center_idx], 100.0),
		"GroupB: 1 Undo restores exact 100.0m pre-bake state")

	# B6: Change focus/region after Preview -> Bake MUST REFUSE!
	studio.graph = _height_delta_graph(10.0)
	studio.evaluate_and_preview()
	studio.focus = Vector2i(20, 20)
	check(not studio.bake_to_native_ter() and doc_b.edits.is_empty(),
		"GroupB: Bake refuses after focus/region changed since Preview")
	doc_b.clear_preview()

	# B7: Change active_shader_layer_uid after Preview -> Bake MUST REFUSE!
	studio.focus = Vector2i(32, 32)
	studio.evaluate_and_preview()
	studio.active_shader_layer_uid = 99
	check(not studio.bake_to_native_ter() and doc_b.edits.is_empty(),
		"GroupB: Bake refuses after active_shader_layer_uid changed since Preview")
	studio.active_shader_layer_uid = -1
	doc_b.clear_preview()

	# B8: Change document after Preview -> Bake MUST REFUSE!
	studio.evaluate_and_preview()
	var doc_b_other := _make_flat_doc(64, 64, 100.0, 0x000000, 1)
	studio.document = doc_b_other
	check(not studio.bake_to_native_ter() and doc_b_other.edits.is_empty() and doc_b.edits.is_empty(),
		"GroupB: Bake refuses after document switched since Preview")
	studio.document = doc_b
	doc_b.clear_preview()

	# B9: Undo/Redo terrain change before Bake -> Bake MUST REFUSE!
	var idx_corner := 2 * 64 + 2
	doc_b.begin_stroke()
	doc_b.apply({idx_corner: 105.0}, true)
	doc_b.push_history({"before": {idx_corner: 100.0}, "after": {idx_corner: 105.0}, "materials": {}})
	doc_b.stroke_active = false
	studio.evaluate_and_preview()
	doc_b.undo() # clears preview or alters edit_revision
	check(not studio.bake_to_native_ter(), "GroupB: Bake refuses after Undo altered document state")
	doc_b.clear_preview()

	# =========================================================================
	# GROUP C: Cross-Domain Color Composition & Discrete Tile Policy
	# =========================================================================
	var doc_c := _make_flat_doc(32, 32, 100.0, 0x000000, 1)
	var sample_c := 10 * 32 + 10
	# Add full red Color Layer (0xFF0000)
	var cl1_idx := doc_c.add_color_layer()
	check(cl1_idx >= 0, "GroupC: add red Color Layer")
	doc_c.color_layers[cl1_idx]["samples"][sample_c] = {"rgb": 0xff0000, "coverage": 1.0}
	doc_c.color_revision += 1

	# Add blue Shader Layer (0x0000FF) at opacity 0.5
	var sh_blue_uid := doc_c.add_shader_layer("Blue50", _solid_color_graph(0.0, 0.0, 1.0))
	check(sh_blue_uid > 0, "GroupC: add blue Shader Layer")
	check(doc_c.set_shader_layer_opacity(sh_blue_uid, 0.5), "GroupC: set blue Shader opacity 0.5")

	var ec1 := doc_c.export_colors()
	var rgb_purple := int(ec1.get(sample_c, -1))
	check(rgb_purple == 0x800080,
		"GroupC: Native Black + Red ColorLayer + Blue Shader(0.5) => 0x800080 purple (got 0x%06X)" % rgb_purple)

	# Shader opacity 0.0 -> Red Color Layer preserved intact
	doc_c.set_shader_layer_opacity(sh_blue_uid, 0.0)
	check(int(doc_c.export_colors().get(sample_c, -1)) == 0xff0000,
		"GroupC: Shader opacity 0.0 preserves Red 0xFF0000 (got 0x%06X)" % int(doc_c.export_colors().get(sample_c, -1)))

	# Shader opacity 1.0 -> Blue replaces
	doc_c.set_shader_layer_opacity(sh_blue_uid, 1.0)
	check(int(doc_c.export_colors().get(sample_c, -1)) == 0x0000ff,
		"GroupC: Shader opacity 1.0 produces Blue 0x0000FF (got 0x%06X)" % int(doc_c.export_colors().get(sample_c, -1)))

	# Two Shader Layers stacked: Red ColorLayer + Blue(0.5) => 0x800080 + Green(0.5) => 0x408040
	doc_c.set_shader_layer_opacity(sh_blue_uid, 0.5)
	var sh_green_uid := doc_c.add_shader_layer("Green50", _solid_color_graph(0.0, 1.0, 0.0))
	doc_c.set_shader_layer_opacity(sh_green_uid, 0.5)
	var rgb_two_sh := int(doc_c.export_colors().get(sample_c, -1))
	check(rgb_two_sh == 0x408040,
		"GroupC: Red ColorLayer + Blue(0.5) + Green(0.5) => 0x408040 (got 0x%06X)" % rgb_two_sh)

	# Undo green layer -> back to 0x800080
	doc_c.undo() # undo opacity
	doc_c.undo() # undo add green
	check(int(doc_c.export_colors().get(sample_c, -1)) == 0x800080,
		"GroupC: Undo restores 0x800080 purple")

	# Two Color Layers (Red 100% + Green 50% => 0x808000) + Blue Shader(0.5) => 0x404080
	var cl2_idx := doc_c.add_color_layer()
	doc_c.color_layers[cl2_idx]["opacity"] = 0.5
	doc_c.color_layers[cl2_idx]["samples"][sample_c] = {"rgb": 0x00ff00, "coverage": 1.0}
	doc_c.color_revision += 1
	var rgb_two_cl := int(doc_c.export_colors().get(sample_c, -1))
	check(rgb_two_cl == 0x404080,
		"GroupC: Two ColorLayers (Red+Green50%% => 0x808000) + Blue Shader(0.5) => 0x404080 (got 0x%06X)" % rgb_two_cl)

	# Color Layer Mask (0.0 / 0.5 / 1.0) + Shader 0.5
	doc_c.remove_color_layer(cl2_idx)
	doc_c.color_layers[0]["mask"] = {"enabled": true, "default": 0.0, "samples": {sample_c: 0.5}}
	doc_c.color_revision += 1
	# Native black + Red*(mask 0.5) => 0x800000; + Blue*(0.5) => 0x400080
	var rgb_cl_mask := int(doc_c.export_colors().get(sample_c, -1))
	check(rgb_cl_mask == 0x400080,
		"GroupC: ColorLayer mask=0.5 (0x800000) + Blue Shader(0.5) => 0x400080 (got 0x%06X)" % rgb_cl_mask)
	doc_c.color_layers[0]["mask"] = null
	doc_c.color_revision += 1

	# Shader OutputColor mask=0.5 * Shader opacity=0.5 => effective alpha 0.25 over Red (0xFF0000) => (191, 0, 64) = 0xBF0040
	doc_c.update_shader_layer_graph(sh_blue_uid, _solid_color_graph(0.0, 0.0, 1.0, 0.5))
	var rgb_mask_op := int(doc_c.export_colors().get(sample_c, -1))
	check(rgb_mask_op == 0xbf0040,
		"GroupC: Red + Blue Shader(mask=0.5 * opacity=0.5 = 0.25) => 0xBF0040 (got 0x%06X)" % rgb_mask_op)
	# Shader OutputColor mask=0.0 => untouched Red 0xFF0000
	doc_c.update_shader_layer_graph(sh_blue_uid, _solid_color_graph(0.0, 0.0, 1.0, 0.0))
	check(int(doc_c.export_colors().get(sample_c, -1)) == 0xff0000,
		"GroupC: OutputColor mask=0.0 preserves Red 0xFF0000 (got 0x%06X)" % int(doc_c.export_colors().get(sample_c, -1)))

	# Discrete OutputTile opacity policy: opacity < 0.5 leaves tile untouched (slot 1); opacity >= 0.5 replaces atomically (slot 4)
	var blk0 := doc_c.package.terrain.block_at(Vector2i(10, 10))
	var sh_tile_uid := doc_c.add_shader_layer("TileDiscrete", _solid_tile_graph(4, 1, 1.0))
	doc_c.set_shader_layer_opacity(sh_tile_uid, 0.4)
	check(not doc_c.export_tiles().has(blk0),
		"GroupC: Discrete OutputTile with opacity 0.4 (<0.5) does NOT write/interpolate tile slot")
	doc_c.set_shader_layer_opacity(sh_tile_uid, 0.5)
	check(int(doc_c.export_tiles().get(blk0, -1)) == 4,
		"GroupC: Discrete OutputTile with opacity 0.5 (>=0.5) assigns exact discrete slot 4 (got %d)" % int(doc_c.export_tiles().get(blk0, -1)))

	# =========================================================================
	# GROUP D: Composed Height Baseline (Native + Sculpt + Shape -> Shader Input) & Cache Key
	# =========================================================================
	var doc_d := _make_flat_doc(64, 64, 100.0, 0x000000, 1)
	var raised_idx := 32 * 64 + 32
	var flat_idx := 4 * 64 + 4
	# Sculpt layer raises (32,32) by +20m => 120m
	var sc_idx := doc_d.add_sculpt_layer()
	check(sc_idx >= 0, "GroupD: add Sculpt layer")
	doc_d.sculpt_layers[sc_idx]["deltas"][raised_idx] = 20.0
	doc_d.sculpt_revision += 1

	# Add a real Slope Shape layer raising world (0,0) = sample (32,32) from 120m to 130m (+10m delta => 130m total!)
	var shape_params := {
		"start": Vector2(-32.0, 0.0),
		"end": Vector2(32.0, 0.0),
		"start_height": 130.0,
		"mode": "elevation",
		"target_height": 130.0,
		"angle_deg": 0.0,
		"width_m": 32.0,
		"falloff_m": 0.0,
		"profile": "flat",
		"amplitude_m": 10.0,
		"terrace_levels": 4,
	}
	var shape_batch := {"mode": "single", "count": 1, "spacing_m": 64.0, "mirror_x": false, "mirror_z": false}
	var sh_shape_uid := doc_d.add_shape_layer(shape_params, shape_batch, "PlateauShape")
	check(sh_shape_uid > 0, "GroupD: add real Slope Shape layer: " + doc_d.error)
	var pre_h := doc_d.export_heights()
	var expected_pre_shader_h := float(pre_h.get(raised_idx, 100.0))
	check(expected_pre_shader_h >= 129.0, "GroupD: Sculpt(+20m) + Shape(+10m) yields ~130.0m pre-shader baseline (got %.2f)" % expected_pre_shader_h)

	# Shader reads TerrainHeight -> HeightMask around expected_pre_shader_h -> OutputColor(green) + OutputHeightDelta(+5m)
	var g_hmask := {
		"schema": 1, "name": "HeightDriven",
		"nodes": [
			ShaderGraph.make_node("h", "TerrainHeight", Vector2(0, 0)),
			ShaderGraph.make_node("hm", "HeightMask", Vector2(180, 0), {"low": expected_pre_shader_h - 3.0, "high": expected_pre_shader_h + 3.0, "falloff": 1.0}),
			ShaderGraph.make_node("c", "ConstantColor", Vector2(180, 120), {"color": [0.0, 1.0, 0.0]}),
			ShaderGraph.make_node("oc", "OutputColor", Vector2(400, 0)),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(400, 140), {"scale_m": 5.0}),
		],
		"edges": [
			{"from": "h", "from_port": 0, "to": "hm", "to_port": 0},
			{"from": "c", "from_port": 0, "to": "oc", "to_port": 0},
			{"from": "hm", "from_port": 0, "to": "oc", "to_port": 1},
			{"from": "hm", "from_port": 0, "to": "oh", "to_port": 0},
		],
	}
	var sh_hmask_uid := doc_d.add_shader_layer("HeightDrivenShader", g_hmask)
	check(sh_hmask_uid > 0, "GroupD: add height-driven Shader layer")

	var exp_c_d := doc_d.export_colors()
	var exp_h_d := doc_d.export_heights()
	check(int(exp_c_d.get(raised_idx, -1)) == 0x00ff00,
		"GroupD: Shader TerrainHeight observes Sculpt+Shape height (%.1fm) -> green 0x00FF00 at raised sample (got 0x%06X)" % [expected_pre_shader_h, int(exp_c_d.get(raised_idx, -1))])
	check(int(exp_c_d.get(flat_idx, 0)) == 0x000000,
		"GroupD: Flat 100m sample outside HeightMask stays 0x000000 (got 0x%06X)" % int(exp_c_d.get(flat_idx, 0)))
	check(is_equal_approx(float(exp_h_d.get(raised_idx, 0.0)), expected_pre_shader_h + 5.0),
		"GroupD: export_heights composes Sculpt+Shape+Shader => %.1fm (got %.2f)" % [expected_pre_shader_h + 5.0, float(exp_h_d.get(raised_idx, 0.0))])
	check(doc_d.edits.is_empty(), "GroupD: export_heights/export_colors never mutate source doc.edits")

	# Preview & Bake parity with Sculpt+Shape active:
	# Preview evaluates TerrainHeight against composed Sculpt+Shape (130m), while Bake Native TER
	# writes the exact +5m shader delta onto committed native edits (100 -> 105m) with ZERO
	# double-counting of non-destructive Sculpt (+20m) or Shape layers!
	doc_d.remove_shader_layer(sh_hmask_uid) # bake directly from studio instead of layer
	studio.begin(doc_d, Vector2i(32, 32), -1)
	studio.eval_radius_m = 64.0
	studio.graph = g_hmask.duplicate(true)
	var prev_d_res: Dictionary = studio.evaluate_and_preview()
	check(bool(prev_d_res.get("ok", false)) and int((prev_d_res.get("colors", {}) as Dictionary).get(raised_idx, -1)) == 0x00ff00,
		"GroupD: ShaderGraphStudio Preview reads same composed Sculpt+Shape baseline")
	check(studio.bake_to_native_ter(), "GroupD: Bake height-driven shader commits cleanly")
	check(is_equal_approx(float(doc_d.edits.get(raised_idx, 0.0)), 105.0),
		"GroupD: Bake commits exact +5.0m native delta (105.0m) without double-counting Sculpt/Shape (got %.2f)" % float(doc_d.edits.get(raised_idx, 0.0)))
	# With absolute-elevation Shape layer muted, native(105m) + Sculpt(+20m) exports 125.0m (zero double-counting!)
	doc_d.set_shape_layer_enabled(sh_shape_uid, false)
	var after_bake_sculpt_h := float(doc_d.export_heights().get(raised_idx, 0.0))
	check(is_equal_approx(after_bake_sculpt_h, 125.0),
		"GroupD: Bake + Sculpt export equals 125.0m with zero double-counting (got %.2f)" % after_bake_sculpt_h)
	# With absolute-elevation Shape layer (130m plateau) active above Stage 1 edits, it honestly holds 130.0m
	doc_d.set_shape_layer_enabled(sh_shape_uid, true)
	check(is_equal_approx(float(doc_d.export_heights().get(raised_idx, 0.0)), 130.0),
		"GroupD: Unbaked absolute-elevation Shape layer (Stage 3) overrides Stage 1 native edits cleanly")

	# Cache invalidation when Color Layer changes under an existing Shader Layer!
	var doc_cache := _make_flat_doc(32, 32, 100.0, 0x000000, 1)
	var ci := 8 * 32 + 8
	doc_cache.add_color_layer()
	doc_cache.color_layers[0]["samples"][ci] = {"rgb": 0xff0000, "coverage": 1.0}
	doc_cache.color_revision += 1
	var csh := doc_cache.add_shader_layer("Tint50", _solid_color_graph(0.0, 0.0, 1.0))
	doc_cache.set_shader_layer_opacity(csh, 0.5)
	check(int(doc_cache.export_colors().get(ci, -1)) == 0x800080, "GroupD cache: initial red+blue50 => 0x800080")
	# Mutate Color Layer from Red to Yellow (0xFFFF00) -> cache MUST invalidate!
	doc_cache.color_layers[0]["samples"][ci] = {"rgb": 0xffff00, "coverage": 1.0}
	doc_cache.color_revision += 1
	var after_cl_edit := int(doc_cache.export_colors().get(ci, -1))
	check(after_cl_edit == 0x808080,
		"GroupD cache: Color Layer change invalidates shader compose cache (expected 0x808080, got 0x%06X)" % after_cl_edit)
	# Mutate native color_edits directly on an unlayered sample -> cache MUST invalidate!
	var ci2 := 4 * 32 + 4
	doc_cache.package.terrain.color_edits[ci2] = 0x00ff00
	var after_native_col := int(doc_cache.export_colors().get(ci2, -1))
	check(after_native_col == 0x008080,
		"GroupD cache: native color_edits change invalidates shader compose cache (expected 0x008080, got 0x%06X)" % after_native_col)

	# =========================================================================
	# GROUPS E & F: Real plgr.bzn BZMAG Roundtrip, Native TER Export, Reimport, terrain_oracle.exe & Source Preservation
	# =========================================================================
	var plgr_ter_src := plgr.get_basename() + ".ter"
	var src_ter_sha_before := _sha256_file(plgr_ter_src)
	check(editor.open_map(plgr), "GroupEF: open real staged Stock plgr.bzn")
	for _i in 2:
		await process_frame
	var doc_ef: Document = editor.document
	var ef_t := doc_ef.package.terrain
	var ef_idx := 16 * ef_t.dimensions.x + 16
	var ef_blk := ef_t.block_at(Vector2i(16, 16))
	var ef_base_h := doc_ef.base_heights[ef_idx]

	# Paint native black at ef_idx, add full red Color Layer, add +4.0m Sculpt, add Blue 50% + HeightDelta +2.5m + Tile 5 Shader Layer
	ef_t.set_material(Terrain.Layer.COLOR, ef_idx, 0x000000)
	var ef_cl := doc_ef.add_color_layer()
	check(ef_cl >= 0, "GroupEF: add color layer")
	doc_ef.color_layers[ef_cl]["samples"][ef_idx] = {"rgb": 0xff0000, "coverage": 1.0}
	doc_ef.color_revision += 1
	var ef_sc := doc_ef.add_sculpt_layer()
	check(ef_sc >= 0, "GroupEF: add sculpt layer")
	doc_ef.sculpt_layers[ef_sc]["deltas"][ef_idx] = 4.0
	doc_ef.sculpt_revision += 1
	var ef_sh_graph := {
		"schema": 1, "name": "AuditFullNative",
		"nodes": [
			ShaderGraph.make_node("c", "ConstantColor", Vector2(0, 0), {"color": [0.0, 0.0, 1.0]}),
			ShaderGraph.make_node("oc", "OutputColor", Vector2(240, 0)),
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 120), {"value": 1.0}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(240, 120), {"scale_m": 5.0}),
			ShaderGraph.make_node("ot", "OutputTile", Vector2(240, 240), {"slot_low": 1, "slot_high": 5, "threshold": 0.5}),
		],
		"edges": [
			{"from": "c", "from_port": 0, "to": "oc", "to_port": 0},
			{"from": "k", "from_port": 0, "to": "oh", "to_port": 0},
			{"from": "k", "from_port": 0, "to": "ot", "to_port": 0},
		],
	}
	var ef_sh := doc_ef.add_shader_layer("AuditBlueHalf", ef_sh_graph)
	doc_ef.set_shader_layer_opacity(ef_sh, 0.5) # +5.0 * 0.5 = +2.5m, blue 50% over red = 0x800080, tile = 5

	var snap := Snapshots.new()
	var bzmag_path := scratch.path_join("audit-compose.bzmag")
	check(snap.save_project(doc_ef, bzmag_path), "GroupEF: save BZMAG with Sculpt+Color+Shader: " + snap.error)
	var reopened := Document.new()
	check(reopened.open(bzmag_path), "GroupEF: reopen BZMAG: " + reopened.error)
	check(int(reopened.export_colors().get(ef_idx, -1)) == 0x800080,
		"GroupEF: reopened BZMAG preserves exact composed RGB 0x800080 (got 0x%06X)" % int(reopened.export_colors().get(ef_idx, -1)))
	var expected_ef_h := snappedf(ef_base_h + 4.0 + 2.5, reopened.package.granularity)
	check(is_equal_approx(float(reopened.export_heights().get(ef_idx, 0.0)), expected_ef_h),
		"GroupEF: reopened BZMAG preserves exact composed height %.2f (got %.2f)" % [expected_ef_h, float(reopened.export_heights().get(ef_idx, 0.0))])

	var exp_dir := scratch.path_join("audit-native-export")
	check(snap.export_native(reopened, exp_dir), "GroupEF: export native TER/BZN/WAT/SKY: " + snap.error)
	var reimp := Package.new()
	check(reimp.open(exp_dir.path_join(reopened.package.bzn_name)), "GroupEF: independent Package.open reimports exported native map")
	check(is_equal_approx(reimp.terrain.heights[ef_idx], expected_ef_h),
		"GroupEF: reimported TER height matches exact quantized %.2f (got %.2f)" % [expected_ef_h, reimp.terrain.heights[ef_idx]])
	var reimp_rgb := reimp.terrain.source_material_value(Terrain.Layer.COLOR, ef_idx)
	check(reimp_rgb == 0x800080,
		"GroupEF: reimported TER vertex RGB matches exact 0x800080 (got 0x%06X)" % reimp_rgb)
	var reimp_tile := reimp.terrain.source_material_value(Terrain.Layer.TILES, ef_blk) & 15
	check(reimp_tile == 5,
		"GroupEF: reimported TER base tile slot matches exact 5 (got %d)" % reimp_tile)
	check(_sha256_file(plgr_ter_src) == src_ter_sha_before,
		"GroupEF: original source plgr.ter SHA-256 completely unchanged")

	if not oracle_exe.is_empty() and FileAccess.file_exists(oracle_exe):
		var out_lines := []
		var ter_path := exp_dir.path_join(reopened.package.terrain_name)
		var rc := OS.execute(oracle_exe, [ter_path], out_lines, true)
		check(rc == 0, "GroupEF: independent terrain_oracle.exe decodes exported TER cleanly (rc=%d)" % rc)

	print("Shader Cross-Domain Composition Audit suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
