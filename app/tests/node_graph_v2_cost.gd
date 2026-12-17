extends SceneTree
## NS24 performance benchmark (not a verdict stage): controlled v1 vs migrated
## v2 Node Graph evaluation on the Brave 1024x1024 reference terrain plus graph
## compile/digest/snapshot/material/preview-admission/bake phase costs.
## Headless synthetic/state measurements only; physical desktop NOT_RUN.

const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Graph := preload("res://nodes/height_graph.gd")
const NodeGraphV2 := preload("res://nodes/node_graph_v2.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _time_usec(func_call: Callable) -> int:
	var t0 := Time.get_ticks_usec()
	func_call.call()
	return Time.get_ticks_usec() - t0


func _median(values: Array) -> int:
	var copy := values.duplicate()
	copy.sort()
	return int(copy[copy.size() / 2]) if not copy.is_empty() else 0


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1:
		printerr("FAIL: pass <brave_bzn>")
		quit(1)
		return
	var doc := Document.new()
	if not doc.open(String(args[0])):
		printerr("FAIL: open fixture: " + doc.error)
		quit(1)
		return
	var terrain := doc.package.terrain
	var source: PackedFloat32Array = terrain.heights.duplicate()
	var size: Vector2i = terrain.dimensions
	var origin: Vector2i = terrain.origin
	var focus := size / 2
	var surface := {}

	var v1_layer := Graph.layer()
	var v2_layer := Graph.migrate_layer_to_v2(v1_layer)
	check(not v2_layer.is_empty(), "benchmark: default v1 layer migrates to v2")
	var g := Graph.new()
	# Graph compile and digest costs.
	var compile_samples: Array = []
	for i in 50:
		var t0 := Time.get_ticks_usec()
		var comp := NodeGraphV2.compile_graph(v2_layer["graph"])
		compile_samples.append(Time.get_ticks_usec() - t0)
		if not bool(comp.get("ok", false)):
			check(false, "benchmark: compile ok")
			break
	var digest_samples: Array = []
	var v2_graph: Dictionary = v2_layer["graph"]
	for i in 500:
		var t0 := Time.get_ticks_usec()
		var d := NodeGraphV2.graph_digest(v2_graph)
		digest_samples.append(Time.get_ticks_usec() - t0)
		if d.is_empty():
			check(false, "benchmark: digest non-empty")
			break
	print("NODE_V2_COST phase=compile digest initial iterations=50/500 compile_median_usec=%d digest_median_usec=%d" % [
		_median(compile_samples), _median(digest_samples)])

	# Large-map v1 vs migrated-v2 evaluation at three controlled region radii.
	for radius_v in [64.0, 128.0, 256.0]:
		var radius := float(radius_v)
		var warm1: Dictionary = g.compute_channels([v1_layer], source, size, origin, focus, radius, 0.1, surface)
		var warm2: Dictionary = g.compute_channels([v2_layer], source, size, origin, focus, radius, 0.1, surface)
		check(bool(warm1.get("ok", false)) and bool(warm2.get("ok", false)),
			"benchmark: v1/v2 evaluate at radius %.0f" % radius)
		check(warm1.get("heights", {}) == warm2.get("heights", {}),
			"benchmark: v1/v2 quantized parity at radius %.0f" % radius)
		var v1_samples: Array = []
		var v2_samples: Array = []
		for i in 3:
			var r1: Dictionary = g.compute_channels([v1_layer], source, size, origin, focus, radius, 0.1, surface)
			var r2: Dictionary = g.compute_channels([v2_layer], source, size, origin, focus, radius, 0.1, surface)
			# Measured by wall time around each call in separate timers for clarity.
			v1_samples.append(_time_usec(func(): g.compute_channels([v1_layer], source, size, origin, focus, radius, 0.1, surface)))
			v2_samples.append(_time_usec(func(): g.compute_channels([v2_layer], source, size, origin, focus, radius, 0.1, surface)))
			if r1.get("heights", {}) != r2.get("heights", {}):
				check(false, "benchmark: parity repeat radius %.0f" % radius)
		var v1_med := _median(v1_samples)
		var v2_med := _median(v2_samples)
		var ratio := float(v2_med) / maxf(1.0, float(v1_med))
		print("NODE_V2_COST phase=evaluate radius=%.0f samples=%d v1_median_usec=%d v2_median_usec=%d ratio=%.2f accepted_heights=%d" % [
			radius, int((warm2.get("heights", {}) as Dictionary).size()), v1_med, v2_med, ratio,
			int((warm2.get("heights", {}) as Dictionary).size())])

	# Multiple Noise nodes scaling: 1 vs 4 Noise instances on radius 128.
	for noise_count in [1, 4]:
		var nodes := [_nd("n1", "InputHeight"), _nd("n_acc", "Blend", {"mode": "add"}), _nd("oh", "OutputHeight")]
		var edges := [_ed("n1", 0, "n_acc", 0)]
		var prev := "n1"
		for k in noise_count:
			var nid := "noise_%d" % k
			nodes.append(_nd(nid, "Noise", {"seed": 100 + k * 17, "scale": 48.0 + float(k) * 13.0,
				"amplitude": 10.0, "octaves": 2, "persistence": 0.5, "lacunarity": 2.0}))
			if k == 0:
				edges.append(_ed(nid, 0, "n_acc", 1))
			else:
				var acc_id := "acc_%d" % k
				nodes.append(_nd(acc_id, "Blend", {"mode": "add"}))
				edges.append(_ed("n_acc" if k == 1 else "acc_%d" % (k - 1), 0, acc_id, 0))
				edges.append(_ed(nid, 0, acc_id, 1))
		# Rename final accumulator output to the output node.
		var last_acc := "n_acc" if noise_count == 1 else "acc_%d" % (noise_count - 1)
		edges.append(_ed(last_acc, 0, "oh", 0))
		var layer := Graph.make_v2_layer(_mk_graph(nodes, edges))
		check(Graph.new().validate_stack([layer]), "benchmark: %d-noise v2 layer valid" % noise_count)
		var res: Dictionary = g.compute_channels([layer], source, size, origin, focus, 128.0, 0.1, surface)
		check(bool(res.get("ok", false)), "benchmark: %d-noise evaluate ok: %s" % [noise_count, String(res.get("error", ""))])
		var samples: Array = []
		for i in 3:
			samples.append(_time_usec(func(): g.compute_channels([layer], source, size, origin, focus, 128.0, 0.1, surface)))
		print("NODE_V2_COST phase=multi_noise noises=%d radius=128 median_usec=%d" % [noise_count, _median(samples)])

	# Snapshot preparation / material snapshot / preview admission / full bake.
	var snap_samples: Array = []
	for i in 10:
		var t0 := Time.get_ticks_usec()
		var layers_copy: Array = [v2_layer].duplicate(true)
		var heights_copy: PackedFloat32Array = source.duplicate()
		var digests: Array[String] = []
		for lv in layers_copy:
			if lv is Dictionary and Graph.is_v2_layer(lv):
				digests.append(NodeGraphV2.graph_digest(Graph.v2_graph(lv as Dictionary)))
		var surf: Dictionary = Graph.new().material_snapshot(layers_copy, terrain, focus, 128.0)
		snap_samples.append(Time.get_ticks_usec() - t0)
		if heights_copy.size() != source.size() or digests.is_empty() or surf.is_empty():
			check(false, "benchmark: snapshot prep non-empty")
	print("NODE_V2_COST phase=snapshot_prepare material_snapshot_plus_digest_median_usec=%d" % _median(snap_samples))
	var res_node: Dictionary = g.compute_channels([v2_layer], source, size, origin, focus, 128.0, 0.1, surface)
	var admission_samples: Array = []
	for i in 3:
		var heights_preview := {}
		for idx_v in res_node.get("heights", {}):
			var idx := int(idx_v)
			heights_preview[idx] = float(doc.base_heights[idx]) + float(res_node["heights"][idx_v])
		var t0 := Time.get_ticks_usec()
		var admitted := doc.show_preview(heights_preview, {}, "node", true)
		admission_samples.append(Time.get_ticks_usec() - t0)
		if not admitted:
			check(false, "benchmark: preview admission failed")
			break
	print("NODE_V2_COST phase=preview_admission radius=128 heights=%d median_usec=%d" % [
		int((res_node.get("heights", {}) as Dictionary).size()), _median(admission_samples)])
	# Full-quality bake of the admitted preview with staged v2 layer stack.
	doc.ensure_layer_uids()
	var uids: Array[int] = []
	for i in doc.layers.size():
		uids.append(int(doc.layer_uids[i]))
	var bake_t0 := Time.get_ticks_usec()
	var baked: bool = doc.bake_preview([v2_layer], uids, "node")
	var bake_usec := Time.get_ticks_usec() - bake_t0
	check(baked, "benchmark: full bake succeeded: " + doc.error)
	print("NODE_V2_COST phase=full_bake radius=128 baked_heights=%d bake_usec=%d" % [
		doc.edits.size(), bake_usec])
	print("NODE_V2_COST physical_desktop=NOT_RUN gpu_submission=NOT_MEASURED native_game=NOT_RUN")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _mk_graph(nodes: Array, edges: Array) -> Dictionary:
	return {"schema": NodeGraphV2.SCHEMA_ID, "version": NodeGraphV2.SCHEMA_VERSION,
		"name": "Benchmark Graph", "nextNodeId": 100, "nodes": nodes, "edges": edges}


func _nd(id: String, type: String, params: Dictionary = {}) -> Dictionary:
	return NodeGraphV2.make_node(id, type, Vector2(40, 40), params)


func _ed(from_id: String, from_port: int, to_id: String, to_port: int) -> Dictionary:
	return {"from": from_id, "from_port": from_port, "to": to_id, "to_port": to_port}
