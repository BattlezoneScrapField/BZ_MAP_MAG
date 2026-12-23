extends SceneTree
## Maps as text, older terrains and water, and terrains in another folder. Everything here
## is made by the test, so it needs no files of the game.
##
##   godot --headless --path app --script res://tests/old_formats.gd

const Layouts := preload("res://formats/bzn_layouts.gd")
const BznText := preload("res://formats/bzn_text.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const Terrain := preload("res://formats/terrain_v5.gd")
const Water := preload("res://formats/water_v5.gd")
const Package := preload("res://formats/map_package.gd")
const TerrainFolders := preload("res://formats/terrain_folders.gd")
const ExternalChange := preload("res://core/external_change.gd")
const MshModel := preload("res://formats/msh_model.gd")
const MshFixture := preload("res://tests/msh_fixture.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	_versions()
	_text_values()
	_terrain_4()
	_terrain_3()
	_water_2()
	_mission_name_keeps_areas()
	_folders()
	_models()
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _versions() -> void:
	for version in [1180, 1186, 1192]:
		check(Layouts.playtest_route(version, "text") == "native", "2.0.185 reads version %d itself" % version)
	for version in [1193, 1196, 1197, 1203]:
		check(Layouts.playtest_route(version, "binary") == "convert", "version %d goes through the converter" % version)
	for version in [1100, 1179, 1204]:
		check(Layouts.playtest_route(version, "binary") == "refuse", "version %d is refused" % version)
		check(Layouts.recognize(_header(version, true))["profile"] == "", "version %d is not opened" % version)
	check(Layouts.recognize(_header(1196, true))["profile"] == "binary-1196", "a binary map is told by its header")
	check(Layouts.recognize(_header(1185, false))["profile"] == "text-1185", "a text map is told by its header")
	check(Layouts.has_capability("text-1185", Layouts.EDIT_OBJECT_COUNT) and Layouts.profile("text-1500").is_empty(),
		"every known version can be edited, no other one")


func _header(version: int, binary: bool) -> PackedByteArray:
	return ("version [1] =\r\n%d\r\nsaveType [1] =\r\n0\r\nbinarySave [1] =\r\n%s\r\n" % [version, "true" if binary else "false"]).to_ascii_buffer()


## The same values as text and as binary records.
func _text_values() -> void:
	var text := _header(1183, false)
	text.append_array("\r\n".join([
		"msn_filename = map.bzn", "seq_count [1] =", "7", "saveType [1] =", "0", "g_TerrainName = land",
		"size [1] =", "1", "[GameObject]", "objClass = tank", "seqno [1] =", "80001f", "isUser [1] =", "true",
		"illumination [1] =", "1.5", "independence [1] =", "h", ""]).to_ascii_buffer())
	var got := BznText.binary(text)
	check(not BznText.is_text(got), "the text is turned into binary: " + BznText.last_error)
	var want := _header(1183, true)
	for record: Array in [[2, [7]], [2, "map.bzn".to_ascii_buffer()], [4, [7, 0, 0, 0]], [4, [0, 0, 0, 0]]]:
		want.append_array(_record(record[0], record[1]))
	var land := "land".to_ascii_buffer()
	land.resize(100)
	for record: Array in [[2, land], [4, [1, 0, 0, 0]], [2, [4]], [2, "tank".to_ascii_buffer()], [4, [31, 0, 128, 0]], [1, [1]],
			[5, [0, 0, 192, 63]], [2, [104]]]:
		want.append_array(_record(record[0], record[1]))
	check(got == want, "every value has its kind, size and place (%d of %d bytes)" % [got.size(), want.size()])
	check(TerrainFolders.name_in(text) == "land" and TerrainFolders.name_in(got) == "land", "the terrain is named in both forms")
	var newer := text.duplicate()
	newer[text.get_string_from_ascii().find("1183") + 3] = "7".unicode_at(0)
	check(BznText.binary(newer) == newer and BznText.last_error.contains("Line"), "a letter instead of a number is refused in newer maps")
	check(BznText.binary(want) == want, "a binary map stays as it is")


static func _record(kind: int, payload: Variant) -> PackedByteArray:
	var bytes := PackedByteArray(payload)
	var out := PackedByteArray([kind, bytes.size() & 255, bytes.size() >> 8])
	out.append_array(bytes)
	return out


func _terrain_4() -> void:
	var old := _terrain_header(4, -8, 8)
	var block := PackedByteArray()
	block.resize(2820)
	for i in 256:
		block.encode_float(i * 4, i)
		block[1024 + i * 3] = 10
		block[1024 + i * 3 + 1] = 20
		block[1024 + i * 3 + 2] = 30
		block[1792 + i] = i
	block.encode_u16(2816, 0x4321)
	block.encode_u16(2818, 15)
	old.append_array(block)
	var terrain := Terrain.new()
	check(terrain.decode(old), "a terrain of version 4 opens: " + terrain.error)
	check(terrain.dimensions == Vector2i(16, 16) and terrain.heights[17] == 17.0 and terrain.max_height == 255.0, "its heights are the same")
	check(terrain.source_material_value(Terrain.Layer.COLOR, 200) == 0x0a141e and terrain.source_material_value(2, 200) == 200
		and terrain.source_material_value(3, 200) == 0, "its colour and coverages are the same")
	check(terrain.tile_word(0) == 0x4321 and terrain.drawn_word(0) == 15, "its textures are the same")
	check(terrain.original.decode_u32(4) == 5 and terrain.original.size() < old.size(), "it is kept as version 5, packed")
	check(not terrain.decode(old.slice(0, -1)) and not Terrain.new().decode(_terrain_header(2, -8, 8)), "a damaged one and version 2 are refused")


## Four blocks; the height of a point is its column plus ten times its row.
func _terrain_3() -> void:
	var old := _terrain_header(3, -4, 4)
	for block_z in 2:
		for block_x in 2:
			var block := PackedByteArray()
			block.resize(164)
			for z in 4:
				for x in 4:
					var point := z * 4 + x
					block.encode_s16(point * 2, (block_x * 4 + x) * 10 + (block_z * 4 + z) * 100)
					block[48 + point * 3] = (block_x * 4 + x) * 20
					block[96 + point] = 255 if block_x == 0 else 0
			block.encode_u16(160, 0x1120)
			old.append_array(block)
	var terrain := Terrain.new()
	check(terrain.decode(old, 0.1), "a terrain of version 3 opens: " + terrain.error)
	check(terrain.dimensions == Vector2i(32, 32) and terrain.origin == Vector2i(-16, -16), "its size is counted in fours")
	check(is_equal_approx(terrain.heights[4 * 32 + 8], 12.0), "a point keeps its height")
	check(is_equal_approx(terrain.heights[6 * 32 + 9], 17.25), "between the points the heights go in straight lines")
	check(is_equal_approx(terrain.heights[16 * 32 + 15], 43.75), "over the edge of a block, too")
	check(is_equal_approx(terrain.heights[31 * 32 + 31], 77.0), "beyond the last point its height goes on")
	check(terrain.source_material_value(Terrain.Layer.COLOR, 2) == 10 << 16, "colours are mixed in the same way")
	check(terrain.source_material_value(2, 14) == 128 and terrain.source_material_value(2, 20) == 0, "coverages as well")
	check(terrain.tile_word(3) == 0x1120, "the textures of a block are the same")


static func _terrain_header(version: int, from: int, to: int) -> PackedByteArray:
	var out := "TERR".to_ascii_buffer()
	out.resize(16)
	out.encode_u32(4, version)
	for at in [8, 10]:
		out.encode_s16(at, from)
		out.encode_s16(at + 4, to)
	return out


func _water_2() -> void:
	var old := _terrain_header(2, -4, 4)
	old[0] = "W".unicode_at(0)
	old[1] = "A".unicode_at(0)
	old[2] = "T".unicode_at(0)
	old.resize(16 + 15 * 92)
	old.encode_float(16, 12.5)
	old.encode_u32(16 + 88, 0x757f0604)
	old.append_array(PackedByteArray([1, 0, 0, 1]))
	var terrain := Terrain.new()
	terrain.decode(Terrain.create_flat(Vector2i(-16, -16), Vector2i(32, 32), 1.0, 0))
	var modern := Water.modern(old)
	var water := Water.new()
	check(water.decode(modern, terrain), "water of version 2 opens: " + water.error)
	check(is_equal_approx(water.first_height, 12.5) and water.first_tiles == PackedVector2Array([Vector2(0, 0), Vector2(1, 1)]),
		"its height and its place are the same")
	check(modern.decode_u32(16 + 156) == 0x684 and is_equal_approx(modern.decode_float(16 + 40), 100.0), "it looks as the game shows it")
	check(Water.modern(modern) == modern, "newer water stays as it is")


## The name of the mission stands before the areas; a new one must leave them.
func _mission_name_keeps_areas() -> void:
	var zeros := PackedByteArray()
	zeros.resize(640)
	var source := _record(0, zeros)
	source.append_array(_record(2, [5]))
	source.append_array(_record(2, "a.dll".to_ascii_buffer()))
	var rest := _record(4, [1, 0, 0, 0])
	for record: Array in [[8, [1, 0, 0, 0]], [4, [2, 0, 0, 0]], [1, [1]], [1, [0]], [4, [0, 0, 0, 0]], [4, [0, 0, 0, 0]], [4, [0, 0, 0, 0]]]:
		rest.append_array(_record(record[0], record[1]))
	source.append_array(rest)
	var changed := BznObjects.patch_mission_dll(source, 0, source.size(), "longer.dll")
	check(changed.slice(-rest.size()) == rest and changed.size() == source.size() + 5, "a new mission name leaves the areas of the map")


## A map whose terrain lies in the folder of another map of the same mod.
func _folders() -> void:
	var root := OS.get_cache_dir().path_join("bzmag-old-formats-%d/624970/1" % OS.get_process_id())
	var solo := root.path_join("Missions/Instant/Solo")
	var shared := root.path_join("Missions/Multiplayer/Land")
	for folder in [solo, shared, root.path_join("Elsewhere/Deep/Land")]:
		DirAccess.make_dir_recursive_absolute(folder)
	_write(solo.path_join("solo.bzn"), _smallest_map("Land"))
	for folder in [shared, root.path_join("Elsewhere/Deep/Land")]:
		_write(folder.path_join("land.trn"), "[Size]\nMetersPerGrid=8.0\nHeightGranularity=0.1\n".to_ascii_buffer())
		_write(folder.path_join("land.ter"), Terrain.create_flat(Vector2i(-16, -16), Vector2i(32, 32), 5.0, 0))
	var package := Package.new()
	check(package.open(solo.path_join("solo.bzn")), "a map without .inf opens with a terrain from another folder: " + package.error)
	check(package.member_path("land.ter") == shared.path_join("land.ter"), "it takes the terrain that lies nearest (%s)" % package.member_path("land.ter"))
	check(package.files.size() == 3 and package.terrain_name == "land.ter" and package.check_sources(), "the terrain belongs to the map")
	check(package.paths.size() == 1 and package.objects.is_empty() and package.mission_dll == "a.dll", "its mission is read")
	var watch := ExternalChange.new()
	watch.watch(solo, package.files, package.source_path)
	check(watch.verify_now()["unresolved"].is_empty(), "nothing has changed yet")
	_write(shared.path_join("land.ter"), Terrain.create_flat(Vector2i(-16, -16), Vector2i(32, 32), 6.0, 0))
	check(Array(watch.verify_now()["unresolved_modified"]) == ["land.ter"], "a change of the terrain in its own folder is seen")
	_write(solo.path_join("solo.bzn"), _smallest_map("Nowhere"))
	check(not Package.new().open(solo.path_join("solo.bzn")), "a terrain that is nowhere is refused")
	OS.move_to_trash(root.get_base_dir().get_base_dir())


static func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


## No objects and one path without a name.
static func _smallest_map(terrain: String) -> PackedByteArray:
	var out := ("version [1] =\n1192\nsaveType [1] =\n0\nbinarySave [1] =\ntrue\n").to_ascii_buffer()
	var name := terrain.to_ascii_buffer()
	name.resize(100)
	var none := PackedByteArray([0, 0, 0, 0])
	var one := PackedByteArray([1, 0, 0, 0])
	var zeros := PackedByteArray()
	zeros.resize(5824)
	for record: Array in [[2, [8]], [2, "solo.bzn".to_ascii_buffer()], [4, none], [4, none], [2, name], [4, none],
			[0, zeros.slice(0, 640)], [2, [5]], [2, "a.dll".to_ascii_buffer()], [4, none], [4, one],
			[2, [6]], [2, "AiPath".to_ascii_buffer()], [8, one], [4, none], [4, one], [10, zeros.slice(0, 8)], [0, none],
			[1, [0]], [4, none], [4, none], [4, none], [0, zeros], [0, zeros.slice(0, 2176)]]:
		out.append_array(_record(record[0], record[1]))
	return out


func _models() -> void:
	var surfaces := MshModel.read(MshFixture.triangle("skin.dds"))
	check(surfaces.size() == 1 and surfaces[0]["texture"] == "skin.dds" and surfaces[0]["vertices"].size() == 3, "a model of the game is read")
	check(MshModel.read(MshFixture.triangle("skin.dds", MshModel.HIDDEN)).is_empty(), "what the game hides is not shown")


func check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: " + description)
	else:
		failures += 1
		printerr("FAIL: " + description)
