extends SceneTree
## NS25 native export closure, portable project paths and full-map Shader bake oracle.
## Usage: godot --headless --path app --script res://tests/ns25_export.gd -- <plgr.bzn> <game_dir> <scratch> [vrv_dir]

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const AssetIndex := preload("res://core/asset_index.gd")
const ExportAssets := preload("res://core/export_assets.gd")
const ProjectPaths := preload("res://core/project_paths.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func _copy_tree(src: String, dst: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(dst) != OK:
		return false
	var handle := DirAccess.open(src)
	if handle == null:
		return false
	for fname in handle.get_files():
		if DirAccess.copy_absolute(src.path_join(fname), dst.path_join(fname)) != OK:
			return false
	for sub in handle.get_directories():
		if not _copy_tree(src.path_join(sub), dst.path_join(sub)):
			return false
	return true


func _write_bytes(path: String, data: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(data)
	f.close()
	return true


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("FAIL: pass <plgr.bzn> <game_dir> <scratch> [vrv_dir]")
		quit(2)
		return
	var plgr := String(args[0])
	var game_dir := String(args[1])
	var scratch := String(args[2])
	var vrv_dir := String(args[3]) if args.size() >= 4 else ""
	DirAccess.make_dir_recursive_absolute(scratch)

	# 1. Build a small native Stock map, then attach synthetic user assets.
	var writer := Snapshots.new()
	var map_dir := scratch.path_join("ns25-user-map")
	check(writer.create_native_flat_map(plgr, map_dir, 512, 100.0, "", {
		"mod_profile": "stock", "mission_profile": "blank", "configure_mission": true,
		"sanitize_stock_objects": true, "sync_mission_dll": true, "trim_showcase_objects": true,
	}), "flat Stock map created: " + writer.error)
	var bzn_path := map_dir.path_join(plgr.get_file())
	var doc := Document.new()
	check(doc.open(bzn_path), "flat map opens: " + doc.error)
	doc.set_base_object_odf(0, "ns25custom")
	check(doc.object_odf(0) == "ns25custom", "object 0 re-pointed at custom ODF")
	check(doc.set_mission_dll("ns25mission.dll"), "custom mission DLL selected")
	var user_files := {
		"ns25custom.odf": "[GameObjectClass]\nclassLabel = ns25base\nunitName = NS25 Test\nsound0 = ns25snd.wav\n",
		"ns25base.odf": "[GameObjectClass]\ngeometryName = ns25mesh\n",
		"ns25mesh.msh": "MSH2-DUMMY-NS25",
		"ns25mesh.material": "[Texture]\ndiffuse = ns25tex.dds\nnormal = ns25norm.tga\n",
		"ns25tex.dds": "DDS-DUMMY-NS25-TEX",
		"ns25norm.tga": "TGA-DUMMY-NS25-NORM",
		"ns25snd.wav": "RIFF-DUMMY-NS25-SOUND",
		"ns25mission.dll": "MZ-DUMMY-NS25-MISSION",
	}
	for fname in user_files:
		check(_write_bytes(map_dir.path_join(fname), String(user_files[fname]).to_utf8_buffer()), "write user asset " + fname)

	var registry := ModRegistry.new()
	registry.discover_installed(game_dir, vrv_dir)
	var plan := ExportAssets.plan(doc, registry, game_dir, vrv_dir)
	check(bool(plan.get("ok", false)), "asset closure plan succeeds: " + String(plan.get("error", "")))
	var planned: Dictionary = plan.get("files", {})
	for required in ["ns25custom.odf", "ns25base.odf", "ns25mesh.msh", "ns25mesh.material", "ns25tex.dds", "ns25norm.tga", "ns25snd.wav", "ns25mission.dll"]:
		check(planned.has(required), "asset closure includes " + required)

	var export_dir := scratch.path_join("ns25-exported")
	check(writer.export_native(doc, export_dir, {
		"export_dependencies": true, "game_dir": game_dir, "vrv_dir": vrv_dir, "registry": registry,
	}), "native export with dependency closure succeeds: " + writer.error)
	for required in user_files:
		var exported := export_dir.path_join(required)
		check(FileAccess.file_exists(exported), "exported folder contains " + required)
		if FileAccess.file_exists(exported):
			check(FileAccess.get_sha256(exported) == FileAccess.get_sha256(map_dir.path_join(required)), "exported asset hash matches " + required)
	# The exported folder alone resolves the user ODF closure (no asset profile).
	var only_export := AssetIndex.index_layered_roots([{"path": export_dir, "source": "map", "recurse": true, "volatile": true}])
	var dep := AssetIndex.inspect_odf_dependencies("ns25custom", only_export)
	var dep_mesh_norm := String(dep.get("meshPath", "")).replace("\\", "/").simplify_path()
	var export_dir_norm := export_dir.replace("\\", "/").simplify_path()
	check(bool(dep.get("found", false)) and dep_mesh_norm.begins_with(export_dir_norm), "exported folder resolves custom ODF and mesh standalone")
	check((dep.get("missingParents", []) as Array).is_empty() and (dep.get("requiredMissingTextures", []) as Array).is_empty() and (dep.get("missingSounds", []) as Array).is_empty(), "exported folder has no missing user dependencies")

	# 2. Portable .bzmag: relative source and asset profile survive folder relocation.
	var profile_path := map_dir.path_join("assets.json")
	check(_write_bytes(profile_path, "{\"folders\": []}".to_utf8_buffer()), "write local asset profile")
	doc.asset_profile = profile_path
	var project_path := map_dir.path_join("ns25portable.bzmag")
	check(writer.save_project(doc, project_path), "portable .bzmag saves: " + writer.error)
	var saved_text := FileAccess.get_file_as_string(project_path)
	var saved_data: Variant = JSON.parse_string(saved_text)
	check(saved_data is Dictionary, "saved project parses as JSON")
	if saved_data is Dictionary:
		check(String((saved_data as Dictionary).get("source", "")) == plgr.get_file(), "project stores relative source path")
		check(String((saved_data as Dictionary).get("assetProfile", "")) == "assets.json", "project stores relative asset profile")
		check(not saved_text.contains(scratch.replace("\\", "/")), "project JSON carries no absolute scratch path")
		check(not saved_text.contains(scratch.replace("/", "\\\\")), "project JSON carries no backslash absolute scratch path")
	var moved := scratch.path_join("ns25-moved")
	check(_copy_tree(map_dir, moved), "map+project folder copied to a new location")
	var reopened := Document.new()
	check(reopened.open(moved.path_join("ns25portable.bzmag")), "relocated .bzmag reopens: " + reopened.error)
	check(reopened.package.source_path.replace("\\", "/").simplify_path() == moved.path_join(plgr.get_file()).replace("\\", "/").simplify_path(), "relocated source resolves to moved map")
	check(reopened.asset_profile.replace("\\", "/").simplify_path() == moved.path_join("assets.json").replace("\\", "/").simplify_path(), "relocated asset profile resolves next to project")
	# A missing or malformed linked asset profile must surface as an unavailable root, not disappear silently.
	var saved_linked_profile := reopened.asset_profile
	var missing_profile := scratch.path_join("missing-asset-profile.json")
	reopened.asset_profile = missing_profile
	var missing_env := registry.resolve_content_environment(reopened, game_dir, vrv_dir)
	var missing_listed := false
	for missing_root in missing_env.get("unavailableRoots", []):
		if String(missing_root).replace("\\", "/").simplify_path() == missing_profile.replace("\\", "/").simplify_path():
			missing_listed = true
	check(missing_listed and not bool(missing_env.get("dependenciesComplete", true)),
		"missing linked asset profile is reported as an unavailable root")
	var malformed_profile := scratch.path_join("malformed-asset-profile.json")
	check(_write_bytes(malformed_profile, "{not valid json".to_utf8_buffer()), "write malformed asset profile")
	reopened.asset_profile = malformed_profile
	var malformed_env := registry.resolve_content_environment(reopened, game_dir, vrv_dir)
	var malformed_listed := false
	for malformed_root in malformed_env.get("unavailableRoots", []):
		if String(malformed_root).replace("\\", "/").simplify_path() == malformed_profile.replace("\\", "/").simplify_path():
			malformed_listed = true
	check(malformed_listed and not bool(malformed_env.get("dependenciesComplete", true)),
		"malformed linked asset profile is reported as an unavailable root")
	reopened.asset_profile = saved_linked_profile
	var moved_export := scratch.path_join("ns25-moved-export")
	var moved_writer := Snapshots.new()
	check(moved_writer.export_native(reopened, moved_export, {
		"export_dependencies": true, "game_dir": game_dir, "vrv_dir": vrv_dir, "registry": registry,
	}), "relocated document exports natively with dependency closure: " + moved_writer.error)
	for required in ["ns25custom.odf", "ns25base.odf", "ns25mesh.msh", "ns25mesh.material", "ns25tex.dds", "ns25norm.tga", "ns25snd.wav", "ns25mission.dll"]:
		check(FileAccess.file_exists(moved_export.path_join(required)), "relocated export includes " + required)
	# Offline export without a configured game directory stays available and warns.
	var offline_export := scratch.path_join("ns25-offline-export")
	var offline_writer := Snapshots.new()
	var offline_doc := Document.new()
	check(offline_doc.open(bzn_path), "offline fixture opens")
	check(offline_writer.export_native(offline_doc, offline_export, {
		"export_dependencies": true, "game_dir": "", "vrv_dir": "", "registry": ModRegistry.new(),
		"require_stock_resolution": false,
	}), "offline export without game dir remains available: " + offline_writer.error)

	# Legacy absolute source still opens.
	var legacy := FileAccess.get_file_as_string(project_path).replace("\"source\":\"" + plgr.get_file() + "\"", "\"source\":\"" + map_dir.path_join(plgr.get_file()).replace("\\", "/") + "\"")
	check(legacy.contains("\"source\":\"" + map_dir.path_join(plgr.get_file()).replace("\\", "/")), "legacy absolute source fixture constructed")
	var legacy_path := scratch.path_join("legacy-absolute.bzmag")
	check(_write_bytes(legacy_path, legacy.to_utf8_buffer()), "write legacy project")
	check(Document.new().open(legacy_path), "legacy absolute-source project still opens")

	# 2b. A user ODF with a missing parent/mesh is told, and the map still gets out.
	var broken_dir := scratch.path_join("ns25-broken")
	check(writer.create_native_flat_map(plgr, broken_dir, 512, 100.0, "", {
		"mod_profile": "stock", "mission_profile": "blank", "configure_mission": true,
		"sanitize_stock_objects": true, "sync_mission_dll": true, "trim_showcase_objects": true,
	}), "broken-closure fixture created: " + writer.error)
	var broken_doc := Document.new()
	check(broken_doc.open(broken_dir.path_join(plgr.get_file())), "broken-closure fixture opens")
	broken_doc.set_base_object_odf(0, "ns25broken")
	check(_write_bytes(broken_dir.path_join("ns25broken.odf"), "[GameObjectClass]
classLabel = ns25ghostparent
geometryName = ns25ghostmesh
".to_utf8_buffer()), "write broken user ODF")
	var broken_plan := ExportAssets.plan(broken_doc, registry, game_dir, vrv_dir)
	check(bool(broken_plan.get("ok", false)) and "ns25ghost" in "\n".join(broken_plan["warnings"]), "closure tells of a missing parent/mesh of a user ODF: " + "; ".join((broken_plan["warnings"] as Array).slice(0, 3)))

	# 3. Shader Graph Bake evaluates the full map, not only the preview region.
	root.size = Vector2i(1280, 720)
	var cfg := scratch.path_join("ns25-export.cfg")
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	check(editor.open_map(moved_export.path_join(plgr.get_file())), "editor opens fresh export for shader test")
	await _settle(3)
	var edoc: Document = editor.document
	var terrain: Terrain = edoc.package.terrain
	var total_samples := terrain.heights.size()
	var shader_graph := {
		"schema": 1, "name": "NS25 FullMap",
		"nodes": [
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 0), {"value": 2.0}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(220, 0), {"scale_m": 1.0}),
		],
		"edges": [{"from": "k", "from_port": 0, "to": "oh", "to_port": 0}],
	}
	var uid := edoc.add_shader_layer("NS25 FullMap", shader_graph)
	check(uid > 0, "add shader layer: " + edoc.error)
	editor.open_shader_studio(uid)
	await _settle(2)
	var studio = editor.shader_studio
	studio.eval_radius_m = 64.0
	var preview_res: Dictionary = studio.evaluate_and_preview()
	check(bool(preview_res.get("ok", false)) and edoc.has_preview(), "region shader preview evaluates")
	var preview_count := edoc.preview_after.size()
	check(preview_count > 0 and preview_count < total_samples, "preview is smaller than the full map (%d < %d)" % [preview_count, total_samples])
	check(studio.bake_to_native_ter(), "full-map shader bake succeeds: " + edoc.error)
	check(edoc.edits.size() == total_samples, "shader bake edits every map sample (%d/%d)" % [edoc.edits.size(), total_samples])
	var corner := 0
	check(edoc.edits.has(corner) and is_equal_approx(float(edoc.edits[corner]), (edoc.base_heights[corner] + 2.0)), "far corner sample is included in full-map shader bake")
	var shader_export := scratch.path_join("ns25-shader-export")
	var shader_writer := Snapshots.new()
	check(shader_writer.export_native(edoc, shader_export), "shader-baked map exports: " + shader_writer.error)
	var reimp := Package.new()
	check(reimp.open(shader_export.path_join(plgr.get_file())), "shader-baked TER reimports")
	check(reimp.terrain.heights == edoc.package.terrain.heights, "reimported TER equals full-map baked heights")
	editor.queue_free()
	await _settle(2)

	# 3b. Owned-preview in-place admission (optimized sparse diff path): partial
	# regions must restore removed samples/materials and reject invalid input
	# without mutating the document.
	var pdoc := Document.new()
	check(pdoc.open(moved_export.path_join(plgr.get_file())), "preview edge fixture opens")
	if pdoc.package != null and pdoc.package.terrain != null:
		var pterrain: Terrain = pdoc.package.terrain
		var pbase := pterrain.heights.duplicate()
		var i0 := 100
		var i1 := 101
		check(pdoc.show_preview({i0: pbase[i0] + 1.0, i1: pbase[i1] + 2.0}, {Terrain.Layer.COLOR: {i0: 0x112233, i1: 0x445566}}, "shader", true),
			"owned preview initial admission")
		check(is_equal_approx(pterrain.heights[i0], pbase[i0] + 1.0) and is_equal_approx(pterrain.heights[i1], pbase[i1] + 2.0),
			"owned preview applies changed heights")
		check(int((pterrain.material_previews[Terrain.Layer.COLOR] as Dictionary)[i0]) == 0x112233,
			"owned preview applies color material")
		check(pdoc.show_preview({i0: pbase[i0] + 3.0}, {Terrain.Layer.COLOR: {i0: 0x778899}}, "shader", true),
			"owned preview shrinking admission")
		check(is_equal_approx(pterrain.heights[i0], pbase[i0] + 3.0), "owned preview updates retained height")
		check(is_equal_approx(pterrain.heights[i1], pbase[i1]), "owned preview restores removed height")
		check((pterrain.material_previews[Terrain.Layer.COLOR] as Dictionary).size() == 1
			and int((pterrain.material_previews[Terrain.Layer.COLOR] as Dictionary)[i0]) == 0x778899,
			"owned preview restores removed material and keeps retained color")
		check(pdoc.preview_after.size() == 1 and pdoc.preview_after.has(i0), "owned preview sparse state matches retained region")
		check(not pdoc.show_preview({i0: pbase[i0] + 4.0, 99999999: 1.0}, {}, "shader", true),
			"owned preview rejects invalid index atomically")
		check(is_equal_approx(pterrain.heights[i0], pbase[i0] + 3.0), "owned preview rejection leaves heights unchanged")
		check(pdoc.show_preview({}, {}, "shader", true), "owned preview empty admission")
		check(is_equal_approx(pterrain.heights[i0], pbase[i0]) and is_equal_approx(pterrain.heights[i1], pbase[i1]),
			"owned preview empty admission restores committed heights")
		check((pterrain.material_previews.get(Terrain.Layer.COLOR, {}) as Dictionary).is_empty(),
			"owned preview empty admission restores committed materials")
		pdoc.clear_preview()
		check(pterrain.heights == pbase, "preview clear restores exact baseline heights")

	if failures == 0:
		print("NS25_EXPORT: PASS")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
