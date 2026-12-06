extends SceneTree
## Headless witness for conflict-safe recovery: local edit + external source
## change + recovery snapshot + reopen after the source changed.
##
## The recovery artifact now carries the immutable original bytes, so these cases
## prove independence from the live folder: external modification, deletion,
## artifact relocation, a corrupt baseline and a tampered edit journal. A partial
## artifact must still fall back to the observed-bytes contract and name itself
## partial instead of claiming a complete recovery.

const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Watch := preload("res://core/external_change.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")
const Graph := preload("res://nodes/height_graph.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)

func copy_file(from_path: String, to_path: String) -> void:
	var input := FileAccess.open(from_path, FileAccess.READ)
	var output := FileAccess.open(to_path, FileAccess.WRITE)
	output.store_buffer(input.get_buffer(input.get_length()))
	output.close()
	input.close()

func write_json(path: String, value: Variant) -> void:
	var handle := FileAccess.open(path, FileAccess.WRITE)
	handle.store_string(JSON.stringify(value, "", true, true))
	handle.close()


## A fixture that mutates the original manifest must reseal its identity so the
## loader reaches the manifest-specific refusal instead of stopping at the
## identity mismatch the mutation would otherwise create.
func reseal_identity(record: Dictionary) -> void:
	record["baselineIdentity"] = RecoveryState.baseline_identity(record["originalFiles"], record["baseline"])


func copy_tree(from_dir: String, to_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(to_dir)
	for name: String in DirAccess.get_files_at(from_dir):
		copy_file(from_dir.path_join(name), to_dir.path_join(name))
	for name: String in DirAccess.get_directories_at(from_dir):
		copy_tree(from_dir.path_join(name), to_dir.path_join(name))


## A valid TER v5 with a height layer and a color layer in every block. At the
## maximum native map size this is the largest editable member a supported map
## can carry, so the recovery baseline exercises the sidecar storage path.
func write_max_ter(path: String, origin: Vector2i, dims: Vector2i) -> bool:
	if dims.x % Terrain.BLOCK != 0 or dims.y % Terrain.BLOCK != 0:
		return false
	var columns := dims.x / Terrain.BLOCK
	var rows := dims.y / Terrain.BLOCK
	# flags + height layer + color layer + the eight scalar fallback bytes the
	# decoder expects for the remaining layers.
	var block_bytes := 1 + 256 * 4 + 256 * 3 + 8
	var bytes := PackedByteArray()
	bytes.resize(16 + columns * rows * block_bytes)
	bytes.encode_u32(0, 0x52524554)
	bytes.encode_u32(4, 5)
	bytes.encode_s16(8, origin.x)
	bytes.encode_s16(10, origin.y)
	bytes.encode_s16(12, origin.x + dims.x)
	bytes.encode_s16(14, origin.y + dims.y)
	var at := 16
	for block in columns * rows:
		bytes[at] = 3
		for sample in 256:
			var height := 100.0 + float((block + sample) % 97) * 0.25 + float(sample % 7) * 0.03125
			bytes.encode_float(at + 1 + sample * 4, height)
			var color_at := at + 1 + 1024 + sample * 3
			bytes[color_at] = (block + sample) & 255
			bytes[color_at + 1] = (sample * 7) & 255
			bytes[color_at + 2] = (block * 13) & 255
		at += block_bytes
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(bytes)
	output.close()
	return FileAccess.get_file_as_bytes(path).size() == bytes.size()

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass Brave BZN and an existing scratch directory.")
		quit(2)
		return
	var scratch: String = args[1]
	var folder := scratch.path_join("map")
	DirAccess.make_dir_recursive_absolute(folder)
	var source_dir: String = args[0].get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky", "dds", "des", "tga"] \
			and lower.get_basename() == "braveliltoaster":
			copy_file(source_dir.path_join(name), folder.path_join(name))
	var map_path := folder.path_join("braveliltoaster.bzn")
	var doc := Document.new()
	if not doc.open(map_path):
		printerr(doc.error)
		quit(1)
		return
	var original_files: Dictionary = doc.package.files.duplicate()
	var original_sha: String = String(doc.package.files.get("braveliltoaster.bzn", ""))
	var center := 512 + 512 * doc.package.terrain.dimensions.x
	var intended := doc.package.terrain.heights[center] + 5.0
	doc.set_height(center, intended)
	check(doc.edits.has(center), "local height edit is present before the conflict")
	var intended_state := doc.recovery_state_fingerprint()
	check(not intended_state.is_empty(), "the live document has a state fingerprint")

	# Case-insensitive Windows path identity: the same package opened through a
	# differently cased path resolves to the same on-disk members.
	var case_doc := Document.new()
	check(case_doc.open(folder.path_join("BRAVELILTOASTER.BZN")), "a differently cased package path opens: " + case_doc.error)
	check(case_doc.package.files == original_files, "a differently cased path keeps the on-disk member identity")
	check(case_doc.package.bzn_name == "braveliltoaster.bzn", "the resolved member keeps its on-disk casing")

	# External change: rewrite the BZN with one extra byte while keeping the path.
	var bytes := FileAccess.get_file_as_bytes(map_path)
	bytes.append(0x20)
	var handle := FileAccess.open(map_path, FileAccess.WRITE)
	handle.store_buffer(bytes)
	handle.close()
	check(FileAccess.get_sha256(map_path) != original_sha, "source BZN changed externally")

	var writer := Snapshots.new()
	var ordinary := scratch.path_join("ordinary.bzmag")
	check(not writer.save_project(doc, ordinary), "ordinary save refuses a changed source")
	check(String(writer.error).begins_with("Source changed"), "ordinary save names the source conflict")

	var watch := Watch.new()
	watch.watch(folder, doc.package.files, map_path)
	var observed := watch.verify_now()
	check(Array(observed["modified"]).has("braveliltoaster.bzn"), "mandatory verification sees the hidden external edit")
	var current_files := doc.package.files.duplicate()
	current_files["braveliltoaster.bzn"] = FileAccess.get_sha256(map_path)
	var recovery := folder.path_join("recovery-conflict.bzmag")
	check(writer.save_recovery_snapshot(doc, recovery, current_files), "a recovery snapshot is written and reopens: " + writer.error)

	var recovered := Document.new()
	check(recovered.open(recovery), recovered.error)
	check(recovered.package.terrain.heights[center] == intended, "recovery snapshot reopens with the local height edit")
	check(recovered.edits.has(center), "recovery snapshot preserves the edit journal")
	check(recovered.package.files["braveliltoaster.bzn"] == original_sha, "recovery identity is the original bytes, not the external rewrite")
	check(recovered.recovery_baseline == "embedded-baseline", "recovery loads from the embedded immutable baseline")
	check(recovered.recovery_state_fingerprint() == intended_state, "recovery reproduces the exact pre-conflict state")
	check(recovered.package.files == original_files, "recovery keeps the complete original member identity")
	var artifact_record: Variant = JSON.parse_string(FileAccess.get_file_as_bytes(recovery).get_string_from_utf8())
	check(artifact_record is Dictionary and bool(artifact_record.get("baseline", {}).get("complete", false)), "the artifact labels its baseline complete")
	check(artifact_record is Dictionary and String(artifact_record.get("observedFiles", {}).get("braveliltoaster.bzn", "")) == String(current_files["braveliltoaster.bzn"]), "the artifact records the externally changed source separately")
	check(artifact_record is Dictionary and String(artifact_record.get("stateFingerprint", "")) == intended_state, "the artifact records the state fingerprint")
	var complete_classification := RecoveryState.classify_artifact(artifact_record)
	var complete_kind := String(complete_classification.get("classification", ""))
	check(complete_kind == RecoveryState.CLASSIFICATION_COMPLETE_INDEPENDENT or complete_kind == RecoveryState.CLASSIFICATION_COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES, "a complete baseline is classified as a complete edit-state recovery")
	check(RecoveryState.guard_authorizes_discard(complete_kind), "a complete edit-state recovery may establish the reload guard")
	check(not RecoveryState.guard_authorizes_discard(RecoveryState.CLASSIFICATION_PARTIAL), "a partial recovery never authorizes discarding unsaved work")
	var bad_identity: Dictionary = artifact_record.duplicate(true)
	var identity_names: Array = bad_identity["originalFiles"].keys()
	bad_identity["originalFiles"][String(identity_names[0])] = "0".repeat(64)
	check(String(RecoveryState.classify_artifact(bad_identity).get("classification", "")) == RecoveryState.CLASSIFICATION_FAILED, "a baseline identity that disagrees with its contents is refused")
	var baseline_record: Dictionary = artifact_record["baseline"]
	check(bool(RecoveryState.decode_baseline(baseline_record).get("ok", false)), "the complete baseline passes strict decoding")
	var bad_schema: Dictionary = baseline_record.duplicate(true)
	bad_schema["schema"] = "bzmag.recovery-baseline/999"
	check(not bool(RecoveryState.decode_baseline(bad_schema).get("ok", true)), "an unsupported baseline schema is refused")
	var bad_complete: Dictionary = baseline_record.duplicate(true)
	bad_complete["complete"] = "true"
	check(not bool(RecoveryState.decode_baseline(bad_complete).get("ok", true)), "a non-boolean complete flag is refused")
	var bad_total: Dictionary = baseline_record.duplicate(true)
	bad_total["totalBytes"] = int(bad_total["totalBytes"]) + 1
	check(not bool(RecoveryState.decode_baseline(bad_total).get("ok", true)), "a declared total that disagrees with its members is refused")
	var bad_missing: Dictionary = baseline_record.duplicate(true)
	bad_missing["missing"] = ["braveliltoaster.ter"]
	check(not bool(RecoveryState.decode_baseline(bad_missing).get("ok", true)), "a complete baseline declaring missing members is refused")
	var baseline_names: Array = baseline_record["members"].keys()
	var baseline_victim := String(baseline_names[0])
	var bad_path: Dictionary = baseline_record.duplicate(true)
	bad_path["members"]["../" + baseline_victim] = bad_path["members"][baseline_victim]
	bad_path["members"].erase(baseline_victim)
	check(not bool(RecoveryState.decode_baseline(bad_path).get("ok", true)), "a baseline member with path traversal is refused")
	var bad_case: Dictionary = baseline_record.duplicate(true)
	bad_case["members"][baseline_victim.to_upper()] = bad_case["members"][baseline_victim].duplicate(true)
	check(not bool(RecoveryState.decode_baseline(bad_case).get("ok", true)), "case-colliding baseline members are refused")
	var bad_member_size: Dictionary = baseline_record.duplicate(true)
	bad_member_size["members"][baseline_victim]["size"] = RecoveryState.MAX_BASELINE_BYTES + 1
	check(not bool(RecoveryState.decode_baseline(bad_member_size).get("ok", true)), "an oversized baseline member is refused before allocation")

	# An uncommitted Node Graph draft is part of the editor state: saving without
	# it would authorize a reload that silently drops the user's graph work.
	var draft_layer := Graph.layer()
	draft_layer["seed"] = 424242.0
	var studio_draft := {
		"revision": 4,
		"working": [draft_layer],
		"workingUids": [77],
		"baseLayers": doc.layers.duplicate(true),
		"baseUids": doc.layer_uids.duplicate(),
		"baseLayerRevision": doc.layer_stack_revision,
		"selected": 0,
	}
	var draft_state := doc.recovery_state_fingerprint(studio_draft)
	check(draft_state != intended_state, "a draft-only editor state has a different fingerprint")
	var draft_recovery := folder.path_join("recovery-draft.bzmag")
	check(writer.save_recovery_snapshot(doc, draft_recovery, current_files, studio_draft), "a draft-bearing recovery snapshot is written: " + writer.error)
	var draft_read := Document.new()
	check(draft_read.open(draft_recovery), draft_read.error)
	check(not draft_read.recovered_studio_draft.is_empty(), "the reopened artifact exposes the embedded studio draft")
	check(int(draft_read.recovered_studio_draft.get("revision", 0)) == 4, "the embedded draft keeps its revision")
	var draft_working: Array = Array(draft_read.recovered_studio_draft.get("working", []))
	check(draft_working.size() == 1 and is_equal_approx(float(draft_working[0].get("seed", 0.0)), 424242.0), "the embedded draft keeps its graph parameters")
	check(draft_read.recovery_state_fingerprint(draft_read.recovered_studio_draft) == draft_state, "the reopened artifact reproduces the complete editor state")
	var draft_tampered_record: Variant = JSON.parse_string(FileAccess.get_file_as_string(draft_recovery))
	check(draft_tampered_record is Dictionary, "the draft artifact parses for tamper injection")
	var draft_tampered: Dictionary = (draft_tampered_record as Dictionary).duplicate(true)
	var draft_tampered_working: Array = Array(draft_tampered["studioDraft"]["working"])
	draft_tampered_working[0]["seed"] = 99999.0
	draft_tampered["studioDraft"]["working"] = draft_tampered_working
	var draft_tampered_path := folder.path_join("recovery-draft-tampered.bzmag")
	write_json(draft_tampered_path, draft_tampered)
	var draft_tampered_read := Document.new()
	check(not draft_tampered_read.open(draft_tampered_path), "a tampered studio draft is refused")
	check(draft_tampered_read.error.contains("fingerprint") or draft_tampered_read.error.contains("editor state"), "the refusal names the fingerprint mismatch: " + draft_tampered_read.error)

	# B1/B2: recorded original identities must be safe and must account for the
	# embedded baseline manifest before any name reaches package.files.
	var manifest_record: Dictionary = (artifact_record as Dictionary).duplicate(true)
	var manifest_names: Array = (manifest_record["originalFiles"] as Dictionary).keys()
	var manifest_victim := "braveliltoaster.bzn"
	if not (manifest_record["originalFiles"] as Dictionary).has(manifest_victim):
		manifest_victim = String(manifest_names[0])
	var unsafe_original: Dictionary = manifest_record.duplicate(true)
	unsafe_original["originalFiles"]["../escape.bzn"] = "0".repeat(64)
	reseal_identity(unsafe_original)
	var unsafe_original_path := folder.path_join("recovery-unsafe-original.bzmag")
	write_json(unsafe_original_path, unsafe_original)
	var unsafe_original_read := Document.new()
	check(not unsafe_original_read.open(unsafe_original_path), "an unsafe original member name is refused")
	check(unsafe_original_read.error.contains("unsafe") or unsafe_original_read.error.contains("unsupported"), "the refusal names the unsafe original member: " + unsafe_original_read.error)
	var colliding_original: Dictionary = manifest_record.duplicate(true)
	colliding_original["originalFiles"][manifest_victim.to_upper()] = String(colliding_original["originalFiles"][manifest_victim])
	reseal_identity(colliding_original)
	var colliding_original_path := folder.path_join("recovery-colliding-original.bzmag")
	write_json(colliding_original_path, colliding_original)
	var colliding_original_read := Document.new()
	check(not colliding_original_read.open(colliding_original_path), "case-colliding original members are refused")
	check(colliding_original_read.error.contains("collide"), "the refusal names the case collision: " + colliding_original_read.error)
	var missing_original: Dictionary = manifest_record.duplicate(true)
	(missing_original["originalFiles"] as Dictionary).erase(manifest_victim)
	reseal_identity(missing_original)
	var missing_original_path := folder.path_join("recovery-missing-original.bzmag")
	write_json(missing_original_path, missing_original)
	var missing_original_read := Document.new()
	check(not missing_original_read.open(missing_original_path), "a baseline member absent from the original identities is refused")
	var external_member: Dictionary = manifest_record.duplicate(true)
	var embedded_names: Array = (external_member["baseline"]["members"] as Dictionary).keys()
	var embedded_victim := String(embedded_names[0])
	var embedded_entry: Dictionary = external_member["baseline"]["members"][embedded_victim]
	(external_member["baseline"]["members"] as Dictionary).erase(embedded_victim)
	var excluded_list: Array = Array(external_member["baseline"]["excluded"])
	excluded_list.append(embedded_victim)
	external_member["baseline"]["excluded"] = excluded_list
	external_member["baseline"]["totalBytes"] = int(external_member["baseline"]["totalBytes"]) - int(embedded_entry["size"])
	reseal_identity(external_member)
	var external_member_path := folder.path_join("recovery-external-editable.bzmag")
	write_json(external_member_path, external_member)
	var external_member_read := Document.new()
	check(not external_member_read.open(external_member_path), "an editable member declared external is refused")
	check(external_member_read.error.contains("external dependency"), "the refusal names the reclassification: " + external_member_read.error)

	# External deletion: the artifact must not depend on the live members at all.
	for name: String in DirAccess.get_files_at(folder):
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			DirAccess.remove_absolute(folder.path_join(name))
	check(not FileAccess.file_exists(map_path), "the external source is gone")
	var after_delete := Document.new()
	check(after_delete.open(recovery), after_delete.error)
	check(after_delete.package.terrain.heights[center] == intended, "recovery after external deletion keeps the local edit")
	check(after_delete.recovery_baseline == "embedded-baseline", "deletion recovery still uses the embedded baseline")
	check(after_delete.recovery_state_fingerprint() == intended_state, "deletion recovery reproduces the state")
	check(after_delete.package.missing_external_dependencies().is_empty(), "the recovered document still resolves its external companions")
	var export_writer := Snapshots.new()
	var export_after_delete := scratch.path_join("export-after-source-delete")
	check(export_writer.export_native(after_delete, export_after_delete), "a recovered map exports with embedded editable bytes: " + export_writer.error)
	check(FileAccess.file_exists(export_after_delete.path_join("braveliltoaster.bzn")), "the recovered export contains the native BZN")
	var external_dependency := ""
	for name: String in after_delete.package.files:
		if not after_delete.package.has_embedded_member(name):
			external_dependency = name
			break
	check(external_dependency != "", "the fixture has an external companion to test")
	DirAccess.remove_absolute(folder.path_join(external_dependency))
	var blocked_writer := Snapshots.new()
	var blocked_export := scratch.path_join("export-after-external-delete")
	check(not blocked_writer.export_native(after_delete, blocked_export), "an export refuses when a required external companion is gone")
	check(String(blocked_writer.error).contains("external package member"), "the refusal names the missing external package member")

	# Artifact relocation: a self-contained bundle must not depend on its folder.
	var moved_folder := scratch.path_join("elsewhere")
	DirAccess.make_dir_recursive_absolute(moved_folder)
	var moved := moved_folder.path_join("recovery-moved.bzmag")
	copy_file(recovery, moved)
	var after_move := Document.new()
	check(after_move.open(moved), after_move.error)
	check(after_move.package.terrain.heights[center] == intended, "a relocated artifact still recovers the local edit")

	# Corrupt baseline: one flipped member byte refuses the whole artifact.
	var corrupt := moved_folder.path_join("recovery-corrupt.bzmag")
	var corrupt_record: Dictionary = artifact_record.duplicate(true)
	var member_names: Array = corrupt_record["baseline"]["members"].keys()
	check(not member_names.is_empty(), "the artifact has baseline members")
	var victim := String(member_names[0])
	var victim_b64 := String(corrupt_record["baseline"]["members"][victim]["base64"])
	corrupt_record["baseline"]["members"][victim]["base64"] = victim_b64.substr(0, max(0, victim_b64.length() - 4)) + "AAAA"
	write_json(corrupt, corrupt_record)
	var corrupt_doc := Document.new()
	check(not corrupt_doc.open(corrupt), "a corrupt baseline refuses to open")
	check(String(corrupt_doc.error).contains("corrupt"), "the refusal names the corrupt baseline")

	# Tampered edit journal: the state fingerprint no longer matches.
	var tampered := moved_folder.path_join("recovery-tampered.bzmag")
	var tampered_record: Dictionary = artifact_record.duplicate(true)
	var edit_keys: Array = tampered_record["edits"].keys()
	check(not edit_keys.is_empty(), "the artifact has a non-empty edit journal")
	tampered_record["edits"][String(edit_keys[0])] = float(tampered_record["edits"][String(edit_keys[0])]) + 21.0
	write_json(tampered, tampered_record)
	var tampered_doc := Document.new()
	check(not tampered_doc.open(tampered), "a tampered edit journal refuses to open")
	check(String(tampered_doc.error).contains("fingerprint"), "the refusal names the state fingerprint")

	# Partial baseline: no embedded bytes, so the legacy observed-bytes contract
	# applies and the artifact must say it is partial instead of claiming more.
	var live_folder := scratch.path_join("live")
	DirAccess.make_dir_recursive_absolute(live_folder)
	for name: String in DirAccess.get_files_at(source_dir):
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter"] and name.get_basename() == "braveliltoaster":
			copy_file(source_dir.path_join(name), live_folder.path_join(name))
	var live_map := live_folder.path_join("braveliltoaster.bzn")
	var live_doc := Document.new()
	check(live_doc.open(live_map), live_doc.error)
	var live_center := 512 + 512 * live_doc.package.terrain.dimensions.x
	var live_intended := live_doc.package.terrain.heights[live_center] + 2.0
	live_doc.set_height(live_center, live_intended)
	# The observed-bytes contract is only meaningful when the live source changed.
	var live_bytes := FileAccess.get_file_as_bytes(live_map)
	live_bytes.append(0x20)
	var live_handle := FileAccess.open(live_map, FileAccess.WRITE)
	live_handle.store_buffer(live_bytes)
	live_handle.close()
	var live_observed := live_doc.package.files.duplicate()
	live_observed["braveliltoaster.bzn"] = FileAccess.get_sha256(live_map)
	var partial_writer := Snapshots.new()
	var partial_path := scratch.path_join("recovery-partial.bzmag")
	check(partial_writer.save_recovery_snapshot(live_doc, partial_path, live_observed), "the partial fixture artifact is written: " + partial_writer.error)
	var partial_record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(partial_path))
	# Strip the baseline and its classification the way an artifact from an older
	# build would look: no baseline bytes and no declared outcome fields.
	partial_record.erase("recoveryClassification")
	partial_record.erase("recoveryReason")
	partial_record.erase("recoveryDependencies")
	partial_record.erase("baselineIdentity")
	partial_record["baseline"] = {
		"schema": "bzmag.recovery-baseline/1",
		"complete": false,
		"reason": "synthetic partial baseline",
		"members": {},
		"missing": ["braveliltoaster.ter"],
		"excluded": [],
	}
	write_json(partial_path, partial_record)
	var partial_classification := RecoveryState.classify_artifact(partial_record)
	check(String(partial_classification.get("classification", "")) == RecoveryState.CLASSIFICATION_PARTIAL, "a partial baseline is classified PARTIAL")
	check(not RecoveryState.guard_authorizes_discard(String(partial_classification.get("classification", ""))), "a PARTIAL artifact cannot establish the reload guard")
	var partial_doc := Document.new()
	check(partial_doc.open(partial_path), partial_doc.error)
	check(partial_doc.recovery_baseline == "observed-fallback", "a partial artifact reports itself as an observed fallback")
	check(partial_doc.package.terrain.heights[live_center] == live_intended, "the partial fallback still restores the edit")
	# A second external modification must now refuse, because the fallback has no baseline.
	var second_bytes := FileAccess.get_file_as_bytes(live_map)
	second_bytes.append(0x20)
	var second_handle := FileAccess.open(live_map, FileAccess.WRITE)
	second_handle.store_buffer(second_bytes)
	second_handle.close()
	var stale_doc := Document.new()
	check(not stale_doc.open(partial_path), "a partial artifact refuses a further external change")

	# C1: a maximum-size native map carries a baseline above the embedded limit.
	# The immutable bytes must publish as content-addressed sidecar blobs that
	# survive source loss and relocation, and never claim completeness when a
	# blob is missing or corrupt.
	var side_root := scratch.path_join("sidecar")
	DirAccess.make_dir_recursive_absolute(side_root)
	var flat := Snapshots.new()
	check(flat.create_native_flat_map(source_dir.path_join("braveliltoaster.bzn"), side_root.path_join("big-map"), 4096),
		"a 4096 m native map is created: " + flat.error)
	for name: String in DirAccess.get_files_at(source_dir):
		if name.get_basename().to_lower() == "braveliltoaster" and name.get_extension().to_lower() in ["dds", "des", "tga"]:
			copy_file(source_dir.path_join(name), side_root.path_join("big-map").path_join(name))
	var big_map := side_root.path_join("big-map/braveliltoaster.bzn")
	var big_ter_path := side_root.path_join("big-map/braveliltoaster.ter")
	var flat_ter := Terrain.new()
	check(flat_ter.decode(FileAccess.get_file_as_bytes(big_ter_path)), "the generated terrain decodes: " + flat_ter.error)
	check(write_max_ter(big_ter_path, flat_ter.origin, flat_ter.dimensions), "the terrain grows to the maximum layered native size")
	var big_doc := Document.new()
	check(big_doc.open(big_map), "the maximum-size native map opens: " + big_doc.error)
	var baseline_bytes := 0
	for member: String in big_doc.package.original_members:
		baseline_bytes += (big_doc.package.original_members[member] as PackedByteArray).size()
	check(baseline_bytes > RecoveryState.EMBEDDED_BASELINE_LIMIT, "the fixture baseline exceeds the embedded limit (%d bytes)" % baseline_bytes)
	var big_center := (big_doc.package.terrain.dimensions.x * big_doc.package.terrain.dimensions.y) / 2 + 37
	var big_intended := big_doc.package.terrain.heights[big_center] + 4.0
	big_doc.set_height(big_center, big_intended)
	var big_state := big_doc.recovery_state_fingerprint()
	var big_bzn_bytes := FileAccess.get_file_as_bytes(big_map)
	big_bzn_bytes.append(0x20)
	var big_handle := FileAccess.open(big_map, FileAccess.WRITE)
	big_handle.store_buffer(big_bzn_bytes)
	big_handle.close()
	var big_observed := big_doc.package.files.duplicate()
	big_observed["braveliltoaster.bzn"] = FileAccess.get_sha256(big_map)
	var big_writer := Snapshots.new()
	var big_recovery := side_root.path_join("recovery-big.bzmag")
	var started := Time.get_ticks_msec()
	check(big_writer.save_recovery_snapshot(big_doc, big_recovery, big_observed), "the large recovery snapshot is written: " + big_writer.error)
	var elapsed := Time.get_ticks_msec() - started
	var big_record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(big_recovery))
	var big_baseline: Dictionary = big_record.get("baseline", {})
	check(String(big_baseline.get("storage", "")) == "sidecar", "the large baseline is stored in sidecar blobs")
	check(String(big_baseline.get("schema", "")) == RecoveryState.BASELINE_SCHEMA_SIDECAR, "the large baseline declares the sidecar schema")
	var artifact_bytes := FileAccess.get_file_as_bytes(big_recovery).size()
	check(artifact_bytes < 2 * 1024 * 1024, "the sidecar artifact stays small (%d bytes)" % artifact_bytes)
	var big_blob_dir := side_root.path_join("recovery-big.bzmag.blobs")
	check(DirAccess.dir_exists_absolute(big_blob_dir), "the sidecar blob folder is published next to the artifact")
	var blob_names := DirAccess.get_files_at(big_blob_dir)
	check(blob_names.size() == (big_baseline.get("members", {}) as Dictionary).size(), "every baseline member has one content-addressed blob")
	var big_read := Document.new()
	check(big_read.open(big_recovery), "the sidecar recovery reopens: " + big_read.error)
	check(big_read.recovery_baseline == "sidecar-baseline", "the reader names the sidecar baseline route")
	check(big_read.package.terrain.heights[big_center] == big_intended, "the sidecar recovery keeps the local height edit")
	check(big_read.recovery_state_fingerprint() == big_state, "the sidecar recovery reproduces the exact editor state")
	for name: String in DirAccess.get_files_at(side_root.path_join("big-map")):
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter", "wat", "sky"]:
			DirAccess.remove_absolute(side_root.path_join("big-map").path_join(name))
	var big_after_delete := Document.new()
	check(big_after_delete.open(big_recovery), "the sidecar recovery reopens after source deletion: " + big_after_delete.error)
	check(big_after_delete.package.terrain.heights[big_center] == big_intended, "deleted-source sidecar recovery keeps the edit")
	var big_export := Snapshots.new()
	var big_export_dir := side_root.path_join("export-big")
	check(big_export.export_native(big_after_delete, big_export_dir), "the sidecar recovery exports natively: " + big_export.error)
	check(FileAccess.file_exists(big_export_dir.path_join("braveliltoaster.ter")), "the native export contains the embedded terrain")
	var moved_big_dir := side_root.path_join("moved")
	DirAccess.make_dir_recursive_absolute(moved_big_dir)
	copy_file(big_recovery, moved_big_dir.path_join("recovery-big.bzmag"))
	copy_tree(big_blob_dir, moved_big_dir.path_join("recovery-big.bzmag.blobs"))
	var big_moved := Document.new()
	check(big_moved.open(moved_big_dir.path_join("recovery-big.bzmag")), "a relocated artifact and blob folder reopen: " + big_moved.error)
	var missing_dir := side_root.path_join("missing")
	DirAccess.make_dir_recursive_absolute(missing_dir)
	copy_file(big_recovery, missing_dir.path_join("recovery-big.bzmag"))
	copy_tree(big_blob_dir, missing_dir.path_join("recovery-big.bzmag.blobs"))
	var missing_victim := String(blob_names[0])
	DirAccess.remove_absolute(missing_dir.path_join("recovery-big.bzmag.blobs").path_join(missing_victim))
	var missing_read := Document.new()
	check(not missing_read.open(missing_dir.path_join("recovery-big.bzmag")), "a missing sidecar blob refuses the recovery")
	check(missing_read.error.contains("missing"), "the refusal names the missing blob: " + missing_read.error)
	var missing_record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(missing_dir.path_join("recovery-big.bzmag")))
	var missing_class := RecoveryState.classify_artifact(missing_record, missing_dir)
	check(String(missing_class.get("classification", "")) == RecoveryState.CLASSIFICATION_PARTIAL, "a missing blob classifies PARTIAL")
	check(not RecoveryState.guard_authorizes_discard(String(missing_class.get("classification", ""))), "a missing blob never authorizes discarding unsaved work")
	var corrupt_dir := side_root.path_join("corrupt")
	DirAccess.make_dir_recursive_absolute(corrupt_dir)
	copy_file(big_recovery, corrupt_dir.path_join("recovery-big.bzmag"))
	copy_tree(big_blob_dir, corrupt_dir.path_join("recovery-big.bzmag.blobs"))
	var corrupt_blob_path := corrupt_dir.path_join("recovery-big.bzmag.blobs").path_join(missing_victim)
	var corrupt_blob := FileAccess.get_file_as_bytes(corrupt_blob_path)
	corrupt_blob[0] = corrupt_blob[0] ^ 1
	var corrupt_out := FileAccess.open(corrupt_blob_path, FileAccess.WRITE)
	corrupt_out.store_buffer(corrupt_blob)
	corrupt_out.close()
	var corrupt_read := Document.new()
	check(not corrupt_read.open(corrupt_dir.path_join("recovery-big.bzmag")), "a corrupt sidecar blob refuses the recovery")
	check(corrupt_read.error.contains("corrupt"), "the refusal names the corrupt blob: " + corrupt_read.error)
	var big_corrupt_record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(corrupt_dir.path_join("recovery-big.bzmag")))
	check(String(RecoveryState.classify_artifact(big_corrupt_record, corrupt_dir).get("classification", "")) == RecoveryState.CLASSIFICATION_FAILED, "a corrupt blob classifies FAILED")
	var collision_dir := side_root.path_join("collision")
	DirAccess.make_dir_recursive_absolute(collision_dir)
	DirAccess.make_dir_recursive_absolute(collision_dir.path_join("recovery-collision.bzmag.blobs"))
	var collision_writer := Snapshots.new()
	check(not collision_writer.save_recovery_snapshot(big_doc, collision_dir.path_join("recovery-collision.bzmag"), big_observed), "a pre-existing blob folder refuses the snapshot")
	check(not FileAccess.file_exists(collision_dir.path_join("recovery-collision.bzmag")), "a refused sidecar snapshot publishes no artifact")
	# An interrupted publication between blob and artifact rename leaves exactly
	# the manifest this attempt needs. It is adopted byte-for-byte, not deleted.
	var orphan_dir := side_root.path_join("orphan")
	DirAccess.make_dir_recursive_absolute(orphan_dir)
	copy_tree(big_blob_dir, orphan_dir.path_join("recovery-orphan.bzmag.blobs"))
	var orphan_writer := Snapshots.new()
	var orphan_path := orphan_dir.path_join("recovery-orphan.bzmag")
	check(orphan_writer.save_recovery_snapshot(big_doc, orphan_path, big_observed), "an interrupted matching sidecar is adopted: " + orphan_writer.error)
	var orphan_read := Document.new()
	check(orphan_read.open(orphan_path), "the adopted-sidecar recovery reopens: " + orphan_read.error)
	check(orphan_read.recovery_state_fingerprint() == big_state, "the adopted sidecar reproduces the exact editor state")
	check(DirAccess.dir_exists_absolute(orphan_dir.path_join("recovery-orphan.bzmag.blobs")), "the adopted blob folder is kept")
	# A folder whose bytes differ is never adopted or removed.
	var mismatched_dir := side_root.path_join("mismatched")
	DirAccess.make_dir_recursive_absolute(mismatched_dir)
	copy_tree(big_blob_dir, mismatched_dir.path_join("recovery-mismatch.bzmag.blobs"))
	var mismatched_blob_path := mismatched_dir.path_join("recovery-mismatch.bzmag.blobs").path_join(String(blob_names[0]))
	var mismatched_blob := FileAccess.get_file_as_bytes(mismatched_blob_path)
	mismatched_blob[0] = mismatched_blob[0] ^ 1
	var mismatched_out := FileAccess.open(mismatched_blob_path, FileAccess.WRITE)
	mismatched_out.store_buffer(mismatched_blob)
	mismatched_out.close()
	var mismatched_writer := Snapshots.new()
	check(not mismatched_writer.save_recovery_snapshot(big_doc, mismatched_dir.path_join("recovery-mismatch.bzmag"), big_observed), "a mismatched blob folder refuses the snapshot")
	check(String(mismatched_writer.error).contains("does not match"), "the mismatch refusal is explicit: " + mismatched_writer.error)
	check(not FileAccess.file_exists(mismatched_dir.path_join("recovery-mismatch.bzmag")), "a mismatched sidecar publishes no artifact")
	print("sidecar artifact_bytes=", artifact_bytes, " blobs=", blob_names.size(), " baseline_bytes=", baseline_bytes, " save_ms=", elapsed)

	# --- Physical containment for owned recovery tree removal ----------------
	var contain_root := scratch.path_join("contain-root")
	var contain_outside := scratch.path_join("contain-outside")
	DirAccess.make_dir_recursive_absolute(contain_root.path_join("nested"))
	DirAccess.make_dir_recursive_absolute(contain_outside)
	write_json(contain_outside.path_join("sentinel.json"), {"keep": true})
	var containment := Snapshots.new()
	containment.remove_tree(contain_outside, contain_root)
	check(DirAccess.dir_exists_absolute(contain_outside) and FileAccess.file_exists(contain_outside.path_join("sentinel.json")),
		"containment: a path outside the owning root is refused")
	var junction := contain_root.path_join("outside-link")
	var junction_rc := OS.execute("cmd.exe", ["/c", "mklink", "/J", junction.replace("/", "\\"), contain_outside.replace("/", "\\")])
	check(junction_rc == 0 and Snapshots.is_link_path(junction), "containment: a junction fixture exists")
	if junction_rc == 0 and Snapshots.is_link_path(junction):
		containment.remove_tree(contain_root, contain_root)
		check(not DirAccess.dir_exists_absolute(contain_root), "containment: the owned tree and its junction entry are removed")
		check(DirAccess.dir_exists_absolute(contain_outside) and FileAccess.file_exists(contain_outside.path_join("sentinel.json")),
			"containment: the junction target survives removal of the link")
	var lock_parent := scratch.path_join("lock-contain")
	DirAccess.make_dir_recursive_absolute(lock_parent)
	var lock_target := lock_parent.path_join("project.bzmag")
	var lock_path := Snapshots.target_lock_path(lock_target)
	var lock_rc := OS.execute("cmd.exe", ["/c", "mklink", "/J", lock_path.replace("/", "\\"), contain_outside.replace("/", "\\")])
	check(lock_rc == 0 and Snapshots.is_link_path(lock_path), "containment: a substituted lock junction exists")
	if lock_rc == 0 and Snapshots.is_link_path(lock_path):
		check(containment._acquire_target_lock(lock_target).is_empty(), "containment: a reparse-point lock path refuses acquisition")
		check(FileAccess.file_exists(contain_outside.path_join("sentinel.json")), "containment: the substituted lock target is untouched")
		containment.remove_tree(lock_path, lock_parent)
		check(not DirAccess.dir_exists_absolute(lock_path) and DirAccess.dir_exists_absolute(contain_outside),
			"containment: the substituted lock is removed as a link only")

	# Physical containment is not lexical membership: a reparse point on an
	# intermediate component, a parent that cannot be opened, and a directory
	# substituted after validation are all refused instead of traversed.
	var phys_root := scratch.path_join("phys-root")
	var phys_outside := scratch.path_join("phys-outside")
	DirAccess.make_dir_recursive_absolute(phys_root)
	DirAccess.make_dir_recursive_absolute(phys_outside)
	write_json(phys_outside.path_join("sentinel.json"), {"keep": true})
	var inner_junction := phys_root.path_join("bridge")
	var inner_rc := OS.execute("cmd.exe", ["/c", "mklink", "/J", inner_junction.replace("/", "\\"), phys_outside.replace("/", "\\")])
	check(inner_rc == 0 and Snapshots._entry_state(inner_junction) == Snapshots.EntryState.ENTRY_LINK,
		"physical: an intermediate junction fixture exists")
	if inner_rc == 0:
		check(Snapshots._physical_entry_state(inner_junction.path_join("sentinel.json"), phys_root) == Snapshots.EntryState.ENTRY_UNCERTAIN,
			"physical: a path through an intermediate junction is uncertain")
		containment.remove_tree(inner_junction.path_join("sentinel.json"), phys_root)
		check(FileAccess.file_exists(phys_outside.path_join("sentinel.json")),
			"physical: removal through an intermediate junction is refused")
		containment.remove_tree(inner_junction, phys_root)
		check(not DirAccess.dir_exists_absolute(inner_junction) and FileAccess.file_exists(phys_outside.path_join("sentinel.json")),
			"physical: the intermediate junction is removed as the link entry only")
	var plain_blocker := phys_root.path_join("plain.txt")
	var blocker_handle := FileAccess.open(plain_blocker, FileAccess.WRITE)
	blocker_handle.store_string("x")
	blocker_handle.close()
	var blocked_path := plain_blocker.path_join("child")
	check(Snapshots._physical_entry_state(blocked_path, phys_root) == Snapshots.EntryState.ENTRY_UNCERTAIN,
		"physical: a path whose parent is a file is uncertain")
	containment.remove_tree(blocked_path, phys_root)
	check(FileAccess.file_exists(plain_blocker), "physical: an uncertain parent path is never removed")
	var swapped := phys_root.path_join("swapped")
	DirAccess.make_dir_recursive_absolute(swapped)
	check(Snapshots._entry_state(swapped) == Snapshots.EntryState.ENTRY_PLAIN,
		"physical: a plain directory is validated as plain")
	var parked := phys_root.path_join("swapped-old")
	DirAccess.rename_absolute(swapped, parked)
	var swap_rc := OS.execute("cmd.exe", ["/c", "mklink", "/J", swapped.replace("/", "\\"), phys_outside.replace("/", "\\")])
	check(swap_rc == 0 and Snapshots._entry_state(swapped) == Snapshots.EntryState.ENTRY_LINK,
		"physical: the validated directory is substituted with a junction")
	if swap_rc == 0:
		containment.remove_tree(swapped, phys_root)
		check(FileAccess.file_exists(phys_outside.path_join("sentinel.json")),
			"physical: a substitution after validation is not traversed")
		containment.remove_tree(parked, phys_root)
	var nested_root := scratch.path_join("nested-root")
	DirAccess.make_dir_recursive_absolute(nested_root.path_join("unexpected/deep"))
	var nested_rc := OS.execute("cmd.exe", ["/c", "mklink", "/J", nested_root.path_join("unexpected/escape").replace("/", "\\"), phys_outside.replace("/", "\\")])
	check(nested_rc == 0, "physical: a nested junction fixture exists")
	if nested_rc == 0:
		containment.remove_tree(nested_root, nested_root)
		check(not DirAccess.dir_exists_absolute(nested_root),
			"physical: nested unexpected directories are removed under the owning root")
		check(FileAccess.file_exists(phys_outside.path_join("sentinel.json")),
			"physical: a nested junction never exposes its target")
	var hard_root := scratch.path_join("hard-root")
	DirAccess.make_dir_recursive_absolute(hard_root)
	var hard_rc := OS.execute("cmd.exe", ["/c", "mklink", "/H", hard_root.path_join("blob.bin").replace("/", "\\"), phys_outside.path_join("sentinel.json").replace("/", "\\")])
	check(hard_rc == 0, "physical: a hardlinked blob fixture exists")
	if hard_rc == 0:
		containment.remove_tree(hard_root, hard_root)
		check(not DirAccess.dir_exists_absolute(hard_root), "physical: the hardlinked blob entry is removed")
		check(FileAccess.file_exists(phys_outside.path_join("sentinel.json")),
			"physical: removing a hardlinked blob keeps the original name and bytes")
	var file_link_root := scratch.path_join("file-link-root")
	DirAccess.make_dir_recursive_absolute(file_link_root)
	var file_link_rc := OS.execute("cmd.exe", ["/c", "mklink", file_link_root.path_join("blob.bin").replace("/", "\\"), phys_outside.path_join("sentinel.json").replace("/", "\\")])
	if file_link_rc == 0:
		containment.remove_tree(file_link_root, file_link_root)
		check(not DirAccess.dir_exists_absolute(file_link_root) and not FileAccess.file_exists(file_link_root.path_join("blob.bin")),
			"physical: a reparse-point blob is removed as the link entry")
		check(FileAccess.file_exists(phys_outside.path_join("sentinel.json")),
			"physical: the reparse-point blob target survives")
	else:
		print("SKIP physical: the filesystem refused a file symlink fixture")
	check(Snapshots._within_tree(phys_root.to_upper(), phys_root),
		"physical: Windows case aliases of one root count as the same tree")
	check(not Snapshots._within_tree(phys_root + "x", phys_root),
		"physical: a sibling prefix is outside the owning root")
	check(not Snapshots._safe_tree_entry("CON") and not Snapshots._safe_tree_entry("con.txt") and not Snapshots._safe_tree_entry("COM1") \
		and not Snapshots._safe_tree_entry("trail ") and not Snapshots._safe_tree_entry("trail.") \
		and not Snapshots._safe_tree_entry("..") and not Snapshots._safe_tree_entry("a/b"),
		"containment: device-resolving, trailing, traversal and dot names are refused")
	check(Snapshots._safe_tree_entry("normal.bin") and Snapshots._safe_tree_entry("braveliltoaster.ter"),
		"containment: ordinary member names remain removable")
	check(Snapshots._within_tree(contain_root.path_join("a/b"), contain_root) and not Snapshots._within_tree(contain_root + "x", contain_root),
		"containment: canonical root membership rejects a sibling prefix")
	var weird_root := scratch.path_join("weird-root")
	DirAccess.make_dir_recursive_absolute(weird_root)
	var weird_path := weird_root.path_join("trail. ")
	var weird_ext := "\\\\?\\" + weird_path.replace("/", "\\")
	var weird_handle := FileAccess.open(weird_ext, FileAccess.WRITE)
	if weird_handle != null:
		weird_handle.store_string("x")
		weird_handle.close()
		check(FileAccess.file_exists(weird_ext), "containment: a trailing-dot fixture exists")
		containment.remove_tree(weird_root, weird_root)
		check(FileAccess.file_exists(weird_ext), "containment: a trailing-dot entry is refused instead of normalized")
		DirAccess.remove_absolute(weird_ext)
		if FileAccess.file_exists(weird_ext):
			OS.execute("powershell.exe", ["-NoProfile", "-Command", "Remove-Item -LiteralPath '" + weird_ext.replace("'", "''") + "' -Force"])
		DirAccess.remove_absolute(weird_root)
	else:
		print("SKIP containment: the filesystem refused a trailing-dot fixture")

	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
