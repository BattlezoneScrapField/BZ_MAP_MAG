extends SceneTree
## Narrow reproduction for Night Hunt 7/10 ("The stranger's eyes") defects.
## Usage: godot --headless --path app --log-file <log> --script res://tests/nh7_narrow_repro.gd -- <brave.bzn> <scratch>

const EditorScene := preload("res://editor.tscn")
const WorkspaceState := preload("res://ui/workspace_state.gd")
const HistoryClassifier := preload("res://core/history_classifier.gd")

var failures := 0
var editor: Control


func _initialize() -> void:
	call_deferred("run")
	create_timer(120.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)
	else:
		print("PASS: " + label)


func _settle(frames: int = 4) -> void:
	for _i in frames:
		await process_frame


func _root_margin() -> Control:
	for child in editor.get_children():
		if child is MarginContainer:
			return child as Control
	return null


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch>")
		quit(2)
		return
	var brave := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("nh7-narrow-repro.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	var cfg := ConfigFile.new()
	cfg.set_value("autosave", "root", scratch.path_join("empty-autosaves"))
	check(cfg.save(cfg_path) == OK, "scratch settings saved")

	check(HistoryClassifier.domain({"before": {0: 100.0}, "after": {0: 101.0}, "materials": {}}) == "terrain_height",
		"empty materials height transaction classifies as terrain_height")
	check(HistoryClassifier.domain({"before": {}, "after": {}, "materials": {1: {"before": {}, "after": {}}}}) == "terrain_material",
		"populated materials classifies as terrain_material")

	root.size = Vector2i(1120, 690)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	await _settle(5)
	check(not String(editor.status.text).begins_with("Wireframe grid density"),
		"boot status is not overwritten by wire-grid report: " + String(editor.status.text))
	check(editor.layers_panel.add_btn.disabled and String(editor.layers_panel.add_btn.tooltip_text).contains("Open a map first"),
		"boot Layers panel explains disabled Add before a map opens")
	check(editor.object_attributes.rot_m90_btn.disabled and String(editor.object_attributes.rot_m90_btn.tooltip_text).contains("Select an object first"),
		"boot Object Attributes explains disabled rotation before selection")
	editor.new_map_wizard.set_creation_blocked("Save or discard unsaved edits before creating a new map.")
	check(editor.new_map_wizard.create_button.disabled
		and String(editor.new_map_wizard.create_button.tooltip_text).contains("Save or discard unsaved edits"),
		"blocked Create Map puts the reason on the disabled button")

	check(editor.open_map(brave), "Brave fixture opens")
	await _settle(4)
	editor.apply_workspace_preset(WorkspaceState.LayoutPreset.NODES)
	await _settle(5)
	check(editor.layers_panel.size.x <= editor.layers_scroll.size.x + 1.0,
		"Layers panel fits inside the left dock (%s <= %s)" % [str(editor.layers_panel.size), str(editor.layers_scroll.size)])

	editor.ui_font_size = 24
	editor.set_wintage_theme(editor.theme_slug, false, false)
	await _settle(4)
	editor.open_textures_panel()
	await _settle(5)
	var margin := _root_margin()
	var win := editor.get_global_rect()
	var fits := margin != null \
		and margin.get_global_rect().end.x <= win.end.x + 1.0 \
		and margin.get_global_rect().end.y <= win.end.y + 1.0
	check(fits, "font 24 Textures stays inside 1120x690 editor (%s vs %s)" % [
		str(margin.get_global_rect()) if margin != null else "<no margin>", str(win)])

	editor.queue_free()
	await _settle(2)
	print("NH7_NARROW_REPRO: " + ("PASS" if failures == 0 else "FAIL"))
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
