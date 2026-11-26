extends RefCounted
## Non-destructive Slope/Shape authoring layers (SAIHANDOFF-2 W8.3 first slice).
##
## A shape layer stores the exact Slope Studio parameters and batch settings with a
## stable UID. Its contribution is a *delta* against the committed terrain
## composition, so Live recomputation never compounds a previously displayed preview
## and two layers combine deterministically as `baseline + Σ(delta × opacity)`.
## The layer is editor state until the user bakes or exports; native export stages the
## composed heights only.

const Shapes := preload("res://core/slope_shapes.gd")
const VrvShapes := preload("res://core/vrv_shapes.gd")

const MAX_LAYERS := 32
const MAX_UID := 2147483647
const MAX_NAME := 64
## Ordered composition math per layer. "add" accumulates deltas; "max"/"min" clamp the
## running result against the layer's shaped absolute values; "replace" overwrites.
const BLENDS := ["add", "max", "min", "replace"]
const VRV_OPS := ["smooth", "rough_plus", "rough_minus", "relief_plus", "relief_minus"]


static func layer(uid: int, name: String = "") -> Dictionary:
	return {
		"uid": uid,
		"name": name if not name.strip_edges().is_empty() else "Shape %d" % uid,
		"enabled": true,
		"opacity": 1.0,
		"blend": "add",
		"params": {},
		"batch": {},
	}


static func vrv_layer(uid: int, op: String, params: Dictionary, region: Rect2i = Rect2i(), name: String = "") -> Dictionary:
	var clean_op := op.strip_edges().to_lower()
	var title := name.strip_edges()
	if title.is_empty():
		title = "VRV %s %d" % [clean_op.replace("_", " ").capitalize(), uid]
	return {
		"uid": uid,
		"kind": "vrv_shape",
		"name": title.substr(0, MAX_NAME),
		"enabled": true,
		"opacity": 1.0,
		"blend": "add",
		"vrv_op": clean_op,
		"vrv_region": [region.position.x, region.position.y, region.size.x, region.size.y],
		"params": params.duplicate(true),
		"batch": {},
	}


static func is_vrv_layer(item: Dictionary) -> bool:
	return String(item.get("kind", "slope_shape")).strip_edges().to_lower() == "vrv_shape"


static func _rect_from(value: Variant) -> Rect2i:
	if value is Rect2i:
		return value
	if value is Array and (value as Array).size() >= 4:
		var arr: Array = value
		return Rect2i(int(round(float(arr[0]))), int(round(float(arr[1]))),
			int(round(float(arr[2]))), int(round(float(arr[3]))))
	return Rect2i()


static func valid_name(value: String) -> bool:
	var trimmed := value.strip_edges()
	if trimmed.is_empty() or trimmed.length() > MAX_NAME:
		return false
	for i in trimmed.length():
		var code := trimmed.unicode_at(i)
		if code < 32 or code > 126:
			return false
	return true


static func vector2_from(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and (value as Array).size() >= 2:
		var array: Array = value
		return Vector2(float(array[0]), float(array[1]))
	return Vector2(NAN, NAN)


static func normalize(item: Dictionary) -> Dictionary:
	if is_vrv_layer(item):
		var raw_p: Dictionary = (item.get("params", {}) as Dictionary).duplicate(true)
		var r := _rect_from(item.get("vrv_region", [0, 0, 0, 0]))
		var sym := String(raw_p.get("symmetry", "none")).strip_edges().to_lower()
		if not (sym in ["none", "x", "z", "xz"]):
			sym = "none"
		return {
			"uid": int(item.get("uid", 0)),
			"kind": "vrv_shape",
			"name": String(item.get("name", "")).strip_edges(),
			"enabled": bool(item.get("enabled", true)),
			"opacity": float(item.get("opacity", 1.0)),
			"blend": String(item.get("blend", "add")).strip_edges().to_lower(),
			"vrv_op": String(item.get("vrv_op", "")).strip_edges().to_lower(),
			"vrv_region": [r.position.x, r.position.y, r.size.x, r.size.y],
			"params": {
				"strength": clampi(int(round(float(raw_p.get("strength", 35)))), 0, 100),
				"grain_m": clampi(int(round(float(raw_p.get("grain_m", 16)))), 2, 64),
				"softness": clampi(int(round(float(raw_p.get("softness", 50)))), 0, 100),
				"contrast": clampi(int(round(float(raw_p.get("contrast", 35)))), 0, 100),
				"seed": int(round(float(raw_p.get("seed", 1)))),
				"symmetry": sym,
			},
			"batch": {},
		}
	var params: Dictionary = (item.get("params", {}) as Dictionary).duplicate(true)
	if params.has("start"):
		params["start"] = vector2_from(params["start"])
	if params.has("end"):
		params["end"] = vector2_from(params["end"])
	if params.has("terrace_levels"):
		params["terrace_levels"] = int(round(float(params["terrace_levels"])))
	var batch: Dictionary = (item.get("batch", {}) as Dictionary).duplicate(true)
	if batch.has("symmetry_origin"):
		batch["symmetry_origin"] = vector2_from(batch["symmetry_origin"])
	if batch.has("count"):
		batch["count"] = int(round(float(batch["count"])))
	var result := {
		"uid": int(item.get("uid", 0)),
		"name": String(item.get("name", "")).strip_edges(),
		"enabled": bool(item.get("enabled", true)),
		"opacity": float(item.get("opacity", 1.0)),
		"blend": String(item.get("blend", "add")).strip_edges().to_lower(),
		"params": params,
		"batch": batch,
	}
	return result


## JSON-safe record: Vector2 values become two-element arrays so a BZMAG round-trip
## restores the exact coordinates instead of a stringified vector.
static func serialize(item: Dictionary) -> Dictionary:
	var record := normalize(item)
	if is_vrv_layer(record):
		return record
	var params: Dictionary = record["params"]
	var start: Vector2 = params.get("start", Vector2.ZERO)
	var finish: Vector2 = params.get("end", Vector2.ZERO)
	params["start"] = [start.x, start.y]
	params["end"] = [finish.x, finish.y]
	record["params"] = params
	var batch: Dictionary = record["batch"]
	if batch.has("symmetry_origin"):
		var origin: Vector2 = batch["symmetry_origin"]
		batch["symmetry_origin"] = [origin.x, origin.y]
	record["batch"] = batch
	return record


static func validate_layer(item: Dictionary) -> String:
	var uid := int(item.get("uid", 0))
	if uid <= 0 or uid > MAX_UID:
		return "Invalid shape layer identity."
	if not valid_name(String(item.get("name", ""))):
		return "Shape layer names are printable ASCII, 1-%d characters." % MAX_NAME
	if not (item.get("enabled") is bool):
		return "Invalid shape layer enabled state."
	var opacity := float(item.get("opacity", 1.0))
	if not is_finite(opacity) or opacity < 0.0 or opacity > 1.0:
		return "Shape layer opacity must be between 0 and 1."
	var blend := String(item.get("blend", "add")).strip_edges().to_lower()
	if not (blend in BLENDS):
		return "Shape layer blend must be add, max, min or replace."
	if is_vrv_layer(item):
		var op := String(item.get("vrv_op", "")).strip_edges().to_lower()
		if not (op in VRV_OPS):
			return "Unsupported VRV shape layer operation."
		if not (item.get("params", null) is Dictionary):
			return "VRV shape layer parameters are invalid."
		var raw_reg: Variant = item.get("vrv_region", [0, 0, 0, 0])
		if not (raw_reg is Array and (raw_reg as Array).size() == 4):
			return "VRV shape layer region must be a 4-integer rectangle."
		var reg := _rect_from(raw_reg)
		if reg.size.x < 0 or reg.size.y < 0:
			return "VRV shape layer region size must be non-negative."
		return ""
	var params: Variant = item.get("params", null)
	if not params is Dictionary or (params as Dictionary).is_empty():
		return "Shape layer parameters are missing."
	var batch: Variant = item.get("batch", {})
	if not batch is Dictionary:
		return "Shape layer batch settings are invalid."
	var error := Shapes.validate(params as Dictionary, batch as Dictionary)
	if not error.is_empty():
		return error
	return ""


static func validate_stack(layers: Array) -> String:
	if layers.size() > MAX_LAYERS:
		return "Too many shape layers."
	var seen := {}
	for item in layers:
		if not item is Dictionary:
			return "Invalid shape layer record."
		var error := validate_layer(item as Dictionary)
		if not error.is_empty():
			return error
		var uid := int((item as Dictionary).get("uid", 0))
		if seen.has(uid):
			return "Duplicate shape layer identity."
		seen[uid] = true
	return ""


## Evaluates one layer against an explicit committed baseline and returns sparse
## deltas for the samples the shape actually touched. `baseline` must be the
## committed composition, never a preview buffer.
static func evaluate_layer(item: Dictionary, dimensions: Vector2i, origin: Vector2i,
		baseline: PackedFloat32Array, limit: float, granularity: float = 0.1) -> Dictionary:
	var opacity := clampf(float(item.get("opacity", 1.0)), 0.0, 1.0)
	if is_vrv_layer(item):
		var op := String(item.get("vrv_op", "")).strip_edges().to_lower()
		var p: Dictionary = item.get("params", {}) as Dictionary
		var region := _rect_from(item.get("vrv_region", [0, 0, 0, 0]))
		var strength := clampi(int(p.get("strength", 35)), 0, 100)
		var grain_m := clampi(int(p.get("grain_m", 16)), 2, 64)
		var values: Dictionary = {}
		match op:
			"smooth":
				values = VrvShapes.smooth(baseline, dimensions, region, strength, grain_m, granularity, limit)
			"rough_plus", "rough_minus":
				values = VrvShapes.rough(
					baseline, dimensions, origin, region,
					strength, grain_m,
					clampi(int(p.get("softness", 50)), 0, 100),
					clampi(int(p.get("contrast", 35)), 0, 100),
					int(p.get("seed", 1)),
					1 if op == "rough_plus" else -1,
					String(p.get("symmetry", "none")),
					granularity, limit
				)
			"relief_plus", "relief_minus":
				values = VrvShapes.relief(baseline, dimensions, region, strength, 1 if op == "relief_plus" else -1, granularity, limit)
			_:
				return {"values": {}, "error": "Unsupported VRV shape layer operation."}
		var vrv_deltas := {}
		for idx_v in values:
			var index := int(idx_v)
			if index < 0 or index >= baseline.size():
				continue
			vrv_deltas[index] = (float(values[idx_v]) - baseline[index]) * opacity
		return {"values": vrv_deltas, "error": ""}
	var params: Dictionary = (item.get("params", {}) as Dictionary).duplicate(true)
	params["max_abs_height"] = limit
	var built := Shapes.instances_checked(params, item.get("batch", {}))
	if not String(built.get("error", "")).is_empty():
		return {"values": {}, "error": String(built["error"])}
	var deltas := {}
	for instance: Dictionary in built["instances"]:
		var shaped: Dictionary = Shapes.evaluate(instance, dimensions, origin, baseline)
		if not String(shaped.get("error", "")).is_empty():
			return {"values": {}, "error": String(shaped["error"])}
		var values: Dictionary = shaped["values"]
		for index: int in values:
			if index < 0 or index >= baseline.size():
				continue
			var delta := (float(values[index]) - baseline[index]) * opacity
			deltas[index] = float(deltas.get(index, 0.0)) + delta
	return {"values": deltas, "error": ""}


## Composes every enabled layer in stable stack order on top of the committed
## baseline. Each layer is evaluated against that baseline, then combined into the
## running result with its blend: add accumulates the delta, max/min clamp the running
## result against the shaped absolute value, replace overwrites. The caller clamps the
## final values to the terrain limit.
static func compose(layers: Array, dimensions: Vector2i, origin: Vector2i,
		baseline: PackedFloat32Array, limit: float, granularity: float = 0.1) -> Dictionary:
	var values := {}
	for item_v in layers:
		if not item_v is Dictionary:
			return {"values": {}, "error": "Invalid shape layer record."}
		var item: Dictionary = item_v
		if not bool(item.get("enabled", true)):
			continue
		var contribution := evaluate_layer(item, dimensions, origin, baseline, limit, granularity)
		if not String(contribution.get("error", "")).is_empty():
			return {"values": {}, "error": String(contribution["error"])}
		var blend := String(item.get("blend", "add")).strip_edges().to_lower()
		for index: int in contribution["values"]:
			var base: float = baseline[index]
			var delta := float(contribution["values"][index])
			var candidate: float = base + delta
			var previous: float = float(values.get(index, base))
			match blend:
				"max":
					values[index] = maxf(previous, candidate)
				"min":
					values[index] = minf(previous, candidate)
				"replace":
					values[index] = candidate
				_:
					values[index] = previous + delta
	for index: int in values:
		var value := float(values[index])
		if not is_finite(value) or absf(value) > limit:
			return {"values": {}, "error": "The shape layer composition exceeds the terrain height range."}
	return {"values": values, "error": ""}
