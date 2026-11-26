extends SceneTree
## Focused 3D+2D responsiveness & alpha suite (SAIHANDOFF-45, R12 and R08).
##
## R12: the 2D view resolved every marker through MapDocument.object_entry(), which
## rebuilt the full view -> base index table on each call. One marker pass was
## therefore O(N^2) with dictionary allocations, and pointer motion triggered it.
## This suite pins the complexity, the marker cache and the invalidation rules.
##
## R08: object materials ignored texture alpha, so cutout foliage rendered against an
## opaque black matte. This suite pins the cutout / blended / opaque classification.

const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const TopView := preload("res://render/top_view.gd")
const NativeModels := preload("res://render/native_models.gd")

const LOOKUPS := 2000

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _make_doc(objects: int) -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(512, 512)
	terrain.origin = Vector2i(-256, -256)
	terrain.heights.resize(512 * 512)
	terrain.heights.fill(100.0)
	terrain.min_height = 0.0
	terrain.max_height = 200.0
	doc.package.terrain = terrain
	for i in objects:
		doc.package.objects.append({
			"transform": Transform3D(Basis(), Vector3(float(i % 60) * 4.0, 100.0, float(i / 60) * 4.0)),
			"odf": "obstacl%02d" % (i % 7),
			"label": "",
		})
	return doc


func _time_position_lookups(doc: Document, iterations: int) -> float:
	var start := Time.get_ticks_usec()
	for i in iterations:
		var view := i % doc.object_count()
		var position := doc.object_position(view)
		if not position.is_finite():
			failures += 1
	return (Time.get_ticks_usec() - start) / 1000.0


func _time_marker_pass(doc: Document) -> float:
	var top := TopView.new()
	top.document = doc
	var start := Time.get_ticks_usec()
	top._resolve_markers()
	var elapsed := (Time.get_ticks_usec() - start) / 1000.0
	top.free()
	return elapsed


func _alpha_image(kind: int) -> Image:
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			match kind:
				0:
					image.set_pixel(x, y, Color(0.4, 0.5, 0.6, 1.0))
				1:
					image.set_pixel(x, y, Color.WHITE if x < 32 else Color(0.0, 0.0, 0.0, 0.0))
				_:
					image.set_pixel(x, y, Color(1.0, 1.0, 1.0, float(x) / 63.0))
	return image


func run() -> void:
	# --- R12: index lookup cost must not depend on the object count ---------------
	var small := _make_doc(100)
	var large := _make_doc(2000)
	var small_ms := _time_position_lookups(small, LOOKUPS)
	var large_ms := _time_position_lookups(large, LOOKUPS)
	var ratio := large_ms / maxf(0.001, small_ms)
	print("2D PERF position lookups | 100 obj=%.2f ms | 2000 obj=%.2f ms | ratio=%.1fx" % [small_ms, large_ms, ratio])
	check(ratio < 8.0, "object lookup cost is not proportional to the object count (ratio %.1fx)" % ratio)

	# --- R12: one marker pass scales linearly ------------------------------------
	var small_pass := _time_marker_pass(small)
	var large_pass := _time_marker_pass(large)
	var pass_ratio := large_pass / maxf(0.001, small_pass)
	print("2D PERF marker pass | 100 obj=%.2f ms | 2000 obj=%.2f ms | ratio=%.1fx" % [small_pass, large_pass, pass_ratio])
	check(pass_ratio < 40.0, "marker pass scales linearly, not quadratically (ratio %.1fx)" % pass_ratio)
	check(large_pass < 250.0, "2000-object marker pass stays inside one frame budget (%.1f ms)" % large_pass)

	# --- R12: pointer motion must not resolve markers again -----------------------
	var top := TopView.new()
	top.document = large
	top._resolve_markers()
	var cached := Time.get_ticks_usec()
	top._resolve_markers()
	var cached_ms := (Time.get_ticks_usec() - cached) / 1000.0
	check(top._markers_valid and cached_ms < 1.0, "marker cache is reused between draws (%.3f ms)" % cached_ms)
	for i in 500:
		top.cursor = Vector2(float(i % 32), float(i % 24))
	check(top._markers_valid, "cursor motion never invalidates the marker cache")
	check(top._marker_world.size() == 2000, "marker cache covers every object (got %d)" % top._marker_world.size())
	top.free()

	# --- R12: cache invalidation keeps view indices correct ----------------------
	var edited := _make_doc(6)
	check(edited.object_entry(0)["base"] == 0, "view 0 maps to base 0 before any removal")
	edited.remove_base_object(0, false)
	check(edited.object_count() == 5, "removal drops the object count (got %d)" % edited.object_count())
	check(edited.object_entry(0)["base"] == 1, "view 0 maps to base 1 after removing base 0")
	check(edited.object_position(0).is_equal_approx(Vector3(4.0, 100.0, 0.0)),
		"removed base never survives in the cached view table (got %s)" % str(edited.object_position(0)))
	edited.object_additions.append({"id": 1, "template": 2, "transform": Transform3D()})
	var added := edited.object_count() - 1
	check(edited.object_entry(added).has("added"), "inserted objects append after the surviving bases (view %d)" % added)
	check(edited.object_pool_reference(added) == 2, "insertion pool reference still resolves through the view table")
	check(edited.object_entry(edited.object_count()).is_empty(), "a view past the end resolves to nothing")

	# --- R08: alpha classification ----------------------------------------------
	check(NativeModels.alpha_mode(_alpha_image(0)) == NativeModels.ALPHA_IGNORE, "opaque texture keeps the opaque path")
	check(NativeModels.alpha_mode(_alpha_image(1)) == NativeModels.ALPHA_CUTOUT, "1-bit alpha sheet is treated as a cutout")
	check(NativeModels.alpha_mode(_alpha_image(2)) == NativeModels.ALPHA_BLENDED, "gradient alpha is treated as blended")
	var cutout := StandardMaterial3D.new()
	NativeModels.apply_alpha_mode(cutout, _alpha_image(1))
	check(cutout.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and cutout.alpha_scissor_threshold > 0.0,
		"cutout material discards transparent texels instead of painting a black matte")
	var blended := StandardMaterial3D.new()
	NativeModels.apply_alpha_mode(blended, _alpha_image(2))
	check(blended.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "blended material keeps real alpha")
	var opaque := StandardMaterial3D.new()
	NativeModels.apply_alpha_mode(opaque, _alpha_image(0))
	check(opaque.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "opaque material is never made transparent")

	print("Focused 3D+2D responsiveness & alpha suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
