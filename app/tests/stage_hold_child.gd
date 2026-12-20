extends SceneTree
## Child writer for the autosave_store power-cut staging tests. It enters a real
## Snapshots write and blocks at the test-only STAGE barrier so the parent can
## kill it between staging creation and publication.

const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("CHILD_USAGE <project|recovery|export|newmap> <fixture> <target>")
		quit(2)
		return
	var mode := String(args[0])
	var fixture := String(args[1])
	var target := String(args[2])
	var writer := Snapshots.new()
	var ok := false
	if mode == "newmap":
		ok = writer.create_native_flat_map(fixture, target, 512, 100.0, "", {})
	else:
		var document := Document.new()
		if not document.open(fixture):
			printerr("CHILD_OPEN_FAILED " + document.error)
			quit(3)
			return
		if mode == "project":
			ok = writer.save_project(document, target)
		elif mode == "recovery":
			ok = writer.save_recovery_snapshot(document, target, document.package.files)
		elif mode == "export":
			ok = writer.export_native(document, target)
		else:
			printerr("CHILD_UNKNOWN_MODE " + mode)
			quit(2)
			return
	print("CHILD_STAGE ok=%s error=%s" % [str(ok), writer.error])
	quit(0 if ok else 1)
