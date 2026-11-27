extends SceneTree
## T-81 P1 behavioral oracle: missing/corrupt asset truth must stay distinct.
## A missing ODF, a missing mesh, a missing texture/sound, an unparsed ODF and a
## valid preview-only asset must never collapse into one "found" state. Uses the
## same layered index and ObjectBrowser capability mapping as the real browser.
##
## Usage: godot --path app --headless --script res://tests/t81_asset_truth.gd -- <scratch_dir>

const AssetIndex := preload("res://core/asset_index.gd")
const ObjectBrowser := preload("res://tools/object_browser.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(120.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var scratch := String(args[0]) if args.size() > 0 else "V:/_TEMP_/bzmag-t81-assets"
	DirAccess.make_dir_recursive_absolute(scratch)
	var root := scratch.path_join("base-root")
	DirAccess.make_dir_recursive_absolute(root)

	_write(root.path_join("t81base.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"BASE\"\ngeometryName = \"t81good.fbx\"\nmapTexture = \"t81tex.dds\"\n")
	_write(root.path_join("t81good.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"T81 GOOD\"\ngeometryName = \"t81good.fbx\"\nmapTexture = \"t81tex.dds\"\n")
	_write(root.path_join("t81nomesh.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"NO MESH\"\ngeometryName = \"t81absent.fbx\"\n")
	_write(root.path_join("t81notex.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"NO TEXTURE\"\ngeometryName = \"t81good.fbx\"\nmapTexture = \"t81absent.dds\"\n")
	_write(root.path_join("t81nosnd.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"NO SOUND\"\ngeometryName = \"t81good.fbx\"\nfireSound = \"t81absent.wav\"\n")
	_write(root.path_join("t81empty.odf"), "")
	_write(root.path_join("t81brokenparent.odf"),
		"[GameObjectClass]\nclassLabel = \"t81absentparent\"\nunitName = \"NO PARENT\"\n")
	_write_bytes(root.path_join("t81good.msh"), PackedByteArray([1, 2, 3, 4]))
	_write_bytes(root.path_join("t81tex.dds"), PackedByteArray([68, 68, 83, 32]))

	var layered := AssetIndex.index_layered_roots([
		{"path": root, "source": "t81-base", "recurse": true, "volatile": false},
	])

	# ---------------------------------------------------------------------
	# A. A missing ODF is MISSING, never "found by fallback".
	# ---------------------------------------------------------------------
	var missing := AssetIndex.inspect_odf_dependencies("t81absent.odf", layered)
	check(not bool(missing["found"]), "A: a missing ODF is not reported as found")
	check(String(missing["inspectionStatus"]) == AssetIndex.INSPECT_MISSING,
		"A: a missing ODF reports INSPECT_MISSING (got '%s')" % String(missing["inspectionStatus"]))
	check(String(missing["source"]) == "missing", "A: a missing ODF names source=missing")

	# ---------------------------------------------------------------------
	# B. A valid ODF with mesh and texture resolves fully.
	# ---------------------------------------------------------------------
	var good := AssetIndex.inspect_odf_dependencies("t81good.odf", layered)
	check(bool(good["found"]) and String(good["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_RESOLVED,
		"B: a complete ODF resolves -> DEPENDENCIES_RESOLVED (got '%s')" % String(good["inspectionStatus"]))
	check(not String(good["meshPath"]).is_empty() and not bool(good["meshMissing"]),
		"B: the resolved ODF names its existing mesh")
	check((good["missingTextures"] as Array).is_empty() and (good["missingSounds"] as Array).is_empty(),
		"B: a complete ODF reports no missing textures or sounds")

	# ---------------------------------------------------------------------
	# C. Missing mesh, texture, sound and parent stay separately classified.
	# ---------------------------------------------------------------------
	var nomesh := AssetIndex.inspect_odf_dependencies("t81nomesh.odf", layered)
	check(String(nomesh["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_UNVERIFIED and bool(nomesh["meshMissing"]),
		"C: a missing mesh -> DEPENDENCIES_UNVERIFIED + meshMissing")
	var notex := AssetIndex.inspect_odf_dependencies("t81notex.odf", layered)
	check(String(notex["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_UNVERIFIED
		and "t81absent.dds" in (notex["missingTextures"] as Array),
		"C: a missing texture -> DEPENDENCIES_UNVERIFIED + missingTextures")
	var nosnd := AssetIndex.inspect_odf_dependencies("t81nosnd.odf", layered)
	check(String(nosnd["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_UNVERIFIED
		and "t81absent.wav" in (nosnd["missingSounds"] as Array),
		"C: a missing sound -> DEPENDENCIES_UNVERIFIED + missingSounds")
	var noparent := AssetIndex.inspect_odf_dependencies("t81brokenparent.odf", layered)
	check(String(noparent["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_UNVERIFIED
		and "t81absentparent.odf" in (noparent["missingParents"] as Array),
		"C: a missing parent ODF -> DEPENDENCIES_UNVERIFIED + missingParents")

	# ---------------------------------------------------------------------
	# D. A readable but unparsed ODF is not silently promoted to resolved.
	# ---------------------------------------------------------------------
	var empty := AssetIndex.inspect_odf_dependencies("t81empty.odf", layered)
	check(bool(empty["found"]) and bool(empty["contentReadable"]) and not bool(empty["contentParsed"]),
		"D: an empty ODF is readable but not parsed")
	check(String(empty["inspectionStatus"]) != AssetIndex.INSPECT_DEPENDENCIES_RESOLVED,
		"D: an unparsed ODF never reports DEPENDENCIES_RESOLVED (got '%s')" % String(empty["inspectionStatus"]))

	# ---------------------------------------------------------------------
	# E. ObjectBrowser capability mapping keeps MISSING, PREVIEW_ONLY and
	#    MISSING_MESH separate for the same user-visible row model.
	# ---------------------------------------------------------------------
	var browser: ObjectBrowser = ObjectBrowser.new()
	browser.layered_index = layered
	browser.catalog_stamp = "t81"
	browser.active_env = {
		"modProfile": "stock",
		"knownProfile": true,
		"modInstalled": true,
		"dependenciesComplete": true,
		"disabledDependencies": [],
		"dependencyCycles": [],
	}
	var miss_entry := {"stem": "t81absent", "serialization": ObjectBrowser.SER_UNSUPPORTED, "assetAvailability": ObjectBrowser.ASSET_MISSING}
	var miss_caps := browser.inspect_entry_capabilities(miss_entry)
	check(String(miss_caps["assetAvailability"]) == ObjectBrowser.ASSET_MISSING
		and String(miss_entry["capability"]) == ObjectBrowser.CAP_MISSING_ASSET,
		"E: a missing ODF maps to assetAvailability=MISSING and capability=MISSING_ASSET")
	check(String(miss_caps["runtime"]) == ObjectBrowser.RUNTIME_MISSING_ASSETS,
		"E: a missing ODF maps to runtime=MISSING_ASSETS")

	var view_entry := {"stem": "t81good", "serialization": ObjectBrowser.SER_UNSUPPORTED, "assetAvailability": ObjectBrowser.ASSET_AVAILABLE}
	var view_caps := browser.inspect_entry_capabilities(view_entry)
	check(String(view_caps["assetAvailability"]) == ObjectBrowser.ASSET_AVAILABLE
		and String(view_caps["preview"]) == ObjectBrowser.PREVIEW_AVAILABLE
		and String(view_entry["capability"]) == ObjectBrowser.CAP_PREVIEW_ONLY,
		"E: a real mesh with an unsupported writer maps to PREVIEW_ONLY, not MISSING or READY")

	var nomesh_entry := {"stem": "t81nomesh", "serialization": ObjectBrowser.SER_UNSUPPORTED, "assetAvailability": ObjectBrowser.ASSET_AVAILABLE}
	var nomesh_caps := browser.inspect_entry_capabilities(nomesh_entry)
	check(String(nomesh_caps["preview"]) == ObjectBrowser.PREVIEW_MISSING_MESH,
		"E: an ODF without a previewable mesh maps to preview=MISSING_MESH (got '%s')" % String(nomesh_caps["preview"]))

	browser.free()

	print("T-81 asset availability truth verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
