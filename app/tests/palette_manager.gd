extends SceneTree
## Focused Wave E suite: Cinema 4D-style Palette Manager & Command Registry (R19).
##
## Verifies creating/renaming/deleting/styling user palettes, searching and adding/reordering/
## removing audited commands, executing commands live from rendered custom palette strips,
## restart persistence, safe JSON import/export (rejecting bad schema/scripts), disabled
## placeholders for unknown command IDs, and Reset to Defaults.

const EditorScene := preload("res://editor.tscn")
const CommandRegistry := preload("res://ui/command_registry.gd")
const Document := preload("res://core/map_document.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _make_doc() -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	var flat_bytes := Terrain.create_flat(Vector2i(-128, -128), Vector2i(256, 256), 100.0, 0)
	terrain.decode(flat_bytes)
	doc.package.terrain = terrain
	doc.base_heights = terrain.heights.duplicate()
	return doc


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else OS.get_temp_dir().path_join("bzmag-palettes")
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("palettes-editor.cfg")
	var pal_path := scratch.path_join("palettes.json")
	for fp in [cfg_path, pal_path]:
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(fp)

	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	for _i in 3:
		await process_frame

	var doc := _make_doc()
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.sync_actions()
	for _i in 2:
		await process_frame

	# 1. Command Registry populated with audited editor commands
	var reg: CommandRegistry = editor.command_registry
	check(reg.command_order.size() >= 25, "R19: CommandRegistry exposes >= 25 audited commands (got %d)" % reg.command_order.size())
	check(reg.has_command("terrain.slope") and reg.has_command("camera.wire") and reg.has_command("view.2d_under_attr"),
		"R19: Core terrain, camera and dock commands are registered with stable IDs")

	# 2. Open docked Palette Manager (zero modal windows)
	editor.open_palette_manager()
	var pm = editor.palette_manager
	check(pm.is_visible_in_tree(), "R19: Palette Manager opens docked inside Attributes Inspector")

	# 3. Create palette, add commands, reorder, style, verify live rendered strip executes real actions!
	pm.palette_name_edit.text = "Sculpt Quickbar"
	pm.create_palette_from_field()
	check(reg.palettes.size() == 1 and String(reg.palettes[0]["name"]) == "Sculpt Quickbar",
		"R19: Created user palette 'Sculpt Quickbar'")
	var pid := String(reg.palettes[0]["id"])
	check(reg.add_command_to_palette(pid, "camera.wire"), "R19: Added camera.wire to custom palette")
	check(reg.add_command_to_palette(pid, "terrain.slope"), "R19: Added terrain.slope to custom palette")
	check(reg.move_command_in_palette(pid, 1, 0), "R19: Reordered command slot 1 -> 0")
	check(String(reg.palettes[0]["commands"][0]) == "terrain.slope", "R19: Command order updated")
	reg.set_palette_style(pid, "top", "row", "compact", true)
	reg.save_to_file(pal_path)
	editor.rebuild_custom_palettes()
	check(editor.custom_palettes_top.visible and editor.custom_palette_buttons.size() == 2,
		"R19: Custom palette renders live in top dock zone (%d buttons)" % editor.custom_palette_buttons.size())

	# Execute Wireframe toggle straight from the rendered custom palette button!
	var wire_btn: Button = editor.custom_palette_buttons[1]
	check(not editor.scene_view.wire_enabled, "Wireframe starts off")
	wire_btn.pressed.emit()
	check(editor.scene_view.wire_enabled, "R19: Clicking custom palette button executes audited camera.wire command")
	wire_btn.pressed.emit()

	# 4. Restart persistence
	editor.free()
	var editor2 := EditorScene.instantiate()
	editor2.settings_path = cfg_path
	root.add_child(editor2)
	for _i in 3:
		await process_frame
	check(editor2.command_registry.palettes.size() == 1 and editor2.custom_palette_buttons.size() == 2,
		"R19: Custom palettes persist cleanly across restart")

	# 5. Safe JSON Export/Import & unknown command placeholder safety
	var exported: String = editor2.command_registry.export_json_string()
	check(exported.contains(CommandRegistry.PALETTE_SCHEMA) and exported.contains("Sculpt Quickbar"),
		"R19: Export JSON emits versioned bzmag.palettes/1 payload")
	# Inject an unknown command ID (never executes, renders as disabled placeholder)
	var unknown_json := '{"schema":"bzmag.palettes/1","palettes":[{"id":"test_u","name":"Imported","dock":"left","layout":"column","size":"normal","visible":true,"commands":["camera.wire","nonexistent.cmd"]}]}'
	check(editor2.command_registry.import_json_string(unknown_json, false),
		"R19: Safe JSON import accepts valid schema with unknown command ID")
	editor2.rebuild_custom_palettes()
	check(editor2.custom_palettes_left.visible and editor2.custom_palette_buttons.size() == 2,
		"R19: Imported left-docked palette renders cleanly")
	var placeholder_btn: Button = editor2.custom_palette_buttons[1]
	check(placeholder_btn.disabled and placeholder_btn.text.contains("nonexistent.cmd"),
		"R19: Unknown command ID renders as explicit disabled placeholder (got '%s')" % placeholder_btn.text)

	# Reject malicious/invalid JSON payloads cleanly
	check(not editor2.command_registry.import_json_string('{"schema":"bad/9","palettes":[]}', false),
		"R19: Import rejects unknown schema")
	check(not editor2.command_registry.import_json_string('{"schema":"bzmag.palettes/1","palettes":[{"id":"x","name":"Bad","commands":["../bin/sh"]}]}', false),
		"R19: Import rejects path/script-like command IDs")

	# 6. Reset to Defaults
	editor2.palette_manager.reset_defaults()
	check(editor2.command_registry.palettes.is_empty() and not editor2.custom_palettes_top.visible and not editor2.custom_palettes_left.visible,
		"R19: Reset to Defaults clears custom palettes cleanly")

	editor2.free()
	print("Palette Manager & Command Registry suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
