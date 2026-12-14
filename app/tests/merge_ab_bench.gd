extends SceneTree
## NS19 Wave C3 (F84-06): controlled A/B bench for compose_visual copy-on-write.
##
## The NS18 T-259 run lived only in V:/_TEMP_ (gone now), proved parity by
## a heights sum, and measured on a 27-56% loaded host. This harness is
## committed and self-contained:
##   - plan built synthetically in memory (no fixture files, no preview());
##   - decision mixes: local-only, external-only, mixed, sparse, dense;
##   - parity by FULL canonical digests of every result lane (heights bits,
##     colours, tiles, weights, objects) -- never a heights sum;
##   - alias-mutation regression: mutating a composed result must not
##     corrupt the plan, and a second compose with opposite decisions must
##     not observe the first call's writes (the CoW aliasing hazard);
##   - alternating reps per mix with per-rep host-load sampling read by the
##     PowerShell driver (tools/Test-MergeAB.ps1) around each rep print.
## Variant selection: --variant=a|b swaps the composed-lane copy strategy
## by deep-copying the plan lanes before compose (pre-CoW semantics:
## every call starts from independent arrays). Both variants must produce
## byte-identical lane digests for every mix; timing is reported, never
## asserted (host variance is the driver's problem to bound, not ours).

const SemanticMerge := preload("res://core/semantic_merge.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(600.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _hash_bytes(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode()


func _lane_digest(result: Dictionary) -> String:
	var parts: Array[String] = []
	var heights: PackedFloat32Array = result.get("heights", PackedFloat32Array())
	var hbytes := heights.to_byte_array()
	parts.append("heights:%d:%s" % [heights.size(), _hash_bytes(hbytes)])
	var colours: PackedInt32Array = result.get("colors", PackedInt32Array())
	parts.append("colors:%d:%s" % [colours.size(), _hash_bytes(colours.to_byte_array())])
	var tiles: Array = result.get("tiles", [])
	var tbytes := PackedByteArray()
	for t in tiles:
		var v := int(t)
		tbytes.append(v & 0xff)
		tbytes.append((v >> 8) & 0xff)
		tbytes.append((v >> 16) & 0xff)
		tbytes.append((v >> 24) & 0xff)
	parts.append("tiles:%d:%s" % [tiles.size(), _hash_bytes(tbytes)])
	var weights: Array = result.get("weights", [])
	var wctx := HashingContext.new()
	wctx.start(HashingContext.HASH_SHA256)
	for lane in weights:
		var lb: PackedByteArray = lane
		wctx.update(lb)
	parts.append("weights:%d:%s" % [weights.size(), wctx.finish().hex_encode()])
	var objects: Dictionary = result.get("objects", {})
	var okeys := objects.keys()
	okeys.sort()
	var oparts: Array[String] = []
	for k in okeys:
		var tr: Transform3D = objects[k]
		oparts.append("%d:%s:%s" % [int(k), str(tr.origin), str(tr.basis)])
	parts.append("objects:%d:%s" % [objects.size(), _hash_bytes(",".join(oparts).to_utf8_buffer())])
	return "|".join(parts)


func _make_plan(width: int, height_count: int, conflict_stride: int) -> Dictionary:
	var n := width * height_count
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214
	var merged := PackedFloat32Array()
	merged.resize(n)
	var external_heights := PackedFloat32Array()
	external_heights.resize(n)
	var merged_colors := PackedInt32Array()
	merged_colors.resize(n)
	var external_colors := PackedInt32Array()
	external_colors.resize(n)
	for i in n:
		var base := float((i * 37) % 997) * 0.137
		merged[i] = base
		external_heights[i] = base + 3.25
		merged_colors[i] = 0x4080c0
		external_colors[i] = 0x90d0a0
	var tile_merged: Array = []
	var tile_external: Array = []
	for b in maxi(1, n / 256):
		tile_merged.append(0x1234)
		tile_external.append(0x1274)
	var plan := {
		"ok": true,
		"merged": merged,
		"externalHeights": external_heights,
		"mergedColors": merged_colors,
		"externalColors": external_colors,
		"tileMerged": tile_merged,
		"tileExternal": tile_external,
		"weightMerged": [],
		"weightExternal": [],
		"objectMerged": {},
		"objectExternal": {},
		"conflicts": [],
		"colourConflicts": [],
		"tileConflicts": [],
		"weightConflicts": [],
		"objectConflicts": [],
	}
	var weights_merged: Array = []
	var weights_external: Array = []
	for lane in 4:
		var lb := PackedByteArray()
		lb.resize(n)
		var eb := PackedByteArray()
		eb.resize(n)
		for i in n:
			lb[i] = (i * 11 + lane) % 251
			eb[i] = (i * 13 + lane) % 251
		weights_merged.append(lb)
		weights_external.append(eb)
	plan["weightMerged"] = weights_merged
	plan["weightExternal"] = weights_external
	var conflicts: Array = []
	var colour_conflicts: Array = []
	var tile_conflicts: Array = []
	var weight_conflicts: Array = []
	var i := 0
	while i < n:
		conflicts.append(i)
		if i % 3 == 0:
			colour_conflicts.append(i)
		if i % 256 == 0:
			for lane in 2:
				tile_conflicts.append("t%d:%d" % [lane, i / 256])
		if i % 5 == 0:
			weight_conflicts.append("w1:%d" % i)
		i += conflict_stride
	plan["conflicts"] = conflicts
	plan["colourConflicts"] = colour_conflicts
	plan["tileConflicts"] = tile_conflicts
	plan["weightConflicts"] = weight_conflicts
	var objects: Dictionary = {}
	var obj_external: Dictionary = {}
	var obj_conflicts: Array = []
	for pid in range(1, 65):
		var tr := Transform3D(Basis.IDENTITY, Vector3(float(pid), 1.0, 2.0))
		objects[pid] = tr
		obj_external[pid] = Transform3D(Basis.IDENTITY, Vector3(float(pid) + 10.0, 3.0, 4.0))
		if pid % 4 == 0:
			obj_conflicts.append("o%d:position" % pid)
	plan["objectMerged"] = objects
	plan["objectExternal"] = obj_external
	plan["objectConflicts"] = obj_conflicts
	return plan


func _decisions(plan: Dictionary, mix: String) -> Dictionary:
	var decisions := {}
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 777
	match mix:
		"local":
			for k in plan["conflicts"]:
				decisions[int(k)] = "local"
			for k in plan["colourConflicts"]:
				decisions["c:%d" % int(k)] = "local"
			for k in plan["tileConflicts"]:
				decisions[String(k)] = "local"
			for k in plan["weightConflicts"]:
				decisions[String(k)] = "local"
			for k in plan["objectConflicts"]:
				decisions[String(k)] = "local"
		"external":
			for k in plan["conflicts"]:
				decisions[int(k)] = "external"
			for k in plan["colourConflicts"]:
				decisions["c:%d" % int(k)] = "external"
			for k in plan["tileConflicts"]:
				decisions[String(k)] = "external"
			for k in plan["weightConflicts"]:
				decisions[String(k)] = "external"
			for k in plan["objectConflicts"]:
				decisions[String(k)] = "external"
		_:
			for k in plan["conflicts"]:
				decisions[int(k)] = "external" if rnd.randi() % 2 == 0 else "local"
			for k in plan["colourConflicts"]:
				decisions["c:%d" % int(k)] = "external" if rnd.randi() % 2 == 0 else "local"
			for k in plan["tileConflicts"]:
				decisions[String(k)] = "external" if rnd.randi() % 2 == 0 else "local"
			for k in plan["weightConflicts"]:
				decisions[String(k)] = "external" if rnd.randi() % 2 == 0 else "local"
			for k in plan["objectConflicts"]:
				decisions[String(k)] = "external" if rnd.randi() % 2 == 0 else "local"
	return decisions


func _variant_plan(plan: Dictionary, variant: String) -> Dictionary:
	if variant != "a":
		return plan
	# Pre-CoW semantics: independent deep copies of every lane per call.
	var copy := plan.duplicate(true)
	return copy


func _compose(plan: Dictionary, decisions: Dictionary, variant: String) -> Dictionary:
	return SemanticMerge.compose_visual(_variant_plan(plan, variant), decisions)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var variant := "b"
	var reps := 3
	var dims := Vector2i(256, 256)
	for a in args:
		var text := String(a)
		if text.begins_with("--variant="):
			variant = text.substr("--variant=".length())
		elif text.begins_with("--reps="):
			reps = maxi(1, int(text.substr("--reps=".length())))
		elif text.begins_with("--dims="):
			var parts := text.substr("--dims=".length()).split("x")
			if parts.size() == 2:
				dims = Vector2i(int(parts[0]), int(parts[1]))
	print("AB_VARIANT %s dims=%dx%d reps=%d" % [variant, dims.x, dims.y, reps])
	if variant != "a" and variant != "b":
		printerr("FAIL unknown variant %s" % variant)
		quit(2)
		return

	# Plan mixes: sparse = stride 257 (few conflicts), dense = stride 16.
	var plan_sparse := _make_plan(dims.x, dims.y, 257)
	var plan_dense := _make_plan(dims.x, dims.y, 16)
	var mixes := [
		["sparse-local", plan_sparse, "local"],
		["sparse-external", plan_sparse, "external"],
		["sparse-mixed", plan_sparse, "mixed"],
		["dense-local", plan_dense, "local"],
		["dense-external", plan_dense, "external"],
		["dense-mixed", plan_dense, "mixed"],
	]
	for entry in mixes:
		var label := String(entry[0])
		var plan: Dictionary = entry[1]
		var decisions := _decisions(plan, String(entry[2]))
		# Warm-up (import-cache/JIT effects excluded from timed reps).
		_compose(plan, decisions, variant)
		for rep in reps:
			var started := Time.get_ticks_usec()
			var result := _compose(plan, decisions, variant)
			var elapsed_ms := float(Time.get_ticks_usec() - started) / 1000.0
			print("AB_REP mix=%s rep=%d ms=%.3f digest=%s" % [label, rep, elapsed_ms, _lane_digest(result)])
		# Alias-mutation regression: corrupt the returned lanes; a fresh
		# compose of the same plan+decisions must reproduce the digest,
		# and the plan's own merged lane must be untouched.
		var first := _compose(plan, decisions, variant)
		var first_digest := _lane_digest(first)
		var first_index := -1
		for k in plan["conflicts"]:
			var idx := int(k)
			if String(decisions.get(idx, "")) == "external":
				first_index = idx
				break
		if first_index >= 0:
			var mutated_heights: PackedFloat32Array = first.get("heights", PackedFloat32Array())
			if first_index < mutated_heights.size():
				mutated_heights[first_index] = -99999.0
			var second := _compose(plan, decisions, variant)
			check(_lane_digest(second) == first_digest, "%s: plan unaffected by composed-result mutation" % label)
			var plan_merged: PackedFloat32Array = plan["merged"]
			check(plan_merged[first_index] != -99999.0, "%s: plan lane not aliased by result mutation" % label)
			# Opposite decisions after external writes must not observe them.
			var flipped := decisions.duplicate()
			for k in plan["conflicts"]:
				var idx2 := int(k)
				flipped[idx2] = "local" if String(decisions.get(idx2, "")) == "external" else "external"
			var third := _compose(plan, flipped, variant)
			var third_digest := _lane_digest(third)
			var fourth := _compose(plan, decisions, variant)
			check(_lane_digest(fourth) == first_digest and third_digest != first_digest, "%s: no cross-call write leakage" % label)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
