extends RefCounted
## Bounded mask thumbnail for the Layers dock.
##
## The preview raster is a fixed square regardless of terrain size (64x64 by
## default, never above 128x128), so eight masks cost kilobytes, not one entry
## per terrain sample. Effective strength is the mask default plus its sparse
## overrides; a disabled mask reads full strength because it does not restrict
## the layer at all.

const DEFAULT_SIZE := 64
const MIN_SIZE := 8
const MAX_SIZE := 128


static func build(mask: Variant, dimensions: Vector2i, size: int = DEFAULT_SIZE) -> ImageTexture:
	if not mask is Dictionary:
		return null
	if dimensions.x <= 0 or dimensions.y <= 0:
		return null
	var data := mask as Dictionary
	var edge := clampi(size, MIN_SIZE, MAX_SIZE)
	var raw_samples: Variant = data.get("samples", {})
	var samples: Dictionary = raw_samples if raw_samples is Dictionary else {}
	var enabled := bool(data.get("enabled", true))
	var default_value := clampf(float(data.get("default", 0.0)), 0.0, 1.0)
	var image := Image.create_empty(edge, edge, false, Image.FORMAT_RGB8)
	for y in edge:
		var row := (y * dimensions.y) / edge
		for x in edge:
			var column := (x * dimensions.x) / edge
			var strength := 1.0
			if enabled:
				strength = default_value
				var index := row * dimensions.x + column
				if samples.has(index):
					strength = clampf(float(samples[index]), 0.0, 1.0)
			var gray := clampi(int(roundf(strength * 255.0)), 0, 255)
			image.set_pixel(x, y, Color8(gray, gray, gray))
	return ImageTexture.create_from_image(image)
