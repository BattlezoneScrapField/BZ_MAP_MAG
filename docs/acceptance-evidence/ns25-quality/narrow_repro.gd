extends SceneTree
## Narrow reproduction for NS25 defects: weight-only dirty tracking and Shader full-map bake.
## Usage: godot --headless --path app --script res://tests/ns25_narrow_repro.gd -- <brave.bzn> <scratch>

const EditorScene := preload("res://editor.tscn")
const ShaderGraph := preload("res://nodes/shader_graph.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)
	else:
		print("PASS: " + label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch>")
		quit(2)
		return
	var brave := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg := scratch.path_join("ns25-narrow-repro.cfg")
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)
	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)
	check(editor.open_map(brave), "fixture opens")
	await _settle(3)
	var doc = editor.document
	var idx: int = 200 * int(doc.package.terrain.dimensions.x) + 200
	check(not editor.has_unsaved_changes(), "fresh editor is clean")
	doc.package.terrain.weight_edits[3][idx] = 77
	check(editor.has_unsaved_changes(), "weight-only edit marks editor dirty")

	var terrain = doc.package.terrain
	var total_samples: int = terrain.heights.size()
	var shader_graph := {
		"schema": 1, "name": "NS25 Narrow FullMap",
		"nodes": [
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 0), {"value": 2.0}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(220, 0), {"scale_m": 1.0}),
		],
		"edges": [{"from": "k", "from_port": 0, "to": "oh", "to_port": 0}],
	}
	var uid: int = doc.add_shader_layer("NS25 Narrow FullMap", shader_graph)
	check(uid > 0, "add shader layer: " + doc.error)
	editor.open_shader_studio(uid)
	await _settle(2)
	var studio = editor.shader_studio
	studio.eval_radius_m = 64.0
	var preview_res: Dictionary = studio.evaluate_and_preview()
	check(bool(preview_res.get("ok", false)) and doc.has_preview(), "region shader preview evaluates")
	var preview_count: int = doc.preview_after.size()
	check(preview_count > 0 and preview_count < total_samples, "preview is smaller than full map (%d < %d)" % [preview_count, total_samples])
	check(studio.bake_to_native_ter(), "bake succeeds: " + doc.error)
	check(doc.edits.size() == total_samples, "bake edits every map sample (%d/%d)" % [doc.edits.size(), total_samples])
	var corner := 0
	check(doc.edits.has(corner) and is_equal_approx(float(doc.edits[corner]), (doc.base_heights[corner] + 2.0)), "far corner sample is included in full-map bake")
	editor.queue_free()
	await _settle(2)
	print("NS25_NARROW_REPRO: " + ("PASS" if failures == 0 else "FAIL"))
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
