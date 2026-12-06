extends SceneTree
## Independent-process witness for target-lock ownership.
##
## Three separate OS processes observe the same stale lock behind a test-only
## barrier and are released together. Exactly one may take the lock; the other
## two must leave the live replacement untouched. The same run proves that a
## fresh ownerless lock is busy, an old ownerless lock is reclaimed, and release
## is bound to the exact ownership generation. No map fixture is needed: the
## target lock is derived from a .bzmag path and acquisition never reads the
## target itself.

const Snapshots := preload("res://bridge/snapshots.gd")

var failures := 0
var scratch := ""


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func spawn_contender(target: String, result_path: String, ready: String, wait: String, hold_ms: int) -> int:
	OS.set_environment("BZMAG_RECOVERY_TEST_LOCK_READY", ready)
	OS.set_environment("BZMAG_RECOVERY_TEST_LOCK_WAIT", wait)
	var args := [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/recovery_lock_child.gd",
		"--", target, result_path, str(hold_ms),
	]
	var pid := OS.create_process(OS.get_executable_path(), args)
	OS.set_environment("BZMAG_RECOVERY_TEST_LOCK_READY", "")
	OS.set_environment("BZMAG_RECOVERY_TEST_LOCK_WAIT", "")
	return pid


func wait_ready(path: String, pid: int, label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 90000
	while not FileAccess.file_exists(path) and Time.get_ticks_msec() < deadline and (pid <= 0 or OS.is_process_running(pid)):
		OS.delay_msec(25)
	if not FileAccess.file_exists(path):
		check(false, label)
		return false
	check(true, label)
	return true


func kill_child(pid: int) -> void:
	OS.kill(pid)
	var deadline := Time.get_ticks_msec() + 15000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(50)


func write_json(path: String, value: Variant) -> void:
	var handle := FileAccess.open(path, FileAccess.WRITE)
	handle.store_string(JSON.stringify(value, "", true, true))
	handle.close()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass an existing scratch directory.")
		quit(2)
		return
	scratch = String(args[0])
	DirAccess.make_dir_recursive_absolute(scratch)
	run_race()
	run_interrupted()
	run_generation()
	run_publication()
	run_interleaving()
	run_short_alias()
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func run_race() -> void:
	var race_dir := scratch.path_join("lock-race")
	DirAccess.make_dir_recursive_absolute(race_dir)
	var target := race_dir.path_join("project.bzmag")
	var lock := Snapshots.target_lock_path(target)
	DirAccess.make_dir_recursive_absolute(lock)
	write_json(lock.path_join("owner"), {"schema": 1, "pid": 999999, "token": "stale-owner"})
	check(not OS.is_process_running(999999), "the stale lock names a process that is not running")
	var contenders: Array[int] = []
	var results: Array[String] = []
	var readies: Array[String] = []
	var waits: Array[String] = []
	for index in 3:
		var result_path := scratch.path_join("race-result-%d.json" % index)
		var ready_path := scratch.path_join("race-ready-%d" % index)
		var wait_path := scratch.path_join("race-wait-%d" % index)
		results.append(result_path)
		readies.append(ready_path)
		waits.append(wait_path)
		contenders.append(spawn_contender(target, result_path, ready_path, wait_path, 2500))
	var all_waiting := true
	for ready_path in readies:
		if not wait_ready(ready_path, 0, "a contender observes the stale lock"):
			all_waiting = false
	if not all_waiting:
		for pid in contenders:
			kill_child(pid)
		return
	for wait_path in waits:
		var gate := FileAccess.open(wait_path, FileAccess.WRITE)
		gate.store_string("go")
		gate.close()
	var result_deadline := Time.get_ticks_msec() + 60000
	for result_path in results:
		while not FileAccess.file_exists(result_path) and Time.get_ticks_msec() < result_deadline:
			OS.delay_msec(25)
	var acquired := 0
	var refused := 0
	var winner := {}
	for result_path in results:
		if not FileAccess.file_exists(result_path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(result_path))
		if parsed is Dictionary and bool((parsed as Dictionary).get("acquired", false)):
			acquired += 1
			winner = parsed
		else:
			refused += 1
	check(acquired == 1 and refused == 2, "exactly one of three independent processes takes the stale lock (acquired=%d refused=%d)" % [acquired, refused])
	check(not winner.is_empty() and String(winner.get("lock", "")) == lock,
		"the single winner holds the canonical target lock")
	for pid in contenders:
		var exit_deadline := Time.get_ticks_msec() + 30000
		while OS.is_process_running(pid) and Time.get_ticks_msec() < exit_deadline:
			OS.delay_msec(25)
	check(DirAccess.dir_exists_absolute(lock), "release leaves the stale owner for the next acquisition")
	var record_after_release: Variant = JSON.parse_string(FileAccess.get_file_as_string(lock.path_join("owner")))
	check(record_after_release is Dictionary and not String((record_after_release as Dictionary).get("token", "")).is_empty() \
		and int((record_after_release as Dictionary).get("pid", 0)) == int(winner.get("pid", -1)),
		"the released owner record keeps the winner's exact generation")
	var reclaimer := Snapshots.new()
	var reclaimed := reclaimer._acquire_target_lock(target)
	check(not reclaimed.is_empty(), "the next acquisition reclaims the released owner exactly once")
	reclaimer._release_target_lock(reclaimed)
	check(DirAccess.dir_exists_absolute(lock), "the reclaimer's release is likewise non-destructive")
	check(not FileAccess.file_exists(target), "the takeover witness never published an artifact")


func run_interrupted() -> void:
	var interrupted_dir := scratch.path_join("interrupted")
	DirAccess.make_dir_recursive_absolute(interrupted_dir)
	var target := interrupted_dir.path_join("project.bzmag")
	var lock := Snapshots.target_lock_path(target)
	DirAccess.make_dir_recursive_absolute(lock)
	var early := Snapshots.new()
	check(early._acquire_target_lock(target).is_empty(),
		"a fresh ownerless lock is treated as busy, not stale")
	OS.delay_msec(6000)
	var late := Snapshots.new()
	var acquired := late._acquire_target_lock(target)
	check(not acquired.is_empty(), "the interrupted ownerless lock is reclaimed after the grace period")
	late._release_target_lock(acquired)
	check(DirAccess.dir_exists_absolute(lock), "the reclaimed lock's release leaves a reclaimable owner")
	var again := Snapshots.new()
	var reacquired := again._acquire_target_lock(target)
	check(not reacquired.is_empty(), "the next acquisition reclaims the released owner again")
	again._release_target_lock(reacquired)


func run_generation() -> void:
	var generation_dir := scratch.path_join("generation")
	DirAccess.make_dir_recursive_absolute(generation_dir)
	var target := generation_dir.path_join("project.bzmag")
	var holder := Snapshots.new()
	var held := holder._acquire_target_lock(target)
	check(not held.is_empty(), "the ownership generation acquires the target")
	var second := Snapshots.new()
	check(second._acquire_target_lock(target).is_empty(),
		"a live ownership generation refuses a second owner")
	var foreign := FileAccess.open(held.path_join("owner"), FileAccess.WRITE)
	foreign.store_string(JSON.stringify({"schema": 1, "pid": OS.get_process_id(), "token": "foreign-generation"}))
	foreign.close()
	holder._release_target_lock(held)
	check(DirAccess.dir_exists_absolute(held), "release refuses a lock whose generation changed")
	var foreign_record: Variant = JSON.parse_string(FileAccess.get_file_as_string(held.path_join("owner")))
	check(foreign_record is Dictionary and String((foreign_record as Dictionary).get("token", "")) == "foreign-generation",
		"the foreign lock record is preserved byte-exact")
	DirAccess.remove_absolute(held.path_join("owner"))
	DirAccess.remove_absolute(held)


func run_publication() -> void:
	var publication_dir := scratch.path_join("publication")
	DirAccess.make_dir_recursive_absolute(publication_dir)
	var record_path := publication_dir.path_join("owner")
	var writer := Snapshots.new()
	var payload := JSON.stringify({"schema": 1, "pid": OS.get_process_id(), "token": "publication-token"})
	var handle := FileAccess.open(record_path, FileAccess.WRITE)
	handle.store_string(payload)
	handle.close()
	check(writer.owner_record_matches(record_path, payload), "an exact owner record verifies as published")
	var short := FileAccess.open(record_path, FileAccess.WRITE)
	short.store_string(payload.substr(0, maxi(1, payload.length() / 2)))
	short.close()
	check(not writer.owner_record_matches(record_path, payload), "a short owner write is not an acquisition")
	var replaced := FileAccess.open(record_path, FileAccess.WRITE)
	replaced.store_string(payload.replace("publication-token", "replaced-token-x"))
	replaced.close()
	check(not writer.owner_record_matches(record_path, payload), "a replaced owner generation is not an acquisition")
	DirAccess.remove_absolute(record_path)
	check(not writer.owner_record_matches(record_path, payload), "a missing owner record is not an acquisition")


func run_interleaving() -> void:
	var interleave_dir := scratch.path_join("interleaving")
	DirAccess.make_dir_recursive_absolute(interleave_dir)
	var target := interleave_dir.path_join("project.bzmag")
	var old_owner := Snapshots.new()
	var old_held := old_owner._acquire_target_lock(target)
	check(not old_held.is_empty(), "the old generation acquires before the interleaving")
	old_owner._release_target_lock(old_held)
	check(DirAccess.dir_exists_absolute(old_held), "the old generation's release leaves a stale owner")
	var new_owner := Snapshots.new()
	var new_held := new_owner._acquire_target_lock(target)
	check(not new_held.is_empty() and new_held == old_held, "the new generation reclaims the same canonical path")
	var before := FileAccess.get_file_as_string(new_held.path_join("owner"))
	# The old release is called again after its handle is gone; it must not touch
	# the new generation's record or directory.
	old_owner._release_target_lock(old_held)
	var after := FileAccess.get_file_as_string(new_held.path_join("owner"))
	check(before == after, "an old release cannot change the new owner record")
	check(DirAccess.dir_exists_absolute(new_held), "an old release cannot remove the new lock directory")
	new_owner._release_target_lock(new_held)


func run_short_alias() -> void:
	var alias_root := scratch.path_join("alias-root")
	var outside := scratch.path_join("outside-long-directory-name")
	DirAccess.make_dir_recursive_absolute(alias_root)
	DirAccess.make_dir_recursive_absolute(outside)
	var sentinel := outside.path_join("sentinel.txt")
	var handle := FileAccess.open(sentinel, FileAccess.WRITE)
	handle.store_string("keep")
	handle.close()
	var output: Array = []
	var cmd := "for %I in (\"" + outside.replace("/", "\\") + "\") do @echo %~sI"
	var status := OS.execute("cmd.exe", ["/c", cmd], output, true)
	var short_path := ""
	if status == 0 and not output.is_empty():
		short_path = String(output[0]).strip_edges()
	if short_path.is_empty() or short_path.to_lower() == outside.to_lower():
		print("SKIP the host exposes no 8.3 short name for the containment fixture")
		DirAccess.remove_absolute(sentinel)
		DirAccess.remove_absolute(outside)
		DirAccess.remove_absolute(alias_root)
		return
	var writer := Snapshots.new()
	check(not Snapshots._within_tree(short_path, alias_root), "an 8.3 alias of an outside directory is outside the lexical boundary")
	writer.remove_tree(short_path, alias_root)
	check(FileAccess.file_exists(sentinel), "cleanup through an 8.3 alias cannot remove the outside directory")
	DirAccess.remove_absolute(sentinel)
	DirAccess.remove_absolute(outside)
	DirAccess.remove_absolute(alias_root)
