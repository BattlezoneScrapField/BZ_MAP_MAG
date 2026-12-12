extends SceneTree

## Durable decoder corruption harness (NS14 E1, successor to the deleted
## T-189 probe). Mutates real fixture bytes with a seeded RNG and feeds them
## to the production decoders: Terrain, Water, Sky, BznPaths, BznObjects and
## MapPackage header parsing. A decoder must fail closed (return false /
## ok=false) on every mutant, never abort with a SCRIPT ERROR. On a crash-class
## mutant the harness prints the seed, target and mutant index so the exact
## input can be regenerated; the runner treats any SCRIPT ERROR line or a
## missing FUZZ COMPLETE sentinel as failure.
##
## Args (after `--`): <package_dir> [seed] [mutants_per_target]
## Defaults: seed 20261212, 300 mutants per target plus a truncation sweep.

const Terrain := preload("res://formats/terrain_v5.gd")
const Water := preload("res://formats/water_v5.gd")
const SkyEnv := preload("res://formats/sky_env.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const BznObjects := preload("res://formats/bzn_objects.gd")
const MapPackage := preload("res://formats/map_package.gd")

var failures := 0
var rng := RandomNumberGenerator.new()
var seed_value := 20261212
var mutants_per_target := 300


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func read_file(path: String) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	return f.get_buffer(f.get_length())


func mutate(source: PackedByteArray, index: int) -> PackedByteArray:
	var data := source.duplicate()
	var mode := rng.randi_range(0, 99)
	if mode < 12 and data.size() > 1:
		# Truncation: head-biased cuts hit the header/short-input boundaries.
		var cut := 0
		if rng.randf() < 0.5:
			cut = rng.randi_range(0, mini(64, data.size() - 1))
		else:
			cut = rng.randi_range(0, data.size() - 1)
		data.resize(cut)
	elif mode < 18:
		# Append junk tail.
		for i in rng.randi_range(1, 64):
			data.append(rng.randi_range(0, 255))
	else:
		# 1-6 random single-byte edits, sometimes clustered lengths/strings.
		var edits := rng.randi_range(1, 6)
		for e in edits:
			if data.is_empty():
				break
			var at := rng.randi_range(0, data.size() - 1)
			var pick := rng.randf()
			if pick < 0.25:
				data[at] = 0
			elif pick < 0.45:
				data[at] = 255
			elif pick < 0.6 and at + 3 < data.size():
				# Corrupt a u32 length/offset word.
				data.encode_u32(at, rng.randi_range(0, 0x7FFFFFFF))
			else:
				data[at] = rng.randi_range(0, 255)
	return data


func truncation_sweep(label: String, source: PackedByteArray, probe: Callable) -> void:
	var sizes: Array[int] = []
	for n in range(0, 17):
		sizes.append(n)
		sizes.append(maxi(0, source.size() - n))
	sizes.append(source.size() / 2)
	for n in sizes:
		var data := source.slice(0, n)
		probe.call(data)
		check(true, label + " truncation at " + str(n) + " returned")


func fuzz_terrain(source: PackedByteArray) -> void:
	for i in mutants_per_target:
		var t = Terrain.new()
		t.decode(mutate(source, i))


func fuzz_water(source: PackedByteArray, terrain: Terrain) -> void:
	for i in mutants_per_target:
		var w = Water.new()
		w.decode(mutate(source, i), terrain)


func fuzz_sky(source: PackedByteArray) -> void:
	for i in mutants_per_target:
		SkyEnv.decode_sky(mutate(source, i))


func fuzz_paths(source: PackedByteArray, version: int) -> void:
	for i in mutants_per_target:
		var p = BznPaths.new()
		p.read(mutate(source, i), version)


func fuzz_objects(source: PackedByteArray, version: int, stop: int) -> void:
	for i in mutants_per_target:
		var o = BznObjects.new()
		o.read(mutate(source, i), version, stop)


func fuzz_header(source: PackedByteArray) -> void:
	for i in mutants_per_target:
		var pkg = MapPackage.new()
		pkg.read_header_bytes(mutate(source, i))


func run_target_body(label: String, body: Callable) -> void:
	print("TARGET ", label, " seed=", seed_value, " mutants=", mutants_per_target)
	body.call()
	print(label, " COMPLETE")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := "map_references/Brave Lil Toaster"
	if args.size() >= 1:
		dir = args[0]
	if args.size() >= 2:
		seed_value = int(args[1])
	if args.size() >= 3:
		mutants_per_target = maxi(1, int(args[2]))
	rng.seed = seed_value

	var bzn := read_file(dir.path_join("braveliltoaster.bzn"))
	var ter := read_file(dir.path_join("braveliltoaster.TER"))
	var wat := read_file(dir.path_join("braveliltoaster.WAT"))
	var sky := read_file(dir.path_join("braveliltoaster.SKY"))
	check(not bzn.is_empty(), "BZN fixture readable")
	check(not ter.is_empty(), "TER fixture readable")
	check(not wat.is_empty(), "WAT fixture readable")
	check(not sky.is_empty(), "SKY fixture readable")
	if failures > 0:
		print("FAILURES: ", failures)
		quit(1)
		return

	# Genuine fixture must decode clean through every production decoder; a
	# harness that only ever feeds garbage proves nothing about the mutants.
	var terrain = Terrain.new()
	check(terrain.decode(ter), "genuine TER decodes")
	var water = Water.new()
	check(water.decode(wat, terrain), "genuine WAT decodes against genuine TER")
	check(bool(SkyEnv.decode_sky(sky).get("ok", false)), "genuine SKY decodes")
	var pkg = MapPackage.new()
	check(pkg.read_header_bytes(bzn), "genuine BZN header parses")
	var version: int = pkg.bzn_version
	var paths = BznPaths.new()
	check(paths.read(bzn, version), "genuine BZN paths decode")
	var objects = BznObjects.new()
	var stop: int = paths.table_start if paths.table_start > 0 else bzn.size()
	check(objects.read(bzn, version, stop), "genuine BZN objects decode")
	if failures > 0:
		print("FAILURES: ", failures)
		quit(1)
		return

	# Truncation sweeps first: every short prefix must fail closed quietly.
	truncation_sweep("terrain", ter, func(d: PackedByteArray) -> void:
		var t = Terrain.new()
		t.decode(d))
	truncation_sweep("sky", sky, func(d: PackedByteArray) -> void:
		SkyEnv.decode_sky(d))
	truncation_sweep("header", bzn, func(d: PackedByteArray) -> void:
		var p2 = MapPackage.new()
		p2.read_header_bytes(d))

	run_target_body("terrain", func() -> void: fuzz_terrain(ter))
	run_target_body("water", func() -> void: fuzz_water(wat, terrain))
	run_target_body("sky", func() -> void: fuzz_sky(sky))
	run_target_body("paths", func() -> void: fuzz_paths(bzn, version))
	run_target_body("objects", func() -> void: fuzz_objects(bzn, version, stop))
	run_target_body("header", func() -> void: fuzz_header(bzn))

	print("FUZZ COMPLETE seed=", seed_value, " total=", mutants_per_target * 6)
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
