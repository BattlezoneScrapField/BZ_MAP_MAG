extends RefCounted

const Terrain := preload("res://formats/terrain_v5.gd")
const NodeGraphV2 := preload("res://nodes/node_graph_v2.gd")

enum Port { HEIGHT, DELTA, RGB, TILE, SLOPE, MASK }

const INPUT := "Input"
const NOISE := "Noise"
const BLEND := "Blend"
const CLAMP := "Clamp"
const OUTPUT := "Output"
const EXISTING_COLOR := "Existing Color"
const EXISTING_TILE := "Existing Tile"
const SLOPE := "Slope"
const MASK := "Mask"
const COLOR_BLEND := "Blend Color"
const COLOR_RAMP := "Color Ramp"
const HEIGHT_MASK := "Height Range Mask"
const SLOPE_MASK := "Slope Mask"
const THRESHOLD := "Threshold"
const TILE_SELECT := "Tile Select"
const COLOR_OUTPUT := "Color Output"
const TILE_OUTPUT := "Tile Output"
const NODE_NAMES := [INPUT, NOISE, BLEND, CLAMP, OUTPUT, EXISTING_COLOR, EXISTING_TILE, SLOPE, MASK,
	COLOR_BLEND, COLOR_RAMP, HEIGHT_MASK, SLOPE_MASK, THRESHOLD, TILE_SELECT, COLOR_OUTPUT, TILE_OUTPUT]
const OUTPUT_NODES := [OUTPUT, COLOR_OUTPUT, TILE_OUTPUT]
const MATERIAL_NODES := [COLOR_BLEND, COLOR_RAMP, HEIGHT_MASK, SLOPE_MASK, THRESHOLD, TILE_SELECT, COLOR_OUTPUT, TILE_OUTPUT]
const PORTS := {
	INPUT: [], NOISE: [], BLEND: [Port.HEIGHT, Port.DELTA], CLAMP: [Port.HEIGHT], OUTPUT: [Port.HEIGHT],
	EXISTING_COLOR: [], EXISTING_TILE: [], SLOPE: [], MASK: [],
	COLOR_BLEND: [Port.RGB, Port.RGB, Port.MASK], COLOR_RAMP: [Port.HEIGHT],
	HEIGHT_MASK: [Port.HEIGHT], SLOPE_MASK: [Port.SLOPE], THRESHOLD: [Port.HEIGHT],
	TILE_SELECT: [Port.HEIGHT, Port.MASK], COLOR_OUTPUT: [Port.RGB], TILE_OUTPUT: [Port.TILE]
}
const MATERIAL_DEFAULTS := {
	"color_low": 0x665841, "color_high": 0xe2d4aa, "tile_low": 0, "tile_high": 1, "tile_height": 100.0,
	"slope_low": 5.0, "slope_high": 30.0, "mask_weight": 1.0
}
const INTEGER_PARAMETERS := ["color_low", "color_high", "tile_low", "tile_high"]
const MAX_LAYERS := 8

var error := ""


static func layer() -> Dictionary:
	return normalize_layer({
		"enabled": true, "opacity": 1.0, "seed": 42.0, "scale": 28.0, "amplitude": 10.0,
		"low": -200.0, "high": 250.0,
		"links": {BLEND: [INPUT, NOISE], CLAMP: [BLEND], OUTPUT: [CLAMP]}
	})


static func normalize_layer(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	result.merge(MATERIAL_DEFAULTS)
	for key: String in INTEGER_PARAMETERS:
		var parameter: Variant = result[key]
		if parameter is float and parameter >= 0 and parameter <= 0xffffff and parameter == floorf(parameter):
			result[key] = int(parameter)
	var raw_links: Variant = result.get("links", null)
	if raw_links is Dictionary:
		result["links"] = normalize_links(raw_links)
	else:
		result["links"] = normalize_links({BLEND: [INPUT, NOISE], CLAMP: [BLEND], OUTPUT: [CLAMP]})
	if result.has("graph"):
		var raw_graph: Variant = result["graph"]
		if raw_graph != null:
			var status := NodeGraphV2.classify_graph(raw_graph)
			var kind := String(status.get("kind", ""))
			if kind == NodeGraphV2.STATUS_VALID or kind == NodeGraphV2.STATUS_INCOMPLETE:
				result["graph"] = status["graph"]
			# Malformed/unsupported v2 data is preserved byte-for-byte for
			# diagnostics/recovery and never replaced with an empty record.
	return result


## NS24 Wave D / F91-01: any present non-null "graph" field marks a v2-intent
## layer, even when its payload is malformed or uses an unsupported version.
## Such a layer must never silently select the historical v1 evaluator route.
static func is_v2_layer(value: Variant) -> bool:
	if not (value is Dictionary):
		return false
	return (value as Dictionary).has("graph") and (value as Dictionary).get("graph") != null


static func layer_graph_status(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {"kind": NodeGraphV2.STATUS_V1, "error": "", "graph": {}}
	var raw_graph: Variant = (value as Dictionary).get("graph", null)
	return NodeGraphV2.classify_graph(raw_graph)


static func v2_graph(value: Dictionary) -> Dictionary:
	var raw_graph: Variant = value.get("graph", null)
	if raw_graph is Dictionary:
		return (raw_graph as Dictionary).duplicate(true)
	return {}


static func migrate_layer_to_v2(value: Dictionary) -> Dictionary:
	var item := normalize_layer(value)
	if is_v2_layer(item):
		var status := NodeGraphV2.classify_graph(item.get("graph"))
		var kind := String(status.get("kind", ""))
		if kind == NodeGraphV2.STATUS_VALID or kind == NodeGraphV2.STATUS_INCOMPLETE:
			return item
		return {}
	# Migration only accepts a complete, valid v1 layer. Invalid v1 links or
	# out-of-range v1 parameters must stay on the working v1 route instead of
	# being silently converted into an incomplete/relaxed v2 graph.
	var v1_validator = load("res://nodes/height_graph.gd").new()
	if not v1_validator.validate_stack([item]):
		return {}
	var graph := NodeGraphV2.migrate_v1_layer(item)
	if graph.is_empty():
		return {}
	var out := item.duplicate(true)
	out["graph"] = graph
	return normalize_layer(out)


static func layer_v2_example() -> Dictionary:
	var base := layer()
	base["graph"] = NodeGraphV2.make_example_graph()
	return normalize_layer(base)


static func make_v2_layer(graph: Dictionary) -> Dictionary:
	var base := layer()
	base["graph"] = graph.duplicate(true)
	return normalize_layer(base)


static func normalize_links(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	for node: String in MATERIAL_NODES:
		if not result.has(node):
			var empty := []
			empty.resize(PORTS[node].size())
			empty.fill("")
			result[node] = empty
	var tile_inputs: Variant = result[TILE_SELECT]
	if tile_inputs is Array and tile_inputs.size() == 1:
		tile_inputs.append("")
	return result


static func output_type(node: String) -> int:
	match node:
		NOISE:
			return Port.DELTA
		EXISTING_COLOR, COLOR_BLEND, COLOR_RAMP:
			return Port.RGB
		EXISTING_TILE, TILE_SELECT:
			return Port.TILE
		SLOPE:
			return Port.SLOPE
		MASK, HEIGHT_MASK, SLOPE_MASK, THRESHOLD:
			return Port.MASK
		_:
			return Port.HEIGHT


func validate_stack(layers: Array) -> bool:
	if layers.is_empty() or layers.size() > MAX_LAYERS:
		return fail("A node stack needs one to eight layers.")
	for value: Variant in layers:
		if not value is Dictionary or not value.get("enabled") is bool:
			return fail("Invalid layer record.")
		if not value.get("links") is Dictionary and not is_v2_layer(value):
			return fail("Invalid layer record.")
		var item := normalize_layer(value)
		var definitions := {"opacity": Vector2(0, 1), "seed": Vector2(0, 999999),
			"scale": Vector2(2, 512), "amplitude": Vector2(0, 100),
			"low": Vector2(-3000, 3000), "high": Vector2(-3000, 3000),
			"color_low": Vector2(0, 0xffffff), "color_high": Vector2(0, 0xffffff),
			"tile_low": Vector2(0, 15), "tile_high": Vector2(0, 15), "tile_height": Vector2(-100000, 100000),
			"slope_low": Vector2(0, 90), "slope_high": Vector2(0, 90), "mask_weight": Vector2(0, 1)}
		for key: String in definitions:
			var field: Variant = item.get(key)
			var limits: Vector2 = definitions[key]
			if not (field is int or field is float) or not is_finite(field) or field < limits.x or field > limits.y:
				return fail("Invalid layer parameter " + key)
			if key in INTEGER_PARAMETERS and field != floorf(field):
				return fail("Invalid integer layer parameter " + key)
		if value["low"] > value["high"]:
			return fail("Clamp minimum exceeds maximum.")
		if item["slope_low"] > item["slope_high"]:
			return fail("Slope minimum exceeds maximum.")
		if is_v2_layer(item):
			var status := NodeGraphV2.classify_graph(item.get("graph"))
			var kind := String(status.get("kind", ""))
			if kind != NodeGraphV2.STATUS_VALID and kind != NodeGraphV2.STATUS_INCOMPLETE:
				return fail(String(status.get("error", "Invalid Graph v2 data.")))
			continue
		if not validate_links(item["links"]):
			return false
	return true


func validate_links(value: Dictionary, allow_unconnected := false) -> bool:
	var links := normalize_links(value)
	for node in links:
		if node not in NODE_NAMES or PORTS[node].is_empty():
			return fail("Invalid input node " + str(node))
	for node: String in links:
		var list: Variant = links.get(node)
		var ports: Array = PORTS[node]
		if not list is Array or list.size() != ports.size():
			return fail("Invalid ports on " + node)
		for port in ports.size():
			var source: Variant = list[port]
			if source == "":
				continue
			if not source is String or source not in NODE_NAMES or source in OUTPUT_NODES or output_type(source) != ports[port]:
				return fail("Connect matching ports on " + node)
	for node: String in NODE_NAMES:
		if not PORTS[node].is_empty() and not links.has(node):
			return fail("Missing input record on " + node)
		if not visit(node, links, {}, []):
			return false
	if not allow_unconnected:
		var roots := connected_outputs(links)
		if roots.is_empty():
			return fail("Connect at least one graph output.")
		var ordered := []
		var visited := {}
		for root: String in roots:
			visit(root, links, visited, ordered)
		for node: String in ordered:
			var inputs: Array = links.get(node, [])
			var incomplete := inputs == ["", ""] if node == TILE_SELECT else "" in inputs
			if incomplete:
				return fail("Complete the input connection on " + node)
	error = ""
	return true


func connected_outputs(links: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for node: String in OUTPUT_NODES:
		if links[node][0] != "":
			result.append(node)
	return result


func visit(node: String, links: Dictionary, state: Dictionary, sorted: Array) -> bool:
	if state.get(node) == 1:
		return fail("The graph contains a cycle.")
	if state.get(node) == 2 or node == "":
		return true
	state[node] = 1
	for parent: String in links.get(node, []):
		if not visit(parent, links, state, sorted):
			return false
	state[node] = 2
	sorted.append(node)
	return true


static func region_at(size: Vector2i, focus: Vector2i, radius_m: float) -> Rect2i:
	var extent := Vector2i.ONE * ceili(radius_m / Terrain.SPACING)
	var low := (focus - extent).max(Vector2i.ZERO)
	var high := (focus + extent).min(size - Vector2i.ONE)
	return Rect2i(low, high - low + Vector2i.ONE)


func material_snapshot(layers: Array, terrain: Terrain, focus: Vector2i, radius_m: float) -> Dictionary:
	var wants_color := false
	var wants_tiles := false
	for raw: Dictionary in layers:
		if not raw["enabled"] or raw["opacity"] == 0:
			continue
		var item := normalize_layer(raw)
		if is_v2_layer(item):
			var status := NodeGraphV2.classify_graph(item.get("graph"))
			if String(status.get("kind", "")) == NodeGraphV2.STATUS_VALID \
				or String(status.get("kind", "")) == NodeGraphV2.STATUS_INCOMPLETE:
				var v2_graph: Dictionary = status.get("graph", {})
				wants_color = wants_color or NodeGraphV2.graph_has_connected_output(v2_graph, "OutputColor")
				wants_tiles = wants_tiles or NodeGraphV2.graph_has_connected_output(v2_graph, "OutputTile")
		else:
			var links := normalize_links(item["links"])
			wants_color = wants_color or links[COLOR_OUTPUT][0] != ""
			wants_tiles = wants_tiles or links[TILE_OUTPUT][0] != ""
	var surface := {Terrain.Layer.COLOR: {}, Terrain.Layer.TILES: {}}
	if not wants_color and not wants_tiles:
		return surface
	var region := region_at(terrain.dimensions, focus, radius_m)
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			if wants_color:
				var index := z * terrain.dimensions.x + x
				surface[Terrain.Layer.COLOR][index] = terrain.committed_material_value(Terrain.Layer.COLOR, index)
			if wants_tiles and is_block_center(x, z):
				var block := terrain.block_at(Vector2i(x, z))
				surface[Terrain.Layer.TILES][block] = terrain.committed_material_value(Terrain.Layer.TILES, block)
	return surface


static func is_block_center(x: int, z: int) -> bool:
	return x % Terrain.BLOCK == Terrain.BLOCK / 2 and z % Terrain.BLOCK == Terrain.BLOCK / 2


func compute(layers: Array, source: PackedFloat32Array, size: Vector2i, origin: Vector2i, focus: Vector2i, radius: float, granularity: float) -> Dictionary:
	return compute_channels(layers, source, size, origin, focus, radius, granularity, {})["heights"]


func _eval_failure(message: String) -> Dictionary:
	return {"ok": false, "error": message, "heights": {}, "materials": {Terrain.Layer.COLOR: {}, Terrain.Layer.TILES: {}}}


func compute_channels(layers: Array, source: PackedFloat32Array, size: Vector2i, origin: Vector2i, focus: Vector2i, radius: float, granularity: float, surface: Dictionary, cancel_token: Array = []) -> Dictionary:
	var output := {"ok": true, "error": "", "heights": {}, "materials": {Terrain.Layer.COLOR: {}, Terrain.Layer.TILES: {}}}
	if size.x <= 0 or size.y <= 0 or source.size() != size.x * size.y or not is_finite(radius) or radius <= 0 or not is_finite(granularity) or granularity <= 0:
		return _eval_failure("Invalid procedural evaluation dimensions, radius or granularity.")
	var compiled := []
	var rgb_source: Dictionary = surface.get(Terrain.Layer.COLOR, {})
	var tile_source: Dictionary = surface.get(Terrain.Layer.TILES, {})
	var needs_slope := false
	for raw: Dictionary in layers:
		if not raw.get("enabled", true) or float(raw.get("opacity", 1.0)) == 0.0:
			continue
		var item := normalize_layer(raw)
		if is_v2_layer(item):
			# F91-01: a v2-intent layer (including malformed/unsupported data)
			# never falls back to the v1 evaluator. Failure is explicit.
			var comp := NodeGraphV2.compile_graph_raw(item.get("graph", null))
			if not bool(comp.get("ok", false)):
				return _eval_failure("Graph v2 layer rejected: " + String(comp.get("error", "malformed graph")))
			if bool(comp.get("needs_slope", false)):
				needs_slope = true
			compiled.append({"layer": item, "v2": true, "compiled": comp})
			continue
		var roots := connected_outputs(item["links"])
		var order := []
		var visited := {}
		for root: String in roots:
			if (root == COLOR_OUTPUT and rgb_source.is_empty()) or (root == TILE_OUTPUT and tile_source.is_empty()):
				continue
			visit(root, item["links"], visited, order)
		needs_slope = needs_slope or visited.has(SLOPE)
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.seed = int(item["seed"])
		noise.frequency = 1.0 / item["scale"]
		compiled.append({"layer": item, "order": order, "noise": noise, "roots": visited})
	var region := region_at(size, focus, radius)
	var r := radius / Terrain.SPACING
	var values := {}
	for z in range(region.position.y, region.end.y):
		if not cancel_token.is_empty() and bool(cancel_token[0]):
			return {"ok": false, "cancelled": true, "error": "Procedural preview cancelled.", "heights": {}, "materials": {Terrain.Layer.COLOR: {}, Terrain.Layer.TILES: {}}}
		for x in range(region.position.x, region.end.x):
			var sample := Vector2i(x, z)
			var coverage := smoothstep(0.0, 1.0, 1.0 - Vector2(sample - focus).length() / r)
			if coverage <= 0:
				continue
			var index := z * size.x + x
			var base := source[index]
			var height := base
			var rgb: int = rgb_source.get(index, -1)
			var color := Terrain.word_color(rgb)
			var block := (z / Terrain.BLOCK) * (size.x / Terrain.BLOCK) + x / Terrain.BLOCK
			var tile: int = tile_source.get(block, -1) if is_block_center(x, z) else -1
			var tile_result := tile
			var slope := source_slope(source, size, sample) if needs_slope else 0.0
			for entry: Dictionary in compiled:
				var item: Dictionary = entry["layer"]
				var weight: float = clampf(float(item.get("opacity", 1.0)), 0.0, 1.0)
				if bool(entry.get("v2", false)):
					var eval_err := NodeGraphV2.evaluate_compiled(entry, sample + origin, height, color, tile_result & 15, slope, values)
					if not eval_err.is_empty():
						return _eval_failure(eval_err)
					var outputs: Dictionary = (entry["compiled"] as Dictionary).get("outputs", {})
					var out_h := String(outputs.get("height", ""))
					if not out_h.is_empty():
						var hv := float(values.get(out_h, height))
						if not is_finite(hv):
							return _eval_failure("Graph v2 height output is non-finite.")
						height = lerpf(height, hv, weight)
						if not is_finite(height):
							return _eval_failure("Graph v2 composed height is non-finite.")
					var out_c := String(outputs.get("color", ""))
					if not out_c.is_empty() and rgb >= 0:
						var cv: Variant = values.get(out_c, color)
						if not (cv is Color):
							return _eval_failure("Graph v2 color output is not a Color.")
						var out_color: Color = cv
						if not is_finite(out_color.r) or not is_finite(out_color.g) or not is_finite(out_color.b) or not is_finite(out_color.a):
							return _eval_failure("Graph v2 color output is non-finite.")
						color = color.lerp(out_color, coverage * weight)
					var out_t := String(outputs.get("tile", ""))
					if not out_t.is_empty() and tile >= 0 and coverage * weight >= 0.5:
						var tv := int(values.get(out_t, tile_result & 15))
						if tv < 0 or tv > 15:
							return _eval_failure("Graph v2 tile output index %d is outside 0..15." % tv)
						tile_result = (tile_result & ~15) | tv
					continue
				evaluate_layer(entry, sample + origin, height, color, tile_result & 15, slope, values)
				var roots: Dictionary = entry["roots"]
				if roots.has(OUTPUT):
					height = lerpf(height, values[OUTPUT], weight)
				if roots.has(COLOR_OUTPUT) and rgb >= 0:
					color = color.lerp(values[COLOR_OUTPUT], coverage * weight)
				if roots.has(TILE_OUTPUT) and tile >= 0 and coverage * weight >= 0.5:
					tile_result = (tile_result & ~15) | values[TILE_OUTPUT]
				if not is_finite(height) or not is_finite(color.r) or not is_finite(color.g) or not is_finite(color.b):
					return _eval_failure("Historical node layer produced a non-finite value.")
			if height != base:
				var target := snappedf(lerpf(base, height, coverage), granularity)
				if is_finite(target) and absf(target) <= minf(100000.0, granularity * 32000) and target != base:
					output["heights"][index] = target
			if rgb >= 0 and Terrain.rgb_word(color) != rgb:
				output["materials"][Terrain.Layer.COLOR][index] = Terrain.rgb_word(color)
			if tile >= 0 and tile_result != tile:
				output["materials"][Terrain.Layer.TILES][block] = tile_result
	return output


static func source_slope(source: PackedFloat32Array, size: Vector2i, sample: Vector2i) -> float:
	var left := maxi(0, sample.x - 1)
	var right := mini(size.x - 1, sample.x + 1)
	var near := maxi(0, sample.y - 1)
	var far := mini(size.y - 1, sample.y + 1)
	var row := sample.y * size.x
	var dx := (source[row + right] - source[row + left]) / (maxi(1, right - left) * Terrain.SPACING)
	var dz := (source[far * size.x + sample.x] - source[near * size.x + sample.x]) / (maxi(1, far - near) * Terrain.SPACING)
	return rad_to_deg(atan(Vector2(dx, dz).length()))


func evaluate_layer(entry: Dictionary, world_sample: Vector2i, height: float, color: Color, tile: int, slope: float, values: Dictionary) -> void:
	var item: Dictionary = entry["layer"]
	var links: Dictionary = item["links"]
	for node: String in entry["order"]:
		match node:
			INPUT:
				values[node] = height
			NOISE:
				values[node] = entry["noise"].get_noise_2d(world_sample.x * Terrain.SPACING, world_sample.y * Terrain.SPACING) * item["amplitude"]
			BLEND:
				values[node] = values[links[node][0]] + values[links[node][1]]
			CLAMP:
				values[node] = clampf(values[links[node][0]], item["low"], item["high"])
			EXISTING_COLOR:
				values[node] = color
			EXISTING_TILE:
				values[node] = tile
			SLOPE:
				values[node] = slope
			MASK:
				values[node] = item["mask_weight"]
			COLOR_BLEND:
				var background: Color = values[links[node][0]]
				values[node] = background.lerp(values[links[node][1]], values[links[node][2]])
			COLOR_RAMP:
				var elevation: float = values[links[node][0]]
				var band: float = item["high"] - item["low"]
				var fraction := clampf((elevation - item["low"]) / band, 0.0, 1.0) if band > 0.0 else float(elevation >= item["low"])
				values[node] = Terrain.word_color(int(item["color_low"])).lerp(Terrain.word_color(int(item["color_high"])), fraction)
			HEIGHT_MASK:
				var elevation: float = values[links[node][0]]
				values[node] = float(elevation >= item["low"] and elevation <= item["high"])
			SLOPE_MASK:
				var angle: float = values[links[node][0]]
				values[node] = float(angle >= item["slope_low"] and angle <= item["slope_high"])
			THRESHOLD:
				values[node] = float(values[links[node][0]] >= item["tile_height"])
			TILE_SELECT:
				var selected: bool
				if links[node][1] != "":
					selected = values[links[node][1]] >= 0.5
				else:
					selected = values[links[node][0]] >= item["tile_height"]
				values[node] = int(item["tile_high"] if selected else item["tile_low"])
			OUTPUT, COLOR_OUTPUT, TILE_OUTPUT:
				values[node] = values[links[node][0]]


func fail(message: String) -> bool:
	error = message
	return false
