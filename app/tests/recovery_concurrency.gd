extends SceneTree
## Independent-process witness for concurrent recovery publication.
##
## Writer A saves a recovery snapshot to a maximum-size map and is killed at a
## deterministic barrier after the blob folder (or the artifact) is published.
## Writer B then reclaims the stale target lock, adopts the exact immutable
## blobs and publishes its own artifact. The test proves that a failed writer's
## blobs are never deleted while another recovery can reference them.

const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0
var scratch := ""


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)


func copy_file(from_path: String, to_path: String) -> bool:
	var input := FileAccess.open(from_path, FileAccess.READ)
	if input == null:
		return false
	var output := FileAccess.open(to_path, FileAccess.WRITE)
	if output == null:
		input.close()
		return false
	output.store_buffer(input.get_buffer(input.get_length()))
	output.close()
	input.close()
	return true


## A valid layered TER at the maximum native map size, so the recovery baseline
## is stored as sidecar blobs rather than embedded bytes.
func write_max_ter(path: String, origin: Vector2i, dims: Vector2i) -> bool:
	if dims.x % Terrain.BLOCK != 0 or dims.y % Terrain.BLOCK != 0:
		return false
	var columns := dims.x / Terrain.BLOCK
	var rows := dims.y / Terrain.BLOCK
	var block_bytes := 1 + 256 * 4 + 256 * 3 + 8
	var bytes := PackedByteArray()
	bytes.resize(16 + columns * rows * block_bytes)
	bytes.encode_u32(0, 0x52524554)
	bytes.encode_u32(4, 5)
	bytes.encode_s16(8, origin.x)
	bytes.encode_s16(10, origin.y)
	bytes.encode_s16(12, origin.x + dims.x)
	bytes.encode_s16(14, origin.y + dims.y)
	var at := 16
	for block in columns * rows:
		bytes[at] = 3
		for sample in 256:
			var height := 100.0 + float((block + sample) % 97) * 0.25 + float(sample % 7) * 0.03125
			bytes.encode_float(at + 1 + sample * 4, height)
			var color_at := at + 1 + 1024 + sample * 3
			bytes[color_at] = (block + sample) & 255
			bytes[color_at + 1] = (sample * 7) & 255
			bytes[color_at + 2] = (block * 13) & 255
		at += block_bytes
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return false
	output.store_buffer(bytes)
	output.close()
	return FileAccess.get_file_as_bytes(path).size() == bytes.size()


func spawn_child(map_path: String, target: String, barrier: String, ready: String, wait: String) -> int:
	OS.set_environment("BZMAG_RECOVERY_TEST_" + barrier + "_READY", ready)
	OS.set_environment("BZMAG_RECOVERY_TEST_" + barrier + "_WAIT", wait)
	var args := [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/recovery_concurrency_child.gd",
		"--", map_path, target,
	]
	var pid := OS.create_process(OS.get_executable_path(), args)
	OS.set_environment("BZMAG_RECOVERY_TEST_" + barrier + "_READY", "")
	OS.set_environment("BZMAG_RECOVERY_TEST_" + barrier + "_WAIT", "")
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
	# A terminated process still needs the OS to release its handles; the target
	# lock's delete probe can otherwise race the last handle close.
	OS.delay_msec(750)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass the Brave BZN fixture and an existing scratch directory.")
		quit(2)
		return
	var brave := String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	var big_dir := scratch.path_join("big-map")
	var flat := Snapshots.new()
	check(flat.create_native_flat_map(brave, big_dir, 4096),
		"the concurrency fixture creates a 4096 m native map: " + flat.error)
	var source_dir := brave.get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		if name.get_basename().to_lower() == brave.get_file().get_basename().to_lower() \
			and name.get_extension().to_lower() in ["dds", "des", "tga"]:
			copy_file(source_dir.path_join(name), big_dir.path_join(name))
	var big_bzn := big_dir.path_join(brave.get_file())
	var big_ter := Terrain.new()
	check(big_ter.decode(FileAccess.get_file_as_bytes(big_dir.path_join(brave.get_file().get_basename() + ".ter"))),
		"the generated concurrency TER decodes: " + big_ter.error)
	check(write_max_ter(big_dir.path_join(brave.get_file().get_basename() + ".ter"), big_ter.origin, big_ter.dimensions),
		"the concurrency TER reaches the maximum layered size")
	var document := Document.new()
	check(document.open(big_bzn), "the concurrency map opens: " + document.error)
	var dims: Vector2i = document.package.terrain.dimensions
	var center := (dims.x * dims.y) / 2 + 41
	document.set_height(center, document.package.terrain.heights[center] + 3.0)
	var observed: Dictionary = document.package.files.duplicate()

	# --- Writer A dies after publishing blobs; writer B adopts them -----------
	var target_blobs := scratch.path_join("recovery-concurrent-blobs.bzmag")
	var ready_blobs := scratch.path_join("blobs.ready")
	var wait_blobs := scratch.path_join("blobs.wait")
	var pid_blobs := spawn_child(big_bzn, target_blobs, "BLOBS", ready_blobs, wait_blobs)
	if wait_ready(ready_blobs, pid_blobs, "the blob barrier is reached"):
		var writer := Snapshots.new()
		var locked := writer.save_recovery_snapshot(document, target_blobs, observed)
		check(not locked and String(writer.error).contains("owns this target"),
			"a live writer owns the target: " + writer.error)
		kill_child(pid_blobs)
		var recovered_writer := Snapshots.new()
		var adopted := recovered_writer.save_recovery_snapshot(document, target_blobs, observed)
		check(adopted, "writer B reclaims the stale lock and publishes: " + recovered_writer.error)
		check(DirAccess.dir_exists_absolute(target_blobs + ".blobs"),
			"the adopted sidecar blob folder survives writer A's failure")
		check(DirAccess.dir_exists_absolute(Snapshots.target_lock_path(target_blobs)),
			"writer B's release leaves a reclaimable owner, not a destructive unlink")
		var next_writer := Snapshots.new()
		var next_lock := next_writer._acquire_target_lock(target_blobs)
		check(not next_lock.is_empty(), "the next writer reclaims writer B's released owner")
		next_writer._release_target_lock(next_lock)
		var reopened := Document.new()
		check(reopened.open(target_blobs), "writer B's artifact reopens: " + reopened.error)
		check(reopened.package.terrain.heights[center] == document.package.terrain.heights[center],
			"writer B's artifact reproduces its edit")
		check(String(reopened.recovery_baseline).contains("sidecar"),
			"the recovered baseline is the adopted sidecar")

	# --- Writer A dies after publishing the artifact --------------------------
	var target_artifact := scratch.path_join("recovery-concurrent-artifact.bzmag")
	var ready_artifact := scratch.path_join("artifact.ready")
	var wait_artifact := scratch.path_join("artifact.wait")
	var pid_artifact := spawn_child(big_bzn, target_artifact, "ARTIFACT", ready_artifact, wait_artifact)
	if wait_ready(ready_artifact, pid_artifact, "the artifact barrier is reached"):
		var writer2 := Snapshots.new()
		var blocked := writer2.save_recovery_snapshot(document, target_artifact, observed)
		check(not blocked, "a completed artifact blocks a second writer")
		kill_child(pid_artifact)
		check(FileAccess.file_exists(target_artifact),
			"a kill after the artifact publication leaves the artifact present")
		check(DirAccess.dir_exists_absolute(target_artifact + ".blobs"),
			"a kill after the artifact publication leaves the blobs present")
		var reopened2 := Document.new()
		check(reopened2.open(target_artifact), "the killed writer's artifact still reopens: " + reopened2.error)
		var cleanup_target := scratch.path_join("recovery-after-artifact.bzmag")
		var cleanup_writer := Snapshots.new()
		check(cleanup_writer.save_recovery_snapshot(document, cleanup_target, observed),
			"a later write succeeds and sweeps the artifact-killed stage: " + cleanup_writer.error)
		var leftover: Array[String] = []
		for entry in DirAccess.get_directories_at(scratch):
			if String(entry).begins_with(".bzmag-"):
				leftover.append(String(entry))
		for entry in DirAccess.get_files_at(scratch):
			if String(entry).begins_with(".bzmag-") and String(entry).ends_with(".owner"):
				leftover.append(String(entry))
		check(leftover.is_empty(), "the artifact-killed stage and owner marker are swept: " + str(leftover))

	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
