extends SceneTree

## Failure-injection acceptance for the transactional autosave store. The
## acceptance rule: after any simulated failure the newest confirmed good
## recovery copy survives, prunes never endanger it, and the source map folder
## plus its package files stay byte-identical.

const Document := preload("res://core/map_document.gd")
const Store := preload("res://core/autosave_store.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Package := preload("res://formats/map_package.gd")

var failures := 0
var brave_path := ""
var scratch := ""


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	check(not RecoveryState.valid_blob_dir_name("CON"), "a reserved device stem is not a valid sidecar name")
	check(not RecoveryState.safe_package_name("COM1.bzn"), "a reserved device stem is not a safe package name")
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass the Brave BZN fixture and a scratch directory.")
		quit(2)
		return
	brave_path = args[0]
	scratch = args[1]
	var original := FileAccess.get_file_as_bytes(brave_path)
	if original.is_empty():
		printerr("Could not read the Brave fixture.")
		quit(2)
		return
	var family := copy_package(brave_path, scratch.path_join("proj-a"))
	var family_b := copy_package(brave_path, scratch.path_join("proj-b"))
	var snapshot := record_members(family)
	var document := Document.new()
	if not check(document.open(family.path_join(brave_path.get_file())), "open the autosave fixture copy"):
		finish()
		return
	document.begin_stroke()
	document.dab(Vector2(512.0, 512.0), 48, 24)
	document.end_stroke()
	var root := scratch.path_join("autosaves")
	var project := Store.project_dir(root, document.package.source_path)
	var store := Store.new()

	# 1. Normal publish: a verified slot appears with its manifest.
	var first: String = store.publish(document, root, 3)
	check(not first.is_empty() and FileAccess.file_exists(first), "a normal publish writes one verified slot")
	check(FileAccess.file_exists(Store.manifest_path(project)), "the recovery manifest is published")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Store.manifest_path(project))) as Dictionary
	check(int(manifest.get("schema", 0)) == 2 and String(manifest.get("source", "")) == document.package.source_path,
		"the manifest names the project identity and schema")

	# 2. Repeated publishes roll forward and prune to the keep count.
	for i in 5:
		document.begin_stroke()
		document.dab(Vector2(400.0 + i * 16.0, 512.0), 24, 20)
		document.end_stroke()
		var slot: String = store.publish(document, root, 3)
		check(not slot.is_empty(), "publish %d succeeds with more edits" % (i + 2))
	check(Store.slots(project).size() == 3, "exactly three slots survive the rolling keep count")
	var expected_edits: int = document.edits.size()
	var recovery := Document.new()
	check(recovery.open(Store.latest(project)) and recovery.edits.size() == expected_edits,
		"the newest slot reopens with every current edit")
	var keep_latest := Store.latest(project)

	# 3. Failure matrix: each injected failure must leave the last good slot intact.
	var before_slots := Store.slots(project)
	test_failure(store, document, root, "write", keep_latest, expected_edits, before_slots)
	test_failure(store, document, root, "corrupt", keep_latest, expected_edits, before_slots)
	test_failure(store, document, root, "verify", keep_latest, expected_edits, before_slots)
	test_failure(store, document, root, "publish", keep_latest, expected_edits, before_slots)
	test_failure(store, document, root, "crash", keep_latest, expected_edits, before_slots)

	# 4. A crash leaves an unpublished verified stage; the next publish sweeps it.
	var stale := 0
	for name in DirAccess.get_directories_at(project):
		if name.begins_with(Store.SAVE_STAGE_DIR):
			stale += 1
	check(stale == 1, "the injected crash leaves exactly one abandoned staging folder")
	var after_crash: String = store.publish(document, root, 3)
	check(not after_crash.is_empty(), "publishing after a crash succeeds")
	stale = 0
	for name in DirAccess.get_directories_at(project):
		if name.begins_with(Store.SAVE_STAGE_DIR):
			stale += 1
	check(stale == 0, "the next publish sweeps the abandoned staging folders")

	# 4a. Foreign directories that merely look like staging/sidecar names are
	# not owned by cleanup.
	var foreign_stage := project.path_join(Store.SAVE_STAGE_DIR + "user-notes")
	DirAccess.make_dir_recursive_absolute(foreign_stage)
	var foreign_stage_handle: FileAccess = FileAccess.open(foreign_stage.path_join("keep.txt"), FileAccess.WRITE)
	foreign_stage_handle.store_string("user data")
	foreign_stage_handle.close()
	var foreign_blobs := project.path_join("user-notes.blobs")
	DirAccess.make_dir_recursive_absolute(foreign_blobs)
	var foreign_blob_handle: FileAccess = FileAccess.open(foreign_blobs.path_join("keep.txt"), FileAccess.WRITE)
	foreign_blob_handle.store_string("user data")
	foreign_blob_handle.close()
	store.sweep_abandoned_stages(project)
	check(FileAccess.file_exists(foreign_stage.path_join("keep.txt")),
		"a foreign .bzmag-* directory is not deleted by staging cleanup")
	check(FileAccess.file_exists(foreign_blobs.path_join("keep.txt")),
		"a foreign .blobs directory is not deleted by orphan cleanup")
	var foreign_stage_file_path := project.path_join("stage-user-notes.bzmag")
	var foreign_stage_file := FileAccess.open(foreign_stage_file_path, FileAccess.WRITE)
	foreign_stage_file.store_string("user data")
	foreign_stage_file.close()
	var legacy_stage_file_path := project.path_join("stage-%s.bzmag" % "a".repeat(32))
	var legacy_stage_file := FileAccess.open(legacy_stage_file_path, FileAccess.WRITE)
	legacy_stage_file.store_string("partial legacy stage")
	legacy_stage_file.close()
	store.sweep_abandoned_stages(project)
	check(FileAccess.file_exists(foreign_stage_file_path),
		"a foreign file merely starting with stage- is not deleted by staging cleanup")
	check(not FileAccess.file_exists(legacy_stage_file_path),
		"an exact legacy 32-hex stage file is swept")
	DirAccess.remove_absolute(foreign_stage_file_path)

	# 4aa. The manifest probe parses into a Variant: JSON.parse_string returns
	# null on failure and a typed `as Dictionary` cast of null raises a script
	# error, which would abort the advisory manifest path.
	check(Store._parse_manifest_text("{\"schema\": 2}").get("schema", 0) == 2,
		"a valid manifest text parses into its record")
	check(Store._parse_manifest_text("{\"schema\": 1, \"source\": \"").is_empty(),
		"a truncated manifest text is refused without a cast failure")
	check(Store._parse_manifest_text("").is_empty(), "an empty manifest text is refused")

	# 4ab. A draft sidecar whose slot never appeared (crash between draft
	# publication and artifact rename) is swept; a live slot's draft survives.
	var orphan_draft := "slot-0000000003-20990101T000000Z-cccccccccccccccccccccccccccccccc.bzmag" + Store.DRAFT_SUFFIX
	var orphan_draft_path := project.path_join(orphan_draft)
	var orphan_draft_file := FileAccess.open(orphan_draft_path, FileAccess.WRITE)
	orphan_draft_file.store_string("{\"schema\": 1}")
	orphan_draft_file.close()
	var valid_draft_path: String = Store.latest(project) + Store.DRAFT_SUFFIX
	var valid_draft_file := FileAccess.open(valid_draft_path, FileAccess.WRITE)
	valid_draft_file.store_string("{\"schema\": 1}")
	valid_draft_file.close()
	var user_lookalike := project.path_join("notes" + Store.DRAFT_SUFFIX)
	var user_lookalike_file := FileAccess.open(user_lookalike, FileAccess.WRITE)
	user_lookalike_file.store_string("user data")
	user_lookalike_file.close()
	store.sweep_abandoned_stages(project)
	check(not FileAccess.file_exists(orphan_draft_path),
		"a draft sidecar whose slot never appeared is swept")
	check(FileAccess.file_exists(valid_draft_path),
		"a live slot's draft sidecar survives the sweep")
	check(FileAccess.file_exists(user_lookalike),
		"a user file merely ending in .draft.json is never owned by cleanup")
	DirAccess.remove_absolute(valid_draft_path)
	DirAccess.remove_absolute(user_lookalike)

	# 4b. A junction named like a staging folder is unlinked, never traversed.
	if OS.get_name() == "Windows":
		var sentinel_dir := scratch.path_join("junction-target")
		DirAccess.make_dir_recursive_absolute(sentinel_dir)
		var sentinel := FileAccess.open(sentinel_dir.path_join("keep.txt"), FileAccess.WRITE)
		sentinel.store_string("sentinel")
		sentinel.close()
		var junction := project.path_join(Store.SAVE_STAGE_DIR + "0123456789abcdef0123456789abcdef")
		var link_args: Array = ["/c", "mklink", "/J",
			ProjectSettings.globalize_path(junction).replace("/", "\\"),
			ProjectSettings.globalize_path(sentinel_dir).replace("/", "\\")]
		var link_result: int = OS.execute("cmd.exe", link_args, [], true)
		print("MEASURE junction link_result=", link_result)
		if link_result == 0:
			store.sweep_abandoned_stages(project)
			check(FileAccess.file_exists(sentinel_dir.path_join("keep.txt")),
				"sweeping a junctioned staging name leaves the external sentinel intact")
			check(not DirAccess.open(project).is_link(Store.SAVE_STAGE_DIR + "0123456789abcdef0123456789abcdef"),
				"the junction staging entry is unlinked without being followed")

	# 5. Prune failures never block a publish and never endanger the newest slot.
	store.failure = "prune"
	document.begin_stroke()
	document.dab(Vector2(300.0, 400.0), 24, 12)
	document.end_stroke()
	var pruned_failure: String = store.publish(document, root, 3)
	check(not pruned_failure.is_empty() and not store.error.is_empty(), "a prune failure still publishes the new slot and records the warning")
	check(Store.latest(project) == pruned_failure, "the newest slot is the new publish even when pruning old slots failed")
	store.failure = ""

	# 6..destination folder that cannot be created fails cleanly.
	var blocked := scratch.path_join("blocker")
	var blocker := FileAccess.open(blocked, FileAccess.WRITE)
	blocker.store_string("occupied")
	blocker.close()
	var blocked_publish: String = store.publish(document, blocked, 3)
	check(blocked_publish.is_empty() and store.error.contains("Could not create the autosave folder"),
		"an unusable autosave root fails with a clear reason")

	# 7. Source revision changes refuse an autosave instead of mixing revisions.
	var trn_path := family.path_join(brave_path.get_file().get_basename() + ".trn")
	var trn_original := FileAccess.get_file_as_bytes(trn_path)
	var handle := FileAccess.open(trn_path, FileAccess.WRITE)
	handle.store_buffer(trn_original)
	handle.store_8(0)
	handle.close()
	var mismatched: String = store.publish(document, root, 3)
	check(mismatched.is_empty() and store.error.contains("Source changed"),
		"a changed source refuses the autosave with a revision reason: " + store.error)
	var restored := FileAccess.open(trn_path, FileAccess.WRITE)
	restored.store_buffer(trn_original)
	restored.close()
	var resumed: String = store.publish(document, root, 3)
	check(not resumed.is_empty(), "restoring the source revision resumes autosaves")

	# 8. Read-only sources still autosave: the store never writes the map folder.
	var windows := OS.get_name() == "Windows"
	var set_read := 0
	if windows:
		set_read = OS.execute("attrib", ["+r", ProjectSettings.globalize_path(trn_path).replace("/", "\\")], [])
	check(not windows or set_read == 0, "the read-only attribute was applied")
	document.begin_stroke()
	document.dab(Vector2(200.0, 480.0), 24, 14)
	document.end_stroke()
	var readonly_publish: String = store.publish(document, root, 3)
	check(not readonly_publish.is_empty(), "read-only source files do not block autosaving")
	if windows:
		OS.execute("attrib", ["-r", ProjectSettings.globalize_path(trn_path).replace("/", "\\")], [])

	# 9. Same-stem maps in different directories keep separate identities.
	var other := Document.new()
	check(other.open(family_b.path_join(brave_path.get_file())), "open the second same-stem package")
	other.begin_stroke()
	other.dab(Vector2(200.0, 300.0), 30, 22)
	other.end_stroke()
	var other_project := Store.project_dir(root, other.package.source_path)
	check(other_project != project, "a different source directory yields a different project identity")
	var other_slot: String = store.publish(other, root, 2)
	check(not other_slot.is_empty() and other_slot.begins_with(other_project), "the second package publishes into its own identity folder")
	var second_recovery := Document.new()
	check(second_recovery.open(Store.latest(other_project)) and second_recovery.edits.size() == other.edits.size(),
		"the second identity recovers its own edits")

	# 10. Discovery never offers a corrupt slot that merely matches the name.
	var corrupt_name := "slot-0000000001-20990101T000000Z-ffffffffffffffffffffffffffffffff.bzmag"
	var corrupt_path := project.path_join(corrupt_name)
	var corrupt := FileAccess.open(corrupt_path, FileAccess.WRITE)
	corrupt.store_string("{\"schema\": 1, \"source\": \"")
	corrupt.close()
	var discovered := Store.discover(project)
	check(discovered.has(Store.latest(project)), "discovery lists the verified newest slot")
	check(not discovered.has(corrupt_path), "discovery excludes a corrupt slot with a valid-looking name")
	var survey := Store.survey(project)
	var survey_valid: PackedStringArray = survey.get("valid", PackedStringArray())
	var survey_damaged: PackedStringArray = survey.get("damaged", PackedStringArray())
	check(survey_valid.has(Store.latest(project)) and not survey_valid.has(corrupt_path),
		"survey lists only reopenable slots as valid")
	check(survey_damaged.has(corrupt_path),
		"survey reports a corrupt slot as damaged so the UI can say so")
	check(Store.quick_recoverable(Store.latest(project)),
		"quick recoverability accepts a verified slot")
	check(not Store.quick_recoverable(corrupt_path),
		"quick recoverability rejects a corrupt JSON slot without a full open")
	check(Store.slot_sort_key(Store.latest(project)) < Store.slot_sort_key(corrupt_path),
		"slot sort key orders an older timestamp/sequence before a newer one")
	var corrupt_draft_path := corrupt_path + Store.DRAFT_SUFFIX
	var corrupt_draft_handle := FileAccess.open(corrupt_draft_path, FileAccess.WRITE)
	corrupt_draft_handle.store_string("{not valid json")
	corrupt_draft_handle.close()
	check(Store.read_draft(corrupt_path).is_empty(), "a corrupt draft sidecar is refused without claiming a draft")
	DirAccess.remove_absolute(corrupt_draft_path)
	check(Store._slot_blob_dir(corrupt_path) == "", "a corrupt slot names no sidecar")
	DirAccess.remove_absolute(corrupt_path)

	# 10b. Files that merely look like autosaves are never managed.
	var stray_path := project.path_join(brave_path.get_file().get_basename() + "-autosave-1.bzmag")
	var stray := FileAccess.open(stray_path, FileAccess.WRITE)
	stray.store_string("user data that must never be touched")
	stray.close()
	var stray_bytes := FileAccess.get_file_as_bytes(stray_path)
	var joker := FileAccess.open(project.path_join("slot-0000000000-not-a-real-slot.bzmag"), FileAccess.WRITE)
	joker.store_string("misnamed file")
	joker.close()
	var managed := Store.slots(project)
	check(not managed.has(stray_path), "an old-style autosave name is not managed")

	# 10c. A slot-shaped file above the record bound is refused BEFORE it is
	# read. Reading first and checking the returned text afterwards would have
	# already materialized the file (a 300 MiB record measured 1499 MiB of PEAK
	# static memory), so the oracle measures peak memory: a delta sampled before
	# and after the call would miss a temporary that is already freed.
	var oversized := project.path_join("slot-0000000002-20990101T000000Z-eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee.bzmag")
	var big := FileAccess.open(oversized, FileAccess.WRITE)
	big.seek(300 * 1024 * 1024)
	big.store_8(0)
	big.close()
	var big_length := FileAccess.open(oversized, FileAccess.READ).get_length()
	check(big_length > Store.MAX_SLOT_TEXT_BYTES, "the oversized probe exceeds the slot record bound")
	var peak_before := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	check(Store._slot_blob_dir(oversized) == "", "an oversized slot names no sidecar instead of being fully read")
	check(not Store._all_slots_readable(project), "an oversized slot is never counted as a readable slot")
	var peak_after := Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	var grew := (peak_after - peak_before) / 1048576.0
	check(grew < 256.0, "the oversized slot is refused without reading it (peak static memory grew %.1f MiB)" % grew)
	store.sweep_abandoned_stages(project)
	check(FileAccess.file_exists(oversized), "cleanup leaves an oversized slot-shaped file to its owner")
	DirAccess.remove_absolute(oversized)

	# 10e. A corrupt sidecar declaration must not abort the blob sweep: the
	# referenced sidecar survives and the unreferenced one is still removed.
	var referenced_blob := "slot-0000000003-20260101T000000Z-33333333333333333333333333333333.bzmag.blobs"
	var orphan_blob := "slot-0000000002-20260101T000000Z-22222222222222222222222222222222.bzmag.blobs"
	DirAccess.make_dir_recursive_absolute(project.path_join(referenced_blob))
	DirAccess.make_dir_recursive_absolute(project.path_join(orphan_blob))
	var holder_slot := project.path_join("slot-0000000003-20260101T000000Z-44444444444444444444444444444444.bzmag")
	var holder := FileAccess.open(holder_slot, FileAccess.WRITE)
	holder.store_string(JSON.stringify({"baseline": {"blobDir": referenced_blob}}))
	holder.close()
	var t191_corrupt_slot := project.path_join("slot-0000000000-20260101T000000Z-00000000000000000000000000000000.bzmag")
	var t191_corrupt := FileAccess.open(t191_corrupt_slot, FileAccess.WRITE)
	t191_corrupt.store_string(JSON.stringify({"baseline": {"blobDir": null}}))
	t191_corrupt.close()
	store.sweep_abandoned_stages(project)
	check(DirAccess.dir_exists_absolute(project.path_join(referenced_blob)),
		"a referenced .blobs folder survives the sweep")
	check(not DirAccess.dir_exists_absolute(project.path_join(orphan_blob)),
		"an unreferenced .blobs folder is removed after a corrupt slot is skipped")
	DirAccess.remove_absolute(holder_slot)
	DirAccess.remove_absolute(t191_corrupt_slot)
	DirAccess.remove_absolute(project.path_join(referenced_blob))

	# 10d. The sequence field is ten digits; an eleventh would publish a slot
	# the store's own listing pattern cannot see, so the publish refuses.
	check(Store.sequence_fits(9999999999), "the largest ten-digit sequence is accepted")
	check(not Store.sequence_fits(10000000000), "an eleven-digit sequence is refused, never published")
	var overflow := project.path_join("slot-9999999999-20990101T000000Z-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.bzmag")
	var overflow_file := FileAccess.open(overflow, FileAccess.WRITE)
	overflow_file.store_string("{}")
	overflow_file.close()
	var refused_overflow: String = store.publish(document, root, 3)
	check(refused_overflow.is_empty() and store.error.contains("sequence is exhausted"),
		"an exhausted sequence refuses the publish instead of orphaning a slot: " + store.error)
	DirAccess.remove_absolute(overflow)
	check(Store.slots(project).size() == 3, "the refused overflow publish did not disturb the kept slots")

	document.begin_stroke()
	document.dab(Vector2(500.0, 400.0), 24, 10)
	document.end_stroke()
	var final_publish: String = store.publish(document, root, 3)
	check(not final_publish.is_empty(), "the final publish succeeds with stray files present")
	check(FileAccess.get_file_as_bytes(stray_path) == stray_bytes, "stray autosave-looking files are byte-identical after publishing")

	# 10b. Two concurrent publishers into one project dir (stage 4 power cut):
	# neither may interleave sequence allocation, manifest staging or prune.
	# Both must return a slot, sequences must differ, and every returned
	# slot must still exist and re-open afterwards.
	var race_results := {"a": "", "b": ""}
	var race_errors := {"a": "", "b": ""}
	var race_expected_edits := document.edits.size()
	var race_threads: Array[Thread] = []
	for who in ["a", "b"]:
		var rth := Thread.new()
		race_threads.append(rth)
		rth.start(Callable(self, "_race_publish_worker").bind(who, family.path_join(brave_path.get_file()), root, race_results, race_errors))
	for rth2 in race_threads:
		rth2.wait_to_finish()
	check(not String(race_results["a"]).is_empty() and not String(race_results["b"]).is_empty(),
		"both concurrent publishers returned a slot (a=%s b=%s; errors a=%s b=%s)"
		% [race_results["a"], race_results["b"], race_errors["a"], race_errors["b"]])
	if not String(race_results["a"]).is_empty() and not String(race_results["b"]).is_empty():
		var seq_a := String(race_results["a"]).get_file().substr(5, 10)
		var seq_b := String(race_results["b"]).get_file().substr(5, 10)
		check(seq_a != seq_b, "concurrent publishers allocated distinct sequences (%s vs %s)" % [seq_a, seq_b])
		for who2 in ["a", "b"]:
			var race_slot := String(race_results[who2])
			var race_probe := Document.new()
			check(FileAccess.file_exists(race_slot) and race_probe.open(race_slot),
				"concurrently returned slot %s survives and re-opens" % race_slot)
		# Capture the race survivors' edit count: the restart check below
		# compares against the newest slot, which is now a race slot, not
		# the pre-race document state.
		var race_latest_probe := Document.new()
		if race_latest_probe.open(Store.latest(project)):
			race_expected_edits = race_latest_probe.edits.size()
		store.prune(project, 3)

	# 10c. Three concurrent publishers (NS21 F86-05): the lock must serialize
	# every one of them, each returned slot owns a distinct sequence, and each
	# survives. Two contenders used to be the whole proof.
	var trio_results := {"a": "", "b": "", "c": ""}
	var trio_errors := {"a": "", "b": "", "c": ""}
	var trio_threads: Array[Thread] = []
	for who3 in ["a", "b", "c"]:
		var t3 := Thread.new()
		trio_threads.append(t3)
		t3.start(Callable(self, "_race_publish_worker").bind(who3, family.path_join(brave_path.get_file()), root, trio_results, trio_errors))
	for t3 in trio_threads:
		t3.wait_to_finish()
	var trio_sequences: Array[String] = []
	for who3 in ["a", "b", "c"]:
		var trio_slot := String(trio_results[who3])
		check(not trio_slot.is_empty(),
			"three-way publisher %s returned a slot (error: %s)" % [who3, trio_errors[who3]])
		if not trio_slot.is_empty():
			trio_sequences.append(trio_slot.get_file().substr(5, 10))
			var trio_probe := Document.new()
			check(FileAccess.file_exists(trio_slot) and trio_probe.open(trio_slot),
				"three-way slot %s survives and re-opens" % trio_slot)
	check(trio_sequences.size() == 3 \
			and trio_sequences[0] != trio_sequences[1] \
			and trio_sequences[1] != trio_sequences[2] \
			and trio_sequences[0] != trio_sequences[2],
		"three concurrent publishers allocated distinct sequences (%s)" % str(trio_sequences))

	# 10d. A stale owner record (dead process) is reclaimed by probe, and the
	# reclaim removes the lock generation only, never an unrelated sibling.
	var pub_lock_dir := project.path_join(".publish-lock")
	remove_tree(pub_lock_dir)
	DirAccess.make_dir_recursive_absolute(pub_lock_dir)
	var stale_owner := FileAccess.open(pub_lock_dir.path_join("owner"), FileAccess.WRITE)
	stale_owner.store_string('{"pid": 999999, "token": "deadbeefdeadbeefdeadbeefdeadbeef"}')
	stale_owner.close()
	var sibling := project.path_join("user-notes")
	DirAccess.make_dir_recursive_absolute(sibling)
	var sibling_file := FileAccess.open(sibling.path_join("keep.txt"), FileAccess.WRITE)
	sibling_file.store_string("do not delete")
	sibling_file.close()
	var stale_store := Store.new()
	var stale_slot: String = stale_store.publish(document, root, 3)
	check(not stale_slot.is_empty(),
		"a dead owner record is reclaimed and the publish completes: " + stale_store.error)
	check(DirAccess.dir_exists_absolute(sibling) and FileAccess.file_exists(sibling.path_join("keep.txt")),
		"lock reclaim removes the lock generation only, never an unrelated project entry")

	# 10e. An active owner is never reclaimed. A held owner handle makes the
	# delete probe fail; the publisher gives up inside a bounded budget with
	# the ownership reason, and publishes after the handle closes.
	remove_tree(pub_lock_dir)
	DirAccess.make_dir_recursive_absolute(pub_lock_dir)
	var held_owner := FileAccess.open(pub_lock_dir.path_join("owner"), FileAccess.WRITE)
	held_owner.store_string('{"pid": %d, "token": "active-owner"}' % OS.get_process_id())
	held_owner.flush()
	var blocked_store := Store.new()
	var blocked_start := Time.get_ticks_msec()
	var blocked_slot: String = blocked_store.publish(document, root, 3, {}, 8)
	var blocked_ms := Time.get_ticks_msec() - blocked_start
	check(blocked_slot.is_empty() and blocked_store.error.contains("Another autosave publisher"),
		"an active owner is never reclaimed; the publisher fails closed with the ownership reason")
	check(blocked_ms >= 150 and blocked_ms < 3000,
		"the blocked acquisition stays inside its bounded budget (%d ms)" % blocked_ms)
	held_owner.close()
	var reclaim_store := Store.new()
	var reclaim_slot: String = reclaim_store.publish(document, root, 3)
	check(not reclaim_slot.is_empty(),
		"after the owner handle closes the next publisher reclaims and publishes: " + reclaim_store.error)

	# 10f. An ownerless lock directory must not be swept instantly: the grace
	# window protects a slow acquisition, then the sweep releases the path.
	remove_tree(pub_lock_dir)
	DirAccess.make_dir_recursive_absolute(pub_lock_dir)
	var grace_store := Store.new()
	var grace_start := Time.get_ticks_msec()
	var grace_slot: String = grace_store.publish(document, root, 3)
	var grace_ms := Time.get_ticks_msec() - grace_start
	check(not grace_slot.is_empty(),
		"an ownerless lock older than the grace window is swept: " + grace_store.error)
	check(grace_ms >= 4500,
		"the ownerless grace window was actually honoured (%d ms)" % grace_ms)

	# 10g. NS22 F87-04: deterministic stale-observer interleaving. Windows
	# refuses to delete or rename a file that an owner keeps open for writing
	# (probed here directly), so a delayed reclaimer cannot unlink a successor
	# generation or remove its lock directory.
	var open_probe_dir := scratch.path_join("lock-open-probe")
	DirAccess.make_dir_recursive_absolute(open_probe_dir)
	var open_probe_file := open_probe_dir.path_join("owner")
	var open_probe_handle := FileAccess.open(open_probe_file, FileAccess.WRITE)
	open_probe_handle.store_string("held")
	open_probe_handle.flush()
	check(DirAccess.remove_absolute(open_probe_file) != OK and FileAccess.file_exists(open_probe_file),
		"an open owner record cannot be deleted on this filesystem")
	check(DirAccess.remove_absolute(open_probe_dir) != OK and DirAccess.dir_exists_absolute(open_probe_dir),
		"a lock directory holding an open owner record cannot be removed")
	open_probe_handle.close()
	check(DirAccess.remove_absolute(open_probe_file) == OK, "a closed owner record is deletable")
	DirAccess.remove_absolute(open_probe_dir)

	remove_tree(pub_lock_dir)
	DirAccess.make_dir_recursive_absolute(pub_lock_dir)
	var dead_one := FileAccess.open(pub_lock_dir.path_join("owner"), FileAccess.WRITE)
	dead_one.store_string('{"pid": 999999, "token": "generation-one-dead"}')
	dead_one.close()
	var family_file := family.path_join(brave_path.get_file())
	var ix_reclaim_flags := {"pause_phase": "observed_owner", "paused": false, "resume": false}
	var ix_reclaim_out := {"slot": "", "error": ""}
	var ix_reclaim_store := Store.new()
	var ix_reclaim_thread := Thread.new()
	ix_reclaim_thread.start(Callable(self, "_interleave_publish_worker").bind(ix_reclaim_store, family_file, root, ix_reclaim_flags, ix_reclaim_out, 3))
	check(_wait_flag(ix_reclaim_flags, "paused"), "stale reclaimer paused after observing the dead owner record")
	# Another contender completes the reclaim and owns a live generation (its
	# hook pauses after lock acquisition, before publication).
	var owner_flags := {"pause_phase": "lock_acquired", "paused": false, "resume": false}
	var owner_out := {"slot": "", "error": ""}
	var owner_store := Store.new()
	var owner_thread := Thread.new()
	owner_thread.start(Callable(self, "_interleave_publish_worker").bind(owner_store, family_file, root, owner_flags, owner_out, 400))
	check(_wait_flag(owner_flags, "paused"), "contender B completed the reclaim and acquired the successor generation")
	var owner_token := owner_store._publish_lock_token
	check(not owner_token.is_empty() and FileAccess.file_exists(pub_lock_dir.path_join("owner")),
		"the successor generation owns a live owner record")
	# A successor attempts acquisition while B owns the lock: bounded refusal.
	var contender_store := Store.new()
	var contender_doc := Document.new()
	contender_doc.open(family_file)
	var contender_slot: String = contender_store.publish(contender_doc, root, 3, {}, 3)
	check(contender_slot.is_empty() and contender_store.error.contains("Another autosave publisher"),
		"a successor attempt is refused while the reclaimed generation owns the lock")
	# The delayed reclaimer resumes; it must not remove the successor generation.
	ix_reclaim_flags["resume"] = true
	ix_reclaim_thread.wait_to_finish()
	check(String(ix_reclaim_out.get("slot", "")).is_empty() and String(ix_reclaim_out.get("error", "")).contains("Another autosave publisher"),
		"a delayed reclaimer fails closed instead of stealing the successor lock")
	var owner_text := FileAccess.get_file_as_string(pub_lock_dir.path_join("owner"))
	check(owner_text.contains(owner_token) and DirAccess.dir_exists_absolute(pub_lock_dir),
		"the successor owner record and lock generation survive the stale reclaimer")
	# Release B: it still holds the exact generation it acquired and publishes.
	owner_flags["resume"] = true
	owner_thread.wait_to_finish()
	var owner_slot := String(owner_out.get("slot", ""))
	check(not owner_slot.is_empty(), "the successor publishes successfully after the interleaving: " + String(owner_out.get("error", "")))
	var owner_probe := Document.new()
	check(owner_probe.open(owner_slot), "the successor slot is a valid recovery artifact")
	var after_store := Store.new()
	var after_slot: String = after_store.publish(document, root, 3)
	check(not after_slot.is_empty(), "a later publisher reclaims the released lock and publishes: " + after_store.error)

	# 10h. The owner-file deletion and directory removal are separate operations:
	# a reclaimer paused between them must not remove a successor generation.
	remove_tree(pub_lock_dir)
	DirAccess.make_dir_recursive_absolute(pub_lock_dir)
	var dead_two := FileAccess.open(pub_lock_dir.path_join("owner"), FileAccess.WRITE)
	dead_two.store_string('{"pid": 999999, "token": "generation-two-dead"}')
	dead_two.close()
	var split_flags := {"pause_phase": "owner_deleted", "paused": false, "resume": false}
	var split_out := {"slot": "", "error": ""}
	var split_store := Store.new()
	var split_thread := Thread.new()
	split_thread.start(Callable(self, "_interleave_publish_worker").bind(split_store, family_file, root, split_flags, split_out, 3))
	check(_wait_flag(split_flags, "paused"), "reclaimer paused between owner deletion and directory removal")
	check(not FileAccess.file_exists(pub_lock_dir.path_join("owner")), "the paused reclaimer already deleted the dead owner record")
	# B must wait out the ownerless grace window, then sweeps and acquires the
	# lock generation; its hook pauses after acquisition before publication.
	var split_owner_flags := {"pause_phase": "lock_acquired", "paused": false, "resume": false}
	var split_owner_out := {"slot": "", "error": ""}
	var split_owner_store := Store.new()
	var split_owner_thread := Thread.new()
	split_owner_thread.start(Callable(self, "_interleave_publish_worker").bind(split_owner_store, family_file, root, split_owner_flags, split_owner_out, 600))
	check(_wait_flag(split_owner_flags, "paused", 20000), "contender B swept the ownerless directory after the grace window and acquired the lock")
	var split_token := split_owner_store._publish_lock_token
	var split_contender := Store.new()
	var split_doc := Document.new()
	split_doc.open(family_file)
	var split_c_slot: String = split_contender.publish(split_doc, root, 3, {}, 3)
	check(split_c_slot.is_empty() and split_contender.error.contains("Another autosave publisher"),
		"a successor attempt is refused while B owns the reclaimed generation")
	split_flags["resume"] = true
	split_thread.wait_to_finish()
	check(String(split_out.get("slot", "")).is_empty() and String(split_out.get("error", "")).contains("Another autosave publisher"),
		"the delayed reclaimer's directory removal cannot take over B's live generation")
	check(FileAccess.get_file_as_string(pub_lock_dir.path_join("owner")).contains(split_token) and DirAccess.dir_exists_absolute(pub_lock_dir),
		"B's owner record and lock directory survive the delayed directory removal")
	split_owner_flags["resume"] = true
	split_owner_thread.wait_to_finish()
	var split_owner_slot := String(split_owner_out.get("slot", ""))
	check(not split_owner_slot.is_empty(), "B publishes after the split-reclaim interleaving: " + String(split_owner_out.get("error", "")))
	var split_probe := Document.new()
	check(split_probe.open(split_owner_slot), "B's slot reopens as a valid recovery artifact")
	var split_after := Store.new()
	var split_after_slot: String = split_after.publish(document, root, 3)
	check(not split_after_slot.is_empty(), "a later publisher succeeds after B releases: " + split_after.error)

	# Refresh the expected edit count for the restart check: the newest slot is
	# now one of the sections above, not the two-way race survivor.
	var final_probe := Document.new()
	if final_probe.open(Store.latest(project)):
		race_expected_edits = final_probe.edits.size()

	# 11. Recovery after a restart through a fresh store instance.
	var restart := Store.new()
	var restart_slot := restart.latest(project)
	var fresh := Document.new()
	check(not restart_slot.is_empty() and fresh.open(restart_slot) and fresh.edits.size() == race_expected_edits,
		"a fresh store after a restart recovers the newest confirmed slot")

	# 12. The source package files stay byte-identical (the revision probe was
	# restored and the read-only attribute does not alter bytes).
	var final_members := record_members(family)
	for name in snapshot:
		check(final_members.get(name, PackedByteArray()) == snapshot[name],
			"package member " + name + " stayed byte-identical through every autosave")

	# 12b. A recovered document whose original folder still exists must see a
	# live Lua reference the artifact never recorded (T-165). Ignoring an
	# unrecorded companion would allow a rename the live document refuses.
	var lua_path := family.path_join(brave_path.get_file().get_basename() + ".lua")
	var lua := FileAccess.open(lua_path, FileAccess.WRITE)
	lua.store_line("local patrol = '%s'" % String(document.source_path_at(1)["name"]))
	lua.close()
	var live_lua := Document.new()
	check(live_lua.open(family.path_join(brave_path.get_file())), "open the live package with its Lua companion")
	var lua_base := live_lua.source_path_at(1)
	var live_lua_rename: bool = live_lua.edit_paths_batch([{"index": 1, "name": String(lua_base["name"]) + "_live", "points": lua_base["points"], "type": int(lua_base["type"])}])
	check(not live_lua_rename and live_lua.error.contains("mission-referenced"),
		"the live document refuses a Lua-referenced rename")
	var lua_slot: String = store.publish(document, root, 3)
	check(not lua_slot.is_empty(), "publish with the Lua companion present")
	var recovered_lua := Document.new()
	check(recovered_lua.open(lua_slot), "open the published slot while the folder still exists")
	var recovered_lua_base := recovered_lua.source_path_at(1)
	var recovered_lua_rename: bool = recovered_lua.edit_paths_batch([{"index": 1, "name": String(recovered_lua_base["name"]) + "_recovered", "points": recovered_lua_base["points"], "type": int(recovered_lua_base["type"])}])
	check(recovered_lua.path_is_mission_referenced(1),
		"a recovered document sees the live Lua reference the artifact never recorded")
	check(not recovered_lua_rename and recovered_lua.error.contains("mission-referenced"),
		"a recovered document refuses the same Lua-referenced rename as the live one")
	DirAccess.remove_absolute(lua_path)

	# 12c. The conflict-save fallback publishes a real slot with the embedded
	# draft, so Recover Autosave finds it after a restart.
	var conflict_draft := {"schema": "bzmag.node-draft/1", "nodes": [{"id": 1, "type": "height"}], "links": [], "revision": 7}
	var conflict_draft_roundtrip: Variant = JSON.parse_string(JSON.stringify(conflict_draft, "", true, true))
	var conflict_slot: String = store.publish_conflict_snapshot(document, root, document.package.files, conflict_draft_roundtrip, 3)
	check(not conflict_slot.is_empty() and conflict_slot.begins_with(project),
		"conflict fallback publishes a slot into the project's autosave identity: " + store.error)
	check(Store.discover(project).has(conflict_slot) and Store.quick_recoverable(conflict_slot),
		"conflict recovery slot is discovered as a recoverable slot")
	var conflict_probe := Document.new()
	check(conflict_probe.open(conflict_slot) and conflict_probe.recovered_studio_draft == conflict_draft_roundtrip,
		"conflict recovery slot reopens with the embedded graph draft")
	check(not store.snapshot_classification.is_empty(),
		"conflict fallback exposes its recovery classification: " + store.snapshot_classification)

	# 16. Power-cut staging cleanup: kill a real child writer after its private
	# staging folder opened, verify the next operation reclaims the dead stage
	# and owner marker, and never removes a live concurrent writer's stage.
	var power_dir := scratch.path_join("power-cut")
	DirAccess.make_dir_recursive_absolute(power_dir)
	var power_fixture := family.path_join(brave_path.get_file())
	for mode in ["project", "recovery", "export", "newmap"]:
		var hold_target := power_dir.path_join(_power_target_name(mode, "held"))
		var ready := scratch.path_join("stage-%s.ready" % mode)
		var wait_file := scratch.path_join("stage-%s.wait" % mode)
		var pid := _spawn_stage_child(mode, power_fixture, hold_target, ready, wait_file)
		check(_wait_file_exists(ready, pid, 30000), "power-cut[%s]: child reached the staging barrier" % mode)
		check(not _power_stage_dirs(power_dir).is_empty(), "power-cut[%s]: child created a private staging folder" % mode)
		check(not _power_stage_markers(power_dir).is_empty(), "power-cut[%s]: child holds an owner marker" % mode)
		_kill_child(pid)
		check(not _power_stage_dirs(power_dir).is_empty(), "power-cut[%s]: killed writer leaves a dead stage for reclamation" % mode)
		var after_target := power_dir.path_join(_power_target_name(mode, "after"))
		var after_writer := Snapshots.new()
		var after_ok := false
		if mode == "project":
			after_ok = after_writer.save_project(document, after_target)
		elif mode == "recovery":
			after_ok = after_writer.save_recovery_snapshot(document, after_target, document.package.files)
		elif mode == "export":
			after_ok = after_writer.export_native(document, after_target)
		else:
			after_ok = after_writer.create_native_flat_map(power_fixture, after_target, 512, 100.0, "", {})
		check(after_ok, "power-cut[%s]: next operation succeeds after the killed writer: %s" % [mode, after_writer.error])
		check(_power_stage_dirs(power_dir).is_empty() and _power_stage_markers(power_dir).is_empty(),
			"power-cut[%s]: next operation sweeps the dead stage and marker (left: %s %s)" % [mode, str(_power_stage_dirs(power_dir)), str(_power_stage_markers(power_dir))])

	# 16b. A live concurrent writer's stage is protected by its open owner marker.
	var live_ready := scratch.path_join("stage-live.ready")
	var live_wait := scratch.path_join("stage-live.wait")
	var live_pid := _spawn_stage_child("export", power_fixture, power_dir.path_join("power-live-export"), live_ready, live_wait)
	if _wait_file_exists(live_ready, live_pid, 30000):
		var live_dirs := _power_stage_dirs(power_dir)
		var live_markers := _power_stage_markers(power_dir)
		check(live_dirs.size() == 1 and live_markers.size() == 1, "power-cut live: one live stage and marker exist")
		var beside_writer := Snapshots.new()
		check(beside_writer.export_native(document, power_dir.path_join("power-beside-export")),
			"power-cut live: sibling export succeeds beside the live stage: " + beside_writer.error)
		check(_power_stage_dirs(power_dir) == live_dirs and _power_stage_markers(power_dir) == live_markers,
			"power-cut live: sweep leaves the live stage and marker untouched")
		_kill_child(live_pid)
		var reclaim_writer := Snapshots.new()
		check(reclaim_writer.export_native(document, power_dir.path_join("power-reclaim-export")),
			"power-cut live: export after child death succeeds: " + reclaim_writer.error)
		check(_power_stage_dirs(power_dir).is_empty() and _power_stage_markers(power_dir).is_empty(),
			"power-cut live: dead stage and marker are reclaimed afterwards")

	# 16c. Marker-less stages respect the grace window; foreign names are never
	# owned; a stale marker whose stage vanished is reclaimed.
	var ownerless := power_dir.path_join(".bzmag-0123456789abcdef0123456789abcdef")
	DirAccess.make_dir_recursive_absolute(ownerless)
	var ownerless_file := FileAccess.open(ownerless.path_join("project.bzmag"), FileAccess.WRITE)
	ownerless_file.store_string("partial")
	ownerless_file.close()
	var foreign := power_dir.path_join(".bzmag-user-notes")
	DirAccess.make_dir_recursive_absolute(foreign)
	var foreign_file := FileAccess.open(foreign.path_join("keep.txt"), FileAccess.WRITE)
	foreign_file.store_string("user data")
	foreign_file.close()
	var stale_marker := power_dir.path_join(".bzmag-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.owner")
	var stale_marker_file := FileAccess.open(stale_marker, FileAccess.WRITE)
	stale_marker_file.store_string("stale")
	stale_marker_file.close()
	Snapshots.new().sweep_abandoned_stages(power_dir)
	check(FileAccess.file_exists(ownerless.path_join("project.bzmag")),
		"power-cut: a fresh marker-less stage waits out the grace window")
	check(FileAccess.file_exists(foreign.path_join("keep.txt")),
		"power-cut: a foreign .bzmag-* folder is never swept")
	check(not FileAccess.file_exists(stale_marker),
		"power-cut: a marker without a stage is reclaimed")
	OS.delay_msec(5200)
	Snapshots.new().sweep_abandoned_stages(power_dir)
	check(not DirAccess.dir_exists_absolute(ownerless),
		"power-cut: an old marker-less stage is swept after the grace window")

	# 16d. Released target-lock folders are reclaimed by the next operation;
	# a live owner lock and foreign .lock names are never removed.
	var stale_lock := power_dir.path_join(".old-target.bzmag.lock")
	DirAccess.make_dir_recursive_absolute(stale_lock)
	var stale_lock_owner := FileAccess.open(stale_lock.path_join("owner"), FileAccess.WRITE)
	stale_lock_owner.store_string("{\"schema\":1,\"pid\":999999,\"token\":\"old\"}")
	stale_lock_owner.close()
	var live_lock := power_dir.path_join(".live-target.bzmag.lock")
	DirAccess.make_dir_recursive_absolute(live_lock)
	var live_owner := FileAccess.open(live_lock.path_join("owner"), FileAccess.WRITE)
	live_owner.store_string("{\"schema\":1,\"pid\":0,\"token\":\"live\"}")
	live_owner.flush()
	var foreign_lock := power_dir.path_join(".user-notes.lock")
	DirAccess.make_dir_recursive_absolute(foreign_lock)
	var foreign_named := power_dir.path_join(".foreign-target.bzmag.lock")
	DirAccess.make_dir_recursive_absolute(foreign_named)
	var foreign_named_owner := FileAccess.open(foreign_named.path_join("owner"), FileAccess.WRITE)
	foreign_named_owner.store_string("{\"schema\":1,\"pid\":999999,\"token\":\"foreign\"}")
	foreign_named_owner.close()
	var foreign_named_keep := FileAccess.open(foreign_named.path_join("keep.txt"), FileAccess.WRITE)
	foreign_named_keep.store_string("user data")
	foreign_named_keep.close()
	Snapshots.new().sweep_abandoned_stages(power_dir)
	check(not DirAccess.dir_exists_absolute(stale_lock),
		"a released target-lock folder is reclaimed by the next sweep")
	check(DirAccess.dir_exists_absolute(live_lock) and FileAccess.file_exists(live_lock.path_join("owner")),
		"a live owner lock is skipped by the sweep")
	check(DirAccess.dir_exists_absolute(foreign_lock),
		"a foreign .lock directory is never owned by lock cleanup")
	check(DirAccess.dir_exists_absolute(foreign_named)
		and FileAccess.file_exists(foreign_named.path_join("owner"))
		and FileAccess.file_exists(foreign_named.path_join("keep.txt")),
		"a foreign .bzmag.lock tree with extra data is never recursively deleted")
	live_owner.close()
	Snapshots.new().sweep_abandoned_stages(power_dir)
	check(not DirAccess.dir_exists_absolute(live_lock),
		"a released live lock is reclaimed on the following sweep")
	DirAccess.remove_absolute(foreign_lock)
	DirAccess.remove_absolute(foreign_named.path_join("keep.txt"))
	DirAccess.remove_absolute(foreign_named.path_join("owner"))
	DirAccess.remove_absolute(foreign_named)

	# 13. The published slot is a complete recovery artifact: it restores after
	# the original source package is gone, not merely from the same live folder.
	var orphan_slot := restart.latest(project)
	# The path guards of a recovered document must evaluate the document's own
	# embedded BZN, not the (now deleted) live folder. Capture the live answers
	# first so a recovered document can be compared against them exactly.
	var live_counts: Dictionary = document.path_pointer_counts()
	var live_removable: Array[int] = []
	for index in document.path_indices():
		if document.can_remove_source_path(index):
			live_removable.append(index)
	remove_tree(family)
	var orphan := Document.new()
	check(not orphan_slot.is_empty() and orphan.open(orphan_slot) and orphan.edits.size() == document.edits.size(),
		"a published slot restores without the original source package")
	check(not live_counts.is_empty(), "the live document resolves its native path references")
	check(orphan.path_pointer_counts() == live_counts,
		"a recovered document counts the same native path references as the live one")
	var orphan_removable: Array[int] = []
	for index in orphan.path_indices():
		if orphan.can_remove_source_path(index):
			orphan_removable.append(index)
	check(orphan_removable == live_removable,
		"a recovered document allows exactly the same path removals as the live one (%d vs %d)" % [orphan_removable.size(), live_removable.size()])

	# 14. Schema-shaped artifacts with null or wrongly typed fields are refused
	# with a reason. Casting null (`int(null)`, `String(null)`, `bool(null)`)
	# raises a script error that aborts open() mid-validation, so the mutant
	# cases below must fail cleanly; the runner fails on any SCRIPT ERROR line.
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(orphan_slot)) as Dictionary
	check(not record.is_empty(), "the published slot parses as a record for mutation")
	var mutant_path := scratch.path_join("mutant.bzmag")
	var mutants: Array = [
		{"schema": null},
		{"recovery": null},
		{"recoveryClassification": null},
		{"editGeneration": null},
		{"stateFingerprint": null},
		{"baselineIdentity": null},
		{"tileTextureEdits": {"0": null}},
		{"originalFiles": {"braveliltoaster.bzn": null}},
		{"baseline": {"complete": null}},
		{"baseline": {"schema": null}},
	]
	for mutation: Dictionary in mutants:
		var copy: Dictionary = record.duplicate(true)
		for key: String in mutation:
			copy[key] = mutation[key]
		var out := FileAccess.open(mutant_path, FileAccess.WRITE)
		out.store_string(JSON.stringify(copy, "", true, true))
		out.close()
		var probe := Document.new()
		var opened: bool = probe.open(mutant_path)
		check(not opened and not probe.error.is_empty(),
			"a crafted artifact with %s is refused with a reason: %s" % [mutation.keys(), probe.error])
	DirAccess.remove_absolute(mutant_path)

	# 15. The save-path lock probe never trusts a malformed or oversized owner
	# record: a null token would otherwise be cast with String() downstream.
	var lock_dir := scratch.path_join("lock-probe.bzmag.lock")
	DirAccess.make_dir_recursive_absolute(lock_dir)
	var owner_file := FileAccess.open(lock_dir.path_join("owner"), FileAccess.WRITE)
	owner_file.store_string("{\"schema\": 1, \"pid\": 0, \"token\": null}")
	owner_file.close()
	check(Snapshots._read_lock_record(lock_dir).is_empty(),
		"a lock record with a null token is refused")
	var corrupt_owner := FileAccess.open(lock_dir.path_join("owner"), FileAccess.WRITE)
	corrupt_owner.store_string("{not json")
	corrupt_owner.close()
	check(Snapshots._read_lock_record(lock_dir).is_empty(),
		"a malformed lock record JSON is refused")
	var valid_owner := FileAccess.open(lock_dir.path_join("owner"), FileAccess.WRITE)
	valid_owner.store_string("{\"schema\": 1, \"pid\": 0, \"token\": \"abc\"}")
	valid_owner.close()
	check(not Snapshots._read_lock_record(lock_dir).is_empty(),
		"a well-formed lock record is accepted")
	var huge_owner := FileAccess.open(lock_dir.path_join("owner"), FileAccess.WRITE)
	huge_owner.seek(1024 * 1024)
	huge_owner.store_8(0)
	huge_owner.close()
	check(Snapshots._read_lock_record(lock_dir).is_empty(),
		"an oversized lock record is refused before being read")
	remove_tree(lock_dir)

	# 15b. A vanished source folder is a named refusal, never an engine error.
	var vanished_folder := scratch.path_join("vanished-folder")
	var vanished_map := Document.new()
	check(not vanished_map.open(vanished_folder.path_join("map.bzn"))
		and vanished_map.error.contains("does not exist"),
		"a missing source folder refuses with a named reason: " + vanished_map.error)
	check(Package.package_members_for(vanished_folder.path_join("map.bzn")).is_empty(),
		"package member discovery for a missing folder answers empty")
	finish()


func remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory != null:
		for name in directory.get_files():
			DirAccess.remove_absolute(path.path_join(name))
		for name in directory.get_directories():
			remove_tree(path.path_join(name))
	DirAccess.remove_absolute(path)


func record_members(folder: String) -> Dictionary:
	var bytes := {}
	for name in DirAccess.get_files_at(folder):
		bytes[name] = FileAccess.get_file_as_bytes(folder.path_join(name))
	return bytes


func test_failure(store, document: Document, root: String, mode: String, keep_latest: String, expected_edits: int, before_slots: PackedStringArray) -> void:
	store.failure = mode
	var outcome: String = store.publish(document, root, 3)
	check(outcome.is_empty() and not store.error.is_empty(), "injected " + mode + " failure refuses the publish with a reason")
	var slots_after := Store.slots(Store.project_dir(root, document.package.source_path))
	check(slots_after.size() == before_slots.size(), "the " + mode + " failure does not add or destroy slots")
	var recovery := Document.new()
	check(recovery.open(Store.latest(Store.project_dir(root, document.package.source_path)))
		and recovery.edits.size() == expected_edits, "after the " + mode + " failure the last confirmed copy still opens with every edit")
	check(Store.latest(Store.project_dir(root, document.package.source_path)) == keep_latest,
		"the " + mode + " failure leaves the newest previous good slot in place")
	store.failure = ""


func copy_package(source: String, target: String) -> String:
	DirAccess.make_dir_recursive_absolute(target)
	var stem := source.get_file().get_basename().to_lower()
	for name in DirAccess.get_files_at(source.get_base_dir()):
		if name.to_lower().get_basename() != stem and name.to_lower() != stem + "_load.dds":
			continue
		var copied := FileAccess.open(target.path_join(name), FileAccess.WRITE)
		copied.store_buffer(FileAccess.get_file_as_bytes(source.get_base_dir().path_join(name)))
		copied.close()
	return target


## Stage 4 race worker: one independent document of the shared package and
## one independent store, publishing concurrently with its sibling thread.
func _race_publish_worker(who: String, family: String, root: String, results: Dictionary, errors: Dictionary) -> void:
	var doc := Document.new()
	if not doc.open(family):
		errors[who] = "open failed: " + doc.error
		return
	doc.begin_stroke()
	doc.dab(Vector2(700.0 if who == "a" else 900.0, 512.0), 48, 12)
	doc.end_stroke()
	var race_store := Store.new()
	results[who] = race_store.publish(doc, root, 3)
	errors[who] = race_store.error


## NS22 F87-04 interleaving worker: publishes with its own document and store,
## pauses on the named lock probe phase until the main thread resumes it.
func _interleave_publish_worker(store: Store, source_path: String, root: String, flags: Dictionary, out: Dictionary, wait_attempts: int) -> void:
	var doc := Document.new()
	if not doc.open(source_path):
		out["error"] = "open failed: " + doc.error
		return
	store.lock_probe_hook = func(phase: String):
		if phase == String(flags.get("pause_phase", "")) and not bool(flags.get("paused", false)):
			flags["paused"] = true
			var deadline := Time.get_ticks_msec() + 30000
			while not bool(flags.get("resume", false)) and Time.get_ticks_msec() < deadline:
				OS.delay_msec(5)
	out["slot"] = store.publish(doc, root, 3, {}, wait_attempts)
	out["error"] = store.error


func _power_target_name(mode: String, phase: String) -> String:
	if mode == "project":
		return "power-%s.bzmag" % phase
	if mode == "recovery":
		return "recovery-%s.bzmag" % phase
	return "power-%s-%s" % [mode, phase]


func _spawn_stage_child(mode: String, fixture: String, target: String, ready: String, wait_path: String) -> int:
	OS.set_environment("BZMAG_RECOVERY_TEST_STAGE_READY", ready)
	OS.set_environment("BZMAG_RECOVERY_TEST_STAGE_WAIT", wait_path)
	var args := [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/stage_hold_child.gd", "--", mode, fixture, target,
	]
	var pid := OS.create_process(OS.get_executable_path(), args)
	OS.set_environment("BZMAG_RECOVERY_TEST_STAGE_READY", "")
	OS.set_environment("BZMAG_RECOVERY_TEST_STAGE_WAIT", "")
	return pid


func _wait_file_exists(path: String, pid: int, timeout_ms: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not FileAccess.file_exists(path) and Time.get_ticks_msec() < deadline and (pid <= 0 or OS.is_process_running(pid)):
		OS.delay_msec(25)
	return FileAccess.file_exists(path)


func _kill_child(pid: int) -> void:
	OS.kill(pid)
	var deadline := Time.get_ticks_msec() + 15000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(50)
	# Let the OS finish releasing the dead process's open owner marker handle.
	OS.delay_msec(400)


func _power_stage_dirs(directory: String) -> Array[String]:
	var found: Array[String] = []
	for name in DirAccess.get_directories_at(directory):
		if String(name).begins_with(".bzmag-"):
			found.append(String(name))
	found.sort()
	return found


func _power_stage_markers(directory: String) -> Array[String]:
	var found: Array[String] = []
	for name in DirAccess.get_files_at(directory):
		var text := String(name)
		if text.begins_with(".bzmag-") and text.ends_with(".owner"):
			found.append(text)
	found.sort()
	return found


func _wait_flag(flags: Dictionary, key: String, timeout_ms: int = 15000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not bool(flags.get(key, false)) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
	return bool(flags.get(key, false))


func finish() -> void:
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func check(condition: bool, description: String) -> bool:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
	return condition
