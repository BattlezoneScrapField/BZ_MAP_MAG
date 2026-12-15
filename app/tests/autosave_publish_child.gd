extends SceneTree
## Cross-process autosave publisher for tools/Test-AutosaveCrossProcess.ps1.
## Modes:
##   publish <fixture.bzn> <root> <out.json>
##   hold    <fixture.bzn> <root> <marker.txt> [hold_ms]
## The hold mode acquires the real .publish-lock and keeps the owner handle
## open; the parent kills it to prove an owner process hard termination is
## reclaimable. Output is written to a file so the parent never parses chat.

const Document := preload("res://core/map_document.gd")
const Store := preload("res://core/autosave_store.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("args: mode fixture root [out|marker] [hold_ms]")
		quit(2)
		return
	var mode := args[0]
	var fixture := args[1]
	var root_dir := args[2]
	var document := Document.new()
	if not document.open(fixture):
		printerr("open failed: " + document.error)
		quit(3)
		return
	document.begin_stroke()
	document.dab(Vector2(512.0, 512.0), 48, 16)
	document.end_stroke()
	var store := Store.new()
	if mode == "publish":
		var out_path := args[3]
		var slot: String = store.publish(document, root_dir, 3)
		var out := FileAccess.open(out_path, FileAccess.WRITE)
		if out != null:
			out.store_string(JSON.stringify({"slot": slot, "error": store.error}))
			out.close()
		quit(0)
		return
	if mode == "hold":
		var marker := args[3]
		var hold_ms := int(args[4]) if args.size() > 4 else 30000
		var project := Store.project_dir(root_dir, document.package.source_path)
		DirAccess.make_dir_recursive_absolute(project)
		var acquired: bool = store._acquire_publish_lock(project)
		var mark := FileAccess.open(marker, FileAccess.WRITE)
		if mark != null:
			mark.store_string("held=%s" % str(acquired))
			mark.close()
		if acquired:
			OS.delay_msec(hold_ms)
			store._release_publish_lock()
		quit(0)
		return
	printerr("unknown mode " + mode)
	quit(2)
