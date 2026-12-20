extends SceneTree
## T-82: the Textures (0-15) panel must show real decoded TRN tile images, not
## colour swatches. Opening a document with a configured game folder now starts
## a background slot-image decode; this oracle waits for it and proves the panel
## holds 16 decoded images whose filenames match the map's TRN table.
##
## Usage: godot --path app --headless --script res://tests/t82_tile_thumbnails.gd -- <brave.bzn> <game_dir> <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const TerrainTextures := preload("res://render/terrain_textures.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(240.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("FAIL: pass <brave.bzn> <game_dir> <scratch_dir>")
		quit(1)
		return
	var brave := String(args[0])
	var game := String(args[1])
	var scratch := String(args[2])
	DirAccess.make_dir_recursive_absolute(scratch)
	check(FileAccess.file_exists(brave), "the Brave fixture exists")
	var cfg := scratch.path_join("t82-tile-thumbs.cfg")
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)
	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	for _i in 4:
		await process_frame
	editor.game_path.text = game
	check(editor.valid_game(game), "the configured game folder is valid")
	check(editor.open_map(brave), "the Brave fixture opens")
	# The decode runs on the editor's asset thread; wait for it to finish.
	var waited := 0
	while waited < 600:
		await process_frame
		waited += 1
		if not editor.object_thread.is_started():
			break
	await process_frame
	var panel = editor.textures_panel
	var images: Array = panel._slot_images
	check(images.size() == 16, "the panel holds 16 slot images (got %d)" % images.size())
	var decoded := 0
	var assigned := 0
	for slot in mini(16, images.size()):
		var fname: String = editor.document.effective_tile_texture(slot)
		if fname.is_empty():
			continue
		assigned += 1
		var img: Image = images[slot]
		if img != null and not img.is_empty() and (img.get_pixel(0, 0).a > 0.01 or img.get_pixel(img.get_width() / 2, img.get_height() / 2).a > 0.01):
			decoded += 1
	check(assigned > 0, "the map names at least one TRN tile texture (%d assigned)" % assigned)
	check(decoded == assigned, "every assigned slot decoded a real image (%d of %d)" % [decoded, assigned])
	# A decoded 128x128 terrain tile is not a flat colour.
	var flat := 0
	for slot in mini(16, images.size()):
		var img: Image = images[slot]
		if img == null or img.is_empty() or img.get_pixel(0, 0).a <= 0.01:
			continue
		var a := img.get_pixel(8, 8)
		var b := img.get_pixel(img.get_width() - 8, img.get_height() - 8)
		if a.is_equal_approx(b):
			flat += 1
	check(flat < decoded, "decoded tile images carry real variation (%d of %d flat corners)" % [flat, decoded])
	# The thumbnail path must serve the decoded image, not the placeholder patch.
	var served := 0
	for slot in 16:
		if panel._has_slot_image(slot):
			var tex: Texture2D = panel._cached_thumb_for_slot(slot, editor.document.effective_tile_texture(slot))
			if tex != null and tex.get_width() == 128:
				served += 1
	check(served == decoded, "the panel thumbnails use the decoded 128px images (%d of %d)" % [served, decoded])

	# Stage 5: reopening or editing one slot must reuse the cached decoded 128px
	# slot images instead of re-decoding/resizing every texture from disk.
	var tt := TerrainTextures.new()
	var thumb_settings: Dictionary = editor.document.effective_tile_textures_dict()
	var thumb_folder: String = editor.document.package.source_path.get_base_dir()
	var adapter := String(editor.asset_adapter())
	var modal_profile := String(editor.document.mod_profile)
	TerrainTextures.clear_slot_image_cache()
	var first_start := Time.get_ticks_msec()
	var first_imgs := tt.load_slot_images(game, thumb_folder, adapter, thumb_settings, [], modal_profile)
	var first_ms := Time.get_ticks_msec() - first_start
	var first_stats := TerrainTextures.slot_image_cache_stats()
	var second_start := Time.get_ticks_msec()
	var second_imgs := tt.load_slot_images(game, thumb_folder, adapter, thumb_settings, [], modal_profile)
	var second_ms := Time.get_ticks_msec() - second_start
	var second_stats := TerrainTextures.slot_image_cache_stats()
	check(first_imgs.size() == 16 and second_imgs.size() == 16,
		"thumbnail cache round-trips all 16 slot images")
	check(int(first_stats.get("misses", 0)) == 16 and int(second_stats.get("hits", 0)) >= 16,
		"second slot-image load reuses 16 cached decodes (hits=%d misses=%d)" % [int(second_stats.get("hits", 0)), int(second_stats.get("misses", 0))])
	check(second_ms <= first_ms and int(second_stats.get("size", 999)) <= TerrainTextures.IMAGE_CACHE_MAX,
		"cached thumbnail load is not slower and the cache stays bounded (first=%d ms second=%d ms size=%d)" % [first_ms, second_ms, int(second_stats.get("size", 0))])
	var pixels_match := true
	for slot in 16:
		if first_imgs[slot].get_size() != second_imgs[slot].get_size():
			pixels_match = false
			break
		if first_imgs[slot].get_pixel(8, 8) != second_imgs[slot].get_pixel(8, 8):
			pixels_match = false
			break
	check(pixels_match, "cached thumbnail images reproduce the decoded pixels")
	editor.free()
	await process_frame
	print("T-82 tile thumbnail truth complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
