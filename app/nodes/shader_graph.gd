extends RefCounted
## Procedural Terrain Shader Graph IR, Type/Cycle Validator & Deterministic CPU Region
## Evaluator (SAIHANDOFF-2 W9: R21).
##
## Supports typed sockets (SCALAR, VECTOR2, COLOR, MASK, HEIGHT, SLOPE, CURVATURE,
## TILE_WEIGHTS), Inputs, Procedural Generators (FBM/Simplex/Value/Domain-Warp Noise,
## Voronoi F1/F2/Edge, DomainTransform), Masks & Math, Color Ramps, Spatial 2D Filters
## (Box/Gaussian Blur, Sobel EdgeDetect, Sharpen, Erode/Dilate Morphology, Levels), and
## explicit Tier-A (Editor-Only) vs Tier-B (Native TER RGB / Base Tile / Height Delta)
## outputs. Region evaluation computes exact filter halo padding so dirty-region updates
## match full-map evaluation bit-for-bit with zero tile seams.

const Terrain := preload("res://formats/terrain_v5.gd")
const ColorLayers := preload("res://core/color_layers.gd")

const SCHEMA_VERSION := 1
const MAX_NODES := 64
const MAX_EDGES := 192
const MAX_FILTER_RADIUS := 8
const MAX_OCTAVES := 8

enum SocketType {
	SCALAR = 0,
	VECTOR2 = 1,
	COLOR = 2,
	MASK = 3,
	HEIGHT = 4,
	SLOPE = 5,
	CURVATURE = 6,
	TILE_WEIGHTS = 7,
}

const SOCKET_LABELS := {
	SocketType.SCALAR: "Scalar",
	SocketType.VECTOR2: "Vec2",
	SocketType.COLOR: "Color",
	SocketType.MASK: "Mask",
	SocketType.HEIGHT: "Height",
	SocketType.SLOPE: "Slope",
	SocketType.CURVATURE: "Curvature",
	SocketType.TILE_WEIGHTS: "Tile",
}

const SOCKET_COLORS := {
	SocketType.SCALAR: Color("#D8C87A"),
	SocketType.VECTOR2: Color("#88B8E0"),
	SocketType.COLOR: Color("#E09060"),
	SocketType.MASK: Color("#C8D8B8"),
	SocketType.HEIGHT: Color("#F0D060"),
	SocketType.SLOPE: Color("#78C8B8"),
	SocketType.CURVATURE: Color("#C888D8"),
	SocketType.TILE_WEIGHTS: Color("#A89870"),
}

const OUTPUT_NODE_TYPES := [
	"OutputColor",
	"OutputTile",
	"OutputMask",
	"OutputHeightDelta",
	"OutputShaderPreview",
]

const NODE_DEFS := {
	# --- Inputs ---
	"ConstantFloat": {
		"category": "Inputs", "title": "Constant Float", "tier": "both",
		"desc": "Outputs a constant scalar value.",
		"inputs": [], "outputs": [["value", SocketType.SCALAR]],
		"defaults": {"value": 0.5},
	},
	"ConstantColor": {
		"category": "Inputs", "title": "Constant Color", "tier": "both",
		"desc": "Outputs a constant RGB color.",
		"inputs": [], "outputs": [["color", SocketType.COLOR]],
		"defaults": {"color": [0.65, 0.58, 0.42]},
	},
	"TerrainHeight": {
		"category": "Inputs", "title": "Terrain Height", "tier": "both",
		"desc": "Reads committed terrain elevation (m) at each sample.",
		"inputs": [], "outputs": [["height", SocketType.HEIGHT]],
		"defaults": {},
	},
	"TerrainSlope": {
		"category": "Inputs", "title": "Terrain Slope (°)", "tier": "both",
		"desc": "Computes terrain slope angle in degrees (0–90°).",
		"inputs": [], "outputs": [["slope", SocketType.SLOPE]],
		"defaults": {},
	},
	"TerrainNormal": {
		"category": "Inputs", "title": "Terrain Normal", "tier": "both",
		"desc": "Surface normal encoded as RGB (X, Y, Z remapped to 0–1).",
		"inputs": [], "outputs": [["normal", SocketType.COLOR]],
		"defaults": {},
	},
	"TerrainCurvature": {
		"category": "Inputs", "title": "Terrain Curvature", "tier": "both",
		"desc": "Laplacian curvature: positive on ridges/peaks, negative in valleys.",
		"inputs": [], "outputs": [["curvature", SocketType.CURVATURE]],
		"defaults": {"scale": 1.0},
	},
	"WorldCoords": {
		"category": "Inputs", "title": "World XZ Coords", "tier": "both",
		"desc": "World-space (X, Z) coordinates in meters.",
		"inputs": [], "outputs": [["coords", SocketType.VECTOR2]],
		"defaults": {},
	},
	"ExistingColor": {
		"category": "Inputs", "title": "Existing TER Color", "tier": "native",
		"desc": "Reads committed native TER vertex color.",
		"inputs": [], "outputs": [["color", SocketType.COLOR]],
		"defaults": {},
	},
	"ExistingTile": {
		"category": "Inputs", "title": "Existing TER Tile", "tier": "native",
		"desc": "Reads committed native TER base tile ID (0–15) normalized to 0–1.",
		"inputs": [], "outputs": [["tile", SocketType.SCALAR]],
		"defaults": {},
	},
	"MaskInput": {
		"category": "Inputs", "title": "Mask Input", "tier": "both",
		"desc": "Reads a constant or layer mask value (0–1).",
		"inputs": [], "outputs": [["mask", SocketType.MASK]],
		"defaults": {"value": 1.0},
	},

	# --- Generators ---
	"DomainTransform": {
		"category": "Generators", "title": "Domain Transform", "tier": "both",
		"desc": "Translates, rotates and scales 2D world coordinates.",
		"inputs": [["coords", SocketType.VECTOR2]], "outputs": [["coords", SocketType.VECTOR2]],
		"defaults": {"offset_x": 0.0, "offset_z": 0.0, "rotation_deg": 0.0, "scale_x": 1.0, "scale_z": 1.0},
	},
	"FbmNoise": {
		"category": "Generators", "title": "FBM / Simplex Noise", "tier": "both",
		"desc": "Deterministic multi-octave Simplex/Value FBM noise with optional domain warp.",
		"inputs": [["coords", SocketType.VECTOR2]], "outputs": [["value", SocketType.SCALAR]],
		"defaults": {"noise_type": "simplex", "seed": 42, "scale": 64.0, "octaves": 4, "persistence": 0.5, "lacunarity": 2.0, "warp": 0.0},
	},
	"Voronoi": {
		"category": "Generators", "title": "Voronoi / Cellular", "tier": "both",
		"desc": "Deterministic cellular distance field (F1, F2, or F2−F1 rock/crater edges).",
		"inputs": [["coords", SocketType.VECTOR2]], "outputs": [["value", SocketType.SCALAR]],
		"defaults": {"seed": 17, "scale": 48.0, "mode": "f1", "jitter": 0.85},
	},

	# --- Masks & Math ---
	"Remap": {
		"category": "Masks & Math", "title": "Remap", "tier": "both",
		"desc": "Maps [in_min, in_max] linearly into [out_min, out_max].",
		"inputs": [["x", SocketType.SCALAR]], "outputs": [["out", SocketType.SCALAR]],
		"defaults": {"in_min": 0.0, "in_max": 1.0, "out_min": 0.0, "out_max": 1.0, "clamp": true},
	},
	"Clamp": {
		"category": "Masks & Math", "title": "Clamp", "tier": "both",
		"desc": "Clamps scalar values to [lo, hi].",
		"inputs": [["x", SocketType.SCALAR]], "outputs": [["out", SocketType.SCALAR]],
		"defaults": {"lo": 0.0, "hi": 1.0},
	},
	"Math": {
		"category": "Masks & Math", "title": "Math", "tier": "both",
		"desc": "Unary/binary math: add, sub, mul, div, min, max, pow, invert, abs, smoothstep.",
		"inputs": [["a", SocketType.SCALAR], ["b", SocketType.SCALAR]], "outputs": [["out", SocketType.SCALAR]],
		"defaults": {"op": "mul", "b_const": 1.0},
	},
	"HeightMask": {
		"category": "Masks & Math", "title": "Height Range Mask", "tier": "both",
		"desc": "Soft mask active where terrain height lies between low and high (m).",
		"inputs": [["height", SocketType.HEIGHT]], "outputs": [["mask", SocketType.MASK]],
		"defaults": {"low": 80.0, "high": 160.0, "falloff": 16.0},
	},
	"SlopeMask": {
		"category": "Masks & Math", "title": "Slope Angle Mask", "tier": "both",
		"desc": "Soft mask active where slope angle lies between low_deg and high_deg.",
		"inputs": [["slope", SocketType.SLOPE]], "outputs": [["mask", SocketType.MASK]],
		"defaults": {"low_deg": 12.0, "high_deg": 65.0, "falloff_deg": 6.0},
	},
	"CurvatureMask": {
		"category": "Masks & Math", "title": "Curvature Mask", "tier": "both",
		"desc": "Isolates ridges (convex), valleys (concave), or both from Laplacian curvature.",
		"inputs": [["curvature", SocketType.CURVATURE]], "outputs": [["mask", SocketType.MASK]],
		"defaults": {"mode": "ridge", "threshold": 0.05, "gain": 4.0},
	},
	"MixBlend": {
		"category": "Masks & Math", "title": "Mix / Blend Color", "tier": "both",
		"desc": "Blends Base and Paint RGB via Normal/Multiply/Screen/Overlay/Add/Sub/Min/Max with opacity & mask.",
		"inputs": [["base", SocketType.COLOR], ["paint", SocketType.COLOR], ["mask", SocketType.MASK]],
		"outputs": [["color", SocketType.COLOR]],
		"defaults": {"mode": "normal", "opacity": 1.0},
	},

	# --- Color & Filters ---
	"ColorRamp": {
		"category": "Color & Filters", "title": "Color Ramp", "tier": "both",
		"desc": "Multi-stop color gradient (linear, smooth, or constant step interpolation).",
		"inputs": [["t", SocketType.SCALAR]], "outputs": [["color", SocketType.COLOR]],
		"defaults": {
			"interp": "linear",
			"stops": [
				{"pos": 0.0, "color": [0.22, 0.28, 0.18]},
				{"pos": 0.5, "color": [0.56, 0.50, 0.36]},
				{"pos": 1.0, "color": [0.85, 0.84, 0.78]},
			],
		},
	},
	"Blur": {
		"category": "Color & Filters", "title": "Blur (Box / Gaussian)", "tier": "both",
		"desc": "Separable 2D spatial blur with halo-safe boundary handling.",
		"inputs": [["x", SocketType.SCALAR]], "outputs": [["out", SocketType.SCALAR]],
		"defaults": {"mode": "gaussian", "radius": 2},
	},
	"EdgeDetect": {
		"category": "Color & Filters", "title": "Edge Detect (Sobel)", "tier": "both",
		"desc": "3×3 Sobel gradient magnitude detector.",
		"inputs": [["x", SocketType.SCALAR]], "outputs": [["edge", SocketType.MASK]],
		"defaults": {"strength": 1.0},
	},
	"Sharpen": {
		"category": "Color & Filters", "title": "Sharpen (Unsharp)", "tier": "both",
		"desc": "3×3 unsharp-mask contrast enhancement.",
		"inputs": [["x", SocketType.SCALAR]], "outputs": [["out", SocketType.SCALAR]],
		"defaults": {"amount": 0.75},
	},
	"Morphology": {
		"category": "Color & Filters", "title": "Erode / Dilate", "tier": "both",
		"desc": "2D morphological min (erode) or max (dilate) filter.",
		"inputs": [["mask", SocketType.MASK]], "outputs": [["mask", SocketType.MASK]],
		"defaults": {"op": "dilate", "radius": 1},
	},
	"Levels": {
		"category": "Color & Filters", "title": "Levels / Gamma", "tier": "both",
		"desc": "Remaps input black/white points with gamma curve to output range.",
		"inputs": [["x", SocketType.SCALAR]], "outputs": [["out", SocketType.SCALAR]],
		"defaults": {"in_black": 0.0, "in_white": 1.0, "gamma": 1.0, "out_black": 0.0, "out_white": 1.0},
	},

	# --- Outputs ---
	"OutputColor": {
		"category": "Outputs", "title": "Output Color (Native TER RGB)", "tier": "native",
		"desc": "Bakes into native BZCC TER vertex colors (Tier B Native Export).",
		"inputs": [["color", SocketType.COLOR], ["mask", SocketType.MASK]], "outputs": [],
		"defaults": {},
	},
	"OutputTile": {
		"category": "Outputs", "title": "Output Base Tile (Native TER 0–15)", "tier": "native",
		"desc": "Selects native BZCC TER base texture slot 0–15 (Tier B Native Export).",
		"inputs": [["selector", SocketType.SCALAR], ["mask", SocketType.MASK]], "outputs": [],
		"defaults": {"slot_low": 0, "slot_high": 3, "threshold": 0.5},
	},
	"OutputMask": {
		"category": "Outputs", "title": "Output Mask", "tier": "editor",
		"desc": "Emits an editor-usable scalar mask buffer (0–1).",
		"inputs": [["mask", SocketType.MASK]], "outputs": [],
		"defaults": {},
	},
	"OutputHeightDelta": {
		"category": "Outputs", "title": "Output Height Delta (Native TER)", "tier": "native",
		"desc": "Adds a scaled height delta (m) into native TER heights (Tier B Native Export).",
		"inputs": [["delta", SocketType.SCALAR], ["mask", SocketType.MASK]], "outputs": [],
		"defaults": {"scale_m": 12.0},
	},
	"OutputShaderPreview": {
		"category": "Outputs", "title": "Output Shader Preview [EDITOR-ONLY]", "tier": "editor",
		"desc": "Tier A Editor-Only preview output; never claims native BZCC shader export.",
		"inputs": [["color", SocketType.COLOR]], "outputs": [],
		"defaults": {},
	},
}

var error := ""


static func socket_compatible(from_type: int, to_type: int) -> bool:
	if from_type == to_type:
		return true
	var scalar_family := [SocketType.SCALAR, SocketType.MASK, SocketType.HEIGHT, SocketType.SLOPE, SocketType.CURVATURE]
	if from_type in scalar_family and to_type in scalar_family:
		return true
	return false


static func make_node(node_id: String, node_type: String, pos: Vector2 = Vector2.ZERO, params_override: Dictionary = {}) -> Dictionary:
	var def: Dictionary = NODE_DEFS.get(node_type, {})
	var params: Dictionary = (def.get("defaults", {}) as Dictionary).duplicate(true)
	for k in params_override:
		params[k] = params_override[k]
	return {
		"id": node_id,
		"type": node_type,
		"pos": [pos.x, pos.y],
		"params": params,
	}


## Builds a ready-to-use guided Terrain Shader Graph:
## Height + Slope + FBM Noise -> ColorRamp + MixBlend -> OutputColor (Native TER RGB)
## + SlopeMask -> OutputTile (Native TER Base Tile).
static func make_default_graph() -> Dictionary:
	return {
		"schema": SCHEMA_VERSION,
		"name": "Slope & Noise Terrain Shader",
		"nodes": [
			make_node("h", "TerrainHeight", Vector2(40, 40)),
			make_node("s", "TerrainSlope", Vector2(40, 160)),
			make_node("n", "FbmNoise", Vector2(40, 280), {"seed": 42, "scale": 48.0, "octaves": 4}),
			make_node("rm", "Remap", Vector2(240, 40), {"in_min": 60.0, "in_max": 160.0, "out_min": 0.0, "out_max": 1.0, "clamp": true}),
			make_node("sm", "SlopeMask", Vector2(240, 160), {"low_deg": 14.0, "high_deg": 55.0, "falloff_deg": 8.0}),
			make_node("ramp", "ColorRamp", Vector2(440, 40)),
			make_node("rock", "ConstantColor", Vector2(440, 210), {"color": [0.42, 0.38, 0.34]}),
			make_node("mix", "MixBlend", Vector2(650, 80), {"mode": "normal", "opacity": 0.85}),
			make_node("out_col", "OutputColor", Vector2(880, 80)),
			make_node("out_tile", "OutputTile", Vector2(880, 230), {"slot_low": 0, "slot_high": 2, "threshold": 0.45}),
		],
		"edges": [
			{"from": "h", "from_port": 0, "to": "rm", "to_port": 0},
			{"from": "rm", "from_port": 0, "to": "ramp", "to_port": 0},
			{"from": "s", "from_port": 0, "to": "sm", "to_port": 0},
			{"from": "ramp", "from_port": 0, "to": "mix", "to_port": 0},
			{"from": "rock", "from_port": 0, "to": "mix", "to_port": 1},
			{"from": "sm", "from_port": 0, "to": "mix", "to_port": 2},
			{"from": "mix", "from_port": 0, "to": "out_col", "to_port": 0},
			{"from": "sm", "from_port": 0, "to": "out_tile", "to_port": 0},
		],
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
		var arr: Array = val
		var out: Array = []
		for item in arr:
			out.append(_canonicalize_value(item))
		return out
	return val


static func graph_digest(graph: Dictionary) -> String:
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	ctx.update(JSON.stringify(_canonicalize_value(graph)).to_utf8_buffer())
	return ctx.finish().hex_encode()


static func deserialize_graph(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = (raw as Dictionary).duplicate(true)
	if int(d.get("schema", 0)) != SCHEMA_VERSION:
		return {}
	if not (d.get("nodes") is Array) or not (d.get("edges") is Array):
		return {}
	return d


## Structural draft validation: schema shape, node identities/types/params,
## typed edges and acyclic order. A draft may temporarily lack an Output node
## while the user is still wiring the graph; evaluator/commit paths use
## validate_graph (or evaluation_ready_error) to require a usable Output.
func validate_structure(graph: Dictionary) -> bool:
	return _validate_graph_body(graph, false)


func validate_graph(graph: Dictionary) -> bool:
	return _validate_graph_body(graph, true)


func evaluation_ready_error(graph: Dictionary) -> String:
	if not validate_graph(graph):
		return error
	var incoming := {}
	for e_v in graph.get("edges", []):
		if e_v is Dictionary:
			var e: Dictionary = e_v
			incoming["%s:%d" % [String(e.get("to", "")), int(e.get("to_port", 0))]] = true
	for n_v in graph.get("nodes", []):
		if n_v is Dictionary and String((n_v as Dictionary).get("type", "")) in OUTPUT_NODE_TYPES:
			var nid := String((n_v as Dictionary).get("id", ""))
			if incoming.has(nid + ":0"):
				return ""
	return "A shader graph needs at least one connected Output node."


func _validate_graph_body(graph: Dictionary, require_output: bool) -> bool:
	error = ""
	if not (graph.get("nodes") is Array) or not (graph.get("edges") is Array):
		error = "Shader graph must contain 'nodes' and 'edges' arrays."
		return false
	var nodes_arr: Array = graph["nodes"]
	var edges_arr: Array = graph["edges"]
	if nodes_arr.is_empty():
		error = "A shader graph needs at least one node."
		return false
	if nodes_arr.size() > MAX_NODES:
		error = "Shader graph exceeds maximum node budget (%d)." % MAX_NODES
		return false
	if edges_arr.size() > MAX_EDGES:
		error = "Shader graph exceeds maximum edge budget (%d)." % MAX_EDGES
		return false
	var by_id := {}
	for n_v in nodes_arr:
		if not (n_v is Dictionary):
			error = "Malformed node entry."
			return false
		var n: Dictionary = n_v
		var nid := String(n.get("id", "")).strip_edges()
		var ntype := String(n.get("type", ""))
		if nid.is_empty() or by_id.has(nid):
			error = "Invalid or duplicate node id '%s'." % nid
			return false
		if not NODE_DEFS.has(ntype):
			error = "Unknown shader node type '%s'." % ntype
			return false
		var p_err := _validate_node_params(ntype, n.get("params", {}))
		if not p_err.is_empty():
			error = "%s (%s): %s" % [nid, ntype, p_err]
			return false
		by_id[nid] = n
	var incoming := {} # nid -> Array of source nids
	var used_inputs := {}
	for e_v in edges_arr:
		if not (e_v is Dictionary):
			error = "Malformed edge entry."
			return false
		var e: Dictionary = e_v
		var from_id := String(e.get("from", ""))
		var to_id := String(e.get("to", ""))
		var from_p := int(e.get("from_port", 0))
		var to_p := int(e.get("to_port", 0))
		if not by_id.has(from_id) or not by_id.has(to_id):
			error = "Edge references missing node (%s -> %s)." % [from_id, to_id]
			return false
		if from_id == to_id:
			error = "Self-loop cycle on node '%s'." % from_id
			return false
		var from_def: Dictionary = NODE_DEFS[String((by_id[from_id] as Dictionary)["type"])]
		var to_def: Dictionary = NODE_DEFS[String((by_id[to_id] as Dictionary)["type"])]
		var outs: Array = from_def["outputs"]
		var ins: Array = to_def["inputs"]
		if from_p < 0 or from_p >= outs.size():
			error = "Invalid output port %d on '%s'." % [from_p, from_id]
			return false
		if to_p < 0 or to_p >= ins.size():
			error = "Invalid input port %d on '%s'." % [to_p, to_id]
			return false
		var from_t: int = int((outs[from_p] as Array)[1])
		var to_t: int = int((ins[to_p] as Array)[1])
		if not socket_compatible(from_t, to_t):
			error = "Type mismatch: %s (%s) cannot connect to %s.%s (%s)." % [
				from_id, SOCKET_LABELS[from_t], to_id, String((ins[to_p] as Array)[0]), SOCKET_LABELS[to_t]]
			return false
		var in_key := "%s:%d" % [to_id, to_p]
		if used_inputs.has(in_key):
			error = "Multiple edges target %s port %d." % [to_id, to_p]
			return false
		used_inputs[in_key] = true
		if not incoming.has(to_id):
			incoming[to_id] = []
		(incoming[to_id] as Array).append(from_id)

	# 3-color cycle detection
	var state := {}
	for nid: String in by_id:
		if not _dfs_acyclic(nid, incoming, state):
			return false
	var has_output := false
	for n_v in nodes_arr:
		if String((n_v as Dictionary)["type"]) in ["OutputColor", "OutputTile", "OutputMask", "OutputHeightDelta", "OutputShaderPreview"]:
			has_output = true
			break
	if require_output and not has_output:
		error = "A shader graph needs at least one Output node."
		return false
	error = ""
	return true


func _dfs_acyclic(nid: String, incoming: Dictionary, state: Dictionary) -> bool:
	var st := int(state.get(nid, 0))
	if st == 1:
		error = "Shader graph contains a cycle involving '%s'." % nid
		return false
	if st == 2:
		return true
	state[nid] = 1
	for src: String in incoming.get(nid, []):
		if not _dfs_acyclic(src, incoming, state):
			return false
	state[nid] = 2
	return true


static func _validate_node_params(ntype: String, raw_params: Variant) -> String:
	if not (raw_params is Dictionary):
		return "params must be a Dictionary"
	var p: Dictionary = raw_params
	for k in p:
		var v: Variant = p[k]
		if v is float and not is_finite(v):
			return "parameter '%s' is non-finite" % str(k)
	match ntype:
		"FbmNoise":
			if float(p.get("scale", 64.0)) <= 0.0:
				return "scale must be positive"
			var oct := int(p.get("octaves", 4))
			if oct < 1 or oct > MAX_OCTAVES:
				return "octaves must be 1..%d" % MAX_OCTAVES
		"Voronoi":
			if float(p.get("scale", 48.0)) <= 0.0:
				return "scale must be positive"
		"Blur":
			var rad := int(p.get("radius", 2))
			if rad < 0 or rad > MAX_FILTER_RADIUS:
				return "radius must be 0..%d" % MAX_FILTER_RADIUS
		"Morphology":
			var rad := int(p.get("radius", 1))
			if rad < 0 or rad > 4:
				return "radius must be 0..4"
		"ColorRamp":
			var stops: Variant = p.get("stops", [])
			if not (stops is Array) or (stops as Array).size() < 2:
				return "ColorRamp requires at least 2 stops"
	return ""


## Computes exact spatial halo radius (in terrain samples) needed so evaluating a sub-region
## produces identical values to evaluating the entire terrain (zero boundary seams).
static func compute_halo_radius(graph: Dictionary) -> int:
	var nodes_by_id := {}
	for n_v in graph.get("nodes", []):
		if n_v is Dictionary:
			nodes_by_id[String((n_v as Dictionary)["id"])] = n_v
	var incoming := {}
	for e_v in graph.get("edges", []):
		if e_v is Dictionary:
			var to_id := String((e_v as Dictionary)["to"])
			if not incoming.has(to_id):
				incoming[to_id] = []
			(incoming[to_id] as Array).append(String((e_v as Dictionary)["from"]))
	var memo := {}
	var max_halo := 0
	for nid: String in nodes_by_id:
		max_halo = maxi(max_halo, _node_halo(nid, nodes_by_id, incoming, memo))
	return mini(max_halo, 24)


static func _node_halo(nid: String, nodes_by_id: Dictionary, incoming: Dictionary, memo: Dictionary) -> int:
	if memo.has(nid):
		return int(memo[nid])
	var n: Dictionary = nodes_by_id.get(nid, {})
	var ntype := String(n.get("type", ""))
	var p: Dictionary = n.get("params", {})
	var own := 0
	match ntype:
		"TerrainSlope", "TerrainNormal", "TerrainCurvature", "EdgeDetect", "Sharpen":
			own = 1
		"Blur":
			own = clampi(int(p.get("radius", 2)), 0, MAX_FILTER_RADIUS)
		"Morphology":
			own = clampi(int(p.get("radius", 1)), 0, 4)
	var child_max := 0
	for src: String in incoming.get(nid, []):
		child_max = maxi(child_max, _node_halo(src, nodes_by_id, incoming, memo))
	var total := own + child_max
	memo[nid] = total
	return total


## Evaluates the shader graph over `region` (clamped to `terrain.dimensions`) with automatic
## halo padding. Returns:
## { "ok": bool, "error": String, "region": Rect2i, "halo": int,
##   "colors": Dictionary(sample_idx -> rgb_word),
##   "tiles": Dictionary(block_idx -> slot_int),
##   "heights": Dictionary(sample_idx -> delta_m),
##   "mask": PackedFloat32Array (size = region.size.x * region.size.y),
##   "preview_image": Image (region.size, for OutputColor / OutputShaderPreview / solo_node_id),
##   "has_editor_only_output": bool, "native_outputs": Array[String] }
func evaluate_region(graph: Dictionary, terrain: Terrain, region: Rect2i,
		solo_node_id: String = "", committed_heights: PackedFloat32Array = PackedFloat32Array(),
		baseline_colors: Dictionary = {}, baseline_tiles: Dictionary = {}, cancel_token: Array = []) -> Dictionary:
	var ready_err := evaluation_ready_error(graph)
	if not ready_err.is_empty():
		return {"ok": false, "error": ready_err}
	if terrain == null or terrain.dimensions.x <= 0 or terrain.dimensions.y <= 0:
		return {"ok": false, "error": "Terrain is unavailable."}
	var bounds := Rect2i(Vector2i.ZERO, terrain.dimensions)
	var clipped := region.intersection(bounds)
	if not clipped.has_area():
		return {"ok": false, "error": "Evaluation region is outside terrain bounds."}
	var heights_src := committed_heights if committed_heights.size() == terrain.heights.size() else terrain.heights
	var halo := compute_halo_radius(graph)
	var eval_rect := clipped.grow(halo).intersection(bounds)
	var ew := eval_rect.size.x
	var eh := eval_rect.size.y
	var ecount := ew * eh

	var nodes_by_id := {}
	var incoming_edges := {} # to_id -> {to_port: from_id}
	for n_v in graph["nodes"]:
		var n: Dictionary = n_v
		nodes_by_id[String(n["id"])] = n
		incoming_edges[String(n["id"])] = {}
	for e_v in graph["edges"]:
		var e: Dictionary = e_v
		(incoming_edges[String(e["to"])] as Dictionary)[int(e["to_port"])] = String(e["from"])

	# Topological order
	var order: Array[String] = []
	var visited := {}
	for nid: String in nodes_by_id:
		_topo_visit(nid, incoming_edges, visited, order)

	var cache := {} # node_id -> {"type": SocketType, "scalar": PackedFloat32Array, "color": PackedColorArray, "vec2": PackedVector2Array}
	var dims := terrain.dimensions
	var origin := terrain.origin
	var spacing := terrain.SPACING

	for nid: String in order:
		if not cancel_token.is_empty() and bool(cancel_token[0]):
			return {"ok": false, "cancelled": true, "error": "Shader evaluation cancelled."}
		var n: Dictionary = nodes_by_id[nid]
		var ntype := String(n["type"])
		var p: Dictionary = n.get("params", {})
		var ins: Dictionary = incoming_edges[nid]
		cache[nid] = _eval_node(ntype, p, ins, cache, terrain, heights_src, baseline_colors, baseline_tiles, eval_rect, dims, origin, spacing, ew, eh, ecount)

	var out_colors := {}
	var out_color_raw := {}
	var out_color_masks := {}
	var out_tiles := {}
	var out_heights := {}
	var out_mask := PackedFloat32Array()
	var has_editor_only := false
	var native_outputs: Array[String] = []
	var preview_buf_color := PackedColorArray()
	var preview_buf_scalar := PackedFloat32Array()

	var off_x := clipped.position.x - eval_rect.position.x
	var off_z := clipped.position.y - eval_rect.position.y
	var cw := clipped.size.x
	var ch := clipped.size.y

	for nid: String in order:
		if not cancel_token.is_empty() and bool(cancel_token[0]):
			return {"ok": false, "cancelled": true, "error": "Shader evaluation cancelled."}
		var n: Dictionary = nodes_by_id[nid]
		var ntype := String(n["type"])
		var ins: Dictionary = incoming_edges[nid]
		var p: Dictionary = n.get("params", {})
		if ntype == "OutputColor" and ins.has(0):
			native_outputs.append("OutputColor")
			var col_buf: PackedColorArray = _as_color(cache[String(ins[0])], ecount)
			var mask_buf: PackedFloat32Array = _as_scalar(cache[String(ins[1])], ecount, 1.0) if ins.has(1) else PackedFloat32Array()
			var has_mask := not mask_buf.is_empty()
			preview_buf_color = col_buf
			for z in ch:
				if not cancel_token.is_empty() and bool(cancel_token[0]):
					return {"ok": false, "cancelled": true, "error": "Shader evaluation cancelled."}
				var tz := clipped.position.y + z
				var ez := (off_z + z) * ew + off_x
				var trow := tz * dims.x
				for x in cw:
					var ei := ez + x
					var c: Color = col_buf[ei]
					var idx := trow + clipped.position.x + x
					var src_word := Terrain.rgb_word(c)
					if has_mask:
						var m := clampf(mask_buf[ei], 0.0, 1.0)
						if m <= 0.001:
							continue
						if m < 0.999:
							out_color_raw[idx] = src_word
							out_color_masks[idx] = m
							var base_word := int(baseline_colors[idx]) if baseline_colors.has(idx) else terrain.committed_material_value(Terrain.Layer.COLOR, idx)
							out_colors[idx] = ColorLayers.blend_word(base_word, src_word, m)
							continue
					out_colors[idx] = src_word
		elif ntype == "OutputTile" and ins.has(0):
			native_outputs.append("OutputTile")
			var sel_buf: PackedFloat32Array = _as_scalar(cache[String(ins[0])], ecount, 0.0)
			var mask_buf: PackedFloat32Array = _as_scalar(cache[String(ins[1])], ecount, 1.0) if ins.has(1) else PackedFloat32Array()
			var s_lo := clampi(int(p.get("slot_low", 0)), 0, 15)
			var s_hi := clampi(int(p.get("slot_high", 3)), 0, 15)
			var thr := float(p.get("threshold", 0.5))
			for z in ch:
				if not cancel_token.is_empty() and bool(cancel_token[0]):
					return {"ok": false, "cancelled": true, "error": "Shader evaluation cancelled."}
				var tz := clipped.position.y + z
				if tz % Terrain.BLOCK != Terrain.BLOCK / 2:
					continue
				var ez := (off_z + z) * ew + off_x
				for x in cw:
					var tx := clipped.position.x + x
					if tx % Terrain.BLOCK != Terrain.BLOCK / 2:
						continue
					var ei := ez + x
					if not mask_buf.is_empty() and mask_buf[ei] < 0.5:
						continue
					var blk := terrain.block_at(Vector2i(tx, tz))
					out_tiles[blk] = s_hi if sel_buf[ei] >= thr else s_lo
		elif ntype == "OutputHeightDelta" and ins.has(0):
			native_outputs.append("OutputHeightDelta")
			var d_buf: PackedFloat32Array = _as_scalar(cache[String(ins[0])], ecount, 0.0)
			var mask_buf: PackedFloat32Array = _as_scalar(cache[String(ins[1])], ecount, 1.0) if ins.has(1) else PackedFloat32Array()
			var sc_m := float(p.get("scale_m", 12.0))
			for z in ch:
				if not cancel_token.is_empty() and bool(cancel_token[0]):
					return {"ok": false, "cancelled": true, "error": "Shader evaluation cancelled."}
				var tz := clipped.position.y + z
				var ez := (off_z + z) * ew + off_x
				var trow := tz * dims.x
				for x in cw:
					var ei := ez + x
					var m := clampf(mask_buf[ei], 0.0, 1.0) if not mask_buf.is_empty() else 1.0
					var delta := d_buf[ei] * sc_m * m
					if absf(delta) > 0.001:
						out_heights[trow + clipped.position.x + x] = delta
		elif ntype == "OutputMask" and ins.has(0):
			var m_buf: PackedFloat32Array = _as_scalar(cache[String(ins[0])], ecount, 0.0)
			out_mask.resize(cw * ch)
			for z in ch:
				var ez := (off_z + z) * ew + off_x
				for x in cw:
					out_mask[z * cw + x] = clampf(m_buf[ez + x], 0.0, 1.0)
			preview_buf_scalar = m_buf
		elif ntype == "OutputShaderPreview" and ins.has(0):
			has_editor_only = true
			if preview_buf_color.is_empty():
				preview_buf_color = _as_color(cache[String(ins[0])], ecount)

	# Build 2D preview image (for solo node inspection OR primary output)
	var img := Image.create(cw, ch, false, Image.FORMAT_RGBA8)
	if not solo_node_id.is_empty() and cache.has(solo_node_id):
		var solo_val: Dictionary = cache[solo_node_id]
		if solo_val.has("color") and not (solo_val["color"] as PackedColorArray).is_empty():
			_blit_color(img, solo_val["color"], ew, off_x, off_z, cw, ch)
		else:
			var sc_buf := _as_scalar(solo_val, ecount, 0.0)
			_blit_scalar(img, sc_buf, ew, off_x, off_z, cw, ch)
	elif not preview_buf_color.is_empty():
		_blit_color(img, preview_buf_color, ew, off_x, off_z, cw, ch)
	elif not preview_buf_scalar.is_empty():
		_blit_scalar(img, preview_buf_scalar, ew, off_x, off_z, cw, ch)
	else:
		img.fill(Color(0.18, 0.17, 0.14, 1.0))

	return {
		"ok": true,
		"error": "",
		"region": clipped,
		"halo": halo,
		"colors": out_colors,
		"color_raw": out_color_raw,
		"color_masks": out_color_masks,
		"tiles": out_tiles,
		"heights": out_heights,
		"mask": out_mask,
		"preview_image": img,
		"has_editor_only_output": has_editor_only,
		"native_outputs": native_outputs,
	}


static func _topo_visit(nid: String, incoming_edges: Dictionary, visited: Dictionary, order: Array[String]) -> void:
	if visited.has(nid):
		return
	visited[nid] = true
	var ins: Dictionary = incoming_edges.get(nid, {})
	for port_k in ins:
		_topo_visit(String(ins[port_k]), incoming_edges, visited, order)
	order.append(nid)


static func _as_scalar(val: Dictionary, count: int, fallback: float = 0.0) -> PackedFloat32Array:
	if val.has("scalar") and (val["scalar"] as PackedFloat32Array).size() == count:
		return val["scalar"]
	var out := PackedFloat32Array()
	out.resize(count)
	if val.has("color") and (val["color"] as PackedColorArray).size() == count:
		var cols: PackedColorArray = val["color"]
		for i in count:
			var c: Color = cols[i]
			out[i] = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	else:
		out.fill(fallback)
	return out


static func _as_color(val: Dictionary, count: int) -> PackedColorArray:
	if val.has("color") and (val["color"] as PackedColorArray).size() == count:
		return val["color"]
	var out := PackedColorArray()
	out.resize(count)
	if val.has("scalar") and (val["scalar"] as PackedFloat32Array).size() == count:
		var sc: PackedFloat32Array = val["scalar"]
		for i in count:
			var v := clampf(sc[i], 0.0, 1.0)
			out[i] = Color(v, v, v, 1.0)
	else:
		out.fill(Color(0.5, 0.5, 0.5, 1.0))
	return out


static func _default_world_coords(eval_rect: Rect2i, origin: Vector2i, spacing: float, ew: int, eh: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(ew * eh)
	for z in eh:
		var wz := float(eval_rect.position.y + z + origin.y) * spacing
		var row := z * ew
		for x in ew:
			out[row + x] = Vector2(float(eval_rect.position.x + x + origin.x) * spacing, wz)
	return out


static func _eval_node(ntype: String, p: Dictionary, ins: Dictionary, cache: Dictionary,
		terrain: Terrain, heights: PackedFloat32Array, baseline_colors: Dictionary, baseline_tiles: Dictionary, eval_rect: Rect2i,
		dims: Vector2i, origin: Vector2i, spacing: float, ew: int, eh: int, count: int) -> Dictionary:
	var x0 := eval_rect.position.x
	var z0 := eval_rect.position.y
	var t_w := dims.x
	var t_h := dims.y
	match ntype:
		"ConstantFloat", "MaskInput":
			var buf := PackedFloat32Array(); buf.resize(count); buf.fill(float(p.get("value", 0.5)))
			return {"scalar": buf}
		"ConstantColor":
			var ca: Array = p.get("color", [0.65, 0.58, 0.42])
			var col := Color(float(ca[0]), float(ca[1]), float(ca[2]), 1.0) if ca.size() >= 3 else Color(0.5, 0.5, 0.5, 1.0)
			var buf := PackedColorArray(); buf.resize(count); buf.fill(col)
			return {"color": buf}
		"TerrainHeight":
			var buf := PackedFloat32Array(); buf.resize(count)
			for z in eh:
				var trow := (z0 + z) * t_w
				var row := z * ew
				for x in ew:
					buf[row + x] = heights[trow + x0 + x]
			return {"scalar": buf}
		"TerrainSlope":
			var buf := PackedFloat32Array(); buf.resize(count)
			var inv_2s := 1.0 / (2.0 * spacing)
			for z in eh:
				var tz := z0 + z
				var zm := maxi(0, tz - 1) * t_w
				var zp := mini(t_h - 1, tz + 1) * t_w
				var zc := tz * t_w
				var row := z * ew
				for x in ew:
					var tx := x0 + x
					var xm := maxi(0, tx - 1)
					var xp := mini(t_w - 1, tx + 1)
					var gx := (heights[zc + xp] - heights[zc + xm]) * inv_2s
					var gz := (heights[zp + tx] - heights[zm + tx]) * inv_2s
					buf[row + x] = rad_to_deg(atan(sqrt(gx * gx + gz * gz)))
			return {"scalar": buf}
		"TerrainNormal":
			var buf := PackedColorArray(); buf.resize(count)
			var inv_2s := 1.0 / (2.0 * spacing)
			for z in eh:
				var tz := z0 + z
				var zm := maxi(0, tz - 1) * t_w
				var zp := mini(t_h - 1, tz + 1) * t_w
				var zc := tz * t_w
				var row := z * ew
				for x in ew:
					var tx := x0 + x
					var xm := maxi(0, tx - 1)
					var xp := mini(t_w - 1, tx + 1)
					var gx := (heights[zc + xp] - heights[zc + xm]) * inv_2s
					var gz := (heights[zp + tx] - heights[zm + tx]) * inv_2s
					var nrm := Vector3(-gx, 1.0, -gz).normalized()
					buf[row + x] = Color(nrm.x * 0.5 + 0.5, nrm.y * 0.5 + 0.5, nrm.z * 0.5 + 0.5, 1.0)
			return {"color": buf}
		"TerrainCurvature":
			var buf := PackedFloat32Array(); buf.resize(count)
			var sc := float(p.get("scale", 1.0)) / maxf(0.01, spacing * spacing)
			for z in eh:
				var tz := z0 + z
				var zm := maxi(0, tz - 1) * t_w
				var zp := mini(t_h - 1, tz + 1) * t_w
				var zc := tz * t_w
				var row := z * ew
				for x in ew:
					var tx := x0 + x
					var xm := maxi(0, tx - 1)
					var xp := mini(t_w - 1, tx + 1)
					var hc := heights[zc + tx]
					# Positive on convex ridges, negative in concave valleys
					var lap := (4.0 * hc - heights[zc + xm] - heights[zc + xp] - heights[zm + tx] - heights[zp + tx]) * sc
					buf[row + x] = lap
			return {"scalar": buf}
		"WorldCoords":
			return {"vec2": _default_world_coords(eval_rect, origin, spacing, ew, eh)}
		"ExistingColor":
			var buf := PackedColorArray(); buf.resize(count)
			for z in eh:
				var tz := z0 + z
				var trow := tz * t_w
				var row := z * ew
				for x in ew:
					var idx := trow + x0 + x
					var word := int(baseline_colors[idx]) if baseline_colors.has(idx) else terrain.committed_material_value(Terrain.Layer.COLOR, idx)
					buf[row + x] = Terrain.word_color(word)
			return {"color": buf}
		"ExistingTile":
			var buf := PackedFloat32Array(); buf.resize(count)
			for z in eh:
				var tz := z0 + z
				var row := z * ew
				for x in ew:
					var blk := terrain.block_at(Vector2i(x0 + x, tz))
					var word := int(baseline_tiles[blk]) if baseline_tiles.has(blk) else terrain.committed_material_value(Terrain.Layer.TILES, blk)
					buf[row + x] = float(word & 15) / 15.0
			return {"scalar": buf}
		"DomainTransform":
			var coords: PackedVector2Array = cache[String(ins[0])]["vec2"] if ins.has(0) and cache[String(ins[0])].has("vec2") else _default_world_coords(eval_rect, origin, spacing, ew, eh)
			var ox := float(p.get("offset_x", 0.0))
			var oz := float(p.get("offset_z", 0.0))
			var rad := deg_to_rad(float(p.get("rotation_deg", 0.0)))
			var cs := cos(rad)
			var sn := sin(rad)
			var sx := float(p.get("scale_x", 1.0))
			var sz := float(p.get("scale_z", 1.0))
			var out := PackedVector2Array(); out.resize(count)
			for i in count:
				var v := coords[i]
				var rx := (v.x * cs - v.y * sn) * sx + ox
				var rz := (v.x * sn + v.y * cs) * sz + oz
				out[i] = Vector2(rx, rz)
			return {"vec2": out}
		"FbmNoise":
			var coords: PackedVector2Array = cache[String(ins[0])]["vec2"] if ins.has(0) and cache[String(ins[0])].has("vec2") else _default_world_coords(eval_rect, origin, spacing, ew, eh)
			var noise := FastNoiseLite.new()
			var kind := String(p.get("noise_type", "simplex")).to_lower()
			noise.noise_type = FastNoiseLite.TYPE_VALUE if kind == "value" else FastNoiseLite.TYPE_SIMPLEX
			noise.seed = int(p.get("seed", 42))
			noise.frequency = 1.0 / maxf(0.1, float(p.get("scale", 64.0)))
			var oct := clampi(int(p.get("octaves", 4)), 1, MAX_OCTAVES)
			noise.fractal_type = FastNoiseLite.FRACTAL_FBM if oct > 1 else FastNoiseLite.FRACTAL_NONE
			noise.fractal_octaves = oct
			noise.fractal_gain = clampf(float(p.get("persistence", 0.5)), 0.05, 1.0)
			noise.fractal_lacunarity = clampf(float(p.get("lacunarity", 2.0)), 1.0, 4.0)
			var warp_amt := float(p.get("warp", 0.0))
			var warp_noise: FastNoiseLite = null
			if absf(warp_amt) > 0.001:
				warp_noise = FastNoiseLite.new()
				warp_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
				warp_noise.seed = noise.seed + 1337
				warp_noise.frequency = noise.frequency * 0.7
			var buf := PackedFloat32Array(); buf.resize(count)
			for i in count:
				var v := coords[i]
				if warp_noise != null:
					var wx := warp_noise.get_noise_2d(v.x, v.y) * warp_amt
					var wz := warp_noise.get_noise_2d(v.x + 191.3, v.y - 73.1) * warp_amt
					v += Vector2(wx, wz)
				buf[i] = clampf(noise.get_noise_2d(v.x, v.y) * 0.5 + 0.5, 0.0, 1.0)
			return {"scalar": buf}
		"Voronoi":
			var coords: PackedVector2Array = cache[String(ins[0])]["vec2"] if ins.has(0) and cache[String(ins[0])].has("vec2") else _default_world_coords(eval_rect, origin, spacing, ew, eh)
			var scale := maxf(0.5, float(p.get("scale", 48.0)))
			var inv_scale := 1.0 / scale
			var seed_val := int(p.get("seed", 17))
			var mode := String(p.get("mode", "f1")).to_lower()
			var jitter := clampf(float(p.get("jitter", 0.85)), 0.0, 1.0)
			var buf := PackedFloat32Array(); buf.resize(count)
			for i in count:
				var gx := coords[i].x * inv_scale
				var gz := coords[i].y * inv_scale
				var ix := int(floorf(gx))
				var iz := int(floorf(gz))
				var d1 := INF
				var d2 := INF
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						var cx := ix + dx
						var cz := iz + dz
						var h1 := _hash2d(cx, cz, seed_val)
						var h2 := _hash2d(cx, cz, seed_val + 7919)
						var px := float(cx) + 0.5 + (h1 - 0.5) * jitter
						var pz := float(cz) + 0.5 + (h2 - 0.5) * jitter
						var dist := sqrt((gx - px) * (gx - px) + (gz - pz) * (gz - pz))
						if dist < d1:
							d2 = d1
							d1 = dist
						elif dist < d2:
							d2 = dist
				if mode == "f2":
					buf[i] = clampf(d2 * 0.7, 0.0, 1.0)
				elif mode == "edge":
					buf[i] = clampf((d2 - d1), 0.0, 1.0)
				else:
					buf[i] = clampf(d1, 0.0, 1.0)
			return {"scalar": buf}
		"Remap":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var in_lo := float(p.get("in_min", 0.0))
			var in_hi := float(p.get("in_max", 1.0))
			var out_lo := float(p.get("out_min", 0.0))
			var out_hi := float(p.get("out_max", 1.0))
			var do_clamp := bool(p.get("clamp", true))
			var span := in_hi - in_lo
			var inv := 1.0 / span if absf(span) > 1e-6 else 0.0
			var buf := PackedFloat32Array(); buf.resize(count)
			if src.size() == count:
				for i in count:
					var t := (src[i] - in_lo) * inv
					if do_clamp:
						t = clampf(t, 0.0, 1.0)
					buf[i] = lerpf(out_lo, out_hi, t)
			return {"scalar": buf}
		"Clamp":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var lo := float(p.get("lo", 0.0))
			var hi := float(p.get("hi", 1.0))
			var buf := PackedFloat32Array(); buf.resize(count)
			if src.size() == count:
				for i in count:
					buf[i] = clampf(src[i], lo, hi)
			return {"scalar": buf}
		"Math":
			var a := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var has_b := ins.has(1)
			var b := _as_scalar(cache[String(ins[1])], count, float(p.get("b_const", 1.0))) if has_b else PackedFloat32Array()
			var bc := float(p.get("b_const", 1.0))
			var op := String(p.get("op", "mul")).to_lower()
			var buf := PackedFloat32Array(); buf.resize(count)
			for i in count:
				var av := a[i] if a.size() == count else 0.0
				var bv := b[i] if has_b else bc
				match op:
					"add": buf[i] = av + bv
					"sub": buf[i] = av - bv
					"mul": buf[i] = av * bv
					"div": buf[i] = av / bv if absf(bv) > 1e-6 else 0.0
					"min": buf[i] = minf(av, bv)
					"max": buf[i] = maxf(av, bv)
					"pow": buf[i] = pow(maxf(0.0, av), bv)
					"invert": buf[i] = 1.0 - av
					"abs": buf[i] = absf(av)
					"smoothstep":
						var t := clampf(av, 0.0, 1.0)
						buf[i] = t * t * (3.0 - 2.0 * t)
					_: buf[i] = av
			return {"scalar": buf}
		"HeightMask":
			var src := _as_scalar(cache[String(ins[0])], count, 100.0) if ins.has(0) else PackedFloat32Array()
			var lo := float(p.get("low", 80.0))
			var hi := float(p.get("high", 160.0))
			var fall := maxf(0.001, float(p.get("falloff", 16.0)))
			var buf := PackedFloat32Array(); buf.resize(count)
			if src.size() == count:
				for i in count:
					var h := src[i]
					var up := clampf((h - (lo - fall)) / fall, 0.0, 1.0)
					var dn := clampf(((hi + fall) - h) / fall, 0.0, 1.0)
					buf[i] = minf(up, dn)
			return {"scalar": buf}
		"SlopeMask":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var lo := float(p.get("low_deg", 12.0))
			var hi := float(p.get("high_deg", 65.0))
			var fall := maxf(0.001, float(p.get("falloff_deg", 6.0)))
			var buf := PackedFloat32Array(); buf.resize(count)
			if src.size() == count:
				for i in count:
					var s := src[i]
					var up := clampf((s - (lo - fall)) / fall, 0.0, 1.0)
					var dn := clampf(((hi + fall) - s) / fall, 0.0, 1.0)
					buf[i] = minf(up, dn)
			return {"scalar": buf}
		"CurvatureMask":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var mode := String(p.get("mode", "ridge")).to_lower()
			var thr := float(p.get("threshold", 0.05))
			var gain := maxf(0.01, float(p.get("gain", 4.0)))
			var buf := PackedFloat32Array(); buf.resize(count)
			if src.size() == count:
				for i in count:
					var c := src[i]
					var v := c if mode == "ridge" else (-c if mode == "valley" else absf(c))
					buf[i] = clampf((v - thr) * gain, 0.0, 1.0)
			return {"scalar": buf}
		"ColorRamp":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var raw_stops: Array = p.get("stops", [])
			var stops: Array[Dictionary] = []
			for st_v in raw_stops:
				if st_v is Dictionary:
					var st: Dictionary = st_v
					var ca: Array = st.get("color", [0.5, 0.5, 0.5])
					var col := Color(float(ca[0]), float(ca[1]), float(ca[2]), 1.0) if ca.size() >= 3 else Color.GRAY
					stops.append({"pos": float(st.get("pos", 0.0)), "color": col})
			stops.sort_custom(func(a: Dictionary, b: Dictionary): return float(a["pos"]) < float(b["pos"]))
			var interp := String(p.get("interp", "linear")).to_lower()
			var buf := PackedColorArray(); buf.resize(count)
			if stops.is_empty():
				buf.fill(Color.GRAY)
				return {"color": buf}
			for i in count:
				var t := clampf(src[i] if src.size() == count else 0.0, 0.0, 1.0)
				buf[i] = _sample_ramp(stops, t, interp)
			return {"color": buf}
		"MixBlend":
			var base := _as_color(cache[String(ins[0])], count) if ins.has(0) else _solid_color(count, Color(0.5, 0.5, 0.5))
			var paint := _as_color(cache[String(ins[1])], count) if ins.has(1) else _solid_color(count, Color.WHITE)
			var mask := _as_scalar(cache[String(ins[2])], count, 1.0) if ins.has(2) else PackedFloat32Array()
			var opacity := clampf(float(p.get("opacity", 1.0)), 0.0, 1.0)
			var mode := String(p.get("mode", "normal")).to_lower()
			var buf := PackedColorArray(); buf.resize(count)
			for i in count:
				var a := base[i]
				var b := paint[i]
				var w := opacity * (clampf(mask[i], 0.0, 1.0) if not mask.is_empty() else 1.0)
				var blended := _blend_rgb(a, b, mode)
				buf[i] = Color(lerpf(a.r, blended.r, w), lerpf(a.g, blended.g, w), lerpf(a.b, blended.b, w), 1.0)
			return {"color": buf}
		"Blur":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var rad := clampi(int(p.get("radius", 2)), 0, MAX_FILTER_RADIUS)
			if src.size() != count or rad == 0:
				return {"scalar": src.duplicate() if src.size() == count else PackedFloat32Array()}
			var gaussian := String(p.get("mode", "gaussian")).to_lower() == "gaussian"
			return {"scalar": _filter_blur_separable(src, ew, eh, rad, gaussian)}
		"EdgeDetect":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var strength := float(p.get("strength", 1.0))
			return {"scalar": _filter_sobel(src, ew, eh, strength)}
		"Sharpen":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var amt := float(p.get("amount", 0.75))
			return {"scalar": _filter_sharpen(src, ew, eh, amt)}
		"Morphology":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var rad := clampi(int(p.get("radius", 1)), 0, 4)
			var dilate := String(p.get("op", "dilate")).to_lower() != "erode"
			return {"scalar": _filter_morphology(src, ew, eh, rad, dilate)}
		"Levels":
			var src := _as_scalar(cache[String(ins[0])], count, 0.0) if ins.has(0) else PackedFloat32Array()
			var ib := float(p.get("in_black", 0.0))
			var iw := float(p.get("in_white", 1.0))
			var gm := maxf(0.05, float(p.get("gamma", 1.0)))
			var ob := float(p.get("out_black", 0.0))
			var ow := float(p.get("out_white", 1.0))
			var inv := 1.0 / maxf(1e-6, iw - ib)
			var inv_g := 1.0 / gm
			var buf := PackedFloat32Array(); buf.resize(count)
			if src.size() == count:
				for i in count:
					var t := clampf((src[i] - ib) * inv, 0.0, 1.0)
					buf[i] = lerpf(ob, ow, pow(t, inv_g))
			return {"scalar": buf}
		_:
			return {}


static func _solid_color(count: int, col: Color) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(count)
	out.fill(col)
	return out


static func _hash2d(x: int, y: int, seed_val: int) -> float:
	var h := int((x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff)
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h & 0x00ffffff) / float(0x01000000)


static func _sample_ramp(stops: Array[Dictionary], t: float, interp: String) -> Color:
	if t <= float(stops[0]["pos"]):
		return stops[0]["color"]
	var last := stops.size() - 1
	if t >= float(stops[last]["pos"]):
		return stops[last]["color"]
	for i in last:
		var p0 := float(stops[i]["pos"])
		var p1 := float(stops[i + 1]["pos"])
		if t >= p0 and t <= p1:
			if interp == "constant":
				return stops[i]["color"]
			var frac := (t - p0) / maxf(1e-6, p1 - p0)
			if interp == "smooth":
				frac = frac * frac * (3.0 - 2.0 * frac)
			return (stops[i]["color"] as Color).lerp(stops[i + 1]["color"] as Color, frac)
	return stops[last]["color"]


static func _blend_rgb(a: Color, b: Color, mode: String) -> Color:
	match mode:
		"multiply":
			return Color(a.r * b.r, a.g * b.g, a.b * b.b, 1.0)
		"screen":
			return Color(1.0 - (1.0 - a.r) * (1.0 - b.r), 1.0 - (1.0 - a.g) * (1.0 - b.g), 1.0 - (1.0 - a.b) * (1.0 - b.b), 1.0)
		"overlay":
			var r := 2.0 * a.r * b.r if a.r < 0.5 else 1.0 - 2.0 * (1.0 - a.r) * (1.0 - b.r)
			var g := 2.0 * a.g * b.g if a.g < 0.5 else 1.0 - 2.0 * (1.0 - a.g) * (1.0 - b.g)
			var bl := 2.0 * a.b * b.b if a.b < 0.5 else 1.0 - 2.0 * (1.0 - a.b) * (1.0 - b.b)
			return Color(r, g, bl, 1.0)
		"add":
			return Color(clampf(a.r + b.r, 0.0, 1.0), clampf(a.g + b.g, 0.0, 1.0), clampf(a.b + b.b, 0.0, 1.0), 1.0)
		"sub":
			return Color(clampf(a.r - b.r, 0.0, 1.0), clampf(a.g - b.g, 0.0, 1.0), clampf(a.b - b.b, 0.0, 1.0), 1.0)
		"min":
			return Color(minf(a.r, b.r), minf(a.g, b.g), minf(a.b, b.b), 1.0)
		"max":
			return Color(maxf(a.r, b.r), maxf(a.g, b.g), maxf(a.b, b.b), 1.0)
		_:
			return b


static func _filter_blur_separable(src: PackedFloat32Array, w: int, h: int, rad: int, gaussian: bool) -> PackedFloat32Array:
	var weights := PackedFloat32Array()
	weights.resize(rad * 2 + 1)
	var sum := 0.0
	var sigma := maxf(0.5, float(rad) * 0.5)
	for k in range(-rad, rad + 1):
		var wt := exp(-0.5 * float(k * k) / (sigma * sigma)) if gaussian else 1.0
		weights[k + rad] = wt
		sum += wt
	for i in weights.size():
		weights[i] /= sum
	var tmp := PackedFloat32Array(); tmp.resize(w * h)
	for z in h:
		var row := z * w
		for x in w:
			var acc := 0.0
			for k in range(-rad, rad + 1):
				acc += src[row + clampi(x + k, 0, w - 1)] * weights[k + rad]
			tmp[row + x] = acc
	var out := PackedFloat32Array(); out.resize(w * h)
	for z in h:
		var row := z * w
		for x in w:
			var acc := 0.0
			for k in range(-rad, rad + 1):
				acc += tmp[clampi(z + k, 0, h - 1) * w + x] * weights[k + rad]
			out[row + x] = acc
	return out


static func _filter_sobel(src: PackedFloat32Array, w: int, h: int, strength: float) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(w * h)
	if src.size() != w * h:
		return out
	for z in h:
		var zm := maxi(0, z - 1) * w
		var zc := z * w
		var zp := mini(h - 1, z + 1) * w
		for x in w:
			var xm := maxi(0, x - 1)
			var xp := mini(w - 1, x + 1)
			var gx := (-src[zm + xm] + src[zm + xp] - 2.0 * src[zc + xm] + 2.0 * src[zc + xp] - src[zp + xm] + src[zp + xp]) * 0.25
			var gz := (-src[zm + xm] - 2.0 * src[zm + x] - src[zm + xp] + src[zp + xm] + 2.0 * src[zp + x] + src[zp + xp]) * 0.25
			out[zc + x] = clampf(sqrt(gx * gx + gz * gz) * strength, 0.0, 1.0)
	return out


static func _filter_sharpen(src: PackedFloat32Array, w: int, h: int, amount: float) -> PackedFloat32Array:
	var blurred := _filter_blur_separable(src, w, h, 1, true)
	var out := PackedFloat32Array(); out.resize(w * h)
	for i in w * h:
		out[i] = src[i] + (src[i] - blurred[i]) * amount
	return out


static func _filter_morphology(src: PackedFloat32Array, w: int, h: int, rad: int, dilate: bool) -> PackedFloat32Array:
	if rad <= 0 or src.size() != w * h:
		return src.duplicate()
	var tmp := PackedFloat32Array(); tmp.resize(w * h)
	for z in h:
		var row := z * w
		for x in w:
			var best := -INF if dilate else INF
			for k in range(-rad, rad + 1):
				var v := src[row + clampi(x + k, 0, w - 1)]
				best = maxf(best, v) if dilate else minf(best, v)
			tmp[row + x] = best
	var out := PackedFloat32Array(); out.resize(w * h)
	for z in h:
		var row := z * w
		for x in w:
			var best := -INF if dilate else INF
			for k in range(-rad, rad + 1):
				var v := tmp[clampi(z + k, 0, h - 1) * w + x]
				best = maxf(best, v) if dilate else minf(best, v)
			out[row + x] = best
	return out


static func _blit_color(img: Image, buf: PackedColorArray, ew: int, ox: int, oz: int, cw: int, ch: int) -> void:
	for z in ch:
		var row := (oz + z) * ew + ox
		for x in cw:
			var c: Color = buf[row + x]
			img.set_pixel(x, z, Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0), 1.0))


static func _blit_scalar(img: Image, buf: PackedFloat32Array, ew: int, ox: int, oz: int, cw: int, ch: int) -> void:
	var lo := INF
	var hi := -INF
	for z in ch:
		var row := (oz + z) * ew + ox
		for x in cw:
			var v := buf[row + x]
			lo = minf(lo, v)
			hi = maxf(hi, v)
	var span := hi - lo
	var normalize := (lo < 0.0 or hi > 1.0) and span > 1e-5
	for z in ch:
		var row := (oz + z) * ew + ox
		for x in cw:
			var v := clampf((buf[row + x] - lo) / span if normalize else buf[row + x], 0.0, 1.0)
			img.set_pixel(x, z, Color(v, v, v, 1.0))
