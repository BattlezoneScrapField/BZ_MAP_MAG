extends SceneTree
## T-116 witness: unified recovery classification, Graph Studio draft recovery
## and the coherent package-observation contract.
##
## The writer, the artifact classifier and the loader must agree on the same
## classification; a fingerprint-verified artifact must recover its uncommitted
## Graph Studio draft without the original draft or source folder as read-back;
## a legacy artifact without a fingerprint must not trust its draft; and a
## package member changed after the observed open must be refused at use time.

const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass the Brave BZN fixture and an existing scratch directory.")
		quit(2)
		return
	var brave := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	run_validation(brave, scratch)
	run_coherent_observation(brave, scratch)
	run_inter_read_mutation(brave, scratch)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func run_validation(brave: String, scratch: String) -> void:
	var document := Document.new()
	check(document.open(brave), "the validation fixture opens: " + document.error)
	if document.package == null:
		return
	var dims: Vector2i = document.package.terrain.dimensions
	var index := (dims.x * dims.y) / 2
	document.set_height(index, document.package.terrain.heights[index] + 2.0)
	var draft := {"schema": "bzmag.node-draft/1", "nodes": [{"id": 1, "type": "height"}], "links": []}
	var draft_roundtrip: Dictionary = JSON.parse_string(JSON.stringify(draft, "", true, true))
	var observed: Dictionary = document.package.files.duplicate()
	var writer := Snapshots.new()
	var artifact := scratch.path_join("recovery-t116.bzmag")
	check(writer.save_recovery_snapshot(document, artifact, observed, draft_roundtrip), "the recovery artifact saves: " + writer.error)
	var artifact_text := FileAccess.get_file_as_string(artifact)
	var record: Variant = JSON.parse_string(artifact_text)
	check(record is Dictionary, "the recovery artifact parses as JSON")
	if not record is Dictionary:
		return
	var artifact_classification := RecoveryState.classify_artifact(record, artifact.get_base_dir())
	var artifact_kind := String(artifact_classification.get("classification", ""))
	check(artifact_kind == String(writer.recovery_classification), "the writer and the artifact classifier agree on the classification (%s vs %s)" % [writer.recovery_classification, artifact_kind])
	check(artifact_kind.begins_with("COMPLETE"), "the recovery artifact is a complete edit-state recovery: " + artifact_kind)
	var saved_fingerprint := String((record as Dictionary).get("stateFingerprint", ""))
	check(not saved_fingerprint.is_empty(), "the artifact carries its state fingerprint")
	check(String(RecoveryState.fingerprint(record)) == saved_fingerprint, "the artifact fingerprint matches its own bytes")
	var restored := Document.new()
	check(restored.open(artifact), "the recovery artifact loads: " + restored.error)
	if restored.package == null:
		return
	check(String(restored.recovery_classification) == artifact_kind, "the loader classification agrees with the classifier")
	check(restored.recovered_studio_draft == draft_roundtrip, "the fingerprint-verified Graph Studio draft is recovered")
	check(restored.recovery_state_fingerprint(draft) == saved_fingerprint, "the recovered state reproduces the saved fingerprint")
	check(restored.package.terrain.heights[index] == document.package.terrain.heights[index], "the recovered edit state matches the saved edit")

	# The artifact copy is opened without using a draft file or a live draft as
	# read-back. The embedded baseline carries the state; the original draft
	# object exists only in memory and is never written anywhere else.
	var copy_dir := scratch.path_join("isolated")
	DirAccess.make_dir_recursive_absolute(copy_dir)
	var isolated := copy_dir.path_join("recovery-isolated.bzmag")
	copy_file(artifact, isolated)
	var isolated_restored := Document.new()
	check(isolated_restored.open(isolated), "the isolated artifact copy loads: " + isolated_restored.error)
	if isolated_restored.package != null:
		check(isolated_restored.recovered_studio_draft == draft_roundtrip, "the isolated copy recovers the same Graph Studio draft")

	# A legacy artifact without a state fingerprint keeps historical validation
	# but never gains modern complete-recovery draft authority.
	var legacy: Dictionary = (record as Dictionary).duplicate(true)
	legacy.erase("stateFingerprint")
	var legacy_path := scratch.path_join("recovery-legacy.bzmag")
	var legacy_handle := FileAccess.open(legacy_path, FileAccess.WRITE)
	legacy_handle.store_string(JSON.stringify(legacy, "", true, true))
	legacy_handle.close()
	var legacy_restored := Document.new()
	if legacy_restored.open(legacy_path):
		check(legacy_restored.recovered_studio_draft.is_empty(), "a legacy artifact without a fingerprint never trusts its draft")
	else:
		check(legacy_restored.error.contains("Recovery") or legacy_restored.error.contains("source"), "a legacy artifact without a fingerprint refuses explicitly: " + legacy_restored.error)


func run_coherent_observation(brave: String, scratch: String) -> void:
	var folder := scratch.path_join("coherent")
	DirAccess.make_dir_recursive_absolute(folder)
	var source_dir := brave.get_base_dir()
	var stem := brave.get_file().get_basename().to_lower()
	for name: String in DirAccess.get_files_at(source_dir):
		if name.get_basename().to_lower() != stem:
			continue
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter", "wat", "sky", "dds", "des", "tga"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
	var map_path := folder.path_join(brave.get_file())
	var document := Document.new()
	check(document.open(map_path), "the coherent-observation map opens: " + document.error)
	if document.package == null:
		return
	var recorded: Dictionary = document.package.files.duplicate()
	check(not recorded.is_empty() and recorded.has(document.package.bzn_name), "the open records every parsed member identity")
	var ter_path := map_path.get_basename() + ".ter"
	var bytes := FileAccess.get_file_as_bytes(ter_path)
	bytes[0] = bytes[0] ^ 0x5a
	var handle := FileAccess.open(ter_path, FileAccess.WRITE)
	handle.store_buffer(bytes)
	handle.close()
	check(not document.package.check_sources(), "a member changed after the observed read is refused at use time")
	var writer := Snapshots.new()
	var target := scratch.path_join("coherent-export.bzmag")
	check(not writer.save_project(document, target), "a save against the changed member is refused")
	check(String(writer.error).contains("Source changed") or String(writer.error).contains("changed"), "the refusal names the changed source: " + writer.error)
	var export_dir := scratch.path_join("coherent-export-dir")
	check(not writer.export_native(document, export_dir), "native export eligibility follows the same observed identity")
	check(String(writer.error).contains("Source changed") or String(writer.error).contains("changed"), "the export refusal names the changed source: " + writer.error)


## A11: a member changed between individual package member reads. The
## deterministic test hook alters the file immediately after its own read, so
## the recorded identity covers the bytes actually read while the live file no
## longer does. The bounded contract is detection at use time, not impossible
## atomicity against an uncooperative writer.
func run_inter_read_mutation(brave: String, scratch: String) -> void:
	var folder := scratch.path_join("inter-read")
	DirAccess.make_dir_recursive_absolute(folder)
	var source_dir := brave.get_base_dir()
	var stem := brave.get_file().get_basename().to_lower()
	var ter_name := ""
	for name: String in DirAccess.get_files_at(source_dir):
		if name.get_basename().to_lower() != stem:
			continue
		if name.get_extension().to_lower() in ["bzn", "trn", "inf", "ter", "wat", "sky", "dds", "des", "tga"]:
			copy_file(source_dir.path_join(name), folder.path_join(name))
			if name.get_extension().to_lower() == "ter":
				ter_name = name
	check(not ter_name.is_empty(), "the inter-read fixture has a TER member")
	if ter_name.is_empty():
		return
	var recorded_hash := FileAccess.get_sha256(folder.path_join(ter_name))
	OS.set_environment("BZMAG_PACKAGE_TEST_MUTATE_AFTER_READ", ter_name)
	var document := Document.new()
	var opened := document.open(folder.path_join(brave.get_file()))
	OS.set_environment("BZMAG_PACKAGE_TEST_MUTATE_AFTER_READ", "")
	check(not opened, "the package refuses an open when a member changes between its reads: " + document.error)
	if not opened or document.package == null:
		return
	check(FileAccess.get_sha256(folder.path_join(ter_name)) != recorded_hash, "the inter-read hook changed the member after its read")
	if opened:
		check(String(document.package.files.get(ter_name, "")) == recorded_hash, "the package identity keeps the bytes actually read")
		check(not document.package.check_sources(), "a member changed between reads is refused at use time")
		var writer := Snapshots.new()
		check(not writer.save_project(document, scratch.path_join("inter-read-save.bzmag")), "a save after an inter-read change is refused")
		check(String(writer.error).contains("Source changed") or String(writer.error).contains("changed"), "the refusal names the changed source: " + writer.error)
		check(not writer.export_native(document, scratch.path_join("inter-read-export")), "native export after an inter-read change is refused")
	else:
		check(String(document.error).contains("Source changed") or String(document.error).contains("changed"), "the open refusal names the changed source: " + document.error)


func copy_file(from_path: String, to_path: String) -> void:
	var input := FileAccess.open(from_path, FileAccess.READ)
	var output := FileAccess.open(to_path, FileAccess.WRITE)
	output.store_buffer(input.get_buffer(input.get_length()))
	output.close()
	input.close()
