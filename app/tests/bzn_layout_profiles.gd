extends SceneTree

const Layouts := preload("res://formats/bzn_layouts.gd")
const Codec := preload("res://formats/bzn_paths.gd")
const Objects := preload("res://formats/bzn_objects.gd")
const Package := preload("res://formats/map_package.gd")
const HEADER_DIGITS_AT := 15
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 6:
		printerr("Pass Brave, blank, Terrace 2, Volcano and text Bolt BZNs plus a scratch directory.")
		quit(2)
		return
	var brave := FileAccess.get_file_as_bytes(args[0])
	var blank := FileAccess.get_file_as_bytes(args[1])
	var terrace := FileAccess.get_file_as_bytes(args[2])
	var volcano := FileAccess.get_file_as_bytes(args[3])
	var bolt := FileAccess.get_file_as_bytes(args[4])
	if brave.is_empty() or blank.is_empty() or terrace.is_empty() or volcano.is_empty() or bolt.is_empty():
		printerr("Could not read the supplied BZN fixtures.")
		quit(2)
		return
	var sources: Array[String] = [args[0], args[1], args[2], args[3], args[4]]
	var originals: Array[PackedByteArray] = [brave, blank, terrace, volcano, bolt]

	# --- What a file is, by its header ---
	check_recognized(brave, "binary-1196", 1196, "binary", "Brave Lil Toaster")
	check_recognized(blank, "binary-1192", 1192, "binary", "blank map")
	check_recognized(terrace, "binary-1197", 1197, "binary", "VSR Terrace 2")
	check_recognized(volcano, "binary-1197", 1197, "binary", "AdMemorium Volcano")
	check_recognized(bolt, "text-1200", 1200, "text", "Bolt")
	var rejected: Array[PackedByteArray] = [
		PackedByteArray(),
		brave.slice(0, 4),
		brave.slice(0, 30),
		"garbage bytes with no header at all".to_ascii_buffer(),
		"version [1] =\n1196\n".to_ascii_buffer(),
		"version [1] =\n1196\nsaveType [1] =\n0\nbinarySave [1] =\nmaybe\n".to_ascii_buffer(),
		renumber(brave, "1300"),
	]
	for index in rejected.size():
		var result: Dictionary = Layouts.recognize(rejected[index])
		check(result["profile"].is_empty() and not String(result["reason"]).is_empty(),
			"refuse sample %d and say why (%s)" % [index, result["reason"]])

	# --- What is in it, by its build ---
	check_contents(brave, 1196, 23, 76, "Brave (independent BZNTools count)")
	check_contents(bolt, 1200, -1, 56, "the text map Bolt")
	check_contents(terrace, 1197, -1, -1, "Terrace 2")
	check_contents(volcano, 1197, -1, -1, "Volcano")
	var codec := Codec.new()
	check(not codec.read(brave, 1300), "an unknown version is refused")
	check(not codec.read(brave.slice(0, 200), 1196), "the path codec refuses a truncated Brave")
	var objects := Objects.new()
	check(not objects.read(brave, 1196, brave.size()), "the object codec refuses an invalid record boundary")

	# --- Whole packages ---
	for item: Array in [[terrace, "vsrterrace2"], [bolt, "bolt"]]:
		var package := Package.new()
		check(package.open(scratch_package(item[0], sources[0], args[5], item[1])), "%s opens: %s" % [item[1], package.error])
	var unknown := Package.new()
	check(not unknown.open(scratch_package(renumber(brave, "1300"), sources[0], args[5], "unknown"))
		and unknown.error.contains("1300"), "a map of an unknown version is refused by its number: " + unknown.error)

	# --- Source preservation: reads never mutate the fixtures ---
	for index in sources.size():
		var current := FileAccess.get_file_as_bytes(sources[index])
		check(current == originals[index], "fixture %s remains byte-identical after all checks" % sources[index].get_file())
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func renumber(data: PackedByteArray, version: String) -> PackedByteArray:
	var result := data.duplicate()
	var ascii: PackedByteArray = version.to_ascii_buffer()
	for i in ascii.size():
		result[HEADER_DIGITS_AT + i] = ascii[i]
	return result


func check_recognized(data: PackedByteArray, id: String, version: int, encoding: String, name: String) -> void:
	var result: Dictionary = Layouts.recognize(data)
	if not check(result["profile"] == id, "%s recognizes as %s (reason: %s)" % [name, id, result["reason"]]):
		return
	check(int(result["version"]) == version and String(result["encoding"]) == encoding,
		"%s reports version %d and %s encoding" % [name, version, encoding])


func scratch_package(bzn: PackedByteArray, brave: String, scratch: String, stem: String) -> String:
	var folder := scratch.path_join("pkg-" + stem.to_lower())
	DirAccess.make_dir_recursive_absolute(folder)
	var handle := FileAccess.open(folder.path_join(stem + ".bzn"), FileAccess.WRITE)
	handle.store_buffer(bzn)
	handle.close()
	for purpose in ["trn", "inf", "ter"]:
		var source := brave.get_base_dir().path_join("braveliltoaster." + purpose)
		var companion := FileAccess.open(folder.path_join("%s.%s" % [stem.to_lower(), purpose]), FileAccess.WRITE)
		companion.store_buffer(FileAccess.get_file_as_bytes(source))
		companion.close()
	return folder.path_join(stem + ".bzn")


func check_contents(data: PackedByteArray, version: int, paths: int, count: int, name: String) -> void:
	var codec := Codec.new()
	var objects := Objects.new()
	check(codec.read(data, version) and codec.can_resize, "the paths of %s are read" % name)
	check(objects.read(data, version, codec.table_start), "the objects of %s are read" % name)
	check(paths < 0 or codec.paths.size() == paths, "%s has %d paths" % [name, paths])
	check(objects.objects.size() == objects.object_count and (count < 0 or objects.object_count == count),
		"%s has all of its objects (%d)" % [name, objects.object_count])


func check(condition: bool, description: String) -> bool:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
	return condition
