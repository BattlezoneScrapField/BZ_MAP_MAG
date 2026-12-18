extends SceneTree
## NS25 native GAME fixture generator.
## Creates a Stock 1192 Lua mission map, applies/bakes a Node Graph v2 layer,
## adds an enabled Tier-B Shader Graph layer, saves and reopens the .bzmag,
## exports the native folder with user assets, and copies the verified Stock
## LuaMission.dll beside the map so the same exported folder is portable across
## Stock, VRV and compatible custom mods without any asset profile.
## Usage: godot --headless --path app --script res://tests/ns25_native_fixture.gd -- <plgr.bzn> <work_dir> <game_dir> <vrv_dir>

const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const Graph := preload("res://nodes/height_graph.gd")
const NodeGraphV2 := preload("res://nodes/node_graph_v2.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4:
		printerr("FAIL: pass <plgr.bzn> <work_dir> <game_dir> <vrv_dir>")
		quit(2)
		return
	var plgr := String(args[0])
	var work := String(args[1])
	var game_dir := String(args[2])
	var vrv_dir := String(args[3])
	DirAccess.make_dir_recursive_absolute(work)
	var source_dir := work.path_join("ns25-source")
	var export_dir := work.path_join("ns25-exported")
	if DirAccess.dir_exists_absolute(source_dir):
		_remove_tree(source_dir)
	if DirAccess.dir_exists_absolute(export_dir):
		_remove_tree(export_dir)

	var writer := Snapshots.new()
	check(writer.create_native_flat_map(plgr, source_dir, 512, 100.0, "", {
		"mod_profile": "stock", "mission_profile": "lua", "configure_mission": true,
		"sync_mission_dll": true, "sanitize_stock_objects": true, "trim_showcase_objects": true,
	}), "flat Lua map created: " + writer.error)
	var bzn_path := source_dir.path_join(plgr.get_file())
	var doc := Document.new()
	check(doc.open(bzn_path), "flat map opens: " + doc.error)
	var terrain: Terrain = doc.package.terrain
	var dims := terrain.dimensions
	var origin := terrain.origin
	var focus := dims / 2
	var granularity: float = doc.package.granularity

	# 1. Node Graph v2: migrate the default stack to v2, evaluate a region and
	# bake it through the production document preview/bake path.
	var v1_layer := Graph.layer()
	var v2_layer := Graph.migrate_layer_to_v2(v1_layer)
	check(not v2_layer.is_empty() and Graph.is_v2_layer(v2_layer), "default layer migrates to valid Graph v2")
	var staged_layers: Array = [v2_layer]
	doc.layers = [v2_layer]
	doc.ensure_layer_uids()
	var staged_uids: Array[int] = doc.layer_uids.duplicate()
	var g := Graph.new()
	var surface := g.material_snapshot(staged_layers, terrain, focus, 256.0)
	var res: Dictionary = g.compute_channels(staged_layers, terrain.heights.duplicate(), dims, origin, focus, 256.0, granularity, surface)
	check(bool(res.get("ok", false)), "Graph v2 preview evaluates: " + String(res.get("error", "")))
	check(not (res.get("heights", {}) as Dictionary).is_empty(), "Graph v2 changes heights in the preview region")
	var preview_ok: bool = doc.show_preview(res["heights"], res["materials"], "node", true)
	check(preview_ok, "Graph v2 preview admitted: " + doc.error)
	check(doc.bake_preview(staged_layers, staged_uids, "node"), "Graph v2 Bake commits: " + doc.error)
	var v2_edits := doc.edits.size()
	check(v2_edits > 0, "Graph v2 bake committed at least one height edit (%d)" % v2_edits)

	# 2. Shader Graph: enabled Tier-B layer (Color + Height delta) is composed
	# into native TER on export and is applied across the full map.
	var shader_graph := {
		"schema": 1, "name": "NS25 Native Shader",
		"nodes": [
			ShaderGraph.make_node("col", "ConstantColor", Vector2(0, 0), {"color": [0.82, 0.24, 0.12]}),
			ShaderGraph.make_node("oc", "OutputColor", Vector2(220, 0)),
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 140), {"value": 1.25}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(220, 140), {"scale_m": 1.0}),
		],
		"edges": [
			{"from": "col", "from_port": 0, "to": "oc", "to_port": 0},
			{"from": "k", "from_port": 0, "to": "oh", "to_port": 0},
		],
	}
	var shader_uid: int = doc.add_shader_layer("NS25 Native Shader", shader_graph)
	check(shader_uid > 0, "Shader Graph layer added: " + doc.error)
	check(not doc.export_heights().is_empty() and not doc.export_colors().is_empty(), "Shader Graph produces native TER height and color outputs")

	# 3. Save and reopen the .bzmag project (relative source path inside map folder).
	var project_path := source_dir.path_join("ns25game.bzmag")
	check(writer.save_project(doc, project_path), "project saves: " + writer.error)
	var reopened := Document.new()
	check(reopened.open(project_path), "project reopens: " + reopened.error)
	check(reopened.edits.size() == v2_edits and reopened.shader_layers.size() == 1, "reopened project keeps v2 bake edits and Shader layer")

	# 4. Export native map with required assets into a standalone folder and add
	# the verified Stock LuaMission.dll runtime file beside the map (otherwise
	# VRV's mount order would pick the updated VSR LuaMission.dll).
	var registry := ModRegistry.new()
	registry.discover_installed(game_dir, vrv_dir)
	check(writer.export_native(reopened, export_dir, {
		"export_dependencies": true, "game_dir": game_dir, "vrv_dir": vrv_dir, "registry": registry,
	}), "native export with dependencies succeeds: " + writer.error)
	var stock_lua := game_dir.path_join("Missions/LuaMission.dll")
	check(FileAccess.file_exists(stock_lua), "Stock LuaMission.dll exists")
	check(DirAccess.copy_absolute(stock_lua, export_dir.path_join("LuaMission.dll")) == OK, "Stock LuaMission.dll copied beside exported map")
	var exported_bzn := export_dir.path_join(plgr.get_file())
	var verify := Package.new()
	check(verify.open(exported_bzn), "exported package reimports: " + verify.error)
	check(verify.terrain.heights != terrain.heights, "exported TER carries applied Node v2 + Shader edits")
	var corner := dims.x * dims.y - 1
	var base_height: float = doc.base_heights[corner]
	check(absf(verify.terrain.heights[corner] - (base_height + 1.25)) < 0.25,
		"far-corner Shader Graph height delta reached native TER (%.2f vs %.2f)" % [verify.terrain.heights[corner], base_height + 1.25])
	check(verify.terrain.material_value(Terrain.Layer.COLOR, corner) != terrain.source_material_value(Terrain.Layer.COLOR, corner),
		"far-corner Shader Graph RGB reached native TER")
	if failures == 0:
		print("NS25_NATIVE_BNZ=" + exported_bzn)
		print("NS25_NATIVE_PROJECT=" + project_path)
		print("NS25_NATIVE_EDITS=%d" % reopened.edits.size())
		print("NS25_NATIVE_FIXTURE: PASS")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _remove_tree(path: String) -> void:
	var handle := DirAccess.open(path)
	if handle == null:
		return
	for fname in handle.get_files():
		DirAccess.remove_absolute(path.path_join(fname))
	for sub in handle.get_directories():
		_remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)
