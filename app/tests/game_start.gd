extends SceneTree
## Finding the game and starting a map in it, without the game: with folders made up here.
## Usage: godot --headless --path app --script res://tests/game_start.gd

const Game := preload("res://bridge/game.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_buffer(bytes)


## The part of a Windows program that holds its version.
func program(major: int, minor: int, build: int) -> PackedByteArray:
	var bytes := PackedByteArray([0xBD, 4, 0, 0xBD])
	bytes.resize(200)
	var at := bytes.size()
	bytes.resize(at + 52)
	bytes.encode_u32(at, 0xFEEF04BD)
	bytes.encode_u32(at + 4, 0x10000)
	bytes.encode_u16(at + 8, minor)
	bytes.encode_u16(at + 10, major)
	bytes.encode_u16(at + 14, build)
	return bytes


func _init() -> void:
	var root := OS.get_temp_dir().replace("\\", "/").path_join("bzmag-game-%d" % OS.get_process_id())
	var steam := root.path_join("Steam")
	var library := root.path_join("Games")
	var game := library.path_join("steamapps/common/BZ2R")
	write(steam.path_join("steamapps/libraryfolders.vdf"), ("\"libraryfolders\"\n{\n\t\"0\"\n\t{\n\t\t\"path\"\t\t\"%s\"\n\t}\n\t\"1\"\n\t{\n\t\t\"path\"\t\t\"%s\"\n\t}\n}\n" % [
		steam.replace("/", "\\\\"), library.replace("/", "\\\\")]).to_utf8_buffer())
	check(Game.find_in(steam).is_empty(), "no game in the libraries")
	write(library.path_join("steamapps/appmanifest_624970.acf"), "\"AppState\"\n{\n\t\"appid\"\t\t\"624970\"\n\t\"installdir\"\t\t\"BZ2R\"\n}\n".to_utf8_buffer())
	check(Game.find_in(steam).is_empty(), "a manifest without the game itself")
	write(game.path_join("battlezone2.exe"), program(2, 0, 185))
	DirAccess.make_dir_recursive_absolute(game.path_join("bz2r_res"))
	check(Game.find_in(steam) == game, "the game stands in the second library: " + Game.find_in(steam))
	check(Game.find_in(root.path_join("none")).is_empty() and Game.find_in("").is_empty(), "no Steam, no game")

	check(Game.version(game) == [2, 0, 185], "version %s" % [Game.version(game)])
	check(Game.needs_conversion(game, 1196) and not Game.needs_conversion(game, 1192), "2.0.185 needs 1192")
	write(game.path_join("battlezone2.exe"), program(2, 0, 206))
	check(not Game.needs_conversion(game, 1196), "a newer game opens newer maps itself")
	write(game.path_join("battlezone2.exe"), PackedByteArray([1, 2, 3]))
	check(Game.version(game).is_empty() and Game.needs_conversion(game, 1196), "an unknown program counts as the old one")

	var mods: Array[String] = ["C:/mods/one", "C:/mods/two"]
	var text := Game.config_text(mods)
	var order := [text.find("@mydocsdir\\map"), text.find("C:\\mods\\one"), text.find("C:\\mods\\two"), text.find("@rootdir\\bz2r_res")]
	check(order[0] > 0 and order[0] < order[1] and order[1] < order[2] and order[2] < order[3], "the map comes first, the game last")
	check(text.count("{") == 2 and text.count("}") == 2 and text.count("(\"") == text.count("\")"), "brackets are closed")

	for path in ["Steam/steamapps/libraryfolders.vdf", "Games/steamapps/appmanifest_624970.acf", "Games/steamapps/common/BZ2R/battlezone2.exe",
			"Games/steamapps/common/BZ2R/bz2r_res", "Games/steamapps/common/BZ2R", "Games/steamapps/common", "Games/steamapps", "Games",
			"Steam/steamapps", "Steam", ""]:
		DirAccess.remove_absolute(root.path_join(path))
	check(not DirAccess.dir_exists_absolute(root), "nothing is left behind")
	print("FAILURES: ", failures)
	quit(1 if failures else 0)
