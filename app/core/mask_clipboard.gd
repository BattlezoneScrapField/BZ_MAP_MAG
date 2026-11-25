extends RefCounted
## Schema-versioned payload for the Selected Mask clipboard.
##
## Copy is read-only and produces a payload detached from the live layer: every
## value is copied, so a later Paste can never alias another layer's mask state.
## Paste validates the payload against the TARGET document before any mutation,
## which is why the payload carries the domain and the terrain dimensions it was
## captured from.

const SCHEMA := 1
const MAX_SAMPLES := 2_000_000


static func capture(domain: String, mask: Dictionary, dimensions: Vector2i) -> Dictionary:
	var samples := {}
	var raw: Variant = mask.get("samples", {})
	if raw is Dictionary:
		for key: Variant in (raw as Dictionary):
			var index := 0
			if key is int or key is float:
				index = int(key)
			else:
				continue
			if index < 0:
				continue
			samples[index] = clampf(float((raw as Dictionary)[key]), 0.0, 1.0)
	return {
		"schema": SCHEMA,
		"domain": domain,
		"width": dimensions.x,
		"height": dimensions.y,
		"default": clampf(float(mask.get("default", 0.0)), 0.0, 1.0),
		"enabled": bool(mask.get("enabled", true)),
		"samples": samples,
	}


## Strict admission for Paste: schema, same domain, same terrain shape, bounded
## sparse payload, finite in-range strengths and no duplicate sample address.
static func validate(payload: Variant, domain: String, dimensions: Vector2i, sample_count: int) -> bool:
	if not payload is Dictionary:
		return false
	var data := payload as Dictionary
	var schema: Variant = data.get("schema", null)
	if not (schema is int or schema is float) or not is_finite(float(schema)) or float(schema) != floorf(float(schema)) or int(schema) != SCHEMA:
		return false
	var stored_domain: Variant = data.get("domain", null)
	if not stored_domain is String or String(stored_domain) != domain:
		return false
	if dimensions.x <= 0 or dimensions.y <= 0 or dimensions.x * dimensions.y != sample_count:
		return false
	var width: Variant = data.get("width", null)
	var height: Variant = data.get("height", null)
	for candidate: Variant in [width, height]:
		if not (candidate is int or candidate is float) or not is_finite(float(candidate)) or float(candidate) != floorf(float(candidate)):
			return false
	if int(width) != dimensions.x or int(height) != dimensions.y:
		return false
	var enabled: Variant = data.get("enabled", null)
	if not enabled is bool:
		return false
	var default_value: Variant = data.get("default", null)
	if not (default_value is int or default_value is float) or not is_finite(float(default_value)):
		return false
	var default_number := float(default_value)
	if default_number < 0.0 or default_number > 1.0:
		return false
	var raw_samples: Variant = data.get("samples", null)
	if not raw_samples is Dictionary:
		return false
	var samples := raw_samples as Dictionary
	if samples.size() > MAX_SAMPLES:
		return false
	var seen := {}
	for key: Variant in samples:
		if not (key is int or key is float):
			return false
		var number := float(key)
		if not is_finite(number) or number < 0.0 or number != floorf(number) or number >= float(sample_count):
			return false
		var index := int(number)
		if seen.has(index):
			return false
		seen[index] = true
		var value: Variant = samples[key]
		if not (value is int or value is float):
			return false
		var strength := float(value)
		if not is_finite(strength) or strength < 0.0 or strength > 1.0:
			return false
	return true


## Fresh mask record for the target layer. Never returns the payload's own
## dictionaries, so the clipboard and the layer stay independent.
static func to_mask(payload: Dictionary) -> Dictionary:
	return {
		"enabled": bool(payload["enabled"]),
		"default": clampf(float(payload["default"]), 0.0, 1.0),
		"samples": (payload["samples"] as Dictionary).duplicate(true),
	}
