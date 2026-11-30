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
	var names := ["map.bzn", "map.ter", "map.inf", "map.trn"]

	# 1. A watched, untouched package reports nothing and does not hash.
	var dir := prepare("unchanged", {"map.bzn": "BZN-A", "map.ter": "TER-A", "map.inf": "INF-A", "map.trn": "TRN-A"})
	var watch := Watch.new()
	watch.watch(dir, baseline_of(dir, names), dir.path_join("map.bzn"))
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

	# 8. A relevant sidecar appearing is reported; an unrelated file is not. Use
	# a fresh package because case 7 deleted this one's INF companion.
	var dir8 := prepare("sidecar", {"map.bzn": "BZN-S", "map.ter": "TER-S", "map.trn": "TRN-S", "map.inf": "INF-S"})
	var watch8 := Watch.new()
	watch8.watch(dir8, baseline_of(dir8, names), dir8.path_join("map.bzn"))
	watch8.poll(32000)
	write_text(dir8.path_join("map.lua"), "-- external script")
	report = watch8.poll(34000)
	var pending_added := Array(report["pending"]).has("map.lua")
	report = watch8.poll(36000)
	check(pending_added and Array(report["added"]).has("map.lua"), "a new tracked sidecar is reported after debounce")
	write_text(dir8.path_join("notes.txt"), "not package data")
	report = watch8.poll(39000)
	check(report["state"] == Watch.STATE_UNCHANGED, "an unrelated file is ignored")

	# 9. adopt_current_state() (a save) makes the on-disk state the baseline.
	var dir2 := prepare("saved", {"map.bzn": "BZN-1", "map.ter": "TER-1", "map.inf": "INF-1", "map.trn": "TRN-1"})
	var watch2 := Watch.new()
	watch2.watch(dir2, baseline_of(dir2, names), dir2.path_join("map.bzn"))
	write_text(dir2.path_join("map.bzn"), "BZN-2")
	watch2.adopt_current_state()
	report = watch2.poll(10000)
	check(report["state"] == Watch.STATE_UNCHANGED, "a save adopts the new bytes as the baseline")


	# 11. Package membership is authoritative, not a directory-wide extension scan.
	var dirp := prepare("membership", {"map.bzn": "BZN", "map.ter": "TER", "map.trn": "TRN", "map.inf": "INF"})
	var companions := {"map.wat": "WAT", "map.des": "DES", "map.tga": "TGA", "map.odf": "ODF", "map.aip": "AIP"}
	for name: String in companions:
		write_text(dirp.path_join(name), String(companions[name]))
	write_text(dirp.path_join("other.bzn"), "OTHER")
	var watchp := Watch.new()
	watchp.watch(dirp, baseline_of(dirp, ["map.bzn", "map.ter", "map.trn", "map.inf"]), dirp.path_join("map.bzn"))
	watchp.poll(40000)
	var rp := watchp.poll(42000)
	check(not Array(rp["added"]).has("other.bzn"), "an unrelated BZN in the same folder is not a package addition")
	for name: String in companions:
		check(Array(rp["added"]).has(name), "same-stem %s companion is a package addition" % name.get_extension())

	# 12. A timestamp-preserving content change is caught by the bounded audit and
	# remains an unresolved conflict after the notification is settled.
	var dira := prepare("audit", {"map.bzn": "AAAA"})
	var watcha := Watch.new()
	watcha.watch(dira, baseline_of(dira, ["map.bzn"]), dira.path_join("map.bzn"))
	watcha.poll(50000)
	write_text(dira.path_join("map.bzn"), "BBBB")
	var audit_seen := false
	for i in range(62):
		var ar := watcha.poll(52000 + i * 1000)
		if ar["state"] == Watch.STATE_EXTERNAL_MODIFIED and Array(ar["modified"]).has("map.bzn"):
			audit_seen = true
	check(audit_seen, "same-size timestamp-preserving edit is detected by the bounded content audit")
	check(watcha.has_unresolved_conflict(), "a confirmed external change stays unresolved after announcement")
	check(String(watcha.original_baseline.get("map.bzn", "")) == String(watcha.baseline.get("map.bzn", "")), "the original baseline is not replaced by observed disk bytes")
	check(String(watcha.unresolved.get("map.bzn", "")) != String(watcha.baseline.get("map.bzn", "")), "observed bytes are held as a distinct pending conflict")

	# 13. Mandatory verification before a critical operation sees a hidden edit
	# immediately, without waiting for the periodic audit.
	var dirv := prepare("verify", {"map.bzn": "CCCC"})
	var watchv := Watch.new()
	watchv.watch(dirv, baseline_of(dirv, ["map.bzn"]), dirv.path_join("map.bzn"))
	write_text(dirv.path_join("map.bzn"), "DDDD")
	var vr := watchv.verify_now()
	check(Array(vr["modified"]).has("map.bzn"), "verify_now detects a hidden content change without polling")
	check(watchv.has_unresolved_conflict(), "verify_now records the unresolved conflict")

	# 14. A known conflict is still reported by every critical revalidation, and
	# a persistent deletion stays unresolved instead of vanishing with the poll.
	write_text(dirv.path_join("map.bzn"), "EEEE")
	var vr2 := watchv.verify_now()
	check(Array(vr2["modified"]).has("map.bzn"), "verify_now re-reports an already-known conflict")
	var dirq := prepare("delete-conflict", {"map.bzn": "BZN", "map.ter": "TER", "map.trn": "TRN", "map.inf": "INF"})
	var watchq := Watch.new()
	watchq.watch(dirq, baseline_of(dirq, ["map.bzn", "map.ter", "map.trn", "map.inf"]), dirq.path_join("map.bzn"))
	watchq.poll(60000)
	DirAccess.remove_absolute(dirq.path_join("map.inf"))
	watchq.poll(62000)
	watchq.poll(64000)
	check(watchq.has_unresolved_conflict(), "a confirmed deletion stays unresolved after it is announced once")
	check(watchq.unresolved.has("map.inf"), "the deleted member is held in the unresolved set")

	# 15. A package member added after the watch started is visible to the
	# mandatory revalidation, not only to the next periodic poll.
	var dirw := prepare("verify-addition", {"map.bzn": "BZN-W", "map.ter": "TER-W", "map.trn": "TRN-W", "map.inf": "INF-W"})
	var watchw := Watch.new()
	watchw.watch(dirw, baseline_of(dirw, ["map.bzn", "map.ter", "map.trn", "map.inf"]), dirw.path_join("map.bzn"))
	write_text(dirw.path_join("map.wat"), "WAT-NEW")
	var vw := watchw.verify_now()
	check(Array(vw["added"]).has("map.wat"), "verify_now reports a newly added package companion")
	check(watchw.unresolved.has("map.wat"), "the added companion is held as an unresolved conflict")
	check(watchw.baseline.has("map.wat"), "the added companion joins the observed baseline for recovery")

	# 16. The conflict signature changes when the same member changes again, so
	# identical prose cannot suppress a second distinct change. Different sizes
	# force the metadata path; an equal-size same-tick rewrite is the audit case.
	var dirs := prepare("signature", {"map.bzn": "SIG-1", "map.ter": "T", "map.trn": "R", "map.inf": "I"})
	var watchs := Watch.new()
	watchs.watch(dirs, baseline_of(dirs, ["map.bzn", "map.ter", "map.trn", "map.inf"]), dirs.path_join("map.bzn"))
	write_text(dirs.path_join("map.bzn"), "SIG-VALUE-2")
	watchs.poll(70000)
	watchs.poll(72000)
	var sig1 := watchs.conflict_signature()
	write_text(dirs.path_join("map.bzn"), "SIG-VALUE-THREE")
	watchs.poll(74000)
	watchs.poll(76000)
	var sig2 := watchs.conflict_signature()
	check(sig1 != "" and sig2 != "" and sig1 != sig2, "a second distinct change produces a different conflict signature")
	check(watchs.verify_now()["state"] == Watch.STATE_EXTERNAL_MODIFIED, "the revalidated change is still EXTERNAL_MODIFIED")

	# 17. A corrupt/foreign folder never crashes the watcher.
	var watch3 := Watch.new()
	watch3.watch(scratch.path_join("does-not-exist"), {"map.bzn": "whatever"})
	report = watch3.poll(10000)
	check(report["state"] == Watch.STATE_UNCHANGED or report["state"] == Watch.STATE_PENDING, "a missing folder is reported without crashing")
