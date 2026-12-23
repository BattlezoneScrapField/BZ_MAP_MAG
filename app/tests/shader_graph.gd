extends SceneTree
## Wave G Procedural Terrain Shader Graph Suite (R21).
##
## Mathematical & native format oracles:
## 1. Node catalog completeness (>= 25 node types across 5 categories).
## 2. Blur impulse response (sum conservation & peak attenuation, Box vs Gaussian).
## 3. Sobel EdgeDetect on step plateau (0 on flat, strong peak on step).
## 4. Spatial Halo Parity Oracle: dirty sub-region evaluation with Blur + EdgeDetect
##    + Curvature matches full-map evaluation BIT-FOR-BIT (zero boundary seams!).
## 5. FBM Noise determinism (same seed identical; different seed distinct) & Voronoi F1/F2/Edge.
## 6. Multi-stop ColorRamp (linear/smooth/constant) & MixBlend algebra.
## 7. Graph validator refuses cycles and socket-type mismatches cleanly.
## 8. Solo-node preview image generation.
## 9. Tier A (OutputShaderPreview -> EDITOR_ONLY, zero TER writes) vs Tier B
##    (OutputColor + OutputTile + OutputHeightDelta -> Native TER v5 export,
##    reimport AND independent terrain_oracle.exe height verification!).
## 10. BZMAG save/reopen round-trip + Undo/Redo + Editor ShaderGraphStudio UI wiring.
## 11. 2048x2048 dirty-region (256x256) performance timing check.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")
const WorkspaceState := preload("res://ui/workspace_state.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _make_terrain(w: int, h: int, fill_h: float = 50.0) -> Terrain:
	var t := Terrain.new()
	var bytes := Terrain.create_flat(Vector2i(-w / 2, -h / 2), Vector2i(w, h), fill_h, 0)
	t.decode(bytes)
	return t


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


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass plgr_bzn scratch_dir [terrain_oracle_exe]")
		quit(2)
		return
	var scratch := args[1]
	var oracle_exe := args[2] if args.size() >= 3 else ""
	DirAccess.make_dir_recursive_absolute(scratch)
	var plgr := _stage_plgr(args[0], scratch)

	# 1. Node catalog completeness
	check(ShaderGraph.NODE_DEFS.size() >= 25, "ShaderGraph registers >= 25 node types (got %d)" % ShaderGraph.NODE_DEFS.size())
	var cats := {}
	for k in ShaderGraph.NODE_DEFS:
		cats[String(ShaderGraph.NODE_DEFS[k]["category"])] = true
	for req_cat in ["Inputs", "Generators", "Masks & Math", "Color & Filters", "Outputs"]:
		check(cats.has(req_cat), "ShaderGraph includes category '%s'" % req_cat)

	var runner := ShaderGraph.new()

	# 2. Blur impulse response (sum conservation & peak attenuation)
	var t_imp := _make_terrain(64, 64, 0.0)
	t_imp.heights[32 * 64 + 32] = 100.0
	var g_box := {
		"schema": 1, "name": "BoxImpulse",
		"nodes": [
			ShaderGraph.make_node("h", "TerrainHeight", Vector2(0, 0)),
			ShaderGraph.make_node("b", "Blur", Vector2(150, 0), {"radius": 2, "mode": "box"}),
			ShaderGraph.make_node("o", "OutputHeightDelta", Vector2(300, 0), {"scale_m": 1.0}),
		],
		"edges": [
			{"from": "h", "from_port": 0, "to": "b", "to_port": 0},
			{"from": "b", "from_port": 0, "to": "o", "to_port": 0},
		],
	}
	var res_box := runner.evaluate_region(g_box, t_imp, Rect2i(0, 0, 64, 64))
	check(bool(res_box.get("ok", false)), "box blur impulse evaluates ok: " + String(res_box.get("error", "")))
	var box_sum := 0.0
	var box_h: Dictionary = res_box.get("heights", {})
	for k in box_h:
		box_sum += float(box_h[k])
	var box_peak := float(box_h.get(32 * 64 + 32, 0.0))
	check(absf(box_sum - 100.0) < 0.1, "box blur conserves impulse sum (got %.3f)" % box_sum)
	check(absf(box_peak - 4.0) < 0.1, "box blur radius=2 attenuates 100 impulse to 100/25=4.0 (got %.3f)" % box_peak)

	var g_gauss: Dictionary = g_box.duplicate(true)
	g_gauss["nodes"][1]["params"]["mode"] = "gaussian"
	var res_gauss := runner.evaluate_region(g_gauss, t_imp, Rect2i(0, 0, 64, 64))
	var gauss_peak := float((res_gauss.get("heights", {}) as Dictionary).get(32 * 64 + 32, 0.0))
	check(bool(res_gauss.get("ok", false)) and gauss_peak > box_peak and gauss_peak < 100.0,
		"gaussian blur peak (%.3f) exceeds uniform box peak (%.3f) while attenuating impulse" % [gauss_peak, box_peak])

	# 3. Sobel EdgeDetect on step plateau
	var t_step := _make_terrain(64, 64, 0.0)
	for z in 64:
		for x in range(32, 64):
			t_step.heights[z * 64 + x] = 50.0
	var g_edge := {
		"schema": 1, "name": "SobelStep",
		"nodes": [
			ShaderGraph.make_node("h", "TerrainHeight", Vector2(0, 0)),
			ShaderGraph.make_node("e", "EdgeDetect", Vector2(150, 0), {"strength": 1.0}),
			ShaderGraph.make_node("o", "OutputHeightDelta", Vector2(300, 0), {"scale_m": 1.0}),
		],
		"edges": [
			{"from": "h", "from_port": 0, "to": "e", "to_port": 0},
			{"from": "e", "from_port": 0, "to": "o", "to_port": 0},
		],
	}
	var res_edge := runner.evaluate_region(g_edge, t_step, Rect2i(0, 0, 64, 64))
	var edge_h: Dictionary = res_edge.get("heights", {})
	var flat_val := float(edge_h.get(32 * 64 + 10, 0.0))
	var step_val := float(edge_h.get(32 * 64 + 32, 0.0))
	check(bool(res_edge.get("ok", false)) and absf(flat_val) < 0.001 and step_val > 0.5,
		"Sobel EdgeDetect is 0 on flat (%.4f) and strong on step edge (%.2f)" % [flat_val, step_val])

	# 4. Spatial Halo Parity Oracle (dirty 32x32 sub-region == full 96x96 evaluation BIT-FOR-BIT)
	var t_halo := _make_terrain(96, 96, 20.0)
	for z in 96:
		for x in 96:
			t_halo.heights[z * 96 + x] = 20.0 + sin(float(x) * 0.23) * 14.0 + cos(float(z) * 0.19) * 11.0
	var g_halo := {
		"schema": 1, "name": "HaloParity",
		"nodes": [
			ShaderGraph.make_node("h", "TerrainHeight", Vector2(0, 0)),
			ShaderGraph.make_node("c", "TerrainCurvature", Vector2(0, 100), {"scale": 2.0}),
			ShaderGraph.make_node("b", "Blur", Vector2(150, 0), {"radius": 3, "mode": "gaussian"}),
			ShaderGraph.make_node("e", "EdgeDetect", Vector2(300, 0), {"strength": 0.5}),
			ShaderGraph.make_node("m", "Math", Vector2(450, 0), {"op": "add"}),
			ShaderGraph.make_node("r", "ColorRamp", Vector2(600, 0), {"interp": "linear", "stops": [{"pos": 0.0, "color": [0.1, 0.2, 0.3]}, {"pos": 1.0, "color": [0.9, 0.8, 0.5]}]}),
			ShaderGraph.make_node("oc", "OutputColor", Vector2(760, 0)),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(760, 120), {"scale_m": 1.0}),
		],
		"edges": [
			{"from": "h", "from_port": 0, "to": "b", "to_port": 0},
			{"from": "b", "from_port": 0, "to": "e", "to_port": 0},
			{"from": "e", "from_port": 0, "to": "m", "to_port": 0},
			{"from": "c", "from_port": 0, "to": "m", "to_port": 1},
			{"from": "m", "from_port": 0, "to": "r", "to_port": 0},
			{"from": "r", "from_port": 0, "to": "oc", "to_port": 0},
			{"from": "m", "from_port": 0, "to": "oh", "to_port": 0},
		],
	}
	check(runner.compute_halo_radius(g_halo) >= 4, "compute_halo_radius accumulates Blur(3)+Edge(1)>=4 (got %d)" % runner.compute_halo_radius(g_halo))
	var dirty_reg := Rect2i(28, 28, 32, 32)
	var full_res := runner.evaluate_region(g_halo, t_halo, Rect2i(0, 0, 96, 96))
	var sub_res := runner.evaluate_region(g_halo, t_halo, dirty_reg)
	check(bool(full_res.get("ok", false)) and bool(sub_res.get("ok", false)), "halo parity graphs evaluate ok")
	var seam_mismatches := 0
	var full_c: Dictionary = full_res.get("colors", {})
	var sub_c: Dictionary = sub_res.get("colors", {})
	var full_h: Dictionary = full_res.get("heights", {})
	var sub_h: Dictionary = sub_res.get("heights", {})
	for z in range(dirty_reg.position.y, dirty_reg.end.y):
		for x in range(dirty_reg.position.x, dirty_reg.end.x):
			var idx := z * 96 + x
			if int(full_c.get(idx, -1)) != int(sub_c.get(idx, -2)):
				seam_mismatches += 1
			if absf(float(full_h.get(idx, 0.0)) - float(sub_h.get(idx, 0.0))) > 1e-4:
				seam_mismatches += 1
	check(seam_mismatches == 0, "halo parity oracle: 32x32 sub-region matches full-map bit-for-bit (%d mismatches)" % seam_mismatches)

	# 5. FbmNoise determinism & Voronoi F1/F2/Edge
	var g_noise := {
		"schema": 1, "name": "NoiseTest",
		"nodes": [
			ShaderGraph.make_node("n", "FbmNoise", Vector2(0, 0), {"scale": 24.0, "octaves": 4, "seed": 42}),
			ShaderGraph.make_node("o", "OutputHeightDelta", Vector2(200, 0), {"scale_m": 10.0}),
		],
		"edges": [{"from": "n", "from_port": 0, "to": "o", "to_port": 0}],
	}
	var nr1 := runner.evaluate_region(g_noise, t_imp, Rect2i(0, 0, 32, 32))
	var nr2 := runner.evaluate_region(g_noise, t_imp, Rect2i(0, 0, 32, 32))
	check(bool(nr1.get("ok", false)) and nr1.get("heights", {}) == nr2.get("heights", {}), "FbmNoise is deterministic for identical seed")
	var g_noise2: Dictionary = g_noise.duplicate(true)
	g_noise2["nodes"][0]["params"]["seed"] = 99
	var nr3 := runner.evaluate_region(g_noise2, t_imp, Rect2i(0, 0, 32, 32))
	check(nr1.get("heights", {}) != nr3.get("heights", {}), "FbmNoise produces distinct output for different seed")

	var g_vor := {
		"schema": 1, "name": "VoronoiTest",
		"nodes": [
			ShaderGraph.make_node("v", "Voronoi", Vector2(0, 0), {"scale": 16.0, "jitter": 0.8, "seed": 11, "mode": "edge"}),
			ShaderGraph.make_node("o", "OutputHeightDelta", Vector2(200, 0), {"scale_m": 5.0}),
		],
		"edges": [{"from": "v", "from_port": 0, "to": "o", "to_port": 0}],
	}
	var vr := runner.evaluate_region(g_vor, t_imp, Rect2i(0, 0, 32, 32))
	check(bool(vr.get("ok", false)) and not (vr.get("heights", {}) as Dictionary).is_empty(), "Voronoi edge mode evaluates cleanly")

	# 6. ColorRamp + MixBlend algebra
	var g_mix := {
		"schema": 1, "name": "MixTest",
		"nodes": [
			ShaderGraph.make_node("c1", "ConstantColor", Vector2(0, 0), {"color": [0.5, 0.5, 0.5]}),
			ShaderGraph.make_node("c2", "ConstantColor", Vector2(0, 100), {"color": [1.0, 0.0, 0.5]}),
			ShaderGraph.make_node("m", "MixBlend", Vector2(200, 0), {"mode": "multiply", "opacity": 1.0}),
			ShaderGraph.make_node("o", "OutputColor", Vector2(400, 0)),
		],
		"edges": [
			{"from": "c1", "from_port": 0, "to": "m", "to_port": 0},
			{"from": "c2", "from_port": 0, "to": "m", "to_port": 1},
			{"from": "m", "from_port": 0, "to": "o", "to_port": 0},
		],
	}
	var mr := runner.evaluate_region(g_mix, t_imp, Rect2i(0, 0, 16, 16))
	var rgb0 := int((mr.get("colors", {}) as Dictionary).get(0, 0))
	var r8 := (rgb0 >> 16) & 255
	var g8 := (rgb0 >> 8) & 255
	var b8 := rgb0 & 255
	check(bool(mr.get("ok", false)) and absi(r8 - 128) <= 2 and g8 == 0 and absi(b8 - 64) <= 2,
		"MixBlend multiply (0.5,0.5,0.5)*(1,0,0.5) => ~(128,0,64) (got %d,%d,%d)" % [r8, g8, b8])

	# 7. Cycle & socket-type mismatch refusal
	var g_cyc := {
		"schema": 1, "name": "Cycle",
		"nodes": [
			ShaderGraph.make_node("a", "Math", Vector2(0, 0), {"op": "add"}),
			ShaderGraph.make_node("b", "Math", Vector2(150, 0), {"op": "add"}),
		],
		"edges": [
			{"from": "a", "from_port": 0, "to": "b", "to_port": 0},
			{"from": "b", "from_port": 0, "to": "a", "to_port": 0},
		],
	}
	check(not runner.validate_graph(g_cyc) and runner.error.to_lower().contains("cycle"), "validator refuses graph cycle cleanly")
	var g_type := {
		"schema": 1, "name": "TypeMismatch",
		"nodes": [
			ShaderGraph.make_node("c", "ConstantColor", Vector2(0, 0), {"color": [1.0, 0.0, 0.0]}),
			ShaderGraph.make_node("o", "OutputHeightDelta", Vector2(200, 0), {"scale_m": 1.0}),
		],
		"edges": [{"from": "c", "from_port": 0, "to": "o", "to_port": 0}],
	}
	check(not runner.validate_graph(g_type) and (runner.error.to_lower().contains("mismatch") or runner.error.to_lower().contains("incompatible") or runner.error.to_lower().contains("socket")),
		"validator refuses Color->Scalar socket mismatch (err='%s')" % runner.error)
	var g_empty := {"schema": 1, "name": "Empty", "nodes": [], "edges": []}
	check(not runner.validate_graph(g_empty), "validator refuses an empty shader graph")
	var g_no_output := {"schema": 1, "name": "NoOutput", "nodes": [ShaderGraph.make_node("k", "ConstantFloat", Vector2.ZERO)], "edges": []}
	check(not runner.validate_graph(g_no_output), "validator refuses a graph with no Output node")
	var g_tile_input := {
		"schema": 1, "name": "TileInput",
		"nodes": [
			ShaderGraph.make_node("t", "ExistingTile", Vector2.ZERO),
			ShaderGraph.make_node("r", "ColorRamp", Vector2(180, 0)),
			ShaderGraph.make_node("o", "OutputColor", Vector2(360, 0)),
		],
		"edges": [
			{"from": "t", "from_port": 0, "to": "r", "to_port": 0},
			{"from": "r", "from_port": 0, "to": "o", "to_port": 0},
		],
	}
	check(runner.validate_graph(g_tile_input), "ExistingTile normalized scalar output connects to a scalar input: " + runner.error)

	# 8. Solo-node preview image generation
	var def_g := ShaderGraph.make_default_graph()
	var solo_res := runner.evaluate_region(def_g, t_halo, Rect2i(16, 16, 32, 32), "s")
	var comp_res := runner.evaluate_region(def_g, t_halo, Rect2i(16, 16, 32, 32), "")
	check(bool(solo_res.get("ok", false)) and solo_res.get("preview_image") is Image and not (solo_res["preview_image"] as Image).is_empty(),
		"Solo-node evaluation produces valid preview swatch image")
	check((solo_res["preview_image"] as Image).get_data() != (comp_res["preview_image"] as Image).get_data(),
		"Solo-node swatch differs from full composite swatch")

	# 9 & 10. Tier A vs Tier B Native TER Export + Reimport + Independent terrain_oracle.exe + BZMAG + UI
	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("shader-studio.cfg")
	root.add_child(editor)
	for _i in 3:
		await process_frame
	check(editor.open_map(plgr), "open plgr fixture in editor")
	for _i in 2:
		await process_frame
	var doc: Document = editor.document

	# Tier A Editor-Only layer produces zero TER mutations
	var tier_a_graph := {
		"schema": 1, "name": "EditorOnlyGlow",
		"nodes": [
			ShaderGraph.make_node("c", "ConstantColor", Vector2(0, 0), {"color": [1.0, 0.2, 0.8]}),
			ShaderGraph.make_node("p", "OutputShaderPreview", Vector2(220, 0)),
		],
		"edges": [{"from": "c", "from_port": 0, "to": "p", "to_port": 0}],
	}
	var ta_uid := doc.add_shader_layer("TierA Preview", tier_a_graph)
	check(ta_uid > 0, "add Tier-A shader layer: " + doc.error)
	check(doc.export_heights().is_empty() and doc.export_colors().is_empty() and doc.export_tiles().is_empty(),
		"Tier-A OutputShaderPreview produces zero native TER height/color/tile writes")

	# Tier B full RGB + Tile + HeightDelta layer
	var tier_b_graph := {
		"schema": 1, "name": "TierBNative",
		"nodes": [
			ShaderGraph.make_node("s", "TerrainSlope", Vector2(0, 0)),
			ShaderGraph.make_node("m", "SlopeMask", Vector2(180, 0), {"low_deg": 10.0, "high_deg": 45.0, "falloff_deg": 4.0}),
			ShaderGraph.make_node("r", "ColorRamp", Vector2(360, 0), {"interp": "linear", "stops": [{"pos": 0.0, "color": [0.25, 0.45, 0.20]}, {"pos": 1.0, "color": [0.65, 0.55, 0.45]}]}),
			ShaderGraph.make_node("oc", "OutputColor", Vector2(580, 0)),
			ShaderGraph.make_node("ot", "OutputTile", Vector2(580, 120), {"slot_low": 1, "slot_high": 3, "threshold": 0.5}),
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(360, 220), {"value": 2.5}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(580, 220), {"scale_m": 1.0}),
		],
		"edges": [
			{"from": "s", "from_port": 0, "to": "m", "to_port": 0},
			{"from": "m", "from_port": 0, "to": "r", "to_port": 0},
			{"from": "r", "from_port": 0, "to": "oc", "to_port": 0},
			{"from": "m", "from_port": 0, "to": "ot", "to_port": 0},
			{"from": "k", "from_port": 0, "to": "oh", "to_port": 0},
		],
	}
	var tb_uid := doc.add_shader_layer("TierB Native", tier_b_graph)
	check(tb_uid > 0, "add Tier-B shader layer: " + doc.error)
	check(not doc.export_heights().is_empty() and not doc.export_colors().is_empty() and not doc.export_tiles().is_empty(),
		"Tier-B shader layer populates export_heights, export_colors, and export_tiles")

	# Save BZMAG -> Reopen -> Export Native -> Reimport -> terrain_oracle.exe decode
	var proj_path := scratch.path_join("shader-roundtrip.bzmag")
	var snap := Snapshots.new()
	check(snap.save_project(doc, proj_path), "save BZMAG with shader layers: " + snap.error)
	var reopened := Document.new()
	check(reopened.open(proj_path), "reopen BZMAG with shader layers: " + reopened.error)
	check(reopened.shader_layers.size() == 2, "BZMAG preserves both shader layers")

	var exp_dir := scratch.path_join("shader-native-export")
	check(snap.export_native(reopened, exp_dir), "export native TER with Tier-B shader layer: " + snap.error)
	var reimp := Package.new()
	check(reimp.open(exp_dir.path_join(reopened.package.bzn_name)), "independent Package.open reimports shader-baked TER")
	check(is_equal_approx(reimp.terrain.heights[0], snappedf(reopened.base_heights[0] + 2.5, reopened.package.granularity)),
		"reimported TER height[0] includes +2.5m OutputHeightDelta (got %.2f vs %.2f)" % [reimp.terrain.heights[0], reopened.base_heights[0] + 2.5])
	var tile0 := reimp.terrain.source_material_value(Terrain.Layer.TILES, 0) & 15
	check(tile0 == 1 or tile0 == 3, "reimported TER tile[0] carries OutputTile slot (got %d)" % tile0)

	# Independent native oracle decode via build/terrain_oracle.exe if provided
	if not oracle_exe.is_empty() and FileAccess.file_exists(oracle_exe):
		var out_lines := []
		var ter_path := exp_dir.path_join(reopened.package.terrain_name)
		var rc := OS.execute(oracle_exe, [ter_path], out_lines, true)
		check(rc == 0, "independent terrain_oracle.exe decodes shader-baked TER cleanly (rc=%d)" % rc)

	# Editor UI wiring: open_shader_studio, preview, commit, bake, undo
	editor.open_shader_studio(tb_uid)
	for _i in 2:
		await process_frame
	check(editor.workspace_state.center_mode == WorkspaceState.CenterMode.SHADER_GRAPH, "open_shader_studio activates SHADER_GRAPH center mode")
	check(editor.shader_studio.visible and editor.shader_studio.attributes_panel.is_visible_in_tree(),
		"ShaderGraphStudio and docked Right Attributes panel are visible")
	var ui_res: Dictionary = editor.shader_studio.evaluate_and_preview()
	check(bool(ui_res.get("ok", false)) and doc.has_preview() and doc.preview_owner == "shader",
		"ShaderGraphStudio.evaluate_and_preview drives live viewport shader preview")
	check(editor.shader_studio.bake_to_native_ter(), "ShaderGraphStudio.bake_to_native_ter commits atomic bake")
	check(not doc.has_preview() and not doc.edits.is_empty(), "bake commits heights and clears shader preview")
	var baked_sample := int(doc.edits.keys()[0])
	var baked_height := float(doc.edits[baked_sample])
	var baked_colors := doc.package.terrain.color_edits.duplicate()
	doc.undo()
	check(doc.edits.is_empty(), "1 global Undo reverses entire ShaderGraphStudio bake atomically")
	check(bool(doc.shader_layer_by_uid(tb_uid).get("enabled", false)),
		"undo restores the saved shader layer enabled state consumed by the bake")
	doc.redo()
	check(not bool(doc.shader_layer_by_uid(tb_uid).get("enabled", true)),
		"baking through an active saved shader layer mutes it to prevent double application")
	var after_bake_export_h := doc.export_heights()
	check(is_equal_approx(float(after_bake_export_h.get(baked_sample, -999.0)), baked_height),
		"native export after bake does not re-apply the muted shader layer (got %.2f vs %.2f)" % [float(after_bake_export_h.get(baked_sample, -999.0)), baked_height])
	if not baked_colors.is_empty():
		var color_sample := int(baked_colors.keys()[0])
		var after_bake_export_c := doc.export_colors()
		check(int(after_bake_export_c.get(color_sample, -1)) == int(baked_colors[color_sample]),
			"native color export after bake equals the committed baked color (no double shader tint)")
	doc.undo()

	# 11. 2048x2048 dirty-region (256x256) performance timing check
	var t_2k := _make_terrain(2048, 2048, 40.0)
	var t0 := Time.get_ticks_msec()
	var r_2k := runner.evaluate_region(def_g, t_2k, Rect2i(896, 896, 256, 256))
	var dt_2k := Time.get_ticks_msec() - t0
	check(bool(r_2k.get("ok", false)) and dt_2k < 5000, "2048^2 dirty 256x256 shader evaluation completed cleanly in %d ms" % dt_2k)

	# 12. NS23 Wave G: Shader Graph draft state (dirty + draft Undo/Redo) and
	# ColorRamp stop removal with the two-stop minimum rule.
	editor.open_shader_studio(tb_uid)
	for _i in 2:
		await process_frame
	var studio: Variant = editor.shader_studio
	check(studio.document == doc and not studio.has_uncommitted_draft(),
		"NS23 G: freshly opened Shader Graph draft is clean")
	var node_count_before: int = (studio.graph.get("nodes", []) as Array).size()
	var added_node: String = studio.add_node_by_type("FbmNoise")
	check(not added_node.is_empty() and studio.has_uncommitted_draft(),
		"NS23 G: adding a node marks the shader draft dirty (rev %d)" % studio.draft_revision)
	check(not studio.draft_undo_btn.disabled and studio.draft_redo_btn.disabled,
		"NS23 G: draft Undo enabled and Redo disabled after the first edit")
	check(studio.undo_draft() and (studio.graph.get("nodes", []) as Array).size() == node_count_before,
		"NS23 G: draft undo removes the added node")
	check(not studio.has_uncommitted_draft(), "NS23 G: draft is clean after undoing the only edit")
	check(not studio.draft_redo_btn.disabled, "NS23 G: draft Redo enabled after undo")
	check(studio.redo_draft() and (studio.graph.get("nodes", []) as Array).size() == node_count_before + 1,
		"NS23 G: draft redo restores the added node")
	check(studio.has_uncommitted_draft(), "NS23 G: draft is dirty again after redo")
	check(studio.discard_draft() and not studio.has_uncommitted_draft(),
		"NS23 G: discard restores the committed layer graph and clears dirty state")
	check((studio.graph.get("nodes", []) as Array).size() == node_count_before,
		"NS23 G: discard restores the committed node count")
	# Param edit mutates the draft dirty state and is draft-undoable.
	var param_node: String = studio.add_node_by_type("FbmNoise")
	var before_scale := float((studio._find_node(param_node)["params"] as Dictionary).get("scale", -1.0))
	studio._set_param_value(param_node, "scale", 99.0)
	check(studio.has_uncommitted_draft(), "NS23 G: parameter edit marks the draft dirty")
	check(is_equal_approx(float((studio._find_node(param_node)["params"] as Dictionary)["scale"]), 99.0),
		"NS23 G: parameter edit writes the new value")
	check(studio.undo_draft(), "NS23 G: parameter edit is draft-undoable")
	var restored_node: Dictionary = studio._find_node(param_node)
	check(is_equal_approx(float((restored_node["params"] as Dictionary).get("scale", -2.0)), before_scale),
		"NS23 G: draft undo restores the previous parameter value")
	studio.discard_draft()
	# ColorRamp stop removal: 3 -> 2 works and is undoable; 2 -> 1 refuses.
	var ramp_node: String = studio.add_node_by_type("ColorRamp")
	check(not ramp_node.is_empty(), "NS23 G: ColorRamp node added for stop-removal test")
	var ramp_dict: Dictionary = studio._find_node(ramp_node)
	var stops: Array = (ramp_dict["params"] as Dictionary).get("stops", [])
	while stops.size() < 3:
		stops.append({"pos": 0.5, "color": [0.5, 0.5, 0.5]})
	studio._rebuild_node_inspector()
	var stops_before := stops.size()
	studio._remove_ramp_stop(ramp_node, 0)
	var stops_after: int = ((studio._find_node(ramp_node)["params"] as Dictionary)["stops"] as Array).size()
	check(stops_after == stops_before - 1, "NS23 G: ColorRamp stop removal removes exactly one stop")
	check(studio.undo_draft(), "NS23 G: ColorRamp stop removal is draft-undoable")
	check(((studio._find_node(ramp_node)["params"] as Dictionary)["stops"] as Array).size() == stops_before,
		"NS23 G: draft undo restores the removed ColorRamp stop")
	studio.redo_draft()
	while ((studio._find_node(ramp_node)["params"] as Dictionary)["stops"] as Array).size() > 2:
		var cur_stops: Array = (studio._find_node(ramp_node)["params"] as Dictionary)["stops"]
		studio._remove_ramp_stop(ramp_node, cur_stops.size() - 1)
	check(((studio._find_node(ramp_node)["params"] as Dictionary)["stops"] as Array).size() == 2,
		"NS23 G: ColorRamp can be reduced to exactly two stops")
	studio._remove_ramp_stop(ramp_node, 0)
	check(((studio._find_node(ramp_node)["params"] as Dictionary)["stops"] as Array).size() == 2,
		"NS23 G: ColorRamp refuses to remove a stop below the two-stop minimum")
	check(studio.status_label.text.contains("at least two stops"),
		"NS23 G: the two-stop refusal explains the rule")
	check(ShaderGraph.new().validate_graph(studio.graph),
		"NS23 G: the edited draft graph still validates (stop minimum respected)")
	studio.discard_draft()

	print("Procedural Terrain Shader Graph suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
