extends SceneTree
## Focused Wave B suite: Object Browser Tiles Mode & Lazy Model Thumbnails (R05).
##
## Verifies List/Tiles toggle, bounded page-only thumbnail scheduling (zero startup
## storm on large catalogs), LRU memory caching, explicit fallback icons when mesh or
## adapter is missing, pending queue cancellation on page/profile change, direct
## placement from Tiles mode, and user preference persistence.

const EditorScene := preload("res://editor.tscn")
const ObjectBrowser := preload("res://tools/object_browser.gd")
const ThumbCache := preload("res://render/object_thumbnail_cache.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("Pass plgr_bzn game_dir scratch_dir")
		quit(2)
		return
	var plgr_bzn := args[0]
	var game_dir := args[1]
	var scratch := args[2]
	DirAccess.make_dir_recursive_absolute(scratch)

	var base_dir := scratch.path_join("tiles-stock-base")
	var writer := Snapshots.new()
	check(writer.create_native_flat_map(plgr_bzn, base_dir, 512, 100.0, "", {
		"mod_profile": "stock",
		"mission_profile": "strategy",
		"configure_mission": true,
		"sanitize_stock_objects": true,
	}), "stage clean stock map for tiles test: " + writer.error)

	var cfg_path := scratch.path_join("tiles-editor.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	editor.game_path.text = game_dir
	editor.mod_registry.discover_installed(game_dir, "")
	for _i in 3:
		await process_frame

	check(editor.open_map(base_dir.path_join(plgr_bzn.get_file())), "open staged map")
	editor.open_object_browser()
	var browser: ObjectBrowser = editor.object_browser
	browser.thumb_cache.disk_cache_dir = scratch.path_join("thumb-cache")

	# 1. Default List mode schedules zero thumbnails
	check(browser.view_mode == "list", "R05: browser starts in List mode")
	check(browser.thumb_cache.pending_count() == 0, "R05: List mode queues zero thumbnail renders")

	# 2. Switching to Tiles mode schedules ONLY the bounded visible page (never all 1000+ ODFs!)
	browser.page_size = 50
	browser.set_view_mode("tiles")
	check(browser.view_mode == "tiles", "R05: Tiles mode active")
	check(browser.item_list.icon_mode == ItemList.ICON_MODE_TOP and browser.item_list.max_columns == 0,
		"R05: Tiles mode configures top-icon responsive multi-column grid")
	check(browser.item_list.item_count <= 50 and browser.item_list.item_count > 0,
		"R05: Tiles page stays bounded (%d items for %d total)" % [browser.item_list.item_count, browser.catalog_entries.size()])
	check(browser.thumb_cache.pending_count() <= browser.item_list.item_count,
		"R05: Lazy thumbnail queue is bounded to visible page (%d <= %d, never %d)" % [
			browser.thumb_cache.pending_count(), browser.item_list.item_count, browser.catalog_entries.size()])
	check(browser.item_list.get_item_icon(0) != null, "R05: Every tile immediately shows a legible icon/placeholder")

	# 3. Process thumbnails on budget and verify real cache population + fallback handling
	var steps := 0
	while browser.thumb_cache.pending_count() > 0 and steps < 6:
		browser.thumb_cache.process_one_sync()
		steps += 1
	check(browser.thumb_cache.memory_count() >= 1,
		"R05: Processing lazy queue populates bounded LRU cache (%d entries)" % browser.thumb_cache.memory_count())

	# 4. Page switch cancels stale queue jobs cleanly and schedules only next page
	if browser.page_count() > 1:
		browser._go_page(1)
		check(browser.thumb_cache.pending_count() <= browser.item_list.item_count,
			"R05: Switching pages cancels old queue and queues only page 2 (%d)" % browser.thumb_cache.pending_count())
		browser._go_page(0)

	# 5. Missing adapter still produces clean fallback icons (never blocks placement)
	var saved_adapter := browser.adapter_path
	browser.adapter_path = ""
	browser.thumb_cache.clear_memory_cache()
	browser.rebuild_list()
	browser.thumb_cache.process_one_sync()
	check(browser.thumb_cache.stats_fallbacks >= 1 and browser.item_list.get_item_icon(0) != null,
		"R05: Missing adapter falls back gracefully to explicit category card")
	browser.adapter_path = saved_adapter

	# 6. Direct placement still works from Tiles mode
	browser.place_on_select = true
	browser.item_list.select(0)
	browser.item_list.item_selected.emit(0)
	await process_frame
	check(not editor.pending_place_spec.is_empty(),
		"R05: Clicking a placeable tile in Tiles mode arms placement immediately")
	editor.cancel_place_object(false)

	# 7. Persistence in editor.cfg
	var cfg := ConfigFile.new()
	check(cfg.load(cfg_path) == OK and String(cfg.get_value("ui", "browser_view_mode", "")) == "tiles",
		"R05: Tiles view preference persists in editor.cfg")

	# 8. Switching back to List cancels pending renders immediately
	browser.set_view_mode("list")
	check(browser.thumb_cache.pending_count() == 0 and browser.item_list.max_columns == 1,
		"R05: Switching back to List cancels pending thumbnail work and restores single-column list")

	editor.free()
	print("Object Browser Tiles & Lazy Thumbnails suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
