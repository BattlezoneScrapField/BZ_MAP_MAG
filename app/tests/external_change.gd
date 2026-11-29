extends SceneTree
## Headless oracle for external map change detection (T-92 Wave D1).
## Runs entirely on fixtures under the scratch directory it is given.

const Watch := preload("res://core/external_change.gd")

var failures := 0
var scratch := ""


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)


func write_text(path: String, text: String) -> void:
	var handle := FileAccess.open(path, FileAccess.WRITE)
	handle.store_string(text)
	handle.close()


func read_text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass a scratch directory.")
		quit(2)
		return
	scratch = args[0]
	DirAccess.make_dir_recursive_absolute(scratch)
	run_matrix()
	if failures == 0:
		print("FAILURES: 0")
		quit(0)
	else:
		print("FAILURES: ", failures)
		quit(1)


func prepare(name: String, files: Dictionary) -> String:
	var dir := scratch.path_join(name)
	DirAccess.make_dir_recursive_absolute(dir)
	for file_name: String in files:
		write_text(dir.path_join(file_name), String(files[file_name]))
	return dir


func baseline_of(dir: String, names: Array) -> Dictionary:
	var files := {}
	for name: String in names:
		files[name] = FileAccess.get_sha256(dir.path_join(name))
	return files


func run_matrix() -> void:
	var names := ["map.bzn", "map.ter", "map.inf"]

	# 1. A watched, untouched package reports nothing and does not hash.
	var dir := prepare("unchanged", {"map.bzn": "BZN-A", "map.ter": "TER-A", "map.inf": "INF-A"})
	var watch := Watch.new()
	watch.watch(dir, baseline_of(dir, names))
	var report := watch.poll(10000)
	check(report["scanned"] and report["state"] == Watch.STATE_UNCHANGED, "an untouched package is UNCHANGED")
	check(report["modified"].is_empty() and report["deleted"].is_empty() and report["added"].is_empty(), "an untouched package reports no findings")

	# 2. Poll interval throttles the scan.
	report = watch.poll(10100)
	check(not report["scanned"], "a poll inside the interval does not scan")
	report = watch.poll(12000)
	check(report["scanned"], "a poll after the interval scans")

	# 3. An external BZN edit is reported only after the debounce window.
	write_text(dir.path_join("map.bzn"), "BZN-EXTERNAL")
	report = watch.poll(14000)
	check(report["state"] == Watch.STATE_PENDING, "a fresh external edit is PENDING during the debounce window")
	check(report["modified"].is_empty(), "a pending edit is not announced yet")
	report = watch.poll(15000)
	check(report["state"] == Watch.STATE_EXTERNAL_MODIFIED, "the settled external edit is EXTERNAL_MODIFIED")
	check(Array(report["modified"]).has("map.bzn"), "the modified member is named")
	check(not Array(report["modified"]).has("map.ter"), "an untouched sibling is not named")
	check(Array(watch.describe(report)).size() > 0, "diagnostics are produced for a reported change")

	# 4. The same change is not re-announced on the next poll, and a reload adopts it.
	report = watch.poll(17000)
	check(report["state"] == Watch.STATE_UNCHANGED, "a settled external change is not re-announced")
	watch.adopt_after_reload(baseline_of(dir, names))
	report = watch.poll(20000)
	check(report["state"] == Watch.STATE_UNCHANGED, "a reloaded package is UNCHANGED")

	# 5. A self-write is never an external change and becomes the baseline.
	write_text(dir.path_join("map.ter"), "TER-SELF")
	watch.note_self_write("map.ter", FileAccess.get_sha256(dir.path_join("map.ter")))
	report = watch.poll(22000)
	check(report["state"] == Watch.STATE_SELF_WRITTEN, "an editor write is classified SELF_WRITTEN")
	check(report["modified"].is_empty(), "an editor write is not reported as external")
	report = watch.poll(24000)
	check(report["state"] == Watch.STATE_UNCHANGED, "an adopted self-write is quiet afterwards")

	# 6. A touch with identical content is not an external change.
	var before := read_text(dir.path_join("map.inf"))
	write_text(dir.path_join("map.inf"), before)
	report = watch.poll(26000)
	check(report["state"] == Watch.STATE_UNCHANGED, "a same-content rewrite is not an external change")
	check(not Array(report["modified"]).has("map.inf"), "a same-content rewrite is never reported as modified")
	# `touched` is only observable when the filesystem timestamp actually moved;
	# on a coarse-timestamp volume the rewrite is invisible, which is equally
	# correct because the content did not change.

	# 7. Deletion.
	DirAccess.remove_absolute(dir.path_join("map.inf"))
	report = watch.poll(28000)
	check(report["state"] == Watch.STATE_PENDING, "a deletion is PENDING first")
	report = watch.poll(30000)
	check(report["state"] == Watch.STATE_EXTERNAL_DELETED, "a settled deletion is EXTERNAL_DELETED")
	check(Array(report["deleted"]).has("map.inf"), "the deleted member is named")

	# 8. A relevant sidecar appearing is reported; an unrelated file is not.
	write_text(dir.path_join("map.lua"), "-- external script")
	report = watch.poll(32000)
	var pending_added := Array(report["pending"]).has("map.lua")
	report = watch.poll(34000)
	check(pending_added and Array(report["added"]).has("map.lua"), "a new tracked sidecar is reported after debounce")
	write_text(dir.path_join("notes.txt"), "not package data")
	report = watch.poll(37000)
	check(report["state"] == Watch.STATE_UNCHANGED, "an unrelated file is ignored")

	# 9. adopt_current_state() (a save) makes the on-disk state the baseline.
	var dir2 := prepare("saved", {"map.bzn": "BZN-1", "map.ter": "TER-1", "map.inf": "INF-1"})
	var watch2 := Watch.new()
	watch2.watch(dir2, baseline_of(dir2, names))
	write_text(dir2.path_join("map.bzn"), "BZN-2")
	watch2.adopt_current_state()
	report = watch2.poll(10000)
	check(report["state"] == Watch.STATE_UNCHANGED, "a save adopts the new bytes as the baseline")

	# 10. A corrupt/foreign folder never crashes the watcher.
	var watch3 := Watch.new()
	watch3.watch(scratch.path_join("does-not-exist"), {"map.bzn": "whatever"})
	report = watch3.poll(10000)
	check(report["state"] == Watch.STATE_UNCHANGED or report["state"] == Watch.STATE_PENDING, "a missing folder is reported without crashing")
