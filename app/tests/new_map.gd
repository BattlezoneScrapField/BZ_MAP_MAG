extends SceneTree
## A new map from the blank one inside the program, and the mod that a map belongs to
## by its folder. Needs neither the game nor a map of somebody.

const Snapshots := preload("res://bridge/snapshots.gd")
const Document := preload("res://core/map_document.gd")
const ModRegistry := preload("res://core/mod_registry.gd")
const Wizard := preload("res://tools/new_map_wizard.gd")
const TerrainFolders := preload("res://formats/terrain_folders.gd")

var failures := 0
var scratch := ""


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok:
		failures += 1


func _run() -> void:
	scratch = OS.get_user_data_dir().path_join("new-map-test-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(scratch)
	names()
	for mode: Array in [["stock", "blank", []], ["stock", "instant", ["Recycler", "RecyclerEnemy", "hold1", "edge_path"]],
			["vsr", "strategy", ["Player_1", "Enemy_11", "edge_path"]], ["vrv", "strategy", ["Player_1", "11Patrol1", "11MLay1"]]]:
		blank_map(mode[0], mode[1], mode[2])
	await page()
	folders()
	Snapshots.new().remove_tree(scratch, scratch.get_base_dir())
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)


func names() -> void:
	for good in ["my_map", "Duel-27", "a", "0"]:
		check(Snapshots.valid_map_name(good), "'%s' is a name" % good)
	for bad in ["", "my map", "../up", "карта", "-a", "a.b", "x".repeat(41)]:
		check(not Snapshots.valid_map_name(bad), "'%s' is no name" % bad)


func blank_map(mod: String, mission: String, paths: Array) -> void:
	var what := "%s/%s" % [mod, mission]
	var folder := scratch.path_join(mod + "-" + mission)
	var writer := Snapshots.new()
	check(writer.create_native_flat_map(ModRegistry.BLANK_MAP, folder, 1024, 30.0, "", {
		"name": "first_try", "mod_profile": mod, "mission_profile": mission, "configure_mission": true,
	}), "%s is made: %s" % [what, writer.error])
	var files := DirAccess.get_files_at(folder)
	for suffix in ["bzn", "trn", "ter", "sky"]:
		check("first_try." + suffix in files, "%s has first_try.%s" % [what, suffix])
	for file in files:
		check(file.begins_with("first_try."), "%s: %s has the name of the map" % [what, file])
	var bytes := FileAccess.get_file_as_bytes(folder.path_join("first_try.bzn"))
	check(TerrainFolders.name_in(bytes) == "first_try", "%s: the map file names its own land" % what)
	check(not "new_map" in bytes.get_string_from_ascii() and bytes.size() > 0, "%s: nothing of the old name is left" % what)
	var map := Document.new()
	check(map.open(folder.path_join("first_try.bzn")), "%s opens: %s" % [what, map.error])
	if map.package == null:
		return
	var found := PackedStringArray()
	for path: Dictionary in map.package.paths:
		found.append(String(path["name"]))
	for path: String in paths:
		check(path in found, "%s has the path %s" % [what, path])
	check(map.object_count() >= 1, "%s has a player" % what)


func page() -> void:
	var wizard := Wizard.new()
	root.add_child(wizard)
	await process_frame
	wizard.begin(ModRegistry.new(), "", "stock", scratch)
	check(wizard.source_bzn_field.text == ModRegistry.BLANK_MAP, "the page begins with the blank map of the program")
	var made: Array[String] = []
	wizard.map_created.connect(func(path: String, _e: String, _m: String, _i: String): made.append(path))
	wizard.name_field.text = "two words"
	wizard.create_selected_map()
	check(made.is_empty() and wizard.status_label.visible, "a wrong name is told")
	wizard.name_field.text = "page_map"
	wizard.create_selected_map()
	check(made == [scratch.path_join("page_map/page_map.bzn")], "the page makes the map: " + wizard.status_label.text)
	wizard.show()
	wizard.create_selected_map()
	check(made.size() == 1, "a folder that exists is left alone")
	wizard.free()


func folders() -> void:
	var game := scratch.path_join("game")
	var shop := scratch.path_join("shop")
	var texts := {
		"1325933293/1325933293.ini": "modType = \"config\"",
		"3820486276/3820486276.ini": "modType = \"config\"\nassetDependencies = \"1325933293\"",
		"700001/700001.ini": "modName = \"Own mod\"\nmodType = \"config\"",
		"700002/700002.ini": "modType = \"multiplayer\"\nassetDependencies = \"1325933293\"",
		"700003/700003.ini": "modType = \"multiplayer\"\nassetDependencies = \"700001\"",
		"700004/700004.ini": "modType = \"multiplayer\"",
	}
	for name: String in texts:
		DirAccess.make_dir_recursive_absolute(shop.path_join(name).get_base_dir())
		FileAccess.open(shop.path_join(name), FileAccess.WRITE).store_string("[WORKSHOP]\n%s\n" % texts[name])
	DirAccess.make_dir_recursive_absolute(game.path_join("bz2r_res"))
	var mods := ModRegistry.new()
	mods.discover_installed(game, "", shop)
	for expected: Array in [
			[shop + "/1325933293/VSR/Missions/a.bzn", "vsr"], [shop + "/3820486276/Core/a.bzn", "vrv"],
			[shop + "/700001/maps/a.bzn", "custom:ws-700001"], [shop + "/700002/maps/a.bzn", "vsr"],
			[shop + "/700003/maps/a.bzn", "custom:ws-700001"], [shop + "/700004/maps/a.bzn", ""],
			[game + "/bz2r_res/Missions/a.bzn", "stock"], [game + "/VRV/deps/VSR/a.bzn", "vsr"],
			[game + "/VRV/Core/a.bzn", "vrv"], [game + "/VRV/deps/700002/a.bzn", "vsr"],
			[game + "/maps/a.bzn", ""], ["D:/else/a.bzn", ""]]:
		check(mods.mod_of_folder(expected[0]) == expected[1], "%s belongs to '%s', told '%s'" % [
			String(expected[0]).trim_prefix(scratch), expected[1], mods.mod_of_folder(expected[0])])
