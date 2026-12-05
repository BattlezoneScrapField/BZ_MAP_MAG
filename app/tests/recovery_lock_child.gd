extends SceneTree
## Independent contender for the stale-lock takeover witness.
##
## The child reaches the target-lock acquisition path, pauses on a test-only
## environment barrier while every contender has observed the same stale lock,
## records whether it acquired, and holds the lock briefly so the other two
## processes actually race a live replacement.

const Snapshots := preload("res://bridge/snapshots.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("CHILD_USAGE <target.bzmag> <result.json> <hold_ms>")
		quit(2)
		return
	var target := String(args[0])
	var result_path := String(args[1])
	var hold_ms := int(args[2])
	var writer := Snapshots.new()
	var lock := writer._acquire_target_lock(target)
	var record := {"acquired": not lock.is_empty(), "pid": OS.get_process_id(), "lock": lock}
	var handle := FileAccess.open(result_path, FileAccess.WRITE)
	if handle == null:
		printerr("CHILD_RESULT_UNWRITABLE " + result_path)
		quit(3)
		return
	handle.store_string(JSON.stringify(record))
	handle.close()
	if not lock.is_empty():
		OS.delay_msec(hold_ms)
		writer._release_target_lock(lock)
	quit(0)
