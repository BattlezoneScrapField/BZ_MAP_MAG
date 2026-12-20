extends VBoxContainer
## Native BZ2 16-Slot Terrain Tile Textures Panel (T-80).
##
## Exposes all 16 native TRN terrain tile slots (0..15) with real decoded
## TerrainTextures thumbnails, Foreground (LMB) / Background (RMB) tile painting
## badges, 4-lane blend selector (0 Base / 1..3 Blend), and per-slot texture
## assignment/editing persisted in .bzmag and native .trn export.

const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Assets := preload("res://formats/native_assets.gd")

signal slot_picked(slot: int, background: bool)
signal lane_picked(lane: int)
signal load_textures_requested
signal slot_texture_changed(slot: int, filename: String)
signal status_message(text: String)

const SLOT_COLORS := [
	Color(0.55, 0.49, 0.36), Color(0.45, 0.43, 0.33), Color(0.62, 0.56, 0.42), Color(0.38, 0.40, 0.31),
	Color(0.50, 0.39, 0.28), Color(0.44, 0.34, 0.26), Color(0.58, 0.50, 0.38), Color(0.35, 0.36, 0.34),
	Color(0.48, 0.46, 0.40), Color(0.64, 0.54, 0.36), Color(0.40, 0.35, 0.29), Color(0.52, 0.44, 0.34),
	Color(0.36, 0.42, 0.38), Color(0.56, 0.46, 0.32), Color(0.46, 0.42, 0.36), Color(0.60, 0.52, 0.44),
]

var document: Document
var fg_slot := 0
var bg_slot := 0
var active_lane := 0
var selected_slot := 0
var _rebuilding := false
var _slot_images: Array[Image] = []
var _slot_buttons: Array[Button] = []
var _slot_thumbs: Array[TextureRect] = []
var _slot_titles: Array[Label] = []
var _slot_badges: Array[Label] = []
var _lane_buttons: Array[Button] = []
var _available_textures: Array[String] = []
## Bounded per-slot texture cache: one entry per native slot, keyed by document
## identity + decoded-image revision + effective filename + placeholder kind. An
## unchanged refresh must never allocate a new ImageTexture or re-upload pixels.
var _thumb_cache: Dictionary = {}
var _image_revision := 0
## Observable counters (used by the T-80 performance oracle).
var thumb_builds := 0
var thumb_cache_hits := 0

var header_bar := HBoxContainer.new()
var load_btn := Button.new()
var summary_label := Label.new()
var lane_row := HFlowContainer.new()
var grid := GridContainer.new()
var scroll := ScrollContainer.new()
var editor_box := VBoxContainer.new()
var slot_edit_label := Label.new()
var slot_name_edit := LineEdit.new()
var apply_slot_btn := Button.new()
var clear_slot_btn := Button.new()
var picker_filter := LineEdit.new()
var picker_list := ItemList.new()
var picker_toggle_btn := Button.new()
var picker_box := VBoxContainer.new()
var status_label := Label.new()


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)

	# Keep the docked tab narrow/max-height independent of font size: the panel
	# scrolls inside the left dock instead of stretching the whole editor.
	var panel_scroll := ScrollContainer.new()
	panel_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(panel_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	panel_scroll.add_child(body)

	header_bar.add_theme_constant_override("separation", 4)
	body.add_child(header_bar)
	summary_label.text = "Terrain Tiles (0–15)"
	summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header_bar.add_child(summary_label)
	load_btn.text = "Load 3D Tex"
	load_btn.tooltip_text = "Decode native .trn tile textures (slots 0–15) and enable 3D Textured terrain preview"
	load_btn.pressed.connect(func(): load_textures_requested.emit())
	header_bar.add_child(load_btn)

	lane_row.add_theme_constant_override("h_separation", 3)
	lane_row.add_theme_constant_override("v_separation", 2)
	body.add_child(lane_row)
	var lane_lbl := Label.new()
	lane_lbl.text = "Lane:"
	lane_row.add_child(lane_lbl)
	for lane_idx in 4:
		var lb := Button.new()
		lb.text = "0 Base" if lane_idx == 0 else "%d Blend" % lane_idx
		lb.toggle_mode = true
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.tooltip_text = "Paint tile texture slot into native TER layer lane %d" % lane_idx
		lb.pressed.connect(_on_lane_pressed.bind(lane_idx))
		lane_row.add_child(lb)
		_lane_buttons.append(lb)

	var hint := Label.new()
	hint.text = "LMB = Paint FG slot · RMB = Set BG slot"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)

	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.custom_minimum_size.y = 120
	body.add_child(scroll)

	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)

	for slot in 16:
		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(84, 78)
		card.toggle_mode = true
		card.gui_input.connect(_on_slot_gui_input.bind(slot))
		card.pressed.connect(_on_slot_pressed.bind(slot))

		var inner := VBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 4
		inner.offset_top = 4
		inner.offset_right = -4
		inner.offset_bottom = -4
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 2)
		card.add_child(inner)

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 4)
		inner.add_child(top_row)

		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(44, 44)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(thumb)

		var badge_col := VBoxContainer.new()
		badge_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badge_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(badge_col)

		var badge := Label.new()
		badge.text = "#%02d" % slot
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_col.add_child(badge)

		var title_lbl := Label.new()
		title_lbl.text = "(empty)"
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(title_lbl)

		grid.add_child(card)
		_slot_buttons.append(card)
		_slot_thumbs.append(thumb)
		_slot_titles.append(title_lbl)
		_slot_badges.append(badge)

	editor_box.add_theme_constant_override("separation", 3)
	body.add_child(editor_box)
	slot_edit_label.text = "Slot #00 TRN Texture (TileTexture0)"
	slot_edit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	editor_box.add_child(slot_edit_label)

	var edit_row := HBoxContainer.new()
	edit_row.add_theme_constant_override("separation", 3)
	editor_box.add_child(edit_row)
	slot_name_edit.placeholder_text = "e.g. dune01.dds"
	slot_name_edit.tooltip_text = "Texture filename assigned to the selected native TRN slot."
	slot_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_name_edit.text_submitted.connect(func(_t: String): apply_slot_edit())
	edit_row.add_child(slot_name_edit)
	apply_slot_btn.text = "Set"
	apply_slot_btn.tooltip_text = "Assign texture filename to this native .trn slot (Undoable, persists in .bzmag & .trn export)"
	apply_slot_btn.pressed.connect(apply_slot_edit)
	edit_row.add_child(apply_slot_btn)
	clear_slot_btn.text = "Clear"
	clear_slot_btn.tooltip_text = "Clear texture assignment for this slot"
	clear_slot_btn.pressed.connect(clear_slot_edit)
	edit_row.add_child(clear_slot_btn)

	picker_toggle_btn.text = "Browse Textures…"
	picker_toggle_btn.tooltip_text = "Browse indexed .dds and .tga game or mod textures and assign one to the selected slot"
	picker_toggle_btn.toggle_mode = true
	picker_toggle_btn.toggled.connect(func(on: bool):
		picker_box.visible = on
		if on:
			_rebuild_picker_list())
	editor_box.add_child(picker_toggle_btn)

	picker_box.visible = false
	picker_box.add_theme_constant_override("separation", 3)
	editor_box.add_child(picker_box)
	picker_filter.placeholder_text = "Filter indexed .dds / .tga textures…"
	picker_filter.text_changed.connect(func(_t: String): _rebuild_picker_list())
	picker_box.add_child(picker_filter)
	picker_list.custom_minimum_size.y = 96
	picker_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker_list.item_activated.connect(_on_picker_item_activated)
	picker_box.add_child(picker_list)

	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status_label)
	resized.connect(_update_grid_columns)
	_sync_lane_buttons()
	refresh()


func _update_grid_columns() -> void:
	var w := size.x
	var cols := 4 if w >= 420.0 else (3 if w >= 310.0 else 2)
	if grid.columns != cols:
		grid.columns = cols


func bind_document(doc: Document, decoded_images: Array[Image] = []) -> void:
	document = doc
	_slot_images = decoded_images.duplicate()
	_image_revision += 1
	refresh()


func set_decoded_textures(decoded_images: Array[Image]) -> void:
	_slot_images = decoded_images.duplicate()
	_image_revision += 1
	refresh()


func set_available_textures(names: Array[String]) -> void:
	_available_textures = names.duplicate()
	_available_textures.sort()
	if picker_box.visible:
		_rebuild_picker_list()


func sync_brush_state(fg: int, bg: int, lane: int) -> void:
	fg_slot = clampi(fg, 0, 15)
	bg_slot = clampi(bg, 0, 15)
	active_lane = clampi(lane, 0, 3)
	_sync_lane_buttons()
	_refresh_badges()


func _set_tip_state(button: BaseButton, enabled: bool, reason: String) -> void:
	if not button.has_meta("base_tooltip"):
		button.set_meta("base_tooltip", button.tooltip_text)
	button.disabled = not enabled
	button.tooltip_text = String(button.get_meta("base_tooltip")) if enabled else reason


func refresh() -> void:
	_rebuilding = true
	var has_doc := document != null and document.package != null
	var open_reason := "Open a map first (Open or New Map) to edit terrain textures."
	_set_tip_state(load_btn, has_doc, open_reason)
	_set_tip_state(apply_slot_btn, has_doc, open_reason)
	_set_tip_state(clear_slot_btn, has_doc, open_reason)
	_set_tip_state(picker_toggle_btn, has_doc, open_reason)
	for lane_btn in _lane_buttons:
		_set_tip_state(lane_btn, has_doc, open_reason)
	if not slot_name_edit.has_meta("base_tooltip"):
		slot_name_edit.set_meta("base_tooltip", slot_name_edit.tooltip_text)
	slot_name_edit.editable = has_doc
	slot_name_edit.tooltip_text = String(slot_name_edit.get_meta("base_tooltip")) if has_doc else open_reason
	var assigned_count := 0
	for slot in 16:
		var fname := document.effective_tile_texture(slot) if has_doc else ""
		if not fname.is_empty():
			assigned_count += 1
		_slot_titles[slot].text = fname if not fname.is_empty() else "(empty)"
		_slot_buttons[slot].disabled = not has_doc
		var has_image := _has_slot_image(slot)
		var tip := "Slot %d (%s)\nLMB: Paint Foreground Tile\nRMB: Set Background Tile" % [
			slot, fname if not fname.is_empty() else "unassigned"]
		if not has_doc:
			tip = open_reason
		elif not fname.is_empty() and not has_image:
			tip += "\nNo preview image yet: set the Game folder or click Load 3D Tex."
		_slot_buttons[slot].tooltip_text = tip
		_slot_thumbs[slot].texture = _cached_thumb_for_slot(slot, fname)
	summary_label.text = "Tiles 0–15 · %d/16 assigned" % assigned_count if has_doc else "Terrain Tiles (0–15)"
	_sync_selected_editor()
	_refresh_badges()
	_sync_lane_buttons()
	_rebuilding = false


func _has_slot_image(slot: int) -> bool:
	if slot < 0 or slot >= _slot_images.size() or _slot_images[slot] == null:
		return false
	var img: Image = _slot_images[slot]
	if img.is_empty():
		return false
	return img.get_pixel(0, 0).a > 0.01 or img.get_pixel(img.get_width() / 2, img.get_height() / 2).a > 0.01


func _thumb_cache_key(slot: int, fname: String) -> String:
	var has_image := _has_slot_image(slot)
	var doc_id := document.get_instance_id() if document != null else 0
	return "%d|%d|%d|%s|%s" % [doc_id, _image_revision, slot, fname, "img" if has_image else "swatch"]


func _cached_thumb_for_slot(slot: int, fname: String) -> Texture2D:
	var key := _thumb_cache_key(slot, fname)
	var cached: Dictionary = _thumb_cache.get(slot, {})
	if not cached.is_empty() and String(cached.get("key", "")) == key and cached.get("texture") is Texture2D:
		thumb_cache_hits += 1
		return cached["texture"] as Texture2D
	var texture := _thumb_for_slot(slot, fname)
	_thumb_cache[slot] = {"key": key, "texture": texture}
	thumb_builds += 1
	return texture


func _thumb_for_slot(slot: int, fname: String) -> Texture2D:
	if _has_slot_image(slot):
		var img: Image = _slot_images[slot]
		return ImageTexture.create_from_image(img)
	return ImageTexture.create_from_image(_missing_texture_patch(fname))


## A placeholder must never read as a real texture: a flat tile colour looked
## exactly like decoded content. The patch is neutral, hatched and labelled.
func _missing_texture_patch(fname: String) -> Image:
	var size := 48
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	if fname.is_empty():
		img.fill(Color(0.12, 0.11, 0.09, 1.0))
		return img
	img.fill(Color(0.20, 0.18, 0.15, 1.0))
	var ink := Color(0.72, 0.55, 0.30, 1.0)
	for i in size:
		img.set_pixel(i, i, ink)
		if i + 1 < size:
			img.set_pixel(i + 1, i, ink)
	var border := Color(0.55, 0.42, 0.24, 1.0)
	for i in size:
		img.set_pixel(i, 0, border)
		img.set_pixel(i, size - 1, border)
		img.set_pixel(0, i, border)
		img.set_pixel(size - 1, i, border)
	return img


func _refresh_badges() -> void:
	for slot in 16:
		var tags: Array[String] = ["#%02d" % slot]
		if slot == fg_slot:
			tags.append("FG")
		if slot == bg_slot:
			tags.append("BG")
		_slot_badges[slot].text = " ".join(tags)
		_slot_buttons[slot].set_pressed_no_signal(slot == selected_slot)


func _sync_lane_buttons() -> void:
	for i in _lane_buttons.size():
		_lane_buttons[i].set_pressed_no_signal(i == active_lane)


func _sync_selected_editor() -> void:
	slot_edit_label.text = "Slot #%02d TRN Texture (TileTexture%d)" % [selected_slot, selected_slot]
	if document != null and document.package != null:
		slot_name_edit.text = document.effective_tile_texture(selected_slot)
	else:
		slot_name_edit.text = ""


func _on_slot_pressed(slot: int) -> void:
	if _rebuilding:
		return
	selected_slot = clampi(slot, 0, 15)
	fg_slot = selected_slot
	_sync_selected_editor()
	_refresh_badges()
	slot_picked.emit(selected_slot, false)


func _on_slot_gui_input(event: InputEvent, slot: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		selected_slot = clampi(slot, 0, 15)
		bg_slot = selected_slot
		_sync_selected_editor()
		_refresh_badges()
		slot_picked.emit(selected_slot, true)
		accept_event()


func _on_lane_pressed(lane_idx: int) -> void:
	active_lane = clampi(lane_idx, 0, 3)
	_sync_lane_buttons()
	lane_picked.emit(active_lane)


func apply_slot_edit() -> void:
	if document == null or document.package == null:
		return
	var fname := slot_name_edit.text.strip_edges().trim_prefix('"').trim_suffix('"')
	if not document.set_tile_texture_slot(selected_slot, fname):
		status_label.text = "[ERR] " + document.error
		status_message.emit(status_label.text)
		return
	refresh()
	status_label.text = "[OK] Slot #%02d set to '%s'." % [selected_slot, fname if not fname.is_empty() else "(empty)"]
	status_message.emit(status_label.text)
	slot_texture_changed.emit(selected_slot, fname)


func clear_slot_edit() -> void:
	slot_name_edit.text = ""
	apply_slot_edit()


func _rebuild_picker_list() -> void:
	picker_list.clear()
	var q := picker_filter.text.strip_edges().to_lower()
	var shown := 0
	for fname: String in _available_textures:
		if not q.is_empty() and not fname.to_lower().contains(q):
			continue
		picker_list.add_item(fname)
		shown += 1
		if shown >= 250:
			break
	if shown == 0:
		picker_list.add_item("(no indexed .dds/.tga textures — set Game folder or click Load 3D Tex)")
		picker_list.set_item_disabled(0, true)


func _on_picker_item_activated(idx: int) -> void:
	if idx < 0 or idx >= picker_list.item_count or picker_list.is_item_disabled(idx):
		return
	slot_name_edit.text = picker_list.get_item_text(idx)
	apply_slot_edit()
