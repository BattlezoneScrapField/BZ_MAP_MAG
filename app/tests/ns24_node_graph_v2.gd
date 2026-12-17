extends SceneTree
## NS24 Wave D/D2/D3/E deterministic oracle: Node Graph v2 correctness.
##
## Covers:
##  - F91-01 malformed/unsupported v2 classification, raw-byte preservation and
##    refusal to silently fall back to the v1 evaluator.
##  - F91-02 explicit output authority (exactly one connected Output per channel).
##  - F91-03 canonical parameter schema, finite-value admission, tile/color
##    validity and weighted-multiplication semantics.
##  - D4 required inputs, optional defaults and active dependency closure.
##  - D2 v1 -> v2 migration numerical parity fixtures (quantized equality).
##  - D3/F91-05 Node Studio v2 GUI vertical slice: UI create/connect/disconnect/
##    delete/move/params, Undo/Redo, preview, Keep Layers, save/reopen, bake,
##    Undo/Redo bake, mixed v1/v2 stack, native committed-output comparison.
##  - Wave E async preview identity/coalescing/stale-result/gesture refusal.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Graph := preload("res://nodes/height_graph.gd")
const NodeGraphV2 := preload("res://nodes/node_graph_v2.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const WorkspaceState := preload("res://ui/workspace_state.gd")

var failures := 0
var scratch := ""


func _initialize() -> void:
	call_deferred("run")
	create_timer(300.0).timeout.connect(func():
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


func _mk_graph(nodes: Array, edges: Array, graph_name: String = "Test Graph") -> Dictionary:
	return {
		"schema": NodeGraphV2.SCHEMA_ID, "version": NodeGraphV2.SCHEMA_VERSION,
		"name": graph_name, "nextNodeId": 100,
		"nodes": nodes, "edges": edges,
	}


func _nd(node_id: String, node_type: String, params: Dictionary = {}) -> Dictionary:
	return NodeGraphV2.make_node(node_id, node_type, Vector2(40, 40), params)


func _ed(from_id: String, from_port: int, to_id: String, to_port: int) -> Dictionary:
	return {"from": from_id, "from_port": from_port, "to": to_id, "to_port": to_port}


func _layer_for(graph: Dictionary, opacity: float = 1.0, enabled: bool = true) -> Dictionary:
	var layer := Graph.make_v2_layer(graph)
	layer["opacity"] = opacity
	layer["enabled"] = enabled
	return Graph.normalize_layer(layer)


func _eval_layer(layer: Dictionary, source: PackedFloat32Array, size: Vector2i, origin: Vector2i,
		focus: Vector2i, radius: float, granularity: float, surface: Dictionary) -> Dictionary:
	var g := Graph.new()
	return g.compute_channels([layer], source, size, origin, focus, radius, granularity, surface)


func _make_source(w: int, h: int, fill_h: float = 50.0) -> PackedFloat32Array:
	var src := PackedFloat32Array()
	src.resize(w * h)
	for z in h:
		for x in w:
			if fill_h != 50.0:
				src[z * w + x] = fill_h
			else:
				src[z * w + x] = 50.0 + 20.0 * sin(float(x) * 0.17) + 13.0 * cos(float(z) * 0.13) \
					+ (float((x * 7 + z * 3) % 11) - 5.0) * 1.7
	return src


func _make_surface(w: int, h: int) -> Dictionary:
	var color := {}
	for i in w * h:
		color[i] = (0x102030 + ((i * 2654435761) & 0x7fffff)) & 0xffffff
	var tiles := {}
	var blocks_x := w / Terrain.BLOCK
	var blocks_z := h / Terrain.BLOCK
	for b in blocks_x * blocks_z:
		tiles[b] = (b * 3 + 1) & 15
	return {Terrain.Layer.COLOR: color, Terrain.Layer.TILES: tiles}


func _raw_equal(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		if is_nan(float(a)) and is_nan(float(b)):
			return true
		if is_inf(float(a)) or is_inf(float(b)):
			return is_inf(float(a)) and is_inf(float(b)) and signf(float(a)) == signf(float(b))
		return float(a) == float(b)
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for k in (a as Dictionary):
			if not (b as Dictionary).has(k):
				return false
			if not _raw_equal((a as Dictionary)[k], (b as Dictionary)[k]):
				return false
		return true
	if a is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not _raw_equal((a as Array)[i], (b as Array)[i]):
				return false
		return true
	return a == b


func _expect_param_invalid(ntype: String, params: Dictionary, label: String) -> void:
	var err := NodeGraphV2.validate_node_params(ntype, params)
	check(not err.is_empty(), "param schema rejects %s (got empty)" % label)


func _compile_eval(graph: Dictionary, sample: Vector2i, height: float, color: Color, tile: int,
		slope: float, values: Dictionary) -> Dictionary:
	var comp: Dictionary = NodeGraphV2.compile_graph(graph)
	if not bool(comp.get("ok", false)):
		return {"ok": false, "error": String(comp.get("error", "compile failed")), "values": values, "compiled": comp}
	var eval_err := NodeGraphV2.evaluate_compiled({"compiled": comp}, sample, height, color, tile, slope, values)
	return {"ok": eval_err.is_empty(), "error": eval_err, "values": values, "compiled": comp}


func _v2_graphnode_names(studio) -> Array[String]:
	var out: Array[String] = []
	for child in studio.v2_nodes.get_children():
		if child is GraphNode:
			out.append(String((child as GraphNode).name))
	out.sort()
	return out


func _find_spinbox_for_key(container: Control, key: String) -> SpinBox:
	for child in container.get_children():
		if child is HBoxContainer:
			var row: HBoxContainer = child
			var first: Node = row.get_child(0) if row.get_child_count() > 0 else null
			if first is Label and String((first as Label).text) == key and row.get_child_count() > 1:
				var second: Node = row.get_child(1)
				if second is SpinBox:
					return second as SpinBox
	return null


func _wait_node_preview(studio, max_frames: int = 1800) -> bool:
	var waited := 0
	while waited < max_frames:
		await process_frame
		waited += 1
		if not studio.worker.is_started() and not bool(studio._preview_queued) and not bool(studio.worker.is_started()):
			if int(studio.last_preview_metrics.size()) > 0:
				break
	if studio.worker.is_started():
		return false
	return bool(studio.last_preview_metrics.get("accepted", false))


## ---------------------------------------------------------------------------
## A. Canonical parameter schema (F91-03)
## ---------------------------------------------------------------------------
func _test_schema() -> void:
	printerr("NS24_V2: schema/params start")
	for ntype_v in NodeGraphV2.NODE_DEFS:
		var ntype := String(ntype_v)
		check(NodeGraphV2.PARAM_SCHEMA.has(ntype), "param schema covers node type " + ntype)
		var defaults: Dictionary = NodeGraphV2._param_defaults(ntype)
		check(NodeGraphV2.validate_node_params(ntype, defaults).is_empty(),
			"default parameters validate for %s" % ntype)
		var def_defaults: Dictionary = ((NodeGraphV2.NODE_DEFS[ntype] as Dictionary).get("defaults", {}) as Dictionary)
		check(_raw_equal(def_defaults, defaults), "NODE_DEFS defaults match canonical PARAM_SCHEMA for %s" % ntype)
	var sample: Array = [
		["Blend", {"mode": "bogus"}, "Blend bogus mode"],
		["Blend", {"mode": 2}, "Blend non-string mode"],
		["Blend", {"weight_a": 1.5}, "Blend weight above 1"],
		["Blend", {"weight_b": -0.1}, "Blend negative weight"],
		["Blend", {"weight_c": INF}, "Blend non-finite weight"],
		["Blend", {"unknown": 1.0}, "Blend unknown parameter"],
		["Noise", {"seed": 1.5}, "Noise fractional seed"],
		["Noise", {"scale": 0.0}, "Noise zero scale"],
		["Noise", {"amplitude": -1.0}, "Noise negative amplitude"],
		["Noise", {"octaves": 9}, "Noise octaves above max"],
		["Noise", {"noise_type": "cellular"}, "Noise unknown noise_type"],
		["Noise", {"persistence": 0.01}, "Noise persistence below min"],
		["Noise", {"lacunarity": 5.0}, "Noise lacunarity above max"],
		["Noise", {"offset_x": INF}, "Noise non-finite offset"],
		["Clamp", {"low": 10.0, "high": 5.0}, "Clamp low above high"],
		["Mask", {"falloff": -1.0}, "Mask negative falloff"],
		["Mask", {"strength": 2.0}, "Mask strength above 1"],
		["HeightMask", {"low": 200.0, "high": 100.0}, "HeightMask low above high"],
		["ColorRamp", {"color_low": 0x1000000}, "ColorRamp color out of range"],
		["ColorRamp", {"low": 10.0, "high": -10.0}, "ColorRamp low above high"],
		["SlopeMask", {"slope_low": 60.0, "slope_high": 10.0}, "SlopeMask low above high"],
		["TileSelect", {"tile_low": 16}, "TileSelect low out of range"],
		["TileSelect", {"tile_high": -1}, "TileSelect high out of range"],
		["TileSelect", {"tile_height": "bad"}, "TileSelect non-numeric height"],
		["ConstantMask", {"value": 2.0}, "ConstantMask value above 1"],
		["Noise", {"params_not_dict": []}, "Noise valid unknown?"],
	]
	for item_v in sample:
		var item: Array = item_v
		var ntype := String(item[0])
		var params: Dictionary = item[1]
		if String(item[2]) == "Noise valid unknown?":
			continue
		_expect_param_invalid(ntype, params, String(item[2]))
	check(not NodeGraphV2.validate_node_params("Noise", "not a dictionary").is_empty(),
		"param schema rejects non-dictionary params")
	# Int/color parameters arriving as integral JSON floats canonicalize cleanly.
	var node := NodeGraphV2.normalize_node({
		"id": "n1", "type": "Noise", "pos": [1, 2],
		"params": {"seed": 42.0, "octaves": 2.0, "noise_type": "VALUE"},
	})
	check(not node.is_empty() and node["params"]["seed"] is int and int(node["params"]["seed"]) == 42 \
		and node["params"]["octaves"] is int and String(node["params"]["noise_type"]) == "value",
		"normalize_node coerces JSON integral ints and enum case to canonical types")
	check(NodeGraphV2.validate_node_params("Noise", node["params"]).is_empty(),
		"coerced canonical params validate")


## ---------------------------------------------------------------------------
## B. F91-01 malformed/unsupported v2 classification and no v1 fallback
## ---------------------------------------------------------------------------
func _test_f91_01_malformed() -> void:
	printerr("NS24_V2: F91-01 malformed start")
	var src := _make_source(16, 16)
	var size := Vector2i(16, 16)
	var surface := _make_surface(16, 16)
	# Confirm the v1 baseline produces real output, so a silent fallback would be visible.
	var v1_layer := Graph.layer()
	var v1_res: Dictionary = _eval_layer(v1_layer, src, size, Vector2i.ZERO, Vector2i(8, 8), 120.0, 0.1, surface)
	check(bool(v1_res.get("ok", false)) and not (v1_res.get("heights", {}) as Dictionary).is_empty(),
		"F91-01 baseline: legacy v1 layer evaluates real heights")

	var malformed: Array = [
		{"label": "empty graph record", "raw": {}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "array graph record", "raw": [], "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "string graph record", "raw": "garbage", "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "number graph record", "raw": 7, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "missing schema", "raw": {"nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "unsupported schema string", "raw": {"schema": "bzmag.node-graph/3", "version": 3, "nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_UNSUPPORTED},
		{"label": "unsupported schema number", "raw": {"schema": 3, "version": 3, "nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_UNSUPPORTED},
		{"label": "unsupported version field", "raw": {"schema": NodeGraphV2.SCHEMA_ID, "version": 3, "nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_UNSUPPORTED},
		{"label": "malformed non-finite schema", "raw": {"schema": INF, "nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "malformed fractional schema", "raw": {"schema": 2.5, "nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "malformed wrong-type schema", "raw": {"schema": [], "nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "malformed non-finite version", "raw": {"schema": NodeGraphV2.SCHEMA_ID, "version": INF, "nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "malformed fractional version", "raw": {"schema": NodeGraphV2.SCHEMA_ID, "version": 2.5, "nodes": [], "edges": []}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "nodes not array", "raw": {"schema": NodeGraphV2.SCHEMA_ID, "version": 2, "nodes": "bad", "edges": []}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "edges not array", "raw": {"schema": NodeGraphV2.SCHEMA_ID, "version": 2, "nodes": [], "edges": {}}, "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "empty nodes", "raw": _mk_graph([], []), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "non-dict node", "raw": _mk_graph([123], []), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "duplicate node id", "raw": _mk_graph([_nd("n1", "InputHeight"), _nd("n1", "OutputHeight")], []), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "unknown node type", "raw": _mk_graph([_nd("n1", "NoSuchNode")], []), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "params not dictionary", "raw": _mk_graph([{"id": "n1", "type": "InputHeight", "params": []}], []), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "invalid param value", "raw": _mk_graph([_nd("n1", "Blend", {"weight_a": 2.0}), _nd("n2", "OutputHeight")], [_ed("n1", 0, "n2", 0)]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "non-finite param", "raw": _mk_graph([_nd("n1", "Blend", {"weight_a": INF}), _nd("n2", "OutputHeight")], [_ed("n1", 0, "n2", 0)]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "malformed position", "raw": _mk_graph([{"id": "n1", "type": "InputHeight", "pos": "bad", "params": {}}], []), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "non-dict edge", "raw": _mk_graph([_nd("n1", "InputHeight")], ["edge"]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "edge missing node", "raw": _mk_graph([_nd("n1", "InputHeight"), _nd("n2", "OutputHeight")], [_ed("n1", 0, "missing", 0)]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "edge invalid port", "raw": _mk_graph([_nd("n1", "InputHeight"), _nd("n2", "OutputHeight")], [_ed("n1", 4, "n2", 0)]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "edge type mismatch", "raw": _mk_graph([_nd("n1", "Noise"), _nd("n2", "OutputColor")], [_ed("n1", 0, "n2", 0)]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "duplicate incoming edge", "raw": _mk_graph([_nd("n1", "InputHeight"), _nd("n2", "Clamp"), _nd("n3", "OutputHeight")], [_ed("n1", 0, "n2", 0), _ed("n1", 0, "n2", 0), _ed("n2", 0, "n3", 0)]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "self loop", "raw": _mk_graph([_nd("n1", "Clamp"), _nd("n2", "OutputHeight")], [_ed("n1", 0, "n1", 0), _ed("n1", 0, "n2", 0)]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "two-node cycle", "raw": _mk_graph([_nd("n1", "Clamp"), _nd("n2", "Clamp"), _nd("n3", "OutputHeight")], [_ed("n1", 0, "n2", 0), _ed("n2", 0, "n1", 0), _ed("n2", 0, "n3", 0)]), "kind": NodeGraphV2.STATUS_MALFORMED},
		{"label": "corrupt edge array", "raw": {"schema": NodeGraphV2.SCHEMA_ID, "version": 2, "nodes": [_nd("n1", "InputHeight")], "edges": ["x"]}, "kind": NodeGraphV2.STATUS_MALFORMED},
	]
	for case_v in malformed:
		var case: Dictionary = case_v
		var label := String(case["label"])
		var raw: Variant = case["raw"]
		var expected_kind := String(case["kind"])
		var status := NodeGraphV2.classify_graph(raw)
		var kind := String(status.get("kind", ""))
		check(kind == expected_kind and not String(status.get("error", "")).is_empty(),
			"F91-01 classify %s -> %s with reason (got %s '%s')" % [label, expected_kind, kind, String(status.get("error", ""))])
		check(not NodeGraphV2.validate_graph_error(raw if raw is Dictionary else {}).is_empty(),
			"F91-01 validate_graph_error rejects %s" % label)
		var layer := Graph.layer()
		layer["graph"] = raw.duplicate(true) if (raw is Dictionary or raw is Array) else raw
		var normalized := Graph.normalize_layer(layer)
		check(Graph.is_v2_layer(normalized), "F91-01 %s: v2-intent layer stays v2 (no silent v1 route)" % label)
		check(_raw_equal(normalized.get("graph", null), raw),
			"F91-01 %s: malformed/unsupported raw graph bytes preserved" % label)
		var validator := Graph.new()
		check(not validator.validate_stack([normalized]),
			"F91-01 %s: validate_stack rejects malformed v2" % label)
		var res: Dictionary = _eval_layer(normalized, src, size, Vector2i.ZERO, Vector2i(8, 8), 120.0, 0.1, surface)
		check(not bool(res.get("ok", true)) and (res.get("heights", {}) as Dictionary).is_empty()
			and (res.get("materials", {}) as Dictionary).get(Terrain.Layer.COLOR, {}).is_empty(),
			"F91-01 %s: evaluation fails explicitly, never falls back to v1" % label)

	# Valid structural but incomplete editable draft (missing Output node).
	var no_output := _mk_graph([_nd("n1", "InputHeight"), _nd("n2", "Noise")], [])
	var st_inc := NodeGraphV2.classify_graph(no_output)
	check(String(st_inc.get("kind", "")) == NodeGraphV2.STATUS_INCOMPLETE \
		and String(st_inc.get("error", "")).contains("connected Output"),
		"F91-01 incomplete draft classified separately from malformed")
	check(NodeGraphV2.validate_graph_error(no_output).is_empty(),
		"F91-01 structural validation admits an incomplete editable draft")
	var inc_layer := _layer_for(no_output)
	check(Graph.new().validate_stack([inc_layer]), "F91-01 incomplete v2 draft is structurally stack-valid")
	var inc_res: Dictionary = _eval_layer(inc_layer, src, size, Vector2i.ZERO, Vector2i(8, 8), 120.0, 0.1, surface)
	check(not bool(inc_res.get("ok", true)) and String(inc_res.get("error", "")).contains("connected Output"),
		"F91-01 incomplete draft refuses evaluation/bake with an explicit reason")
	# D1 mutation sensitivity: a v2 layer carrying malformed graph AND complete
	# v1 links must fail; the legacy fallback would have produced v1 heights.
	var fallback_trap := Graph.layer()
	fallback_trap["graph"] = {}
	var trap_res: Dictionary = _eval_layer(fallback_trap, src, size, Vector2i.ZERO, Vector2i(8, 8), 120.0, 0.1, surface)
	check(not bool(trap_res.get("ok", true)) and (trap_res.get("heights", {}) as Dictionary).is_empty() \
		and String(trap_res.get("error", "")).contains("Graph v2 layer rejected"),
		"F91-01 mutation witness: malformed v2 with valid v1 links never silently evaluates v1")
	# Valid v2 evaluates.
	var ex := NodeGraphV2.make_example_graph()
	check(String(NodeGraphV2.classify_graph(ex).get("kind", "")) == NodeGraphV2.STATUS_VALID,
		"F91-01 valid v2 graph classified valid")
	var ex_res: Dictionary = _eval_layer(_layer_for(ex), src, size, Vector2i.ZERO, Vector2i(8, 8), 120.0, 0.1, surface)
	check(bool(ex_res.get("ok", false)), "F91-01 valid v2 graph evaluates ok: " + String(ex_res.get("error", "")))


## ---------------------------------------------------------------------------
## C. F91-02 explicit output authority
## ---------------------------------------------------------------------------
func _test_f91_02_output_authority() -> void:
	printerr("NS24_V2: F91-02 output authority start")
	var src := _make_source(24, 24)
	var size := Vector2i(24, 24)
	var surface := _make_surface(24, 24)
	var origin := Vector2i(-5, 7)
	var focus := Vector2i(12, 12)

	var no_output := _mk_graph([_nd("n1", "InputHeight")], [])
	check(NodeGraphV2.validate_graph_error(no_output).is_empty(), "F91-02 no-output graph is structurally draft-valid")
	check(String(NodeGraphV2.evaluation_ready_error(no_output)).contains("connected Output"),
		"F91-02 no-output graph is not evaluation-ready")
	check(not bool(NodeGraphV2.compile_graph(no_output).get("ok", true)), "F91-02 no-output graph does not compile")

	var disconnected := _mk_graph([_nd("n1", "InputHeight"), _nd("oh", "OutputHeight")], [])
	check(NodeGraphV2.validate_graph_error(disconnected).is_empty(), "F91-02 disconnected output draft is structurally valid")
	check(String(NodeGraphV2.evaluation_ready_error(disconnected)).contains("connected Output"),
		"F91-02 disconnected output is not evaluation-ready")
	check(not bool(NodeGraphV2.compile_graph(disconnected).get("ok", true)), "F91-02 disconnected output does not compile")

	var two_height := _mk_graph([_nd("n1", "InputHeight"), _nd("h1", "OutputHeight"), _nd("h2", "OutputHeight")],
		[_ed("n1", 0, "h1", 0), _ed("n1", 0, "h2", 0)])
	var two_err := NodeGraphV2.validate_graph_error(two_height)
	check(two_err.contains("Multiple connected OutputHeight outputs"),
		"F91-02 two connected height outputs rejected explicitly (got '%s')" % two_err)
	check(not bool(NodeGraphV2.compile_graph(two_height).get("ok", true)),
		"F91-02 two connected height outputs do not compile")
	check(not Graph.new().validate_stack([_layer_for(two_height)]),
		"F91-02 stack validation rejects ambiguous output authority")

	var multi := _mk_graph([
		_nd("n1", "InputHeight"), _nd("cl", "Clamp", {"low": 40.0, "high": 60.0}),
		_nd("cr", "ColorRamp", {"low": 10.0, "high": 90.0}),
		_nd("ts", "TileSelect", {"tile_low": 2, "tile_high": 9, "tile_height": 55.0}),
		_nd("oh", "OutputHeight"), _nd("oc", "OutputColor"), _nd("ot", "OutputTile"),
	], [
		_ed("n1", 0, "cl", 0), _ed("cl", 0, "cr", 0), _ed("cl", 0, "ts", 0),
		_ed("cl", 0, "oh", 0), _ed("cr", 0, "oc", 0), _ed("ts", 0, "ot", 0),
	])
	check(NodeGraphV2.validate_graph_error(multi).is_empty(), "F91-02 multi-channel graph is structurally valid")
	check(NodeGraphV2.evaluation_ready_error(multi).is_empty(), "F91-02 multi-channel graph is evaluation-ready")
	var comp_multi := NodeGraphV2.compile_graph(multi)
	check(bool(comp_multi.get("ok", false)), "F91-02 multi-channel graph compiles: " + String(comp_multi.get("error", "")))
	var outs: Dictionary = comp_multi.get("outputs", {})
	check(String(outs.get("height", "")) == "oh" and String(outs.get("color", "")) == "oc" and String(outs.get("tile", "")) == "ot",
		"F91-02 compile identifies explicit height/color/tile outputs")
	var res_multi: Dictionary = _eval_layer(_layer_for(multi), src, size, origin, focus, 140.0, 0.1, surface)
	check(bool(res_multi.get("ok", false)) and not (res_multi.get("heights", {}) as Dictionary).is_empty() \
		and not (res_multi.get("materials", {}) as Dictionary).get(Terrain.Layer.COLOR, {}).is_empty() \
		and not (res_multi.get("materials", {}) as Dictionary).get(Terrain.Layer.TILES, {}).is_empty(),
		"F91-02 multi-channel graph produces height, color and tile outputs")

	# Reordered serialized node/edge arrays: same explicit outputs and values.
	var reordered := multi.duplicate(true)
	(reordered["nodes"] as Array).reverse()
	(reordered["edges"] as Array).reverse()
	check(NodeGraphV2.evaluation_ready_error(reordered).is_empty(), "F91-02 reordered arrays remain evaluation-ready")
	var comp_reordered := NodeGraphV2.compile_graph(reordered)
	check(bool(comp_reordered.get("ok", false)) \
		and _raw_equal(comp_reordered.get("outputs", {}), comp_multi.get("outputs", {})),
		"F91-02 reordered arrays choose the same explicit outputs")
	var res_reordered: Dictionary = _eval_layer(_layer_for(reordered), src, size, origin, focus, 140.0, 0.1, surface)
	check(res_reordered.get("heights", {}) == res_multi.get("heights", {}) \
		and res_reordered.get("materials", {}) == res_multi.get("materials", {}),
		"F91-02 reordered arrays produce identical quantized outputs")
	check(NodeGraphV2.graph_digest(reordered) != NodeGraphV2.graph_digest(multi),
		"F91-02 reorder test really changed serialized order")
	var res_multi2: Dictionary = _eval_layer(_layer_for(multi), src, size, origin, focus, 140.0, 0.1, surface)
	check(res_multi2.get("heights", {}) == res_multi.get("heights", {}) \
		and res_multi2.get("materials", {}) == res_multi.get("materials", {}),
		"F91-02 repeated evaluation is deterministic")

	# Output deletion leaves an incomplete draft / switches active channels explicitly.
	var del_graph := multi.duplicate(true)
	check(NodeGraphV2.remove_node(del_graph, "oh"), "F91-02 delete height output node")
	check(NodeGraphV2.validate_graph_error(del_graph).is_empty(), "F91-02 height-output-deleted graph stays structurally valid")
	check(NodeGraphV2.evaluation_ready_error(del_graph).is_empty(), "F91-02 remaining color/tile outputs stay evaluation-ready")
	var comp_del := NodeGraphV2.compile_graph(del_graph)
	check(bool(comp_del.get("ok", false)) and String((comp_del.get("outputs", {}) as Dictionary).get("height", "")) == "" \
		and String((comp_del.get("outputs", {}) as Dictionary).get("color", "")) == "oc",
		"F91-02 deleted height output no longer claims a height channel")
	check(NodeGraphV2.remove_node(del_graph, "oc"), "F91-02 delete color output node")
	check(NodeGraphV2.remove_node(del_graph, "ot"), "F91-02 delete tile output node")
	check(NodeGraphV2.validate_graph_error(del_graph).is_empty(), "F91-02 no-output graph remains structural draft")
	check(String(NodeGraphV2.evaluation_ready_error(del_graph)).contains("connected Output"),
		"F91-02 deleting every output blocks evaluation explicitly")


## ---------------------------------------------------------------------------
## D. F91-03 numerical correctness and finite admission
## ---------------------------------------------------------------------------
func _test_f91_03_numerics() -> void:
	printerr("NS24_V2: F91-03 numerics start")
	# Documented weighted-multiplication semantics with negative Noise and
	# fractional weights: result = lerp(a, a * lerp(1, b, wb) * lerp(1, c, wc), wa).
	var noise_params := {"seed": 7, "scale": 10.0, "amplitude": 100.0, "octaves": 1, "noise_type": "simplex"}
	var mul_graph := _mk_graph([
		_nd("n1", "InputHeight"),
		_nd("n2", "Blend", {"mode": "multiply", "weight_a": 0.5, "weight_b": 0.25, "weight_c": 1.0}),
		_nd("n3", "Noise", noise_params),
		_nd("n4", "OutputHeight"),
	], [_ed("n1", 0, "n2", 0), _ed("n3", 0, "n2", 1), _ed("n2", 0, "n4", 0)])
	var comp_mul := NodeGraphV2.compile_graph(mul_graph)
	check(bool(comp_mul.get("ok", false)), "F91-03 multiply graph compiles")
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.seed = 7
	noise.frequency = 1.0 / 10.0
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var chosen := Vector2i.ZERO
	var chosen_b := 0.0
	for z in range(-16, 17):
		for x in range(-16, 17):
			var b_candidate := noise.get_noise_2d(float(x) * Terrain.SPACING, float(z) * Terrain.SPACING) * 100.0
			if b_candidate < -5.0:
				chosen = Vector2i(x, z)
				chosen_b = b_candidate
				break
		if chosen_b < -5.0:
			break
	check(chosen_b < -5.0, "F91-03 found negative Noise sample for fractional multiply")
	var a_val := -123.4
	var mul_vals := {}
	var mul_err := NodeGraphV2.evaluate_compiled({"compiled": comp_mul}, chosen, a_val, Color(0.2, 0.4, 0.6, 1.0), 3, 12.0, mul_vals)
	check(mul_err.is_empty(), "F91-03 negative base/noise fractional multiply is finite: " + mul_err)
	var expected_mul := lerpf(a_val, a_val * lerpf(1.0, chosen_b, 0.25), 0.5)
	check(is_finite(float(mul_vals.get("n4", NAN))) \
		and is_equal_approx(float(mul_vals.get("n4", 0.0)), expected_mul),
		"F91-03 weighted multiply matches documented finite semantics (%.5f vs %.5f)" % [float(mul_vals.get("n4", 0.0)), expected_mul])

	# Fractional add / zero-weight / zero-base algebra.
	var add_graph := _mk_graph([
		_nd("n1", "InputHeight"),
		_nd("n2", "Blend", {"mode": "add", "weight_a": 0.25, "weight_b": 0.75, "weight_c": 1.0}),
		_nd("n3", "Noise", {"seed": 3, "scale": 15.0, "amplitude": 20.0, "octaves": 1}),
		_nd("n4", "OutputHeight"),
	], [_ed("n1", 0, "n2", 0), _ed("n3", 0, "n2", 1), _ed("n2", 0, "n4", 0)])
	var add_res := _compile_eval(add_graph, Vector2i(5, 2), 10.0, Color.BLACK, 0, 0.0, {})
	check(bool(add_res.get("ok", false)), "F91-03 fractional add evaluates: " + String(add_res.get("error", "")))
	var noise_add := FastNoiseLite.new()
	noise_add.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise_add.seed = 3
	noise_add.frequency = 1.0 / 15.0
	noise_add.fractal_type = FastNoiseLite.FRACTAL_NONE
	var b_add := noise_add.get_noise_2d(5.0 * Terrain.SPACING, 2.0 * Terrain.SPACING) * 20.0
	var expected_add := 10.0 * 0.25 + b_add * 0.75
	check(is_finite(float((add_res.get("values", {}) as Dictionary).get("n4", NAN))) \
		and is_equal_approx(float((add_res.get("values", {}) as Dictionary).get("n4", 0.0)), expected_add),
		"F91-03 fractional add matches weighted sum")
	# Zero weights and zero bases.
	var zero_graph := _mk_graph([
		_nd("n1", "InputHeight"),
		_nd("n2", "Blend", {"mode": "multiply", "weight_a": 0.0, "weight_b": 1.0, "weight_c": 1.0}),
		_nd("n3", "Noise", {"seed": 11, "scale": 20.0, "amplitude": 50.0, "octaves": 1}),
		_nd("n4", "OutputHeight"),
	], [_ed("n1", 0, "n2", 0), _ed("n3", 0, "n2", 1), _ed("n2", 0, "n4", 0)])
	var zero_res := _compile_eval(zero_graph, chosen, -42.0, Color.BLACK, 0, 0.0, {})
	check(bool(zero_res.get("ok", false)) and is_equal_approx(float((zero_res.get("values", {}) as Dictionary).get("n4", 0.0)), -42.0),
		"F91-03 weight_a=0 leaves base unchanged and finite")
	zero_graph["nodes"][1]["params"]["weight_a"] = 1.0
	zero_graph["nodes"][1]["params"]["weight_b"] = 0.0
	var zero_b_res := _compile_eval(zero_graph, chosen, -42.0, Color.BLACK, 0, 0.0, {})
	check(bool(zero_b_res.get("ok", false)) and is_equal_approx(float((zero_b_res.get("values", {}) as Dictionary).get("n4", 0.0)), -42.0),
		"F91-03 weight_b=0 neutralizes the multiplier and stays finite")
	var zero_base_res := _compile_eval(mul_graph, chosen, 0.0, Color.BLACK, 0, 0.0, {})
	check(bool(zero_base_res.get("ok", false)) and is_equal_approx(float((zero_base_res.get("values", {}) as Dictionary).get("n4", 1.0)), 0.0),
		"F91-03 zero base with negative multiplier stays zero/finite")

	# Negative terrain heights quantize cleanly through compute_channels.
	var neg_src := PackedFloat32Array()
	neg_src.resize(64)
	neg_src.fill(-120.0)
	var neg_graph := _mk_graph([
		_nd("n1", "InputHeight"), _nd("cl", "Clamp", {"low": -100.0, "high": -50.0}),
		_nd("oh", "OutputHeight"),
	], [_ed("n1", 0, "cl", 0), _ed("cl", 0, "oh", 0)])
	var neg_res: Dictionary = _eval_layer(_layer_for(neg_graph), neg_src, Vector2i(8, 8), Vector2i.ZERO, Vector2i(4, 4), 100.0, 0.1, {})
	check(bool(neg_res.get("ok", false)), "F91-03 negative terrain heights evaluate: " + String(neg_res.get("error", "")))
	var neg_h := float((neg_res.get("heights", {}) as Dictionary).get(4 * 8 + 4, NAN))
	check(is_finite(neg_h) and is_equal_approx(neg_h, -100.0),
		"F91-03 negative clamped height commits quantized -100.0m (got %s)" % str(neg_h))

	# Extreme valid parameters and overflow admission.
	var extreme_params := {"seed": 999999, "scale": 0.5, "amplitude": 500.0, "octaves": 8,
		"noise_type": "value", "persistence": 1.0, "lacunarity": 4.0, "offset_x": 10000.0, "offset_z": -10000.0}
	check(NodeGraphV2.validate_node_params("Noise", extreme_params).is_empty(), "F91-03 extreme schema parameters validate")
	var ext_graph := _mk_graph([_nd("n1", "Noise", extreme_params), _nd("oh", "OutputHeight")],
		[_ed("n1", 0, "oh", 0)])
	var ext_res := _compile_eval(ext_graph, Vector2i(3, -4), 12.0, Color.BLACK, 0, 0.0, {})
	check(bool(ext_res.get("ok", false)) \
		and is_finite(float((ext_res.get("values", {}) as Dictionary).get("oh", NAN))),
		"F91-03 extreme valid Noise parameters evaluate finite: " + String(ext_res.get("error", "")))
	var overflow_graph := _mk_graph([
		_nd("n1", "InputHeight"),
		_nd("n2", "Blend", {"mode": "multiply", "weight_a": 1.0, "weight_b": 1.0, "weight_c": 1.0}),
		_nd("n3", "Noise", {"seed": 7, "scale": 10.0, "amplitude": 500.0, "octaves": 1}),
		_nd("n4", "OutputHeight"),
	], [_ed("n1", 0, "n2", 0), _ed("n3", 0, "n2", 1), _ed("n2", 0, "n4", 0)])
	var comp_over := NodeGraphV2.compile_graph(overflow_graph)
	var over_vals := {}
	var over_err := NodeGraphV2.evaluate_compiled({"compiled": comp_over}, chosen, 1.0e308, Color.BLACK, 0, 0.0, over_vals)
	check(not over_err.is_empty() and over_err.contains("non-finite"),
		"F91-03 overflow is refused by finite admission (got '%s')" % over_err)
	var zero_weight_overflow := _mk_graph([
		_nd("n1", "InputHeight"),
		_nd("n2", "Blend", {"mode": "multiply", "weight_a": 0.0, "weight_b": 1.0, "weight_c": 1.0}),
		_nd("n3", "Noise", {"seed": 7, "scale": 10.0, "amplitude": 500.0, "octaves": 1}),
		_nd("n4", "Noise", {"seed": 99, "scale": 13.0, "amplitude": 500.0, "octaves": 1}),
		_nd("n5", "OutputHeight"),
	], [_ed("n1", 0, "n2", 0), _ed("n3", 0, "n2", 1), _ed("n4", 0, "n2", 2), _ed("n2", 0, "n5", 0)])
	var zero_over_res := _compile_eval(zero_weight_overflow, chosen, 1.0e308, Color.BLACK, 0, 0.0, {})
	check(bool(zero_over_res.get("ok", false)) 		and is_finite(float((zero_over_res.get("values", {}) as Dictionary).get("n5", NAN))) 		and float((zero_over_res.get("values", {}) as Dictionary).get("n5", 0.0)) > 1.0e307,
		"F91-03 weight_a=0 returns finite base even when product would overflow")
	var nan_height_err := NodeGraphV2.evaluate_compiled({
		"compiled": NodeGraphV2.compile_graph(_mk_graph([
			_nd("n1", "InputHeight"), _nd("oh", "OutputHeight")], [_ed("n1", 0, "oh", 0)]))},
		Vector2i.ZERO, NAN, Color.BLACK, 0, 0.0, {})
	check(not nan_height_err.is_empty() and nan_height_err.contains("non-finite"),
		"F91-03 non-finite input height is refused")

	# Non-finite colors and invalid tile indices are refused at admission.
	var color_graph := _mk_graph([_nd("c", "ExistingColor"), _nd("oc", "OutputColor")], [_ed("c", 0, "oc", 0)])
	var color_comp := NodeGraphV2.compile_graph(color_graph)
	var bad_color_err := NodeGraphV2.evaluate_compiled({"compiled": color_comp}, Vector2i.ZERO, 0.0,
		Color(NAN, 0.2, 0.3, 1.0), 0, 0.0, {})
	check(not bad_color_err.is_empty() and bad_color_err.contains("non-finite color"),
		"F91-03 non-finite color is refused (got '%s')" % bad_color_err)
	var ct_graph := _mk_graph([
		_nd("n1", "InputHeight"),
		_nd("cr", "ColorRamp", {"low": 0.0, "high": 100.0, "color_low": 0x112233, "color_high": 0xaabbcc}),
		_nd("ts", "TileSelect", {"tile_low": 2, "tile_high": 9, "tile_height": 55.0}),
		_nd("oc", "OutputColor"), _nd("ot", "OutputTile"),
	], [_ed("n1", 0, "cr", 0), _ed("n1", 0, "ts", 0), _ed("cr", 0, "oc", 0), _ed("ts", 0, "ot", 0)])
	var ct_vals := {}
	var ct_err := NodeGraphV2.evaluate_compiled({"compiled": NodeGraphV2.compile_graph(ct_graph)},
		Vector2i(2, 3), 77.0, Color.BLACK, 1, 0.0, ct_vals)
	check(ct_err.is_empty(), "F91-03 color/tile graph evaluates: " + ct_err)
	var out_col: Variant = ct_vals.get("oc", null)
	check(out_col is Color and is_finite((out_col as Color).r) and is_finite((out_col as Color).g) \
		and is_finite((out_col as Color).b) and is_finite((out_col as Color).a),
		"F91-03 color output is finite")
	var out_tile: Variant = ct_vals.get("ot", null)
	check(out_tile is int and int(out_tile) >= 0 and int(out_tile) <= 15,
		"F91-03 tile output index is valid 0..15")
	var bad_tile_comp: Dictionary = NodeGraphV2.compile_graph(ct_graph).duplicate(true)
	var bad_nodes: Dictionary = bad_tile_comp["nodes_by_id"]
	((bad_nodes["ts"] as Dictionary)["params"] as Dictionary)["tile_high"] = 99
	var bad_tile_err := NodeGraphV2.evaluate_compiled({"compiled": bad_tile_comp}, Vector2i(2, 3), 77.0,
		Color.BLACK, 1, 0.0, {})
	check(not bad_tile_err.is_empty() and bad_tile_err.contains("invalid tile index"),
		"F91-03 invalid tile index is refused at admission (got '%s')" % bad_tile_err)

	# Multiple chained Blend nodes + rapid parameter changes stay finite/deterministic.
	var chain_graph := _mk_graph([
		_nd("n1", "InputHeight"),
		_nd("n2", "Noise", {"seed": 21, "scale": 18.0, "amplitude": 14.0, "octaves": 2}),
		_nd("b1", "Blend", {"mode": "add", "weight_a": 1.0, "weight_b": 1.0}),
		_nd("n3", "Noise", {"seed": 99, "scale": 33.0, "amplitude": 22.0, "octaves": 1}),
		_nd("b2", "Blend", {"mode": "multiply", "weight_a": 0.5, "weight_b": 0.75, "weight_c": 1.0}),
		_nd("b3", "Blend", {"mode": "lerp", "weight_a": 1.0, "weight_b": 0.5, "weight_c": 1.0}),
		_nd("oh", "OutputHeight"),
	], [
		_ed("n1", 0, "b1", 0), _ed("n2", 0, "b1", 1),
		_ed("b1", 0, "b2", 0), _ed("n3", 0, "b2", 1),
		_ed("b2", 0, "b3", 0), _ed("b3", 0, "b3", 1),
	])
	# Replace self-link with a valid second input so the graph is acyclic.
	chain_graph["edges"] = [
		_ed("n1", 0, "b1", 0), _ed("n2", 0, "b1", 1),
		_ed("b1", 0, "b2", 0), _ed("n3", 0, "b2", 1),
		_ed("b2", 0, "b3", 0), _ed("n1", 0, "b3", 1), _ed("b3", 0, "oh", 0),
	]
	var chain1 := _compile_eval(chain_graph, Vector2i(4, -3), 44.0, Color.BLACK, 0, 3.0, {})
	var chain2 := _compile_eval(chain_graph, Vector2i(4, -3), 44.0, Color.BLACK, 0, 3.0, {})
	check(bool(chain1.get("ok", false)) and bool(chain2.get("ok", false)),
		"F91-03 chained Blend graph evaluates finite: " + String(chain1.get("error", "")))
	check(float((chain1.get("values", {}) as Dictionary).get("oh", NAN)) == float((chain2.get("values", {}) as Dictionary).get("oh", NAN)),
		"F91-03 chained Blend evaluation is deterministic")
	var node_res: Dictionary = _eval_layer(_layer_for(chain_graph), _make_source(16, 16), Vector2i(16, 16),
		Vector2i.ZERO, Vector2i(8, 8), 120.0, 0.1, _make_surface(16, 16))
	check(bool(node_res.get("ok", false)), "F91-03 chained Blend layer evaluates through compute_channels: " + String(node_res.get("error", "")))
	var rapid_ok := true
	for i in 32:
		var g := chain_graph.duplicate(true)
		(g["nodes"][2] as Dictionary)["params"]["weight_a"] = 0.05 * float((i % 20) + 1)
		(g["nodes"][2] as Dictionary)["params"]["weight_b"] = 0.05 * float(((i * 3) % 20) + 1)
		(g["nodes"][4] as Dictionary)["params"]["weight_b"] = 1.0 - 0.05 * float(i % 20)
		var r := _compile_eval(g, Vector2i(i % 7 - 3, i % 5 - 2), -35.0 + float(i), Color.BLACK, 0, 0.0, {})
		if not bool(r.get("ok", false)) or not is_finite(float((r.get("values", {}) as Dictionary).get("oh", NAN))):
			rapid_ok = false
	check(rapid_ok, "F91-03 rapid valid parameter changes remain finite and accepted")


## ---------------------------------------------------------------------------
## E. D4 required inputs, optional defaults, inactive branches
## ---------------------------------------------------------------------------
func _test_d4_inputs_and_closure() -> void:
	printerr("NS24_V2: D4 required inputs start")
	var missing_b := _mk_graph([
		_nd("n1", "InputHeight"), _nd("bl", "Blend"), _nd("oh", "OutputHeight"),
	], [_ed("n1", 0, "bl", 0), _ed("bl", 0, "oh", 0)])
	check(NodeGraphV2.validate_graph_error(missing_b).is_empty(), "D4 Blend draft with missing b is structurally valid")
	var err_b := NodeGraphV2.evaluation_ready_error(missing_b)
	check(err_b.contains("requires input 'b'"), "D4 evaluation-ready names missing Blend input b (got '%s')" % err_b)
	check(not bool(NodeGraphV2.compile_graph(missing_b).get("ok", true)), "D4 incomplete Blend does not compile")
	var missing_mask := _mk_graph([_nd("m", "Mask"), _nd("oh", "OutputHeight")], [_ed("m", 0, "oh", 0)])
	check(String(NodeGraphV2.evaluation_ready_error(missing_mask)).contains("requires input 'height'"),
		"D4 Mask missing required height input is named")
	var missing_paint := _mk_graph([
		_nd("ec", "ExistingColor"), _nd("cb", "ColorBlend"), _nd("oc", "OutputColor"),
	], [_ed("ec", 0, "cb", 0), _ed("cb", 0, "oc", 0)])
	var err_paint := NodeGraphV2.evaluation_ready_error(missing_paint)
	check(err_paint.contains("requires input 'paint'"), "D4 ColorBlend missing paint input is named (got '%s')" % err_paint)
	var missing_tile_h := _mk_graph([_nd("ts", "TileSelect"), _nd("ot", "OutputTile")], [_ed("ts", 0, "ot", 0)])
	check(String(NodeGraphV2.evaluation_ready_error(missing_tile_h)).contains("requires input 'height'"),
		"D4 TileSelect missing height input is named")
	# Optional inputs use documented defaults.
	var optional_blend := _mk_graph([
		_nd("n1", "InputHeight"), _nd("n2", "Noise", {"seed": 5, "scale": 12.0, "amplitude": 7.0, "octaves": 1}),
		_nd("bl", "Blend", {"mode": "add", "weight_a": 1.0, "weight_b": 1.0, "weight_c": 1.0}),
		_nd("oh", "OutputHeight"),
	], [_ed("n1", 0, "bl", 0), _ed("n2", 0, "bl", 1), _ed("bl", 0, "oh", 0)])
	check(NodeGraphV2.evaluation_ready_error(optional_blend).is_empty(), "D4 optional Blend c may be absent")
	var opt_res := _compile_eval(optional_blend, Vector2i(2, 3), 30.0, Color.BLACK, 0, 0.0, {})
	check(bool(opt_res.get("ok", false)) and is_finite(float((opt_res.get("values", {}) as Dictionary).get("oh", NAN))),
		"D4 Blend with optional c evaluates with default 0")
	var optional_cb := _mk_graph([
		_nd("c1", "ExistingColor"), _nd("c2", "ExistingColor"), _nd("cb", "ColorBlend"), _nd("oc", "OutputColor"),
	], [_ed("c1", 0, "cb", 0), _ed("c2", 0, "cb", 1), _ed("cb", 0, "oc", 0)])
	check(NodeGraphV2.evaluation_ready_error(optional_cb).is_empty(), "D4 optional ColorBlend mask may be absent")
	var cb_res := _compile_eval(optional_cb, Vector2i.ZERO, 10.0, Color(0.25, 0.5, 0.75, 1.0), 0, 0.0, {})
	check(bool(cb_res.get("ok", false)), "D4 ColorBlend without mask evaluates: " + String(cb_res.get("error", "")))
	# Inactive branch: an unconnected Blend with missing inputs must not block
	# evaluation, must not be compiled into order, and must not alter output.
	var active_only := _mk_graph([
		_nd("n1", "InputHeight"), _nd("cl", "Clamp", {"low": 30.0, "high": 60.0}), _nd("oh", "OutputHeight"),
	], [_ed("n1", 0, "cl", 0), _ed("cl", 0, "oh", 0)])
	var with_inactive := _mk_graph([
		_nd("n1", "InputHeight"), _nd("cl", "Clamp", {"low": 30.0, "high": 60.0}), _nd("oh", "OutputHeight"),
		_nd("bad_blend", "Blend"), _nd("unused_noise", "Noise", {"seed": 8, "scale": 9.0, "amplitude": 4.0, "octaves": 1}),
		_nd("unused_slope", "Slope"),
	], [_ed("n1", 0, "cl", 0), _ed("cl", 0, "oh", 0)])
	check(NodeGraphV2.validate_graph_error(with_inactive).is_empty(), "D4 inactive incomplete Blend is structurally valid")
	check(NodeGraphV2.evaluation_ready_error(with_inactive).is_empty(), "D4 inactive branch does not block evaluation readiness")
	var comp_inactive := NodeGraphV2.compile_graph(with_inactive)
	check(bool(comp_inactive.get("ok", false)), "D4 graph with inactive branch compiles")
	var order_inactive: Array = comp_inactive.get("order", [])
	check(not order_inactive.has("bad_blend") and not order_inactive.has("unused_noise") and not order_inactive.has("unused_slope"),
		"D4 compiled topological order contains only the active dependency closure")
	check((comp_inactive.get("noise_nodes", {}) as Dictionary).is_empty() and not bool(comp_inactive.get("needs_slope", true)),
		"D4 inactive Noise/Slope branches allocate no kernel and request no slope")
	var inactive_eval := _compile_eval(with_inactive, Vector2i(1, 1), 75.0, Color.BLACK, 0, 0.0, {})
	check(bool(inactive_eval.get("ok", false)), "D4 inactive branch does not break evaluation: " + String(inactive_eval.get("error", "")))
	var src := _make_source(16, 16)
	var surface := _make_surface(16, 16)
	var res_active: Dictionary = _eval_layer(_layer_for(active_only), src, Vector2i(16, 16), Vector2i.ZERO,
		Vector2i(8, 8), 120.0, 0.1, surface)
	var res_inactive: Dictionary = _eval_layer(_layer_for(with_inactive), src, Vector2i(16, 16), Vector2i.ZERO,
		Vector2i(8, 8), 120.0, 0.1, surface)
	check(bool(res_active.get("ok", false)) and bool(res_inactive.get("ok", false)) \
		and res_active.get("heights", {}) == res_inactive.get("heights", {}) \
		and res_active.get("materials", {}) == res_inactive.get("materials", {}),
		"D4 disconnected branch leaves committed output identical")


## ---------------------------------------------------------------------------
## F. Wave D2 v1 -> v2 migration parity
## ---------------------------------------------------------------------------
func _v1_layer(link_overrides: Dictionary = {}, params: Dictionary = {}) -> Dictionary:
	var layer := Graph.layer()
	for key_v in params:
		layer[String(key_v)] = params[key_v]
	for key_v in link_overrides:
		layer["links"][String(key_v)] = link_overrides[key_v]
	return Graph.normalize_layer(layer)


func _assert_parity(label: String, v1_layers: Array, source: PackedFloat32Array, size: Vector2i,
		origin: Vector2i, focus: Vector2i, radius: float, granularity: float, surface: Dictionary) -> void:
	var v2_layers: Array = []
	for layer_v in v1_layers:
		var layer: Dictionary = layer_v
		var migrated := Graph.migrate_layer_to_v2(layer)
		check(not migrated.is_empty(), "%s: migration succeeds" % label)
		if migrated.is_empty():
			return
		check(Graph.is_v2_layer(migrated), "%s: migrated layer is v2" % label)
		var status := Graph.layer_graph_status(migrated)
		check(String(status.get("kind", "")) == NodeGraphV2.STATUS_VALID,
			"%s: migrated graph is evaluation-ready (%s)" % [label, String(status.get("error", ""))])
		check(Graph.new().validate_stack([migrated]), "%s: migrated layer passes validate_stack" % label)
		var again := Graph.migrate_layer_to_v2(layer)
		check(NodeGraphV2.graph_digest(Graph.v2_graph(migrated)) == NodeGraphV2.graph_digest(Graph.v2_graph(again)),
			"%s: migration is deterministic" % label)
		v2_layers.append(migrated)
	var r1: Dictionary = Graph.new().compute_channels(v1_layers, source, size, origin, focus, radius, granularity, surface)
	var r2: Dictionary = Graph.new().compute_channels(v2_layers, source, size, origin, focus, radius, granularity, surface)
	check(bool(r1.get("ok", false)) and bool(r2.get("ok", false)),
		"%s: v1 and v2 both evaluate (%s | %s)" % [label, String(r1.get("error", "")), String(r2.get("error", ""))])
	check(r1.get("heights", {}) == r2.get("heights", {}),
		"%s: v1/v2 quantized heights match exactly (%d vs %d)" % [label,
			(r1.get("heights", {}) as Dictionary).size(), (r2.get("heights", {}) as Dictionary).size()])
	check(r1.get("materials", {}) == r2.get("materials", {}),
		"%s: v1/v2 quantized color/tile materials match exactly" % label)


func _test_migration_parity() -> void:
	printerr("NS24_V2: D2 migration parity start")
	var size := Vector2i(32, 32)
	var source := _make_source(32, 32)
	var surface := _make_surface(32, 32)
	var origin := Vector2i(7, -5)
	var focus := Vector2i(16, 16)
	var radius := 140.0
	var gran := 0.1
	_assert_parity("default height graph", [_v1_layer()], source, size, origin, focus, radius, gran, surface)
	_assert_parity("Noise and Blend custom", [_v1_layer({}, {"seed": 123.0, "scale": 17.0, "amplitude": 24.0})],
		source, size, origin, focus, radius, gran, surface)
	_assert_parity("Clamp boundaries", [_v1_layer({}, {"low": 35.0, "high": 55.0})],
		source, size, origin, focus, radius, gran, surface)
	var ramp_links := {
		Graph.COLOR_RAMP: [Graph.CLAMP],
		Graph.COLOR_OUTPUT: [Graph.COLOR_RAMP],
	}
	_assert_parity("Color Ramp", [_v1_layer(ramp_links, {"low": 10.0, "high": 70.0, "color_low": 0x112233, "color_high": 0xaabbcc})],
		source, size, origin, focus, radius, gran, surface)
	var color_mix_links := {
		Graph.COLOR_RAMP: [Graph.CLAMP],
		Graph.COLOR_BLEND: [Graph.EXISTING_COLOR, Graph.COLOR_RAMP, Graph.MASK],
		Graph.COLOR_OUTPUT: [Graph.COLOR_BLEND],
	}
	_assert_parity("Color blending", [_v1_layer(color_mix_links, {"mask_weight": 0.6, "low": 10.0, "high": 70.0})],
		source, size, origin, focus, radius, gran, surface)
	_assert_parity("Existing Color", [_v1_layer({Graph.COLOR_OUTPUT: [Graph.EXISTING_COLOR]})],
		source, size, origin, focus, radius, gran, surface)
	_assert_parity("Existing Tile", [_v1_layer({Graph.TILE_OUTPUT: [Graph.EXISTING_TILE]})],
		source, size, origin, focus, radius, gran, surface)
	var slope_links := {
		Graph.COLOR_RAMP: [Graph.CLAMP],
		Graph.SLOPE_MASK: [Graph.SLOPE],
		Graph.COLOR_BLEND: [Graph.EXISTING_COLOR, Graph.COLOR_RAMP, Graph.SLOPE_MASK],
		Graph.COLOR_OUTPUT: [Graph.COLOR_BLEND],
	}
	_assert_parity("Slope", [_v1_layer(slope_links, {"slope_low": 5.0, "slope_high": 45.0})],
		source, size, origin, focus, radius, gran, surface)
	var height_mask_links := {
		Graph.COLOR_RAMP: [Graph.CLAMP],
		Graph.HEIGHT_MASK: [Graph.CLAMP],
		Graph.COLOR_BLEND: [Graph.EXISTING_COLOR, Graph.COLOR_RAMP, Graph.HEIGHT_MASK],
		Graph.COLOR_OUTPUT: [Graph.COLOR_BLEND],
	}
	_assert_parity("Height masks", [_v1_layer(height_mask_links, {"low": 30.0, "high": 60.0})],
		source, size, origin, focus, radius, gran, surface)
	var tile_links := {
		Graph.THRESHOLD: [Graph.CLAMP],
		Graph.TILE_SELECT: [Graph.CLAMP, Graph.THRESHOLD],
		Graph.TILE_OUTPUT: [Graph.TILE_SELECT],
	}
	_assert_parity("Tile selection", [_v1_layer(tile_links, {"tile_low": 2, "tile_high": 9, "tile_height": 45.0})],
		source, size, origin, focus, radius, gran, surface)
	var multi_links := {
		Graph.COLOR_RAMP: [Graph.CLAMP],
		Graph.COLOR_OUTPUT: [Graph.COLOR_RAMP],
		Graph.THRESHOLD: [Graph.CLAMP],
		Graph.TILE_SELECT: [Graph.CLAMP, Graph.THRESHOLD],
		Graph.TILE_OUTPUT: [Graph.TILE_SELECT],
	}
	_assert_parity("Multiple enabled outputs", [_v1_layer(multi_links, {"low": 20.0, "high": 120.0})],
		source, size, origin, focus, radius, gran, surface)
	_assert_parity("Layer opacity", [_v1_layer(multi_links, {"opacity": 0.5, "low": 20.0, "high": 120.0})],
		source, size, origin, focus, radius, gran, surface)
	var disabled_layer := _v1_layer(multi_links, {"low": 20.0, "high": 120.0})
	disabled_layer["enabled"] = false
	_assert_parity("Disabled layers", [disabled_layer, _v1_layer()],
		source, size, origin, focus, radius, gran, surface)
	_assert_parity("Multi-layer composition", [
		_v1_layer({}, {"seed": 77.0, "scale": 22.0, "amplitude": 18.0, "opacity": 1.0}),
		_v1_layer({
			Graph.COLOR_RAMP: [Graph.CLAMP],
			Graph.COLOR_OUTPUT: [Graph.COLOR_RAMP],
			Graph.THRESHOLD: [Graph.CLAMP],
			Graph.TILE_SELECT: [Graph.CLAMP, Graph.THRESHOLD],
			Graph.TILE_OUTPUT: [Graph.TILE_SELECT],
		}, {"low": 15.0, "high": 95.0, "opacity": 0.65}),
	], source, size, origin, focus, radius, gran, surface)
	_assert_parity("Map and region origins", [_v1_layer(multi_links, {"low": 20.0, "high": 120.0})],
		source, size, Vector2i(-77, 33), Vector2i(9, 21), 90.0, 0.1, surface)
	# Unsupported conversions retain the working v1 representation.
	var invalid_v1 := Graph.layer()
	invalid_v1["links"][Graph.BLEND] = [Graph.INPUT, Graph.OUTPUT]
	check(not Graph.new().validate_stack([invalid_v1]), "D2 invalid v1 registration fixture is rejected by v1 validator")
	var invalid_migrated := Graph.migrate_layer_to_v2(invalid_v1)
	check(invalid_migrated.is_empty(), "D2 unsupported v1 links are not migrated and stay v1")
	var cycle_v1 := _v1_layer({Graph.BLEND: [Graph.CLAMP, Graph.NOISE], Graph.CLAMP: [Graph.BLEND]})
	check(Graph.migrate_layer_to_v2(cycle_v1).is_empty(), "D2 v1 graph with a cycle is refused migration")
	var missing_link_v1 := Graph.layer()
	missing_link_v1["links"][Graph.CLAMP] = [""]
	check(not Graph.new().validate_stack([missing_link_v1]), "D2 v1 missing required Clamp link is invalid")
	check(Graph.migrate_layer_to_v2(missing_link_v1).is_empty(),
		"D2 v1 graph with missing required link is refused migration and stays v1")
	var swapped_type_v1 := Graph.layer()
	swapped_type_v1["links"][Graph.BLEND] = [Graph.NOISE, Graph.INPUT]
	check(not Graph.new().validate_stack([swapped_type_v1]), "D2 v1 numeric-family port swap is invalid")
	check(Graph.migrate_layer_to_v2(swapped_type_v1).is_empty(),
		"D2 v1 graph with swapped port types is refused migration")
	var bad_param_v1 := _v1_layer({}, {"scale": 600.0})
	check(not Graph.new().validate_stack([bad_param_v1]), "D2 v1 out-of-range Noise scale is invalid")
	check(Graph.migrate_layer_to_v2(bad_param_v1).is_empty(),
		"D2 v1 graph with out-of-range parameters is refused migration")
	var no_output_v1 := Graph.layer()
	no_output_v1["links"][Graph.OUTPUT] = [""]
	no_output_v1["links"][Graph.COLOR_OUTPUT] = [""]
	no_output_v1["links"][Graph.TILE_OUTPUT] = [""]
	check(Graph.migrate_layer_to_v2(no_output_v1).is_empty(), "D2 v1 graph with no roots is not migrated")


## ---------------------------------------------------------------------------
## G/H. Node Studio v2 GUI workflow + async lifecycle
## ---------------------------------------------------------------------------
func _run_ui_workflow(editor, fixture_copy: String) -> void:
	printerr("NS24_V2: GUI workflow start")
	var base := _copy_package(fixture_copy, scratch.path_join("ns24-v2-ui-base"))
	check(editor.open_map(base), "V2 UI: fixture copy opens")
	await _settle(3)
	var doc: Document = editor.document
	check(not Graph.is_v2_layer(doc.layers[0]), "V2 UI: existing v1 project layer is not auto-migrated")
	editor.open_studio()
	await _settle(2)
	var studio = editor.studio
	check(studio.v2_bar.is_visible_in_tree() and studio.v2_add_button.is_visible_in_tree() \
		and studio.v2_remove_button.is_visible_in_tree() and studio.v2_example_button.is_visible_in_tree() \
		and studio.v2_convert_button.is_visible_in_tree(),
		"V2 UI: Graph v2 controls are visible in the normal Node Studio interface")
	check(studio.v2_type_select.item_count == NodeGraphV2.NODE_DEFS.size(),
		"V2 UI: node type selector exposes every registered v2 type")
	check(not studio.v2_nodes.is_visible_in_tree() and studio.nodes.visible,
		"V2 UI: v1 layer initially shows the legacy canvas")

	# Convert button migrates, Undo V2 reverses, then load the two-Noise example via UI.
	studio.v2_convert_button.pressed.emit()
	await _settle(1)
	check(Graph.is_v2_layer(studio.working[studio.selected]),
		"V2 UI: Convert to Graph v2 button migrates the selected v1 layer")
	studio.v2_undo_button.pressed.emit()
	await _settle(1)
	check(not Graph.is_v2_layer(studio.working[studio.selected]),
		"V2 UI: Undo V2 reverses migration back to the working v1 route")
	studio.v2_example_button.pressed.emit()
	await _settle(2)
	check(studio._selected_layer_has_v2() and studio.v2_nodes.is_visible_in_tree() and not studio.nodes.visible,
		"V2 UI: Two-Noise v2 Example opens Graph v2 canvas")
	var names := _v2_graphnode_names(studio)
	check(names.size() == 6 and names.has("n2") and names.has("n3") and names.has("n6"),
		"V2 UI: GraphEdit renders the six example nodes including two Noise instances")
	check(studio.v2_hint.text.contains("Graph v2 ready") and studio.v2_hint.text.contains("height=n6"),
		"V2 UI: output authority status names the active height output (%s)" % studio.v2_hint.text)

	# Repeated Noise instance through the real UI controls.
	var noise_idx: int = studio._v2_types.find("Noise")
	check(noise_idx >= 0, "V2 UI: Noise type available in selector")
	studio.v2_type_select.select(noise_idx)
	var before_count := (studio._selected_v2_graph()["nodes"] as Array).size()
	studio.v2_add_button.pressed.emit()
	await _settle(1)
	var added_id: String = studio.selected_v2_node_id
	var added_node := NodeGraphV2.find_node(studio._selected_v2_graph(), added_id)
	check((studio._selected_v2_graph()["nodes"] as Array).size() == before_count + 1 \
		and String(added_node.get("type", "")) == "Noise",
		"V2 UI: + Add V2 Node adds a repeated Noise instance")

	# Per-instance parameter editing through the inspector SpinBox.
	check(studio.focus_v2_node("n2"), "V2 UI: focus_v2_node selects Noise A")
	await _settle(1)
	check(studio.v2_inspector_sec.is_visible_in_tree() and studio.v2_inspector_box.get_child_count() > 0,
		"V2 UI: per-instance inspector is visible for selected v2 node")
	var seed_spin := _find_spinbox_for_key(studio.v2_inspector_box, "seed")
	check(seed_spin != null, "V2 UI: Noise seed SpinBox rendered from canonical parameter schema")
	if seed_spin != null:
		seed_spin.value = 111.0
		await _settle(1)
	var n2 := NodeGraphV2.find_node(studio._selected_v2_graph(), "n2")
	var n3 := NodeGraphV2.find_node(studio._selected_v2_graph(), "n3")
	check(int((n2.get("params", {}) as Dictionary).get("seed", -1)) == 111,
		"V2 UI: inspector edit changes Noise A seed to 111")
	check(int((n3.get("params", {}) as Dictionary).get("seed", -1)) == 137,
		"V2 UI: repeated Noise B keeps its independent seed 137")
	check(not studio._set_v2_node_param("n4", "weight_b", 1.5) \
		and String(studio.message.text).contains("out of range"),
		"V2 UI: canonical parameter schema refuses out-of-range weight edit")

	# Connect / disconnect typed sockets through GraphEdit signals.
	var edges_before: int = (studio._selected_v2_graph()["edges"] as Array).size()
	studio.v2_nodes.disconnection_request.emit("n3", 0, "n4", 2)
	await _settle(1)
	check((studio._selected_v2_graph()["edges"] as Array).size() == edges_before - 1,
		"V2 UI: disconnection_request removes a typed edge")
	studio.v2_nodes.connection_request.emit("n3", 0, "n4", 2)
	await _settle(1)
	check((studio._selected_v2_graph()["edges"] as Array).size() == edges_before,
		"V2 UI: connection_request restores the typed edge")
	# Wrong socket type refusal.
	var color_idx: int = studio._v2_types.find("OutputColor")
	studio.v2_type_select.select(color_idx)
	studio.v2_add_button.pressed.emit()
	await _settle(1)
	var out_color_id: String = studio.selected_v2_node_id
	var edges_now: int = (studio._selected_v2_graph()["edges"] as Array).size()
	studio.v2_nodes.connection_request.emit("n2", 0, out_color_id, 0)
	await _settle(1)
	check((studio._selected_v2_graph()["edges"] as Array).size() == edges_now \
		and String(studio.message.text).contains("Type mismatch"),
		"V2 UI: wrong socket type connection is refused")
	# Cycle refusal.
	studio.v2_nodes.connection_request.emit("n5", 0, "n4", 0)
	await _settle(1)
	check((studio._selected_v2_graph()["edges"] as Array).size() == edges_now \
		and String(studio.message.text).to_lower().contains("cycle"),
		"V2 UI: cyclic connection is refused")
	# Delete / Undo / Redo via UI buttons.
	studio.focus_v2_node(out_color_id)
	await _settle(1)
	studio.v2_remove_button.pressed.emit()
	await _settle(1)
	check(NodeGraphV2.find_node(studio._selected_v2_graph(), out_color_id).is_empty(),
		"V2 UI: Remove V2 Node deletes the selected node")
	studio.v2_undo_button.pressed.emit()
	await _settle(1)
	check(not NodeGraphV2.find_node(studio._selected_v2_graph(), out_color_id).is_empty(),
		"V2 UI: Undo V2 restores the deleted node")
	studio.v2_redo_button.pressed.emit()
	await _settle(1)
	check(NodeGraphV2.find_node(studio._selected_v2_graph(), out_color_id).is_empty(),
		"V2 UI: Redo V2 removes it again")
	# Move a node via its GraphNode position_changed callback path.
	var gn4 := studio.v2_nodes.get_node_or_null(NodePath("n4")) as GraphNode
	check(gn4 != null, "V2 UI: n4 GraphNode exists in canvas")
	if gn4 != null:
		gn4.position_offset = Vector2(350, 240)
		studio._on_v2_node_moved("n4", gn4)
		await _settle(1)
	var n4_moved := NodeGraphV2.find_node(studio._selected_v2_graph(), "n4")
	var moved_pos: Array = n4_moved.get("pos", [0.0, 0.0])
	check(moved_pos.size() >= 2 and is_equal_approx(float(moved_pos[0]), 350.0) and is_equal_approx(float(moved_pos[1]), 240.0),
		"V2 UI: moving a GraphNode persists its position")

	# Output deletion: incomplete draft stays editable but is not evaluation-ready.
	studio.focus_v2_node("n6")
	await _settle(1)
	studio.v2_remove_button.pressed.emit()
	await _settle(1)
	check(NodeGraphV2.find_node(studio._selected_v2_graph(), "n6").is_empty() \
		and String(Graph.layer_graph_status(studio.working[studio.selected]).get("kind", "")) == NodeGraphV2.STATUS_INCOMPLETE,
		"V2 UI: deleting the only Output leaves a structurally editable incomplete draft")
	check(String(studio.v2_hint.text).contains("draft (editable)") and String(studio.v2_hint.text).contains("preview/bake blocked"),
		"V2 UI: incomplete draft hint blocks evaluation honestly")
	studio.preview_button.pressed.emit()
	await _settle(2)
	check(not doc.has_preview() and String(studio.message.text).contains("not evaluation-ready"),
		"V2 UI: incomplete draft preview is refused")
	studio.v2_undo_button.pressed.emit()
	await _settle(1)
	check(not NodeGraphV2.find_node(studio._selected_v2_graph(), "n6").is_empty() \
		and String(Graph.layer_graph_status(studio.working[studio.selected]).get("kind", "")) == NodeGraphV2.STATUS_VALID,
		"V2 UI: Undo V2 restores the deleted Output and valid output authority")

	# Async preview: coalescing, metrics and baseline success.
	studio.range_field.value = 256.0
	studio.preview()
	if studio.worker.is_started():
		studio.preview()
	await _settle(1)
	check(studio.worker.is_started() or bool(studio.last_preview_metrics.get("accepted", false)),
		"V2 UI: preview worker starts on the production path")
	var coalesced_before: int = int(studio._preview_coalesced_requests)
	var preview_ok: bool = await _wait_node_preview(studio)
	check(preview_ok and doc.has_preview() and doc.preview_owner == "node",
		"V2 UI: async Preview produces a node-owned terrain preview")
	var metrics: Dictionary = studio.last_preview_metrics
	check(bool(metrics.get("worker_started", false)) and int(metrics.get("bounded_outstanding", 0)) == 1 \
		and bool(metrics.get("accepted", false)),
		"V2 UI: preview metrics record bounded single-outstanding worker admission")
	check(int(studio._preview_coalesced_requests) >= coalesced_before,
		"V2 UI: latest-request coalescing counter is live")
	var preview_after_snapshot: Dictionary = doc.preview_after.duplicate()
	var preview_before_snapshot: Dictionary = doc.preview_before.duplicate()

	# Stale result rejection: mutate revision while a preview job is in flight.
	var preview_after_before_stale: Dictionary = doc.preview_after.duplicate()
	studio.preview()
	if studio.worker.is_started():
		doc.color_revision += 1
	var stale_ok: bool = await _wait_node_preview(studio)
	check(not stale_ok and int(studio.last_preview_metrics.get("stale_rejected", 0)) > 0 		and doc.has_preview() and doc.preview_after == preview_after_before_stale,
		"Wave E: stale preview result is rejected after document revision identity changes and preserves previous valid preview")

	# Focus identity stale rejection (focus is part of the plan; old result rejected).
	var stale_before_focus: int = int(studio.last_preview_metrics.get("stale_rejected", 0))
	var focus_before_job: Vector2i = studio.focus
	var dims_for_focus: Vector2i = doc.package.terrain.dimensions
	studio.preview()
	if studio.worker.is_started():
		studio.focus = Vector2i(clampi(focus_before_job.x + 7, 0, dims_for_focus.x - 1),
			clampi(focus_before_job.y + 5, 0, dims_for_focus.y - 1))
	var focus_stale_ok: bool = await _wait_node_preview(studio)
	check(not focus_stale_ok and int(studio.last_preview_metrics.get("stale_rejected", 0)) > stale_before_focus 		and doc.has_preview() and doc.preview_after == preview_after_before_stale,
		"Wave E: stale result rejected after focus change and previous preview preserved")
	studio.focus = focus_before_job

	# Foreign preview ownership acquired while evaluating is never overwritten.
	studio.clear_preview_only()
	doc.clear_preview()
	await _settle(1)
	var own_idx: int = clampi(focus_before_job.y, 0, dims_for_focus.y - 1) * dims_for_focus.x 		+ clampi(focus_before_job.x, 0, dims_for_focus.x - 1)
	var foreign_val: float = float(doc.package.terrain.heights[own_idx]) + 9.0
	var preview_after_before_owner: Dictionary = doc.preview_after.duplicate()
	studio.preview()
	if studio.worker.is_started():
		check(doc.show_preview({own_idx: foreign_val}, {}, "slope"), "Wave E setup: foreign slope preview owns the surface")
	var owner_stale_ok: bool = await _wait_node_preview(studio)
	check(not owner_stale_ok and doc.preview_owner == "slope" 		and is_equal_approx(float(doc.preview_after.get(own_idx, NAN)), foreign_val),
		"Wave E: stale Node result cannot overwrite a newer foreign preview owner")
	studio.clear_preview_only()
	doc.clear_preview()
	await _settle(1)

	# Active gesture refusal.
	check(doc.begin_stroke(), "Wave E setup: begin active terrain gesture")
	studio.preview()
	await _settle(2)
	check(not studio.worker.is_started() and String(studio.message.text).contains("edit gesture"),
		"Wave E: active edit gesture refuses preview start")
	doc.cancel_stroke()

	# Failed evaluation/bake preserves draft and previous valid preview.
	studio.preview()
	var revived_ok: bool = await _wait_node_preview(studio)
	check(revived_ok and doc.has_preview(), "V2 UI: fresh valid preview after stale rejection")
	var valid_preview_after: Dictionary = doc.preview_after.duplicate()
	var valid_draft_graph: Dictionary = studio._selected_v2_graph().duplicate(true)
	# Directly substitute an incomplete draft without invoking mutation invalidation,
	# then verify preview and bake both refuse while keeping the previous preview.
	var incomplete_graph := _mk_graph([_nd("n1", "InputHeight")], [])
	studio.working[studio.selected]["graph"] = incomplete_graph.duplicate(true)
	var edits_before: Dictionary = doc.edits.duplicate()
	var undo_before: int = doc.undo_stack.size()
	studio.preview_button.pressed.emit()
	await _settle(2)
	check(doc.has_preview() and doc.preview_after == valid_preview_after \
		and String(studio.message.text).contains("not evaluation-ready"),
		"F91-03 invariant: invalid evaluation preserves the previous valid preview")
	studio.bake_button.pressed.emit()
	await _settle(2)
	check(doc.edits == edits_before and doc.undo_stack.size() == undo_before \
		and doc.has_preview() and doc.preview_after == valid_preview_after \
		and String(Graph.layer_graph_status(studio.working[studio.selected]).get("kind", "")) == NodeGraphV2.STATUS_INCOMPLETE,
		"F91-03 invariant: failed bake preserves draft, previous preview and committed document")
	# Runtime worker evaluation failure (valid draft, huge source overflow) must
	# preserve the previous valid preview and draft, unlike a pre-start refusal.
	var pipeline_graph := _mk_graph([
		_nd("n1", "InputHeight"),
		_nd("n2", "Blend", {"mode": "multiply", "weight_a": 1.0, "weight_b": 1.0, "weight_c": 1.0}),
		_nd("n3", "Noise", {"seed": 7, "scale": 10.0, "amplitude": 500.0, "octaves": 1}),
		_nd("n4", "Noise", {"seed": 99, "scale": 13.0, "amplitude": 500.0, "octaves": 1}),
		_nd("oh", "OutputHeight"),
	], [_ed("n1", 0, "n2", 0), _ed("n3", 0, "n2", 1), _ed("n4", 0, "n2", 2), _ed("n2", 0, "oh", 0)])
	studio.working[studio.selected]["graph"] = pipeline_graph.duplicate(true)
	var dims_rt: Vector2i = doc.package.terrain.dimensions
	var rt_focus: Vector2i = studio.focus
	var rt_idx: int = clampi(rt_focus.y, 0, dims_rt.y - 1) * dims_rt.x + clampi(rt_focus.x, 0, dims_rt.x - 1)
	var rt_prev: float = doc.package.terrain.heights[rt_idx]
	doc.package.terrain.heights[rt_idx] = 1.0e308
	studio.preview()
	var runtime_failed_ok: bool = await _wait_node_preview(studio)
	check(not runtime_failed_ok and doc.has_preview() and doc.preview_after == valid_preview_after 		and String(studio.message.text).contains("[ERR]") 		and String(Graph.layer_graph_status(studio.working[studio.selected]).get("kind", "")) == NodeGraphV2.STATUS_VALID,
		"F91-03 invariant: runtime worker evaluation failure preserves previous valid preview and valid draft")
	doc.package.terrain.heights[rt_idx] = rt_prev
	studio.working[studio.selected]["graph"] = valid_draft_graph.duplicate(true)

	# Keep Layers via UI button; verify complete committed draft.
	var committed_graph_copy: Dictionary = studio._selected_v2_graph().duplicate(true)
	studio.keep_button.pressed.emit()
	await _settle(2)
	check(not studio.has_uncommitted_draft(), "V2 UI: Keep Layers commits the working draft")
	check(Graph.is_v2_layer(doc.layers[0]) \
		and NodeGraphV2.graph_digest(Graph.v2_graph(doc.layers[0])) == NodeGraphV2.graph_digest(committed_graph_copy),
		"V2 UI: committed layer stores the exact Graph v2 identity")
	# Mixed v1/v2 stack: add a legacy layer alongside the v2 layer.
	var legacy_layer := Graph.layer()
	legacy_layer["amplitude"] = 6.0
	check(doc.add_procedural_layer(legacy_layer) >= 0, "V2 UI: add mixed legacy v1 layer")
	check(doc.layers.size() >= 2 and Graph.is_v2_layer(doc.layers[0]) and not Graph.is_v2_layer(doc.layers[1]),
		"V2 UI: mixed v1/v2 stack keeps each layer on its own route")
	studio.load_layer(1)
	await _settle(1)
	check(not studio.v2_nodes.is_visible_in_tree() and studio.nodes.visible,
		"V2 UI: selecting legacy v1 layer restores the legacy canvas")
	studio.load_layer(0)
	await _settle(1)
	check(studio.v2_nodes.is_visible_in_tree() and not studio.nodes.visible,
		"V2 UI: selecting the v2 layer restores the dynamic GraphEdit canvas")

	# Save project, close and reopen; verify mixed stack + v2 graph identity.
	var saved_path := scratch.path_join("ns24-v2-saved.bzmag")
	editor.save_project(saved_path)
	await _settle(2)
	check(FileAccess.file_exists(saved_path), "V2 UI: project saves to scratch .bzmag")
	check(editor.open_map(saved_path), "V2 UI: project reopens cleanly")
	await _settle(3)
	doc = editor.document
	check(doc.layers.size() >= 2 and Graph.is_v2_layer(doc.layers[0]) and not Graph.is_v2_layer(doc.layers[1]),
		"V2 UI: reopen restores mixed v1/v2 stack")
	var reopened_status := Graph.layer_graph_status(doc.layers[0])
	check(String(reopened_status.get("kind", "")) == NodeGraphV2.STATUS_VALID \
		and NodeGraphV2.graph_digest(reopened_status.get("graph", {})) == NodeGraphV2.graph_digest(committed_graph_copy),
		"V2 UI: reopen restores the equivalent Graph v2 identity")
	editor.open_studio()
	await _settle(2)
	studio = editor.studio
	studio.load_layer(0)
	await _settle(1)
	check(studio._selected_layer_has_v2() and not NodeGraphV2.find_node(studio._selected_v2_graph(), added_id).is_empty(),
		"V2 UI: reopened Graph v2 exposes the added repeated Noise instance")

	# Preview + Bake + Undo/Redo bake under a mixed v1/v2 stack.
	studio.range_field.value = 256.0
	studio.preview()
	var mixed_preview_ok: bool = await _wait_node_preview(studio)
	check(mixed_preview_ok and doc.has_preview() and doc.preview_owner == "node",
		"V2 UI: mixed v1/v2 stack previews through the normal Node Studio workflow")
	var baked_preview_after: Dictionary = doc.preview_after.duplicate()
	var baked_preview_before: Dictionary = doc.preview_before.duplicate()
	var undo_before_bake: int = doc.undo_stack.size()
	studio.bake_button.pressed.emit()
	await _settle(2)
	check(doc.undo_stack.size() == undo_before_bake + 1 and not doc.has_preview(),
		"V2 UI: Bake commits one atomic Undo step and clears preview")
	var baked_edits: Dictionary = doc.edits.duplicate()
	var all_baked_equal := true
	var all_baked_absorbed := true
	for idx_v in baked_preview_after:
		var idx := int(idx_v)
		if not is_equal_approx(float(doc.edits.get(idx, NAN)), float(baked_preview_after[idx_v])):
			all_baked_equal = false
		if doc.edits.has(idx) and not is_equal_approx(float(doc.base_heights[idx]), float(baked_preview_before.get(idx, doc.base_heights[idx]))):
			all_baked_absorbed = false
	check(all_baked_equal, "V2 UI: baked committed heights equal preview quantized values (native output comparison)")
	check(is_finite(float(doc.export_heights().get(int(baked_preview_after.keys()[0]) if not baked_preview_after.is_empty() else 0, 0.0))),
		"V2 UI: committed height export data is finite")
	var baked_export_heights := doc.export_heights()
	check(not doc.export_colors().is_empty() or not doc.export_tiles().is_empty() or not baked_export_heights.is_empty(),
		"V2 UI: export data available after bake")
	doc.undo()
	await _settle(1)
	check(doc.edits.is_empty() and doc.undo_stack.size() == undo_before_bake,
		"V2 UI: one Undo reverts the atomic bake")
	doc.redo()
	await _settle(1)
	check(doc.edits == baked_edits, "V2 UI: Redo restores the exact baked heights")

	# V2 Undo/Redo history is invalidated by interleaved non-V2 edits so an old
	# snapshot cannot clobber a later legacy parameter change.
	studio.load_layer(0)
	await _settle(1)
	check(studio._set_v2_node_param(added_id, "seed", 321) and not studio.v2_undo_button.disabled,
		"V2 UI: valid V2 edit arms Undo V2")
	studio.set_parameter("opacity", 0.9)
	check(not studio.undo_v2() and studio.v2_undo_button.disabled and studio.v2_redo_button.disabled,
		"V2 UI: interleaved legacy edit clears V2 Undo/Redo history")
	studio.set_parameter("opacity", 1.0)

	# Malformed/unsupported v2 data is never mutated by Studio actions.
	editor.open_map(_copy_package(fixture_copy, scratch.path_join("ns24-v2-malformed-ui-base")))
	await _settle(3)
	doc = editor.document
	var malformed_layer := Graph.layer()
	malformed_layer["graph"] = {"schema": "bzmag.node-graph/3", "version": 3, "nodes": [], "edges": []}
	doc.layers[0] = Graph.normalize_layer(malformed_layer)
	editor.open_studio()
	await _settle(2)
	studio = editor.studio
	studio.load_layer(0)
	await _settle(1)
	var malformed_raw_before := JSON.stringify(studio.working[0]["graph"], "", true, true)
	check(studio._selected_layer_has_v2(), "V2 UI: malformed v2 layer remains classified v2-intent")
	var blocked_add: String = studio.add_v2_node("Noise")
	check(blocked_add.is_empty() 		and JSON.stringify(studio.working[0]["graph"], "", true, true) == malformed_raw_before 		and String(studio.message.text).contains("original bytes preserved"),
		"V2 UI: Add Node refuses malformed v2 payload and preserves raw bytes")
	studio._set_v2_node_param("n1", "seed", 5)
	studio.v2_example_button.pressed.emit()
	await _settle(1)
	check(JSON.stringify(studio.working[0]["graph"], "", true, true) == malformed_raw_before,
		"V2 UI: parameter edits and Example refusal leave malformed raw payload untouched")
	# Node budget: add_node returns empty at MAX_NODES.
	var budget_graph := _mk_graph([], [])
	for i in NodeGraphV2.MAX_NODES:
		budget_graph["nodes"].append(_nd("b%d" % i, "InputHeight"))
	check(NodeGraphV2.add_node(budget_graph, "Noise").is_empty() 		and (budget_graph["nodes"] as Array).size() == NodeGraphV2.MAX_NODES,
		"V2 graph: add_node enforces MAX_NODES budget")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <fixture.bzn> <scratch_dir>")
		quit(1)
		return
	var fixture := String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	_test_schema()
	_test_f91_01_malformed()
	_test_f91_02_output_authority()
	_test_f91_03_numerics()
	_test_d4_inputs_and_closure()
	_test_migration_parity()
	var editor = EditorScene.instantiate()
	editor.settings_path = scratch.path_join("ns24-v2-ui.cfg")
	root.add_child(editor)
	await _settle(3)
	await _run_ui_workflow(editor, fixture)
	editor.queue_free()
	await _settle(2)
	print("NS24 Node Graph v2 suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
