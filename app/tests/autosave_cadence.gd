extends SceneTree
## NS21 Wave A acceptance: autosave cadence is real elapsed time, never frame
## count (F86-01). The pure clock witnesses pin 180 frame callbacks at every
## refresh rate, continuous input, camera work and delayed housekeeping; the
## editor mounting pins gesture deferral, bounded retry after a failed
## publication and the manual-save reset, on the real editor scene.
##
## The defect class this eliminates: a per-frame one-second increment made
## 180 s arrive after ~6 s of active editing (30 fps) or after ~1.2 s at
## 144 fps, rotating all three recovery slots under a gesture-free user.

const Clock := preload("res://core/autosave_clock.gd")
const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Store := preload("res://core/autosave_store.gd")
const Package := preload("res://formats/map_package.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0
var fake_now := 1000


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _fake_now_provider() -> int:
	return fake_now


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass the Brave BZN fixture and a scratch directory.")
		quit(2)
		return
	var brave_path := args[0]
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)

	clock_witnesses()
	await editor_witnesses(brave_path, scratch)
	await lifecycle_witnesses(brave_path, scratch)

	print("Autosave cadence suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func clock_witnesses() -> void:
	# W1: 180 frame callbacks are six seconds, never 180.
	var clock := Clock.new()
	clock.reset(0)
	var now := 0
	var early := false
	for _frame in 180:
		now += 33
		if clock.due(now):
			early = true
	check(not early and now == 5940,
		"W1: 180 frame callbacks never imply 180 elapsed seconds (t=%d ms)" % now)
	# W2: every refresh rate reaches the due instant at the same absolute time.
	for fps in [30, 60, 100, 144]:
		clock.reset(0)
		var step := 1000.0 / float(fps)
		var frame := 0
		var fired_early := false
		while true:
			var t := int(float(frame + 1) * step)
			if t >= 180000:
				break
			if clock.due(t):
				fired_early = true
			frame += 1
		check(not fired_early, "W2: %d FPS never fires before 180 s" % fps)
		check(clock.due(180000), "W2: %d FPS is due at exactly 180000 ms" % fps)
		clock.note_published(180000)
		check(not clock.due(359999) and clock.due(360000),
			"W2: %d FPS schedules the next interval from the publication instant" % fps)
	# W3/W4/W5: input volume, mouse motion and camera work are frames, not time.
	clock.reset(0)
	var busy_early := false
	for i in 100000:
		if clock.due(i / 100):
			busy_early = true
	check(not busy_early, "W3-W5: 100000 input-driven frames inside 1 s never accelerate autosave")
	# W6: idle -> active -> idle transitions do not double-count time.
	clock.reset(0)
	var transition_early := false
	var t6 := 0
	for _i in 60:
		t6 += 33
		if clock.due(t6):
			transition_early = true
	for _i in 60:
		t6 += 7
		if clock.due(t6):
			transition_early = true
	for _i in 60:
		t6 += 100
		if clock.due(t6):
			transition_early = true
	check(not transition_early and t6 < 180000 and clock.due(180000),
		"W6: mixed idle/active frame rates still reach exactly one due at 180 s")
	# W7: a delayed housekeeping wake loses nothing and catches up once.
	clock.reset(1000)
	check(not clock.due(180999) and clock.due(250000),
		"W7: a delayed wake is due immediately, no elapsed seconds lost")
	clock.note_published(250000)
	check(clock.next_due_ms() == 430000,
		"W7: the next interval starts at the delayed publication, never a burst catch-up")
	# W9 (clock half): bounded exponential retry, capped at 30 s.
	clock.reset(0)
	clock.note_failed(180000)
	check(clock.next_due_ms() == 181000, "W9: first failure retries after 1 s")
	clock.note_failed(181000)
	check(clock.next_due_ms() == 183000, "W9: second failure retries after 2 s")
	clock.note_failed(183000)
	check(clock.next_due_ms() == 187000, "W9: third failure retries after 4 s")
	var last_now := 0
	for _i in 10:
		last_now = clock.next_due_ms()
		clock.note_failed(last_now)
	check(clock.failed_attempts() == 13, "W9: every failed attempt is counted")
	check(clock.next_due_ms() - last_now == clock.max_retry_ms,
		"W9: the retry delay reaches the 30 s cap and stays there")
	# W11 (identity): an empty digest input has no identity to hash and must
	# not emit an engine HashingContext error.
	check(Store.digest(PackedByteArray()).is_empty(),
		"W11: empty digest input answers empty without an engine error")
	check(Store.project_key("").is_empty(), "W11: an empty source path has no project key")


func editor_witnesses(brave_path: String, scratch: String) -> void:
	var cfg_path := scratch.path_join("cadence-test.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	editor._autosave_now_ms_source = Callable(self, "_fake_now_provider")
	root.add_child(editor)
	for _i in 3:
		await process_frame

	var family := copy_package(brave_path, scratch.path_join("proj-a"))
	var document := Document.new()
	check(document.open(family.path_join(brave_path.get_file())), "open the autosave fixture copy")
	editor.document = document
	editor.top.document = document
	editor.scene_view.document = document
	editor.scene_view.bind(document)
	editor.object_tool.bind(document, editor.top, editor.scene_view)
	editor.autosave_custom_root = scratch.path_join("autosaves")
	editor.remember_saved_changes()
	document.begin_stroke()
	document.dab(Vector2(512.0, 512.0), 48, 24)
	document.end_stroke()

	# W1 (editor): 180 housekeeping passes over 6 real seconds on a DIRTY
	# document must not publish. The old per-frame +1 s accounting fires at
	# exactly frame 180; a frame counter of any threshold does the same.
	var due_before: int = editor._autosave_clock.next_due_ms()
	for _frame in 180:
		fake_now += 33
		editor._idle_housekeeping()
	check(editor.last_autosave.is_empty(),
		"W1: 180 dirty-document frames published nothing")
	check(editor._autosave_clock.next_due_ms() == due_before,
		"W1: frame passes never move the due instant")

	# W2/W7 (editor): due is an absolute instant; one ms early is silent.
	fake_now = due_before - 1
	editor._idle_housekeeping()
	check(editor.last_autosave.is_empty(), "W2: no publication one millisecond before the interval")
	fake_now = due_before
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "W2: the due tick starts the background publication")
	_await_autosave(editor)
	check(not editor.last_autosave.is_empty(), "W2: the publication lands for the interval instant")
	var published_slot: String = editor.last_autosave

	# W12 (NS22 F87-06): the periodic autosave runs from an immutable snapshot
	# on a background worker. The due tick returns without waiting for the
	# publication, an edit made while it publishes does not leak into the
	# captured snapshot, and the next job captures the later revision.
	var edits_at_snapshot: int = document.edits.size()
	fake_now = editor._autosave_clock.next_due_ms()
	var tick_start := Time.get_ticks_usec()
	editor._idle_housekeeping()
	var tick_ms := float(Time.get_ticks_usec() - tick_start) / 1000.0
	check(editor._autosave_thread != null, "W12: the due tick starts a background autosave job")
	check(editor.last_autosave == published_slot, "W12: the due tick returns before the slot is recorded")
	check(tick_ms < 1000.0, "W12: the UI-thread tick stays bounded (%.1f ms)" % tick_ms)
	document.begin_stroke()
	document.dab(Vector2(400.0, 600.0), 20.0, 8.0)
	document.end_stroke()
	var newer_edits: int = document.edits.size()
	check(newer_edits > edits_at_snapshot, "W12: the document changed while the snapshot was publishing")
	_await_autosave(editor)
	var async_slot: String = editor.last_autosave
	check(async_slot != published_slot and FileAccess.file_exists(async_slot), "W12: the background job publishes its slot")
	var async_probe := Document.new()
	check(async_probe.open(async_slot), "W12: the asynchronously published slot reopens")
	check(async_probe.edits.size() == edits_at_snapshot,
		"W12: the published snapshot holds the exact revision captured at job start (%d vs %d)" % [async_probe.edits.size(), edits_at_snapshot])
	fake_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	_await_autosave(editor)
	var second_slot: String = editor.last_autosave
	var second_probe := Document.new()
	check(second_slot != async_slot and second_probe.open(second_slot) and second_probe.edits.size() == newer_edits,
		"W12: the next background snapshot captures the later edits")
	published_slot = second_slot

	# W8: an autosave due during a gesture is deferred without touching the
	# schedule or the pending edit, then publishes right after commit.
	document.begin_stroke()
	document.dab(Vector2(600.0, 512.0), 40, 18)
	fake_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread == null, "W8: no background job starts while a stroke is active")
	check(editor.last_autosave == published_slot,
		"W8: a due autosave is deferred while a stroke is active")
	check(editor._autosave_clock.due(fake_now),
		"W8: deferral keeps the schedule due instead of resetting it")
	document.end_stroke()
	editor._idle_housekeeping()
	_await_autosave(editor)
	check(editor.last_autosave != published_slot,
		"W8: the deferred autosave publishes in the first pass after commit")

	# W9: a failed publication is not a checkpoint. The schedule retries in a
	# bounded second and the previous good recovery slot still opens.
	var good_root: String = editor.autosave_custom_root
	var project := Store.project_dir(good_root, document.package.source_path)
	var previous_slot := Store.latest(project)
	editor.autosave_custom_root = scratch.path_join("not-a-directory")
	var blocker := FileAccess.open(editor.autosave_custom_root, FileAccess.WRITE)
	blocker.store_string("this path is a file, not the autosave folder")
	blocker.close()
	var before_failure: String = editor.last_autosave
	fake_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	_await_autosave(editor)
	check(editor.last_autosave == before_failure,
		"W9: a failed publication is not recorded as a successful checkpoint")
	check(editor._autosave_clock.failed_attempts() == 1,
		"W9: the failure schedules retry attempt one")
	var retry_one: int = editor._autosave_clock.next_due_ms()
	check(retry_one > fake_now and retry_one <= fake_now + 1000,
		"W9: the first retry is bounded to one second")
	fake_now = retry_one
	editor._idle_housekeeping()
	_await_autosave(editor)
	check(editor._autosave_clock.failed_attempts() == 2,
		"W9: a repeated failure retries again instead of waiting a full interval")
	var retry_two: int = editor._autosave_clock.next_due_ms()
	check(retry_two > fake_now and retry_two <= fake_now + 2000,
		"W9: the retry backoff doubles on the second failure")
	var recovered := Document.new()
	check(not previous_slot.is_empty() and Store.latest(project) == previous_slot and recovered.open(previous_slot),
		"W9: the previous good recovery slot survives the failed publication")

	# W10: a successful manual save restarts the schedule from now.
	editor.autosave_custom_root = good_root
	editor.remember_saved_changes()
	check(editor._autosave_clock.next_due_ms() == fake_now + editor._autosave_clock.interval_ms,
		"W10: manual save resets the next due to now + one interval")
	check(editor._autosave_clock.failed_attempts() == 0,
		"W10: manual save clears the failure backoff")
	check(not editor.has_unsaved_changes(), "W10: manual save leaves a clean document")

	# W11: a pathless document has no project identity. The cadence skips it
	# (advancing the schedule, so no 1 s failure loop) and never invents a
	# project folder for it.
	var synthetic := _make_synthetic_doc()
	editor.document = synthetic
	editor.top.document = synthetic
	editor.scene_view.document = synthetic
	editor.scene_view.bind(synthetic)
	editor.object_tool.bind(synthetic, editor.top, editor.scene_view)
	synthetic.edits = {"probe": true}
	var before_pathless: String = editor.last_autosave
	fake_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread == null and editor.last_autosave == before_pathless,
		"W11: a pathless document never starts a background publication")
	check(not editor._autosave_clock.due(fake_now),
		"W11: a pathless document advances the schedule instead of retrying")


## Drains the NS22 F87-06 background autosave job on the test thread.
func _await_autosave(editor: Node, timeout_ms: int = 30000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while editor._autosave_thread != null and Time.get_ticks_msec() < deadline:
		editor._poll_autosave_job()
		if editor._autosave_thread != null:
			OS.delay_msec(10)
	editor._poll_autosave_job()
	return editor._autosave_thread == null


func _make_synthetic_doc() -> Document:
	var doc := Document.new()
	doc.package = Package.new()
	var terrain := Terrain.new()
	terrain.dimensions = Vector2i(64, 64)
	terrain.origin = Vector2i.ZERO
	terrain.heights.resize(64 * 64)
	terrain.heights.fill(100.0)
	terrain.min_height = 0.0
	terrain.max_height = 200.0
	doc.package.terrain = terrain
	return doc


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


## NS23 Wave A acceptance (F88-01..03): background autosave job lifecycle.
## Deterministic barriers pause the real worker at named transaction phases;
## document identity, thread-start failure, safe shutdown and synchronous
## overlap are verified against real editor scenes and real recovery slots.

var _gate_phase := ""
var _gate_entered: Semaphore = null
var _gate_release: Semaphore = null
var _quit_calls: Array[int] = []
var _lifecycle_fixed_now := 1000


func _lifecycle_now() -> int:
	return _lifecycle_fixed_now


func _capture_quit(code: int) -> void:
	_quit_calls.append(code)


func _forced_start_error() -> int:
	return ERR_CANT_CREATE


func _phase_gate_hook(phase: String) -> void:
	if phase == _gate_phase and _gate_release != null:
		var release: Semaphore = _gate_release
		_gate_phase = ""
		_gate_entered.post()
		release.wait()


func _start_gate(phase: String) -> void:
	_gate_entered = Semaphore.new()
	_gate_release = Semaphore.new()
	_gate_phase = phase


func _wait_gate(timeout_ms: int = 15000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if _gate_entered.try_wait():
			return true
		OS.delay_msec(5)
	return false


func _fresh_lifecycle_editor(scratch: String, suffix: String) -> Node:
	var cfg_path := scratch.path_join("lifecycle-%s.cfg" % suffix)
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	editor._autosave_now_ms_source = Callable(self, "_lifecycle_now")
	editor.quit_override = Callable(self, "_capture_quit")
	root.add_child(editor)
	for _i in 3:
		await process_frame
	editor._autosave_phase_hook = Callable(self, "_phase_gate_hook")
	return editor


func _make_dirty(document: Document, point: Vector2, radius: int, strength: int) -> void:
	document.begin_stroke()
	document.dab(point, radius, strength)
	document.end_stroke()


func lifecycle_witnesses(brave_path: String, scratch: String) -> void:
	await lifecycle_document_switch(brave_path, scratch)
	await lifecycle_stale_failure(brave_path, scratch)
	await lifecycle_manual_save(brave_path, scratch)
	await lifecycle_reopen_generation(brave_path, scratch)
	await lifecycle_thread_start_failure(brave_path, scratch)
	await lifecycle_safe_shutdown(brave_path, scratch)
	await lifecycle_responsiveness(brave_path, scratch)


func lifecycle_document_switch(brave_path: String, scratch: String) -> void:
	_lifecycle_fixed_now = 1000
	_quit_calls.clear()
	var editor := await _fresh_lifecycle_editor(scratch, "switch")
	var path_a := copy_package(brave_path, scratch.path_join("life-switch-a")).path_join(brave_path.get_file())
	var path_b := copy_package(brave_path, scratch.path_join("life-switch-b")).path_join(brave_path.get_file())
	var root_dir := scratch.path_join("autosaves-life-switch")
	editor.autosave_custom_root = root_dir
	check(editor.open_map(path_a), "F88-01: open document A: " + editor.status.text)
	var doc_a: Document = editor.document
	_make_dirty(doc_a, Vector2(512, 512), 48, 24)
	var a_edits: int = doc_a.edits.size()
	check(a_edits > 0, "F88-01: A has edits before the job starts")
	_start_gate("snapshot")
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "F88-01: background autosave for A started")
	check(_wait_gate(), "F88-01: A worker reached the snapshot barrier")
	check(editor.open_map(path_b), "F88-01: document B opens while A's job is held: " + editor.status.text)
	var doc_b: Document = editor.document
	var b_due: int = editor._autosave_clock.next_due_ms()
	var last_before: String = editor.last_autosave
	_make_dirty(doc_b, Vector2(400, 600), 20, 8)
	var b_edits: int = doc_b.edits.size()
	check(b_edits > 0, "F88-01: B is edited after the switch")
	check(not editor._autosave_job_applies_to_current_document(editor._autosave_job),
		"F88-01: A's job no longer applies to the B context")
	var status_at_release: String = editor.status.text
	_gate_release.post()
	_await_autosave(editor)
	var a_slot := Store.latest(Store.project_dir(root_dir, path_a))
	var a_probe := Document.new()
	check(not a_slot.is_empty() and a_probe.open(a_slot),
		"F88-01: A's held job published a valid historical snapshot")
	check(a_probe.edits.size() == a_edits,
		"F88-01: A's snapshot holds A's captured revision (%d vs %d)" % [a_probe.edits.size(), a_edits])
	check(editor.last_autosave == last_before,
		"F88-01: A's completion did not change B's last_autosave")
	check(editor._autosave_clock.next_due_ms() == b_due,
		"F88-01: A's completion did not move B's autosave clock")
	check(editor._autosave_clock.failed_attempts() == 0,
		"F88-01: A's success did not touch B's retry state")
	check(editor.status.text == status_at_release,
		"F88-01: A's completion left B's status unchanged (%s)" % editor.status.text)
	_lifecycle_fixed_now = b_due
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "F88-01: B's own autosave starts at B's due instant")
	_await_autosave(editor)
	check(not editor.last_autosave.is_empty() \
		and editor.last_autosave.begins_with(Store.project_dir(root_dir, path_b)),
		"F88-01: B received its own autosave in B's project folder")
	var b_probe := Document.new()
	check(b_probe.open(editor.last_autosave) and b_probe.edits.size() == b_edits,
		"F88-01: B's own snapshot reopens with B's edits")
	check(editor._autosave_clock.next_due_ms() == b_due + editor._autosave_clock.interval_ms,
		"F88-01: B's schedule advances from B's own publication")
	editor.queue_free()
	await process_frame


func lifecycle_stale_failure(brave_path: String, scratch: String) -> void:
	_lifecycle_fixed_now = 1000
	var editor := await _fresh_lifecycle_editor(scratch, "stale-failure")
	var path_a := copy_package(brave_path, scratch.path_join("life-fail-a")).path_join(brave_path.get_file())
	var path_b := copy_package(brave_path, scratch.path_join("life-fail-b")).path_join(brave_path.get_file())
	var root_dir := scratch.path_join("autosaves-life-fail")
	editor.autosave_custom_root = root_dir
	check(editor.open_map(path_a), "F88-01 failure: open document A")
	_make_dirty(editor.document, Vector2(512, 512), 48, 24)
	_start_gate("lock")
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "F88-01 failure: A job started")
	check(_wait_gate(), "F88-01 failure: A worker reached the lock barrier")
	check(editor.open_map(path_b), "F88-01 failure: document B opens while A's job is held")
	var b_due: int = editor._autosave_clock.next_due_ms()
	var last_before: String = editor.last_autosave
	_make_dirty(editor.document, Vector2(400, 600), 20, 8)
	# Force the held A job to fail at its verification phase.
	editor._autosave_job["store"].failure = "verify"
	_gate_release.post()
	_await_autosave(editor)
	check(editor._autosave_clock.failed_attempts() == 0,
		"F88-01 failure: an old job's failure does not schedule retry on B")
	check(editor._autosave_clock.next_due_ms() == b_due,
		"F88-01 failure: an old job's failure does not move B's clock")
	check(editor.last_autosave == last_before,
		"F88-01 failure: an old job's failure does not change B's last_autosave")
	check(not editor.status.text.contains("Autosave failed"),
		"F88-01 failure: an old job's failure is not reported as B's status (%s)" % editor.status.text)
	_lifecycle_fixed_now = b_due
	editor._idle_housekeeping()
	_await_autosave(editor)
	check(not editor.last_autosave.is_empty() \
		and editor.last_autosave.begins_with(Store.project_dir(root_dir, path_b)),
		"F88-01 failure: B still receives its own autosave after the stale failure")
	editor.queue_free()
	await process_frame


func lifecycle_manual_save(brave_path: String, scratch: String) -> void:
	_lifecycle_fixed_now = 1000
	var editor := await _fresh_lifecycle_editor(scratch, "manual-save")
	var path_a := copy_package(brave_path, scratch.path_join("life-save-a")).path_join(brave_path.get_file())
	var root_dir := scratch.path_join("autosaves-life-save")
	editor.autosave_custom_root = root_dir
	check(editor.open_map(path_a), "F88-01 manual save: open document A")
	_make_dirty(editor.document, Vector2(512, 512), 48, 24)
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	_await_autosave(editor)
	var first_slot: String = editor.last_autosave
	check(not first_slot.is_empty(), "F88-01 manual save: initial recovery slot exists")
	_make_dirty(editor.document, Vector2(600, 512), 20, 8)
	_start_gate("lock")
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "F88-01 manual save: job started")
	check(_wait_gate(), "F88-01 manual save: worker reached the lock barrier")
	var manual_path := scratch.path_join("life-manual-save.bzmag")
	editor.save_project(manual_path)
	check(FileAccess.file_exists(manual_path), "F88-01 manual save: the manual save succeeded while the job was held")
	var manual_due: int = editor._autosave_clock.next_due_ms()
	check(manual_due == _lifecycle_fixed_now + editor._autosave_clock.interval_ms,
		"F88-01 manual save: the manual save reset the schedule")
	var last_after_save: String = editor.last_autosave
	var status_after_save: String = editor.status.text
	_gate_release.post()
	_await_autosave(editor)
	check(editor.last_autosave == last_after_save,
		"F88-01 manual save: the older job's completion did not overwrite last_autosave")
	check(editor._autosave_clock.next_due_ms() == manual_due,
		"F88-01 manual save: the older job's completion did not move the post-save schedule")
	check(editor._autosave_clock.failed_attempts() == 0,
		"F88-01 manual save: the older job's success kept the post-save retry state clean")
	check(editor.status.text == status_after_save,
		"F88-01 manual save: the older job's completion left the post-save status unchanged")
	var project := Store.project_dir(root_dir, path_a)
	var published := Store.latest(project)
	check(published != first_slot and Document.new().open(published),
		"F88-01 manual save: the older job's historical snapshot is still a valid slot on disk")
	editor.queue_free()
	await process_frame


func lifecycle_reopen_generation(brave_path: String, scratch: String) -> void:
	_lifecycle_fixed_now = 1000
	var editor := await _fresh_lifecycle_editor(scratch, "reopen")
	var path_a := copy_package(brave_path, scratch.path_join("life-reopen-a")).path_join(brave_path.get_file())
	var root_dir := scratch.path_join("autosaves-life-reopen")
	editor.autosave_custom_root = root_dir
	check(editor.open_map(path_a), "F88-01 reopen: open document A")
	var first_doc: Document = editor.document
	var first_id: int = first_doc.document_id
	_make_dirty(first_doc, Vector2(512, 512), 48, 24)
	var first_edits: int = first_doc.edits.size()
	_start_gate("lock")
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "F88-01 reopen: first-generation job started")
	check(_wait_gate(), "F88-01 reopen: worker reached the lock barrier")
	# Reopening the same project path creates a NEW document generation.
	check(editor.open_map(path_a), "F88-01 reopen: the same project reopens as a new document generation")
	var second_doc: Document = editor.document
	check(second_doc.document_id != first_id, "F88-01 reopen: the reopened document has a new identity")
	var new_due: int = editor._autosave_clock.next_due_ms()
	var last_before: String = editor.last_autosave
	_make_dirty(second_doc, Vector2(400, 600), 20, 8)
	var new_edits: int = second_doc.edits.size()
	_gate_release.post()
	_await_autosave(editor)
	var old_slot := Store.latest(Store.project_dir(root_dir, path_a))
	var old_probe := Document.new()
	check(not old_slot.is_empty() and old_probe.open(old_slot) and old_probe.edits.size() == first_edits,
		"F88-01 reopen: the first generation's snapshot stays valid with its captured revision")
	check(editor.last_autosave == last_before,
		"F88-01 reopen: the old generation's completion did not change the new generation's last_autosave")
	check(editor._autosave_clock.next_due_ms() == new_due,
		"F88-01 reopen: the old generation's completion did not move the new generation's clock")
	_lifecycle_fixed_now = new_due
	editor._idle_housekeeping()
	_await_autosave(editor)
	var new_probe := Document.new()
	check(new_probe.open(editor.last_autosave) and new_probe.edits.size() == new_edits,
		"F88-01 reopen: the new generation receives its own snapshot with its own edits")
	editor.queue_free()
	await process_frame


func lifecycle_thread_start_failure(brave_path: String, scratch: String) -> void:
	_lifecycle_fixed_now = 1000
	var editor := await _fresh_lifecycle_editor(scratch, "start-fail")
	var path_a := copy_package(brave_path, scratch.path_join("life-start-a")).path_join(brave_path.get_file())
	var root_dir := scratch.path_join("autosaves-life-start")
	editor.autosave_custom_root = root_dir
	check(editor.open_map(path_a), "F88-02: open document A")
	var doc: Document = editor.document
	_make_dirty(doc, Vector2(512, 512), 48, 24)
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(_await_autosave(editor) or editor.last_autosave.is_empty() == false,
		"F88-02: setup publishes a good recovery slot")
	var good_slot: String = editor.last_autosave
	var project := Store.project_dir(root_dir, path_a)
	check(not good_slot.is_empty() and Store.latest(project) == good_slot,
		"F88-02: setup slot is the latest recovery generation")
	_make_dirty(doc, Vector2(600, 512), 20, 8)
	var slots_before := Store.slots(project).duplicate()
	editor._autosave_start_error_source = Callable(self, "_forced_start_error")
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread == null, "F88-02: failed Thread.start leaves no thread")
	check(editor._autosave_job.is_empty(), "F88-02: failed Thread.start leaves no job state")
	check(editor._autosave_clock.failed_attempts() == 1,
		"F88-02: failed Thread.start schedules the bounded retry")
	check(editor._autosave_clock.next_due_ms() == _lifecycle_fixed_now + editor._autosave_clock.retry_ms,
		"F88-02: the retry delay is the bounded first failure step")
	check(editor.status.text.contains("could not start"),
		"F88-02: failed Thread.start reports a diagnostic (%s)" % editor.status.text)
	check(Store.slots(project) == slots_before and Store.latest(project) == good_slot,
		"F88-02: the failed start created no slot and kept the latest slot")
	check(FileAccess.file_exists(good_slot) and Document.new().open(good_slot),
		"F88-02: previous recovery data still opens after the failed start")
	editor._autosave_start_error_source = Callable()
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "F88-02: a subsequent autosave starts after the failed attempt")
	_await_autosave(editor)
	check(editor._autosave_thread == null and editor._autosave_job.is_empty(),
		"F88-02: the successful follow-up leaves no thread or job state")
	check(editor.last_autosave != good_slot and FileAccess.file_exists(editor.last_autosave),
		"F88-02: the subsequent autosave publishes a new verified slot")
	check(editor._autosave_clock.failed_attempts() == 0,
		"F88-02: a successful publication clears the retry state")
	editor.queue_free()
	await process_frame


func lifecycle_safe_shutdown(brave_path: String, scratch: String) -> void:
	_lifecycle_fixed_now = 1000
	_quit_calls.clear()
	var editor := await _fresh_lifecycle_editor(scratch, "shutdown")
	var path_a := copy_package(brave_path, scratch.path_join("life-shutdown-a")).path_join(brave_path.get_file())
	var root_dir := scratch.path_join("autosaves-life-shutdown")
	editor.autosave_custom_root = root_dir
	check(editor.open_map(path_a), "F88-03: open shutdown fixture: " + editor.status.text)
	var doc: Document = editor.document
	var project := Store.project_dir(root_dir, path_a)
	_make_dirty(doc, Vector2(512, 512), 40, 20)
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	_await_autosave(editor)
	var previous: String = editor.last_autosave
	check(not previous.is_empty() and FileAccess.file_exists(previous),
		"F88-03: initial recovery generation published")

	# Cancellable phases: the worker aborts at a safe boundary before the
	# publication rename; the previous generation is preserved untouched.
	for phase: String in ["lock", "snapshot", "verify"]:
		_make_dirty(doc, Vector2(600, 512), 20, 8)
		var slots_before := Store.slots(project).duplicate()
		_lifecycle_fixed_now = maxi(_lifecycle_fixed_now, editor._autosave_clock.next_due_ms())
		_start_gate(phase)
		_quit_calls.clear()
		editor._idle_housekeeping()
		check(editor._autosave_thread != null, "F88-03[%s]: job starts" % phase)
		check(_wait_gate(), "F88-03[%s]: worker reached the phase barrier" % phase)
		var t0 := Time.get_ticks_usec()
		editor._terminate(0)
		check(_quit_calls.is_empty(), "F88-03[%s]: quit waits for the recovery transaction" % phase)
		check(editor.status.text.contains("Finishing background recovery snapshot"),
			"F88-03[%s]: finishing state is visible (%s)" % [phase, editor.status.text])
		check(editor.autosave_progress_text().contains(phase),
			"F88-03[%s]: actual progress names the current phase (%s)" % [phase, editor.autosave_progress_text()])
		_gate_release.post()
		_await_autosave(editor)
		var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		print("NS23-QUIT-LATENCY phase=%s cancelled=true ms=%.1f" % [phase, elapsed_ms])
		check(_quit_calls.size() == 1 and _quit_calls[0] == 0,
			"F88-03[%s]: quit fires after the worker finished" % phase)
		editor._idle_housekeeping()
		check(editor._autosave_thread == null and Store.slots(project) == slots_before,
			"F88-03[%s]: no replacement autosave starts in the quitting frame" % phase)
		editor._autosave_quitting = false
		check(Store.slots(project) == slots_before and Store.latest(project) == previous,
			"F88-03[%s]: previous valid generation preserved" % phase)
		check(FileAccess.file_exists(previous) and Document.new().open(previous),
			"F88-03[%s]: previous slot still reopens" % phase)
		check(_abandoned_stage_count(project) == 0,
			"F88-03[%s]: no abandoned stage directory left behind" % phase)

	# Non-cancellable phases: the artifact rename is the point of no return; the
	# transaction completes and quits right after the result is applied.
	for phase: String in ["publish", "retention"]:
		_make_dirty(doc, Vector2(700, 512), 20, 8)
		var before_latest := Store.latest(project)
		_lifecycle_fixed_now = maxi(_lifecycle_fixed_now, editor._autosave_clock.next_due_ms())
		_start_gate(phase)
		_quit_calls.clear()
		editor._idle_housekeeping()
		check(editor._autosave_thread != null, "F88-03[%s]: job starts" % phase)
		check(_wait_gate(), "F88-03[%s]: worker reached the phase barrier" % phase)
		var t1 := Time.get_ticks_usec()
		editor._terminate(0)
		check(_quit_calls.is_empty(), "F88-03[%s]: quit never interrupts a committed publication" % phase)
		check(editor.status.text.contains("Finishing background recovery snapshot"),
			"F88-03[%s]: finishing state is visible (%s)" % [phase, editor.status.text])
		_gate_release.post()
		_await_autosave(editor)
		var elapsed_ms := float(Time.get_ticks_usec() - t1) / 1000.0
		print("NS23-QUIT-LATENCY phase=%s cancelled=false ms=%.1f" % [phase, elapsed_ms])
		check(_quit_calls.size() == 1 and _quit_calls[0] == 0,
			"F88-03[%s]: quit fires after the committed transaction completes" % phase)
		editor._idle_housekeeping()
		check(editor._autosave_thread == null,
			"F88-03[%s]: no replacement autosave starts in the quitting frame" % phase)
		editor._autosave_quitting = false
		var latest := Store.latest(project)
		check(latest != before_latest and Document.new().open(latest),
			"F88-03[%s]: the committed snapshot is published and reopens" % phase)
		previous = latest

	# Overlap audit: a synchronous autosave_now must never race the in-flight
	# background publication or its slot sequence.
	_make_dirty(doc, Vector2(800, 512), 16, 6)
	var before_overlap := Store.latest(project)
	_lifecycle_fixed_now = maxi(_lifecycle_fixed_now, editor._autosave_clock.next_due_ms())
	_start_gate("lock")
	editor._autosave_quitting = false
	_quit_calls.clear()
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "F88-03 overlap: fixture job started")
	check(_wait_gate(), "F88-03 overlap: fixture worker reached the barrier")
	check(not editor.autosave_now(root_dir),
		"F88-03 overlap: synchronous autosave refuses while a background publication is in flight")
	check(Store.latest(project) == before_overlap,
		"F88-03 overlap: the refused synchronous autosave created no slot")
	_gate_release.post()
	_await_autosave(editor)
	check(Store.latest(project) != before_overlap and Document.new().open(Store.latest(project)),
		"F88-03 overlap: exactly the background job published its slot")
	editor.queue_free()
	await process_frame


func _abandoned_stage_count(project: String) -> int:
	var count := 0
	for dir_name in DirAccess.get_directories_at(project):
		if String(dir_name).begins_with(".bzmag-"):
			count += 1
	return count


## NS23 Wave C (F88-06): a running background autosave must not keep the editor
## at full frame rate; bounded completion polling replaces it while input wake
## and the responsive finishing state stay intact.
func lifecycle_responsiveness(brave_path: String, scratch: String) -> void:
	_lifecycle_fixed_now = 1000
	var editor := await _fresh_lifecycle_editor(scratch, "responsive")
	var path_a := copy_package(brave_path, scratch.path_join("life-resp-a")).path_join(brave_path.get_file())
	var root_dir := scratch.path_join("autosaves-life-resp")
	editor.autosave_custom_root = root_dir
	# Manual binding (no open_map asset scan): the only live work measured
	# below is the background autosave job.
	var document := Document.new()
	check(document.open(path_a), "F88-06: open fixture: " + document.error)
	editor.document = document
	editor.top.document = document
	editor.scene_view.document = document
	editor.scene_view.bind(document)
	editor.object_tool.bind(document, editor.top, editor.scene_view)
	document.terrain_changed.connect(editor.mark_refresh)
	editor.remember_saved_changes()
	for _i in 2:
		await process_frame
	_make_dirty(document, Vector2(512, 512), 32, 16)
	editor._process(0.0)
	editor.drain_view_refresh()
	check(not editor._has_live_frame_work(), "F88-06: idle editor has no live frame work before the job")
	_start_gate("lock")
	_lifecycle_fixed_now = editor._autosave_clock.next_due_ms()
	editor._idle_housekeeping()
	check(editor._autosave_thread != null, "F88-06: background autosave job started")
	check(_wait_gate(), "F88-06: worker reached the lock barrier")
	check(not editor._has_live_frame_work(),
		"F88-06: a running background autosave does not make live frame work")
	check(editor._frame_policy_target(editor._has_live_frame_work(), true) == editor.FRAME_FPS_IDLE,
		"F88-06: focused policy stays on the idle cap while the worker runs")
	check(editor._autosave_poll_timer != null and not editor._autosave_poll_timer.is_stopped(),
		"F88-06: bounded completion poll timer drives job completion")
	editor.set_process(false)
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(10, 10)
	editor._input(ev)
	check(editor.is_processing(), "F88-06: input wakes the frame path while a job runs")
	_gate_release.post()
	_await_autosave(editor)
	check(not editor._has_live_frame_work(), "F88-06: live work stays false after completion")
	check(editor._autosave_poll_timer == null or editor._autosave_poll_timer.is_stopped(),
		"F88-06: completion poll timer stops when the job finishes")
	editor.queue_free()
	await process_frame
