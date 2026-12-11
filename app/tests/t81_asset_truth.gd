extends SceneTree
## T-81 P1 behavioral oracle: missing/corrupt asset truth must stay distinct.
## A missing ODF, a missing mesh, a missing texture/sound, an unparsed ODF and a
## valid preview-only asset must never collapse into one "found" state. Uses the
## same layered index and ObjectBrowser capability mapping as the real browser.
##
## Scope: the synthetic MSH/DDS payloads below exist to classify index, decoder
## and corruption stages. They are NOT evidence that real Stock/VSR/VRV meshes or
## textures look correct; that is the dedicated in-game witness's job.
##
## Usage: godot --path app --headless --script res://tests/t81_asset_truth.gd -- <scratch_dir>

const AssetIndex := preload("res://core/asset_index.gd")
const ObjectBrowser := preload("res://tools/object_browser.gd")
const NativeModels := preload("res://render/native_models.gd")
const NativeAssets := preload("res://formats/native_assets.gd")
const ThumbCache := preload("res://render/object_thumbnail_cache.gd")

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
	_write_bytes(root.path_join("t81good.msh"), _valid_bzm1())
	_write_bytes(root.path_join("t81tex.dds"), _valid_dds())
	_write(root.path_join("t81optional.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"OPTIONAL\"\ngeometryName = \"t81good.fbx\"\nmapTexture = \"t81tex.dds\"\nfireSound = \"t81absent.wav\"\n")
	_write(root.path_join("t81inherited.odf"),
		"[GameObjectClass]\nclassLabel = \"t81parent\"\nunitName = \"INHERITED\"\n")
	_write(root.path_join("t81parent.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\ngeometryName = \"t81good.fbx\"\nmapTexture = \"t81missing-inherited.dds\"\n")
	_write(root.path_join("t81nativeclass.odf"),
		"[GameObjectClass]\nclassLabel = \"powerplant\"\nunitName = \"NATIVE CLASS\"\ngeometryName = \"t81good.fbx\"\n")
	# Real Stock/VRV content uses many more engine-native terminals than the class
	# list first covered (296 i76building props, 78 objectspawns, 66 wingmen, 66
	# terrain props, ...). These two labels name no ODF anywhere in the shipped
	# game and are engine class strings, so they must resolve without a parent.
	_write(root.path_join("t81terrainprop.odf"),
		"[GameObjectClass]\nclassLabel = \"terrain\"\nunitName = \"TERRAIN PROP\"\ngeometryName = \"t81good.fbx\"\n")
	_write(root.path_join("t81wingman.odf"),
		"[GameObjectClass]\nclassLabel = \"wingman\"\nunitName = \"WINGMAN\"\ngeometryName = \"t81good.fbx\"\n")
	# Negative control: a label that is NOT an engine class and has no ODF parent
	# stays genuinely unresolved instead of being excused as native.
	_write(root.path_join("t81missingnative.odf"),
		"[GameObjectClass]\nclassLabel = \"serviceh\"\nunitName = \"NOT NATIVE\"\ngeometryName = \"t81good.fbx\"\n")
	_write(root.path_join("t81material.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"MATERIAL\"\ngeometryName = \"t81good.fbx\"\nmapTexture = \"t81bad.material\"\n")
	_write(root.path_join("t81bad.material"), "[Texture]\ndiffuse = \"t81missing-material.dds\"\n")
	_write(root.path_join("t81cyclea.odf"), "[GameObjectClass]\nclassLabel = \"t81cycleb\"\n")
	_write(root.path_join("t81cycleb.odf"), "[GameObjectClass]\nclassLabel = \"t81cyclea\"\n")
	_write_bytes(root.path_join("t81truncated.msh"), _valid_bzm1().slice(0, 20))
	_write_bytes(root.path_join("t81unsupported.msh"), "NOT-A-MESH".to_ascii_buffer())
	_write_bytes(root.path_join("t81truncated.dds"), _valid_dds().slice(0, 64))
	_write(root.path_join("t81truncated.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"TRUNCATED\"\ngeometryName = \"t81truncated.fbx\"\n")
	_write(root.path_join("t81unsupported.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"UNSUPPORTED\"\ngeometryName = \"t81unsupported.fbx\"\n")
	_write(root.path_join("t81truncatedtexture.odf"),
		"[GameObjectClass]\nclassLabel = \"t81base\"\nunitName = \"TRUNCATED TEXTURE\"\ngeometryName = \"t81good.fbx\"\nmapTexture = \"t81truncated.dds\"\n")
	for i in 70:
		var suffix := "t81depth%02d" % i
		var parent := "t81base" if i == 69 else "t81depth%02d" % (i + 1)
		_write(root.path_join(suffix + ".odf"), "[GameObjectClass]\nclassLabel = \"%s\"\n" % parent)
	_write_test_docp_pak(root.path_join("t81corrupt.pak"), "t81packed.odf",
		"[GameObjectClass]\nclassLabel = \"t81base\"\ngeometryName = \"t81good.fbx\"\n".to_ascii_buffer(), true)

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
	check(String(good.get("meshReadStatus", "")) == AssetIndex.INSPECT_CONTENT_PARSED,
		"B: a valid BZM1 fixture reaches the decoded-mesh stage")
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
	check("t81absent.wav" in (nosnd["missingSounds"] as Array),
		"C: a missing optional sound remains visible in dependency details")
	check(String(nosnd["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_RESOLVED,
		"C: a missing optional sound stays visible without rejecting runtime admission")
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

	var truncated := AssetIndex.inspect_odf_dependencies("t81truncated.odf", layered)
	check(String(truncated.get("meshReadStatus", "")) == AssetIndex.INSPECT_ENTRY_CORRUPT,
		"D: a truncated BZM1 mesh is classified as corrupt, not decoded")
	check(String(truncated["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_UNVERIFIED,
		"D: a truncated mesh blocks runtime admission")
	var unsupported := AssetIndex.inspect_odf_dependencies("t81unsupported.odf", layered)
	check(String(unsupported.get("meshReadStatus", "")) == AssetIndex.INSPECT_CONTENT_READABLE,
		"D: an unsupported mesh format stays distinct from a decoded mesh")
	var truncated_texture := AssetIndex.inspect_odf_dependencies("t81truncatedtexture.odf", layered)
	check(String(truncated_texture["inspectionStatus"]) != AssetIndex.INSPECT_DEPENDENCIES_RESOLVED,
		"D: a truncated indexed texture is not accepted as readable content")
	var texture_bytes := AssetIndex.read_asset_bytes(String(layered["firstHit"]["t81truncated.dds"]))
	check(bool(texture_bytes["ok"]) and (texture_bytes["bytes"] as PackedByteArray).size() == 64,
		"D: the truncated DDS fixture is a readable byte-level negative control")
	var packed_corrupt := AssetIndex.inspect_odf_dependencies("t81packed.odf", layered)
	check(String(packed_corrupt["inspectionStatus"]) == AssetIndex.INSPECT_ENTRY_CORRUPT,
		"D: a corrupt packed ODF entry stays ENTRY_CORRUPT")
	var inherited := AssetIndex.inspect_odf_dependencies("t81inherited.odf", layered)
	check("t81missing-inherited.dds" in (inherited["missingTextures"] as Array),
		"D: missing inherited textures propagate through the parent chain")
	var cycle := AssetIndex.inspect_odf_dependencies("t81cyclea.odf", layered)
	check(String(cycle["inspectionStatus"]) != AssetIndex.INSPECT_DEPENDENCIES_RESOLVED
		and not (cycle["unverifiedReasons"] as Array).is_empty(),
		"D: a parent cycle never resolves silently")
	var deep := AssetIndex.inspect_odf_dependencies("t81depth00.odf", layered)
	check(String(deep["inspectionStatus"]) != AssetIndex.INSPECT_DEPENDENCIES_RESOLVED,
		"D: inheritance depth exhaustion never resolves silently")
	var native_class := AssetIndex.inspect_odf_dependencies("t81nativeclass.odf", layered)
	check(String(native_class["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_RESOLVED
		and (native_class["missingParents"] as Array).is_empty(),
		"D: an engine-native terminal classLabel does not require a parent ODF")
	for native_fixture in ["t81terrainprop.odf", "t81wingman.odf"]:
		var native_real := AssetIndex.inspect_odf_dependencies(native_fixture, layered)
		check(String(native_real["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_RESOLVED
			and (native_real["missingParents"] as Array).is_empty(),
			"D: shipped engine class '%s' resolves without a parent ODF (got '%s')" % [
				native_fixture, String(native_real["inspectionStatus"])])
	var genuine_missing := AssetIndex.inspect_odf_dependencies("t81missingnative.odf", layered)
	check(String(genuine_missing["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_UNVERIFIED
		and "serviceh.odf" in (genuine_missing["missingParents"] as Array),
		"D: a non-native label with no parent ODF stays a genuine missing parent")
	var optional := AssetIndex.inspect_odf_dependencies("t81optional.odf", layered)
	check(String(optional["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_RESOLVED,
		"D: absent optional resources stay visible without blocking admission")
	var material := AssetIndex.inspect_odf_dependencies("t81material.odf", layered)
	check(String(material["inspectionStatus"]) == AssetIndex.INSPECT_DEPENDENCIES_UNVERIFIED,
		"D: a missing material texture is a required dependency failure")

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

	var unresolved_entry := {"stem": "t81notex", "serialization": ObjectBrowser.SER_TEMPLATE_CLONE, "assetAvailability": ObjectBrowser.ASSET_AVAILABLE}
	var unresolved_caps := browser.inspect_entry_capabilities(unresolved_entry)
	check(String(unresolved_caps["runtime"]) == ObjectBrowser.RUNTIME_UNRESOLVED_DEPS
		and String(unresolved_caps["placement"]) == ObjectBrowser.PLACE_DISABLED,
		"E: per-object missing dependencies override a complete mod environment")
	var corrupt_entry := {"stem": "t81packed", "serialization": ObjectBrowser.SER_TEMPLATE_CLONE, "assetAvailability": ObjectBrowser.ASSET_AVAILABLE_PACKED}
	var corrupt_caps := browser.inspect_entry_capabilities(corrupt_entry)
	check(String(corrupt_caps["assetAvailability"]) == ObjectBrowser.ASSET_CORRUPT
		and String(corrupt_caps["placement"]) == ObjectBrowser.PLACE_DISABLED,
		"E: corrupt packed content is never READY or placeable")
	var unsupported_entry := {"stem": "t81unsupported", "serialization": ObjectBrowser.SER_UNSUPPORTED, "assetAvailability": ObjectBrowser.ASSET_AVAILABLE}
	var unsupported_caps := browser.inspect_entry_capabilities(unsupported_entry)
	check(String(unsupported_caps["preview"]) == ObjectBrowser.PREVIEW_DECODER_UNSUPPORTED,
		"E: an indexed unsupported mesh is not labeled decoded or previewable")
	var native_entry := {"stem": "t81nativeclass", "serialization": ObjectBrowser.SER_NATIVE_WRITER, "assetAvailability": ObjectBrowser.ASSET_AVAILABLE}
	var native_caps := browser.inspect_entry_capabilities(native_entry)
	check(String(native_caps["runtime"]) == ObjectBrowser.RUNTIME_READY
		and String(native_caps["placement"]) == ObjectBrowser.PLACE_ENABLED,
		"E: a genuine native terminal class with complete dependencies is admissible")

	# The same valid bytes must decode through the production mesh reader.
	var decoder := NativeModels.new()
	var fixture := _valid_bzm1()
	var decoded := decoder.read_mesh(fixture, {})
	check(decoded != null and decoded.get_surface_count() == 1,
		"F: the valid mesh fixture decodes through NativeModels")
	if decoded != null:
		check(decoded.surface_get_array_len(0) == 3, "F: the decoded fixture has three real vertices")
	check(decoder.read_mesh(_valid_bzm1().slice(0, 20), {}) == null,
		"F: the truncated mesh fixture is rejected by the production decoder")
	check(decoder.read_mesh("NOT-A-MESH".to_ascii_buffer(), {}) == null,
		"F: the unsupported mesh fixture is rejected by the production decoder")
	check(ThumbCache.STATE_DECODE_FAILED != ThumbCache.STATE_NO_MESH
		and ThumbCache.STATE_PREVIEW_FAILED != ThumbCache.STATE_RENDERED,
		"F: decode failure, preview failure and successful rendering are distinct states")

	browser.free()

	# T-188: candidate images from asset roots are refused by FILE length before
	# any decoder materializes them.
	for extension in ["tga", "png"]:
		var huge_path := scratch.path_join("t188-huge." + extension)
		var huge_out := FileAccess.open(huge_path, FileAccess.WRITE)
		huge_out.seek(300 * 1024 * 1024)
		huge_out.store_8(0)
		huge_out.close()
		var peak_before := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
		var image := NativeAssets.read_image("", huge_path)
		var peak_after := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
		var grew := (peak_after - peak_before) / 1048576.0
		check(image == null, "T-188: an oversized .%s candidate is rejected" % extension)
		check(grew < 128.0,
			"T-188: the oversized .%s is refused without being read (peak grew %.1f MiB)" % [extension, grew])

	print("T-81 asset availability truth verification complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _valid_bzm1() -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(124)
	bytes[0] = 66
	bytes[1] = 90
	bytes[2] = 77
	bytes[3] = 49
	bytes.encode_u32(4, 1)
	bytes.encode_u32(8, 4)
	bytes[12] = 110
	bytes[13] = 111
	bytes[14] = 110
	bytes[15] = 101
	bytes[16] = 3
	bytes[17] = 0
	bytes[18] = 0
	bytes[19] = 0
	bytes[20] = 0
	bytes[21] = 0
	bytes[22] = 0
	bytes[23] = 0
	bytes.encode_float(20, 1.0)
	bytes.encode_float(24, 1.0)
	bytes.encode_float(28, 1.0)
	var vertices := [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0)]
	for i in vertices.size():
		var vertex: Vector3 = vertices[i]
		var offset := 32 + i * 32
		bytes.resize(offset + 32)
		bytes.encode_float(offset, vertex.x)
		bytes.encode_float(offset + 4, vertex.y)
		bytes.encode_float(offset + 8, vertex.z)
		bytes.encode_float(offset + 12, 0.0)
		bytes.encode_float(offset + 16, 1.0)
		bytes.encode_float(offset + 20, 0.0)
		bytes.encode_float(offset + 24, vertex.x)
		bytes.encode_float(offset + 28, vertex.y)
	return bytes


func _valid_dds() -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(128)
	bytes.encode_u32(0, 0x20534444)  # "DDS "
	bytes.encode_u32(4, 124)
	bytes.encode_u32(8, 0x1007)
	bytes.encode_u32(12, 1)
	bytes.encode_u32(16, 1)
	bytes.encode_u32(28, 4)
	bytes.encode_u32(76, 32)
	var pixel := PackedByteArray([255, 0, 0, 255])
	bytes.append_array(pixel)
	return bytes


func _write_test_docp_pak(path: String, entry_name: String, payload: PackedByteArray, corrupt := false) -> void:
	var full := PackedByteArray()
	full.resize(56)
	var offset := full.size()
	full.append_array(payload)
	var dir_offset := full.size()
	var nb := entry_name.to_ascii_buffer()
	var hdr := PackedByteArray()
	hdr.resize(5)
	hdr.encode_u32(0, 0)
	hdr[4] = nb.size()
	full.append_array(hdr)
	full.append_array(nb)
	var tail := PackedByteArray()
	tail.resize(12)
	tail.encode_u32(0, offset + 1 if corrupt else offset)
	tail.encode_u32(4, payload.size())
	tail.encode_u32(8, payload.size())
	full.append_array(tail)
	full[0] = 68
	full[1] = 79
	full[2] = 67
	full[3] = 80
	full.encode_u32(4, 2)
	full.encode_u32(16, 1)
	full.encode_u32(20, dir_offset)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(full)
	file.close()
