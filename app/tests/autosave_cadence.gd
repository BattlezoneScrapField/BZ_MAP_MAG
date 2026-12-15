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
