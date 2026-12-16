extends SceneTree
## NS23 Wave C (F88-06) runtime-responsiveness measurement harness.
##
## Headless/synthetic evidence only: it measures the editor's frame policy while
## a background autosave publication is actually running (held at the store's
## lock phase barrier), the editor's process state, the bounded completion-poll
## cadence and the idle-tick cadence over one real second.
##
## Physical desktop FPS/frame times, process CPU, GPU, memory, disk activity and
## input-to-visible-update latency are NOT measured here and stay NOT_RUN.
##
## Usage:
##   godot --headless --path app --script res://tests/runtime_responsiveness.gd -- <brave_bzn> <scratch>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")

var failures := 0
var gate_phase := ""
var gate_entered: Semaphore = null
var gate_release: Semaphore = null


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _phase_hook(phase: String) -> void:
	if phase == gate_phase and gate_release != null:
		var release: Semaphore = gate_release
		gate_phase = ""
		gate_entered.post()
		release.wait()


func _wait_gate(timeout_ms: int = 15000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if gate_entered.try_wait():
			return true
		OS.delay_msec(5)
	return false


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


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass the Brave BZN fixture and a scratch directory.")
		quit(2)
		return
	var brave_path := args[0]
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)
	var cfg_path := scratch.path_join("responsiveness.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)
	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	for _i in 3:
		await process_frame
	var map_path := copy_package(brave_path, scratch.path_join("resp-map")).path_join(brave_path.get_file())
	editor.autosave_custom_root = scratch.path_join("resp-autosaves")
	# Manual binding (no open_map asset scan thread) so the only live work is
	# the background autosave publication under measurement.
	var doc := Document.new()
	check(doc.open(map_path), "F88-06 measure: open fixture: " + doc.error)
	editor.document = doc
	editor.top.document = doc
	editor.scene_view.document = doc
	editor.scene_view.bind(doc)
	editor.object_tool.bind(doc, editor.top, editor.scene_view)
	doc.terrain_changed.connect(editor.mark_refresh)
	editor.remember_saved_changes()
	for _i in 2:
		await process_frame
	doc.begin_stroke()
	doc.dab(Vector2(512, 512), 32, 16)
	doc.end_stroke()
	# Drain the edit's geometry/tiles so only the background job is live work.
	editor._process(0.0)
	editor.drain_view_refresh()
	editor.set_process(false)
	check(not editor._has_live_frame_work(), "F88-06 measure: idle before the job")

	editor._autosave_phase_hook = Callable(self, "_phase_hook")
	gate_entered = Semaphore.new()
	gate_release = Semaphore.new()
	gate_phase = "lock"
	check(editor._start_autosave_job(), "F88-06 measure: background autosave job starts")
	check(_wait_gate(), "F88-06 measure: worker held at the lock phase barrier")

	var live_work: bool = editor._has_live_frame_work()
	var policy_target: int = editor._frame_policy_target(live_work, true)
	var old_policy_target: int = editor._frame_policy_target(true, true)
	check(not live_work, "F88-06 measure: running worker is not live frame work")
	check(policy_target == editor.FRAME_FPS_IDLE,
		"F88-06 measure: focused idle cap applies with a worker in flight (%d)" % policy_target)

	# Observe one real second: process frames from the engine loop, editor
	# process state, idle timer ticks and bounded poll timer ticks.
	var poll_ticks := [0]
	var idle_ticks := [0]
	if editor._autosave_poll_timer != null:
		editor._autosave_poll_timer.timeout.connect(func() -> void: poll_ticks[0] += 1)
	if editor._idle_timer != null:
		editor._idle_timer.timeout.connect(func() -> void: idle_ticks[0] += 1)
	var frames_before := Engine.get_process_frames()
	var wall_start := Time.get_ticks_usec()
	await create_timer(1.0).timeout
	var wall_ms := float(Time.get_ticks_usec() - wall_start) / 1000.0
	var engine_frames := Engine.get_process_frames() - frames_before
	var processing_after: bool = editor.is_processing()
	print("NS23_RUNTIME phase=autosave_held live_work=%s policy_fps=%d old_live_policy_fps=%d display_refresh_basis=%d poll_ticks_per_s=%d idle_ticks_per_s=%d engine_frames=%d wall_ms=%.1f editor_processing=%s poll_interval_ms=%.0f" % [
		str(live_work), policy_target, old_policy_target, editor._display_refresh(),
		poll_ticks[0], idle_ticks[0], engine_frames, wall_ms, str(processing_after),
		editor._autosave_poll_timer.wait_time * 1000.0 if editor._autosave_poll_timer != null else 0.0])
	print("NS23_RUNTIME physical_desktop=NOT_RUN process_cpu=NOT_MEASURED gpu=NOT_MEASURED disk=NOT_MEASURED input_to_visible_latency=NOT_MEASURED")

	gate_release.post()
	var deadline := Time.get_ticks_msec() + 30000
	while editor._autosave_thread != null and Time.get_ticks_msec() < deadline:
		editor._poll_autosave_job()
		if editor._autosave_thread != null:
			OS.delay_msec(10)
	editor._poll_autosave_job()
	check(editor._autosave_thread == null, "F88-06 measure: background job completed after the barrier")
	check(not editor._has_live_frame_work(), "F88-06 measure: idle after completion")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
