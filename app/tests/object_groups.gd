extends SceneTree
## Focused logical object-group suite (SAIHANDOFF-2 W5: R02/R22, WP-043).
##
## Pins the editor-only contract: stable group UIDs and parent UIDs, stable base/add
## membership tokens across removals, one Undo per mutation, cycle rejection, safe
## group removal (children reparent, members untouched), BZMAG persistence with strict
## payload validation, and byte-identical native export when groups are present — no
## fabricated BZN parent pointers.

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Snapshots := preload("res://bridge/snapshots.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)


func _stage_plgr(raw: String, scratch: String) -> String:
	var stage := scratch.path_join("plgr-stage")
	DirAccess.make_dir_recursive_absolute(stage)
	var source_dir := raw.get_base_dir()
	var dir := DirAccess.open(source_dir)
	if dir != null:
		for file_name: String in dir.get_files():
			if file_name.to_lower().begins_with(raw.get_file().get_basename().to_lower() + "."):
				var bytes := FileAccess.get_file_as_bytes(source_dir.path_join(file_name))
				var output := FileAccess.open(stage.path_join(file_name), FileAccess.WRITE)
				if output != null:
					output.store_buffer(bytes)
					output.close()
	var inf_path := stage.path_join(raw.get_file().get_basename() + ".inf")
	if not FileAccess.file_exists(inf_path):
		var inf := FileAccess.open(inf_path, FileAccess.WRITE)
		if inf != null:
			inf.store_string("[DESCRIPTION]
missionName = \"plgr\"
")
			inf.close()
	return stage.path_join(raw.get_file())


func _pick_group(panel, uid: int) -> void:
	for i in panel.group_pick.item_count:
		if int(panel.group_pick.get_item_metadata(i)) == uid:
			panel.group_pick.select(i)
	panel._on_group_picked()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Pass plgr_bzn scratch_dir")
		quit(2)
		return
	var plgr_raw := args[0]
	var scratch := args[1]
	DirAccess.make_dir_recursive_absolute(scratch)
	var plgr := _stage_plgr(plgr_raw, scratch)
	var cfg_path := scratch.path_join("groups-editor.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1120, 690)
	var editor := EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	for _i in 3:
		await process_frame
	var opened: bool = editor.open_map(plgr)
	check(opened, "open the Stock plgr fixture: " + editor.status.text)
	for _i in 3:
		await process_frame
	var doc: Document = editor.document
	check(doc != null and doc.object_count() >= 3, "the fixture has at least three objects")
	var base_sequence := int(doc.package.objects[0]["sequence"])
	var base_pool := doc.object_pool_reference(0)

	# --- Create through the real panel, one Undo per mutation ------------------
	var panel = editor.object_attributes
	panel.refresh(doc, 0)
	panel.group_name.text = "Alpha"
	var undo_before := doc.undo_stack.size()
	panel.create_group()
	check(doc.object_groups.size() == 1, "New creates one logical group")
	var uid_a := int(doc.object_groups[0]["uid"])
	check(uid_a > 0 and doc.next_group_uid == uid_a + 1, "the first group gets a stable positive UID")
	check(doc.undo_stack.size() == undo_before + 1, "group creation is one Undo entry")
	doc.undo()
	check(doc.object_groups.is_empty(), "Undo removes the created group")
	doc.redo()
	check(doc.object_groups.size() == 1 and int(doc.object_groups[0]["uid"]) == uid_a,
		"Redo restores the same group UID")

	# --- Membership uses stable tokens, not view indices -----------------------
	_pick_group(panel, uid_a)
	panel.refresh_selection(doc, _views([0, 1]))
	panel.add_selection_to_group()
	check((doc.object_groups[0]["members"] as Array).size() == 2,
		"two selected objects join the group")
	check(doc.object_group_uid_for(0) == uid_a and doc.object_group_uid_for(1) == uid_a,
		"both views resolve to the group UID")
	var token_0 := doc.object_group_token(0)
	check(token_0.begins_with("base:"), "a base object member token is native identity based")
	check(doc.undo_stack.size() == undo_before + 2, "membership change is one Undo entry")

	# Removing a base object shifts view indices but the token stays native.
	check(doc.remove_object(1), "remove the second base object")
	var resolved: Array[int] = doc.object_group_members(uid_a)
	check(resolved.size() == 1 and doc.object_group_token(resolved[0]) == token_0,
		"the surviving member still resolves by its native token after a removal")

	# An added object uses the add:<id> identity and persists in the group.
	var added_view := doc.duplicate_object(0, doc.object_position(0) + Vector3(8, 0, 8))
	check(added_view >= 0, "duplicate an object as a native addition")
	var added_token := doc.object_group_token(added_view)
	check(added_token.begins_with("add:"), "an added object uses the add:<id> token")
	var one: Array[int] = [added_view]
	check(doc.set_objects_in_group(uid_a, one), "add the new object to the group")
	check(doc.object_group_members(uid_a).size() == 2, "base and added members coexist")

	# --- Rename, visibility, parent, cycle rejection ---------------------------
	check(doc.rename_object_group(uid_a, "Alpha Renamed"), "rename the group")
	var rename_undo := doc.undo_stack.size()
	check(not doc.rename_object_group(uid_a, "Ä"), "non-ASCII group names are refused")
	check(doc.undo_stack.size() == rename_undo, "a refused rename records no history")
	check(doc.set_object_group_visible(uid_a, false), "hide the group's editor markers")
	check(not bool(doc.object_groups[0]["editor_visible"]), "visibility is stored on the group record")
	check(doc.object_pool_reference(0) == base_pool and int(doc.package.objects[0]["sequence"]) == base_sequence,
		"grouping never changes native pool references or sequence ids")

	var uid_b := doc.add_object_group("Beta")
	check(uid_b > uid_a and doc.set_object_group_parent(uid_b, uid_a), "a child group can be parented")
	var cycle_undo := doc.undo_stack.size()
	check(not doc.set_object_group_parent(uid_a, uid_b), "a group cannot be parented under its descendant")
	check(doc.undo_stack.size() == cycle_undo, "a rejected cycle records no history")
	check(int(doc.object_group_by_uid(uid_b)["parent_uid"]) == uid_a, "the valid parent link is unchanged")

	# Removing the parent reparents the child to the parent's parent and keeps members.
	check(doc.remove_object_group(uid_a), "remove the parent group")
	check(doc.object_groups.size() == 1 and int(doc.object_group_by_uid(uid_b)["parent_uid"]) == 0,
		"the child group moves up instead of being deleted with the parent")
	doc.undo()
	check(doc.object_groups.size() == 2, "Undo restores the removed group")

	# --- BZMAG persistence and strict validation -------------------------------
	var project := scratch.path_join("groups.bzmag")
	var writer := Snapshots.new()
	check(writer.save_project(doc, project), "save the project with logical groups: " + writer.error)
	var reopened := Document.new()
	check(reopened.open(project), "reopen the saved project: " + reopened.error)
	check(reopened.object_groups.size() == doc.object_groups.size(), "reopen restores every group")
	var original_a: Dictionary = doc.object_group_by_uid(uid_a)
	var restored_a: Dictionary = reopened.object_group_by_uid(uid_a)
	var original_members: Array = original_a.get("members", [])
	var restored_members: Array = restored_a.get("members", [])
	check(not restored_a.is_empty()
		and String(restored_a.get("name", "")) == String(original_a.get("name", ""))
		and bool(restored_a.get("editor_visible", true)) == bool(original_a.get("editor_visible", true))
		and restored_members == original_members,
		"reopen restores name, visibility and native member tokens")
	check(reopened.next_group_uid == doc.next_group_uid, "reopen preserves the next group UID")
	check(not reopened.object_group_members(uid_a).is_empty(), "restored members resolve to live objects")

	var text := FileAccess.get_file_as_string(project)
	var data: Dictionary = JSON.parse_string(text)
	var cycle_data := data.duplicate(true)
	for record: Dictionary in cycle_data["objectGroups"]:
		if int(record["uid"]) == uid_b:
			record["parent_uid"] = uid_b
	var bad_path := scratch.path_join("groups-cycle.bzmag")
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE)
	bad_file.store_string(JSON.stringify(cycle_data, "", true, true))
	bad_file.close()
	var bad := Document.new()
	check(not bad.open(bad_path) and bad.error.contains("object group"),
		"a cyclic saved group payload is rejected before normalization")

	var dangling_data: Dictionary = data.duplicate(true)
	var dangling_groups: Array = dangling_data["objectGroups"]
	var dangling_members: Array = dangling_groups[0]["members"]
	dangling_members.append("base:999999")
	var dangling_path := scratch.path_join("groups-dangling.bzmag")
	var dangling_file := FileAccess.open(dangling_path, FileAccess.WRITE)
	dangling_file.store_string(JSON.stringify(dangling_data, "", true, true))
	dangling_file.close()
	var dangling := Document.new()
	check(not dangling.open(dangling_path) and dangling.error.contains("object group member"),
		"a dangling native member reference is rejected")

	# --- Groups never change the native export bytes ---------------------------
	var plain := Document.new()
	check(plain.open(plgr), "open a second plain fixture")
	var grouped := Document.new()
	check(grouped.open(plgr), "open a third fixture for grouping")
	check(grouped.add_object_group("Export Neutral") > 0, "add an editor-only group")
	var grouped_uid := int(grouped.object_groups[0]["uid"])
	var all_views: Array[int] = []
	for i in grouped.object_count():
		all_views.append(i)
	check(grouped.set_objects_in_group(grouped_uid, all_views), "group every object")
	var plain_dir := scratch.path_join("export-plain")
	var grouped_dir := scratch.path_join("export-grouped")
	check(writer.export_native(plain, plain_dir), "export the plain fixture: " + writer.error)
	check(writer.export_native(grouped, grouped_dir), "export the grouped fixture: " + writer.error)
	var plain_bzn := FileAccess.get_file_as_bytes(plain_dir.path_join(plain.package.bzn_name))
	var grouped_bzn := FileAccess.get_file_as_bytes(grouped_dir.path_join(grouped.package.bzn_name))
	check(plain_bzn == grouped_bzn and not plain_bzn.is_empty(),
		"native BZN export is byte-identical with editor-only groups present")
	if not plain.package.water_name.is_empty():
		var plain_wat := FileAccess.get_file_as_bytes(plain_dir.path_join(plain.package.water_name))
		var grouped_wat := FileAccess.get_file_as_bytes(grouped_dir.path_join(grouped.package.water_name))
		check(plain_wat == grouped_wat, "native WAT export is unaffected by groups")

	print("Logical object groups suite complete.")
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _views(values: Array) -> Array[int]:
	var typed: Array[int] = []
	for v in values:
		typed.append(int(v))
	return typed
