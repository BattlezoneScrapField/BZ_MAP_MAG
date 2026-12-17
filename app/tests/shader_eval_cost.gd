extends SceneTree
## NS24 F91-07 benchmark (not a verdict stage): ShaderGraphStudio.evaluate_and_preview
## phase profile across evaluation radii on the real reference terrain fixture.
## Prints one JSON-like PHASE line per radius; used as performance evidence.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <fixture.bzn> <scratch_dir>")
		quit(1)
		return
	var fixture := String(args[0])
	var scratch := String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	root.size = Vector2i(1280, 720)
	var editor = EditorScene.instantiate()
	editor.settings_path = scratch.path_join("shader-eval-cost.cfg")
	root.add_child(editor)
	await _settle(3)
	if not editor.open_map(fixture):
		printerr("FAIL: open fixture: " + String(editor.status.text))
		quit(1)
		return
	await _settle(3)
	var doc: Document = editor.document
	editor.open_shader_studio(-1)
	await _settle(2)
	var studio = editor.shader_studio
	studio.begin(doc, Vector2i(256, 256), -1)
	await _settle(1)
	var radii := [64.0, 128.0, 256.0, 512.0]
	for radius_v in radii:
		var radius := float(radius_v)
		studio.eval_radius_m = radius
		# Warm once, then take 3 samples.
		var warm: Dictionary = studio.evaluate_and_preview()
		var samples: Array = []
		var last: Dictionary = {}
		for _i in 3:
			var res: Dictionary = studio.evaluate_and_preview()
			if not bool(res.get("ok", false)):
				failures += 1
				printerr("FAIL: evaluation failed at radius %.0f: %s" % [radius, String(res.get("error", ""))])
				break
			last = (studio.last_eval_metrics as Dictionary).duplicate(true)
			samples.append(last)
		if not bool(warm.get("ok", false)):
			failures += 1
			printerr("FAIL: warm evaluation failed at radius %.0f: %s" % [radius, String(warm.get("error", ""))])
			continue
		var totals: Array = []
		for s_v in samples:
			totals.append(float((s_v as Dictionary).get("total_usec", 0)))
		totals.sort()
		var median: float = totals[totals.size() / 2] if not totals.is_empty() else 0.0
		print("SHADER_EVAL_PHASE radius=%.0f region=%dx%d prepare_usec=%d evaluate_usec=%d materialize_usec=%d upload_usec=%d admission_usec=%d total_usec=%d median_total_usec=%.0f" % [
			radius, int(last.get("region_w", 0)), int(last.get("region_h", 0)),
			int(last.get("prepare_usec", 0)), int(last.get("evaluate_usec", 0)),
			int(last.get("materialize_usec", 0)), int(last.get("upload_usec", 0)),
			int(last.get("admission_usec", 0)), int(last.get("total_usec", 0)), median])
	editor.queue_free()
	await _settle(2)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
