extends RefCounted
## Authoritative Editor Command Registry & Safe User Palette Store (SAIHANDOFF-2 W7: R19).
##
## Every button in the Primary Tool Shelf, Menus, Tools Palette, and User-Defined
## Palettes binds to a stable command ID registered here. Unknown or missing command IDs
## render as explicit disabled placeholders and are NEVER executed as code or paths.

const PALETTE_SCHEMA := "bzmag.palettes/1"
const VALID_DOCKS := ["top", "left", "right", "bottom", "float"]
const VALID_LAYOUTS := ["row", "column", "grid"]
const VALID_SIZES := ["compact", "normal", "large"]
const MAX_PALETTES := 16
const MAX_COMMANDS_PER_PALETTE := 40
const MAX_IMPORT_BYTES := 256 * 1024
const ConfigValues := preload("res://core/config_values.gd")

signal registry_changed
signal palettes_changed

var commands: Dictionary = {} # id -> Dictionary
var command_order: Array[String] = []
var palettes: Array[Dictionary] = []
## Built-in reference-like draggable/editable workspace palettes (separate from `palettes`
## so existing PaletteManager custom-palette contracts remain clean while Modes & Brush
## quick groups are directly movable, RMB-configurable and editable out of the box).
var workspace_palettes: Array[Dictionary] = []
var error := ""


func _init() -> void:
	workspace_palettes = default_workspace_palettes()


static func default_workspace_palettes() -> Array[Dictionary]:
	return [
		{
			"id": "builtin_modes",
			"name": "Surface",
			"dock": "top",
			"layout": "row",
			"size": "compact",
			"visible": true,
			"builtin": true,
			"commands": ["brush.surface_height", "brush.surface_color", "brush.surface_tile", "terrain.textures", "terrain.shader", "world.environment"],
		},
		{
			"id": "builtin_brush",
			"name": "Sculpt",
			"dock": "top",
			"layout": "row",
			"size": "compact",
			"visible": true,
			"builtin": true,
			"commands": ["brush.mode_raise", "brush.mode_lower", "brush.mode_blend", "brush.mode_paint", "brush.mode_pick", "objects.floor"],
		},
	]


func find_any_palette(palette_id: String) -> Dictionary:
	for p: Dictionary in workspace_palettes:
		if String(p.get("id", "")) == palette_id:
			return p
	for p: Dictionary in palettes:
		if String(p.get("id", "")) == palette_id:
			return p
	return {}


func is_workspace_palette(palette_id: String) -> bool:
	for p: Dictionary in workspace_palettes:
		if String(p.get("id", "")) == palette_id:
			return true
	return false


func set_any_palette_style(palette_id: String, dock: String, layout: String = "", size_mode: String = "", visible_flag: Variant = null) -> bool:
	var p := find_any_palette(palette_id)
	if p.is_empty():
		return false
	if dock in VALID_DOCKS:
		p["dock"] = dock
	if layout in VALID_LAYOUTS:
		p["layout"] = layout
	if size_mode in VALID_SIZES:
		p["size"] = size_mode
	if visible_flag is bool:
		p["visible"] = bool(visible_flag)
	palettes_changed.emit()
	return true


func add_command_to_any_palette(palette_id: String, command_id: String, at_index: int = -1) -> bool:
	var p := find_any_palette(palette_id)
	if p.is_empty():
		return false
	var cid := command_id.strip_edges().to_lower()
	if cid.is_empty():
		return false
	var list: Array = p["commands"]
	if list.size() >= MAX_COMMANDS_PER_PALETTE:
		return false
	if at_index >= 0 and at_index <= list.size():
		list.insert(at_index, cid)
	else:
		list.append(cid)
	palettes_changed.emit()
	return true


func remove_command_from_any_palette(palette_id: String, slot_index: int) -> bool:
	var p := find_any_palette(palette_id)
	if p.is_empty():
		return false
	var list: Array = p["commands"]
	if slot_index < 0 or slot_index >= list.size():
		return false
	list.remove_at(slot_index)
	palettes_changed.emit()
	return true


func move_command_across_palettes(src_palette_id: String, src_slot: int, dst_palette_id: String, dst_slot: int) -> bool:
	var src_p := find_any_palette(src_palette_id)
	var dst_p := find_any_palette(dst_palette_id)
	if src_p.is_empty() or dst_p.is_empty():
		return false
	var src_list: Array = src_p["commands"]
	var dst_list: Array = dst_p["commands"]
	if src_slot < 0 or src_slot >= src_list.size():
		return false
	if src_palette_id == dst_palette_id:
		var clamped := clampi(dst_slot, 0, src_list.size() - 1)
		if clamped == src_slot:
			return false
		var item: Variant = src_list.pop_at(src_slot)
		src_list.insert(clamped, item)
	else:
		if dst_list.size() >= MAX_COMMANDS_PER_PALETTE:
			return false
		var item: Variant = src_list.pop_at(src_slot)
		var clamped := clampi(dst_slot, 0, dst_list.size())
		dst_list.insert(clamped, item)
	palettes_changed.emit()
	return true


func reorder_palette_group(src_palette_id: String, dst_palette_id: String) -> bool:
	if src_palette_id == dst_palette_id:
		return false
	var dst_p := find_any_palette(dst_palette_id)
	var src_p := find_any_palette(src_palette_id)
	if src_p.is_empty() or dst_p.is_empty():
		return false
	src_p["dock"] = String(dst_p.get("dock", "top"))
	for arr in [workspace_palettes, palettes]:
		var si := -1
		var di := -1
		for i in arr.size():
			var pid := String(arr[i].get("id", ""))
			if pid == src_palette_id:
				si = i
			elif pid == dst_palette_id:
				di = i
		if si >= 0 and di >= 0 and si != di:
			var moved: Dictionary = arr.pop_at(si)
			arr.insert(di, moved)
			break
	palettes_changed.emit()
	return true


func reset_workspace_palettes() -> void:
	workspace_palettes = default_workspace_palettes()
	palettes_changed.emit()


func register_command(id: String, label: String, category: String, tooltip: String,
		action: Callable, shortcut_text: String = "",
		enabled_check: Callable = Callable(), active_check: Callable = Callable()) -> void:
	var clean_id := id.strip_edges().to_lower()
	if clean_id.is_empty() or not action.is_valid():
		return
	if not commands.has(clean_id):
		command_order.append(clean_id)
	commands[clean_id] = {
		"id": clean_id,
		"label": label,
		"category": category,
		"tooltip": tooltip,
		"shortcut": shortcut_text,
		"action": action,
		"enabled_check": enabled_check,
		"active_check": active_check,
	}


func has_command(id: String) -> bool:
	return commands.has(id.strip_edges().to_lower())


func get_command(id: String) -> Dictionary:
	return commands.get(id.strip_edges().to_lower(), {})


func all_commands(query: String = "", category: String = "All") -> Array[Dictionary]:
	var needle := query.strip_edges().to_lower()
	var out: Array[Dictionary] = []
	for cid: String in command_order:
		var rec: Dictionary = commands[cid]
		if category != "All" and String(rec["category"]) != category:
			continue
		if not needle.is_empty():
			var hay := ("%s %s %s %s %s" % [rec["id"], rec["label"], rec["category"], rec["tooltip"], rec["shortcut"]]).to_lower()
			if not hay.contains(needle):
				continue
		out.append(rec)
	return out


func categories() -> Array[String]:
	var seen := {}
	var out: Array[String] = ["All"]
	for cid: String in command_order:
		var cat := String((commands[cid] as Dictionary).get("category", "General"))
		if not seen.has(cat):
			seen[cat] = true
			out.append(cat)
	return out


func is_command_enabled(id: String) -> bool:
	var rec := get_command(id)
	if rec.is_empty():
		return false
	var chk: Callable = rec.get("enabled_check", Callable())
	if chk.is_valid():
		return bool(chk.call())
	return true


func is_command_active(id: String) -> bool:
	var rec := get_command(id)
	if rec.is_empty():
		return false
	var chk: Callable = rec.get("active_check", Callable())
	if chk.is_valid():
		return bool(chk.call())
	return false


func execute(id: String) -> bool:
	var rec := get_command(id)
	if rec.is_empty():
		error = "Unknown command '%s'." % id
		return false
	if not is_command_enabled(id):
		error = "Command '%s' is currently disabled." % String(rec["label"])
		return false
	var cb: Callable = rec["action"]
	if not cb.is_valid():
		error = "Command '%s' has no valid handler." % id
		return false
	cb.call()
	return true


# =============================================================================
# User Palettes (Cinema 4D-style customizable tool strips)
# =============================================================================

static func default_palettes() -> Array[Dictionary]:
	return []


static func valid_palette_name(name: String) -> bool:
	var t := name.strip_edges()
	if t.is_empty() or t.length() > 48:
		return false
	for i in t.length():
		var c := t.unicode_at(i)
		if c < 32 or c > 126:
			return false
	return true


static func _make_palette_id(name: String, existing: Array[Dictionary]) -> String:
	var slug := ""
	for i in name.length():
		var ch := name.substr(i, 1).to_lower()
		var code := ch.unicode_at(0)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			slug += ch
		elif slug.length() > 0 and not slug.ends_with("_"):
			slug += "_"
	slug = slug.strip_edges().trim_suffix("_")
	if slug.is_empty():
		slug = "palette"
	var candidate := slug
	var suffix := 2
	while true:
		var clash := false
		for p: Dictionary in existing:
			if String(p.get("id", "")) == candidate:
				clash = true
				break
		if not clash:
			return candidate
		candidate = "%s_%d" % [slug, suffix]
		suffix += 1
	return candidate


func palette_index(palette_id: String) -> int:
	for i in palettes.size():
		if String(palettes[i].get("id", "")) == palette_id:
			return i
	return -1


func create_palette(name: String, dock: String = "top", layout: String = "row", size_mode: String = "normal") -> String:
	if palettes.size() >= MAX_PALETTES:
		error = "Palette limit reached (%d)." % MAX_PALETTES
		return ""
	if not valid_palette_name(name):
		error = "Palette name must be printable ASCII (1–48 chars)."
		return ""
	var d := dock if dock in VALID_DOCKS else "top"
	var l := layout if layout in VALID_LAYOUTS else "row"
	var s := size_mode if size_mode in VALID_SIZES else "normal"
	var pid := _make_palette_id(name.strip_edges(), palettes)
	palettes.append({
		"id": pid,
		"name": name.strip_edges(),
		"dock": d,
		"layout": l,
		"size": s,
		"visible": true,
		"commands": [],
	})
	palettes_changed.emit()
	return pid


func rename_palette(palette_id: String, next_name: String) -> bool:
	var idx := palette_index(palette_id)
	if idx < 0:
		error = "Palette not found."
		return false
	if not valid_palette_name(next_name):
		error = "Palette name must be printable ASCII (1–48 chars)."
		return false
	palettes[idx]["name"] = next_name.strip_edges()
	palettes_changed.emit()
	return true


func delete_palette(palette_id: String) -> bool:
	var idx := palette_index(palette_id)
	if idx < 0:
		return false
	palettes.remove_at(idx)
	palettes_changed.emit()
	return true


func set_palette_style(palette_id: String, dock: String, layout: String, size_mode: String, visible: bool = true) -> bool:
	var idx := palette_index(palette_id)
	if idx < 0:
		return false
	if dock in VALID_DOCKS:
		palettes[idx]["dock"] = dock
	if layout in VALID_LAYOUTS:
		palettes[idx]["layout"] = layout
	if size_mode in VALID_SIZES:
		palettes[idx]["size"] = size_mode
	palettes[idx]["visible"] = visible
	palettes_changed.emit()
	return true


func add_command_to_palette(palette_id: String, command_id: String, at_index: int = -1) -> bool:
	var idx := palette_index(palette_id)
	if idx < 0:
		error = "Palette not found."
		return false
	var cid := command_id.strip_edges().to_lower()
	if cid.is_empty():
		error = "Command ID is empty."
		return false
	var list: Array = palettes[idx]["commands"]
	if list.size() >= MAX_COMMANDS_PER_PALETTE:
		error = "Palette command limit reached (%d)." % MAX_COMMANDS_PER_PALETTE
		return false
	if at_index >= 0 and at_index <= list.size():
		list.insert(at_index, cid)
	else:
		list.append(cid)
	palettes_changed.emit()
	return true


func remove_command_from_palette(palette_id: String, slot_index: int) -> bool:
	var idx := palette_index(palette_id)
	if idx < 0:
		return false
	var list: Array = palettes[idx]["commands"]
	if slot_index < 0 or slot_index >= list.size():
		return false
	list.remove_at(slot_index)
	palettes_changed.emit()
	return true


func move_command_in_palette(palette_id: String, from_slot: int, to_slot: int) -> bool:
	var idx := palette_index(palette_id)
	if idx < 0:
		return false
	var list: Array = palettes[idx]["commands"]
	if from_slot < 0 or from_slot >= list.size() or to_slot < 0 or to_slot >= list.size() or from_slot == to_slot:
		return false
	var item: Variant = list.pop_at(from_slot)
	list.insert(to_slot, item)
	palettes_changed.emit()
	return true


func reset_to_defaults() -> void:
	palettes = default_palettes()
	workspace_palettes = default_workspace_palettes()
	palettes_changed.emit()


## Strictly validated JSON export payload (data only — never scripts or shell paths).
func export_json_string() -> String:
	return JSON.stringify({
		"schema": PALETTE_SCHEMA,
		"palettes": palettes.duplicate(true),
		"workspace_palettes": workspace_palettes.duplicate(true),
	}, "  ")


## Strictly validated JSON import: validates schema, field types, bounds and ASCII names.
## Unknown command IDs are preserved as disabled placeholders (never dropped silently or executed).
func import_json_string(raw: String, merge: bool = false) -> bool:
	if raw.to_utf8_buffer().size() > MAX_IMPORT_BYTES:
		error = "Palette JSON exceeds 256 KB limit."
		return false
	var json_parser := JSON.new()
	var parsed: Variant = json_parser.data if json_parser.parse(raw) == OK else null
	if not (parsed is Dictionary):
		error = "Invalid palette JSON object."
		return false
	var root_d: Dictionary = parsed
	if ConfigValues.value_string(root_d.get("schema", ""), "") != PALETTE_SCHEMA:
		error = "Unsupported palette schema (expected %s)." % PALETTE_SCHEMA
		return false
	var raw_list: Variant = root_d.get("palettes", null)
	if not (raw_list is Array):
		error = "Palette JSON is missing 'palettes' array."
		return false
	var validated: Array[Dictionary] = []
	var seen_ids := {}
	if merge:
		for existing: Dictionary in palettes:
			validated.append(existing.duplicate(true))
			seen_ids[String(existing["id"])] = true
	for entry_v in (raw_list as Array):
		if validated.size() >= MAX_PALETTES:
			break
		if not (entry_v is Dictionary):
			error = "Malformed palette entry."
			return false
		var e: Dictionary = entry_v
		var pname := ConfigValues.value_string(e.get("name", ""), "").strip_edges()
		if not valid_palette_name(pname):
			error = "Invalid palette name in import."
			return false
		var pid := ConfigValues.value_string(e.get("id", ""), "").strip_edges().to_lower()
		if pid.is_empty() or seen_ids.has(pid):
			pid = _make_palette_id(pname, validated)
		var dock := ConfigValues.value_string(e.get("dock", "top"), "top").strip_edges().to_lower()
		if not (dock in VALID_DOCKS):
			dock = "top"
		var layout := ConfigValues.value_string(e.get("layout", "row"), "row").strip_edges().to_lower()
		if not (layout in VALID_LAYOUTS):
			layout = "row"
		var size_mode := ConfigValues.value_string(e.get("size", "normal"), "normal").strip_edges().to_lower()
		if not (size_mode in VALID_SIZES):
			size_mode = "normal"
		var raw_cmds: Variant = e.get("commands", [])
		if not (raw_cmds is Array):
			error = "Palette '%s' commands must be an array." % pname
			return false
		var cmds: Array[String] = []
		for c_v in (raw_cmds as Array):
			if not (c_v is String):
				error = "Palette '%s' contains non-string command ID." % pname
				return false
			var cid := String(c_v).strip_edges().to_lower()
			if cid.is_empty() or cid.length() > 64 or "/" in cid or "\\" in cid or " " in cid:
				error = "Invalid command ID '%s' in palette '%s'." % [cid, pname]
				return false
			if cmds.size() < MAX_COMMANDS_PER_PALETTE:
				cmds.append(cid)
		seen_ids[pid] = true
		validated.append({
			"id": pid,
			"name": pname,
			"dock": dock,
			"layout": layout,
			"size": size_mode,
			"visible": ConfigValues.value_bool(e.get("visible", true), true),
			"commands": cmds,
		})
	palettes = validated
	var raw_ws: Variant = root_d.get("workspace_palettes", null)
	if raw_ws is Array and not (raw_ws as Array).is_empty():
		var ws_valid: Array[Dictionary] = []
		var ws_seen := {}
		for entry_v in (raw_ws as Array):
			if not (entry_v is Dictionary):
				continue
			var e: Dictionary = entry_v
			var pname := ConfigValues.value_string(e.get("name", ""), "").strip_edges()
			var pid := ConfigValues.value_string(e.get("id", ""), "").strip_edges().to_lower()
			if pid.is_empty() or ws_seen.has(pid) or not valid_palette_name(pname):
				continue
			var dock := ConfigValues.value_string(e.get("dock", "top"), "top").strip_edges().to_lower()
			if not (dock in VALID_DOCKS):
				dock = "top"
			var layout := ConfigValues.value_string(e.get("layout", "row"), "row").strip_edges().to_lower()
			if not (layout in VALID_LAYOUTS):
				layout = "row"
			var size_mode := ConfigValues.value_string(e.get("size", "compact"), "compact").strip_edges().to_lower()
			if not (size_mode in VALID_SIZES):
				size_mode = "compact"
			var cmds: Array[String] = []
			if e.get("commands", []) is Array:
				for c_v in (e.get("commands", []) as Array):
					if c_v is String:
						var cid := String(c_v).strip_edges().to_lower()
						if not cid.is_empty() and cid.length() <= 64 and not ("/" in cid) and not ("\\" in cid) and not (" " in cid):
							cmds.append(cid)
			ws_seen[pid] = true
			ws_valid.append({
				"id": pid,
				"name": pname,
				"dock": dock,
				"layout": layout,
				"size": size_mode,
				"visible": ConfigValues.value_bool(e.get("visible", true), true),
				"builtin": true,
				"commands": cmds,
			})
		if not ws_valid.is_empty():
			workspace_palettes = ws_valid
	palettes_changed.emit()
	return true


func save_to_file(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		error = "Could not open %s for writing." % path
		return false
	f.store_string(export_json_string())
	f.close()
	return true


func load_from_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	# Bound the user-writable store BY FILE LENGTH before reading: the import
	# limit applies to the file itself, not only to an already materialized text.
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null:
		error = "Could not open the palette store."
		return false
	var length := handle.get_length()
	if length <= 0:
		handle.close()
		return true
	if length > MAX_IMPORT_BYTES:
		handle.close()
		error = "Palette JSON exceeds 256 KB limit."
		return false
	var text := handle.get_as_text()
	handle.close()
	if text.strip_edges().is_empty():
		return true
	return import_json_string(text, false)
