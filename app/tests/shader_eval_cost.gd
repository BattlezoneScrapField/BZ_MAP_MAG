extends SceneTree
## NS24 F91-07 / certification P1 benchmark (not a verdict stage):
## ShaderGraphStudio.evaluate_and_preview phase profile across evaluation radii
## on the real reference terrain fixture, with 9 distinct changing inputs per
## radius (Color + Tile + native HeightDelta outputs) and median/p95 statistics.
## Prints one PHASE line per radius; used as performance evidence.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func _median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return float(sorted[sorted.size() / 2])


func _p95(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var index := clampi(int(ceil(float(sorted.size()) * 0.95)) - 1, 0, sorted.size() - 1)
	return float(sorted[index])


func _find_node(graph: Dictionary, node_id: String) -> Dictionary:
	for n_v in graph.get("nodes", []):
		if n_v is Dictionary and String((n_v as Dictionary).get("id", "")) == node_id:
			return n_v as Dictionary
	return {}


func _set_sample(graph: Dictionary, sample_index: int) -> void:
	# Mutate real node parameters between samples so every admission carries a
	# changed preview instead of replaying an identical cached result.
	var rock := _find_node(graph, "rock")
	if not rock.is_empty():
		(rock["params"] as Dictionary)["color"] = [
			0.36 + 0.015 * float(sample_index), 0.31 + 0.01 * float(sample_index), 0.28]
	var height_node := _find_node(graph, "ns25_height_value")
	if not height_node.is_empty():
		(height_node["params"] as Dictionary)["value"] = 0.5 + 0.25 * float(sample_index)


func _ensure_height_output(graph: Dictionary) -> bool:
	if _find_node(graph, "ns25_height_value").is_empty():
		(graph["nodes"] as Array).append(
			ShaderGraph.make_node("ns25_height_value", "ConstantFloat", Vector2(440, 330), {"value": 0.5}))
		(graph["nodes"] as Array).append(
			ShaderGraph.make_node("ns25_height_out", "OutputHeightDelta", Vector2(880, 330), {"scale_m": 1.0}))
		(graph["edges"] as Array).append(
			{"from": "ns25_height_value", "from_port": 0, "to": "ns25_height_out", "to_port": 0})
	return not _find_node(graph, "ns25_height_out").is_empty()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <fixture.bzn> <scratch_dir>")
		quit(1)
		return
	var fixture := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	root.size = Vector2i(1280, 720)
	var editor = EditorScene.instantiate()
	editor.settings_path = scratch.path_join("shader-eval-cost.cfg")
	root.add_child(editor)
	await _settle(3)
	if not editor.open_map(fixture):
		printerr("FAIL: open fixture: " + String(editor.status.text))
		quit(1)
		return
	await _settle(3)
	var doc: Document = editor.document
	editor.open_shader_studio(-1)
	await _settle(2)
	var studio = editor.shader_studio
	studio.begin(doc, Vector2i(256, 256), -1)
	await _settle(1)
	if not _ensure_height_output(studio.graph):
		failures += 1
		printerr("FAIL: could not add native HeightDelta output to benchmark graph")
	var radii := [64.0, 128.0, 256.0, 512.0]
	var sample_count := 9
	for radius_v in radii:
		var radius := float(radius_v)
		studio.eval_radius_m = radius
		# Warm once, then take 9 samples with distinct changing graph inputs.
		_set_sample(studio.graph, 0)
		var warm: Dictionary = studio.evaluate_and_preview()
		var samples: Array = []
		var last: Dictionary = {}
		var prepare_values: Array = []
		var evaluate_values: Array = []
		var materialize_values: Array = []
		var upload_values: Array = []
		var admission_values: Array = []
		var total_values: Array = []
		for i in sample_count:
			_set_sample(studio.graph, i + 1)
			var res: Dictionary = studio.evaluate_and_preview()
			if not bool(res.get("ok", false)):
				failures += 1
				printerr("FAIL: evaluation failed at radius %.0f: %s" % [radius, String(res.get("error", ""))])
				break
			last = (studio.last_eval_metrics as Dictionary).duplicate(true)
			samples.append(last)
			prepare_values.append(float(last.get("prepare_usec", 0)))
			evaluate_values.append(float(last.get("evaluate_usec", 0)))
			materialize_values.append(float(last.get("materialize_usec", 0)))
			upload_values.append(float(last.get("upload_usec", 0)))
			admission_values.append(float(last.get("admission_usec", 0)))
			total_values.append(float(last.get("total_usec", 0)))
		if not bool(warm.get("ok", false)):
			failures += 1
			printerr("FAIL: warm evaluation failed at radius %.0f: %s" % [radius, String(warm.get("error", ""))])
			continue
		print("SHADER_EVAL_PHASE radius=%.0f region=%dx%d prepare_usec=%d evaluate_usec=%d materialize_usec=%d upload_usec=%d admission_usec=%d total_usec=%d median_total_usec=%.0f p95_total_usec=%.0f median_admission_usec=%.0f p95_admission_usec=%.0f median_evaluate_usec=%.0f p95_evaluate_usec=%.0f median_prepare_usec=%.0f p95_prepare_usec=%.0f median_materialize_usec=%.0f p95_materialize_usec=%.0f samples=%d" % [
			radius, int(last.get("region_w", 0)), int(last.get("region_h", 0)),
			int(last.get("prepare_usec", 0)), int(last.get("evaluate_usec", 0)),
			int(last.get("materialize_usec", 0)), int(last.get("upload_usec", 0)),
			int(last.get("admission_usec", 0)), int(last.get("total_usec", 0)),
			_median(total_values), _p95(total_values),
			_median(admission_values), _p95(admission_values),
			_median(evaluate_values), _p95(evaluate_values),
			_median(prepare_values), _p95(prepare_values),
			_median(materialize_values), _p95(materialize_values),
			samples.size()])
	editor.queue_free()
	await _settle(2)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
