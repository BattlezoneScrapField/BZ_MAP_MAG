extends SceneTree
## Headless oracle for external map change detection (T-92 Wave D1).
## Runs entirely on fixtures under the scratch directory it is given.

const Watch := preload("res://core/external_change.gd")
const Package := preload("res://formats/map_package.gd")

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

	# 18. A settled deletion stays in the mandatory report instead of looking like
	# an empty conflict: the critical revalidation names the actual member.
	var dirsd := prepare("settled-deletion", {"map.bzn": "BZN-D", "map.ter": "TER-D", "map.trn": "TRN-D", "map.inf": "INF-D"})
	var watchsd := Watch.new()
	watchsd.watch(dirsd, baseline_of(dirsd, names), dirsd.path_join("map.bzn"))
	watchsd.poll(80000)
	DirAccess.remove_absolute(dirsd.path_join("map.inf"))
	watchsd.poll(82000)
	watchsd.poll(84000)
	var vd := watchsd.verify_now()
	check(Array(vd["unresolved_deleted"]).has("map.inf"), "verify_now reports an already-settled deletion")
	check(Array(vd["deleted"]).has("map.inf"), "the settled deletion is also in the legacy deleted list")
	check(vd["state"] == Watch.STATE_EXTERNAL_DELETED, "the settled deletion drives the report state")
	check("; ".join(Array(watchsd.describe(vd))).contains("map.inf"), "the diagnostics name the deleted member")
	var vd2 := watchsd.verify_now()
	check(Array(vd2["unresolved_deleted"]).has("map.inf"), "repeated revalidation keeps reporting the deletion")

	# 19. A settled addition stays visible to the next critical operation.
	var dirsa := prepare("settled-addition", {"map.bzn": "BZN-A", "map.ter": "TER-A", "map.trn": "TRN-A", "map.inf": "INF-A"})
	var watchsa := Watch.new()
	watchsa.watch(dirsa, baseline_of(dirsa, names), dirsa.path_join("map.bzn"))
	write_text(dirsa.path_join("map.wat"), "WAT-A")
	watchsa.poll(86000)
	watchsa.poll(88000)
	var va := watchsa.verify_now()
	check(Array(va["unresolved_added"]).has("map.wat"), "verify_now reports an already-adopted addition")
	check(va["state"] == Watch.STATE_EXTERNAL_ADDED, "the adopted addition drives the report state")
	check("; ".join(Array(watchsa.describe(va))).contains("map.wat"), "the diagnostics name the added member")

	# 20. Mixed modified/deleted/added state reports all three facts at once.
	var dirm := prepare("mixed", {"map.bzn": "BZN-M", "map.ter": "TER-M", "map.trn": "TRN-M", "map.inf": "INF-M"})
	var watchm := Watch.new()
	watchm.watch(dirm, baseline_of(dirm, names), dirm.path_join("map.bzn"))
	write_text(dirm.path_join("map.bzn"), "BZN-M-EXTERNAL")
	DirAccess.remove_absolute(dirm.path_join("map.trn"))
	write_text(dirm.path_join("map.wat"), "WAT-M")
	watchm.poll(90000)
	watchm.poll(92000)
	var vm := watchm.verify_now()
	check(Array(vm["unresolved_modified"]).has("map.bzn") and Array(vm["unresolved_deleted"]).has("map.trn") and Array(vm["unresolved_added"]).has("map.wat"), "a mixed conflict reports modified, deleted and added together")
	check(vm["state"] == Watch.STATE_EXTERNAL_MODIFIED, "the mixed conflict reports the highest severity")

	# 21. Reversion semantics: the disk returning to the documented bytes ends the
	# conflict instead of leaving a phantom unresolved entry.
	var dirr := prepare("reversion", {"map.bzn": "ORIGINAL", "map.ter": "TER-R", "map.trn": "TRN-R", "map.inf": "INF-R"})
	var watchr := Watch.new()
	watchr.watch(dirr, baseline_of(dirr, names), dirr.path_join("map.bzn"))
	write_text(dirr.path_join("map.bzn"), "ORIGINAL-PLUS")
	watchr.poll(94000)
	watchr.poll(96000)
	check(watchr.has_unresolved_conflict(), "the external modification is unresolved first")
	write_text(dirr.path_join("map.bzn"), "ORIGINAL")
	watchr.poll(98000)
	check(not watchr.has_unresolved_conflict(), "reverting to the documented bytes resolves the conflict")
	check(watchr.verify_now()["state"] == Watch.STATE_UNCHANGED, "the reverted document verifies clean")

	# 22. A deletion reverted to identical bytes also resolves.
	DirAccess.remove_absolute(dirr.path_join("map.ter"))
	watchr.poll(100000)
	watchr.poll(102000)
	check(watchr.has_unresolved_conflict(), "the deletion is unresolved first")
	write_text(dirr.path_join("map.ter"), "TER-R")
	var vrev := watchr.verify_now()
	check(not watchr.has_unresolved_conflict() and vrev["state"] == Watch.STATE_UNCHANGED, "restoring identical bytes resolves a deletion")

	# 23. An added member disappearing again resolves an unresolved addition.
	write_text(dirr.path_join("map.sky"), "SKY-R")
	watchr.poll(104000)
	watchr.poll(106000)
	check(Array(watchr.verify_now()["unresolved_added"]).has("map.sky"), "the addition is unresolved first")
	DirAccess.remove_absolute(dirr.path_join("map.sky"))
	var vr3 := watchr.verify_now()
	check(not watchr.has_unresolved_conflict() and vr3["state"] == Watch.STATE_UNCHANGED, "removing an added member resolves the addition")

	# 24. Audit candidate synchronization: a second hidden edit inside the debounce
	# window replaces the pending observation instead of restarting it forever.
	var dira2 := prepare("audit-sync", {"map.bzn": "BASE"})
	var watcha2 := Watch.new()
	watcha2.watch(dira2, baseline_of(dira2, ["map.bzn"]), dira2.path_join("map.bzn"))
	var tick := 120000
	for i in range(59):
		watcha2.poll(tick)
		tick += 1000
	# Same size and, on a coarse timestamp volume, the same mtime: only the
	# bounded audit can see these rewrites.
	write_text(dira2.path_join("map.bzn"), "EDIT")
	var ar1 := watcha2.poll(tick)
	tick += 1000
	check(Array(ar1["pending"]).has("map.bzn") or Array(ar1["modified"]).has("map.bzn"), "the first hidden edit enters the debounce window")
	write_text(dira2.path_join("map.bzn"), "LATE")
	var expected := FileAccess.get_sha256(dira2.path_join("map.bzn"))
	var sync_seen := false
	for i in range(6):
		var ar2 := watcha2.poll(tick)
		tick += 1000
		if Array(ar2["modified"]).has("map.bzn"):
			sync_seen = String(watcha2.unresolved.get("map.bzn", "")) == expected
			break
	check(sync_seen, "the settled hidden edit reports the freshest bytes, not the stale observation")

	# 25. Watch state does not leak across document identities.
	var dirx := prepare("reset-a", {"map.bzn": "XA"})
	var diry := prepare("reset-b", {"map.bzn": "YB"})
	var watchx := Watch.new()
	watchx.watch(dirx, baseline_of(dirx, ["map.bzn"]), dirx.path_join("map.bzn"))
	write_text(dirx.path_join("map.bzn"), "XA-CHANGED")
	watchx.poll(140000)
	watchx.watch(diry, baseline_of(diry, ["map.bzn"]), diry.path_join("map.bzn"))
	var ry := watchx.poll(141000)
	check(not watchx.has_unresolved_conflict(), "a new document identity starts without unresolved facts")
	check(not watchx.has_pending(), "a new document identity starts without pending candidates")
	check(ry["state"] == Watch.STATE_UNCHANGED and Array(ry["modified"]).is_empty(), "the previous document's pending edit does not leak into the next")

	# 26. Case-insensitive Windows paths: a differently cased map path resolves
	# the same package, and the recorded member names keep the on-disk casing so
	# the watcher hashes the real files.
	var dirc := prepare("case-path", {"map.bzn": "BZN-C", "map.ter": "TER-C", "map.trn": "TRN-C", "map.inf": "INF-C", "map.wat": "WAT-C"})
	var members_lower := Package.package_members_for(dirc.path_join("map.bzn"))
	var members_upper := Package.package_members_for(dirc.path_join("MAP.BZN"))
	check(members_lower.size() >= 4, "the package resolver finds the same-stem members")
	check(members_upper.size() == members_lower.size(), "a differently cased map path resolves the same package")
	check(members_upper.has("map.bzn") and members_upper.has("map.ter"), "a differently cased path keeps the on-disk member casing")

	# 27. A member rename is a deletion plus an addition, never a modification of
	# the renamed identity; a rename that leaves the package stem is only a
	# deletion.
	var dirn := prepare("rename", {"map.bzn": "BZN-N", "map.ter": "TER-N", "map.trn": "TRN-N", "map.inf": "INF-N", "map.wat": "WAT-N", "map.sky": "SKY-N"})
	var watchn := Watch.new()
	watchn.watch(dirn, baseline_of(dirn, ["map.bzn", "map.ter", "map.trn", "map.inf", "map.wat", "map.sky"]), dirn.path_join("map.bzn"))
	watchn.poll(150000)
	DirAccess.rename_absolute(dirn.path_join("map.sky"), dirn.path_join("map.des"))
	DirAccess.rename_absolute(dirn.path_join("map.wat"), dirn.path_join("map2.wat"))
	watchn.poll(152000)
	var rn := watchn.poll(154000)
	check(Array(rn["deleted"]).has("map.sky") and Array(rn["added"]).has("map.des"), "a same-stem rename is reported as a deletion plus an addition")
	check(Array(rn["deleted"]).has("map.wat"), "a renamed member that leaves the package is reported deleted")
	check(not Array(rn["added"]).has("map2.wat"), "a renamed file outside the package stem is not adopted")

	# 28. An INF reference introduced after the watch starts makes its companion a
	# package member, reported as an addition even when the companion has a
	# different stem.
	var diri := prepare("inf-reference", {"map.bzn": "BZN-I", "map.ter": "TER-I", "map.trn": "TRN-I", "map.inf": "INF-I"})
	var watchi := Watch.new()
	watchi.watch(diri, baseline_of(diri, names), diri.path_join("map.bzn"))
	watchi.poll(160000)
	write_text(diri.path_join("map.inf"), "[Description]\nmaptga = extra.tga\n")
	write_text(diri.path_join("extra.tga"), "TGA-EXTRA")
	watchi.poll(162000)
	var ri := watchi.poll(164000)
	check(Array(ri["added"]).has("extra.tga"), "a newly introduced INF companion is reported as a package addition")
	check(Array(ri["modified"]).has("map.inf"), "the INF change that introduced the reference is reported too")
