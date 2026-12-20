extends Control

const ConfigValues := preload("res://core/config_values.gd")
const AssetIndex := preload("res://core/asset_index.gd")
const Document := preload("res://core/map_document.gd")
const DocumentCheckpoint := preload("res://core/document_checkpoint.gd")
const ProjectPaths := preload("res://core/project_paths.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Layouts := preload("res://formats/bzn_layouts.gd")
const Wintage := preload("res://themes/wintage.gd")
const ChoiceGroup := preload("res://themes/choice_group.gd")
const SliderField := preload("res://themes/slider_field.gd")
const TopView := preload("res://render/top_view.gd")
const TerrainView := preload("res://render/terrain_view.gd")
const NodeStudio := preload("res://nodes/node_studio.gd")
const ShaderGraphStudio := preload("res://nodes/shader_graph_studio.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")
const PathInspector := preload("res://core/path_inspector.gd")
const BrushPanel := preload("res://tools/brush_panel.gd")
const NativeAssets := preload("res://formats/native_assets.gd")
const TerrainTextures := preload("res://render/terrain_textures.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const TerrainCommands := preload("res://tools/terrain_commands.gd")
const SlopeStudio := preload("res://tools/slope_studio.gd")
const MissionStudio := preload("res://tools/mission_studio.gd")
const MissionProfiles := preload("res://core/mission_profiles.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const CompatibilityEngine := preload("res://core/compatibility_engine.gd")
const NewMapWizard := preload("res://tools/new_map_wizard.gd")
const TargetProfileDialog := preload("res://tools/target_profile_dialog.gd")
const WaterCommands := preload("res://tools/water_commands.gd")
const MoveObject := preload("res://tools/move_object.gd")
const ObjectBrowser := preload("res://tools/object_browser.gd")
const EnvironmentStudio := preload("res://tools/environment_studio.gd")
const SoundEditor := preload("res://tools/sound_editor.gd")
const AutoSaveStore := preload("res://core/autosave_store.gd")
const AutosaveClock := preload("res://core/autosave_clock.gd")
const ExternalChange := preload("res://core/external_change.gd")
const MergeDialog := preload("res://ui/merge_dialog.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")
const WorkspaceState := preload("res://ui/workspace_state.gd")
const DockLayout := preload("res://ui/dock_layout.gd")
const DockDropOverlay := preload("res://ui/dock_drop_overlay.gd")
const DockPanelBar := preload("res://ui/dock_panel_bar.gd")
const CommandRegistry := preload("res://ui/command_registry.gd")
const PaletteManager := preload("res://ui/palette_manager.gd")
const PaletteStrip := preload("res://ui/palette_strip.gd")
const PaletteDockZone := preload("res://ui/palette_dock_zone.gd")
const AttributesInspector := preload("res://ui/attributes_inspector.gd")
const SceneTreePanel := preload("res://ui/scene_tree.gd")
const LayersPanel := preload("res://ui/layers_panel.gd")
const ToolsPanel := preload("res://ui/tools_panel.gd")
const TexturesPanel := preload("res://tools/textures_panel.gd")
const ObjectAttributesPanel := preload("res://ui/object_attributes_panel.gd")
const CollapsibleSection := preload("res://ui/collapsible_section.gd")

const SETTINGS := "user://editor.cfg"

var document: Document
var workspace_state := WorkspaceState.new()
var dock_layout := DockLayout.new()
var dock_drop_overlay := DockDropOverlay.new()
var command_registry := CommandRegistry.new()
var palette_manager := PaletteManager.new()
var top := TopView.new()
var scene_view := TerrainView.new()

# Unified DCC workspace containers
var left_split := HSplitContainer.new()
var right_split := HSplitContainer.new()
var left_vsplit := VSplitContainer.new()
var left_bottom_host := VBoxContainer.new()
var right_vsplit := VSplitContainer.new()
var right_bottom_host := VBoxContainer.new()
var bottom_drawer_host := VBoxContainer.new()
var custom_palettes_top := VBoxContainer.new()
var custom_palettes_left := VBoxContainer.new()
var custom_palettes_right := VBoxContainer.new()
var custom_palettes_bottom := VBoxContainer.new()
var custom_palette_buttons: Array[Button] = []
var workspace_palettes_top := PaletteDockZone.new("top")
var workspace_palettes_left := PaletteDockZone.new("left")
var workspace_palettes_right := PaletteDockZone.new("right")
var workspace_palettes_bottom := PaletteDockZone.new("bottom")
var workspace_palette_buttons: Array[Button] = []
var floating_palette_windows: Dictionary = {} # palette_id -> Window
var palette_edit_mode := false
var palette_edit_btn := Button.new()
var palette_edit_banner := PanelContainer.new()
var palette_add_dialog := ConfirmationDialog.new()
var palette_add_list := ItemList.new()
var _palette_add_target_id := ""
var panel_dock_bars: Dictionary = {} # panel_id -> DockPanelBar
var left_dock_bar: DockPanelBar
var _dragging_panel_id := ""
var top_dock_header := HBoxContainer.new()
var top_dock_picker := OptionButton.new()
var views := SplitContainer.new()
var scene_dock_box := VBoxContainer.new()
var top_dock_box := VBoxContainer.new()
var left_dock := PanelContainer.new()
var left_tabs := TabContainer.new()
var attributes_inspector := AttributesInspector.new()
var scene_tree := SceneTreePanel.new()
var layers_scroll := ScrollContainer.new()
var layers_panel := LayersPanel.new()
var tools_panel := ToolsPanel.new()
var textures_panel := TexturesPanel.new()
var object_attributes := ObjectAttributesPanel.new()
var wire_grid_option := OptionButton.new()
var close_confirm_dialog := ConfirmationDialog.new()
var _quit_after_save := false
## Automation/test seam: when set, a terminal quit request is delivered to this
## callable instead of the SceneTree. Production leaves it empty.
var quit_override: Callable = Callable()
var _steam_autodetect_tried := false
var center_mode_buttons: Dictionary = {} # int(CenterMode) -> Button
var viewport_bar := HFlowContainer.new()
var preset_select := OptionButton.new()
var diagnostics_button := Button.new()
var diagnostics_drawer := RichTextLabel.new()
var diagnostics_lines: Array[String] = []
var tool_badge := Label.new()
var status := Label.new()
var coordinates := Label.new()
var title := Label.new()
var _applying_layout := false

# Docked tools (zero modal editing Windows)
var brush_panel := BrushPanel.new()
var slope_studio := SlopeStudio.new()
var terrain_tools := TerrainCommands.new()
var water_tools := WaterCommands.new()
var environment_studio := EnvironmentStudio.new()
var sound_editor := SoundEditor.new()
var path_inspector := PathInspector.new()
var mission_studio := MissionStudio.new()
var object_browser := ObjectBrowser.new()
var studio := NodeStudio.new()
var shader_studio := ShaderGraphStudio.new()
var new_map_wizard := NewMapWizard.new()
var target_profile_dialog := TargetProfileDialog.new()
var playtest_dialog := ScrollContainer.new() # Embedded Settings workspace page (no popup Window)

# Path / object / water state
var path_list := OptionButton.new()
var new_path_button: Button
var edit_path_button: Button
var move_path_button: Button
var mission_studio_button: Button
var mod_registry := ModRegistry.new()
var target_profile_button: Button
var default_new_mod_profile := "stock"
var snap_path_drag := false
var selected_extra_paths: Array[int] = []
var path_drag_view: Control
var path_draft := {}
var selected_path_point := -1
var camera_buttons: Array[Button] = []
var objects_button: Button
var object_browser_button: Button
var pending_place_spec: Dictionary = {}
var move_objects_button: Button
var object_tool := MoveObject.new()
var water_button: Button
var water_edit_button: Button
var painting_water := false
var water_add := true
var color_button: Button
var texture_button: Button
var object_thread := Thread.new()
var asset_worker: NativeAssets
var tile_worker: TerrainTextures
var asset_kind := ""
## A scan request made while the single worker thread is still running is re-armed
## when that scan finishes; Thread.start() must never be called twice.
var pending_asset_kind := ""
var pending_asset_button: Button
var active_object_scan: Document
var loaded_objects: Document
var solid_button: Button
var wire_button: Button
var fly_button: Button
var rts_button: Button
var back_button: Button
# Camera profile and speed are user settings, never map data. RTS/Orbit pan on the
# ground plane; Fly keeps the free-flight contract. Back history is bounded and
# stores exact camera state, not document Undo.
var camera_profile := "orbit"
var camera_speed := 1.0
var view_history: Array[Dictionary] = []
var _view_motion_active := false
var tool_shelf: HFlowContainer
var tool_shelf_buttons: Dictionary = {}
# App-owned favorite folders. These are never OS shell entries: the app may add,
# open and remove them, and Remove only edits this list (no filesystem delete).
const FAVORITES_MAX := 12
var favorites_row: HFlowContainer
var favorites_option := OptionButton.new()
var favorites_open_button := Button.new()
var favorites_remove_button := Button.new()

# Autosave & allowed OS/transient dialogs
## Housekeeping cadence while _process sleeps (stage 5): the external-change
## watcher polls at 1 s internally, so a 1 s tick keeps detection latency
## unchanged while idle frames cost nothing.
const IDLE_TICK_SECONDS := 1.0
const AUTOSAVE_KEEP := 3
## The UI thread never waits the store-level 6 s publish budget for a foreign
## owner: four probes (100 ms) and then the monotonic schedule retries in 1 s
## (NS21 F86-05/F86-01). Interleaving is exactly as impossible as before.
const AUTOSAVE_LOCK_WAIT_ATTEMPTS := 4
## Activity-aware frame policy (NS21 F86-03): the old unconditional 30 fps cap
## froze active editing at idle pacing. Idle stays cheap, live work may follow
## the display refresh, unfocused sits lowest, and every transition is explicit.
const FRAME_FPS_UNFOCUSED := 10
const FRAME_FPS_IDLE := 30
const FRAME_FPS_ACTIVE := 60
const FRAME_ACTIVE_HOLD_MS := 750
## Explicit user maximum for live work; 0 means "follow the display refresh".
var frame_fps_cap := 0
var _frame_policy_focused := true
var _last_frame_activity_ms := 0
## Test seams for the display/focus policy (production leaves them unset).
var _display_refresh_rate_source: Callable = Callable()
var _active_screen_source: Callable = Callable()
var _app_focus_source: Callable = Callable()
## Monotonic autosave schedule (NS21 F86-01): real elapsed time, never frame
## count, decides when the next recovery checkpoint is due (180 s default).
var _autosave_clock := AutosaveClock.new()
## Test seam: a deterministic harness supplies the monotonic instant instead of
## Time.get_ticks_msec(), so cadence witnesses never depend on wall time.
var _autosave_now_ms_source: Callable = Callable()
var autosave_custom_root := ""
var last_autosave := ""
## Slot path -> {version, ok}: first-run recovery counts avoid re-reading
## unchanged large slots on every workspace sync.
var _recovery_quick_cache: Dictionary = {}
## NS22 F87-06: the periodic autosave runs from an immutable snapshot on a
## background worker; the UI thread never serializes, writes or verifies the
## recovery artifact. `_autosave_job` carries the worker's result back.
var _autosave_thread: Thread = null
var _autosave_job: Dictionary = {}
## NS23 Wave A (F88-01): editor-side identity of the open document context. A
## new Document instance gets a new document_id and every successful open_map
## advances the open generation, so reopening the same project is a distinct
## context for an in-flight autosave completion.
var _document_open_generation := 0
## Bumped whenever the editor accepts its state as saved (open, manual save,
## Save As, recovery load). A background job captured before this value moved
## may publish its historical snapshot but must not alter the current schedule,
## last_autosave path or status.
var _manual_save_generation := 0
## NS23 Wave A (F88-02): deterministic seam for Thread.start() failure. Returns
## an Error code; OK lets the real thread start.
var _autosave_start_error_source: Callable = Callable()
## NS23 Wave A (F88-03): deterministic seam called with the phase name from the
## worker thread (tests pause a worker at a named phase; production leaves it
## unset).
var _autosave_phase_hook: Callable = Callable()
## NS23 Wave C (F88-06): bounded completion polling replaces full-rate frame
## work while a background autosave runs; input still wakes immediately.
const AUTOSAVE_POLL_INTERVAL_SECONDS := 0.1
const AUTOSAVE_PHASES := ["lock", "sequence", "sweep_stages", "snapshot", "verify", "draft", "blobs", "publish", "cleanup", "manifest", "retention"]
var _autosave_poll_timer: Timer = null
var _autosave_phase := ""
var _autosave_phase_mutex := Mutex.new()
var _autosave_cancel_requested := false
## NS23 Wave A (F88-03): quit requested while a background recovery
## publication still owns its transaction. The editor stays responsive, shows
## the actual phase, and quits as soon as the worker finishes (or aborts at a
## safe cancellation boundary).
var _autosave_quit_pending := false
var _autosave_quit_code := 0
## NS23 review fix: once quit is requested, housekeeping in the same frame must
## never start a replacement autosave job after a cancelled worker leaves the
## schedule due.
var _autosave_quitting := false
var recovered_draft: Dictionary = {}
var recovered_draft_slot := ""
## External-change detection for the open package. The watcher never writes and
## never reloads on its own: it reports, the user decides.
var map_watch := ExternalChange.new()
var external_change_state := ExternalChange.STATE_UNCHANGED
var external_change_report: Dictionary = {}
var external_change_announced := ""
## Identity of the last recovery artifact that provably holds the current edited
## state. Reload From Disk may only discard unsaved edits while this guard still
## matches: same artifact bytes, same local edit generation, same state
## fingerprint. Anything newer must be preserved before replacement.
var recovery_guard: Dictionary = {}
var conflict_badge := Label.new()
var autosave_picker := FileDialog.new()
var autosave_root_field := LineEdit.new()
var recover_dialog := ConfirmationDialog.new()
var recover_list := ItemList.new()
var open_dialog := FileDialog.new()
var blank_dialog := FileDialog.new()
var flat_template_dialog := FileDialog.new()
var flat_output_dialog := FileDialog.new()
var blank_mission := ""
var flat_template := ""
var save_dialog := FileDialog.new()
var export_dialog := FileDialog.new()
var undo_button: Button
var redo_button: Button
var save_button: Button
var recover_button: Button
var export_button: Button
var focus_button: Button
var playtest_button: Button
var nodes_button: Button
var slope_studio_button: Button
var terrain_tools_button: Button
var environment_button: Button
var sound_button: Button
var object_label_button: Button
var theme_slug := Wintage.DEFAULT_THEME
var ui_font_size := 12
var ui_compact := false
var backdrop := ColorRect.new()
var theme_select := ChoiceGroup.new(0)
var font_size_field := SliderField.new()
var compact_check := CheckBox.new()
var tool_search := LineEdit.new()
var empty_state_hint := Label.new()
var first_run_panel: PanelContainer = null
var first_run_open_btn: Button = null
var first_run_new_btn: Button = null
var first_run_recover_btn: Button = null
var workflow_panel: PanelContainer = null
var workflow_buttons: Dictionary = {}
var toolbar_buttons: Array[Button] = []
var _menu_entries: Array[Dictionary] = []
var _action_base_tooltips: Dictionary = {}
var confirmation := ConfirmationDialog.new()
var merge_dialog := MergeDialog.new()
var merge_button: Button
var merge_region_select_tool := false
var merge_region_selecting := false
var merge_region_anchor := Vector2(-1, -1)
var merge_region_end := Vector2(-1, -1)
var merge_region_view: Control = null
var draft_save_dialog := ConfirmationDialog.new()
var draft_choice_dialog := ConfirmationDialog.new()
var draft_choice_external: Dictionary = {}
var draft_choice_embedded: Dictionary = {}
var keys_dialog := AcceptDialog.new()
var game_path := LineEdit.new()
var vrv_path := LineEdit.new()
var asset_profile_path := LineEdit.new()
var asset_profile_picker := FileDialog.new()
var asset_profile_browse: Button
var game_picker := FileDialog.new()
var vrv_picker := FileDialog.new()
var setup_status := Label.new()
var engine_editor_mode := CheckBox.new()
var vrv_configured := false
var launcher_pid := -1
var game_pid := -1
var playtest_result := ""
var playtest_run_dir := ""
var settings_path := SETTINGS
var playtest_root := ""
var pending_path := ""
var pending_discard_reload := false
## Document the discard confirmation was armed for. The confirmation dialog is
## shared, so the answer must be matched against the exact document that asked.
var pending_discard_document_id := -1
## Exact editor state the discard confirmation was armed against. A same-document
## edit or graph-draft change while the answer is pending invalidates it: the
## stale answer must never discard work it never saw.
var pending_discard_state := ""
var pending_discard_revision := -1

# Unsaved-change tracking: one detached baseline produced by DocumentCheckpoint.
var saved_state := {}
var _floating_layout_last := {}
var _floating_layout_dirty_since_ms := 0
var _floating_layout_last_sample_ms := 0

# Continuous paint state
const HOLD_STEP_SECONDS := 0.05
const HOLD_DAB_SCALE := 0.15
const HOLD_MAX_TICKS_PER_FRAME := 5
var cursor := Vector2(-1, -1)
var last_cursor := Vector2(-1, -1)
var anchor := Vector2(-1, -1)
var paint_view: Control
var paint_button := MOUSE_BUTTON_LEFT
var _focus_loss_check_queued := false
# Monotonic counter bumped by every focus-in our windows receive. A deferred
# focus-loss check is stale when the counter moved, which is how a panel or
# dialog that took focus supersedes the loss without trusting has_focus(),
# whose value stays true after the application is backgrounded.
var _focus_serial := 0
var paint_background := false
var paint_hold_elapsed := 0.0
var mask_selecting := false
var mask_select_anchor := Vector2(-1, -1)
var mask_select_end := Vector2(-1, -1)
var mask_select_tool := false


func _mask_current_rect() -> Rect2i:
	if mask_select_anchor.x < 0 or mask_select_end.x < 0:
		return Rect2i()
	var low := Vector2i(mask_select_anchor).min(Vector2i(mask_select_end))
	var high := Vector2i(mask_select_anchor).max(Vector2i(mask_select_end))
	var dims := document.package.terrain.dimensions
	low = low.clamp(Vector2i.ZERO, dims - Vector2i.ONE)
	high = high.clamp(Vector2i.ZERO, dims - Vector2i.ONE)
	return Rect2i(low, high - low + Vector2i.ONE)


func set_mask_select_tool(value: bool) -> void:
	if value and (merge_region_select_tool or merge_region_selecting):
		cancel_merge_region_selection()
	mask_select_tool = value
	if not value:
		mask_selecting = false
		if document == null or not document.mask_selection_enabled:
			top.mask_selection = Rect2i()
			scene_view.set_mask_selection(Rect2i())
			top.queue_redraw()


func _sync_mask_selection_overlay() -> void:
	top.mask_selection = document.mask_selection_rect if document != null else Rect2i()
	scene_view.set_mask_selection(top.mask_selection)
	top.queue_redraw()
	_update_tool_badge()


func clear_mask_selection() -> void:
	mask_selecting = false
	mask_select_anchor = Vector2(-1, -1)
	mask_select_end = Vector2(-1, -1)
	if document == null:
		return
	if not document.set_mask_selection(Rect2i(), false):
		report(document.error)
		return
	_sync_mask_selection_overlay()
	report("Mask selection cleared; mask brush is unconstrained.")
	sync_actions()


func invert_mask_selection() -> void:
	if document == null or not document.invert_mask_selection():
		if document != null:
			report(document.error)
		return
	_sync_mask_selection_overlay()
	sync_actions()
var pending_refresh := Rect2i()
## NS22 Wave D: the exact dirty rectangles collected this frame, so disjoint
## brush dabs never collapse into one huge bounding-box rebuild.
var pending_refresh_rects: Array[Rect2i] = []
# Last gray state the 2D raster was drawn with: leaving Gray View repaints the
# viewport even though no material channel changed.
var _top_grayscale_state := false


func _ready() -> void:
	# Editor UI asset lookups reuse validated root indexes instead of re-statting
	# thousands of Stock/Workshop files on every map open, refresh or placement
	# click. Explicit Object Browser Refresh and settings changes force exact
	# content-aware rescan.
	mod_registry.use_fast_asset_cache = true
	_ensure_idle_timer()
	# A fresh editor is clean: start the cadence one interval from startup, the
	# same lazy schedule the old accumulator gave (no immediate autosave of a
	# document attached before remember_saved_changes()).
	_autosave_clock.reset(_autosave_now_msec())
	# Frame budget: idle starts at the measured-safe 30 fps; _process refines
	# the cap per activity while windowed. Headless harnesses keep this 30 fps
	# pacing because they own their own frame accounting.
	Engine.max_fps = FRAME_FPS_IDLE
	_applying_layout = true
	get_tree().set_auto_accept_quit(false)
	var min_scale := 1.0
	if DisplayServer.get_name() != "headless":
		var raw_scale := DisplayServer.screen_get_scale()
		if is_finite(raw_scale) and raw_scale > 0.0:
			min_scale = clampf(raw_scale, 1.0, 2.5)
	DisplayServer.window_set_min_size(Vector2i(roundi(900.0 * min_scale), roundi(600.0 * min_scale)))
	if DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://assets/icon.png"):
		var icon_tex: Variant = load("res://assets/icon.png")
		if icon_tex is Texture2D:
			var icon_img := (icon_tex as Texture2D).get_image()
			if icon_img != null and not icon_img.is_empty():
				DisplayServer.set_icon(icon_img)
	# The terrain wire is an explicit line pass (render/terrain_view.gd), so the engine
	# no longer has to build a wireframe index buffer for every mesh it creates.
	var settings := ConfigFile.new()
	settings.load(settings_path)
	theme_slug = ConfigValues.cfg_string(settings, "ui", "theme", Wintage.DEFAULT_THEME)
	if not (theme_slug in Wintage.theme_slugs()):
		theme_slug = Wintage.DEFAULT_THEME
	ui_compact = ConfigValues.cfg_bool(settings, "ui", "compact", false)
	var os_scale := 1.0
	if DisplayServer.get_name() != "headless":
		var raw_scale := DisplayServer.screen_get_scale()
		if is_finite(raw_scale) and raw_scale > 0.0:
			os_scale = clampf(raw_scale, 1.0, 2.5)
	var default_font_size := clampi(int(round(12.0 * os_scale)), 10, 24)
	ui_font_size = clampi(ConfigValues.cfg_int(settings, "ui", "font_size", default_font_size), 10, 24)
	object_browser.place_on_select = ConfigValues.cfg_bool(settings, "ui", "place_on_select", true)
	object_browser.view_mode = ConfigValues.cfg_string(settings, "ui", "browser_view_mode", "list")
	object_browser.adapter_path = asset_adapter()
	var colors := Wintage.palette(theme_slug)
	theme = Wintage.make(colors, ui_font_size, ui_compact)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	backdrop.color = colors["background"]
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 4)
	add_child(margin)

	var root_col := VBoxContainer.new()
	root_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_col.add_theme_constant_override("separation", 4)
	margin.add_child(root_col)

	# 1. TOP BAR: Menu strip + compact frequent actions + workspace preset + Edit UI + command filter
	_build_top_bar(root_col)

	# 1b. PRIMARY TOOL SHELF + Instant Mode/Brush Draggable Palettes (Favorites bar moved inside FileDialog!)
	_build_tool_shelf(root_col)
	_build_palette_edit_banner(root_col)
	custom_palettes_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_palettes_top.add_theme_constant_override("separation", 2)
	root_col.add_child(custom_palettes_top)

	# 2. MAIN 3-COLUMN DOCKED WORKSPACE (Left Dock | Center Workspace | Right Attributes)
	# Left and Right columns each use a VSplitContainer so the 2D Top View or any panel
	# can dock under Attributes (Right-Bottom) or under Scene/Tools (Left-Bottom) cleanly
	# inside the single main window without duplicating viewports.
	left_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_split.dragged.connect(_on_left_split_dragged)
	root_col.add_child(left_split)

	left_vsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vsplit.custom_minimum_size.x = 180
	left_split.add_child(left_vsplit)
	var left_top_wrap := VBoxContainer.new()
	left_top_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_top_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_top_wrap.add_theme_constant_override("separation", 2)
	left_vsplit.add_child(left_top_wrap)
	left_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_top_wrap.add_child(left_dock)
	workspace_palettes_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_top_wrap.add_child(workspace_palettes_left)
	custom_palettes_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_top_wrap.add_child(custom_palettes_left)
	_build_left_dock()
	left_bottom_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_bottom_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_bottom_host.custom_minimum_size.y = 140
	left_bottom_host.visible = false
	left_vsplit.add_child(left_bottom_host)

	right_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_split.dragged.connect(_on_right_split_dragged)
	left_split.add_child(right_split)

	var center_col := VBoxContainer.new()
	right_split.add_child(center_col)
	_build_center_workspace(center_col, colors)

	right_vsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vsplit.custom_minimum_size.x = 228
	right_split.add_child(right_vsplit)
	var right_top_wrap := VBoxContainer.new()
	right_top_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_top_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_top_wrap.size_flags_stretch_ratio = 1.6
	right_top_wrap.add_theme_constant_override("separation", 2)
	right_vsplit.add_child(right_top_wrap)
	attributes_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_top_wrap.add_child(attributes_inspector)
	workspace_palettes_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_top_wrap.add_child(workspace_palettes_right)
	custom_palettes_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_top_wrap.add_child(custom_palettes_right)
	_build_right_inspector()
	right_bottom_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_bottom_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_bottom_host.size_flags_stretch_ratio = 1.0
	right_bottom_host.custom_minimum_size.y = 160
	right_bottom_host.visible = false
	right_vsplit.add_child(right_bottom_host)

	# 3. BOTTOM STATUS BAR + COLLAPSIBLE DIAGNOSTICS DRAWER + BOTTOM USER PALETTES
	workspace_palettes_bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.add_child(workspace_palettes_bottom)
	custom_palettes_bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.add_child(custom_palettes_bottom)
	_build_bottom_bar(root_col, colors)

	# Register ALL 11 panels & ALL dock zones with DockLayout (single source of truth)
	dock_layout.register_zone_host(DockLayout.ZONE_LEFT_TOP, left_tabs)
	dock_layout.register_zone_host(DockLayout.ZONE_LEFT_BOTTOM, left_bottom_host)
	dock_layout.register_zone_host(DockLayout.ZONE_CENTER_PRIMARY, views)
	dock_layout.register_zone_host(DockLayout.ZONE_CENTER_SECONDARY, views)
	dock_layout.register_zone_host(DockLayout.ZONE_RIGHT_TOP, right_top_wrap)
	dock_layout.register_zone_host(DockLayout.ZONE_RIGHT_BOTTOM, right_bottom_host)
	dock_layout.register_zone_host(DockLayout.ZONE_BOTTOM, bottom_drawer_host)
	dock_layout.register_panel("scene", "Scene Tree", scene_tree, DockLayout.ZONE_LEFT_TOP)
	dock_layout.register_panel("layers", "Layers", layers_scroll, DockLayout.ZONE_LEFT_TOP)
	dock_layout.register_panel("assets", "Object Browser", object_browser, DockLayout.ZONE_LEFT_TOP)
	dock_layout.register_panel("tools", "Tools", tools_panel, DockLayout.ZONE_LEFT_TOP)
	dock_layout.register_panel("textures", "Textures (0–15)", textures_panel, DockLayout.ZONE_LEFT_TOP)
	dock_layout.register_panel("viewport3d", "3D Viewport", scene_dock_box, DockLayout.ZONE_CENTER_PRIMARY)
	dock_layout.register_panel("viewport2d", "2D Top View", top_dock_box, DockLayout.ZONE_CENTER_SECONDARY)
	dock_layout.register_panel("attributes", "Attributes", attributes_inspector, DockLayout.ZONE_RIGHT_TOP)
	dock_layout.register_panel("nodes", "Node Graph", studio, DockLayout.ZONE_CENTER_PRIMARY)
	dock_layout.register_panel("shader", "Shader Graph", shader_studio, DockLayout.ZONE_CENTER_PRIMARY)
	dock_layout.register_panel("diagnostics", "Diagnostics", diagnostics_drawer, DockLayout.ZONE_BOTTOM)
	right_bottom_host.add_child(merge_dialog)
	merge_dialog.visible = false
	dock_layout.register_panel("merge", "Merge", merge_dialog, DockLayout.ZONE_RIGHT_BOTTOM, false)

	# Live magnetic drop overlay (topmost non-blocking CanvasItem)
	dock_drop_overlay.palette = colors
	add_child(dock_drop_overlay)

	# 4. ALLOWED OS / TRANSIENT DIALOGS (FileDialogs, destructive confirm, close confirm, autosave recover, hotkeys)
	_build_allowed_dialogs()

	# 5. WIRE ALL TOOL SIGNALS & WORKSPACE STATE
	_wire_workspace_signals()

	# 6. LOAD SETTINGS & WORKSPACE LAYOUT
	game_path.text = ConfigValues.cfg_string(settings, "playtest", "game", "")
	vrv_path.text = ConfigValues.cfg_string(settings, "playtest", "vrv", "")
	autosave_root_field.text = ConfigValues.cfg_string(settings, "autosave", "root", "")
	autosave_custom_root = autosave_root_field.text.strip_edges()
	# Explicit live-work frame maximum from user settings; 0 follows the
	# display refresh. The idle/unfocused caps stay internal (F86-03).
	frame_fps_cap = clampi(ConfigValues.cfg_int(settings, "performance", "max_fps", 0), 0, 480)
	engine_editor_mode.button_pressed = ConfigValues.cfg_bool(settings, "playtest", "engine_editor", false)
	vrv_configured = settings.has_section_key("playtest", "vrv")
	default_new_mod_profile = ConfigValues.cfg_string(settings, "new_map", "default_mod", "stock")
	if default_new_mod_profile.is_empty():
		default_new_mod_profile = "stock"
	mod_registry.discover_installed(game_path.text.strip_edges(), vrv_path.text.strip_edges())
	sync_theme_controls()
	for window in all_dialogs():
		window.theme = theme

	workspace_state.load_from_config(settings, get_viewport_rect().size)
	dock_layout.load_from_config(settings)
	# Undocked panels are restored only now, after every panel/zone host exists, so no
	# control or SubViewport is ever duplicated by the persistence path.
	dock_layout.restore_pending_floats(self, theme, get_viewport_rect().size)
	_register_editor_commands()
	command_registry.load_from_file(_palettes_store_path())
	palette_manager.bind(command_registry)
	rebuild_custom_palettes()
	_bind_all_collapsible_sections()
	_apply_workspace_layout()
	_sync_left_dock_bar()
	_applying_layout = false
	resized.connect(_on_editor_resized)

	# Static wire on a large map is a budgeted per-frame build; the solid surface
	# stays visible per chunk until its wire is ready. Report that loading state
	# explicitly instead of leaving a silent stall.
	scene_view.wire_build_started.connect(func(total: int):
		report("Building wireframe: %d chunks (solid surface stays visible until each chunk is ready)…" % total))
	scene_view.wire_build_finished.connect(func(): report("Wireframe ready."))

	var saved_grid_step := ConfigValues.cfg_int(settings, "view", "wire_grid_step", 4)
	set_wire_grid_step(saved_grid_step, false, false)
	camera_profile = ConfigValues.cfg_string(settings, "camera", "profile", "orbit")
	if not (camera_profile in ["orbit", "rts", "fly"]):
		camera_profile = "orbit"
	camera_speed = clampf(ConfigValues.cfg_float(settings, "camera", "speed", 1.0), 0.25, 4.0)
	# Loading the saved profile at startup is read-only; only explicit profile
	# changes persist camera settings.
	apply_camera_profile(camera_profile, false, false)
	slope_studio.set_live_state(ConfigValues.cfg_bool(settings, "ui", "slope_live", true))
	terrain_tools.set_live_state(ConfigValues.cfg_bool(settings, "ui", "terrain_shape_live", true))
	brush_panel.set_rmb_background_paint(ConfigValues.cfg_bool(settings, "ui", "rmb_background_paint", false), false)
	sync_actions()
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and FileAccess.file_exists(args[0]):
		call_deferred("open_command_line", args[0])


func _build_top_bar(parent: Control) -> void:
	var bar := HFlowContainer.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_constant_override("h_separation", 4)
	bar.add_theme_constant_override("v_separation", 2)
	parent.add_child(bar)

	# Menus (Cinema 4D / Photoshop style compact horizontal bar)
	_add_menu(bar, "File", [
		["Open Map / Project… (Ctrl+O)", func(): _show_open_dialog()],
		["New Map…", open_new_map_wizard],
		["Save Project… (Ctrl+S)", request_save, true],
		["Merge External Changes…", open_merge_dialog, true],
		["Reload From Disk (external changes)", reload_from_disk, true],
		["Discard Unsaved and Reload…", request_discard_reload, true],
		["Recover Autosave…", recover_autosaves],
		["Export Native…", request_export, true],
		["---", Callable()],
		["Target Profile & Mods", func(): open_target_profile(0)],
		["Settings & Theme", show_playtest_setup],
		["---", Callable()],
		["Exit (Ctrl+Q)", request_quit],
	])
	_add_menu(bar, "Edit", [
		["Undo (Ctrl+Z)", Callable(self, "_ui_undo"), true],
		["Redo (Ctrl+Y)", Callable(self, "_ui_redo"), true],
		["Cancel Active Preview", func(): clear_active_preview("Preview cancelled."), true],
	])
	_add_menu(bar, "View", [
		["Split 3D + 2D", func(): set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)],
		["Toggle 2D Stacked Below 3D", toggle_views_vertical],
		["Dock 2D Right of 3D (Default)", func(): set_2d_dock_placement(DockLayout.PLACEMENT_2D_CENTER_RIGHT)],
		["Dock 2D Below 3D", func(): set_2d_dock_placement(DockLayout.PLACEMENT_2D_CENTER_BELOW)],
		["Dock 2D Under Attributes (Right-Bottom)", func(): set_2d_dock_placement(DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES)],
		["Dock 2D Under Left Dock", func(): set_2d_dock_placement(DockLayout.PLACEMENT_2D_UNDER_LEFT)],
		["---", Callable()],
		["Undock / Float 3D Viewport", func(): float_dock_panel("viewport3d")],
		["Undock / Float 2D Top View", func(): float_dock_panel("viewport2d")],
		["Undock / Float Attributes", func(): float_dock_panel("attributes")],
		["Undock / Float Textures (0–15)", func(): float_dock_panel("textures")],
		["Undock / Float Diagnostics", func(): float_dock_panel("diagnostics")],
		["---", Callable()],
		["3D Viewport Only", func(): set_center_mode(WorkspaceState.CenterMode.VIEW_3D)],
		["2D Top View Only", func(): set_center_mode(WorkspaceState.CenterMode.VIEW_2D)],
		["Node Graph Workspace", open_studio, true],
		["Terrain Shader Graph", func(): open_shader_studio(-1), true],
		["---", Callable()],
		["Toggle Left Dock (Scene/Layers)", toggle_left_dock],
		["Toggle Right Inspector (Attributes)", toggle_right_dock],
		["Toggle Diagnostics Drawer", toggle_diagnostics_drawer],
		["Fullscreen Viewport (F11)", toggle_fullscreen_viewport],
		["Reset All Docks / Workspace Layout", reset_workspace_layout],
	])
	_add_menu(bar, "Terrain", [
		["Terrain Brush (Alt+H)", activate_terrain_brush, true],
		["Terrain Textures (0–15)", open_textures_panel, true],
		["Slope Studio", open_slope_studio, true],
		["Shape Terrain", open_terrain_tools, true],
		["Procedural Layers / Nodes", open_studio, true],
		["Terrain Shader Graph", func(): open_shader_studio(-1), true],
		["Water Editor", toggle_water_edit, true],
	])
	_add_menu(bar, "Objects", [
		["Object Browser (Assets Dock)", open_object_browser, true],
		["Move / Edit Object", func(): _toggle_move_objects(true), true],
		["Object Attributes / Label", open_object_label_editor, true],
		["Sound Point Editor", open_sound_editor, true],
	])
	_add_menu(bar, "Paths", [
		["Mission Studio", open_mission_studio, true],
		["New AI Path", start_new_path, true],
		["Edit Selected Path", inspect_path, true],
		["Move Path Points", func(): _toggle_move_paths(true), true],
	])
	_add_menu(bar, "Env", [
		["Sky, Fog & Environment", open_environment_studio, true],
		["Water Editor", toggle_water_edit, true],
	])
	_add_menu(bar, "Tools", [
		["Toggle Edit Palettes Mode", func(): set_palette_edit_mode(not palette_edit_mode)],
		["Palette Manager (Custom Toolbars)", open_palette_manager],
		["Target Profile & Mods", func(): open_target_profile(0)],
		["Settings & Wintage Theme", show_playtest_setup],
		["Hotkeys (F1)", func(): Wintage.popup_fit(keys_dialog, 420)],
	])

	var spacer_left := Control.new()
	spacer_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_left.size_flags_stretch_ratio = 0.6
	bar.add_child(spacer_left)

	var sep1 := VSeparator.new()
	bar.add_child(sep1)

	# Frequent actions (evenly centered between Menus and Right Controls)
	toolbar_buttons.append(add_button(bar, "Open", _show_open_dialog, "Open a BZN map or BZMAG project", KEY_O))
	save_button = add_button(bar, "Save", request_save, "Create a .bzmag project snapshot", KEY_S)
	merge_button = add_button(bar, "Merge", open_merge_dialog, "Preview and apply external terrain height and colour changes (three-way merge)")
	toolbar_buttons.append(save_button)
	toolbar_buttons.append(merge_button)
	undo_button = add_button(bar, "Undo", Callable(self, "_ui_undo"), "Undo the last edit", KEY_Z)
	toolbar_buttons.append(undo_button)
	redo_button = add_button(bar, "Redo", Callable(self, "_ui_redo"), "Redo the last edit", KEY_Y)
	toolbar_buttons.append(redo_button)
	export_button = add_button(bar, "Export", request_export, "Export and re-import a new native map folder")
	toolbar_buttons.append(export_button)
	playtest_button = add_button(bar, "Playtest", playtest, "Launch Battlezone with the current edits (F5)")
	toolbar_buttons.append(playtest_button)

	var spacer_right := Control.new()
	spacer_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer_right.size_flags_stretch_ratio = 1.0
	bar.add_child(spacer_right)

	# Workspace Layout Preset selector + Palette Edit toggle + Command Search
	preset_select.custom_minimum_size.x = 110
	preset_select.tooltip_text = "Switch workspace layout preset"
	for pid in [
		WorkspaceState.LayoutPreset.DEFAULT,
		WorkspaceState.LayoutPreset.SCULPTING,
		WorkspaceState.LayoutPreset.MISSION,
		WorkspaceState.LayoutPreset.OBJECT_PLACEMENT,
		WorkspaceState.LayoutPreset.NODES,
		WorkspaceState.LayoutPreset.FULLSCREEN,
	]:
		preset_select.add_item(String(WorkspaceState.PRESET_NAMES[pid]))
		preset_select.set_item_metadata(preset_select.item_count - 1, pid)
	preset_select.item_selected.connect(_on_preset_dropdown_selected)
	bar.add_child(preset_select)

	palette_edit_btn.text = "Edit UI"
	palette_edit_btn.toggle_mode = true
	palette_edit_btn.tooltip_text = "Cinema 4D Edit Palettes Mode: drag '::' to move strips, drag buttons to reorder, remove/add buttons"
	palette_edit_btn.toggled.connect(func(on: bool): set_palette_edit_mode(on))
	bar.add_child(palette_edit_btn)

	tool_search.placeholder_text = "Find tool…"
	tool_search.custom_minimum_size.x = 96
	tool_search.tooltip_text = "Filter commands and tools by name or hint (Enter triggers first match)"
	tool_search.text_changed.connect(filter_toolbar)
	tool_search.text_submitted.connect(_on_tool_search_submitted)
	bar.add_child(tool_search)


## Primary tool shelf + instant reference-like Surface/Sculpt draggable palettes side-by-side
## evenly filling the top workspace band. Every button drives the exact same WorkspaceState.Tool.
func _build_tool_shelf(parent: Control) -> void:
	var tool_band := HFlowContainer.new()
	tool_band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_band.add_theme_constant_override("h_separation", 6)
	tool_band.add_theme_constant_override("v_separation", 2)
	parent.add_child(tool_band)

	tool_shelf = HFlowContainer.new()
	tool_shelf.name = "PrimaryToolShelf"
	tool_shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_shelf.size_flags_stretch_ratio = 1.0
	tool_shelf.add_theme_constant_override("separation", 3)
	tool_shelf.add_theme_constant_override("h_separation", 3)
	tool_shelf.add_theme_constant_override("v_separation", 2)
	tool_band.add_child(tool_shelf)
	var caption := Label.new()
	caption.text = "Tools"
	caption.tooltip_text = "Primary authoring tools — the same WorkspaceState as the Tools palette and menus"
	tool_shelf.add_child(caption)
	_add_shelf_tool("brush", "Brush", "Terrain brush: paint height, color or tiles (Alt+H)", activate_terrain_brush)
	_add_shelf_tool("shape", "Shape", "Slope Studio: exact-angle ramps, terraces and shapes", open_slope_studio)
	_add_shelf_tool("select", "Sel/Move", "Select and move native objects (Move Obj); Ctrl+LMB or Alt+LMB rotates", func(): _toggle_move_objects(true))
	_add_shelf_tool("place", "Place", "Object Browser: click an asset to arm verified native placement", open_object_browser)
	_add_shelf_tool("path", "Path", "Move AI path points in 2D/3D", func(): _toggle_move_paths(true))
	_add_shelf_tool("water", "Water", "Paint native water coverage and edit layer elevations", toggle_water_edit)
	_add_shelf_tool("nodes", "Nodes", "Procedural Node Graph workspace", open_studio)

	workspace_palettes_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace_palettes_top.size_flags_stretch_ratio = 1.45
	tool_band.add_child(workspace_palettes_top)


func _build_palette_edit_banner(parent: Control) -> void:
	palette_edit_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette_edit_banner.visible = false
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	palette_edit_banner.add_child(row)
	var lbl := Label.new()
	lbl.text = "EDIT PALETTES MODE — Drag '::' to move groups (Top/Left/Right/Bottom), drag buttons to reorder, click 'x' to remove, '+ Add' to insert"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(lbl)
	add_button(row, "+ New Palette", _create_quick_custom_palette, "Create a new custom command palette")
	add_button(row, "Palette Manager", open_palette_manager, "Open full Palette Manager in Attributes")
	add_button(row, "Reset Palettes", _reset_all_palettes, "Restore built-in and custom palettes to defaults")
	add_button(row, "Done", func(): set_palette_edit_mode(false), "Exit Edit Palettes Mode")
	parent.add_child(palette_edit_banner)


func _add_shelf_tool(id: String, label: String, tooltip: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.tooltip_text = tooltip
	button.set_meta("base_tooltip", tooltip)
	button.toggle_mode = true
	button.pressed.connect(action)
	tool_shelf.add_child(button)
	tool_shelf_buttons[id] = button


func sync_tool_shelf() -> void:
	if tool_shelf_buttons.is_empty():
		return
	var active := ""
	match workspace_state.active_tool:
		WorkspaceState.Tool.TERRAIN_BRUSH:
			active = "brush"
		WorkspaceState.Tool.SLOPE:
			active = "shape"
		WorkspaceState.Tool.OBJECT_MOVE:
			active = "select"
		WorkspaceState.Tool.OBJECT_PLACE:
			active = "place"
		WorkspaceState.Tool.PATH_MOVE:
			active = "path"
		WorkspaceState.Tool.WATER_PAINT:
			active = "water"
	if workspace_state.center_mode == WorkspaceState.CenterMode.NODES:
		active = "nodes"
	for id: String in tool_shelf_buttons:
		(tool_shelf_buttons[id] as Button).set_pressed_no_signal(id == active)
	var has_doc := document != null and document.package != null
	var has_objects := has_doc and document.object_count() > 0
	var has_water := has_doc and document.package.water != null
	for id: String in tool_shelf_buttons:
		var button: Button = tool_shelf_buttons[id]
		var base_tip := String(button.get_meta("base_tooltip", button.tooltip_text))
		if not has_doc:
			button.disabled = true
			button.tooltip_text = "Open a map first (Open or New Map) to use this tool."
		elif id == "select" and not has_objects:
			button.disabled = true
			button.tooltip_text = "This map has no objects to select; place one with the Object Browser first."
		elif id == "water" and not has_water:
			button.disabled = true
			button.tooltip_text = "This map has no native .WAT water layer to edit."
		else:
			button.disabled = false
			button.tooltip_text = base_tip


## App-owned favorite folders. Remove edits only this list: there is no filesystem
## delete path here, and OS shell favorites are never claimed or modified.
func _build_favorites_row(parent: Control) -> void:
	favorites_row = HFlowContainer.new()
	favorites_row.name = "FavoriteFolders"
	# Same responsive rule as the tool shelf: wrap instead of clipping.
	favorites_row.add_theme_constant_override("h_separation", 3)
	favorites_row.add_theme_constant_override("v_separation", 3)
	parent.add_child(favorites_row)
	var caption := Label.new()
	caption.text = "Favorites"
	caption.tooltip_text = "App-owned favorite folders. Removing one never deletes the folder or any file; OS shell favorites are separate."
	favorites_row.add_child(caption)
	favorites_option.fit_to_longest_item = false
	favorites_option.clip_text = true
	favorites_option.custom_minimum_size = Vector2(240, 0)
	favorites_option.size_flags_horizontal = Control.SIZE_FILL
	favorites_option.tooltip_text = "Folders this app remembers from opened and saved projects"
	favorites_row.add_child(favorites_option)
	favorites_open_button.text = "Open"
	favorites_open_button.tooltip_text = "Open the map/project picker at the selected favorite folder"
	favorites_open_button.pressed.connect(open_selected_favorite)
	favorites_row.add_child(favorites_open_button)
	favorites_remove_button.text = "Remove"
	favorites_remove_button.tooltip_text = "Remove this folder from the app list only — never deletes the folder"
	favorites_remove_button.pressed.connect(remove_selected_favorite)
	favorites_row.add_child(favorites_remove_button)
	var note := Label.new()
	note.text = "app list · OS favorites untouched"
	note.tooltip_text = "Battlezone Map Mag only controls this list; Windows Explorer favorites are not modified."
	favorites_row.add_child(note)
	refresh_favorites_ui()


func get_favorites() -> Array[String]:
	var raw = settings_get("favorites", "paths", [])
	var result: Array[String] = []
	if raw is Array or raw is PackedStringArray:
		for entry in raw:
			# settings.cfg is user-editable: a null or non-textual entry is
			# skipped instead of aborting the settings read with a cast error.
			if not entry is String:
				continue
			var text := String(entry).strip_edges()
			if not text.is_empty() and not result.has(text):
				result.append(text)
	return result


func settings_get(section: String, key: String, fallback: Variant) -> Variant:
	var store := ConfigFile.new()
	store.load(settings_path)
	return store.get_value(section, key, fallback)


func save_favorites(list: Array[String]) -> void:
	var store := ConfigFile.new()
	store.load(settings_path)
	store.set_value("favorites", "paths", list)
	ConfigValues.save_atomic(store, settings_path)
	refresh_favorites_ui()
	sync_dialog_favorites(open_dialog)
	sync_dialog_favorites(save_dialog)


func sync_dialog_favorites(dialog: FileDialog) -> void:
	if dialog == null or dialog.use_native_dialog:
		return
	var packed := PackedStringArray()
	for p: String in get_favorites():
		packed.append(p)
	dialog.set_favorite_list(packed)


func _find_favorites_header_and_list(node: Node) -> Dictionary:
	if node is Label and String((node as Label).text).to_lower().begins_with("favorites"):
		var hdr := node.get_parent()
		var section := hdr.get_parent() if hdr != null else null
		var fav_list: ItemList = null
		if section != null:
			for sib in section.get_children(true):
				if sib is ItemList:
					fav_list = sib as ItemList
					break
		return {"header": hdr, "list": fav_list}
	for ch in node.get_children(true):
		var found := _find_favorites_header_and_list(ch)
		if not found.is_empty():
			return found
	return {}


func _find_favorite_star_button(node: Node) -> Button:
	if node is Button and String((node as Button).tooltip_text).to_lower().contains("favorite current folder"):
		return node as Button
	for ch in node.get_children(true):
		var found := _find_favorite_star_button(ch)
		if found != null:
			return found
	return null


func _enhance_file_dialog_favorites(dialog: FileDialog) -> void:
	if dialog == null or dialog.use_native_dialog:
		return
	if dialog.has_meta("_bzmag_fav_enhanced"):
		return
	dialog.set_meta("_bzmag_fav_enhanced", true)
	dialog.about_to_popup.connect(func(): sync_dialog_favorites(dialog))
	var star_btn := _find_favorite_star_button(dialog.get_vbox())
	if star_btn != null:
		star_btn.pressed.connect(func():
			var synced: Array[String] = []
			for entry in dialog.get_favorite_list():
				var n := _norm_fav_path(String(entry))
				if not n.is_empty() and not synced.has(n):
					synced.append(n)
			while synced.size() > FAVORITES_MAX:
				synced.pop_front()
			save_favorites(synced), CONNECT_DEFERRED)
	var found := _find_favorites_header_and_list(dialog.get_vbox())
	var hdr: Node = found.get("header", null)
	var fav_list: ItemList = found.get("list", null) as ItemList
	var remove_selected_in_dialog := func() -> void:
		var list_paths := Array(dialog.get_favorite_list())
		var target := ""
		if fav_list != null:
			var sel := fav_list.get_selected_items()
			if not sel.is_empty():
				var idx: int = sel[0]
				if idx >= 0 and idx < list_paths.size():
					target = String(list_paths[idx])
				else:
					target = String(fav_list.get_item_tooltip(idx))
					if target.is_empty():
						target = String(fav_list.get_item_text(idx))
		if target.is_empty():
			target = selected_favorite()
		if target.is_empty():
			return
		var removed := remove_favorite(target)
		if not removed:
			# Also prune directly from Godot's FileDialog list if present there
			var cleaned := PackedStringArray()
			var norm_t := _norm_fav_path(target)
			for entry in dialog.get_favorite_list():
				if _norm_fav_path(String(entry)) != norm_t:
					cleaned.append(String(entry))
			dialog.set_favorite_list(cleaned)
		report("Removed favorite folder '%s' from list. Folder and files on disk untouched." % target)
	if hdr is HBoxContainer:
		var rm_btn := Button.new()
		rm_btn.name = "RemoveFavoriteButton"
		rm_btn.text = "×"
		rm_btn.custom_minimum_size = Vector2(24, 0)
		rm_btn.tooltip_text = "Remove selected favorite from list (never deletes files on disk)"
		rm_btn.pressed.connect(remove_selected_in_dialog)
		(hdr as HBoxContainer).add_child(rm_btn)
	if fav_list != null:
		var ctx := PopupMenu.new()
		ctx.add_item("Remove from Favorites", 1)
		ctx.id_pressed.connect(func(id: int):
			if id == 1:
				remove_selected_in_dialog.call())
		fav_list.add_child(ctx)
		fav_list.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				var item_idx := fav_list.get_item_at_position(ev.position, true)
				if item_idx >= 0:
					fav_list.select(item_idx)
					ctx.position = DisplayServer.mouse_get_position()
					ctx.popup()
					fav_list.accept_event()
			elif ev is InputEventKey and ev.pressed and ev.keycode == KEY_DELETE:
				remove_selected_in_dialog.call()
				fav_list.accept_event())
	sync_dialog_favorites(dialog)


func _norm_fav_path(folder: String) -> String:
	var p := folder.strip_edges().replace("\\", "/")
	while p.ends_with("/") and p.length() > 3:
		p = p.substr(0, p.length() - 1)
	return p


func add_favorite(folder: String) -> bool:
	var path := _norm_fav_path(folder)
	if path.is_empty():
		return false
	var list := get_favorites()
	if list.has(path):
		return false
	list.append(path)
	while list.size() > FAVORITES_MAX:
		list.pop_front()
	save_favorites(list)
	return true


func remove_favorite(folder: String) -> bool:
	var path := _norm_fav_path(folder)
	var list := get_favorites()
	var idx := -1
	for i in list.size():
		if _norm_fav_path(list[i]) == path:
			idx = i
			break
	if idx < 0:
		return false
	list.remove_at(idx)
	save_favorites(list)
	# Explicitly no DirAccess.remove_absolute, no DirAccess.remove, no OS call here.
	return true


func refresh_favorites_ui() -> void:
	if favorites_option == null:
		return
	var list := get_favorites()
	var selected := favorites_option.selected
	favorites_option.clear()
	for path: String in list:
		favorites_option.add_item(path)
		favorites_option.set_item_metadata(favorites_option.item_count - 1, path)
	if favorites_option.item_count > 0:
		favorites_option.select(clampi(selected, 0, favorites_option.item_count - 1))
	favorites_option.disabled = list.is_empty()
	favorites_open_button.disabled = list.is_empty()
	favorites_remove_button.disabled = list.is_empty()


func selected_favorite() -> String:
	if favorites_option == null or favorites_option.selected < 0 or favorites_option.selected >= favorites_option.item_count:
		return ""
	return String(favorites_option.get_item_metadata(favorites_option.selected))


func open_selected_favorite() -> void:
	var path := selected_favorite()
	if path.is_empty():
		return
	if not DirAccess.dir_exists_absolute(path):
		report("Favorite folder no longer exists: %s (the entry stays until you Remove it)." % path)
		return
	open_dialog.current_dir = path
	open_dialog.popup_centered_ratio(0.72)


func remove_selected_favorite() -> void:
	var path := selected_favorite()
	if path.is_empty():
		return
	if remove_favorite(path):
		report("Removed favorite folder '%s' from the app list. The folder and its files were not touched." % path)


func _add_menu(parent: Control, caption: String, items: Array) -> MenuButton:
	var mb := MenuButton.new()
	mb.text = caption
	mb.flat = false
	var pop := mb.get_popup()
	var actions: Array[Callable] = []
	for entry in items:
		var lbl: String = entry[0]
		var cb: Callable = entry[1]
		if lbl == "---":
			pop.add_separator()
		else:
			var id := actions.size()
			actions.append(cb)
			var item_index := pop.item_count
			pop.add_item(lbl, id)
			var requires_doc: bool = entry.size() >= 3 and bool(entry[2])
			if requires_doc:
				_menu_entries.append({"popup": pop, "index": item_index})
	pop.id_pressed.connect(func(id: int):
		if id >= 0 and id < actions.size() and actions[id].is_valid():
			actions[id].call())
	parent.add_child(mb)
	return mb


func _build_left_dock() -> void:
	left_dock.custom_minimum_size.x = 204
	left_dock.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 2)
	left_dock.add_child(left_col)

	left_dock_bar = DockPanelBar.new("scene", "Scene Tree")
	_connect_panel_bar(left_dock_bar)
	left_col.add_child(left_dock_bar)

	left_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_tabs.tab_changed.connect(_on_left_tab_changed)
	left_col.add_child(left_tabs)

	scene_tree.name = "Scene"
	left_tabs.add_child(scene_tree)
	layers_scroll.name = "Layers"
	layers_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layers_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layers_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layers_scroll.add_child(layers_panel)
	left_tabs.add_child(layers_scroll)
	object_browser.name = "Assets"
	left_tabs.add_child(object_browser)
	tools_panel.name = "Tools"
	left_tabs.add_child(tools_panel)
	tools_panel.ensure_built()
	textures_panel.name = "Textures"
	left_tabs.add_child(textures_panel)

	# Bind legacy button references to the docked ToolsPanel buttons so existing
	# callers & filter_toolbar() work seamlessly without modal clutter.
	slope_studio_button = tools_panel.buttons["slope_studio"]
	terrain_tools_button = tools_panel.buttons["shape_terrain"]
	nodes_button = tools_panel.buttons["nodes"]
	environment_button = tools_panel.buttons["environment"]
	object_browser_button = tools_panel.buttons["object_browser"]
	mission_studio_button = tools_panel.buttons["mission_studio"]
	sound_button = tools_panel.buttons["sound_editor"]
	water_edit_button = tools_panel.buttons["water_editor"]
	target_profile_button = tools_panel.buttons["target_profile"]
	new_path_button = tools_panel.buttons["new_path"]
	edit_path_button = tools_panel.buttons["path_inspector"]
	object_label_button = tools_panel.buttons["move_object"]
	recover_button = Button.new()
	recover_button.visible = false
	for aid: String in tools_panel.buttons:
		toolbar_buttons.append(tools_panel.buttons[aid] as Button)


## NS16 E (T-229): discoverable first-run workspace. Shown only while no
## document is loaded; every action is an existing editor callable (no
## second command registry, settings store or palette framework), and the
## panel hides itself as soon as a map opens (see sync_actions call site).
func _build_first_run_panel(colors: Dictionary) -> void:
	var center := CenterContainer.new()
	center.name = "FirstRunPanel"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene_view.add_child(center)
	first_run_panel = PanelContainer.new()
	first_run_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	first_run_panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)
	var title := Label.new()
	title.text = "Battlezone Map Mag"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var hint := Label.new()
	hint.text = "Open a Battlezone map or create a new one to start editing terrain, objects and paths."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 360
	col.add_child(hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	first_run_open_btn = Button.new()
	first_run_open_btn.name = "FirstRunOpen"
	first_run_open_btn.text = "Open Map…"
	first_run_open_btn.tooltip_text = "Open a BZN map or BZMAG project (Ctrl+O)"
	first_run_open_btn.pressed.connect(func(): _show_open_dialog())
	row.add_child(first_run_open_btn)
	first_run_new_btn = Button.new()
	first_run_new_btn.name = "FirstRunNew"
	first_run_new_btn.text = "New Map…"
	first_run_new_btn.tooltip_text = "Create a new native map"
	first_run_new_btn.pressed.connect(open_new_map_wizard)
	row.add_child(first_run_new_btn)
	first_run_recover_btn = Button.new()
	first_run_recover_btn.name = "FirstRunRecover"
	first_run_recover_btn.text = "Recover Autosave…"
	first_run_recover_btn.tooltip_text = "Recover an interrupted autosave snapshot"
	first_run_recover_btn.pressed.connect(recover_autosaves)
	row.add_child(first_run_recover_btn)
	var tools_hint := Label.new()
	tools_hint.text = "Terrain tools: Brush · Shape · Water (top shelf)   Objects: Place · Sel/Move   Layers: left dock   Undo/Redo: Ctrl+Z / Ctrl+Y"
	tools_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tools_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tools_hint)
	center.add_child(first_run_panel)
	_build_workflow_panel(scene_view)


## NS17 Wave F (T-245): the opened-document beginner workflow strip. The
## first-run panel retires once a map opens; this compact strip stays in
## the viewport corner and walks the same task order (sculpt → paint →
## place → attributes → paths → environment/water → layers → playtest)
## through existing editor callables only. Progressive disclosure: one row
## of step buttons, tooltips carry the detail, no modal wizard, no second
## command registry. Undo/redo and recovery stay on their existing
## controls (toolbar + Recover Autosave on the first-run panel).
func _build_workflow_panel(host: Control) -> void:
	workflow_panel = PanelContainer.new()
	workflow_panel.name = "WorkflowPanel"
	workflow_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	workflow_panel.add_child(margin)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 3)
	margin.add_child(col)
	var caption := Label.new()
	caption.text = "Workflow"
	caption.tooltip_text = "Sculpt → Paint → Place → Paths → Environment → Water → Layers → Playtest"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(caption)
	var row := HFlowContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 3)
	col.add_child(row)
	var steps := [
		["sculpt", "Sculpt", "Terrain tools: Brush and Slope Studio (top shelf)", func(): open_slope_studio()],
		["paint", "Paint", "Textures panel: preview/paint native TRN tile textures", func(): toggle_textures()],
		["place", "Place", "Object Browser: place objects on the terrain", func(): open_object_browser()],
		["paths", "Paths", "Path Inspector (top shelf): select, edit and create splines", func(): _focus_path_inspector()],
		["environment", "Environment", "Environment Studio: sky, fog and lighting (SKY)", func(): open_environment_studio()],
		["water", "Water", "Water editor: native WAT paint (terrain water)", func(): toggle_water_edit()],
		["layers", "Layers", "Layers panel (left dock): sculpt, color, shape and shader layers", func(): _focus_layers_panel()],
		["playtest", "Playtest", "Prepare and launch a playtest (existing playtest setup)", func(): show_playtest_setup()],
	]
	for spec in steps:
		var key := String(spec[0])
		var btn := Button.new()
		btn.name = "Workflow" + key.capitalize()
		btn.text = String(spec[1])
		btn.tooltip_text = String(spec[2])
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.pressed.connect(spec[3])
		row.add_child(btn)
		workflow_buttons[key] = btn
	host.add_child(workflow_panel)
	workflow_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	workflow_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	workflow_panel.visible = false


func _sync_workflow_panel() -> void:
	if workflow_panel != null:
		workflow_panel.visible = (document != null and first_run_panel != null and not first_run_panel.visible)


## NS17 Wave F helpers: workflow steps route through the same shelf
## buttons and tools-panel actions the expert UI already uses (no new
## activation paths to keep in sync).
func _focus_path_inspector() -> void:
	if edit_path_button != null:
		edit_path_button.button_pressed = true
		edit_path_button.emit_signal("toggled", true)


func _focus_layers_panel() -> void:
	# Layers live in the left dock zone (registered panel "layers"). The
	# dock layout has no show_panel API; re-docking to the panel's current
	# zone is its public reveal path (it re-parents, selects the tab and
	# refreshes zone visibility) without inventing a second surface.
	if dock_layout != null:
		var zone := dock_layout.panel_zone("layers")
		if not zone.is_empty() and zone != "floating":
			dock_layout.move_panel_to_zone("layers", zone)
			return
	if layers_panel != null:
		layers_panel.visible = true
		layers_panel.grab_focus()


func _sync_first_run_panel() -> void:
	if first_run_panel != null:
		first_run_panel.visible = (document == null)
		if document == null:
			_refresh_recovery_affordance()


func _build_center_workspace(center: VBoxContainer, colors: Dictionary) -> void:
	center.custom_minimum_size.x = 320
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 4)

	# Single compact contextual header bar for the central workspace (wraps cleanly on narrow widths without pushing Right Inspector off-screen)
	var hdr_row := HFlowContainer.new()
	hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.custom_minimum_size.x = 0
	hdr_row.add_theme_constant_override("h_separation", 3)
	hdr_row.add_theme_constant_override("v_separation", 3)
	center.add_child(hdr_row)

	for spec in [
		[WorkspaceState.CenterMode.SPLIT_3D_2D, "3D+2D", "Synchronized 3D and 2D editing"],
		[WorkspaceState.CenterMode.VIEW_3D, "3D", "3D Terrain Viewport only"],
		[WorkspaceState.CenterMode.VIEW_2D, "2D", "2D Top Heightmap only"],
		[WorkspaceState.CenterMode.NODES, "Nodes", "Central Procedural Node Graph workspace"],
		[WorkspaceState.CenterMode.SHADER_GRAPH, "Shader", "Procedural Terrain Shader Graph Studio (Tier B Native TER + Tier A Preview)"],
		[WorkspaceState.CenterMode.NEW_MAP, "New Map", "Embedded Stock/VSR/VRV New Map workspace"],
		[WorkspaceState.CenterMode.SETTINGS, "Settings", "Paths, Wintage themes and layout controls"],
	]:
		var mid: int = spec[0]
		var btn := Button.new()
		btn.text = spec[1]
		btn.tooltip_text = spec[2]
		btn.toggle_mode = true
		btn.pressed.connect(func(): _on_center_mode_button_pressed(mid))
		hdr_row.add_child(btn)
		center_mode_buttons[mid] = btn

	viewport_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_bar.custom_minimum_size.x = 0
	viewport_bar.add_theme_constant_override("h_separation", 3)
	viewport_bar.add_theme_constant_override("v_separation", 3)
	center.add_child(viewport_bar)
	add_camera_toolbar(viewport_bar)

	# Main split 3D + 2D viewports
	views.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	views.size_flags_vertical = Control.SIZE_EXPAND_FILL
	views.dragged.connect(_on_views_split_dragged)
	center.add_child(views)

	top.palette = colors
	scene_view.palette = colors
	top.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	scene_dock_box.custom_minimum_size.x = 180
	scene_dock_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene_dock_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scene_dock_box.size_flags_stretch_ratio = 2.1
	scene_dock_box.add_theme_constant_override("separation", 2)
	views.add_child(scene_dock_box)
	var vp3d_bar := DockPanelBar.new("viewport3d", "3D Viewport")
	_connect_panel_bar(vp3d_bar)
	panel_dock_bars["viewport3d"] = vp3d_bar
	scene_dock_box.add_child(vp3d_bar)
	scene_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scene_dock_box.add_child(scene_view)

	empty_state_hint.text = "No map loaded"
	empty_state_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_state_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty_state_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	empty_state_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	empty_state_hint.add_theme_color_override("font_color", colors["textMuted"])
	scene_view.add_child(empty_state_hint)
	_build_first_run_panel(colors)

	top_dock_box.custom_minimum_size.x = 140
	top_dock_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_dock_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_dock_box.size_flags_stretch_ratio = 1.0
	top_dock_box.add_theme_constant_override("separation", 2)
	views.add_child(top_dock_box)
	top_dock_header.add_theme_constant_override("separation", 3)
	var vp2d_bar := DockPanelBar.new("viewport2d", "2D View")
	_connect_panel_bar(vp2d_bar)
	panel_dock_bars["viewport2d"] = vp2d_bar
	top_dock_header.add_child(vp2d_bar)
	top_dock_picker.fit_to_longest_item = false
	top_dock_picker.clip_text = true
	top_dock_picker.custom_minimum_size.x = 104
	top_dock_picker.tooltip_text = "Dock the 2D Top View in the center, below 3D, under Attributes, or under the Left Dock (single window, no viewport duplication)"
	for spec in [
		[DockLayout.PLACEMENT_2D_CENTER_RIGHT, "Right of 3D"],
		[DockLayout.PLACEMENT_2D_CENTER_BELOW, "Below 3D"],
		[DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES, "Under Attributes"],
		[DockLayout.PLACEMENT_2D_UNDER_LEFT, "Left Bottom"],
	]:
		top_dock_picker.add_item(String(spec[1]))
		top_dock_picker.set_item_metadata(top_dock_picker.item_count - 1, String(spec[0]))
	top_dock_picker.item_selected.connect(func(idx: int):
		if not _applying_layout and idx >= 0 and idx < top_dock_picker.item_count:
			set_2d_dock_placement(String(top_dock_picker.get_item_metadata(idx))))
	top_dock_header.add_child(top_dock_picker)
	top_dock_box.add_child(top_dock_header)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_dock_box.add_child(top)

	for panel in [scene_view, top]:
		panel.mouse_exited.connect(func():
			set_cursor(Vector2(-1, -1))
			if paint_view == panel:
				anchor = Vector2(-1, -1))
		panel.gui_input.connect(view_input.bind(panel))

	# Central Node Graph Workspace (hidden unless CenterMode.NODES)
	studio.hide()
	center.add_child(studio)
	var nodes_bar := DockPanelBar.new("nodes", "Node Graph")
	_connect_panel_bar(nodes_bar)
	panel_dock_bars["nodes"] = nodes_bar
	studio.add_child(nodes_bar)
	studio.move_child(nodes_bar, 0)

	# Central Procedural Terrain Shader Graph Studio (hidden unless CenterMode.SHADER_GRAPH)
	shader_studio.hide()
	center.add_child(shader_studio)
	var shader_bar := DockPanelBar.new("shader", "Shader Graph")
	_connect_panel_bar(shader_bar)
	panel_dock_bars["shader"] = shader_bar
	shader_studio.add_child(shader_bar)
	shader_studio.move_child(shader_bar, 0)

	# Embedded New Map Workspace page (hidden unless CenterMode.NEW_MAP)
	new_map_wizard.hide()
	center.add_child(new_map_wizard)

	# Embedded Settings Workspace page (hidden unless CenterMode.SETTINGS)
	_build_settings_workspace_page()
	playtest_dialog.hide()
	center.add_child(playtest_dialog)


func _build_settings_workspace_page() -> void:
	playtest_dialog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	playtest_dialog.size_flags_vertical = Control.SIZE_EXPAND_FILL
	playtest_dialog.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["top", "bottom", "left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	playtest_dialog.add_child(pad)

	var paths := VBoxContainer.new()
	paths.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paths.add_theme_constant_override("separation", 5)
	pad.add_child(paths)

	add_label(paths, "Workspace, Paths & Playtest")
	add_label(paths, "Battlezone installation folder")
	add_folder_field(paths, game_path, game_picker, "Select the Battlezone installation folder")
	add_label(paths, "VRV source folder (optional 1196 converter and VSR assets)")
	add_folder_field(paths, vrv_path, vrv_picker, "Select the VRV source folder")
	add_label(paths, "Autosave folder (empty keeps default user folder; never the map folder)")
	add_folder_field(paths, autosave_root_field, autosave_picker, "Select the autosave store folder")
	add_label(paths, "Asset profile for this project (optional)")
	var profile_row := HBoxContainer.new()
	paths.add_child(profile_row)
	asset_profile_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	asset_profile_path.editable = false
	profile_row.add_child(asset_profile_path)
	asset_profile_browse = add_button(profile_row, "Browse…", asset_profile_picker.popup_centered_ratio.bind(0.72), "Link a JSON asset profile to this project")
	asset_profile_browse.disabled = true

	engine_editor_mode.text = "Start Playtest in engine editor without mission scripts"
	paths.add_child(engine_editor_mode)

	var theme_lbl := Label.new()
	theme_lbl.text = "Wintage Theme (Golden Default preserved)"
	paths.add_child(theme_lbl)
	for slug in Wintage.theme_slugs():
		theme_select.add_item(Wintage.theme_label(slug))
	theme_select.item_selected.connect(func(idx: int): set_wintage_theme(Wintage.theme_slugs()[idx], compact_check.button_pressed))
	paths.add_child(theme_select)

	var font_row := HBoxContainer.new()
	font_row.add_theme_constant_override("separation", 6)
	paths.add_child(font_row)
	var flbl := Label.new()
	flbl.text = "UI Font Size (px)"
	flbl.custom_minimum_size.x = 120
	font_row.add_child(flbl)
	font_size_field.min_value = 10
	font_size_field.max_value = 24
	font_size_field.step = 1
	font_size_field.value = ui_font_size
	font_size_field.set_unit_suffix("px")
	font_size_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_size_field.value_changed.connect(func(v: float):
		ui_font_size = clampi(int(round(v)), 10, 24)
		set_wintage_theme(theme_slug, ui_compact))
	font_row.add_child(font_size_field)

	compact_check.text = "Compact toolbar & control padding"
	compact_check.toggled.connect(func(on: bool): set_wintage_theme(theme_slug, on))
	paths.add_child(compact_check)

	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 6)
	actions.add_theme_constant_override("v_separation", 4)
	paths.add_child(actions)
	add_button(actions, "Save Settings", save_playtest_setup, "Save game paths, theme and workspace settings")
	add_button(actions, "Find via Steam", func(): find_steam_game(true), "Find Battlezone in your Steam libraries")
	add_button(actions, "Game & Mods Manager", func(): open_target_profile(1), "Discover Stock, VSR, VRV and Workshop mods in Attributes")
	add_button(actions, "Reset Workspace Layout", reset_workspace_layout, "Reset all dock widths, tabs and split ratios to defaults")
	add_button(actions, "Back to Viewport", func(): set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D), "Return to 3D/2D map editing")
	setup_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	paths.add_child(setup_status)


func _build_right_inspector() -> void:
	attributes_inspector.bind_state(workspace_state)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.TERRAIN_BRUSH, brush_panel)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.SLOPE, slope_studio)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.SHAPE, terrain_tools)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.OBJECT, object_attributes)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.OBJECT_BROWSER, object_browser.detail_panel)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.PATH, path_inspector)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.MISSION, mission_studio)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.WATER, water_tools)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.ENVIRONMENT, environment_studio)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.NODE, studio.attributes_panel)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.SOUND, sound_editor)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.PROJECT, target_profile_dialog)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.PALETTE_MANAGER, palette_manager)
	attributes_inspector.register_panel(WorkspaceState.InspectorContext.SHADER_GRAPH, shader_studio.attributes_panel)
	palette_manager.palettes_updated.connect(func():
		command_registry.save_to_file(_palettes_store_path())
		rebuild_custom_palettes())
	palette_manager.status_message.connect(report)


func _build_bottom_bar(parent: Control, colors: Dictionary) -> void:
	bottom_drawer_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_drawer_host.add_theme_constant_override("separation", 2)
	parent.add_child(bottom_drawer_host)
	diagnostics_drawer.custom_minimum_size.y = 88
	diagnostics_drawer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diagnostics_drawer.hide()
	bottom_drawer_host.add_child(diagnostics_drawer)

	var bar := HBoxContainer.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_constant_override("separation", 8)
	parent.add_child(bar)

	# Compact status bar (never forces horizontal overflow at 1120x690)
	title.text = "No map loaded"
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.x = 120
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_stretch_ratio = 0.9
	bar.add_child(title)

	tool_badge.text = "[Terrain Brush]"
	tool_badge.add_theme_color_override("font_color", colors["borderHighlight"])
	bar.add_child(tool_badge)

	coordinates.text = "LMB paint · RMB orbit · MMB pan · Wheel zoom"
	coordinates.add_theme_color_override("font_color", colors["textSecondary"])
	coordinates.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	coordinates.custom_minimum_size.x = 100
	coordinates.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coordinates.size_flags_stretch_ratio = 1.1
	bar.add_child(coordinates)

	status.text = "Ready"
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.custom_minimum_size.x = 100
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.size_flags_stretch_ratio = 1.2
	bar.add_child(status)

	conflict_badge.text = ""
	conflict_badge.add_theme_color_override("font_color", colors["warning"] if colors.has("warning") else colors["borderHighlight"])
	conflict_badge.tooltip_text = "Unresolved external change: reload or accept the disk version to clear"
	bar.add_child(conflict_badge)

	diagnostics_button.text = "Log"
	diagnostics_button.toggle_mode = true
	diagnostics_button.tooltip_text = "Show/hide collapsible Diagnostics & Log drawer (Right-click to undock)"
	diagnostics_button.toggled.connect(func(on: bool):
		workspace_state.set_dock_visibility(workspace_state.left_dock_visible, workspace_state.right_dock_visible, on)
		_save_workspace_layout())
	diagnostics_button.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			float_dock_panel("diagnostics")
			diagnostics_button.accept_event())
	bar.add_child(diagnostics_button)


func _build_allowed_dialogs() -> void:
	setup_dialog(open_dialog, FileDialog.FILE_MODE_OPEN_FILE, ["*.bzn ; Battlezone mission", "*.bzmag ; BZMAG project"])
	open_dialog.file_selected.connect(request_open)
	_build_favorites_row(open_dialog.get_vbox())
	_enhance_file_dialog_favorites(open_dialog)
	setup_dialog(blank_dialog, FileDialog.FILE_MODE_OPEN_FILE, ["*.bzn ; Blank Battlezone mission"])
	blank_dialog.title = "Choose a blank BZN without terrain"
	blank_dialog.file_selected.connect(choose_blank_mission)
	setup_dialog(flat_template_dialog, FileDialog.FILE_MODE_OPEN_FILE, ["*.ter ; Flat terrain template"])
	flat_template_dialog.title = "Choose a flat TER matching the blank map"
	flat_template_dialog.file_selected.connect(choose_flat_template)
	setup_dialog(flat_output_dialog, FileDialog.FILE_MODE_OPEN_DIR, [])
	flat_output_dialog.title = "Choose a parent folder for the new map"
	flat_output_dialog.dir_selected.connect(create_flat_map)
	setup_dialog(save_dialog, FileDialog.FILE_MODE_SAVE_FILE, ["*.bzmag ; BZMAG project"])
	save_dialog.file_selected.connect(save_project)
	save_dialog.canceled.connect(func(): _quit_after_save = false)
	_enhance_file_dialog_favorites(save_dialog)
	setup_dialog(export_dialog, FileDialog.FILE_MODE_OPEN_DIR, [])
	export_dialog.dir_selected.connect(export_package)

	setup_dialog(game_picker, FileDialog.FILE_MODE_OPEN_DIR, [])
	setup_dialog(vrv_picker, FileDialog.FILE_MODE_OPEN_DIR, [])
	setup_dialog(autosave_picker, FileDialog.FILE_MODE_OPEN_DIR, [])
	setup_dialog(asset_profile_picker, FileDialog.FILE_MODE_OPEN_FILE, ["*.json ; Asset profile"])
	asset_profile_picker.title = "Choose a linked asset profile"
	asset_profile_picker.use_native_dialog = true
	asset_profile_picker.file_selected.connect(func(path: String): asset_profile_path.text = path)
	game_picker.use_native_dialog = true
	vrv_picker.use_native_dialog = true

	merge_dialog.applied.connect(_on_merge_applied)
	merge_dialog.focus_sample.connect(focus_merge_sample)
	merge_dialog.plan_changed.connect(_on_merge_plan_changed)
	merge_dialog.region_select_requested.connect(_on_merge_region_select_requested)
	merge_dialog.overlay_reset.connect(_on_merge_overlay_reset)
	merge_dialog.overlay_delta.connect(_on_merge_overlay_delta)
	merge_dialog.overlay_selection.connect(_on_merge_overlay_selection)
	merge_dialog.overlay_settings.connect(_on_merge_overlay_settings)
	merge_dialog.composed_preview.connect(_on_merge_composed_preview)
	merge_dialog.dismissed.connect(_on_merge_dismissed)
	merge_dialog.visibility_changed.connect(func() -> void: dock_layout.refresh_zone_visibility())

	confirmation.title = "Open another map"
	confirmation.dialog_text = "Open another map and discard unsaved edits?"
	confirmation.dialog_autowrap = true
	add_child(confirmation)
	confirmation.confirmed.connect(func():
		if pending_discard_reload:
			var armed_document := pending_discard_document_id
			var armed_state := pending_discard_state
			var armed_revision := pending_discard_revision
			pending_discard_reload = false
			pending_discard_document_id = -1
			pending_discard_state = ""
			pending_discard_revision = -1
			# The answer belongs to the document and the exact editor state that
			# asked. If either changed while the dialog was visible, confirming
			# must not force a reload over work the user never authorized.
			if document == null or document.document_id != armed_document:
				report("Discard and reload cancelled: the open document changed while the confirmation was pending.")
				return
			if armed_state.is_empty() or armed_revision < 0 \
				or document.edit_revision != armed_revision \
				or document.recovery_state_fingerprint(_studio_draft_record()) != armed_state:
				report("Discard and reload cancelled: the document changed while the confirmation was pending. Capture a recovery snapshot and ask again.")
				return
			_reload_from_disk(true)
			return
		var target := pending_path
		if target.is_empty():
			return
		var draft := recovered_draft
		var draft_slot := recovered_draft_slot
		pending_path = ""
		if not open_map(target, draft):
			recovered_draft = draft
			recovered_draft_slot = draft_slot
			return
		recovered_draft = {}
		recovered_draft_slot = ""
	)
	# Cancelling the switch must leave no armed target behind, and the live edit
	# stays exactly as it was: nothing was torn down before this answer arrived.
	confirmation.canceled.connect(func():
		pending_path = ""
		pending_discard_reload = false
		pending_discard_document_id = -1
		pending_discard_state = ""
		pending_discard_revision = -1
	)

	close_confirm_dialog.title = "Unsaved Changes"
	close_confirm_dialog.dialog_text = "You have unsaved changes. Save project before exiting?"
	close_confirm_dialog.ok_button_text = "Save & Exit"
	close_confirm_dialog.add_button("Discard & Exit", false, "discard_exit")
	close_confirm_dialog.dialog_autowrap = true
	add_child(close_confirm_dialog)
	close_confirm_dialog.confirmed.connect(func():
		_quit_after_save = true
		request_save())
	close_confirm_dialog.custom_action.connect(func(act: StringName):
		if String(act) == "discard_exit":
			_quit_after_save = false
			close_confirm_dialog.hide()
			_terminate())
	close_confirm_dialog.canceled.connect(func(): _quit_after_save = false)

	palette_add_dialog.title = "Add Command to Palette"
	palette_add_dialog.min_size = Vector2i(360, 320)
	palette_add_dialog.ok_button_text = "Add Command"
	palette_add_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette_add_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette_add_list.item_activated.connect(func(_idx: int): _commit_palette_add_command())
	palette_add_dialog.add_child(palette_add_list)
	palette_add_dialog.confirmed.connect(_commit_palette_add_command)
	add_child(palette_add_dialog)

	draft_save_dialog.title = "Uncommitted Graph Draft"
	draft_save_dialog.dialog_text = "Procedural graph has uncommitted draft edits. Commit them before saving the .bzmag project?"
	draft_save_dialog.ok_button_text = "Commit Drafts & Save"
	draft_save_dialog.add_button("Save Committed Only", false, "save_committed")
	draft_save_dialog.dialog_autowrap = true
	add_child(draft_save_dialog)
	draft_save_dialog.confirmed.connect(func():
		draft_save_dialog.hide()
		var outcome := _commit_document_drafts()
		if not bool(outcome.get("ok", false)) and _quit_after_save:
			_quit_after_save = false
			report(String(outcome.get("message", "")) + " Exit cancelled: unresolved drafts remain.")
		_open_save_dialog())
	draft_save_dialog.custom_action.connect(func(act: StringName):
		if String(act) == "save_committed":
			if _quit_after_save and (_has_node_studio_draft() or _has_shader_studio_draft()):
				draft_save_dialog.hide()
				_quit_after_save = false
				report("Save & Exit cancelled: commit or discard the uncommitted draft before exiting.")
				return
			draft_save_dialog.hide()
			_open_save_dialog())
	# Cancelling the draft decision cancels the whole Save & Exit attempt: a later
	# manual save must never become a surprise exit.
	draft_save_dialog.canceled.connect(func(): _quit_after_save = false)

	# Two valid but different recovery drafts are never auto-substituted. The
	# user sees both summaries and picks one; cancelling keeps both sources.
	draft_choice_dialog.title = "Two Recovered Node Graph Drafts"
	draft_choice_dialog.min_size = Vector2i(640, 320)
	draft_choice_dialog.dialog_autowrap = true
	draft_choice_dialog.ok_button_text = "Use external autosave draft"
	draft_choice_dialog.cancel_button_text = "Keep both / decide later"
	draft_choice_dialog.add_button("Use recovered project draft", false, "use_recovered")
	add_child(draft_choice_dialog)
	draft_choice_dialog.confirmed.connect(func():
		var candidate: Dictionary = draft_choice_external
		draft_choice_external = {}
		draft_choice_embedded = {}
		_apply_recovered_draft(candidate)
	)
	draft_choice_dialog.custom_action.connect(func(act: StringName):
		if String(act) != "use_recovered":
			return
		var candidate: Dictionary = draft_choice_embedded
		draft_choice_external = {}
		draft_choice_embedded = {}
		draft_choice_dialog.hide()
		_apply_recovered_draft(candidate)
	)
	draft_choice_dialog.canceled.connect(func():
		draft_choice_external = {}
		draft_choice_embedded = {}
		report("Recovery drafts differ: both were preserved. The external autosave is still recoverable and the project artifact keeps its embedded draft.")
	)

	keys_dialog.title = "Editor Hotkeys"
	keys_dialog.dialog_text = "CAMERA\nW/S/A/D  Move the 3D camera — ground-plane pan, Fly in flight mode\nQ/E  Fly down / up (Fly profile only)\nF  Toggle Fly profile\nRMB drag  Orbit (Alt+RMB when RMB=Background paint is on) · MMB drag  Pan · Wheel  Zoom\nInsert  Reset view: top, map centred\nAlt+B  Back: restore the previous camera view\nF11  Fullscreen Viewport toggle\n\nTERRAIN\nLMB  Foreground paint · RMB  Background paint when 'RMB = Background' is checked\nShift+1–6  Brush size\nShift+Q/W/E/R  Square / Circle / Cone / Bell\nShift+Z/X/C/V  Pressure 10 / 20 / 50 / 100%\nShift+A/S/D/F/G  Paint / Spray / Raise / Blend / Pick\nAlt+H  Terrain Brush\n\nGENERAL\nF5  Playtest\nCtrl+O/S/Z/Y/Q  Open / Save Project / Undo / Redo / Exit\n\nMMB over Slider  Houdini Value Ladder\n\nMove Points tool: Drag point · Shift+click append · Delete remove · Esc cancel\nMove Object tool: Drag object · Ctrl+LMB hold/drag smooth rotate (Ctrl+Shift 90° snap) · Ctrl+click (stationary) multi-select · Alt+LMB smooth rotate · Shift+LMB 90° snap rotate · RMB or Esc cancels · [ / ] 15° rotate · Ctrl+D duplicate · Delete remove\n\nInput ownership: while a text or graph field owns the keyboard, camera movement is off."
	add_child(keys_dialog)

	recover_dialog.title = "Recover autosave"
	recover_dialog.min_size = Vector2i(520, 260)
	recover_dialog.ok_button_text = "Open Selected"
	recover_dialog.dialog_autowrap = true
	recover_dialog.add_child(recover_list)
	recover_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	recover_list.tooltip_text = "Rolling autosave slots, oldest first."
	recover_dialog.confirmed.connect(open_recovered_autosave)
	add_child(recover_dialog)


func _wire_workspace_signals() -> void:
	workspace_state.layout_changed.connect(_apply_workspace_layout)
	workspace_state.center_mode_changed.connect(_on_center_mode_changed)
	workspace_state.left_tab_changed.connect(_on_state_left_tab_changed)
	workspace_state.preset_changed.connect(_on_state_preset_changed)
	workspace_state.tool_changed.connect(_on_state_tool_changed)
	workspace_state.inspector_context_changed.connect(_on_state_inspector_changed)
	workspace_state.section_toggled.connect(func(_sid: String, _col: bool):
		if not _applying_layout:
			_save_workspace_layout())

	attributes_inspector.close_requested.connect(func():
		workspace_state.set_dock_visibility(workspace_state.left_dock_visible, false, workspace_state.bottom_log_visible)
		_save_workspace_layout())
	attributes_inspector.float_requested.connect(func(): float_dock_panel("attributes"))
	attributes_inspector.dock_zone_requested.connect(func(z: String): dock_panel_to_zone("attributes", z))
	attributes_inspector.reset_layout_requested.connect(reset_workspace_layout)
	attributes_inspector.drag_started.connect(_on_panel_drag_started)
	attributes_inspector.drag_moved.connect(_on_panel_drag_moved)
	attributes_inspector.drag_ended.connect(_on_panel_drag_ended)

	for zone_host: PaletteDockZone in [workspace_palettes_top, workspace_palettes_left, workspace_palettes_right, workspace_palettes_bottom]:
		zone_host.palette_dropped_in_zone.connect(func(pid: String, dz: String):
			move_any_palette_to_dock(pid, dz))

	dock_layout.layout_mutated.connect(func(msg: String):
		if not _applying_layout:
			_apply_workspace_layout()
			_save_workspace_layout()
			if not msg.is_empty():
				report(msg))

	textures_panel.slot_picked.connect(_on_textures_panel_slot_picked)
	textures_panel.lane_picked.connect(func(lane: int):
		brush_panel.texture_lane.value = lane
		brush_panel.update_buttons()
		textures_panel.sync_brush_state(int(brush_panel.texture_slot.value), int(brush_panel.bg_texture_slot.value), lane))
	textures_panel.load_textures_requested.connect(func():
		if document != null:
			texture_button.set_pressed_no_signal(true)
			toggle_textures())
	textures_panel.slot_texture_changed.connect(func(_slot: int, _fname: String):
		_on_document_tile_textures_changed())
	textures_panel.status_message.connect(report)

	tools_panel.tool_action_triggered.connect(_on_tool_panel_action)
	scene_tree.item_selected_kind.connect(_on_scene_tree_selected)
	scene_tree.item_activated_kind.connect(_on_scene_tree_activated)
	scene_tree.objects_selected.connect(func(views: Array[int]): select_object_views(views))
	scene_tree.visibility_toggled.connect(_on_scene_visibility_toggled)

	layers_panel.layer_selected.connect(_on_layers_panel_selected)
	layers_panel.edit_graph_requested.connect(_on_layers_edit_graph)
	layers_panel.preview_requested.connect(func():
		if document != null:
			_prepare_node_studio(layers_panel.selected_index)
			studio.preview())
	layers_panel.bake_requested.connect(func():
		if document != null and document.has_preview():
			studio.bake())
	layers_panel.layers_mutated.connect(func(msg: String):
		sync_actions()
		report(msg))
	layers_panel.sculpt_preview_requested.connect(func():
		if document != null and document.sculpt_preview():
			workspace_state.active_preview_owner = "sculpt"
			layers_panel.refresh()
			report("Sculpt preview composed from %d layer(s). Native TER untouched until Bake." % document.sculpt_layers.size()))
	layers_panel.color_layers_mutated.connect(func(msg: String): report(msg); sync_actions())
	layers_panel.mask_actions_applied.connect(func(_domain: String, msg: String):
		report(msg)
		sync_actions()
		scene_tree.request_rebuild())
	layers_panel.mask_rect_clear_requested.connect(clear_mask_selection)
	layers_panel.mask_rect_invert_requested.connect(invert_mask_selection)
	layers_panel.mask_selection_status.connect(func(msg: String): report(msg))
	layers_panel.mask_rect_select_requested.connect(func():
		activate_terrain_brush()
		set_mask_select_tool(true)
		report("Mask Rect Select: drag a rectangle in either viewport, then paint with a Mask brush."))
	layers_panel.mask_grayscale_toggled.connect(func(domain: String):
		# Gray View repaints the 2D surface (stage 5: the frame-rate tail
		# that used to do this sleeps when idle). Wake one housekeeping
		# pass so the repaint lands this frame, not at the next idle tick.
		set_process(true)
		_sync_workspace_preview_owner()
		layers_panel.refresh()
		report("Grayscale Mask View %s." % (domain if not domain.is_empty() else "off")))
	layers_panel.sculpt_bake_requested.connect(func():
		if document != null and document.bake_sculpt_layers():
			workspace_state.active_preview_owner = ""
			layers_panel.refresh()
			report("Baked sculpt layers into native terrain (one undo step)."))
	layers_panel.edit_shader_requested.connect(func(uid: int):
		open_shader_studio(uid))
	layers_panel.shader_layers_mutated.connect(func(msg: String):
		scene_tree.request_rebuild()
		sync_actions()
		report(msg))
	shader_studio.updated.connect(func(msg: String):
		layers_panel.refresh()
		scene_tree.request_rebuild()
		sync_actions()
		report(msg))
	shader_studio.shader_layers_changed.connect(func():
		layers_panel.refresh()
		scene_tree.request_rebuild()
		sync_actions())
	shader_studio.preview_state_changed.connect(func(active: bool):
		if active:
			workspace_state.set_preview_owner("shader")
		elif workspace_state.active_preview_owner == "shader":
			workspace_state.set_preview_owner("")
		sync_actions())
	shader_studio.viewport_requested.connect(func():
		set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D))

	brush_panel.brush_changed.connect(update_brush_cursor)
	brush_panel.rmb_background_changed.connect(func(on: bool):
		var store := ConfigFile.new()
		store.load(settings_path)
		store.set_value("ui", "rmb_background_paint", on)
		ConfigValues.save_atomic(store, settings_path)
		set_cursor(cursor)
		report("BZCC RMB Background paint ON (Alt+RMB orbits)." if on else "RMB orbits 3D camera."))
	new_map_wizard.map_created.connect(_on_wizard_map_created)
	new_map_wizard.cancel_requested.connect(func(): set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D))
	target_profile_dialog.profile_applied.connect(func(msg: String): sync_actions(); scene_tree.request_rebuild(); report(msg))
	target_profile_dialog.mods_changed.connect(_on_mods_settings_changed)
	path_inspector.path_created.connect(select_created_path)
	path_inspector.path_removed.connect(func(label_str: String): scene_tree.request_rebuild(); report("Removed path %s." % label_str))
	path_inspector.path_updated.connect(func(_idx: int): scene_tree.request_rebuild(); sync_actions())
	mission_studio.paths_selection_changed.connect(set_extra_path_selection)
	mission_studio.path_focused.connect(select_created_path)
	mission_studio.snap_toggled.connect(func(on: bool): snap_path_drag = on)
	mission_studio.status_message.connect(report)
	studio.updated.connect(func(value: String): layers_panel.refresh(studio.selected); scene_tree.request_rebuild(); sync_actions(); report(value))
	studio.preview_display.connect(show_graph_preview)
	studio.preview_state_changed.connect(func(on: bool):
		if on:
			workspace_state.set_preview_owner("node")
		elif workspace_state.active_preview_owner == "node":
			workspace_state.set_preview_owner("")
		sync_actions())
	studio.draft_state_changed.connect(func(has_draft: bool, has_conflict: bool, detail: String):
		layers_panel.set_draft_status(has_draft, has_conflict, detail)
		sync_actions())
	studio.layers_changed.connect(func(sel: int):
		layers_panel.refresh(sel)
		scene_tree.request_rebuild())
	studio.viewport_requested.connect(func(): set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D))
	terrain_tools.updated.connect(func(value: String): sync_actions(); scene_tree.request_rebuild(); report(value))
	terrain_tools.live_changed.connect(func(on: bool):
		var store := ConfigFile.new()
		store.load(settings_path)
		store.set_value("ui", "terrain_shape_live", on)
		ConfigValues.save_atomic(store, settings_path))
	terrain_tools.preview_state_changed.connect(func(on: bool):
		if on:
			workspace_state.set_preview_owner("shape")
		elif workspace_state.active_preview_owner == "shape":
			workspace_state.set_preview_owner("")
		sync_actions())
	slope_studio.updated.connect(func(value: String): sync_actions(); scene_tree.request_rebuild(); report(value))
	slope_studio.preview_state_changed.connect(func(on: bool):
		if on:
			workspace_state.set_preview_owner("slope")
		elif workspace_state.active_preview_owner == "slope":
			workspace_state.set_preview_owner("")
		sync_actions())
	slope_studio.canceled.connect(func():
		if workspace_state.active_preview_owner == "slope":
			workspace_state.set_preview_owner("")
		sync_actions()
		report("Slope Studio preview cancelled."))
	slope_studio.live_changed.connect(func(on: bool):
		var store := ConfigFile.new()
		store.load(settings_path)
		store.set_value("ui", "slope_live", on)
		ConfigValues.save_atomic(store, settings_path))
	environment_studio.updated.connect(func(value: String):
		sync_actions()
		scene_tree.request_rebuild()
		report(value)
		if environment_studio.preview_check.button_pressed and document != null:
			scene_view.apply_environment_preview(document.effective_environment(), true))
	environment_studio.preview_toggled.connect(func(on: bool):
		if document != null:
			scene_view.apply_environment_preview(document.effective_environment(), on))
	# Live fog preview: the panel debounces the sliders and this applies the current
	# control values. An invalid range keeps the last valid fog on screen and the
	# panel's inline status carries the exact refusal message.
	environment_studio.preview_changed.connect(func():
		if document != null and environment_studio.preview_check.button_pressed:
			scene_view.apply_environment_preview(environment_studio.preview_environment(), true))
	sound_editor.updated.connect(func(value: String): sync_actions(); scene_tree.request_rebuild(); report(value))
	sound_editor.sound_point_selected.connect(select_object_view)
	object_browser.place_requested.connect(start_place_object)
	object_browser.place_at_cursor_requested.connect(place_object_at_cursor)
	object_browser.status_message.connect(report)
	object_browser.entry_selected.connect(func(_entry: Dictionary):
		if workspace_state.left_tab == WorkspaceState.LeftTab.ASSETS:
			workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT_BROWSER))
	object_browser.place_on_select_changed.connect(func(on: bool):
		var store := ConfigFile.new()
		store.load(settings_path)
		store.set_value("ui", "place_on_select", on)
		ConfigValues.save_atomic(store, settings_path))
	object_browser.view_mode_changed.connect(func(mode: String):
		var store := ConfigFile.new()
		store.load(settings_path)
		store.set_value("ui", "browser_view_mode", mode)
		ConfigValues.save_atomic(store, settings_path))
	object_attributes.name_resolver = object_browser.human_name_for_odf
	object_attributes.odf_inspector = object_browser.inspect_odf_properties
	object_attributes.updated.connect(func(msg: String):
		scene_tree.request_rebuild()
		sync_actions()
		report(msg))
	object_attributes.focus_requested.connect(focus_object_view)
	object_attributes.group_selection_requested.connect(func(views: Array[int]):
		if document == null or views.is_empty():
			return
		var valid: Array[int] = []
		for v in views:
			if document.valid_view_object(v):
				valid.append(v)
		if valid.is_empty():
			return
		object_tool.set_selection(valid, valid[valid.size() - 1])
		workspace_state.select_objects(valid, valid[valid.size() - 1])
		workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT)
		object_attributes.refresh_selection(document, valid)
		scene_tree.select_objects(valid)
		report("Selected %d object(s) from the logical group." % valid.size()))
	object_attributes.sound_edit_requested.connect(func(v: int):
		select_object_view(v)
		open_sound_editor())
	object_attributes.select_team_requested.connect(func(team_id: int):
		var matched := scene_tree.select_all_on_team(team_id)
		select_object_views(matched)
		report("Selected %d object(s) on Team %d." % [matched.size(), team_id]))
	object_attributes.select_class_requested.connect(func(odf: String):
		var matched := scene_tree.select_matching_class(odf)
		select_object_views(matched)
		report("Selected %d object(s) of class %s." % [matched.size(), odf]))
	object_attributes.selection_cleared.connect(func():
		object_tool.set_selection()
		workspace_state.select_objects()
		scene_tree.request_rebuild()
		sync_actions())
	water_tools.updated.connect(func(value: String): sync_actions(); scene_tree.request_rebuild(); report(value))
	water_tools.painting_changed.connect(update_water_painting)
	water_tools.appearance_changed.connect(scene_view.apply_water_appearance)


func _on_tool_panel_action(action_id: String) -> void:
	match action_id:
		"terrain_brush":
			activate_terrain_brush()
		"slope_studio":
			open_slope_studio()
		"shape_terrain":
			open_terrain_tools()
		"nodes":
			open_studio()
		"move_object":
			_toggle_move_objects(true)
		"object_browser":
			open_object_browser()
		"sound_editor":
			open_sound_editor()
		"move_path":
			_toggle_move_paths(true)
		"path_inspector":
			inspect_path()
		"new_path":
			start_new_path()
		"mission_studio":
			open_mission_studio()
		"water_editor":
			toggle_water_edit()
		"environment":
			open_environment_studio()
		"target_profile":
			open_target_profile(0)
		"new_map":
			open_new_map_wizard()
		"settings":
			show_playtest_setup()


func _on_scene_tree_selected(kind: String, index: int) -> void:
	if document == null:
		return
	match kind:
		"terrain", "terrain_channel":
			if index >= 0 and index <= 2:
				brush_panel.surface.select(index)
				brush_panel.update_buttons()
			workspace_state.set_inspector_context(WorkspaceState.InspectorContext.TERRAIN_BRUSH)
		"layers", "layer":
			if index >= 0 and index < document.layers.size():
				workspace_state.select_layer(index)
				layers_panel.refresh(index)
				if studio.document == document:
					studio.load_layer(index)
			workspace_state.set_inspector_context(WorkspaceState.InspectorContext.NODE)
		"object":
			if document.valid_view_object(index):
				select_object_view(index)
				object_attributes.refresh(document, index)
				workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT)
		"objects_group":
			workspace_state.set_left_tab(WorkspaceState.LeftTab.ASSETS, true)
			open_object_browser()
		"object_logical_group":
			var views := document.object_group_members(index)
			if not views.is_empty():
				select_object_views(views)
		"sculpt_layer", "sculpt_layers":
			workspace_state.set_left_tab(WorkspaceState.LeftTab.LAYERS, true)
			var sc_idx := document.sculpt_index_by_uid(index)
			if sc_idx >= 0:
				document.set_active_sculpt_layer(sc_idx)
			layers_panel.refresh()
		"color_layer", "color_layers":
			workspace_state.set_left_tab(WorkspaceState.LeftTab.LAYERS, true)
			var cl_idx := document.color_index_by_uid(index)
			if cl_idx >= 0:
				document.set_active_color_layer(cl_idx)
			layers_panel.refresh()
		"shape_layer", "shape_layers":
			open_slope_studio()
		"shader_layer", "shader_layers":
			open_shader_studio(index if kind == "shader_layer" else -1)
		"path":
			select_created_path(index)
			path_inspector.show_path(document, index)
			workspace_state.set_inspector_context(WorkspaceState.InspectorContext.PATH)
		"mission":
			mission_studio.begin(document, _world_anchor())
			workspace_state.set_inspector_context(WorkspaceState.InspectorContext.MISSION)
		"water":
			_water_begin()
			workspace_state.set_inspector_context(WorkspaceState.InspectorContext.WATER)
		"environment":
			environment_studio.begin(document, scene_view.env_preview_enabled)
			workspace_state.set_inspector_context(WorkspaceState.InspectorContext.ENVIRONMENT)
		"project":
			target_profile_dialog.begin(document, mod_registry, game_path.text.strip_edges(), vrv_path.text.strip_edges(), default_new_mod_profile, 0)
			workspace_state.set_inspector_context(WorkspaceState.InspectorContext.PROJECT)


func _on_scene_tree_activated(kind: String, index: int) -> void:
	if document == null:
		return
	match kind:
		"object":
			focus_object_view(index)
		"path":
			focus_path_index(index)
		"layer", "layers":
			_on_layers_edit_graph(maxi(0, index))
		"shader_layer", "shader_layers":
			open_shader_studio(index if kind == "shader_layer" else -1)
		"shape_layer", "shape_layers":
			open_slope_studio()
		"object_logical_group":
			var views := document.object_group_members(index)
			if not views.is_empty():
				select_object_views(views)
				focus_object_view(views[0])
		"terrain", "terrain_channel":
			set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
			focus_terrain()
		"environment":
			open_environment_studio()
		"water":
			toggle_water_edit()


func _on_scene_visibility_toggled(channel: String, on: bool) -> void:
	workspace_state.set_editor_visibility(channel, on)
	match channel:
		"objects":
			if objects_button != null:
				objects_button.set_pressed_no_signal(on)
				toggle_objects()
		"paths":
			if document != null:
				if on:
					draw_path(document.path_at(path_index_for_item(path_list.selected)))
				else:
					top.path_overlay = {}
					top.extra_paths.clear()
					top.queue_redraw()
					scene_view.extra_paths.clear()
					scene_view.show_path({})
		"water":
			if water_button != null and document != null and document.package.water != null:
				water_button.set_pressed_no_signal(on)
				toggle_water()


func _on_layers_panel_selected(index: int) -> void:
	workspace_state.select_layer(index)
	if document != null:
		if studio.document != document:
			_prepare_node_studio(index)
		else:
			studio.load_layer(index)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.NODE)


func _on_layers_edit_graph(index: int) -> void:
	if document == null:
		return
	_prepare_node_studio(index)
	set_center_mode(WorkspaceState.CenterMode.NODES)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.NODE, true)


func _prepare_node_studio(layer_idx: int = -1) -> void:
	if document == null:
		return
	clear_incompatible_preview("node")
	var terrain := document.package.terrain
	var target := last_cursor if last_cursor.x >= 0 else Vector2(terrain.dimensions) * 0.5
	studio.document_generation = _document_open_generation
	studio.begin(document, Vector2i(target.round()), layer_idx)


func _on_center_mode_button_pressed(mode_id: int) -> void:
	if mode_id == WorkspaceState.CenterMode.NODES:
		open_studio()
	elif mode_id == WorkspaceState.CenterMode.SHADER_GRAPH:
		open_shader_studio(-1)
	elif mode_id == WorkspaceState.CenterMode.NEW_MAP:
		open_new_map_wizard()
	elif mode_id == WorkspaceState.CenterMode.SETTINGS:
		show_playtest_setup()
	else:
		set_center_mode(mode_id)


func set_center_mode(mode_id: int) -> void:
	cancel_all_slider_gestures()
	workspace_state.set_center_mode(mode_id)


func _on_center_mode_changed(mode_id: int) -> void:
	if merge_region_select_tool or merge_region_selecting:
		cancel_merge_region_selection()
	var is_vp := mode_id in [WorkspaceState.CenterMode.SPLIT_3D_2D, WorkspaceState.CenterMode.VIEW_3D, WorkspaceState.CenterMode.VIEW_2D]
	views.visible = is_vp
	viewport_bar.visible = is_vp
	scene_dock_box.visible = dock_layout.is_panel_floating("viewport3d") or (mode_id in [WorkspaceState.CenterMode.SPLIT_3D_2D, WorkspaceState.CenterMode.VIEW_3D])
	var show_2d := mode_id in [WorkspaceState.CenterMode.SPLIT_3D_2D, WorkspaceState.CenterMode.VIEW_2D]
	if mode_id == WorkspaceState.CenterMode.VIEW_2D and not dock_layout.is_panel_floating("viewport2d"):
		# 2D-only center mode keeps 2D full-center while preserving the dock preference for SPLIT_3D_2D
		if top_dock_box.get_parent() != views:
			if top_dock_box.get_parent() != null:
				top_dock_box.get_parent().remove_child(top_dock_box)
			views.add_child(top_dock_box)
		top_dock_box.visible = true
		right_bottom_host.visible = DockLayout._has_visible_child(right_bottom_host)
		left_bottom_host.visible = DockLayout._has_visible_child(left_bottom_host)
	else:
		dock_layout.apply_2d_host(top_dock_box, views, right_bottom_host, left_bottom_host, show_2d)
	studio.visible = dock_layout.is_panel_floating("nodes") or (mode_id == WorkspaceState.CenterMode.NODES)
	shader_studio.visible = dock_layout.is_panel_floating("shader") or (mode_id == WorkspaceState.CenterMode.SHADER_GRAPH)
	new_map_wizard.visible = (mode_id == WorkspaceState.CenterMode.NEW_MAP)
	playtest_dialog.visible = (mode_id == WorkspaceState.CenterMode.SETTINGS)
	for mid_v in center_mode_buttons:
		var mid := int(mid_v)
		(center_mode_buttons[mid] as Button).set_pressed_no_signal(mid == mode_id)
	_apply_views_split_offset()
	sync_actions()


func _sync_left_dock_bar() -> void:
	if left_dock_bar == null or left_tabs.get_tab_count() == 0:
		return
	var ctrl: Control = left_tabs.get_current_tab_control()
	var pid := "scene"
	var ptitle := "Scene Tree"
	if ctrl == scene_tree:
		pid = "scene"
		ptitle = "Scene Tree"
	elif ctrl == layers_scroll:
		pid = "layers"
		ptitle = "Layers"
	elif ctrl == object_browser:
		pid = "assets"
		ptitle = "Object Browser"
	elif ctrl == tools_panel:
		pid = "tools"
		ptitle = "Tools"
	elif ctrl == textures_panel:
		pid = "textures"
		ptitle = "Textures (0–15)"
	else:
		for candidate_pid: String in dock_layout.panel_order:
			var rec: Dictionary = dock_layout.panels[candidate_pid]
			if rec["control"] == ctrl:
				pid = candidate_pid
				ptitle = String(rec["title"])
				break
	left_dock_bar.panel_id = pid
	left_dock_bar.set_title_text(ptitle)


func _on_left_tab_changed(tab_idx: int) -> void:
	if _applying_layout:
		return
	workspace_state.set_left_tab(tab_idx, false)
	_sync_left_dock_bar()
	var cur := left_tabs.get_tab_control(tab_idx) if tab_idx >= 0 and tab_idx < left_tabs.get_tab_count() else null
	if cur == object_browser and document != null:
		_ensure_game_dir_discovered()
		var game := game_path.text.strip_edges()
		var vrv := vrv_path.text.strip_edges()
		object_browser.begin(document, mod_registry, game, vrv, asset_adapter())
		workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT_BROWSER)
	elif cur == layers_scroll and document != null:
		layers_panel.refresh()
	elif cur == textures_panel and document != null:
		_populate_available_textures()
		textures_panel.refresh()
	_save_workspace_layout()


func _on_state_left_tab_changed(tab_idx: int) -> void:
	if left_tabs.current_tab != tab_idx and tab_idx >= 0 and tab_idx < left_tabs.get_tab_count():
		_applying_layout = true
		left_tabs.current_tab = tab_idx
		_applying_layout = false
	_sync_left_dock_bar()


func open_textures_panel() -> void:
	if not _require_document("open the Terrain Textures panel"):
		return
	if not dock_layout.is_panel_floating("textures"):
		var t_idx := left_tabs.get_tab_idx_from_control(textures_panel)
		if t_idx >= 0:
			workspace_state.set_left_tab(t_idx, true)
			left_tabs.current_tab = t_idx
	if document != null:
		_populate_available_textures()
		textures_panel.bind_document(document, textures_panel._slot_images)
		textures_panel.sync_brush_state(int(brush_panel.texture_slot.value), int(brush_panel.bg_texture_slot.value), int(brush_panel.texture_lane.value))
	_sync_left_dock_bar()


func _on_textures_panel_slot_picked(slot: int, background: bool) -> void:
	if document == null:
		return
	brush_panel.surface.select(2)
	if background:
		brush_panel.bg_texture_slot.value = slot
	else:
		brush_panel.texture_slot.value = slot
	brush_panel.update_buttons()
	activate_terrain_brush()
	textures_panel.sync_brush_state(int(brush_panel.texture_slot.value), int(brush_panel.bg_texture_slot.value), int(brush_panel.texture_lane.value))
	if not texture_button.button_pressed and FileAccess.file_exists(asset_adapter()) and valid_game(game_path.text.strip_edges()):
		if not (object_thread != null and object_thread.is_started()):
			texture_button.set_pressed_no_signal(true)
			toggle_textures()
	report("Tile Paint: %s slot #%02d (Lane %d)." % ["BG (RMB)" if background else "FG (LMB)", slot, int(brush_panel.texture_lane.value)])


func _populate_available_textures() -> void:
	if document == null or not textures_panel._available_textures.is_empty():
		return
	var game := game_path.text.strip_edges()
	if not valid_game(game):
		return
	var env := mod_registry.resolve_content_environment(document, game, vrv_path.text.strip_edges())
	var assets := NativeAssets.new()
	assets.index_game(game, String(env["mapFolder"]), env["linkedFolders"] + env["modAssetRoots"], String(env["modProfile"]))
	var avail: Array[String] = []
	for k in assets.index.keys():
		var name_l := String(k)
		if name_l.ends_with(".dds") or name_l.ends_with(".tga"):
			avail.append(name_l)
	textures_panel.set_available_textures(avail)


func _on_document_tile_textures_changed() -> void:
	if document == null:
		return
	textures_panel.refresh()
	call_deferred("start_tile_thumbnails")
	scene_view.tile_material = null
	if texture_button.button_pressed and not (object_thread != null and object_thread.is_started()):
		start_asset_scan("textures", texture_button)
	sync_actions()


func _on_preset_dropdown_selected(idx: int) -> void:
	if _applying_layout or idx < 0:
		return
	var pid := int(preset_select.get_item_metadata(idx))
	apply_workspace_preset(pid)


func apply_workspace_preset(preset_id: int) -> void:
	workspace_state.apply_preset(preset_id)
	if preset_id == WorkspaceState.LayoutPreset.NODES and document != null:
		_prepare_node_studio(layers_panel.selected_index)
	elif preset_id == WorkspaceState.LayoutPreset.SCULPTING and document != null:
		slope_studio.begin(document, _world_anchor(), true)
	elif preset_id == WorkspaceState.LayoutPreset.MISSION and document != null:
		mission_studio.begin(document, _world_anchor())
	elif preset_id == WorkspaceState.LayoutPreset.OBJECT_PLACEMENT and document != null:
		object_browser.begin(document, mod_registry, game_path.text.strip_edges(), vrv_path.text.strip_edges())
		object_attributes.refresh(document, object_tool.selected)
	_save_workspace_layout()


func _on_state_preset_changed(preset_id: int) -> void:
	if merge_region_select_tool or merge_region_selecting:
		cancel_merge_region_selection()
	_applying_layout = true
	for i in preset_select.item_count:
		if int(preset_select.get_item_metadata(i)) == preset_id:
			preset_select.select(i)
			break
	_applying_layout = false


func _on_state_tool_changed(tool_id: int) -> void:
	if merge_region_select_tool or merge_region_selecting:
		cancel_merge_region_selection()
	_update_tool_badge()
	var action_map := {
		WorkspaceState.Tool.TERRAIN_BRUSH: "terrain_brush",
		WorkspaceState.Tool.SLOPE: "slope_studio",
		WorkspaceState.Tool.SHAPE: "shape_terrain",
		WorkspaceState.Tool.OBJECT_MOVE: "move_object",
		WorkspaceState.Tool.OBJECT_PLACE: "object_browser",
		WorkspaceState.Tool.PATH_MOVE: "move_path",
		WorkspaceState.Tool.WATER_PAINT: "water_editor",
	}
	tools_panel.set_active_action(String(action_map.get(tool_id, "")))


func _on_state_inspector_changed(ctx: int) -> void:
	if ctx == WorkspaceState.InspectorContext.ENVIRONMENT:
		tools_panel.set_active_action("environment")
	elif ctx == WorkspaceState.InspectorContext.MISSION:
		tools_panel.set_active_action("mission_studio")
	elif ctx == WorkspaceState.InspectorContext.SOUND:
		tools_panel.set_active_action("sound_editor")
	elif ctx == WorkspaceState.InspectorContext.PROJECT:
		tools_panel.set_active_action("target_profile")


func _update_tool_badge() -> void:
	var tname := String(WorkspaceState.TOOL_LABELS.get(workspace_state.active_tool, "Ready"))
	var prev_str := " · PREVIEW ACTIVE" if document != null and document.has_preview() else ""
	var selection := ""
	if document != null and document.mask_selection_enabled and document.mask_selection_rect.has_area():
		selection = " · MASK " + ("EXCLUDE RECT" if document.mask_selection_inverted else "INCLUDE RECT")
	tool_badge.text = "[%s%s%s]" % [tname, prev_str, selection]


func toggle_left_dock() -> void:
	workspace_state.set_dock_visibility(not workspace_state.left_dock_visible, workspace_state.right_dock_visible, workspace_state.bottom_log_visible)
	_save_workspace_layout()


func toggle_right_dock() -> void:
	workspace_state.set_dock_visibility(workspace_state.left_dock_visible, not workspace_state.right_dock_visible, workspace_state.bottom_log_visible)
	_save_workspace_layout()


func toggle_diagnostics_drawer() -> void:
	workspace_state.set_dock_visibility(workspace_state.left_dock_visible, workspace_state.right_dock_visible, not workspace_state.bottom_log_visible)
	_save_workspace_layout()


func toggle_fullscreen_viewport() -> void:
	if workspace_state.active_preset == WorkspaceState.LayoutPreset.FULLSCREEN:
		workspace_state.exit_fullscreen()
	else:
		workspace_state.apply_preset(WorkspaceState.LayoutPreset.FULLSCREEN)
	_save_workspace_layout()


func toggle_views_vertical() -> void:
	if dock_layout.placement_2d == DockLayout.PLACEMENT_2D_CENTER_BELOW:
		set_2d_dock_placement(DockLayout.PLACEMENT_2D_CENTER_RIGHT)
	else:
		set_2d_dock_placement(DockLayout.PLACEMENT_2D_CENTER_BELOW)


func set_2d_dock_placement(mode: String) -> void:
	if not dock_layout.set_2d_placement(mode):
		return
	workspace_state.stack_2d_below = (mode == DockLayout.PLACEMENT_2D_CENTER_BELOW)
	if mode == DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES and not workspace_state.right_dock_visible:
		workspace_state.right_dock_visible = true
	elif mode == DockLayout.PLACEMENT_2D_UNDER_LEFT and not workspace_state.left_dock_visible:
		workspace_state.left_dock_visible = true
	_apply_workspace_layout()
	# An explicit dock action makes the docked view the active tab: the
	# generalized right/left bottom hosts are tab stacks, and a hidden new tab
	# would make the requested docking look like it vanished.
	var dock_parent := top_dock_box.get_parent()
	if dock_parent is TabContainer:
		var tab_index := (dock_parent as TabContainer).get_tab_idx_from_control(top_dock_box)
		if tab_index >= 0:
			(dock_parent as TabContainer).current_tab = tab_index
	_save_workspace_layout()
	report("2D Top View docked: %s." % DockLayout.placement_label(mode))


func open_palette_manager() -> void:
	palette_manager.refresh()
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.PALETTE_MANAGER, true)


func _palettes_store_path() -> String:
	return settings_path.get_base_dir().path_join("palettes.json")


func _select_brush_surface(idx: int) -> void:
	if document == null:
		return
	brush_panel.surface.select(idx)
	brush_panel.update_buttons()
	activate_terrain_brush()
	sync_actions()


func _select_brush_mode(mode_idx: int) -> void:
	if document == null:
		return
	brush_panel.set_mode(mode_idx)
	activate_terrain_brush()
	sync_actions()


func _register_editor_commands() -> void:
	var has_doc := func() -> bool: return document != null
	var has_obj := func() -> bool: return document != null and document.object_count() > 0
	var has_wat := func() -> bool: return document != null and document.package != null and document.package.water != null
	command_registry.register_command("file.open", "Open", "File", "Open a BZN map or BZMAG project", func(): _show_open_dialog(), "Ctrl+O")
	command_registry.register_command("file.new", "New Map", "File", "Create a new native map", open_new_map_wizard)
	command_registry.register_command("file.save", "Save", "File", "Save .bzmag project snapshot", request_save, "Ctrl+S", has_doc)
	command_registry.register_command("file.export", "Export", "File", "Export and verify native map folder", request_export, "", has_doc)
	command_registry.register_command("file.playtest", "Playtest", "File", "Launch BZCC with current edits", playtest, "F5", has_doc)
	command_registry.register_command("edit.undo", "Undo", "Edit", "Undo last edit", Callable(self, "_ui_undo"), "Ctrl+Z", func() -> bool: return document != null and not document.undo_stack.is_empty())
	command_registry.register_command("edit.redo", "Redo", "Edit", "Redo last edit", Callable(self, "_ui_redo"), "Ctrl+Y", func() -> bool: return document != null and not document.redo_stack.is_empty())
	command_registry.register_command("terrain.brush", "Brush", "Terrain", "Terrain Brush (height/color/tile)", activate_terrain_brush, "Alt+H", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH)
	command_registry.register_command("brush.surface_height", "Height", "Brush", "Paint terrain Height surface directly", _select_brush_surface.bind(0), "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.surface.selected == 0)
	command_registry.register_command("brush.surface_color", "Color", "Brush", "Paint terrain Vertex Color surface directly", _select_brush_surface.bind(1), "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.surface.selected == 1)
	command_registry.register_command("brush.surface_tile", "Tile", "Brush", "Paint terrain Texture Tiles (0–15) directly", _select_brush_surface.bind(2), "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.surface.selected == 2)
	command_registry.register_command("brush.surface_blend", "Blend Coverage", "Brush", "Paint native texture blending coverage (lanes 1–3, 0–255) directly", _select_brush_surface.bind(3), "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.surface.selected == 3)
	command_registry.register_command("brush.mode_raise", "Raise", "Brush", "Raise terrain height (Shift+D)", _select_brush_mode.bind(BrushPanel.Mode.RAISE), "Shift+D", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.mode == BrushPanel.Mode.RAISE)
	command_registry.register_command("brush.mode_lower", "Lower", "Brush", "Lower terrain height", _select_brush_mode.bind(BrushPanel.Mode.LOWER), "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.mode == BrushPanel.Mode.LOWER)
	command_registry.register_command("brush.mode_blend", "Blend", "Brush", "Smooth / blend terrain (Shift+F)", _select_brush_mode.bind(BrushPanel.Mode.BLEND), "Shift+F", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.mode == BrushPanel.Mode.BLEND)
	command_registry.register_command("brush.mode_paint", "Paint", "Brush", "Paint exact height/color/tile value (Shift+A)", _select_brush_mode.bind(BrushPanel.Mode.PAINT), "Shift+A", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.mode == BrushPanel.Mode.PAINT)
	command_registry.register_command("brush.mode_pick", "Pick", "Brush", "Sample height from terrain (Shift+G)", _select_brush_mode.bind(BrushPanel.Mode.PICK), "Shift+G", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.TERRAIN_BRUSH and brush_panel.mode == BrushPanel.Mode.PICK)
	command_registry.register_command("terrain.textures", "Tiles 0-15", "Terrain", "Open 16-slot native TRN Textures & Tile Painting panel", open_textures_panel, "", has_doc, func() -> bool: return textures_panel.is_visible_in_tree())
	command_registry.register_command("terrain.slope", "Slope Studio", "Terrain", "Slope Studio shapes & layers", open_slope_studio, "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.SLOPE)
	command_registry.register_command("terrain.shape", "Shape Terrain", "Terrain", "Slope plane, mirror & VRV shape tools", open_terrain_tools, "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.SHAPE)
	command_registry.register_command("terrain.nodes", "Node Studio", "Terrain", "Open procedural Node Graph workspace", open_studio, "", has_doc, func() -> bool: return workspace_state.center_mode == WorkspaceState.CenterMode.NODES)
	command_registry.register_command("terrain.shader", "Shader", "Terrain", "Open Procedural Terrain Shader Graph Studio", func(): open_shader_studio(-1), "", has_doc, func() -> bool: return workspace_state.center_mode == WorkspaceState.CenterMode.SHADER_GRAPH)
	command_registry.register_command("objects.move", "Move Object", "Objects", "Select, move & rotate native objects", func(): _toggle_move_objects(true), "", has_obj, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.OBJECT_MOVE)
	command_registry.register_command("objects.browser", "Object Browser", "Objects", "Browse & place mod objects", open_object_browser, "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.OBJECT_PLACE)
	command_registry.register_command("objects.floor", "Floor", "Objects", "Snap selected object(s) onto terrain surface", func(): object_attributes.place_to_floor(), "", func() -> bool: return document != null and object_tool.selected >= 0)
	command_registry.register_command("objects.sound", "Sound Point", "Objects", "Edit VRV sound points", open_sound_editor, "", has_obj)
	command_registry.register_command("paths.move", "Move Path", "Paths", "Drag AI path points", func(): _toggle_move_paths(true), "", has_doc, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.PATH_MOVE)
	command_registry.register_command("paths.mission", "Mission Studio", "Paths", "Mission profiles & AI path tools", open_mission_studio, "", has_doc)
	command_registry.register_command("world.water", "Water Editor", "World", "Paint native WAT coverage & height", toggle_water_edit, "", has_wat, func() -> bool: return workspace_state.active_tool == WorkspaceState.Tool.WATER_PAINT)
	command_registry.register_command("world.environment", "Env", "World", "Sky, fog & lighting studio", open_environment_studio, "", has_doc)
	command_registry.register_command("camera.wire", "Wireframe", "Camera", "Toggle terrain wireframe mesh", func(): show_wire(not scene_view.wire_enabled), "", has_doc, func() -> bool: return scene_view.wire_enabled)
	command_registry.register_command("camera.top", "Top View", "Camera", "Orthographic top camera", view_top, "Insert", has_doc)
	command_registry.register_command("camera.rts", "RTS Camera", "Camera", "RTS ground-pan camera profile", apply_camera_profile.bind("rts"), "", has_doc, func() -> bool: return camera_profile == "rts")
	command_registry.register_command("camera.orbit", "Orbit Camera", "Camera", "Perspective orbit camera profile", apply_camera_profile.bind("orbit"), "", has_doc, func() -> bool: return camera_profile == "orbit")
	command_registry.register_command("camera.fly", "Fly Camera", "Camera", "Free-flight camera", func(): fly_button.set_pressed_no_signal(not fly_button.button_pressed); toggle_fly(), "F", has_doc, func() -> bool: return scene_view.fly)
	command_registry.register_command("camera.focus", "Focus", "Camera", "Focus camera on selection or cursor", focus_terrain, "", has_doc)
	command_registry.register_command("camera.back", "Back View", "Camera", "Restore previous camera view", back_view, "Alt+B", func() -> bool: return not view_history.is_empty())
	command_registry.register_command("view.2d_under_attr", "2D Under Attributes", "View", "Dock 2D Top View under Attributes Inspector", func(): set_2d_dock_placement(DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES))
	command_registry.register_command("view.2d_center", "2D Right of 3D", "View", "Dock 2D Top View beside 3D viewport", func(): set_2d_dock_placement(DockLayout.PLACEMENT_2D_CENTER_RIGHT))
	command_registry.register_command("view.fullscreen", "Fullscreen Viewport", "View", "Toggle fullscreen viewport", toggle_fullscreen_viewport, "F11")
	command_registry.register_command("workspace.edit_palettes", "Edit Palettes", "Workspace", "Toggle Cinema 4D Edit Palettes Mode", func(): set_palette_edit_mode(not palette_edit_mode), "", Callable(), func() -> bool: return palette_edit_mode)
	command_registry.register_command("workspace.palettes", "Palette Manager", "Workspace", "Customize Cinema 4D-style tool palettes", open_palette_manager)
	command_registry.register_command("workspace.reset", "Reset Layout", "Workspace", "Reset dock layout to Default", reset_workspace_layout)


func _connect_palette_strip(strip: PaletteStrip) -> void:
	strip.edit_mode_toggled.connect(set_palette_edit_mode)
	strip.palette_moved_to_dock.connect(func(pid: String, dz: String): move_any_palette_to_dock(pid, dz))
	strip.palette_layout_changed.connect(func(pid: String, lm: String):
		if command_registry.set_any_palette_style(pid, "", lm):
			command_registry.save_to_file(_palettes_store_path())
			rebuild_custom_palettes()
			palette_manager.refresh())
	strip.palette_size_changed.connect(func(pid: String, sm: String):
		if command_registry.set_any_palette_style(pid, "", "", sm):
			command_registry.save_to_file(_palettes_store_path())
			rebuild_custom_palettes()
			palette_manager.refresh())
	strip.palette_add_command_requested.connect(_open_palette_add_dialog)
	strip.palette_remove_command_requested.connect(func(pid: String, slot_idx: int):
		if command_registry.remove_command_from_any_palette(pid, slot_idx):
			command_registry.save_to_file(_palettes_store_path())
			rebuild_custom_palettes()
			palette_manager.refresh())
	strip.palette_reorder_command_requested.connect(func(spid: String, sslot: int, dpid: String, dslot: int):
		if command_registry.move_command_across_palettes(spid, sslot, dpid, dslot):
			command_registry.save_to_file(_palettes_store_path())
			rebuild_custom_palettes()
			palette_manager.refresh())
	strip.palette_group_reordered.connect(func(spid: String, dpid: String):
		if command_registry.reorder_palette_group(spid, dpid):
			command_registry.save_to_file(_palettes_store_path())
			rebuild_custom_palettes()
			palette_manager.refresh())
	strip.palette_new_requested.connect(_create_quick_custom_palette)
	strip.palette_delete_requested.connect(func(pid: String):
		if command_registry.delete_palette(pid):
			command_registry.save_to_file(_palettes_store_path())
			rebuild_custom_palettes()
			palette_manager.refresh())
	strip.palette_manager_requested.connect(open_palette_manager)
	strip.palette_reset_requested.connect(_reset_all_palettes)


func set_palette_edit_mode(enabled: bool) -> void:
	palette_edit_mode = enabled
	palette_edit_btn.set_pressed_no_signal(enabled)
	palette_edit_banner.visible = enabled
	var colors := Wintage.palette(theme_slug)
	for z: PaletteDockZone in [workspace_palettes_top, workspace_palettes_left, workspace_palettes_right, workspace_palettes_bottom]:
		z.set_edit_mode(enabled, colors)
	rebuild_custom_palettes()
	report("Edit Palettes Mode ON: drag '::' to move strips, drag buttons to reorder, click 'x' or '+ Add'." if enabled else "Edit Palettes Mode OFF.")


func move_any_palette_to_dock(palette_id: String, dock_zone: String) -> bool:
	if not command_registry.set_any_palette_style(palette_id, dock_zone):
		return false
	command_registry.save_to_file(_palettes_store_path())
	rebuild_custom_palettes()
	palette_manager.refresh()
	report("Moved palette '%s' to %s." % [palette_id, dock_zone])
	return true


func _create_quick_custom_palette() -> void:
	var idx := command_registry.palettes.size() + 1
	var pid := command_registry.create_palette("Custom %d" % idx, "top", "row", "compact")
	if not pid.is_empty():
		command_registry.add_command_to_palette(pid, "camera.wire")
		command_registry.save_to_file(_palettes_store_path())
		rebuild_custom_palettes()
		palette_manager.refresh()
		report("Created custom palette 'Custom %d'. Right-click or use Edit UI to add commands." % idx)


func _reset_all_palettes() -> void:
	command_registry.reset_to_defaults()
	command_registry.save_to_file(_palettes_store_path())
	rebuild_custom_palettes()
	palette_manager.refresh()
	report("Restored all workspace and custom palettes to defaults.")


func _open_palette_add_dialog(palette_id: String) -> void:
	_palette_add_target_id = palette_id
	palette_add_list.clear()
	for rec: Dictionary in command_registry.all_commands():
		var sc := String(rec.get("shortcut", ""))
		var txt := "[%s] %s%s" % [String(rec["category"]), String(rec["label"]), (" (%s)" % sc) if not sc.is_empty() else ""]
		var idx := palette_add_list.add_item(txt)
		palette_add_list.set_item_metadata(idx, String(rec["id"]))
	if palette_add_list.item_count > 0:
		palette_add_list.select(0)
	Wintage.popup_fit(palette_add_dialog, 380, 320)


func _commit_palette_add_command() -> void:
	if _palette_add_target_id.is_empty():
		return
	var sel := palette_add_list.get_selected_items()
	if sel.is_empty():
		return
	var cid := String(palette_add_list.get_item_metadata(sel[0]))
	if command_registry.add_command_to_any_palette(_palette_add_target_id, cid):
		command_registry.save_to_file(_palettes_store_path())
		rebuild_custom_palettes()
		palette_manager.refresh()
		palette_add_dialog.hide()


func _close_floating_palette_windows() -> void:
	for pid_v in floating_palette_windows.keys():
		var w: Window = floating_palette_windows[pid_v]
		if is_instance_valid(w):
			if w.get_parent() != null:
				w.get_parent().remove_child(w)
			w.queue_free()
	floating_palette_windows.clear()


func _spawn_floating_palette_window(pal: Dictionary, strip: PaletteStrip) -> void:
	var pid := String(pal.get("id", "custom"))
	var win := Window.new()
	win.title = String(pal.get("name", "Palette")) + " — Palette"
	win.unresizable = false
	win.min_size = Vector2i(180, 72)
	win.size = Vector2i(320, 96)
	win.position = Vector2i(160 + floating_palette_windows.size() * 28, 120 + floating_palette_windows.size() * 28)
	win.theme = theme
	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win.add_child(frame)
	frame.add_child(strip)
	win.close_requested.connect(func(): move_any_palette_to_dock(pid, "top"))
	add_child(win)
	win.show()
	win.focus_entered.connect(_on_child_window_focus_changed.bind(true))
	win.focus_exited.connect(_on_child_window_focus_changed.bind(false))
	floating_palette_windows[pid] = win


func rebuild_custom_palettes() -> void:
	custom_palette_buttons.clear()
	workspace_palette_buttons.clear()
	_close_floating_palette_windows()
	var colors := Wintage.palette(theme_slug)
	for host: Control in [custom_palettes_top, custom_palettes_left, custom_palettes_right, custom_palettes_bottom]:
		for child in host.get_children():
			host.remove_child(child)
			child.queue_free()
	for z: PaletteDockZone in [workspace_palettes_top, workspace_palettes_left, workspace_palettes_right, workspace_palettes_bottom]:
		z.clear_strips()
		z.set_edit_mode(palette_edit_mode, colors)

	var ws_host_map := {
		"top": workspace_palettes_top,
		"left": workspace_palettes_left,
		"right": workspace_palettes_right,
		"bottom": workspace_palettes_bottom,
	}
	for pal: Dictionary in command_registry.workspace_palettes:
		if not bool(pal.get("visible", true)):
			continue
		var dock_zone := String(pal.get("dock", "top"))
		var strip := PaletteStrip.new()
		var btns := strip.build(command_registry, pal, palette_edit_mode, true, colors)
		_connect_palette_strip(strip)
		if dock_zone == "float":
			_spawn_floating_palette_window(pal, strip)
		else:
			var zone: PaletteDockZone = ws_host_map.get(dock_zone, workspace_palettes_top)
			zone.add_strip(strip)
		workspace_palette_buttons.append_array(btns)

	var host_map := {
		"top": custom_palettes_top,
		"left": custom_palettes_left,
		"right": custom_palettes_right,
		"bottom": custom_palettes_bottom,
	}
	for pal: Dictionary in command_registry.palettes:
		if not bool(pal.get("visible", true)):
			continue
		var dock_zone := String(pal.get("dock", "top"))
		var strip := PaletteStrip.new()
		var btns := strip.build(command_registry, pal, palette_edit_mode, false, colors)
		_connect_palette_strip(strip)
		if dock_zone == "float":
			_spawn_floating_palette_window(pal, strip)
		else:
			var host: Control = host_map.get(dock_zone, custom_palettes_top)
			host.add_child(strip)
		custom_palette_buttons.append_array(btns)
	for host: Control in [custom_palettes_top, custom_palettes_left, custom_palettes_right, custom_palettes_bottom]:
		host.visible = host.get_child_count() > 0


func sync_custom_palettes() -> void:
	for btn_list in [custom_palette_buttons, workspace_palette_buttons]:
		for btn: Button in btn_list:
			if not is_instance_valid(btn):
				continue
			var cid := String(btn.get_meta("command_id", ""))
			if not command_registry.has_command(cid):
				btn.disabled = true
				continue
			btn.disabled = (not palette_edit_mode) and (not command_registry.is_command_enabled(cid))
			if btn.toggle_mode:
				btn.set_pressed_no_signal(command_registry.is_command_active(cid))


func _connect_panel_bar(bar: DockPanelBar) -> void:
	bar.float_requested.connect(float_dock_panel)
	bar.dock_zone_requested.connect(dock_panel_to_zone)
	bar.reset_layout_requested.connect(reset_workspace_layout)
	bar.drag_started.connect(_on_panel_drag_started)
	bar.drag_moved.connect(_on_panel_drag_moved)
	bar.drag_ended.connect(_on_panel_drag_ended)


func float_dock_panel(panel_id: String) -> bool:
	var win := dock_layout.float_panel(panel_id, self, theme)
	if win == null:
		return false
	_apply_workspace_layout()
	_sync_left_dock_bar()
	_save_workspace_layout()
	return true


func redock_dock_panel(panel_id: String, target_zone: String = "") -> bool:
	var ok := dock_layout.redock_panel(panel_id, target_zone)
	if ok:
		_apply_workspace_layout()
		_sync_left_dock_bar()
		_save_workspace_layout()
	return ok


func dock_panel_to_zone(panel_id: String, zone_id: String) -> bool:
	if zone_id == DockLayout.ZONE_FLOATING:
		return float_dock_panel(panel_id)
	var ok := dock_layout.move_panel_to_zone(panel_id, zone_id)
	if ok:
		if zone_id in [DockLayout.ZONE_RIGHT_TOP, DockLayout.ZONE_RIGHT_BOTTOM]:
			workspace_state.right_dock_visible = true
		elif zone_id in [DockLayout.ZONE_LEFT_TOP, DockLayout.ZONE_LEFT_BOTTOM]:
			workspace_state.left_dock_visible = true
		elif zone_id == DockLayout.ZONE_BOTTOM:
			workspace_state.bottom_log_visible = true
		_apply_workspace_layout()
		_sync_left_dock_bar()
		_save_workspace_layout()
	return ok


func _build_magnetic_drop_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var origin := global_position
	var sz := size if size.x >= 320.0 else Vector2(1280.0, 720.0)
	var left_r := left_dock.get_global_rect() if left_dock.visible and left_dock.size.x > 20.0 else Rect2(origin + Vector2(6, 76), Vector2(210, sz.y * 0.5))
	var right_r := attributes_inspector.get_global_rect() if attributes_inspector.visible and attributes_inspector.size.x > 20.0 else Rect2(origin + Vector2(sz.x - 240, 76), Vector2(230, sz.y * 0.5))
	var center_r := views.get_global_rect() if views.visible and views.size.x > 40.0 else Rect2(origin + Vector2(224, 76), Vector2(maxf(320.0, sz.x - 470.0), sz.y - 160.0))
	left_r.position -= origin
	right_r.position -= origin
	center_r.position -= origin
	# The bottom drawer band stays exclusive: an overlapping center rectangle made
	# the Bottom zone unreachable by drag whenever the 3D view reached the band.
	center_r.size.y = maxf(120.0, center_r.size.y - 90.0)
	out.append({"zone": DockLayout.ZONE_LEFT_TOP, "label": "Left Dock (Tab)", "rect": Rect2(left_r.position, Vector2(left_r.size.x, left_r.size.y * 0.62)), "mode": "tab"})
	out.append({"zone": DockLayout.ZONE_LEFT_BOTTOM, "label": "Left Bottom (Split / Tab)", "rect": Rect2(left_r.position + Vector2(0, left_r.size.y * 0.64), Vector2(left_r.size.x, maxf(100.0, sz.y - (left_r.position.y + left_r.size.y * 0.64) - 80.0))), "mode": "dock"})
	out.append({"zone": DockLayout.ZONE_CENTER_PRIMARY, "label": "Center Primary", "rect": Rect2(center_r.position, Vector2(center_r.size.x * 0.55, center_r.size.y)), "mode": "dock"})
	out.append({"zone": DockLayout.ZONE_CENTER_SECONDARY, "label": "Center Secondary", "rect": Rect2(center_r.position + Vector2(center_r.size.x * 0.56, 0), Vector2(center_r.size.x * 0.44, center_r.size.y)), "mode": "dock"})
	out.append({"zone": DockLayout.ZONE_RIGHT_TOP, "label": "Right Top", "rect": Rect2(right_r.position, Vector2(right_r.size.x, right_r.size.y * 0.62)), "mode": "dock"})
	out.append({"zone": DockLayout.ZONE_RIGHT_BOTTOM, "label": "Right Bottom (Split / Tab)", "rect": Rect2(right_r.position + Vector2(0, right_r.size.y * 0.64), Vector2(right_r.size.x, maxf(100.0, sz.y - (right_r.position.y + right_r.size.y * 0.64) - 80.0))), "mode": "dock"})
	out.append({"zone": DockLayout.ZONE_BOTTOM, "label": "Bottom Drawer", "rect": Rect2(Vector2(6, sz.y - 84), Vector2(sz.x - 12, 76)), "mode": "dock"})
	return out


func _on_panel_drag_started(panel_id: String, panel_title: String, global_pos: Vector2) -> void:
	_dragging_panel_id = panel_id
	dock_drop_overlay.palette = Wintage.palette(theme_slug)
	dock_drop_overlay.begin_drag(panel_title, _build_magnetic_drop_targets())
	dock_drop_overlay.update_pointer(global_pos)


func _on_panel_drag_moved(_panel_id: String, global_pos: Vector2) -> void:
	if dock_drop_overlay.active:
		dock_drop_overlay.update_pointer(global_pos)


func _on_panel_drag_ended(panel_id: String, global_pos: Vector2) -> void:
	if not dock_drop_overlay.active:
		return
	var target: Dictionary = dock_drop_overlay.update_pointer(global_pos)
	dock_drop_overlay.end_drag()
	_dragging_panel_id = ""
	var z := String(target.get("zone", DockLayout.ZONE_FLOATING))
	if z == DockLayout.ZONE_FLOATING or z.is_empty():
		float_dock_panel(panel_id)
	else:
		dock_panel_to_zone(panel_id, z)


func _bind_all_collapsible_sections(root_node: Node = self) -> void:
	if root_node is CollapsibleSection:
		(root_node as CollapsibleSection).bind_workspace_state(workspace_state)
	for child in root_node.get_children():
		_bind_all_collapsible_sections(child)


func reset_workspace_layout() -> void:
	cancel_all_slider_gestures()
	dock_layout.reset_to_default()
	workspace_state.reset_layout(get_viewport_rect().size)
	_apply_workspace_layout()
	_sync_left_dock_bar()
	_save_workspace_layout()
	report("Workspace layout reset to Default.")


func _on_editor_resized() -> void:
	workspace_state.clamp_to_viewport(get_viewport_rect().size)
	_apply_workspace_layout()


func _apply_workspace_layout() -> void:
	_applying_layout = true
	var vp_sz := get_viewport_rect().size
	if vp_sz.x < 320.0:
		vp_sz = Vector2(1280, 720)
	workspace_state.clamp_to_viewport(vp_sz)
	left_dock.visible = workspace_state.left_dock_visible and left_tabs.get_tab_count() > 0
	var show_left_2d := dock_layout.placement_2d == DockLayout.PLACEMENT_2D_UNDER_LEFT and workspace_state.center_mode == WorkspaceState.CenterMode.SPLIT_3D_2D and not dock_layout.is_panel_floating("viewport2d")
	var has_left_bottom := show_left_2d or DockLayout._has_visible_child(left_bottom_host)
	left_bottom_host.visible = has_left_bottom
	left_vsplit.visible = left_dock.visible or has_left_bottom or workspace_palettes_left.visible or custom_palettes_left.visible
	var attr_floating := dock_layout.is_panel_floating("attributes")
	attributes_inspector.visible = true if attr_floating else workspace_state.right_dock_visible
	var show_right_2d := dock_layout.placement_2d == DockLayout.PLACEMENT_2D_UNDER_ATTRIBUTES and workspace_state.center_mode == WorkspaceState.CenterMode.SPLIT_3D_2D and not dock_layout.is_panel_floating("viewport2d")
	var has_right_bottom := show_right_2d or DockLayout._has_visible_child(right_bottom_host)
	right_bottom_host.visible = has_right_bottom
	right_vsplit.visible = (workspace_state.right_dock_visible and not attr_floating) or has_right_bottom or workspace_palettes_right.visible or custom_palettes_right.visible
	diagnostics_drawer.visible = true if dock_layout.is_panel_floating("diagnostics") else workspace_state.bottom_log_visible
	bottom_drawer_host.visible = DockLayout._has_visible_child(bottom_drawer_host)
	diagnostics_button.set_pressed_no_signal(workspace_state.bottom_log_visible or dock_layout.is_panel_floating("diagnostics"))
	if left_tabs.current_tab != workspace_state.left_tab and workspace_state.left_tab < left_tabs.get_tab_count():
		left_tabs.current_tab = workspace_state.left_tab
	if left_vsplit.visible:
		left_vsplit.custom_minimum_size.x = 180
		left_dock.custom_minimum_size.x = 180
		left_split.split_offset = maxi(0, workspace_state.left_dock_width - 180)
	if right_vsplit.visible:
		right_vsplit.custom_minimum_size.x = 228
		attributes_inspector.custom_minimum_size.x = 228
		right_split.split_offset = -maxi(0, workspace_state.right_dock_width - 228)
		right_split.dragger_visibility = SplitContainer.DRAGGER_VISIBLE
	var est_center_w := vp_sz.x - (float(workspace_state.left_dock_width) if left_vsplit.visible else 0.0) - (float(workspace_state.right_dock_width) if right_vsplit.visible else 0.0) - 24.0
	views.vertical = (dock_layout.placement_2d == DockLayout.PLACEMENT_2D_CENTER_BELOW) or workspace_state.stack_2d_below or est_center_w < 360.0
	for i in top_dock_picker.item_count:
		if String(top_dock_picker.get_item_metadata(i)) == dock_layout.placement_2d:
			top_dock_picker.select(i)
			break
	_on_center_mode_changed(workspace_state.center_mode)
	_on_state_preset_changed(workspace_state.active_preset)
	_applying_layout = false


func _apply_views_split_offset() -> void:
	if workspace_state.center_mode != WorkspaceState.CenterMode.SPLIT_3D_2D:
		return
	var r := clampf(workspace_state.viewport_split_ratio, 0.25, 0.85)
	scene_dock_box.size_flags_stretch_ratio = r / maxf(0.15, 1.0 - r)
	top_dock_box.size_flags_stretch_ratio = 1.0


func _on_left_split_dragged(_offset: int) -> void:
	if _applying_layout or not left_dock.visible:
		return
	workspace_state.left_dock_width = clampi(int(round(left_dock.size.x)), 168, 420)
	_save_workspace_layout()


func _on_right_split_dragged(_offset: int) -> void:
	if _applying_layout or not attributes_inspector.visible:
		return
	workspace_state.right_dock_width = clampi(int(round(attributes_inspector.size.x)), 224, 520)
	_save_workspace_layout()


func _on_views_split_dragged(_offset: int) -> void:
	if _applying_layout or workspace_state.center_mode != WorkspaceState.CenterMode.SPLIT_3D_2D:
		return
	var primary_span := scene_dock_box.size.y if views.vertical else scene_dock_box.size.x
	var secondary_span := top_dock_box.size.y if views.vertical else top_dock_box.size.x
	var total := maxf(1.0, primary_span + secondary_span)
	workspace_state.viewport_split_ratio = clampf(primary_span / total, 0.25, 0.85)
	_save_workspace_layout()


func _floating_layout_snapshot() -> Dictionary:
	var out := {}
	for pid_v in dock_layout.floating_windows:
		var win: Window = dock_layout.floating_windows[pid_v]
		if is_instance_valid(win) and win.visible:
			out[String(pid_v)] = [win.position.x, win.position.y, win.size.x, win.size.y]
	return out


func _track_floating_layout_geometry() -> void:
	# Window has no move/resize signal in the engine API; poll at a bounded
	# cadence and persist once the user stops dragging (debounce 350 ms).
	if dock_layout.floating_windows.is_empty():
		_floating_layout_last.clear()
		_floating_layout_dirty_since_ms = 0
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _floating_layout_last_sample_ms < 250:
		return
	_floating_layout_last_sample_ms = now_ms
	var snap := _floating_layout_snapshot()
	if snap == _floating_layout_last:
		_floating_layout_dirty_since_ms = 0
		return
	if _floating_layout_dirty_since_ms == 0:
		_floating_layout_dirty_since_ms = now_ms
		return
	if now_ms - _floating_layout_dirty_since_ms >= 350:
		_save_workspace_layout()


func _save_workspace_layout() -> void:
	var settings := ConfigFile.new()
	settings.load(settings_path)
	workspace_state.save_to_config(settings)
	dock_layout.save_to_config(settings)
	ConfigValues.save_atomic(settings, settings_path)
	_floating_layout_last = _floating_layout_snapshot()
	_floating_layout_dirty_since_ms = 0


func clear_active_preview(announce_msg: String = "") -> void:
	if not _require_document("cancel a preview"):
		return
	# Cancel restores the 2D surface this same frame (stage 5 wakeup, same
	# class as the Gray toggle): the gray-exit repaint lives in the idle
	# housekeeping pass, so wake one pass instead of waiting for the tick.
	set_process(true)
	cancel_all_slider_gestures()
	if slope_studio.is_preview_active():
		slope_studio.clear_preview()
	elif slope_studio.live_timer != null:
		slope_studio.live_timer.stop()
	if terrain_tools.live_timer != null:
		terrain_tools.live_timer.stop()
	if terrain_tools.document == document and (workspace_state.active_preview_owner == "shape" or terrain_tools.is_preview_active()):
		terrain_tools.clear_preview()
	if studio.document == document and (workspace_state.active_preview_owner == "node" or studio.draft_state == NodeStudio.DraftState.PREVIEW or studio.worker.is_started()):
		studio.clear_preview_only()
	if shader_studio._live_timer != null:
		shader_studio._live_timer.stop()
	shader_studio.cancel_pending_eval()
	# Cancel applies to the logical preview context, not only to populated
	# preview buffers: Gray View owns the visualization with empty dictionaries.
	var gray_active := document.mask_grayscale_domain() != ""
	if document.has_active_preview_context():
		document.clear_preview()
	if gray_active:
		layers_panel.set_mask_grayscale_active("")
	show_graph_preview(-1)
	workspace_state.set_preview_owner("")
	if not announce_msg.is_empty():
		report(announce_msg)
	sync_actions()


func clear_incompatible_preview(next_owner: String) -> void:
	if document == null:
		return
	var live_sculpt := document.sculpt_stroke_active and document.has_preview()
	var live_color := document.color_stroke_active and document.has_preview()
	var active_preview := document.has_active_preview_context() or (studio.document == document and studio.worker.is_started())
	if not active_preview:
		return
	if (live_sculpt or live_color) and next_owner == "brush":
		return
	# The document preview itself knows its true owner even when the workspace
	# mirror has drifted: a compatible next owner must never clear it.
	if (workspace_state.active_preview_owner == next_owner or document.preview_owner == next_owner) \
			and not next_owner.is_empty():
		return
	clear_active_preview()


func _world_anchor() -> Vector2:
	if document == null:
		return Vector2.ZERO
	var terrain := document.package.terrain
	var target := last_cursor if last_cursor.x >= 0 else Vector2(terrain.dimensions) * 0.5
	var world := scene_view.point_world(target)
	return Vector2(world.x, world.z)


func add_label(parent: Node, caption: String) -> void:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)


func add_button(parent: Node, caption: String, action: Callable, tip: String, key := KEY_NONE) -> Button:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = tip
	button.pressed.connect(action)
	if key != KEY_NONE:
		var event := InputEventKey.new()
		event.keycode = key
		event.ctrl_pressed = true
		button.shortcut = Shortcut.new()
		button.shortcut.events = [event]
	parent.add_child(button)
	return button


func add_camera_toolbar(parent: Control) -> void:
	solid_button = add_button(parent, "Solid", show_wire.bind(false), "Solid terrain view")
	wire_button = add_button(parent, "Wire", show_wire.bind(true), "Wireframe terrain mesh")
	for button in [solid_button, wire_button]:
		button.toggle_mode = true
	show_wire(false)
	wire_grid_option.fit_to_longest_item = false
	wire_grid_option.clip_text = true
	wire_grid_option.custom_minimum_size = Vector2(76, 0)
	wire_grid_option.tooltip_text = "Static terrain wireframe grid density (stays fixed across zoom unless Auto is chosen)"
	for spec in [
		[1, "Grid 2m"],
		[2, "Grid 4m"],
		[4, "Grid 8m"],
		[8, "Grid 16m"],
		[16, "Grid 32m"],
		[32, "Grid 64m"],
		[0, "Grid Auto"],
	]:
		wire_grid_option.add_item(String(spec[1]))
		wire_grid_option.set_item_metadata(wire_grid_option.item_count - 1, int(spec[0]))
	wire_grid_option.select(2) # 8m default static grid
	wire_grid_option.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < wire_grid_option.item_count:
			set_wire_grid_step(int(wire_grid_option.get_item_metadata(idx)), true))
	parent.add_child(wire_grid_option)
	camera_buttons.append(add_button(parent, "Top", view_top, "Orthographic top view (Insert resets here)"))
	camera_buttons.append(add_button(parent, "Orbit", apply_camera_profile.bind("orbit"), "Perspective orbit view (RMB orbit, MMB pan, wheel zoom)"))
	rts_button = add_button(parent, "RTS", apply_camera_profile.bind("rts"), "RTS camera: WASD pans along the ground, wheel zooms")
	camera_buttons.append(rts_button)
	focus_button = add_button(parent, "Focus", focus_terrain, "Focus the 3D camera on the selected object, last path point or last terrain cursor")
	back_button = add_button(parent, "Back", back_view, "Restore the previous camera view (Alt+B)")
	fly_button = add_button(parent, "Fly", toggle_fly, "Free-flight camera (F toggles; WASD/QE move)")
	fly_button.toggle_mode = true
	color_button = add_button(parent, "Col", show_vertex_colors, "Preview native TER vertex colors")
	color_button.toggle_mode = true
	texture_button = add_button(parent, "Tex", toggle_textures, "Preview native TRN tile textures")
	texture_button.toggle_mode = true
	objects_button = add_button(parent, "Obj", toggle_objects, "Display native BZCC object models in 3D view (editor-only)")
	objects_button.toggle_mode = true
	water_button = add_button(parent, "Wat", toggle_water, "Preview decoded native water layers in both views (editor-only)")
	water_button.toggle_mode = true
	move_objects_button = add_button(parent, "Move Obj", object_tool_changed, "Select and drag an object in 2D/3D")
	move_objects_button.toggle_mode = true
	move_path_button = add_button(parent, "Move Pt", path_tool_changed, "Drag AI path points in 2D/3D")
	move_path_button.toggle_mode = true
	# An OptionButton sizes itself to its longest item, so one long native path name
	# stretched this selector across the toolbar. Bound it and clip the readout.
	path_list.fit_to_longest_item = false
	path_list.clip_text = true
	path_list.alignment = HORIZONTAL_ALIGNMENT_LEFT
	path_list.custom_minimum_size = Vector2(140, 0)
	path_list.size_flags_horizontal = Control.SIZE_FILL
	path_list.tooltip_text = "Display a native BZN path in both views (the list shows full names)"
	path_list.add_item("Path overlay")
	path_list.disabled = true
	path_list.item_selected.connect(select_path)
	parent.add_child(path_list)


func toggle_water() -> void:
	if document == null or document.package.water == null:
		return
	top.water_visible = water_button.button_pressed
	top.queue_redraw()
	if top.water_visible:
		scene_view.apply_water_appearance(water_tools.current_appearance())
	scene_view.show_water(top.water_visible)
	workspace_state.set_editor_visibility("water", top.water_visible)
	scene_tree.sync_visibility_buttons(objects_button.button_pressed, bool(workspace_state.editor_visibility.get("paths", true)), water_button.button_pressed)
	if top.water_visible:
		var water := document.package.water
		var msg := "%d WAT layer(s) visible" % document.water_layers_effective().size()
		if water.invalid_layer_flags != 0:
			msg += " · skipped invalid layer heights"
		report(msg)


func show_wire(enabled: bool) -> void:
	scene_view.set_wireframe(enabled)
	solid_button.set_pressed_no_signal(not enabled)
	wire_button.set_pressed_no_signal(enabled)


func set_wire_grid_step(step: int, persist: bool = true, announce: bool = true) -> void:
	var valid := step if step in [0, 1, 2, 4, 8, 16, 32] else 4
	scene_view.set_wire_grid_step(valid)
	for i in wire_grid_option.item_count:
		if int(wire_grid_option.get_item_metadata(i)) == valid:
			wire_grid_option.select(i)
			break
	if persist:
		var store := ConfigFile.new()
		store.load(settings_path)
		store.set_value("view", "wire_grid_step", valid)
		ConfigValues.save_atomic(store, settings_path)
	if not announce:
		return
	if valid == 0:
		report("Wireframe grid density: Auto (camera-distance LOD).")
	else:
		report("Wireframe grid density: static %d m (fixed across zoom)." % (valid * 2))


func add_folder_field(parent: Node, field: LineEdit, picker: FileDialog, caption: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	picker.title = caption
	picker.dir_selected.connect(func(folder): field.text = folder)
	add_button(row, "Browse…", func():
		if DirAccess.dir_exists_absolute(field.text):
			picker.current_dir = field.text
		picker.popup_centered_ratio(0.72), caption)


func setup_dialog(dialog: FileDialog, mode: FileDialog.FileMode, filters: PackedStringArray) -> void:
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.filters = filters
	add_child(dialog)


func activate_terrain_brush() -> void:
	if not _require_document("use the Terrain Brush"):
		return
	if mask_select_tool:
		set_mask_select_tool(false)
	cancel_all_slider_gestures()
	if paint_view != null and (document == null or not document.water_stroke_active):
		finish_stroke()
	elif document != null and document.stroke_active:
		document.end_stroke()
		sync_actions()
	if path_drag_view != null:
		finish_point_drag(false)
	if object_tool.drag_view != null:
		finish_object_drag(false)
	if document != null and document.sculpt_stroke_active:
		document.cancel_sculpt_stroke()
		paint_view = null
	if document != null and document.sculpt_mask_stroke_active:
		document.cancel_sculpt_mask_stroke()
		paint_view = null
	if document != null and document.color_stroke_active:
		document.cancel_color_stroke()
		paint_view = null
	if document != null and document.color_mask_stroke_active:
		document.cancel_color_mask_stroke()
		paint_view = null
	clear_incompatible_preview("brush")
	leave_water_paint()
	leave_object_tool()
	cancel_place_object(false)
	move_path_button.set_pressed_no_signal(false)
	if workspace_state.center_mode in [WorkspaceState.CenterMode.NODES, WorkspaceState.CenterMode.SHADER_GRAPH, WorkspaceState.CenterMode.NEW_MAP, WorkspaceState.CenterMode.SETTINGS]:
		set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.TERRAIN_BRUSH, not workspace_state.pinned_inspector)
	set_cursor(cursor)
	sync_actions()


func update_brush_cursor() -> void:
	var layer := brush_panel.paint_layer()
	var lane := int(brush_panel.texture_lane.value)
	if layer != top.preview_layer or (layer == Terrain.Layer.TILES and lane != top.preview_tile_lane):
		finish_stroke()
	move_path_button.set_pressed_no_signal(false)
	if object_tool.active:
		leave_object_tool()
	leave_water_paint()
	workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)
	top.radius_m = brush_panel.radius_m
	scene_view.radius_m = brush_panel.radius_m
	top.square_brush = brush_panel.shape == Document.BrushShape.SQUARE
	scene_view.square_brush = top.square_brush
	top.show_material(layer, lane)
	show_vertex_colors()
	textures_panel.sync_brush_state(int(brush_panel.texture_slot.value), int(brush_panel.bg_texture_slot.value), lane)
	set_cursor(cursor)


func show_vertex_colors() -> void:
	if color_button == null:
		return
	var enabled := color_button.button_pressed or top.preview_layer == Terrain.Layer.COLOR
	if scene_view.use_vertex_colors != enabled:
		scene_view.show_vertex_colors(enabled)


func show_graph_preview(layer: int) -> void:
	if layer < 0:
		top.show_material(brush_panel.paint_layer(), int(brush_panel.texture_lane.value))
	else:
		top.show_material(layer, 0)
	scene_view.show_graph_channel(layer)
	if layer < 0:
		show_vertex_colors()


func _shortcut_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		return
	if event.keycode == KEY_Z and event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
		_ui_undo()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_Y and event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
		_ui_redo()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_Q and event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
		request_quit()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_F11 and not event.ctrl_pressed and not event.alt_pressed:
		toggle_fullscreen_viewport()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and workspace_state.active_preset == WorkspaceState.LayoutPreset.FULLSCREEN:
		workspace_state.exit_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and merge_region_select_tool:
		cancel_merge_region_selection()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_F1:
		Wintage.popup_fit(keys_dialog, 420)
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and mask_select_tool:
		set_mask_select_tool(false)
		get_viewport().set_input_as_handled()
		return
	if document == null or document.stroke_active or document.water_stroke_active:
		return
	if event.keycode == KEY_ESCAPE and document.sculpt_stroke_active:
		document.cancel_sculpt_stroke()
		paint_view = null
		anchor = Vector2(-1, -1)
		paint_hold_elapsed = 0.0
		layers_panel.refresh()
		report("Sculpt stroke cancelled.")
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and document.sculpt_mask_stroke_active:
		document.cancel_sculpt_mask_stroke()
		paint_view = null
		anchor = Vector2(-1, -1)
		paint_hold_elapsed = 0.0
		layers_panel.refresh()
		report("Sculpt stroke cancelled.")
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and document.color_stroke_active:
		document.cancel_color_stroke()
		paint_view = null
		anchor = Vector2(-1, -1)
		paint_hold_elapsed = 0.0
		layers_panel.refresh()
		report("Color stroke cancelled.")
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and document.color_mask_stroke_active:
		document.cancel_color_mask_stroke()
		paint_view = null
		anchor = Vector2(-1, -1)
		paint_hold_elapsed = 0.0
		layers_panel.refresh()
		report("Color mask stroke cancelled.")
		get_viewport().set_input_as_handled()
		return
	# When editing inside Nodes/NewMap/Settings, never leak terrain/object viewport shortcuts
	var in_viewport := workspace_state.center_mode in [WorkspaceState.CenterMode.SPLIT_3D_2D, WorkspaceState.CenterMode.VIEW_3D, WorkspaceState.CenterMode.VIEW_2D]
	if event.keycode == KEY_F5 and not event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
		playtest()
		get_viewport().set_input_as_handled()
		return
	if not in_viewport:
		return
	if event.keycode == KEY_INSERT and not event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
		reset_view_home()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_B and event.alt_pressed and not event.ctrl_pressed and not event.shift_pressed:
		back_view()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and not pending_place_spec.is_empty():
		cancel_place_object(true)
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and (path_drag_view != null or object_tool.drag_view != null):
		if object_tool.drag_view != null:
			finish_object_drag(false)
		else:
			finish_point_drag(false)
		get_viewport().set_input_as_handled()
		return
	if path_drag_view != null or object_tool.drag_view != null:
		return
	if event.keycode == KEY_DELETE and move_path_button.button_pressed and selected_path_point >= 0:
		delete_path_point()
		get_viewport().set_input_as_handled()
		return
	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if object_tool.active and not event.echo:
		if event.keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT] and not event.ctrl_pressed and not event.alt_pressed:
			var step := deg_to_rad(1.0) if event.shift_pressed else deg_to_rad(15.0)
			var direction := -1.0 if event.keycode == KEY_BRACKETLEFT else 1.0
			if object_tool.selected >= 0 and document.rotate_object(object_tool.selected, direction * step):
				object_attributes.refresh(document, object_tool.selected)
				report(object_tool.description())
			else:
				report(document.error)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_D and event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed:
			if object_tool.selected >= 0 and not document.has_preview():
				var origin := document.object_position(object_tool.selected)
				var offset := Vector3(4.0, 0.0, 4.0)
				var view := document.duplicate_object(object_tool.selected, origin + offset)
				if view >= 0:
					object_tool.set_active(true)
					object_tool.selected = view
					object_tool.refresh_marker()
					object_attributes.refresh(document, view)
					scene_tree.rebuild()
					report(object_tool.description() + object_count_notice("Duplicated"))
				else:
					report(document.error)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_DELETE and not event.ctrl_pressed:
			if object_tool.selected >= 0 and document.remove_object(object_tool.selected):
				object_tool.selected = -1
				object_tool.refresh_marker()
				object_attributes.refresh(document, -1)
				scene_tree.rebuild()
				report("Object removed. Undo restores it." + object_count_notice("Removed"))
			else:
				report(document.error)
			get_viewport().set_input_as_handled()
			return
	if event.keycode == KEY_F and not event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed and not object_tool.active:
		fly_button.set_pressed_no_signal(not fly_button.button_pressed)
		toggle_fly()
		get_viewport().set_input_as_handled()
	elif event.alt_pressed and key == KEY_H:
		activate_terrain_brush()
		get_viewport().set_input_as_handled()
	elif event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed and brush_panel.shortcut(key):
		move_path_button.set_pressed_no_signal(false)
		path_tool_changed(false)
		get_viewport().set_input_as_handled()


## Why a primary action is unavailable, in the button's own tooltip, so a
## greyed control never leaves the user guessing (stage 7 stranger's eyes).
## The action's original tooltip is restored as soon as the button is usable.
func _disabled_reason(button: Button, locked: bool, extra: String = "") -> void:
	if button == null:
		return
	if not _action_base_tooltips.has(button):
		_action_base_tooltips[button] = button.tooltip_text
	var base := String(_action_base_tooltips[button])
	if not button.disabled:
		button.tooltip_text = base
		return
	if document == null:
		button.tooltip_text = "Open a map first (Open or New Map), then this becomes available."
	elif locked:
		button.tooltip_text = "Finish the current edit gesture first."
	elif not extra.is_empty():
		button.tooltip_text = extra
	else:
		button.tooltip_text = base


## Shared actionable refusal for document-only actions that can also be reached
## from menus, shortcuts or tests before any map is loaded.
func _require_document(action: String) -> bool:
	if document != null:
		return true
	report("Open a map first (File > Open Map or New Map) before you %s." % action)
	return false


func sync_actions() -> void:
	var locked := document == null or document.has_active_edit_gesture() or path_drag_view != null or object_tool.drag_view != null
	undo_button.disabled = locked or document.undo_stack.is_empty()
	redo_button.disabled = locked or document.redo_stack.is_empty()
	save_button.disabled = locked
	if merge_button != null:
		merge_button.disabled = locked
	export_button.disabled = locked
	playtest_button.disabled = locked or launcher_pid > 0 or game_pid > 0 or OS.get_name() != "Windows"
	_disabled_reason(save_button, locked)
	_disabled_reason(merge_button, locked)
	_disabled_reason(export_button, locked)
	var undo_reason := "Nothing to undo yet."
	var redo_reason := "Nothing to redo yet."
	_disabled_reason(undo_button, locked, undo_reason)
	_disabled_reason(redo_button, locked, redo_reason)
	var doc_available := document != null
	for entry in _menu_entries:
		var pop_v: Variant = entry.get("popup", null)
		if not pop_v is PopupMenu:
			continue
		var pop := pop_v as PopupMenu
		var menu_index := int(entry.get("index", -1))
		if menu_index < 0 or menu_index >= pop.item_count:
			continue
		pop.set_item_disabled(menu_index, not doc_available)
		pop.set_item_tooltip(menu_index, "" if doc_available else "Open a map first (File > Open Map or New Map) to use this item.")
	var playtest_reason := ""
	if launcher_pid > 0 or game_pid > 0:
		playtest_reason = "Playtest is already running; close Battlezone first."
	elif OS.get_name() != "Windows":
		playtest_reason = "Playtest needs Windows."
	_disabled_reason(playtest_button, locked, playtest_reason)
	focus_button.disabled = locked
	fly_button.disabled = locked
	for button in camera_buttons:
		button.disabled = locked
	var thread_busy := object_thread != null and object_thread.is_started()
	var has_doc := document != null
	var has_objs := has_doc and document.object_count() > 0
	var has_wat := has_doc and document.package.water != null
	var can_resize_paths := has_doc and document.package.path_codec.can_resize
	tools_panel.set_map_loaded(has_doc, has_wat, has_objs, can_resize_paths, locked)
	if slope_studio_button != null:
		slope_studio_button.disabled = locked
	if edit_path_button != null:
		edit_path_button.disabled = locked or path_list.selected <= 0
	move_path_button.disabled = locked or path_list.selected <= 0
	objects_button.disabled = locked or not has_objs or thread_busy
	move_objects_button.disabled = locked or not has_objs or (has_doc and document.has_preview())
	water_button.disabled = locked or not has_wat
	color_button.disabled = locked or texture_button.button_pressed
	texture_button.disabled = locked or thread_busy
	if document != null:
		var terrain := document.package.terrain
		var dirty := "*" if has_unsaved_changes() else ""
		title.text = "%s%s  |  %s · %s  |  BZN %d  |  %d × %d m" % [
			document.package.mission_name, dirty, document.mod_profile, document.mission_profile,
			document.package.bzn_version, terrain.dimensions.x * 2, terrain.dimensions.y * 2]
		title.tooltip_text = title.text
		var win_title := "BZ_MAP_MAG — %s%s" % [document.package.mission_name, dirty]
		DisplayServer.window_set_title(win_title)
		if get_window() != null:
			get_window().title = win_title
	else:
		title.text = "No map loaded"
		DisplayServer.window_set_title("BZ_MAP_MAG")
		if get_window() != null:
			get_window().title = "BZ_MAP_MAG"
	if empty_state_hint != null:
		empty_state_hint.visible = (document == null)
	_sync_first_run_panel()
	_sync_workflow_panel()
	update_focus_label()
	sync_tool_shelf()
	sync_custom_palettes()
	_update_tool_badge()


func has_unsaved_changes() -> bool:
	if document == null:
		return false
	return DocumentCheckpoint.has_changes(document, saved_state) 		or (studio.document == document and studio.has_uncommitted_draft()) 		or (shader_studio.document == document and shader_studio.has_uncommitted_draft())

## True when switching documents would silently drop something the user can still
## see or undo: unsaved data, a live paint stroke, an in-flight drag or a preview.
func has_pending_edit_context() -> bool:
	if document == null:
		return false
	return has_unsaved_changes() or document.has_active_edit_gesture() \
		or paint_view != null or object_tool.drag_view != null or path_drag_view != null


## The monotonic instant every autosave decision uses. Production reads the
## engine clock; tests inject a deterministic source through the seam above.
func _autosave_now_msec() -> int:
	if _autosave_now_ms_source.is_valid():
		return int(_autosave_now_ms_source.call())
	return Time.get_ticks_msec()


func remember_saved_changes() -> void:
	if document == null:
		saved_state = {}
		return
	saved_state = DocumentCheckpoint.capture(document)
	_autosave_clock.reset(_autosave_now_msec())
	# Committed state is on disk again; an older recovery artifact no longer
	# guards anything, so a later conflict must capture a fresh one.
	recovery_guard = {}
	# NS23 Wave A (F88-01): a save accepted by the editor is a context boundary
	# for any background autosave job started before it.
	_manual_save_generation += 1


## NS23 Wave A (F88-03): quitting must never join a background recovery
## publication synchronously on the UI thread and must never kill the worker
## mid-transaction. Requesting quit enters a responsive finishing state and
## asks the worker to stop at the next safe cancellation boundary; if the
## transaction cannot be interrupted safely, the worker finishes and the app
## quits immediately after applying its result.
func _terminate(code: int = 0) -> void:
	_save_workspace_layout()
	_autosave_quitting = true
	if _autosave_thread != null and _autosave_thread.is_started():
		_autosave_quit_pending = true
		_autosave_quit_code = code
		_set_autosave_cancel_requested(true)
		set_process(true)
		_apply_frame_policy(true)
		_poll_autosave_job()
		if _autosave_thread == null:
			return
		_update_autosave_finishing_status()
		return
	if quit_override.is_valid():
		quit_override.call(code)
		return
	get_tree().quit(code)


func _finish_pending_quit_if_ready() -> void:
	if not _autosave_quit_pending:
		return
	if _autosave_thread != null:
		_update_autosave_finishing_status()
		return
	var code := _autosave_quit_code
	_autosave_quit_pending = false
	_autosave_quit_code = 0
	_terminate(code)


func autosave_progress_text() -> String:
	_autosave_phase_mutex.lock()
	var phase := _autosave_phase
	_autosave_phase_mutex.unlock()
	if phase.is_empty():
		return "starting"
	var index := AUTOSAVE_PHASES.find(phase)
	if index < 0:
		return phase
	return "step %d/%d: %s" % [index + 1, AUTOSAVE_PHASES.size(), phase]


func _update_autosave_finishing_status() -> void:
	if _autosave_thread == null:
		return
	report("Finishing background recovery snapshot... " + autosave_progress_text())


func _ui_undo() -> void:
	if not _require_document("undo edits"):
		return
	if document.has_active_edit_gesture():
		report("Undo unavailable: finish or cancel the active edit gesture first.")
		return
	if document.undo_stack.is_empty():
		report("Nothing to undo.")
		return
	document.undo()
	sync_actions()


func _ui_redo() -> void:
	if not _require_document("redo edits"):
		return
	if document.has_active_edit_gesture():
		report("Redo unavailable: finish or cancel the active edit gesture first.")
		return
	if document.redo_stack.is_empty():
		report("Nothing to redo.")
		return
	document.redo()
	sync_actions()


func request_quit() -> void:
	finish_stroke()
	if has_unsaved_changes():
		var mname := document.package.mission_name if document != null and document.package != null else "current project"
		if _has_node_studio_draft() or _has_shader_studio_draft():
			close_confirm_dialog.dialog_text = "'%s' has unsaved edits (including %s).\nSave project before exiting?" % [mname, _draft_summary_note()]
		else:
			close_confirm_dialog.dialog_text = "'%s' has unsaved changes.\nSave project before exiting?" % mname
		Wintage.popup_fit(close_confirm_dialog, 480, 200)
		close_confirm_dialog.popup_centered()
	else:
		_terminate()


func _ensure_game_dir_discovered() -> void:
	if valid_game(game_path.text.strip_edges()):
		if mod_registry.last_game_dir != game_path.text.strip_edges():
			mod_registry.discover_installed(game_path.text.strip_edges(), vrv_path.text.strip_edges())
		return
	if _steam_autodetect_tried:
		return
	if find_steam_game():
		mod_registry.discover_installed(game_path.text.strip_edges(), vrv_path.text.strip_edges())


func request_open(path: String) -> void:
	# A request to switch documents is not consent to drop an edit. Ask first and
	# leave the live gesture, preview and document byte-for-byte intact until the
	# user actually chooses to abandon them.
	if has_pending_edit_context():
		pending_path = path
		if _has_node_studio_draft() or _has_shader_studio_draft():
			confirmation.dialog_text = "Open another map and discard unsaved edits (including %s)?" % _draft_summary_note()
		else:
			confirmation.dialog_text = "Open another map and discard unsaved edits?"
		Wintage.popup_fit(confirmation, 500, 190)
		confirmation.popup_centered()
	else:
		open_map(path)


func choose_blank_mission(mission: String) -> void:
	blank_dialog.hide()
	blank_mission = mission
	var templates := vrv_path.text.strip_edges().path_join("mod/Data/Templates")
	if DirAccess.dir_exists_absolute(templates):
		flat_template_dialog.current_dir = templates
	flat_template_dialog.popup_centered_ratio(0.72)


func choose_flat_template(template: String) -> void:
	flat_template_dialog.hide()
	flat_template = template
	flat_output_dialog.current_dir = blank_mission.get_base_dir()
	flat_output_dialog.popup_centered_ratio(0.72)


func create_flat_map(parent: String) -> void:
	flat_output_dialog.hide()
	var writer := Snapshots.new()
	var stem := blank_mission.get_file().get_basename()
	var target := parent.path_join(stem + "-flat-" + writer.nonce().left(8))
	var helper := tool_root().path_join("tools/New-FlatTerrainSnapshot.ps1")
	if not writer.create_flat_map(blank_mission, flat_template, target, helper):
		report(writer.error)
		return
	request_open(target.path_join(blank_mission.get_file()))
	report("Created and verified flat map at " + target)


func open_command_line(path: String) -> void:
	if document != null:
		return
	if open_map(path):
		print(title.text)
	else:
		printerr(status.text)


func cancel_all_slider_gestures(root_node: Node = self) -> void:
	if root_node.has_method("is_gesture_active") and root_node.has_method("cancel_gesture"):
		if bool(root_node.call("is_gesture_active")):
			root_node.call("cancel_gesture")
	for child in root_node.get_children():
		cancel_all_slider_gestures(child)


func open_map(path: String, draft_payload: Dictionary = {}) -> bool:
	if not path.is_absolute_path():
		path = OS.get_executable_path().get_base_dir().path_join(path) if not OS.has_feature("editor") else ProjectSettings.globalize_path("res://").path_join(path)
	var next := Document.new()
	if not next.open(path.simplify_path()):
		report(next.error)
		return false
	# Only a successful target open may tear down the current context. A failed open
	# keeps the document and every live gesture exactly as the user left them.
	cancel_all_slider_gestures()
	# A document switch must not leave a half-previewed transform behind: cancel the
	# in-flight object/path/paint gesture and restore the current document's originals.
	if object_tool.drag_view != null:
		finish_object_drag(false)
	if path_drag_view != null:
		finish_point_drag(false)
	cancel_active_paint_gesture(false)
	# A pending merge preview belongs to the outgoing document; it must never
	# authorize a transaction after its identity is gone.
	merge_dialog.reset()
	if document != null:
		clear_active_preview()
		if studio.document != null:
			studio.close_studio()
		if document.terrain_changed.is_connected(mark_refresh):
			document.terrain_changed.disconnect(mark_refresh)
		if document.materials_changed.is_connected(mark_material_refresh):
			document.materials_changed.disconnect(mark_material_refresh)
		if document.paths_changed.is_connected(refresh_path_list):
			document.paths_changed.disconnect(refresh_path_list)
		if document.object_moved.is_connected(object_position_changed):
			document.object_moved.disconnect(object_position_changed)
		if document.objects_changed.is_connected(objects_topology_changed):
			document.objects_changed.disconnect(objects_topology_changed)
		if document.water_changed.is_connected(refresh_water):
			document.water_changed.disconnect(refresh_water)
		if document.profile_changed.is_connected(on_document_profile_changed):
			document.profile_changed.disconnect(on_document_profile_changed)
		if document.environment_changed.is_connected(on_document_environment_changed):
			document.environment_changed.disconnect(on_document_environment_changed)
		if document.layers_changed.is_connected(on_document_layers_changed):
			document.layers_changed.disconnect(on_document_layers_changed)
		if document.sculpt_layers_changed.is_connected(_on_document_sculpt_changed):
			document.sculpt_layers_changed.disconnect(_on_document_sculpt_changed)
		if document.color_layers_changed.is_connected(_on_document_color_changed):
			document.color_layers_changed.disconnect(_on_document_color_changed)
		if document.object_groups_changed.is_connected(_on_document_structure_changed):
			document.object_groups_changed.disconnect(_on_document_structure_changed)
		if document.shape_layers_changed.is_connected(_on_document_structure_changed):
			document.shape_layers_changed.disconnect(_on_document_structure_changed)
		if document.shader_layers_changed.is_connected(_on_document_structure_changed):
			document.shader_layers_changed.disconnect(_on_document_structure_changed)
		if document.tile_textures_changed.is_connected(_on_document_tile_textures_changed):
			document.tile_textures_changed.disconnect(_on_document_tile_textures_changed)
		if document.preview_state_changed.is_connected(_on_document_preview_state_changed):
			document.preview_state_changed.disconnect(_on_document_preview_state_changed)
		if document.merge_state_changed.is_connected(_on_document_merge_state_changed):
			document.merge_state_changed.disconnect(_on_document_merge_state_changed)

	leave_water_paint()
	cancel_place_object(false)
	if document != null:
		document.set_mask_selection(Rect2i(), false)
	set_mask_select_tool(false)
	# A new document invalidates the previous camera history; Back must never jump
	# into another map's coordinates.
	view_history.clear()
	_view_motion_active = false
	# A document that actually opened retires any confirmation that referred to
	# the previous document: a stale answer must never act on the new one.
	pending_path = ""
	pending_discard_reload = false
	pending_discard_document_id = -1
	pending_discard_state = ""
	pending_discard_revision = -1
	document = next
	# NS23 Wave A (F88-01): every successful open is a new document context.
	_document_open_generation += 1
	top.mask_selection = Rect2i()
	scene_view.set_mask_selection(Rect2i())
	loaded_objects = null
	objects_button.set_pressed_no_signal(false)
	top.objects_visible = false
	top.object_marks.clear()
	texture_button.set_pressed_no_signal(false)
	water_button.set_pressed_no_signal(false)
	top.water_visible = false
	last_cursor = Vector2(-1, -1)
	selected_extra_paths.clear()
	top.extra_paths.clear()
	scene_view.extra_paths.clear()
	mask_selecting = false
	mask_select_anchor = Vector2(-1, -1)
	mask_select_end = Vector2(-1, -1)
	top.mask_selection = Rect2i()
	scene_view.set_mask_selection(Rect2i())
	move_path_button.set_pressed_no_signal(false)
	move_objects_button.set_pressed_no_signal(false)
	remember_saved_changes()
	# The package's own member hashes are the baseline: anything that changes one
	# of them after this point came from outside the editor.
	map_watch.watch(document.package.source_path.get_base_dir(), document.package.files, document.package.source_path)
	external_change_state = ExternalChange.STATE_UNCHANGED
	external_change_report = {}
	external_change_announced = ""
	recovery_guard = {}
	conflict_badge.text = ""
	asset_profile_path.text = document.asset_profile
	asset_profile_path.editable = true
	asset_profile_browse.disabled = false
	pending_refresh = Rect2i()
	pending_refresh_rects.clear()
	document.terrain_changed.connect(mark_refresh)
	document.materials_changed.connect(mark_material_refresh)
	document.paths_changed.connect(refresh_path_list)
	document.object_moved.connect(object_position_changed)
	document.objects_changed.connect(objects_topology_changed)
	document.water_changed.connect(refresh_water)
	document.profile_changed.connect(on_document_profile_changed)
	document.environment_changed.connect(on_document_environment_changed)
	document.layers_changed.connect(on_document_layers_changed)
	document.sculpt_layers_changed.connect(_on_document_sculpt_changed)
	document.color_layers_changed.connect(_on_document_color_changed)
	document.object_groups_changed.connect(_on_document_structure_changed)
	document.shape_layers_changed.connect(_on_document_structure_changed)
	document.shader_layers_changed.connect(_on_document_structure_changed)
	document.tile_textures_changed.connect(_on_document_tile_textures_changed)
	document.preview_state_changed.connect(_on_document_preview_state_changed)
	document.merge_state_changed.connect(_on_document_merge_state_changed)
	workspace_state.select_objects()
	top.bind(document)
	scene_view.bind(document)
	brush_panel.sync_height_range(document.package.terrain.min_height, document.package.terrain.max_height)
	object_tool.bind(document, top, scene_view)
	refresh_path_list(true)
	set_cursor(Vector2(-1, -1))
	_ensure_game_dir_discovered()
	var cur_game := game_path.text.strip_edges()
	var cur_vrv := vrv_path.text.strip_edges()
	if mod_registry.last_game_dir != cur_game:
		mod_registry.discover_installed(cur_game, cur_vrv)
	document.detected_profile_info = ModRegistry.detect_map_profiles(document.package, mod_registry)
	if not document.profile_explicit:
		document.mod_profile = String(document.detected_profile_info.get("recommendedMod", "stock"))
		document.mission_profile = String(document.detected_profile_info.get("recommendedMission", "blank"))
		remember_saved_changes()

	# Rebind all docked workspace panels safely (no stale references!)
	if slope_studio.live_timer != null:
		slope_studio.live_timer.stop()
	if terrain_tools.live_timer != null:
		terrain_tools.live_timer.stop()
	if shader_studio._live_timer != null:
		shader_studio._live_timer.stop()
	shader_studio.close_document()
	slope_studio.document = null
	slope_studio._initialized = false
	terrain_tools.document = document
	_water_begin()
	environment_studio.begin(document, scene_view.env_preview_enabled)
	object_attributes.refresh(document, -1)
	scene_tree.bind_document(document)
	scene_tree.sync_visibility_buttons(false, true, false)
	layers_panel.bind_document(document, 0)
	textures_panel.set_available_textures([])
	textures_panel.bind_document(document, [])
	textures_panel.sync_brush_state(int(brush_panel.texture_slot.value), int(brush_panel.bg_texture_slot.value), int(brush_panel.texture_lane.value))
	call_deferred("start_tile_thumbnails")
	# A recovery artifact carries the uncommitted Node Graph draft the refused
	# save captured. It was fingerprint-verified by MapDocument.open, so it is
	# offered as a draft exactly like an autosave sidecar, never auto-committed.
	# When both are valid and different, neither is silently substituted: both
	# summaries are shown and the user deliberately chooses one.
	var embedded_payload: Dictionary = {}
	if not document.recovered_studio_draft.is_empty():
		embedded_payload = {
			"schema": AutoSaveStore.DRAFT_SCHEMA,
			"source": document.package.source_path,
			"sourceRevision": AutoSaveStore.digest(JSON.stringify(document.package.files).to_utf8_buffer()),
			"draft": document.recovered_studio_draft,
		}
	var external_candidate := _inspect_recovered_draft(draft_payload)
	var embedded_candidate := _inspect_recovered_draft(embedded_payload, true)
	if not external_candidate.is_empty() and not embedded_candidate.is_empty():
		var external_identity := JSON.stringify(external_candidate["inner"], "", true, true)
		var embedded_identity := JSON.stringify(embedded_candidate["inner"], "", true, true)
		if external_identity == embedded_identity:
			_apply_recovered_draft(external_candidate)
		else:
			_present_recovered_draft_choice(external_candidate, embedded_candidate)
	elif not external_candidate.is_empty():
		_apply_recovered_draft(external_candidate)
	else:
		_apply_recovered_draft(embedded_candidate)
	if workspace_state.center_mode in [WorkspaceState.CenterMode.NODES, WorkspaceState.CenterMode.SHADER_GRAPH, WorkspaceState.CenterMode.NEW_MAP, WorkspaceState.CenterMode.SETTINGS]:
		set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	if workspace_state.left_tab == WorkspaceState.LeftTab.ASSETS:
		object_browser.begin(document, mod_registry, cur_game, cur_vrv)
	elif workspace_state.left_tab == WorkspaceState.LeftTab.TEXTURES:
		_populate_available_textures()
	if workspace_state.active_inspector_context == WorkspaceState.InspectorContext.SLOPE:
		slope_studio.begin(document, _world_anchor(), false)
	elif workspace_state.active_inspector_context == WorkspaceState.InspectorContext.MISSION:
		mission_studio.begin(document, _world_anchor())
	elif workspace_state.active_inspector_context == WorkspaceState.InspectorContext.PROJECT:
		target_profile_dialog.begin(document, mod_registry, cur_game, cur_vrv, default_new_mod_profile, 0)

	sync_actions()
	var open_compat := CompatibilityEngine.evaluate(document, mod_registry, document.mod_profile, document.mission_profile, document.engine_profile, cur_game, cur_vrv, {}, engine_editor_mode.button_pressed)
	var open_note := ""
	if String(open_compat["validationStatus"]) != CompatibilityEngine.PLAYTEST_READY:
		var reasons: Array = open_compat.get("refusalReasons", [])
		if not reasons.is_empty():
			open_note = " [%s: %s]" % [String(open_compat["validationStatus"]), String(reasons[0])]
	if not document.recovery_classification.is_empty():
		report("Recovery state: %s (%s)" % [document.recovery_classification, document.recovery_reason])
	report("Opened %s [%s / %s]%s" % [document.package.source_path.get_file(), document.mod_profile, document.mission_profile, open_note])
	add_favorite(document.package.source_path.get_base_dir())
	return true


## Crash recovery never silently commits a graph draft. The committed document
## opens first; a matching draft is offered as a separate, inspectable restore.
## `trusted` is for a draft that came out of a fingerprint-verified recovery
## artifact: its identity was already proven against the artifact's own record,
## so the sidecar's source/source-revision checks do not apply.
##
## Validation and application are separate so two valid candidates can be
## compared first. Nothing here mutates the studio or the document.
func _inspect_recovered_draft(payload: Dictionary, trusted: bool = false) -> Dictionary:
	if payload.is_empty() or document == null:
		return {}
	if int(payload.get("schema", 0)) != AutoSaveStore.DRAFT_SCHEMA:
		report("Recovery draft ignored: unsupported schema.")
		return {}
	if not trusted and String(payload.get("source", "")) != document.package.source_path:
		report("Recovery draft ignored: source project differs.")
		return {}
	if not trusted and String(payload.get("sourceRevision", "")) != AutoSaveStore.digest(JSON.stringify(document.package.files).to_utf8_buffer()):
		report("Recovery draft ignored: source revision drift.")
		return {}
	var draft: Variant = payload.get("draft", null)
	if not draft is Dictionary or (draft as Dictionary).is_empty():
		report("Recovery draft ignored: invalid payload.")
		return {}
	var inner: Dictionary = (draft as Dictionary).duplicate(true)
	var has_node: bool = inner.has("working") or inner.has("workingUids") or inner.has("baseLayers") or inner.has("baseUids")
	var has_shader: bool = inner.has("shaderGraph")
	if not has_node and not has_shader:
		report("Recovery draft ignored: invalid payload.")
		return {}
	var diff := PackedStringArray()
	var base_match_node := true
	var base_match_shader := true
	var node_count := 0
	var shader_count := 0
	var shader_unavailable_count := 0
	var shader_max_rev := 1
	var node_valid := has_node
	var shader_valid := has_shader
	var node_unavailable_reason := ""
	var shader_unavailable_reason := ""
	if has_node:
		var raw_base: Variant = inner.get("baseUids", [])
		var raw_layers: Variant = inner.get("baseLayers", [])
		if not raw_base is Array or not raw_layers is Array:
			node_valid = false
			node_unavailable_reason = "invalid base stack"
			diff.append("Node Graph draft unavailable: invalid base stack")
		else:
			document.ensure_layer_uids()
			var recovered_base_uids: Array[int] = []
			for uid in (raw_base as Array):
				recovered_base_uids.append(int(uid))
			var fingerprint := String(inner.get("baseFingerprint", ""))
			base_match_node = recovered_base_uids == document.layer_uids
			if fingerprint.is_empty():
				base_match_node = base_match_node and int(inner.get("baseLayerRevision", -1)) == document.layer_stack_revision
			else:
				base_match_node = base_match_node and fingerprint == AutoSaveStore.base_stack_fingerprint(document)
			var raw_working: Variant = inner.get("working", [])
			var raw_work_uids: Variant = inner.get("workingUids", [])
			var graph := NodeStudio.Graph.new()
			if not raw_working is Array or not raw_work_uids is Array or (raw_work_uids as Array).size() != (raw_working as Array).size() or not graph.validate_stack(raw_working):
				node_valid = false
				node_unavailable_reason = "invalid Node Graph payload"
				diff.append("Node Graph draft unavailable: invalid graph payload")
			else:
				node_count = (raw_working as Array).size()
				if not base_match_node:
					diff.append("Base layer stack changed since the draft was captured · three-way merge required")
				else:
					diff.append("Base layer stack matches the recovered project")
				diff.append("Draft layers: %d · Committed layers: %d" % [node_count, document.layers.size()])
	if has_shader:
		var raw_shader: Variant = inner.get("shaderGraph")
		if not raw_shader is Dictionary:
			shader_valid = false
			shader_unavailable_reason = "invalid Shader Graph payload"
			diff.append("Shader Graph draft unavailable: invalid Shader Graph payload")
		else:
			var inspected_shader := ShaderGraphStudio.inspect_recovery_payload(raw_shader)
			var valid_shader_entries: Array = inspected_shader.get("valid", [])
			var unavailable_shader: Array = inspected_shader.get("unavailable", [])
			shader_unavailable_count = unavailable_shader.size()
			for bad_v in unavailable_shader:
				if bad_v is Dictionary:
					var bad: Dictionary = bad_v
					diff.append("Shader Graph draft #%d unavailable: %s" % [int(bad.get("index", -1)), String(bad.get("reason", "invalid record"))])
			if valid_shader_entries.is_empty():
				shader_valid = false
				shader_unavailable_reason = String(inspected_shader.get("error", "no valid Shader Graph draft records"))
				diff.append("Shader Graph draft unavailable: " + shader_unavailable_reason)
	if has_shader and shader_valid:
		var raw_shader_ok: Variant = inner.get("shaderGraph")
		var inspected_shader_ok := ShaderGraphStudio.inspect_recovery_payload(raw_shader_ok)
		var valid_shader_entries_ok: Array = inspected_shader_ok.get("valid", [])
		for entry_v in valid_shader_entries_ok:
			if not (entry_v is Dictionary):
				continue
			var shader_snap: Dictionary = ((entry_v as Dictionary).get("snapshot", {}) as Dictionary)
			if shader_snap.is_empty():
				continue
			var shader_uid := int(shader_snap.get("layer_uid", shader_snap.get("layerUid", -1)))
			var shader_is_new := bool(shader_snap.get("is_new", shader_snap.get("isNew", false)))
			var shader_base := String(shader_snap.get("base_digest", shader_snap.get("baseDigest", "")))
			var shader_source := String(shader_snap.get("source_revision", shader_snap.get("sourceRevision", "")))
			var shader_rev := maxi(int(shader_snap.get("revision", 1)), 1)
			shader_max_rev = maxi(shader_max_rev, shader_rev)
			shader_count += 1
			if not shader_source.is_empty() and shader_source != document.document_id_source_revision():
				base_match_shader = false
				diff.append("Source files changed since the Shader Graph draft was captured")
			if shader_is_new:
				diff.append("Shader Graph draft: new uncommitted graph (rev %d)" % shader_rev)
			elif shader_uid > 0:
				var shader_rec: Dictionary = document.shader_layer_by_uid(shader_uid)
				if shader_rec.is_empty():
					base_match_shader = false
					diff.append("Shader Graph target layer #%d is missing · Save as New required" % shader_uid)
				else:
					var committed_shader := ShaderGraph.deserialize_graph(shader_rec.get("graph", {}))
					var committed_shader_digest := ShaderGraph.graph_digest(committed_shader if not committed_shader.is_empty() else shader_rec.get("graph", {}))
					if not shader_base.is_empty() and committed_shader_digest != shader_base:
						base_match_shader = false
						diff.append("Shader Graph target layer #%d changed since the recovery draft was captured" % shader_uid)
					else:
						diff.append("Shader Graph target layer #%d matches the recovered project" % shader_uid)
			else:
				base_match_shader = false
				diff.append("Shader Graph draft has no target layer")
		if shader_count == 0:
			shader_valid = false
			shader_unavailable_reason = "no valid Shader Graph draft records"
	if (not has_node or not node_valid) and (not has_shader or not shader_valid):
		report("Recovery draft ignored: no valid Node or Shader Graph draft records.")
		return {}
	var base_match := true
	if has_node and has_shader:
		base_match = base_match_node and base_match_shader
	elif has_shader and shader_valid:
		base_match = base_match_shader
	elif has_node and node_valid:
		base_match = base_match_node
	var source_label := String(payload.get("source", "unknown source"))
	var shader_extra := (" · %d unavailable" % shader_unavailable_count) if shader_unavailable_count > 0 else ""
	var summary := ""
	if has_node and has_shader:
		summary = "%s · Node draft rev %d%s · %d Shader Graph draft(s) rev %d%s · %s" % [source_label,
			maxi(int(inner.get("revision", 1)), 1), "" if node_valid else " [unavailable]",
			shader_count, shader_max_rev, shader_extra + ("" if shader_valid else " [unavailable]"),
			"base matches" if base_match else "base changed"]
	elif has_shader:
		summary = "%s · %d Shader Graph draft(s) rev %d%s · %s" % [source_label, shader_count, shader_max_rev,
			shader_extra, "base matches" if base_match_shader else "base changed"]
	else:
		summary = "%s · revision %d · %d draft layer(s) · %s" % [source_label,
			maxi(int(inner.get("revision", 1)), 1), node_count,
			"base matches" if base_match_node else "base changed"]
	return {"payload": payload, "inner": inner, "base_match": base_match,
		"base_match_node": base_match_node, "base_match_shader": base_match_shader,
		"has_node": has_node, "has_shader": has_shader,
		"node_valid": node_valid, "shader_valid": shader_valid,
		"node_unavailable_reason": node_unavailable_reason,
		"shader_unavailable_reason": shader_unavailable_reason,
		"shader_unavailable_count": shader_unavailable_count, "diff": diff, "summary": summary}


func _apply_recovered_draft(candidate: Dictionary) -> bool:
	if candidate.is_empty() or document == null:
		return false
	var payload: Dictionary = candidate["payload"]
	var inner: Dictionary = candidate["inner"]
	var has_node := bool(candidate.get("has_node", inner.has("working")))
	var has_shader := bool(candidate.get("has_shader", inner.has("shaderGraph")))
	var node_valid := bool(candidate.get("node_valid", has_node))
	var shader_valid := bool(candidate.get("shader_valid", has_shader))
	var base_match_node := bool(candidate.get("base_match_node", candidate.get("base_match", false)))
	var base_match_shader := bool(candidate.get("base_match_shader", candidate.get("base_match", false)))
	var applied_any := false
	recovered_draft = inner
	recovered_draft_slot = String(payload.get("source", ""))
	if has_node and not node_valid:
		report("Recovered Node Graph draft was unavailable and its payload was preserved: " + String(candidate.get("node_unavailable_reason", "invalid payload")))
	if has_node and node_valid:
		var raw_base: Array = Array(inner.get("baseUids", []))
		var raw_layers: Array = Array(inner.get("baseLayers", []))
		var raw_working: Array = Array(inner.get("working", []))
		var raw_work_uids: Array = Array(inner.get("workingUids", []))
		_prepare_node_studio(clampi(int(inner.get("selected", 0)), 0, maxi(0, raw_working.size() - 1)))
		studio.working = raw_working.duplicate(true)
		studio.working_uids = []
		for uid in raw_work_uids:
			studio.working_uids.append(int(uid))
		studio.draft_revision = maxi(int(inner.get("revision", 1)), 1)
		studio.conflict_pending = not base_match_node
		studio.conflict_reason = "Recovered draft base revision differs from the project." if not base_match_node else ""
		studio.draft_state = NodeStudio.DraftState.DRAFT
		studio.base_snapshot = raw_layers.duplicate(true)
		studio.base_uids = []
		for uid in raw_base:
			studio.base_uids.append(int(uid))
		studio.base_layer_revision = int(inner.get("baseLayerRevision", -1))
		studio.draft_state_changed.emit(true, not base_match_node, studio.conflict_reason)
		studio.conflict_diff_changed.emit(candidate["diff"])
		studio.set_message("Recovered project + uncommitted Node Graph draft. Keep Layers to commit or Discard Draft to reject.")
		if not base_match_node:
			studio.sync_from_document(studio.selected)
		applied_any = true
	if has_shader and not shader_valid:
		report("Recovered Shader Graph draft was unavailable and its payload was preserved: " + String(candidate.get("shader_unavailable_reason", "invalid payload")))
	if has_shader and shader_valid:
		var raw_shader: Variant = inner.get("shaderGraph", {})
		shader_studio.document_generation = _document_open_generation
		var restored_shader := shader_studio.restore_recovered_draft(document, raw_shader, not base_match_shader, recovered_draft_slot)
		if restored_shader:
			applied_any = true
		else:
			report("Recovered Shader Graph draft payload was unavailable and was left untouched: " + shader_studio.status_label.text)
	var shader_partial_note := ""
	if applied_any and has_shader and bool(shader_studio.last_recovery_report.get("partial", false)):
		shader_partial_note = " | " + shader_studio.recovery_report_summary(shader_studio.last_recovery_report)
	if has_node and has_shader:
		report("Recovered project + uncommitted Node Graph and Shader Graph drafts from " + recovered_draft_slot + shader_partial_note)
	elif has_shader:
		report("Recovered project + uncommitted Shader Graph draft from " + recovered_draft_slot + shader_partial_note)
	else:
		report("Recovered project + uncommitted Node Graph draft from " + recovered_draft_slot)
	return applied_any


func _offer_recovered_draft(payload: Dictionary, trusted: bool = false) -> bool:
	recovered_draft = {}
	recovered_draft_slot = ""
	var candidate := _inspect_recovered_draft(payload, trusted)
	if candidate.is_empty():
		return false
	return _apply_recovered_draft(candidate)


## Both candidates stay intact; applying one does not delete the other's source.
## Cancelling applies neither and leaves the external autosave recoverable.
func _present_recovered_draft_choice(external: Dictionary, embedded: Dictionary) -> void:
	draft_choice_external = external
	draft_choice_embedded = embedded
	draft_choice_dialog.dialog_text = "Two valid Node Graph drafts were recovered and they differ. Neither has been applied and neither source has been deleted.\n\nEXTERNAL AUTOSAVE\n%s\n\nRECOVERED PROJECT ARTIFACT\n%s\n\nChoose one draft, or keep both and decide later." % [
		String(external.get("summary", "")), String(embedded.get("summary", ""))]
	draft_choice_dialog.popup_centered(Vector2i(680, 340))


func open_new_map_wizard() -> void:
	# Opening the wizard is non-destructive; the pending-edit gate runs when a
	# new map is actually created (_on_wizard_map_created), so an unfinished map
	# is never silently replaced.
	cancel_all_slider_gestures()
	clear_incompatible_preview("page")
	leave_water_paint()
	leave_object_tool()
	cancel_place_object(false)
	move_path_button.set_pressed_no_signal(false)
	find_steam_game()
	var game := game_path.text.strip_edges()
	var vrv := vrv_path.text.strip_edges()
	if mod_registry.last_game_dir != game:
		mod_registry.discover_installed(game, vrv)
	var fallback := tool_root().path_join("map_references/blank_map1/duel_map_27_autosave_01.bzn")
	var parent_dir := _default_new_map_parent_dir()
	new_map_wizard.begin(mod_registry, game, default_new_mod_profile, parent_dir, fallback)
	if has_pending_edit_context():
		# Refuse before any disk write: the wizard can be opened non-destructively
		# while edits are pending, but Create must not mint an orphan map folder
		# that the editor will then decline to open.
		new_map_wizard.set_creation_blocked("Save or discard unsaved edits before creating a new map.")
	set_center_mode(WorkspaceState.CenterMode.NEW_MAP)


## Default destination for a brand-new map: the user's Documents folder (or
## user:// fallback), never the app install or a game-install map folder whose
## release tree is read-only or outside the author's control.
func _default_new_map_parent_dir() -> String:
	return _default_user_directory()


func _on_wizard_map_created(bzn_path: String, engine_id: String, mod_id: String, mission_id: String) -> void:
	if has_pending_edit_context():
		report("New map was not opened: save or discard unsaved edits first.")
		return
	default_new_mod_profile = mod_id
	_save_new_map_default()
	if open_map(bzn_path):
		document.engine_profile = engine_id
		document.mod_profile = mod_id
		document.mission_profile = mission_id
		document.profile_explicit = true
		remember_saved_changes()
		set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
		scene_tree.rebuild()
		sync_actions()
		var compat := validate_playtest_profile()
		if not bool(compat["profileCompatible"]):
			report("Created %s map (%s / %s) at %s [WARN: contains %s object(s): %s — use Target Profile to switch or replace]" % [
				mod_id, mission_id, engine_id, bzn_path.get_base_dir(),
				String(compat["suggestedMod"]).to_upper(), ", ".join(compat["incompatibleOdfs"])])
		else:
			report("Created %s map (%s / %s) at %s" % [mod_id, mission_id, engine_id, bzn_path.get_base_dir()])


func open_target_profile(tab_index: int = 0) -> void:
	target_profile_dialog.begin(document, mod_registry, game_path.text.strip_edges(), vrv_path.text.strip_edges(), default_new_mod_profile, tab_index)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.PROJECT, true)


func _on_mods_settings_changed(new_default: String) -> void:
	if not new_default.is_empty():
		default_new_mod_profile = new_default
		_save_new_map_default()


func _save_new_map_default() -> void:
	var settings := ConfigFile.new()
	settings.load(settings_path)
	settings.set_value("new_map", "default_mod", default_new_mod_profile)
	ConfigValues.save_atomic(settings, settings_path)


func on_document_profile_changed() -> void:
	loaded_objects = null
	scene_view.object_models.clear_models()
	scene_view.object_models.hide()
	top.objects_visible = false
	top.object_marks.clear()
	objects_button.set_pressed_no_signal(false)
	scene_view.tile_material = null
	scene_view.tile_maps.clear()
	scene_view.show_textures(false)
	texture_button.set_pressed_no_signal(false)
	top.queue_redraw()
	if mission_studio.document == document and mission_studio.is_visible_in_tree():
		mission_studio.refresh_all()
	if target_profile_dialog.document == document and target_profile_dialog.is_visible_in_tree():
		target_profile_dialog.refresh_all()
	if object_browser.document == document and object_browser.is_visible_in_tree():
		object_browser.refresh_catalog()
	scene_tree.request_rebuild()
	cancel_place_object(false)
	sync_actions()


func on_document_layers_changed(select_idx: int = -1) -> void:
	if document == null:
		return
	_sync_mask_grayscale_owner()
	layers_panel.refresh(select_idx)
	if studio.document == document:
		var res := studio.sync_from_document(select_idx)
		if String(res.get("status", "")) == "conflict":
			report("Node Graph conflict: %s Open Nodes to Keep Draft or Discard Draft." % String(res.get("reason", "")))
	scene_tree.request_rebuild()
	sync_actions()


func _sync_mask_grayscale_owner() -> void:
	if document == null:
		return
	if document.preview_owner == "mask_grayscale":
		workspace_state.set_preview_owner("mask_grayscale")
		layers_panel.set_mask_grayscale_active(document.mask_grayscale_domain())
	elif workspace_state.active_preview_owner == "mask_grayscale":
		workspace_state.set_preview_owner(document.preview_owner)
		layers_panel.set_mask_grayscale_active("")


func _sync_workspace_preview_owner() -> void:
	_sync_mask_grayscale_owner()


## A visualization can end without any layer mutation (Gray View exit, or a
## history step that removed the displayed mask): follow the document instead of
## leaving a stale preview owner or a checked Gray box behind.
func _on_document_preview_state_changed() -> void:
	_sync_workspace_preview_owner()
	layers_panel.refresh()
	sync_actions()


func _on_document_sculpt_changed(_uid: int) -> void:
	if document != null:
		_sync_mask_grayscale_owner()
		layers_panel.refresh()
		sync_actions()
		if document.sculpt_stroke_active and document.has_preview():
			workspace_state.set_preview_owner("sculpt")
		if document.color_stroke_active and document.has_preview():
			workspace_state.set_preview_owner("color")


func _on_document_color_changed(_uid: int) -> void:
	if document != null:
		_sync_mask_grayscale_owner()
		layers_panel.refresh()
		sync_actions()


func on_document_environment_changed() -> void:
	if document == null:
		return
	if scene_view.env_preview_enabled:
		scene_view.apply_environment_preview(document.effective_environment(), true)
	environment_studio.refresh_all()
	scene_tree.request_rebuild()
	sync_actions()


func open_environment_studio() -> void:
	if not _require_document("open Environment Studio"):
		return
	environment_studio.begin(document, scene_view.env_preview_enabled)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.ENVIRONMENT, true)


func _default_user_directory() -> String:
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if not docs.is_empty() and DirAccess.dir_exists_absolute(docs):
		return docs
	var user_root := OS.get_user_data_dir()
	if not user_root.is_empty():
		DirAccess.make_dir_recursive_absolute(user_root)
	return user_root


func _dialog_dir_needs_default(current: String) -> bool:
	var c := current.strip_edges().replace("\\", "/").simplify_path().trim_suffix("/")
	if c.is_empty() or c.begins_with("res://"):
		return true
	var low := c.to_lower()
	var res_dir := ProjectSettings.globalize_path("res://").replace("\\", "/").simplify_path().trim_suffix("/").to_lower()
	var app_root := tool_root().replace("\\", "/").simplify_path().trim_suffix("/").to_lower()
	return low == res_dir or low == app_root


func _ensure_dialog_dir(dialog: FileDialog) -> void:
	if dialog != null and _dialog_dir_needs_default(dialog.current_dir):
		dialog.current_dir = _default_user_directory()


func _show_open_dialog() -> void:
	_ensure_dialog_dir(open_dialog)
	open_dialog.popup_centered_ratio(0.72)


func _open_save_dialog() -> void:
	if document == null:
		return
	_ensure_dialog_dir(save_dialog)
	save_dialog.current_file = document.package.source_path.get_file().get_basename() + ".bzmag"
	save_dialog.popup_centered_ratio(0.72)


func request_save() -> void:
	if not _require_document("save the project"):
		return
	var entries := _enumerate_document_drafts()
	if not entries.is_empty():
		var has_node := false
		var has_shader := false
		for entry_v in entries:
			var family := String((entry_v as Dictionary).get("family", ""))
			if family == "node":
				has_node = true
			elif family == "shader":
				has_shader = true
		if has_node and has_shader:
			draft_save_dialog.title = "Uncommitted Node and Shader Drafts"
		elif has_shader:
			draft_save_dialog.title = "Uncommitted Shader Graph Draft"
		else:
			draft_save_dialog.title = "Uncommitted Node Graph Draft"
		draft_save_dialog.dialog_text = _draft_decision_text(entries)
		draft_save_dialog.ok_button_text = "Commit Drafts & Save"
		Wintage.popup_fit(draft_save_dialog, 540, 240)
		draft_save_dialog.popup_centered()
		return
	_open_save_dialog()


func select_path(index: int) -> void:
	selected_path_point = -1
	if index <= 0:
		move_path_button.set_pressed_no_signal(false)
	var pidx := path_index_for_item(index)
	workspace_state.select_path(pidx, -1)
	var path := document.path_at(pidx)
	draw_path(path)
	if index > 0:
		if workspace_state.active_inspector_context == WorkspaceState.InspectorContext.PATH:
			path_inspector.show_path(document, pidx)
		report("%s · %d points · native path type %d" % [path["name"], path["points"].size(), path["type"]])
	sync_actions()


func draw_path(path: Dictionary) -> void:
	if not bool(workspace_state.editor_visibility.get("paths", true)):
		top.path_overlay = {}
		top.extra_paths.clear()
		top.queue_redraw()
		scene_view.extra_paths.clear()
		scene_view.show_path({})
		return
	var primary_index := path_index_for_item(path_list.selected)
	var extras: Array[Dictionary] = []
	for idx in selected_extra_paths:
		if idx != primary_index:
			var extra := document.path_at(idx)
			if not extra.is_empty():
				extras.append(extra)
	top.selected_path_point = selected_path_point
	scene_view.selected_path_point = selected_path_point
	top.extra_paths = extras
	scene_view.extra_paths = extras
	top.path_overlay = path
	top.queue_redraw()
	scene_view.show_path(path, true)


func set_extra_path_selection(indices: Array[int]) -> void:
	selected_extra_paths = indices.duplicate()
	if document != null:
		draw_path(document.path_at(path_index_for_item(path_list.selected)))


func open_mission_studio() -> void:
	if not _require_document("open Mission Studio"):
		return
	mission_studio.begin(document, _world_anchor())
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.MISSION, true)


func refresh_path_list(reset := false) -> void:
	var slot := -1 if reset else path_index_for_item(path_list.selected)
	var selected := 0
	var point := -1 if reset else selected_path_point
	path_list.clear()
	path_list.add_item("Path overlay")
	for index in document.path_indices():
		path_list.add_item(document.path_at(index)["name"])
		var item := path_list.item_count - 1
		path_list.set_item_metadata(item, index)
		if index == slot:
			selected = item
	path_list.select(selected)
	path_list.disabled = path_list.item_count <= 1
	select_path(selected)
	if selected > 0 and point >= 0:
		var path := document.path_at(slot)
		selected_path_point = mini(point, path["points"].size() - 1)
		draw_path(path)
	if mission_studio.document == document:
		mission_studio.refresh_all()
	scene_tree.rebuild()


func path_index_for_item(item: int) -> int:
	return int(path_list.get_item_metadata(item)) if item > 0 and item < path_list.item_count else -1


func start_new_path() -> void:
	if not _require_document("create an AI path"):
		return
	path_inspector.show_new_path(document, _world_anchor())
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.PATH, true)


func select_created_path(index: int) -> void:
	for item in range(1, path_list.item_count):
		if path_index_for_item(item) == index:
			path_list.select(item)
			select_path(item)
			return


func inspect_path() -> void:
	if not _require_document("edit AI paths"):
		return
	if path_list.selected > 0:
		path_inspector.show_path(document, path_index_for_item(path_list.selected))
	else:
		path_inspector.show_path(document, -1)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.PATH, true)


func focus_path_index(index: int) -> void:
	if document == null:
		return
	var p := document.path_at(index)
	if p.is_empty():
		return
	var pts: PackedVector2Array = p["points"]
	if pts.is_empty():
		return
	var c := MissionProfiles.centroid(pts)
	var terrain := document.package.terrain
	var samp := Vector2(c.x / terrain.SPACING - float(terrain.origin.x), c.y / terrain.SPACING - float(terrain.origin.y))
	scene_view.center = scene_view.point_world(samp)
	scene_view.update_camera()
	set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)


func _toggle_move_paths(enable: bool) -> void:
	if enable and not _require_document("move path points"):
		move_path_button.set_pressed_no_signal(false)
		return
	move_path_button.set_pressed_no_signal(enable)
	path_tool_changed(true)


func path_tool_changed(announce := true) -> void:
	if document == null:
		if move_path_button.button_pressed:
			move_path_button.set_pressed_no_signal(false)
			if announce:
				_require_document("move path points")
		return
	if move_path_button.button_pressed:
		leave_object_tool()
		leave_water_paint()
		cancel_place_object(false)
		if workspace_state.center_mode in [WorkspaceState.CenterMode.NODES, WorkspaceState.CenterMode.NEW_MAP, WorkspaceState.CenterMode.SETTINGS]:
			set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
		workspace_state.set_tool(WorkspaceState.Tool.PATH_MOVE)
	else:
		if workspace_state.active_tool == WorkspaceState.Tool.PATH_MOVE:
			workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)
	set_cursor(cursor)
	if announce:
		report("Drag a path point. Shift+click appends a point. Delete removes the selected point." if move_path_button.button_pressed else "Terrain brush ready.")


func start_point_drag(panel: Control, pixel: Vector2, append: bool) -> void:
	var path := document.path_at(path_index_for_item(path_list.selected))
	if append:
		var sample: Vector2 = panel.sample_at(pixel)
		if sample.x >= 0:
			var point := scene_view.point_world(sample)
			var points: PackedVector2Array = path["points"].duplicate()
			points.append(Vector2(point.x, point.z))
			submit_path_points(path, points)
		return
	var best := 16.0
	var nearest := -1
	var points: PackedVector2Array = path["points"]
	for index in points.size():
		var distance: float = pixel.distance_to(panel.path_point_pixel(points[index]))
		if distance < best:
			best = distance
			nearest = index
	if nearest < 0:
		return
	selected_path_point = nearest
	path_drag_view = panel
	path_draft = path.duplicate(true)
	draw_path(path_draft)
	sync_actions()


func preview_path_point(sample: Vector2) -> void:
	if sample.x < 0:
		return
	var point := scene_view.point_world(sample)
	var xz := Vector2(point.x, point.z)
	if snap_path_drag:
		xz = MissionProfiles.snap_point(xz, document.package.terrain)
	path_draft["points"][selected_path_point] = xz
	draw_path(path_draft)


func finish_point_drag(commit: bool) -> void:
	path_drag_view = null
	if commit:
		submit_path_points(path_draft, path_draft["points"])
	draw_path(document.path_at(path_index_for_item(path_list.selected)))
	path_draft = {}
	sync_actions()


func delete_path_point() -> void:
	var path := document.path_at(path_index_for_item(path_list.selected))
	var points: PackedVector2Array = path["points"].duplicate()
	points.remove_at(selected_path_point)
	submit_path_points(path, points)


func submit_path_points(path: Dictionary, points: PackedVector2Array) -> void:
	if not document.edit_path(path_index_for_item(path_list.selected), path["name"], points, path["type"]):
		report(document.error)


func request_export() -> void:
	if not _require_document("export a native map"):
		return
	export_dialog.title = "Choose parent folder for a new native snapshot"
	_ensure_dialog_dir(export_dialog)
	export_dialog.popup_centered_ratio(0.72)


func save_project(path: String) -> void:
	# Mandatory content revalidation: a timestamp-preserving external edit must
	# be caught before a save silently adopts those bytes as ours. A conflict
	# already announced by the watcher stays a conflict until reload, so a
	# second save cannot slip through just because this poll found nothing new.
	var verification := map_watch.verify_now()
	if map_watch.has_unresolved_conflict():
		_quit_after_save = false
		# Auto-capture a recovery snapshot before refusing: local edits survive
		# even if the user cannot save through the ordinary source-guarded path.
		var writer_recovery := Snapshots.new()
		var source_folder := document.package.source_path.get_base_dir()
		var recovery_name := "recovery-%s-%s.bzmag" % [str(Time.get_unix_time_from_system()).replace(".", ""), writer_recovery.nonce().left(8)]
		var recovery_path := path.get_base_dir().path_join(recovery_name)
		# The recovery record validates against the members that exist now; a
		# removed member is absent from both sides, never a placeholder hash.
		var observed := {}
		for name: String in map_watch.baseline:
			var member_path := source_folder.path_join(name)
			if FileAccess.file_exists(member_path):
				observed[name] = FileAccess.get_sha256(member_path)
		for name: String in map_watch.unresolved:
			var member_path := source_folder.path_join(name)
			if FileAccess.file_exists(member_path):
				observed[name] = FileAccess.get_sha256(member_path)
		# Uncommitted Node Graph and Shader Graph drafts are user state too:
		# without them the snapshot would authorize a reload that silently drops
		# the graph work. Fingerprints include the whole authored state.
		var draft := _studio_draft_record()
		var draft_note := (" including the " + _draft_summary_note()) if not draft.is_empty() else ""
		var saved_recovery := writer_recovery.save_recovery_snapshot(document, recovery_path, observed, draft)
		if not saved_recovery:
			# The selected folder may be read-only (a game install or a locked
			# Workshop map). Keep the local edits in the writable per-user
			# autosave store as a real project slot so Recover Autosave finds it
			# after a restart, including a custom autosave root.
			var fallback_writer := AutoSaveStore.new()
			var fallback_slot := fallback_writer.publish_conflict_snapshot(document, autosave_root(), observed, draft, AUTOSAVE_KEEP)
			if not fallback_slot.is_empty():
				recovery_path = fallback_slot
				saved_recovery = true
				writer_recovery.recovery_classification = fallback_writer.snapshot_classification
				writer_recovery.recovery_reason = fallback_writer.snapshot_reason
				writer_recovery.recovery_dependencies = fallback_writer.snapshot_dependencies.duplicate()
			elif not fallback_writer.error.is_empty():
				writer_recovery.error = fallback_writer.error
		if saved_recovery:
			var recovery_classification := String(writer_recovery.recovery_classification)
			var complete := RecoveryState.guard_authorizes_discard(recovery_classification)
			if complete:
				recovery_guard = {
					"path": recovery_path,
					"sha256": FileAccess.get_sha256(recovery_path),
					"fingerprint": document.recovery_state_fingerprint(draft),
					"generation": document.edit_revision,
					"classification": recovery_classification,
					"dependencies": writer_recovery.recovery_dependencies.duplicate(),
				}
				report("Save refused: external changes on disk (%s). Local edits%s preserved in %s as a %s recovery. Reload from disk to take the disk version, then reopen this recovery snapshot to restore your work." % ["; ".join(Array(map_watch.describe(verification))), draft_note, recovery_path, recovery_classification])
			else:
				# A partial artifact preserves the bytes but cannot reproduce the
				# editable document without the live source. It must never authorize
				# discarding the only complete local state.
				recovery_guard = {}
				report("Save refused: external changes on disk (%s). Local edits%s preserved in %s as a %s recovery (%s). Reload From Disk will not discard the open document until a complete baseline is available." % ["; ".join(Array(map_watch.describe(verification))), draft_note, recovery_path, recovery_classification, String(writer_recovery.recovery_reason)])
		else:
			report("Save refused: external changes on disk (%s). Recovery snapshot failed: %s" % ["; ".join(Array(map_watch.describe(verification))), writer_recovery.error])
		return
	var writer := Snapshots.new()
	if writer.save_project(document, path):
		remember_saved_changes()
		# Our own bytes are now on disk; adopt them so the watcher never reports
		# our save as an external modification.
		if String(path) == document.package.source_path:
			map_watch.adopt_current_state()
		else:
			map_watch.watch(document.package.source_path.get_base_dir(), document.package.files, document.package.source_path)
		add_favorite(path.get_base_dir())
		sync_actions()
		var remaining_node := _has_node_studio_draft()
		var remaining_shader := _has_shader_studio_draft()
		var notes: PackedStringArray = []
		if remaining_node:
			notes.append("uncommitted Node Graph draft not included; click Keep Layers in Nodes to commit")
		if remaining_shader:
			notes.append("uncommitted Shader Graph draft not included; click Keep Shader Layer in Shader Graph to commit")
		if not notes.is_empty():
			report("Saved " + path + " [NOTE: " + "; ".join(notes) + "]")
		else:
			report("Saved " + path)
		if _quit_after_save:
			if remaining_node or remaining_shader:
				_quit_after_save = false
				report("Exit cancelled: uncommitted draft is still open after saving.")
			else:
				_quit_after_save = false
				_terminate()
	else:
		_quit_after_save = false
		report(writer.error)


func export_package(folder: String) -> void:
	var writer := Snapshots.new()
	var name := document.package.source_path.get_file().get_basename()
	var target := folder.path_join(name + "-bzmag-" + writer.nonce().left(8))
	_ensure_game_dir_discovered()
	var export_game := game_path.text.strip_edges()
	var require_stock_export := valid_game(export_game) or not document.asset_profile.is_empty()
	var export_options := {
		"export_dependencies": true,
		"game_dir": export_game,
		"vrv_dir": vrv_path.text.strip_edges(),
		"registry": mod_registry,
		"require_stock_resolution": require_stock_export,
	}
	if writer.export_native(document, target, export_options):
		add_favorite(folder)
		var compat := validate_playtest_profile()
		var status_tag := String(compat.get("validationStatus", "UNKNOWN"))
		report("Exported and re-imported %s | Compatibility: %s%s" % [
			target, status_tag, object_count_notice("Format verified")])
	else:
		report(writer.error)


func object_count_notice(suffix: String) -> String:
	if document == null or (document.object_additions.is_empty() and document.object_removals.is_empty()):
		return " | " + suffix
	var status_label := Layouts.capability_status(document.package.layout_id, Layouts.EDIT_OBJECT_COUNT)
	if status_label in ["NATIVE", "BAKED"]:
		return " | Added %d and removed %d objects (%s on 2.0.185; %s)" % [
			document.object_additions.size(), document.object_removals.size(), status_label, suffix]
	return " | Adding %d and removing %d objects is %s: undo count edits before Playtest. %s" % [
		document.object_additions.size(), document.object_removals.size(), status_label, suffix]


func report(msg: String) -> void:
	status.text = msg
	status.tooltip_text = msg
	if not msg.is_empty():
		diagnostics_lines.append(msg)
		if diagnostics_lines.size() > 120:
			diagnostics_lines.remove_at(0)
		diagnostics_drawer.text = "\n".join(diagnostics_lines)


func tool_root() -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path() if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()


func asset_adapter() -> String:
	var built := tool_root().path_join("build/object-preview/mesh-preview.exe")
	var bundled := tool_root().path_join("tools/mesh-preview.exe")
	if OS.has_feature("editor"):
		return built
	return bundled if FileAccess.file_exists(bundled) else built


func toggle_objects() -> void:
	workspace_state.set_editor_visibility("objects", objects_button.button_pressed)
	scene_tree.sync_visibility_buttons(objects_button.button_pressed, bool(workspace_state.editor_visibility.get("paths", true)), water_button.button_pressed)
	if not objects_button.button_pressed:
		scene_view.object_models.hide()
		top.objects_visible = false
		object_tool.update_anchors()
		top.queue_redraw()
		return
	if loaded_objects == document:
		scene_view.object_models.show()
		top.objects_visible = true
		object_tool.update_anchors()
		top.queue_redraw()
		return
	start_asset_scan("objects", objects_button)


func toggle_textures() -> void:
	if not texture_button.button_pressed or scene_view.tile_material:
		scene_view.show_textures(texture_button.button_pressed)
		sync_actions()
		return
	start_asset_scan("textures", texture_button)


## Decodes the 16 TRN slot images for the Textures panel without touching the
## 3D preview. The panel shows real tile thumbnails as soon as a document is
## open instead of color swatches that look like texture content.
func start_tile_thumbnails() -> void:
	if document == null or document.package == null or document.package.terrain == null:
		return
	if object_thread != null and object_thread.is_started():
		return
	var adapter := asset_adapter()
	if not FileAccess.file_exists(adapter):
		return
	if not find_steam_game():
		return
	var game := game_path.text.strip_edges()
	var vrv := vrv_path.text.strip_edges()
	if mod_registry.last_game_dir != game:
		mod_registry.discover_installed(game, vrv)
	var env := mod_registry.resolve_content_environment(document, game, vrv)
	tile_worker = TerrainTextures.new()
	asset_kind = "tile_thumbs"
	active_object_scan = document
	var task := tile_worker.load_slot_images.bind(game, String(env["mapFolder"]), adapter,
		document.effective_tile_textures_dict(), env["linkedFolders"] + env["modAssetRoots"], String(env["modProfile"]))
	if object_thread.start(task) != OK:
		tile_worker = null
		asset_kind = ""
		active_object_scan = null


func start_asset_scan(kind: String, button: Button) -> void:
	if object_thread != null and object_thread.is_started():
		pending_asset_kind = kind
		pending_asset_button = button
		return
	var adapter := asset_adapter()
	if not FileAccess.file_exists(adapter):
		report("Native asset preview needs the local VRV adapter. Run Build-ObjectPreview.ps1.")
		button.set_pressed_no_signal(false)
		return
	if not find_steam_game():
		report("Choose the game folder in Settings to preview native assets.")
		button.set_pressed_no_signal(false)
		return
	active_object_scan = document
	asset_kind = kind
	var game := game_path.text.strip_edges()
	var vrv := vrv_path.text.strip_edges()
	if mod_registry.last_game_dir != game:
		mod_registry.discover_installed(game, vrv)
	var env := mod_registry.resolve_content_environment(document, game, vrv)
	var folder := String(env["mapFolder"])
	var extra_roots: Array = env["linkedFolders"] + env["modAssetRoots"]
	var active_mod := String(env["modProfile"])
	var task: Callable
	if kind == "objects":
		asset_worker = NativeAssets.new()
		var scan_objects: Array = []
		for v in document.object_count():
			scan_objects.append({
				"odf": document.object_odf(v),
				"transform": document.object_transform(v),
			})
		task = asset_worker.load_objects.bind(game, folder, adapter, scan_objects, extra_roots, active_mod)
	else:
		tile_worker = TerrainTextures.new()
		task = tile_worker.load_native.bind(game, folder, adapter, document.package.terrain, document.effective_tile_textures_dict(), extra_roots, active_mod)
	if object_thread.start(task) == OK:
		report("Loading native meshes and materials…" if kind == "objects" else "Loading native terrain textures…")
	else:
		report("Unable to start native asset preview.")
		button.set_pressed_no_signal(false)
	sync_actions()


func _update_conflict_badge() -> void:
	if map_watch.has_unresolved_conflict():
		conflict_badge.text = "[EXTERNAL CONFLICT]"
		conflict_badge.tooltip_text = "Disk changed outside the editor; use File > Merge External Changes to combine terrain height and colour edits, or reload to take the disk version"
	else:
		conflict_badge.text = ""


## Opens the production three-way terrain merge. The dialog previews without
## touching the document; the commit is revalidated against the exact previewed
## baseline, local generation and external identity.
func open_merge_dialog() -> void:
	if document == null:
		report("Open a map before merging external changes.")
		return
	# One dock-hosted surface: activate the existing Merge panel as a tab in
	# the right-bottom zone. The model, decisions and signals stay the same
	# object, so no duplicate merge implementation exists.
	right_bottom_host.visible = true
	dock_layout.move_panel_to_zone("merge", DockLayout.ZONE_RIGHT_BOTTOM)
	merge_dialog.begin(document)
	dock_layout.set_panel_available("merge", true)
	dock_layout.reconcile_zone_tabs(DockLayout.ZONE_RIGHT_BOTTOM)
	if merge_dialog.get_parent() is TabContainer:
		var tab_stack := merge_dialog.get_parent() as TabContainer
		var merge_tab := tab_stack.get_tab_idx_from_control(merge_dialog)
		if merge_tab >= 0:
			tab_stack.current_tab = merge_tab


func _on_merge_dismissed() -> void:
	dock_layout.set_panel_available("merge", false)


## Publishes the dialog's non-destructive merge plan to the Top View, which
## draws the conflict heatmap. An empty or refused plan retires both the overlay
## and any in-flight viewport selection.
func _on_merge_plan_changed(merge_plan: Dictionary) -> void:
	if merge_region_select_tool or merge_region_selecting:
		# Recheck or any plan publication retires an in-flight viewport drag: the
		# rectangle would otherwise resolve against a preview the user replaced.
		cancel_merge_region_selection()
	if top != null:
		top.merge_plan = merge_plan if not merge_plan.is_empty() and bool(merge_plan.get("ok", false)) else {}
		if top.merge_plan.is_empty():
			merge_region_select_tool = false
			merge_region_selecting = false
			merge_region_view = null
			merge_region_anchor = Vector2(-1, -1)
			merge_region_end = Vector2(-1, -1)
			top.merge_region_rect = Rect2i()
			top.apply_merge_overlay({})
		top.queue_redraw()


func _on_merge_overlay_reset(status: Dictionary) -> void:
	if top != null:
		top.apply_merge_overlay(status)
		if status.is_empty():
			top.apply_merge_preview({})
			if scene_view != null:
				scene_view.apply_merge_preview({})


func _on_merge_overlay_delta(delta: Dictionary) -> void:
	if top != null:
		top.apply_merge_overlay_delta(delta)


func _on_merge_overlay_selection(selection: Dictionary) -> void:
	if top != null:
		top.apply_merge_selection(selection)


func _on_merge_overlay_settings(settings: Dictionary) -> void:
	if top != null:
		top.apply_merge_settings(settings)


func _on_merge_composed_preview(preview: Dictionary) -> void:
	if top != null:
		top.apply_merge_preview(preview)
	if scene_view != null:
		scene_view.apply_merge_preview(preview)


## The dialog asks for one viewport rectangle; the drag is handled by the same
## production view input path as mask selection, so a real mouse works.
func _on_merge_region_select_requested() -> void:
	if document == null or merge_dialog.plan.is_empty():
		return
	merge_region_select_tool = true
	merge_region_selecting = false
	merge_region_view = null
	merge_region_anchor = Vector2(-1, -1)
	merge_region_end = Vector2(-1, -1)
	top.merge_region_rect = Rect2i()
	top.queue_redraw()
	report("Drag a rectangle in the Top View to select merge conflicts (%s mode); Escape or right-click cancels." % merge_dialog.selection_mode)
	sync_actions()


func _merge_region_current_rect() -> Rect2i:
	if document == null or merge_region_anchor.x < 0 or merge_region_end.x < 0:
		return Rect2i()
	var low := Vector2i(merge_region_anchor).min(Vector2i(merge_region_end))
	var high := Vector2i(merge_region_anchor).max(Vector2i(merge_region_end))
	var dimensions: Vector2i = document.package.terrain.dimensions
	low = low.clamp(Vector2i.ZERO, dimensions - Vector2i.ONE)
	high = high.clamp(Vector2i.ZERO, dimensions - Vector2i.ONE)
	return Rect2i(low, high - low + Vector2i.ONE)


func cancel_merge_region_selection() -> void:
	if not merge_region_select_tool and not merge_region_selecting:
		return
	merge_region_select_tool = false
	merge_region_selecting = false
	merge_region_view = null
	merge_region_anchor = Vector2(-1, -1)
	merge_region_end = Vector2(-1, -1)
	top.merge_region_rect = Rect2i()
	top.queue_redraw()
	report("Merge region selection cancelled.")


## The accepted merge adopted the external package identity. The watcher must
## document that identity, otherwise the resolution itself looks like a conflict.
func _on_merge_applied(result: Dictionary) -> void:
	if document == null:
		return
	# The transaction carries the document it actually changed. A result for a
	# document that is no longer open must not rebind the watcher or the status of
	# the current map.
	if int(result.get("documentId", -1)) != int(document.document_id):
		report("A merge finished for a document that is no longer open; the current map was not changed.")
		return
	map_watch.watch(document.package.source_path.get_base_dir(), document.package.files, document.package.source_path)
	external_change_announced = ""
	external_change_state = ExternalChange.STATE_UNCHANGED
	external_change_report = {}
	_update_conflict_badge()
	sync_actions()
	if bool(result.get("identityOnly", false)):
		report("Accepted the external native file identity: the decoded height, colour and protected material values were already equivalent, and local edits were preserved. Undo restores the previous file identity.")
		return
	var counts: Dictionary = result.get("counts", {})
	report("Merged external terrain: heights %d external-only / %d local-only / %d identical / %d decided conflicts; colour %d external-only / %d local-only / %d identical / %d decided conflicts. Undo restores the pre-merge state." % [
		int(counts.get("externalOnly", 0)), int(counts.get("localOnly", 0)),
		int(counts.get("converged", 0)), int(counts.get("conflicts", 0)),
		int(counts.get("colourExternalOnly", 0)), int(counts.get("colourLocalOnly", 0)),
		int(counts.get("colourConverged", 0)), int(counts.get("colourConflicts", 0))])


## Commit and its Undo/Redo move the documented source identity with the chosen
## side. Rebind the watcher so the badge reflects the identity the document now
## holds instead of the one from before the merge.
func _on_document_merge_state_changed() -> void:
	if document == null:
		return
	map_watch.watch(document.package.source_path.get_base_dir(), document.package.files, document.package.source_path)
	external_change_announced = ""
	_update_conflict_badge()
	sync_actions()


func focus_merge_sample(index: int) -> void:
	if document == null:
		return
	var dimensions: Vector2i = document.package.terrain.dimensions
	if index < 0 or index >= dimensions.x * dimensions.y:
		return
	var point := Vector2i(index % dimensions.x, index / dimensions.x)
	push_view_history()
	scene_view.center = scene_view.point_world(Vector2(float(point.x), float(point.y)))
	scene_view.update_camera()
	report("Merge conflict at sample (%d, %d)." % [point.x, point.y])


## Reports external changes to the open package without ever acting on them. The
## watcher is interval-gated and debounces a candidate until it is stable, so a
## half-written file from another tool is never announced.
func poll_external_change() -> void:
	if document == null:
		return
	var report_now: Dictionary = map_watch.poll(Time.get_ticks_msec())
	if not bool(report_now.get("scanned", false)):
		return
	external_change_report = report_now
	external_change_state = String(report_now.get("state", ExternalChange.STATE_UNCHANGED))
	_update_conflict_badge()
	if external_change_state == ExternalChange.STATE_SELF_WRITTEN or external_change_state == ExternalChange.STATE_UNCHANGED:
		return
	if external_change_state == ExternalChange.STATE_PENDING:
		return
	var findings := map_watch.describe(report_now)
	var summary := "; ".join(Array(findings))
	# Announce each distinct settled conflict set once. The signature carries the
	# observed bytes, so a second distinct change to the same member is never
	# hidden behind identical prose.
	var signature := map_watch.conflict_signature()
	if signature == external_change_announced:
		return
	external_change_announced = signature
	var conflict := has_unsaved_changes()
	if conflict:
		report("External changes detected (%s). Your unsaved edits are untouched; a refused save preserves them in a recovery snapshot, and Reload From Disk only discards them once that snapshot of the same state exists." % summary)
	else:
		report("External changes detected (%s). Use File > Reload From Disk to load the version on disk." % summary)


## Reloads the open package from disk. Non-destructive by contract: it refuses to
## throw away unsaved work unless that exact state is provably preserved in a
## verified complete recovery artifact, and it never runs while a gesture is in
## flight. The separate explicit-discard action is the only bypass.
func reload_from_disk() -> void:
	_reload_from_disk(false)


func request_discard_reload() -> void:
	if not _require_document("reload from disk"):
		return
	if not has_unsaved_changes():
		_reload_from_disk(true)
		return
	if document.has_active_edit_gesture() or paint_view != null or object_tool.drag_view != null or path_drag_view != null:
		report("Discard and reload refused: finish the active edit or preview first.")
		return
	var state := document.recovery_state_fingerprint(_studio_draft_record())
	if state.is_empty():
		report("Discard and reload refused: the current editor state has no fingerprint, so a stale confirmation could not be detected.")
		return
	pending_discard_reload = true
	pending_discard_document_id = document.document_id
	pending_discard_state = state
	pending_discard_revision = document.edit_revision
	confirmation.title = "Discard unsaved changes"
	confirmation.dialog_text = "Discard every unsaved edit and reload the version on disk? This cannot be undone. Capture a recovery snapshot first if the local work matters."
	Wintage.popup_fit(confirmation, 540, 200)
	confirmation.popup_centered()


func _reload_from_disk(force_discard: bool) -> void:
	if not _require_document("reload from disk"):
		return
	if document.has_active_edit_gesture() or paint_view != null or object_tool.drag_view != null or path_drag_view != null:
		report("Reload from disk refused: finish the active edit or preview first.")
		return
	if has_unsaved_changes() and not force_discard:
		var preserved := false
		var guard_path := String(recovery_guard.get("path", ""))
		var guard_sha := String(recovery_guard.get("sha256", ""))
		var guard_classification := String(recovery_guard.get("classification", ""))
		if not recovery_guard.is_empty() and guard_path != "" and not guard_sha.is_empty() \
			and int(recovery_guard.get("generation", -1)) == document.edit_revision \
			and String(recovery_guard.get("fingerprint", "")) == document.recovery_state_fingerprint(_studio_draft_record()) \
			and RecoveryState.guard_authorizes_discard(guard_classification) \
			and FileAccess.file_exists(guard_path):
			var verified_guard := _verify_recovery_guard(guard_path, guard_sha, String(recovery_guard.get("fingerprint", "")), int(recovery_guard.get("generation", -1)))
			preserved = bool(verified_guard.get("ok", false))
			if preserved:
				guard_classification = String(verified_guard.get("classification", guard_classification))
		if not preserved:
			report("Reload from disk refused: unsaved changes would be discarded. A complete recovery of the current state (not a partial fallback) is required first.")
			return
		report("Unsaved work is preserved in %s as a %s recovery; reloading the disk version." % [guard_path, guard_classification])
	elif has_unsaved_changes():
		report("Discarding unsaved edits by explicit request; no recovery guard is being used.")
	var path := document.package.source_path
	# Reload is the explicit "take disk bytes" route, so a detected external
	# change is the reason to proceed, never a reason to refuse.
	if not open_map(path):
		return
	external_change_announced = ""
	report("Reloaded %s from disk." % path.get_file())


## Re-reads the guard artifact instead of trusting the in-memory guard record.
## The hash, the parse and the classification come from ONE byte observation, so
## the artifact that passed the digest check is exactly the artifact that is
## classified and authorized -- a later replacement cannot inherit the decision.
## The file must still be the same edited state, for the same source, and its
## embedded baseline must decode with a complete classification. A partial
## artifact can preserve bytes but never authorizes discarding the open document.
func _verify_recovery_guard(guard_path: String, expected_sha: String, expected_fingerprint: String, expected_generation: int) -> Dictionary:
	# Refuse by FILE LENGTH: the artifact is user-replaceable, and a stray huge
	# file must never be materialized just because Reload re-checks its guard.
	var handle := FileAccess.open(guard_path, FileAccess.READ)
	if handle == null:
		return {"ok": false, "reason": "The recovery artifact could not be read."}
	var length := handle.get_length()
	if length <= 0 or length > 64 * 1024 * 1024:
		handle.close()
		return {"ok": false, "reason": "The recovery artifact could not be read."}
	var bytes := handle.get_buffer(length)
	handle.close()
	if bytes.size() != length:
		return {"ok": false, "reason": "The recovery artifact could not be read."}
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return {"ok": false, "reason": "The recovery artifact could not be hashed."}
	context.update(bytes)
	if context.finish().hex_encode() != expected_sha:
		return {"ok": false, "reason": "The recovery artifact changed after it was captured."}
	var parsed: Variant = _parse_json_text(bytes.get_string_from_utf8())
	if not parsed is Dictionary:
		return {"ok": false, "reason": "The recovery artifact is not valid JSON."}
	var record: Dictionary = parsed
	# A valid-JSON artifact is still untrusted data: null or container values in
	# these fields must read as absent, never as an Invalid-call constructor error.
	if not RecoveryState._as_bool(record.get("recovery", false)):
		return {"ok": false, "reason": "The artifact is not a recovery snapshot."}
	if document == null or RecoveryState._as_string(record.get("source", "")) != document.package.source_path:
		return {"ok": false, "reason": "The recovery artifact belongs to a different source."}
	if RecoveryState._as_string(record.get("stateFingerprint", "")) != expected_fingerprint:
		return {"ok": false, "reason": "The recovery artifact records a different editor state."}
	if RecoveryState._as_int(record.get("editGeneration", -1)) != expected_generation:
		return {"ok": false, "reason": "The recovery artifact belongs to a different edit generation."}
	var classification := RecoveryState.classify_artifact(record, guard_path.get_base_dir())
	var kind := String(classification.get("classification", RecoveryState.CLASSIFICATION_FAILED))
	if not RecoveryState.guard_authorizes_discard(kind):
		return {"ok": false, "reason": String(classification.get("reason", "The recovery artifact is incomplete."))}
	return {"ok": true, "classification": kind, "reason": String(classification.get("reason", "")), "dependencies": classification.get("dependencies", [])}


func poll_objects() -> void:
	if object_thread == null or not object_thread.is_started() or object_thread.is_alive():
		return
	var result: Variant = object_thread.wait_to_finish()
	asset_worker = null
	if document == active_object_scan and result is Dictionary and asset_kind == "objects":
		var count := scene_view.object_models.display(result)
		for index in document.object_count():
			scene_view.object_models.set_instance_transform(index, document.object_transform(index))
		loaded_objects = document
		scene_view.object_models.show()
		top.object_marks = result["instances"]
		top.objects_visible = true
		object_tool.update_anchors()
		top.queue_redraw()
		report("Native models %d / %d · %d verified pool definitions · %d unresolved ODFs" % [
			count, document.object_count(), result["pools"], result["missing"].size()])
	elif asset_kind == "tile_thumbs" and result is Array and document == active_object_scan:
		var slot_images: Array[Image] = []
		for img_v in result:
			if img_v is Image:
				slot_images.append(img_v as Image)
		if slot_images.size() == 16:
			textures_panel.set_decoded_textures(slot_images)
	elif document == active_object_scan and result is Dictionary and asset_kind == "textures":
		if not result.is_empty():
			var decoded_imgs: Array[Image] = []
			for img_v in result.get("textures", []):
				if img_v is Image:
					decoded_imgs.append(img_v as Image)
			textures_panel.set_decoded_textures(decoded_imgs)
			var avail_list: Array[String] = []
			for a_v in result.get("available_textures", []):
				avail_list.append(String(a_v))
			if not avail_list.is_empty():
				textures_panel.set_available_textures(avail_list)
			scene_view.tile_material = tile_worker.material(result, document.package.terrain)
		if scene_view.tile_material:
			scene_view.tile_maps = {"slots": result["slots"], "colors": result["colors"], "weights": result["weights"]}
			scene_view.show_textures(true)
			report("Loaded %d native texture slots. Terrain repeat is approximate." % result["loaded"])
		else:
			texture_button.set_pressed_no_signal(false)
			report("No supported native terrain textures were found.")
	tile_worker = null
	active_object_scan = null
	var next_kind := pending_asset_kind
	var next_button := pending_asset_button
	pending_asset_kind = ""
	pending_asset_button = null
	if not next_kind.is_empty() and next_button != null and is_instance_valid(next_button) and next_button.button_pressed:
		# Skip the deferred request when the completed scan already produced what
		# the second click asked for.
		var still_needed := next_kind == "tile_thumbs" \
			or (next_kind == "objects" and loaded_objects != document) \
			or (next_kind == "textures" and scene_view.tile_material == null)
		if still_needed:
			start_asset_scan(next_kind, next_button)
	sync_actions()


func valid_game(folder: String) -> bool:
	return folder.is_absolute_path() and FileAccess.file_exists(folder.path_join("battlezone2.exe")) and DirAccess.dir_exists_absolute(folder.path_join("bz2r_res"))


func valid_vrv(folder: String) -> bool:
	return folder.is_absolute_path() and FileAccess.file_exists(folder.path_join("tools/bzn_compat.py"))


func find_steam_game(force := false) -> bool:
	if not force and valid_game(game_path.text.strip_edges()):
		return true
	if not force and _steam_autodetect_tried:
		# One failed/lookup-settled Steam autodetect per session: map opens,
		# thumbnail starts and asset buttons must not launch PowerShell again.
		return false
	var script := tool_root().path_join("tools/Find-Bzcc.ps1")
	if OS.get_name() != "Windows" or not FileAccess.file_exists(script):
		return false
	_steam_autodetect_tried = true
	var answer := ProjectSettings.globalize_path("user://").path_join("steam-" + Snapshots.new().nonce() + ".txt")
	var arguments := PackedStringArray(["-NoProfile", "-NonInteractive", "-File", script, "-ResultFile", answer])
	OS.execute("powershell.exe", arguments)
	var folder := ""
	if FileAccess.file_exists(answer):
		var answer_file := FileAccess.open(answer, FileAccess.READ)
		if answer_file != null:
			if answer_file.get_length() <= 4096:
				folder = answer_file.get_as_text().trim_prefix("\uFEFF").strip_edges()
			answer_file.close()
		DirAccess.remove_absolute(answer)
	if valid_game(folder):
		game_path.text = folder
		setup_status.text = "Found Battlezone in Steam."
		return true
	setup_status.text = "Steam did not report a Battlezone install. Use Browse to select one."
	return false


func suggest_vrv() -> void:
	if vrv_configured or vrv_path.text.strip_edges() != "":
		return
	var configured := OS.get_environment("BZMAG_VRV_SOURCE")
	if valid_vrv(configured):
		vrv_path.text = configured
		return
	var ancestor := tool_root()
	for depth in 5:
		for relative in ["_BZDECOMP/vrv", "vrv"]:
			var candidate := ancestor.path_join(relative)
			if valid_vrv(candidate):
				vrv_path.text = candidate
				return
		var parent := ancestor.get_base_dir()
		if parent == ancestor or parent.is_empty():
			break
		ancestor = parent


func show_playtest_setup() -> void:
	cancel_all_slider_gestures()
	clear_incompatible_preview("page")
	leave_water_paint()
	leave_object_tool()
	cancel_place_object(false)
	move_path_button.set_pressed_no_signal(false)
	find_steam_game()
	suggest_vrv()
	set_center_mode(WorkspaceState.CenterMode.SETTINGS)


func save_playtest_setup() -> void:
	if not valid_game(game_path.text.strip_edges()):
		setup_status.text = "Choose the folder containing battlezone2.exe."
		return
	if vrv_path.text.strip_edges() != "" and not valid_vrv(vrv_path.text.strip_edges()):
		setup_status.text = "The VRV folder must contain tools/bzn_compat.py."
		return
	if document != null:
		var profile := asset_profile_path.text.strip_edges()
		var resolved_profile := ProjectPaths.resolve_asset_profile(document.package.source_path, profile)
		if not Document.valid_asset_profile(profile) or (not profile.is_empty() and not FileAccess.file_exists(resolved_profile)):
			setup_status.text = "Choose an existing JSON asset profile or clear the field."
			return
		document.asset_profile = resolved_profile
		asset_profile_path.text = resolved_profile
		sync_actions()
	store_playtest_settings()
	setup_status.text = "[OK] Settings saved."
	set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)


func store_playtest_settings() -> void:
	var settings := ConfigFile.new()
	settings.load(settings_path)
	settings.set_value("playtest", "game", game_path.text.strip_edges())
	settings.set_value("playtest", "vrv", vrv_path.text.strip_edges())
	settings.set_value("playtest", "engine_editor", engine_editor_mode.button_pressed)
	var root := autosave_root_field.text.strip_edges()
	settings.set_value("autosave", "root", root)
	autosave_custom_root = root
	settings.set_value("ui", "theme", theme_slug)
	settings.set_value("ui", "compact", ui_compact)
	settings.set_value("ui", "font_size", ui_font_size)
	settings.set_value("new_map", "default_mod", default_new_mod_profile)
	workspace_state.save_to_config(settings)
	ConfigValues.save_atomic(settings, settings_path)
	AssetIndex.clear_cache()
	mod_registry.discover_installed(game_path.text.strip_edges(), vrv_path.text.strip_edges())
	vrv_configured = true


func all_dialogs() -> Array[Window]:
	var wins: Array[Window] = [
		open_dialog, blank_dialog, flat_template_dialog, flat_output_dialog, save_dialog, export_dialog,
		confirmation, close_confirm_dialog, palette_add_dialog, draft_save_dialog, keys_dialog, recover_dialog,
		game_picker, vrv_picker, autosave_picker, asset_profile_picker, new_map_wizard.source_picker,
		new_map_wizard.ter_picker, new_map_wizard.output_picker, target_profile_dialog.custom_dir_picker,
	]
	for w_v in dock_layout.floating_windows.values():
		if w_v is Window and is_instance_valid(w_v):
			wins.append(w_v as Window)
	for w_v in floating_palette_windows.values():
		if w_v is Window and is_instance_valid(w_v):
			wins.append(w_v as Window)
	return wins


func sync_theme_controls() -> void:
	var idx := Wintage.theme_slugs().find(theme_slug)
	if idx >= 0 and theme_select.item_count > idx:
		theme_select.select(idx)
	compact_check.set_pressed_no_signal(ui_compact)
	font_size_field.set_value_no_signal(ui_font_size)


func set_wintage_theme(slug: String, compact: bool, persist: bool = true) -> void:
	theme_slug = slug if slug in Wintage.theme_slugs() else Wintage.DEFAULT_THEME
	ui_compact = compact
	var colors := Wintage.palette(theme_slug)
	theme = Wintage.make(colors, ui_font_size, ui_compact)
	backdrop.color = colors["background"]
	coordinates.add_theme_color_override("font_color", colors["textSecondary"])
	tool_badge.add_theme_color_override("font_color", colors["borderHighlight"])
	top.palette = colors
	scene_view.palette = colors
	dock_drop_overlay.palette = colors
	top.queue_redraw()
	for window in all_dialogs():
		window.theme = theme
	rebuild_custom_palettes()
	sync_theme_controls()
	if persist:
		var settings := ConfigFile.new()
		settings.load(settings_path)
		settings.set_value("ui", "theme", theme_slug)
		settings.set_value("ui", "compact", ui_compact)
		settings.set_value("ui", "font_size", ui_font_size)
		ConfigValues.save_atomic(settings, settings_path)


func filter_toolbar(query: String) -> void:
	var needle := query.strip_edges().to_lower()
	for button in toolbar_buttons:
		button.visible = needle.is_empty() or button.text.to_lower().contains(needle) or button.tooltip_text.to_lower().contains(needle)


func _on_tool_search_submitted(query: String) -> void:
	var needle := query.strip_edges().to_lower()
	if needle.is_empty():
		return
	for button in toolbar_buttons:
		if button.visible and not button.disabled and (button.text.to_lower().contains(needle) or button.tooltip_text.to_lower().contains(needle)):
			button.pressed.emit()
			tool_search.clear()
			filter_toolbar("")
			return


func select_object_view(view: int) -> void:
	if document == null or not document.valid_view_object(view):
		return
	select_object_views([view], view)


func select_object_views(views: Array[int], primary: int = -1) -> void:
	if document == null:
		return
	var valid_views: Array[int] = []
	for v in views:
		if document.valid_view_object(v) and not valid_views.has(v):
			valid_views.append(v)
	var chosen := primary if (primary >= 0 and valid_views.has(primary)) else (valid_views[valid_views.size() - 1] if not valid_views.is_empty() else -1)
	object_tool.set_selection(valid_views, chosen)
	workspace_state.select_objects(valid_views, chosen)
	object_attributes.refresh_selection(document, valid_views)
	if valid_views.size() > 1:
		scene_tree.select_objects(valid_views)
		workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT)
	elif chosen >= 0:
		scene_tree.select_entry("object", chosen)
	if object_tool.active:
		object_tool.refresh_marker()
		report(object_tool.description())


func focus_object_view(view: int) -> void:
	if document == null or not document.valid_view_object(view):
		return
	select_object_view(view)
	scene_view.center = document.object_position(view)
	scene_view.update_camera()
	set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)


func open_object_label_editor() -> void:
	if not _require_document("edit object labels"):
		return
	if document.object_count() == 0:
		report("This map has no objects to label. Place one with the Object Browser first.")
		return
	object_attributes.refresh(document, object_tool.selected)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT, true)
	if document.valid_view_object(object_tool.selected):
		object_attributes.label_field.grab_focus()


func open_sound_editor() -> void:
	if not _require_document("edit sound points"):
		return
	if document.object_count() == 0:
		report("This map has no objects. Add a %s sound point first." % Document.SOUND_POINT_ODF)
		return
	var env := mod_registry.resolve_content_environment(document, game_path.text.strip_edges(), vrv_path.text.strip_edges())
	sound_editor.begin(document, object_tool.selected, game_path.text.strip_edges(), vrv_path.text.strip_edges(), env["linkedFolders"] + env["modAssetRoots"])
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.SOUND, true)


func open_object_browser() -> void:
	if not _require_document("browse and place objects"):
		return
	_ensure_game_dir_discovered()
	var game := game_path.text.strip_edges()
	var vrv := vrv_path.text.strip_edges()
	if mod_registry.last_game_dir != game:
		mod_registry.discover_installed(game, vrv)
	object_browser.begin(document, mod_registry, game, vrv, asset_adapter())
	if not dock_layout.is_panel_floating("assets"):
		var a_idx := left_tabs.get_tab_idx_from_control(object_browser)
		if a_idx >= 0:
			workspace_state.set_left_tab(a_idx, true)
			left_tabs.current_tab = a_idx
		else:
			workspace_state.set_left_tab(WorkspaceState.LeftTab.ASSETS, true)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT_BROWSER, true)


func start_place_object(odf: String, team: int, template_view: int, is_native_new: bool) -> void:
	if document == null:
		return
	clear_incompatible_preview("place")
	leave_object_tool()
	leave_water_paint()
	scene_view.hide_placement_ghost()
	if path_drag_view != null:
		finish_point_drag(false)
	move_path_button.set_pressed_no_signal(false)
	pending_place_spec = {
		"odf": odf,
		"team": team,
		"template_view": template_view,
		"is_native_new": is_native_new,
	}
	if workspace_state.center_mode in [WorkspaceState.CenterMode.NODES, WorkspaceState.CenterMode.SHADER_GRAPH, WorkspaceState.CenterMode.NEW_MAP, WorkspaceState.CenterMode.SETTINGS]:
		set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	workspace_state.set_tool(WorkspaceState.Tool.OBJECT_PLACE)
	report("Place %s (Team %d): click in 2D or 3D view. Shift+click keeps placing. Esc cancels." % [odf, team])
	sync_actions()


func cancel_place_object(announce: bool = false) -> void:
	if pending_place_spec.is_empty():
		return
	pending_place_spec.clear()
	scene_view.hide_placement_ghost()
	if workspace_state.active_tool == WorkspaceState.Tool.OBJECT_PLACE:
		workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)
	if announce:
		report("Object placement cancelled.")
	sync_actions()


func place_object_at_cursor(odf: String, team: int, template_view: int, is_native_new: bool) -> void:
	if document == null:
		return
	var terrain := document.package.terrain
	var sample := last_cursor if last_cursor.x >= 0.0 else Vector2(terrain.dimensions) * 0.5
	pending_place_spec = {
		"odf": odf,
		"team": team,
		"template_view": template_view,
		"is_native_new": is_native_new,
	}
	var placed := place_object_at_sample(sample)
	pending_place_spec.clear()
	if placed >= 0:
		object_browser.refresh_catalog()


func place_object_at_sample(sample: Vector2) -> int:
	if document == null or pending_place_spec.is_empty() or sample.x < 0.0:
		return -1
	var world := scene_view.point_world(sample)
	var odf := String(pending_place_spec["odf"])
	var team := int(pending_place_spec["team"])
	var is_new := bool(pending_place_spec["is_native_new"])
	var view := -1
	if is_new:
		view = document.place_native_object(odf, world, team)
	else:
		view = document.duplicate_object(int(pending_place_spec["template_view"]), world)
	if view < 0:
		report(document.error)
		return -1
	top.objects_visible = true
	top.queue_redraw()
	object_tool.selected = view
	object_tool.refresh_marker()
	object_tool.update_anchors()
	object_attributes.refresh(document, view)
	scene_tree.rebuild()
	if objects_button.button_pressed and not (object_thread != null and object_thread.is_started()):
		loaded_objects = null
		start_asset_scan("objects", objects_button)
	report("Placed %s (#%d, Team %d) at X %.1f, Y %.1f, Z %.1f%s" % [
		odf, view, document.object_team(view), world.x, world.y, world.z, object_count_notice("Placed")])
	sync_actions()
	return view


func validate_playtest_profile() -> Dictionary:
	if document == null:
		return {
			"schema": CompatibilityEngine.SCHEMA,
			"ok": false,
			"profileCompatible": true,
			"validationStatus": CompatibilityEngine.PLAYTEST_UNKNOWN,
			"playtestStatus": CompatibilityEngine.PLAYTEST_UNKNOWN,
			"selectedMod": "stock",
			"detectedMod": "stock",
			"suggestedMod": "stock",
			"verifiedPlaytestMod": "",
			"incompatibleOdfs": [],
			"refusalReasons": ["No map loaded."],
			"error": "No map loaded.",
		}
	var game := game_path.text.strip_edges()
	var vrv := vrv_path.text.strip_edges()
	if mod_registry.last_game_dir != game:
		mod_registry.discover_installed(game, vrv)
	return CompatibilityEngine.evaluate(
		document, mod_registry,
		document.mod_profile, document.mission_profile, document.engine_profile,
		game, vrv, {}, engine_editor_mode.button_pressed)


func _effective_playtest_mod() -> String:
	return document.mod_profile if document != null else "stock"


func playtest_route_plan() -> Dictionary:
	if document == null:
		return {"ok": false, "route": "refuse", "error": "No map loaded."}
	var effective_mod := _effective_playtest_mod()
	var route := Layouts.playtest_route(document.package.bzn_version, "binary")
	var game := game_path.text.strip_edges()
	var vrv := vrv_path.text.strip_edges()
	var needs_converter := (route == "convert")
	if needs_converter and vrv.is_empty():
		suggest_vrv()
		vrv = vrv_path.text.strip_edges()
	var unused_vrv_warning := ""
	if not needs_converter and not vrv.is_empty() and not valid_vrv(vrv):
		unused_vrv_warning = "Ignoring stale VRV converter path '%s' (not needed for %s native %d route)." % [vrv, effective_mod, document.package.bzn_version]
	var compat := validate_playtest_profile()
	var pass_converter := needs_converter and valid_vrv(vrv)
	var pass_vrv_source := (effective_mod == "vrv" or (effective_mod == "vsr" and bool(compat.get("modProfile", {}).get("localFallbackUsed", false)))) and valid_vrv(vrv)
	return {
		"ok": bool(compat["ok"]),
		"route": route,
		"effectiveMod": effective_mod,
		"needsConverter": needs_converter,
		"converterArg": vrv if pass_converter else "",
		"vrvSourceArg": vrv if pass_vrv_source else "",
		"unusedVrvWarning": unused_vrv_warning,
		"compatibility": compat,
		"error": String(compat.get("error", "")),
	}


func playtest() -> void:
	if launcher_pid > 0 or game_pid > 0 or document == null:
		return
	if document.has_active_edit_gesture():
		report("Finish the active edit gesture before Playtest.")
		return
	if not find_steam_game():
		show_playtest_setup()
		return
	var plan := playtest_route_plan()
	var compat: Dictionary = plan["compatibility"]
	if not bool(plan["ok"]):
		var status_code := String(compat.get("validationStatus", "UNKNOWN"))
		report("[ERR] [%s] %s" % [status_code, String(plan["error"])])
		if bool(plan["needsConverter"]) and not valid_vrv(vrv_path.text.strip_edges()):
			setup_status.text = "BZN %d requires a valid conversion adapter folder containing tools/bzn_compat.py." % document.package.bzn_version
			show_playtest_setup()
		elif not bool(compat.get("profileCompatible", true)) or status_code in [CompatibilityEngine.PLAYTEST_MISSING_ASSETS, CompatibilityEngine.PLAYTEST_UNKNOWN]:
			open_target_profile(0)
		return
	var game := game_path.text.strip_edges()
	var effective_mod := String(plan["effectiveMod"])
	var script := tool_root().path_join("tools/Start-Playtest.ps1")
	if not FileAccess.file_exists(script):
		report("Playtest helper missing at " + script)
		return
	var writer := Snapshots.new()
	var temp_root := OS.get_environment("TEMP").strip_edges()
	if temp_root.is_empty():
		temp_root = OS.get_temp_dir()
	var scratch := playtest_root if playtest_root != "" else temp_root.path_join("bzm")
	_sweep_stale_playtest_runs(scratch)
	var run := scratch.path_join("BZMAG-" + writer.nonce())
	var game_folder := run.path_join("game")
	if DirAccess.make_dir_recursive_absolute(game_folder) != OK:
		report("Could not reserve a temporary Playtest session.")
		return
	var target := game_folder.path_join("snapshot")
	if not writer.export_native(document, target, {
		"export_dependencies": true,
		"game_dir": game,
		"vrv_dir": vrv_path.text.strip_edges(),
		"registry": mod_registry,
	}):
		DirAccess.remove_absolute(game_folder)
		DirAccess.remove_absolute(run)
		report(writer.error)
		return
	var mission := target.path_join(document.package.source_path.get_file())
	playtest_run_dir = run
	playtest_result = run.path_join("playtest.json")
	var args := PackedStringArray(["-NoProfile", "-NonInteractive", "-File", script, "-Game", game, "-Mission", mission, "-ResultFile", playtest_result, "-PreparedRun", run, "-WaitForGame", "-ModProfile", effective_mod, "-MissionProfile", document.mission_profile])
	if OS.has_feature("editor"):
		args.append_array(PackedStringArray(["-Godot", OS.get_executable_path()]))
	var conv_arg := String(plan["converterArg"])
	if not conv_arg.is_empty():
		args.append_array(PackedStringArray(["-Converter", conv_arg]))
	var vrv_src_arg := String(plan["vrvSourceArg"])
	if not vrv_src_arg.is_empty():
		args.append_array(PackedStringArray(["-VrvSource", vrv_src_arg]))
	if engine_editor_mode.button_pressed:
		args.append_array(PackedStringArray(["-StartInEditor", "-WithoutMissionScript"]))
	if not document.asset_profile.is_empty():
		args.append_array(PackedStringArray(["-AssetProfile", document.asset_profile]))
	var env := mod_registry.resolve_content_environment(document, game, conv_arg)
	var mod_roots: Array = env.get("modAssetRoots", [])
	if effective_mod != "stock" and not mod_roots.is_empty():
		var joined := PackedStringArray()
		for r_v in mod_roots:
			if DirAccess.dir_exists_absolute(String(r_v)):
				joined.append(String(r_v))
		if not joined.is_empty():
			args.append("-AssetRoots")
			args.append(";".join(joined))
	launcher_pid = OS.create_process("powershell.exe", args, false)
	if launcher_pid <= 0:
		report("Could not start the Playtest helper. Export retained at " + target)
		return
	store_playtest_settings()
	sync_actions()
	var warn_note := (" [" + String(plan["unusedVrvWarning"]) + "]") if not String(plan["unusedVrvWarning"]).is_empty() else ""
	report("Starting Battlezone with the current edits…" + warn_note)


## JSON.parse_string logs an engine ERROR on malformed input; untrusted run
## files and recovery guards must fail as data instead of polluting the log.
static func _parse_json_text(text: String) -> Variant:
	if text.is_empty():
		return null
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data


## The result file is written by the prepared-run helper into a temporary run
## folder, but a stale or replaced file is untrusted data: it is read only after
## its FILE length passes the same 64 KiB bound the cleanup path uses, so polling
## can never materialize an oversized file.
func _read_playtest_result() -> Variant:
	var handle := FileAccess.open(playtest_result, FileAccess.READ)
	if handle == null:
		return null
	var length := handle.get_length()
	if length <= 0 or length > 64 * 1024:
		handle.close()
		return null
	var text := handle.get_as_text()
	handle.close()
	return _parse_json_text(text.trim_prefix("\uFEFF"))


func poll_playtest() -> void:
	if launcher_pid <= 0:
		return
	var active := OS.is_process_running(launcher_pid)
	if game_pid <= 0 and playtest_result != "" and FileAccess.file_exists(playtest_result):
		var data: Variant = _read_playtest_result()
		if data is Dictionary and data.has("ProcessId"):
			var pid_value: Variant = data["ProcessId"]
			if (pid_value is int or pid_value is float) and is_finite(float(pid_value)) and int(pid_value) > 0:
				game_pid = int(pid_value)
				report("Battlezone launched. Session files in " + str(data["Run"]))
		elif data is Dictionary and data.has("error"):
			report("Playtest: " + str(data["error"]))
			playtest_result = ""
	if not active:
		launcher_pid = -1
		if game_pid > 0:
			var outcome: Variant = _read_playtest_result()
			var exit_code := 0
			var has_exit := false
			if outcome is Dictionary and outcome.has("ExitCode"):
				var code_value: Variant = outcome["ExitCode"]
				if (code_value is int or code_value is float) and is_finite(float(code_value)):
					exit_code = int(code_value)
					has_exit = true
			if has_exit and exit_code != 0:
				report("Battlezone stopped with exit code %s. See the game log." % exit_code)
			else:
				report("Battlezone closed. Terrain editing is ready.")
		elif playtest_result != "":
			report("Playtest helper returned without a launch result.")
		game_pid = -1
		playtest_result = ""
		_cleanup_playtest_run_dir(playtest_run_dir)
		playtest_run_dir = ""
		sync_actions()


const PLAYTEST_DISPOSABLE_FILES := ["playtest.json", ".bzmag-run.json"]


func _normalize_abs_path(path_str: String) -> String:
	var norm := path_str.strip_edges().replace("\\", "/")
	while norm.ends_with("/") and norm.length() > 3:
		norm = norm.substr(0, norm.length() - 1)
	return norm.to_lower()


func _is_bzmag_run_name(name_str: String) -> bool:
	if not name_str.begins_with("BZMAG-") or name_str.length() != 38:
		return false
	for i in range(6, 38):
		var c := name_str.unicode_at(i)
		var is_hex := (c >= 48 and c <= 57) or (c >= 97 and c <= 102)
		if not is_hex:
			return false
	return true


func _read_verified_playtest_marker(dir_path: String) -> Dictionary:
	var marker_path := dir_path.path_join(".bzmag-run.json")
	var handle := FileAccess.open(marker_path, FileAccess.READ)
	if handle == null:
		return {}
	var length := handle.get_length()
	if length <= 0 or length > 8192:
		# The bound is on the FILE: a stray huge marker must not be materialized
		# just because cleanup probes a run folder.
		handle.close()
		return {}
	var raw := handle.get_as_text()
	handle.close()
	var jp := JSON.new()
	if jp.parse(raw.trim_prefix("\uFEFF")) != OK or not (jp.data is Dictionary):
		return {}
	var rec: Dictionary = jp.data
	# JSON numbers arrive as floats; the schema is a whole number either way.
	var schema_value: Variant = rec.get("schema", 0)
	if not (schema_value is int or schema_value is float) or not is_finite(float(schema_value)) or float(schema_value) != 1.0:
		return {}
	var token_value: Variant = rec.get("token", "")
	if not token_value is String or String(token_value) != dir_path.get_file():
		return {}
	var workspace_value: Variant = rec.get("workspace", "")
	if not workspace_value is String:
		return {}
	var run_value: Variant = rec.get("run", "")
	if not run_value is String:
		return {}
	# Optional fields are accepted only in their written types; a null or an
	# object here would otherwise become int()/String() casts downstream.
	if rec.has("process_id"):
		var pid_raw: Variant = rec["process_id"]
		if not (pid_raw is int or pid_raw is float) or not is_finite(float(pid_raw)):
			return {}
	if rec.has("verdict") and not rec["verdict"] is String:
		return {}
	var expected_ws := _normalize_abs_path(tool_root())
	var rec_ws := _normalize_abs_path(String(workspace_value))
	if expected_ws.is_empty() or rec_ws != expected_ws:
		return {}
	var expected_run := _normalize_abs_path(dir_path)
	var rec_run := _normalize_abs_path(String(run_value))
	if rec_run != expected_run:
		return {}
	return rec


func _cleanup_playtest_run_dir(dir_path: String) -> void:
	if dir_path.is_empty() or not DirAccess.dir_exists_absolute(dir_path):
		return
	if not _is_bzmag_run_name(dir_path.get_file()):
		return
	# Never remove while staged game/ runtime (which may contain junctions) is still present.
	if DirAccess.dir_exists_absolute(dir_path.path_join("game")):
		return
	# Require a valid, repository-bound .bzmag-run.json ownership marker before removing any file.
	var marker := _read_verified_playtest_marker(dir_path)
	if marker.is_empty():
		return
	# Never touch runs whose recorded owned process is still alive or whose completion is unproven.
	var marker_pid := 0
	var marker_pid_value: Variant = marker.get("process_id", 0)
	if (marker_pid_value is int or marker_pid_value is float) and is_finite(float(marker_pid_value)):
		marker_pid = int(marker_pid_value)
	if marker_pid > 0 and OS.is_process_running(marker_pid):
		return
	var verdict := ""
	var verdict_value: Variant = marker.get("verdict", "")
	if verdict_value is String:
		verdict = String(verdict_value).to_upper()
	if verdict != "PASS" and verdict != "FAIL":
		# Only allow cleanup of an unmarked verdict if a previously recorded owned PID has exited.
		if marker_pid <= 0:
			return
	var pj_path := dir_path.path_join("playtest.json")
	var pj_handle := FileAccess.open(pj_path, FileAccess.READ)
	if pj_handle != null and pj_handle.get_length() <= 64 * 1024:
		var pj: Variant = _parse_json_text(pj_handle.get_as_text().trim_prefix("\uFEFF"))
		pj_handle.close()
		if pj is Dictionary:
			var pid_value: Variant = (pj as Dictionary).get("ProcessId", 0)
			if (pid_value is int or pid_value is float) and is_finite(float(pid_value)):
				var game_process := int(pid_value)
				if game_process > 0 and OS.is_process_running(game_process):
					return
	elif pj_handle != null:
		pj_handle.close()
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	var unknown_files: Array[String] = []
	for f: String in d.get_files():
		if f.to_lower() in PLAYTEST_DISPOSABLE_FILES:
			DirAccess.remove_absolute(dir_path.path_join(f))
		else:
			unknown_files.append(f)
	var remaining_dirs := d.get_directories()
	if unknown_files.is_empty() and remaining_dirs.is_empty():
		DirAccess.remove_absolute(dir_path)
	elif not unknown_files.is_empty():
		report("Playtest cleanup preserved %s (%d non-disposable file(s) kept)." % [dir_path.get_file(), unknown_files.size()])


func _sweep_stale_playtest_runs(scratch: String) -> void:
	if scratch.is_empty() or not DirAccess.dir_exists_absolute(scratch):
		return
	var d := DirAccess.open(scratch)
	if d == null:
		return
	for sub: String in d.get_directories():
		if _is_bzmag_run_name(sub):
			_cleanup_playtest_run_dir(scratch.path_join(sub))


func mark_refresh(region: Rect2i) -> void:
	if not region.has_area():
		return
	pending_refresh = pending_refresh.merge(region) if pending_refresh.has_area() else region
	if pending_refresh_rects.size() >= 128:
		# A pathological burst (many input events in one frame) is bounded: the
		# chunk/tile queues dedupe anyway, so one bounding rectangle is enough.
		pending_refresh_rects = [pending_refresh]
	else:
		pending_refresh_rects.append(region)
	if not is_processing():
		set_process(true)


## Deterministic completion path for tests and one-shot tooling: drains both
## views' budgeted dirty queues without waiting for engine frames.
func drain_view_refresh() -> void:
	if pending_refresh.has_area():
		var dirty_rects: Array[Rect2i] = pending_refresh_rects.duplicate()
		if dirty_rects.is_empty():
			dirty_rects.append(pending_refresh)
		for dirty_rect: Rect2i in dirty_rects:
			top.enqueue_refresh(dirty_rect)
			scene_view.enqueue_refresh(dirty_rect)
		pending_refresh = Rect2i()
		pending_refresh_rects.clear()
	top.drain_dirty_refresh()
	scene_view.drain_dirty_refresh()


func mark_material_refresh(region: Rect2i, layer: int) -> void:
	# NS23 Wave B (F88-05): material channel regions go straight to the views'
	# existing bounded dirty queues. The 2D surface repaints only for the layer
	# the Top View is previewing (or Gray View, which overrides every mode);
	# the 3D material map drain shares its frame deadline with the geometry
	# queues instead of updating a whole-map image synchronously.
	if document == null or document.package == null or document.package.terrain == null:
		return
	var gray_visual_idle: bool = document.package.terrain.grayscale_active
	if top.preview_layer == layer or gray_visual_idle:
		top.enqueue_refresh(region)
	scene_view.enqueue_material_refresh(region, layer)


## Losing window focus mid-gesture cancels the preview and restores the original
## transform instead of committing an accidental drag. The same rule covers every
## in-flight paint stroke: an unfocused editor never owns a live gesture. Closing
## the window runs the unsaved-changes confirmation guard instead of silently
## losing work.
##
## The decision is deferred by one frame because an OS focus change and the new
## window's focus-in arrive in that order: our own floating panel or a dialog the
## user just opened must never cancel the gesture it is about to show.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_quit()
		return
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_focus_serial += 1
		_set_frame_focus(true)
		return
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		# Wake _process: the missed-release fallback lives there, and a
		# sleeping editor must still cancel an orphaned gesture (stage 5).
		_frame_policy_focused = false
		_apply_frame_policy(false)
		set_process(true)
		_queue_focus_loss_check()


func _queue_focus_loss_check() -> void:
	if _focus_loss_check_queued:
		return
	_focus_loss_check_queued = true
	call_deferred("_apply_focus_loss_cancel", _focus_serial)


## True while any editor window owns the OS foreground: the main window or a
## floating palette window. Floating panels are real HWNDs on Windows, so the
## main window can report focus out while the panel still holds the user's
## focus; that must keep the editor at its focused policy (F87-05).
func _editor_app_focused() -> bool:
	if _app_focus_source.is_valid():
		return bool(_app_focus_source.call())
	var main := get_window()
	if main != null and DisplayServer.window_is_focused(main.get_window_id()):
		return true
	for pid_v in floating_palette_windows:
		var panel: Window = floating_palette_windows[pid_v]
		if is_instance_valid(panel) and panel.visible and DisplayServer.window_is_focused(panel.get_window_id()):
			return true
	for pid_v in dock_layout.floating_windows:
		var dock_win: Window = dock_layout.floating_windows[pid_v]
		if is_instance_valid(dock_win) and dock_win.visible and DisplayServer.window_is_focused(dock_win.get_window_id()):
			return true
	return false


func _set_frame_focus(focused: bool) -> void:
	_frame_policy_focused = focused
	set_process(true)
	_apply_frame_policy(_has_live_frame_work() if is_node_ready() else false)


func _apply_focus_loss_cancel(serial: int = -1) -> void:
	_focus_loss_check_queued = false
	# A newer focus-in (our panel, a dialog, the main window) supersedes this
	# check. Comparing serials is reliable where has_focus() is not: it stays
	# true after the application is backgrounded.
	if serial >= 0 and serial != _focus_serial:
		return
	# A floating palette window keeps the application active even when the
	# main window itself lost OS focus; only a foreground without any editor
	# window is an unfocused application (F87-05).
	var active := _editor_app_focused()
	_set_frame_focus(active)
	if active:
		return
	if object_tool.drag_view != null:
		finish_object_drag(false)
	if path_drag_view != null:
		finish_point_drag(false)
	if merge_region_select_tool or merge_region_selecting:
		cancel_merge_region_selection()
	cancel_active_paint_gesture(true)
	# Focus loss ends the current camera gesture even when the OS never
	# delivers the key release; a later movement starts a fresh history
	# snapshot instead of silently joining the interrupted one (F86-02).
	_end_view_motion()


## Child windows have their own HWND, so Windows delivers a focus change to the
## panel, not to this Control. The panel forwards it here: without this hook a
## gesture kept alive by the panel stayed orphaned after an external switch.
func _on_child_window_focus_changed(focused: bool) -> void:
	if focused:
		_focus_serial += 1
		# The main window may already have processed its focus-out for this
		# same switch; the focused child window keeps the editor active.
		_set_frame_focus(true)
		return
	_queue_focus_loss_check()


## Timed housekeeping that must keep running while the editor idles: the
## external-change watcher is internally throttled to ~1 s, autosave ticks
## on its interval, playtest/object polls are cheap state checks. Everything
## input-reactive (camera keys, paint hold, drag-release fallbacks) runs at
## frame rate in _process while any of those is live; with nothing live and
## no keys held, _process disables itself and the next input event (Godot
## calls _input before _process resumes via set_process(true) there) wakes
## it. Idle must cost almost nothing (stage 5 measured 21% of a core at
## ~145 fps otherwise).
func _idle_housekeeping() -> void:
	_track_floating_layout_geometry()
	poll_playtest()
	poll_objects()
	poll_external_change()
	_poll_autosave_job()
	if document != null and not _autosave_quitting and _autosave_thread == null and _autosave_clock.due(_autosave_now_msec()) \
			and has_unsaved_changes() \
			and not document.stroke_active and not document.water_stroke_active \
			and path_drag_view == null and object_tool.drag_view == null and paint_view == null:
		# A gesture only defers: the schedule stays due, so the next pass
		# after commit publishes immediately (no elapsed time lost).
		_start_autosave_job()
	if pending_refresh.has_area():
		# NS22 Wave D: hand the exact dirty rectangles to the views' bounded
		# dirty queues (unique chunk/tile coalescing, per-frame time budget)
		# instead of rebuilding every touched chunk and tile synchronously in
		# this frame.
		var dirty_rects: Array[Rect2i] = pending_refresh_rects.duplicate()
		if dirty_rects.is_empty():
			dirty_rects.append(pending_refresh)
		for dirty_rect: Rect2i in dirty_rects:
			top.enqueue_refresh(dirty_rect)
			scene_view.enqueue_refresh(dirty_rect)
		pending_refresh = Rect2i()
		pending_refresh_rects.clear()
	# Gray View entry/exit repaints the whole 2D surface through the budgeted
	# tile queue (NS23 Wave B, F88-05). This check lived in the frame-rate tail
	# of _process; a sleeping editor must still repaint within a frame of the
	# toggle, not at the next idle tick (stage 5: workspace-dock waited 5
	# frames and read stale tiles).
	var gray_visual := document != null and document.package != null and document.package.terrain.grayscale_active
	if gray_visual != _top_grayscale_state:
		_top_grayscale_state = gray_visual
		if document != null:
			# NS23 B2: repaint the whole 2D surface through the existing bounded
			# surface-rebuild queue (6 ms budget) instead of one synchronous
			# whole-map loop; the first frames restore the surface progressively.
			top._request_surface_rebuild()


func _input(event: InputEvent) -> void:
	# Any key press OR release wakes the frame path: a release is what ends a
	# camera gesture, and an idle-sleeping editor must finalize it the same
	# frame instead of waiting for the 1 s housekeeping tick (F86-02).
	var meaningful := false
	if event is InputEventKey:
		meaningful = not event.echo
	elif event is InputEventMouseButton:
		meaningful = event.pressed
	elif event is InputEventMouseMotion:
		meaningful = true
	if not meaningful:
		return
	_last_frame_activity_ms = Time.get_ticks_msec()
	set_process(true)
	_apply_frame_policy(true)


## True while a frame-rate path is live: held camera keys, an active paint
## or drag gesture, a merge selection, or a pending refresh/material drain.
## Everything else is housekeeping and runs on the idle tick.
func _has_live_frame_work() -> bool:
	# NS23 Wave C (F88-06): a running background publication is polled on its
	# bounded timer, never by keeping the whole editor at full frame rate. Only
	# the responsive finishing state of a pending quit needs frames.
	if _autosave_quit_pending:
		return true
	if paint_view != null or path_drag_view != null or object_tool.drag_view != null or merge_region_selecting:
		return true
	if pending_refresh.has_area():
		return true
	if scene_view.dirty_refresh_active() or top.dirty_refresh_active():
		return true
	if document != null and fly_button != null and views.visible and not camera_keyboard_owned():
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D):
			return true
		if fly_button.button_pressed and (Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_Q)):
			return true
	if object_thread != null and object_thread.is_started():
		return true
	# An external playtest process is polled by the 1 s housekeeping pass; it
	# never forces full frame-rate processing (NS21 F86-03).
	return false


## Screen index of the editor window that currently hosts the user's active
## work: the focused floating palette window when one is focused, otherwise
## the main window. The refresh rate must follow that window's monitor, not a
## fixed primary screen (F87-07).
func _active_display_screen() -> int:
	if _active_screen_source.is_valid():
		return int(_active_screen_source.call())
	var main := get_window()
	if main == null:
		return DisplayServer.window_get_current_screen()
	var main_id := main.get_window_id()
	if DisplayServer.window_is_focused(main_id):
		return DisplayServer.window_get_current_screen(main_id)
	for pid_v in floating_palette_windows:
		var panel: Window = floating_palette_windows[pid_v]
		if is_instance_valid(panel) and panel.visible and DisplayServer.window_is_focused(panel.get_window_id()):
			return DisplayServer.window_get_current_screen(panel.get_window_id())
	for pid_v in dock_layout.floating_windows:
		var dock_win: Window = dock_layout.floating_windows[pid_v]
		if is_instance_valid(dock_win) and dock_win.visible and DisplayServer.window_is_focused(dock_win.get_window_id()):
			return DisplayServer.window_get_current_screen(dock_win.get_window_id())
	return DisplayServer.window_get_current_screen(main_id)


## The active display's current refresh rate, floored at the idle cap and
## bounded so a bogus driver value can never become an uncapped spin.
func _display_refresh() -> int:
	var screen := _active_display_screen()
	var rate: float
	if _display_refresh_rate_source.is_valid():
		rate = float(_display_refresh_rate_source.call(screen))
	else:
		rate = DisplayServer.screen_get_refresh_rate(screen)
	if rate <= 0.0:
		return FRAME_FPS_ACTIVE
	return clampi(int(round(rate)), FRAME_FPS_IDLE, 240)


## Pure policy decision, no side effects: testable without a window.
func _frame_policy_target(live_work: bool, focused: bool) -> int:
	if not focused:
		return FRAME_FPS_UNFOCUSED
	if live_work or (Time.get_ticks_msec() - _last_frame_activity_ms) < FRAME_ACTIVE_HOLD_MS:
		return frame_fps_cap if frame_fps_cap > 0 else _display_refresh()
	return FRAME_FPS_IDLE


func _apply_frame_policy(live_work: bool) -> void:
	if DisplayServer.get_name() == "headless":
		# Headless acceptance owns its own pacing; never throttle the harness.
		return
	var target := _frame_policy_target(live_work, _frame_policy_focused)
	if Engine.max_fps != target:
		Engine.max_fps = target


## Idle tick driver: re-enables _process briefly for housekeeping, then
## sleeps again. Connected once in _ready-path wiring below via start().
var _idle_timer: Timer = null


func _ensure_idle_timer() -> void:
	if _idle_timer != null:
		return
	_idle_timer = Timer.new()
	_idle_timer.wait_time = IDLE_TICK_SECONDS
	_idle_timer.one_shot = false
	_idle_timer.timeout.connect(func():
		set_process(true))
	add_child(_idle_timer)
	_idle_timer.start()


func _process(time: float) -> void:
	_idle_housekeeping()
	var live_work := _has_live_frame_work()
	_apply_frame_policy(live_work)
	if not live_work:
		# Finalize the current camera gesture BEFORE the sleep return: the
		# frame-rate tail below is the only other place that ends it, so an
		# early return used to leave _view_motion_active true and the next
		# independent movement skipped its starting snapshot (NS21 F86-02).
		_end_view_motion()
		set_process(false)
		return
	var camera_moved := false
	# WASD moves the active 3D camera by default. Fly keeps free-flight (Q/E altitude,
	# no ground clamp); Orbit/RTS pan the ground plane along the camera yaw. A text or
	# graph field that owns the keyboard blocks every camera binding.
	if document != null and fly_button != null and views.visible and not camera_keyboard_owned():
		var forward: float = (1.0 if Input.is_key_pressed(KEY_W) else 0.0) - (1.0 if Input.is_key_pressed(KEY_S) else 0.0)
		var side: float = (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
		if fly_button.button_pressed:
			var rise: float = (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
			if forward != 0.0 or side != 0.0 or rise != 0.0:
				_begin_view_motion()
				scene_view.fly_step(forward, side, rise, time * camera_speed)
				camera_moved = true
			else:
				_end_view_motion()
		else:
			# Normalize the diagonal so W+A is not 1.41x faster than W.
			var move := Vector2(side, forward)
			if move.length_squared() > 0.0:
				_begin_view_motion()
				scene_view.rts_step(move.y, move.x, time, camera_speed)
				camera_moved = true
			else:
				_end_view_motion()
	else:
		_end_view_motion()
	if paint_view != null and document != null and document.sculpt_mask_stroke_active and brush_panel.sculpt_mask_active() == false:
		report("Sculpt Mask target changed during a stroke; the stroke was cancelled.")
		document.cancel_sculpt_mask_stroke()
		paint_view = null
	if paint_view != null:
		if not Input.is_mouse_button_pressed(paint_button):
			# A release inside the viewport is handled by view_input and commits
			# before this fallback runs. Reaching this line means the OS never
			# delivered the release here (outside the window, lost capture): cancel,
			# never commit a gesture the user did not finish in the editor.
			cancel_active_paint_gesture(true)
		else:
			step_hold_paint(time, camera_moved)
	# Autosave/refresh/material/gray work already ran in _idle_housekeeping
	# this frame; the duplicate drains below are gone so latency is unchanged.
	if path_drag_view != null and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		finish_point_drag(false)
	if object_tool.drag_view != null and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		finish_object_drag(false)
	# A merge rectangle whose release never reached its originating viewport
	# (outside the window, focus loss, view or layout switch) is cancelled, never
	# committed from a stale anchor.
	if merge_region_selecting and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		cancel_merge_region_selection()


func step_hold_paint(delta: float, fly_moved: bool = false) -> bool:
	if document == null or paint_view == null or delta <= 0.0:
		return false
	if fly_moved and paint_view == scene_view:
		var moved_point: Vector2 = scene_view.sample_at(scene_view.get_local_mouse_position())
		if moved_point.x >= 0.0:
			anchor = moved_point
	if document.water_stroke_active:
		if anchor.x >= 0.0:
			water_paint(anchor)
			return true
		return false
	# Sculpt strokes use their own transaction state; hold painting must work
	# for either terrain or sculpt brushing, never both at once.
	var brushing := document.stroke_active or document.sculpt_stroke_active or document.sculpt_mask_stroke_active or document.color_stroke_active or document.color_mask_stroke_active
	if not brushing or anchor.x < 0.0:
		return false
	# NS22 Wave D: accumulate the full real elapsed time (never clamp it away)
	# and apply a bounded number of ticks per frame. Ticks still owed are kept as
	# debt and flushed at release, so the final stroke depends only on elapsed
	# time, never on frame rate or hitches.
	paint_hold_elapsed += maxf(0.0, delta)
	var ticks := 0
	while paint_hold_elapsed >= HOLD_STEP_SECONDS and ticks < HOLD_MAX_TICKS_PER_FRAME:
		paint_hold_elapsed -= HOLD_STEP_SECONDS
		brush_panel.apply_dab(document, anchor, HOLD_DAB_SCALE, true, paint_background)
		ticks += 1
	if ticks > 0:
		set_cursor(anchor)
		return true
	return false


func _flush_hold_paint_debt() -> void:
	if document == null or anchor.x < 0.0:
		return
	var guard := 0
	while paint_hold_elapsed >= HOLD_STEP_SECONDS and guard < 4096:
		paint_hold_elapsed -= HOLD_STEP_SECONDS
		brush_panel.apply_dab(document, anchor, HOLD_DAB_SCALE, true, paint_background)
		guard += 1
	if paint_hold_elapsed < HOLD_STEP_SECONDS:
		paint_hold_elapsed = 0.0


## Contextual focus: the selected object or path point wins, then the last terrain
## cursor, then the documented map-centre fallback. The report states the target and
## its world position so the user never has to guess what "Focus" means.
func focus_terrain() -> void:
	if document == null:
		return
	var target := focus_target()
	if target.is_empty():
		return
	push_view_history()
	scene_view.center = target["position"]
	scene_view.update_camera()
	var position: Vector3 = target["position"]
	report("Focus: %s at X %.1f m, Y %.1f m, Z %.1f m" % [target["label"], position.x, position.y, position.z])
	update_focus_label()


func focus_target() -> Dictionary:
	if document == null:
		return {}
	if object_tool.active and object_tool.selected >= 0 and document.valid_view_object(object_tool.selected):
		var odf := document.object_odf(object_tool.selected)
		return {
			"label": "selected object %s" % (odf if not odf.is_empty() else "#%d" % object_tool.selected),
			"position": document.object_position(object_tool.selected),
		}
	if move_path_button != null and move_path_button.button_pressed and path_list.selected > 0 and selected_path_point >= 0:
		var path_index := path_index_for_item(path_list.selected)
		var path := document.path_at(path_index) if path_index >= 0 else {}
		var points: PackedVector2Array = path.get("points", PackedVector2Array())
		if selected_path_point < points.size():
			var terrain := document.package.terrain
			var native := points[selected_path_point]
			var sample := Vector2(native.x / terrain.SPACING - float(terrain.origin.x), native.y / terrain.SPACING - float(terrain.origin.y))
			return {
				"label": "selected path point %d of %s" % [selected_path_point, String(path.get("name", "path"))],
				"position": scene_view.point_world(sample),
			}
	if last_cursor.x >= 0:
		return {
			"label": "last terrain cursor (%.0f, %.0f)" % [last_cursor.x, last_cursor.y],
			"position": scene_view.point_world(last_cursor),
		}
	var terrain := document.package.terrain
	var centre_sample := Vector2(terrain.dimensions) * 0.5
	return {"label": "map centre", "position": scene_view.point_world(centre_sample)}


func update_focus_label() -> void:
	if focus_button == null or document == null:
		return
	if object_tool.active and object_tool.selected >= 0 and document.valid_view_object(object_tool.selected):
		var odf := document.object_odf(object_tool.selected)
		focus_button.text = "Focus Sel"
		focus_button.tooltip_text = "Focus the 3D camera on the selected object %s" % (odf if not odf.is_empty() else "#%d" % object_tool.selected)
	elif move_path_button != null and move_path_button.button_pressed and path_list.selected > 0 and selected_path_point >= 0 and path_index_for_item(path_list.selected) >= 0:
		focus_button.text = "Focus Pt"
		focus_button.tooltip_text = "Focus the 3D camera on the selected path point"
	else:
		focus_button.text = "Focus"
		focus_button.tooltip_text = "Focus the 3D camera on the last terrain cursor (the map centre when no cursor position exists)"


## Camera profiles live in user settings, never in map data. Orbit and RTS keep a
## ground-plane pan; Fly keeps the free-flight contract it already had.
func apply_camera_profile(profile: String, announce := true, persist := true) -> void:
	if not (profile in ["orbit", "rts", "fly"]):
		return
	if announce:
		push_view_history()
	camera_profile = profile
	match profile:
		"orbit":
			fly_button.set_pressed_no_signal(false)
			scene_view.set_fly(false)
			# Leave an orthographic top view for the perspective orbit; a perspective
			# pose keeps its heading, centre and zoom instead of snapping to defaults.
			if scene_view.camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
				scene_view.set_view(false)
		"rts":
			fly_button.set_pressed_no_signal(false)
			scene_view.set_fly(false)
			if scene_view.camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
				scene_view.set_view(false)
			# Keep the authored heading but keep the pitch inside an RTS band so the
			# ground-plane pan never degenerates into a grazing or overhead view.
			scene_view.pitch = clampf(scene_view.pitch, 0.45, 1.20)
			scene_view.update_camera()
		"fly":
			fly_button.set_pressed_no_signal(true)
			scene_view.set_fly(true)
	if announce:
		match profile:
			"orbit":
				report("Orbit camera. RMB orbit, MMB pan, wheel zoom, WASD pans the ground plane.")
			"rts":
				report("RTS camera. WASD pans the ground plane, wheel zooms, RMB orbit keeps the height.")
			"fly":
				report("Fly camera on. W/S forward/back, A/D strafe, Q/E down/up, right drag look, F toggles.")
	if persist:
		save_camera_settings()
	sync_actions()


func toggle_fly() -> void:
	if fly_button.button_pressed:
		apply_camera_profile("fly")
	else:
		apply_camera_profile("orbit")


func save_camera_settings() -> void:
	var store := ConfigFile.new()
	store.load(settings_path)
	store.set_value("camera", "profile", camera_profile)
	store.set_value("camera", "speed", camera_speed)
	ConfigValues.save_atomic(store, settings_path)


## Back history: exact camera state, bounded, deduplicated, cleared on a document
## change. It never creates a document Undo entry.
func push_view_history() -> void:
	if document == null or scene_view.document == null:
		return
	var snapshot := scene_view.view_snapshot()
	if not view_history.is_empty() and view_snapshots_equal(view_history[view_history.size() - 1], snapshot):
		return
	view_history.append(snapshot)
	if view_history.size() > 16:
		view_history.pop_front()


func view_snapshots_equal(a: Dictionary, b: Dictionary) -> bool:
	var center_a: Vector3 = a.get("center", Vector3.ZERO)
	var center_b: Vector3 = b.get("center", Vector3.ZERO)
	return center_a.is_equal_approx(center_b) \
		and is_equal_approx(float(a.get("yaw", 0.0)), float(b.get("yaw", 0.0))) \
		and is_equal_approx(float(a.get("pitch", 0.0)), float(b.get("pitch", 0.0))) \
		and is_equal_approx(float(a.get("distance", 0.0)), float(b.get("distance", 0.0))) \
		and int(a.get("projection", -1)) == int(b.get("projection", -1)) \
		and bool(a.get("fly", false)) == bool(b.get("fly", false))


func back_view() -> void:
	if view_history.is_empty():
		report("Back: no previous camera view.")
		return
	var snapshot: Dictionary = view_history.pop_back()
	scene_view.apply_view_snapshot(snapshot)
	fly_button.set_pressed_no_signal(scene_view.fly)
	if scene_view.fly:
		camera_profile = "fly"
	elif camera_profile == "fly":
		camera_profile = "orbit"
	save_camera_settings()
	report("Back: previous camera view restored.")
	sync_actions()


func view_top() -> void:
	if document == null:
		return
	push_view_history()
	scene_view.set_view(true)
	fly_button.set_pressed_no_signal(false)
	if camera_profile == "fly":
		camera_profile = "orbit"
	save_camera_settings()
	report("Top view. Insert resets here; Back restores the previous view.")
	sync_actions()


## Insert: canonical reset view (top, map centred), distinct from Reset Layout and
## from document Undo. A camera action only.
func reset_view_home() -> void:
	if document == null:
		return
	push_view_history()
	scene_view.reset_top_view()
	fly_button.set_pressed_no_signal(false)
	if camera_profile == "fly":
		camera_profile = "orbit"
	save_camera_settings()
	report("View reset: top view centred on the map. Back restores the previous view.")
	sync_actions()


func _begin_view_motion() -> void:
	if not _view_motion_active:
		push_view_history()
		_view_motion_active = true


func _end_view_motion() -> void:
	_view_motion_active = false


## Input arbitration: while a text-entry control owns the keyboard, WASD belongs to
## that control, never to the camera.
func camera_keyboard_blocked(owner: Control) -> bool:
	return owner is LineEdit or owner is TextEdit or owner is SpinBox or owner is GraphEdit or owner is OptionButton


func camera_keyboard_owned() -> bool:
	return camera_keyboard_blocked(get_viewport().gui_get_focus_owner())


func autosave_root(custom := "") -> String:
	var root := custom if custom != "" else autosave_custom_root
	return root if root != "" else AutoSaveStore.DEFAULT_ROOT


## The uncommitted Node Graph and/or Shader Graph drafts as the same record the
## autosave sidecar and a recovery snapshot both carry. Empty when neither
## studio holds a draft for the open document, so a draft-free state hashes
## exactly as it did before. Node-only historical records keep their exact shape;
## Shader Graph state lives under "shaderGraph" (combined records carry both).
func _studio_draft_record() -> Dictionary:
	if document == null:
		return {}
	var record := {}
	if studio.document == document and studio.has_uncommitted_draft():
		record = {
			"revision": studio.draft_revision,
			"working": studio.working.duplicate(true),
			"workingUids": studio.working_uids.duplicate(),
			"baseLayers": studio.base_snapshot.duplicate(true),
			"baseUids": studio.base_uids.duplicate(),
			"baseLayerRevision": studio.base_layer_revision,
			"selected": studio.selected,
		}
	if shader_studio.document == document:
		var shader_record := shader_studio.recovery_draft_record()
		if not shader_record.is_empty():
			record["shaderGraph"] = shader_record
	return record


func _has_node_studio_draft() -> bool:
	return document != null and studio.document == document and studio.has_uncommitted_draft()


func _has_shader_studio_draft() -> bool:
	return document != null and shader_studio.document == document and shader_studio.has_uncommitted_draft()


func _draft_summary_note() -> String:
	var has_node := _has_node_studio_draft()
	var has_shader := _has_shader_studio_draft()
	if has_node and has_shader:
		return "uncommitted Node Graph and Shader Graph drafts"
	if has_shader:
		return "uncommitted Shader Graph draft"
	if has_node:
		return "uncommitted Node Graph draft"
	return "uncommitted draft"


func _draft_preserved_label() -> String:
	var note := _draft_summary_note()
	return " | " + note.substr(0, 1).to_upper() + note.substr(1) + " preserved"


## NS24 F91-06: document-wide enumeration of every dirty draft (Node Graph
## working stack plus all active/stashed Shader Graph drafts), with target
## identity and conflict state.
func _enumerate_document_drafts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _has_node_studio_draft():
		var node_conflict := studio.conflict_pending
		var node_reason := String(studio.conflict_reason)
		if node_conflict and node_reason.is_empty():
			node_reason = "Node Graph draft base differs from the project."
		out.append({
			"family": "node",
			"key": "node:stack",
			"target": "Node Graph full stack (%d layer(s))" % studio.working.size(),
			"layer_uid": 0,
			"is_new": false,
			"active": true,
			"name": "Node Graph",
			"revision": studio.draft_revision,
			"conflict": node_conflict,
			"conflict_reason": node_reason,
			"validation_error": "",
		})
	if _has_shader_studio_draft():
		for entry_v in shader_studio.list_document_drafts():
			if entry_v is Dictionary:
				var entry: Dictionary = (entry_v as Dictionary).duplicate(true)
				entry["family"] = "shader"
				out.append(entry)
	return out


func _draft_decision_text(entries: Array[Dictionary]) -> String:
	var lines := PackedStringArray(["Uncommitted authored drafts:"])
	for entry_v in entries:
		var entry: Dictionary = entry_v
		var family := "Node Graph draft" if String(entry.get("family", "")) == "node" else "Shader Graph draft"
		var state := "ready to commit"
		if bool(entry.get("conflict", false)):
			state = "CONFLICT: " + String(entry.get("conflict_reason", "conflict"))
		elif not String(entry.get("validation_error", "")).is_empty():
			state = "INVALID: " + String(entry.get("validation_error", ""))
		lines.append("• %s: %s (rev %d) — %s" % [family, String(entry.get("target", "draft")),
			int(entry.get("revision", 0)), state])
	lines.append("")
	lines.append("Commit eligible drafts before saving the .bzmag project? Conflicted or invalid drafts are preserved and reported; automatic exit is cancelled while unresolved drafts remain.")
	return "\n".join(lines)


## NS24 F91-06: commit every eligible dirty Node and Shader Graph draft, resolve
## nothing silently and report exactly what was saved and what remains.
func _commit_document_drafts() -> Dictionary:
	var node_report := {"status": "none", "layers": 0, "undo_steps": 0, "reason": ""}
	if _has_node_studio_draft():
		var layers := studio.working.size()
		if studio.conflict_pending:
			var reason := String(studio.conflict_reason)
			if reason.is_empty():
				reason = "Node Graph draft base differs from the project."
			node_report = {"status": "conflict", "layers": layers, "undo_steps": 0, "reason": reason}
		elif studio.keep_layers():
			node_report = {"status": "committed", "layers": layers, "undo_steps": 1, "reason": ""}
		else:
			var err := String(studio.message.text)
			if err.is_empty():
				err = "Node Graph draft commit failed."
			node_report = {"status": "error", "layers": layers, "undo_steps": 0, "reason": err}
	var shader_report := {
		"ok": true, "committed": [], "unresolved": [], "invalid": [], "errors": [],
		"undo_steps": 0, "remaining": 0, "message": "",
	}
	var had_shader := _has_shader_studio_draft()
	if had_shader:
		shader_report = shader_studio.commit_document_drafts()
	var parts: PackedStringArray = []
	match String(node_report["status"]):
		"committed":
			parts.append("Committed Node Graph draft (%d layer(s), 1 atomic Undo step)" % int(node_report["layers"]))
		"conflict":
			parts.append("Preserved Node Graph draft (conflict: %s)" % String(node_report["reason"]))
		"error":
			parts.append("Preserved Node Graph draft (commit failed: %s)" % String(node_report["reason"]))
	if had_shader:
		var shader_msg := String(shader_report.get("message", ""))
		if not shader_msg.is_empty() and shader_msg != "No uncommitted Shader Graph drafts to commit.":
			parts.append(shader_msg.trim_suffix("."))
	var unresolved_count := 0
	if String(node_report["status"]) in ["conflict", "error"]:
		unresolved_count += 1
	unresolved_count += (shader_report.get("unresolved", []) as Array).size()
	unresolved_count += (shader_report.get("invalid", []) as Array).size()
	unresolved_count += (shader_report.get("errors", []) as Array).size()
	if parts.is_empty():
		parts.append("No drafts committed")
	var message := ". ".join(parts) + "."
	var result := {
		"ok": unresolved_count == 0,
		"unresolved_count": unresolved_count,
		"node": node_report,
		"shader": shader_report,
		"undo_steps": int(node_report.get("undo_steps", 0)) + int(shader_report.get("undo_steps", 0)),
		"message": message,
	}
	report(message)
	return result


## NS23 Wave A (F88-01): does a finished background job still describe the
## current editor context? Publication success is independent of applicability:
## an older job may keep its valid historical recovery slot on disk but must not
## move another document's schedule, last_autosave path or status.
func _autosave_job_applies_to_current_document(job: Dictionary) -> bool:
	if document == null or document.package == null:
		return false
	return int(job.get("document_id", -1)) == document.document_id \
		and int(job.get("document_generation", -1)) == _document_open_generation \
		and String(job.get("source_path", "")) == document.package.source_path \
		and int(job.get("manual_save_generation", -1)) == _manual_save_generation


func _set_autosave_cancel_requested(value: bool) -> void:
	_autosave_phase_mutex.lock()
	_autosave_cancel_requested = value
	_autosave_phase_mutex.unlock()


func _autosave_cancel_requested_now() -> bool:
	_autosave_phase_mutex.lock()
	var value := _autosave_cancel_requested
	_autosave_phase_mutex.unlock()
	return value


func _on_autosave_phase(phase: String) -> void:
	_autosave_phase_mutex.lock()
	_autosave_phase = phase
	_autosave_phase_mutex.unlock()
	if _autosave_phase_hook.is_valid():
		_autosave_phase_hook.call(phase)


func _clear_autosave_phase() -> void:
	_autosave_phase_mutex.lock()
	_autosave_phase = ""
	_autosave_phase_mutex.unlock()


func _ensure_autosave_poll_timer() -> void:
	if _autosave_poll_timer != null:
		return
	_autosave_poll_timer = Timer.new()
	_autosave_poll_timer.wait_time = AUTOSAVE_POLL_INTERVAL_SECONDS
	_autosave_poll_timer.one_shot = true
	_autosave_poll_timer.timeout.connect(_on_autosave_poll_timeout)
	add_child(_autosave_poll_timer)


func _start_autosave_poll_timer() -> void:
	_ensure_autosave_poll_timer()
	_autosave_poll_timer.start()


func _stop_autosave_poll_timer() -> void:
	if _autosave_poll_timer != null:
		_autosave_poll_timer.stop()


func _on_autosave_poll_timeout() -> void:
	if _autosave_thread == null:
		return
	_poll_autosave_job()
	if _autosave_thread != null:
		_autosave_poll_timer.start()


## NS22 F87-06: background autosave from an immutable snapshot. Returns true
## when a worker was started; completion is applied by _poll_autosave_job().
func _start_autosave_job(custom_root := "") -> bool:
	if _autosave_quitting or _autosave_thread != null:
		return false
	if document == null:
		return false
	if document.has_active_edit_gesture():
		return false
	var now_ms := _autosave_now_msec()
	if document.package.source_path.strip_edges().is_empty():
		_autosave_clock.note_published(now_ms)
		return false
	if not has_unsaved_changes():
		_autosave_clock.note_published(now_ms)
		return false
	var store := AutoSaveStore.new()
	var draft := _studio_draft_record()
	var draft_suffix := _draft_preserved_label() if not draft.is_empty() else ""
	var prepared: Dictionary = store.prepare(document, autosave_root(custom_root), AUTOSAVE_KEEP, draft)
	if prepared.is_empty():
		_autosave_clock.note_failed(now_ms)
		report("Autosave failed. " + store.error)
		return false
	var job := {
		"store": store,
		"prepared": prepared,
		"wait_attempts": AUTOSAVE_LOCK_WAIT_ATTEMPTS,
		"slot": "",
		"error": "",
		"draft": not draft.is_empty(),
		"draft_suffix": draft_suffix,
		"cancelled": false,
		# NS23 Wave A (F88-01): the completion applicability context.
		"document_id": document.document_id,
		"document_generation": _document_open_generation,
		"source_path": document.package.source_path,
		"edit_revision": document.edit_revision,
		"source_revision": String(prepared.get("source_revision", "")),
		"base_fingerprint": String(prepared.get("base_fingerprint", "")),
		"manual_save_generation": _manual_save_generation,
		"started_ms": now_ms,
	}
	# NS23 Wave A (F88-02): Thread.start() answers an Error. A failed start is
	# reported as a failed start: no job state survives, no unstarted thread is
	# ever joined, and the bounded retry schedule stays intact.
	var start_error := OK
	if _autosave_start_error_source.is_valid():
		start_error = int(_autosave_start_error_source.call())
	if start_error == OK:
		_autosave_job = job
		_set_autosave_cancel_requested(false)
		var thread := Thread.new()
		start_error = thread.start(Callable(self, "_autosave_worker"))
		if start_error != OK:
			_autosave_thread = null
			_autosave_job = {}
			_clear_autosave_phase()
		else:
			_autosave_thread = thread
			_start_autosave_poll_timer()
			return true
	if start_error != OK:
		_autosave_clock.note_failed(now_ms)
		report("Autosave could not start (%s). Previous recovery data was left untouched." % error_string(start_error))
	return false


func _autosave_worker() -> void:
	# Runs on the background thread; reads only the immutable job snapshot.
	var job := _autosave_job
	var store: AutoSaveStore = job["store"]
	store.phase_hook = Callable(self, "_on_autosave_phase")
	store.cancel_check = Callable(self, "_autosave_cancel_requested_now")
	job["slot"] = store.publish_prepared(job["prepared"], int(job["wait_attempts"]))
	job["error"] = store.error
	job["cancelled"] = store.cancelled


func _poll_autosave_job() -> bool:
	if _autosave_thread == null:
		return false
	if _autosave_thread.is_alive():
		return false
	_autosave_thread.wait_to_finish()
	_autosave_thread = null
	_stop_autosave_poll_timer()
	var job := _autosave_job
	_autosave_job = {}
	_clear_autosave_phase()
	if job.is_empty():
		_finish_pending_quit_if_ready()
		return false
	var now_ms := _autosave_now_msec()
	var published := String(job.get("slot", ""))
	if not _autosave_job_applies_to_current_document(job):
		# The job belonged to another document, an earlier open generation, a
		# different source identity or an earlier manual-save generation. Its
		# published slot (if any) remains a valid historical recovery artifact;
		# this context's schedule, last_autosave and status stay untouched.
		_finish_pending_quit_if_ready()
		return true
	if bool(job.get("cancelled", false)):
		# Cancelled at a safe boundary before publication: the previous
		# generation is intact and the schedule stays due for a retry.
		report("Autosave cancelled before publication; previous recovery data kept.")
		_finish_pending_quit_if_ready()
		return true
	if published.is_empty():
		_autosave_clock.note_failed(now_ms)
		report("Autosave failed. " + String(job.get("error", "")))
		_finish_pending_quit_if_ready()
		return true
	_autosave_clock.note_published(now_ms)
	last_autosave = published
	var draft_suffix := String(job.get("draft_suffix", " | Uncommitted Node Graph draft preserved")) if bool(job.get("draft", false)) else ""
	report("Autosaved " + published + draft_suffix + " | Source map folder untouched.")
	_finish_pending_quit_if_ready()
	return true


func autosave_now(custom_root := "") -> bool:
	if _autosave_quitting:
		return false
	_poll_autosave_job()
	if _autosave_thread != null:
		# A background publication currently owns the project's autosave folder;
		# a synchronous publish would race the same slot sequence and completion.
		return false
	if document == null:
		return false
	if document.has_active_edit_gesture():
		# Defer without touching the schedule: the next housekeeping pass
		# retries immediately after the gesture commits.
		return false
	var now_ms := _autosave_now_msec()
	if document.package.source_path.strip_edges().is_empty():
		# No project identity yet (a pathless synthetic or not-yet-saved
		# document): skip this cadence instead of inventing a folder or
		# logging a failure on every retry.
		_autosave_clock.note_published(now_ms)
		return false
	if not has_unsaved_changes():
		_autosave_clock.note_published(now_ms)
		return false
	var store := AutoSaveStore.new()
	var draft := _studio_draft_record()
	var published: String = store.publish(document, autosave_root(custom_root), AUTOSAVE_KEEP, draft, AUTOSAVE_LOCK_WAIT_ATTEMPTS)
	if published.is_empty():
		# A failed publication is not a checkpoint: schedule the bounded retry
		# and leave the previous good recovery slot where it is.
		_autosave_clock.note_failed(now_ms)
		report("Autosave failed. " + store.error)
		return false
	_autosave_clock.note_published(now_ms)
	last_autosave = published
	var draft_suffix := _draft_preserved_label() if not draft.is_empty() else ""
	report("Autosaved " + published + draft_suffix + " | Source map folder untouched.")
	return true


func _autosave_projects() -> PackedStringArray:
	var root := autosave_root()
	var projects: PackedStringArray = []
	if document != null:
		projects.push_back(AutoSaveStore.project_dir(root, document.package.source_path))
	else:
		var handle := DirAccess.open(root)
		if handle != null:
			for name in handle.get_directories():
				projects.push_back(root.path_join(name))
	return projects


func _autosave_slot_count() -> int:
	var total := 0
	var seen := {}
	for project in _autosave_projects():
		# Fast structural admission matching the recovery dialog's survey:
		# corrupt/truncated slots and slots whose live source vanished must not
		# advertise an unrecoverable count, but startup must not decode every
		# large recovery map on the UI thread.
		for slot in AutoSaveStore.slots(project):
			seen[slot] = true
			var modified: int = FileAccess.get_modified_time(slot)
			var size: int = -1
			var handle := FileAccess.open(slot, FileAccess.READ)
			if handle != null:
				size = handle.get_length()
				handle.close()
			var version := "%d|%d" % [modified, size]
			var cached: Variant = _recovery_quick_cache.get(slot, null)
			if cached is Dictionary and String((cached as Dictionary).get("version", "")) == version:
				if bool((cached as Dictionary).get("ok", false)):
					total += 1
				continue
			var recoverable := AutoSaveStore.quick_recoverable(slot)
			_recovery_quick_cache[slot] = {"version": version, "ok": recoverable}
			if recoverable:
				total += 1
	for slot in _recovery_quick_cache.keys():
		if not seen.has(slot):
			_recovery_quick_cache.erase(slot)
	return total


func _autosave_human_label(project: String, slot: String) -> String:
	var file := slot.get_file()
	var proj_parts := project.get_file().split("-")
	var map_stem := project.get_file()
	if proj_parts.size() >= 2 and String(proj_parts[proj_parts.size() - 1]).length() == 16:
		map_stem = "-".join(proj_parts.slice(0, proj_parts.size() - 1))
	var parts := file.split("-")
	var when := "unknown time"
	if parts.size() >= 3 and parts[1].length() == 10 and parts[2].length() >= 16:
		var stamp := parts[2]
		when = "%s-%s-%s %s:%s UTC" % [stamp.substr(0, 4), stamp.substr(4, 2), stamp.substr(6, 2), stamp.substr(9, 2), stamp.substr(11, 2)]
	var seq := parts[1].to_int() if parts.size() >= 2 else 0
	return "%s · %s · slot %d" % [map_stem, when, seq]


func _refresh_recovery_affordance() -> void:
	if first_run_recover_btn == null:
		return
	var count := _autosave_slot_count()
	if count > 0:
		first_run_recover_btn.disabled = false
		first_run_recover_btn.text = "Recover Autosave (%d)…" % count
		first_run_recover_btn.tooltip_text = "%d recoverable autosave snapshot(s) found. Open the newest or choose one." % count
	else:
		first_run_recover_btn.disabled = true
		first_run_recover_btn.text = "No Autosaves Yet"
		first_run_recover_btn.tooltip_text = "No recoverable autosaves yet. Autosave runs automatically while you edit a map; damaged slots are reported by File > Recover Autosave."


func recover_autosaves() -> void:
	recover_list.clear()
	var root := autosave_root()
	var projects := _autosave_projects()
	var entries: Array[Dictionary] = []
	var damaged_labels: Array[String] = []
	for project in projects:
		var survey_info: Dictionary = AutoSaveStore.survey(project)
		var valid_slots: PackedStringArray = survey_info.get("valid", PackedStringArray())
		for slot in valid_slots:
			entries.append({
				"project": project,
				"slot": slot,
				"key": AutoSaveStore.slot_sort_key(slot),
			})
		var damaged_slots: PackedStringArray = survey_info.get("damaged", PackedStringArray())
		for slot in damaged_slots:
			damaged_labels.append(_autosave_human_label(project, slot))
	# Sort every project's recoverable slots together, oldest first, so the
	# pre-selected last item is the globally newest valid slot the dialog promises.
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.get("key", "")) < String(b.get("key", "")))
	for entry in entries:
		var slot_path := String(entry.get("slot", ""))
		var item := recover_list.add_item(_autosave_human_label(String(entry.get("project", "")), slot_path))
		recover_list.set_item_metadata(item, slot_path)
		recover_list.set_item_tooltip(item, slot_path)
	var found := entries.size()
	var damaged_note := ""
	if not damaged_labels.is_empty():
		var shown := damaged_labels.slice(0, 4)
		var extra := "..." if damaged_labels.size() > 4 else ""
		damaged_note = " [WARN] %d damaged autosave slot(s) were skipped and cannot be recovered: %s%s." % [damaged_labels.size(), ", ".join(PackedStringArray(shown)), extra]
	if found == 0:
		report("No recoverable autosaves found under %s.%s Autosaves are created automatically while editing a map." % [root, damaged_note])
		return
	recover_dialog.dialog_text = "Choose a recoverable autosave. Times are UTC; newest is selected. A matching Node Graph or Shader Graph draft is recovered separately. Unsaved changes are confirmed first." + damaged_note
	recover_list.select(found - 1)
	Wintage.popup_fit(recover_dialog, 560, 280)


func open_recovered_autosave() -> void:
	var selected := recover_list.get_selected_items()
	if selected.is_empty():
		return
	var slot: String = recover_list.get_item_metadata(selected[0])
	recovered_draft = AutoSaveStore.read_draft(slot)
	recovered_draft_slot = slot if not recovered_draft.is_empty() else ""
	request_open(slot)


func open_autosave_folder() -> void:
	var resolved := ProjectSettings.globalize_path(autosave_root())
	if not DirAccess.dir_exists_absolute(resolved):
		report("Autosave folder does not exist yet: " + resolved)
		return
	OS.shell_open(resolved)


func open_studio() -> void:
	if not _require_document("open the Node Graph workspace"):
		return
	_prepare_node_studio(layers_panel.selected_index)
	set_center_mode(WorkspaceState.CenterMode.NODES)
	workspace_state.set_left_tab(WorkspaceState.LeftTab.LAYERS, true)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.NODE, true)


func _on_document_structure_changed() -> void:
	if document == null:
		return
	layers_panel.refresh()
	scene_tree.request_rebuild()
	sync_actions()


func open_shader_studio(layer_uid: int = -1) -> void:
	if not _require_document("open the Shader Graph workspace"):
		return
	cancel_all_slider_gestures()
	clear_incompatible_preview("shader")
	var terrain := document.package.terrain
	var sample := last_cursor if last_cursor.x >= 0 else Vector2(terrain.dimensions) * 0.5
	var center_pt := Vector2i(sample.round()).clamp(Vector2i.ZERO, terrain.dimensions - Vector2i.ONE)
	shader_studio.document_generation = _document_open_generation
	shader_studio.begin(document, center_pt, layer_uid)
	set_center_mode(WorkspaceState.CenterMode.SHADER_GRAPH)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.SHADER_GRAPH, true)
	sync_actions()


func open_terrain_tools() -> void:
	if not _require_document("open Shape Terrain"):
		return
	cancel_all_slider_gestures()
	clear_incompatible_preview("shape")
	leave_water_paint()
	leave_object_tool()
	cancel_place_object(false)
	move_path_button.set_pressed_no_signal(false)
	var terrain := document.package.terrain
	var sample := last_cursor if last_cursor.x >= 0 else Vector2(terrain.dimensions) * 0.5
	var anchor_point := Vector2i(sample.round()).clamp(Vector2i.ZERO, terrain.dimensions - Vector2i.ONE)
	terrain_tools.begin(document, anchor_point, brush_panel.radius_m)
	if workspace_state.center_mode in [WorkspaceState.CenterMode.NODES, WorkspaceState.CenterMode.SHADER_GRAPH, WorkspaceState.CenterMode.NEW_MAP, WorkspaceState.CenterMode.SETTINGS]:
		set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	workspace_state.set_tool(WorkspaceState.Tool.SHAPE)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.SHAPE, not workspace_state.pinned_inspector)
	sync_actions()


func open_slope_studio() -> void:
	if not _require_document("open Slope Studio"):
		return
	cancel_all_slider_gestures()
	clear_incompatible_preview("slope")
	leave_water_paint()
	leave_object_tool()
	cancel_place_object(false)
	move_path_button.set_pressed_no_signal(false)
	slope_studio.begin(document, _world_anchor(), slope_studio.document == document and slope_studio._initialized)
	if workspace_state.center_mode in [WorkspaceState.CenterMode.NODES, WorkspaceState.CenterMode.SHADER_GRAPH, WorkspaceState.CenterMode.NEW_MAP, WorkspaceState.CenterMode.SETTINGS]:
		set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	workspace_state.set_tool(WorkspaceState.Tool.SLOPE)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.SLOPE, not workspace_state.pinned_inspector)
	sync_actions()


func set_cursor(point: Vector2) -> void:
	if document == null:
		return
	cursor = point
	var brush_point := Vector2(-1, -1) if move_path_button.button_pressed or object_tool.active or painting_water_active() or workspace_state.active_tool in [WorkspaceState.Tool.SLOPE, WorkspaceState.Tool.OBJECT_PLACE] else point
	# Cursor motion repaints only the footprint overlay; the raster and the object
	# markers are untouched (see render/top_view.gd and render/top_cursor.gd).
	top.cursor = brush_point
	scene_view.show_cursor(brush_point)
	if point.x >= 0:
		last_cursor = point
		var world := scene_view.point_world(point)
		var info: Dictionary = scene_view.exact_sample_info(point)
		if not info.is_empty():
			var samp: Vector2i = info["sample"]
			coordinates.text = "X %.1f  Z %.1f  Y %.2f m  (%d,%d)  LOD %dm" % [
				world.x, world.z, world.y, samp.x, samp.y, int(info["resolution_m"])]
		else:
			coordinates.text = "X %.1f m  Z %.1f m  Y %.2f m" % [world.x, world.z, world.y]
	else:
		coordinates.text = "LMB FG paint · RMB BG paint · Alt+RMB orbit · MMB pan · Wheel zoom" if brush_panel.rmb_background_paint else "LMB paint · RMB orbit · MMB pan · Wheel zoom"


func bzcc_rmb_paint_active(panel: Control) -> bool:
	if document == null or not brush_panel.rmb_background_paint:
		return false
	if workspace_state.active_tool != WorkspaceState.Tool.TERRAIN_BRUSH:
		return false
	if mask_select_tool or painting_water_active() or object_tool.active or move_path_button.button_pressed or not pending_place_spec.is_empty():
		return false
	if workspace_state.active_tool == WorkspaceState.Tool.SLOPE and slope_studio.is_preview_active():
		return false
	return panel == scene_view or panel == top


func _start_brush_stroke(panel: Control, position: Vector2, button_index: int, background: bool) -> void:
	if merge_region_select_tool or merge_region_selecting:
		cancel_merge_region_selection()
	if workspace_state.active_tool == WorkspaceState.Tool.SLOPE and slope_studio.is_preview_active():
		# Keep Slope Studio preview active while inspecting viewport unless explicitly painting
		return
	var point: Vector2 = panel.sample_at(position)
	if point.x < 0:
		return
	var layer := brush_panel.paint_layer()
	if layer == Terrain.Layer.COLOR:
		if background and not brush_panel.valid_bg_rgb():
			report("Enter a Background RGB color as #RRGGBB.")
			return
		if not background and not brush_panel.valid_rgb():
			report("Enter a native RGB color as #RRGGBB.")
			return
	if layer == Terrain.Layer.HEIGHT and brush_panel.mode == BrushPanel.Mode.PICK:
		var h := scene_view.point_world(point).y
		if background:
			brush_panel.use_picked_bg_height(h)
			report("Picked Background height %.2f m" % h)
		else:
			brush_panel.use_picked_height(h)
			report("Picked paint height %.2f m" % h)
		return
	var painting_mask := layer == Terrain.Layer.COLOR and brush_panel.mask_target.button_pressed
	var painting_color_layer := layer == Terrain.Layer.COLOR and brush_panel.color_layer_target.button_pressed
	var painting_sculpt_mask := brush_panel.sculpt_mask_active()
	if painting_sculpt_mask:
		# A Sculpt Mask is an operation on the shared Sculpt
		# composition, so keep the sculpt-owned preview alive.
		clear_incompatible_preview("sculpt")
	elif not painting_color_layer and not painting_mask:
		clear_incompatible_preview("brush")
	if (painting_color_layer or painting_mask) and document.active_color_uid < 0:
		report("Create or activate a Color Layer first.")
		return
	if painting_sculpt_mask and document.active_sculpt_uid < 0:
		report("Create or activate a Sculpt Layer first. Add a Sculpt Mask to paint it.")
		return
	if painting_sculpt_mask:
		var mask_index := document.sculpt_index_by_uid(document.active_sculpt_uid)
		if mask_index < 0 or (document.sculpt_layers[mask_index] as Dictionary).get("mask", null) == null:
			report("Add a Sculpt Mask first. Sculpt Mask brush needs an attached mask.")
			return
	paint_view = panel
	paint_button = button_index
	paint_background = background
	anchor = Vector2(-1, -1)
	paint_hold_elapsed = 0.0
	if painting_mask:
		if not document.begin_color_mask_stroke():
			report(document.error)
			paint_view = null
			return
	elif painting_color_layer:
		if not document.begin_color_stroke():
			report(document.error)
			paint_view = null
			return
	elif painting_sculpt_mask:
		if not document.begin_sculpt_mask_stroke():
			report(document.error)
			paint_view = null
			return
	elif document.active_sculpt_uid < 0 or layer != Terrain.Layer.HEIGHT or not brush_panel.mode in [BrushPanel.Mode.RAISE, BrushPanel.Mode.LOWER]:
		if not document.begin_stroke(layer):
			report(document.error)
			paint_view = null
			return
	elif not document.begin_sculpt_stroke():
		report(document.error)
		paint_view = null
		return
	paint(point)
	set_cursor(point)
	sync_actions()


func view_input(event: InputEvent, panel: Control) -> void:
	if document == null:
		return
	if event is InputEventMouseMotion:
		var allow_rmb_orbit: bool = panel == scene_view and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 and paint_view == null and (not bzcc_rmb_paint_active(panel) or event.alt_pressed)
		if allow_rmb_orbit:
			scene_view.orbit(event.relative)
		elif panel == scene_view and (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
			scene_view.pan(event.relative)
		var point: Vector2 = panel.sample_at(event.position)
		if mask_selecting and point.x >= 0:
			mask_select_end = point
			var rect := _mask_current_rect()
			top.mask_selection = rect
			scene_view.set_mask_selection(rect)
			top.queue_redraw()
		if merge_region_selecting and panel == merge_region_view and point.x >= 0:
			merge_region_end = point
			top.merge_region_rect = _merge_region_current_rect()
			top.queue_redraw()
		set_cursor(point)
		# The placement ghost follows the hovered terrain sample; an out-of-map
		# pointer hides it instead of showing a false landable target.
		if not pending_place_spec.is_empty():
			if point.x >= 0.0:
				scene_view.show_placement_ghost(scene_view.point_world(point), true)
			else:
				scene_view.hide_placement_ghost()
		elif scene_view.placement_ghost.visible:
			scene_view.hide_placement_ghost()
		if object_tool.drag_view == panel:
			object_tool.preview(event.position, point, event.shift_pressed)
			report(object_tool.description())
		elif path_drag_view == panel:
			preview_path_point(point)
		if paint_view == panel:
			if document.water_stroke_active:
				water_paint(point)
			else:
				paint(point)
	elif event is InputEventMouseButton:
		if panel == scene_view and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			push_view_history()
			scene_view.zoom(0.87 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.15)
			set_cursor(scene_view.sample_at(event.position))
		# RMB cancels an in-flight object rotation before it can also orbit or push
		# a camera history entry.
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and object_tool.rotate_mode:
			finish_object_drag(false)
			return
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and merge_region_select_tool:
			cancel_merge_region_selection()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if not event.pressed and paint_view != null and paint_button == MOUSE_BUTTON_RIGHT:
				finish_stroke()
				return
			if event.pressed and paint_view == null and bzcc_rmb_paint_active(panel) and not event.alt_pressed:
				_start_brush_stroke(panel, event.position, MOUSE_BUTTON_RIGHT, true)
				return
			if panel == scene_view and event.pressed:
				push_view_history()
			return
		if panel == scene_view and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
			push_view_history()
		if event.button_index == MOUSE_BUTTON_LEFT:
			if merge_region_select_tool:
				if event.pressed and not merge_region_selecting:
					if panel == top:
						var merge_start: Vector2 = panel.sample_at(event.position)
						if merge_start.x >= 0:
							merge_region_selecting = true
							merge_region_view = panel
							merge_region_anchor = merge_start
							merge_region_end = merge_start
							top.merge_region_rect = _merge_region_current_rect()
							top.queue_redraw()
				elif not event.pressed and merge_region_selecting:
					if panel != merge_region_view:
						# The release did not reach the viewport that owns the drag.
						# Never commit a rectangle the user did not finish there.
						cancel_merge_region_selection()
						return
					var merge_rect := _merge_region_current_rect()
					merge_region_selecting = false
					merge_region_select_tool = false
					merge_region_view = null
					top.merge_region_rect = Rect2i()
					top.queue_redraw()
					var summary := merge_dialog.select_regions_in_rect(merge_rect, merge_dialog.category_filter, merge_dialog.selection_mode)
					var mode := String(summary.get("mode", "regions"))
					var scope := ""
					if mode == "blocks":
						scope = "%d height + %d colour block(s)" % [int(summary.get("heightBlocks", 0)), int(summary.get("colourBlocks", 0))]
					elif mode == "samples":
						scope = "a %d x %d sample rectangle" % [merge_rect.size.x, merge_rect.size.y]
					else:
						scope = "%d height + %d colour region(s)" % [int(summary.get("heightRegions", 0)), int(summary.get("colourRegions", 0))]
					report("Merge selection: %d conflict(s) selected in %s. Use the selection actions in the Merge dialog." % [
						int(summary.get("conflicts", 0)), scope])
					sync_actions()
				return
			if not event.pressed and paint_view != null and document.water_stroke_active:
				finish_water_stroke()
				return
			if painting_water_active():
				if event.pressed and paint_view == null:
					var water_point: Vector2 = panel.sample_at(event.position)
					if water_point.x >= 0:
						clear_incompatible_preview("water")
						water_add = not event.shift_pressed
						document.begin_water_stroke()
						if document.water_stroke_active:
							paint_view = panel
							paint_button = MOUSE_BUTTON_LEFT
							paint_background = false
							anchor = Vector2(-1, -1)
							water_paint(water_point)
							set_cursor(water_point)
							sync_actions()
						else:
							report(document.error)
				elif not event.pressed and paint_view != null:
					finish_water_stroke()
				return
			if mask_select_tool and (document.color_mask_stroke_active or document.sculpt_mask_stroke_active):
				report("Finish the active Mask stroke before drawing a new selection.")
				return
			if mask_select_tool:
				if event.pressed and not mask_selecting:
					var start: Vector2 = panel.sample_at(event.position)
					if start.x >= 0:
						mask_selecting = true
						mask_select_anchor = start
						mask_select_end = start
						var rect := _mask_current_rect()
						top.mask_selection = rect
						scene_view.set_mask_selection(rect)
						top.queue_redraw()
				elif not event.pressed and mask_selecting:
					var rect := _mask_current_rect()
					mask_selecting = false
					if document.set_mask_selection(rect, true):
						set_mask_select_tool(false)
						_sync_mask_selection_overlay()
						report("Mask selection set; mask brush paints inside it only.")
					else:
						report(document.error)
					sync_actions()
				return
			if not pending_place_spec.is_empty():
				if event.pressed:
					var place_pt: Vector2 = panel.sample_at(event.position)
					if place_pt.x >= 0.0:
						place_object_at_sample(place_pt)
						if not event.shift_pressed:
							pending_place_spec.clear()
							scene_view.hide_placement_ghost()
							workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)
							sync_actions()
				return
			if object_tool.active:
				if event.pressed and event.alt_pressed and object_tool.selected >= 0:
					if object_tool.start_rotate(panel, event.position, event.shift_pressed):
						report(object_tool.description())
						sync_actions()
					else:
						report("Select a placed object with a plain click before Alt+LMB rotate.")
					return
				if event.pressed and event.ctrl_pressed and not event.alt_pressed and object_tool.selected >= 0 and object_tool.drag_view == null:
					var ctrl_pick := object_tool.pick_object_at(panel, event.position)
					if object_tool.start_rotate(panel, event.position, event.shift_pressed, true, ctrl_pick):
						report(object_tool.description())
						sync_actions()
						return
				if event.pressed and event.shift_pressed and not event.ctrl_pressed and object_tool.selected >= 0 and object_tool.drag_view == null:
					if object_tool.start_rotate(panel, event.position, true):
						report(object_tool.description())
						sync_actions()
						return
				if event.pressed and object_tool.drag_view == null:
					object_tool.start(panel, event.position, event.ctrl_pressed)
					if not object_tool.selected_views.is_empty():
						workspace_state.select_objects(object_tool.selected_views, object_tool.selected)
						object_attributes.refresh_selection(document, object_tool.selected_views)
						workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT)
						scene_tree.select_objects(object_tool.selected_views)
					elif object_tool.selected >= 0:
						workspace_state.select_object(object_tool.selected)
						object_attributes.refresh(document, object_tool.selected)
						workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT)
						scene_tree.select_entry("object", object_tool.selected)
					report(object_tool.description() if object_tool.selected >= 0 else "Select an object in either view.")
					sync_actions()
				elif not event.pressed and object_tool.drag_view != null:
					finish_object_drag(true)
				return
			if move_path_button.button_pressed and path_list.selected > 0:
				if event.pressed and path_drag_view == null:
					start_point_drag(panel, event.position, event.shift_pressed)
				elif not event.pressed and path_drag_view != null:
					finish_point_drag(true)
				return
			if event.pressed and paint_view == null:
				_start_brush_stroke(panel, event.position, MOUSE_BUTTON_LEFT, false)
			elif not event.pressed and paint_button == MOUSE_BUTTON_LEFT:
				finish_stroke()


func paint(point: Vector2) -> void:
	if point.x < 0:
		anchor = point
		return
	var spacing := document.package.terrain.SPACING
	if anchor.x < 0:
		brush_panel.apply_dab(document, point, 1.0, false, paint_background)
	else:
		var segments := maxi(1, ceili(anchor.distance_to(point) / maxf(1, brush_panel.radius_m / spacing * 0.3)))
		for i in range(1, segments + 1):
			brush_panel.apply_dab(document, anchor.lerp(point, float(i) / segments), 1.0, false, paint_background)
	anchor = point


func _toggle_move_objects(enable: bool) -> void:
	if enable and not _require_document("move objects"):
		move_objects_button.set_pressed_no_signal(false)
		return
	if enable and document.object_count() == 0:
		report("This map has no objects to move. Place one with the Object Browser first.")
		move_objects_button.set_pressed_no_signal(false)
		return
	move_objects_button.set_pressed_no_signal(enable)
	object_tool_changed()


func object_tool_changed() -> void:
	if document == null:
		if move_objects_button.button_pressed:
			move_objects_button.set_pressed_no_signal(false)
			_require_document("move objects")
		return
	cancel_all_slider_gestures()
	if paint_view != null and (document == null or not document.water_stroke_active):
		finish_stroke()
	elif document != null and document.stroke_active:
		document.end_stroke()
		sync_actions()
	if document != null and document.sculpt_stroke_active:
		document.cancel_sculpt_stroke()
		paint_view = null
	if document != null and document.sculpt_mask_stroke_active:
		document.cancel_sculpt_mask_stroke()
		paint_view = null
	if document != null and document.color_stroke_active:
		document.cancel_color_stroke()
		paint_view = null
	if document != null and document.color_mask_stroke_active:
		document.cancel_color_mask_stroke()
		paint_view = null
	if move_objects_button.button_pressed:
		clear_incompatible_preview("object")
		leave_water_paint()
		cancel_place_object(false)
		if path_drag_view != null:
			finish_point_drag(false)
		move_path_button.set_pressed_no_signal(false)
		if workspace_state.center_mode in [WorkspaceState.CenterMode.NODES, WorkspaceState.CenterMode.NEW_MAP, WorkspaceState.CenterMode.SETTINGS]:
			set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
		object_tool.set_active(true)
		workspace_state.set_tool(WorkspaceState.Tool.OBJECT_MOVE)
		var attr_views: Array[int] = []
		if not object_tool.selected_views.is_empty():
			attr_views.assign(object_tool.selected_views)
		elif object_tool.selected >= 0:
			attr_views.append(object_tool.selected)
		object_attributes.refresh_selection(document, attr_views)
		workspace_state.set_inspector_context(WorkspaceState.InspectorContext.OBJECT, not workspace_state.pinned_inspector)
		report("Drag an object in either view. Ctrl+LMB drag rotates (Ctrl+click multi-selects). Shift snaps. Esc cancels.")
	else:
		leave_object_tool()
		workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)
		report("Terrain brush ready.")
	set_cursor(cursor)
	sync_actions()


func leave_object_tool() -> void:
	if object_tool.drag_view != null:
		finish_object_drag(false)
	move_objects_button.set_pressed_no_signal(false)
	if object_tool.active:
		object_tool.set_active(false)


func finish_object_drag(commit: bool) -> void:
	var applied := object_tool.finish(commit)
	if not object_tool.selected_views.is_empty():
		workspace_state.select_objects(object_tool.selected_views, object_tool.selected)
		object_attributes.refresh_selection(document, object_tool.selected_views)
		scene_tree.select_objects(object_tool.selected_views)
	elif object_tool.selected >= 0:
		workspace_state.select_object(object_tool.selected)
		object_attributes.refresh(document, object_tool.selected)
		scene_tree.select_entry("object", object_tool.selected)
	report(object_tool.description() if applied else document.error)
	sync_actions()


func object_position_changed(index: int) -> void:
	object_tool.position_changed(index)
	if object_tool.selected_views.size() > 1 and object_tool.selected_views.has(index):
		object_attributes.refresh_selection(document, object_tool.selected_views)
	elif object_tool.selected == index:
		object_attributes.refresh(document, index)
	if object_tool.active and object_tool.selected == index:
		report(object_tool.description())
	sync_actions()


func objects_topology_changed() -> void:
	if loaded_objects == document:
		scene_view.object_models.rebuild(document)
		top.queue_redraw()
	var valid_sel: Array[int] = []
	for v in object_tool.selected_views:
		if document != null and document.valid_view_object(v):
			valid_sel.append(v)
	object_tool.selected_views = valid_sel
	if object_tool.selected >= document.object_count():
		object_tool.selected = valid_sel[valid_sel.size() - 1] if not valid_sel.is_empty() else -1
		if object_tool.active:
			object_tool.set_active(true)
	if object_attributes.is_visible_in_tree():
		var refresh_views: Array[int] = []
		if not valid_sel.is_empty():
			refresh_views.assign(valid_sel)
		elif object_tool.selected >= 0:
			refresh_views.append(object_tool.selected)
		object_attributes.refresh_selection(document, refresh_views)
	var selected_key := scene_tree.selected_stable_key()
	if selected_key.begins_with("obj:") and document != null and document.view_for_object_stable_key(selected_key) < 0:
		scene_tree.clear_selection()
	scene_tree.request_rebuild()
	sync_actions()


func finish_stroke() -> void:
	if paint_view == null:
		return
	# Complete every hold tick owed by elapsed time before the transaction
	# closes (F87-06/Wave D: frame-rate independent final stroke output).
	_flush_hold_paint_debt()
	paint_view = null
	paint_button = MOUSE_BUTTON_LEFT
	paint_background = false
	paint_hold_elapsed = 0.0
	if document.color_mask_stroke_active:
		document.end_color_mask_stroke()
		layers_panel.refresh()
		report("Color mask stroke recorded in the active layer.")
		sync_actions()
		return
	if document.color_stroke_active:
		document.end_color_stroke()
		if document.has_preview() and document.preview_owner == "color":
			workspace_state.active_preview_owner = "color"
		layers_panel.refresh()
		report("Color stroke recorded as sparse RGB samples in the active layer.")
		sync_actions()
		return
	if document.sculpt_mask_stroke_active:
		document.end_sculpt_mask_stroke()
		if document.has_preview() and document.preview_owner == "sculpt":
			workspace_state.active_preview_owner = "sculpt"
		layers_panel.refresh()
		report("Sculpt mask stroke recorded in the active layer.")
		sync_actions()
		return
	if document.sculpt_stroke_active:
		document.end_sculpt_stroke()
		if not document.has_preview():
			document.sculpt_preview()
		if document.has_preview() and document.preview_owner == "sculpt":
			workspace_state.active_preview_owner = "sculpt"
		layers_panel.refresh()
		report("Sculpt stroke recorded as sparse deltas in the active layer.")
		sync_actions()
		return
	if document.active_sculpt_uid >= 0 and document.stroke_layer == Terrain.Layer.HEIGHT and brush_panel.mode in [BrushPanel.Mode.RAISE, BrushPanel.Mode.LOWER] and not document.stroke_active:
		layers_panel.refresh()
		report("Sculpt stroke recorded as sparse deltas in the active layer.")
		sync_actions()
		return
	document.end_stroke()
	sync_actions()
	match document.stroke_layer:
		Terrain.Layer.COLOR:
			report("%d native color samples changed" % document.package.terrain.color_edits.size())
		Terrain.Layer.TILES:
			report("%d native texture blocks changed" % document.package.terrain.tile_edits.size())
		_:
			report("%d terrain samples changed" % document.edits.size())


## Abort every in-flight painting gesture (terrain, material, sculpt, masks, water)
## without recording history and without losing already committed work. Used on
## OS focus loss, lost mouse capture and confirmed document switches.
func cancel_active_paint_gesture(notify: bool = true) -> bool:
	var cancelled := false
	if document != null:
		if document.color_mask_stroke_active:
			document.cancel_color_mask_stroke()
			cancelled = true
		if document.color_stroke_active:
			document.cancel_color_stroke()
			cancelled = true
		if document.sculpt_mask_stroke_active:
			document.cancel_sculpt_mask_stroke()
			cancelled = true
		if document.sculpt_stroke_active:
			document.cancel_sculpt_stroke()
			cancelled = true
		if document.stroke_active:
			document.cancel_stroke()
			cancelled = true
		if document.water_stroke_active:
			document.cancel_water_stroke()
			if water_tools != null:
				water_tools.refresh_layers()
			cancelled = true
	if mask_selecting:
		mask_selecting = false
		mask_select_anchor = Vector2(-1, -1)
		mask_select_end = Vector2(-1, -1)
		top.mask_selection = Rect2i()
		scene_view.set_mask_selection(Rect2i())
		top.queue_redraw()
		cancelled = true
	if paint_view != null:
		cancelled = true
	paint_view = null
	paint_button = MOUSE_BUTTON_LEFT
	paint_background = false
	paint_hold_elapsed = 0.0
	anchor = Vector2(-1, -1)
	if cancelled:
		layers_panel.refresh()
		sync_actions()
		if notify:
			report("In-progress stroke cancelled; the editor no longer owns that gesture.")
	return cancelled


## True while one of this editor's floating workspace windows holds OS focus.
## Those are real Windows, so their focus is not a reason to cancel a stroke.
func _floating_window_focused() -> bool:
	return _child_window_focused(self)


func _child_window_focused(node: Node) -> bool:
	for child in node.get_children():
		if child is Window:
			var win := child as Window
			if win.visible and win.has_focus():
				return true
		if _child_window_focused(child):
			return true
	return false


func water_paint(point: Vector2) -> void:
	if point.x < 0:
		anchor = point
		return
	var spacing := document.package.terrain.SPACING
	var radius_m := water_tools.radius_m()
	var layer := water_tools.current_layer()
	if anchor.x < 0:
		document.water_dab(point, radius_m, layer, water_add)
	else:
		var segments := maxi(1, ceili(anchor.distance_to(point) / maxf(1, radius_m / spacing * 0.25)))
		for i in range(1, segments + 1):
			document.water_dab(anchor.lerp(point, float(i) / segments), radius_m, layer, water_add)
	anchor = point


func finish_water_stroke() -> void:
	if paint_view == null or not document.water_stroke_active:
		return
	var layer := document.water_stroke_layer if document.water_stroke_layer >= 0 else water_tools.current_layer()
	paint_view = null
	document.end_water_stroke(layer)
	water_tools.refresh_layers()
	report("Water stroke done. Layer %d has %d block edits." % [layer + 1, document.water_edits.get(layer, {}).size()])
	sync_actions()


func painting_water_active() -> bool:
	return painting_water and workspace_state.active_tool == WorkspaceState.Tool.WATER_PAINT and document != null and water_tools.document == document


func leave_water_paint() -> void:
	if paint_view != null and document != null and document.water_stroke_active:
		finish_water_stroke()
	painting_water = false
	if water_tools != null and water_tools.paint_toggle.button_pressed:
		water_tools.paint_toggle.set_pressed_no_signal(false)
	if workspace_state.active_tool == WorkspaceState.Tool.WATER_PAINT:
		workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)


func _water_begin() -> void:
	if document == null:
		return
	var game := game_path.text.strip_edges()
	var vrv := vrv_path.text.strip_edges()
	var extra_roots: Array = []
	if not game.is_empty():
		var env := mod_registry.resolve_content_environment(document, game, vrv)
		extra_roots = env.get("linkedFolders", []) + env.get("modAssetRoots", [])
	water_tools.begin(document, game, asset_adapter(), extra_roots)
	scene_view.apply_water_appearance(water_tools.current_appearance())


func toggle_water_edit() -> void:
	if not _require_document("edit water"):
		return
	if document.package == null or document.package.water == null:
		report("This map has no native .WAT water layer to edit.")
		return
	clear_incompatible_preview("water")
	_water_begin()
	if workspace_state.center_mode in [WorkspaceState.CenterMode.NODES, WorkspaceState.CenterMode.SHADER_GRAPH, WorkspaceState.CenterMode.NEW_MAP, WorkspaceState.CenterMode.SETTINGS]:
		set_center_mode(WorkspaceState.CenterMode.SPLIT_3D_2D)
	workspace_state.set_inspector_context(WorkspaceState.InspectorContext.WATER, true)
	workspace_state.set_tool(WorkspaceState.Tool.WATER_PAINT)
	water_button.set_pressed_no_signal(true)
	toggle_water()
	sync_actions()


func update_water_painting() -> void:
	var want_paint := water_tools.painting() and document != null and water_tools.document == document
	if want_paint and not painting_water:
		if path_drag_view != null:
			finish_point_drag(false)
		move_path_button.set_pressed_no_signal(false)
		leave_object_tool()
		cancel_place_object(false)
		if paint_view != null:
			finish_stroke()
		workspace_state.set_tool(WorkspaceState.Tool.WATER_PAINT)
	elif not want_paint and workspace_state.active_tool == WorkspaceState.Tool.WATER_PAINT:
		workspace_state.set_tool(WorkspaceState.Tool.TERRAIN_BRUSH)
	painting_water = want_paint
	set_cursor(cursor)
	sync_actions()


func refresh_water() -> void:
	if document != null and document.package != null and document.package.water != null:
		if painting_water_active() and not top.water_visible:
			water_button.set_pressed_no_signal(true)
			top.water_visible = true
			scene_view.show_water(true)
	top.queue_redraw()
	scene_view.rebuild_water()
	water_tools.update_visibility_diagnostic()
	scene_tree.rebuild()
	sync_actions()


func _exit_tree() -> void:
	# NS23 Wave A (F88-03): normal quit routes through the responsive finishing
	# state in _terminate(), so this join is the last-resort ownership cleanup
	# when the tree is destroyed directly. The worker is asked to stop at a
	# safe cancellation boundary first; no transaction is killed mid-write.
	_stop_autosave_poll_timer()
	if _autosave_thread != null and _autosave_thread.is_started():
		_set_autosave_cancel_requested(true)
		_autosave_thread.wait_to_finish()
		_autosave_thread = null
		_autosave_job = {}
	if object_thread != null and object_thread.is_started():
		object_thread.wait_to_finish()
