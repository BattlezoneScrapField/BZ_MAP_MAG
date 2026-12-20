extends RefCounted

## Shared recovery state: the canonical editor-state record, a deterministic
## fingerprint of that record, and the immutable source baseline embedded in a
## recovery snapshot.
##
## The writer (bridge/snapshots.gd), the reader (core/map_document.gd) and the
## editor's reload guard all go through this file, so "the state a snapshot
## records", "the state a fingerprint covers" and "the bytes a recovery loads"
## cannot drift apart. Nothing here depends on MapDocument or Snapshots, which
## keeps both directions free of cyclic preloads.

const Terrain := preload("res://formats/terrain_v5.gd")

## Package members needed to reconstruct the editable document. Image companions
## and code assets are deliberately not embedded: they are read-only inputs the
## editor never writes, and copying them would duplicate game/workshop assets.
const EDIT_MEMBER_EXTENSIONS := ["bzn", "ter", "trn", "inf", "wat", "sky"]

## Embedded baselines stay one portable JSON artifact. A baseline larger than
## this is published as content-addressed sidecar blobs next to the artifact, so
## a large map never inflates the artifact itself.
const EMBEDDED_BASELINE_LIMIT := 8 * 1024 * 1024

## Hard cap for a legacy single-file embedded baseline.
const MAX_BASELINE_BYTES := 32 * 1024 * 1024

## Hard cap for a sidecar baseline. Sidecar members are hashed and streamed
## from disk, so this bound protects recovery work, not the artifact schema.
const MAX_SIDECAR_BASELINE_BYTES := 256 * 1024 * 1024

const BASELINE_SCHEMA_EMBEDDED := "bzmag.recovery-baseline/1"
const BASELINE_SCHEMA_SIDECAR := "bzmag.recovery-baseline/2"

## Recovery outcomes are deliberately distinct. A written artifact is not a
## complete recovery, and a complete edit state is not necessarily independent of
## the live folder for native export or preview dependencies.
const CLASSIFICATION_COMPLETE_INDEPENDENT := "COMPLETE_INDEPENDENT"
const CLASSIFICATION_COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES := "COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES"
const CLASSIFICATION_PARTIAL := "PARTIAL"
const CLASSIFICATION_FAILED := "FAILED"
const CLASSIFICATION_NOT_RECOVERY := "NOT_RECOVERY"

## Keys that identify the artifact rather than the edited state. They are never
## part of the fingerprint.
const IDENTITY_KEYS := ["schema", "source", "files", "originalFiles", "observedFiles", "baseline", "baselineIdentity", "recovery", "stateFingerprint", "editGeneration", "recoveryClassification", "recoveryReason", "recoveryDependencies"]


static func sha256_bytes(bytes: PackedByteArray) -> String:
	if bytes.is_empty():
		# HashingContext.update(empty) raises an engine ERROR on Godot 4.7;
		# the empty-input SHA-256 is a fixed constant.
		return "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


## NS23 Wave H: the snapshot JSON member names are the same whether the keys
## are integers or decimal strings; native duplicate() removes the per-key
## string rebuild from the UI-thread autosave preparation path on large edited
## maps. Frames write the artifact from this record, and both sides normalize
## through parse + sorted stringify in fingerprint().
static func indexed_record(values: Dictionary) -> Dictionary:
	return values.duplicate()


static func basis_array(basis: Basis) -> Array:
	var values := []
	for axis in 3:
		var vector: Vector3 = basis.x if axis == 0 else (basis.y if axis == 1 else basis.z)
		values.append(vector.x)
		values.append(vector.y)
		values.append(vector.z)
	return values


## The complete supported editor state, in the exact shape both the snapshot
## writer and MapDocument.open() use. Mutates only layer identity bookkeeping.
## `studio_draft` is the uncommitted Node Graph draft when one exists; it is part
## of the fingerprint so a draft-only change is a distinct editor state.
static func _profile_add(profile: Variant, key: String, start_usec: int) -> void:
	if profile != null and profile is Dictionary:
		profile[key] = int(profile.get(key, 0)) + int(Time.get_ticks_usec() - start_usec)


static func state_record(document: Object, studio_draft: Dictionary = {}, profile: Variant = null) -> Dictionary:
	var t_prof := Time.get_ticks_usec() if profile != null else 0
	# NS23 Wave H: JSON.stringify() maps integer keys to the same decimal member
	# names, and fingerprint() canonicalizes through parse + sorted stringify.
	# A native dictionary copy keeps the immutable snapshot identical while
	# avoiding hundreds of milliseconds of per-key str() work for the large
	# 262k-edit fixture on the UI thread.
	var edits: Dictionary = document.edits.duplicate()
	if profile != null:
		_profile_add(profile, "state_terrain_heights", t_prof)
		t_prof = Time.get_ticks_usec()
	var path_edits := {}
	for index: int in document.path_edits:
		var path: Dictionary = document.path_edits[index]
		if path.is_empty():
			path_edits[str(index)] = null
			continue
		var coordinates := []
		for point: Vector2 in path["points"]:
			coordinates.append([point.x, point.y])
		var path_record := {"name": path["name"], "type": path["type"], "points": coordinates}
		if index >= document.package.paths.size():
			path_record["id"] = path["id"]
		path_edits[str(index)] = path_record
	if profile != null:
		_profile_add(profile, "state_paths", t_prof)
		t_prof = Time.get_ticks_usec()
	var object_edits := {}
	for index: int in document.object_edits:
		var edit: Dictionary = document.object_edits[index]
		var transform := Transform3D(edit["basis"], edit["position"])
		object_edits[str(index)] = {"position": [transform.origin.x, transform.origin.y, transform.origin.z],
			"basis": basis_array(transform.basis)}
	var object_removals := []
	for index: int in document.object_removals:
		object_removals.append(index)
	var object_inserts := []
	for addition: Dictionary in document.object_additions:
		var ins_rec := {"template": addition["template"], "id": addition["id"], "label": addition["label"],
			"sequence": addition["sequence"], "position": [addition["transform"].origin.x, addition["transform"].origin.y, addition["transform"].origin.z],
			"basis": basis_array(addition["transform"].basis)}
		if bool(addition.get("native_class", false)):
			ins_rec["native_class"] = true
			ins_rec["odf"] = String(addition.get("odf", ""))
			ins_rec["team"] = int(addition.get("team", 0))
			ins_rec["builder"] = String(addition.get("builder", ""))
		object_inserts.append(ins_rec)
	var object_label_edits := {}
	for index: int in document.object_label_edits:
		object_label_edits[str(index)] = String(document.object_label_edits[index])
	var object_odf_edits := {}
	for index: int in document.object_odf_edits:
		object_odf_edits[str(index)] = String(document.object_odf_edits[index])
	if profile != null:
		_profile_add(profile, "state_objects", t_prof)
		t_prof = Time.get_ticks_usec()
	var water_records := {}
	for layer: int in document.water_heights:
		water_records[str(layer)] = {"height": float(document.water_heights[layer])}
	for layer: int in document.water_edits:
		var cover := {}
		for block: int in document.water_edits[layer]:
			cover[str(block)] = bool(document.water_edits[layer][block])
		if water_records.has(str(layer)):
			water_records[str(layer)]["cover"] = cover
		else:
			water_records[str(layer)] = {"cover": cover}
	if profile != null:
		_profile_add(profile, "state_water", t_prof)
		t_prof = Time.get_ticks_usec()
	document.ensure_layer_uids()
	var record := {"edits": edits,
		"layers": document.layers.duplicate(true), "layerUids": document.layer_uids.duplicate(), "sculptLayers": document.sculpt_layers.duplicate(true), "activeSculptUid": document.active_sculpt_uid, "colorLayers": document.color_layers.duplicate(true), "activeColorUid": document.active_color_uid, "pathEdits": path_edits, "objectEdits": object_edits, "objectLabelEdits": object_label_edits,
		"objectOdfEdits": object_odf_edits, "objectRemovals": object_removals, "objectInserts": object_inserts, "waterEdits": water_records,
		"objectGroups": document.object_groups.duplicate(true), "nextGroupUid": document.next_group_uid,
		"shapeLayers": document.shape_layers_record(), "nextShapeUid": document.next_shape_uid,
		"shapeGroups": document.shape_groups.duplicate(true), "nextShapeGroupUid": document.next_shape_group_uid,
		"shaderLayers": document.shader_layers_record(), "nextShaderUid": document.next_shader_uid,
		"target": {
			"engineProfile": document.engine_profile,
			"modProfile": document.mod_profile,
			"missionProfile": document.mission_profile,
			"formatProfile": document.package.layout_id,
			"explicit": document.profile_explicit,
		},
		"dependencies": {
			"assetProfile": document.asset_profile,
		}}
	if not document.asset_profile.is_empty():
		record["assetProfile"] = document.asset_profile.duplicate(true) if document.asset_profile is Dictionary else document.asset_profile
	if document.has_mission_dll_edit():
		record["missionDllOverride"] = document.effective_mission_dll()
	if document.has_environment_edits():
		record["environmentEdits"] = document.environment_edits.duplicate(true)
	if document.has_tile_texture_edits():
		record["tileTextureEdits"] = indexed_record(document.tile_texture_edits)
	if profile != null:
		_profile_add(profile, "state_layers", t_prof)
		t_prof = Time.get_ticks_usec()
	var terrain = document.package.terrain
	if not terrain.color_edits.is_empty():
		record["colorEdits"] = indexed_record(terrain.color_edits)
	if not terrain.tile_edits.is_empty():
		record["tileEdits"] = indexed_record(terrain.tile_edits)
	var weight_record := {}
	for layer: int in [2, 3, 4]:
		var lane_edits: Dictionary = terrain.weight_edits[layer]
		if not lane_edits.is_empty():
			weight_record[str(layer)] = indexed_record(lane_edits)
	if not weight_record.is_empty():
		record["weightEdits"] = weight_record
	if profile != null:
		_profile_add(profile, "state_terrain_materials", t_prof)
		t_prof = Time.get_ticks_usec()
	if not studio_draft.is_empty():
		record["studioDraft"] = studio_draft.duplicate(true)
	if profile != null:
		_profile_add(profile, "state_draft_preservation", t_prof)
	return record


## Deterministic fingerprint of the edited state inside a snapshot record or a
## state_record() result. JSON normalizes integer and float spellings the same
## way on both sides (a parsed 3.0 and a written 3 become one canonical text), so
## the same state always yields the same fingerprint across a save/load cycle.
static func fingerprint(record: Dictionary) -> String:
	var state := record.duplicate(true)
	for key: String in IDENTITY_KEYS:
		state.erase(key)
	var normalized: Variant = JSON.parse_string(JSON.stringify(state, "", true, true))
	if normalized == null:
		return ""
	return String(JSON.stringify(normalized, "", true, true)).sha256_text()


## Fingerprint of the live document's edited state. It must equal the
## `stateFingerprint` a recovery artifact recorded for the same state. An
## uncommitted Node Graph draft makes the editor state larger than the document.
static func document_fingerprint(document: Object, studio_draft: Dictionary = {}) -> String:
	return fingerprint(state_record(document, studio_draft))


## Embeds the captured original member bytes. `declared` is the package's
## recorded hash map and `captured` is the byte set the package took at open
## time; a member whose captured bytes no longer hash to the recorded identity is
## omitted, which downgrades the artifact to partial instead of mixing identities.
## Small baselines stay embedded in the artifact; larger baselines reference
## content-addressed blobs in `blob_dir_name` and keep only hashes in the record.
static func encode_baseline(declared: Dictionary, captured: Dictionary, capture_reason: String = "", blob_dir_name: String = "") -> Dictionary:
	var gathered := {}
	var missing := []
	var excluded := []
	var total := 0
	for name: String in declared:
		var extension := name.get_extension().to_lower()
		if not EDIT_MEMBER_EXTENSIONS.has(extension):
			excluded.append(name)
			continue
		var bytes: Variant = captured.get(name, null)
		if not bytes is PackedByteArray or (bytes as PackedByteArray).is_empty():
			missing.append(name)
			continue
		var member_bytes: PackedByteArray = bytes
		var digest := sha256_bytes(member_bytes)
		if digest != String(declared[name]):
			missing.append(name)
			continue
		total += member_bytes.size()
		gathered[name] = {"sha256": digest, "size": member_bytes.size(), "bytes": member_bytes}
	var baseline := {
		"schema": BASELINE_SCHEMA_EMBEDDED,
		"storage": "embedded",
		"complete": false,
		"limitBytes": EMBEDDED_BASELINE_LIMIT,
		"totalBytes": 0,
		"members": {},
		"missing": missing,
		"excluded": excluded,
	}
	if total > MAX_SIDECAR_BASELINE_BYTES:
		baseline["reason"] = "The editable baseline is %d bytes, above the %d-byte recovery limit." % [total, MAX_SIDECAR_BASELINE_BYTES]
		return baseline
	if total > EMBEDDED_BASELINE_LIMIT:
		if not valid_blob_dir_name(blob_dir_name):
			baseline["reason"] = "The editable baseline is %d bytes and needs a safe sidecar blob folder." % total
			return baseline
		baseline["schema"] = BASELINE_SCHEMA_SIDECAR
		baseline["storage"] = "sidecar"
		baseline["blobDir"] = blob_dir_name
		baseline["limitBytes"] = MAX_SIDECAR_BASELINE_BYTES
		for name: String in gathered:
			baseline["members"][name] = {"sha256": String(gathered[name]["sha256"]), "size": int(gathered[name]["size"])}
	else:
		for name: String in gathered:
			baseline["members"][name] = {"sha256": String(gathered[name]["sha256"]), "size": int(gathered[name]["size"]),
				"base64": Marshalls.raw_to_base64(gathered[name]["bytes"])}
	baseline["totalBytes"] = total
	if missing.is_empty() and not baseline["members"].is_empty():
		baseline["complete"] = true
	else:
		baseline["reason"] = "The editable baseline is incomplete: " + (capture_reason if not capture_reason.is_empty() else ", ".join(missing))
	return baseline


static func _is_sha256(value: String) -> bool:
	if value.length() != 64:
		return false
	for index in value.length():
		var character := value.substr(index, 1)
		if not ((character >= "0" and character <= "9") or (character >= "a" and character <= "f")):
			return false
	return true


## Public guard for readers that must reject a malformed identity before using
## it as authoritative evidence (the loader, bundle verification, retention).
static func valid_identity_digest(value: String) -> bool:
	return _is_sha256(value)


static func _as_int(value: Variant) -> int:
	if value is int:
		return int(value)
	if value is float:
		var number := float(value)
		if is_finite(number) and number == floor(number):
			return int(number)
	return -1


## A JSON field arrives as a Variant. `String(null)` and `bool(null)` raise
## "Invalid call" script errors that abort the whole reader, so every cast from
## artifact bytes goes through these type checks first; a mistyped field becomes
## the schema refusal the caller already handles.
static func _as_string(value: Variant, fallback: String = "") -> String:
	if value is String:
		return value
	return fallback


static func _as_bool(value: Variant, fallback: bool = false) -> bool:
	if value is bool:
		return value
	return fallback


static func _reserved_device_stem(name: String) -> bool:
	# Windows resolves CON/PRN/AUX/NUL/COM1..LPT9 to devices even with extra
	# dot-separated suffixes (CON.tar.bzn still names the console device).
	var stem := name.get_slice(".", 0).to_upper()
	if stem == "CON" or stem == "PRN" or stem == "AUX" or stem == "NUL":
		return true
	if stem.length() == 4 and (stem.begins_with("COM") or stem.begins_with("LPT")):
		var digit := stem.substr(3, 1)
		if digit >= "1" and digit <= "9":
			return true
	return false


## A single relative name that Windows itself will not reinterpret as a device,
## a traversal or a normalized alias. Every recovery reader and writer uses this
## before touching the filesystem.
static func _valid_leaf_name(name: String) -> bool:
	if name.is_empty() or name != name.get_file():
		return false
	if name == "." or name == "..":
		return false
	if name.contains("..") or name.contains("/") or name.contains("\\") or name.contains(":"):
		return false
	if name.ends_with(".") or name.ends_with(" "):
		return false
	for i in name.length():
		var code := name.unicode_at(i)
		if code < 32 or code == 127:
			return false
		if name[i] in ["<", ">", "\"", "|", "?", "*"]:
			return false
	if _reserved_device_stem(name):
		return false
	return true


static func _valid_member_name(name: String) -> bool:
	if not _valid_leaf_name(name):
		return false
	return EDIT_MEMBER_EXTENSIONS.has(name.get_extension().to_lower())


## Public guards for other recovery readers. The same name and digest rules the
## embedded baseline decoder enforces must also cover the recorded original
## identities, or an artifact could smuggle an unsafe, colliding or forged
## member into package.files before any filesystem operation.
static func is_sha256(value: String) -> bool:
	return _is_sha256(value)


static func safe_package_name(name: String) -> bool:
	if not _valid_leaf_name(name):
		return false
	return not name.get_extension().is_empty()


## A sidecar blob folder must stay a single relative name inside the artifact's
## own folder. Absolute forms, separators, traversal and empty names are refused
## before any filesystem operation.
static func valid_blob_dir_name(name: String) -> bool:
	if name.length() > 96:
		return false
	return _valid_leaf_name(name)


## Strict correspondence between the recorded original identities and a COMPLETE
## baseline manifest. Every original member must be embedded or declared external,
## every embedded member must carry the declared original hash, case collisions
## are refused, and an editable member can never be reclassified as an external
## dependency. Returns "" when the manifest accounts for the package.
static func original_manifest_problem(original_files: Variant, baseline: Variant) -> String:
	if not original_files is Dictionary:
		return "Recovery original member identities are missing or malformed."
	var original: Dictionary = original_files
	if original.is_empty():
		return "Recovery original member identities are empty."
	var lower_seen := {}
	for name_value in original:
		if not name_value is String:
			return "Recovery original member name is malformed."
		var name := String(name_value)
		if not safe_package_name(name):
			return "Recovery original member name is unsafe or unsupported: " + name
		if not _is_sha256(_as_string(original[name])):
			return "Recovery original member digest is malformed: " + name
		var lower := name.to_lower()
		if lower_seen.has(lower) and String(lower_seen[lower]) != name:
			return "Recovery original members collide by case: " + name
		lower_seen[lower] = name
	if not baseline is Dictionary:
		return "A recovery artifact with original identities carries no baseline manifest."
	var record: Dictionary = baseline
	var members_value: Variant = record.get("members", null)
	var excluded_value: Variant = record.get("excluded", null)
	if not members_value is Dictionary or not excluded_value is Array:
		return "A complete recovery baseline has a malformed member manifest."
	var accounted := {}
	for name_value in (members_value as Dictionary):
		if not name_value is String:
			return "Recovery baseline member name is malformed."
		var name := String(name_value)
		if not original.has(name):
			return "A baseline member is absent from the original identities: " + name
		var entry: Variant = (members_value as Dictionary)[name]
		if not entry is Dictionary or _as_string((entry as Dictionary).get("sha256", "")) != _as_string(original[name]):
			return "A baseline member disagrees with the original identity: " + name
		accounted[name] = true
	for name_value in (excluded_value as Array):
		if not name_value is String:
			return "Recovery baseline external dependency is malformed."
		var name := String(name_value)
		if not safe_package_name(name):
			return "Recovery baseline external dependency name is unsafe: " + name
		if EDIT_MEMBER_EXTENSIONS.has(name.get_extension().to_lower()):
			return "An editable member cannot be declared as an external dependency: " + name
		if accounted.has(name):
			return "A package member is both embedded and external: " + name
		if not original.has(name):
			return "An external dependency is absent from the original identities: " + name
		accounted[name] = true
	for name_value in original:
		if not accounted.has(String(name_value)):
			return "An original member is accounted nowhere in the baseline manifest: " + String(name_value)
	return ""


## Identity of the original baseline, separate from the edited-state fingerprint.
## It binds the recorded source member hashes to the embedded member manifest and
## the external-dependency list, so a swapped baseline cannot reuse a fingerprint
## computed for a different original document.
static func baseline_identity(original_files: Dictionary, baseline: Dictionary) -> String:
	var original := {}
	var original_names: Array = original_files.keys()
	original_names.sort()
	for name in original_names:
		if not name is String or not original_files[name] is String:
			# A non-textual identity can never reproduce the declared digest.
			return ""
		original[String(name)] = String(original_files[name])
	var member_manifest := {}
	var members_value: Variant = baseline.get("members", {})
	if members_value is Dictionary:
		var member_names: Array = (members_value as Dictionary).keys()
		member_names.sort()
		for name in member_names:
			var entry: Variant = (members_value as Dictionary)[name]
			if entry is Dictionary:
				member_manifest[String(name)] = {
					"sha256": _as_string((entry as Dictionary).get("sha256", "")),
					"size": _as_int((entry as Dictionary).get("size", -1)),
				}
	var excluded: Array = []
	var excluded_value: Variant = baseline.get("excluded", [])
	if excluded_value is Array:
		for name in (excluded_value as Array):
			if name is String:
				excluded.append(String(name))
	excluded.sort()
	var identity := {"originalFiles": original, "members": member_manifest, "excluded": excluded}
	return sha256_bytes(JSON.stringify(identity, "", true, true).to_utf8_buffer())


## Structural classification from the artifact's own declared shape. It checks
## the flags and dependency manifest, not the payload; decode_baseline() remains
## the integrity check. A missing or malformed baseline is PARTIAL, never a
## silently complete recovery.
static func classify_baseline(baseline: Variant) -> Dictionary:
	if not baseline is Dictionary:
		return {"classification": CLASSIFICATION_PARTIAL, "reason": "Recovery baseline is missing.", "dependencies": []}
	var record: Dictionary = baseline
	if not record.get("complete") is bool:
		return {"classification": CLASSIFICATION_FAILED, "reason": "Recovery baseline complete flag is malformed.", "dependencies": []}
	if not bool(record.get("complete", false)):
		return {"classification": CLASSIFICATION_PARTIAL, "reason": _as_string(record.get("reason", "Recovery baseline is partial.")), "dependencies": []}
	var schema := _as_string(record.get("schema", ""))
	if schema != BASELINE_SCHEMA_EMBEDDED and schema != BASELINE_SCHEMA_SIDECAR:
		return {"classification": CLASSIFICATION_FAILED, "reason": "Recovery baseline schema is unsupported.", "dependencies": []}
	if schema == BASELINE_SCHEMA_SIDECAR and not valid_blob_dir_name(_as_string(record.get("blobDir", ""))):
		return {"classification": CLASSIFICATION_FAILED, "reason": "Recovery baseline sidecar folder is unsafe or missing.", "dependencies": []}
	var raw: Variant = record.get("members", null)
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return {"classification": CLASSIFICATION_FAILED, "reason": "A complete recovery baseline has no members.", "dependencies": []}
	if not record.has("excluded"):
		return {"classification": CLASSIFICATION_FAILED, "reason": "Recovery baseline has no dependency manifest.", "dependencies": []}
	var excluded_value: Variant = record.get("excluded", [])
	if not excluded_value is Array:
		return {"classification": CLASSIFICATION_FAILED, "reason": "Recovery baseline excluded list is malformed.", "dependencies": []}
	var dependencies: Array = []
	for name in (excluded_value as Array):
		if not name is String:
			return {"classification": CLASSIFICATION_FAILED, "reason": "Recovery baseline excluded list is malformed.", "dependencies": []}
		dependencies.append(String(name))
	if dependencies.is_empty():
		return {"classification": CLASSIFICATION_COMPLETE_INDEPENDENT, "reason": "Every package member is embedded.", "dependencies": []}
	return {"classification": CLASSIFICATION_COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES,
		"reason": "The editable state is embedded; external companions are still required.",
		"dependencies": dependencies}


## Full artifact classification. A baseline that claims completeness is decoded
## and every member hash is verified before the artifact may authorize a reload.
## `artifact_dir` is the folder holding the .bzmag file; a sidecar baseline is
## verified against its blobs there and cannot establish completeness without it.
##
## Complete authority additionally requires the current-schema identity contract:
## a non-empty original member manifest, a declared 64-hex baseline identity that
## the manifest recomputes exactly, and a manifest that accounts for every
## original member without reclassifying an editable member as external. Missing
## required fields fail closed instead of quietly using a weaker check.
static func classify_artifact(record: Dictionary, artifact_dir: String = "") -> Dictionary:
	var recovery_value: Variant = record.get("recovery")
	if recovery_value != null and not recovery_value is bool:
		return {"classification": CLASSIFICATION_FAILED, "reason": "Recovery flag is malformed.", "dependencies": []}
	if not _as_bool(record.get("recovery", false)):
		return {"classification": CLASSIFICATION_NOT_RECOVERY, "reason": "Not a recovery artifact.", "dependencies": []}
	var result := classify_baseline(record.get("baseline", null))
	var classification := String(result.get("classification", CLASSIFICATION_FAILED))
	if classification == CLASSIFICATION_COMPLETE_INDEPENDENT or classification == CLASSIFICATION_COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES:
		var decoded := decode_baseline(record.get("baseline", null), artifact_dir)
		if not bool(decoded.get("ok", false)):
			var missing_blobs: Array = decoded.get("missing", [])
			if not missing_blobs.is_empty():
				return {"classification": CLASSIFICATION_PARTIAL, "reason": String(decoded.get("error", "Recovery baseline blobs are missing.")),
					"dependencies": result.get("dependencies", [])}
			return {"classification": CLASSIFICATION_FAILED, "reason": String(decoded.get("error", "Recovery baseline is corrupt.")), "dependencies": []}
		var original_value: Variant = record.get("originalFiles", null)
		var baseline_value: Variant = record.get("baseline", null)
		if not original_value is Dictionary or (original_value as Dictionary).is_empty() or not baseline_value is Dictionary:
			return {"classification": CLASSIFICATION_FAILED, "reason": "A complete recovery artifact must carry its original member identities.", "dependencies": []}
		var declared_identity := _as_string(record.get("baselineIdentity", ""))
		if not _is_sha256(declared_identity):
			return {"classification": CLASSIFICATION_FAILED, "reason": "A complete recovery artifact must carry its baseline identity.", "dependencies": []}
		if baseline_identity(original_value as Dictionary, baseline_value as Dictionary) != declared_identity:
			return {"classification": CLASSIFICATION_FAILED, "reason": "Recovery baseline identity does not match its contents.", "dependencies": []}
		var manifest_problem := original_manifest_problem(original_value, baseline_value)
		if not manifest_problem.is_empty():
			return {"classification": CLASSIFICATION_FAILED, "reason": manifest_problem, "dependencies": []}
	return result


## Only a complete edit-state recovery may authorize discarding unsaved work.
## PARTIAL and FAILED artifacts preserve bytes but never establish the guard.
static func guard_authorizes_discard(classification: String) -> bool:
	return classification == CLASSIFICATION_COMPLETE_INDEPENDENT \
		or classification == CLASSIFICATION_COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES


## Decodes a baseline into {name: PackedByteArray} with every member's recorded
## SHA-256 verified. The entire surrounding schema is checked before any bytes
## are trusted: name shape, extension, case collisions, sizes, declared totals,
## Base64 shape and sidecar containment. A corrupt member refuses the whole
## baseline; a recovery is never assembled from mixed original and unknown bytes.
## A sidecar baseline is read from `artifact_dir` and reports missing blobs
## separately so a removed sidecar is PARTIAL, not silently complete.
static func decode_baseline(baseline: Variant, artifact_dir: String = "") -> Dictionary:
	if not baseline is Dictionary:
		return {"ok": false, "error": "Recovery baseline is missing."}
	var record: Dictionary = baseline
	var schema := _as_string(record.get("schema", ""))
	if schema != BASELINE_SCHEMA_EMBEDDED and schema != BASELINE_SCHEMA_SIDECAR:
		return {"ok": false, "error": "Recovery baseline schema is unsupported."}
	var sidecar := schema == BASELINE_SCHEMA_SIDECAR
	var cap := MAX_SIDECAR_BASELINE_BYTES if sidecar else MAX_BASELINE_BYTES
	if not record.get("complete") is bool:
		return {"ok": false, "error": "Recovery baseline complete flag is malformed."}
	if not bool(record.get("complete", false)):
		return {"ok": false, "error": "Recovery baseline is partial."}
	var limit := cap
	if record.has("limitBytes"):
		var declared_limit := _as_int(record["limitBytes"])
		if declared_limit <= 0:
			return {"ok": false, "error": "Recovery baseline limit is malformed."}
		limit = mini(declared_limit, cap)
	var declared_total := _as_int(record.get("totalBytes", -1))
	if declared_total <= 0 or declared_total > limit:
		return {"ok": false, "error": "Recovery baseline declared total is invalid."}
	var missing_value: Variant = record.get("missing", [])
	if not missing_value is Array or not (missing_value as Array).is_empty():
		return {"ok": false, "error": "A complete recovery baseline declares missing members."}
	if not record.has("excluded"):
		return {"ok": false, "error": "Recovery baseline has no dependency manifest."}
	var excluded_value: Variant = record.get("excluded", [])
	if not excluded_value is Array:
		return {"ok": false, "error": "Recovery baseline excluded list is malformed."}
	for name in (excluded_value as Array):
		if not name is String or String(name).is_empty():
			return {"ok": false, "error": "Recovery baseline excluded list is malformed."}
	var blob_dir := ""
	if sidecar:
		var blob_name := _as_string(record.get("blobDir", ""))
		if not valid_blob_dir_name(blob_name):
			return {"ok": false, "error": "Recovery baseline sidecar folder is unsafe or missing."}
		if artifact_dir.is_empty():
			return {"ok": false, "error": "Recovery baseline sidecar folder cannot be resolved without the artifact location."}
		blob_dir = artifact_dir.path_join(blob_name)
	var raw_value: Variant = record.get("members", null)
	if not raw_value is Dictionary or (raw_value as Dictionary).is_empty():
		return {"ok": false, "error": "Recovery baseline has no members."}
	var raw: Dictionary = raw_value
	var members := {}
	var missing_blobs := []
	var seen_lower := {}
	var total := 0
	var max_encoded := ((MAX_BASELINE_BYTES + 2) / 3) * 4 + 4
	for name_value in raw:
		if not name_value is String:
			return {"ok": false, "error": "Recovery baseline member name is malformed."}
		var name := String(name_value)
		if not _valid_member_name(name):
			return {"ok": false, "error": "Recovery baseline member name is unsafe or unsupported: " + name}
		var lower := name.to_lower()
		if seen_lower.has(lower):
			return {"ok": false, "error": "Recovery baseline has case-colliding members: " + name}
		seen_lower[lower] = true
		var entry_value: Variant = raw[name]
		if not entry_value is Dictionary:
			return {"ok": false, "error": "Recovery baseline member is malformed: " + name}
		var entry: Dictionary = entry_value
		var size := _as_int(entry.get("size", -1))
		if size <= 0 or size > cap:
			return {"ok": false, "error": "Recovery baseline member size is invalid: " + name}
		total += size
		if total > limit:
			return {"ok": false, "error": "Recovery baseline total exceeds its limit."}
		var digest := _as_string(entry.get("sha256", ""))
		if not _is_sha256(digest):
			return {"ok": false, "error": "Recovery baseline member digest is malformed: " + name}
		if sidecar:
			var blob_path := blob_dir.path_join(digest)
			var input := FileAccess.open(blob_path, FileAccess.READ)
			if input == null:
				missing_blobs.append(name)
				continue
			var length := input.get_length()
			if length != size:
				input.close()
				return {"ok": false, "error": "Recovery baseline member size disagrees: " + name}
			if length <= 0 or length > cap:
				input.close()
				return {"ok": false, "error": "Recovery baseline member size is invalid: " + name}
			var bytes := input.get_buffer(length)
			input.close()
			if sha256_bytes(bytes) != digest:
				return {"ok": false, "error": "Recovery baseline member is corrupt: " + name}
			members[name] = bytes
			continue
		var encoded := _as_string(entry.get("base64", ""))
		if encoded.is_empty() or encoded.length() % 4 != 0 or encoded.length() > max_encoded:
			return {"ok": false, "error": "Recovery baseline member payload is malformed: " + name}
		var bytes: PackedByteArray = Marshalls.base64_to_raw(encoded)
		if bytes.size() != size:
			return {"ok": false, "error": "Recovery baseline member size disagrees: " + name}
		if sha256_bytes(bytes) != digest:
			return {"ok": false, "error": "Recovery baseline member is corrupt: " + name}
		members[name] = bytes
	if not missing_blobs.is_empty():
		return {"ok": false, "error": "Recovery baseline blob is missing: " + ", ".join(missing_blobs), "missing": missing_blobs}
	if total != declared_total:
		return {"ok": false, "error": "Recovery baseline declared total disagrees with its members."}
	return {"ok": true, "error": "", "members": members}
