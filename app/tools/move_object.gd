extends RefCounted

const Document := preload("res://core/map_document.gd")
const TopView := preload("res://render/top_view.gd")
const TerrainView := preload("res://render/terrain_view.gd")

const DRAG_THRESHOLD_PX := 4.0

var document: Document
var top: TopView
var scene: TerrainView
var drag_view: Control
var selected := -1
var selected_views: Array[int] = []
var active := false
var draft := Vector3.INF
var grab_pixel := Vector2.ZERO
var grab_offset := Vector2.ZERO
var height_offset := 0.0
# Alt+LMB rotates the selection toward the cursor; Shift+LMB (in Move mode with an
# active selection) or Shift+Alt+LMB snaps the target heading to 90° steps. The preview
# writes the transform live and commits exactly one history entry on release.
var rotate_mode := false
var rotate_force_snap := false
var rotate_from_ctrl := false
var rotate_ctrl_pick := -1
var rotate_views: Array[int] = []
var rotate_originals := {}
var rotate_pivot := Vector3.ZERO
var rotate_base_basis := Basis()
var rotate_delta := 0.0
var rotate_started := false
var drag_threshold := DRAG_THRESHOLD_PX


func bind(value: Document, map: TopView, view: TerrainView) -> void:
	# A live rotation preview writes plain transforms into the current document.
	# Rebinding (a document switch or a rejected open) must restore that document
	# before the tool forgets which transforms it owned, otherwise the abandoned
	# map keeps a silent transform change with no Undo entry.
	if rotate_mode or drag_view != null:
		cancel_gesture()
	document = value
	top = map
	scene = view
	selected = -1
	selected_views.clear()
	drag_view = null
	draft = Vector3.INF
	drag_threshold = DRAG_THRESHOLD_PX * maxf(1.0, DisplayServer.screen_get_scale())
	clear_rotate_state()
	set_active(false)


func set_selection(views: Array[int] = [], primary: int = -1) -> void:
	selected_views.clear()
	if document != null:
		var seen := {}
		for v in views:
			if document.valid_view_object(v) and not seen.has(v):
				seen[v] = true
				selected_views.append(v)
	if primary >= 0 and selected_views.has(primary):
		selected = primary
	elif not selected_views.is_empty():
		selected = selected_views[selected_views.size() - 1]
	else:
		selected = -1
	refresh_marker()
	update_anchors()


func set_active(value: bool) -> void:
	if not value:
		if top != null and scene != null:
			cancel_gesture()
		else:
			drag_view = null
			draft = Vector3.INF
	if document == null or top == null or scene == null:
		active = false
		drag_view = null
		return
	active = value
	top.move_objects = value
	refresh_marker()
	update_anchors()


## Robust object picking in 2D and 3D. In 3D, visible native meshes are tested with a
## camera ray against their padded local AABB first (closest hit wins), so clicking
## anywhere on a rock, building or craft selects it on the first try; a DPI-scaled
## screen-space anchor fallback covers unloaded or tiny markers.
func pick_object_at(panel: Control, pixel: Vector2) -> int:
	if document == null:
		return -1
	var ui_scale := maxf(1.0, DisplayServer.screen_get_scale())
	if panel == scene:
		var ray_origin := scene.camera.project_ray_origin(pixel)
		var ray_dir := scene.camera.project_ray_normal(pixel)
		var best_t := INF
		var ray_hit := -1
		for i in document.object_count():
			var model: MeshInstance3D = scene.object_models.instances.get(i)
			if model == null or not model.is_visible_in_tree():
				continue
			var aabb := model.get_aabb().grow(0.35)
			var inv := model.global_transform.affine_inverse()
			var local_origin := inv * ray_origin
			var local_dir := (inv.basis * ray_dir)
			if local_dir.length_squared() <= 1e-12:
				continue
			var hit: Variant = aabb.intersects_ray(local_origin, local_dir.normalized())
			if hit != null:
				var world_hit := model.global_transform * (hit as Vector3)
				var t := (world_hit - ray_origin).dot(ray_dir)
				if t >= 0.0 and t < best_t:
					best_t = t
					ray_hit = i
		if ray_hit >= 0:
			return ray_hit
	var picked := -1
	var distance := (22.0 if panel == scene else 18.0) * ui_scale
	for i in document.object_count():
		var position := document.object_position(i)
		var anchor := top.path_point_pixel(Vector2(position.x, position.z))
		if panel == scene:
			position = pick_anchor(i)
			if scene.camera.is_position_behind(position):
				continue
			anchor = scene.camera.unproject_position(position)
		var current := pixel.distance_to(anchor)
		if current < distance:
			distance = current
			picked = i
	return picked


func start(panel: Control, pixel: Vector2, additive: bool = false) -> void:
	if rotate_mode:
		finish_rotate(false)
	var picked := pick_object_at(panel, pixel)
	if additive and picked >= 0:
		if selected_views.has(picked):
			selected_views.erase(picked)
			selected = selected_views[selected_views.size() - 1] if not selected_views.is_empty() else -1
		else:
			selected_views.append(picked)
			selected = picked
		refresh_marker()
		update_anchors()
		return
	if picked < 0:
		selected = -1
		selected_views.clear()
		refresh_marker()
		update_anchors()
		return
	if not selected_views.has(picked):
		selected_views.clear()
		selected_views.append(picked)
	selected = picked
	refresh_marker()
	update_anchors()
	begin_move(panel, pixel)


## Starts a translation drag for the already-selected object(s) at the given pixel.
## Kept separate from hit testing so focus-loss/cancel paths and oracles never need a
## synthetic scene pick.
func begin_move(panel: Control, pixel: Vector2) -> bool:
	if document == null or selected < 0 or not document.valid_view_object(selected):
		return false
	var sample: Vector2 = panel.sample_at(pixel)
	if sample.x < 0:
		return false
	var original := document.object_position(selected)
	var terrain := document.package.terrain
	var sample_of_object := Vector2(original.x, original.z) / terrain.SPACING - Vector2(terrain.origin)
	grab_offset = sample_of_object - sample
	height_offset = original.y - scene.point_world(sample_of_object).y
	grab_pixel = pixel
	drag_view = panel
	return true


func preview(pixel: Vector2, sample: Vector2, snap: bool) -> void:
	if rotate_mode:
		preview_rotate(pixel, sample, snap)
		return
	if sample.x < 0 or (not draft.is_finite() and pixel.distance_to(grab_pixel) < drag_threshold):
		return
	if selected < 0 or selected >= document.object_count():
		return
	var limit := Vector2(document.package.terrain.dimensions - Vector2i.ONE)
	var target := sample + grab_offset
	if snap:
		target = target.round()
	target = target.clamp(Vector2.ZERO, limit)
	draft = scene.point_world(target)
	draft.y += height_offset
	var delta := draft - document.object_position(selected)
	if selected_views.size() > 1 and selected_views.has(selected):
		for v in selected_views:
			if scene.object_models.instances.has(v):
				scene.object_models.move_instance(v, document.object_position(v) + delta)
	elif scene.object_models.instances.has(selected):
		scene.object_models.move_instance(selected, draft)
	refresh_marker()


## Starts an Alt+LMB / Ctrl+LMB drag (smooth) or Shift+LMB / Shift+Alt+LMB / Shift+Ctrl+LMB (90° snap)
## rotation of the current selection around its centroid. When initiated via Ctrl+LMB (`from_ctrl=true`),
## releasing without dragging past `drag_threshold` falls back to additive multi-select toggle on `ctrl_pick`.
func start_rotate(panel: Control, pixel: Vector2, force_snap: bool = false, from_ctrl: bool = false, ctrl_pick: int = -1) -> bool:
	if document == null or selected < 0 or not document.valid_view_object(selected):
		return false
	if rotate_mode:
		finish_rotate(false)
	draft = Vector3.INF
	rotate_views.clear()
	rotate_originals.clear()
	if selected_views.size() > 1 and selected_views.has(selected):
		for v in selected_views:
			if document.valid_view_object(v):
				rotate_views.append(v)
	else:
		rotate_views.append(selected)
	if rotate_views.is_empty():
		return false
	var sum := Vector3.ZERO
	for v in rotate_views:
		var original := document.object_transform(v)
		rotate_originals[v] = original
		sum += original.origin
	rotate_pivot = sum / float(rotate_views.size())
	var anchor_original: Transform3D = rotate_originals[selected]
	rotate_base_basis = anchor_original.basis
	rotate_delta = 0.0
	rotate_started = false
	rotate_force_snap = force_snap
	rotate_from_ctrl = from_ctrl
	rotate_ctrl_pick = ctrl_pick
	grab_pixel = pixel
	drag_view = panel
	rotate_mode = true
	refresh_marker()
	return true


func preview_rotate(pixel: Vector2, sample: Vector2, snap: bool) -> void:
	if sample.x < 0 or not rotate_mode:
		return
	if not rotate_started:
		if pixel.distance_to(grab_pixel) < drag_threshold:
			return
		rotate_started = true
	var target := scene.point_world(sample)
	var delta := rotation_delta_for(rotate_pivot, target, rotate_base_basis, snap or rotate_force_snap)
	rotate_delta = delta
	for v: int in rotate_views:
		var original: Transform3D = rotate_originals.get(v, Transform3D())
		var offset := original.origin - rotate_pivot
		var moved := Transform3D(original.basis.rotated(Vector3.UP, delta),
			rotate_pivot + offset.rotated(Vector3.UP, delta))
		document.set_object_transform(v, moved)
		scene.object_models.set_instance_transform(v, moved)
	refresh_marker()


func finish(commit: bool) -> bool:
	if rotate_mode:
		return finish_rotate(commit)
	var position := draft
	drag_view = null
	draft = Vector3.INF
	var success := true
	if commit and selected >= 0 and selected < document.object_count() and position.is_finite():
		if selected_views.size() > 1 and selected_views.has(selected):
			var delta := position - document.object_position(selected)
			success = document.move_objects_batch(selected_views, delta)
		else:
			success = document.move_object(selected, position)
	if selected_views.size() > 1:
		for v in selected_views:
			if v >= 0 and v < document.object_count():
				scene.object_models.set_instance_transform(v, document.object_transform(v))
	elif selected >= 0 and selected < document.object_count():
		scene.object_models.set_instance_transform(selected, document.object_transform(selected))
	refresh_marker()
	return success


func finish_rotate(commit: bool) -> bool:
	if not rotate_mode:
		return true
	var delta := rotate_delta
	var was_ctrl := rotate_from_ctrl
	var was_started := rotate_started
	var ctrl_pick := rotate_ctrl_pick
	# Restore the baseline before the single atomic commit: the preview used plain
	# transform writes, so the history entry must be computed from the originals.
	for v: int in rotate_views:
		var original: Transform3D = rotate_originals.get(v, Transform3D())
		document.set_object_transform(v, original)
	var success := true
	if commit and was_started and absf(delta) > 1e-4:
		success = document.rotate_objects_batch(rotate_views, rotate_pivot, delta)
	elif commit and was_ctrl and not was_started and ctrl_pick >= 0 and document.valid_view_object(ctrl_pick):
		# Stationary Ctrl+LMB click without drag preserves additive multi-select toggle!
		if selected_views.has(ctrl_pick):
			selected_views.erase(ctrl_pick)
			selected = selected_views[selected_views.size() - 1] if not selected_views.is_empty() else -1
		else:
			selected_views.append(ctrl_pick)
			selected = ctrl_pick
	for v: int in rotate_views:
		if document.valid_view_object(v):
			scene.object_models.set_instance_transform(v, document.object_transform(v))
	drag_view = null
	clear_rotate_state()
	refresh_marker()
	update_anchors()
	return success


func cancel_gesture() -> void:
	if rotate_mode:
		finish_rotate(false)
	if drag_view != null:
		drag_view = null
		draft = Vector3.INF
		refresh_marker()


func clear_rotate_state() -> void:
	rotate_mode = false
	rotate_force_snap = false
	rotate_from_ctrl = false
	rotate_ctrl_pick = -1
	rotate_views.clear()
	rotate_originals.clear()
	rotate_pivot = Vector3.ZERO
	rotate_base_basis = Basis()
	rotate_delta = 0.0
	rotate_started = false


func position_changed(index: int) -> void:
	scene.object_models.set_instance_transform(index, document.object_transform(index))
	refresh_marker()
	if active:
		update_anchors()


func pick_anchor(index: int) -> Vector3:
	var model: MeshInstance3D = scene.object_models.instances.get(index)
	if model and model.is_visible_in_tree():
		return model.to_global(model.get_aabb().get_center())
	return document.object_position(index) + Vector3.UP * 2.0


func update_anchors() -> void:
	var points := PackedVector3Array()
	if active:
		for index in document.object_count():
			if index == selected:
				continue
			var model: MeshInstance3D = scene.object_models.instances.get(index)
			if not model or not model.is_visible_in_tree():
				points.append(pick_anchor(index))
	scene.show_object_anchors(points)


func refresh_marker() -> void:
	top.selected_object = selected if active else -1
	top.selected_objects.clear()
	if active:
		top.selected_objects.assign(selected_views)
	top.object_preview = draft
	top.queue_redraw()
	var active_sel: Array[int] = []
	if active and document != null:
		if not selected_views.is_empty():
			for v: int in selected_views:
				if document.valid_view_object(v):
					active_sel.append(v)
		elif selected >= 0 and document.valid_view_object(selected):
			active_sel.append(selected)
	var drag_delta := Vector3.ZERO
	if active and selected >= 0 and document != null and document.valid_view_object(selected) and draft.is_finite():
		drag_delta = draft - document.object_position(selected)
	scene.set_object_selection_outline(active_sel, drag_delta)
	var has_loaded_mesh := active and selected >= 0 and scene.object_models.instances.has(selected) and (scene.object_models.instances[selected] as MeshInstance3D).is_visible_in_tree()
	# Keep object_cursor visible for pivot feedback & selection invariants; compact it to a small
	# pivot handle when a full 3D mesh + golden silhouette/wireframe bounding outline is active.
	scene.object_cursor.visible = active and selected >= 0 and document != null and selected < document.object_count()
	if scene.object_cursor.visible:
		scene.object_cursor.scale = Vector3.ONE * (0.25 if has_loaded_mesh else 1.0)
		scene.object_cursor.position = (draft if draft.is_finite() else document.object_position(selected)) + Vector3.UP * 2


func description() -> String:
	if selected < 0 or selected >= document.object_count():
		return "Select an object in either view."
	if rotate_mode:
		var snap_note := " · 90° snap" if rotate_force_snap else (" · Shift snaps to 90°" if not rotate_started else "")
		return "Rotate %s · %d object(s) · %.1f° · release commits one Undo, Esc cancels%s" % [
			document.object_odf(selected), rotate_views.size(), rad_to_deg(rotate_delta), snap_note]
	if selected_views.size() > 1 and selected_views.has(selected):
		var pos := draft if draft.is_finite() else document.object_position(selected)
		return "Group (%d objects) · Anchor #%d %s · X %.1f · Y %.1f · Z %.1f" % [
			selected_views.size(), selected, document.object_odf(selected), pos.x, pos.y, pos.z]
	var position := draft if draft.is_finite() else document.object_position(selected)
	var degrees := rad_to_deg(heading(document.object_transform(selected).basis))
	return "%s%s · Team %d · X %.1f · Y %.1f · Z %.1f · Heading %.0f°" % [
		document.object_odf(selected), label_suffix(document.object_label(selected)), document.object_team(selected),
		position.x, position.y, position.z, degrees]


func label_suffix(label: String) -> String:
	if document != null:
		var point: Dictionary = document.sound_point(label)
		if not point.is_empty():
			return " · Sound %s · vol %d%% · range %d m · interval %d s · jitter %d%% · pitch %d%% · near %d%%" % [
				point["sound"], point["volume"], point["range"], point["interval"], point["jitter"], point["pitch"], point["near"]]
	return " · %s" % label if label != "" else ""


static func heading(basis: Basis) -> float:
	# Facing angle of the engine's front axis, degrees counter-clockwise from +Z in the Godot preview.
	var front := basis.z
	return atan2(front.x, front.z)


## Heading the cursor implies for the selection, wrapped into (-PI, PI] so a drag
## across the 0/360 seam never jumps a full turn. Snap rounds the desired heading to
## the nearest 90° step before subtracting the original heading.
static func rotation_delta_for(pivot: Vector3, target: Vector3, base_basis: Basis, snap: bool) -> float:
	var offset := Vector2(target.x - pivot.x, target.z - pivot.z)
	if offset.length() < 0.01:
		return 0.0
	var desired := atan2(offset.x, offset.y)
	if snap:
		desired = roundf(desired / (PI * 0.5)) * (PI * 0.5)
	return wrapf(desired - heading(base_basis), -PI, PI)
