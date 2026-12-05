extends SceneTree
## Independent writer for the recovery publication concurrency witness.
##
## Opens the prepared maximum-size map, makes one local edit and saves a
## recovery snapshot to the target. The parent test sets a test-only barrier in
## the environment, so this process dies exactly after the blob folder or the
## artifact has been published.

const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("CHILD_USAGE <map.bzn> <target.bzmag>")
		quit(2)
		return
	var map_path := String(args[0])
	var target := String(args[1])
	var document := Document.new()
	if not document.open(map_path):
		printerr("CHILD_OPEN_FAILED " + document.error)
		quit(1)
		return
	var dimensions: Vector2i = document.package.terrain.dimensions
	var index := (dimensions.x * dimensions.y) / 2 + 23
	var heights: PackedFloat32Array = document.package.terrain.heights
	document.set_height(index, heights[index] + 2.5)
	var writer := Snapshots.new()
	var ok := writer.save_recovery_snapshot(document, target, document.package.files)
	print("CHILD_SAVE ok=%s error=%s" % [str(ok), writer.error])
	quit(0 if ok else 3)
