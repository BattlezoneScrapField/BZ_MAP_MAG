extends RefCounted
## Project autosaves, transactionally published outside the source map folder.
##
## The store keeps immutable slot files (slot-<sequence>-<UTC>-<nonce>.bzmag)
## inside a per-project identity folder under the autosave root. Slots are never
## renamed over each other: a new autosave is written to a stage file, verified
## by a full project re-open, atomically renamed to its own unique slot name,
## and only then are older slots pruned. At any interruption point the newest
## previous good recovery copy survives, and the source map folder is never
## touched. The manifest is advisory; slots are self-describing.

const Snapshots := preload("res://bridge/snapshots.gd")
const Document := preload("res://core/map_document.gd")
const RecoveryState := preload("res://formats/recovery_state.gd")

const DEFAULT_ROOT := "user://autosaves"
const MANIFEST := "manifest.json"
const MANIFEST_STAGE := "manifest.json.stage"
const SLOT_PREFIX := "slot-"
const STAGE_PREFIX := "stage-"
const DRAFT_SUFFIX := ".draft.json"
const SAVE_STAGE_DIR := ".bzmag-"
const PUBLISH_LOCK_DIR := ".publish-lock"
const PUBLISH_LOCK_OWNERLESS_GRACE_SECONDS := 5.0
const PUBLISH_LOCK_WAIT_ATTEMPTS := 240
const PUBLISH_LOCK_WAIT_MS := 25
const SCHEMA := 2
const DRAFT_SCHEMA := 1

const SLOT_PATTERN := "^slot-([0-9]{10})-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{32}\\.bzmag$"

var error := ""
## Last conflict-snapshot recovery metadata (publish_conflict_snapshot).
var snapshot_classification := ""
var snapshot_reason := ""
var snapshot_dependencies: Array = []
var _publish_lock_handle: FileAccess = null
var _publish_lock_token := ""
## Failure injection for tests only. One of "", "write", "corrupt", "verify",
## "publish", "crash", "prune": each one aborts at a real checkpoint of the
## protocol instead of fabricating results.
var failure := ""
## Deterministic interleaving hook for tests only (NS22 F87-04). Called with
## the phase name AFTER the code observed the lock state and BEFORE it acts on
## that observation, so a test can pause a reclaimer and let another contender
## complete a reclaim or a successor generation acquire the lock. Production
## never sets it. Safe on the supported Windows/NTFS filesystem because an
## active owner keeps the owner record open for writing and Windows refuses
## delete/rename of an open file (verified by DirAccess.remove_absolute failing
## while the handle is open): a delayed reclaimer cannot unlink a successor's
## owner record or remove its non-empty lock directory.
var lock_probe_hook: Callable = Callable()
## NS23 Wave A (F88-03): the worker reports its current transaction phase to
## the owning editor through this hook (production background jobs set it; a
## synchronous publish leaves it unset).
var phase_hook: Callable = Callable()
## NS23 Wave A (F88-03): safe-boundary cancellation request from the owning
## editor (quit while a background publication is running). A cancellation is
## honored only before the publication rename; after that the snapshot is
## already a committed artifact and the remaining manifest/prune completes.
var cancel_check: Callable = Callable()
## True when the last publication attempt was aborted by cancel_check().
var cancelled := false


static func _profile_add(profile: Variant, key: String, start_usec: int) -> void:
	if profile != null and profile is Dictionary:
		profile[key] = int(profile.get(key, 0)) + int(Time.get_ticks_usec() - start_usec)


func _lock_probe(phase: String) -> void:
	if lock_probe_hook.is_valid():
		lock_probe_hook.call(phase)


func _phase(name: String) -> void:
	if phase_hook.is_valid():
		phase_hook.call(name)


func _cancel_requested() -> bool:
	return cancel_check.is_valid() and bool(cancel_check.call())


## Abort before any recovery artifact was changed. Safe at every boundary
## before the publication rename: the previous generation is untouched.
func _abort_cancelled() -> bool:
	if not _cancel_requested():
		return false
	cancelled = true
	error = "Autosave cancelled before publication; previous recovery data kept."
	return true


## Stable project identity: the map stem plus a digest of the normalized
## source path, so maps sharing a basename never collide.
static func digest(bytes: PackedByteArray) -> String:
	# HashingContext.update refuses a zero-length buffer with an engine
	# ERROR. An empty input has no identity to digest; answer empty instead
	# (callers already treat an empty project key as "no project identity").
	if bytes.is_empty():
		return ""
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	context.update(bytes)
	var finish: PackedByteArray = context.finish()
	return String(finish.hex_encode())


static func project_key(source_path: String) -> String:
	var normalized := source_path.simplify_path()
	return digest(normalized.to_utf8_buffer()).substr(0, 16)


static func project_dir(root: String, source_path: String) -> String:
	var stem := source_path.get_file().get_basename()
	return root.path_join("%s-%s" % [stem, project_key(source_path)])


static func timestamp_name() -> String:
	var utc: Dictionary = Time.get_datetime_dict_from_system(true)
	return "%04d%02d%02dT%02d%02d%02dZ" % [utc.year, utc.month, utc.day, utc.hour, utc.minute, utc.second]


## Sorted slot paths, oldest first. Only files matching the verified slot
## naming rule are managed; anything else in the folder is left untouched.
static func slots(directory: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var handle := DirAccess.open(directory)
	if handle == null:
		return found
	var pattern := RegEx.new()
	pattern.compile(SLOT_PATTERN)
	for name in handle.get_files():
		if pattern.search(name):
			found.push_back(name)
	found.sort()
	for index in found.size():
		found.set(index, directory.path_join(found[index]))
	return found


static func latest(directory: String) -> String:
	var found := slots(directory)
	return "" if found.is_empty() else found[found.size() - 1]


## Slots that actually re-open as a project. Discovery must never offer a
## corrupt or truncated slot as a recovery candidate; a full re-open is the same
## authority publication already applies to its verified stage.
static func survey(directory: String) -> Dictionary:
	var valid: PackedStringArray = []
	var damaged: PackedStringArray = []
	for slot in slots(directory):
		var probe := Document.new()
		if probe.open(slot):
			valid.push_back(slot)
		else:
			damaged.push_back(slot)
	return {"valid": valid, "damaged": damaged}


static func discover(directory: String) -> PackedStringArray:
	var report := survey(directory)
	var found: PackedStringArray = report.get("valid", PackedStringArray())
	return found


static func _slot_source_exists(slot: String, source: String) -> bool:
	var source_path := source
	if not source_path.is_absolute_path():
		source_path = slot.get_base_dir().path_join(source_path)
	return DirAccess.dir_exists_absolute(source_path.get_base_dir()) and FileAccess.file_exists(source_path)


## Fast structural admission for the first-run recovery counter. It rejects
## truncated JSON, malformed recovery records, incomplete baselines, missing
## sidecar blobs and slots whose live source vanished, without decoding terrain
## or hashing every embedded member. The dialog's survey() stays the full
## Document.open authority before any slot can be opened.
static func quick_recoverable(slot: String) -> bool:
	var text := _bounded_slot_text(slot)
	if text.is_empty():
		return false
	var parsed: Variant = parse_json_text(text)
	if not parsed is Dictionary:
		return false
	var record: Dictionary = parsed
	var schema_value: Variant = record.get("schema", 0)
	var schema := RecoveryState._as_int(schema_value)
	if schema not in [1, 2]:
		return false
	if not record.get("source") is String or not record.get("files") is Dictionary or not record.get("edits") is Dictionary:
		return false
	if record.has("recovery") and not record["recovery"] is bool:
		return false
	var source := String(record.get("source", "")).strip_edges()
	if source.is_empty() or source.get_extension().to_lower() != "bzn":
		return false
	if not RecoveryState._as_bool(record.get("recovery", false)):
		return _slot_source_exists(slot, source)
	if schema != 2:
		return false
	var baseline: Variant = record.get("baseline", null)
	if baseline != null and not baseline is Dictionary:
		return false
	if baseline is Dictionary and not (baseline as Dictionary).get("complete") is bool:
		return false
	var complete := baseline is Dictionary and RecoveryState._as_bool((baseline as Dictionary).get("complete", false))
	if not complete:
		return _slot_source_exists(slot, source)
	var original: Variant = record.get("originalFiles", null)
	if not original is Dictionary or (original as Dictionary).is_empty():
		return false
	if not RecoveryState.valid_identity_digest(RecoveryState._as_string(record.get("baselineIdentity", ""))):
		return false
	var baseline_dict: Dictionary = baseline
	var baseline_schema := RecoveryState._as_string(baseline_dict.get("schema", ""))
	var sidecar := baseline_schema == RecoveryState.BASELINE_SCHEMA_SIDECAR
	if not sidecar and baseline_schema != RecoveryState.BASELINE_SCHEMA_EMBEDDED:
		return false
	var total := RecoveryState._as_int(baseline_dict.get("totalBytes", -1))
	if total <= 0:
		return false
	var missing_value: Variant = baseline_dict.get("missing", [])
	if not missing_value is Array or not (missing_value as Array).is_empty():
		return false
	if not baseline_dict.get("excluded", null) is Array:
		return false
	var members: Variant = baseline_dict.get("members", null)
	if not members is Dictionary or (members as Dictionary).is_empty():
		return false
	var blob_dir := ""
	if sidecar:
		blob_dir = RecoveryState._as_string(baseline_dict.get("blobDir", ""))
		if not RecoveryState.valid_blob_dir_name(blob_dir):
			return false
		if not DirAccess.dir_exists_absolute(slot.get_base_dir().path_join(blob_dir)):
			return false
	var member_sum := 0
	var max_encoded := ((RecoveryState.MAX_BASELINE_BYTES + 2) / 3) * 4 + 4
	for name_value in (members as Dictionary):
		if not name_value is String:
			return false
		var member_name := String(name_value)
		if not RecoveryState._valid_member_name(member_name):
			return false
		var entry_value: Variant = (members as Dictionary)[name_value]
		if not entry_value is Dictionary:
			return false
		var entry: Dictionary = entry_value
		var size := RecoveryState._as_int(entry.get("size", -1))
		if size <= 0:
			return false
		member_sum += size
		var digest := RecoveryState._as_string(entry.get("sha256", ""))
		if not RecoveryState.is_sha256(digest):
			return false
		if sidecar:
			if not FileAccess.file_exists(slot.get_base_dir().path_join(blob_dir).path_join(digest)):
				return false
		else:
			var encoded := RecoveryState._as_string(entry.get("base64", ""))
			if encoded.is_empty() or encoded.length() % 4 != 0 or encoded.length() > max_encoded:
				return false
	return member_sum == total


## Stable oldest-to-newest ordering key for recovery lists across projects:
## UTC timestamp from the verified slot name, then sequence, then leaf.
static func slot_sort_key(slot: String) -> String:
	var parts := slot.get_file().split("-")
	var stamp := ""
	var sequence := 0
	if parts.size() >= 4:
		if parts[1].length() == 10 and parts[1].is_valid_int():
			sequence = parts[1].to_int()
		if parts[2].length() >= 16:
			stamp = parts[2]
	return "%s-%010d-%s" % [stamp, sequence, slot.get_file()]


static func manifest_path(directory: String) -> String:
	return directory.path_join(MANIFEST)


## The highest stored sequence number, so ordering survives same-second writes.
static func next_sequence(directory: String) -> int:
	var highest := 0
	var handle := DirAccess.open(directory)
	if handle == null:
		return 1
	var pattern := RegEx.new()
	pattern.compile(SLOT_PATTERN)
	for name in handle.get_files():
		var match := pattern.search(name)
		if match:
			highest = maxi(highest, int(match.get_string(1)))
	return highest + 1


## The sequence field is exactly ten digits in SLOT_PATTERN. A slot published
## with an eleventh digit would be invisible to slots(), latest() and prune():
## a backup nobody can find and nobody will ever clean up. Refuse instead.
static func sequence_fits(sequence: int) -> bool:
	return sequence >= 1 and sequence <= 9999999999


## Serializes publishers of one project dir. Two editor instances sharing an
## autosave root (double-open accident, background thread + timer tick) must
## never interleave sequence allocation, manifest staging or AV prune: each
## writer would otherwise read the same next sequence, share the fixed
## manifest stage name, and prune the other's just-returned slot from
## underneath it. The lock is advisory and self-reclaiming: a dead owner's
## record is deletable (open handles block deletion on Windows), and an
## ownerless directory older than the grace window is swept. Returns true
## when this call owns the project dir, false after bounded retries — the
## caller fails closed with a named reason instead of interleaving. The
## lock directory is never removed on release (same delete-probe protocol
## as the snapshot target lock): the next acquisition reclaims by probe.
## The publish lock directory holds exactly our one regular owner record.
static func _owned_publish_lock_shape(lock_path: String) -> bool:
	var handle := DirAccess.open(lock_path)
	if handle == null:
		return false
	if not Array(handle.get_directories()).is_empty():
		return false
	var files := Array(handle.get_files())
	if files.size() != 1 or String(files[0]).to_lower() != "owner":
		return false
	return not handle.is_link("owner")


static func _read_publish_lock_owner(owner_path: String) -> Dictionary:
	var handle := FileAccess.open(owner_path, FileAccess.READ)
	if handle == null:
		return {}
	var length := handle.get_length()
	if length <= 0 or length > 64 * 1024:
		handle.close()
		return {}
	var text := handle.get_as_text()
	handle.close()
	var parsed: Variant = Snapshots.parse_json_text(text)
	if not parsed is Dictionary:
		return {}
	var record: Dictionary = parsed
	var pid_value: Variant = record.get("pid", null)
	var token_value: Variant = record.get("token", null)
	if not (pid_value is int or pid_value is float) or not is_finite(float(pid_value)) \
			or float(pid_value) != floorf(float(pid_value)) or int(pid_value) < 0:
		return {}
	if not token_value is String or String(token_value).is_empty():
		return {}
	return record


static func _store_dir_is_empty(path: String) -> bool:
	var handle := DirAccess.open(path)
	if handle == null:
		return false
	return Array(handle.get_files()).is_empty() and Array(handle.get_directories()).is_empty()


func _acquire_publish_lock(directory: String, wait_attempts: int = PUBLISH_LOCK_WAIT_ATTEMPTS) -> bool:
	var lock_path := directory.path_join(PUBLISH_LOCK_DIR)
	var token := Snapshots.new().nonce()
	var budget := maxi(1, wait_attempts)
	for _attempt in budget:
		if DirAccess.make_dir_absolute(lock_path) == OK:
			var owner := FileAccess.open(lock_path.path_join("owner"), FileAccess.WRITE)
			if owner == null:
				if DirAccess.get_files_at(lock_path).is_empty():
					DirAccess.remove_absolute(lock_path)
					continue
				# An owner record exists but cannot be opened for write
				# (another process holds it): wait instead of spinning the
				# remaining budget on an unchanged path.
				OS.delay_msec(PUBLISH_LOCK_WAIT_MS)
				continue
			var payload := JSON.stringify({"pid": OS.get_process_id(), "token": token})
			owner.store_string(payload)
			owner.flush()
			# Read-back proof, same discipline as the snapshot target lock: a
			# reclaimer that already deleted this just-created generation
			# makes the record unreadable, and acquisition retries instead
			# of believing it owns a path someone else swept.
			var readback := FileAccess.open(lock_path.path_join("owner"), FileAccess.READ)
			var verified := readback != null and readback.get_as_text() == payload
			if readback != null:
				readback.close()
			if not verified:
				owner.close()
				continue
			_publish_lock_handle = owner
			_publish_lock_token = token
			return true
		if not DirAccess.dir_exists_absolute(lock_path):
			# A non-directory blocks the lock path; it can never become the
			# lock this acquisition needs, so wait out the bounded budget.
			OS.delay_msec(PUBLISH_LOCK_WAIT_MS)
			continue
		var owner_path := lock_path.path_join("owner")
		if FileAccess.file_exists(owner_path) or DirAccess.dir_exists_absolute(owner_path):
			# Reclaim only a lock directory shaped exactly like ours and carrying
			# a valid owner record. Foreign trees sharing the fixed name stay.
			if not _owned_publish_lock_shape(lock_path) or _read_publish_lock_owner(owner_path).is_empty():
				OS.delay_msec(PUBLISH_LOCK_WAIT_MS)
				continue
			_lock_probe("observed_owner")
			if DirAccess.remove_absolute(owner_path) != OK and FileAccess.file_exists(owner_path):
				OS.delay_msec(PUBLISH_LOCK_WAIT_MS)
				continue
			_lock_probe("owner_deleted")
			if _store_dir_is_empty(lock_path):
				if DirAccess.remove_absolute(lock_path) != OK and DirAccess.dir_exists_absolute(lock_path):
					OS.delay_msec(PUBLISH_LOCK_WAIT_MS)
			continue
		# Non-empty ownerless directories are foreign data, not a stale half
		# acquisition. Only an empty directory older than the grace is stale.
		if not _store_dir_is_empty(lock_path):
			OS.delay_msec(PUBLISH_LOCK_WAIT_MS)
			continue
		var age := Time.get_unix_time_from_system() - FileAccess.get_modified_time(lock_path)
		if age < PUBLISH_LOCK_OWNERLESS_GRACE_SECONDS:
			OS.delay_msec(PUBLISH_LOCK_WAIT_MS)
			continue
		_lock_probe("ownerless_old")
		if DirAccess.remove_absolute(lock_path) != OK and DirAccess.dir_exists_absolute(lock_path):
			OS.delay_msec(PUBLISH_LOCK_WAIT_MS)
		continue
	return false


## Marks the lock released in-process only. Nothing is unlinked here: the
## record stays as a deletable stale generation for the next acquirer, so a
## slow releaser can never delete a newer owner's directory.
func _release_publish_lock() -> void:
	if _publish_lock_handle != null:
		_publish_lock_handle.close()
		_publish_lock_handle = null
	_publish_lock_token = ""


## Publishes one autosave. Returns the published slot path, or "" with a
## reason in error. The previous newest good slot is never removed before the
## new one is fully written, verified and renamed into place.
func publish(document: Document, base_root: String, keep: int, draft: Dictionary = {}, lock_wait_attempts: int = PUBLISH_LOCK_WAIT_ATTEMPTS, profile: Variant = null) -> String:
	error = ""
	cancelled = false
	var t_prof := Time.get_ticks_usec() if profile != null else 0
	var publish_start := t_prof
	if document == null:
		error = "No open document."
		return ""
	if document.has_active_edit_gesture():
		# Defer: autosave must never serialize a half-finished stroke or a staged
		# numeric gesture. The caller keeps its timer so the next tick retries.
		error = "An edit gesture is active; autosave deferred."
		return ""
	# A document with no source path has no project identity to store under:
	# the New Map wizard assigns one before the document opens, and tests use
	# pathless synthetic documents. Never invent a project folder for them.
	if document.package.source_path.strip_edges().is_empty():
		error = "The document has no source path; autosave needs a project identity."
		return ""
	if keep < 1:
		error = "The autosave slot count must be at least one."
		return ""
	if profile != null:
		_profile_add(profile, "precheck", t_prof)
		t_prof = Time.get_ticks_usec()
	# A recovery artifact can embed the baseline, but the live document must
	# still describe the revision it was opened against; otherwise autosave
	# would silently mix two source revisions.
	if not document.package.check_sources():
		error = "Source changed since the document was opened. " + document.package.error
		return ""
	if profile != null:
		_profile_add(profile, "source_identity_check", t_prof)
		t_prof = Time.get_ticks_usec()
	var directory := project_dir(base_root, document.package.source_path)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		error = "Could not create the autosave folder " + directory
		return ""
	if profile != null:
		_profile_add(profile, "project_dir", t_prof)
		t_prof = Time.get_ticks_usec()
	if not _acquire_publish_lock(directory, lock_wait_attempts):
		error = "Another autosave publisher owns this project folder; the newest slot was left untouched."
		return ""
	if profile != null:
		_profile_add(profile, "lock_acquisition", t_prof)
		t_prof = Time.get_ticks_usec()
	_lock_probe("lock_acquired")
	var published := _publish_locked(document, directory, keep, draft, profile)
	if profile != null:
		t_prof = Time.get_ticks_usec()
	_release_publish_lock()
	if profile != null:
		_profile_add(profile, "lock_release", t_prof)
		profile["publish_total"] = int(Time.get_ticks_usec() - publish_start)
	return published


## NS22 F87-06: captures one immutable snapshot of the document for a
## background autosave publication. Called on the UI thread; the returned plan
## is detached from the live document and can be published on a worker thread.
## Returns {} with error set when the publication is deferred or refused.
func prepare(document: Document, base_root: String, keep: int, draft: Dictionary = {}) -> Dictionary:
	error = ""
	if document == null:
		error = "No open document."
		return {}
	if document.has_active_edit_gesture():
		error = "An edit gesture is active; autosave deferred."
		return {}
	if document.package.source_path.strip_edges().is_empty():
		error = "The document has no source path; autosave needs a project identity."
		return {}
	if keep < 1:
		error = "The autosave slot count must be at least one."
		return {}
	if not document.package.check_sources():
		error = "Source changed since the document was opened. " + document.package.error
		return {}
	document.ensure_layer_uids()
	var writer := Snapshots.new()
	var prepared: Dictionary = writer.prepare_recovery_record(document, {}, document.package.files)
	prepared["source_path"] = document.package.source_path
	prepared["source_revision"] = digest(JSON.stringify(document.package.files).to_utf8_buffer())
	prepared["document_id"] = document.document_id
	prepared["base_fingerprint"] = base_stack_fingerprint(document)
	prepared["draft"] = draft.duplicate(true)
	prepared["draft_base_layer_revision"] = studio_base_revision(draft)
	prepared["draft_base_uids"] = studio_base_uids(draft).duplicate()
	prepared["directory"] = project_dir(base_root, document.package.source_path)
	prepared["keep"] = keep
	return prepared


## NS22 F87-06: publishes from a prepared immutable snapshot. Safe on a worker
## thread: never reads or mutates the live Document.
func publish_prepared(prepared: Dictionary, lock_wait_attempts: int = PUBLISH_LOCK_WAIT_ATTEMPTS, profile: Variant = null) -> String:
	error = ""
	cancelled = false
	if prepared.is_empty():
		error = "No prepared autosave snapshot."
		return ""
	var directory := String(prepared.get("directory", ""))
	if directory.is_empty():
		error = "The document has no source path; autosave needs a project identity."
		return ""
	_phase("lock")
	if _abort_cancelled():
		return ""
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		error = "Could not create the autosave folder " + directory
		return ""
	if _abort_cancelled():
		return ""
	if not _acquire_publish_lock(directory, lock_wait_attempts):
		error = "Another autosave publisher owns this project folder; the newest slot was left untouched."
		return ""
	_lock_probe("lock_acquired")
	if _abort_cancelled():
		_release_publish_lock()
		return ""
	var published := _publish_locked(null, directory, int(prepared.get("keep", 3)), {}, profile, prepared)
	_release_publish_lock()
	return published


func _publish_locked(document: Document, directory: String, keep: int, draft: Dictionary, profile: Variant = null, prepared: Dictionary = {}) -> String:
	var t_prof := Time.get_ticks_usec() if profile != null else 0
	var locked_start := t_prof
	_phase("sequence")
	var sequence := next_sequence(directory)
	if not sequence_fits(sequence):
		error = "The autosave sequence is exhausted; the newest slot was left untouched."
		return ""
	if profile != null:
		_profile_add(profile, "sequence", t_prof)
		t_prof = Time.get_ticks_usec()
	_phase("sweep_stages")
	sweep_abandoned_stages(directory)
	if profile != null:
		_profile_add(profile, "sweep_stages", t_prof)
		t_prof = Time.get_ticks_usec()
	var writer := Snapshots.new()
	if failure == "write":
		error = "Injected write failure: the project record could not be written."
		return ""
	if _abort_cancelled():
		return ""
	var target_leaf := "%s%010d-%s-%s.bzmag" % [SLOT_PREFIX, sequence, timestamp_name(), writer.nonce()]
	var target := directory.path_join(target_leaf)
	var stage_dir := directory.path_join(SAVE_STAGE_DIR + writer.nonce())
	if DirAccess.make_dir_recursive_absolute(stage_dir) != OK:
		error = "Could not create the autosave staging folder."
		return ""
	var stage := stage_dir.path_join(target_leaf)
	# The slot is a complete recovery artifact, not a project snapshot: its
	# embedded/sidecar baseline restores without the original source folder and
	# the content-addressed bundle tool accepts it.
	_phase("snapshot")
	t_prof = Time.get_ticks_usec() if profile != null else 0
	var prepared_mode: bool = not prepared.is_empty()
	var snapshot_ok: bool
	if prepared_mode:
		snapshot_ok = writer.publish_prepared_recovery(prepared, stage, profile)
	else:
		snapshot_ok = writer.save_recovery_snapshot(document, stage, document.package.files, {}, true, profile)
	if profile != null:
		_profile_add(profile, "save_recovery_snapshot_total", t_prof)
		t_prof = Time.get_ticks_usec()
	if not snapshot_ok:
		error = "The autosave recovery record could not be written. " + writer.error
		_remove_tree(stage_dir)
		return ""
	if _abort_cancelled():
		# Only the private stage exists; the previous published generation is
		# untouched. Drop the stage and stop before verification.
		_remove_tree(stage_dir)
		return ""
	if failure == "corrupt":
		# A partial record on disk: the verification below must catch it.
		var partial := FileAccess.open(stage, FileAccess.WRITE)
		partial.store_string("{\"schema\": 1, \"source\": \"")
		partial.close()
	if failure == "verify":
		_remove_tree(stage_dir)
		error = "The staged autosave did not re-open as a valid project."
		return ""
	_phase("verify")
	var probe := Document.new()
	if not probe.open(stage):
		_remove_tree(stage_dir)
		error = "The staged autosave did not re-open as a valid project. " + probe.error
		return ""
	if failure == "crash":
		# Simulated termination between verification and publication: the
		# verified stage stays, the previous newest slot is untouched.
		error = "Injected crash before publication."
		return ""
	if _abort_cancelled():
		_remove_tree(stage_dir)
		return ""
	var draft_target := target + DRAFT_SUFFIX
	_phase("draft")
	t_prof = Time.get_ticks_usec() if profile != null else 0
	var has_draft: bool = (not ((prepared.get("draft", {}) as Dictionary).is_empty())) if prepared_mode else not draft.is_empty()
	if has_draft:
		# The staged slot has the exact bytes that will be renamed into place;
		# bind the draft to that SHA256 so a sidecar can never be offered as
		# recovery for a different committed slot.
		var slot_sha := FileAccess.get_sha256(stage)
		var draft_ok: bool
		if prepared_mode:
			draft_ok = publish_prepared_draft(prepared, draft_target, slot_sha)
		else:
			draft_ok = publish_draft(draft, document, draft_target, slot_sha)
		if not draft_ok:
			_remove_tree(stage_dir)
			DirAccess.remove_absolute(draft_target)
			return ""
	if profile != null:
		_profile_add(profile, "draft_publish", t_prof)
		t_prof = Time.get_ticks_usec()
	if _abort_cancelled():
		_remove_tree(stage_dir)
		if has_draft:
			DirAccess.remove_absolute(draft_target)
		return ""
	_phase("blobs")
	var stage_blob := stage + ".blobs"
	var target_blob := target + ".blobs"
	if DirAccess.dir_exists_absolute(stage_blob):
		# Blobs publish before the artifact: an adopted artifact never names a
		# blob directory that is still private staging.
		if DirAccess.rename_absolute(stage_blob, target_blob) != OK:
			_remove_tree(stage_dir)
			DirAccess.remove_absolute(draft_target)
			error = "The autosave sidecar could not be published to " + target_blob
			return ""
	if profile != null:
		_profile_add(profile, "blob_publish_rename", t_prof)
		t_prof = Time.get_ticks_usec()
	_phase("publish")
	var renamed: bool = failure != "publish" and DirAccess.rename_absolute(stage, target) == OK
	if profile != null:
		_profile_add(profile, "artifact_publish_rename", t_prof)
		t_prof = Time.get_ticks_usec()
	if failure == "publish" or not renamed:
		DirAccess.remove_absolute(draft_target)
		_remove_tree(target_blob)
		_remove_tree(stage_dir)
		error = "The autosave could not be published to " + target
		return ""
	# NS23 Wave A: the artifact rename above is the point of no return. The
	# snapshot is published; manifest and retention finish unconditionally.
	_phase("cleanup")
	_remove_tree(stage_dir)
	if profile != null:
		_profile_add(profile, "stage_cleanup", t_prof)
		t_prof = Time.get_ticks_usec()
	_phase("manifest")
	if prepared_mode:
		write_prepared_manifest(prepared, directory, keep)
	else:
		write_manifest(document, directory, keep)
	if profile != null:
		_profile_add(profile, "manifest_write", t_prof)
		t_prof = Time.get_ticks_usec()
	_phase("retention")
	prune(directory, keep)
	if profile != null:
		_profile_add(profile, "prune_retention", t_prof)
		_profile_add(profile, "locked_total", locked_start)
	return target


## Publishes a recovery snapshot for the conflict-save fallback when the user's
## chosen folder is not writable. It uses the same project identity, lock, slot
## naming, verification and retention as autosaves, so the snapshot is visible
## to the Recover Autosave dialog after a restart instead of sitting outside
## discovery in the autosave root. Source identity is intentionally not checked:
## the conflict path exists precisely because the live source changed.
func publish_conflict_snapshot(document: Document, base_root: String, observed_files: Dictionary, studio_draft: Dictionary = {}, keep: int = 3) -> String:
	error = ""
	snapshot_classification = ""
	snapshot_reason = ""
	snapshot_dependencies = []
	if document == null:
		error = "No open document."
		return ""
	if document.has_active_edit_gesture():
		error = "Finish the active edit gesture before saving."
		return ""
	if document.package.source_path.strip_edges().is_empty():
		error = "The document has no source path; recovery needs a project identity."
		return ""
	if keep < 1:
		error = "The recovery slot count must be at least one."
		return ""
	var directory := project_dir(base_root, document.package.source_path)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		error = "Could not create the autosave folder " + directory
		return ""
	if not _acquire_publish_lock(directory, PUBLISH_LOCK_WAIT_ATTEMPTS):
		error = "Another autosave publisher owns this project folder; the recovery snapshot was not published."
		return ""
	var sequence := next_sequence(directory)
	if not sequence_fits(sequence):
		error = "The autosave sequence is exhausted; the recovery snapshot was not published."
		_release_publish_lock()
		return ""
	sweep_abandoned_stages(directory)
	var writer := Snapshots.new()
	var target_leaf := "%s%010d-%s-%s.bzmag" % [SLOT_PREFIX, sequence, timestamp_name(), writer.nonce()]
	var target := directory.path_join(target_leaf)
	var stage_dir := directory.path_join(SAVE_STAGE_DIR + writer.nonce())
	if DirAccess.make_dir_recursive_absolute(stage_dir) != OK:
		error = "Could not create the autosave staging folder."
		_release_publish_lock()
		return ""
	var stage := stage_dir.path_join(target_leaf)
	var snapshot_ok := writer.save_recovery_snapshot(document, stage, observed_files, studio_draft, true)
	snapshot_classification = writer.recovery_classification
	snapshot_reason = writer.recovery_reason
	snapshot_dependencies = writer.recovery_dependencies.duplicate()
	if not snapshot_ok:
		error = "The recovery snapshot could not be written. " + writer.error
		_remove_tree(stage_dir)
		_release_publish_lock()
		return ""
	var stage_blob := stage + ".blobs"
	var target_blob := target + ".blobs"
	if DirAccess.dir_exists_absolute(stage_blob):
		if DirAccess.rename_absolute(stage_blob, target_blob) != OK:
			error = "The recovery sidecar could not be published to " + target_blob
			_remove_tree(stage_dir)
			_release_publish_lock()
			return ""
	if DirAccess.rename_absolute(stage, target) != OK:
		_remove_tree(target_blob)
		_remove_tree(stage_dir)
		error = "The recovery snapshot could not be published to " + target
		_release_publish_lock()
		return ""
	_remove_tree(stage_dir)
	write_manifest(document, directory, keep)
	prune(directory, keep)
	_release_publish_lock()
	return target


## Advisory recovery manifest. A manifest failure is recorded but never
## invalidates the published slot.
## Draft payload is written beside its committed slot and cross-links the base
## stack by UID and revision. A mismatch or corrupt payload is never applied.
func publish_draft(draft: Dictionary, document: Document, target: String, slot_sha: String = "") -> bool:
	document.ensure_layer_uids()
	var payload := {
		"schema": DRAFT_SCHEMA,
		"source": document.package.source_path,
		"sourceRevision": digest(JSON.stringify(document.package.files).to_utf8_buffer()),
		"documentId": document.document_id,
		"slotSha256": slot_sha,
		"baseFingerprint": base_stack_fingerprint(document),
		"baseLayerRevision": studio_base_revision(draft),
		"baseUids": studio_base_uids(draft),
		"draft": draft,
		"savedUtc": timestamp_name(),
	}
	return _stage_publish_draft_payload(payload, target)


## NS22 F87-06: sidecar draft publication from a prepared snapshot (worker-safe).
func publish_prepared_draft(prepared: Dictionary, target: String, slot_sha: String = "") -> bool:
	var payload := {
		"schema": DRAFT_SCHEMA,
		"source": String(prepared.get("source_path", "")),
		"sourceRevision": String(prepared.get("source_revision", "")),
		"documentId": prepared.get("document_id", 0),
		"slotSha256": slot_sha,
		"baseFingerprint": String(prepared.get("base_fingerprint", "")),
		"baseLayerRevision": int(prepared.get("draft_base_layer_revision", -1)),
		"baseUids": prepared.get("draft_base_uids", []),
		"draft": prepared.get("draft", {}),
		"savedUtc": timestamp_name(),
	}
	return _stage_publish_draft_payload(payload, target)


func _stage_publish_draft_payload(payload: Dictionary, target: String) -> bool:
	# JSON round-trips integers as floats; the editor casts UIDs on restore.
	var stage := target + ".stage"
	var handle := FileAccess.open(stage, FileAccess.WRITE)
	if handle == null:
		error = "The recovery draft could not be staged."
		return false
	var bytes := JSON.stringify(payload, "", true, true).to_utf8_buffer()
	handle.store_buffer(bytes)
	handle.close()
	var probe: Variant = parse_json_text(FileAccess.get_file_as_string(stage))
	if not probe is Dictionary or (probe as Dictionary).get("schema") != DRAFT_SCHEMA:
		DirAccess.remove_absolute(stage)
		error = "The recovery draft failed verification."
		return false
	if DirAccess.rename_absolute(stage, target) != OK:
		DirAccess.remove_absolute(stage)
		error = "The recovery draft could not be published."
		return false
	return true


## Durable identity of the committed layer stack by content and UID, not by a
## session-local revision counter that restarts when the project reopens.
static func base_stack_fingerprint(document: Document) -> String:
	var canonical := []
	for i in document.layers.size():
		var layer: Dictionary = document.layers[i]
		var uid := document.layer_uids[i] if i < document.layer_uids.size() else -1
		canonical.append({"uid": uid, "layer": layer})
	return digest(JSON.stringify(canonical, "", true, true).to_utf8_buffer())


func studio_base_revision(draft: Dictionary) -> int:
	return int(draft.get("baseLayerRevision", -1))


func studio_base_uids(draft: Dictionary) -> Array:
	var raw: Variant = draft.get("baseUids", [])
	return raw if raw is Array else []


static func read_draft(slot: String) -> Dictionary:
	var path := slot + DRAFT_SUFFIX
	if not FileAccess.file_exists(path):
		return {}
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null:
		return {}
	if handle.get_length() > 64 * 1024 * 1024:
		handle.close()
		return {}
	var parsed: Variant = parse_json_text(handle.get_as_text())
	handle.close()
	if not parsed is Dictionary:
		return {}
	var payload := parsed as Dictionary
	# A sidecar belongs to exactly one slot. Refuse a stale or tampered sidecar
	# rather than offering a draft for a different committed recovery pair.
	if not payload.has("slotSha256"):
		return {}
	var expected := String(payload["slotSha256"])
	if expected.is_empty() or expected != FileAccess.get_sha256(slot):
		return {}
	return payload


## JSON.parse_string logs an engine ERROR on malformed input; recovery scans and
## slot reads must treat damaged data as data, not noise in the engine log.
static func parse_json_text(text: String) -> Variant:
	if text.is_empty():
		return null
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data


## JSON.parse_string returns null on failure, and a typed `as Dictionary` cast
## of null raises a script error -- which would abort the advisory manifest
## path instead of recording its failure. Parse into a Variant, check the type.
static func _parse_manifest_text(text: String) -> Dictionary:
	var parsed: Variant = parse_json_text(text)
	return parsed as Dictionary if parsed is Dictionary else {}


func write_manifest(document: Document, directory: String, keep: int) -> void:
	var source_revision := digest(JSON.stringify(document.package.files).to_utf8_buffer())
	var record := {
		"schema": SCHEMA,
		"source": document.package.source_path,
		"key": project_key(document.package.source_path),
		"source_revision": source_revision,
		"saved_utc": timestamp_name(),
		"keep": keep,
	}
	_stage_publish_manifest(record, directory)


## NS22 F87-06: manifest publication from a prepared snapshot (worker-safe).
func write_prepared_manifest(prepared: Dictionary, directory: String, keep: int) -> void:
	var source_path := String(prepared.get("source_path", ""))
	var record := {
		"schema": SCHEMA,
		"source": source_path,
		"key": project_key(source_path),
		"source_revision": String(prepared.get("source_revision", "")),
		"saved_utc": timestamp_name(),
		"keep": keep,
	}
	_stage_publish_manifest(record, directory)


func _stage_publish_manifest(record: Dictionary, directory: String) -> void:
	var stage := directory.path_join(MANIFEST_STAGE)
	var handle := FileAccess.open(stage, FileAccess.WRITE)
	if handle == null:
		error = "The recovery manifest could not be staged."
		return
	handle.store_string(JSON.stringify(record, "\t", false, true))
	handle.close()
	var probe := _parse_manifest_text(FileAccess.get_file_as_string(stage))
	if probe.is_empty():
		DirAccess.remove_absolute(stage)
		error = "The recovery manifest could not be verified."
		return
	if DirAccess.rename_absolute(stage, manifest_path(directory)) != OK:
		DirAccess.remove_absolute(stage)
		error = "The recovery manifest could not be published."
		return


## Removes slots beyond the newest keep-count. Deletion failures are recorded
## but never endanger the newest slot.
func prune(directory: String, keep: int) -> void:
	var found := slots(directory)
	var excess := found.size() - keep
	for index in excess:
		if failure == "prune" and index == 0:
			error = "Injected prune failure: an old slot could not be removed."
			continue
		# Remove the committed slot FIRST. A failed removal then leaves a
		# complete recovery pair (slot + sidecar) rather than an orphan slot.
		var blob_dir := _slot_blob_dir(found[index])
		if DirAccess.remove_absolute(found[index]) != OK:
			error = "An old autosave slot could not be removed: " + found[index]
			continue
		DirAccess.remove_absolute(found[index] + DRAFT_SUFFIX)
		if (
			not blob_dir.is_empty()
			and _is_slot_blob_dir_name(blob_dir)
			and blob_dir == (found[index].get_file() + ".blobs")
			and _all_slots_readable(directory)
		):
			var referenced := false
			for other in slots(directory):
				if _slot_blob_dir(other) == blob_dir:
					referenced = true
					break
			if not referenced:
				_remove_tree(directory.path_join(blob_dir))


static func _remove_tree(path: String) -> void:
	# Unlink a reparse entry itself; never traverse into its target. A user or
	# an unrelated tool can place a junction named like a staging folder, and
	# recursive cleanup must not become an out-of-store deletion.
	var parent := DirAccess.open(path.get_base_dir())
	if parent != null and parent.is_link(path.get_file()):
		DirAccess.remove_absolute(path)
		return
	var handle := DirAccess.open(path)
	if handle == null:
		DirAccess.remove_absolute(path)
		return
	for name in handle.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	for name in handle.get_directories():
		_remove_tree(path.path_join(name))
	DirAccess.remove_absolute(path)


## The largest slot record this store can produce. Applied to the FILE LENGTH
## before any read: a plain `get_file_as_string` would already have materialized
## the whole file, so a bound checked only on the returned text is no bound at
## all (a 300 MiB slot-shaped file cost 800 MiB of static memory).
const MAX_SLOT_TEXT_BYTES := 64 * 1024 * 1024


## The complete text of a slot, or "" when it cannot be a store record: absent,
## unreadable, empty, or above MAX_SLOT_TEXT_BYTES. Every slot parse goes
## through here, so the bound is never applied after the read.
static func _bounded_slot_text(slot: String) -> String:
	var handle := FileAccess.open(slot, FileAccess.READ)
	if handle == null:
		return ""
	var length := handle.get_length()
	if length <= 0 or length > MAX_SLOT_TEXT_BYTES:
		handle.close()
		return ""
	var text := handle.get_as_text()
	handle.close()
	return text


## The sidecar directory a recovery slot names, if any. Empty for an embedded
## baseline or an unreadable slot.
static func _slot_blob_dir(slot: String) -> String:
	var text := _bounded_slot_text(slot)
	if text.is_empty():
		return ""
	var parsed: Variant = parse_json_text(text)
	if not parsed is Dictionary:
		return ""
	var baseline: Variant = (parsed as Dictionary).get("baseline", null)
	if not baseline is Dictionary:
		return ""
	var blob_dir := RecoveryState._as_string((baseline as Dictionary).get("blobDir", ""))
	if blob_dir.is_empty() or blob_dir != blob_dir.get_file() or not blob_dir.ends_with(".blobs"):
		return ""
	return blob_dir


static func _all_slots_readable(directory: String) -> bool:
	for slot in slots(directory):
		var text := _bounded_slot_text(slot)
		if text.is_empty():
			return false
		var parsed: Variant = parse_json_text(text)
		if not parsed is Dictionary:
			return false
	return true


static func _is_hex32(value: String) -> bool:
	if value.length() != 32:
		return false
	for index in 32:
		var character := value[index]
		if not ((character >= "0" and character <= "9") or (character >= "a" and character <= "f")):
			return false
	return true


## Only the exact legacy stage filename this store itself created is owned:
## stage-<32 lowercase hex>.bzmag. A user file that merely starts with stage-
## is never deleted by cleanup.
static func _is_legacy_stage_file(name: String) -> bool:
	if not name.begins_with(STAGE_PREFIX) or not name.ends_with(".bzmag"):
		return false
	if name.length() != STAGE_PREFIX.length() + 32 + ".bzmag".length():
		return false
	return _is_hex32(name.substr(STAGE_PREFIX.length(), 32))


## Only the exact staging name this writer creates is owned by cleanup. A user
## directory that merely starts with the same prefix is left untouched.
static func _is_stage_dir_name(name: String) -> bool:
	if not name.begins_with(SAVE_STAGE_DIR):
		return false
	return _is_hex32(name.substr(SAVE_STAGE_DIR.length()))


static func _is_slot_blob_dir_name(name: String) -> bool:
	if not name.ends_with(".blobs"):
		return false
	var slot_name := name.substr(0, name.length() - 6)
	var pattern := RegEx.new()
	if pattern.compile(SLOT_PATTERN) != OK:
		return false
	return pattern.search(slot_name) != null


## True only for the exact generated slot leaf the store publishes. Cleanup
## never owns a user file that merely ends in .draft.json.
static func _is_slot_leaf(name: String) -> bool:
	var pattern := RegEx.new()
	if pattern.compile(SLOT_PATTERN) != OK:
		return false
	return pattern.search(name) != null


## Removes abandoned stage files and interrupted save staging folders so a
## crashed publication cannot pollute the next one. Runs before the new write.
func sweep_abandoned_stages(directory: String) -> void:
	var handle := DirAccess.open(directory)
	if handle == null:
		return
	for name in handle.get_files():
		if _is_legacy_stage_file(name) or name == MANIFEST_STAGE or name.ends_with(DRAFT_SUFFIX + ".stage"):
			handle.remove(name)
			continue
		if name.ends_with(DRAFT_SUFFIX):
			# A draft sidecar is published BEFORE its slot. A crash between the
			# two leaves a sidecar whose slot never appeared; prune only walks
			# published slots, so nothing else would ever remove it.
			var slot_leaf := name.substr(0, name.length() - DRAFT_SUFFIX.length())
			if _is_slot_leaf(slot_leaf) and not FileAccess.file_exists(directory.path_join(slot_leaf)):
				handle.remove(name)
	for name in handle.get_directories():
		if _is_stage_dir_name(name):
			_remove_tree(directory.path_join(name))
	# A crash after the blob move but before the artifact rename leaves an
	# unreferenced .blobs directory. Only a sidecar store can own one; embedded
	# stores must not parse every (potentially huge) slot JSON on every save.
	var orphan_handle := DirAccess.open(directory)
	var has_blob_dirs := false
	if orphan_handle != null:
		for name in orphan_handle.get_directories():
			if _is_slot_blob_dir_name(name):
				has_blob_dirs = true
				break
	if has_blob_dirs and _all_slots_readable(directory):
		var referenced := {}
		for slot in slots(directory):
			var blob_dir := _slot_blob_dir(slot)
			if not blob_dir.is_empty():
				referenced[blob_dir] = true
		for name in orphan_handle.get_directories():
			if not _is_slot_blob_dir_name(name) or referenced.has(name):
				continue
			_remove_tree(directory.path_join(name))
