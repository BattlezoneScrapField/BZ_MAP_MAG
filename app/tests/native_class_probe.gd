extends SceneTree
## NS15 Wave C research probe (T-213). Read-only: parses genuine Stock/VRV
## fixtures with the production BznObjects reader and, for every candidate
## engine label, reports genuine native records, their boundaries, the
## tail-record signature after the 64-byte matrix, and byte length. No
## serializer is admitted by this probe; it only establishes whether a
## candidate class has the evidence a future builder would need.
##
## Usage:
##   godot --headless --path app --script res://tests/native_class_probe.gd -- <plgr1192> <brave1196> <out_dir>
##
## Output: <out_dir>/native-class-probe.json + stdout summary, FAILURES: 0|N.

const BznObjects := preload("res://formats/bzn_objects.gd")
const BznPaths := preload("res://formats/bzn_paths.gd")
const AssetIndex := preload("res://core/asset_index.gd")

const CANDIDATES := ["plant", "terrain", "objectspawn", "factory", "turret", "wingman", "wpnpower"]

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(cond: bool, desc: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + desc)


func probe_fixture(path: String, version: int, stem_labels: Dictionary) -> Dictionary:
	var raw := FileAccess.get_file_as_bytes(path)
	var out := {"path": path, "version": version, "records": {}}
	if raw.is_empty():
		out["error"] = "empty or unreadable fixture"
		return out
	var pc := BznPaths.new()
	if not pc.read(raw, version):
		out["error"] = "path table read failed"
		return out
	var oc := BznObjects.new()
	if not oc.read(raw, version, pc.table_start):
		out["error"] = "object table read failed"
		return out
	out["objectCount"] = oc.object_count
	# stem -> engine classLabel, resolved before the run from the indexed
	# ODF pools (loose + DOCP v2 packed) with the production parser.
	var label_of_odf := {}
	for entry: Dictionary in oc.objects:
		var odf := String(entry["odf"]).to_lower()
		if not label_of_odf.has(odf):
			label_of_odf[odf] = String(stem_labels.get(odf, ""))
	for cand in CANDIDATES:
		var rows: Array = []
		for entry: Dictionary in oc.objects:
			var odf := String(entry["odf"]).to_lower()
			var lab := String(label_of_odf.get(odf, ""))
			if lab != cand:
				continue
			var start := int(entry["start"])
			var end := int(entry["end"])
			var tail_at := int(entry["matrix_offset"]) + 64
			var tail_len := end - tail_at
			var sig := []
			var p := tail_at
			var steps := 0
			while p + 3 <= end and steps < 24:
				var tag: int = raw[p]
				var sz: int = raw.decode_u16(p + 1)
				if tag > 14 or p + 3 + sz > end:
					break
				sig.append([tag, sz])
				p = p + 3 + sz
				steps += 1
			rows.append({
				"odf": odf,
				"label": String(entry["label"]),
				"team": int(entry["team"]),
				"sequence": int(entry["sequence"]),
				"recordBytes": end - start,
				"tailBytes": tail_len,
				"tailSignature": sig,
				"tailFullyWalked": p == end,
			})
		out["records"][cand] = rows
	out["labelOfOdf"] = label_of_odf
	return out


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("FAIL: native_class_probe.gd requires <plgr1192> <brave1196> <out_dir>")
		quit(1)
		return
	var plgr := args[0]
	var brave := args[1]
	var out_dir := args[2]
	DirAccess.make_dir_recursive_absolute(out_dir)

	# Optional 4th/5th args: VRV source root, then game dir. Defaults match
	# the canonical runner fixtures so the probe runs standalone too.
	var vrv_root := args[3] if args.size() >= 4 else "V:/___VAC/__K/__CODE/_MISC/_BZDECOMP/vrv"
	var game_dir := args[4] if args.size() >= 5 else "V:/__STORE_V/_SOFT/Steam/steamapps/common/BZ2R"
	# Resolve stem -> classLabel from the real asset pools with the
	# production index + ODF parser (loose files first, DOCP v2 packed
	# entries after, exactly like build_root_index precedence).
	var stem_labels := {}
	var pool_roots := []
	if DirAccess.dir_exists_absolute(vrv_root):
		pool_roots.append(vrv_root.path_join("BATTLEZONE"))
	if DirAccess.dir_exists_absolute(game_dir):
		pool_roots.append(game_dir)
	for root in pool_roots:
		var idx := AssetIndex.get_root_index(root, true, true)
		var odfs: Dictionary = idx.get("odfs", {})
		for leaf_v in odfs.keys():
			var leaf := String(leaf_v).to_lower()
			var stem := leaf.get_basename()
			if stem_labels.has(stem):
				continue
			var paths: Array = odfs[leaf_v]
			if paths.is_empty():
				continue
			var first := String(paths[0])
			var label := ""
			if "::" in first:
				# Packed DOCP entry: "pakpath::entryname" provenance string.
				var sep := first.find("::")
				var rd := AssetIndex.read_docp_pak_entry(first.substr(0, sep), first.substr(sep + 2))
				if bool(rd.get("ok", false)):
					var txt := (rd.get("bytes", PackedByteArray()) as PackedByteArray).get_string_from_ascii()
					label = String(AssetIndex.parse_odf_text(txt, leaf).get("classLabel", ""))
			else:
				label = String(AssetIndex.parse_odf_file(first).get("classLabel", ""))
			if not label.is_empty():
				stem_labels[stem] = label
	print("STEM LABELS resolved=%d roots=%s" % [stem_labels.size(), str(pool_roots)])
	var fixtures := [probe_fixture(plgr, 1192, stem_labels), probe_fixture(brave, 1196, stem_labels)]
	for fx in fixtures:
		if fx.has("error"):
			print("FIXTURE %s ERROR %s" % [fx["path"], fx["error"]])
		else:
			print("FIXTURE %s version=%d objects=%d" % [fx["path"], int(fx["version"]), int(fx.get("objectCount", 0))])
			for cand in CANDIDATES:
				var rows: Array = fx["records"].get(cand, [])
				print("  %s records=%d" % [cand, rows.size()])
				for r in rows.slice(0, 3):
					print("    odf=%s bytes=%d tail=%d sig=%s walked=%s" % [r["odf"], r["recordBytes"], r["tailBytes"], str(r["tailSignature"]), str(r["tailFullyWalked"])])

	var report := {"schema": "bzmag.native-class-probe/1", "fixtures": fixtures, "candidates": CANDIDATES}
	var rf := FileAccess.open(out_dir.path_join("native-class-probe.json"), FileAccess.WRITE)
	if rf != null:
		rf.store_string(JSON.stringify(report, "\t"))
		rf.close()
	check(rf != null, "probe report written")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
