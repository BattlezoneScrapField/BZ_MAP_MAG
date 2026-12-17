extends RefCounted
## NS24 Wave D: versioned multi-instance procedural height graph (schema 2).
##
## Each node has a stable unique instance id, explicit typed input/output
## sockets, per-instance parameters and an explicit edge list. The evaluator
## reuses the verified v1 height kernels (FastNoiseLite simplex noise, clamp,
## color ramp, masks, tile selection) and is deterministic for a given graph,
## source height field and sample coordinate. v1 layers remain untouched; an
## explicit migration helper maps every supported v1 node type to one v2 node
## instance so numerical parity can be checked with fixtures.

const Terrain := preload("res://formats/terrain_v5.gd")

const SCHEMA_ID := "bzmag.node-graph/2"
const SCHEMA_VERSION := 2
const STATUS_V1 := "v1"
const STATUS_VALID := "valid"
const STATUS_INCOMPLETE := "incomplete_draft"
const STATUS_UNSUPPORTED := "unsupported_version"
const STATUS_MALFORMED := "malformed"
const MAX_NODES := 64
const MAX_EDGES := 192
const MAX_OCTAVES := 8

enum SocketType {
	HEIGHT = 0,
	SCALAR = 1,
	COLOR = 2,
	TILE = 3,
	SLOPE = 4,
	MASK = 5,
}

const SOCKET_LABELS := {
	SocketType.HEIGHT: "Height",
	SocketType.SCALAR: "Scalar",
	SocketType.COLOR: "Color",
	SocketType.TILE: "Tile",
	SocketType.SLOPE: "Slope",
	SocketType.MASK: "Mask",
}

const SOCKET_COLORS := {
	SocketType.HEIGHT: Color("#F0D060"),
	SocketType.SCALAR: Color("#D8C87A"),
	SocketType.COLOR: Color("#E09060"),
	SocketType.TILE: Color("#A89870"),
	SocketType.SLOPE: Color("#78C8B8"),
	SocketType.MASK: Color("#C8D8B8"),
}

const OUTPUT_TYPES := ["OutputHeight", "OutputColor", "OutputTile"]

const NODE_DEFS := {
	"InputHeight": {
		"category": "Inputs", "title": "Input Height", "desc": "Current procedural height at the sample (m).",
		"inputs": [], "outputs": [["height", SocketType.HEIGHT]], "defaults": {},
	},
	"Noise": {
		"category": "Generators", "title": "Noise",
		"desc": "Deterministic Simplex/Value noise delta in meters; each instance keeps its own seed, scale, amplitude and octave parameters.",
		"inputs": [], "outputs": [["value", SocketType.SCALAR]],
		"defaults": {"seed": 42, "scale": 48.0, "amplitude": 12.0, "octaves": 1,
			"noise_type": "simplex", "persistence": 0.5, "lacunarity": 2.0,
			"offset_x": 0.0, "offset_z": 0.0},
	},
	"Blend": {
		"category": "Terrain", "title": "Blend",
		"desc": "Blends a height with one or two scalar inputs (add/multiply/max/min/lerp).",
		"inputs": [["a", SocketType.HEIGHT], ["b", SocketType.SCALAR], ["c", SocketType.SCALAR]],
		"outputs": [["height", SocketType.HEIGHT]],
		"defaults": {"mode": "add", "weight_a": 1.0, "weight_b": 1.0, "weight_c": 1.0},
	},
	"Mask": {
		"category": "Masks", "title": "Height Range Mask",
		"desc": "Soft height-range mask that attenuates the passed height outside [low, high].",
		"inputs": [["height", SocketType.HEIGHT]], "outputs": [["height", SocketType.HEIGHT]],
		"defaults": {"low": 20.0, "high": 180.0, "falloff": 16.0, "strength": 1.0},
	},
	"Clamp": {
		"category": "Terrain", "title": "Clamp",
		"desc": "Clamps height to [low, high].",
		"inputs": [["height", SocketType.HEIGHT]], "outputs": [["height", SocketType.HEIGHT]],
		"defaults": {"low": -200.0, "high": 250.0},
	},
	"ExistingColor": {
		"category": "Inputs", "title": "Existing Color",
		"desc": "Committed TER vertex color RGB.",
		"inputs": [], "outputs": [["color", SocketType.COLOR]], "defaults": {},
	},
	"ExistingTile": {
		"category": "Inputs", "title": "Existing Tile",
		"desc": "Committed TER base tile slot 0-15.",
		"inputs": [], "outputs": [["tile", SocketType.TILE]], "defaults": {},
	},
	"Slope": {
		"category": "Inputs", "title": "Slope",
		"desc": "Terrain slope angle in degrees.",
		"inputs": [], "outputs": [["slope", SocketType.SLOPE]], "defaults": {},
	},
	"ConstantMask": {
		"category": "Inputs", "title": "Constant Mask",
		"desc": "Constant mask weight 0-1.",
		"inputs": [], "outputs": [["mask", SocketType.MASK]], "defaults": {"value": 1.0},
	},
	"ColorBlend": {
		"category": "Color", "title": "Blend Color",
		"desc": "Lerp base RGB to paint RGB by mask.",
		"inputs": [["base", SocketType.COLOR], ["paint", SocketType.COLOR], ["mask", SocketType.MASK]],
		"outputs": [["color", SocketType.COLOR]], "defaults": {},
	},
	"ColorRamp": {
		"category": "Color", "title": "Color Ramp",
		"desc": "Maps height from low to high into RGB low to RGB high.",
		"inputs": [["height", SocketType.HEIGHT]], "outputs": [["color", SocketType.COLOR]],
		"defaults": {"low": -200.0, "high": 250.0, "color_low": 0x665841, "color_high": 0xe2d4aa},
	},
	"HeightMask": {
		"category": "Masks", "title": "Binary Height Mask",
		"desc": "Binary 0/1 mask inside [low, high] (v1-compatible kernel).",
		"inputs": [["height", SocketType.HEIGHT]], "outputs": [["mask", SocketType.MASK]],
		"defaults": {"low": 80.0, "high": 160.0},
	},
	"SlopeMask": {
		"category": "Masks", "title": "Slope Mask",
		"desc": "Binary 0/1 mask inside [slope_low, slope_high] degrees.",
		"inputs": [["slope", SocketType.SLOPE]], "outputs": [["mask", SocketType.MASK]],
		"defaults": {"slope_low": 5.0, "slope_high": 30.0},
	},
	"Threshold": {
		"category": "Masks", "title": "Threshold",
		"desc": "Binary mask above tile_height.",
		"inputs": [["height", SocketType.HEIGHT]], "outputs": [["mask", SocketType.MASK]],
		"defaults": {"tile_height": 100.0},
	},
	"TileSelect": {
		"category": "Tiles", "title": "Tile Select",
		"desc": "Selects tile_low or tile_high from height and optional mask.",
		"inputs": [["height", SocketType.HEIGHT], ["mask", SocketType.MASK]],
		"outputs": [["tile", SocketType.TILE]],
		"defaults": {"tile_low": 0, "tile_high": 1, "tile_height": 100.0},
	},
	"OutputHeight": {
		"category": "Outputs", "title": "Output Height",
		"desc": "Writes the height channel for the layer.",
		"inputs": [["height", SocketType.HEIGHT]], "outputs": [], "defaults": {},
	},
	"OutputColor": {
		"category": "Outputs", "title": "Output Color",
		"desc": "Writes native TER vertex color RGB.",
		"inputs": [["color", SocketType.COLOR]], "outputs": [], "defaults": {},
	},
	"OutputTile": {
		"category": "Outputs", "title": "Output Tile",
		"desc": "Writes native TER base tile slots.",
		"inputs": [["tile", SocketType.TILE]], "outputs": [], "defaults": {},
	},
}

## v1 node names are kept as literals so this module has no cyclic preload with
## height_graph.gd. V1_ORDER follows Graph.NODE_NAMES exactly.
## NS24 F91-03: canonical parameter schema. UI bounds, serialized data,
## migration and the evaluator all consume this one contract.
const PARAM_SCHEMA := {
	"InputHeight": {},
	"Noise": {
		"seed": {"type": "int", "min": 0, "max": 999999, "step": 1, "default": 42},
		"scale": {"type": "float", "min": 0.5, "max": 4096.0, "step": 0.5, "default": 48.0},
		"amplitude": {"type": "float", "min": 0.0, "max": 500.0, "step": 0.5, "default": 12.0},
		"octaves": {"type": "int", "min": 1, "max": MAX_OCTAVES, "step": 1, "default": 1},
		"noise_type": {"type": "enum", "values": ["simplex", "value"], "default": "simplex"},
		"persistence": {"type": "float", "min": 0.05, "max": 1.0, "step": 0.05, "default": 0.5},
		"lacunarity": {"type": "float", "min": 1.0, "max": 4.0, "step": 0.05, "default": 2.0},
		"offset_x": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 0.5, "default": 0.0},
		"offset_z": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 0.5, "default": 0.0},
	},
	"Blend": {
		"mode": {"type": "enum", "values": ["add", "multiply", "max", "min", "lerp"], "default": "add"},
		"weight_a": {"type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 1.0},
		"weight_b": {"type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 1.0},
		"weight_c": {"type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 1.0},
	},
	"Mask": {
		"low": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 1.0, "default": 20.0},
		"high": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 1.0, "default": 180.0},
		"falloff": {"type": "float", "min": 0.0, "max": 1000.0, "step": 1.0, "default": 16.0},
		"strength": {"type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 1.0},
	},
	"Clamp": {
		"low": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 1.0, "default": -200.0},
		"high": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 1.0, "default": 250.0},
	},
	"ExistingColor": {},
	"ExistingTile": {},
	"Slope": {},
	"ConstantMask": {
		"value": {"type": "float", "min": 0.0, "max": 1.0, "step": 0.05, "default": 1.0},
	},
	"ColorBlend": {},
	"ColorRamp": {
		"low": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 1.0, "default": -200.0},
		"high": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 1.0, "default": 250.0},
		"color_low": {"type": "color", "min": 0, "max": 0xffffff, "step": 1, "default": 0x665841},
		"color_high": {"type": "color", "min": 0, "max": 0xffffff, "step": 1, "default": 0xe2d4aa},
	},
	"HeightMask": {
		"low": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 1.0, "default": 80.0},
		"high": {"type": "float", "min": -10000.0, "max": 10000.0, "step": 1.0, "default": 160.0},
	},
	"SlopeMask": {
		"slope_low": {"type": "float", "min": 0.0, "max": 90.0, "step": 1.0, "default": 5.0},
		"slope_high": {"type": "float", "min": 0.0, "max": 90.0, "step": 1.0, "default": 30.0},
	},
	"Threshold": {
		"tile_height": {"type": "float", "min": -100000.0, "max": 100000.0, "step": 1.0, "default": 100.0},
	},
	"TileSelect": {
		"tile_low": {"type": "int", "min": 0, "max": 15, "step": 1, "default": 0},
		"tile_high": {"type": "int", "min": 0, "max": 15, "step": 1, "default": 1},
		"tile_height": {"type": "float", "min": -100000.0, "max": 100000.0, "step": 1.0, "default": 100.0},
	},
	"OutputHeight": {},
	"OutputColor": {},
	"OutputTile": {},
}

## NS24 D4: input contracts. Required inputs must exist on every node in the
## active dependency closure; optional inputs use documented defaults (Blend c
## = 0 for add / ignored for multiply; ColorBlend mask = 1; TileSelect mask
## falls back to height >= tile_height). Structural draft validation ignores
## this map so incomplete editable graphs remain valid drafts.
const REQUIRED_INPUTS := {
	"Blend": [0, 1],
	"Mask": [0],
	"Clamp": [0],
	"ColorBlend": [0, 1],
	"ColorRamp": [0],
	"HeightMask": [0],
	"SlopeMask": [0],
	"Threshold": [0],
	"TileSelect": [0],
	"OutputHeight": [0],
	"OutputColor": [0],
	"OutputTile": [0],
}

const OUTPUT_CHANNELS := {
	"OutputHeight": "height",
	"OutputColor": "color",
	"OutputTile": "tile",
}

const V1_ORDER := ["Input", "Noise", "Blend", "Clamp", "Output", "Existing Color", "Existing Tile",
	"Slope", "Mask", "Blend Color", "Color Ramp", "Height Range Mask", "Slope Mask",
	"Threshold", "Tile Select", "Color Output", "Tile Output"]
const V1_TYPE_MAP := {
	"Input": "InputHeight", "Noise": "Noise", "Blend": "Blend", "Clamp": "Clamp",
	"Output": "OutputHeight", "Existing Color": "ExistingColor", "Existing Tile": "ExistingTile",
	"Slope": "Slope", "Mask": "ConstantMask", "Blend Color": "ColorBlend",
	"Color Ramp": "ColorRamp", "Height Range Mask": "HeightMask", "Slope Mask": "SlopeMask",
	"Threshold": "Threshold", "Tile Select": "TileSelect", "Color Output": "OutputColor",
	"Tile Output": "OutputTile",
}
const V1_POSITIONS := {
	"Input": Vector2(30, 32), "Noise": Vector2(30, 134), "Blend": Vector2(170, 54),
	"Clamp": Vector2(313, 55), "Output": Vector2(475, 55), "Color Ramp": Vector2(170, 173),
	"Blend Color": Vector2(325, 193), "Color Output": Vector2(475, 193),
	"Existing Color": Vector2(30, 230), "Slope": Vector2(30, 326), "Slope Mask": Vector2(170, 326),
	"Mask": Vector2(30, 418), "Height Range Mask": Vector2(170, 418),
	"Existing Tile": Vector2(30, 510), "Threshold": Vector2(170, 510),
	"Tile Select": Vector2(325, 510), "Tile Output": Vector2(475, 510),
}

var error := ""


static func socket_compatible(from_type: int, to_type: int) -> bool:
	if from_type == to_type:
		return true
	var numeric := [SocketType.HEIGHT, SocketType.SCALAR, SocketType.MASK]
	return from_type in numeric and to_type in numeric


static func _param_defaults(ntype: String) -> Dictionary:
	var out := {}
	var schema: Dictionary = PARAM_SCHEMA.get(ntype, {})
	for key_v in schema:
		out[String(key_v)] = (schema[key_v] as Dictionary).get("default", 0)
	return out


static func _coerce_param_value(spec: Dictionary, value: Variant) -> Variant:
	var kind := String(spec.get("type", "float"))
	match kind:
		"int":
			if (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)):
				return int(value)
			return value
		"color":
			if (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) \
				and float(value) >= 0.0 and float(value) <= 0xffffff:
				return int(value)
			return value
		"float":
			if value is int or value is float:
				return float(value)
			return value
		"enum":
			if value is String:
				return String(value).to_lower()
			return value
	return value


static func make_node(node_id: String, node_type: String, pos: Vector2 = Vector2.ZERO, params_override: Dictionary = {}) -> Dictionary:
	var def: Dictionary = NODE_DEFS.get(node_type, {})
	var params: Dictionary = _param_defaults(node_type)
	var label := String(def.get("title", node_type))
	var schema: Dictionary = PARAM_SCHEMA.get(node_type, {})
	for k in params_override:
		var key := String(k)
		if key == "label":
			label = String(params_override[k])
			continue
		if schema.has(key):
			params[key] = _coerce_param_value(schema[key] as Dictionary, params_override[k])
		else:
			params[key] = params_override[k]
	return {
		"id": node_id,
		"type": node_type,
		"label": label,
		"pos": [pos.x, pos.y],
		"params": params,
	}


## First practical v2 vertical slice:
## Input Height -> (Noise A + Noise B -> Blend) -> Mask -> Output Height.
static func make_example_graph() -> Dictionary:
	return {
		"schema": SCHEMA_ID,
		"version": SCHEMA_VERSION,
		"name": "Input Height + Noise A + Noise B",
		"nextNodeId": 7,
		"nodes": [
			make_node("n1", "InputHeight", Vector2(40, 80), {}),
			make_node("n2", "Noise", Vector2(40, 220), {"label": "Noise A", "seed": 42, "scale": 48.0, "amplitude": 12.0, "octaves": 1}),
			make_node("n3", "Noise", Vector2(40, 360), {"label": "Noise B", "seed": 137, "scale": 24.0, "amplitude": 7.0, "octaves": 1}),
			make_node("n4", "Blend", Vector2(300, 200), {"mode": "add"}),
			make_node("n5", "Mask", Vector2(520, 200), {"low": 20.0, "high": 180.0, "falloff": 16.0, "strength": 1.0}),
			make_node("n6", "OutputHeight", Vector2(740, 200), {}),
		],
		"edges": [
			{"from": "n1", "from_port": 0, "to": "n4", "to_port": 0},
			{"from": "n2", "from_port": 0, "to": "n4", "to_port": 1},
			{"from": "n3", "from_port": 0, "to": "n4", "to_port": 2},
			{"from": "n4", "from_port": 0, "to": "n5", "to_port": 0},
			{"from": "n5", "from_port": 0, "to": "n6", "to_port": 0},
		],
	}


static func make_default_graph() -> Dictionary:
	return make_example_graph()


static func normalize_node(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	var raw_id: Variant = d.get("id", null)
	var raw_type: Variant = d.get("type", null)
	if not (raw_id is String) or not (raw_type is String):
		return {}
	var nid := String(raw_id).strip_edges()
	var ntype := String(raw_type)
	if nid.is_empty() or not NODE_DEFS.has(ntype):
		return {}
	var params: Dictionary = _param_defaults(ntype)
	var raw_params: Variant = d.get("params", {})
	if not (raw_params is Dictionary):
		return {}
	var schema: Dictionary = PARAM_SCHEMA.get(ntype, {})
	for k in (raw_params as Dictionary):
		var key := String(k)
		if schema.has(key):
			params[key] = _coerce_param_value(schema[key] as Dictionary, (raw_params as Dictionary)[k])
		else:
			params[key] = (raw_params as Dictionary)[k]
	var px := 0.0
	var pz := 0.0
	if d.has("pos"):
		var raw_pos: Variant = d["pos"]
		if not (raw_pos is Array) or (raw_pos as Array).size() < 2:
			return {}
		var pos_arr: Array = raw_pos as Array
		if not (pos_arr[0] is int or pos_arr[0] is float) or not (pos_arr[1] is int or pos_arr[1] is float):
			return {}
		px = float(pos_arr[0])
		pz = float(pos_arr[1])
		if not is_finite(px) or not is_finite(pz):
			return {}
	var label_v: Variant = d.get("label", (NODE_DEFS[ntype] as Dictionary).get("title", ntype))
	if not (label_v is String):
		return {}
	return {
		"id": nid,
		"type": ntype,
		"label": String(label_v),
		"pos": [px, pz],
		"params": params,
	}


static func _schema_version_error(d: Dictionary) -> String:
	var schema_v: Variant = d.get("schema", null)
	if schema_v == null:
		return "Graph v2 record has no schema."
	var schema_ok := false
	if schema_v is String:
		if String(schema_v) == SCHEMA_ID:
			schema_ok = true
		else:
			return "Unsupported graph schema '%s'; expected %s." % [String(schema_v), SCHEMA_ID]
	elif schema_v is int or schema_v is float:
		if not is_finite(float(schema_v)) or float(schema_v) != floorf(float(schema_v)):
			return "Malformed graph version %s." % str(schema_v)
		if float(schema_v) != float(SCHEMA_VERSION):
			return "Unsupported graph version %s; expected %d." % [str(schema_v), SCHEMA_VERSION]
		schema_ok = true
	else:
		return "Malformed graph schema identifier has invalid type."
	if not schema_ok:
		return "Unsupported graph schema; expected %s." % SCHEMA_ID
	if d.has("version"):
		var ver_v: Variant = d["version"]
		if not (ver_v is int or ver_v is float):
			return "Malformed graph version %s." % str(ver_v)
		if not is_finite(float(ver_v)) or float(ver_v) != floorf(float(ver_v)):
			return "Malformed graph version %s." % str(ver_v)
		if float(ver_v) != float(SCHEMA_VERSION):
			return "Unsupported graph version %s; expected %d." % [str(ver_v), SCHEMA_VERSION]
	return ""


static func normalize_graph(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	if not _schema_version_error(d).is_empty():
		return {}
	var raw_nodes: Variant = d.get("nodes", null)
	var raw_edges: Variant = d.get("edges", null)
	if not (raw_nodes is Array) or not (raw_edges is Array):
		return {}
	var nodes: Array = []
	var max_suffix := 0
	for n_v in (raw_nodes as Array):
		var n := normalize_node(n_v)
		if n.is_empty():
			return {}
		var nid := String(n["id"])
		var digits := nid.trim_prefix("n")
		if digits.is_valid_int():
			max_suffix = maxi(max_suffix, int(digits))
		nodes.append(n)
	var edges: Array = []
	for e_v in (raw_edges as Array):
		if not (e_v is Dictionary):
			return {}
		var e: Dictionary = e_v
		var from_v: Variant = e.get("from", null)
		var to_v: Variant = e.get("to", null)
		if not (from_v is String) or not (to_v is String):
			return {}
		var from_port := 0
		var to_port := 0
		for port_key in ["from_port", "to_port"]:
			if e.has(port_key):
				var pv: Variant = e[port_key]
				if not (pv is int or pv is float) or not is_finite(float(pv)) or float(pv) != floorf(float(pv)):
					return {}
				if port_key == "from_port":
					from_port = int(pv)
				else:
					to_port = int(pv)
		edges.append({
			"from": String(from_v),
			"from_port": from_port,
			"to": String(to_v),
			"to_port": to_port,
		})
	var raw_next: Variant = d.get("nextNodeId", 1)
	if not (raw_next is int or raw_next is float) or not is_finite(float(raw_next)) or float(raw_next) != floorf(float(raw_next)):
		return {}
	var next_id := maxi(int(raw_next), max_suffix + 1)
	if next_id < 1:
		next_id = 1
	var raw_name: Variant = d.get("name", "Procedural Height Graph")
	if not (raw_name is String):
		return {}
	return {
		"schema": SCHEMA_ID,
		"version": SCHEMA_VERSION,
		"name": String(raw_name),
		"nextNodeId": next_id,
		"nodes": nodes,
		"edges": edges,
	}


static func serialize_graph(graph: Dictionary) -> Dictionary:
	return graph.duplicate(true)


static func _canonicalize_value(val: Variant) -> Variant:
	if val is Dictionary:
		var d: Dictionary = val
		var keys := d.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		var out := {}
		for k in keys:
			out[str(k)] = _canonicalize_value(d[k])
		return out
	if val is Array:
		var out_arr: Array = []
		for item in (val as Array):
			out_arr.append(_canonicalize_value(item))
		return out_arr
	return val


static func graph_digest(graph: Dictionary) -> String:
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	ctx.update(JSON.stringify(_canonicalize_value(graph)).to_utf8_buffer())
	return ctx.finish().hex_encode()


func validate_graph(graph: Dictionary) -> bool:
	error = validate_graph_error(graph)
	return error.is_empty()


## Structural draft validation. It accepts an incomplete editable graph (no
## Output node, disconnected Output, missing required inputs) but rejects
## malformed data, unsupported versions, cycles, bad sockets and ambiguous
## connected outputs. Evaluation/bake uses evaluation_ready_error on top.
static func validate_graph_error(graph: Dictionary) -> String:
	if graph.is_empty():
		return "Graph v2 is empty."
	var version_err := _schema_version_error(graph)
	if not version_err.is_empty():
		return version_err
	if not (graph.get("nodes") is Array) or not (graph.get("edges") is Array):
		return "Graph v2 must contain 'nodes' and 'edges' arrays."
	var nodes_arr: Array = graph["nodes"]
	var edges_arr: Array = graph["edges"]
	if nodes_arr.is_empty():
		return "A graph v2 needs at least one node."
	if nodes_arr.size() > MAX_NODES:
		return "Graph v2 exceeds maximum node budget (%d)." % MAX_NODES
	if edges_arr.size() > MAX_EDGES:
		return "Graph v2 exceeds maximum edge budget (%d)." % MAX_EDGES
	var by_id := {}
	for n_v in nodes_arr:
		if not (n_v is Dictionary):
			return "Malformed node entry."
		var n: Dictionary = n_v
		var raw_id: Variant = n.get("id", null)
		var raw_type: Variant = n.get("type", null)
		if not (raw_id is String) or not (raw_type is String):
			return "Malformed node identity or type."
		var nid := String(raw_id).strip_edges()
		var ntype := String(raw_type)
		if nid.is_empty() or by_id.has(nid):
			return "Invalid or duplicate node instance id '%s'." % nid
		if not NODE_DEFS.has(ntype):
			return "Unknown node type '%s'." % ntype
		if n.has("pos"):
			var raw_pos: Variant = n["pos"]
			if not (raw_pos is Array) or (raw_pos as Array).size() < 2:
				return "Malformed position on node '%s'." % nid
			var pos_arr: Array = raw_pos as Array
			if not (pos_arr[0] is int or pos_arr[0] is float) or not (pos_arr[1] is int or pos_arr[1] is float) \
				or not is_finite(float(pos_arr[0])) or not is_finite(float(pos_arr[1])):
				return "Malformed position on node '%s'." % nid
		var p_err := validate_node_params(ntype, n.get("params", {}))
		if not p_err.is_empty():
			return "%s (%s): %s" % [nid, ntype, p_err]
		by_id[nid] = n
	var incoming := {}
	var used_inputs := {}
	for e_v in edges_arr:
		if not (e_v is Dictionary):
			return "Malformed edge entry."
		var e: Dictionary = e_v
		var raw_from: Variant = e.get("from", null)
		var raw_to: Variant = e.get("to", null)
		if not (raw_from is String) or not (raw_to is String):
			return "Malformed edge endpoint."
		var from_id := String(raw_from)
		var to_id := String(raw_to)
		var from_p := 0
		var to_p := 0
		for port_key in ["from_port", "to_port"]:
			if e.has(port_key):
				var pv: Variant = e[port_key]
				if not (pv is int or pv is float) or not is_finite(float(pv)) or float(pv) != floorf(float(pv)):
					return "Malformed edge port."
				if port_key == "from_port":
					from_p = int(pv)
				else:
					to_p = int(pv)
		if not by_id.has(from_id) or not by_id.has(to_id):
			return "Edge references missing node (%s -> %s)." % [from_id, to_id]
		if from_id == to_id:
			return "Self-loop cycle on node '%s'." % from_id
		var from_def: Dictionary = NODE_DEFS[String((by_id[from_id] as Dictionary)["type"])]
		var to_def: Dictionary = NODE_DEFS[String((by_id[to_id] as Dictionary)["type"])]
		var outs: Array = from_def["outputs"]
		var ins: Array = to_def["inputs"]
		if from_p < 0 or from_p >= outs.size():
			return "Invalid output port %d on '%s'." % [from_p, from_id]
		if to_p < 0 or to_p >= ins.size():
			return "Invalid input port %d on '%s'." % [to_p, to_id]
		var from_t: int = int((outs[from_p] as Array)[1])
		var to_t: int = int((ins[to_p] as Array)[1])
		if not socket_compatible(from_t, to_t):
			return "Type mismatch: %s (%s) cannot connect to %s.%s (%s)." % [
				from_id, SOCKET_LABELS[from_t], to_id, String((ins[to_p] as Array)[0]), SOCKET_LABELS[to_t]]
		var in_key := "%s:%d" % [to_id, to_p]
		if used_inputs.has(in_key):
			return "Multiple edges target %s port %d." % [to_id, to_p]
		used_inputs[in_key] = true
		if not incoming.has(to_id):
			incoming[to_id] = {}
		(incoming[to_id] as Dictionary)[to_p] = from_id
	var state := {}
	for nid_v in by_id:
		var nid := String(nid_v)
		if not _dfs_acyclic(nid, by_id, incoming, state):
			return "Graph v2 contains a cycle involving '%s'." % nid
	# F91-02 policy A: exactly one active (connected) Output per channel.
	var connected_by_channel := {"height": [], "color": [], "tile": []}
	for nid_v in by_id:
		var nid := String(nid_v)
		var ntype := String((by_id[nid] as Dictionary)["type"])
		if not OUTPUT_CHANNELS.has(ntype):
			continue
		if (incoming.get(nid, {}) as Dictionary).has(0):
			var channel := String(OUTPUT_CHANNELS[ntype])
			(connected_by_channel[channel] as Array).append(nid)
	for channel in ["height", "color", "tile"]:
		var ids: Array = connected_by_channel[channel]
		if ids.size() > 1:
			ids.sort()
			return "Multiple connected %s outputs (%s); exactly one active output per channel is allowed." % [
				_channel_output_type(channel), ", ".join(ids)]
	return ""


static func _channel_output_type(channel: String) -> String:
	match channel:
		"height":
			return "OutputHeight"
		"color":
			return "OutputColor"
		"tile":
			return "OutputTile"
	return channel


## F91-02/D4: evaluation readiness on top of structural validity. Requires at
## least one active output and every required input present in the active
## dependency closure; disconnected branches are ignored (never evaluated).
static func evaluation_ready_error(graph: Dictionary) -> String:
	var structural := validate_graph_error(graph)
	if not structural.is_empty():
		return structural
	var nodes_by_id := {}
	var incoming := {}
	for n_v in graph["nodes"]:
		var n: Dictionary = n_v
		var nid := String(n["id"])
		nodes_by_id[nid] = n
		incoming[nid] = {}
	for e_v in graph["edges"]:
		var e: Dictionary = e_v
		(incoming[String(e["to"])] as Dictionary)[int(e.get("to_port", 0))] = String(e.get("from", ""))
	var active_roots: Array[String] = []
	for nid_v in nodes_by_id:
		var nid := String(nid_v)
		var ntype := String((nodes_by_id[nid] as Dictionary)["type"])
		if OUTPUT_CHANNELS.has(ntype) and (incoming[nid] as Dictionary).has(0):
			active_roots.append(nid)
	if active_roots.is_empty():
		return "A graph v2 needs at least one connected Output node."
	active_roots.sort()
	var closure := {}
	for root in active_roots:
		_collect_active_closure(root, incoming, closure)
	for nid_v in closure:
		var nid := String(nid_v)
		var ntype := String((nodes_by_id[nid] as Dictionary)["type"])
		var required: Array = REQUIRED_INPUTS.get(ntype, [])
		var ins: Dictionary = incoming.get(nid, {})
		for port_v in required:
			var port := int(port_v)
			if not ins.has(port):
				var inputs: Array = (NODE_DEFS[ntype] as Dictionary)["inputs"]
				var port_name := String((inputs[port] as Array)[0]) if port < inputs.size() else str(port)
				return "Node '%s' (%s) requires input '%s'." % [nid, ntype, port_name]
	return ""


static func _collect_active_closure(nid: String, incoming: Dictionary, closure: Dictionary) -> void:
	if closure.has(nid):
		return
	closure[nid] = true
	var ins: Dictionary = incoming.get(nid, {})
	for port_v in ins:
		_collect_active_closure(String(ins[port_v]), incoming, closure)


static func classify_graph(raw: Variant) -> Dictionary:
	if raw == null:
		return {"kind": STATUS_V1, "error": "", "graph": {}}
	if not (raw is Dictionary):
		return {"kind": STATUS_MALFORMED,
			"error": "Graph v2 record must be a Dictionary (got %s)." % type_string(typeof(raw)), "graph": {}}
	var d: Dictionary = raw
	if d.is_empty():
		return {"kind": STATUS_MALFORMED, "error": "Graph v2 record is empty.", "graph": {}}
	var version_err := _schema_version_error(d)
	if not version_err.is_empty():
		var is_unsupported := version_err.begins_with("Unsupported")
		return {"kind": STATUS_UNSUPPORTED if is_unsupported else STATUS_MALFORMED,
			"error": version_err, "graph": {}}
	var normalized := normalize_graph(d)
	if normalized.is_empty():
		return {"kind": STATUS_MALFORMED, "error": "Graph v2 payload is malformed; original bytes preserved.", "graph": {}}
	var structural := validate_graph_error(normalized)
	if not structural.is_empty():
		return {"kind": STATUS_MALFORMED, "error": structural, "graph": {}}
	var ready := evaluation_ready_error(normalized)
	if not ready.is_empty():
		return {"kind": STATUS_INCOMPLETE, "error": ready, "graph": normalized}
	return {"kind": STATUS_VALID, "error": "", "graph": normalized}


static func _dfs_acyclic(nid: String, by_id: Dictionary, incoming: Dictionary, state: Dictionary) -> bool:
	var st := int(state.get(nid, 0))
	if st == 1:
		return false
	if st == 2:
		return true
	state[nid] = 1
	var node: Dictionary = by_id.get(nid, {})
	if not node.is_empty():
		# Search all outgoing edges from this node by checking every target; this
		# is deterministic and catches cycles even if an input port is optional.
		for other_v in by_id:
			var other := String(other_v)
			var ins: Dictionary = incoming.get(other, {})
			for port_v in ins:
				if String(ins[port_v]) == nid:
					if not _dfs_acyclic(other, by_id, incoming, state):
						return false
	state[nid] = 2
	return true


static func validate_node_params(ntype: String, raw_params: Variant) -> String:
	if not (raw_params is Dictionary):
		return "params must be a Dictionary"
	var p: Dictionary = raw_params
	var schema: Dictionary = PARAM_SCHEMA.get(ntype, {})
	for k in p:
		var key := String(k)
		if not schema.has(key):
			return "unknown parameter '%s'" % key
	for key_v in schema:
		var key := String(key_v)
		var spec: Dictionary = schema[key_v]
		var v: Variant = p.get(key, spec.get("default", 0))
		var kind := String(spec.get("type", "float"))
		match kind:
			"int", "color":
				if not (v is int or v is float):
					return "parameter '%s' must be an integer" % key
				if not is_finite(float(v)) or float(v) != floorf(float(v)):
					return "parameter '%s' must be an integer" % key
				if float(v) < float(spec.get("min", 0)) or float(v) > float(spec.get("max", 0)):
					return "parameter '%s' out of range [%s, %s]" % [key, str(spec.get("min", 0)), str(spec.get("max", 0))]
			"float":
				if not (v is int or v is float):
					return "parameter '%s' must be numeric" % key
				if not is_finite(float(v)):
					return "parameter '%s' is non-finite" % key
				if float(v) < float(spec.get("min", 0)) or float(v) > float(spec.get("max", 0)):
					return "parameter '%s' out of range [%s, %s]" % [key, str(spec.get("min", 0)), str(spec.get("max", 0))]
			"enum":
				if not (v is String):
					return "parameter '%s' must be a string enum" % key
				var choices: Array = spec.get("values", [])
				var lower := String(v).to_lower()
				if not choices.has(lower):
					return "parameter '%s' must be one of %s" % [key, ", ".join(choices)]
	match ntype:
		"Clamp", "Mask", "HeightMask":
			var low_v := float(p.get("low", (schema["low"] as Dictionary).get("default", 0.0)))
			var high_v := float(p.get("high", (schema["high"] as Dictionary).get("default", 0.0)))
			if high_v < low_v:
				return "high must be >= low"
		"ColorRamp":
			var low_v := float(p.get("low", -200.0))
			var high_v := float(p.get("high", 250.0))
			if high_v < low_v:
				return "high must be >= low"
		"SlopeMask":
			var low_v := float(p.get("slope_low", 5.0))
			var high_v := float(p.get("slope_high", 30.0))
			if high_v < low_v:
				return "slope_high must be >= slope_low"
	return ""


static func add_node(graph: Dictionary, node_type: String, pos: Vector2 = Vector2(200, 200),
		params_override: Dictionary = {}, preferred_id: String = "") -> String:
	if not NODE_DEFS.has(node_type):
		return ""
	if graph.has("nodes") and not (graph.get("nodes") is Array):
		return ""
	if graph.has("edges") and not (graph.get("edges") is Array):
		return ""
	if not (graph.get("nodes") is Array):
		graph["nodes"] = []
	if not (graph.get("edges") is Array):
		graph["edges"] = []
	if (graph.get("nodes") as Array).size() >= MAX_NODES:
		return ""
	if not graph.has("schema"):
		graph["schema"] = SCHEMA_ID
		graph["version"] = SCHEMA_VERSION
	var existing := {}
	for n_v in (graph["nodes"] as Array):
		if n_v is Dictionary:
			existing[String((n_v as Dictionary).get("id", ""))] = true
	var nid := preferred_id.strip_edges()
	if nid.is_empty() or existing.has(nid):
		var next_id := maxi(int(graph.get("nextNodeId", 1)), 1)
		while true:
			nid = "n%d" % next_id
			next_id += 1
			if not existing.has(nid):
				break
		graph["nextNodeId"] = next_id
	else:
		var digits := nid.trim_prefix("n")
		if digits.is_valid_int():
			graph["nextNodeId"] = maxi(int(graph.get("nextNodeId", 1)), int(digits) + 1)
	(graph["nodes"] as Array).append(make_node(nid, node_type, pos, params_override))
	return nid


static func remove_node(graph: Dictionary, node_id: String) -> bool:
	if not (graph.get("nodes") is Array) or not (graph.get("edges") is Array):
		return false
	var changed := false
	var nodes_arr: Array = graph["nodes"]
	for i in range(nodes_arr.size() - 1, -1, -1):
		if nodes_arr[i] is Dictionary and String((nodes_arr[i] as Dictionary).get("id", "")) == node_id:
			nodes_arr.remove_at(i)
			changed = true
	var edges_arr: Array = graph["edges"]
	for i in range(edges_arr.size() - 1, -1, -1):
		if edges_arr[i] is Dictionary:
			var e: Dictionary = edges_arr[i]
			if String(e.get("from", "")) == node_id or String(e.get("to", "")) == node_id:
				edges_arr.remove_at(i)
				changed = true
	return changed


static func find_node(graph: Dictionary, node_id: String) -> Dictionary:
	if not (graph.get("nodes") is Array):
		return {}
	for n_v in (graph["nodes"] as Array):
		if n_v is Dictionary and String((n_v as Dictionary).get("id", "")) == node_id:
			return n_v as Dictionary
	return {}


static func graph_has_connected_output(graph: Dictionary, output_type: String) -> bool:
	if not (graph.get("nodes") is Array) or not (graph.get("edges") is Array):
		return false
	var target_ids := {}
	for n_v in (graph["nodes"] as Array):
		if n_v is Dictionary and String((n_v as Dictionary).get("type", "")) == output_type:
			target_ids[String((n_v as Dictionary).get("id", ""))] = true
	if target_ids.is_empty():
		return false
	for e_v in (graph["edges"] as Array):
		if e_v is Dictionary:
			var e: Dictionary = e_v
			if target_ids.has(String(e.get("to", ""))) and int(e.get("to_port", -1)) == 0:
				return true
	return false


static func compiled_output_id(compiled: Dictionary, key: String) -> String:
	return String((compiled.get("outputs", {}) as Dictionary).get(key, ""))


static func compile_graph_raw(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "error": "Graph v2 record is malformed (not a Dictionary)."}
	return compile_graph(raw)


static func compile_graph(graph: Dictionary) -> Dictionary:
	var canonical := normalize_graph(graph)
	if canonical.is_empty():
		return {"ok": false, "error": "Graph v2 payload is malformed or uses an unsupported schema/version."}
	var ready_err := evaluation_ready_error(canonical)
	if not ready_err.is_empty():
		return {"ok": false, "error": ready_err}
	var nodes_arr: Array = canonical["nodes"]
	var edges_arr: Array = canonical["edges"]
	var nodes_by_id := {}
	var incoming := {}
	for n_v in nodes_arr:
		var n: Dictionary = n_v
		var nid := String(n["id"])
		nodes_by_id[nid] = n
		incoming[nid] = {}
	for e_v in edges_arr:
		var e: Dictionary = e_v
		(incoming[String(e["to"])] as Dictionary)[int(e.get("to_port", 0))] = String(e.get("from", ""))
	var outputs := {"height": "", "color": "", "tile": ""}
	var roots: Array[String] = []
	for n_v in nodes_arr:
		var n: Dictionary = n_v
		var nid := String(n["id"])
		var ntype := String(n["type"])
		if not OUTPUT_CHANNELS.has(ntype):
			continue
		if not (incoming[nid] as Dictionary).has(0):
			continue
		outputs[String(OUTPUT_CHANNELS[ntype])] = nid
		roots.append(nid)
	roots.sort()
	# F91-02/D4: evaluate only the active dependency closure rooted at the
	# explicit per-channel outputs. Disconnected branches never run.
	var order: Array[String] = []
	var visited := {}
	for root in roots:
		_visit_topo(root, incoming, nodes_by_id, visited, order)
	var noise_nodes := {}
	var needs_slope := false
	for nid_v in order:
		var nid := String(nid_v)
		var n: Dictionary = nodes_by_id.get(nid, {})
		if n.is_empty():
			continue
		var ntype := String(n.get("type", ""))
		var p: Dictionary = n.get("params", {})
		if ntype == "Slope":
			needs_slope = true
		if ntype == "Noise":
			var noise := FastNoiseLite.new()
			var kind := String(p.get("noise_type", "simplex")).to_lower()
			noise.noise_type = FastNoiseLite.TYPE_VALUE if kind == "value" else FastNoiseLite.TYPE_SIMPLEX
			noise.seed = int(p.get("seed", 42))
			noise.frequency = 1.0 / maxf(0.1, float(p.get("scale", 48.0)))
			var oct := clampi(int(p.get("octaves", 1)), 1, MAX_OCTAVES)
			noise.fractal_type = FastNoiseLite.FRACTAL_FBM if oct > 1 else FastNoiseLite.FRACTAL_NONE
			noise.fractal_octaves = oct
			noise.fractal_gain = clampf(float(p.get("persistence", 0.5)), 0.05, 1.0)
			noise.fractal_lacunarity = clampf(float(p.get("lacunarity", 2.0)), 1.0, 4.0)
			noise_nodes[nid] = noise
	return {
		"ok": true, "error": "", "nodes_by_id": nodes_by_id, "incoming": incoming,
		"order": order, "outputs": outputs, "noise_nodes": noise_nodes, "needs_slope": needs_slope,
		"graph": canonical,
	}


static func _visit_topo(nid: String, incoming: Dictionary, nodes_by_id: Dictionary, visited: Dictionary, order: Array[String]) -> void:
	if visited.has(nid):
		return
	visited[nid] = true
	var ins: Dictionary = incoming.get(nid, {})
	var ports := ins.keys()
	ports.sort()
	for port_v in ports:
		_visit_topo(String(ins[port_v]), incoming, nodes_by_id, visited, order)
	order.append(nid)


static func _finite_color(value: Color) -> bool:
	return is_finite(value.r) and is_finite(value.g) and is_finite(value.b) and is_finite(value.a)


## Deterministic per-sample evaluation of the compiled active closure. Returns
## an empty String on success or the exact admission error. Non-finite numbers,
## non-finite colors and invalid tile indices never enter the output map.
static func evaluate_compiled(entry: Dictionary, world_sample: Vector2i, height: float,
		color: Color, tile: int, slope: float, values: Dictionary) -> String:
	var comp: Dictionary = entry.get("compiled", {})
	var nodes_by_id: Dictionary = comp.get("nodes_by_id", {})
	var order: Array = comp.get("order", [])
	var incoming: Dictionary = comp.get("incoming", {})
	var noise_nodes: Dictionary = comp.get("noise_nodes", {})
	var wx := world_sample.x * Terrain.SPACING
	var wz := world_sample.y * Terrain.SPACING
	values.clear()
	for nid_v in order:
		var nid := String(nid_v)
		var node: Dictionary = nodes_by_id.get(nid, {})
		if node.is_empty():
			continue
		var ntype := String(node.get("type", ""))
		var p: Dictionary = node.get("params", {})
		var ins: Dictionary = incoming.get(nid, {})
		match ntype:
			"InputHeight":
				values[nid] = height
			"Noise":
				var noise: FastNoiseLite = noise_nodes.get(nid, null) as FastNoiseLite
				if noise == null:
					values[nid] = 0.0
				else:
					var ox := float(p.get("offset_x", 0.0))
					var oz := float(p.get("offset_z", 0.0))
					var sx := wx + ox if ox != 0.0 else wx
					var sz := wz + oz if oz != 0.0 else wz
					values[nid] = noise.get_noise_2d(sx, sz) * float(p.get("amplitude", 12.0))
			"Blend":
				var a := float(values.get(String(ins.get(0, "")), 0.0)) if ins.has(0) else 0.0
				var b := float(values.get(String(ins.get(1, "")), 0.0)) if ins.has(1) else 0.0
				var has_c := ins.has(2)
				var c := float(values.get(String(ins.get(2, "")), 0.0)) if has_c else 0.0
				var wa := float(p.get("weight_a", 1.0))
				var wb := float(p.get("weight_b", 1.0))
				var wc := float(p.get("weight_c", 1.0))
				var mode := String(p.get("mode", "add")).to_lower()
				match mode:
					"multiply":
						# F91-03 documented semantics: weighted multiplication
						# interpolates from neutral factor 1 toward each operand by
						# its weight, then from a toward that product by weight_a.
						# Linear interpolation never raises negative bases to
						# fractional powers; weight_a=0 returns the finite base
						# without evaluating a possibly-overflowing product.
						var factor := 1.0
						if wb > 0.0:
							factor *= lerpf(1.0, b, wb)
						if has_c and wc > 0.0:
							factor *= lerpf(1.0, c, wc)
						if wa <= 0.0:
							values[nid] = a
						elif wa >= 1.0:
							values[nid] = a * factor
						else:
							values[nid] = lerpf(a, a * factor, wa)
					"max":
						var mx := maxf(a * wa, b * wb)
						if has_c:
							mx = maxf(mx, c * wc)
						values[nid] = mx
					"min":
						var mn := minf(a * wa, b * wb)
						if has_c:
							mn = minf(mn, c * wc)
						values[nid] = mn
					"lerp":
						var t := clampf(b * wb, 0.0, 1.0)
						values[nid] = lerpf(a * wa, (c * wc) if has_c else a * wa, t)
					_:
						# v1 parity: when weights are 1.0 this is exactly a + b (+ c).
						if wa == 1.0 and wb == 1.0 and (!has_c or wc == 1.0):
							values[nid] = a + b + c
						else:
							values[nid] = a * wa + b * wb + c * wc
			"Mask":
				var src_h := float(values.get(String(ins.get(0, "")), height)) if ins.has(0) else height
				var lo := float(p.get("low", 20.0))
				var hi := float(p.get("high", 180.0))
				var fall := maxf(0.0, float(p.get("falloff", 16.0)))
				var strength := clampf(float(p.get("strength", 1.0)), 0.0, 1.0)
				var m := 1.0
				if hi - lo <= 1e-6:
					m = 1.0 if src_h >= lo else 0.0
				elif fall <= 0.001:
					m = 1.0 if src_h >= lo and src_h <= hi else 0.0
				else:
					var up := clampf((src_h - (lo - fall)) / fall, 0.0, 1.0)
					var dn := clampf(((hi + fall) - src_h) / fall, 0.0, 1.0)
					m = minf(up, dn)
				values[nid] = lerpf(src_h * (1.0 - strength), src_h, m)
			"Clamp":
				var src := float(values.get(String(ins.get(0, "")), height)) if ins.has(0) else height
				values[nid] = clampf(src, float(p.get("low", -200.0)), float(p.get("high", 250.0)))
			"ExistingColor":
				values[nid] = color
			"ExistingTile":
				values[nid] = tile
			"Slope":
				values[nid] = slope
			"ConstantMask":
				values[nid] = clampf(float(p.get("value", 1.0)), 0.0, 1.0)
			"ColorBlend":
				var base_c: Color = values.get(String(ins.get(0, "")), color) as Color
				var paint_c: Color = values.get(String(ins.get(1, "")), color) as Color
				var mask_v := clampf(float(values.get(String(ins.get(2, "")), 1.0)), 0.0, 1.0) if ins.has(2) else 1.0
				values[nid] = base_c.lerp(paint_c, mask_v)
			"ColorRamp":
				var elevation := float(values.get(String(ins.get(0, "")), 0.0)) if ins.has(0) else 0.0
				var lo_h := float(p.get("low", -200.0))
				var hi_h := float(p.get("high", 250.0))
				var band := hi_h - lo_h
				var fraction := clampf((elevation - lo_h) / band, 0.0, 1.0) if band > 0.0 else float(elevation >= lo_h)
				var c_low := Terrain.word_color(int(p.get("color_low", 0x665841)))
				var c_high := Terrain.word_color(int(p.get("color_high", 0xe2d4aa)))
				values[nid] = c_low.lerp(c_high, fraction)
			"HeightMask":
				var h_v := float(values.get(String(ins.get(0, "")), height)) if ins.has(0) else height
				values[nid] = float(h_v >= float(p.get("low", 80.0)) and h_v <= float(p.get("high", 160.0)))
			"SlopeMask":
				var a_v := float(values.get(String(ins.get(0, "")), slope)) if ins.has(0) else slope
				values[nid] = float(a_v >= float(p.get("slope_low", 5.0)) and a_v <= float(p.get("slope_high", 30.0)))
			"Threshold":
				var h_v2 := float(values.get(String(ins.get(0, "")), height)) if ins.has(0) else height
				values[nid] = float(h_v2 >= float(p.get("tile_height", 100.0)))
			"TileSelect":
				var h_v3 := float(values.get(String(ins.get(0, "")), height)) if ins.has(0) else height
				var selected := false
				if ins.has(1):
					selected = float(values.get(String(ins.get(1, "")), 0.0)) >= 0.5
				else:
					selected = h_v3 >= float(p.get("tile_height", 100.0))
				values[nid] = int(p.get("tile_high", 1)) if selected else int(p.get("tile_low", 0))
			"OutputHeight":
				values[nid] = float(values.get(String(ins.get(0, "")), height)) if ins.has(0) else height
			"OutputColor":
				values[nid] = values.get(String(ins.get(0, "")), color) if ins.has(0) else color
			"OutputTile":
				values[nid] = int(values.get(String(ins.get(0, "")), tile)) if ins.has(0) else tile
		var out_v: Variant = values.get(nid, null)
		if out_v is float or out_v is int:
			if not is_finite(float(out_v)):
				return "Node '%s' (%s) produced a non-finite value." % [nid, ntype]
		elif out_v is Color:
			if not _finite_color(out_v as Color):
				return "Node '%s' (%s) produced a non-finite color." % [nid, ntype]
		else:
			return "Node '%s' (%s) produced an unsupported value type." % [nid, ntype]
		if ntype in ["TileSelect", "OutputTile", "ExistingTile"]:
			if not (out_v is int) or int(out_v) < 0 or int(out_v) > 15:
				return "Node '%s' (%s) produced invalid tile index %s." % [nid, ntype, str(out_v)]
	return ""


## Deterministic migration of a validated v1 layer. Returns {} when the input
## is not a migratable v1 graph; callers leave the original layer untouched in
## that case so unsupported v1 graphs remain on their existing route.
static func migrate_v1_layer(layer: Dictionary) -> Dictionary:
	if not (layer.get("links") is Dictionary):
		return {}
	var links: Dictionary = layer["links"]
	var roots: Array[String] = []
	for output_name in ["Output", "Color Output", "Tile Output"]:
		var row: Variant = links.get(output_name, [])
		if row is Array and (row as Array).size() > 0 and String((row as Array)[0]) != "":
			roots.append(output_name)
	if roots.is_empty():
		return {}
	var needed := {}
	var visiting := {}
	for root in roots:
		if not _collect_v1_node(root, links, needed, visiting):
			return {}
	for v1name in V1_ORDER:
		if needed.has(v1name) and not V1_TYPE_MAP.has(v1name):
			return {}
	var nodes_arr: Array = []
	for v1name_v in V1_ORDER:
		var v1name := String(v1name_v)
		if not needed.has(v1name):
			continue
		var nid: String = "v1_" + v1name.to_lower().replace(" ", "_")
		var ntype: String = String(V1_TYPE_MAP[v1name])
		var pos: Vector2 = V1_POSITIONS.get(v1name, Vector2(40, 40))
		nodes_arr.append(make_node(nid, ntype, pos, _v1_node_params(v1name, layer)))
	var edges_arr: Array = []
	for v1name_v in V1_ORDER:
		var v1name := String(v1name_v)
		if not needed.has(v1name):
			continue
		var to_id: String = "v1_" + v1name.to_lower().replace(" ", "_")
		var row: Variant = links.get(v1name, [])
		if not (row is Array):
			continue
		for port_idx in (row as Array).size():
			var src := String((row as Array)[port_idx])
			if src.is_empty():
				continue
			if not needed.has(src) or not V1_TYPE_MAP.has(src):
				return {}
			edges_arr.append({
				"from": "v1_" + src.to_lower().replace(" ", "_"),
				"from_port": 0,
				"to": to_id,
				"to_port": port_idx,
			})
	var graph := {
		"schema": SCHEMA_ID, "version": SCHEMA_VERSION,
		"name": String(layer.get("name", "Migrated v1 Graph")),
		"nextNodeId": 1, "nodes": nodes_arr, "edges": edges_arr,
	}
	var err := validate_graph_error(graph)
	if not err.is_empty():
		return {}
	return normalize_graph(graph)


static func _collect_v1_node(name: String, links: Dictionary, needed: Dictionary, visiting: Dictionary) -> bool:
	if name.is_empty():
		return true
	if visiting.has(name):
		if int(visiting[name]) == 1:
			return false
		return true
	if not V1_TYPE_MAP.has(name):
		return false
	visiting[name] = 1
	var row: Variant = links.get(name, [])
	if row is Array:
		for src_v in (row as Array):
			var src := String(src_v)
			if not src.is_empty() and not _collect_v1_node(src, links, needed, visiting):
				return false
	visiting[name] = 2
	needed[name] = true
	return true


static func _v1_node_params(v1name: String, layer: Dictionary) -> Dictionary:
	match v1name:
		"Noise":
			return {
				"seed": int(layer.get("seed", 42.0)),
				"scale": float(layer.get("scale", 28.0)),
				"amplitude": float(layer.get("amplitude", 10.0)),
				"octaves": 1, "noise_type": "simplex",
				"persistence": 0.5, "lacunarity": 2.0,
			}
		"Blend":
			return {"mode": "add", "weight_a": 1.0, "weight_b": 1.0, "weight_c": 1.0}
		"Clamp":
			return {"low": float(layer.get("low", -200.0)), "high": float(layer.get("high", 250.0))}
		"Mask":
			return {"value": float(layer.get("mask_weight", 1.0))}
		"Color Ramp":
			return {
				"low": float(layer.get("low", -200.0)),
				"high": float(layer.get("high", 250.0)),
				"color_low": int(layer.get("color_low", 0x665841)),
				"color_high": int(layer.get("color_high", 0xe2d4aa)),
			}
		"Height Range Mask":
			return {"low": float(layer.get("low", -200.0)), "high": float(layer.get("high", 250.0))}
		"Slope Mask":
			return {"slope_low": float(layer.get("slope_low", 5.0)), "slope_high": float(layer.get("slope_high", 30.0))}
		"Threshold":
			return {"tile_height": float(layer.get("tile_height", 100.0))}
		"Tile Select":
			return {
				"tile_low": int(layer.get("tile_low", 0)),
				"tile_high": int(layer.get("tile_high", 1)),
				"tile_height": float(layer.get("tile_height", 100.0)),
			}
	return {}
