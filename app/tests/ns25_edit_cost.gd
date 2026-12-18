extends SceneTree
## NS25 performance battery: large-map load/edit, Shader/Node async bursts,
## cooperative cancel, full-map bake, memory growth and process/GPU telemetry.
## Usage: godot --path app --resolution 1280x720 --script res://tests/ns25_edit_cost.gd -- <brave.bzn> <plgr.bzn> <scratch>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")
const ShaderGraph := preload("res://nodes/shader_graph.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(360.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _settle(frames: int = 3) -> void:
	for _i in frames:
		await process_frame


func _stats(samples: Array) -> Dictionary:
	if samples.is_empty():
		return {"med": 0.0, "p95": 0.0, "max": 0.0}
	var sorted := samples.duplicate()
	sorted.sort()
	var n := sorted.size()
	return {
		"med": float(sorted[n / 2]),
		"p95": float(sorted[mini(n - 1, int(ceil(n * 0.95)) - 1)]),
		"max": float(sorted[n - 1]),
	}


func _process_rss_cpu() -> Dictionary:
	var pid := OS.get_process_id()
	var out: Array = []
	var cmd := "(Get-Process -Id %d).WorkingSet64.ToString() + '|' + (Get-Process -Id %d).CPU.ToString()" % [pid, pid]
	OS.execute("powershell.exe", PackedStringArray(["-NoProfile", "-Command", cmd]), out, true)
	var text := ""
	for line_v in out:
		var line_text := str(line_v).strip_edges()
		if line_text.contains("|"):
			text = line_text
			break
	var parts := text.split("|")
	var rss_mb := 0.0
	var cpu_sec := 0.0
	if parts.size() >= 2:
		var rss_text := String(parts[0]).strip_edges().replace(",", ".")
		var cpu_text := String(parts[1]).strip_edges().replace(",", ".")
		rss_mb = float(rss_text.to_float()) / 1048576.0
		cpu_sec = float(cpu_text.to_float())
	return {"rss_mb": rss_mb, "cpu_sec": cpu_sec}


func _telemetry(phase: String, extra: String = "") -> Dictionary:
	var proc := _process_rss_cpu()
	var info := {
		"phase": phase,
		"static_mib": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"static_max_mib": Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0,
		"rss_mb": float(proc["rss_mb"]),
		"cpu_sec": float(proc["cpu_sec"]),
		"vram_mib": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"texture_mib": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"buffer_mib": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
	}
	print("NS25_PERF phase=%s static_mib=%.1f static_max_mib=%.1f rss_mb=%.1f cpu_sec=%.2f vram_mib=%.1f texture_mib=%.1f buffer_mib=%.1f %s" % [
		phase, info["static_mib"], info["static_max_mib"], info["rss_mb"], info["cpu_sec"],
		info["vram_mib"], info["texture_mib"], info["buffer_mib"], extra])
	return info


func _wait_shader_idle(studio, timeout_ms: int = 45000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var started: bool = studio.eval_thread != null and studio.eval_thread.is_started()
		if not started and not bool(studio._eval_queued):
			return true
	return false


func _wait_node_idle(studio, timeout_ms: int = 45000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var started: bool = studio.worker != null and studio.worker.is_started()
		if not started and not bool(studio._preview_queued):
			return true
	return false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("FAIL: pass <brave.bzn> <plgr.bzn> <scratch>")
		quit(2)
		return
	var brave := String(args[0])
	var plgr := String(args[1])
	var scratch := String(args[2])
	DirAccess.make_dir_recursive_absolute(scratch)
	print("NS25_PERF_ENV display=%s cpu=%s gpu=%s res=1280x720" % [
		DisplayServer.get_name(), OS.get_processor_name(), RenderingServer.get_video_adapter_name()])
	var start_info := _telemetry("start")

	root.size = Vector2i(1280, 720)
	var editor := EditorScene.instantiate()
	editor.settings_path = scratch.path_join("ns25-edit-cost.cfg")
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(4)

	# 1. Genuine 4096 m (2048x2048) map load + brush/undo cost + memory.
	var writer := Snapshots.new()
	var big_dir := scratch.path_join("ns25-4096m")
	var t_create := Time.get_ticks_usec()
	check(writer.create_native_flat_map(plgr, big_dir, 4096, 100.0, "", {
		"mod_profile": "stock", "mission_profile": "strategy", "configure_mission": true,
		"sync_mission_dll": true, "sanitize_stock_objects": true,
	}), "4096m map created: " + writer.error)
	var create_ms := (Time.get_ticks_usec() - t_create) / 1000.0
	var t_open := Time.get_ticks_usec()
	check(editor.open_map(big_dir.path_join(plgr.get_file())), "4096m map opens")
	await _settle(3)
	var open_ms := (Time.get_ticks_usec() - t_open) / 1000.0
	var big_terrain = editor.document.package.terrain
	check(big_terrain.dimensions == Vector2i(2048, 2048), "4096m map has 2048x2048 samples")
	var big_metrics := _telemetry("large_map", "create_ms=%.1f open_ms=%.1f chunks=%d samples=%d" % [
		create_ms, open_ms, editor.scene_view.meshes.size(), big_terrain.heights.size()])
	var stroke_samples: Array = []
	var center := Vector2(1024, 1024)
	for i in 20:
		var t0 := Time.get_ticks_usec()
		editor.document.begin_stroke()
		editor.document.dab(center + Vector2(i * 2, i), 32.0, 4.0)
		editor.document.end_stroke()
		editor._process(0.016)
		stroke_samples.append((Time.get_ticks_usec() - t0) / 1000.0)
		await process_frame
	for _i in 20:
		editor.document.undo()
		editor._process(0.0)
		await process_frame
	var big_stroke := _stats(stroke_samples)
	print("NS25_PERF phase=large_map_edit n=20 med_ms=%.2f p95_ms=%.2f max_ms=%.2f edits_after_undo=%d" % [
		big_stroke["med"], big_stroke["p95"], big_stroke["max"], editor.document.edits.size()])

	# 2. Shader Graph async burst: 12 requests while one worker is busy.
	check(editor.open_map(brave), "Brave opens")
	await _settle(3)
	editor.open_shader_studio(-1)
	await _settle(3)
	var sstudio = editor.shader_studio
	sstudio.eval_radius_m = 512.0
	var shader_before := _telemetry("shader_before")
	var t_burst := Time.get_ticks_usec()
	var started_ok := 0
	for i in 12:
		if sstudio.evaluate_and_preview_async():
			started_ok += 1
	var shader_idle: bool = await _wait_shader_idle(sstudio, 45000)
	var burst_ms := (Time.get_ticks_usec() - t_burst) / 1000.0
	var sm: Dictionary = sstudio.last_eval_async_metrics.duplicate(true)
	sm["cancelled_total"] = int(sstudio._eval_counters.get("cancelled", 0))
	var shader_after := _telemetry("shader_burst", "requests=%d burst_ms=%.1f started=%d coalesced=%d cancelled=%d stale=%d accepted=%s bounded=%d admission_usec=%d" % [
		started_ok, burst_ms, int(sm.get("started", 0)), int(sm.get("coalesced", 0)), int(sm.get("cancelled_total", 0)),
		int(sm.get("stale_rejected", 0)), str(sm.get("accepted", false)), int(sm.get("bounded_outstanding", 0)),
		int(sm.get("admission_usec", 0))])
	check(shader_idle, "Shader async burst drains to idle")
	check(started_ok == 12 and int(sm.get("bounded_outstanding", 0)) == 1, "Shader async burst keeps bounded outstanding=1")
	check(int(sm.get("coalesced", 0)) >= 10, "Shader async burst coalesces latest requests")
	check(int(sstudio._eval_counters.get("cancelled", 0)) >= 1, "Shader async burst cancels superseded worker work")
	check(float(shader_after["static_mib"]) - float(shader_before["static_mib"]) < 64.0, "Shader burst static memory growth bounded")

	# 3. Node Studio async burst on the same real map.
	editor.open_map(brave)
	await _settle(3)
	editor.open_studio()
	await _settle(3)
	var nstudio = editor.studio
	nstudio.range_field.value = 128.0
	var node_before := _telemetry("node_before")
	var t_node := Time.get_ticks_usec()
	var node_requests := 0
	for i in 12:
		nstudio.preview()
		node_requests += 1
	var node_idle: bool = await _wait_node_idle(nstudio, 45000)
	var node_ms := (Time.get_ticks_usec() - t_node) / 1000.0
	var nm: Dictionary = nstudio.last_preview_metrics.duplicate(true)
	var node_after := _telemetry("node_burst", "requests=%d wall_ms=%.1f coalesced=%d cancelled_jobs=%d stale=%d bounded=%d accepted=%s prepare_usec=%d eval_wall_usec=%d admission_usec=%d" % [
		node_requests, node_ms, int(nstudio._preview_coalesced_requests), int(nstudio._preview_cancelled_jobs),
		int(nm.get("stale_rejected", 0)), int(nm.get("bounded_outstanding", 0)), str(nm.get("accepted", false)),
		int(nm.get("prepare_usec", 0)), int(nm.get("evaluation_wall_usec", 0)), int(nm.get("admission_usec", 0))])
	check(node_idle, "Node async burst drains to idle")
	check(int(nm.get("bounded_outstanding", 0)) == 1 and int(nstudio._preview_coalesced_requests) >= 10, "Node async burst keeps bounded queue and coalesces")
	check(float(node_after["static_mib"]) - float(node_before["static_mib"]) < 64.0, "Node burst static memory growth bounded")

	# 4. Full-map Shader bake timing on Brave (1024x1024 samples).
	editor.open_map(brave)
	await _settle(3)
	editor.open_shader_studio(-1)
	await _settle(3)
	var bstudio = editor.shader_studio
	bstudio.eval_radius_m = 64.0
	var graph := {
		"schema": 1, "name": "NS25 Perf Full",
		"nodes": [
			ShaderGraph.make_node("k", "ConstantFloat", Vector2(0, 0), {"value": 1.5}),
			ShaderGraph.make_node("oh", "OutputHeightDelta", Vector2(220, 0), {"scale_m": 1.0}),
		],
		"edges": [{"from": "k", "from_port": 0, "to": "oh", "to_port": 0}],
	}
	var uid: int = editor.document.add_shader_layer("NS25 Perf Full", graph)
	editor.open_shader_studio(uid)
	await _settle(3)
	bstudio = editor.shader_studio
	bstudio.eval_radius_m = 64.0
	check(bool(bstudio.evaluate_and_preview().get("ok", false)), "full-map bake preview evaluated")
	var t_bake := Time.get_ticks_usec()
	check(bstudio.bake_to_native_ter(), "full-map shader bake completed: " + editor.document.error)
	var bake_ms := (Time.get_ticks_usec() - t_bake) / 1000.0
	var bake_info := _telemetry("full_map_bake", "bake_ms=%.1f baked_heights=%d samples=%d" % [
		bake_ms, editor.document.edits.size(), editor.document.package.terrain.heights.size()])
	check(editor.document.edits.size() == editor.document.package.terrain.heights.size(), "full-map bake covers all samples")

	# 5. Editing soak: 100 terrain edit/undo cycles, memory must stay bounded.
	editor.open_map(brave)
	await _settle(3)
	var soak_before := _telemetry("soak_before")
	var soak_ms: Array = []
	for i in 100:
		var t0 := Time.get_ticks_usec()
		editor.document.begin_stroke()
		editor.document.dab(Vector2(256 + (i % 20), 256 + (i % 10)), 24.0, 2.0)
		editor.document.end_stroke()
		editor.document.undo()
		soak_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
		if i % 10 == 0:
			await process_frame
	await _settle(2)
	var soak_after := _telemetry("soak_after")
	var soak := _stats(soak_ms)
	print("NS25_PERF phase=soak cycles=100 med_ms=%.2f p95_ms=%.2f max_ms=%.2f static_delta_mib=%.1f rss_delta_mb=%.1f" % [
		soak["med"], soak["p95"], soak["max"],
		float(soak_after["static_mib"]) - float(soak_before["static_mib"]),
		float(soak_after["rss_mb"]) - float(soak_before["rss_mb"])])
	check(float(soak_after["static_mib"]) - float(soak_before["static_mib"]) < 32.0, "editing soak static memory stays bounded")
	check(editor.document.edits.is_empty(), "soak undo returns document to clean baseline")

	print("NS25_PERF_TOTAL static_start_mib=%.1f static_end_mib=%.1f rss_start_mb=%.1f rss_end_mb=%.1f cpu_sec_start=%.2f cpu_sec_end=%.2f" % [
		start_info["static_mib"], soak_after["static_mib"], start_info["rss_mb"], soak_after["rss_mb"],
		start_info["cpu_sec"], soak_after["cpu_sec"]])
	editor.queue_free()
	await _settle(2)
	if failures == 0:
		print("NS25_EDIT_COST: PASS")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)
