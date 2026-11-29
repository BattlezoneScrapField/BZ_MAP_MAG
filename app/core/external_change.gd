extends RefCounted
## Detects changes another tool made to an open map package.
##
## A document records the SHA-256 of every package member when it opens
## (`MapPackage.files`), and that is the baseline here. Polling stays cheap: a
## member is only hashed when its size or modification time differs from the last
## observation, so an untouched map costs one stat per file per poll.
##
## Three outcomes must never be confused, which is why content identity — not a
## timestamp — decides:
##   * an unchanged file, including one whose timestamp moved (a touch or copy),
##   * a write this editor performed itself (recorded through note_self_write and
##     adopted into the baseline),
##   * a genuine external change, reported only after it is stable for the
##     debounce window so a half-written file is never announced.
##
## Nothing in this file touches the document or the disk: it reports, the caller
## decides. Deletion and addition are reported too, because a sidecar that
## disappears changes what the package means just as much as an edited BZN.

const STATE_UNCHANGED := "UNCHANGED"
const STATE_PENDING := "PENDING"
const STATE_EXTERNAL_MODIFIED := "EXTERNAL_MODIFIED"
const STATE_EXTERNAL_DELETED := "EXTERNAL_DELETED"
const STATE_EXTERNAL_ADDED := "EXTERNAL_ADDED"
const STATE_SELF_WRITTEN := "SELF_WRITTEN"

## Package members the editor reads or preserves. A file outside this set is not
## part of the package contract and is never reported as an external addition.
const TRACKED_SIDECAR_EXTENSIONS := ["bzn", "ter", "inf", "lua", "dll", "trn", "dds", "png", "material", "sky", "env"]

var folder := ""
## member name -> SHA-256 captured at open or after the last self-write.
var baseline: Dictionary = {}
## member name -> {size, mtime} observed last time the content matched.
var _meta: Dictionary = {}
## member name -> SHA-256 this editor wrote and has not yet adopted as baseline.
var self_writes: Dictionary = {}
## member name -> {sha, deleted, first_seen_ms}; cleared as soon as the file
## stops matching the pending observation.
var _candidates: Dictionary = {}
var poll_interval_ms := 1000
var debounce_ms := 800
var _last_poll_ms := -100000000
var _last_state := STATE_UNCHANGED


## Starts watching `dir` for the members in `files` (name -> SHA-256).
func watch(dir: String, files: Dictionary) -> void:
	folder = dir.simplify_path()
	baseline = files.duplicate()
	self_writes.clear()
	_candidates.clear()
	_meta.clear()
	for name: String in baseline:
		_meta[name] = _observe(folder.path_join(name))
	_last_poll_ms = -100000000
	_last_state = STATE_UNCHANGED


## Records a member this editor just wrote. The write is not reported as an
## external change; it is adopted into the baseline on the next poll.
func note_self_write(name: String, sha256: String) -> void:
	self_writes[name] = sha256.to_lower()
	_candidates.erase(name)


## Adopts whatever is on disk now as the new baseline. Called after a save or
## export, when the editor itself produced the current bytes.
func adopt_current_state() -> void:
	for name: String in baseline.keys():
		var path := folder.path_join(name)
		var observation := _observe(path)
		var sha := String(observation.get("sha", "")) if bool(observation.get("exists", false)) else ""
		baseline[name] = sha
		_meta[name] = observation
	self_writes.clear()
	_candidates.clear()
	_last_state = STATE_UNCHANGED


func state() -> String:
	return _last_state


## True while an observed change has not yet survived the debounce window.
func has_pending() -> bool:
	return not _candidates.is_empty()


## Returns a report:
##   state    - the highest-severity outcome of this poll
##   modified - members whose content differs from the baseline
##   deleted  - members present in the baseline that are gone
##   added    - tracked sidecars present now that the baseline never had
##   touched  - members whose content matched but whose metadata moved
##   scanned  - false when the poll interval has not elapsed
func poll(now_ms: int) -> Dictionary:
	var report := {
		"state": STATE_UNCHANGED,
		"modified": PackedStringArray(),
		"deleted": PackedStringArray(),
		"added": PackedStringArray(),
		"touched": PackedStringArray(),
		"pending": PackedStringArray(),
		"scanned": false,
	}
	if folder.is_empty():
		return report
	if now_ms - _last_poll_ms < poll_interval_ms:
		report["state"] = _last_state
		return report
	_last_poll_ms = now_ms
	report["scanned"] = true

	for name: String in baseline.keys():
		var path := folder.path_join(name)
		var stat := _stat(path)
		var exists := bool(stat.get("exists", false))
		if not exists:
			if _confirm_candidate(name, "", true, now_ms):
				report["deleted"].append(name)
				# A confirmed deletion leaves the baseline so it is announced once;
				# a reappearing file is then reported as an addition.
				baseline.erase(name)
				_meta[name] = stat
			elif _candidates.has(name):
				report["pending"].append(name)
			continue
		var known: Dictionary = _meta.get(name, {})
		var unchanged_meta := int(known.get("size", -1)) == int(stat.get("size", -2)) \
			and int(known.get("mtime", -1)) == int(stat.get("mtime", -2))
		if unchanged_meta:
			_candidates.erase(name)
			continue
		var sha := FileAccess.get_sha256(path)
		if sha == String(baseline.get(name, "")):
			# Content is identical: a touch, a copy, or a rewrite that changed
			# nothing. Adopt the new metadata, report nothing.
			stat["sha"] = sha
			_meta[name] = stat
			_candidates.erase(name)
			report["touched"].append(name)
			continue
		if self_writes.has(name) and String(self_writes[name]) == sha:
			baseline[name] = sha
			stat["sha"] = sha
			_meta[name] = stat
			self_writes.erase(name)
			_candidates.erase(name)
			report["state"] = _raise(report["state"], STATE_SELF_WRITTEN)
			continue
		if _confirm_candidate(name, sha, false, now_ms):
			report["modified"].append(name)
		else:
			report["pending"].append(name)

	for name: String in _scan_additions():
		if baseline.has(name):
			continue
		var observation := _observe(folder.path_join(name))
		if _confirm_candidate(name, String(observation.get("sha", "")), false, now_ms):
			report["added"].append(name)
			# Adopt the addition so the same file is announced once. A later edit
			# of it is then compared against what was reported.
			baseline[name] = String(observation.get("sha", ""))
			_meta[name] = observation
		else:
			report["pending"].append(name)

	if not report["modified"].is_empty():
		report["state"] = STATE_EXTERNAL_MODIFIED
	elif not report["deleted"].is_empty():
		report["state"] = _raise(report["state"], STATE_EXTERNAL_DELETED)
	elif not report["added"].is_empty():
		report["state"] = _raise(report["state"], STATE_EXTERNAL_ADDED)
	if report["state"] == STATE_UNCHANGED and not report["pending"].is_empty():
		report["state"] = STATE_PENDING
	_last_state = String(report["state"])
	return report


## Adopts a reported external change as the new baseline. Called after the caller
## reloads the package from disk.
func adopt_after_reload(files: Dictionary) -> void:
	watch(folder, files)


## Human-readable diagnostics for the report, one line per finding.
func describe(report: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for name: String in report.get("modified", PackedStringArray()):
		lines.append("%s changed on disk" % name)
	for name: String in report.get("deleted", PackedStringArray()):
		lines.append("%s was removed from the map folder" % name)
	for name: String in report.get("added", PackedStringArray()):
		lines.append("%s appeared in the map folder" % name)
	for name: String in report.get("touched", PackedStringArray()):
		lines.append("%s was rewritten with identical content" % name)
	for name: String in report.get("pending", PackedStringArray()):
		lines.append("%s is still being written" % name)
	return lines


func _confirm_candidate(name: String, sha: String, deleted: bool, now_ms: int) -> bool:
	var candidate: Dictionary = _candidates.get(name, {})
	var same := not candidate.is_empty() \
		and String(candidate.get("sha", "")) == sha \
		and bool(candidate.get("deleted", false)) == deleted
	if not same:
		_candidates[name] = {"sha": sha, "deleted": deleted, "first_seen_ms": now_ms}
		return false
	if now_ms - int(candidate.get("first_seen_ms", now_ms)) < debounce_ms:
		return false
	# The change is stable. Remember the observation and drop the candidate so a
	# second poll reports the same settled state rather than re-announcing it.
	_meta[name] = _observe(folder.path_join(name))
	_candidates.erase(name)
	return true


func _scan_additions() -> PackedStringArray:
	var found := PackedStringArray()
	var handle := DirAccess.open(folder)
	if handle == null:
		return found
	for name_v in handle.get_files():
		var name := String(name_v)
		if baseline.has(name):
			continue
		if name.get_extension().to_lower() in TRACKED_SIDECAR_EXTENSIONS:
			found.append(name)
	return found


## Metadata only: one call per file per poll. No content is read, so an untouched
## package costs a stat per member and nothing else.
func _stat(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "size": -1, "mtime": -1, "sha": ""}
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null:
		return {"exists": false, "size": -1, "mtime": -1, "sha": ""}
	var size := handle.get_length()
	handle.close()
	return {"exists": true, "size": size, "mtime": FileAccess.get_modified_time(path), "sha": ""}


## Stat plus content identity. Used for a member whose metadata already moved,
## for the baseline, and after a reload.
func _observe(path: String) -> Dictionary:
	var observation := _stat(path)
	if bool(observation.get("exists", false)):
		observation["sha"] = FileAccess.get_sha256(path)
	return observation


func _raise(current: String, candidate: String) -> String:
	var order := {
		STATE_UNCHANGED: 0,
		STATE_SELF_WRITTEN: 1,
		STATE_PENDING: 2,
		STATE_EXTERNAL_ADDED: 3,
		STATE_EXTERNAL_DELETED: 4,
		STATE_EXTERNAL_MODIFIED: 5,
	}
	if int(order.get(candidate, 0)) > int(order.get(current, 0)):
		return candidate
	return current
