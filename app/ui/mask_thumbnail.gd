extends RefCounted
## Bounded mask thumbnail for the Layers dock.
##
## The preview raster is a fixed square regardless of terrain size (64x64 by
## default, never above 128x128). Sparse samples are aggregated into output
## bins by contrast-preserving extrema: the override farthest from the mask's
## default represents its bin, so a single painted sample stays visible. A
## disabled mask reads full strength because it does not restrict the layer at
## all. Working memory is bounded by output pixels, never by terrain size.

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
	var baseline := default_value if enabled else 1.0
	var base_gray := clampi(int(roundf(baseline * 255.0)), 0, 255)
	for y in edge:
		for x in edge:
			image.set_pixel(x, y, Color8(base_gray, base_gray, base_gray))
	var total := dimensions.x * dimensions.y
	if not enabled or samples.is_empty() or total <= 0:
		return ImageTexture.create_from_image(image)
	var bins := edge * edge
	var extremes := PackedFloat32Array()
	extremes.resize(bins)
	extremes.fill(baseline)
	var deviances := PackedFloat32Array()
	deviances.resize(bins)
	var sample_width := float(dimensions.x) / float(edge)
	var sample_height := float(dimensions.y) / float(edge)
	for key: Variant in samples:
		var index := int(key)
		if index < 0 or index >= total:
			continue
		var strength := clampf(float(samples[key]), 0.0, 1.0)
		var deviation := absf(strength - baseline)
		if deviation <= deviances[bin_index(index, dimensions, edge, sample_width, sample_height)]:
			continue
		var bin := bin_index(index, dimensions, edge, sample_width, sample_height)
		deviances[bin] = deviation
		extremes[bin] = strength
	for bin in bins:
		if deviances[bin] <= 0.0:
			continue
		var gray := clampi(int(roundf(extremes[bin] * 255.0)), 0, 255)
		image.set_pixel(bin % edge, bin / edge, Color8(gray, gray, gray))
	return ImageTexture.create_from_image(image)


static func bin_index(index: int, dimensions: Vector2i, edge: int, sample_width: float, sample_height: float) -> int:
	var row: int = index / dimensions.x
	var column: int = index % dimensions.x
	var bin_x := clampi(floori(float(column) / sample_width), 0, edge - 1)
	var bin_y := clampi(floori(float(row) / sample_height), 0, edge - 1)
	return bin_y * edge + bin_x
