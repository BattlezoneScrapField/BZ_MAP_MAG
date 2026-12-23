extends RefCounted
## The installed game: where it is, which version it has, and how a map starts in it.
##
## Nothing of the game is changed. One small CONFIG file stands in the folder of the game
## while the map is played, because the game looks for it only there. Settings, pilots and
## saves of the player stay out of it: PROFILE is a folder of its own beside them.

const APP_ID := "624970"
const CONFIG := "BZMapMag.cfg"
const PROFILE := "BZMAG_Playtest"
const EXE := "battlezone2.exe"
## Up to this version the game opens maps up to BZN 1192 only.
const LAST_OLD_GAME := [2, 0, 185]
const LAST_OLD_MAP := 1192
## Turns newer maps into 1192. Not in the repository: see README, "Build".
const CONVERTER := "res://bin/BZN_Map_Compatibility_Converter.exe"
const MAX_TEXT := 8 * 1024 * 1024


static func valid(folder: String) -> bool:
	return folder.is_absolute_path() and FileAccess.file_exists(folder.path_join(EXE)) \
		and DirAccess.dir_exists_absolute(folder.path_join("bz2r_res"))


## The folder of the game as Steam knows it, or "".
static func find() -> String:
	if OS.get_name() != "Windows":
		return ""
	var steams: Array[String] = [
		_registry("HKCU\\Software\\Valve\\Steam", "SteamPath"),
		_registry("HKLM\\SOFTWARE\\WOW6432Node\\Valve\\Steam", "InstallPath"),
		OS.get_environment("ProgramFiles(x86)").path_join("Steam"),
	]
	for steam in steams:
		var folder := find_in(steam)
		if not folder.is_empty():
			return folder
	return ""


## Looks through all libraries of one installed Steam.
static func find_in(steam: String) -> String:
	if not steam.is_absolute_path() or not DirAccess.dir_exists_absolute(steam):
		return ""
	var libraries := PackedStringArray([steam])
	libraries.append_array(_vdf(_text(steam.path_join("steamapps/libraryfolders.vdf")), "path"))
	for library in libraries:
		var apps := library.path_join("steamapps")
		for name in _vdf(_text(apps.path_join("appmanifest_%s.acf" % APP_ID)), "installdir"):
			var folder := apps.path_join("common").path_join(name).replace("\\", "/").simplify_path()
			if valid(folder):
				return folder
	return ""


## [major, minor, build] out of the program itself, [] when it cannot be read.
static func version(folder: String) -> Array:
	var bytes := FileAccess.get_file_as_bytes(folder.path_join(EXE))
	var at := bytes.find(0xBD)
	while at >= 0 and at + 16 <= bytes.size():
		# VS_FIXEDFILEINFO: signature, 1.0, file version as four words
		if bytes.decode_u32(at) == 0xFEEF04BD and bytes.decode_u32(at + 4) == 0x10000:
			return [bytes.decode_u16(at + 10), bytes.decode_u16(at + 8), bytes.decode_u16(at + 14)]
		at = bytes.find(0xBD, at + 1)
	return []


## Only a game that is known to be newer opens newer maps itself.
static func needs_conversion(folder: String, bzn_version: int) -> bool:
	if bzn_version <= LAST_OLD_MAP:
		return false
	var found := version(folder)
	return found.is_empty() or found <= LAST_OLD_GAME


static func converter_ready() -> bool:
	return FileAccess.file_exists(CONVERTER)


## Writes the map of a folder for the old game into a new folder. Returns "" or the reason.
static func convert(map: String, target: String) -> String:
	if not converter_ready():
		return "This build of the editor has no map converter."
	var tool_path := ProjectSettings.globalize_path("user://").path_join(CONVERTER.get_file())
	var wanted := FileAccess.get_file_as_bytes(CONVERTER)
	if FileAccess.get_file_as_bytes(tool_path) != wanted:
		var file := FileAccess.open(tool_path, FileAccess.WRITE)
		if file == null or not file.store_buffer(wanted):
			return "Could not write " + tool_path
		file.close()
	var output := []
	if OS.execute(tool_path, PackedStringArray([map, "--to", target]), output, true) != 0:
		return "The map could not be converted for this game. " + "".join(output).strip_edges()
	return ""


static func profile_folder() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("My Games/Battlezone Combat Commander").path_join(PROFILE)


## The first folder that has a file wins in the game, so the map comes before the mods.
static func config_text(mods: Array[String]) -> String:
	var lines := PackedStringArray([
		"ConfigureFileSystem()", "{", "\tAppendToMyDocs(\"%s\");" % PROFILE,
		"\tConfigureStream(\"base\")", "\t{", "\t\tAddDirRecurse(\"@mydocsdir\\map\");"])
	for folder in mods:
		lines.append("\t\tAddDirRecurse(\"%s\");" % folder.replace("/", "\\"))
	lines.append_array(PackedStringArray([
		"\t\tAddDirRecurse(\"@rootdir\\bz2r_res\");", "\t\tAddLangDir(\"@rootdir\\bz2r_loc\");",
		"\t\tAddDir(\"@rootdir\\bz2r_loc\");", "\t}", "\tSetActiveStream(\"base\");",
		"\tSetPilotsDirectory(\"@mydocsdir\\pilots\");", "\tSetSavesDirectory(\"@mydocsdir\\saved\");",
		"\tSetEditorDirectory(\"@mydocsdir\\EditorSaves\");", "}", ""]))
	return "\r\n".join(lines)


## The number of a process that lives as long as the game and ends with its exit code.
## `start` is needed because the game takes everything from the folder it is started in.
static func start(folder: String, mission: String, mods: Array[String], in_editor: bool) -> int:
	var file := FileAccess.open(folder.path_join(CONFIG), FileAccess.WRITE)
	if file == null or not file.store_string(config_text(mods)):
		return -1
	file.close()
	var own := folder.replace("/", "\\")
	var arguments := PackedStringArray(["/d", "/c", "start", "BZ Map Mag", "/wait", "/D", own,
		own + "\\" + EXE, "/win", "/nointro", "/config", CONFIG])
	if in_editor:
		arguments.append_array(PackedStringArray(["/startedit", "/noscript"]))
	arguments.append(mission)
	# Tells Steam which game this is, as Steam itself does.
	OS.set_environment("SteamAppId", APP_ID)
	return OS.create_process("cmd.exe", arguments, false)


static func finished(folder: String) -> void:
	DirAccess.remove_absolute(folder.path_join(CONFIG))


static func steam_runs() -> bool:
	var output := []
	OS.execute("tasklist.exe", PackedStringArray(["/FI", "IMAGENAME eq steam.exe", "/NH"]), output)
	return "".join(output).to_lower().contains("steam.exe")


static func _registry(key: String, name: String) -> String:
	var output := []
	if OS.execute("reg.exe", PackedStringArray(["query", key, "/v", name]), output) != 0:
		return ""
	return "".join(output).get_slice("REG_SZ", 1).strip_edges() if "REG_SZ" in "".join(output) else ""


static func _text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_as_text() if file != null and file.get_length() <= MAX_TEXT else ""


static func _vdf(text: String, name: String) -> PackedStringArray:
	var values := PackedStringArray()
	for found in RegEx.create_from_string("(?m)^\\s*\"%s\"\\s*\"([^\"]*)\"" % name).search_all(text):
		values.append(found.get_string(1).replace("\\\\", "\\"))
	return values
