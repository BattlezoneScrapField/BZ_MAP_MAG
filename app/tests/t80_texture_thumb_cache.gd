extends SceneTree
## T-80 P1 behavioral oracle: the Textures panel must reuse cached tile thumbnails.
## An unchanged refresh may not allocate a new ImageTexture or re-upload pixels; only a
## changed slot invalidates its own entry, and document replacement invalidates all.
##
## Usage: godot --path app --headless --script res://tests/t80_texture_thumb_cache.gd

const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const TexturesPanel := preload("res://tools/textures_panel.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	# Watchdog: a broken oracle must fail loudly instead of leaving headless Godot alive.
	create_timer(180.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _make_doc(side: int, base_tile: String) -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(side, side)
	terrain.heights.resize(side * side)
	terrain.min_height = 0.0
	terrain.max_height = 10.0
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	if not base_tile.is_empty():
		doc.package.metadata["trn"] = {"texture": {"tiletexture0": base_tile, "tiletexture1": "base1.dds"}}
	return doc


func _counter(panel, name: String) -> int:
	var v: Variant = panel.get(name)
	return int(v) if v != null else 0


func _has_counters(panel) -> bool:
	return panel.get("thumb_builds") != null


func _thumb_ids(panel) -> Array[int]:
	var out: Array[int] = []
	for thumb: TextureRect in panel._slot_thumbs:
		out.append(thumb.texture.get_instance_id() if thumb.texture != null else 0)
	return out


func _make_images() -> Array[Image]:
	var out: Array[Image] = []
	for slot in 16:
		var img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.2 + slot * 0.04, 0.5, 0.3, 1.0))
		out.append(img)
	return out


func _refresh_many(panel, count: int) -> void:
	for _i in count:
		panel.refresh()


func run() -> void:
	var panel := TexturesPanel.new()
	root.add_child(panel)
	for _i in 2:
		await process_frame
	var baseline_builds := _counter(panel, "thumb_builds")

	# ---------------------------------------------------------------------
	# Unchanged refresh must reuse the exact same Texture2D instances.
	# ---------------------------------------------------------------------
	var doc1 := _make_doc(64, "base0.dds")
	panel.bind_document(doc1)
	check(panel._slot_thumbs.size() == 16 and panel._slot_thumbs[0].texture != null,
		"cache: bind_document renders all 16 slot thumbs")
	var ids_before := _thumb_ids(panel)
	var builds_before := _counter(panel, "thumb_builds")
	var t0 := Time.get_ticks_usec()
	_refresh_many(panel, 100)
	var us_100 := Time.get_ticks_usec() - t0
	var ids_after_100 := _thumb_ids(panel)
	check(ids_before == ids_after_100,
		"cache: 100 unchanged Refresh calls keep every slot's Texture2D instance")
	if _has_counters(panel):
		check(_counter(panel, "thumb_builds") == builds_before,
			"cache: 100 unchanged Refresh calls create zero new ImageTextures (+%d)" % (_counter(panel, "thumb_builds") - builds_before))
		check(_counter(panel, "thumb_cache_hits") >= builds_before + 1600 - 64,
			"cache: unchanged Refresh calls report cache hits (%d)" % _counter(panel, "thumb_cache_hits"))

	var ids_before_1000 := _thumb_ids(panel)
	var t1 := Time.get_ticks_usec()
	_refresh_many(panel, 1000)
	var us_1000 := Time.get_ticks_usec() - t1
	check(ids_before_1000 == _thumb_ids(panel),
		"cache: 1000 unchanged Refresh calls keep every slot's Texture2D instance")
	if _has_counters(panel):
		check(_counter(panel, "thumb_builds") == builds_before,
			"cache: 1000 unchanged Refresh calls create zero new ImageTextures")
		check((panel.get("_thumb_cache") as Dictionary).size() == 16,
			"cache: thumbnail cache stays bounded to 16 native slots")

	# ---------------------------------------------------------------------
	# One slot change invalidates exactly that slot.
	# ---------------------------------------------------------------------
	var ids_before_change := _thumb_ids(panel)
	check(doc1.set_tile_texture_slot(2, "t80_cache_a.dds"), "cache: slot 2 filename edit succeeds")
	panel.refresh()
	var ids_after_change := _thumb_ids(panel)
	var changed_slots := 0
	for slot in 16:
		if ids_before_change[slot] != ids_after_change[slot]:
			changed_slots += 1
	check(changed_slots == 1 and ids_after_change[2] != ids_before_change[2],
		"cache: changing one slot invalidates exactly one thumbnail (%d changed)" % changed_slots)
	if _has_counters(panel):
		check(_counter(panel, "thumb_builds") == builds_before + 1,
			"cache: one slot change creates exactly one new ImageTexture (+%d)" % (_counter(panel, "thumb_builds") - builds_before))
	_refresh_many(panel, 20)
	if _has_counters(panel):
		check(_counter(panel, "thumb_builds") == builds_before + 1,
			"cache: unchanged refreshes after the edit stay at one created texture")

	# FG/BG selection and paint lane changes are pure state: no texture work.
	var ids_before_state := _thumb_ids(panel)
	panel.sync_brush_state(3, 5, 2)
	panel._on_slot_pressed(4)
	panel._on_lane_pressed(3)
	panel._refresh_badges()
	check(_thumb_ids(panel) == ids_before_state,
		"cache: FG/BG/lane/slot-selection changes never recreate thumbnails")
	if _has_counters(panel):
		check(_counter(panel, "thumb_builds") == builds_before + 1,
			"cache: UI-state changes create zero new ImageTextures")

	# ---------------------------------------------------------------------
	# Decoded-image reload and document switch invalidate all 16 entries once.
	# ---------------------------------------------------------------------
	var imgs := _make_images()
	panel.set_decoded_textures(imgs)
	var builds_after_decode := _counter(panel, "thumb_builds")
	if _has_counters(panel):
		check(builds_after_decode == builds_before + 17,
			"cache: decoded-image reload rebuilds all 16 slots once (+%d)" % (builds_after_decode - builds_before - 1))
	var ids_after_decode := _thumb_ids(panel)
	_refresh_many(panel, 50)
	check(_thumb_ids(panel) == ids_after_decode,
		"cache: decoded-image thumbnails are reused by later refreshes")
	if _has_counters(panel):
		check(_counter(panel, "thumb_builds") == builds_after_decode,
			"cache: decoded-image refreshes create zero new ImageTextures")

	var doc2 := _make_doc(96, "other0.dds")
	var ids_doc1 := _thumb_ids(panel)
	panel.bind_document(doc2)
	if _has_counters(panel):
		check(_counter(panel, "thumb_builds") == builds_after_decode + 16,
			"cache: switching the document rebuilds all 16 slots exactly once")
	var ids_doc2 := _thumb_ids(panel)
	_refresh_many(panel, 50)
	check(_thumb_ids(panel) == ids_doc2,
		"cache: the new document's thumbnails are reused by later refreshes")
	check(ids_doc1 != ids_doc2, "cache: document switch really replaced the thumbnail set")
	if _has_counters(panel):
		check((panel.get("_thumb_cache") as Dictionary).size() == 16,
			"cache: cache stays bounded after a document switch")

	# ---------------------------------------------------------------------
	# Unbound panel still renders stable placeholders.
	# ---------------------------------------------------------------------
	panel.bind_document(null)
	var ids_null := _thumb_ids(panel)
	_refresh_many(panel, 30)
	check(_thumb_ids(panel) == ids_null, "cache: unbound placeholder thumbs are stable across refreshes")

	print("METRIC thumb_cache baseline_builds=%d per_refresh_100us=%d per_refresh_1000us=%d builds=%d hits=%d" % [
		baseline_builds, us_100 / 100, us_1000 / 1000,
		_counter(panel, "thumb_builds"), _counter(panel, "thumb_cache_hits")])
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
