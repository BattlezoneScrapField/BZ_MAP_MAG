extends SceneTree
## Headless witness for conflict-safe recovery: local edit + external source
## change + recovery snapshot + reopen after the source changed.

const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const Watch := preload("res://core/external_change.gd")

var failures := 0

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Pass Brave BZN and an existing scratch directory.")
		quit(2)
		return
	var scratch: String = args[1]
	var folder := scratch.path_join("map")
	DirAccess.make_dir_recursive_absolute(folder)
	var source_dir: String = args[0].get_base_dir()
	for name: String in DirAccess.get_files_at(source_dir):
		var lower := name.to_lower()
		if lower.get_extension() in ["bzn", "trn", "inf", "ter", "wat", "sky", "dds", "des", "tga"] \
			and lower.get_basename() == "braveliltoaster":
			var src := source_dir.path_join(name)
			var dst := folder.path_join(name)
			var input := FileAccess.open(src, FileAccess.READ)
			var output := FileAccess.open(dst, FileAccess.WRITE)
			output.store_buffer(input.get_buffer(input.get_length()))
			output.close()
			input.close()
	var map_path := folder.path_join("braveliltoaster.bzn")
	var doc := Document.new()
	if not doc.open(map_path):
		printerr(doc.error)
		quit(1)
		return
	var original_sha: String = String(doc.package.files.get("braveliltoaster.bzn", ""))
	var center := 512 + 512 * doc.package.terrain.dimensions.x
	var intended := doc.package.terrain.heights[center] + 5.0
	doc.set_height(center, intended)
	check(doc.edits.has(center), "local height edit is present before the conflict")

	# External change: rewrite the BZN with one extra byte while keeping the path.
	var bzn_path := map_path
	var bytes := FileAccess.get_file_as_bytes(bzn_path)
	bytes.append(0x20)
	var handle := FileAccess.open(bzn_path, FileAccess.WRITE)
	handle.store_buffer(bytes)
	handle.close()
	check(FileAccess.get_sha256(bzn_path) != original_sha, "source BZN changed externally")

	var writer := Snapshots.new()
	var ordinary := scratch.path_join("ordinary.bzmag")
	check(not writer.save_project(doc, ordinary), "ordinary save refuses a changed source")
	check(String(writer.error).begins_with("Source changed"), "ordinary save names the source conflict")

	var watch := Watch.new()
	watch.watch(folder, doc.package.files, map_path)
	var observed := watch.verify_now()
	check(Array(observed["modified"]).has("braveliltoaster.bzn"), "mandatory verification sees the hidden external edit")
	var current_files := doc.package.files.duplicate()
	current_files["braveliltoaster.bzn"] = FileAccess.get_sha256(bzn_path)
	var recovery := folder.path_join("recovery-conflict.bzmag")
	check(writer.save_recovery_snapshot(doc, recovery, current_files), writer.error)

	var recovered := Document.new()
	check(recovered.open(recovery), recovered.error)
	check(recovered.package.terrain.heights[center] == intended, "recovery snapshot reopens with the local height edit")
	check(recovered.edits.has(center), "recovery snapshot preserves the edit journal")
	check(recovered.package.files["braveliltoaster.bzn"] != original_sha, "recovery records the externally changed source")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
