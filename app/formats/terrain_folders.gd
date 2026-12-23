extends RefCounted
## Finds the terrain of a map. The map file names it, and it may lie in another folder:
## maps for one player often stand on the terrain of a map for several, and mods build new
## maps on the terrains of the game.

## The name stands within the first bytes of the map file.
const HEAD := 4096
const MAX_FOLDERS := 20000
const MAX_FOLDERS_ELSEWHERE := 500

## `bz2r_res` of the installed game; a map in a Steam library finds it by itself.
static var game_folder := ""
## Mod or game folder -> file name of a .trn in small letters -> folders with it.
static var _index: Dictionary = {}
static var _found: Dictionary = {}


## The name of the terrain, without an extension; empty when the file does not say.
static func name_in(bzn: PackedByteArray) -> String:
	var head := bzn.slice(0, HEAD)
	var text := head.get_string_from_ascii()
	var at := text.find("g_TerrainName = ")
	if at >= 0:
		return text.substr(at + 16).get_slice("\n", 0).strip_edges()
	at = text.find("binarySave [1] =")
	at = text.find("true", at) if at >= 0 else -1
	if at < 0:
		return ""
	at += 4
	while at < head.size() and head[at] in [10, 13]:
		at += 1
	while at + 3 <= head.size():
		var length := head.decode_u16(at + 1)
		if head[at] == 2 and length == 100 and at + 3 + length <= head.size():
			return head.slice(at + 3, at + 3 + length).get_string_from_ascii().strip_edges()
		at += 3 + length
	return ""


## The same map file under a new name: its own and that of its terrain. Only binary files;
## empty when the beginning is not as expected.
static func renamed(bzn: PackedByteArray, name: String) -> PackedByteArray:
	var own := (name + ".bzn").to_ascii_buffer()
	var terrain := name.to_ascii_buffer()
	var at := bzn.slice(0, HEAD).get_string_from_ascii().find("true\r\n") + 6
	# length of the name, name, sequence count, save type, name of the terrain in 100 bytes
	if at < 6 or own.size() > 255 or terrain.size() > 99 or bzn.decode_u32(at) & 0xFFFFFF != 0x000102 \
			or bzn[at + 4] != 2 or bzn.decode_u16(at + 5) != bzn[at + 3]:
		return PackedByteArray()
	var rest := at + 7 + bzn[at + 3]
	if bzn[rest] != 4 or bzn[rest + 7] != 4 or bzn[rest + 14] != 2 or bzn.decode_u16(rest + 15) != 100:
		return PackedByteArray()
	var out := bzn.slice(0, at + 3)
	out.append(own.size())
	out.append_array(PackedByteArray([2, own.size(), 0]))
	out.append_array(own)
	out.append_array(bzn.slice(rest, rest + 17))
	terrain.resize(100)
	out.append_array(terrain)
	out.append_array(bzn.slice(rest + 117))
	return out


## Member name -> folder of the terrain's files with these extensions; empty when there is none.
static func members(map_path: String, terrain: String, extensions: Array) -> Dictionary:
	var result := {}
	if terrain.is_empty() or terrain.get_file() != terrain or ":" in terrain:
		return result
	var beside := map_path.get_base_dir()
	var folder := beside
	if not _has(beside, terrain):
		var key := map_path.to_lower() + "|" + terrain.to_lower()
		if not _found.has(key) or not _has(_found[key], terrain):
			_found[key] = _nearest(beside, terrain.to_lower() + ".trn")
		folder = _found[key]
	if folder.is_empty():
		return result
	for name in DirAccess.get_files_at(folder):
		if name.get_basename().nocasecmp_to(terrain) == 0 and name.get_extension().to_lower() in extensions:
			result[name] = folder
	return result


static func _has(folder: String, terrain: String) -> bool:
	return not folder.is_empty() and FileAccess.file_exists(folder.path_join(terrain + ".trn"))


## The folder with this file that shares the longest way with the map, first in the
## mod of the map, then in the game.
static func _nearest(beside: String, file: String) -> String:
	for root in [_root_of(beside), _game_near(beside), game_folder]:
		if String(root).is_empty():
			continue
		var best := ""
		var shared := -1
		for folder: String in _folders_in(root).get(file, []):
			var same := _shared(folder.to_lower(), beside.to_lower())
			if same > shared:
				best = folder
				shared = same
		if not best.is_empty():
			return best
	return ""


static func _shared(a: String, b: String) -> int:
	var x := a.split("/")
	var y := b.split("/")
	var count := 0
	while count < mini(x.size(), y.size()) and x[count] == y[count]:
		count += 1
	return count


## The mod or the part of the game in which a folder lies.
static func _root_of(folder: String) -> String:
	var at := folder.simplify_path()
	while at.get_base_dir() != at and not at.get_base_dir().is_empty():
		if at.get_base_dir().get_file().to_lower() in ["624970", "bz2r"]:
			return at
		at = at.get_base_dir()
	return folder.simplify_path().get_base_dir()


static func _game_near(folder: String) -> String:
	var at := folder.to_lower().find("/steamapps/")
	var game := folder.left(at) + "/steamapps/common/BZ2R/bz2r_res" if at >= 0 else ""
	return game if DirAccess.dir_exists_absolute(game) else ""


static func _folders_in(root: String) -> Dictionary:
	if _index.has(root):
		return _index[root]
	var known := root.get_base_dir().get_file().to_lower() in ["624970", "bz2r"]
	var limit := MAX_FOLDERS if known else MAX_FOLDERS_ELSEWHERE
	var result := {}
	var open: Array[String] = [root]
	var at := 0
	while at < open.size():
		var folder := open[at]
		at += 1
		for name in DirAccess.get_files_at(folder):
			if name.get_extension().to_lower() == "trn":
				if not result.has(name.to_lower()):
					result[name.to_lower()] = []
				result[name.to_lower()].append(folder)
		if open.size() < limit:
			for name in DirAccess.get_directories_at(folder):
				open.append(folder.path_join(name))
	_index[root] = result
	return result
